import Testing
import Foundation
@testable import JadeCore

// Money in is not all income (Joren, 2026-10-22): a salary is income; a shop's refund and
// a friend paying back REDUCE the category they pay back, in the cycle they arrive; a
// transfer between own accounts and a debt are kept but not counted. Then C3: the AI
// files only what the phone could not, and every answer is validated.

struct CreditsTests {
    static let oct = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(year: 2026, month: 10, day: 22))
    static func db(tx: String = "", inc: String = "", profile: String = "") throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Joren Ostrow"\#(profile)}],"transactions":[\#(tx)],"incomes":[\#(inc)]}"#.utf8))
    }
    static func spent(_ db: JadeDB) -> Double {
        Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: oct, budget: Budget(profile: db.profile!), categoryKeys: db.categoryKeys).spent
    }
    static let zara = #"{"id":"z","date":"2026-10-03","merchant":"Zara Mariahilfer Str","amount":59.95,"category":"shopping"}"#
    static let dinner = #"{"id":"d","date":"2026-10-10","merchant":"Restaurant Steirereck","amount":100,"category":"eating_out"}"#

    @Test("the phone files what it can tell: own name and transfer words, salary words, a known shop; a stranger is a guess")
    func guesses() throws {
        let d = try Self.db(tx: Self.zara)
        func g(_ n: String, _ a: Double = 50) -> Credits.Guess { Credits.guess(name: n, amount: a, date: "2026-10-15", db: d, holder: d.holderName) }
        #expect(g("GEHALT ARBEITGEBER GMBH") == .init(kind: .income, category: nil, sure: true))
        #expect(g("OSTROW JOREN") == .init(kind: .transfer, category: nil, sure: false))          // own name, either order: a SUGGESTION (D-founder-19)
        #expect(g("Umbuchung Sparkonto") == .init(kind: .transfer, category: nil, sure: true))
        #expect(g("Darlehen Auszahlung") == .init(kind: .debt, category: nil, sure: true))
        #expect(g("ZARA MARIAHILFER STR", 59.95) == .init(kind: .refund, category: "shopping", sure: true))   // a shop paying back
        #expect(g("Gutschrift Amazon EU").kind == .refund)
        #expect(g("Anna Huber") == .init(kind: .income, category: nil, sure: false))           // unknown: the AI decides
        #expect(!Credits.isHolder("joren", "Joren Ostrow"))                                      // one shared name is not "me"
        #expect(!Credits.isHolder("joren sharma", "Joren"))                                    // nor is a one-word display name
    }

    @Test("D-founder-19: a salary carrying the holder's name is income; Gutschrift is not a refund word")
    func salaryWithOwnName() throws {
        let d = try Self.db(tx: Self.zara)
        func g(_ n: String) -> Credits.Guess { Credits.guess(name: n, amount: 3200, date: "2026-10-28", db: d, holder: d.holderName) }
        #expect(g("GEHALT 10/2026 JOREN OSTROW") == .init(kind: .income, category: nil, sure: true))
        #expect(g("Lohn/Gehalt Ostrow Joren Arbeitgeber GmbH") == .init(kind: .income, category: nil, sure: true))
        #expect(g("Gutschrift Gehalt Oktober") == .init(kind: .income, category: nil, sure: true))
        #expect(g("Gutschrift Muster GmbH").kind == .income && !g("Gutschrift Muster GmbH").sure)   // a stranger: the AI decides
        #expect(g("Umbuchung Joren Ostrow") == .init(kind: .transfer, category: nil, sure: true))     // a transfer word is still certain
        // the user's own rule beats every word
        let ruled = try Self.db(profile: #","credit_rules":{"\#(Corrections.key("GEHALT 10/2026 JOREN OSTROW"))":"transfer"}"#)
        #expect(Credits.guess(name: "GEHALT 10/2026 JOREN OSTROW", amount: 3200, date: "2026-10-28", db: ruled, holder: ruled.holderName).kind == .transfer)
    }

    @Test("D-founder-19 repair: phone-filed transfers go back to undecided; the user's and transfer-word rows stay")
    func repairGuessedTransfers() throws {
        let rows = [
            #"{"id":"s","date":"2026-10-28","label":"ARBEITGEBER GMBH JOREN OSTROW","amount":3200,"kind":"transfer","excluded":true}"#,
            #"{"id":"u","date":"2026-10-12","label":"Umbuchung Sparkonto","amount":500,"kind":"transfer","excluded":true}"#,
            #"{"id":"r","date":"2026-10-14","label":"Ostrow Joren Revolut","amount":200,"kind":"transfer","excluded":true}"#,
            #"{"id":"l","date":"2026-10-15","label":"Anna Huber","amount":40,"kind":"transfer","excluded":true,"debt_linked":"x"}"#,
            #"{"id":"i","date":"2026-10-01","label":"Zinsen","amount":3,"kind":"income"}"#,
        ].joined(separator: ",")
        let d = try Self.db(inc: rows, profile: #","credit_rules":{"\#(Corrections.key("Ostrow Joren Revolut"))":"transfer"}"#)
        let before = d.incomes.filter { $0.excluded != true }.reduce(0) { $0 + $1.amount }
        let (fixed, n) = try d.undecidingGuessedTransfers()
        #expect(n == 1)
        let s = fixed.incomes.first { $0.id == "s" }!
        #expect(s.kind == nil && s.excluded != true)                  // counted again, and undecided: the review will ask
        #expect(fixed.incomes.first { $0.id == "u" }!.kind == "transfer")
        #expect(fixed.incomes.first { $0.id == "r" }!.kind == "transfer")
        #expect(fixed.incomes.first { $0.id == "l" }!.kind == "transfer")
        #expect(fixed.incomes.filter { $0.excluded != true }.reduce(0) { $0 + $1.amount } == before + 3200)
        #expect(try fixed.undecidingGuessedTransfers().count == 0)     // nothing left to repair
    }

    @Test("money back nets out: a refund and a friend's share reduce their categories, a transfer counts nowhere")
    func netting() throws {
        let d = try Self.db(tx: [Self.zara, Self.dinner].joined(separator: ","))
        #expect(Self.spent(d) == 159.95)
        let rows = [["Datum", "Text", "Betrag"], ["15.10.2026", "ZARA MARIAHILFER STR", "+59,95"], ["12.10.2026", "Anna Huber", "+75,00"],
                    ["16.10.2026", "Umbuchung Sparkonto", "+500,00"], ["01.10.2026", "GEHALT ARBEITGEBER GMBH", "+2.600,00"], ["17.10.2026", "BILLA", "-20,00"]]
        var p = StatementImport.preview(rows, columns: .init(date: 0, merchant: 1, amount: 2), existing: d)
        #expect(p.rows.map(\.credit) == [.refund, .income, .transfer, .income, nil])
        // the user says Anna paid back her share of the dinner
        p.rows[1].credit = .repaid; p.rows[1].creditSure = true; p.rows[1].creditByUser = true
        p.rows[1].category = Credits.category(for: .repaid, name: "Anna Huber", amount: 75, date: "2026-10-12", db: d)
        #expect(p.rows[1].category == "eating_out")                                           // the €100 dinner two days before
        let (out, n) = try StatementImport.commit(p, into: d)
        #expect(n == 5)
        // spent: 59.95 − 59.95 + 100 − 75 + 20 = 45; the salary and the transfer are not spending
        #expect(abs(Self.spent(out) - 45) < 1e-9)
        let t = Cycle.totals(transactions: out.transactions, income: out.incomes, bounds: Self.oct, budget: Budget(profile: out.profile!))
        #expect(t.byCategory["shopping"] == 0 && t.byCategory["eating_out"] == 25)
        #expect(t.income == 2600)                                                             // the transfer is not income
        #expect(out.incomes.first { $0.label == "Umbuchung Sparkonto" }?.excluded == true)
        #expect(out.transactions.first { $0.merchant == "Anna Huber" }?.kind == "repaid")
        // the user's choice sticks for the sender; the phone's own guesses write no rule
        #expect(out.creditRules == [Corrections.key("Anna Huber"): "repaid"])
        // and the same statement again lands nothing twice — money back included
        let again = StatementImport.preview(rows, columns: .init(date: 0, merchant: 1, amount: 2), existing: out)
        #expect(again.rows.allSatisfy { $0.duplicate })
    }

    @Test("a refund counts in the cycle it ARRIVES; a closed cycle's verdict is not rewritten")
    func refundCycle() throws {
        let d = try Self.db(tx: #"{"id":"z","date":"2026-09-20","merchant":"Zara","amount":59.95,"category":"shopping"}"#)
        let moved = try d.inserting(transactions: [NewTransaction(date: "2026-10-02", merchant: "Zara", amount: -59.95, category: "shopping", kind: "refund")],
                                    incomes: [], userID: nil)
        #expect(abs(Self.spent(moved) - (-59.95)) < 1e-9)                                     // October is credited
        let sept = CycleBounds.offset(1, cycleDay: 1, today: CalendarDay(year: 2026, month: 10, day: 22))
        #expect(Cycle.totals(transactions: moved.transactions, income: [], bounds: sept, budget: Budget(profile: moved.profile!)).spent == 59.95)
    }

    @Test("re-filing moves a credit between the tables and back, keeping its id; debt-linked rows are left alone")
    func refile() throws {
        let d = try Self.db(tx: Self.dinner, inc: #"{"id":"i1","date":"2026-10-12","amount":75,"label":"Anna Huber"},{"id":"i2","date":"2026-10-13","amount":30,"label":"Ben","debt_linked":"x"}"#)
        let back = try d.settingCreditKind(ids: ["i1", "i2"], .repaid, remember: true)
        #expect(back.transactions.first { $0.id == "i1" }.map { [$0.amount, $0.category == "eating_out" ? 1 : 0] } == [-75, 1])
        #expect(back.incomes.map(\.id) == ["i2"])                                             // the linked one stayed
        #expect(back.creditRules[Corrections.key("Anna Huber")] == "repaid")
        let again = try back.settingCreditKind(ids: ["i1"], .income)
        #expect(again.incomes.first { $0.id == "i1" }.map { [$0.amount, $0.kind == "income" ? 1 : 0] } == [75, 1])
        #expect(!again.transactions.contains { $0.id == "i1" })
        // and the rule makes the NEXT credit from Anna land as paid back, without asking
        #expect(Credits.guess(name: "ANNA HUBER", amount: 20, date: "2026-10-20", db: back).kind == .repaid)
    }

    @Test("D-founder-29: one Money back choice; a shop is stored as refund, a person as repaid, both net the right category")
    func moneyBack() throws {
        #expect(CreditKind.choices.map(\.label) == ["Income", "Money back", "Own transfer", "Loan"])
        #expect(CreditKind.refund.label == CreditKind.repaid.label && CreditKind.repaid.asChoice == .refund)
        let d = try Self.db(tx: [Self.zara, Self.dinner].joined(separator: ","),
                            inc: #"{"id":"s","date":"2026-10-14","amount":59.95,"label":"Zara Mariahilfer Str"},{"id":"a","date":"2026-10-12","amount":75,"label":"Anna Huber"}"#)
        let m = try d.settingCreditKind(ids: ["s", "a"], .refund)
        let shop = try #require(m.transactions.first { $0.id == "s" }), person = try #require(m.transactions.first { $0.id == "a" })
        #expect(shop.kind == "refund" && shop.category == "shopping")       // the shop's category
        #expect(person.kind == "repaid" && person.category == "eating_out") // a person: stored as repaid, so the name stays masked
    }

    @Test("History's bars and the recap net money back too (the web sums abs())")
    func signedCharts() throws {
        let d = try Self.db(tx: [Self.zara, #"{"id":"r","date":"2026-10-03","merchant":"Zara","amount":-59.95,"category":"shopping","kind":"refund"}"#].joined(separator: ","))
        let day = HistoryCharts.spending(.week, transactions: d.transactions, today: CalendarDay(year: 2026, month: 10, day: 5))
        #expect(day.buckets.first { $0.start == "2026-10-03" }?.total == 0)
        let rows = (1...4).map { #"{"id":"b\#($0)","date":"2026-10-0\#($0)","merchant":"BILLA","amount":10,"category":"groceries"}"# }
        let d2 = try Self.db(tx: (rows + [Self.zara, #"{"id":"r","date":"2026-10-03","merchant":"Zara","amount":-59.95,"category":"shopping","kind":"refund"}"#]).joined(separator: ","))
        let rec = try #require(Recap.close(Self.oct, transactions: d2.transactions, income: [], budget: Budget(profile: d2.profile!), categoryKeys: Categories.builtIn, now: Date()))
        #expect(rec.top.first?.category == "groceries" && rec.actual == 40)
    }

    // MARK: - C3

    @Test("C3 sends only what is undecided, one row per merchant, and never the holder's name")
    func pendingAndBody() throws {
        let d = try Self.db(tx: [#"{"id":"a","date":"2026-10-01","merchant":"MUELLER 4711","amount":12,"category":"other"}"#,
                                 #"{"id":"b","date":"2026-10-02","merchant":"Mueller 4711","amount":8,"category":"other"}"#,
                                 #"{"id":"c","date":"2026-10-02","merchant":"BILLA","amount":30,"category":"groceries"}"#].joined(separator: ","),
                            inc: [#"{"id":"i1","date":"2026-10-12","amount":75,"label":"Anna Huber"}"#,
                                  #"{"id":"i2","date":"2026-10-01","amount":2600,"label":"GEHALT","kind":"income"}"#].joined(separator: ","))
        let items = Categorize.pending(d)
        #expect(items.map(\.name) == ["Anna Huber", "MUELLER 4711"])                         // biggest first; GEHALT is decided
        #expect(items.map(\.amount) == [75, 10] && items.map(\.credit) == [true, false])
        let body = Categorize.body(items, db: d)
        #expect(body["account_holder"] == nil)
        let json = String(data: try JSONSerialization.data(withJSONObject: body), encoding: .utf8)!
        #expect(!json.contains("Joren") && !json.contains("Ostrow"))
        #expect((body["examples"] as? [[String: String]])?.first == ["merchant": "BILLA", "category": "groceries"])
    }

    @Test("C3 answers are validated and filed: categories, exclusions, and every kind of money in")
    func applyResults() throws {
        let d = try Self.db(tx: [Self.dinner, #"{"id":"a","date":"2026-10-01","merchant":"MUELLER 4711","amount":12,"category":"other"}"#,
                                 #"{"id":"k","date":"2026-10-05","merchant":"card complete","amount":400,"category":"other"}"#,
                                 #"{"id":"q","date":"2026-10-06","merchant":"Weird Shop","amount":5,"category":"other"}"#].joined(separator: ","),
                            inc: [#"{"id":"i1","date":"2026-10-12","amount":75,"label":"Anna Huber"}"#,
                                  #"{"id":"i2","date":"2026-10-14","amount":19.99,"label":"Amazon EU SARL"}"#,
                                  #"{"id":"i3","date":"2026-10-15","amount":40,"label":"Paypal Payment"}"#].joined(separator: ","))
        let items = Categorize.pending(d)
        func i(_ n: String) -> Int { items.first { $0.name == n }!.i }
        let results: [Categorize.Result] = [
            .init(i: i("MUELLER 4711"), category: "shopping", type: "expense"),
            .init(i: i("card complete"), category: "other", type: "card_payment"),
            .init(i: i("Weird Shop"), category: "rocket_fuel", type: "expense"),               // unknown category: nothing changes
            .init(i: i("Anna Huber"), category: "eating_out", type: "reimbursement"),
            .init(i: i("Amazon EU SARL"), category: "shopping", type: "refund"),
            .init(i: i("Paypal Payment"), category: "other", type: "salary_maybe"),            // unknown type: left undecided
            .init(i: 999, category: "shopping", type: "expense"),                              // unknown index: ignored
        ]
        let (out, sum) = try Categorize.apply(results, items: items, to: d)
        #expect(out.transactions.first { $0.id == "a" }?.category == "shopping")
        #expect(out.merchantRulesRaw[Corrections.key("MUELLER 4711")] as? String == "shopping")
        #expect(out.transactions.first { $0.id == "k" }?.excluded == true)
        #expect(out.transactions.first { $0.id == "q" }?.category == "other")
        #expect(out.transactions.first { $0.id == "i1" }.map { [$0.amount, $0.category == "eating_out" ? 1 : 0] } == [-75, 1])
        #expect(out.transactions.first { $0.id == "i2" }?.category == "shopping")
        #expect(out.undecidedCredits.map(\.id) == ["i3"])
        #expect(out.creditRules.isEmpty)                                                       // the AI never writes a credit rule
        #expect(sum == .init(categorised: 1, excluded: 1, credits: [.repaid: 1, .refund: 1]))
        #expect(sum.sentence() == "Jade sorted 1 categorised, 2 money back, 1 not counted (own transfers, card bills).")   // D-founder-29
        #expect(Categorize.pending(out).map(\.name) == ["Paypal Payment", "Weird Shop"])
    }

    @Test("C3 responses: a gate is a gate, an error is an error, junk is a decoding error")
    func parse() throws {
        #expect(throws: CloudError.self) { try Categorize.parse(Data(#"{"error":"gate","gate":{"reason":"upgrade","feature":"categorize"}}"#.utf8)) }
        #expect(throws: CloudError.self) { try Categorize.parse(Data(#"{"error":"AI error"}"#.utf8)) }
        #expect(throws: CloudError.self) { try Categorize.parse(Data("nope".utf8)) }
        #expect(try Categorize.parse(Data(#"{"results":[{"i":0,"category":"groceries","type":"expense"}]}"#.utf8)) == [.init(i: 0, category: "groceries", type: "expense")])
    }
}
