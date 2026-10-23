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

    /// `inThread`: a conversation is under way. Then anything typed is a reply to Jade ("thanks",
    /// "yes, do it", "include them") — none of which reads as a question, and none of which is a
    /// lookup. Only a fresh bar chooses between searching and asking.
    public static func route(_ input: String, index: SearchIndex, inThread: Bool = false) -> Route {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .empty }
        if inThread { return .ask }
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

extension AskBar {
    /// What a `.search` route shows: the transactions the input names, newest
    /// first. Same matching as `route`, so a query the button calls "Search"
    /// always has something to show.
    public static func results(_ input: String, in db: JadeDB) -> [Transaction] {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let match: (Transaction) -> Bool
        if let amount = amount(in: text) {
            match = { abs(abs($0.amount) - amount) < 0.005 }
        } else if let day = dateMatcher(text) {
            match = { day($0.date) }
        } else {
            let q = Classifier.cleanMerchant(text)
            let keys = Set((db.categoryKeys.map { ($0, $0.replacingOccurrences(of: "_", with: " ")) }
                + db.customCategories.map { ($0.key, $0.label.lowercased()) }
                + Categories.builtIn.map { ($0, Categories.label($0).lowercased()) })
                .filter { $0.1 == q || $0.1.hasPrefix(q) }.map(\.0))
            match = { keys.contains($0.category) || Classifier.keywordMatch(Classifier.cleanMerchant($0.merchant), q) }
        }
        return AskContext.loadOrder(db.transactions).filter(match)
    }

    static let monthNumbers: [String: Int] = [
        "january": 1, "jan": 1, "januar": 1, "jänner": 1, "jän": 1, "february": 2, "feb": 2, "februar": 2,
        "march": 3, "mar": 3, "märz": 3, "mär": 3, "april": 4, "apr": 4, "may": 5, "mai": 5,
        "june": 6, "jun": 6, "juni": 6, "july": 7, "jul": 7, "juli": 7, "august": 8, "aug": 8,
        "september": 9, "sep": 9, "sept": 9, "october": 10, "oct": 10, "oktober": 10, "okt": 10,
        "november": 11, "nov": 11, "december": 12, "dec": 12, "dezember": 12, "dez": 12,
    ]

    /// A predicate over ISO dates for the date shapes `isDate` accepts.
    static func dateMatcher(_ text: String) -> ((String) -> Bool)? {
        guard isDate(text) else { return nil }
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if t.first?.isNumber == true, t.contains("-") { return { $0.hasPrefix(t) } }       // 2026-09 / 2026-09-03
        if t.first?.isNumber == true {                                                       // 3.9. / 03.09.2026
            let parts = t.split(separator: ".").compactMap { Int($0) }
            guard parts.count >= 2 else { return nil }
            let md = String(format: "-%02d-%02d", parts[1], parts[0])
            if parts.count == 3 {
                let y = parts[2] < 100 ? 2000 + parts[2] : parts[2]
                return { $0 == String(format: "%04d", y) + md }
            }
            return { $0.hasSuffix(md) }
        }
        let w = words(t)
        guard let m = monthNumbers[w[0]] else { return nil }
        let mm = String(format: "-%02d-", m)
        if w.count == 2 { return { $0.hasPrefix(w[1] + mm) } }
        return { $0.dropFirst(4).hasPrefix(mm) }
    }
}
