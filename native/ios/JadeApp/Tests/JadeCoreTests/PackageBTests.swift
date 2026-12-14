import Foundation
import Testing
@testable import JadeCore

/// Package B (2026-11-25): plainer words, one message where there were two, no amount changes.
/// Android's PackageBTest asserts the same values.
struct PackageBTests {
    static func rec(_ start: String, _ end: String, budget: Double, actual: Double) -> CycleRecord {
        CycleRecord(start: start, end: end, budget: budget, actual: actual, verdict: actual <= budget ? "under" : "over", top: [], closedAt: nil)
    }

    @Test func stageWordsAtEveryBandEdge() {
        let want: [(Double, String, String)] = [
            (0, "Just starting", "Every euro you keep counts."), (0.099, "Just starting", "Every euro you keep counts."),
            (0.10, "Building up", "A small start. Keep going."), (0.299, "Building up", "A small start. Keep going."),
            (0.30, "Under way", "A good part of your goal is saved."), (0.549, "Under way", "A good part of your goal is saved."),
            (0.55, "Over halfway", "More than half of your goal is saved."), (0.849, "Over halfway", "More than half of your goal is saved."),
            (0.85, "Well covered", "At or close to your goal."), (1, "Well covered", "At or close to your goal."),
        ]
        for (h, title, line) in want { #expect(Savings.tier(h).title == title && Savings.tier(h).line == line, "\(h)") }
        // the keys (and so the bands) are unchanged
        #expect([0, 0.1, 0.3, 0.55, 0.85].map { Savings.tier($0).key } == ["tree.t1", "tree.t2", "tree.t3", "tree.t4", "tree.t5"])
    }

    @Test func aRaiseIsNotShrinking() throws {
        // X17 / repro D7: €3,000 cash; income 2,300 -> 3,300 moves health 50% -> 33%, cash does not move
        func health(_ income: Double) throws -> Savings.Health {
            let o: [String: Any] = ["profiles": [["id": "p", "income": income, "invest_goal": 300, "cycle_day": 1, "currency": "EUR", "savings_extra": 3000]],
                                    "transactions": [], "incomes": []]
            return Savings.health(try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o)))
        }
        let before = try health(2300), after = try health(3300)
        #expect(before.net == after.net && after.h < before.h)
        #expect(SavingsTree.change(lastCash: before.net, nowCash: after.net, currency: "EUR") == .same)
    }

    @Test func onePaceMessage() throws {
        // X4 / repro A9: budget 1,000, day 10 of 30, spent 400; the last three cycles each spent 500 by day 10
        var tx: [[String: Any]] = [["id": "now", "date": "2026-11-05", "amount": 400, "category": "shopping", "merchant": "M"]]
        for (k, d) in ["2026-08-05", "2026-09-05", "2026-10-05"].enumerated() { tx.append(["id": "p\(k)", "date": d, "amount": 500, "category": "shopping", "merchant": "M"]) }
        func db(_ rows: [[String: Any]]) throws -> JadeDB {
            try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["id": "p", "income": 1000, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]],
                                                                         "transactions": rows, "incomes": []]))
        }
        let today = CalendarDay(iso: "2026-11-10")!
        let pace = [Insights.t("ins.pace.titleAhead"), Insights.t("ins.pace.titleUnder")]
        let withHistory = try db(tx)
        #expect(OverviewModel(db: withHistory, today: today)?.pace?.mood == .slow)          // "€100 less than usual"
        #expect(!Insights.generate(db: withHistory, today: today).contains { pace.contains($0.title) })
        // no history yet: the even line is the only pace message, as before
        let fresh = try db([tx[0]])
        #expect(OverviewModel(db: fresh, today: today)?.pace == nil)
        #expect(!Insights.generate(db: fresh, today: today).contains { pace.contains($0.title) })   // D-founder-28: no history, no pace line
    }

    @Test func remindersQuoteNoAmount() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        let today = CalendarDay(iso: "2026-11-20")!
        var i = Nudges.Input(now: cal.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 10))!, calendar: cal, rule: CycleRule(day: 1), viewBudget: 1500,
                             days: CycleDays(total: 30, passed: 20, left: 11, isCurrent: true, start: today, end: today), spent: 1600,
                             transactionCount: 10, setupDeferred: nil, banks: [], upcoming: [], currency: "€")
        i.ledger = Ledger(moneyIn: 1500, inIsExpected: false, bills: 0, everyday: 1600, stillToCome: [], savingsGoal: 0)
        let got = Nudges.schedule(i, ruleOn: { ["cycle_start", "weekly", "edge"].contains($0) }, quiet: .init(on: false))
        #expect(Set(got.map { $0.id.prefix(4) }) == ["cycl", "week", "edge"])
        for n in got { #expect(!n.body.contains("€") && n.body.range(of: #"\d"#, options: .regularExpression) == nil, "\(n.id): \(n.body)") }
        #expect(got.first { $0.id == "edge" }?.body == "More has gone out than came in this cycle. See where it went.")
    }

    @Test func recapWords() {
        #expect(Recap.harvest(for: Self.rec("2026-10-01", "2026-10-31", budget: 1000, actual: 960), currency: "€")?.line == "€40 under budget.")
        // a reset with a best of one cycle reads in the singular, and says the best once
        let h = [Self.rec("2026-09-01", "2026-09-30", budget: 1000, actual: 900), Self.rec("2026-10-01", "2026-10-31", budget: 1000, actual: 1100)]
        let streak = Recap.cards(for: h[1], history: h, transactions: [], currency: "€").first { $0.kind == .streak }
        #expect(streak?.label == "Your streak")
        #expect(streak?.line == "New start. Your best is one cycle.")
        #expect(streak?.sub == "")
    }
}
