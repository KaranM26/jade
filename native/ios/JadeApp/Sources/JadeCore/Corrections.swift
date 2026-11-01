import Foundation

/// Flow 04 — trust and correct. Ported from web/app.html: `mKey`, `setMerchantCategory`,
/// `merchantCatSnapshot` / `undoMerchantCategory`, `merchantExcluded` /
/// `toggleMerchantExcluded`, `manageBulkCategory` / `manageBulkExclude`,
/// `applyExcludeRules`, `isUnplaced` / `uncategorisedSummary`.
///
/// One function owns the merchant → category mapping (`settingMerchantCategory`): it
/// retags every row from that merchant AND writes the rule `classify()` reads first, so
/// the next import lands right without asking. `classify()` itself is untouched.
public enum Corrections {
    /// `mKey`: the merchant grouping key every correction is keyed on.
    public static func key(_ merchant: String?) -> String {
        let m = merchant ?? ""
        let clean = Classifier.cleanMerchant(m)
        if !clean.isEmpty { return clean }
        let low = m.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return low.isEmpty ? "unknown" : low
    }

    /// `isUnplaced`: what the app cannot stand behind.
    public static func isUnplaced(_ category: String?) -> Bool {
        ["", "other", "unclassified", "uncategorised", "uncategorized"].contains((category ?? "").lowercased())
    }

    /// Everything needed to put a merchant back exactly as it was.
    public struct Snapshot: Equatable, Sendable {
        public let key: String, label: String
        public let prevRule: String?
        public let categories: [String: String]   // transaction id → category before
    }

    public struct Group: Equatable, Sendable, Identifiable {
        public let key: String, label: String
        public let count: Int, total: Double
        public var id: String { key }
    }

    public struct Unplaced: Equatable, Sendable {
        public let count: Int, amount: Double, share: Double
        public let byMerchant: [Group]          // by amount, descending
        /// Flow 04 §4: ≥ 5 rows, or ≥ 10% of the cycle's spend — a card for two rows is noise.
        public var reviewDue: Bool { count >= 5 || share >= 0.10 }
    }

    /// One merchant across every transaction ever: `merchantGroups` + `merchantExcluded`.
    public struct Merchant: Equatable, Sendable, Identifiable {
        public let key: String, label: String
        public let count: Int, total: Double
        /// The category most of its rows carry (a tie keeps the first one seen).
        public let category: String
        /// Every row is "don't count" (a transfer or a card bill).
        public let excluded: Bool
        public var id: String { key }
    }

    /// `merchantGroups()` for the all-merchants review: `other` first, then the most rows;
    /// equal ones stay in the order their first row was seen, as the web's stable sort keeps them.
    public static func merchants(_ transactions: [Transaction]) -> [Merchant] {
        var order: [String] = []
        var g: [String: (label: String, count: Int, total: Double, cats: [String], tally: [String: Int], allExcluded: Bool)] = [:]
        for t in transactions {
            let k = key(t.merchant)
            if g[k] == nil { order.append(k); g[k] = (t.merchant.isEmpty ? String(localized: "Unknown") : t.merchant, 0, 0, [], [:], true) }
            let c = t.category
            g[k]!.count += 1; g[k]!.total += abs(t.amount)
            if g[k]!.tally[c] == nil { g[k]!.cats.append(c) }
            g[k]!.tally[c, default: 0] += 1
            if t.excluded != true { g[k]!.allExcluded = false }
        }
        let list = order.map { k -> Merchant in
            let x = g[k]!
            var top = x.cats[0]
            for c in x.cats where x.tally[c]! > x.tally[top]! { top = c }   // strictly more: a tie keeps the first seen
            return Merchant(key: k, label: x.label, count: x.count, total: x.total, category: top, excluded: x.allExcluded)
        }
        return list.enumerated().sorted { a, b in
            let oa = a.element.category == "other" ? 0 : 1, ob = b.element.category == "other" ? 0 : 1
            if oa != ob { return oa < ob }
            if a.element.count != b.element.count { return a.element.count > b.element.count }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// `uncategorisedSummary` over one cycle: unplaced, counted (not excluded) rows.
    public static func unplaced(_ db: JadeDB, bounds: CycleBounds, cycleSpend: Double) -> Unplaced {
        unplaced(db.transactions, bounds: bounds, cycleSpend: cycleSpend)
    }

    public static func unplaced(_ transactions: [Transaction], bounds: CycleBounds, cycleSpend: Double) -> Unplaced {
        // Flow 12: a split receipt's rows are a line's category, not the shop's; they are fixed in the purchase sheet, not here
        let rows = transactions.filter { $0.excluded != true && $0.receiptID == nil && bounds.contains(iso: $0.date) && isUnplaced($0.category) }
        let amount = rows.reduce(0) { $0 + abs($1.amount) }
        var order: [String] = [], groups: [String: (label: String, count: Int, total: Double)] = [:]
        for t in rows {
            let k = key(t.merchant)
            if groups[k] == nil { order.append(k); groups[k] = (t.merchant.isEmpty ? String(localized: "Unknown") : t.merchant, 0, 0) }
            groups[k]!.count += 1; groups[k]!.total += abs(t.amount)
        }
        let by = order.map { Group(key: $0, label: groups[$0]!.label, count: groups[$0]!.count, total: groups[$0]!.total) }
            .sorted { $0.total > $1.total }
        return Unplaced(count: rows.count, amount: amount, share: cycleSpend > 0 ? amount / cycleSpend : 0, byMerchant: by)
    }
}

extension JadeDB {
    /// The profile's `merchant_rules`, raw.
    var merchantRulesRaw: [String: Any] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [:] }
        return (Self.table(o, "profiles").first?["merchant_rules"] as? [String: Any]) ?? [:]
    }
    var excludedMerchants: [String] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [] }
        return (Self.table(o, "profiles").first?["excluded_merchants"] as? [String]) ?? []
    }

    public func merchantSnapshot(key: String, label: String) -> Corrections.Snapshot {
        Corrections.Snapshot(key: key, label: label, prevRule: merchantRulesRaw[key] as? String,
                             categories: Dictionary(uniqueKeysWithValues: transactions.filter { Corrections.key($0.merchant) == key && $0.receiptID == nil }.map { ($0.id, $0.category) }))   // Flow 12: never a split row
    }

    /// `setMerchantCategory`: every row from the merchant, plus the rule for future imports.
    /// Flow 12: a row with a `receipt_id` is a line's share of a purchase, never the shop's category — left alone.
    public func settingMerchantCategory(key: String, to category: String) throws -> JadeDB {
        try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where Corrections.key(tx[i]["merchant"] as? String) == key && tx[i]["receipt_id"] == nil { tx[i]["category"] = category }
            o["transactions"] = tx
            Self.setRule(&o, key, category)
        }
    }

    /// What the AI may do to a merchant: file its still-unplaced rows, and add a rule only where the
    /// user has none. Never touches a filed row or replaces the user's rule — `settingMerchantCategory`
    /// is the user's own tool and does both.
    public func fillingMerchantCategory(key: String, to category: String) throws -> JadeDB {
        let hasRule = merchantRulesRaw[key] != nil
        return try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where Corrections.key(tx[i]["merchant"] as? String) == key && tx[i]["receipt_id"] == nil
                && Corrections.isUnplaced(tx[i]["category"] as? String) { tx[i]["category"] = category }
            o["transactions"] = tx
            if !hasRule { Self.setRule(&o, key, category) }
        }
    }

    /// `undoMerchantCategory`: each row back to what it was, and the rule back (or gone).
    public func restoring(_ s: Corrections.Snapshot) throws -> JadeDB {
        try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices { if let id = tx[i]["id"] as? String, let c = s.categories[id] { tx[i]["category"] = c } }
            o["transactions"] = tx
            Self.setRule(&o, s.key, s.prevRule)
        }
    }

    /// `merchantExcluded`: every row from this merchant is currently not counted.
    public func isMerchantExcluded(_ key: String) -> Bool {
        let rel = transactions.filter { Corrections.key($0.merchant) == key && ($0.debtLinked == nil || $0.amount > 0) }   // linked money IN is its debt's; linked money OUT is a counted row the user may un-count
        return !rel.isEmpty && rel.allSatisfy { $0.excluded == true }
    }

    /// `toggleMerchantExcluded`: flip every row (debt-linked money IN is its link's; linked money OUT
    /// is flippable, and `debt_linked` and the balance are untouched), and
    /// remember it so re-imports from this merchant stay as chosen.
    public func togglingMerchantExcluded(_ key: String) throws -> JadeDB {
        let on = !isMerchantExcluded(key)
        return try edit { o in
            if !on { Self.unlinkRows(&o, Set(Self.table(o, "transactions").filter { Corrections.key($0["merchant"] as? String) == key }.compactMap { $0["id"] as? String }), decline: true) }   // Flow 12: Count on a settled bank row unlinks first
            var tx = Self.table(o, "transactions")
            for i in tx.indices where Corrections.key(tx[i]["merchant"] as? String) == key && (tx[i]["debt_linked"] == nil || (tx[i]["amount"] as? Double ?? 0) > 0) { tx[i]["excluded"] = on }
            o["transactions"] = tx
            Self.setExcludedRule(&o, key, on)
        }
    }

    /// `manageBulkCategory`: the picked expense rows, and a rule per merchant among them.
    public func settingCategory(rows ids: Set<String>, to category: String) throws -> JadeDB {
        try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where ids.contains(tx[i]["id"] as? String ?? "") && tx[i]["receipt_id"] == nil {   // Flow 12: never a split row, never a rule from one
                tx[i]["category"] = category
                let k = Classifier.cleanMerchant(tx[i]["merchant"] as? String ?? "")
                if !k.isEmpty { Self.setRule(&o, k, category) }
            }
            o["transactions"] = tx
        }
    }

    /// `manageBulkExclude`: the picked rows (expenses and income). A merchant-wide rule is
    /// learned ONLY when every row of that merchant was picked — excluding one refund must
    /// not exclude a whole shop forever. Returns how many debt-linked money-in rows were left alone.
    public func settingExcluded(rows picked: Set<String>, _ on: Bool) throws -> (db: JadeDB, skipped: Int) {
        var skipped = 0
        let db = try edit { o in
            let ids = Self.expandingReceipts(picked, in: o)   // Flow 12: "don't count" / "count" act on every row of a purchase
            if !on { Self.unlinkRows(&o, ids, decline: true) }   // Flow 12: Count on a settled bank row unlinks first
            var picked: [String: Int] = [:]
            for (table, name) in [("transactions", "merchant"), ("incomes", "label")] {
                var rows = Self.table(o, table)
                for i in rows.indices where ids.contains(rows[i]["id"] as? String ?? "") {
                    // linked money OUT may be un-counted (debt_linked and balance untouched); linked money IN stays locked
                    if rows[i]["debt_linked"] != nil && !(table == "transactions" && (rows[i]["amount"] as? Double ?? 0) > 0) { skipped += 1; continue }
                    rows[i]["excluded"] = on
                    picked[Corrections.key(rows[i][name] as? String), default: 0] += 1
                }
                o[table] = rows
            }
            for (k, n) in picked {
                let total = Self.table(o, "transactions").filter { Corrections.key($0["merchant"] as? String) == k }.count
                          + Self.table(o, "incomes").filter { Corrections.key($0["label"] as? String) == k }.count
                if on && n >= total { Self.setExcludedRule(&o, k, true) } else if !on { Self.setExcludedRule(&o, k, false) }
            }
        }
        return (db, skipped)
    }

    /// A credit-card bill paid from the bank account: the card's purchases are already counted one by one, so the bill is
    /// money moving, not spending (Karan, 2026-10-29: "Kreditkartenabrechnung Bank Austria" €3480.50 was counted).
    public static let cardBillPhrases = ["kreditkartenabrechnung", "kartenabrechnung", "kreditkartenrechnung", "kreditkarte abrechnung",
                                         "abrechnung kreditkarte", "visa abrechnung", "mastercard abrechnung", "amex abrechnung",
                                         "credit card payment", "credit card bill", "card bill payment"]
    public static func isCardBill(_ merchant: String) -> Bool {
        let l = merchant.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return cardBillPhrases.contains { l.contains($0) }
    }

    /// Card bills from a bank or a statement are not counted. Only rows nobody has decided on (`excluded` absent): "Count"
    /// writes `false`, and that choice is never overridden.
    public func applyingCardBills() throws -> JadeDB {
        guard transactions.contains(where: { $0.excluded == nil && Self.isCardBill($0.merchant) }) else { return self }
        return try edit { o in
            var rows = Self.table(o, "transactions")
            for i in rows.indices where rows[i]["excluded"] == nil && rows[i]["kind"] == nil && rows[i]["receipt_id"] == nil
                && ["bank", "import"].contains(rows[i]["source"] as? String ?? "") && (rows[i]["amount"] as? Double ?? 0) > 0
                && Self.isCardBill(rows[i]["merchant"] as? String ?? "") {
                rows[i]["excluded"] = true
            }
            o["transactions"] = rows
        }
    }

    /// `applyExcludeRules`: run after every import so a merchant marked "don't count"
    /// stays that way. Without it a re-import quietly counts those rows again.
    public func applyingExcludeRules() throws -> JadeDB {
        let ex = Set(excludedMerchants)
        guard !ex.isEmpty else { return self }
        return try edit { o in
            for (table, name) in [("transactions", "merchant"), ("incomes", "label")] {
                var rows = Self.table(o, table)
                for i in rows.indices where ex.contains(Corrections.key(rows[i][name] as? String)) && rows[i]["excluded"] as? Bool != true {
                    rows[i]["excluded"] = true
                }
                o[table] = rows
            }
        }
    }

    // MARK: raw edits

    private func edit(_ f: (inout [String: Any]) throws -> Void) throws -> JadeDB {
        try JadeDB(plaintext: try StoreWrite.apply(to: plaintext, f))
    }
    /// Every row id of the receipts any of `ids` belongs to, plus `ids` themselves.
    static func expandingReceipts(_ ids: Set<String>, in o: [String: Any]) -> Set<String> {
        let tx = table(o, "transactions")
        let receipts = Set(tx.filter { ids.contains($0["id"] as? String ?? "") }.compactMap { $0["receipt_id"] as? String })
        return receipts.isEmpty ? ids : ids.union(tx.filter { receipts.contains($0["receipt_id"] as? String ?? "") }.compactMap { $0["id"] as? String })
    }
    private static func setRule(_ o: inout [String: Any], _ key: String, _ category: String?) {
        var p = table(o, "profiles"); guard !p.isEmpty else { return }
        var rules = (p[0]["merchant_rules"] as? [String: Any]) ?? [:]
        rules[key] = category
        p[0]["merchant_rules"] = rules; o["profiles"] = p
    }
    private static func setExcludedRule(_ o: inout [String: Any], _ key: String, _ on: Bool) {
        var p = table(o, "profiles"); guard !p.isEmpty else { return }
        var ex = (p[0]["excluded_merchants"] as? [String]) ?? []
        if on && !ex.contains(key) { ex.append(key) } else if !on { ex.removeAll { $0 == key } }
        p[0]["excluded_merchants"] = ex; o["profiles"] = p
    }
}
