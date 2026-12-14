import Testing
import Foundation
@testable import JadeCore

// D-founder-34 (Pilot tester, 2026-12-15): the hero's number is earlier cycles' left over carried into this one.
struct CarryOverTests {
    static let p = Profile(income: 2000, investGoal: 0, cycleDay: 1)
    static let today = CalendarDay(iso: "2026-12-15")!
    static func tx(_ id: String, _ d: String, _ a: Double, excluded: Bool? = nil) -> JadeCore.Transaction {
        JadeCore.Transaction(id: id, date: d, amount: a, category: "groceries", merchant: "Billa", excluded: excluded)
    }
    static func model(_ tx: [JadeCore.Transaction], _ inc: [IncomeEntry]) -> OverviewModel {
        OverviewModel(profile: p, transactions: tx, income: inc, banks: [], today: today, now: Date())
    }

    @Test("earlier cycles' in − out add up; this cycle's left over stays its own; the hero shows both together")
    func runs() {
        let m = Self.model([Self.tx("o1", "2026-10-05", 1500), Self.tx("n1", "2026-11-05", 1800), Self.tx("d1", "2026-12-03", 2600),
                            Self.tx("mv", "2026-11-20", 900, excluded: true)],
                           [IncomeEntry(id: "i1", date: "2026-10-01", amount: 2000), IncomeEntry(id: "i2", date: "2026-11-01", amount: 2000),
                            IncomeEntry(id: "i3", date: "2026-12-01", amount: 2000)])
        #expect(abs((m.carriedOver ?? 0) - 700) < 0.001)   // Oct +500, Nov +200, the moved 900 counts as neither
        #expect(abs(m.remaining + 600) < 0.001)             // December alone: dipped into savings
        #expect(abs(m.runningTotal - 100) < 0.001)           // what she still has, by Jade's book
    }

    @Test("no earlier data: nothing carried, the hero is this cycle alone")
    func none() {
        let m = Self.model([Self.tx("d1", "2026-12-03", 100)], [IncomeEntry(id: "i3", date: "2026-12-01", amount: 2000)])
        #expect(m.carriedOver == nil && m.runningTotal == m.remaining)
    }

    @Test("an empty cycle between two with data adds nothing and does not stop the count")
    func gap() {
        let m = Self.model([Self.tx("a", "2026-08-05", 100)], [IncomeEntry(id: "i", date: "2026-08-01", amount: 300)])
        #expect(abs((m.carriedOver ?? 0) - 200) < 0.001)
    }
}
