import Testing
import Foundation
@testable import JadeCore

// Pilot fixes group 1 (decisions.md 2026-12-26 "Pilot fixes"; build 6 walk findings 1-4; Flow 15 §2 agreed with
// Design the same day). Made-up names and figures. The cycle starts on the 1st; "today" is 26 Dec unless said.
struct PilotFixesGroup1Tests {
    static let profile = Profile(income: 2050, investGoal: 0, cycleDay: 1, currency: "EUR")

    static func day(_ iso: String) -> CalendarDay { CalendarDay(iso: iso)! }
    static func now(_ d: CalendarDay) -> Date { Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12))! }

    /// Three earlier months of everyday spending (so there is a usual), then this month's imported rows up to `last`.
    static func imported(upTo last: String, extra: [Transaction] = []) -> [Transaction] {
        var t: [Transaction] = []
        for (m, n) in [(9, 1), (10, 2), (11, 3)] {
            for d in stride(from: 2, through: 28, by: 2) {
                t.append(Transaction(id: "h\(n)-\(d)", date: String(format: "2026-%02d-%02d", m, d), amount: 20, category: "groceries", merchant: "Lindenmarkt", source: "import"))
            }
        }
        let end = day(last).day
        for d in stride(from: 2, through: end, by: 2) {
            t.append(Transaction(id: "c\(d)", date: String(format: "2026-12-%02d", d), amount: 20, category: "groceries", merchant: "Lindenmarkt", source: "import"))
        }
        return t + extra
    }
    static let pay = [IncomeEntry(id: "pay", date: "2026-12-01", amount: 2050)]

    static func db(_ p: Profile, _ tx: [Transaction], _ inc: [IncomeEntry]) throws -> JadeDB {
        func json<T: Encodable>(_ v: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(v)) }
        let store: [String: Any] = ["profiles": [try json(p)], "transactions": try json(tx), "incomes": try json(inc)]
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: store))
    }

    static func model(_ tx: [Transaction], income: [IncomeEntry] = pay, today: String = "2026-12-26") -> OverviewModel {
        let d = day(today)
        return OverviewModel(profile: profile, transactions: tx, income: income, banks: [], today: d, now: now(d), currency: "€")
    }

    // MARK: finding 2: a statement that ends early

    @Test func twoDaysOldShowsNothing() {
        let m = Self.model(Self.imported(upTo: "2026-12-24"))
        #expect(m.dataEnd == nil && !m.paceStopped && m.heroAsOf == nil)
    }

    @Test func threeDaysOldStopsThePace() {
        let m = Self.model(Self.imported(upTo: "2026-12-22"))   // newest import on the 22nd, today the 26th: 4 days
        #expect(m.dataEnd == Self.day("2026-12-22"))
        #expect(m.pace == nil && m.paceStopped)
        #expect(m.heroAsOf == "2026-12-22")
        let exact = Self.model(Self.imported(upTo: "2026-12-22"), today: "2026-12-25")   // exactly 3 days
        #expect(exact.dataEnd == Self.day("2026-12-22"))
    }

    @Test func fourteenDaysShowsTheCardFifteenTheBanner() {
        let fourteen = Self.model(Self.imported(upTo: "2026-12-12"))
        #expect(fourteen.paceStopped && fourteen.freshness.state != .stale)
        let fifteen = Self.model(Self.imported(upTo: "2026-12-10"), today: "2026-12-25")
        #expect(fifteen.freshness.state == .stale && !fifteen.paceStopped)   // one message: the banner
        #expect(fifteen.pace == nil)
    }

    @Test func aCoffeeTypedTodayDoesNotCompleteTheStatement() {
        let coffee = Transaction(id: "typed", date: "2026-12-26", amount: 3.4, category: "eating_out", merchant: "Cafe Amsel", source: "manual")
        let m = Self.model(Self.imported(upTo: "2026-12-12", extra: [coffee]))
        #expect(m.dataEnd == Self.day("2026-12-12") && m.paceStopped)
    }

    @Test func handTypedOnlyNeverSeesIt() {
        let typed = (1...10).map { Transaction(id: "m\($0)", date: String(format: "2026-12-%02d", $0), amount: 15, category: "groceries", merchant: "Lindenmarkt", source: "manual") }
        #expect(Self.model(typed).dataEnd == nil)
    }

    @Test func aBankKeepsItsOwnRule() {
        let bank = BankConnection(bankName: "Testbank", lastSynced: "2026-12-26T08:00:00Z")
        #expect(DataEnd.through(transactions: Self.imported(upTo: "2026-12-12"), banks: [bank], rule: CycleRule(day: 1), today: Self.day("2026-12-26")) == nil)
    }

    @Test func theRailStopsAtThatDay() throws {
        let m = Self.model(Self.imported(upTo: "2026-12-12"))
        let rail = try #require(m.rail)
        // days 13 to 25 are not known; the 26th is today
        #expect(rail.bars[12...24].allSatisfy { $0.kind == .future })
        #expect(rail.bars[25].kind == .today)
    }

    @Test func thisMonthsAlertsAreQuiet() throws {
        // spending fast enough for "trending high" and left over low enough for "getting tight", were the data complete
        let big = (1...12).map { Transaction(id: "e\($0)", date: String(format: "2026-12-%02d", $0), amount: 160, category: "groceries", merchant: "Lindenmarkt", source: "import") }
        let db = try Self.db(Self.profile, Self.imported(upTo: "2026-12-01", extra: big), [])
        let ins = Insights.generate(db: db, today: Self.day("2026-12-26"))
        let titles = ins.map(\.title)
        #expect(!titles.contains { $0.contains("tight") || $0.contains("Left over") || $0.contains("trending") || $0.contains("Income") || $0.contains("more than came in") })
    }

    @Test func aBillMayHaveBeenPaidInTheMissingDays() {
        let netflix = Ledger.Due(name: "Netflix", amount: 12.99, lastDate: "2026-11-15")
        let rent = Ledger.Due(name: "Rent", amount: 780, lastDate: "2026-11-03")
        let late = Ledger.Due(name: "Gym", amount: 30, lastDate: "2026-11-28")
        let through = Self.day("2026-12-12"), today = Self.day("2026-12-26")
        #expect(DataEnd.mayHavePaid(netflix, through: through, today: today))
        #expect(!DataEnd.mayHavePaid(rent, through: through, today: today))   // due before the statement ended
        #expect(!DataEnd.mayHavePaid(late, through: through, today: today))   // not due yet
    }

    // MARK: finding 1: expected pay is never money you have

    @Test func expectedPayIsItsOwnLine() {
        let m = Self.model(Self.imported(upTo: "2026-12-24"), income: [])
        #expect(m.ledger.moneyIn == 0 && m.ledger.expectedIn == 2050 && m.ledger.inIsExpected)
        #expect(m.remaining == -240)   // left over says the true thing: €240 out, nothing in yet
        #expect(!m.ledger.isShort)     // and no alert while the pay is still expected
    }

    @Test func payDueInTheMissingDaysMayHaveCome() {
        // the statement ends on 28 Nov; this cycle (from 1 Dec) has no pay: it may have come after
        var tx = Self.imported(upTo: "2026-12-01").filter { !$0.id.hasPrefix("c") }
        tx.append(Transaction(id: "n", date: "2026-11-28", amount: 20, category: "groceries", merchant: "Lindenmarkt", source: "import"))
        let m = Self.model(tx, income: [], today: "2026-12-03")
        #expect(m.dataEnd == Self.day("2026-11-28") && m.payMayHaveCome)
        #expect(!Self.model(Self.imported(upTo: "2026-12-20"), income: []).payMayHaveCome)   // the 1st is covered
    }

    @Test func noPaymentsMeansNoSum() {
        let m = Self.model([], income: Self.pay)
        #expect(m.noPayments)
    }

    // MARK: finding 3: a brand-new app does not warn

    @Test func emptyAppNoAlert() throws {
        let p = Profile(income: 0, investGoal: 0, cycleDay: 1, currency: "EUR")
        #expect(!Insights.generate(db: try Self.db(p, [], []), today: Self.day("2026-12-20")).contains { $0.title.contains("tight") || $0.title.contains("Left over") })
        // income typed, no payments: still no alert
        let db = try Self.db(p, [], Self.pay)
        #expect(!Insights.generate(db: db, today: Self.day("2026-12-20")).contains { $0.title.contains("tight") || $0.title.contains("Left over") })
    }

    @Test func ordinals() {
        #expect(["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "28th"] == [1, 2, 3, 4, 11, 12, 13, 21, 22, 28].map(DayText.ordinal))
    }

    // Design: "Siri reads heroAsOf, so it should follow; please check the widget too."
    @Test func siriAndWidgetAreDated() throws {
        let m = Self.model(Self.imported(upTo: "2026-12-12"))
        #expect(Voice.safeToSpend(m).hasSuffix("That’s as of 12 December."))
        var w = WidgetSummary(currency: "€", remaining: 1, budget: 1, spent: 0, cycleEnd: "2026-12-31", updatedAt: Self.now(Self.day("2026-12-26")), locked: false)
        #expect(w.asOfDay(today: Self.day("2026-12-26")) == nil)
        w.dataAsOf = m.heroAsOf
        #expect(w.asOfDay(today: Self.day("2026-12-26")) == "2026-12-12")
        // a summary written by an older build (no dataAsOf) still decodes
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(w)) as! [String: Any]
        old.removeValue(forKey: "dataAsOf")
        let back = try JSONDecoder().decode(WidgetSummary.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(back.dataAsOf == nil)
    }

    // MARK: verifier round 1 (2026-12-26) and Design's follow-ups

    @Test func endedWithPayInStillQuietsThisMonthsAlerts() throws {
        // the pay is in, so only the "statement ended" rule can keep "getting tight" quiet (mutation: drop `ended ||`)
        let big = (1...12).map { Transaction(id: "e\($0)", date: String(format: "2026-12-%02d", $0), amount: 160, category: "groceries", merchant: "Lindenmarkt", source: "import") }
        let db = try Self.db(Self.profile, Self.imported(upTo: "2026-12-01", extra: big), Self.pay)
        let ended = Insights.generate(db: db, today: Self.day("2026-12-26")).map(\.title)
        #expect(!ended.contains { $0.contains("tight") || $0.contains("Left over") || $0.contains("trending") || $0.contains("more than came in") })
        // the same month with the data complete does speak (so the test above is not quiet for another reason)
        let fresh = Insights.generate(db: db, today: Self.day("2026-12-13")).map(\.title)
        #expect(!fresh.isEmpty)
    }

    @Test func planMakesNoFreeClaimBeforePay() throws {
        let before = try #require(Plan.calc(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-24"), []), today: Self.day("2026-12-26")))
        #expect(before.payExpected)
        let after = try #require(Plan.calc(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-24"), Self.pay), today: Self.day("2026-12-26")))
        #expect(!after.payExpected)
    }

    @Test func noTreatAfterAStatementThatEndsEarly() throws {
        let db = try Self.db(Self.profile, Self.imported(upTo: "2026-12-12"), Self.pay)
        let today = Self.day("2026-12-26")
        #expect(Treat.ask(db: db, record: nil, today: today, now: Self.now(today)) == nil)
    }

    @Test func historyHasNoUsualAfterAStatementThatEndsEarly() throws {
        let ended = try #require(History.whereItGoes(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-12"), Self.pay), offset: 0, today: Self.day("2026-12-26")))
        #expect(ended.usual == nil && ended.slices.allSatisfy { $0.usual == nil })
        let fresh = try #require(History.whereItGoes(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-24"), Self.pay), offset: 0, today: Self.day("2026-12-26")))
        #expect(fresh.usual != nil)
        // a past month keeps its comparison
        #expect(try #require(History.whereItGoes(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-12"), Self.pay), offset: 1, today: Self.day("2026-12-26"))).usual != nil)
    }

    @Test func aBillOnThe31stFallsOnTheLastDayOfAShortMonth() {
        // 31 Oct's bill, statement through 20 Nov: it is due 30 Nov, not 1 Dec
        let bill = Ledger.Due(name: "Insurance", amount: 40, lastDate: "2026-10-31")
        #expect(DataEnd.mayHavePaid(bill, through: Self.day("2026-11-20"), today: Self.day("2026-11-30")))
    }

    @Test func beforePaySentences() {
        let asOf = Self.day("2026-12-12")
        #expect(BeforePay.sentence(out: 240, daysLeft: 5, currency: "€", asOf: nil) == "Nothing has come in yet this cycle. €240 has gone out so far, with 5 days to go.")
        #expect(BeforePay.sentence(out: 240, daysLeft: 1, currency: "€", asOf: nil).hasSuffix("with 1 day to go."))
        #expect(BeforePay.sentence(out: 240, daysLeft: 5, currency: "€", asOf: asOf).hasPrefix("As of "))
        #expect(BeforePay.sentence(moneyIn: 35, out: 240, daysLeft: 5, currency: "€", asOf: nil) == "Your pay isn’t in yet. €35 has come in and €240 has gone out so far, with 5 days to go.")
    }

    @Test func oldWidgetSummariesDecodeWithoutTheNewFlags() throws {
        var s = WidgetSummary(currency: "€", remaining: 100, budget: 2050, spent: 1950, cycleEnd: "2026-12-31", updatedAt: Date(timeIntervalSince1970: 0), locked: false)
        s.noPayments = true
        let back = try JSONDecoder().decode(WidgetSummary.self, from: JSONEncoder().encode(s))
        #expect(back.noPayments == true && back.payExpected == nil)
    }

    @Test func planIsDatedWhenTheStatementEndsEarly() throws {
        let ended = try #require(Plan.calc(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-12"), Self.pay), today: Self.day("2026-12-26")))
        #expect(ended.asOf == "2026-12-12")
        let fresh = try #require(Plan.calc(db: try Self.db(Self.profile, Self.imported(upTo: "2026-12-24"), Self.pay), today: Self.day("2026-12-26")))
        #expect(fresh.asOf == nil)
    }
}
