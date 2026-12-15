import Testing
import Foundation
@testable import JadeCore

// C8 debt links (both directions), C2 the crowd dictionary, and the C3 pipeline's order:
// crowd → the phone → the cloud, with the phone's answers validated like the cloud's.

struct DebtsCrowdTests {
    static func db(tx: String = "", inc: String = "", extra: String = "", profile: String = "") throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Karan Mody"\#(profile)}],"transactions":[\#(tx)],"incomes":[\#(inc)]\#(extra)}"#.utf8))
    }
    static let oct = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(year: 2026, month: 10, day: 22))
    static func totals(_ d: JadeDB) -> CycleTotals {
        Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: oct, budget: Budget(profile: d.profile!))
    }

    // MARK: C8

    @Test("I owe them: their money in grows the debt, my money out repays it; neither is income or spending")
    func owe() throws {
        let d = try Self.db(tx: #"{"id":"o1","date":"2026-10-05","merchant":"Bruder Max","amount":100,"category":"gifting"}"#,
                            inc: #"{"id":"i1","date":"2026-10-02","amount":500,"label":"Bruder Max"}"#)
        let (made, id) = try d.addingDebt(label: "Max", amount: 0, owed: false)
        #expect(made.debtLinkPreview(keys: [Corrections.key("Bruder Max")]) == (2, 600))
        let (out, n) = try made.linkingSenders([Corrections.key("Bruder Max")], to: id)
        #expect(n == 2)
        let debt = try #require(out.debts.first)
        #expect(debt.principal == 500 && debt.balance == 400)                       // borrowed 500, repaid 100
        // native diverges since 2026-10-27: money out to them is cash that really left, so it counts unless budgeted; money in is never income
        // D-founder-35: the €500 came through the account, so it and the €100 paid back are Moved, neither in nor out
        #expect(Self.totals(out).spent == 0 && Self.totals(out).income == 0)
        #expect(out.incomes.first?.excluded == true && out.transactions.first?.excluded == true)
        #expect(out.incomes.first?.kind == "debt" && out.incomes.first?.debtLinked == id)
        // idempotent: running again changes nothing
        #expect(try out.applyingDebtLinks().plaintext == out.plaintext)
        // and a later transfer from Max feeds it automatically
        let later = try out.inserting(transactions: [], incomes: [NewIncome(date: "2026-10-20", label: "BRUDER MAX", amount: 50)], userID: nil).afterInsert()
        #expect(later.debts.first?.balance == 450 && later.debts.first?.principal == 550)
    }

    @Test("they owe me: my money out is lending more, their money in pays it back — down to zero, never below")
    func owed() throws {
        let d = try Self.db(tx: #"{"id":"o1","date":"2026-10-05","merchant":"Anna Huber","amount":200,"category":"other"}"#,
                            inc: [#"{"id":"i1","date":"2026-10-12","amount":150,"label":"Anna Huber"}"#,
                                  #"{"id":"i2","date":"2026-10-15","amount":80,"label":"Anna Huber"}"#].joined(separator: ","))
        let (made, id) = try d.addingDebt(label: "Anna", amount: 0, owed: true)
        let out = try made.linkingSenders([Corrections.key("Anna Huber")], to: id).db
        let debt = try #require(out.debts.first)
        #expect(debt.isOwed && debt.principal == 200 && debt.balance == 0)          // lent 200; 230 back clamps at 0
        // native diverges since 2026-10-27: the €200 lent really left, so it counts (unbudgeted); the money back stays excluded
        // D-founder-35: the €200 lent and the first €150 back are Moved; the €80 goes past what was lent, so it counts as money in
        #expect(out.transactions.first?.excluded == true && out.transactions.first?.debtLinked == id)
        #expect(out.incomes.first { $0.id == "i1" }?.excluded == true && out.incomes.first { $0.id == "i2" }?.excluded != true)
    }

    @Test("D-founder-35 (an early tester): borrowed at the end of one month, paid back the next — neither month counts it")
    func shortLoan() throws {
        let d = try Self.db(tx: #"{"id":"o1","date":"2026-12-02","merchant":"Priya Mody","amount":1300,"category":"debt_repayments"}"#,
                            inc: #"{"id":"i1","date":"2026-11-28","amount":1300,"label":"Priya Mody"}"#)
        let (made, id) = try d.addingDebt(label: "Priya", amount: 0, owed: false)
        let out = try made.linkingSenders([Corrections.key("Priya Mody")], to: id).db
        #expect(out.debts.first?.balance == 0 && out.debts.first?.principal == 1300)
        #expect(out.incomes.first?.excluded == true && out.transactions.first?.excluded == true)
        let dec = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(year: 2026, month: 12, day: 15))
        let l = Ledger.of(profile: out.profile!, transactions: out.transactions, income: out.incomes, bounds: dec,
                          previous: CycleBounds.offset(1, cycleDay: 1, today: CalendarDay(year: 2026, month: 12, day: 15)), categoryKeys: out.categoryKeys)
        #expect(l.loanOut == 1300 && l.movedOut == 0 && l.bills == 0)
        #expect(try out.applyingDebtLinks().plaintext == out.plaintext)
    }

    @Test("a loan whose money never came through (car loan, opening balance): repayments stay money out")
    func carLoan() throws {
        let d = try Self.db(tx: #"{"id":"o1","date":"2026-10-05","merchant":"Santander Consumer","amount":250,"category":"debt_repayments"}"#)
        let (made, id) = try d.addingDebt(label: "Car", amount: 9000, owed: false)
        let out = try made.linkingSenders([Corrections.key("Santander Consumer")], to: id).db
        #expect(out.debts.first?.balance == 8750 && out.transactions.first?.excluded != true && Self.totals(out).spent == 250)
    }

    @Test("linking takes back money first filed as 'paid back'; a linked sender is a debt at the next import")
    func linkRefilesAndGuesses() throws {
        let d = try Self.db(tx: #"{"id":"r1","date":"2026-10-12","merchant":"Anna Huber","amount":-75,"category":"eating_out","kind":"repaid"}"#)
        let (made, id) = try d.addingDebt(label: "Anna", amount: 300, owed: true)
        let out = try made.linkingSenders([Corrections.key("Anna Huber")], to: id).db
        #expect(out.transactions.isEmpty && out.incomes.first?.debtLinked == id)
        #expect(out.debts.first?.balance == 225)
        #expect(Credits.guess(name: "ANNA HUBER", amount: 20, date: "2026-10-20", db: out) == .init(kind: .debt, category: nil, sure: true))
        // unlinking stops the future, keeps the past
        let un = try out.unlinkingSender(Corrections.key("Anna Huber"), from: id)
        #expect(un.debtLinks.isEmpty && un.incomes.first?.debtLinked == id)
    }

    @Test("debt-linked rows are left alone by every other control")
    func linkedRowsAreFrozen() throws {
        let d = try Self.db(inc: #"{"id":"i1","date":"2026-10-12","amount":75,"label":"Anna","debt_linked":"x","excluded":true,"kind":"debt"}"#)
        #expect(try d.settingCreditKind(ids: ["i1"], .income).plaintext == d.plaintext)
        #expect(try d.settingExcluded(rows: ["i1"], false).skipped == 1)
        #expect(Categorize.pending(d).isEmpty)
    }

    // MARK: C2

    @Test("the crowd: cached answers place unknown merchants without a rule; stale and short keys are asked again")
    func crowdCache() throws {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let d = try Self.db(tx: #"{"id":"a","date":"2026-10-01","merchant":"Fressnapf 123","amount":20,"category":"other"}"#)
        let cached = try d.storingCrowd(["fressnapf": "shopping"], asked: ["fressnapf", "ab", "nowhere"], now: now)
        #expect(cached.crowdCategory("fressnapf", now: now) == "shopping")
        #expect(cached.crowdCategory("nowhere", now: now) == nil)
        #expect(cached.crowdStale(["fressnapf", "nowhere", "ab", "new shop"], now: now) == ["new shop"])
        #expect(cached.crowdStale(["nowhere"], now: now.addingTimeInterval(8 * 86_400)) == ["nowhere"])   // a miss expires in 7 days
        #expect(cached.crowdCategory("fressnapf", now: now.addingTimeInterval(31 * 86_400)) == nil)       // a hit in 30
        let (placed, n) = try cached.applyingCrowd(now: now)
        #expect(n == 1 && placed.transactions.first?.category == "shopping" && placed.merchantRulesRaw.isEmpty)
        // a category the app does not know is never trusted
        #expect(try d.storingCrowd(["x shop": "crypto"], asked: ["x shop"], now: now).crowdCategory("x shop", now: now) == nil)
    }

    @Test("contributions: only built-in categories, never a person, never the user's name, never when sharing is off")
    func contributable() throws {
        let d = try Self.db(tx: #"{"id":"r","date":"2026-10-12","merchant":"Lisa Berg","amount":-10,"category":"eating_out","kind":"repaid"}"#,
                            inc: #"{"id":"i","date":"2026-10-01","amount":2600,"label":"GEHALT FIRMA"}"#,
                            profile: #","credit_rules":{"tom weber":"debt"}"#)
        let items: [(key: String, category: String)] = [("billa", "groceries"), ("ab", "groceries"), ("zara", "other"), ("my pets", "pets"),
                                                        ("lisa berg", "eating_out"), ("gehalt firma", "shopping"), ("tom weber", "gifting"),
                                                        ("karan mody", "shopping"), ("billa", "groceries")]
        #expect(d.contributable(items).isEmpty)   // D-founder-33 / E10: off until the user says yes
        let on = try d.settingSharesMerchants(true)
        #expect(on.contributable(items).map(\.key) == ["billa"])
        #expect(try on.settingSharesMerchants(false).contributable(items).isEmpty)
    }

    @Test("D-security-15: the phone shares exactly the keys merchant-dict accepts")
    func sharedKeysMatchTheServer() throws {
        let d = try Self.db(tx: #"{"id":"x","date":"2026-10-12","merchant":"X","amount":1,"category":"other"}"#, inc: #"{"id":"i","date":"2026-10-01","amount":1,"label":"A"}"#, profile: "").settingSharesMerchants(true)
        let shared = Set(d.contributable(Categories.builtIn.map { (key: "shop \($0)", category: $0) }).map(\.category))
        #expect(shared == ["eating_out", "groceries", "subscriptions", "shopping", "travel", "fitness", "gifting",
                           "utilities", "phone_internet", "insurance", "fun", "transport"])
        #expect(d.contributable([(key: "lotto", category: "gambling"), (key: "steam", category: "gaming")]).isEmpty)
    }

    // MARK: C3 order

    struct FakeLocal: LocalCategorizer {
        let answers: [String: (String, String)]
        var isAvailable: Bool { true }
        func categorize(_ items: [Categorize.Item], context: Categorize.Context) async -> [Categorize.Result] {
            items.compactMap { m in answers[m.name].map { Categorize.Result(i: m.i, category: $0.0, type: $0.1) } }
        }
    }

    @Test("signed out, the crowd cache and the phone still sort; the phone's answers are validated like the cloud's")
    func pipelineOffline() async throws {
        let now = Date()
        let d = try Self.db(tx: [#"{"id":"a","date":"2026-10-01","merchant":"Fressnapf","amount":20,"category":"other"}"#,
                                 #"{"id":"b","date":"2026-10-02","merchant":"Weird Shop","amount":5,"category":"other"}"#,
                                 #"{"id":"c","date":"2026-10-03","merchant":"Rocket","amount":9,"category":"other"}"#].joined(separator: ","),
                            inc: #"{"id":"i","date":"2026-10-12","amount":75,"label":"Anna Huber"}"#)
            .storingCrowd(["fressnapf": "shopping"], asked: ["fressnapf"], now: now)
        let local = FakeLocal(answers: ["Weird Shop": ("gifting", "expense"), "Anna Huber": ("eating_out", "reimbursement"),
                                        "Rocket": ("rocket_fuel", "expense")])
        let out = try #require(try await Categorize.run(db: d, client: nil, local: local))
        #expect(out.db.transactions.first { $0.id == "a" }?.category == "shopping")       // the crowd
        #expect(out.db.transactions.first { $0.id == "b" }?.category == "gifting")        // the phone
        #expect(out.db.transactions.first { $0.id == "c" }?.category == "other")          // an invalid answer changes nothing
        #expect(out.db.transactions.first { $0.id == "i" }?.amount == -75)                // paid back, on the phone
        #expect(out.summary.fromCrowd == 1 && out.summary.onDevice == 3)
        #expect(out.summary.sentence().hasSuffix("3 worked out on this phone; nothing sent."))
    }
}

// G11's module page. Figures checked by hand against renderDebt's formulas.
struct DebtSummaryTests {
    static func debt(_ id: String, _ bal: Double, _ prin: Double, owed: Bool = false) -> Debt {
        Debt(id: id, label: id, principal: prin, balance: bal, direction: owed ? "owed" : "owe")
    }

    @Test("total, paid down and count per direction; a negative balance counts as cleared")
    func summary() {
        let ds = [Self.debt("sister", 300, 500), Self.debt("bank", 1200, 1000),   // borrowed more than the recorded principal
                  Self.debt("old", -20, 80), Self.debt("anna", 90, 150, owed: true)]
        let owe = DebtSummary(ds, owed: false)
        // total 300 + 1200 + 0; principal max(bal,prin): 500 + 1200 + 80 = 1780 → paid down 280
        #expect(owe.total == 1500 && owe.paidDown == 280 && owe.count == 3)
        let owed = DebtSummary(ds, owed: true)
        #expect(owed.total == 90 && owed.paidDown == 60 && owed.count == 1)
        #expect(DebtSummary.repaidPercent(ds[0]) == 40 && DebtSummary.repaidPercent(ds[1]) == 0 && DebtSummary.repaidPercent(ds[2]) == 100)
        #expect(DebtSummary.repaidPercent(Self.debt("z", 0, 0)) == 0)
    }

    @Test("link suggestions: unlinked money-in names, distinct, in store order")
    func suggestions() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 0, "cycle_day": 1]], "transactions": [],
            "incomes": [["id": "1", "date": "2026-10-01", "amount": 50, "label": "Marius Uhrig"],
                        ["id": "2", "date": "2026-10-02", "amount": 50, "label": "Employer GmbH"],
                        ["id": "3", "date": "2026-10-03", "amount": 50, "label": "Marius Uhrig"],
                        ["id": "4", "date": "2026-10-04", "amount": 20, "label": "Anna", "debt_linked": "d1"]]]))
        #expect(db.linkableSenders == ["Marius Uhrig", "Employer GmbH"])
    }
}
