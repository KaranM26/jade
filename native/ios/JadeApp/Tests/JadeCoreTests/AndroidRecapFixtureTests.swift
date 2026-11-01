import Testing
import Foundation
@testable import JadeCore

// The real Swift cycle close and recap on adversarial stores, for the Kotlin port to match. scratchpad/verify_android_classifier.sh; skipped otherwise.
struct AndroidRecapFixtureTests {
    @Test("dump the recap's answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_RECAP_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_RECAP_IN"]!))) as! [[String: Any]]
        let now = ISO8601DateFormatter().date(from: "2026-10-16T12:00:00Z")!
        var out: [[String: Any]] = []
        for c in cases {
            let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: c["store"]!))
            let today = CalendarDay(iso: c["today"] as! String)!
            let closed = try db.closingPastCycles(today: today, now: now)
            var r: [String: Any] = [:]
            r["closed"] = (try JSONSerialization.jsonObject(with: closed.plaintext) as! [String: Any])["cycle_history"] ?? NSNull()
            let h = closed.cycleHistory
            r["history"] = h.map(\.start)
            let st = Recap.streak(h)
            r["streak"] = ["\(st.current)", "\(st.best)", "\(st.total)"]
            let code = closed.profile?.currency, cur = AskContext.currencySymbol(code)
            let p = Recap.pending(h, seen: c["seen"] as? String)
            r["pending"] = p?.start ?? "-"
            if let p {
                r["cards"] = Recap.cards(for: p, history: h, transactions: closed.transactions, currency: cur).map { ["\($0.kind)", $0.label, $0.big, $0.tone.rawValue, $0.line, $0.sub] }
                let hv = Recap.harvest(for: p, currency: cur, code: code)
                r["harvest"] = hv.map { ["\($0.coins)", $0.line] } ?? []
                let m = try closed.savingMood(4, cycle: p.start, today: today).savingMood(2, cycle: p.start, today: today)
                r["mood"] = m.moodLog.map { [$0.cycle, "\($0.mood)", $0.at] }
                r["checkin"] = closed.recapCheckin(cycle: p.start) ?? "-"
            }
            out.append(r)
        }
        try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_RECAP_OUT"]!))
    }
}
