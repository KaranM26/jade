import Foundation

/// Flow 12 — receipt <-> bank row. A scanned receipt (source "ocr", the printed date) and the same card payment
/// from bank sync / a statement import (booked days later, under the bank's wording) are one purchase; counting
/// both is the live double count this fixes. The receipt is the truth: the bank row is kept (its external_id
/// stops the next sync re-importing it) but marked `settled_by` and `excluded`. Everything here is pure; the
/// store writes are the `JadeDB` extension at the bottom. A receipt is a `Receipt` (an anchor row id + a total),
/// so a split receipt (a group of rows) later only changes how `receipts(in:)` builds them.
public enum Reconcile {
    public static let windowDays = 10          // a receipt older than this with no link is no longer considered
    public static let bankingDays = 3          // booking may lag the receipt by this many banking days...
    public static let maxCalendarDays = 7      // ...but never more than this many calendar days
    public static let fxTolerance = 0.03       // foreign currency: within 3% after conversion, and then only ever asked

    public struct Receipt: Equatable, Sendable {
        public let id: String                  // anchor row: what `settled_by` points at
        public let date: String
        public let total: Double               // the whole purchase: the sum over a group of rows
        public let merchant: String
        public let currency: String
        public init(id: String, date: String, total: Double, merchant: String, currency: String) {
            self.id = id; self.date = date; self.total = total; self.merchant = merchant; self.currency = currency
        }
    }

    public struct Match: Equatable, Sendable {
        public let receiptID: String
        public let bankID: String
        public let linked: Bool                // true: all six rules hold; false: ask ("likely")
    }

    enum Fit { case strong, weak }

    // MARK: candidates

    /// One receipt per ocr row today. (Split receipts: group rows sharing a receipt_id and sum them here.)
    public static func receipts(in db: JadeDB) -> [Receipt] {
        let taken = Set(db.transactions.compactMap(\.settledBy))
        let cur = db.profile?.currency ?? "EUR"
        return db.transactions.filter { $0.source == "ocr" && $0.amount > 0 && $0.excluded != true && !taken.contains($0.id) }
            .map { Receipt(id: $0.id, date: $0.date, total: $0.amount, merchant: $0.merchant, currency: $0.currency ?? cur) }
    }

    /// Money out from the bank or a statement, counted, not refund/repaid, not already settled.
    public static func bankRows(in db: JadeDB) -> [Transaction] {
        db.transactions.filter { ($0.source == "bank" || $0.source == "import") && $0.amount > 0 && $0.kind == nil && $0.excluded != true && $0.settledBy == nil }
    }

    /// The receipt sheet's duplicate guard: the same scan twice (exact date + total + merchant) is caught before it is saved.
    public static func isDuplicate(in db: JadeDB, date: String, amount: Double, merchant: String) -> Bool {
        let k = Classifier.dupKey(date: date, amount: amount, merchant: merchant)
        return db.transactions.contains { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) == k }
    }

    // MARK: the tests

    static func cents(_ x: Double) -> Int { Int((x * 100).rounded()) }

    /// nil: no amount fit. exact: same currency to the cent. fx: another currency, within 3% after conversion.
    static func amountFit(_ r: Receipt, _ b: Transaction, profileCurrency: String) -> (exact: Bool, ok: Bool) {
        let bc = b.currency ?? profileCurrency
        if bc.uppercased() == r.currency.uppercased() { return (true, cents(b.amount) == cents(r.total)) }
        guard let conv = FX.convert(b.amount, from: bc, to: r.currency, live: nil), r.total > 0 else { return (false, false) }
        return (false, abs(conv - r.total) / r.total <= fxTolerance)
    }

    /// Days between the receipt and the bank row when the date rule holds, else nil.
    static func dateFit(_ r: Receipt, _ b: Transaction, country: String?) -> Int? {
        guard let rd = CalendarDay(iso: r.date) else { return nil }
        if let t = b.txDate.flatMap({ CalendarDay(iso: $0) }) {
            let d = abs(t.serial - rd.serial)
            return d <= 1 ? d : nil
        }
        guard let bd = CalendarDay(iso: b.bookedDate ?? b.date) else { return nil }
        let d = bd.serial - rd.serial
        guard d >= 0, d <= maxCalendarDays, bd <= addBankingDays(rd, bankingDays, country: country) else { return nil }
        return d
    }

    // MARK: holidays and banking days

    /// Easter Sunday (anonymous Gregorian algorithm).
    public static func easter(_ y: Int) -> CalendarDay {
        let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451, month = (h + l - 7 * m + 114) / 31, day = (h + l - 7 * m + 114) % 31 + 1
        return CalendarDay(year: y, month: month, day: day)
    }

    /// National public holidays for AT / DE (as day serials) (any other country: none, weekends only).
    public static func holidays(year y: Int, country: String?) -> Set<Int> {
        let e = easter(y).serial
        func at(_ off: Int) -> Int { e + off }
        func f(_ m: Int, _ d: Int) -> Int { CalendarDay(year: y, month: m, day: d).serial }
        switch country?.uppercased() {
        case "AT": return [f(1, 1), f(1, 6), f(5, 1), f(8, 15), f(10, 26), f(11, 1), f(12, 8), f(12, 25), f(12, 26), at(1), at(39), at(50), at(60)]
        case "DE": return [f(1, 1), f(5, 1), f(10, 3), f(12, 25), f(12, 26), at(-2), at(1), at(39), at(50)]
        default: return []
        }
    }

    /// Monday = 0 ... Sunday = 6 (1970-01-01 was a Thursday).
    static func weekday(_ d: CalendarDay) -> Int { ((d.serial + 3) % 7 + 7) % 7 }

    public static func isBankingDay(_ d: CalendarDay, country: String?) -> Bool {
        weekday(d) < 5 && !holidays(year: d.year, country: country).contains(d.serial)
    }

    /// The date `n` banking days after `d` (a Saturday receipt's first banking day is the Monday).
    public static func addBankingDays(_ d: CalendarDay, _ n: Int, country: String?) -> CalendarDay {
        var cur = d, left = n
        while left > 0 { cur = CalendarDay(serial: cur.serial + 1); if isBankingDay(cur, country: country) { left -= 1 } }
        return cur
    }

    // MARK: merchant

    static let stoplist: Set<String> = ["dankt", "danke", "sagt", "filiale", "gmbh", "markt", "kassa", "wien", "graz", "linz", "salzburg", "innsbruck",
        "klagenfurt", "villach", "berlin", "hamburg", "münchen", "muenchen", "köln", "koeln", "frankfurt", "stuttgart", "düsseldorf", "leipzig",
        "dresden", "card", "karte", "pos", "bankomat", "kartenzahlung", "zahlung", "purchase", "payment"]
    static let processors: Set<String> = ["sumup", "zettle", "izettle", "square", "paypal", "stripe", "klarna", "adyen"]

    static func tokens(_ m: String) -> [String] { m.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) }

    /// "SUMUP *CAFE", "SQ *ROASTERS", "PAYPAL *SHOP": the bank names the processor, not the shop.
    static func hasProcessor(_ m: String) -> Bool {
        let l = m.lowercased()
        return l.contains("sq *") || l.contains("sq*") || tokens(m).contains { processors.contains($0) }
    }

    /// Words of >= 4 letters, minus the stoplist (place names, card boilerplate) and processors.
    static func words(_ m: String) -> Set<String> {
        Set(tokens(m).filter { $0.count >= 4 && !stoplist.contains($0) && !processors.contains($0) })
    }

    /// The longest user rule key found in this merchant: two rows resolving to the same rule are the same shop.
    static func ruleKey(_ m: String, rules: [String]) -> String? {
        let l = m.lowercased(), c = Classifier.cleanMerchant(m)
        return rules.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.first { Classifier.keywordMatch(c, $0) || Classifier.keywordMatch(l, $0) }
    }

    static func merchantFit(_ a: String, _ b: String, rules: [String]) -> Bool {
        if hasProcessor(a) || hasProcessor(b) { return false }
        if !words(a).isDisjoint(with: words(b)) { return true }
        let ka = Corrections.key(a), kb = Corrections.key(b)
        if ka == kb && ka != "unknown" { return true }
        if let ra = ruleKey(a, rules: rules), ra == ruleKey(b, rules: rules) { return true }
        return false
    }

    // MARK: the engine

    public struct Context: Sendable {
        public var country: String?
        public var currency: String
        public var rules: [String]
        public var declined: Set<String>
        public var today: CalendarDay
        public init(country: String? = nil, currency: String = "EUR", rules: [String] = [], declined: Set<String> = [], today: CalendarDay) {
            self.country = country; self.currency = currency; self.rules = rules; self.declined = declined; self.today = today
        }
    }

    static func pairKey(_ r: String, _ b: String) -> String { r + "|" + b }

    static func fit(_ r: Receipt, _ b: Transaction, _ cx: Context) -> (fit: Fit, dist: Int)? {
        guard !cx.declined.contains(pairKey(r.id, b.id)) else { return nil }
        let a = amountFit(r, b, profileCurrency: cx.currency)
        guard a.ok, let d = dateFit(r, b, country: cx.country) else { return nil }
        return (a.exact && merchantFit(r.merchant, b.merchant, rules: cx.rules) ? .strong : .weak, d)
    }

    /// The single smallest by distance; nil when two share the minimum.
    static func closest<T>(_ xs: [(T, Int)]) -> T? {
        guard let m = xs.map(\.1).min() else { return nil }
        let best = xs.filter { $0.1 == m }
        return best.count == 1 ? best[0].0 : nil
    }

    /// One pass: what each receipt would do against the rows as they stand. `receipts` and `banks` are already the
    /// eligible ones (see `receipts(in:)`, `bankRows(in:)`); receipts past the window are dropped here.
    public static func matches(receipts all: [Receipt], banks: [Transaction], _ cx: Context) -> [Match] {
        let rs = all.filter { r in CalendarDay(iso: r.date).map { cx.today.serial - $0.serial <= windowDays } ?? false }
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var out: [Match] = []
        for r in rs {
            let c = banks.compactMap { b in fit(r, b, cx).map { (b, $0.fit, $0.dist) } }
            guard !c.isEmpty else { continue }
            let strong = c.filter { $0.1 == .strong }
            if let b = closest(strong.map { ($0.0, $0.2) }) {
                // the bank row must fit exactly one receipt too (closest wins; still tied -> ask)
                let rival = rs.compactMap { r2 in fit(r2, b, cx).flatMap { $0.fit == .strong ? (r2.id, $0.dist) : nil } }
                out.append(Match(receiptID: r.id, bankID: b.id, linked: closest(rival) == r.id)); continue
            }
            let pool = strong.isEmpty ? c : strong
            let m = pool.map { $0.2 }.min()!
            out.append(Match(receiptID: r.id, bankID: pool.filter { $0.2 == m }.map { $0.0.id }.sorted()[0], linked: false))
        }
        return out
    }
}

public struct ReconcileDeclined: Codable, Sendable, Equatable {
    public var id: String
    public var receiptID: String
    public var bankID: String
    enum CodingKeys: String, CodingKey { case id, receiptID = "receipt_id", bankID = "bank_id" }
}

/// What the Overview card asks about: two rows that look like one purchase.
public struct ReconcileProposal: Sendable, Equatable {
    public let receipt: Transaction
    public let bank: Transaction
}

extension JadeDB {
    var reconcileDeclined: [ReconcileDeclined] {
        struct Raw: Decodable { let reconcile_declined: [Failable<ReconcileDeclined>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.reconcile_declined?.compactMap(\.value) ?? []
    }

    func reconcileContext(today: CalendarDay) -> Reconcile.Context {
        Reconcile.Context(country: profile?.country, currency: profile?.currency ?? "EUR", rules: Array((profile?.merchantRules ?? [:]).keys),
                          declined: Set(reconcileDeclined.map { Reconcile.pairKey($0.receiptID, $0.bankID) }), today: today)
    }

    /// Every outcome right now, without writing.
    public func reconcileMatches(today: CalendarDay = .today()) -> [Reconcile.Match] {
        Reconcile.matches(receipts: Reconcile.receipts(in: self), banks: Reconcile.bankRows(in: self), reconcileContext(today: today))
    }

    /// The first "likely" pair, for the one-at-a-time Overview card.
    public func reconcileProposal(today: CalendarDay = .today()) -> ReconcileProposal? {
        let byID = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for m in reconcileMatches(today: today) where !m.linked {
            if let r = byID[m.receiptID], let b = byID[m.bankID] { return ReconcileProposal(receipt: r, bank: b) }
        }
        return nil
    }

    /// What the purchase sheet shows for one row: the receipt that a bank row was folded into, or the bank row a receipt absorbed.
    public enum Settlement: Equatable, Sendable { case receipt(bookedDate: String), bank(receiptMerchant: String) }
    public func settlement(of id: String) -> Settlement? {
        guard let t = transactions.first(where: { $0.id == id }) else { return nil }
        if let r = t.settledBy { return transactions.first { $0.id == r }.map { .bank(receiptMerchant: $0.merchant) } }
        return transactions.first { $0.settledBy == id }.map { .receipt(bookedDate: $0.bookedDate ?? $0.date) }
    }

    /// What `afterInsert` runs: every `linked` outcome applied (repeated until stable, so a second run changes
    /// nothing), plus a clean-up of links whose receipt was deleted. Likely pairs are NOT applied.
    public func applyingReconciliation(today: CalendarDay = .today()) throws -> JadeDB {
        var db = self
        let ids = Set(transactions.map(\.id))
        let orphans = Set(transactions.filter { $0.settledBy != nil && !ids.contains($0.settledBy!) }.map(\.id))
        if !orphans.isEmpty { db = try db.edit { o in Self.unlinkRows(&o, orphans, decline: false) } }
        for _ in 0..<20 {
            let linked = db.reconcileMatches(today: today).filter(\.linked)
            if linked.isEmpty { break }
            db = try db.linking(linked.map { ($0.receiptID, $0.bankID) })
        }
        return db
    }

    /// Bank row counted by the receipt: the bank row leaves every total, is never deleted.
    public func linking(_ pairs: [(receipt: String, bank: String)]) throws -> JadeDB {
        let by = Dictionary(pairs.map { ($0.bank, $0.receipt) }, uniquingKeysWith: { a, _ in a })
        return try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices { if let id = tx[i]["id"] as? String, let r = by[id] { tx[i]["excluded"] = true; tx[i]["settled_by"] = r } }
            o["transactions"] = tx
        }
    }

    /// Unlink bank rows (or every row a receipt settled): both fields clear, the pair is remembered as declined.
    public func unlinking(bankIDs: Set<String>) throws -> JadeDB { try edit { o in Self.unlinkRows(&o, bankIDs, decline: true) } }
    public func unlinking(receiptID: String) throws -> JadeDB {
        try unlinking(bankIDs: Set(transactions.filter { $0.settledBy == receiptID }.map(\.id)))
    }

    /// "No, they're different": never proposed again.
    public func decliningLink(receipt: String, bank: String) throws -> JadeDB {
        try edit { o in Self.addDeclined(&o, receipt, bank) }
    }

    static func unlinkRows(_ o: inout [String: Any], _ ids: Set<String>, decline: Bool) {
        var tx = table(o, "transactions")
        for i in tx.indices {
            guard let id = tx[i]["id"] as? String, ids.contains(id), let r = tx[i]["settled_by"] as? String else { continue }
            tx[i]["settled_by"] = nil; tx[i]["excluded"] = nil
            if decline { addDeclined(&o, r, id) }
        }
        o["transactions"] = tx
    }

    private static func addDeclined(_ o: inout [String: Any], _ r: String, _ b: String) {
        var d = table(o, "reconcile_declined")
        if !d.contains(where: { $0["receipt_id"] as? String == r && $0["bank_id"] as? String == b }) {
            d.append(["id": UUID().uuidString.lowercased(), "receipt_id": r, "bank_id": b])
        }
        o["reconcile_declined"] = d
    }

    private func edit(_ f: (inout [String: Any]) throws -> Void) throws -> JadeDB {
        try JadeDB(plaintext: try StoreWrite.apply(to: plaintext, f))
    }
}
