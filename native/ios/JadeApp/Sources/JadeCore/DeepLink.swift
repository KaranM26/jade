import Foundation

/// A5 — what a URL opened into the app asks for. The bank's return is handled by `BankRail`;
/// this adds the expense link (`handleDeepLink` + `drainPendingExpense` on the web):
/// `com.karan.finly://add-expense?amount=12,50&note=Coffee` — from Shortcuts today, and the
/// door a widget or Siri will use once enrolment allows them (H6).
///
/// A link is third-party input: it only ever PRE-FILLS the add sheet, never writes. For money,
/// an amount landing unseen is the wrong default, and anything can open a URL.
public enum DeepLink: Equatable, Sendable {
    case addExpense(amount: Double?, note: String)

    public static let scheme = "com.karan.finly"

    public static func parse(_ url: URL, currency: String? = nil) -> DeepLink? {
        guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == "add-expense",
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let q = Dictionary((c.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        return .addExpense(amount: q["amount"].flatMap { amount($0, currency: currency) }, note: note(q["note"] ?? q["merchant"] ?? ""))
    }

    /// "12,50" and "12.50" are both twelve fifty; a value that is not a plain positive amount
    /// under a million is dropped (the sheet opens with the field empty) rather than guessed.
    static func amount(_ raw: String, currency: String? = nil) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if s.filter({ $0 == "," }).count == 1, !s.contains(".") { s = s.replacingOccurrences(of: ",", with: ".") }
        guard s.range(of: #"^\d{1,10}(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let v = Double(s), v > 0, v < FX.threshold(1_000_000, currency: currency) else { return nil }
        return v
    }

    /// Printable text only, one line, at most 80 characters.
    static func note(_ raw: String) -> String {
        let one = raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        return String(String(String.UnicodeScalarView(one)).trimmingCharacters(in: .whitespaces).prefix(80))
    }
}
