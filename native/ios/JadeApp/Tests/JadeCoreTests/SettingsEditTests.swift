import Testing
import Foundation
@testable import JadeCore

struct SettingsEditTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "display_name": "Joren", "income": 2600, "invest_goal": 300, "cycle_day": 1,
                          "rent": 780, "gym": 35, "salary_timing": "month_end", "merchant_rules": ["billa": "groceries"]]]]))
    }

    @Test("budget: a legacy profile's rent and gym come in as fixed costs; a save writes the list, clears month-end, keeps everything else")
    func budget() throws {
        let db = try Self.db()
        var d = SettingsEdit.BudgetDraft(db.profile!)
        #expect(d.fixed.map(\.label) == ["Rent", "Gym"] && d.fixedTotal == 815 && d.salaryMonthEnd)
        #expect(d.cycleBudget == 1485)
        d.fixed.append(FixedExpense(label: "  ", amount: 99))          // an unlabelled amount stays
        d.fixed[0].amount = 800; d.salaryMonthEnd = false; d.cycleDay = 31
        let out = try db.settingProfileFields(SettingsEdit.budgetFields(d))
        let row = (try JSONSerialization.jsonObject(with: out.plaintext) as! [String: Any])["profiles"] as! [[String: Any]]
        #expect(row[0]["salary_timing"] is NSNull)                       // cleared, not left as month_end
        #expect(out.profile?.salaryTiming == nil && out.profile?.cycleDay == 31)
        #expect(row[0]["charts_include_fixed"] == nil)                   // the dead switch is no longer written
        #expect(out.profile?.fixedExpenses == [FixedExpense(label: "Rent", amount: 800), FixedExpense(label: "Gym", amount: 35), FixedExpense(label: "Fixed cost", amount: 99)])
        #expect(Budget(profile: out.profile!).fixed == 934)               // the list wins over the legacy fields now
        #expect(out.profile?.merchantRules == ["billa": "groceries"])     // untouched
        #expect(row[0]["display_name"] as? String == "Joren")
    }

    @Test("profile: an empty name keeps the old one, the locale follows the country, 'prefer not to say' clears")
    func profile() throws {
        let f = SettingsEdit.profileFields(name: "  ", currentName: "Joren", country: "DE", currency: "EUR", ageBand: nil, goals: ["saving"])
        #expect(f["display_name"] == .string("Joren") && f["locale"] == .string("de-DE") && f["age_band"] == .null)
        let out = try Self.db().settingProfileFields(f)
        #expect(out.profile?.country == "DE" && out.profile?.goal == "saving" && out.profile?.ageBand == nil)
        #expect(f["goals"] == .array([.string("saving")]) && out.profile?.goals == ["saving"])
        #expect(SettingsEdit.profileFields(name: "K", currentName: nil, country: "XX", currency: "USD", ageBand: "25-34", goals: [])["locale"] == .string("en-GB"))
    }

    @Test("reasons: several are saved in canonical order, goal is the first; none leaves both alone; old stores read goal")
    func reasons() throws {
        let f = SettingsEdit.profileFields(name: "K", currentName: nil, country: "AT", currency: "EUR", ageBand: nil, goals: ["investing", "bills", "bogus"])
        #expect(f["goals"] == .array([.string("bills"), .string("investing")]) && f["goal"] == .string("bills"))
        let out = try Self.db().settingProfileFields(f)
        #expect(out.profile?.goals == ["bills", "investing"] && out.profile?.goal == "bills")
        #expect(SettingsEdit.reasons(of: out.profile!) == ["bills", "investing"])
        let none = SettingsEdit.profileFields(name: "K", currentName: nil, country: "AT", currency: "EUR", ageBand: nil, goals: [])
        #expect(none["goals"] == nil && none["goal"] == nil)   // a save cannot clobber the reasons
        let old = Profile(income: 1, investGoal: 0, cycleDay: 1, goal: "debt")
        #expect(SettingsEdit.reasons(of: old) == ["debt"])
        #expect(SettingsEdit.reasons(of: Profile(income: 1, investGoal: 0, cycleDay: 1)) == [])
        #expect(AskContext.goals["bills"] == "Bills & subscriptions")
    }
}

struct ResetDataTests {
    @Test("data only: every data table empty, the budget and everything else kept")
    func reset() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 15, "savings_extra": 50, "enabled_modules": ["debt"]]],
            "transactions": [["id": "a", "date": "2026-10-02", "amount": 20, "category": "other", "merchant": "X"]],
            "incomes": [["id": "i", "date": "2026-10-01", "amount": 2600]], "custom_categories": [["key": "pets", "label": "Pets"]],
            "bank_connections": [["id": "b"]], "chats": [["id": "c"]], "debts": [["id": "d", "label": "Anna", "principal": 100, "balance": 100]],
            "cycle_history": [["start": "2026-09-01"]]]))
        let out = try db.resettingData()
        #expect(out.transactions.isEmpty && out.incomes.isEmpty && out.customCategories.isEmpty && out.bankConnections.isEmpty)
        let o = try JSONSerialization.jsonObject(with: out.plaintext) as! [String: Any]
        #expect((o["chats"] as! [Any]).isEmpty)
        #expect((o["debts"] as! [Any]).count == 1 && (o["cycle_history"] as! [Any]).count == 1)   // as the web: not in its list
        #expect(out.profile?.income == 2600 && out.profile?.cycleDay == 15)
        let p = (o["profiles"] as! [[String: Any]])[0]
        #expect(p["savings_extra"] as? Int == 0 && (p["enabled_modules"] as? [String]) == ["debt"])
    }

    @Test("start fresh, keep my banks: data, past cycles and shop rules gone; the banks stay, set to fetch their history again")
    func resetKeepingBanks() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 15, "merchant_rules": ["billa": "shopping"]]],
            "transactions": [["id": "a", "date": "2026-10-02", "amount": 20, "category": "other", "merchant": "X", "receipt_id": "r"]],
            "receipt_lines": [["id": "l", "receipt_id": "r", "name": "Milch", "amount": 1.29, "category": "groceries"]],
            "reconcile_declined": [["id": "d", "receipt_id": "r", "bank_id": "b"]],
            "bank_connections": [["id": "b", "session_id": "s", "account_uid": "u", "last_synced": "2026-10-28T10:00:00Z"]],
            "cycle_history": [["start": "2026-09-01"]]]))
        let out = try db.resettingDataKeepingBanks()
        #expect(out.transactions.isEmpty && out.receiptLines.isEmpty)
        #expect(out.bankConnections.count == 1 && out.bankConnections[0].accountUID == "u" && out.bankConnections[0].lastSynced == nil)
        let o = try JSONSerialization.jsonObject(with: out.plaintext) as! [String: Any]
        #expect((o["cycle_history"] as! [Any]).isEmpty && (o["reconcile_declined"] as! [Any]).isEmpty)
        #expect(out.profile?.merchantRules?.isEmpty ?? true && out.profile?.income == 2600 && out.profile?.cycleDay == 15)
        // the plain reset also drops a receipt's lines now
        #expect(try db.resettingData().receiptLines.isEmpty)
    }
}
