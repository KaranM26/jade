import Testing
import Foundation
@testable import JadeCore

// The cycle the user joined in starts the day they joined, with its budget cut to the days it has
// (Karan, 2026-10-29): joining on the 29th with a 1st-of-month cycle is 3 days, not a month's money over 3 days.
struct FirstCycleTests {
    let day = { (s: String) in CalendarDay(iso: s)! }

    @Test func theCycleJoinedInStartsThatDay() {
        let rule = CycleRule(day: 1, firstFrom: day("2026-10-29"))
        let b = CycleBounds.offset(0, rule: rule, today: day("2026-10-29"))
        #expect(b.start.iso == "2026-10-29" && b.end.iso == "2026-10-31")
        #expect(abs(b.share - 3.0 / 31) < 1e-12)
        let d = CycleDays.of(b, isCurrent: true, today: day("2026-10-29"))
        #expect(d.total == 3 && d.left == 3 && d.passed == 1)
    }

    @Test func otherCyclesAreWhole() {
        let rule = CycleRule(day: 1, firstFrom: day("2026-10-29"))
        let next = CycleBounds.offset(0, rule: rule, today: day("2026-11-05"))
        #expect(next.start.iso == "2026-11-01" && next.end.iso == "2026-11-30" && next.share == 1)
        let before = CycleBounds.offset(1, rule: rule, today: day("2026-10-29"))
        #expect(before.start.iso == "2026-09-01" && before.share == 1)
        // joining ON the cycle day changes nothing
        let onDay = CycleBounds.offset(0, rule: CycleRule(day: 1, firstFrom: day("2026-11-01")), today: day("2026-11-01"))
        #expect(onDay.start.iso == "2026-11-01" && onDay.share == 1)
    }

    @Test func theBudgetIsCutButNotTheExtra() {
        let p = Profile(income: 2600, investGoal: 130, cycleDay: 1, fixedExpenses: [FixedExpense(label: "Rent", amount: 780)])
        let b = CycleBounds.offset(0, rule: CycleRule(day: 1, firstFrom: day("2026-10-29")), today: day("2026-10-29"))
        let budget = Budget(profile: p).with(extra: 100).sharing(b)
        #expect(abs(budget.ccBudget - ((2600 - 780 - 130) * 3.0 / 31 + 100)) < 1e-9)
        var q = p; q.chartsIncludeFixed = true
        #expect(abs(Budget(profile: q).sharing(b).viewBudget - (2600 - 130) * 3.0 / 31) < 1e-9)
        #expect(Budget(profile: p).viewBudget == 1690)                     // no bounds, no cut
    }

    @Test func onboardingRecordsTheDayAndFirstLookShowsTheCutBudget() throws {
        var d = Onboarding.Draft()
        d.goals = ["budgeting"]; d.income = 2600; d.cycleDay = 1
        let today = day("2026-10-29")
        let db = try Onboarding.finish(d, into: JadeDB.empty(), today: today)
        #expect(db.profile?.firstCycleFrom == "2026-10-29")
        let m = try #require(OverviewModel(db: db, today: today))
        #expect(m.days.left == 3)
        #expect(abs(m.budget.viewBudget - 2600 * 3.0 / 31) < 1e-9)      // ≈ €252, not €2600
        #expect(abs(m.perDay - 2600.0 / 31) < 0.01)                      // ≈ €84 a day, as a full cycle would give (remaining is in cents)
    }

    @Test func theJoinDayIsNotAnEarlySalary() {
        let rule = CycleRule(day: 1, firstFrom: day("2026-10-29"))
        #expect(Payday.learnedStart(rule, today: day("2026-10-29")) == nil)
    }
}

extension FirstCycleTests {
    @Test func noIncomeWarningInTheCycleJoinedIn() throws {
        var d = Onboarding.Draft()
        d.goals = ["budgeting"]; d.income = 2600; d.cycleDay = 1
        let db = try Onboarding.finish(d, into: JadeDB.empty(), today: day("2026-10-29"))
        #expect(!Insights.generate(db: db, today: day("2026-10-29")).contains { $0.title == "Income below normal" })
        // a whole cycle with no salary still warns
        #expect(Insights.generate(db: db, today: day("2026-11-20")).contains { $0.title == "Income below normal" })
    }
}
