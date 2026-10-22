import Testing
import Foundation
@testable import JadeCore

struct CycleSummaryTests {
    @Test("a cached read stands for the same day, the same cycle, and spend within a euro")
    func cache() {
        let today = CalendarDay(iso: "2026-10-22")!
        let c = CycleSummary.Cached(date: "2026-10-22", cycleStart: "2026-10-01", spent: 250.4, text: "On track.")
        #expect(CycleSummary.valid(c, today: today, cycleStart: "2026-10-01", spent: 251.3) == c)
        #expect(CycleSummary.valid(c, today: today, cycleStart: "2026-10-01", spent: 251.5) == nil)          // a new purchase
        #expect(CycleSummary.valid(c, today: CalendarDay(iso: "2026-10-23")!, cycleStart: "2026-10-01", spent: 250.4) == nil)
        #expect(CycleSummary.valid(c, today: today, cycleStart: "2026-10-10", spent: 250.4) == nil)
    }

    @Test("the reply is cleaned (no action block, no em dash) and kept in the encrypted store, other tables untouched")
    func store() throws {
        #expect(CycleSummary.clean("You're on track — groceries lead.\n```json\n{\"action\":\"set_income\"}\n```") == "You're on track, groceries lead.")
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1}],"holdings":[{"id":"h"}]}"#.utf8))
        let c = CycleSummary.Cached(date: "2026-10-22", cycleStart: "2026-10-01", spent: 250.4, text: "On track.")
        let out = try db.settingCycleSummary(c)
        #expect(out.cycleSummary == c)
        #expect(try db.settingCycleSummary(c).settingCycleSummary(c).plaintext.count == out.plaintext.count)   // one row, replaced
        #expect(((try JSONSerialization.jsonObject(with: out.plaintext) as! [String: Any])["holdings"] as! [Any]).count == 1)
    }

    @Test("kind rides along only when asked for: a chat body is unchanged")
    func body() {
        #expect(AskAPI.body(question: "q", history: [], context: "c")["kind"] == nil)
        #expect(AskAPI.body(question: "q", history: [], context: "c", kind: "cycle_check")["kind"] as? String == "cycle_check")
    }
}
