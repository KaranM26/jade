import Testing
import Foundation
@testable import JadeCore

// Flow 16 shorter setup (D-research-2 S1–S7, Karan 2026-12-26). Made-up names and figures.
struct ShorterSetupTests {
    static func empty() throws -> JadeDB { try JadeDB(plaintext: Data(#"{"profiles":[]}"#.utf8)) }
    static func draft() -> Onboarding.Draft {
        var d = Onboarding.Draft()
        d.name = "Mara"; d.country = "AT"; d.goals = ["saving", "budgeting"]; d.cycleDay = 28
        d.income = 2050; d.stability = "varies"; d.gap = "family"
        d.fixed = [FixedExpense(label: "Rent", amount: 780), FixedExpense(label: "Internet", amount: 40), FixedExpense(label: "Phone", amount: 20)]
        d.save = 200
        return d
    }
    static func row(_ db: JadeDB) throws -> [String: Any] {
        ((try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any])["profiles"] as! [[String: Any]])[0]
    }

    @Test func thePlanSumIsInLessBillsLessSaving() {
        let d = Self.draft()
        #expect(d.everythingElse == 1010 && Onboarding.cycleBudget(d) == 1010 && d.hasPlan)   // Flow 16 step 6: 2,050 − 840 − 200
    }

    @Test func everyAnswerIsSavedOnce() throws {
        let db = try Onboarding.finish(Self.draft(), into: Self.empty(), today: CalendarDay(iso: "2026-12-26")!)
        let p = try #require(db.profile), r = try Self.row(db)
        #expect(p.income == 2050 && p.cycleDay == 28 && p.fixedExpenses?.count == 3)
        #expect(p.investGoal == 200)   // S6: the saving typed is the plan's goal; nothing is set for anyone silently
        #expect(p.incomeStability == "varies" && p.incomeGap == "family")   // S7
        #expect(r["income_stability"] as? String == "varies" && r["income_gap"] as? String == "family")
    }

    @Test func skippedQuestionsWriteNothing() throws {
        var d = Self.draft(); d.income = 0; d.stability = nil; d.gap = nil; d.save = 0; d.fixed = []
        #expect(!d.hasPlan)   // step 6: "No plan yet", never a €0
        let db = try Onboarding.finish(d, into: Self.empty())
        let r = try Self.row(db)
        #expect(r["income_stability"] == nil && r["income_gap"] == nil && db.profile?.investGoal == 0)
    }

    @Test func savingAboveIncomeShowsBelowZero() {
        var d = Self.draft(); d.save = 2500
        #expect(d.everythingElse < 0 && d.save > d.income)
    }

    @Test func thePlanChangesNoLedgerNumber() throws {
        // Flow 16 check: typing any plan figure changes nothing in money in, money out or left over
        let base = try Onboarding.finish(Self.draft(), into: Self.empty(), today: CalendarDay(iso: "2026-12-26")!)
        var other = Self.draft(); other.income = 9000; other.save = 3000; other.fixed = []
        let alt = try Onboarding.finish(other, into: Self.empty(), today: CalendarDay(iso: "2026-12-26")!)
        func withPay(_ db: JadeDB) throws -> JadeDB {
            var o = try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any]
            o["incomes"] = [["id": "p", "date": "2026-12-28", "amount": 1900]]
            o["transactions"] = [["id": "t", "date": "2026-12-29", "amount": 64.5, "category": "groceries", "merchant": "Lindenmarkt"]]
            return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
        }
        let today = CalendarDay(iso: "2026-12-30")!
        let a = try #require(OverviewModel(db: withPay(base), today: today)), b = try #require(OverviewModel(db: withPay(alt), today: today))
        #expect(a.ledger.moneyIn == b.ledger.moneyIn && a.ledger.out == b.ledger.out && a.ledger.leftOver == b.ledger.leftOver)
    }

    @Test func veryIrregularPayHasNoDay() throws {
        // S7's first use: with "very irregular", the plan's pay shows without a date
        var d = Self.draft(); d.stability = "irregular"
        let db = try Onboarding.finish(d, into: Self.empty(), today: CalendarDay(iso: "2026-12-26")!)
        let m = try #require(OverviewModel(db: db, today: CalendarDay(iso: "2026-12-30")!))
        #expect(m.ledger.expectedIn != nil && !m.ledger.expectedOnDay)
        let steady = try #require(OverviewModel(db: try Onboarding.finish(Self.draft(), into: Self.empty(), today: CalendarDay(iso: "2026-12-26")!), today: CalendarDay(iso: "2026-12-30")!))
        #expect(steady.ledger.expectedOnDay)
    }

    @Test func oldProfilesStillOpen() throws {
        // set up before Flow 16: no stability or gap stored
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2050,"invest_goal":0,"cycle_day":1,"currency":"EUR"}]}"#.utf8))
        #expect(db.profile?.incomeStability == nil && db.profile?.payDayIsLoose == false)
    }

    @Test func theAnswersSurviveReset() throws {
        let db = try Onboarding.finish(Self.draft(), into: Self.empty())
        let reset = try db.resettingData()
        #expect(reset.profile?.incomeStability == "varies" && reset.profile?.incomeGap == "family" && reset.profile?.investGoal == 200)
    }

    @Test func theAnswersSurviveBackupAndRestore() throws {
        let db = try Onboarding.finish(Self.draft(), into: Self.empty())
        let back = try DeviceStore.decode(portableFile: Backup.portable(db, passphrase: "correct horse"), passphrase: "correct horse").db
        #expect(back.profile?.incomeStability == "varies" && back.profile?.incomeGap == "family" && back.profile?.investGoal == 200)
    }

    @Test func settingsChangesHowSteadyAndGap() throws {
        // Design 12-26: Settings -> Budget gets both; "Not answered" clears the stored answer
        let db = try Onboarding.finish(Self.draft(), into: Self.empty())
        var b = SettingsEdit.BudgetDraft(try #require(db.profile))
        #expect(b.stability == "varies" && b.gap == "family" && b.hasPlan)
        b.stability = "irregular"; b.gap = nil
        let out = try db.settingProfileFields(SettingsEdit.budgetFields(b))
        #expect(out.profile?.incomeStability == "irregular" && out.profile?.incomeGap == nil)
        b.income = 0
        #expect(!b.hasPlan)   // "No plan yet", never a red EUR 0
    }
}
