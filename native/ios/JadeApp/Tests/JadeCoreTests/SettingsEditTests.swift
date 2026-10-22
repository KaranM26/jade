import Testing
import Foundation
@testable import JadeCore

struct SettingsEditTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "display_name": "Karan", "income": 2600, "invest_goal": 300, "cycle_day": 1,
                          "rent": 780, "gym": 35, "salary_timing": "month_end", "merchant_rules": ["billa": "groceries"]]]]))
    }

    @Test("budget: a legacy profile's rent and gym come in as fixed costs; a save writes the list, clears month-end, keeps everything else")
    func budget() throws {
        let db = try Self.db()
        var d = SettingsEdit.BudgetDraft(db.profile!)
        #expect(d.fixed.map(\.label) == ["Rent", "Gym"] && d.fixedTotal == 815 && d.salaryMonthEnd)
        #expect(d.cycleBudget == 1485)
        d.fixed.append(FixedExpense(label: "  ", amount: 99))          // an unlabelled row is dropped
        d.fixed[0].amount = 800; d.salaryMonthEnd = false; d.cycleDay = 31; d.chartsIncludeFixed = true
        let out = try db.settingProfileFields(SettingsEdit.budgetFields(d))
        let row = (try JSONSerialization.jsonObject(with: out.plaintext) as! [String: Any])["profiles"] as! [[String: Any]]
        #expect(row[0]["salary_timing"] is NSNull)                       // cleared, not left as month_end
        #expect(out.profile?.salaryTiming == nil && out.profile?.cycleDay == 28 && out.profile?.chartsIncludeFixed == true)
        #expect(out.profile?.fixedExpenses == [FixedExpense(label: "Rent", amount: 800), FixedExpense(label: "Gym", amount: 35)])
        #expect(Budget(profile: out.profile!).fixed == 835)               // the list wins over the legacy fields now
        #expect(out.profile?.merchantRules == ["billa": "groceries"])     // untouched
        #expect(row[0]["display_name"] as? String == "Karan")
    }

    @Test("profile: an empty name keeps the old one, the locale follows the country, 'prefer not to say' clears")
    func profile() throws {
        let f = SettingsEdit.profileFields(name: "  ", currentName: "Karan", country: "DE", currency: "EUR", ageBand: nil, goal: "saving")
        #expect(f["display_name"] == .string("Karan") && f["locale"] == .string("de-DE") && f["age_band"] == .null)
        let out = try Self.db().settingProfileFields(f)
        #expect(out.profile?.country == "DE" && out.profile?.goal == "saving" && out.profile?.ageBand == nil)
        #expect(SettingsEdit.profileFields(name: "K", currentName: nil, country: "XX", currency: "USD", ageBand: "25-34", goal: nil)["locale"] == .string("en-GB"))
    }
}
