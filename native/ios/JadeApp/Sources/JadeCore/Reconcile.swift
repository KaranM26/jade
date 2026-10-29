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
        public let scanned: String?            // the day it was saved (created_at): a late scan of an old receipt still gets its 10 days
        public init(id: String, date: String, total: Double, merchant: String, currency: String, scanned: String? = nil) {
            self.id = id; self.date = date; self.total = total; self.merchant = merchant; self.currency = currency; self.scanned = scanned
        }
    }

    public struct Match: Equatable, Sendable {
        public let receiptID: String
        public let bankID: String
        public let linked: Bool                // true: all six rules hold; false: ask ("likely")
        /// A bank-sync row and a statement-import row of the same payment: `receiptID` is the surviving bank row, `bankID` the import copy.
        public var twin = false
    }

    enum Fit { case strong, weak }

    // MARK: candidates

    /// One receipt per purchase: a plain ocr row is its own (id = the row id); rows sharing a `receipt_id` are ONE receipt
    /// whose id is that `receipt_id` and whose total is the sum of the rows — moving a line can delete any single row, the
    /// purchase id survives, so `settled_by` points at it.
    public static func receipts(in db: JadeDB) -> [Receipt] {
        var taken = Set(db.transactions.compactMap(\.settledBy))
        for t in db.transactions { if let g = t.receiptID, taken.contains(t.id) { taken.insert(g) } }   // a link made to one row of it
        let made = db.createdDays
        return db.receiptHeads.filter { $0.amount > 0 && $0.excluded != true && !taken.contains($0.id) }
            .map { Receipt(id: $0.id, date: $0.date, total: $0.amount, merchant: $0.merchant, currency: $0.currency ?? db.profile?.currency ?? "EUR", scanned: made[$0.id]) }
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

    static let confusable: Set<String> = ["17", "71", "38", "83", "49", "94", "56", "65", "08", "80"]

    /// An OCR slip: the same day in the neighbouring month, or one day-digit OCR mixes up (1/7, 3/8, 4/9, 5/6, 0/8), within 40 days.
    static func misread(_ r: CalendarDay, _ b: CalendarDay) -> Bool {
        guard r.serial != b.serial, abs(r.serial - b.serial) <= 40 else { return false }
        if r.day == b.day && abs((r.year * 12 + r.month) - (b.year * 12 + b.month)) == 1 { return true }
        guard r.year == b.year, r.month == b.month else { return false }
        let x = String(format: "%02d", r.day), y = String(format: "%02d", b.day)
        let (x0, x1, y0, y1) = (x.first!, x.last!, y.first!, y.last!)
        return (x0 == y0 && confusable.contains("\(x1)\(y1)")) || (x1 == y1 && confusable.contains("\(x0)\(y0)"))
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
    /// Business-type and filler words: a shared "cafe" or "apotheke" says nothing about WHICH shop.
    static let generic: Set<String> = ["cafe", "café", "kaffee", "restaurant", "gasthaus", "gasthof", "wirtshaus", "beisl", "heuriger", "hotel", "pizzeria",
        "imbiss", "pub", "bäckerei", "baeckerei", "konditorei", "fleischerei", "metzgerei", "apotheke", "drogerie", "tankstelle", "supermarkt",
        "markt", "shop", "store", "kiosk", "trafik", "tabak", "friseur", "frisör", "salon", "praxis", "ordination", "parkhaus", "parking", "garage",
        "autohaus", "buchhandlung", "blumen", "reinigung", "zum", "zur", "der", "die", "das", "und", "the", "and", "bar"]
    /// AT district capitals and the 80 largest DE cities (both spellings of the umlauts): a shared town is not a shared shop.
    static let towns: Set<String> = ["amstetten", "baden", "bludenz", "braunau", "bregenz", "bruck", "deutschlandsberg", "dornbirn", "eisenstadt", "feldbach",
        "feldkirch", "feldkirchen", "freistadt", "gaenserndorf", "gänserndorf", "gmünd", "gmuend", "gmunden", "grieskirchen", "güssing", "guessing", "hallein",
        "hartberg", "hermagor", "hollabrunn", "horn", "imst", "jennersdorf", "kitzbühel", "kitzbuehel", "korneuburg", "krems", "kufstein", "landeck", "leibnitz",
        "leoben", "lienz", "liezen", "lilienfeld", "mattersburg", "melk", "mistelbach", "mödling", "moedling", "murau", "murtal", "neunkirchen", "neusiedl",
        "oberpullendorf", "oberwart", "perg", "pölten", "poelten", "reutte", "ried", "rohrbach", "scheibbs", "schärding", "schaerding", "schwaz", "spittal",
        "steyr", "stockerau", "tamsweg", "tulln", "urfahr", "vöcklabruck", "voecklabruck", "voitsberg", "waidhofen", "weiz", "wels", "wolfsberg", "zell",
        "zwettl", "neustadt", "eferding", "knittelfeld", "judenburg", "vienna", "sankt",
        "dortmund", "essen", "bremen", "hannover", "nürnberg", "nuernberg", "duisburg", "bochum", "wuppertal", "bielefeld", "bonn", "münster", "muenster",
        "karlsruhe", "mannheim", "augsburg", "wiesbaden", "gelsenkirchen", "mönchengladbach", "moenchengladbach", "braunschweig", "chemnitz", "kiel", "aachen",
        "halle", "magdeburg", "freiburg", "krefeld", "lübeck", "luebeck", "oberhausen", "erfurt", "mainz", "rostock", "kassel", "hagen", "hamm", "saarbrücken",
        "saarbruecken", "mülheim", "muelheim", "potsdam", "ludwigshafen", "oldenburg", "leverkusen", "osnabrück", "osnabrueck", "solingen", "heidelberg", "herne",
        "neuss", "darmstadt", "paderborn", "regensburg", "ingolstadt", "würzburg", "wuerzburg", "fürth", "fuerth", "wolfsburg", "offenbach", "ulm", "heilbronn",
        "pforzheim", "göttingen", "goettingen", "bottrop", "trier", "recklinghausen", "reutlingen", "bremerhaven", "koblenz", "bergisch", "jena", "remscheid",
        "erlangen", "moers", "siegen", "hildesheim", "salzgitter"]
    static let processors: Set<String> = ["sumup", "zettle", "izettle", "square", "paypal", "stripe", "klarna", "adyen"]

    static func tokens(_ m: String) -> [String] { m.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) }

    /// "SUMUP *CAFE", "SQ *ROASTERS", "PAYPAL *SHOP": the bank names the processor, not the shop.
    static func hasProcessor(_ m: String) -> Bool {
        let l = m.lowercased()
        return l.contains("sq *") || l.contains("sq*") || tokens(m).contains { processors.contains($0) }
    }

    /// Words of >= 4 letters, minus the stoplist (place names, card boilerplate) and processors.
    static func words(_ m: String) -> Set<String> {
        Set(tokens(m).filter { $0.count >= 4 && !stoplist.contains($0) && !generic.contains($0) && !towns.contains($0) && !processors.contains($0) })
    }

    /// The longest user rule key found in this merchant: two rows resolving to the same rule are the same shop.
    static func ruleKey(_ m: String, rules: [String]) -> String? {
        let l = m.lowercased(), c = Classifier.cleanMerchant(m)
        return rules.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.first { Classifier.keywordMatch(c, $0) || Classifier.keywordMatch(l, $0) }
    }

    /// DISTINCTIVE fit only: a shared word that is not generic, not a town and not common in this store (`common`: in >= 3
    /// distinct merchants). Anything weaker is "likely" at best.
    static func merchantFit(_ a: String, _ b: String, rules: [String], common: Set<String> = []) -> Bool {
        if hasProcessor(a) || hasProcessor(b) { return false }
        if !words(a).subtracting(common).isDisjoint(with: words(b).subtracting(common)) { return true }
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
        public var common: Set<String>
        public init(country: String? = nil, currency: String = "EUR", rules: [String] = [], declined: Set<String> = [], today: CalendarDay, common: Set<String> = []) {
            self.country = country; self.currency = currency; self.rules = rules; self.declined = declined; self.today = today; self.common = common
        }
    }

    static func pairKey(_ r: String, _ b: String) -> String { r + "|" + b }

    static func fit(_ r: Receipt, _ b: Transaction, _ cx: Context) -> (fit: Fit, dist: Int)? {
        guard !cx.declined.contains(pairKey(r.id, b.id)) else { return nil }
        let a = amountFit(r, b, profileCurrency: cx.currency)
        guard a.ok else { return nil }
        let m = merchantFit(r.merchant, b.merchant, rules: cx.rules, common: cx.common)
        guard let d = dateFit(r, b, country: cx.country) else {
            // the date fails but the cent and the shop fit: an OCR slip is asked about, never linked
            if a.exact, m, let rd = CalendarDay(iso: r.date), let bd = CalendarDay(iso: b.txDate ?? b.bookedDate ?? b.date), misread(rd, bd) { return (.weak, 99) }
            return nil
        }
        return (a.exact && m ? .strong : .weak, d)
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
        let rs = all.filter { r in
            guard let d = CalendarDay(iso: r.date) else { return false }
            let anchor = max(d.serial, r.scanned.flatMap { CalendarDay(iso: $0) }?.serial ?? d.serial)   // a late scan gets its 10 days from the scan
            return cx.today.serial - anchor <= windowDays
        }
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

    // MARK: bank sync <-> statement import of the same payment

    public static let twinDays = 3

    static func rowDate(_ t: Transaction) -> CalendarDay? { CalendarDay(iso: t.bookedDate ?? t.date) }
    static func sameCur(_ a: Transaction, _ b: Transaction, _ cx: Context) -> Bool { (a.currency ?? cx.currency).uppercased() == (b.currency ?? cx.currency).uppercased() }

    /// Survivors are bank rows (they carry the external_id); the import copy is folded into them.
    static func twinFit(_ bank: Transaction, _ imp: Transaction, _ cx: Context) -> Int? {
        guard cents(bank.amount) == cents(imp.amount), sameCur(bank, imp, cx), !cx.declined.contains(pairKey(bank.id, imp.id)),
              let bd = rowDate(bank), let id = rowDate(imp), abs(bd.serial - id.serial) <= twinDays,
              merchantFit(bank.merchant, imp.merchant, rules: cx.rules, common: cx.common) else { return nil }
        return abs(bd.serial - id.serial)
    }

    public static func twins(survivors: [Transaction], imports: [Transaction], _ cx: Context) -> [Match] {
        var byCents: [Int: [Transaction]] = [:]
        for b in survivors { byCents[cents(b.amount), default: []].append(b) }
        var out: [Match] = []
        for i in imports.sorted(by: { ($0.date, $0.id) < ($1.date, $1.id) }) {
            let c = (byCents[cents(i.amount)] ?? []).compactMap { b in twinFit(b, i, cx).map { (b, $0) } }
            guard !c.isEmpty else { continue }
            if let b = closest(c) {
                let rival = imports.compactMap { i2 in twinFit(b, i2, cx).map { (i2.id, $0) } }
                out.append(Match(receiptID: b.id, bankID: i.id, linked: closest(rival) == i.id, twin: true))
            } else {
                let m = c.map { $0.1 }.min()!
                out.append(Match(receiptID: c.filter { $0.1 == m }.map { $0.0.id }.sorted()[0], bankID: i.id, linked: false, twin: true))
            }
        }
        return out
    }

    /// The statement-import preview's "already in" test: this row is a bank-synced payment under another wording.
    public struct TwinIndex {
        let byCents: [Int: [Transaction]], cx: Context
        public init(_ db: JadeDB) {
            byCents = Dictionary(grouping: db.transactions.filter { $0.source == "bank" && $0.amount > 0 && $0.kind == nil }, by: { cents($0.amount) })
            cx = db.reconcileContext(today: .today())
        }
        public func contains(date: String, amount: Double, merchant: String, currency: String?) -> Bool {
            let probe = Transaction(id: "", date: date, amount: amount, category: "", merchant: merchant, source: "import", currency: currency ?? cx.currency)
            return (byCents[cents(amount)] ?? []).contains { twinFit($0, probe, cx) != nil }
        }
    }
}

public struct ReconcileDeclined: Codable, Sendable, Equatable {
    public var id: String
    public var receiptID: String
    public var bankID: String
    enum CodingKeys: String, CodingKey { case id, receiptID = "receipt_id", bankID = "bank_id" }
}

/// What the Overview card asks about: two rows that look like one purchase (`twin`: bank sync + statement import of one payment;
/// then `receipt` is the bank row and `bank` the import copy).
public struct ReconcileProposal: Sendable, Equatable {
    public let receipt: Transaction
    public let bank: Transaction
    public var twin = false
}

extension JadeDB {
    var reconcileDeclined: [ReconcileDeclined] {
        struct Raw: Decodable { let reconcile_declined: [Failable<ReconcileDeclined>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.reconcile_declined?.compactMap(\.value) ?? []
    }

    /// Every scanned receipt as one row: a plain ocr row as it is; a split purchase as its first row with `id` = the
    /// `receipt_id`, `amount` = the purchase total, excluded only when every part is.
    var receiptHeads: [Transaction] {
        Purchases.collapse(transactions.filter { $0.source == "ocr" && $0.kind == nil }).map { r in
            var t = r.tx
            if let g = t.receiptID { t.id = g }
            return t
        }
    }

    /// A receipt by the id `settled_by` holds: a row id, or a purchase's `receipt_id`.
    func receiptHead(_ id: String) -> Transaction? { receiptHeads.first { $0.id == id } }

    /// Row id -> the day it was saved (`created_at`), for the scan-date window. A purchase's `receipt_id` maps to its first row's day.
    var createdDays: [String: String] {
        struct Row: Decodable { let id: String?; let created_at: String? }
        struct Raw: Decodable { let transactions: [Failable<Row>]? }
        let rows = (try? JSONDecoder().decode(Raw.self, from: plaintext))?.transactions?.compactMap(\.value) ?? []
        var out = Dictionary(rows.compactMap { r in r.id.flatMap { id in r.created_at.map { (id, String($0.prefix(10))) } } }, uniquingKeysWith: { a, _ in a })
        for t in transactions { if let g = t.receiptID, out[g] == nil, let d = out[t.id] { out[g] = d } }
        return out
    }

    func reconcileContext(today: CalendarDay) -> Reconcile.Context {
        // a word in >= 3 distinct merchants of this store names no shop in particular (a merchant = its distinctive words, so
        // "BILLA DANKT 1234 WIEN" and "Billa" are one)
        var seen = Set<[String]>(), count: [String: Int] = [:]
        for t in transactions {
            let w = Reconcile.words(t.merchant).sorted()
            if !w.isEmpty, seen.insert(w).inserted { for x in w { count[x, default: 0] += 1 } }
        }
        return Reconcile.Context(country: profile?.country, currency: profile?.currency ?? "EUR", rules: Array((profile?.merchantRules ?? [:]).keys),
                                 declined: Set(reconcileDeclined.map { Reconcile.pairKey($0.receiptID, $0.bankID) }), today: today,
                                 common: Set(count.filter { $0.value >= 3 }.keys))
    }

    func twinMatches(_ cx: Reconcile.Context) -> [Reconcile.Match] {
        // a bank row folded into a receipt (excluded + settled) is still the payment an import copy duplicates
        let taken = Set(transactions.filter { $0.source == "import" }.compactMap(\.settledBy))
        let survivors = transactions.filter { $0.source == "bank" && $0.amount > 0 && $0.kind == nil && ($0.excluded != true || $0.settledBy != nil) && !taken.contains($0.id) }
        let imports = transactions.filter { $0.source == "import" && $0.amount > 0 && $0.kind == nil && $0.excluded != true && $0.settledBy == nil }
        return Reconcile.twins(survivors: survivors, imports: imports, cx)
    }

    /// Every outcome right now, without writing (twins first, then receipts).
    public func reconcileMatches(today: CalendarDay = .today()) -> [Reconcile.Match] {
        let cx = reconcileContext(today: today)
        return twinMatches(cx) + Reconcile.matches(receipts: Reconcile.receipts(in: self), banks: Reconcile.bankRows(in: self), cx)
    }

    /// The first "likely" pair, for the one-at-a-time Overview card.
    public func reconcileProposal(today: CalendarDay = .today()) -> ReconcileProposal? {
        let byID = Dictionary((transactions + receiptHeads).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for m in reconcileMatches(today: today) where !m.linked {
            if let r = byID[m.receiptID], let b = byID[m.bankID] { return ReconcileProposal(receipt: r, bank: b, twin: m.twin) }
        }
        return nil
    }

    /// What the purchase sheet shows for one row: the receipt that a bank row was folded into, or the bank row a receipt absorbed;
    /// for a bank/statement twin, which copy this is.
    public enum Settlement: Equatable, Sendable { case receipt(bookedDate: String), bank(receiptMerchant: String), copyOfBank, alsoImported }
    public func settlement(of id: String) -> Settlement? {
        guard let t = transactions.first(where: { $0.id == id }) ?? receiptHead(id) else { return nil }
        if let r = t.settledBy, let target = transactions.first(where: { $0.id == r }) ?? receiptHead(r) {
            return target.source == "ocr" ? .bank(receiptMerchant: target.merchant) : .copyOfBank
        }
        let mine = Set([id, t.receiptID].compactMap { $0 })   // a part of a split purchase answers for the purchase
        guard let by = transactions.first(where: { $0.settledBy.map(mine.contains) == true }) else { return nil }
        return by.source == "import" ? .alsoImported : .receipt(bookedDate: by.bookedDate ?? by.date)
    }

    /// What `afterInsert` runs: bank/statement twins folded, then every `linked` receipt outcome applied (repeated until stable,
    /// so a second run changes nothing), plus a clean-up of links whose target was deleted. Likely pairs are NOT applied.
    public func applyingReconciliation(today: CalendarDay = .today()) throws -> JadeDB {
        var db = self
        let ids = Set(transactions.map(\.id) + transactions.compactMap(\.receiptID))
        let orphans = Set(transactions.filter { $0.settledBy != nil && !ids.contains($0.settledBy!) }.map(\.id))
        if !orphans.isEmpty { db = try db.edit { o in Self.unlinkRows(&o, orphans, decline: false) } }
        for _ in 0..<20 {
            let cx = db.reconcileContext(today: today)
            var linked = db.twinMatches(cx).filter(\.linked)
            if linked.isEmpty { linked = Reconcile.matches(receipts: Reconcile.receipts(in: db), banks: Reconcile.bankRows(in: db), cx).filter(\.linked) }
            if linked.isEmpty { break }
            db = try db.linking(linked.map { ($0.receiptID, $0.bankID) })
        }
        return db
    }

    /// The second row is counted by the first: it leaves every total, is never deleted. Re-checked at the moment of the tap
    /// (a card can sit on Overview for days): both rows still there, still unlinked, not excluded by the user, amounts still equal.
    public func linking(_ pairs: [(receipt: String, bank: String)]) throws -> JadeDB {
        let byID = Dictionary((transactions + receiptHeads).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let cx = reconcileContext(today: .today())
        var by: [String: String] = [:], used = Set<String>()
        for (rid, bid) in pairs {
            guard let r = byID[rid], let b = byID[bid], by[bid] == nil, b.settledBy == nil, b.excluded != true, b.amount > 0, b.kind == nil,
                  r.amount > 0, r.kind == nil, r.id != b.id else { continue }
            if r.source == "ocr" {
                guard r.excluded != true, r.settledBy == nil, !used.contains(rid), !transactions.contains(where: { $0.settledBy == rid }) else { continue }
            } else {
                guard r.source == "bank", b.source == "import", r.excluded != true || r.settledBy != nil else { continue }
            }
            let fit = Reconcile.amountFit(Reconcile.Receipt(id: r.id, date: r.date, total: r.amount, merchant: r.merchant, currency: r.currency ?? cx.currency), b, profileCurrency: cx.currency)
            guard fit.ok else { continue }
            by[bid] = rid; used.insert(rid)
        }
        guard !by.isEmpty else { return self }
        return try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices { if let id = tx[i]["id"] as? String, let r = by[id] { tx[i]["excluded"] = true; tx[i]["settled_by"] = r } }
            o["transactions"] = tx
        }
    }

    /// Unlink bank rows (or every row a receipt settled): both fields clear, the pair is remembered as declined.
    public func unlinking(bankIDs: Set<String>) throws -> JadeDB { try edit { o in Self.unlinkRows(&o, bankIDs, decline: true) } }
    public func unlinking(receiptID: String) throws -> JadeDB {
        // a purchase id, or any of its rows (the purchase is what the bank row settled)
        var mine = Set(transactions.filter { $0.id == receiptID || $0.receiptID == receiptID }.compactMap(\.receiptID) + [receiptID])
        mine.formUnion(transactions.filter { mine.contains($0.receiptID ?? "") }.map(\.id))
        return try unlinking(bankIDs: Set(transactions.filter { $0.settledBy.map(mine.contains) == true }.map(\.id)))
    }

    /// The purchase sheet's "Link to a bank payment": money-out bank/statement rows not yet counted by anything, within
    /// 7 days of the receipt, nearest amount first, then nearest date. Any amount — this is the by-hand path for what the
    /// automatic one never links (a tip at the terminal, cash-back, part cash).
    public func bankCandidates(forReceipt id: String, limit: Int = 5) -> [Transaction] {
        guard let r = receiptHead(id), let rd = CalendarDay(iso: r.date) else { return [] }
        func gap(_ b: Transaction) -> Int { CalendarDay(iso: b.txDate ?? b.date).map { abs($0.serial - rd.serial) } ?? 99 }
        return Reconcile.bankRows(in: self).filter { gap($0) <= Reconcile.maxCalendarDays }
            .sorted { (abs($0.amount - r.amount), gap($0), $0.id) < (abs($1.amount - r.amount), gap($1), $1.id) }
            .prefix(limit).map { $0 }
    }

    /// Links by hand, whatever the amounts: the bank row leaves every total as an automatic link does. When the bank took
    /// MORE than the receipt says (a tip, cash-back), the difference stays counted as a `cash` row on the receipt's day,
    /// tied to the bank row (`link_diff`) so Unlink removes it. Less (part cash, a voucher): the receipt already counts it all.
    public func linkingByHand(receipt id: String, bank bankID: String) throws -> JadeDB {
        guard let r = receiptHead(id), let b = Reconcile.bankRows(in: self).first(where: { $0.id == bankID }),
              !transactions.contains(where: { $0.settledBy == id }) else { return self }
        let cur = profile?.currency ?? "EUR"
        guard (b.currency ?? cur).uppercased() == (r.currency ?? cur).uppercased() else { return self }
        let diff = Reconcile.cents(b.amount) - Reconcile.cents(r.amount)
        return try edit { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where tx[i]["id"] as? String == bankID { tx[i]["excluded"] = true; tx[i]["settled_by"] = id }
            if diff > 0 {
                var d: [String: Any] = ["id": UUID().uuidString.lowercased(), "date": r.date, "amount": Double(diff) / 100, "category": "cash",
                                        "merchant": r.merchant, "source": "manual", "link_diff": bankID]
                if let c = r.currency { d["currency"] = c }
                tx.append(d)
            }
            o["transactions"] = tx
        }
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
        o["transactions"] = tx.filter { ($0["link_diff"] as? String).map { !ids.contains($0) } ?? true }   // a by-hand link's difference row goes with it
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
