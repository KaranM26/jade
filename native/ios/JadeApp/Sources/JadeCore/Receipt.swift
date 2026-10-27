import Foundation

/// B5 — reading a till receipt's OCR text into date, merchant and total. Ported from
/// `parseReceipt` in web/app.html and checked against `receipt_vectors.json`
/// (scratchpad/gen_receipt_vectors.mjs runs the real JS).
///
/// Line items for NEW Smart Shop items come from `parse-receipt` (`ReceiptItems`), offered only
/// after the expense is saved and sent only on a tap; items already in the pantry learn from the
/// text locally at save (`JadeDB.learningPantry`, G2).
///
/// Native fixes over the web, all pinned in ReceiptTests:
/// - an ISO date is read before day-first ("2026-10-19" was read as 2019-10-26);
/// - a total is read whole ("12345,67" was 2345.67; "1.234,56" was 234.56);
/// - the merchant is trimmed (a keyword "cafe " left a trailing space).
public enum Receipt {
    public struct Read: Equatable, Sendable {
        public let date: String
        public let merchant: String
        public let amount: Double?
    }

    static let totalWords = ["summe", "gesamt", "total", "zu zahlen", "betrag", "gesamtbetrag", "sum", "amount due", "zwischensumme"]
    /// A money figure: digits with optional thousands groups, then exactly two decimals.
    static let money = try! NSRegularExpression(pattern: #"(?<![\d.,])(\d{1,3}(?:[.,]\d{3})+|\d+)[.,](\d{2})(?!\d)"#)

    public static func read(_ text: String, today: CalendarDay = .today(), currency: String? = nil) -> Read {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        // the total: the largest figure on a "total" line, else the largest figure anywhere
        func figures(_ line: String) -> [Double] {
            let ns = line as NSString
            return money.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
                let whole = ns.substring(with: m.range(at: 1)).filter(\.isNumber)
                return Double(whole + "." + ns.substring(with: m.range(at: 2)))
            }
        }
        var amount: Double?, best = 0.0
        for line in lines where totalWords.contains(where: { line.lowercased().contains($0) }) {
            for v in figures(line) where v > best && v < FX.threshold(100_000, currency: currency) { best = v; amount = v }
        }
        if amount == nil {
            for line in lines { for v in figures(line) where v > best && v < FX.threshold(10_000, currency: currency) { best = v; amount = v } }
        }

        // the date: ISO first, then the first day-first date; today when neither reads
        var date = today.iso
        if let g = StatementImport.firstGroups(#"(\d{4})-(\d{2})-(\d{2})"#, in: text) {
            date = "\(g[0])-\(g[1])-\(g[2])"
        } else if let g = StatementImport.firstGroups(#"(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})"#, in: text),
                  let dd = Int(g[0]), let mm = Int(g[1]), (1...12).contains(mm), (1...31).contains(dd) {
            let y = g[2].count == 2 ? "20" + g[2] : g[2]
            date = String(format: "%@-%02d-%02d", y, mm, dd)
        }

        // the merchant: the first wordy line near the top that is not boilerplate…
        let skip = try! NSRegularExpression(pattern: #"rechnung|kassabon|beleg|quittung|receipt|invoice|^tel|^www|^http|uid|atu\d|steuer|mwst|ust"#, options: .caseInsensitive)
        var merchant = ""
        for line in lines.prefix(6) {
            let letters = line.filter { $0.isASCII ? $0.isLetter : "ÄÖÜäöüß".contains($0) }.count
            if letters >= 3, skip.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) == nil {
                merchant = String(line.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).prefix(40))
                break
            }
        }
        // …unless a known merchant keyword names it (the web's loop, quirks included)
        let lt = text.lowercased()
        for entry in Classifier.keywordMap {
            for kw in entry.keywords where kw.count > 3 && Classifier.keywordMatch(lt, kw) {
                merchant = StatementImport.replace(kw, #"\b\w"#) { $0[0].uppercased() }
                break
            }
            if !merchant.isEmpty && lt.contains(merchant.lowercased()) { break }
        }
        merchant = merchant.trimmingCharacters(in: .whitespaces)
        return Read(date: date, merchant: merchant.isEmpty ? "Receipt" : merchant, amount: amount)
    }
}
