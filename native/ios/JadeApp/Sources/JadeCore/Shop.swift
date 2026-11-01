import Foundation

/// G2 — Smart Shop: the pantry, when each thing runs out, the list that follows, and the
/// cadence and prices it learns. Ported from `daysUntilDue`, `pantryStatus`, `renderShop`,
/// `medianGapDays`, `logPantryBought`, `learnPantryFromReceipt` and `saveNewPantryItem` in
/// web/app.html. Checked against shop_vectors.json (`scratchpad/gen_shop_vectors.mjs`).
public struct PantryItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let emoji: String
    public let name: String
    public let price: Double
    public let freqDays: Int
    public let lastBought: String
    /// Purchase days, oldest first, the last ten (`bought_log`).
    public let log: [String]
    /// Three or more purchases: the cadence is the user's own, not a guess.
    public var learned: Bool { log.count >= 3 }
}

public enum Shop {
    public enum Status: String, Sendable { case overdue, soon, ok }

    /// `daysUntilDue`: whole days from today to last bought + cadence. The web rounds a
    /// fractional difference against the current time, so after noon it says one day fewer;
    /// this counts calendar days (the web's morning answer).
    public static func daysUntilDue(_ i: PantryItem, today: CalendarDay) -> Int {
        guard let last = CalendarDay(iso: i.lastBought) else { return 0 }
        return last.serial + i.freqDays - today.serial
    }
    /// `pantryStatus`: overdue under 0, soon within three days.
    public static func status(_ days: Int) -> Status { days < 0 ? .overdue : days <= 3 ? .soon : .ok }

    public struct Row: Sendable, Equatable, Identifiable {
        public let item: PantryItem
        public let days: Int
        public let status: Status
        public var id: String { item.id }
    }

    public struct Week: Sendable, Equatable {
        /// Groceries' fair share of the cycle budget, per week.
        public let budget: Double
        /// What groceries have run at per week this cycle.
        public let actual: Double
        public var left: Double { (( budget - actual) * 100).rounded() / 100 }
        /// `Math.round(actual / max(budget, 1) * 100)`.
        public var pctUsed: Int { Int((actual / max(budget, 1) * 100 + 0.5).rounded(.down)) }
        public enum Tone: Sendable { case good, warn, bad }
        public var tone: Tone { left > 15 ? .good : left > 0 ? .warn : .bad }
    }

    public struct Page: Sendable, Equatable {
        public let week: Week
        public let cycleBudget: Double
        /// The pantry: overdue first, then soon, then fine — each soonest first.
        public let pantry: [Row]
        /// Everything overdue or due within three days, soonest first.
        public let list: [Row]
        public var listTotal: Double { list.reduce(0) { $0 + $1.item.price } }
    }

    /// `renderShop()`'s figures. The weekly budget is groceries' share of the discretionary
    /// budget from the user's own last three cycles (10%…80%; 30% with no history).
    public static func page(db: JadeDB, today: CalendarDay) -> Page? {
        guard let p = db.profile else { return nil }
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let d = CycleDays.of(bounds, isCurrent: true, today: today)
        let avg = Insights.catAverages(db, budget: b, today: today)
        let gAvg = avg["groceries"] ?? 0, total = avg.values.reduce(0, +)
        let share = total > 0 && gAvg > 0 ? min(0.8, max(0.1, gAvg / total)) : 0.3
        let weeks: Double = Double(d.total) / 7
        let budget: Double = (b.ccBudget * share / weeks * 100).rounded() / 100
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
        let groceries = t.byCategory["groceries"] ?? 0
        let actual = (groceries / max(1, Double(d.passed) / 7) * 100).rounded() / 100
        let rows = db.pantry.map { i -> Row in let n = daysUntilDue(i, today: today); return Row(item: i, days: n, status: status(n)) }
        let rank: [Status: Int] = [.overdue: 0, .soon: 1, .ok: 2]
        func stable(_ a: [Row], by less: (Row, Row) -> Bool) -> [Row] {
            a.enumerated().sorted { less($0.element, $1.element) || (!less($1.element, $0.element) && $0.offset < $1.offset) }.map(\.element)
        }
        let list = stable(rows.filter { $0.status != .ok }) { $0.days < $1.days }
        let pantry = stable(rows) { rank[$0.status]! != rank[$1.status]! ? rank[$0.status]! < rank[$1.status]! : $0.days < $1.days }
        return Page(week: Week(budget: budget, actual: actual), cycleBudget: b.ccBudget, pantry: pantry, list: list)
    }

    /// `medianGapDays`: the upper median of the gaps between distinct purchase days, gaps of
    /// 1…180 days only; nil with fewer than two days or no usable gap.
    public static func medianGap(_ dates: [String]) -> Int? {
        let ds = Array(Set(dates)).sorted().compactMap { CalendarDay(iso: $0) }
        guard ds.count >= 2 else { return nil }
        let gaps = zip(ds, ds.dropFirst()).map { $1.serial - $0.serial }.filter { (1...180).contains($0) }.sorted()
        return gaps.isEmpty ? nil : gaps[gaps.count / 2]
    }

    /// `logPantryBought`'s changes for one purchase: the log (distinct days, last ten), the
    /// last-bought day if later, a new cadence once three purchases disagree by over 20%,
    /// and the price as a 60/40 moving average (a price of 0 leaves it alone).
    static func bought(_ i: PantryItem, on date: String, price: Double, currency: String? = nil) -> [String: Any] {
        let log = Array(Set(i.log + [date])).sorted().suffix(10)
        var upd: [String: Any] = ["bought_log": Array(log)]
        if i.lastBought.isEmpty || date > i.lastBought { upd["last_bought"] = date }
        if log.count >= 3, let med = medianGap(Array(log)) {
            let cur = Double(i.freqDays > 0 ? i.freqDays : 14)
            if abs(Double(med) - cur) / cur > 0.2 { upd["freq_days"] = max(1, min(120, med)) }
        }
        if price > 0 && price < FX.threshold(500, currency: currency) {
            upd["price"] = i.price > 0 ? ((0.6 * i.price + 0.4 * price) * 100).rounded() / 100 : (price * 100).rounded() / 100
        }
        return upd
    }

    /// `learnPantryFromReceipt`: which pantry items a receipt's text names (the whole name, or
    /// its first word when that is 4+ letters), and the line price when one is on it.
    public static func receiptMatches(_ text: String, pantry: [PantryItem]) -> [(id: String, price: Double)] {
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        var out: [(String, Double)] = []
        for item in pantry {
            let name = item.name.lowercased().trimmingCharacters(in: .whitespaces)
            guard name.count >= 3 else { continue }
            let first = String(name.split(whereSeparator: \.isWhitespace).first ?? "")
            guard let line = lines.first(where: { $0.contains(name) || (first.count >= 4 && $0.contains(first)) }) else { continue }
            var price = 0.0
            if let r = line.range(of: #"(\d{1,3})[.,](\d{2})(?!\d)"#, options: .regularExpression) {
                price = Double(line[r].replacingOccurrences(of: ",", with: ".")) ?? 0
            }
            out.append((item.id, price))
        }
        return out
    }
}

extension JadeDB {
    /// The `pantry_items` table. Prices and cadences may arrive as text (`+item.price`).
    public var pantry: [PantryItem] {
        Self.table(rawObject, "pantry_items").compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let freq = Int(Savings.num(r["freq_days"]))
            return PantryItem(id: id, emoji: (r["emoji"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "🛒",
                              name: r["name"] as? String ?? "", price: Savings.num(r["price"]),
                              freqDays: freq > 0 ? freq : 14, lastBought: r["last_bought"] as? String ?? "",
                              log: (r["bought_log"] as? [String]) ?? [])
        }
    }

    func editingPantry(_ id: String, _ body: (inout [String: Any]) -> Void) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "pantry_items")
            guard let i = t.firstIndex(where: { $0["id"] as? String == id }) else { throw StoreWriteError.rowNotFound(id) }
            body(&t[i]); o["pantry_items"] = t
        })
    }

    /// "Just bought", or a receipt line: one purchase logged on `date`.
    public func loggingPantryBought(id: String, on date: String, price: Double = 0) throws -> JadeDB {
        guard let item = pantry.first(where: { $0.id == id }) else { throw StoreWriteError.rowNotFound(id) }
        let upd = Shop.bought(item, on: date, price: price, currency: profile?.currency)
        return try editingPantry(id) { row in for (k, v) in upd { row[k] = v } }
    }

    /// `learnPantryFromReceipt`, applied: every pantry item the receipt names gets the purchase.
    /// Returns the names it touched. Runs on the phone's own OCR text; nothing leaves the device.
    /// `only` limits it to those ids (new items added from the same receipt).
    public func learningPantry(fromReceipt text: String, date: String, only: Set<String>? = nil) throws -> (db: JadeDB, matched: [String]) {
        var next = self, names: [String] = []
        let items = pantry.filter { only?.contains($0.id) ?? true }
        for m in Shop.receiptMatches(text, pantry: items) {
            next = try next.loggingPantryBought(id: m.id, on: date, price: m.price)
            names.append(items.first { $0.id == m.id }!.name)
        }
        return (next, names)
    }

    /// `saveNewPantryItem`: a name is required; an empty emoji is 📦, a missing cadence 14 days.
    public func addingPantryItem(emoji: String, name: String, price: Double, freqDays: Int, lastBought: String) throws -> (db: JadeDB, id: String) {
        let id = UUID().uuidString.lowercased()
        let e = emoji.trimmingCharacters(in: .whitespaces)
        let row: [String: Any] = ["id": id, "emoji": e.isEmpty ? "📦" : String(e.prefix(2)), "name": name, "price": max(0, price),
                                  "freq_days": freqDays > 0 ? freqDays : 14, "last_bought": lastBought, "created_at": Self.isoNow(Date())]
        return (try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["pantry_items"] = Self.table(o, "pantry_items") + [row] }), id)
    }

    public func deletingPantryItem(id: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["pantry_items"] = Self.table(o, "pantry_items").filter { $0["id"] as? String != id } })
    }
}
