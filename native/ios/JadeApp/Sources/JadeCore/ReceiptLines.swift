import Foundation

/// Flow 12 — a till receipt read line by line, ON THE PHONE, and split by category. Pure: the OCR text in, lines and
/// category groups out; the model that files a line (Apple's on-device one, in JadeUI) sits behind a protocol, and
/// the store writes are `Purchases.swift`. Nothing here is sent anywhere.
///
/// Money is handled in whole cents inside `plan` so the category rows of a split always sum to the receipt's total
/// EXACTLY: a Double sum of three shares can land a cent out, and a purchase that does not equal its receipt is the
/// failure this flow exists to avoid.
/// Fills `ReceiptLines.Line.category` for names the deterministic parser cannot place. nil = no answer.
public protocol ReceiptLineCategoriser: Sendable {
    func categorise(_ names: [String], keys: [String]) async -> [String?]
}

public enum ReceiptLines {
    /// One line of the receipt. `amount` is signed: a discount or a Pfand return is negative. `category` nil = not yet
    /// filed; the categoriser fills it, and anything still nil goes to the receipt's main category.
    public struct Line: Equatable, Sendable {
        public var name: String
        public var amount: Double
        public var qty: Double?
        public var category: String?
        public init(name: String, amount: Double, qty: Double? = nil, category: String? = nil) {
            self.name = name; self.amount = amount; self.qty = qty; self.category = category
        }
    }

    public struct Group: Equatable, Sendable {
        public let category: String
        public let amount: Double
        public let lineCount: Int
    }

    /// The outcome of grouping: every line filed, and the groups whose amounts sum to the total.
    public struct Plan: Equatable, Sendable {
        public let lines: [Line]
        public let groups: [Group]
        /// More than one group: the purchase is stored as one row per category.
        public var isSplit: Bool { groups.count > 1 }
    }

    public static let tolerance = 0.05

    // MARK: parsing

    /// Words that end the item block: the till prints the total, then VAT and the payment.
    static let stopStart = try! NSRegularExpression(pattern: #"^(?:zwischensumme|zw\.?\s*summe|summe|gesamtbetrag|gesamt|zu\s+zahlen|zahlbetrag|total|sum|amount\s+due|betrag)\b"#, options: .caseInsensitive)
    /// A row that is VAT, a customer number or the payment — never a product.
    static let ignored = try! NSRegularExpression(pattern: #"\b(?:mwst|ust|netto|brutto|steuer|umsatzsteuer|uid|atu\s?\d+|vat|tax)\b|^(?:bar|barzahlung|karte|kartenzahlung|bankomat|maestro|visa|mastercard|girocard|ec[- ]?karte|debit|zahlung|gegeben|r[uü]ckgeld|retourgeld|wechselgeld|terminal|trace|beleg|bon|kassa|kasse|autorisierung)\b|kreditkarte|kartenzahlung|bankomat|mastercard|r[uü]ckgeld"#, options: .caseInsensitive)
    static let dateOrTime = try! NSRegularExpression(pattern: #"\b\d{1,2}[./]\d{1,2}[./]\d{2,4}\b|\b\d{1,2}:\d{2}\b"#)
    /// "<name> <amount> [tax code]" — the amount is the LAST figure on the line, with a leading or trailing minus.
    static let itemLine = try! NSRegularExpression(pattern: #"^(.*?)(?:^|\s)(-?)(\d{1,3}(?:[.,]\d{3})+|\d+)[.,](\d{2})(-?)\s*(?:€|eur)?\s*(?:[A-Za-z]|\d{1,2}|\*)?\s*$"#, options: .caseInsensitive)
    /// "2 x 0,99" / "0,534 kg x 3,99": the quantity and the unit price, in the name or on a line of their own.
    static let multi = try! NSRegularExpression(pattern: #"(\d+(?:[.,]\d+)?)\s*(?:kg|g|st\.?|stk\.?|l)?\s*[xX*]\s*-?\d+[.,]\d{2}(?:\s*(?:€|eur)?\s*/\s*\w+)?"#, options: .caseInsensitive)
    static let discountWord = try! NSRegularExpression(pattern: #"rabatt|ersparnis|aktion|coupon|nachlass|gutschein|-\s?\d+\s?%|\d+\s?%\s*(?:rabatt|nachlass)"#, options: .caseInsensitive)
    static let pfandWord = try! NSRegularExpression(pattern: #"pfand|leergut"#, options: .caseInsensitive)

    static func matches(_ re: NSRegularExpression, _ s: String) -> Bool { re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }

    static func group(_ m: NSTextCheckingResult, _ i: Int, in s: String) -> String { Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }

    /// The till's lines, in order, and their sum. Deterministic and local; categories are left nil (Pfand is groceries).
    public static func parse(_ text: String) -> (lines: [Line], sum: Double) {
        var out: [Line] = [], pending: String?
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = raw.replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let ns = NSRange(line.startIndex..., in: line)
            if let st = stopStart.firstMatch(in: line, range: ns) {
                // "SUMME EUR 48,10" / "TOTAL: 48,10" end the items; "Total Greek Yoghurt 1,29" is a product
                let rest = String(line[Range(st.range, in: line)!.upperBound...])
                let letters = rest.replacingOccurrences(of: #"(?i)eur|chf|€"#, with: "", options: .regularExpression).filter(\.isLetter)
                if letters.isEmpty { break }
            }
            if matches(ignored, line) { pending = nil; continue }
            guard let m = itemLine.firstMatch(in: line, range: ns) else {
                // a name with no price: the next "2 x 0,99   1,98" line prices it. Needs two letters; skips dates, barcodes
                let letters = line.filter(\.isLetter).count
                pending = letters >= 2 && !matches(dateOrTime, line) ? line : nil
                continue
            }
            var name = group(m, 1, in: line)
            let whole = group(m, 3, in: line).replacingOccurrences(of: #"[.,]"#, with: "", options: .regularExpression)
            guard let v = Double(whole + "." + group(m, 4, in: line)) else { continue }
            if matches(dateOrTime, name) && name.filter(\.isLetter).count < 3 { continue }
            var qty: Double?
            if let q = multi.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) {
                qty = Double(group(q, 1, in: name).replacingOccurrences(of: ",", with: "."))
                name = name.replacingCharacters(in: Range(q.range, in: name)!, with: "")
            }
            name = name.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " -*.:,;\t"))
            if name.filter(\.isLetter).count < 2, let p = pending { name = p }   // "2 x 0,99   1,98" priced the line above it
            pending = nil
            guard name.filter(\.isLetter).count >= 2 else { continue }
            let neg = group(m, 2, in: line) == "-" || group(m, 5, in: line) == "-"
            let amount = (neg ? -v : v)
            out.append(Line(name: String(name.prefix(60)), amount: amount, qty: qty, category: matches(pfandWord, name) ? "groceries" : nil))
        }
        return (out, Double(out.reduce(0) { $0 + cents($1.amount) }) / 100)
    }

    // MARK: reconcile + split

    static func cents(_ x: Double) -> Int { Int((x * 100).rounded()) }

    /// If the lines miss the total by more than 5 cents, a "Not matched" line carries the remainder in `main`
    /// (the receipt's own category), so the purchase always totals what the receipt says.
    public static func reconcile(_ lines: [Line], total: Double, main: String, name: String = String(localized: "Not matched")) -> [Line] {
        let diff = Double(cents(total) - lines.reduce(0) { $0 + cents($1.amount) }) / 100
        guard abs(diff) > tolerance else { return lines }
        return lines + [Line(name: name, amount: diff, category: main)]
    }

    /// Lines grouped by category (nil → `main`): one group per category, biggest first. Pure grouping — no folding, no
    /// total; `plan` is what a save uses.
    public static func split(_ lines: [Line], main: String = "other") -> [(category: String, amount: Double, lineCount: Int)] {
        var order: [String] = [], sum: [String: Int] = [:], n: [String: Int] = [:]
        for l in lines {
            let c = l.category ?? main
            if sum[c] == nil { order.append(c) }
            sum[c, default: 0] += cents(l.amount); n[c, default: 0] += 1
        }
        return order.enumerated().sorted { sum[$0.element]! != sum[$1.element]! ? sum[$0.element]! > sum[$1.element]! : $0.offset < $1.offset }
            .map { (category: $0.element, amount: Double(sum[$0.element]!) / 100, lineCount: n[$0.element]!) }
    }

    /// The whole decision, in cents: nil categories → `main`; a "Not matched" line when off by more than 5 cents; a
    /// category whose net is zero or negative (a Pfand return with nothing else) folds into the main category — a
    /// negative row would read as money back; and the last few cents of rounding go to the main category, so the groups
    /// sum to `total` exactly.
    public static func plan(_ lines: [Line], total: Double, main: String, notMatched: String = String(localized: "Not matched")) -> Plan {
        var ls = reconcile(lines.map { var l = $0; l.category = l.category ?? main; return l }, total: total, main: main, name: notMatched)
        var g = split(ls, main: main)
        // fold groups that net to nothing (or less) into the biggest positive one (the main category when it is positive)
        let target = g.first { $0.category == main && $0.amount > 0 }?.category ?? g.first { $0.amount > 0 }?.category
        if let target, g.contains(where: { $0.amount <= 0 }) {
            let drop = Set(g.filter { $0.amount <= 0 }.map(\.category))
            for i in ls.indices where drop.contains(ls[i].category!) { ls[i].category = target }
            g = split(ls, main: main)
        }
        var sums = g.map { cents($0.amount) }
        let resid = cents(total) - sums.reduce(0, +)
        if resid != 0, !g.isEmpty {
            let k = g.firstIndex { $0.category == main } ?? 0
            sums[k] += resid
        }
        return Plan(lines: ls, groups: g.enumerated().map { Group(category: $1.category, amount: Double(sums[$0]) / 100, lineCount: $1.lineCount) })
    }

    /// The lines that belong in the Smart Shop pantry: groceries and household, money out, not a deposit (Pfand) and not the "Not matched" remainder.
    public static func pantryItems(_ lines: [Line], notMatched: String = String(localized: "Not matched")) -> [ReceiptItems.Item] {
        lines.compactMap { l in
            guard let c = l.category, c == "groceries" || c == "household", l.amount > 0, l.name != notMatched, l.name.filter(\.isLetter).count >= 2, !matches(pfandWord, l.name) else { return nil }
            return ReceiptItems.Item(name: String(l.name.prefix(40)), emoji: "", price: l.amount, freqDays: 14, category: c)
        }
    }

    /// Fills the lines the deterministic parser left unfiled, through whatever categoriser the phone has. Answers outside
    /// `keys` are dropped. Unavailable → every answer is nil → no line filed → the receipt's main category (no split).
    public static func filing(_ lines: [Line], keys: [String], with categoriser: ReceiptLineCategoriser) async -> [Line] {
        let idx = lines.indices.filter { lines[$0].category == nil }
        guard !idx.isEmpty else { return lines }
        let answers = await categoriser.categorise(idx.map { lines[$0].name }, keys: keys)
        var out = lines
        for (k, i) in idx.enumerated() where k < answers.count {
            if let a = answers[k], keys.contains(a) { out[i].category = a }
        }
        // a discount sits under the item it discounts: it follows that item's category
        for i in out.indices where out[i].amount < 0 && i > 0 && matches(discountWord, out[i].name) && lines[i].category == nil {
            if let c = out[i - 1].category { out[i].category = c }
        }
        return out
    }
}
