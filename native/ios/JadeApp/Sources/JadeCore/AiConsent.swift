import Foundation

/// D-legal-5 / Flow 14: Apple 5.1.2(i) — before a feature first sends money data to the AI provider,
/// the person says Allow or Not now. One answer per feature, kept on THIS device only
/// (UserDefaults, never the encrypted store, so a `.finlybackup` never carries a yes to another
/// phone). `CloudClient.invoke` is the one gate: every caller, tapped or automatic, goes through it.
public enum AiConsent {
    public enum Path: String, CaseIterable, Codable, Sendable, Identifiable {
        case ask, stmt, rcpt, sort, treat, invest
        public var id: String { rawValue }
        /// The copy version of what this path sends (Flow 14 §4). Raise it when a request body
        /// grows: a stored answer for an older version counts as not asked (E2).
        public var version: Int { self == .ask ? 2 : 1 }   // ask v2: names the web search and Alpha Vantage on paid tiers
    }

    /// Edge function → path. merchant-dict and bank are not AI paths and are never gated.
    public static func path(for function: String) -> Path? {
        switch function {
        case "ask-jade", "ask-finly": return .ask   // ask-finly = the old name, still live for older builds
        case "parse-statement": return .stmt
        case "parse-receipt": return .rcpt
        case "categorize": return .sort
        case "suggest-treat": return .treat
        case "stock-read", "discover", "analyze-portfolio": return .invest   // Max: the AI read of a stock, Discover
        default: return nil
        }
    }

    public struct Answer: Codable, Equatable, Sendable {
        public var allowed: Bool
        public var version: Int
        public var date: String
    }

    static let key = "jade.aiConsent.v1"
    /// Swapped in tests.
    nonisolated(unsafe) public static var defaults: UserDefaults = .standard

    static func load() -> [String: Answer] {
        guard let d = defaults.data(forKey: key), let m = try? JSONDecoder().decode([String: Answer].self, from: d) else { return [:] }
        return m
    }

    /// The stored answer, or nil when never asked (or asked about an older wording).
    public static func answer(_ p: Path) -> Answer? {
        guard let a = load()[p.rawValue], a.version == p.version else { return nil }
        return a
    }

    public static func isAllowed(_ p: Path) -> Bool { answer(p)?.allowed == true }

    public static func set(_ p: Path, allowed: Bool, now: Date = Date()) {
        var m = load()
        m[p.rawValue] = Answer(allowed: allowed, version: p.version, date: ISO8601DateFormatter().string(from: now))
        if let d = try? JSONEncoder().encode(m) { defaults.set(d, forKey: key) }
    }

    /// Delete account / erase this phone (Flow 13): every answer goes.
    public static func clear() { defaults.removeObject(forKey: key) }
}
