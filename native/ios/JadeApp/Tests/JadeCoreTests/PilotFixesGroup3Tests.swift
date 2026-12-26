import Testing
import Foundation
@testable import JadeCore

// Pilot fixes group 3 (decisions.md 2026-12-26 "Pilot fixes"; build 6 walk; rules agreed with Design the same day).
// Made-up figures.
struct PilotFixesGroup3Tests {
    static func pay(_ iso: String, _ amount: Double = 2050) -> IncomeEntry { IncomeEntry(id: iso, date: iso, amount: amount) }
    static func profile(income: Double = 2050, day: Int = 1) -> Profile { Profile(income: income, investGoal: 0, cycleDay: day, currency: "EUR") }

    // MARK: finding 10: offer to start the month on pay day

    @Test func payOnThe25th27th27thWithIncomeTypedIn() {
        // Payday learns the early 25th, so the 27th fits every pay on its start
        let pays = [Self.pay("2026-09-27"), Self.pay("2026-10-25"), Self.pay("2026-11-27")]
        #expect(PaydayStart.suggestion(profile: Self.profile(), incomes: pays) == 27)
    }

    @Test func payOnThe25th27th27thWithoutIncomeTypedIn() {
        // since Design 12-26 the salary is learned with no income typed too, so the answer matches the typed case
        let pays = [Self.pay("2026-09-27"), Self.pay("2026-10-25"), Self.pay("2026-11-27")]
        #expect(PaydayStart.suggestion(profile: Self.profile(income: 0), incomes: pays) == 27)
    }

    @Test func skippingIncomeNoLongerMakesANormalMonthALoss() throws {
        // Design's setup check: pay day 28, pay landed Fri 27 Nov, learning on, no income typed
        let store: [String: Any] = ["profiles": [["income": 0, "invest_goal": 0, "cycle_day": 28, "currency": "EUR"]],
            "incomes": [["id": "p", "date": "2026-11-27", "amount": 3180]],
            "transactions": [["id": "r", "date": "2026-11-29", "amount": 1800, "category": "housing", "merchant": "Hausverwaltung"]]]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
        let m = try #require(OverviewModel(db: db, today: CalendarDay(iso: "2026-12-10")!))
        #expect(m.days.start.iso == "2026-11-27" && m.ledger.moneyIn == 3180 && m.ledger.leftOver == 1380)
    }

    @Test func theSuggestedDayReallyPutsEachPayAtTheStart() throws {
        let pays = [Self.pay("2026-09-27"), Self.pay("2026-10-25"), Self.pay("2026-11-27")]
        for income in [2050.0, 0] {
            let p = Self.profile(income: income)
            let day = try #require(PaydayStart.suggestion(profile: p, incomes: pays))
            let rule = Payday.rule(day: day, learn: true, income: income, incomes: pays)
            for e in pays {
                let d = CalendarDay(iso: e.date)!
                let start = CycleBounds.offset(0, rule: rule, today: d).start
                #expect(d.serial - start.serial >= 0 && d.serial - start.serial <= 3)
            }
        }
    }

    @Test func noQuestionWhenTheMonthAlreadyStartsWithPay() {
        let pays = [Self.pay("2026-10-27"), Self.pay("2026-11-27")]
        #expect(PaydayStart.suggestion(profile: Self.profile(day: 27), incomes: pays) == nil)
        // start on the 28th with pay on the 27th: Payday already moves the start a day early
        #expect(PaydayStart.suggestion(profile: Self.profile(day: 28), incomes: pays) == nil)
    }

    @Test func noQuestionWithTwoSeparatePayDays() {
        let pays = [Self.pay("2026-10-01", 1100), Self.pay("2026-10-15", 1000), Self.pay("2026-11-01", 1100), Self.pay("2026-11-16", 1000)]
        #expect(PaydayStart.suggestion(profile: Self.profile(income: 0, day: 20), incomes: pays) == nil)
    }

    @Test func noQuestionFromOneMonth() {
        #expect(PaydayStart.suggestion(profile: Self.profile(), incomes: [Self.pay("2026-11-27")]) == nil)
    }

    @Test func smallPaymentsAreNotSalary() {
        let refunds = [Self.pay("2026-10-27", 40), Self.pay("2026-11-27", 35)]
        #expect(PaydayStart.suggestion(profile: Self.profile(), incomes: refunds) == nil)
    }

    @Test func daysAcrossTheMonthEndAreOnePayDay() {
        #expect(PaydayStart.distance(30, 2) == 3 && PaydayStart.distance(27, 28) == 1)
        // the 30th and the 1st: one pay day, offered (not refused as two)
        let pays = [Self.pay("2026-09-30"), Self.pay("2026-11-01"), Self.pay("2026-11-30")]
        #expect(PaydayStart.suggestion(profile: Self.profile(income: 0, day: 15), incomes: pays) != nil)
    }

    // MARK: finding 12: under a week left, the total

    @Test func underAWeekThePlanShowsTheTotal() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2050,"invest_goal":0,"cycle_day":1,"currency":"EUR","fixed_expenses":[]}],"incomes":[{"id":"p","date":"2026-12-01","amount":2050}],"transactions":[{"id":"a","date":"2026-12-03","amount":40,"category":"groceries","merchant":"Lindenmarkt"}]}"#.utf8))
        let late = try #require(Plan.calc(db: db, today: CalendarDay(iso: "2026-12-27")!))
        #expect(late.showsTotal && late.end == "2026-12-31")
        let early = try #require(Plan.calc(db: db, today: CalendarDay(iso: "2026-12-10")!))
        #expect(!early.showsTotal)
    }

    // MARK: finding 6, Design 12-26: a typed bank balance is marked, not recognised by its name

    @Test func aTypedBankBalanceKeepsItsMarkWhenRenamed() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2050,"invest_goal":0,"cycle_day":1,"currency":"EUR"}]}"#.utf8))
        let saved = try db.settingSavingsExtras([Savings.Extra(id: "b", label: "Bank account", amount: 0, currency: "EUR", kind: "bank"),
                                                 Savings.Extra(id: "c", label: "Cash", amount: 120, currency: "EUR")])
        var list = Savings.extras(saved)
        #expect(list.map(\.isBank) == [true, false] && list[0].amount == 0)   // a typed 0 is a known balance
        list[0].label = "Bankkonto Lindenbank"
        let renamed = Savings.extras(try saved.settingSavingsExtras(list))
        #expect(renamed[0].isBank && renamed[0].label == "Bankkonto Lindenbank")
        // the mark is in the store's own JSON, so backup and restore carry it
        let row = ((try JSONSerialization.jsonObject(with: renamed.isEmpty ? Data() : try saved.settingSavingsExtras(list).plaintext) as! [String: Any])["profiles"] as! [[String: Any]])[0]
        #expect(((row["savings_extras"] as! [[String: Any]])[0]["kind"] as? String) == "bank")
    }
}
