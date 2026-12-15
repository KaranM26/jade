import Testing
import Foundation
@testable import JadeCore

// D-founder-36, from Karan's reconciliation (2026-12-15).
struct DebtRowsTests {
    static func db(tx: String = "", inc: String = "") throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":1300,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Karan Mody"}],"transactions":[\#(tx)],"incomes":[\#(inc)]}"#.utf8))
    }
    static func spent(_ d: JadeDB, _ m: Int) -> (spent: Double, income: Double) {
        let b = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(year: 2026, month: m, day: 20))
        let t = Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: b, budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
        return (t.spent, t.income)
    }

    @Test("a deposit: only the chosen payments go on it, both are moved; rent to the same person still counts")
    func deposit() throws {
        let d = try Self.db(tx: [#"{"id":"dep","date":"2026-09-16","merchant":"Dominik Pflug","amount":2000,"category":"housing"}"#,
                                 #"{"id":"rent","date":"2026-09-30","merchant":"Dominik Pflug","amount":1300,"category":"housing"}"#].joined(separator: ","),
                            inc: #"{"id":"back","date":"2026-09-25","amount":500,"label":"Dominik Pflug"}"#)
        let (made, id) = try d.addingDebt(label: "Deposit · Dominik", amount: 0, owed: true)
        let (out, n) = try made.linkingRows(["dep", "back"], to: id)
        #expect(n == 2)
        #expect(out.debts.first?.balance == 1500 && out.debts.first?.principal == 2000)
        #expect(out.transactions.first { $0.id == "dep" }?.excluded == true && out.incomes.first?.excluded == true)
        #expect(out.transactions.first { $0.id == "rent" }?.excluded != true && out.transactions.first { $0.id == "rent" }?.debtLinked == nil)
        #expect(Self.spent(out, 9).spent == 1300 && Self.spent(out, 9).income == 0)
        #expect(try out.afterInsert().plaintext == out.plaintext || (try out.afterInsert()).debts.first?.balance == 1500)   // nothing re-links
    }

    @Test("own-pot wording is never a debt's sender, and an old link to it stops claiming new rows")
    func generic() throws {
        let d = try Self.db(inc: #"{"id":"x1","date":"2026-09-16","amount":2010.29,"label":"Exchanged to EUR"}"#)
        let (made, id) = try d.addingDebt(label: "Kejal", amount: 0, owed: false)
        let r = try made.linkingSenders([Corrections.key("Exchanged to EUR"), Corrections.key("Karan Mody")], to: id)
        #expect(r.consumed == 0 && (r.db.debts.first?.linkedKeys ?? []).isEmpty)
        // an older store that already holds the key: the link map ignores it
        let old = try JadeDB(plaintext: StoreWrite.apply(to: made.plaintext) { o in
            var ds = JadeDB.table(o, "debts"); ds[0]["linked_keys"] = [Corrections.key("Exchanged to EUR")]; o["debts"] = ds })
        #expect(old.debtLinks.isEmpty)
        #expect(try old.applyingDebtLinks().incomes.first?.debtLinked == nil)
    }

    @Test("taking payments off a debt: the balance is undone, moved or counted as chosen, never re-linked")
    func unlink() throws {
        let d = try Self.db(inc: [#"{"id":"k1","date":"2026-05-25","amount":1200,"label":"Kejal Ajay Mody"}"#,
                                  #"{"id":"k2","date":"2026-04-23","amount":47,"label":"Kejal Ajay Mody"}"#].joined(separator: ","))
        let (made, id) = try d.addingDebt(label: "Kejal", amount: 0, owed: false)
        let linked = try made.linkingSenders([Corrections.key("Kejal Ajay Mody")], to: id).db
        #expect(linked.debts.first?.balance == 1247)
        let (off, n) = try linked.unlinkingRows(["k2"], moved: false)        // the €47 was a shared bill, not a loan
        #expect(n == 1 && off.debts.first?.balance == 1200 && off.debts.first?.principal == 1200)
        let k2 = try #require(off.incomes.first { $0.id == "k2" })
        #expect(k2.debtLinked == nil && k2.excluded == false && k2.debtSkip == true && k2.kind == "income")
        #expect(Self.spent(off, 4).income == 47)
        // the sender link is still there, and does not take it back
        let again = try off.applyingDebtLinks()
        #expect(again.incomes.first { $0.id == "k2" }?.debtLinked == nil && again.debts.first?.balance == 1200)
        // and as own money: moved, out of in and out
        let moved = try linked.unlinkingRows(["k2"], moved: true).db
        #expect(moved.incomes.first { $0.id == "k2" }?.excluded == true && Self.spent(moved, 4).income == 0)
    }

    @Test("where you stand adds what you have and are owed, minus what you owe")
    func standing() {
        let s = OverviewModel.Standing(inAccounts: 1315.16, owedToYou: 3250, youOwe: 7490.29)
        #expect(abs(s.net - (-2925.13)) < 0.001)
    }
}
