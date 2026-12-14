import Foundation
import Testing
@testable import JadeCore

/// Package A (2026-11-24): the crash and wrong-number fixes. Android's PackageATest asserts the same.
struct PackageATests {
    static func db(_ profile: [String: Any], tx: [[String: Any]] = [], banks: [[String: Any]] = [], more: [String: Any] = [:]) throws -> JadeDB {
        var p = profile; p["id"] = "p"; p["currency"] = "EUR"
        var o: [String: Any] = ["profiles": [p], "transactions": tx, "incomes": [], "bank_connections": banks]
        for (k, v) in more { o[k] = v }
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
    }
    static func tx(_ id: String, _ date: String, _ amt: Double, _ cat: String) -> [String: Any] {
        ["id": id, "date": date, "amount": amt, "category": cat, "merchant": "M"]
    }

    @Test func pantryActionWithAHugeDayCountDoesNotTrap() {
        for (f, want) in [("1e30", 120), ("-1e30", 1), ("0", 14), ("7", 7)] {
            let r = "```json\n{\"action\":\"add_pantry_items\",\"items\":[{\"name\":\"Rice\",\"price\":2,\"freq_days\":\(f)}]}\n```"
            if case .addPantry(let i)? = AIAction.parse(r, currency: "€") { #expect(i[0].freqDays == want, "\(f)") } else { Issue.record("no action for \(f)") }
        }
    }

    @Test func refundsThatCancelDoNotTrapOrPrintGarbage() throws {
        for g in [-60.0, -59.99, -50] {
            var rows: [[String: Any]] = []
            for (k, d) in ["2026-08-10", "2026-09-10", "2026-10-10"].enumerated() { rows += [Self.tx("g\(k)", d, g, "groceries"), Self.tx("e\(k)", d, 60, "eating_out")] }
            let ins = Insights.generate(db: try Self.db(["income": 2600, "invest_goal": 300, "cycle_day": 1], tx: rows), today: CalendarDay(iso: "2026-11-22")!)
            for i in ins where i.title == "Your week ahead" || i.body.contains("/week") {
                #expect(!i.body.contains("€-"), "\(g): \(i.body)")
                #expect(i.body.range(of: #"\d{6,}"#, options: .regularExpression) == nil, "\(g): \(i.body)")
            }
        }
    }

    // X3 is gone with package B: the new-cycle reminder quotes no amount (PackageBTests)

    @Test func shortFirstCycleWithFixedCostsIsNotOverOnDayOne() throws {
        let db = try Self.db(["income": 3000, "fixed_expenses": [["label": "Rent", "amount": 1500]], "invest_goal": 300, "cycle_day": 1,
                              "charts_include_fixed": true, "first_cycle_from": "2026-11-22"])
        let today = CalendarDay(iso: "2026-11-22")!, bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: db.profile!).sharing(bounds)
        let t = Cycle.totals(transactions: [], income: [], bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
        #expect(bounds.share == 1 && bounds.start.iso == "2026-11-01")   // D-founder-31: the whole pay cycle
        #expect(t.spent == 0)   // D-founder-24: planned rent is never a payment, blended or not
        #expect(b.viewBudget - t.spent >= 0)
    }

    @Test func deletingACategoryMovesItsReceiptLinesToo() throws {
        let db = try Self.db(["income": 2000, "invest_goal": 0, "cycle_day": 1], more: ["custom_categories": [["key": "gym_x", "label": "Gym"]],
                             "receipt_lines": [["id": "l1", "purchase_id": "p1", "category": "gym_x", "amount": 10], ["id": "l2", "purchase_id": "p1", "category": "groceries", "amount": 5]]])
        let after = try db.deletingCategory(key: "gym_x")
        let o = try JSONSerialization.jsonObject(with: after.plaintext) as! [String: Any]
        let cats = (o["receipt_lines"] as! [[String: Any]]).map { $0["category"] as! String }
        #expect(cats == ["other", "groceries"])
    }

    @Test func aNeverSyncedBankBesideASyncedOneIsStale() throws {
        let db = try Self.db(["income": 2000, "invest_goal": 0, "cycle_day": 1], tx: [Self.tx("t1", "2026-11-20", 10, "groceries")],
                             banks: [["id": "a", "bank_name": "A", "last_synced": "2026-11-21T08:00:00Z"], ["id": "b", "bank_name": "B"]])
        let now = ISO8601DateFormatter().date(from: "2026-11-22T08:00:00Z")!
        let both = Freshness.evaluate(transactions: db.transactions, banks: db.bankConnections, now: now)
        #expect(both.state == .stale); #expect(both.bank == "B")
        #expect(Freshness.evaluate(transactions: db.transactions, banks: [db.bankConnections[0]], now: now).state == .fresh)
    }

    @Test func spendingExactlyTheBudgetIsNotOver() throws {
        // joined 29 Jan: 3 of 31 days, budget 1200 x 3/31 = 116.129...; spent 116.13
        let rows = [Self.tx("a", "2026-01-29", 30, "groceries"), Self.tx("b", "2026-01-29", 30, "groceries"),
                    Self.tx("c", "2026-01-30", 30, "groceries"), Self.tx("d", "2026-01-30", 26.13, "groceries")]
        let db = try Self.db(["income": 2000, "fixed_expenses": [["label": "Rent", "amount": 800]], "invest_goal": 0, "cycle_day": 1, "first_cycle_from": "2026-01-29"], tx: rows)
        let today = CalendarDay(iso: "2026-01-30")!, bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: db.profile!).sharing(bounds)
        #expect(!Insights.generate(db: db, today: today).contains { $0.level == .bad && $0.icon == "alert" })
        let r = Recap.close(bounds, transactions: db.transactions, income: [], budget: b, categoryKeys: db.categoryKeys, now: Date())
        #expect(r?.verdict == "over")   // D-founder-28: nothing came in that cycle, so more went out than came in
    }

    @Test func reconnectKeepsTheRenewedAccountsRow() throws {
        let db = try Self.db(["income": 2000, "invest_goal": 0, "cycle_day": 1], banks: [
            ["id": "c1", "session_id": "old", "account_uid": "u1", "bank_name": "Erste", "iban_masked": "AT12 •••• 3456", "valid_until": "2026-11-25T00:00:00Z"],
            ["id": "c2", "session_id": "other", "account_uid": "u9", "bank_name": "Bawag", "iban_masked": "AT99 •••• 0001"]])
        // the bank returns a NEW uid for the same account on the new consent
        let fresh = try JSONDecoder().decode([BankConnection].self, from: JSONSerialization.data(withJSONObject: [
            ["session_id": "new", "account_uid": "u2", "bank_name": "Erste", "iban_masked": "AT12 •••• 3456", "valid_until": "2027-02-22T00:00:00Z"]]))
        let after = try db.upserting(bankConnections: fresh, userID: nil, renewing: "old").bankConnections
        #expect(after.count == 2)
        let erste = after.first { $0.bankName == "Erste" }
        #expect(erste?.id == "c1"); #expect(erste?.sessionID == "new"); #expect(erste?.accountUID == "u2")
        #expect(after.first { $0.bankName == "Bawag" }?.sessionID == "other")
        // without `renewing` the same reply is a second account, as before
        #expect(try db.upserting(bankConnections: fresh, userID: nil).bankConnections.count == 3)
    }

    @Test func reconnectIsOfferedOnlyInTheLastWeek() {
        #expect(!Consent(state: .warning, bank: "Erste", date: "2026-12-01", days: 8).offersReconnect)
        #expect(Consent(state: .warning, bank: "Erste", date: "2026-12-01", days: 7).offersReconnect)
        #expect(Consent(state: .expired, bank: "Erste", date: "2026-11-01", days: -3).offersReconnect)
        #expect(!Consent(state: .expired, bank: nil, date: "2026-11-01", days: -3).offersReconnect)
    }

    @Test func reconnectKeepsACardAccountsRowToo() throws {
        let db = try Self.db(["income": 2000, "invest_goal": 0, "cycle_day": 1], banks: [
            ["id": "k1", "session_id": "old", "account_uid": "u1", "bank_name": "Erste", "account_name": "Card", "currency": "EUR", "account_type": "CARD"],
            ["id": "g1", "session_id": "old", "account_uid": "u3", "bank_name": "Erste", "iban_masked": "AT12 •••• 3456", "account_name": "Giro"]])
        let fresh = try JSONDecoder().decode([BankConnection].self, from: JSONSerialization.data(withJSONObject: [
            ["session_id": "new", "account_uid": "u2", "bank_name": "Erste", "account_name": "Card", "currency": "EUR", "account_type": "CARD"],
            ["session_id": "new", "account_uid": "u4", "bank_name": "Erste", "iban_masked": "AT12 •••• 3456", "account_name": "Giro"]]))
        let after = try db.upserting(bankConnections: fresh, userID: nil, renewing: "old").bankConnections
        #expect(after.count == 2)
        #expect(after.first { $0.id == "k1" }?.sessionID == "new")
        #expect(!after.contains { $0.sessionID == "old" })
        // two IBAN-less rows that both fit: no guess, the new one is added
        let two = try Self.db(["income": 2000, "invest_goal": 0, "cycle_day": 1], banks: [
            ["id": "k1", "session_id": "old", "account_uid": "u1", "bank_name": "Erste", "account_name": "Card", "currency": "EUR", "account_type": "CARD"],
            ["id": "k2", "session_id": "old", "account_uid": "u5", "bank_name": "Erste", "account_name": "Card", "currency": "EUR", "account_type": "CARD"]])
        #expect(try two.upserting(bankConnections: [fresh[0]], userID: nil, renewing: "old").bankConnections.count == 3)
    }
}
