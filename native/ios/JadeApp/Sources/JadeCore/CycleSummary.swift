import Foundation

/// D7 — "Jade's read" of the current cycle, inline on Overview. Ported from
/// `runCycleSummary` / `cyclesumCache` / `cycleSummaryToChat` in web/app.html, through the
/// same `ask-finly` call with `kind: "cycle_check"` (its own gate: one a week free).
///
/// Native keeps the cached read in the ENCRYPTED store (table `cycle_summary`), where the
/// web keeps it in plain localStorage: it is a paragraph about someone's money, and losing
/// it on a relaunch would spend a check that is rationed.
public enum CycleSummary {
    public static let question = String(localized: "Give me a quick read of my current cycle in at most 80 words: am I on track for my budget, what's driving my spending, and one concrete suggestion for the remaining days. Plain text only.")

    public struct Cached: Codable, Equatable, Sendable {
        public let date: String
        public let cycleStart: String
        public let spent: Double
        public let text: String
        /// The extra income counted in the cycle when the read was made; absent in older rows (0).
        public let extra: Double?
        enum CodingKeys: String, CodingKey { case date, cycleStart = "cycle_start", spent, text, extra }
        public init(date: String, cycleStart: String, spent: Double, text: String, extra: Double = 0) {
            self.date = date; self.cycleStart = cycleStart; self.spent = spent; self.text = text; self.extra = extra
        }
    }

    /// A cached read stands for the same day, the same cycle, spend within €1 of it, and the same counted extra income.
    public static func valid(_ c: Cached?, today: CalendarDay, cycleStart: String, spent: Double, extra: Double = 0) -> Cached? {
        guard let c, !c.text.isEmpty, c.date == today.iso, c.cycleStart == cycleStart, abs(c.spent - spent) <= 1,
              abs((c.extra ?? 0) - extra) < 0.005 else { return nil }
        return c
    }

    /// The reply as the card shows it: any action block dropped (this surface is read-only,
    /// an action in it is never executed), em dashes softened.
    public static func clean(_ raw: String) -> String { AskReply.prose(raw) }
}

extension JadeDB {
    public var cycleSummary: CycleSummary.Cached? {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
              let row = (o["cycle_summary"] as? [[String: Any]])?.first,
              let d = try? JSONSerialization.data(withJSONObject: row) else { return nil }
        return try? JSONDecoder().decode(CycleSummary.Cached.self, from: d)
    }

    public func settingCycleSummary(_ c: CycleSummary.Cached) throws -> JadeDB {
        let row = try Self.asDict(c)
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["cycle_summary"] = [row] })
    }
}
