import Testing
import Foundation
@testable import JadeCore

// D-founder-19: what the import review shows, and what "looks right" writes.
struct ImportReviewTests {
    static func db(_ profileExtra: String = "") throws -> JadeDB {
        let tx = [
            #"{"id":"b1","date":"2026-12-02","merchant":"BILLA DANKT","amount":30,"category":"groceries"}"#,
            #"{"id":"b2","date":"2026-12-09","merchant":"BILLA DANKT","amount":20,"category":"groceries"}"#,
            #"{"id":"s1","date":"2026-12-03","merchant":"SPAR 4711","amount":12,"category":"groceries"}"#,
            #"{"id":"x1","date":"2026-12-04","merchant":"XYZ*9981","amount":44,"category":"other"}"#,
            #"{"id":"c1","date":"2026-12-05","merchant":"Kreditkarte Abrechnung","amount":400,"category":"other","excluded":true}"#,
            #"{"id":"r1","date":"2026-12-06","merchant":"ZARA","amount":-20,"category":"shopping","kind":"refund"}"#,
        ].joined(separator: ",")
        let inc = [
            #"{"id":"i1","date":"2026-11-28","label":"ARBEITGEBER GMBH","amount":3200,"kind":"transfer","excluded":true}"#,
            #"{"id":"i2","date":"2026-12-01","label":"Anna Huber","amount":40}"#,
        ].joined(separator: ",")
        return try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"\#(profileExtra)}],"transactions":[\#(tx)],"incomes":[\#(inc)]}"#.utf8))
    }

    @Test("money in first, not-counted on top; money out grouped: unsure, not counted, then by category")
    func shape() throws {
        let m = ImportReview.build(try Self.db())
        #expect(m.ins.map(\.label) == ["ARBEITGEBER GMBH", "Anna Huber", "ZARA"])
        #expect(m.ins[0].notCounted && m.ins[0].kind == .transfer)
        #expect(m.ins[1].kind == nil && m.ins[2].kind == .refund)
        #expect(m.groups.map(\.id) == ["unsure", "excluded", "groceries"])
        #expect(m.groups[2].items.map(\.label) == ["BILLA DANKT", "SPAR 4711"])
        #expect(m.groups[2].items[0].count == 2 && m.groups[2].total == 62)
    }

    @Test("confirmed keys never show again; 'looks right' files undecided money in as income and remembers kinds")
    func confirm() throws {
        let d = try Self.db()
        let m = ImportReview.build(d)
        let after = try d.confirmingReview(m.keys, model: m)
        #expect(ImportReview.build(after).isEmpty)
        #expect(after.incomes.first { $0.id == "i2" }?.kind == "income")
        #expect(after.creditRules[Corrections.key("ARBEITGEBER GMBH")] == "transfer")
        #expect(after.creditRules[Corrections.key("Anna Huber")] == "income")
        // confirming one leaves the rest
        let one = try d.markingReviewed(["out|" + Corrections.key("SPAR 4711")])
        #expect(!ImportReview.build(one).outs.contains { $0.label == "SPAR 4711" })
        #expect(ImportReview.build(one).outs.count == m.outs.count - 1)
    }

    @Test("expanding a row lists exactly the payments it counted, newest first, amounts positive; totals add up")
    func payments() throws {
        let d = try Self.db()
        let m = ImportReview.build(d)
        let billa = m.outs.first { $0.label == "BILLA DANKT" }!
        let p = ImportReview.payments(d, out: billa)
        #expect(p.map(\.id) == ["b2", "b1"] && p.map(\.amount) == [20, 30])
        #expect(p.reduce(0) { $0 + $1.amount } == billa.total)
        let zara = m.ins.first { $0.label == "ZARA" }!
        #expect(ImportReview.payments(d, in: zara).map(\.amount) == [20])
        let pay = m.ins.first { $0.label == "ARBEITGEBER GMBH" }!
        #expect(ImportReview.payments(d, in: pay).map(\.id) == ["i1"])
        // E2: moved money (the card bill, the salary filed as a transfer) is in neither total
        // walk finding 11: the €20 ZARA refund lowers money out (106 − 20), as History counts it, not money in (60 − 20)
        #expect(m.outTotal == 86 && m.inTotal == 40 && m.movedTotal == 3600)
        let h = Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: CycleBounds(start: CalendarDay(iso: "2026-11-28")!, end: CalendarDay(iso: "2026-12-31")!),
                             budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
        #expect(h.spent == m.outTotal && h.income == m.inTotal)   // the sheet and History agree
    }

    @Test("B9: the check says how many payments, how many came in, and which days")
    func span() throws {
        let m = ImportReview.build(try Self.db())
        #expect(m.paymentCount == 8 && m.inPaymentCount == 3)
        #expect(m.firstDate == "2026-11-28" && m.lastDate == "2026-12-09")
        let confirmedOne = try Self.db().markingReviewed(["out|" + Corrections.key("BILLA DANKT")])
        #expect(ImportReview.build(confirmedOne).paymentCount == 6)
    }

    @Test("bulk pick: every ticked merchant gets the category and a rule, moved ones count again, off the review; undo puts all of it back")
    func bulkPick() throws {
        let d = try Self.db()
        let m = ImportReview.build(d)
        let picked = m.outs.filter { ["XYZ*9981", "Kreditkarte Abrechnung", "SPAR 4711"].contains($0.label) }
        #expect(picked.count == 3)
        let r = try d.settingCategory(merchants: picked, to: "transport")
        let after = ImportReview.build(r.db)
        #expect(!after.outs.contains { picked.map(\.id).contains($0.id) })
        for o in picked {
            #expect(r.db.transactions.filter { Corrections.key($0.merchant) == o.key }.allSatisfy { $0.category == "transport" })
        }
        #expect(!r.db.isMerchantExcluded(Corrections.key("Kreditkarte Abrechnung")))
        #expect(r.wereMoved == [Corrections.key("Kreditkarte Abrechnung")])
        // Billa untouched
        #expect(r.db.transactions.filter { $0.merchant == "BILLA DANKT" }.allSatisfy { $0.category == "groceries" })
        let back = try r.db.undoingBulk(r.snaps, wereMoved: r.wereMoved, ids: Set(picked.map(\.id)))
        #expect(back.transactions.map(\.category) == d.transactions.map(\.category))
        #expect(back.isMerchantExcluded(Corrections.key("Kreditkarte Abrechnung")))
        #expect(ImportReview.build(back).outs.map(\.id) == m.outs.map(\.id))
    }

    @Test("bulk moved: ticked merchants are excluded and off the review; turning it off counts them and brings them back")
    func bulkMoved() throws {
        let d = try Self.db()
        let picked = ImportReview.build(d).outs.filter { ["XYZ*9981", "SPAR 4711"].contains($0.label) }
        let on = try d.settingMoved(merchants: picked, true)
        #expect(picked.allSatisfy { on.isMerchantExcluded($0.key) })
        #expect(!ImportReview.build(on).outs.contains { picked.map(\.id).contains($0.id) })
        let off = try on.settingMoved(merchants: picked, false)
        #expect(picked.allSatisfy { !off.isMerchantExcluded($0.key) })
        #expect(ImportReview.build(off).outs.filter { picked.map(\.id).contains($0.id) }.count == 2)
    }

    @Test("bulk money in: every ticked sender gets the kind and a rule, off the review; others untouched")
    func bulkKind() throws {
        let d = try Self.db()
        let m = ImportReview.build(d)
        let picked = m.ins.filter { ["ARBEITGEBER GMBH", "Anna Huber"].contains($0.label) }
        #expect(picked.count == 2)
        let after = try d.settingCreditKind(senders: picked, .income)
        #expect(after.incomes.first { $0.id == "i1" }?.kind == "income")
        #expect(after.incomes.first { $0.id == "i1" }?.excluded != true)
        #expect(after.incomes.first { $0.id == "i2" }?.kind == "income")
        #expect(after.creditRules[Corrections.key("ARBEITGEBER GMBH")] == "income")
        #expect(after.creditRules[Corrections.key("Anna Huber")] == "income")
        let left = ImportReview.build(after)
        #expect(left.ins.map(\.label) == ["ZARA"])
        #expect(left.outs.map(\.id) == m.outs.map(\.id))
    }

    @Test("a negative row marked moved is moved money, whatever its kind, as History counts it")
    func movedRefundRow() throws {
        let d = try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[{"id":"a","date":"2026-12-03","merchant":"Muster Shop","amount":50,"category":"shopping"},{"id":"b","date":"2026-12-04","merchant":"Paul Beispiel","amount":-50,"category":"other","kind":"refund","excluded":true},{"id":"c","date":"2026-12-05","merchant":"Paul Beispiel","amount":-10,"category":"shopping","kind":"refund"}]}"#.utf8))
        let m = ImportReview.build(d)
        let h = Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: CycleBounds(start: CalendarDay(iso: "2026-12-01")!, end: CalendarDay(iso: "2026-12-31")!),
                             budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
        #expect(m.inTotal == h.income && m.outTotal == h.spent && m.movedTotal == 50)
    }
}
