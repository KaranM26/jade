import Testing
import Foundation
@testable import JadeCore

// Pilot fixes group 4 (decisions.md 2026-12-26 "Pilot fixes"; D-engineering-6 and 9). Made-up figures.
struct PilotFixesGroup4Tests {
    // MARK: D-engineering-6: "a day" keeps the bills still to come back

    @Test func theAppsDayFigureKeepsBillsStillToComeBack() {
        // LedgerTests' worked example: left over 790, Magenta 40 paid last month and not yet this one
        let m = LedgerTests.model()
        #expect(m.ledger.leftOver == 790 && m.ledger.dueTotal == 40 && m.ledger.afterBills == 750)
        #expect(m.perDay == 750 / Double(max(m.days.left, 1)))
        #expect(m.remaining == 790)   // the hero's figure is unchanged: only the day rate keeps the bills back
    }

    @Test func sirisDayFigureSaysTheBills() {
        let m = LedgerTests.model()
        let line = Voice.safeToSpend(m)
        #expect(line.contains("€40") && line.contains("still to come") && !line.contains("budget"))
        #expect(line.contains(Voice.money(m.perDay, m)))
    }

    @Test func noDayFigureWhenTheBillsTakeItAll() throws {
        // left over 30, a 40 bill still to come
        var tx = LedgerTests.october + LedgerTests.november
        tx.append(Transaction(id: "big", date: "2026-11-10", amount: 760, category: "shopping", merchant: "Kleidhaus"))
        let m = LedgerTests.model(tx: tx)
        #expect(m.ledger.leftOver == 30 && m.perDay < 0)
        let line = Voice.safeToSpend(m)
        #expect(line.contains("still to come") && !line.contains("a day"))
    }

    @Test func theWidgetsDayFigureKeepsBillsStillToComeBack() {
        let today = CalendarDay(iso: "2026-12-21")!
        var s = WidgetSummary(currency: "€", remaining: 300, budget: 2050, spent: 1750, cycleEnd: "2026-12-30", updatedAt: Date(), locked: false)
        #expect(s.perDay(today: today) == 30)   // an old blob without the field: as before
        s.stillToCome = 100
        #expect(s.perDay(today: today) == 20)
        let back = try? JSONDecoder().decode(WidgetSummary.self, from: JSONEncoder().encode(s))
        #expect(back?.stillToCome == 100)
    }

    @Test func overNeverSaysBudget() {
        var tx = LedgerTests.october + LedgerTests.november
        tx.append(Transaction(id: "big", date: "2026-11-10", amount: 1000, category: "shopping", merchant: "Kleidhaus"))
        let line = Voice.safeToSpend(LedgerTests.model(tx: tx))
        #expect(line.contains("more has gone out than came in") && !line.contains("budget"))
    }

    // MARK: D-engineering-9: "usual" leaves empty months out

    static func groceries(_ month: Int, _ amount: Double) -> Transaction {
        Transaction(id: "g\(month)", date: String(format: "2026-%02d-02", month), amount: amount, category: "groceries", merchant: "Lindenmarkt")
    }
    static func db(_ tx: [Transaction]) throws -> JadeDB {
        let store: [String: Any] = ["profiles": [["income": 2050, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]],
                                    "transactions": try JSONSerialization.jsonObject(with: JSONEncoder().encode(tx))]
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
    }

    @Test func anEmptyMonthIsNotAveragedIn() throws {
        // September empty, October 100, November 100: usual is 100, not 66.67
        let u = try #require(History.usual(db: try Self.db([Self.groceries(10, 100), Self.groceries(11, 100)]), offset: 0, today: CalendarDay(iso: "2026-12-20")!))
        #expect(u["groceries"] == 100)
    }

    @Test func oneMonthWithSpendingIsNoUsual() throws {
        #expect(History.usual(db: try Self.db([Self.groceries(11, 100)]), offset: 0, today: CalendarDay(iso: "2026-12-20")!) == nil)
    }

    // MARK: verifier 12-26: the insight and the widget blob keep the bills back too

    @Test func theInsightCountsBillsStillToComeAsTight() throws {
        // left over 150 with 11 days left reads fine (13.6 a day); after a 100 bill still to come it is 4.5 a day
        let store: [String: Any] = ["profiles": [["income": 2000, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]],
            "transactions": [["id": "o", "date": "2026-10-18", "amount": 100, "category": "phone_internet", "merchant": "Magenta"],
                             ["id": "n", "date": "2026-11-05", "amount": 1850, "category": "groceries", "merchant": "Lindenmarkt"]],
            "incomes": [["id": "p", "date": "2026-11-01", "amount": 2000]]]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
        let titles = Insights.generate(db: db, today: CalendarDay(iso: "2026-11-20")!).map(\.title)
        #expect(titles.contains("Getting tight") && !titles.contains("Left over so far"))
    }

    @Test func theWidgetBlobCarriesTheBills() {
        let s = WidgetSummary.of(LedgerTests.model(), locked: false)
        #expect(s.stillToCome == 40 && s.remaining == 790)
    }
}
