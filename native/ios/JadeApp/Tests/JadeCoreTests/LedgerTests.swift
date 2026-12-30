import Foundation
import Testing
@testable import JadeCore

/// D-founder-24 (2026-12-14): the money model is plain bookkeeping. These pin the worked example in
/// product/journeys/all-flows/index.html §1.5: In 2000, Bills 860, Everyday 350, Left over 790;
/// internet (40) still to come; with a savings goal of 300, free to spend 450.
struct LedgerTests {
    static let today = CalendarDay(iso: "2026-11-20")!
    static func tx(_ id: String, _ date: String, _ m: String, _ a: Double, _ c: String) -> Transaction {
        try! JSONDecoder().decode(Transaction.self, from: Data(#"{"id":"\#(id)","date":"\#(date)","merchant":"\#(m)","amount":\#(a),"category":"\#(c)"}"#.utf8))
    }
    static func inc(_ date: String, _ a: Double) -> IncomeEntry {
        try! JSONDecoder().decode(IncomeEntry.self, from: Data(#"{"id":"i\#(date)","date":"\#(date)","label":"Salary","amount":\#(a)}"#.utf8))
    }
    // The gym bill carries its payee's name, so it settles by name (Flow 15 §1.4a, rule 1b). Typed as "Gym", a payment to
    // "Fitinn" would not settle it by amount alone: it would stay held back and Jade would ask (TypedBillsTests).
    static let profile = Profile(income: 2000, investGoal: 0, cycleDay: 1,
                                 fixedExpenses: [FixedExpense(label: "Rent", amount: 800), FixedExpense(label: "Fitinn", amount: 60)])
    static let october = [tx("o1", "2026-10-02", "Miete", 800, "housing"), tx("o2", "2026-10-03", "Fitinn", 60, "fitness"),
                          tx("o3", "2026-10-18", "Magenta", 40, "phone_internet")]
    static let november = [tx("n1", "2026-11-02", "Miete", 800, "housing"), tx("n2", "2026-11-03", "Fitinn", 60, "fitness"),
                           tx("n3", "2026-11-05", "Billa", 150, "groceries"), tx("n4", "2026-11-09", "Figlmüller", 200, "eating_out")]

    static func model(_ p: Profile = profile, tx: [Transaction] = october + november, income: [IncomeEntry] = [inc("2026-11-01", 2000)]) -> OverviewModel {
        OverviewModel(profile: p, transactions: tx, income: income, banks: [], today: today, now: Date())
    }

    @Test func theWorkedExample() {
        let l = Self.model().ledger
        #expect(l.moneyIn == 2000 && !l.inIsExpected)
        #expect(l.bills == 860 && l.everyday == 350 && l.out == 1210)
        #expect(l.leftOver == 790)
        #expect(l.stillToCome.map(\.name) == ["Magenta"] && l.stillToCome.map(\.amount) == [40])
        #expect(l.stillToCome.first?.lastDate != nil)   // its usual day, for "may have been paid after …"
        #expect(l.freeToSpend == nil)   // no savings goal, no plan line
    }

    @Test func theSetupPlanIsNeverSubtracted() {
        // E1: the old hero took the planned rent off income AND counted the paid rent: 790 − 860 = −70
        #expect(Self.model().remaining == 790)
    }

    @Test func aSavingsGoalAddsTheFreeToSpendLine() {
        var p = Self.profile; p.investGoal = 300
        #expect(Self.model(p).ledger.freeToSpend == 450)   // 790 − 40 still to come − 300
        #expect(Self.model(p).remaining == 790)             // the plan never changes what happened
    }

    @Test func aCategoryCanBeMovedBetweenBillsAndEveryday() {
        var p = Self.profile; p.categoryGroups = ["eating_out": "bills", "fitness": "everyday"]
        let l = Self.model(p).ledger
        #expect(l.bills == 1000 && l.everyday == 210 && l.leftOver == 790)
    }

    // Walk finding 1 (2026-12-26, Flow 15 §1.4): expected pay is never money in; it is its own line.
    @Test func beforePaydayTheExpectedPayIsItsOwnLine() {
        let l = Self.model(tx: Self.october, income: []).ledger
        #expect(l.inIsExpected && l.moneyIn == 0 && l.expectedIn == 2000 && l.leftOver == 0)
        #expect(!l.isShort)   // quiet while pay is still expected
    }

    @Test func legacyCategoriesStillCount() {
        let l = Self.model(tx: [Self.tx("g", "2026-11-04", "Steam", 25, "gaming")]).ledger
        #expect(l.everyday == 25 && l.leftOver == 1975)
        #expect(!Categories.builtIn.contains("gaming") && Categories.counted.contains("gaming"))
    }

    @Test func defaultGroups() {
        for k in ["housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills"] {
            #expect(Categories.group(k) == .bills, "\(k)")
        }
        for k in ["groceries", "eating_out", "transport", "shopping", "health", "fun", "travel", "gifting", "household", "cash", "other", "credit_card", "kids_custom"] {
            #expect(Categories.group(k) == .everyday, "\(k)")
        }
    }

    @Test func billsAreSplitIntoTheStandardSet() {
        let c = Classifier()
        #expect(c.classify("Miete Oktober") == "housing")
        #expect(c.classify("WIEN ENERGIE GMBH") == "utilities")
        #expect(c.classify("A1 Telekom Austria") == "phone_internet")
        #expect(c.classify("UNIQA Versicherung") == "insurance")
        #expect(c.classify("Entgelt Gehaltskonto Raiffeisen") == "bills")   // a bank fee stays Other bills
    }
}

/// M4 (Joren, 2026-12-14): a card bill counts until the card statement is in; own-account transfers never count.
struct MovedMoneyTests {
    static func db(_ rows: [[String: Any]]) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["income": 2000, "invest_goal": 0, "cycle_day": 1]], "transactions": rows]))
    }
    static func row(_ id: String, _ d: String, _ m: String, _ a: Double, _ c: String = "other", batch: String) -> [String: Any] {
        ["id": id, "date": d, "merchant": m, "amount": a, "category": c, "source": "import", "created_at": batch]
    }
    static var bill: [String: Any] { row("bill", "2026-11-05", "Kreditkartenabrechnung Bank Austria", 300, batch: "b1") }

    @Test func aCardBillCountsUntilItsStatementIsIn() throws {
        let alone = try Self.db([Self.bill]).afterInsert()
        let b = try #require(alone.transactions.first { $0.id == "bill" })
        #expect(b.excluded == nil && b.category == "credit_card")   // counted, as Credit card
        // the card statement arrives: its purchases add up to the bill, so they replace it
        let withCard = try Self.db([Self.bill, Self.row("c1", "2026-10-10", "Zara", 120, "shopping", batch: "b2"),
                                    Self.row("c2", "2026-10-20", "Ryanair", 180, "travel", batch: "b2")]).afterInsert()
        #expect(withCard.transactions.first { $0.id == "bill" }?.excluded == true)
    }

    @Test func purchasesThatDoNotAddUpLeaveTheBillCounted() throws {
        let d = try Self.db([Self.bill, Self.row("c1", "2026-10-10", "Zara", 120, "shopping", batch: "b2")]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == nil)
    }

    /// Design's C1–C3 (2026-12-14): each of these used to count the bill AND its purchases.
    @Test func feesAndInterestOnTheStatementStillMatch() throws {
        var bill = Self.bill; bill["amount"] = 306.5   // 300 of purchases + €6.50 fees, no fee row
        let d = try Self.db([bill, Self.row("c1", "2026-10-10", "Zara", 120, "shopping", batch: "b2"),
                             Self.row("c2", "2026-10-20", "Ryanair", 180, "travel", batch: "b2")]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == true)
        bill["amount"] = 340.0   // far more than the purchases: not this statement
        let e = try Self.db([bill, Self.row("c1", "2026-10-10", "Zara", 120, "shopping", batch: "b2"),
                             Self.row("c2", "2026-10-20", "Ryanair", 180, "travel", batch: "b2")]).afterInsert()
        #expect(e.transactions.first { $0.id == "bill" }?.excluded == nil)
    }

    @Test func aRefundOnTheCardIsNetted() throws {
        var refund = Self.row("r", "2026-10-22", "Zara", -50, "shopping", batch: "b2"); refund["kind"] = "refund"
        let d = try Self.db([Self.bill, Self.row("c1", "2026-10-10", "Zara", 170, "shopping", batch: "b2"),
                             Self.row("c2", "2026-10-20", "Ryanair", 180, "travel", batch: "b2"), refund]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == true)   // 170 + 180 − 50 = 300
    }

    @Test func twoStatementsImportedTogetherEachMatchTheirBill() throws {
        let oct = Self.row("bill0", "2026-10-05", "Kreditkartenabrechnung Bank Austria", 200, batch: "b1")
        let d = try Self.db([oct, Self.bill,
                             Self.row("s1", "2026-09-08", "Spar", 80, "groceries", batch: "b2"),
                             Self.row("s2", "2026-09-25", "OMV", 120, "transport", batch: "b2"),
                             Self.row("c1", "2026-10-10", "Zara", 120, "shopping", batch: "b2"),
                             Self.row("c2", "2026-10-20", "Ryanair", 180, "travel", batch: "b2")]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill0" }?.excluded == true)
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == true)
    }

    @Test func theBankStatementItselfNeverCoversTheBill() throws {
        // payments in the bill's own import that happen to add up to it are bank spending, not the card statement
        let d = try Self.db([Self.bill, Self.row("k1", "2026-10-10", "Billa", 120, "groceries", batch: "b1"),
                             Self.row("k2", "2026-10-20", "OMV", 180, "transport", batch: "b1")]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == nil)
    }

    @Test func theUsersCountChoiceWins() throws {
        var bill = Self.bill; bill["excluded"] = false
        let d = try Self.db([bill, Self.row("c1", "2026-10-10", "Zara", 300, "shopping", batch: "b2")]).afterInsert()
        #expect(d.transactions.first { $0.id == "bill" }?.excluded == false)
    }

    @Test func ownTransfersAreMovedButPhoneTopUpsAreSpending() throws {
        let d = try Self.db([Self.row("s", "2026-11-02", "Umbuchung auf Sparkonto", 300, batch: "b1"),
                             Self.row("t", "2026-11-03", "A1 Aufladung", 20, batch: "b1")]).afterInsert()
        #expect(d.transactions.first { $0.id == "s" }?.excluded == true)
        #expect(d.transactions.first { $0.id == "t" }?.excluded == nil)
    }
}

struct CategoryGroupSettingTests {
    @Test func onlyAChangeFromTheDefaultIsStored() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}]}"#.utf8))
        let a = try db.settingCategoryGroup("utilities", to: .everyday)
        #expect(a.profile?.categoryGroups == ["utilities": "everyday"])
        let b = try a.settingCategoryGroup("utilities", to: .bills)
        #expect(b.profile?.categoryGroups == nil)
        let c = try b.settingCategoryGroup("debt_repayments", to: .everyday).settingCategoryGroup("eating_out", to: .bills)
        #expect(c.profile?.categoryGroups == ["debt_repayments": "everyday", "eating_out": "bills"])
    }
}

/// D-founder-26 (2026-12-14): no hidden money. A loan is money in, moved money is shown, the repair un-hides old rows.
struct NoHiddenMoneyTests {
    @Test func movedMoneyIsShownOutsideInAndOut() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": 0, "cycle_day": 1]],
            "transactions": [["id": "s", "date": "2026-11-02", "merchant": "Umbuchung Sparkonto", "amount": 300, "category": "other", "excluded": true],
                             ["id": "g", "date": "2026-11-03", "merchant": "Billa", "amount": 50, "category": "groceries"],
                             ["id": "d", "date": "2026-11-04", "merchant": "Billa", "amount": 50, "category": "groceries", "excluded": true, "settled_by": "r1"]],
            "incomes": [["id": "p", "date": "2026-11-01", "label": "Gehalt", "amount": 2000],
                        ["id": "t", "date": "2026-11-05", "label": "Übertrag", "amount": 100, "kind": "transfer", "excluded": true]]]))
        let b = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(iso: "2026-11-20")!)
        let l = Ledger.of(profile: db.profile!, transactions: db.transactions, income: db.incomes, bounds: b, previous: nil, categoryKeys: db.categoryKeys)
        #expect(l.leftOver == 1950 && l.movedOut == 300 && l.movedIn == 100)   // the receipt duplicate is neither out nor moved
    }

    @Test func aLoanIsMoneyIn() {
        #expect(!CreditKind.debt.isExcluded && CreditKind.transfer.isExcluded)
    }

    @Test func theRepairUnhidesLoansAndRepaymentsOnly() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": 0, "cycle_day": 1]],
            "transactions": [["id": "r", "date": "2026-11-02", "merchant": "Sister", "amount": 200, "category": "debt_repayments", "excluded": true, "debt_linked": "d1"],
                             ["id": "s", "date": "2026-11-02", "merchant": "Umbuchung Sparkonto", "amount": 300, "category": "other", "excluded": true]],
            "incomes": [["id": "l", "date": "2026-11-01", "label": "Kredit", "amount": 1000, "kind": "debt", "excluded": true],
                        ["id": "t", "date": "2026-11-05", "label": "Übertrag", "amount": 100, "kind": "transfer", "excluded": true]]]))
        let f = try db.unhidingLoansAndRepayments()
        #expect(f.transactions.first { $0.id == "r" }?.excluded == nil && f.incomes.first { $0.id == "l" }?.excluded == nil)
        #expect(f.transactions.first { $0.id == "s" }?.excluded == true && f.incomes.first { $0.id == "t" }?.excluded == true)
        #expect(try f.unhidingLoansAndRepayments().plaintext == f.plaintext)
    }
}

/// D-founder-28 (2026-12-14): the secondary screens compare what happened with what happened.
struct LedgerSecondaryTests {
    static func db(_ tx: [[String: Any]], inc: [[String: Any]] = [], goal: Double = 0) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": goal, "cycle_day": 1, "currency": "EUR"]], "transactions": tx, "incomes": inc]))
    }
    static func t(_ id: String, _ d: String, _ a: Double, _ c: String) -> [String: Any] { ["id": id, "date": d, "merchant": id, "amount": a, "category": c] }

    @Test func rentDayNeverMovesPace() throws {
        // three past cycles of €300 everyday by day 5; this cycle the same €300 plus €900 rent on the 1st
        var rows: [[String: Any]] = []
        for m in ["08", "09", "10"] { rows.append(Self.t("g\(m)", "2026-\(m)-03", 300, "groceries")); rows.append(Self.t("r\(m)", "2026-\(m)-01", 900, "housing")) }
        rows += [Self.t("gn", "2026-11-03", 300, "groceries"), Self.t("rn", "2026-11-01", 900, "housing")]
        let m = try #require(OverviewModel(db: try Self.db(rows), today: CalendarDay(iso: "2026-11-05")!))
        #expect(m.pace?.mood == .same && m.pace?.now == 300)
    }

    @Test func theAlertFollowsLeftOverAndWaitsForPay() {
        let short = Ledger(moneyIn: 2000, inIsExpected: false, bills: 900, everyday: 1200, stillToCome: [], savingsGoal: 0)
        let belowGoal = Ledger(moneyIn: 2000, inIsExpected: false, bills: 900, everyday: 900, stillToCome: [], savingsGoal: 300)
        let fine = Ledger(moneyIn: 2000, inIsExpected: false, bills: 900, everyday: 700, stillToCome: [], savingsGoal: 300)
        let beforePay = Ledger(moneyIn: 2000, inIsExpected: true, bills: 900, everyday: 1200, stillToCome: [], savingsGoal: 0)
        #expect(short.isShort && belowGoal.isShort && !fine.isShort && !beforePay.isShort)
    }

    @Test func insightsSpeakTheLedger() throws {
        let db = try Self.db([Self.t("r", "2026-11-01", 900, "housing"), Self.t("g", "2026-11-03", 1300, "groceries")],
                             inc: [["id": "p", "date": "2026-11-01", "label": "Gehalt", "amount": 2000]])
        let ins = Insights.generate(db: db, today: CalendarDay(iso: "2026-11-10")!)
        #expect(ins.first?.title == Insights.t("ins.short.title") && ins.first?.body.contains("€200") == true)
        #expect(!ins.contains { $0.title.lowercased().contains("budget") || $0.body.lowercased().contains("budget") })
    }

    @Test func recapIsTheMonthStatement() throws {
        let db = try Self.db([Self.t("r", "2026-10-01", 900, "housing"), Self.t("a", "2026-10-03", 300, "groceries"),
                              Self.t("b", "2026-10-09", 300, "eating_out"), Self.t("c", "2026-10-20", 280, "shopping")],
                             inc: [["id": "p", "date": "2026-10-01", "label": "Gehalt", "amount": 2000]])
        let bounds = CycleBounds.offset(1, cycleDay: 1, today: CalendarDay(iso: "2026-11-05")!)
        let r = try #require(Recap.close(bounds, transactions: db.transactions, income: db.incomes, budget: Budget(profile: db.profile!),
                                         categoryKeys: db.categoryKeys, now: Date(), groups: nil))
        #expect(r.verdict == "under" && r.moneyIn == 2000 && r.bills == 900 && r.everyday == 880)
        let card = Recap.cards(for: r, history: [r], transactions: db.transactions, currency: "€").first!
        #expect(card.line == "€220 left over." && card.sub.hasPrefix("In €2") && card.sub.hasSuffix("000, bills €900, everyday €880."))
        #expect(r.movedToSavings == 0 && Recap.harvest(for: r, currency: "€") == nil)   // left over alone grows nothing
    }

    @Test func aCycleWhosePayCameBeforeTheDataIsNotClosed() throws {
        // statement 1 Nov – 14 Dec, pay on the 27th: Oct 27 – Nov 26 has no money in and data starting inside it
        var rows: [[String: Any]] = []
        for (i, d) in ["2026-11-01", "2026-11-03", "2026-11-08", "2026-11-15", "2026-11-20"].enumerated() { rows.append(Self.t("x\(i)", d, 40, "groceries")) }
        let db = try Self.db(rows, inc: [["id": "p", "date": "2026-11-27", "label": "Gehalt", "amount": 2000]])
        let oct = CycleBounds(start: CalendarDay(iso: "2026-10-27")!, end: CalendarDay(iso: "2026-11-26")!)
        #expect(Recap.close(oct, transactions: db.transactions, income: db.incomes, budget: Budget(profile: db.profile!), categoryKeys: db.categoryKeys, now: Date()) == nil)
        // the same cycle with data reaching back before its start closes as usual
        let older = try Self.db(rows + [Self.t("o", "2026-10-20", 10, "groceries")], inc: [["id": "p", "date": "2026-11-27", "label": "Gehalt", "amount": 2000]])
        #expect(Recap.close(oct, transactions: older.transactions, income: older.incomes, budget: Budget(profile: older.profile!), categoryKeys: older.categoryKeys, now: Date())?.verdict == "over")
    }

    @Test func theTreeGrowsWithMoneyMovedToYourOwnAccounts() throws {
        let rows: [[String: Any]] = [Self.t("r", "2026-10-01", 900, "housing"), Self.t("a", "2026-10-03", 300, "groceries"),
                                     Self.t("b", "2026-10-09", 300, "eating_out"), Self.t("c", "2026-10-20", 80, "shopping"),
                                     ["id": "s", "date": "2026-10-02", "merchant": "Sparkonto", "amount": 250, "category": "other", "excluded": true],
                                     ["id": "k", "date": "2026-10-15", "merchant": "Kreditkartenabrechnung", "amount": 400, "category": "credit_card", "excluded": true]]
        let db = try Self.db(rows, inc: [["id": "p", "date": "2026-10-01", "label": "Gehalt", "amount": 2000],
                                         ["id": "m", "date": "2026-10-20", "label": "Sparkonto", "amount": 50, "excluded": true]])
        let bounds = CycleBounds.offset(1, cycleDay: 1, today: CalendarDay(iso: "2026-11-05")!)
        let r = try #require(Recap.close(bounds, transactions: db.transactions, income: db.incomes, budget: Budget(profile: db.profile!),
                                         categoryKeys: db.categoryKeys, now: Date()))
        #expect(r.movedToSavings == 200)   // 250 out − 50 back; the covered card bill is not savings
        #expect(Recap.harvest(for: r, currency: "€") == .init(coins: 4, line: "€200 in own transfers."))
    }
}

/// D-founder-32 (2026-12-14): pay days 29–31 and "last day of the month"; a savings goal above income.
struct PayDayAndGoalTests {
    @Test func aPayDayPastTheMonthEndIsItsLastDay() {
        let r = CycleRule(day: 31)
        #expect(r.nominal(year: 2027, month: 2).iso == "2027-02-28")
        #expect(r.nominal(year: 2028, month: 2).iso == "2028-02-29")
        #expect(r.nominal(year: 2026, month: 4).iso == "2026-04-30")
        #expect(r.nominal(year: 2026, month: 12).iso == "2026-12-31")
        let feb = CycleBounds.offset(0, rule: r, today: CalendarDay(iso: "2027-03-10")!)
        #expect(feb.start.iso == "2027-02-28" && feb.end.iso == "2027-03-30")
        #expect(CycleRule(day: 15).nominal(year: 2027, month: 2).iso == "2027-02-15")
    }

    @Test func aGoalAboveIncomeAlertsOnlyBelowZero() {
        let big = Ledger(moneyIn: 2000, inIsExpected: false, bills: 900, everyday: 900, stillToCome: [], savingsGoal: 2500)
        #expect(!big.isShort)                                    // 200 left: the goal can never be met, so no alert
        let below = Ledger(moneyIn: 2000, inIsExpected: false, bills: 900, everyday: 1200, stillToCome: [], savingsGoal: 2500)
        #expect(below.isShort)                                   // −100: below €0 still alerts
    }
}

/// Design pilot walk 2026-12-14: M4 (one free-to-spend) and M5 (Undo restores, never flips).
struct PilotWalkTests {
    @Test func planFreeToSpendMatchesOverview() {
        let l = Ledger(moneyIn: 3180, inIsExpected: false, bills: 0, everyday: 1744, stillToCome: [Ledger.Due(name: "Rent", amount: 942)], savingsGoal: 160)
        // Overview: left over − bills still to come − goal
        #expect(l.freeToSpend == 334)   // 3,180 − 1,744 − 942 − 160, Design's figure
    }

    @Test func settingExcludedIsIdempotent() throws {
        let raw: [String: Any] = ["profiles": [["id": "p", "income": 2000, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]],
            "transactions": [["id": "t1", "date": "2026-11-10", "amount": 300, "merchant": "Sparkonto", "category": "other", "excluded": true],
                             ["id": "t2", "date": "2026-10-10", "amount": 300, "merchant": "Sparkonto", "category": "other", "excluded": true]]]
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: raw))
        let key = Corrections.key("Sparkonto")
        #expect(db.isMerchantExcluded(key))
        let counted = try db.settingMerchantExcluded(key, false)
        #expect(!counted.isMerchantExcluded(key))
        // Undo twice: still moved, never flipped back to counted
        let undone = try counted.settingMerchantExcluded(key, true).settingMerchantExcluded(key, true)
        #expect(undone.isMerchantExcluded(key) && undone.transactions.allSatisfy { $0.excluded == true })
    }
}

/// B3 (2026-12-14): a payment still in another currency is never added up as euros.
struct ForeignNotCountedTests {
    @Test func aPaymentWithNoRateIsLeftOutAndSaid() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2000, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]],
            "transactions": [["id": "a", "date": "2026-11-03", "merchant": "Billa", "amount": 100, "category": "groceries"],
                             ["id": "b", "date": "2026-11-04", "merchant": "Douala Market", "amount": 3000, "category": "groceries", "currency": "XAF"]],
            "incomes": [["id": "p", "date": "2026-11-01", "label": "Gehalt", "amount": 2000]]]))
        let o = try #require(OverviewModel(db: db, today: CalendarDay(iso: "2026-11-10")!))
        #expect(o.ledger.everyday == 100 && o.ledger.leftOver == 1900)
        #expect(o.ledger.notCounted == 1 && o.ledger.notCountedCodes == ["XAF"])
    }
}
