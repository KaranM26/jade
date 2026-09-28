import Foundation

// ══════════════════════════════════════════════════════════════════════
// Flow 05 §3 · the Ask bar's routing rule, as a pure function.
//
// The bar is search AND ask. A lookup ("Billa", "groceries", "12,50",
// "03.09.") is answered on the phone for 0 chats; a question or an
// instruction goes to `ask-finly` for 1. The UI shows the route on the
// submit button while typing, so this runs on every keystroke and must
// never touch the network. The one promise it keeps: nothing reaches the
// model unless the user has SEEN "Ask Jade" on the button.
// ══════════════════════════════════════════════════════════════════════

public enum AskBar {

    public enum Route: Equatable, Sendable {
        case empty
        /// Answered locally — the button reads "Search".
        case search
        /// Goes to the model — the button reads "Ask Jade".
        case ask
        /// Neither: "Nothing matches '{q}'" plus an explicit "Ask Jade instead".
        case noMatch
    }

    /// A lookup is short. Past this, even without a question word, the input
    /// is a sentence and a filter cannot answer it.
    public static let maxLookupWords = 4

    /// First words that make the input a question or an instruction, EN + DE.
    /// Deliberately excludes "show"/"zeig": "show me Billa" is a lookup.
    static let askOpeners: Set<String> = [
        // EN questions
        "why", "how", "what", "whats", "what's", "when", "where", "which", "who",
        "should", "can", "could", "will", "would", "is", "are", "am", "do", "does", "did",
        // EN instructions — the verbs `runAIActions` handles
        "set", "move", "change", "add", "make", "create", "increase", "decrease",
        "reduce", "raise", "lower", "cut", "help", "explain", "plan", "budget",
        // DE questions
        "warum", "wieso", "weshalb", "wie", "was", "wann", "wo", "welche", "welcher",
        "welches", "wer", "soll", "sollte", "kann", "könnte", "ist", "sind", "habe", "hab",
        // DE instructions
        "setze", "setz", "verschiebe", "ändere", "erhöhe", "senke", "reduziere",
        "hilf", "erkläre", "plane", "leg",
    ]

    public static func route(_ input: String, index: SearchIndex) -> Route {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .empty }
        if isQuestion(text) { return .ask }
        if index.matches(text) { return .search }
        if words(text).count > maxLookupWords { return .ask }
        return .noMatch
    }

    static func isQuestion(_ text: String) -> Bool {
        if text.hasSuffix("?") { return true }
        guard let first = words(text).first else { return false }
        return askOpeners.contains(first)
    }

    static func words(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == "!" })
            .map(String.init)
    }

    // MARK: - What a lookup can find

    /// Built once per store open from the user's own data — merchants they have
    /// actually paid, and the categories they actually have.
    public struct SearchIndex: Sendable {
        let merchants: [String]      // cleaned, lowercased
        let categoryNames: [String]  // keys with spaces, plus custom labels

        public init(merchants: [String], categoryNames: [String]) {
            self.merchants = Array(Set(merchants.map(Classifier.cleanMerchant))).filter { !$0.isEmpty }
            self.categoryNames = categoryNames.map { $0.lowercased().replacingOccurrences(of: "_", with: " ") }
        }

        public init(db: JadeDB) {
            self.init(merchants: db.transactions.map(\.merchant),
                      categoryNames: db.categoryKeys + db.customCategories.map(\.label))
        }

        public func matches(_ text: String) -> Bool {
            AskBar.amount(in: text) != nil || AskBar.isDate(text) || matchesName(text)
        }

        func matchesName(_ text: String) -> Bool {
            let q = Classifier.cleanMerchant(text)
            guard q.count >= 2 else { return false }
            if categoryNames.contains(where: { $0 == q || $0.hasPrefix(q) }) { return true }
            // Word-boundary, the same rule classify() uses — "bet" must not find
            // "Betriebskosten". Long queries fall back to substring there too.
            return merchants.contains { Classifier.keywordMatch($0, q) }
        }
    }

    /// "12.50", "12,50", "€12", "12 €", "1.234,56" → the amount. Only when the
    /// WHOLE input is an amount; "12 coffees" is not one.
    public static func amount(in text: String) -> Double? {
        var t = text.replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "eur", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespaces)
        guard t.range(of: #"^\d{1,3}([.,]\d{3})*([.,]\d{1,2})?$|^\d+([.,]\d{1,2})?$"#, options: .regularExpression) != nil
        else { return nil }
        // The last separator followed by 1–2 digits is the decimal one.
        if let r = t.range(of: #"[.,]\d{1,2}$"#, options: .regularExpression) {
            let decimals = String(t[r].dropFirst())
            t = t[..<r.lowerBound].replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
                + "." + decimals
        } else {
            t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")
        }
        return Double(t)
    }

    static let monthNames: Set<String> = [
        "january", "february", "march", "april", "may", "june", "july", "august",
        "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
        "januar", "jänner", "februar", "märz", "mai", "juni", "juli", "oktober", "dezember",
        "jän", "mär", "okt", "dez",
    ]

    /// "2026-09-03", "03.09.", "3.9.2026", "september", "sept 2026".
    public static func isDate(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.range(of: #"^\d{4}-\d{2}(-\d{2})?$"#, options: .regularExpression) != nil { return true }
        if t.range(of: #"^\d{1,2}\.\d{1,2}\.(\d{2}|\d{4})?$"#, options: .regularExpression) != nil { return true }
        let w = words(t)
        guard let first = w.first, monthNames.contains(first) else { return false }
        return w.count == 1 || (w.count == 2 && w[1].range(of: #"^\d{4}$"#, options: .regularExpression) != nil)
    }
}
