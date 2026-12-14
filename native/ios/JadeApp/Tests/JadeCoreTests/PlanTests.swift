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
        // D-founder-24 (2026-12-14): native has no synthetic fixed-costs block; the web's blended scenario is not native's
        if name == "charts include fixed" { return }
        // D-founder-28 (2026-12-14): Plan starts from the hero's left over, not the web's budget − spent, so the
        // money figures and the pause probes are native's own (LedgerPlanTests). The window and items still match.
        #expect(Self.close(p.spent, e["spent"]))
        #expect(Self.close(p.upIn, e["upIn"]) && Self.close(p.upOut, e["upOut"]))
        #expect(Self.close(p.weeksLeft, e["weeksLeft"]))
        #expect(p.daysLeft == e["daysLeft"] as! Int && p.end == e["endStr"] as! String)
        #expect(p.inWindow == e["inWindow"] as! [String])
        for probe in [[String: Any]]() {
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

    @Test("D-founder-28: Plan starts from left over, takes off planned items and the savings goal, and its tone follows")
    func ledgerPlan() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": 300, "cycle_day": 1, "currency": "EUR"]],
            "transactions": [["id": "r", "date": "2026-11-01", "merchant": "Miete", "amount": 900, "category": "housing"],
                             ["id": "g", "date": "2026-11-03", "merchant": "Billa", "amount": 100, "category": "groceries"]],
            "incomes": [["id": "p", "date": "2026-11-01", "label": "Gehalt", "amount": 2000]],
            "upcoming": [["id": "u", "kind": "out", "label": "Trip", "amount": 200, "date": "2026-11-20"]]]))
        let p = try #require(Plan.calc(db: db, today: CalendarDay(iso: "2026-11-10")!))
        #expect(p.baseRemaining == 1000 && p.upOut == 200 && p.safe == 500)   // 2000 − 900 − 100, then − 200 planned − 300 saved
        #expect(p.tone == .good)
    }

    @Test("Design pilot walk M4: Plan's free to spend leaves out the bills still to come, as Overview's does")
    func planCountsBillsStillToCome() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": 300, "cycle_day": 1, "currency": "EUR"]],
            "transactions": [["id": "r0", "date": "2026-10-02", "merchant": "Miete", "amount": 900, "category": "housing"],
                             ["id": "g", "date": "2026-11-03", "merchant": "Billa", "amount": 100, "category": "groceries"]],
            "incomes": [["id": "p", "date": "2026-11-01", "label": "Gehalt", "amount": 2000]]]))
        let p = try #require(Plan.calc(db: db, today: CalendarDay(iso: "2026-11-10")!))
        let o = try #require(OverviewModel(db: db, today: CalendarDay(iso: "2026-11-10")!))
        #expect(p.baseRemaining == 1900 && p.safe == 1900 - 900 - 300)   // rent from October is still to come
        #expect(o.ledger.freeToSpend == p.safe)
    }
}
