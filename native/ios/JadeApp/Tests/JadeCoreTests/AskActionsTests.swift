import Testing
import Foundation
@testable import JadeCore

// Flow 05 §4–5. Under test: the guardrails clamp every field exactly as
// runAIActions() does; a change and its undo are one write; Undo restores
// every value exactly; a no-op offers no undo; a failed or unknown action
// changes nothing.

struct AskActionsTests {

    static func db(_ profile: String = #"{"id":"p1","income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","fixed_expenses":[{"label":"Rent","amount":780}],"merchant_rules":{"billa":"groceries"}}"#) throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[\#(profile)],"transactions":[],"pantry_items":[{"id":"x","name":"Rice"}]}"#.utf8))
    }
    static func reply(_ json: String) -> String { "Done.\n```json\n\(json)\n```" }

    // ── parsing and guardrails ───────────────────────────────────────────

    @Test("update_profile clamps like the web: range-checked money, cents, list caps")
    func guardrails() {
        let a = AIAction.parse(Self.reply(#"{"action":"update_profile","income":"2750.456","invest_goal":-5,"fixed_expenses":[{"label":"  Rent  ","amount":"812.5x"},{"label":"","amount":10},{"label":"Gym","amount":99999}]}"#), currency: "€")
        guard case .updateProfile(let f, let noted)? = a else { Issue.record("not parsed"); return }
        #expect(f["income"] == .number(2750.46))
        #expect(f["invest_goal"] == nil)                       // negative: dropped, not clamped
        #expect(f["fixed_expenses"] == .array([
            .object(["label": .string("Rent"), "amount": .number(812.5)]),
            .object(["label": .string("Gym"), "amount": .number(50000)]),
        ]))
        #expect(noted == ["income €2750.46", "fixed costs: Rent €812.5, Gym €50000"])
    }

    @Test("income at or above 100000 is refused, and an update with nothing valid is no action")
    func refuses() {
        #expect(AIAction.parse(Self.reply(#"{"action":"update_profile","income":100000}"#), currency: "€") == nil)
        #expect(AIAction.parse(Self.reply(#"{"action":"update_profile"}"#), currency: "€") == nil)
    }

    @Test("D-security-11: add_holdings bounds a model-written quantity and price; an absurd quantity is dropped, an absurd price is capped")
    func holdingBounds() {
        let big = AIAction.parse(Self.reply(#"{"action":"add_holdings","items":[{"symbol":"VWCE","qty":1e30,"buy_price":98.5},{"symbol":"AAPL","qty":"1e999","buy_price":1}]}"#), currency: "€")
        #expect(big == nil)                                    // both quantities out of range: nothing to add
        let capped = AIAction.parse(Self.reply(#"{"action":"add_holdings","items":[{"symbol":"VWCE","qty":10,"buy_price":1e30,"current_price":"1e999"},{"symbol":"AAPL","qty":3,"buy_price":150}]}"#), currency: "€")
        guard case .addHoldings(let items)? = capped else { Issue.record("not parsed"); return }
        #expect(items.count == 2)
        #expect(items[0].buyPrice == 10_000_000)
        #expect(items[0].currentPrice == 10_000_000)
        #expect(items[1].qty == 3 && items[1].buyPrice == 150 && items[1].currentPrice == 150)   // ordinary values untouched
    }

    @Test("D-security-11: an empty or unusable fixed_expenses list is never applied, because it would replace (wipe) the whole list")
    func emptyFixedNeverWipes() {
        #expect(AIAction.parse(Self.reply(#"{"action":"update_profile","fixed_expenses":[]}"#), currency: "€") == nil)
        #expect(AIAction.parse(Self.reply(#"{"action":"update_profile","fixed_expenses":[{"label":"","amount":5}]}"#), currency: "€") == nil)
        // with another valid field the rest still applies, without touching fixed_expenses
        guard case .updateProfile(let f, let noted)? = AIAction.parse(Self.reply(#"{"action":"update_profile","income":2900,"fixed_expenses":[]}"#), currency: "€") else { Issue.record("not parsed"); return }
        #expect(f["income"] == .number(2900) && f["fixed_expenses"] == nil)
        #expect(noted == ["income €2900"])
    }

    @Test("no block, broken JSON and unknown actions are ignored; known web-only ones are named")
    func unknowns() {
        #expect(AIAction.parse("Just prose.", currency: "€") == nil)
        #expect(AIAction.parse("```json\n{not json\n```", currency: "€") == nil)
        #expect(AIAction.parse(Self.reply(#"{"action":"launch_rocket"}"#), currency: "€") == nil)
        #expect(AIAction.parse(Self.reply(#"{"action":"add_watchlist","items":[]}"#), currency: "€") == nil)
        #expect(AIAction.parse(Self.reply(#"{"action":"add_holdings","items":[]}"#), currency: "€") == nil)
        // native now, and like the web an empty list is nothing to do
        #expect(AIAction.parse(Self.reply(#"{"action":"add_pantry_items","items":[]}"#), currency: "€") == nil)
    }

    @Test("set_charts_include_fixed accepts true or \"true\" only; salary timing only month_end or null")
    func toggles() {
        #expect(AIAction.parse(Self.reply(#"{"action":"set_charts_include_fixed","enabled":"true"}"#), currency: "€") == .chartsIncludeFixed(true))
        #expect(AIAction.parse(Self.reply(#"{"action":"set_charts_include_fixed","enabled":1}"#), currency: "€") == .chartsIncludeFixed(false))
        #expect(AIAction.parse(Self.reply(#"{"action":"set_salary_timing","timing":"weekly"}"#), currency: "€") == .salaryTiming(nil))
    }

    @Test("prose drops the block and de-dashes")
    func prose() {
        #expect(AskReply.prose("You’re fine — mostly.\n```json\n{\"action\":\"x\"}\n```\n") == "You’re fine, mostly.")
    }

    // ── apply, log, undo ─────────────────────────────────────────────────

    @Test("an applied change writes the field AND its log row, and keeps unmodelled data")
    func applies() throws {
        let action = AIAction.parse(Self.reply(#"{"action":"update_profile","income":2900}"#), currency: "€")!
        let out = try AskActions.apply(action, question: "I got a raise to 2900", to: try Self.db())
        #expect(out.db.profile?.income == 2900)
        #expect(out.entry?.changes == [FieldChange(field: "income", before: .number(2600), after: .number(2900))])
        #expect(out.db.aiLog.first?.id == out.entry?.id)
        #expect(out.db.profile?.merchantRules == ["billa": "groceries"])
        let raw = String(decoding: out.db.plaintext, as: UTF8.self)
        #expect(raw.contains("\"pantry_items\"") && raw.contains("Rice"))
        #expect(out.note == "✓ Updated your profile: income €2900. New discretionary budget: €1820.00/cycle.")
        #expect(AskActions.diffLine(out.entry!.changes[0], cur: "€") == "Monthly income (€): €2600 → €2900")
    }

    @Test("a write that changes nothing offers no undo and logs nothing")
    func noOp() throws {
        let action = AIAction.parse(Self.reply(#"{"action":"update_profile","income":2600}"#), currency: "€")!
        let out = try AskActions.apply(action, question: "q", to: try Self.db())
        #expect(out.entry == nil)
        #expect(out.db.aiLog.isEmpty)
    }

    @Test("Undo restores every value exactly — including clearing a field that was absent")
    func reverts() throws {
        let start = try Self.db()
        let action = AIAction.parse(Self.reply(#"{"action":"update_profile","income":3000,"fixed_expenses":[{"label":"Rent","amount":800},{"label":"Gym","amount":40}]}"#), currency: "€")!
        let out = try AskActions.apply(action, question: "q", to: start)
        #expect(out.entry?.changes.count == 2)                 // the web's String() compare would miss the list
        let (back, note) = try AskActions.revert(entryID: out.entry!.id, in: out.db)
        #expect(back.profile == start.profile)
        #expect(back.aiLog.first?.status == "reverted")
        #expect(note == "Reverted. Monthly income (€) is back to €2600.")
        #expect(throws: StoreWriteError.self) { try AskActions.revert(entryID: out.entry!.id, in: back) }

        let salary = try AskActions.apply(.salaryTiming("month_end"), question: "q", to: start)
        #expect(salary.db.profile?.salaryTiming == "month_end")
        let undone = try AskActions.revert(entryID: salary.entry!.id, in: salary.db).db
        #expect(undone.profile?.salaryTiming == nil)
        #expect(undone.profileValues(["salary_timing"])["salary_timing"] == .null)
    }

    @Test("a web-only action changes nothing and says so")
    func webOnly() throws {
        let start = try Self.db()
        let out = try AskActions.apply(.notYetOnPhone("add_holdings"), question: "q", to: start)
        #expect(out.db.plaintext == start.plaintext)
        #expect(out.entry == nil)
        #expect(out.note.contains("Nothing was changed"))
    }

    @Test("fixed-cost lists read as names, not [object Object]")
    func formatsLists() {
        let v: JSONValue = .array([.object(["label": .string("Rent"), "amount": .number(780)])])
        #expect(AskActions.format(v, field: "fixed_expenses", cur: "€") == "Rent €780")
        #expect(AskActions.format(.null, field: "salary_timing", cur: "€") == "any time in the cycle")
        #expect(AskActions.format(.null, field: "charts_include_fixed", cur: "€") == "off")
        #expect(AskActions.format(.null, field: "income", cur: "€") == "—")
        #expect(AskActions.format(.bool(true), field: "charts_include_fixed", cur: "€") == "on")
    }

    // ── the empty state ──────────────────────────────────────────────────

    @Test("the opener is a pace fact; the top category leads the questions; tasks are runnable ones")
    func emptyState() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","fixed_expenses":[{"label":"Rent","amount":780}]}],"transactions":[{"id":"1","date":"2026-09-03","amount":400,"category":"eating_out","merchant":"X"},{"id":"2","date":"2026-09-04","amount":120,"category":"groceries","merchant":"Y"}],"incomes":[{"id":"p","date":"2026-09-01","amount":2600}]}"#.utf8))
        let e = AskEmptyState.make(db: db, today: CalendarDay(iso: "2026-09-10")!)
        // D-founder-28: no usual history, so the hero's left over: 2,600 in − 520 = 2,080
        #expect(e.opener.hasPrefix("€2") && e.opener.contains("080 net this month, with 21 days left."))
        // walk finding 1: before the pay arrives the expected pay is not counted, and nothing reads as a loss
        let before = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","fixed_expenses":[]}],"transactions":[{"id":"1","date":"2026-09-03","amount":520,"category":"eating_out","merchant":"X"}]}"#.utf8))
        #expect(AskEmptyState.make(db: before, today: CalendarDay(iso: "2026-09-10")!).opener == "Nothing has come in yet this cycle. €520 has gone out so far, with 21 days to go.")
        #expect(e.questions.first == "Why is Eating out so high this cycle?")
        #expect(e.tasks == ["My salary arrives at the end of the month", "Update my income or fixed costs"])   // D-founder-24: no fixed-costs switch
        #expect(AskEmptyState.make(db: JadeDB.empty(), today: CalendarDay(iso: "2026-09-10")!).hasData == false)
    }
}

struct RecategorizeActionTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "merchant_rules": ["playpadel": "other"]]],
            "transactions": [["id": "a", "date": "2026-10-02", "amount": 20, "category": "other", "merchant": "PlayPadel Wien"],
                             ["id": "b", "date": "2026-10-09", "amount": 20, "category": "shopping", "merchant": "PLAYPADEL WIEN"],
                             ["id": "c", "date": "2026-10-09", "amount": 9, "category": "groceries", "merchant": "BILLA"]],
            "custom_categories": [["key": "padel", "label": "Padel"]]]))
    }
    static func reply(_ m: String, _ c: String) -> String { "Done.\n```json\n{\"action\":\"recategorize_merchant\",\"merchant\":\"\(m)\",\"category\":\"\(c)\"}\n```" }

    @Test("move every row of a merchant (any spelling of it), learn the rule, and undo exactly that")
    func applyAndUndo() throws {
        let db = try Self.db()
        let a = try #require(AIAction.parse(Self.reply("PlayPadel Wien", "fitness"), currency: "€"))
        #expect(a == .recategorize(merchant: "PlayPadel Wien", category: "fitness"))
        let out = try AskActions.apply(a, question: "padel is fitness", to: db)
        #expect(out.note == "✓ 2 payments from PlayPadel Wien are now in Gym & memberships. Future imports from it land there too.")
        #expect(out.db.transactions.map(\.category) == ["fitness", "fitness", "groceries"])
        let entry = try #require(out.entry)
        #expect(AskActions.diffLine(entry.changes[0], cur: "€") == "PlayPadel Wien: Other, Shopping → Gym & memberships")

        let (back, note) = try AskActions.revert(entryID: entry.id, in: out.db)
        #expect(back.transactions.map(\.category) == ["other", "shopping", "groceries"])
        #expect(Corrections.key("PlayPadel Wien") != "playpadel")
        #expect(out.db.profile?.merchantRules?[Corrections.key("PlayPadel Wien")] == "fitness")   // learned
        #expect(back.profile?.merchantRules?[Corrections.key("PlayPadel Wien")] == nil)            // there was none before
        #expect(back.profile?.merchantRules?["playpadel"] == "other")                              // an unrelated rule untouched
        #expect(note == "Reverted. PlayPadel Wien is back where it was.")
        #expect(back.aiLog.first?.status == "reverted")
    }

    @Test("a category that is not the user's, a merchant with no rows, and a custom category")
    func edges() throws {
        let db = try Self.db()
        let bad = try AskActions.apply(.recategorize(merchant: "PlayPadel", category: "sports"), question: "q", to: db)
        #expect(bad.note == "I tried to recategorize but \"sports\" is not a category." && bad.entry == nil && bad.db.plaintext == db.plaintext)
        let none = try AskActions.apply(.recategorize(merchant: "Hofer", category: "groceries"), question: "q", to: db)
        #expect(none.note == "No transactions found for Hofer." && none.entry == nil)
        let custom = try AskActions.apply(.recategorize(merchant: "PlayPadel Wien", category: "padel"), question: "q", to: db)
        #expect(custom.db.transactions.filter { $0.category == "padel" }.count == 2)
        #expect(AIAction.parse(Self.reply("", "fitness"), currency: "€") == nil)
    }
}
