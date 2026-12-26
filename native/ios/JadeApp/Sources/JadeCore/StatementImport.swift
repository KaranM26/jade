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
        s = replace(s, #"\b[A-Z]{2}\d{2}(?:[ \t]?[A-Z0-9]{3,4}){2,8}(?:[ \t]?[A-Z0-9]{1,2})?\b"#) { _ in c["iban"]! += 1; return "[IBAN]" }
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
        // a time of day after the date ("05.01.2026 14:22") is ignored
        let time = #"(?:[ T,]+\d{1,2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:\s?[AaPp][Mm])?)?$"#
        if let g = groups(#"^(\d{1,2})[./](\d{1,2})[./](\d{2,4})"# + time) { return ok(g[2], g[1], g[0]) }
        if let g = groups(#"^(\d{1,2})-(\d{1,2})-(\d{4})"# + time) { return ok(g[2], g[1], g[0]) }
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
    /// Also negative: "(12,40)", "12,40-" and "−12,40" (U+2212). Currency text and symbols,
    /// spaces of any width and apostrophes ("1'234.50") fall away as they always did.
    public static func amount(_ raw: String) -> Double? {
        let t = raw.replacingOccurrences(of: "\u{2212}", with: "-")
        let core = t.filter { $0.isASCII && ($0.isNumber || ".,-()".contains($0)) }
        let neg = (core.count > 2 && core.hasPrefix("(") && core.hasSuffix(")")) || (core.hasSuffix("-") && !core.hasPrefix("-"))
        var x = t.filter { $0.isASCII && ($0.isNumber || $0 == "." || $0 == "," || $0 == "-") }
        if neg { x = "-" + x.replacingOccurrences(of: "-", with: "") }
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
        let delim = delimiter(text)
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false, formula = false   // formula: Excel's ="05.10.2026"
        var it = Array(text).makeIterator(), pending: Character? = nil
        func endCell() { if formula { cell.removeFirst(); formula = false }; row.append(cell.trimmingCharacters(in: .whitespaces)); cell = "" }
        while let ch = pending ?? it.next() {
            pending = nil
            if quoted {
                if ch == "\"" {
                    if let nx = it.next() { if nx == "\"" { cell.append("\"") } else { quoted = false; pending = nx } } else { quoted = false }
                } else { cell.append(ch) }
            } else if ch == "\"" && (cell.isEmpty || cell == "=") { formula = cell == "="; quoted = true }   // a quote mid-cell is just a character
            else if ch == delim { endCell() }
            else if ch.isNewline { endCell(); rows.append(row); row = [] }
            else { cell.append(ch) }
        }
        if !cell.isEmpty || !row.isEmpty { endCell(); rows.append(row) }
        return rows.filter { $0.contains { !$0.isEmpty } }
    }

    /// The delimiter: the one that splits a line among the first 30 into a header row (so a
    /// bank's preamble cannot throw it), else whichever the first line uses most outside quotes.
    static func delimiter(_ text: String) -> Character {
        let lines = text.split(whereSeparator: \.isNewline).prefix(30).map(String.init)
        func split(_ line: String, _ d: Character) -> [String] {
            var q = false, cells = [""]
            for ch in line { if ch == "\"" { q.toggle() } else if ch == d && !q { cells.append("") } else { cells[cells.count - 1].append(ch) } }
            return cells
        }
        var best: (hits: Int, d: Character)? = nil
        for line in lines { for d in [";", "\t", ","] as [Character] { let h = headerHits(split(line, d)); if h > (best?.hits ?? 1) { best = (h, d) } } }
        if let best { return best.d }
        let first = lines.first ?? ""
        func count(_ d: Character) -> Int { var q = false, n = 0; for ch in first { if ch == "\"" { q.toggle() } else if ch == d && !q { n += 1 } }; return n }
        return [";", "\t", ","].max { count($0) < count($1) } ?? ","
    }

    /// Bank CSVs are often Windows-1252 (Austrian exports especially); UTF-8 first. A UTF-8
    /// byte-order mark is dropped (it would glue itself to the first header).
    public static func decode(_ data: Data) -> String? {
        guard let s = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else { return nil }
        return s.hasPrefix("\u{FEFF}") ? String(s.dropFirst()) : s
    }

    // MARK: - Columns

    public struct Columns: Equatable, Sendable {
        public var date: Int, merchant: Int
        /// The signed amount; nil when the file has Money out / Money in instead.
        public var amount: Int?
        public var moneyOut: Int?, moneyIn: Int?
        /// A column of S/H, Soll/Haben, DR/CR… that says which way an unsigned amount goes.
        public var sign: Int?
        public var category: Int?, currency: Int?, state: Int?
        /// The row holding the column names; the rows above it are a bank's preamble.
        public var header = 0
        /// True when the names in the header row, not the values, picked these columns.
        public var detected = false
        /// The amount column's header names its currency ("Betrag (USD)"): every row's, and a currency column is then ignored.
        public var amountCurrency: String? = nil
        public init(date: Int, merchant: Int, amount: Int?, moneyOut: Int? = nil, moneyIn: Int? = nil, sign: Int? = nil,
                    category: Int? = nil, currency: Int? = nil, state: Int? = nil, header: Int = 0, detected: Bool = false, amountCurrency: String? = nil) {
            self.date = date; self.merchant = merchant; self.amount = amount; self.moneyOut = moneyOut; self.moneyIn = moneyIn
            self.sign = sign; self.category = category; self.currency = currency; self.state = state
            self.header = header; self.detected = detected; self.amountCurrency = amountCurrency
        }
    }

    /// A first guess at which column is which, from the rows below the header: the column
    /// that most often reads as a date, then as an amount, then the wordiest of the rest.
    /// The user can change all three before importing.
    public static func guessColumns(_ rows: [[String]]) -> Columns { guess(Array(rows.dropFirst().prefix(50)), width: rows.map(\.count).max() ?? 0) }

    /// `taken`: columns the header already gave a role; `never`: never an amount (balance, fee…).
    /// `need`: the roles still to guess.
    static func guess(_ body: [[String]], width: Int, taken: Set<Int> = [], never: Set<Int> = [],
                      need: Set<String> = ["date", "amount", "merchant"]) -> Columns {
        func cell(_ r: [String], _ i: Int) -> String { i < r.count ? r[i] : "" }
        func score(_ i: Int, _ f: (String) -> Bool) -> Int { body.filter { f(cell($0, i)) }.count }
        let cols = Array(0..<width)
        var used = taken
        let isDate: (String) -> Bool = { date($0) != nil }
        var d: Int? = nil, a: Int? = nil, m = 0
        if need.contains("date") { let x = cols.filter { !used.contains($0) }.max { a, b in score(a, isDate) < score(b, isDate) } ?? 0; d = x; used.insert(x) }
        let isAmount: (String) -> Bool = { date($0) == nil && amount($0) != nil && $0.range(of: #"[A-Za-z]{3,}"#, options: .regularExpression) == nil }
        if need.contains("amount") { let x = cols.filter { $0 != d && !used.contains($0) && !never.contains($0) }.max { x, y in score(x, isAmount) < score(y, isAmount) } ?? 0; a = x; used.insert(x) }
        let letters: (Int) -> Int = { i in body.reduce(0) { $0 + cell($1, i).filter(\.isLetter).count } }
        if need.contains("merchant") { m = cols.filter { $0 != d && $0 != a && !used.contains($0) }.max { x, y in letters(x) < letters(y) } ?? 0 }
        return Columns(date: d ?? 0, merchant: m, amount: a)
    }

    // MARK: header detection

    /// lowercase, quotes and BOM off, ä→ae ö→oe ü→ue ß→ss, spaces collapsed, a trailing
    /// "(eur)" / "in eur" / "eur" dropped.
    static func headerName(_ raw: String) -> String {
        var s = raw.replacingOccurrences(of: "\u{FEFF}", with: "").lowercased()
            .replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "ß", with: "ss")
        s = s.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: "\"'` "))
        let t = s.replacingOccurrences(of: #"\s*(\(\s*eur\s*\)|\bin eur|\beur)$"#, with: "", options: .regularExpression)
        return t.isEmpty ? s : t
    }

    static let dateNames = ["buchungsdatum", "buchungstag", "buchung", "datum", "date", "transaction date", "started date", "completed date", "booking date"]
    static let dateLast = ["valutadatum", "valuta", "wertstellung", "value date"]
    static let amountNames = ["betrag", "amount", "umsatz", "amount (eur)", "betrag (eur)"]
    static let outNames = ["soll", "ausgang", "belastung", "abbuchung", "outflow", "debit", "withdrawal", "money out", "ausgaben"]
    static let inNames = ["haben", "eingang", "gutschrift", "inflow", "credit", "deposit", "money in", "einnahmen"]
    static let signNames = ["soll/haben", "s/h", "sh", "debit/credit", "dr/cr", "cr/dr", "cdtdbtind", "credit/debit indicator", "soll/haben-kennzeichen", "kennzeichen"]
    static let merchantNames = ["auftraggeber/empfaenger", "empfaenger/auftraggeber", "beguenstigter/zahlungspflichtiger", "zahlungsempfaenger", "empfaenger",
                                "auftraggeber", "partnername", "partner name", "name", "payee", "merchant", "counterparty", "gegenkonto name",
                                "buchungstext", "beschreibung", "description", "text", "verwendungszweck", "memo", "reference", "payment reference"]
    static let categoryNames = ["kategorie", "category", "category group/category", "category group"]
    static let currencyNames = ["waehrung", "currency"]
    static let stateNames = ["state", "status"]
    static let neverAmount: Set<String> = ["saldo", "kontostand", "balance", "fee", "gebuehr", "exchange rate", "kurs", "amount (foreign currency)", "betrag fremdwaehrung"]
    static let vocabulary = Set(dateNames + dateLast + amountNames + outNames + inNames + signNames + merchantNames + categoryNames + currencyNames + stateNames)
    static let skippedStates: Set<String> = ["reverted", "declined", "failed", "cancelled", "canceled", "rejected", "reversed", "refused", "storniert", "abgelehnt"]

    /// How many cells are header words; 0 for a row with a cell that is a date or a bare non-zero
    /// amount, which is data (or a preamble line like "Datum;01.10.2026"), never a header. A cell
    /// with a word in it ("Verwendungszweck 1", "Saldo 2026") is still a header cell.
    static func headerHits(_ cells: [String]) -> Int {
        let data: (String) -> Bool = { c in
            date(c) != nil || ((amount(c).map { $0 != 0 } ?? false) && c.range(of: #"\p{L}{3,}"#, options: .regularExpression) == nil)
        }
        if cells.contains(where: data) { return 0 }
        return cells.filter { vocabulary.contains(headerName($0)) }.count
    }

    /// D9 / broker review C5 (pilot fixes group 2): a file from a broker, which the statement import would save
    /// wrongly (buys as spending, sells and dividends as income). Design 12-26: it needs a securities sign (an
    /// ISIN column or values, or a Stück / Shares column) AND buy/sell lines or a price per share. "Type" or
    /// "Quantity" alone never refuses a file: Revolut and PayPal exports have them.
    public static func isBrokerFile(_ rows: [[String]]) -> Bool {
        func norm(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let top = rows.prefix(30).map { $0.map(norm) }
        let cells = rows.prefix(500).flatMap { $0 }
        let isinValue = cells.contains { $0.trimmingCharacters(in: .whitespaces).range(of: #"^[A-Z]{2}[A-Z0-9]{9}[0-9]$"#, options: .regularExpression) != nil }
        // ticker / symbol too (verifier 12-26): the Revolut Trading export has Ticker + Quantity + Price per share
        let shareWords: Set<String> = ["isin", "stück", "stueck", "stk", "stk.", "shares", "anzahl stück", "number of shares", "no. of shares", "ticker", "symbol"]
        let securities = isinValue || top.contains { $0.contains { shareWords.contains($0) || $0.hasPrefix("isin") } }
        let tradeWords: Set<String> = ["kauf", "verkauf", "buy", "sell", "wertpapierkauf", "wertpapierverkauf", "market buy", "market sell", "limit buy", "limit sell"]
        let priceWords: Set<String> = ["price per share", "price / share", "price/share", "kurs", "stückpreis", "preis pro stück", "ausführungskurs"]
        let trades = cells.contains { let c = norm($0); return tradeWords.contains(c) || c.hasPrefix("buy - ") || c.hasPrefix("sell - ") } || top.contains { $0.contains { priceWords.contains($0) } }
        return securities && trades
    }

    /// Of the first 30 rows, the one with the most header words (at least two); a tie goes to the first.
    public static func headerRow(_ rows: [[String]]) -> Int? {
        var best: (hits: Int, i: Int)? = nil
        for (i, r) in rows.prefix(30).enumerated() { let h = headerHits(r); if h > (best?.hits ?? 1) { best = (h, i) } }
        return best?.i
    }

    /// The mapping for a file: from its header row when it has one (rows above it are
    /// skipped), value guessing only for what the header did not settle; with no header
    /// row, row 0 is the header and the values decide, as ever.
    public static func detect(_ rows: [[String]]) -> Columns {
        guard let h = headerRow(rows) else { return guessColumns(rows) }
        let names = rows[h].map(headerName)
        var taken = Set<Int>()
        func find(_ list: [String]) -> Int? {
            for n in list { if let i = names.indices.first(where: { names[$0] == n && !taken.contains($0) }) { taken.insert(i); return i } }
            return nil
        }
        let date = find(dateNames) ?? find(dateLast)
        let amount = find(amountNames); var out = find(outNames), inn = find(inNames)
        let sign = find(signNames)
        if amount != nil { out = nil; inn = nil }   // a signed amount wins over a Soll/Haben pair
        let merchant = find(merchantNames), category = find(categoryNames), currency = find(currencyNames), state = find(stateNames)
        let body = Array(rows.dropFirst(h + 1).prefix(50))
        let width = max(rows[h].count, body.map(\.count).max() ?? 0)
        let never = Set(names.indices.filter { neverAmount.contains(names[$0]) })
        var need = Set<String>()
        if date == nil { need.insert("date") }
        if amount == nil && out == nil && inn == nil { need.insert("amount") }
        if merchant == nil { need.insert("merchant") }
        var c = Columns(date: date ?? 0, merchant: merchant ?? 0, amount: amount, moneyOut: out, moneyIn: inn, sign: nil,
                        category: category, currency: currency, state: state, header: h, detected: true)
        if !need.isEmpty {
            let g = guess(body, width: width, taken: taken, never: never, need: need)
            if date == nil { c.date = g.date }
            if need.contains("amount") { c.amount = g.amount }
            if merchant == nil { c.merchant = g.merchant }
        }
        if let a = c.amount, a < rows[h].count, let m = firstGroups(#"(?:[(\[]\s*([A-Za-z]{3})\s*[)\]]|\bin\s+([A-Za-z]{3}))\s*$"#, in: rows[h][a]) {
            let code = (m[0].isEmpty ? m[1] : m[0]).uppercased()
            if code != "FOR" { c.amountCurrency = code; c.currency = nil }
        }
        if c.amount != nil { c.sign = sign }   // a sign column only means something next to an amount
        return c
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
        /// A 3-letter code from the file's currency column, when it is not the profile's.
        public var currency: String? = nil
        /// `duplicate` because an earlier row of this import (this file or another) is the same, not because the store has it.
        public var repeatInFile = false
    }

    public struct Preview: Equatable, Sendable {
        public var rows: [Row]
        public let unreadable: Int
        /// Rows the file marks reverted / declined / failed / cancelled: left out on purpose.
        public var skipped = 0
        public var newCount: Int { rows.filter { !$0.duplicate }.count }
        public var duplicateCount: Int { rows.filter(\.duplicate).count }
        public var repeatCount: Int { rows.filter(\.repeatInFile).count }
        public var creditCount: Int { rows.filter { $0.isCredit && !$0.duplicate }.count }
    }

    /// One file's rows, how they map, and whether their signs are known.
    public struct Source: Sendable {
        public var rows: [[String]]
        public var columns: Columns
        public var signsKnown: Bool
        public init(rows: [[String]], columns: Columns, signsKnown: Bool = false) { self.rows = rows; self.columns = columns; self.signsKnown = signsKnown }
    }

    /// `signsKnown`: the amounts carry their direction (minus out, plus in), as the
    /// statement reader's do. A CSV's signs are only trusted when the file has both — an
    /// all-positive export is a card statement listing purchases, not a list of income.
    /// Money out / Money in columns and an amount with a sign column always carry theirs.
    public static func preview(_ rows: [[String]], columns c: Columns, hasHeader: Bool = true,
                               signsKnown: Bool = false, existing db: JadeDB) -> Preview {
        var c = c; if !hasHeader { c.header = -1 }
        return preview([Source(rows: rows, columns: c, signsKnown: signsKnown)], existing: db)
    }

    /// Several files, one preview: each file read with its own mapping, repeats caught across them and against the store.
    public static func preview(_ sources: [Source], existing db: JadeDB) -> Preview {
        // B14: matched one for one, never by "seen before": two identical rows are two payments.
        // Expenses and credits share one matcher with an "in|" prefix on credits.
        var known = RepeatMatcher(db.transactions.filter { $0.amount > 0 }.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) }
            // a credit already in: an income row, or money back filed as a negative transaction
            + db.incomes.map { "in|" + Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.label ?? "") }
            + db.transactions.filter { $0.amount < 0 }.map { "in|" + Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) }
            + db.deletedPayments.statementKeys)   // B5/B6: a payment the user deleted is not imported again
        let twins = Reconcile.TwinIndex(db)   // Flow 12: a payment bank sync already brought in under its own wording
        let holder = db.holderName
        let classifier = BankSync.classifier(for: db)
        let base = FX.base(db.profile?.currency)
        let cats = categoryLookup(db)
        // rows already converted from a foreign currency: the name carries "(12.40 GBP)"; incomes carry nothing
        let marker = try! NSRegularExpression(pattern: #"\s*\((-?[0-9.,]+)\s([A-Z]{3})\)\s*$"#)
        func unmarked(_ m: String) -> (name: String, orig: String?) {
            guard let g = marker.firstMatch(in: m, range: NSRange(m.startIndex..., in: m)), let all = Range(g.range, in: m),
                  let a = Range(g.range(at: 1), in: m), let c = Range(g.range(at: 2), in: m), let v = amount(String(m[a])) else { return (m, nil) }
            return (String(m[..<all.lowerBound]), JSNumber.toFixed(abs(v), 2) + " " + m[c])
        }
        var convertedTx = Set<String>(), convertedInc: [String: [Double]] = [:]
        for t in db.transactions {
            let u = unmarked(t.merchant)
            if let o = u.orig { convertedTx.insert((t.amount < 0 ? "in|" : "") + Classifier.dupKey(date: t.date, amount: 0, merchant: u.name) + "|" + o) }
        }
        for i in db.incomes { convertedInc[Classifier.dupKey(date: i.date, amount: 0, merchant: i.label ?? ""), default: []].append(abs(i.amount)) }
        var out: [Row] = [], bad = 0, skipped = 0, accepted: [String] = []
        func cell(_ r: [String], _ i: Int?) -> String { i.map { $0 < r.count ? r[$0] : "" } ?? "" }
        var earlier = RepeatMatcher([])   // rows accepted from earlier FILES of this import
        for (n, src) in sources.enumerated() {
            if n > 0 { earlier.nextBatch(adding: accepted); accepted = [] }   // a later file is matched against the earlier files too
            let c = src.columns
            let body = Array(src.rows.dropFirst(c.header + 1))
            let hasIO = c.moneyOut != nil || c.moneyIn != nil
            /// the row's signed value: minus out, plus in
            func value(_ r: [String]) -> Double? {
                if hasIO {
                    let o = c.moneyOut.flatMap { amount(cell(r, $0)) }, i = c.moneyIn.flatMap { amount(cell(r, $0)) }
                    return o == nil && i == nil ? nil : abs(i ?? 0) - abs(o ?? 0)
                }
                guard let a = c.amount, let v = amount(cell(r, a)) else { return nil }
                guard let sc = c.sign else { return v }
                switch headerName(cell(r, sc)) {
                case "s", "soll", "d", "dr", "debit", "dbit": return -abs(v)
                case "h", "haben", "c", "cr", "credit", "crdt": return abs(v)
                default: return v < 0 ? v : nil   // a sign we do not know: only a signed amount can still be read
                }
            }
            let signed = body.compactMap(value)
            let mixedSigns = src.signsKnown || hasIO || c.sign != nil || (signed.contains { $0 < 0 } && signed.contains { $0 > 0 })
            for r in body {
                if let st = c.state, skippedStates.contains(headerName(cell(r, st))) { skipped += 1; continue }
                let merchant = cell(r, c.merchant).trimmingCharacters(in: .whitespaces)
                guard !merchant.isEmpty, let d = date(cell(r, c.date)), let v = value(r), v != 0 else { bad += 1; continue }
                let income = mixedSigns && v > 0
                // B12: key on the same 80-character name `commit` stores, or a long name never matches its stored copy
                let plain = Classifier.dupKey(date: d, amount: abs(v), merchant: String(merchant.prefix(80)))
                let key = (income ? "in|" : "") + plain
                var inStore = known.known(key)
                // "Already in this import": an earlier file of this import has it. A repeat inside ONE file is always new.
                let rep = !inStore && earlier.known(key)
                let cc = c.amountCurrency ?? cell(r, c.currency).trimmingCharacters(in: .whitespaces).uppercased()
                let cur = cc.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil && cc != base ? cc : nil
                if !income, !inStore, twins.contains(date: d, amount: abs(v), merchant: merchant, currency: cur ?? base) { inStore = true }
                if let cur, !inStore {
                    // a foreign row imported before is stored converted: match it by its original amount (expenses, money back)
                    // or, for income, by the converted amount within 3%
                    let nk = Classifier.dupKey(date: d, amount: 0, merchant: merchant)
                    inStore = convertedTx.contains((income ? "in|" : "") + nk + "|" + JSNumber.toFixed(abs(v), 2) + " " + cur)
                    if !inStore, income {
                        let want = FX.toBase(abs(v), cur, base: db.profile?.currency, live: nil)
                        inStore = (convertedInc[nk] ?? []).contains { abs($0 - want) <= want * 0.03 }
                    }
                }
                if !inStore && !rep { accepted.append(key) }
                let own = c.category == nil ? nil : cats[headerName(cell(r, c.category!))]
                if income {
                    let g = Credits.guess(name: merchant, amount: abs(v), date: d, db: db, holder: holder)
                    out.append(Row(id: out.count, date: d, merchant: merchant, amount: abs(v), category: own ?? g.category ?? "",
                                   duplicate: inStore || rep, credit: g.kind, creditSure: g.sure, included: !(inStore || rep), currency: cur, repeatInFile: rep && !inStore))
                } else {
                    out.append(Row(id: out.count, date: d, merchant: merchant, amount: abs(v), category: own ?? classifier.classify(merchant),
                                   duplicate: inStore || rep, included: !(inStore || rep), currency: cur, repeatInFile: rep && !inStore))
                }
            }
        }
        return Preview(rows: out, unreadable: bad, skipped: skipped)
    }

    /// A category column's cell → one of the user's categories, by key or by name in English
    /// or German (folded like a header). Nothing is ever created from a file.
    static func categoryLookup(_ db: JadeDB) -> [String: String] {
        var m: [String: String] = [:]
        func add(_ name: String, _ key: String) { let n = headerName(name); if !n.isEmpty, m[n] == nil { m[n] = key } }
        for k in db.categoryKeys { add(k, k); add(k.replacingOccurrences(of: "_", with: " "), k) }
        for k in Categories.builtIn {
            if let en = Categories.english[k] { add(en, k) }
            if let de = WebDE.strings["cat." + k] { add(de, k) }
        }
        add("Bargeld", "cash")
        for c in db.customCategories { add(c.label, c.key) }
        return m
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
                tx.append(NewTransaction(date: r.date, merchant: name, amount: r.amount, category: r.category, source: "import", currency: r.currency ?? cur))
            case let k? where k.isMoneyBack:
                tx.append(NewTransaction(date: r.date, merchant: name, amount: -r.amount, category: r.category.isEmpty ? "other" : r.category,
                                         source: "import", currency: r.currency ?? cur, kind: k.rawValue))
            case let k?:
                inc.append(NewIncome(date: r.date, label: name, amount: r.amount, currency: r.currency ?? cur,
                                     excluded: k.isExcluded ? true : nil, kind: r.creditSure ? k.rawValue : nil))
            }
        }
        var next = try db.inserting(transactions: tx, incomes: inc, userID: nil)
        let chosen = picked.filter(\.creditByUser).compactMap { r in r.credit.map { (Corrections.key(r.merchant), $0) } }
        if !chosen.isEmpty { next = try next.rememberingCredits(Dictionary(chosen, uniquingKeysWith: { _, b in b })) }
        return (try next.afterInsert(), picked.count)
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

    public static func parse(texts: [String], country: String?, client: CloudClient, db: JadeDB? = nil) async throws -> [[String]] {
        guard let b = batches(texts) else { throw CloudError.server("Too many pages for one import. Try fewer files at a time.") }
        var body: [String: Any] = ["texts": b]
        body["country"] = country.map { code in Onboarding.countries.first { $0.code == code }?.name ?? code }
        return try rows(fromParsed: try await client.invoke("parse-statement", body: body, masking: Mask(db: db, extra: b)))
    }
}
