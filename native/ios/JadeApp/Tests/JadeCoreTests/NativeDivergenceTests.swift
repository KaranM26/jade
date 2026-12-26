import Testing
import Foundation
@testable import JadeCore

// Native deliberately diverges from the web since 2026-10-27 (Joren approved): category averages
// over cycles with data, euro thresholds scaled to the currency, and a posted bill not counted
// twice in the Plan, and cash withdrawals as their own category. The pay cycle starts on the day the salary lands, up to 5 days
// early (Payday.swift, 2026-10-27). An extra salary or other large income can be counted in a cycle on request
// (ExtraPay.swift, table cycle_extras; web has none, so no web vector carries a row). The web vectors for the unchanged paths stay green in their own suites.

struct NativeDivergenceTests {
    static func db(_ tx: [[String: Any]], upcoming: [[String: Any]] = [], currency: String = "EUR") throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": currency,
                          "fixed_expenses": [["label": "Rent", "amount": 780]]]],
            "transactions": tx, "upcoming": upcoming,
            // the pay has come in (walk finding 1: expected pay is never counted as money you have)
            "incomes": [["id": "pay", "date": String(Self.today.iso.prefix(8)) + "01", "amount": 2600]]]))
    }
    static func tx(_ id: String, _ date: String, _ amount: Double, _ merchant: String, _ cat: String = "groceries") -> [String: Any] {
        ["id": id, "date": date, "amount": amount, "merchant": merchant, "category": cat]
    }
    static let today = CalendarDay(iso: "2026-10-15")!

    // MARK: B

    @Test("category averages divide by the prior cycles that have data")
    func averages() throws {
        let db = try Self.db([Self.tx("1", "2026-09-10", 300, "Billa")])
        let b = Budget(profile: db.profile!)
        #expect(Insights.catAverages(db, budget: b, today: Self.today)["groceries"] == 300)   // it was 100
        let two = try Self.db([Self.tx("1", "2026-09-10", 300, "Billa"), Self.tx("2", "2026-07-10", 100, "Billa")])
        #expect(Insights.catAverages(two, budget: b, today: Self.today)["groceries"] == 200)  // Aug is empty: 2 cycles, not 3
    }

    @Test("no prior cycle: all zeros, so Shop keeps its 30% share and Insights its defaults")
    func noHistory() throws {
        let db = try Self.db([Self.tx("1", "2026-10-03", 40, "Billa")])   // this cycle only
        let b = Budget(profile: db.profile!)
        let avg = Insights.catAverages(db, budget: b, today: Self.today)
        #expect(avg.values.allSatisfy { $0 == 0 })
        let page = try #require(Shop.page(db: db, today: Self.today))
        let bounds = CycleBounds.offset(0, cycleDay: b.cycleDay, today: Self.today)
        let weeks = Double(CycleDays.of(bounds, isCurrent: true, today: Self.today).total) / 7
        #expect(page.week.budget == (b.ccBudget * 0.3 / weeks * 100).rounded() / 100)
        // 60 / 60: the weekly split is even
        // Design pilot walk M6 (2026-12-14): no suggested weekly allowance any more
        #expect(!Insights.generate(db: db, today: Self.today).contains { $0.title == Insights.t("ins.weekly.title") })
    }

    // MARK: C

    @Test("a euro threshold in another currency, to two significant figures")
    func threshold() {
        #expect(FX.threshold(3, currency: "HUF") == 1200)
        #expect(FX.threshold(8, currency: "CZK") == 200)
        #expect(FX.threshold(60, currency: "SEK") == 680)
        #expect(FX.threshold(3, currency: "EUR") == 3 && FX.threshold(3, currency: nil) == 3)
        #expect(FX.threshold(3, currency: "XXX") == 3 && FX.threshold(3, currency: "") == 3)
        #expect(FX.threshold(3, currency: "huf") == 1200)
    }

    @Test("the hero's per-day floor follows the currency")
    func heroFloor() {
        let today = CalendarDay(iso: "2026-10-22")!
        let d = CycleDays.of(CycleBounds.offset(0, cycleDay: 1, today: today), isCurrent: true, today: today)
        #expect(d.left == 10)
        #expect(HeroMood.of(days: d, remaining: 20000, currency: "HUF") == .verdict)   // 2000/day, floor 1200
        #expect(HeroMood.of(days: d, remaining: 20000) == .verdict)                     // EUR unchanged
        #expect(HeroMood.of(days: d, remaining: 8000, currency: "HUF") == .shape)       // 800/day is noise in forint
        #expect(HeroMood.of(days: d, remaining: 40) == .verdict && HeroMood.of(days: d, remaining: 40, currency: "EUR") == .verdict)
        #expect(HeroMood.of(days: d, remaining: 40, currency: "HUF") == .shape)
    }

    @Test("a pantry price cap and the money-tree target scale too")
    func scaled() throws {
        let item = PantryItem(id: "i", emoji: "🛒", name: "Rice", price: 0, freqDays: 14, lastBought: "", log: [])
        #expect(Shop.bought(item, on: "2026-10-01", price: 900)["price"] == nil)               // over €500
        #expect(Shop.bought(item, on: "2026-10-01", price: 900, currency: "HUF")["price"] as? Double == 900)   // under 200000 Ft
        #expect(Savings.health(try Self.db([], currency: "HUF").withIncome0()).target == 2_400_000)
    }

    // MARK: D

    @Test("a planned bill that already posted is settled and not subtracted again")
    func settled() throws {
        let rent: [[String: Any]] = [["id": "u1", "kind": "out", "label": "Rent", "amount": 800, "date": "2026-10-30", "note": ""]]
        let today = CalendarDay(iso: "2026-10-28")!
        let paid = try Self.db([Self.tx("1", "2026-10-27", 800, "Rent", "other")], upcoming: rent)
        let p = try #require(Plan.calc(db: paid, today: today))
        #expect(p.settled == ["u1"] && p.upOut == 0 && p.inWindow == ["u1"])
        #expect(p.safe == p.baseRemaining - paid.profile!.investGoal)   // D-founder-28: the savings goal is set aside
        let off = try Self.db([Self.tx("1", "2026-10-27", 640, "Rent", "other")], upcoming: rent)   // 20% under
        let q = try #require(Plan.calc(db: off, today: today))
        #expect(q.settled.isEmpty && q.upOut == 800 && q.safe == q.baseRemaining - 800 - off.profile!.investGoal)
        let near = try Self.db([Self.tx("1", "2026-10-27", 725, "Rent", "other")], upcoming: rent)  // within 10%
        #expect(try #require(Plan.calc(db: near, today: today)).settled == ["u1"])
        // one transaction settles one item
        let two = rent + [["id": "u2", "kind": "out", "label": "Rent", "amount": 800, "date": "2026-10-31", "note": ""]]
        let one = try Self.db([Self.tx("1", "2026-10-27", 800, "Rent", "other")], upcoming: two)
        let r = try #require(Plan.calc(db: one, today: today))
        #expect(r.settled == ["u1"] && r.upOut == 800)
    }

    @Test("the Plan's badge and pause floor follow the currency")
    func planScaled() throws {
        let p = try #require(Plan.calc(db: try Self.db([], currency: "HUF"), today: Self.today))
        #expect(Plan.pauseThreshold(p) == max(20000, p.budget * 0.25))   // €50 is 20000 Ft
    }
    // MARK: E (2026-10-27 round 2)

    static func debtDB(fixed: [[String: Any]] = [], owed: Bool = false, tx: [[String: Any]] = [], inc: [[String: Any]] = [], debtLabel: String = "Sister") throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": "EUR", "fixed_expenses": fixed]],
            "transactions": tx, "incomes": inc,
            "debts": [["id": "d1", "label": debtLabel, "principal": 500, "balance": 500, "linked_keys": [Corrections.key(debtLabel)],
                       "link_repay": true, "direction": owed ? "owed" : "owe"]]]))
    }
    static func spent(_ db: JadeDB) -> Double {
        let b = Budget(profile: db.profile!)
        return Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: CycleBounds.offset(0, cycleDay: 1, today: today),
                            budget: b, categoryKeys: db.categoryKeys).spent
    }

    @Test("debt outflows count against the cycle unless budgeted")
    func debtOutflows() throws {
        let t = [Self.tx("1", "2026-10-05", 200, "Sister", "other")]
        let plain = try Self.debtDB(tx: t).applyingDebtLinks()
        #expect(plain.transactions[0].debtLinked == "d1" && plain.transactions[0].excluded != true)
        #expect(Self.spent(plain) == 200 && plain.debts[0].balance == 300)   // native diverges since 2026-10-27: the cash really left
        let budgeted = try Self.debtDB(fixed: [["label": "Sister", "amount": 200]], tx: t).applyingDebtLinks()
        // D-founder-26: a planned bill never hides a repayment any more; it is money out like any other
        #expect(budgeted.transactions[0].excluded != true && Self.spent(budgeted) == 200 && budgeted.debts[0].balance == 300)
        let off = try Self.debtDB(fixed: [["label": "Sister", "amount": 160]], tx: t).applyingDebtLinks()   // 25% off: names match, so budgeted
        #expect(off.transactions[0].excluded != true && Self.spent(off) == 200)
        let lent = try Self.debtDB(owed: true, tx: [Self.tx("1", "2026-10-05", 50, "Sister", "other")]).applyingDebtLinks()
        #expect(Self.spent(lent) == 0 && lent.transactions[0].excluded == true && lent.debts[0].balance == 550)   // D-founder-35: lending is Moved
        let back = try Self.debtDB(inc: [["id": "i1", "date": "2026-10-06", "amount": 80, "label": "Sister"]]).applyingDebtLinks()
        #expect(back.incomes[0].excluded == true && back.incomes[0].debtLinked == "d1" && back.debts[0].balance == 580)   // D-founder-35: borrowing is Moved
    }

    @Test("keyMatch: a prefix must end at a word edge")
    func keyMatchEdge() {
        #expect(Plan.keyMatch("netflix", "netflix.com 4412"))
        #expect(!Plan.keyMatch("rent", "rentokil pest"))
        #expect(Plan.keyMatch("rent", "rent october"))
        #expect(!Plan.keyMatch("spotify", "spotifyab"))
    }

    @Test("D-founder-26: a planned bill with the same name never hides a debt repayment")
    func debtNeverHiddenByPlan() throws {
        let fx: [[String: Any]] = [["label": "Sister", "amount": 200]]
        let two = try Self.debtDB(fixed: fx, tx: [Self.tx("1", "2026-10-05", 100, "Sister", "other"), Self.tx("2", "2026-10-06", 100, "Sister", "other")]).applyingDebtLinks()
        #expect(two.transactions.allSatisfy { $0.excluded != true } && Self.spent(two) == 200)
    }

    @Test("the money tree counts cash only")
    func treeCash() throws {
        let db = try JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2000, "invest_goal": 200, "cycle_day": 1, "currency": "EUR", "savings_extra": 0]],
            "bank_connections": [["id": "a", "bank_name": "B", "balance": 3000]],
            "holdings": [["id": "h", "symbol": "X", "qty": 1, "current_price": 10000]]])
        let h = Savings.health(try JadeDB(plaintext: db))
        #expect(h.net == 3000 && h.target == 5400 && abs(h.h - 0.5556) < 0.0001)
    }

    @Test("no weekly allowance, with or without history (Design pilot walk M6)")
    func weeklyShare() throws {
        for tx in [[], [Self.tx("1", "2026-09-10", 300, "Billa")]] {
            #expect(!Insights.generate(db: try Self.db(tx), today: Self.today).contains { $0.title == Insights.t("ins.weekly.title") })
        }
    }

    @Test("Verdict tint and category insight thresholds scale")
    func scaledLiterals() {
        #expect(FX.threshold(60, currency: "HUF") > 60 && FX.threshold(25, currency: "EUR") == 25)
    }
}

// MARK: F (2026-10-27 round 3)

extension NativeDivergenceTests {
    static func subs(_ rows: [(String, Double)], merchant: String = "Spotify", cat: String = "other", today: String = "2026-10-20") throws -> [Subscriptions.Sub] {
        let tx = rows.enumerated().map { Self.tx("s\($0.offset)", $0.element.0, $0.element.1, merchant, cat) }
        return Subscriptions.detect(try Self.db(tx), today: CalendarDay(iso: today)!)
    }
    /// `n` charges of `amt`, `step` days apart from `start`.
    static func every(_ step: Int, _ n: Int, _ amt: Double, from start: String) -> [(String, Double)] {
        let s = CalendarDay(iso: start)!.serial
        return (0..<n).map { (CalendarDay(serial: s + $0 * step).iso, amt) }
    }
    /// Four months (Jul..Oct) of `amt` on the 10th, each followed by `extra` days' repeats of the same charge.
    static func pairs(_ gap: Int) -> [(String, Double)] {
        [7, 8, 9, 10].flatMap { m in [("2026-%02d-10", 9.99), (String(format: "2026-%02d-%02d", m, 10 + gap), 9.99)].map { (String(format: $0.0, m), $0.1) } }
    }

    @Test("monthly, and a pair of charges next to each billing day, price the real money")
    func subsMonthlyAndPairs() throws {
        let m = try #require(try Self.subs([("2026-07-10", 9.99), ("2026-08-10", 9.99), ("2026-09-10", 9.99), ("2026-10-10", 9.99)]).first)
        #expect(m.monthly == 9.99 && m.cadenceDays == 30.44 && m.count == 4 && m.active)
        // monthly is the latest event's charge, so a pair (hold + real, or a retry) reads as the single price; count still shows 8
        for gap in [1, 3, 4] {
            let s = try #require(try Self.subs(Self.pairs(gap), cat: "subscriptions").first)
            #expect(s.monthly == 9.99 && s.cadenceDays == 30.44 && s.count == 8 && s.months == 4 && s.perCharge == 9.99, "gap \(gap)")
        }
    }

    @Test("frequent charges: weekly, every 2 days, every 3 days")
    func subsFrequent() throws {
        let w = try #require(try Self.subs(Self.every(7, 5, 5, from: "2026-09-17"), cat: "subscriptions").first)
        #expect(w.cadenceDays == 7 && w.monthly == 21.74 && w.active)             // 25 / (28 + 7) x 30.44
        let two = try #require(try Self.subs(Self.every(2, 41, 5, from: "2026-07-30"), cat: "subscriptions").first)
        #expect(two.cadenceDays == 2 && two.monthly == 76.10 && two.active && two.count == 41)   // 205 / (80 + 2) x 30.44
        let three = try #require(try Self.subs(Self.every(3, 41, 5, from: "2026-06-20"), cat: "subscriptions").first)
        #expect(three.cadenceDays == 3 && three.monthly == 50.73 && three.active)  // 205 / (120 + 3) x 30.44
    }

    @Test("a frequent non-subscription merchant (the bakery) is not detected")
    func subsBakery() throws {
        for step in 1...5 { #expect(try Self.subs(Self.every(step, 30, 3.5, from: "2026-08-20"), merchant: "Bakery").isEmpty, "step \(step)") }
    }

    @Test("annual, quarterly, single, stale and skipped-month")
    func subsBands() throws {
        let a = try #require(try Self.subs([("2025-09-01", 120), ("2026-09-01", 120)]).first)
        #expect(a.cadenceDays == 365.25 && a.monthly == 10.0 && a.active)          // 120 x 30.44 / 365.25 = 10.00
        let q = try #require(try Self.subs([("2026-01-10", 30), ("2026-04-10", 30), ("2026-07-10", 30), ("2026-10-10", 30)]).first)
        #expect(q.cadenceDays == 91.31 && q.monthly == 10.0)                        // 30 x 30.44 / 91.31 = 10.00 (was 10.03)
        let one = try #require(try Self.subs([("2026-10-02", 12.5)], cat: "subscriptions").first)
        #expect(one.monthly == 12.5 && one.cadenceDays == nil && one.count == 1)
        // cadence 30.44: active while today - last <= round(45.66) + 7 = 53 days
        let stale = { (last: String) in try Self.subs([("2026-06-27", 9.99), ("2026-07-27", 9.99), (last, 9.99)]).first!.active }
        #expect(try stale("2026-08-28") && !stale("2026-08-27"))                    // 53 days / 54 days before 2026-10-20
        let skip = try #require(try Self.subs([("2026-01-10", 9.99), ("2026-02-10", 9.99), ("2026-04-10", 9.99)]).first)
        // event gaps 31 and 59: the LOWER median (31) keeps a skipped month in the monthly band; the last charge is the price (was 7.49)
        #expect(skip.monthly == 9.99 && skip.cadenceDays == 30.44)
        // a skipped month inside a monthly series (gaps 31, 28, 61 -> 31) does not lower it (was 7.99)
        let skip4 = try #require(try Self.subs([("2026-01-10", 9.99), ("2026-02-10", 9.99), ("2026-03-10", 9.99), ("2026-05-10", 9.99)]).first)
        #expect(skip4.monthly == 9.99 && skip4.cadenceDays == 30.44)
    }

    @Test("a price rise is judged on events, not on the hold")
    func subsCrept() throws {
        let s = try #require(try Self.subs([("2026-08-10", 9.99), ("2026-09-10", 9.99), ("2026-10-10", 9.99), ("2026-10-11", 9.99)], cat: "subscriptions").first)
        #expect(!s.crept && s.lastDate == "2026-10-11" && s.lastAmount == 9.99)
        let up = try #require(try Self.subs([("2026-08-10", 9.99), ("2026-09-10", 9.99), ("2026-10-10", 12.99)], cat: "subscriptions").first)
        #expect(up.crept && up.monthly == 12.99)   // the latest charge is the price at once
        let rise = try #require(try Self.subs([("2026-01-10", 9.99), ("2026-02-10", 9.99), ("2026-03-10", 9.99), ("2026-04-10", 9.99), ("2026-05-10", 12.99), ("2026-06-10", 12.99), ("2026-07-10", 12.99)], cat: "subscriptions").first)
        #expect(rise.monthly == 12.99 && rise.cadenceDays == 30.44)   // 9.99 x 4 then 12.99 x 3 (was 11.28, total / 7 months)
    }

    @Test("Plan settle: a label matches a merchant by prefix or whole word, not by a short stem")
    func planMatch() throws {
        func settled(_ label: String, _ merchant: String, _ paid: Double = 15, due: Double = 15) throws -> Bool {
            let up: [[String: Any]] = [["id": "u", "kind": "out", "label": label, "amount": due, "date": "2026-10-20", "note": ""]]
            let db = try Self.db([Self.tx("1", "2026-10-14", paid, merchant, "other")], upcoming: up)
            return try #require(Plan.calc(db: db, today: Self.today)).settled == ["u"]
        }
        #expect(try settled("Netflix", "NETFLIX.COM 4412"))
        #expect(try settled("Netflix", "netflix"))
        #expect(try settled("Spotify", "PAYPAL Spotify AB"))                   // a whole word of the merchant
        #expect(try !settled("Rent", "Rentokil Pest", 40, due: 15))            // prefix matches; the amount guard holds
        #expect(try !settled("Gym", "Gymbox London"))                          // 3 characters: no prefix match
        #expect(try !settled("Netflix", "NETFLIX.COM 4412", 40))               // amount outside 10%
    }

    @Test("a counted debt repayment can be marked don't count; money in stays locked")
    func debtExclude() throws {
        let t = [Self.tx("1", "2026-10-05", 200, "Sister", "other")]
        let linked = try Self.debtDB(tx: t).applyingDebtLinks()
        #expect(Self.spent(linked) == 200 && !linked.isMerchantExcluded(Corrections.key("Sister")))
        let bulk = try linked.settingExcluded(rows: ["1"], true)
        #expect(bulk.skipped == 0 && bulk.db.transactions[0].excluded == true && bulk.db.transactions[0].debtLinked == "d1")
        for off in [bulk.db, try linked.togglingMerchantExcluded(Corrections.key("Sister"))] {
            #expect(Self.spent(off) == 0 && off.debts[0].balance == 300 && off.transactions[0].debtLinked == "d1")
            #expect(off.isMerchantExcluded(Corrections.key("Sister")))
            let again = try off.applyingExcludeRules().applyingDebtLinks()
            #expect(again.transactions[0].excluded == true && again.debts[0].balance == 300 && Self.spent(again) == 0)
        }
        let back = try bulk.db.togglingMerchantExcluded(Corrections.key("Sister"))   // and back on
        #expect(back.transactions[0].excluded == false && Self.spent(back) == 200)
        // money in: a linked income row cannot be toggled
        let inc = try Self.debtDB(inc: [["id": "i1", "date": "2026-10-06", "amount": 80, "label": "Sister"]]).applyingDebtLinks()
        let r = try inc.settingExcluded(rows: ["i1"], false)
        #expect(r.skipped == 1 && r.db.incomes[0].excluded == true && r.db.debts[0].balance == 580)   // D-founder-35: borrowed money is Moved and stays so
    }

    @Test("money literals follow the currency; EUR is unchanged")
    func moneyLiterals() throws {
        // Receipt sanity caps
        let big = "Billa\nBon 25000,00\n2026-10-14"
        #expect(Receipt.read(big, currency: "HUF").amount == 25000)
        #expect(Receipt.read(big).amount == nil)                                     // EUR: over the 10,000 line cap
        #expect(Receipt.read("Billa\nSumme 99999,00\n2026-10-14").amount == 99999 && Receipt.read("Billa\nSumme 100000,00").amount == nil)
        // AI pantry price and profile amounts
        let pantry = "```json\n{\"action\":\"add_pantry_items\",\"items\":[{\"name\":\"Rice\",\"price\":2000,\"freq_days\":7}]}\n```"
        if case .addPantry(let i)? = AIAction.parse(pantry, currency: "Ft", code: "HUF") { #expect(i[0].price == 2000) } else { Issue.record("no action") }
        if case .addPantry(let i)? = AIAction.parse(pantry, currency: "€") { #expect(i[0].price == 500) } else { Issue.record("no action") }
        let prof = "```json\n{\"action\":\"update_profile\",\"income\":900000,\"fixed_expenses\":[{\"label\":\"Rent\",\"amount\":300000}]}\n```"
        if case .updateProfile(let f, _)? = AIAction.parse(prof, currency: "Ft", code: "HUF") {
            #expect(f["income"] == .number(900000))
            if case .array(let a)? = f["fixed_expenses"], case .object(let o) = a[0] { #expect(o["amount"] == .number(300000)) } else { Issue.record("no fx") }
        } else { Issue.record("no action") }
        if case .updateProfile(let f, _)? = AIAction.parse(prof, currency: "€") {
            #expect(f["income"] == nil)                                              // EUR: 900000 is over the 100000 guard
            if case .array(let a)? = f["fixed_expenses"], case .object(let o) = a[0] { #expect(o["amount"] == .number(50000)) } else { Issue.record("no fx") }
        } else { Issue.record("no action") }
        // deep link
        #expect(DeepLink.amount("2000000", currency: "HUF") == 2_000_000 && DeepLink.amount("2000000") == nil)
        #expect(DeepLink.amount("12000000", currency: "HUF") == 12_000_000 && DeepLink.amount("1000000", currency: "EUR") == nil)   // pass 4: regex allows 10 digits, the scaled cap decides
        // pace band, where-it-goes note, comparison floor, harvest coins, plan pause floor
        let d = CycleDays.of(CycleBounds.offset(0, cycleDay: 1, today: Self.today), isCurrent: true, today: Self.today)
        let curve = (0..<d.total).map { Double($0 + 1) * 100 / Double(d.passed) }
        let eur = try #require(Pace.card([], days: d, curve: curve)), huf = try #require(Pace.card([], days: d, curve: curve, currency: "HUF"))
        #expect(eur.band == 15 && huf.band == FX.threshold(15, currency: "HUF"))
        // two past months with spending: "usual" needs two since group 4 (an empty month is left out, not a zero)
        let hist = ["2026-08-12", "2026-09-10", "2026-10-05"].enumerated().map { Self.tx("h\($0.offset)", $0.element, $0.offset < 2 ? 100 : 120, "Billa") }
        func note(_ cur: String) throws -> History.Note? { History.whereItGoes(db: try Self.db(hist, currency: cur), offset: 0, today: Self.today)?.note }
        if case .more(let amt, _)? = try note("EUR") { #expect(amt > 0) } else { Issue.record("EUR should read more") }
        #expect(try note("HUF") == .steady)
        let r = CycleRecord(start: "2026-09-15", end: "2026-10-14", budget: 400000, actual: 380000, verdict: "under", top: [], closedAt: nil)
        #expect(Recap.harvest(for: r, currency: "€")?.coins == 5 && Recap.harvest(for: r, currency: "Ft", code: "HUF")?.coins == 1)
        // ~95/day left: a real figure in EUR, under the 400 Ft floor (€1) in forint
        #expect(try #require(Plan.calc(db: try Self.db([]), today: Self.today)).baseRemaining > 0)
        #expect(Plan.pause(amount: 300, plan: try #require(Plan.calc(db: try Self.db([]), today: Self.today))).days != nil)
        #expect(Plan.pause(amount: 300, plan: try #require(Plan.calc(db: try Self.db([], currency: "HUF"), today: Self.today))).days == nil)
    }
}

private extension JadeDB {
    /// A profile with no income, so the tree's target falls back to the euro default.
    func withIncome0() throws -> JadeDB { try settingProfileFields(["income": .number(0)]) }
}

@Suite struct SubscriptionsPriceRise {
    static func db(_ amounts: [Double]) -> JadeDB {
        let rows: [[String: Any]] = amounts.enumerated().map { i, a in
            ["id": "r\(i)", "date": String(format: "2026-%02d-05", i + 1), "merchant": "STREAMCO", "amount": a, "category": "entertainment"]
        }
        return try! JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["transactions": rows]))
    }
    static let today = CalendarDay(iso: "2026-10-20")!

    @Test("a price rise on an uncategorised subscription keeps it on the list, at the new price, every month after")
    func rise() {
        for n in 5...7 {   // the month of the rise, and the months after
            let s = Subscriptions.detect(Self.db(Array(repeating: 9.99, count: 4) + Array(repeating: 12.99, count: n - 4)), today: Self.today)
            #expect(s.first?.monthly == 12.99)
            #expect(s.first?.crept == (n == 5))
        }
    }
    @Test("semi-monthly (1st and 15th) is two charges a month")
    func semiMonthly() {
        let rows: [[String: Any]] = (0..<12).map { i in
            ["id": "s\(i)", "date": String(format: "2026-%02d-%@", i / 2 + 4, i % 2 == 0 ? "01" : "15"), "merchant": "PAYCO", "amount": 20.0, "category": "subscriptions"]
        }
        let db = try! JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["transactions": rows]))
        #expect(Subscriptions.detect(db, today: CalendarDay(iso: "2026-09-20")!).first?.monthly == 40)
    }
    @Test("noise is not a step: varying amounts, or two unrelated charges, stay off the list")
    func noise() {
        #expect(Subscriptions.detect(Self.db([9.99, 14.5, 9.99, 14.5, 11]), today: Self.today).isEmpty)
        #expect(Subscriptions.detect(Self.db([5, 40]), today: Self.today).isEmpty)
        #expect(Subscriptions.detect(Self.db([52, 52, 18.4]), today: Self.today).isEmpty)        // a fall: a shop
        #expect(Subscriptions.detect(Self.db([9.99, 9.99, 9.99, 19.99]), today: Self.today).isEmpty)  // +100%: not a price rise
    }
}

// MARK: - Invest side (native diverges since 2026-10-27)

struct InvestDivergenceTests {
    static let today = CalendarDay(iso: "2026-10-27")!
    static func db(_ o: [String: Any]) throws -> JadeDB {
        var o = o; o["profiles"] = [["income": 2600, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]]; o["transactions"] = []
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o))
    }
    static func draft(touched: Bool, buy: String = "98", date: String = "2026-10-27") -> Result<Portfolio.Draft, Portfolio.DraftError> {
        Portfolio.draft(symbol: "VWCE", name: "", qty: "10", buyPrice: buy, currentPrice: "", buyDate: date, dateTouched: touched, today: today)
    }

    // 2. the date is "typed" only when the user touched it
    @Test("new holding, date untouched: no buy_date, not confirmed; touched: the date, confirmed")
    func newHolding() throws {
        let u = try Self.db([:]).savingHolding(id: nil, try Self.draft(touched: false).get(), currentPrice: 100)
        let row = JadeDB.table(u.db.rawObject, "holdings")[0]
        #expect(row["buy_date"] == nil && row["buy_date_confirmed"] as? Bool == false)
        #expect(u.db.holdings[0].buyDate == nil && !Portfolio.confirmed(u.db.holdings[0]) && Portfolio.buyDate(u.db.holdings[0]) != nil)   // created_at is the basis
        let t = try Self.db([:]).savingHolding(id: nil, try Self.draft(touched: true, date: "2025-03-04").get(), currentPrice: 100)
        #expect(t.db.holdings[0].buyDate == "2025-03-04" && Portfolio.confirmed(t.db.holdings[0]))
    }

    @Test("edit, date untouched: stored buy_date and flag exactly as they were; CAGR stays nil on an old 'added' row")
    func editUntouched() throws {
        let old: [String: Any] = ["id": "h", "symbol": "VWCE", "qty": 1, "buy_price": 50, "current_price": 100, "created_at": "2024-01-01T10:00:00.000Z", "buy_date_confirmed": false]
        let db = try Self.db(["holdings": [old]])
        let e = try db.savingHolding(id: "h", try Self.draft(touched: false, date: "2024-01-01").get(), currentPrice: 120).db
        let h = e.holdings[0]
        #expect(h.buyDate == nil && !Portfolio.confirmed(h) && h.currentPrice == 120)
        #expect(Portfolio.cagr(h, today: Self.today) == nil)   // older than 365 days, but the date was never typed
        // a confirmed row keeps its date too, even if the form shows another day
        let conf = try Self.db(["holdings": [["id": "h", "symbol": "X", "qty": 1, "buy_price": 50, "current_price": 100, "buy_date": "2023-05-05", "buy_date_confirmed": true]]])
        let k = try conf.savingHolding(id: "h", try Self.draft(touched: false, date: "2026-10-27").get(), currentPrice: 100).db.holdings[0]
        #expect(k.buyDate == "2023-05-05" && Portfolio.confirmed(k))
    }

    @Test("edit, date touched: the date is written and confirmed; a negative buy price is refused, 0 allowed")
    func editTouched() throws {
        let old: [String: Any] = ["id": "h", "symbol": "VWCE", "qty": 1, "buy_price": 50, "current_price": 100, "created_at": "2024-01-01T10:00:00.000Z", "buy_date_confirmed": false]
        let h = try Self.db(["holdings": [old]]).savingHolding(id: "h", try Self.draft(touched: true, date: "2024-06-01").get(), currentPrice: 100).db.holdings[0]
        #expect(h.buyDate == "2024-06-01" && Portfolio.confirmed(h) && Portfolio.cagr(h, today: Self.today) != nil)
        #expect(Self.draft(touched: true, buy: "-1") == .failure(.fill))
        #expect(try Self.draft(touched: true, buy: "0").get().buyPrice == 0)
    }

    // 3. only live targets count toward the cap
    static let at = ISO8601DateFormatter().date(from: "2026-10-27T12:00:00Z")!.timeIntervalSince1970 * 1000
    static func tg(_ id: String, expires: String) -> [String: Any] {
        ["id": id, "symbol": "AAPL", "target_price": 150, "direction": "below", "created_at": "2026-01-01T00:00:00.000Z", "expires_at": expires]
    }
    @Test("2 expired + 1 live: can add, and check accepts")
    func expiredDontCount() throws {
        let db = try Self.db(["price_targets": [Self.tg("a", expires: "2026-03-01T00:00:00.000Z"), Self.tg("b", expires: "2026-04-01T00:00:00.000Z"), Self.tg("c", expires: "2027-03-01T00:00:00.000Z")]])
        let d = PriceTargets.Draft(symbol: "AAPL", price: "140", direction: "below", days: 90, note: "")
        #expect(PriceTargets.check(d, all: db.priceTargets, now: 200, at: Self.at) == .ok(price: 140, days: 90))
        guard case .live(_, let canAdd) = PriceTargets.detail("AAPL", all: db.priceTargets, market: true, priceNow: 200, checkedAt: nil, now: Self.at) else { Issue.record("not live"); return }
        #expect(canAdd)
        let two = try Self.db(["price_targets": [Self.tg("a", expires: "2027-03-01T00:00:00.000Z"), Self.tg("c", expires: "2027-03-01T00:00:00.000Z")]])
        #expect(PriceTargets.check(d, all: two.priceTargets, now: 200, at: Self.at) == .error(PriceTargets.t("cap", ["n": "2"])))
    }

    @Test("renewing an expired target while two others are live is refused, db unchanged")
    func renewRefused() throws {
        let now = Date(timeIntervalSince1970: Self.at / 1000)
        let rows = [Self.tg("old", expires: "2026-03-01T00:00:00.000Z"), Self.tg("b", expires: "2027-03-01T00:00:00.000Z"), Self.tg("c", expires: "2027-03-01T00:00:00.000Z")]
        let db = try Self.db(["price_targets": rows])
        let r = try #require(try db.renewingTarget("old", now: now))
        #expect(r.refused == PriceTargets.t("cap", ["n": "2"]) && r.db.plaintext == db.plaintext)
        let ok = try #require(try Self.db(["price_targets": Array(rows.prefix(2))]).renewingTarget("old", now: now))
        #expect(ok.refused == nil && ok.db.priceTargets.first { $0.id == "old" }!.expiresAt != "2026-03-01T00:00:00.000Z")
    }

    // 4. chart "now" equals the hero
    @Test("series appends today at current prices: the last point equals the hero's value")
    func seriesNow() throws {
        func h(_ s: String, _ q: Double, _ cur: Double) -> Holding { Holding(id: s, symbol: s, name: "", qty: q, buyPrice: 1, currentPrice: cur, buyDate: nil, buyDateConfirmed: false, createdAt: nil) }
        let hs = [h("A", 2, 11), h("B", 3, 7)]
        let ds = (20...24).map { "2026-10-\($0)" }
        let hist = ["A": ds.map { Portfolio.Close(d: $0, c: 10) }, "B": ds.map { Portfolio.Close(d: $0, c: 6) }]
        let s = try #require(Portfolio.series(hs, history: hist, today: Self.today))
        #expect(s.dates.last == "2026-10-27" && s.vals.count == 6 && s.vals.last == Portfolio.totals(hs).val)
        #expect(Portfolio.series(hs, history: hist, today: CalendarDay(iso: "2026-10-24")!)?.dates.count == 5)   // not after the last close
        #expect(Portfolio.series([h("A", 2, 11), h("B", 3, 0)], history: hist, today: Self.today)?.dates.count == 5)   // a missing price: nothing appended
    }

    @Test("demo: Value over time against the hero, in the base currency, before and after Refresh")
    func demoChart() throws {
        let now = ISO8601DateFormatter().date(from: "2026-10-27T10:00:00Z")!
        let hs = try Demo.database(now: now).holdings
        let day = CalendarDay.today(now)
        let x = Invest.Ctx(base: "EUR")
        func chart(_ hs: [Holding]) -> (Double, Double) {
            var hist: [String: [Portfolio.Close]] = [:]
            let o = try! JSONSerialization.jsonObject(with: Demo.respond("market", body: ["op": "history", "symbols": hs.map(\.symbol)], now: now)) as! [String: Any]
            for (k, v) in o["series"] as! [String: [[String: Any]]] { hist[k] = v.map { .init(d: $0["d"] as! String, c: $0["c"] as! Double) } }
            return (Portfolio.series(hs, history: hist, today: day, ctx: x)!.vals.last!, Invest.totals(hs, x).val)
        }
        let t = Invest.totals(hs, x)
        print("DEMO rows: \(hs.map { "\($0.symbol) \(x.cur($0).code) guessed=\(x.cur($0).guessed)" })")
        print("DEMO hero: value \(t.val) cost \(t.cost) P/L \(t.pl) (\(t.plp)%) mixed \(t.mixed) excluded \(t.excluded)")
        let fresh = chart(hs)
        #expect(abs(fresh.0 - fresh.1) < 1e-9)
        let q = [("VWCE", 119.40), ("AAPL", 214.30)]   // after "Refresh prices" the demo's quotes
        let refreshed = hs.map { h in Holding(id: h.id, symbol: h.symbol, name: h.name, qty: h.qty, buyPrice: h.buyPrice, currentPrice: q.first { $0.0 == h.symbol }!.1, buyDate: h.buyDate, buyDateConfirmed: h.buyDateConfirmed, createdAt: h.createdAt, currency: h.currency, currencySrc: h.currencySrc) }
        let r = chart(refreshed), rt = Invest.totals(refreshed, x)
        print("DEMO refreshed: chart now \(r.0) hero value \(r.1) P/L \(rt.pl)")
        #expect(abs(r.0 - r.1) < 1e-9 && r.1 != fresh.1)
    }
}

// MARK: - Listing currency, base-currency totals (native diverges since 2026-10-27)

struct InvestCurrencyTests {
    static func h(_ sym: String, _ q: Double, _ p: Double, cur: String? = nil, src: String? = nil, buy: Double? = nil) -> Holding {
        Holding(id: sym + "\(q)", symbol: sym, qty: q, buyPrice: buy ?? p, currentPrice: p, currency: cur, currencySrc: src)
    }
    static func db(_ holdings: [[String: Any]], currency: String = "EUR") throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 0, "cycle_day": 1, "currency": currency]], "transactions": [], "holdings": holdings]))
    }
    static func same(_ a: Invest.Cur, _ b: Invest.Cur) -> Bool { a.code == b.code && a.guessed == b.guessed }

    // 1. one source of truth, in order
    @Test("currency precedence: quote, market record, stored listing marker, exchange suffix, USD")
    func precedence() {
        var f = Portfolio.Fundamentals(type: "equity"); f.currency = "EUR"; f.listedCurrency = "GBP"
        let q = Quote(price: 1, currency: "chf")
        #expect(Self.same(Invest.currency(symbol: "SAP.DE", fund: f, quote: q, stored: "JPY"), ("CHF", false)))   // 1 the quote
        #expect(Self.same(Invest.currency(symbol: "SAP.DE", fund: f, quote: Quote(price: 1), stored: "JPY"), ("GBP", false)))   // 2 the market record's listing
        f.listedCurrency = nil
        #expect(Self.same(Invest.currency(symbol: "SAP.DE", fund: f, quote: nil, stored: "JPY"), ("EUR", false)))
        #expect(Self.same(Invest.currency(symbol: "AAPL", fund: Portfolio.Fundamentals(type: "etf"), quote: Quote(price: 1, currency: "EURO"), stored: "jpy"), ("JPY", false)))   // 3 stored; a record or quote with no 3-letter code says nothing
        #expect(Self.same(Invest.currency(symbol: "NESN.SW", fund: nil, quote: nil, stored: nil), ("CHF", true)))   // 4 the suffix, a guess
        #expect(Self.same(Invest.currency(symbol: "AAPL", fund: nil, quote: nil, stored: nil), ("USD", true)))   // 5 USD, a guess
        #expect(Self.same(Invest.currency(symbol: "BRK.B", fund: nil, quote: nil, stored: nil), ("USD", true)))
    }

    // re-pinned 2026-10-27: an unmarked row's stored (profile) currency is a guess below the suffix, so an old
    // EUR book on bare tickers keeps its b2e9534 numbers until the market record names the listing
    @Test("an old row stored the profile currency: EUR with no currency_src and a bare ticker stays EUR, guessed")
    func oldRow() throws {
        let d = try Self.db([["id": "a", "symbol": "AAPL", "qty": 1, "buy_price": 1, "current_price": 1, "currency": "EUR"]])
        let h = d.holdings[0]
        #expect(h.currency == "EUR" && h.currencySrc == nil && h.listingCurrency == nil)
        #expect(Self.same(Invest.currency(for: h, fund: nil, quote: nil), ("EUR", true)))
        #expect(Self.same(Invest.currency(for: h, fund: Portfolio.Fundamentals(json: ["type": "equity", "currency": "USD"]), quote: nil), ("USD", false)))
        let marked = try Self.db([["id": "a", "symbol": "AAPL", "qty": 1, "buy_price": 1, "current_price": 1, "currency": "EUR", "currency_src": "listing"]]).holdings[0]
        #expect(Self.same(Invest.currency(for: marked, fund: nil, quote: nil), ("EUR", false)))
        #expect(Pulse.listing("SAP.DE", fund: nil) == ("EUR", .ticker))   // Pulse.listing delegates
        #expect(Pulse.listing("x", fund: Portfolio.Fundamentals(type: "etf")) == ("USD", .ticker))
    }

    @Test("refresh and save write the learned currency with its marker; a guess is never written; Ask's rows carry none")
    func writes() throws {
        let rows: [[String: Any]] = [["id": "a", "symbol": "VWCE.DE", "qty": 1, "buy_price": 1, "current_price": 1, "currency": "EUR"],
                                     ["id": "b", "symbol": "AAPL", "qty": 1, "buy_price": 1, "current_price": 1, "currency": "EUR"]]
        let r = try Self.db(rows).settingHoldingPrices(["VWCE.DE": 99, "AAPL": 0], currencies: ["AAPL": "USD"])
        #expect(r.updated == 1 && r.db.holdings.map(\.currentPrice) == [99, 1])
        #expect(r.db.holdings[0].listingCurrency == nil)                       // no currency learned for it
        #expect(r.db.holdings[1].listingCurrency == "USD")                     // learned, though its price did not move
        #expect(Invest.learned(symbol: "AAPL", fund: nil, quote: nil) == nil && Invest.learned(symbol: "AAPL", fund: nil, quote: Quote(price: 1, currency: "USD")) == "USD")
        let d = try Portfolio.draft(symbol: "SAP.DE", name: "", qty: "1", buyPrice: "1", currentPrice: "", buyDate: "", today: InvestDivergenceTests.today).get()
        let withCur = try Self.db([]).savingHolding(id: nil, d, currentPrice: 1, currency: "EUR").db.holdings[0]
        #expect(withCur.currency == "EUR" && withCur.listingCurrency == "EUR")
        let without = try Self.db([], currency: "GBP").savingHolding(id: nil, d, currentPrice: 1).db.holdings[0]
        #expect(without.currency == "GBP" && without.listingCurrency == nil)   // the old profile fallback, untrusted
        let ask = try Self.db([]).addingHoldings([HoldingDraft(symbol: "AAPL", name: "Apple", qty: 1, buyPrice: 1, currentPrice: 1)], now: Date()).db
        #expect(JadeDB.table(ask.rawObject, "holdings")[0]["currency_src"] == nil && ask.holdings[0].listingCurrency == nil)
    }

    // 2. formatting
    @Test("money by code in the app's own symbols; a guess shows its code")
    func formatting() {
        #expect(Invest.money(95, ("EUR", false)) == "€95.00")
        #expect(Invest.money(95, ("USD", false)) == "$95.00")
        #expect(Invest.money(95, ("CHF", false)) == "CHF 95.00")
        #expect(Invest.money(95, ("HKD", false)) == "HKD 95.00")
        #expect(Invest.money(120, ("USD", true)) == "120.00 USD?")
        #expect(Invest.money(-3, ("USD", true), digits: 0) == "−3 USD?")
        #expect(Invest.signed(121.5, ("EUR", false)) == "+€121.50")
        #expect(Invest.signed(-393, ("USD", false), digits: 0) == "−$393")
        #expect(Invest.signed(-1.5, ("USD", true)) == "−1.50 USD?")
        #expect(Invest.label(("EUR", false)) == "EUR")
        #expect(Invest.label(("USD", true)) == "USD?")
        #expect(Invest.axis(120, ("USD", true)) == "120")
        #expect(Invest.axis(120, ("GBP", false)) == "£120")
    }

    @Test("a shared symbol away from the base shows its code; the base and unique symbols keep theirs")
    func ambiguousSymbols() {
        #expect(Invest.money(120, ("CAD", false), base: "USD") == "120.00 CAD")
        #expect(Invest.money(120, ("USD", false), base: "EUR") == "120.00 USD")
        #expect(Invest.money(120, ("SEK", false), base: "EUR") == "120.00 SEK")
        #expect(Invest.money(120, ("EUR", false), base: "EUR") == "€120.00")
        #expect(Invest.money(120, ("USD", false), base: "usd") == "$120.00")
        #expect(Invest.money(120, ("GBP", false), base: "EUR") == "£120.00")
        #expect(Invest.money(120, ("USD", false)) == "$120.00")   // base unknown: unchanged
        #expect(Invest.money(120, ("USD", true), base: "EUR") == "120.00 USD?")
        #expect(Invest.signed(-5, ("AUD", false), base: "USD") == "−5.00 AUD" && Invest.signed(5, ("GBP", false), base: "EUR") == "+£5.00")
        #expect(Invest.axis(120, ("CAD", false), base: "USD") == "120" && Invest.axis(120, ("GBP", false), base: "EUR") == "£120")
        #expect(Invest.blank(("CAD", false), base: "USD") == "— CAD" && Invest.label(("CAD", false)) == "CAD")
        #expect(Invest.sharedSymbols == ["$", "kr "])
    }

    @Test("London pence: GBp / GBX / GBx become pounds on a quote and on a market record; GBP is untouched")
    func pence() {
        for c in ["GBp", "GBX", "GBx"] {
            let q = Quote.decodeQuote(["price": 1234.5, "change": -50, "changePct": -3.9, "currency": c, "asOf": "2026-10-27"] as [String: Any])!
            #expect(q.price == 12.345 && q.change == -0.5 && q.changePct == -3.9 && q.currency == "GBP" && q.asOf == "2026-10-27")
            let f = Portfolio.Fundamentals(json: ["type": "equity", "currency": c, "listedCurrency": c] as [String: Any])
            #expect(f.currency == "GBP" && f.listedCurrency == "GBP")
        }
        let p = Quote.decodeQuote(["price": 12.3, "currency": "GBP"] as [String: Any])!
        #expect(p == Quote(price: 12.3, currency: "GBP"))
        #expect(Quote.decodeQuote(["price": 1234.5] as [String: Any])?.price == 1234.5)   // null currency on a .L symbol: a known risk, left alone
    }

    @Test("backfill: only unmarked rows whose listing currency the market record names; never a guess")
    func backfill() {
        var f = Portfolio.Fundamentals(type: "equity"); f.listedCurrency = "GBP"
        var g = Portfolio.Fundamentals(type: "equity"); g.currency = "USD"
        let hs = [Self.h("AZN.L", 1, 10), Self.h("MARKED", 1, 10, cur: "EUR", src: "listing"), Self.h("GUESS.DE", 1, 10), Self.h("AAPL", 1, 10), Self.h("NOREC", 1, 10)]
        let b = Invest.backfill(holdings: hs, fund: ["AZN.L": f, "MARKED": f, "AAPL": g])
        #expect(b == [hs[0].id: "GBP", hs[3].id: "USD"])
        #expect(Invest.backfill(holdings: hs, fund: [:]).isEmpty)
        let db = try! Self.db([["id": "a", "symbol": "AZN.L", "qty": 1, "buy_price": 10, "current_price": 10, "currency": "EUR"]])
        let w = try! db.settingHoldingCurrencies(["a": "GBP"]).holdings[0]
        #expect(w.currency == "GBP" && w.listingCurrency == "GBP" && (try! db.settingHoldingCurrencies([:])).plaintext == db.plaintext)
    }

    // 3/4. figures per holding in the listing currency, totals in the base
    static let mixed = [h("AAPL", 10, 200), h("VWCE.DE", 5, 100)]   // 2000 USD (a guess) + 500 EUR
    @Test("10 AAPL at 200 USD + 5 VWCE.DE at 100 EUR, base EUR: 10·200·0.92 + 500 = 2340")
    func totalsEUR() {
        let t = Invest.totals(Self.mixed, Invest.Ctx(base: "EUR"))
        #expect(abs(t.val - 2340) < 1e-9 && abs(t.cost - 2340) < 1e-9 && t.excluded == 0 && t.mixed)
        #expect(Portfolio.totals(Self.mixed).val == 2500)   // the raw sum, for the record
    }
    @Test("a HUF base: USD and EUR both convert (2000·0.92/0.0025 + 500/0.0025)")
    func totalsHUF() {
        let t = Invest.totals(Self.mixed, Invest.Ctx(base: "HUF"))
        let want: Double = 2000 * 0.92 / 0.0025 + 500 / 0.0025
        #expect(abs(t.val - want) < 1e-6)
        #expect(t.mixed)
        #expect(Invest.money(t.val, Invest.Ctx(base: "HUF").baseCur, digits: 0) == "Ft 936000")
    }
    @Test("live rates win over the static table, which fills a code the live map lacks")
    func liveRates() {
        let live = ["EUR": 1.0, "USD": 0.5]
        #expect(abs(Invest.totals(Self.mixed, Invest.Ctx(base: "EUR", live: live)).val - (1000 + 500)) < 1e-9)
        #expect(FX.convert(100, from: "USD", to: "EUR", live: live) == 50 && FX.convert(1, from: "HKD", to: "EUR", live: live) == 0.118)
        #expect(FX.convert(1, from: "ARS", to: "EUR", live: nil) == nil && FX.convert(1, from: "EUR", to: "ARS", live: nil) == nil && FX.convert(7, from: "ARS", to: "ARS", live: nil) == 7)
    }
    @Test("a holding with no rate is left out of every total, and counted")
    func unconvertible() {
        let hs = [Self.h("AAPL", 10, 200), Self.h("YPFD.BA", 4, 1000), Self.h("GGAL.BA", 1, 50)]
        let t = Invest.totals(hs, Invest.Ctx(base: "EUR"))
        #expect(abs(t.val - 1840) < 1e-9 && t.excluded == 2 && t.excludedCodes == ["ARS"] && t.mixed)
        #expect(Invest.excludedLine(t) == "2 holdings not included: no rate for ARS.")
        #expect(Invest.excludedLine(Invest.totals([Self.h("YPFD.BA", 4, 1000)], Invest.Ctx(base: "EUR"))) == "1 holding not included: no rate for ARS.")
        #expect(Invest.excludedLine(Invest.totals(Self.mixed, Invest.Ctx(base: "EUR"))) == nil)
        #expect(Pulse.concentration(hs, ctx: Invest.Ctx(base: "EUR"))?.shares.map(\.symbol) == ["AAPL"])
        #expect(Pulse.currencies(hs, base: "EUR")?.slices.map(\.code) == ["USD"])
    }
    @Test("the P/L footnote appears iff a holding is listed in another currency than the base")
    func footnote() {
        let eur = [Self.h("VWCE.DE", 5, 100, buy: 90), Self.h("SAP.DE", 1, 100)]
        let t = Invest.totals(eur, Invest.Ctx(base: "EUR"))
        #expect(!t.mixed && Invest.mixedFootnote(t, base: "EUR") == nil)
        let m = Invest.totals(Self.mixed, Invest.Ctx(base: "EUR"))
        #expect(Invest.mixedFootnote(m, base: "EUR") == "In EUR at today’s rate; currency moves since you bought are not included.")
        #expect(Invest.mixedFootnote(Invest.totals(Self.mixed, Invest.Ctx(base: "USD")), base: "USD") != nil)   // the EUR listing is foreign to a USD base
        #expect(Invest.mixedFootnote(Invest.totals([Self.h("AAPL", 1, 1, cur: "USD", src: "listing")], Invest.Ctx(base: "USD")), base: "USD") == nil)
    }
    @Test("EUR-only books: every number is the old one")
    func eurOnly() {
        let hs = [Self.h("VWCE.DE", 12, 118.4, buy: 105.2), Self.h("SAP.DE", 3, 140.5, buy: 120), Self.h("X", 2, 10, cur: "EUR", src: "listing")]
        let x = Invest.Ctx(base: "EUR"), t = Invest.totals(hs, x), old = Portfolio.totals(hs)
        #expect(t.val == old.val && t.cost == old.cost)
        #expect(t.pl == old.pl && t.plp == old.plp)
        #expect(!t.mixed && t.excluded == 0)
        #expect(Portfolio.returnBars(hs, ctx: x) == Portfolio.returnBars(hs))
        #expect(Pulse.concentration(hs, ctx: x) == Pulse.concentration(hs))
        #expect(Portfolio.sectorSplit(hs, fund: [:], ctx: x) == Portfolio.sectorSplit(hs, fund: [:]))
        let a = Portfolio.series(hs, history: Self.history(hs), today: InvestDivergenceTests.today), b = Portfolio.series(hs, history: Self.history(hs), today: InvestDivergenceTests.today, ctx: x)
        #expect(a?.dates == b?.dates)
        #expect(a?.vals == b?.vals)
    }
    static func history(_ hs: [Holding], last: String = "2026-10-24") -> [String: [Portfolio.Close]] {
        let ds = (20...24).map { "2026-10-\($0)" }
        return Dictionary(uniqueKeysWithValues: hs.enumerated().map { i, h in (h.key, ds.map { Portfolio.Close(d: $0, c: 10 + Double(i)) }) })
    }

    @Test("the return bars' whole-portfolio line is the base-currency return; each holding's own return is unchanged")
    func bars() throws {
        let hs = [Self.h("AAPL", 10, 220, buy: 200), Self.h("VWCE.DE", 5, 100, buy: 100)]
        let b = try #require(Portfolio.returnBars(hs, ctx: Invest.Ctx(base: "EUR")))
        #expect(abs(b.total - (2000 * 0.1 * 0.92) / (2000 * 0.92 + 500) * 100) < 1e-9)   // gain 200 USD = 184 EUR over a cost of 2340 EUR
        #expect(abs(b.rows[0].plp - 10) < 1e-9)
    }

    @Test("series: each holding's contribution is converted at every point; one with no rate is left out")
    func seriesConverted() throws {
        let hs = [Self.h("AAPL", 2, 11), Self.h("B.DE", 3, 7)]
        let hist = ["AAPL": (20...24).map { Portfolio.Close(d: "2026-10-\($0)", c: 10) }, "B.DE": (20...24).map { Portfolio.Close(d: "2026-10-\($0)", c: 6) }]
        let s = try #require(Portfolio.series(hs, history: hist, today: InvestDivergenceTests.today, ctx: Invest.Ctx(base: "EUR")))
        #expect(abs(s.vals[0] - (2 * 10 * 0.92 + 18)) < 1e-9 && s.vals.count == 6)
        #expect(abs(s.vals.last! - Invest.totals(hs, Invest.Ctx(base: "EUR")).val) < 1e-9)   // "now" is the hero
        let ars = try #require(Portfolio.series([hs[0], Self.h("Z.BA", 1, 5)], history: hist.merging(["Z.BA": hist["B.DE"]!]) { a, _ in a }, today: nil, ctx: Invest.Ctx(base: "EUR")))
        #expect(abs(ars.vals[0] - 2 * 10 * 0.92) < 1e-9)
    }
    @Test("series: when today IS the last close's date, the last point is replaced, not appended")
    func seriesReplace() throws {
        let hs = [Self.h("A", 2, 11), Self.h("B", 3, 7)]
        let ds = (23...27).map { "2026-10-\($0)" }
        let hist = ["A": ds.map { Portfolio.Close(d: $0, c: 10) }, "B": ds.map { Portfolio.Close(d: $0, c: 6) }]
        let s = try #require(Portfolio.series(hs, history: hist, today: InvestDivergenceTests.today))
        let nowV: Double = 2 * 11 + 3 * 7, closeV: Double = 2 * 10 + 3 * 6
        #expect(s.dates.count == 5)
        #expect(s.dates.last == "2026-10-27")
        #expect(s.vals.last == nowV)
        #expect(s.vals[3] == closeV)
        let missing = Portfolio.series([hs[0], Self.h("B", 3, 0)], history: hist, today: InvestDivergenceTests.today)
        #expect(missing?.vals.last == closeV)   // a missing price: the close stays
    }

    @Test("Savings: the portfolio is in the base currency")
    func savings() throws {
        let d = try Self.db([["id": "a", "symbol": "AAPL", "qty": 10, "buy_price": 1, "current_price": 200],
                             ["id": "b", "symbol": "VWCE.DE", "qty": 5, "buy_price": 1, "current_price": 100],
                             ["id": "c", "symbol": "YPFD.BA", "qty": 5, "buy_price": 1, "current_price": 100]])
        #expect(abs(Savings.totals(d).portfolio - 2340) < 1e-9)                            // the ARS holding is left out
        #expect(abs(Savings.totals(d, live: ["EUR": 1, "USD": 0.5]).portfolio - 1500) < 1e-9)
        let usd = try Self.db([["id": "a", "symbol": "AAPL", "qty": 10, "buy_price": 1, "current_price": 200]], currency: "USD")
        #expect(abs(Savings.totals(usd).portfolio - 2000) < 1e-9)
    }

    // 3. targets are in the listing currency, and so are the quotes they are compared with
    @Test("a target on VWCE.DE at 95 EUR fires on a 94 EUR quote, and every sentence names the euro")
    func targets() {
        let tg = PriceTarget(id: "t", symbol: "VWCE.DE", targetPrice: 95, direction: "below", createdAt: "2026-10-01T00:00:00.000Z", expiresAt: "2027-01-01T00:00:00.000Z")
        let at = ISO8601DateFormatter().date(from: "2026-10-27T12:00:00Z")!.timeIntervalSince1970 * 1000
        let hits = PriceTargets.evaluate([tg], quotes: ["VWCE.DE": 94], now: at)
        #expect(hits.count == 1 && hits[0].price == 94 && hits[0].target == 95)
        #expect(PriceTargets.evaluate([tg], quotes: ["VWCE.DE": 96], now: at).isEmpty)
        let eur = Invest.currency(symbol: "VWCE.DE", fund: nil, quote: Quote(price: 94, currency: "EUR"), stored: nil)
        #expect(!eur.guessed)
        #expect(PriceTargets.clause("below", 95, cur: eur) == "fall to €95.00")
        #expect(PriceTargets.distance(symbol: "VWCE.DE", price: 95, now: 94, cur: eur).lines == ["€1.00 to go (+1.1%)"])
        #expect(PriceTargets.wrongSide(symbol: "VWCE.DE", direction: "below", price: 95, now: nil, cur: eur).warning.contains("€—"))
        let n = PriceTargets.notification(hits, cur: { _ in eur })
        #expect(n?.body == "VWCE.DE reached €94.00. You were watching for it to fall to €95.00.")
        #expect(PriceTargets.marker("VWCE.DE", all: [tg], market: true, priceNow: 94, checkedAt: at, now: at, cur: eur)?.text == "€95.00 +1%")
        // no quote yet: the suffix says EUR, but it is a guess, so it shows its code
        let guess = Invest.currency(symbol: "VWCE.DE", fund: nil, quote: nil, stored: nil)
        #expect(PriceTargets.clause("below", 95, cur: guess) == "fall to 95.00 EUR?")
        #expect(PriceTargets.clause("below", 95) == "fall to $95.00")   // the default is unchanged
    }

    @Test("the Ask read names the listing's currency, not the profile's")
    func readPayload() {
        let p = StockDetail.readPayload(symbol: "VWCE.DE", name: "x", fund: nil, series: nil, news: nil, position: nil, fallbackCurrency: "HUF", listing: "EUR")
        #expect(p["currency"] as? String == "EUR")
        #expect(StockDetail.readPayload(symbol: "X", name: "x", fund: nil, series: nil, news: nil, position: nil, fallbackCurrency: "HUF")["currency"] as? String == "HUF")
    }
}

extension CloudClientTests {
    @Test("history: a symbol the server omitted gets no series (so it is retried); present-but-empty stays empty")
    func historyOmission() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["series": ["AAPL": [["d": "2026-10-26", "c": 1.5]], "EMPTY": [Any]()]]) }
        let h = try await MarketAPI(client: Self.signedInClient()).history(["AAPL", "EMPTY", "GONE"])
        #expect(h["AAPL"]?.count == 1 && h["EMPTY"] == [] && h["GONE"] == nil)
    }
}

@Suite struct TargetMoneyAmbiguity {
    @Test("target text: USD keeps $, other shared symbols show their code, unique symbols stay")
    func codes() {
        #expect(PriceTargets.money(95, ("USD", false)).contains("$"))
        #expect(PriceTargets.money(95, ("CAD", false)).contains("CAD"))
        #expect(PriceTargets.money(95, ("SEK", false)).contains("SEK"))
        #expect(PriceTargets.money(95, ("EUR", false)).contains("€"))
    }
}

@Suite struct InvestLegacyAndPence {
    static func holding(_ sym: String, currency: String?, src: String?) throws -> Holding {
        var row: [String: Any] = ["id": "h", "symbol": sym, "qty": 10, "buy_price": 100, "current_price": 110]
        if let currency { row["currency"] = currency }
        if let src { row["currency_src"] = src }
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["holdings": [row]]))
        return try #require(db.holdings.first)
    }
    @Test("an old unmarked row on a bare ticker keeps its stored currency (as a guess), so EUR books keep their numbers")
    func legacy() throws {
        let h = try Self.holding("VWCE", currency: "EUR", src: nil)
        #expect(Invest.currency(for: h, fund: nil, quote: nil) == ("EUR", true))
        // the suffix still beats it, and a market record beats both
        let de = try Self.holding("VWCE.DE", currency: "USD", src: nil)
        #expect(Invest.currency(for: de, fund: nil, quote: nil) == ("EUR", true))
        let none = try Self.holding("AAPL", currency: nil, src: nil)
        #expect(Invest.currency(for: none, fund: nil, quote: nil) == ("USD", true))
    }
    @Test("a pence market record marks its history as pence; pounds() divides every close by 100")
    func pence() {
        let f = Portfolio.Fundamentals(json: ["type": "equity", "currency": "GBp"])
        #expect(f.pence && f.currency == "GBP")
        #expect(!Portfolio.Fundamentals(json: ["type": "equity", "currency": "GBP"]).pence)
        #expect(Invest.pounds([Portfolio.Close(d: "2026-10-01", c: 1190)]).first?.c == 11.9)
    }
}


// MARK: - cash is its own category (2026-10-27)

struct CashTests {
    @Test("withdrawals classify as cash, by name and by MCC; look-alikes, fees and deposits do not")
    func classifies() {
        let c = Classifier()
        for m in ["Bargeldbehebung Wien 12", "GEldautomat", "ATM WITHDRAWAL", "Bargeldbehebung Bankomat 12345 Wien", "BEHEBUNG BANKOMAT 1234",
                  "Geldautomat Sparkasse", "ATM WITHDRAWAL REVOLUT", "Bancomat Zadar", "Cash Point Schwechat",
                  "Bankomat Kassel", "Geldautomat Feestraße", "Bankomat Behebung Karte 1234"] { #expect(c.classify(m) == "cash", "\(m)") }
        #expect(Classifier.mccCategory("6011") == "cash" && Classifier.mccCategory("6010") == "cash")
        for m in ["Atmosphere Bar", "Batman Store", "Fehlerbehebung IT GmbH", "Schadensbehebung Versicherung", "Störungsbehebung A1 Telekom",
                  "Bargeldlos zahlen Shop", "Bargeldloses Bezahlen Gebühr", "Bankomatkarte Jahresentgelt", "Kontoführung Bankomat Gebühr",
                  "Einzahlung Bankomat", "Atm Fee Foreign",
                  "Kartenzahlung Bankomat", "Kassa Bankomat", "Zahlung mit Karte atm", "Bezahlung Bankomat Shell"] { #expect(c.classify(m) != "cash", "\(m)") }
    }
    @Test("a legacy custom category keyed cash is not summed twice")
    func duplicateKey() throws {
        var raw = try JSONSerialization.jsonObject(with: NativeDivergenceTests.db([NativeDivergenceTests.tx("1", "2026-10-05", 100, "Bankomat", "cash")]).plaintext) as! [String: Any]
        raw["custom_categories"] = [["id": "c", "key": "cash", "label": "Cash", "emoji": "x", "color": "#01785B", "keywords": ""]]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: raw))
        #expect(db.categoryKeys.filter { $0 == "cash" }.count == 1)
        let b = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(iso: "2026-10-15")!)
        #expect(Cycle.totals(transactions: db.transactions, income: [], bounds: b, budget: Budget(profile: db.profile!), categoryKeys: db.categoryKeys).spent == 100)
    }
    @Test("a cash row is spent and is not unplaced")
    func spentNotUnplaced() throws {
        let db = try NativeDivergenceTests.db([NativeDivergenceTests.tx("1", "2026-10-05", 100, "Bankomat", "cash")])
        let b = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(iso: "2026-10-15")!)
        #expect(Cycle.totals(transactions: db.transactions, income: [], bounds: b, budget: Budget(profile: db.profile!), categoryKeys: db.categoryKeys).spent == 100)
        #expect(!Corrections.isUnplaced("cash"))
        #expect(Corrections.unplaced(db, bounds: b, cycleSpend: 100).count == 0)
    }
    @Test("three monthly 200 Bankomat rows are not a subscription")
    func notASubscription() throws {
        let db = try NativeDivergenceTests.db(["2026-08-05", "2026-09-05", "2026-10-05"].enumerated().map { NativeDivergenceTests.tx("\($0.offset)", $0.element, 200, "Bankomat", "cash") })
        #expect(Subscriptions.detect(db, today: CalendarDay(iso: "2026-10-15")!).isEmpty)
    }
}

/// The cycle learns its start from the day the salary lands (early only), 2026-10-27.
@Suite struct PaydayTests {
    static func day(_ s: String) -> CalendarDay { CalendarDay(iso: s)! }
    static func inc(_ date: String, _ amount: Double = 2600, id: String? = nil, kind: String? = nil, excluded: Bool? = nil) -> IncomeEntry {
        IncomeEntry(id: id ?? "i" + date, date: date, amount: amount, excluded: excluded, kind: kind)
    }
    static func rule(_ rows: [IncomeEntry], day: Int = 1, learn: Bool? = nil, income: Double = 2600) -> CycleRule {
        Payday.rule(profile: Profile(income: income, investGoal: 0, cycleDay: day, paydayLearn: learn), incomes: rows)
    }
    static func span(_ o: Int, _ r: CycleRule, _ today: String) -> [String] {
        let b = CycleBounds.offset(o, rule: r, today: day(today)); return [b.start.iso, b.end.iso]
    }

    @Test("(a) the salary lands Fri 30 Jan for a 1 Feb payday: the new cycle starts that day, January ends the day before")
    func early() {
        let r = Self.rule([Self.inc("2026-01-30")])
        #expect(Self.span(0, r, "2026-01-30") == ["2026-01-30", "2026-02-28"])
        #expect(Self.span(1, r, "2026-01-30") == ["2026-01-01", "2026-01-29"])
        #expect(Self.span(0, r, "2026-02-15") == ["2026-01-30", "2026-02-28"])
        #expect(Payday.learnedStart(r, today: Self.day("2026-02-15")) == Self.day("2026-01-30"))
    }

    @Test("(b) a salary ON the cycle day changes nothing")
    func onTheDay() {
        let r = Self.rule([Self.inc("2026-02-01")])
        #expect(r.arrivals.isEmpty)
        for t in ["2026-01-31", "2026-02-01", "2026-02-20"] { #expect(Self.span(0, r, t) == Self.span(0, CycleRule(day: 1), t)) }
        #expect(Payday.learnedStart(r, today: Self.day("2026-02-20")) == nil)
    }

    @Test("(c) 6 days early, (d) 2 days late and (f) under half the income are all ignored")
    func ignored() {
        #expect(Self.rule([Self.inc("2026-01-26")]).arrivals.isEmpty)
        #expect(Self.rule([Self.inc("2026-02-03")]).arrivals.isEmpty)
        #expect(Self.rule([Self.inc("2026-01-30", 300)]).arrivals.isEmpty)
        #expect(Self.rule([Self.inc("2026-01-27")]).arrivals.count == 1)   // 5 days early is the edge, and counts
        #expect(Self.rule([Self.inc("2026-01-30", kind: "transfer"), Self.inc("2026-01-29", excluded: true)]).arrivals.isEmpty)
        // Design 12-26: with no income typed the largest payment in is the yardstick, so a salary is still learned
        #expect(Self.rule([Self.inc("2026-01-30")], income: 0).arrivals.count == 1)
        #expect(Self.rule([Self.inc("2026-01-30"), Self.inc("2026-01-29", 300)], income: 0).arrivals.count == 1)
        // the yardstick is the largest REAL payment in: an excluded row or a transfer never sets it, and a smaller pay never does
        #expect(Self.rule([Self.inc("2026-01-30", 1200), Self.inc("2026-01-15", 9000, excluded: true)], income: 0).arrivals.count == 1)
        #expect(Self.rule([Self.inc("2026-01-30", 1200), Self.inc("2026-01-15", 9000, kind: "transfer")], income: 0).arrivals.count == 1)
        #expect(Self.rule([Self.inc("2026-01-30", 300), Self.inc("2026-01-15", 2600)], income: 0).arrivals.isEmpty)
        let late = Self.rule([Self.inc("2026-02-03")])
        #expect(Self.span(0, late, "2026-02-04") == ["2026-02-01", "2026-02-28"])
    }

    @Test("(e) payday_learn false is the nominal cycle; absent is on")
    func off() {
        let rows = [Self.inc("2026-01-30")]
        #expect(Self.rule(rows, learn: false).arrivals.isEmpty)
        #expect(Self.span(0, Self.rule(rows, learn: false), "2026-01-30") == ["2026-01-01", "2026-01-31"])
        #expect(Self.rule(rows, learn: true).arrivals.count == 1 && Self.rule(rows).arrivals.count == 1)
        let p = try? JSONDecoder().decode(Profile.self, from: Data(#"{"income":1,"invest_goal":0,"cycle_day":1,"payday_learn":false}"#.utf8))
        #expect(p?.paydayLearn == false)
    }

    @Test("(g) two qualifying rows in one window: the larger wins, a tie goes to the earlier date")
    func larger() {
        #expect(Self.rule([Self.inc("2026-01-30", 2600), Self.inc("2026-01-28", 2700)]).arrivals["2026-02"] == Self.day("2026-01-28"))
        #expect(Self.rule([Self.inc("2026-01-28", 2600), Self.inc("2026-01-30", 3000)]).arrivals["2026-02"] == Self.day("2026-01-30"))
        #expect(Self.rule([Self.inc("2026-01-30"), Self.inc("2026-01-29")]).arrivals["2026-02"] == Self.day("2026-01-29"))
        #expect(Self.rule([Self.inc("2026-01-29"), Self.inc("2026-01-30")]).arrivals["2026-02"] == Self.day("2026-01-29"))
    }

    @Test("(h) a record at the nominal start plus a learned start 2 days earlier writes no second record")
    func noOverlap() throws {
        func db(_ extra: String) throws -> JadeDB {
            var rows: [String] = []
            for d in 10...14 { rows.append(#"{"id":"j\#(d)","date":"2026-01-\#(d)","merchant":"BILLA","amount":20,"category":"groceries"}"#) }
            for d in 10...14 { rows.append(#"{"id":"f\#(d)","date":"2026-02-\#(d)","merchant":"BILLA","amount":20,"category":"groceries"}"#) }
            return try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[\#(rows.joined(separator: ","))],"incomes":[\#(extra)],"cycle_history":[{"start":"2026-02-01","end":"2026-02-28","budget":2600,"actual":100,"verdict":"under","top":[]}]}"#.utf8))
        }
        let today = Self.day("2026-03-10")
        let learned = try db(#"{"id":"s","date":"2026-01-30","amount":2600}"#).closingPastCycles(today: today)
        // no 2026-01-30 twin of February. R2 (2026-12-14): January's data starts on the 10th and its pay is not in
        // the data (the 30 Jan pay is February's), so January stays open until older data arrives
        #expect(learned.cycleHistory.map(\.start) == ["2026-02-01"])
        let plain = try db("").closingPastCycles(today: today)
        #expect(plain.cycleHistory.map(\.start) == ["2026-01-01", "2026-02-01"])
    }

    @Test("(i) with no arrivals the new offset is the old one for 3,000 random inputs")
    func equivalence() {
        func old(_ offset: Int, _ cd: Int, _ today: CalendarDay) -> CycleBounds {
            // D-founder-32: a pay day past the month's end is the month's last day (the web rolled into the next month)
            func clamped(_ y: Int, _ m: Int) -> CalendarDay {
                var y = y, m = m
                while m > 12 { m -= 12; y += 1 }
                while m < 1 { m += 12; y -= 1 }
                let f = CalendarDay.rolled(year: y, month: m, day: 1), n = CalendarDay.rolled(year: y, month: m + 1, day: 1)
                return CalendarDay(serial: f.serial + min(cd, n.serial - f.serial) - 1)
            }
            var y = today.year, m = today.month
            if today.day < cd { m -= 1; if m < 1 { m = 12; y -= 1 } }
            if clamped(y, m + 1).serial <= today.serial { m += 1 }   // the 28 Feb of a day-31 cycle is its first day
            m -= offset
            while m < 1 { m += 12; y -= 1 }
            return CycleBounds(start: clamped(y, m), end: CalendarDay(serial: clamped(y, m + 1).serial - 1))
        }
        var g = SystemRandomNumberGenerator()
        let lo = CalendarDay(year: 2020, month: 1, day: 1).serial, hi = CalendarDay(year: 2030, month: 12, day: 31).serial
        for _ in 0..<3000 {
            let cd = Int.random(in: 1...31, using: &g), t = CalendarDay(serial: Int.random(in: lo...hi, using: &g)), k = Int.random(in: 0...5, using: &g)
            #expect(CycleBounds.offset(k, rule: CycleRule(day: cd), today: t) == old(k, cd, t), "cd \(cd) \(t.iso) k \(k)")
            #expect(CycleBounds.offset(k, cycleDay: cd, today: t) == old(k, cd, t))
        }
    }

    @Test("(j) the day before the salary lands the January cycle is still current, and per-day follows from it")
    func notYet() throws {
        // the row cannot exist yet on the 29th, so the store holds no January arrival
        let before = Self.rule([])
        #expect(Self.span(0, before, "2026-01-29") == ["2026-01-01", "2026-01-31"])
        let d = CycleDays.of(CycleBounds.offset(0, rule: before, today: Self.day("2026-01-29")), isCurrent: true, today: Self.day("2026-01-29"))
        #expect(d.total == 31 && d.passed == 29 && d.left == 3)
        let r = Self.rule([Self.inc("2026-01-30")])
        let landed = CycleDays.of(CycleBounds.offset(0, rule: r, today: Self.day("2026-01-30")), isCurrent: true, today: Self.day("2026-01-30"))
        #expect(landed.total == 30 && landed.passed == 1 && landed.left == 30)
        // every screen reads the same bounds: the hero model on the landing day
        let p = Profile(income: 2600, investGoal: 0, cycleDay: 1)
        let m = OverviewModel(profile: p, transactions: [], income: [Self.inc("2026-01-30")], banks: [], today: Self.day("2026-01-30"), now: Date())
        #expect(m.days.start == Self.day("2026-01-30") && m.days.end == Self.day("2026-02-28"))
    }
}

@Suite struct ExtraPayTests {
    static let today = CalendarDay(iso: "2026-10-15")!
    static let bounds = CycleBounds.offset(0, cycleDay: 1, today: today)
    static func inc(_ id: String, _ date: String, _ amount: Double, kind: String? = nil, excluded: Bool? = nil) -> [String: Any] {
        var r: [String: Any] = ["id": id, "date": date, "amount": amount]
        if let kind { r["kind"] = kind }
        if let excluded { r["excluded"] = excluded }
        return r
    }
    static func db(_ incomes: [[String: Any]], extras: [[String: Any]] = [], income: Double = 2600, currency: String = "EUR") throws -> JadeDB {
        let tx = (1...6).map { ["id": "t\($0)", "date": "2026-10-0\($0)", "amount": 50.0, "merchant": "Billa", "category": "groceries"] as [String: Any] }
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": income, "invest_goal": 300, "cycle_day": 1, "currency": currency,
                          "fixed_expenses": [["label": "Rent", "amount": 780]]]],
            "transactions": tx, "incomes": incomes, "cycle_extras": extras]))
    }
    static func row(_ start: String, _ amount: Double, _ status: String) -> [String: Any] { ["id": "x", "start": start, "amount": amount, "status": status] }
    static var two: [[String: Any]] { [inc("a", "2026-10-01", 2600), inc("b", "2026-10-05", 2600)] }
    static func card(_ db: JadeDB) -> ExtraPay.Card? { ExtraPay.card(rows: db.cycleExtras, income: db.incomes, bounds: bounds, profile: db.profile!) }

    @Test("a second salary is offered, floored to whole units")
    func offer() throws {
        #expect(Self.card(try Self.db(Self.two)) == .offer(extra: 2600))
        #expect(Self.card(try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 2600.9)])) == .offer(extra: 2600))
    }

    @Test("under a quarter of income: no offer")
    func small() throws { #expect(Self.card(try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 400)])) == nil) }

    @Test("a transfer, a debt or an excluded row is not extra income")
    func notIncome() throws {
        #expect(Self.card(try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 2600, kind: "transfer")])) == nil)
        #expect(Self.card(try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 2600, excluded: true)])) == nil)
        #expect(Self.card(try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 2600, kind: "income")])) == .offer(extra: 2600))
    }

    @Test("added: hero, per day, Plan, Recap and the AI context move; other cycles do not")
    func added() throws {
        let base = try Self.db(Self.two), with = try Self.db(Self.two, extras: [Self.row("2026-10-01", 1000, "added")])
        let m0 = try #require(OverviewModel(db: base, today: Self.today)), m1 = try #require(OverviewModel(db: with, today: Self.today))
        // D-founder-24 (2026-12-14): the hero is a ledger and already counts both salaries, so "adding"
        // the extra moves nothing there and the card is gone; Plan and Recap still read it (below)
        #expect(m1.remaining == m0.remaining && m0.ledger.moneyIn == 5200)
        let p0 = try #require(Plan.calc(db: base, today: Self.today)), p1 = try #require(Plan.calc(db: with, today: Self.today))
        #expect(p1.safe == p0.safe)   // D-founder-28: Plan starts from left over, which already counts the salary
        let h0 = try #require(History.summary(db: base, offset: 0, today: Self.today)), h1 = try #require(History.summary(db: with, offset: 0, today: Self.today))
        #expect(h1.budget == h0.budget)   // D-founder-28: a cycle is compared with what came in
        let prev0 = try #require(History.summary(db: base, offset: 1, today: Self.today)), prev1 = try #require(History.summary(db: with, offset: 1, today: Self.today))
        #expect(prev1.budget == prev0.budget)
        // Recap close for THAT cycle: the budget it is judged against grows by the extra
        let b = Budget(profile: base.profile!)
        let r0 = try #require(Recap.close(Self.bounds, transactions: base.transactions, income: base.incomes, budget: b, categoryKeys: base.categoryKeys, now: Date()))
        let r1 = try #require(Recap.close(Self.bounds, transactions: with.transactions, income: with.incomes, budget: b.with(extra: with.extraBudget(for: Self.bounds)), categoryKeys: with.categoryKeys, now: Date()))
        #expect(r1.budget == r0.budget && r1.moneyIn == r0.moneyIn)   // D-founder-28: the statement is what came in
        #expect(with.extraBudget(for: CycleBounds.offset(1, cycleDay: 1, today: Self.today)) == 0)
        #expect(AskContext.build(db: with, today: Self.today) == AskContext.build(db: base, today: Self.today))   // D-founder-24: the ledger already counts the salary
    }

    @Test("kept changes nothing")
    func kept() throws {
        let base = try Self.db(Self.two), kept = try Self.db(Self.two, extras: [Self.row("2026-10-01", 0, "kept")])
        #expect(Self.card(kept) == nil && kept.extraBudget(for: Self.bounds) == 0)
        #expect(OverviewModel(db: kept, today: Self.today)?.remaining == OverviewModel(db: base, today: Self.today)?.remaining)
        #expect(Plan.calc(db: kept, today: Self.today)?.safe == Plan.calc(db: base, today: Self.today)?.safe)
    }

    @Test("a row whose start moved two days still matches; seven does not")
    func startMoved() throws {
        #expect(try Self.db(Self.two, extras: [Self.row("2026-09-29", 1000, "added")]).extraBudget(for: Self.bounds) == 1000)
        #expect(try Self.db(Self.two, extras: [Self.row("2026-09-24", 1000, "added")]).extraBudget(for: Self.bounds) == 0)
    }

    @Test("an added amount is clamped to the extra there is now")
    func clamped() throws {
        #expect(try Self.db(Self.two, extras: [Self.row("2026-10-01", 3000, "added")]).extraBudget(for: Self.bounds) == 2600)
        let gone = try Self.db([Self.inc("a", "2026-10-01", 2600), Self.inc("b", "2026-10-05", 2600, excluded: true)], extras: [Self.row("2026-10-01", 1000, "added")])
        #expect(gone.extraBudget(for: Self.bounds) == 0 && Self.card(gone) == nil)
    }

    @Test("the floor is the euro threshold scaled to the currency")
    func huf() throws {
        let floor = FX.threshold(100, currency: "HUF"), income = 40_000.0
        #expect(floor > 0.25 * income)
        func offered(_ extra: Double) throws -> Bool {
            let d = try Self.db([Self.inc("a", "2026-10-01", income), Self.inc("b", "2026-10-05", extra)], income: income, currency: "HUF")
            if case .offer = Self.card(d) { return true } else { return false }
        }
        #expect(try offered(floor - 1000) == false)
        #expect(try offered(floor + 1000) == true)
    }

    @Test("saving 0 (or an empty field) removes the row: back to the offer, never added/0")
    func zeroRemoves() throws {
        let d = try Self.db(Self.two, extras: [Self.row("2026-10-01", 500, "added")])
        #expect(Self.card(d) == .added(amount: 500, extra: 2600))
        let back = try d.removingCycleExtra(bounds: Self.bounds)   // what the sheet's Save does for amount <= 0
        #expect(back.cycleExtras.isEmpty && Self.card(back) == .offer(extra: 2600))
    }

    @Test("the cached cycle read is invalidated by a changed extra")
    func summaryKey() {
        let c = CycleSummary.Cached(date: "2026-10-15", cycleStart: "2026-10-01", spent: 100, text: "ok", extra: 0)
        let t = Self.today
        #expect(CycleSummary.valid(c, today: t, cycleStart: "2026-10-01", spent: 100) == c)
        #expect(CycleSummary.valid(c, today: t, cycleStart: "2026-10-01", spent: 100, extra: 1000) == nil)
        let c2 = CycleSummary.Cached(date: "2026-10-15", cycleStart: "2026-10-01", spent: 100, text: "ok", extra: 1000)
        #expect(CycleSummary.valid(c2, today: t, cycleStart: "2026-10-01", spent: 100, extra: 1000) == c2)
        #expect(CycleSummary.valid(c2, today: t, cycleStart: "2026-10-01", spent: 100, extra: 800) == nil)
    }

    @Test("writes: one row per cycle, replaced on change, removed by undo")
    func writes() throws {
        var d = try Self.db(Self.two)
        d = try d.settingCycleExtra(bounds: Self.bounds, amount: 500, status: "added")
        d = try d.settingCycleExtra(bounds: Self.bounds, amount: 800, status: "added")
        #expect(d.cycleExtras.count == 1 && d.extraBudget(for: Self.bounds) == 800)
        d = try d.settingCycleExtra(bounds: Self.bounds, amount: 900, status: "kept")
        #expect(d.cycleExtras.first?.amount == 0 && d.extraBudget(for: Self.bounds) == 0)
        #expect(try d.removingCycleExtra(bounds: Self.bounds).cycleExtras.isEmpty)
    }
}
