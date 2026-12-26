import Foundation
import Testing
@testable import JadeCore

/// H6: what Siri and the Shortcuts app say. Built from plain OverviewModels, so the hero's own
/// numbers are what is read out.
@Suite struct VoiceTests {
    /// €1000 cycle from the 1st; `spent` spread over one fresh transaction today.
    static func model(spent: Double, today: String, synced: String? = nil, currency: String? = nil) -> OverviewModel {
        let p = Profile(income: 1000, investGoal: 0, cycleDay: 1, currency: currency)
        let tx = spent == 0 ? [] : [Transaction(id: "t", date: synced ?? today, amount: spent, category: "groceries", merchant: "Shop")]
        let d = CalendarDay(iso: today)!
        let now = Calendar.current.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12))!
        // the €1000 pay has come in (walk finding 1: expected pay is never counted as money you have)
        let pay = [IncomeEntry(id: "pay", date: String(today.prefix(8)) + "01", amount: 1000)]
        return OverviewModel(profile: p, transactions: tx, income: pay, banks: [], today: d, now: now,
                             currency: AskContext.currencySymbol(currency ?? "EUR"))
    }

    // Walk finding 1: before the pay arrives, nothing is "over" and the plan's pay is not read out as money you have.
    @Test func beforePayArrives() {
        let p = Profile(income: 1000, investGoal: 0, cycleDay: 1, currency: nil)
        let d = CalendarDay(iso: "2026-10-20")!
        let now = Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 20, hour: 12))!
        let m = OverviewModel(profile: p, transactions: [Transaction(id: "t", date: "2026-10-20", amount: 400, category: "groceries", merchant: "Shop")],
                              income: [], banks: [], today: d, now: now, currency: "€")
        #expect(Voice.safeToSpend(m) == "Nothing has come in yet this cycle. €400 has gone out so far, with 12 days to go.")
    }

    @Test func underBudget() {
        // 31-day October, the 20th: 12 days left including today; 600 left → 50 a day
        #expect(Voice.safeToSpend(Self.model(spent: 400, today: "2026-10-20")) == "€600 left for 12 days, about €50 a day.")
    }
    @Test func overAndExactlyUsed() {
        #expect(Voice.safeToSpend(Self.model(spent: 1100.4, today: "2026-10-20")) == "€100 more has gone out than came in, with 12 days to go.")
        #expect(Voice.safeToSpend(Self.model(spent: 1000, today: "2026-10-20")) == "Nothing is left over this cycle, with 12 days to go.")
    }
    @Test func lastDay() {
        #expect(Voice.safeToSpend(Self.model(spent: 900, today: "2026-10-31")) == "€100 left, and today is the last day of this cycle.")
        #expect(Voice.daysLeft(Self.model(spent: 0, today: "2026-10-31")) == "Today is the last day of this cycle. The next one starts tomorrow.")
    }
    @Test func daysLeftSingularAndPlural() {
        #expect(Voice.daysLeft(Self.model(spent: 0, today: "2026-10-20")) == "12 days left in this cycle, including today. It ends on 31 October.")
        #expect(Voice.daysLeft(Self.model(spent: 0, today: "2026-10-30")) == "2 days left in this cycle, including today. It ends on 31 October.")
    }
    @Test("the profile's currency is said, not a hard-coded euro") func currency() {
        #expect(Voice.safeToSpend(Self.model(spent: 400, today: "2026-10-20", currency: "GBP")) == "£600 left for 12 days, about £50 a day.")
    }
    @Test("a stale number is said with the day it is as of") func stale() {
        // newest transaction 20 days back on a file rail (stale after 14) but inside the cycle → not a lapse
        let m = Self.model(spent: 400, today: "2026-10-25", synced: "2026-10-05")
        #expect(m.lapse == nil && m.heroAsOf != nil)
        #expect(Voice.safeToSpend(m).hasSuffix(" That’s as of 5 October."))
    }
    @Test("a lapsed store is not read out as current") func lapsed() {
        let m = Self.model(spent: 400, today: "2026-10-25", synced: "2026-07-02")
        #expect(m.lapse != nil)
        #expect(Voice.safeToSpend(m) == "Your numbers haven’t been updated since 2 July. Open Jade to bring them up to date.")
    }
    @Test func closed() {
        #expect(Voice.closed(.locked) == "Jade is locked. Open it to see your numbers.")
        #expect(!Voice.closed(.noData).contains("€0"))
    }
    @Test("a profile with no currency stays €") func noCurrency() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":1000,"invest_goal":0,"cycle_day":1}]}"#.utf8))
        #expect(OverviewModel(db: db)?.currency == "€")
    }
    @Test("OverviewModel(db:) carries the profile's currency (it used to fall back to €)") func dbCurrency() throws {
        let json = #"{"profiles":[{"income":1000,"invest_goal":0,"cycle_day":1,"currency":"USD"}],"transactions":[]}"#
        let db = try JadeDB(plaintext: Data(json.utf8))
        #expect(OverviewModel(db: db)?.currency == "$")
    }
}
