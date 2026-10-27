import Testing
import Foundation
@testable import JadeCore

// Native deliberately diverges from the web since 2026-10-27 (Karan approved): category averages
// over cycles with data, euro thresholds scaled to the currency, and a posted bill not counted
// twice in the Plan. The web vectors for the unchanged paths stay green in their own suites.

struct NativeDivergenceTests {
    static func db(_ tx: [[String: Any]], upcoming: [[String: Any]] = [], currency: String = "EUR") throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": currency,
                          "fixed_expenses": [["label": "Rent", "amount": 780]]]],
            "transactions": tx, "upcoming": upcoming]))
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
        let ins = Insights.generate(db: db, today: Self.today)
        let weekly = try #require(ins.first { $0.title == Insights.t("ins.weekly.title") })
        let amounts = weekly.body.matches(of: /€(\d+)/).map { String($0.output.1) }
        #expect(amounts.count >= 2 && amounts[0] == amounts[1])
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
        #expect(p.safe == p.baseRemaining)
        let off = try Self.db([Self.tx("1", "2026-10-27", 640, "Rent", "other")], upcoming: rent)   // 20% under
        let q = try #require(Plan.calc(db: off, today: today))
        #expect(q.settled.isEmpty && q.upOut == 800 && q.safe == q.baseRemaining - 800)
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
        #expect(budgeted.transactions[0].excluded == true && Self.spent(budgeted) == 0 && budgeted.debts[0].balance == 300)
        let off = try Self.debtDB(fixed: [["label": "Sister", "amount": 160]], tx: t).applyingDebtLinks()   // 25% off: names match, so budgeted
        #expect(off.transactions[0].excluded == true && Self.spent(off) == 0)
        let lent = try Self.debtDB(owed: true, tx: [Self.tx("1", "2026-10-05", 50, "Sister", "other")]).applyingDebtLinks()
        #expect(Self.spent(lent) == 50 && lent.debts[0].balance == 550)
        let back = try Self.debtDB(inc: [["id": "i1", "date": "2026-10-06", "amount": 80, "label": "Sister"]]).applyingDebtLinks()
        #expect(back.incomes[0].excluded == true && back.incomes[0].debtLinked == "d1" && back.debts[0].balance == 580)
    }

    @Test("keyMatch: a prefix must end at a word edge")
    func keyMatchEdge() {
        #expect(Plan.keyMatch("netflix", "netflix.com 4412"))
        #expect(!Plan.keyMatch("rent", "rentokil pest"))
        #expect(Plan.keyMatch("rent", "rent october"))
        #expect(!Plan.keyMatch("spotify", "spotifyab"))
    }

    @Test("debt budgeted is a name match, whatever the amount")
    func debtBudgetedByName() throws {
        let fx: [[String: Any]] = [["label": "Sister", "amount": 200]]
        let one = try Self.debtDB(fixed: fx, tx: [Self.tx("1", "2026-10-05", 200, "Sister", "other")]).applyingDebtLinks()
        let two = try Self.debtDB(fixed: fx, tx: [Self.tx("1", "2026-10-05", 100, "Sister", "other"), Self.tx("2", "2026-10-06", 100, "Sister", "other")]).applyingDebtLinks()
        #expect(two.transactions.allSatisfy { $0.excluded == true } && Self.spent(two) == Self.spent(one) && Self.spent(two) == 0)
        let hero = { (db: JadeDB) in Budget(profile: db.profile!).viewBudget - Self.spent(db) }
        #expect(hero(two) == hero(one))
        let big = try Self.debtDB(fixed: fx, tx: [Self.tx("1", "2026-10-05", 250, "Sister", "other")]).applyingDebtLinks()
        #expect(big.transactions[0].excluded == true && Self.spent(big) == 0)
        let t = [Self.tx("1", "2026-10-05", 200, "Sister", "other")]
        let word = try Self.debtDB(fixed: [["label": "Sister rent", "amount": 200]], tx: t).applyingDebtLinks()
        #expect(word.transactions[0].excluded == true)
        let rent = try Self.debtDB(fixed: [["label": "Rent", "amount": 200]], tx: [Self.tx("1", "2026-10-05", 200, "Rentokil", "other")], debtLabel: "Rentokil").applyingDebtLinks()
        #expect(rent.transactions[0].excluded != true && Self.spent(rent) == 200)
        let empty = try Self.debtDB(fixed: [["label": "", "amount": 200]], tx: t).applyingDebtLinks()
        #expect(empty.transactions[0].excluded != true && Self.spent(empty) == 200)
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

    @Test("the weekly allowance follows the user's food share")
    func weeklyShare() throws {
        func weekly(_ tx: [[String: Any]]) throws -> Int {
            let ins = Insights.generate(db: try Self.db(tx), today: Self.today)
            let w = try #require(ins.first { $0.title == Insights.t("ins.weekly.title") })
            return w.body.matches(of: /€(\d+)/).map { Int($0.output.1)! }.reduce(0, +)
        }
        let mixed = [Self.tx("1", "2026-09-10", 300, "Billa"), Self.tx("2", "2026-09-11", 100, "Beisl", "eating_out"), Self.tx("3", "2026-09-12", 400, "Shop", "other")]
        let none = try weekly([]), half = try weekly(mixed), food = try weekly([Self.tx("1", "2026-09-10", 300, "Billa")])
        #expect(abs(none - half) <= 1, "\(none) \(half)")                          // share 0.5 both ways (no history; food 400 of 800)
        #expect(abs(Double(food) / Double(half) - 1.6) < 0.05)   // food only: 0.8 cap vs 0.5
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
        #expect(r.skipped == 1 && r.db.incomes[0].excluded == true && r.db.debts[0].balance == 580)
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
        let hist = ["2026-09-10", "2026-10-05"].enumerated().map { Self.tx("h\($0.offset)", $0.element, $0.offset == 0 ? 100 : 120, "Billa") }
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
