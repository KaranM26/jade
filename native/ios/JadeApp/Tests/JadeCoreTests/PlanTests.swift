import Testing
import Foundation
@testable import JadeCore

// G1 + D9. The vectors are the real JS (gen_plan_vectors.mjs): planCalc's figures, which
// items fall in the window, the pause threshold, and the pause moment's two numbers.

struct PlanTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "plan_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }

    static func db(_ s: [String: Any]) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [s["profile"]!], "transactions": s["tx"]!, "upcoming": s["upcoming"]!]))
    }
    static func close(_ a: Double, _ b: Any?) -> Bool { abs(a - (b as! Double)) < 1e-9 }

    @Test("every scenario matches the real planCalc and pause moment", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let p = try #require(Plan.calc(db: try Self.db(s), today: CalendarDay(iso: s["today"] as! String)!))
        #expect(Self.close(p.budget, e["budget"]) && Self.close(p.spent, e["spent"]))
        #expect(Self.close(p.baseRemaining, e["baseRemaining"]))
        #expect(Self.close(p.upIn, e["upIn"]) && Self.close(p.upOut, e["upOut"]))
        #expect(Self.close(p.safe, e["safe"]) && Self.close(p.perWeek, e["perWeek"]) && Self.close(p.weeksLeft, e["weeksLeft"]))
        #expect(p.daysLeft == e["daysLeft"] as! Int && p.end == e["endStr"] as! String)
        #expect(p.inWindow == e["inWindow"] as! [String])
        #expect(Self.close(Plan.pauseThreshold(p), e["threshold"]))
        for probe in e["pauses"] as! [[String: Any]] {
            let kind = probe["kind"] as! String, amount = probe["amount"] as! Double
            #expect(Plan.needsPause(kind: kind, amount: amount, plan: p) == probe["pauses"] as! Bool, "\(amount)")
            guard probe["pauses"] as! Bool else { continue }
            let m = Plan.pause(amount: amount, plan: p)
            // "€953" / "-€667": the web's toFixed(0) of what is left
            let after = (m.after < 0 ? "-" : "") + "€" + JSNumber.toFixed(abs(m.after), 0)
            #expect(after == probe["after"] as! String, "\(amount)")
            // native leaves the days sentence out when under €1/day is left (the web says "380 days")
            if p.baseRemaining / Double(max(p.daysLeft, 1)) >= 1 { #expect(m.days == probe["days"] as? Int, "\(amount)") }
            else { #expect(m.days == nil) }
        }
    }

    @Test("adding and removing an item; amounts stored as text still count")
    func writes() throws {
        let start = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR"}],"transactions":[],"upcoming":[{"id":"x","kind":"in","label":"Refund","amount":"45.5","date":"2026-10-20"}]}"#.utf8))
        #expect(start.upcoming.map(\.amount) == [45.5])
        let added = try start.addingUpcoming(kind: "out", label: "Trip", amount: -5, date: "2026-10-23")
        #expect(added.upcoming.count == 2 && added.upcoming[1].amount == 0 && added.upcoming[1].kind == "out")
        let removed = try added.deletingUpcoming(id: "x")
        #expect(removed.upcoming.map(\.label) == ["Trip"])
    }

    @Test("the tone follows the web's thresholds")
    func tone() throws {
        let s = Self.scenarios.first { $0["name"] as? String == "over" }!
        #expect(Plan.calc(db: try Self.db(s), today: CalendarDay(iso: s["today"] as! String)!)!.tone == .bad)
        let small = Self.scenarios.first { $0["name"] as? String == "cycle day 15, small budget" }!
        #expect(Plan.calc(db: try Self.db(small), today: CalendarDay(iso: small["today"] as! String)!)!.tone == .warn)
    }
}
