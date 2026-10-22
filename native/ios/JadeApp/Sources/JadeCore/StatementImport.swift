import Foundation

/// B4 — statement import. Ported from web/app.html (`redactPII`, `parseImportDate`,
/// `parseImportAmount`, `refreshImportPreview`, `confirmImport`, `handleStatementFiles`)
/// and checked against `import_vectors.json` (scratchpad/gen_import_vectors.mjs, which
/// runs the real JS over the fixtures of scratchpad/verify_redaction.mjs).
///
/// Three deliberate departures from the web, all bugs there:
/// - CSV is read as CSV (one delimiter, quotes honoured). The web splits on `,` AND `;`,
///   which cuts every Austrian amount "-23,90" in two.
/// - "2.600" is 2,600, not 2.6: a dot followed by exactly three digits and no comma is a
///   thousands separator (no currency has three decimals).
/// - A phone number may not run on into a following date or decimal (see rule 6).
public enum StatementImport {

    // MARK: - Redaction (`redactPII`) — the only thing between a statement and the server

    public struct Redacted: Equatable, Sendable {
        public let text: String
        public let counts: [String: Int]   // holder, email, iban, card, labelled, phone, id
        public var total: Int { counts.values.reduce(0, +) }
    }

    static let labels = #"IBAN|BIC|SWIFT(?:[ -]?code)?|Kontonummer|Konto-?Nr\.?|Kto\.?-?Nr\.?|BLZ|Bankleitzahl|Bank ?account|Account ?(?:number|no\.?|nr\.?)|Acct\.? ?no\.?|Sort ?code|Steuer-?(?:nummer|Nr\.?|ID)|USt-?IdNr\.?|UID-?Nr\.?|VAT ?(?:no\.?|number|ID)|Tax ?(?:ID|number)|Kundennummer|Kunden-?Nr\.?|Customer ?(?:number|no\.?|ID)|Karten-?(?:nummer|Nr\.?)|Card ?(?:number|no\.?)|Telefon|Tel\.?|Phone|Mobil(?:funk)?"#
    static let value = #"((?:[A-Za-z0-9./+-]*\d[A-Za-z0-9./+-]*)(?:[ -]+(?:[A-Za-z0-9./+-]*\d[A-Za-z0-9./+-]*))*)"#

    /// `rxEsc`: the same character set the web escapes.
    static func rxEsc(_ s: String) -> String {
        var out = ""
        for ch in s { if ".*+?^${}()|[]\\".contains(ch) { out.append("\\") }; out.append(ch) }
        return out
    }

    public static func redact(_ text: String, holder: String) -> Redacted {
        var s = text
        var c = ["holder": 0, "email": 0, "iban": 0, "card": 0, "labelled": 0, "phone": 0, "id": 0]
        // 1) the account holder, FULL name only, in either order
        let nm = holder.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if nm.count >= 5, let sp = nm.firstIndex(of: " "), sp > nm.startIndex {
            let parts = nm.split(separator: " ").map(String.init).filter { $0.count > 1 }.map(rxEsc)
            if parts.count >= 2 {
                for pat in [parts.joined(separator: #"[\s,]+"#), parts.reversed().joined(separator: #"[\s,]+"#)] {
                    s = replace(s, "(^|[^A-Za-z0-9])" + pat + "(?![A-Za-z0-9])", [.caseInsensitive]) { m in
                        c["holder"]! += 1; return m[1] + "[ACCOUNT HOLDER]" }
                }
            }
        }
        // 2) email
        s = replace(s, #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#) { _ in c["email"]! += 1; return "[EMAIL]" }
        // 3) IBAN, spaced or not, with the short tail for lengths that do not divide by four
        s = replace(s, #"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{3,4}){2,8}(?:\s?[A-Z0-9]{1,2})?\b"#) { _ in c["iban"]! += 1; return "[IBAN]" }
        // 4) card numbers, plain or masked; a run with no digit at all is left alone
        s = replace(s, #"\b[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}\b"#) { m in
            guard m[0].contains(where: \.isNumber) else { return nil }
            c["card"]! += 1; return "[CARD]" }
        // 5) anything behind a label naming it as an identifier
        s = replace(s, #"\b("# + labels + #")\s*[:.#]?\s*"# + value, [.caseInsensitive]) { m in
            c["labelled"]! += 1; return m[1] + ": [REDACTED]" }
        // 5b) BIC / SWIFT — all letters, so only its label finds it (case-sensitive, as in the web)
        s = replace(s, #"\b(BIC|SWIFT(?:[ -]?code)?)\s*[:.#]?\s*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)\b"#) { m in
            c["labelled"]! += 1; return m[1] + ": [REDACTED]" }
        // 6) international phone numbers; the separator is a literal space so it never crosses a line.
        // `(?![.,]\d)` is native-only: text pulled out of a PDF often joins two rows with a
        // space, and without it the number ran on into the next row's date ("[PHONE].2026").
        s = replace(s, #"(^|[^\d])(?:\+|00)\d{1,3}[ \-/().]{0,2}(?:\d[ \-/().]{0,2}){7,13}\d(?!\d)(?![.,]\d)"#) { m in
            c["phone"]! += 1; return m[1] + "[PHONE]" }
        // 7) any remaining run of nine or more digits; dates and decimals come through whole
        s = replace(s, #"(^|[^\d.,])(\d{9,})(?![\d.,])"#) { m in c["id"]! += 1; return m[1] + "[ID]" }
        return Redacted(text: s, counts: c)
    }

    /// JS `String.replace(/re/g, fn)`: non-overlapping matches, left to right. `fn` gets the
    /// match and its groups ("" for a group that did not take part) and returns the
    /// replacement, or nil to keep the match as it was.
    static func replace(_ s: String, _ pattern: String, _ options: NSRegularExpression.Options = [],
                        _ fn: ([String]) -> String?) -> String {
        let re = try! NSRegularExpression(pattern: pattern, options: options)
        let ns = s as NSString
        var out = "", last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += fn(groups) ?? groups[0]
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }

    /// The capture groups of the first match of `pattern` in `s`, or nil.
    static func firstGroups(_ pattern: String, in s: String) -> [String]? {
        let re = try! NSRegularExpression(pattern: pattern)
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }

    // MARK: - Cells (`parseImportDate`, `parseImportAmount`)

    /// Strict YYYY-MM-DD, day-first for European formats; nil when unsure (the row is skipped).
    public static func date(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        func ok(_ y: String, _ m: String, _ d: String) -> String? {
            guard var y = Int(y), let m = Int(m), let d = Int(d) else { return nil }
            if y < 100 { y += 2000 }
            guard (1990...2100).contains(y), (1...12).contains(m), (1...31).contains(d),
                  DateComponents(calendar: Calendar(identifier: .gregorian), year: y, month: m, day: d).isValidDate else { return nil }
            return CalendarDay(year: y, month: m, day: d).iso
        }
        func groups(_ p: String) -> [String]? {
            let re = try! NSRegularExpression(pattern: p)
            guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            return (1..<m.numberOfRanges).map { String(s[Range(m.range(at: $0), in: s)!]) }
        }
        if let g = groups(#"^(\d{4})-(\d{1,2})-(\d{1,2})"#) { return ok(g[0], g[1], g[2]) }
        if let g = groups(#"^(\d{1,2})[./](\d{1,2})[./](\d{2,4})$"#) { return ok(g[2], g[1], g[0]) }
        if let g = groups(#"^(\d{1,2})-(\d{1,2})-(\d{4})$"#) { return ok(g[2], g[1], g[0]) }
        // the web's `new Date(s)` fallback, for the English forms banks actually print
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["MMM d, yyyy", "MMMM d, yyyy", "d MMM yyyy", "d MMMM yyyy", "yyyy/MM/dd"] {
            f.dateFormat = fmt
            if let d = f.date(from: s) {
                let c = Calendar(identifier: .gregorian).dateComponents(in: f.timeZone, from: d)
                return ok(String(c.year!), String(c.month!), String(c.day!))
            }
        }
        return nil
    }

    /// 1.234,56 (EU) or 1,234.56 (US); nil when there is no number.
    public static func amount(_ raw: String) -> Double? {
        var x = raw.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == "," || $0 == "-") }
        guard !x.isEmpty else { return nil }
        let lc = x.lastIndex(of: ","), ld = x.lastIndex(of: ".")
        if let lc, let ld {
            x = lc > ld ? x.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                        : x.replacingOccurrences(of: ",", with: "")
        } else if lc != nil {
            x = x.range(of: #",\d{1,2}$"#, options: .regularExpression) != nil
                ? x.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                : x.replacingOccurrences(of: ",", with: "")
        } else if x.range(of: #"^-?\d{1,3}(\.\d{3})+$"#, options: .regularExpression) != nil {
            x = x.replacingOccurrences(of: ".", with: "")   // "2.600": thousands, not 2.6 (web bug)
        }
        return parseFloatPrefix(x)
    }

    /// JS `parseFloat`: the longest leading number, or nil.
    static func parseFloatPrefix(_ s: String) -> Double? {
        guard let r = s.range(of: #"^[+-]?(\d+\.?\d*|\.\d+)"#, options: .regularExpression) else { return nil }
        return Double(s[r])
    }

    // MARK: - CSV

    /// RFC 4180-ish: the delimiter (`;`, tab or `,`) is whichever the first line uses
    /// most outside quotes; quoted cells may hold delimiters, newlines and "" escapes.
    public static func csv(_ text: String) -> [[String]] {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        func count(_ d: Character) -> Int { var q = false, n = 0; for ch in firstLine { if ch == "\"" { q.toggle() } else if ch == d && !q { n += 1 } }; return n }
        let delim: Character = [";", "\t", ","].max { count($0) < count($1) } ?? ","
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false
        var it = Array(text).makeIterator(), pending: Character? = nil
        func endCell() { row.append(cell.trimmingCharacters(in: .whitespaces)); cell = "" }
        while let ch = pending ?? it.next() {
            pending = nil
            if quoted {
                if ch == "\"" {
                    if let nx = it.next() { if nx == "\"" { cell.append("\"") } else { quoted = false; pending = nx } } else { quoted = false }
                } else { cell.append(ch) }
            } else if ch == "\"" && cell.isEmpty { quoted = true }   // a quote mid-cell is just a character
            else if ch == delim { endCell() }
            else if ch.isNewline { endCell(); rows.append(row); row = [] }
            else { cell.append(ch) }
        }
        if !cell.isEmpty || !row.isEmpty { endCell(); rows.append(row) }
        return rows.filter { $0.contains { !$0.isEmpty } }
    }

    /// Bank CSVs are often Windows-1252 (Austrian exports especially); UTF-8 first.
    public static func decode(_ data: Data) -> String? {
        String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
    }

    // MARK: - Columns

    public struct Columns: Equatable, Sendable {
        public var date: Int, merchant: Int, amount: Int
        public init(date: Int, merchant: Int, amount: Int) { self.date = date; self.merchant = merchant; self.amount = amount }
    }

    /// A first guess at which column is which, from the rows below the header: the column
    /// that most often reads as a date, then as an amount, then the wordiest of the rest.
    /// The user can change all three before importing.
    public static func guessColumns(_ rows: [[String]]) -> Columns {
        let body = Array(rows.dropFirst().prefix(50))
        let width = rows.map(\.count).max() ?? 0
        func cell(_ r: [String], _ i: Int) -> String { i < r.count ? r[i] : "" }
        func score(_ i: Int, _ f: (String) -> Bool) -> Int { body.filter { f(cell($0, i)) }.count }
        let cols = Array(0..<width)
        let isDate: (String) -> Bool = { date($0) != nil }
        let d = cols.max { a, b in score(a, isDate) < score(b, isDate) } ?? 0
        let isAmount: (String) -> Bool = { date($0) == nil && amount($0) != nil && $0.range(of: #"[A-Za-z]{3,}"#, options: .regularExpression) == nil }
        let a = cols.filter { $0 != d }.max { x, y in score(x, isAmount) < score(y, isAmount) } ?? 0
        let letters: (Int) -> Int = { i in body.reduce(0) { $0 + cell($1, i).filter(\.isLetter).count } }
        let m = cols.filter { $0 != d && $0 != a }.max { x, y in letters(x) < letters(y) } ?? 0
        return Columns(date: d, merchant: m, amount: a)
    }

    // MARK: - Preview and commit (`refreshImportPreview`, `confirmImport`)

    public struct Row: Identifiable, Equatable, Sendable {
        public let id: Int
        public let date: String
        public let merchant: String
        public let amount: Double          // always positive
        public var category: String
        public let duplicate: Bool
        /// Money IN, and what it is (see `CreditKind`); nil for money out. A statement is
        /// imported whole, so a credit is filed — income, refund, paid back, own transfer or
        /// debt — never dropped, and never turned into an expense.
        public var credit: CreditKind?
        /// The phone could tell (a rule, a known word, a known shop). Unsure credits go in
        /// as undecided income for the AI (C3) to file.
        public var creditSure = false
        /// The user picked the kind here: remembered for this sender.
        public var creditByUser = false
        public var isCredit: Bool { credit != nil }
        public var included: Bool
    }

    public struct Preview: Equatable, Sendable {
        public var rows: [Row]
        public let unreadable: Int
        public var newCount: Int { rows.filter { !$0.duplicate }.count }
        public var duplicateCount: Int { rows.filter(\.duplicate).count }
        public var creditCount: Int { rows.filter { $0.isCredit && !$0.duplicate }.count }
    }

    /// `signsKnown`: the amounts carry their direction (minus out, plus in), as the
    /// statement reader's do. A CSV's signs are only trusted when the file has both — an
    /// all-positive export is a card statement listing purchases, not a list of income.
    public static func preview(_ rows: [[String]], columns c: Columns, hasHeader: Bool = true,
                               signsKnown: Bool = false, existing db: JadeDB) -> Preview {
        let body = hasHeader ? Array(rows.dropFirst()) : rows
        func cell(_ r: [String], _ i: Int) -> String { i < r.count ? r[i] : "" }
        let signed = body.compactMap { amount(cell($0, c.amount)) }
        let mixedSigns = signsKnown || (signed.contains { $0 < 0 } && signed.contains { $0 > 0 })
        let known = Set(db.transactions.filter { $0.amount > 0 }.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) })
        // a credit already in: an income row, or money back filed as a negative transaction
        let knownCredit = Set(db.incomes.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.label ?? "") }
                              + db.transactions.filter { $0.amount < 0 }.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) })
        let holder = db.holderName
        let classifier = BankSync.classifier(for: db)
        var seen = Set<String>(), out: [Row] = [], bad = 0
        for r in body {
            let merchant = cell(r, c.merchant).trimmingCharacters(in: .whitespaces)
            guard !merchant.isEmpty, let d = date(cell(r, c.date)), let v = amount(cell(r, c.amount)), v != 0 else { bad += 1; continue }
            let income = mixedSigns && v > 0
            let plain = Classifier.dupKey(date: d, amount: abs(v), merchant: merchant)
            let key = (income ? "in|" : "") + plain
            let dup = (income ? knownCredit.contains(plain) : known.contains(key)) || seen.contains(key)
            seen.insert(key)
            if income {
                let g = Credits.guess(name: merchant, amount: abs(v), date: d, db: db, holder: holder)
                out.append(Row(id: out.count, date: d, merchant: merchant, amount: abs(v), category: g.category ?? "",
                               duplicate: dup, credit: g.kind, creditSure: g.sure, included: !dup))
            } else {
                out.append(Row(id: out.count, date: d, merchant: merchant, amount: abs(v), category: classifier.classify(merchant),
                               duplicate: dup, included: !dup))
            }
        }
        return Preview(rows: out, unreadable: bad)
    }

    /// The ticked rows, written as `confirmImport` writes them: `source: "import"`, the
    /// profile's currency. Credits are filed by kind: money back as a negative row in its
    /// category, the rest as income rows (transfers and debts not counted; unsure ones left
    /// undecided for C3). Returns the store and how many landed.
    public static func commit(_ p: Preview, into db: JadeDB) throws -> (db: JadeDB, count: Int) {
        let picked = p.rows.filter(\.included)
        let cur = db.profile?.currency
        var tx: [NewTransaction] = [], inc: [NewIncome] = []
        for r in picked {
            let name = String(r.merchant.prefix(80))
            switch r.credit {
            case nil:
                tx.append(NewTransaction(date: r.date, merchant: name, amount: r.amount, category: r.category, source: "import", currency: cur))
            case let k? where k.isMoneyBack:
                tx.append(NewTransaction(date: r.date, merchant: name, amount: -r.amount, category: r.category.isEmpty ? "other" : r.category,
                                         source: "import", currency: cur, kind: k.rawValue))
            case let k?:
                inc.append(NewIncome(date: r.date, label: name, amount: r.amount, currency: cur,
                                     excluded: k.isExcluded ? true : nil, kind: r.creditSure ? k.rawValue : nil))
            }
        }
        var next = try db.inserting(transactions: tx, incomes: inc, userID: nil)
        let chosen = picked.filter(\.creditByUser).compactMap { r in r.credit.map { (Corrections.key(r.merchant), $0) } }
        if !chosen.isEmpty { next = try next.rememberingCredits(Dictionary(chosen, uniquingKeysWith: { _, b in b })) }
        return (try next.applyingExcludeRules(), picked.count)
    }

    // MARK: - The AI path (`handleStatementFiles` → `parse-statement`)

    /// Pack redacted statements into as few requests as possible (~40k characters each,
    /// at most 4), as the web does; nil when there is too much for one import.
    public static func batches(_ texts: [String]) -> [String]? {
        var out: [String] = [], cur = ""
        for t in texts {
            if !cur.isEmpty && cur.count + t.count > 40_000 { out.append(cur); cur = "" }
            cur += (cur.isEmpty ? "" : "\n\n----- NEXT STATEMENT -----\n\n") + t
        }
        if !cur.isEmpty { out.append(cur) }
        return out.count > 4 ? nil : out.map { String($0.prefix(45_000)) }
    }

    /// The parsed statement as mapper rows (Date / Merchant / Amount), signed: minus out,
    /// plus in — preview with `signsKnown: true`. Money in is kept; it is the income.
    public static func rows(fromParsed data: Data) throws -> [[String]] {
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        struct Resp: Decodable {
            struct T: Decodable { let date: String?; let merchant: String?; let amount: Double?; let direction: String? }
            let transactions: [T]?; let error: String?
        }
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        guard let r = try? JSONDecoder().decode(Resp.self, from: data) else { throw CloudError.decoding("The statement reader sent back something unreadable") }
        if let e = r.error { throw CloudError.server(e) }
        let tx = (r.transactions ?? []).filter { ($0.amount ?? 0) != 0 }
        guard !tx.isEmpty else { throw CloudError.server("No transactions found in the selected statements") }
        return [["Date", "Merchant", "Amount"]] + tx.map {
            [$0.date ?? CalendarDay.today().iso, String(($0.merchant ?? "").prefix(80)), String(abs($0.amount!) * ($0.direction == "in" ? 1 : -1))]
        }
    }

    public static func parse(texts: [String], country: String?, client: CloudClient) async throws -> [[String]] {
        guard let b = batches(texts) else { throw CloudError.server("Too many pages for one import. Try fewer files at a time.") }
        var body: [String: Any] = ["texts": b]
        body["country"] = country.map { code in Onboarding.countries.first { $0.code == code }?.name ?? code }
        return try rows(fromParsed: try await client.invoke("parse-statement", body: body))
    }
}
