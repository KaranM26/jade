import Testing
import Foundation
@testable import JadeCore

// Flow 12 step 4: a SPLIT receipt (rows sharing a receipt_id) is one purchase to the bank — its total is the sum of its
// rows, `settled_by` points at the receipt_id, both orders link, Unlink and "Link to a bank payment" work on the purchase.

struct SplitReconcileTests {
    typealias R = ReceiptLinesTests
    static let today = CalendarDay(iso: "2026-10-20")!
    static func bank(_ id: String, _ date: String, _ amt: Double, _ m: String = "BILLA DANKT 1234 WIEN") -> [String: Any] {
        ["id": id, "date": date, "amount": amt, "category": "groceries", "merchant": m, "source": "bank", "external_id": "E-" + id]
    }
    static func row(_ d: JadeDB, _ id: String) -> Transaction { d.transactions.first { $0.id == id }! }
    /// What counts: every row not excluded, in cents.
    static func counted(_ d: JadeDB) -> Int { d.transactions.filter { $0.excluded != true }.reduce(0) { $0 + R.cents($1.amount) } }

    @Test("receipt first, bank books the whole total two days later: linked to the purchase, the shop counted once")
    func receiptFirst() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13)])).afterInsert(today: Self.today)
        #expect(Self.row(d, "b").settledBy == "rcpt-1" && Self.row(d, "b").excluded == true && Self.row(d, "b").externalID == "E-b")
        #expect(Self.counted(d) == 2013)
        #expect(d.settlement(of: "rcpt-1") == .receipt(bookedDate: "2026-10-14"))
        #expect(d.settlement(of: "b") == .bank(receiptMerchant: "BILLA"))
        // a part of the purchase answers for it too
        let part = d.transactions.first { $0.receiptID == "rcpt-1" }!.id
        #expect(d.settlement(of: part) == .receipt(bookedDate: "2026-10-14"))
    }

    @Test("bank row first, split receipt scanned later: linked on save")
    func bankFirst() throws {
        let d = try R.db(rows: [Self.bank("b", "2026-10-14", 20.13)])
        #expect(try d.afterInsert(today: Self.today).transactions.allSatisfy { $0.settledBy == nil })
        let out = try R.saved(d).afterInsert(today: Self.today)
        #expect(Self.row(out, "b").settledBy == "rcpt-1" && Self.counted(out) == 2013)
    }

    @Test("a bank row the size of ONE category share is not the purchase")
    func shareNotTotal() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 6.26)])).afterInsert(today: Self.today)
        #expect(Self.row(d, "b").settledBy == nil)
    }

    @Test("moving a line (rows rewritten) keeps the link; the orphan clean-up does not release it")
    func moveKeepsLink() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13)])).afterInsert(today: Self.today)
        let wine = d.receiptLines.first { $0.category == "other" }!.id
        let moved = try d.moving(line: wine, to: "groceries").applyingReconciliation(today: Self.today)
        #expect(moved.transactions.filter { $0.receiptID == "rcpt-1" }.count == 2)
        #expect(Self.row(moved, "b").settledBy == "rcpt-1" && Self.counted(moved) == 2013)
    }

    @Test("Unlink from the purchase (or any part of it): both count, never re-linked, not re-imported")
    func unlink() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13)])).afterInsert(today: Self.today)
        for id in ["rcpt-1", d.transactions.first { $0.receiptID == "rcpt-1" }!.id] {
            let u = try d.unlinking(receiptID: id)
            #expect(Self.row(u, "b").settledBy == nil && Self.counted(u) == 4026)
            let again = try u.afterInsert(today: Self.today)
            #expect(Self.row(again, "b").settledBy == nil && Self.row(again, "b").externalID == "E-b")
        }
    }

    @Test("deleting the purchase releases the bank row")
    func deleteReleases() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13)])).afterInsert(today: Self.today)
        let gone = try d.deleting(purchase: "rcpt-1")
        #expect(Self.row(gone, "b").settledBy == nil && Self.row(gone, "b").excluded == nil && Self.counted(gone) == 2013)
    }

    @Test("a link made to one row of a purchase (older store) is honoured: no second link")
    func legacyRowLink() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13), Self.bank("b2", "2026-10-14", 20.13)]))
        let part = d.transactions.first { $0.receiptID == "rcpt-1" }!.id
        let legacy = try JadeDB(plaintext: StoreWrite.apply(to: d.plaintext) { o in
            var tx = JadeDB.table(o, "transactions")
            for i in tx.indices where tx[i]["id"] as? String == "b" { tx[i]["settled_by"] = part; tx[i]["excluded"] = true }
            o["transactions"] = tx
        })
        #expect(Reconcile.receipts(in: legacy).isEmpty)
        #expect(Self.row(try legacy.afterInsert(today: Self.today), "b2").settledBy == nil)
    }

    @Test("Link to a bank payment by hand: a tip at the terminal stays counted as cash; Unlink takes it away again")
    func byHandTip() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-13", 24.13, "SUMUP *BILLA"), Self.bank("x", "2026-10-30", 20.13)]))
            .afterInsert(today: Self.today)
        #expect(Self.row(d, "b").settledBy == nil)                     // never automatic: the amounts differ
        #expect(d.bankCandidates(forReceipt: "rcpt-1").map(\.id) == ["b"])   // 18 days later is out of reach
        let l = try d.linkingByHand(receipt: "rcpt-1", bank: "b")
        #expect(Self.row(l, "b").settledBy == "rcpt-1" && Self.counted(l) == 2413 + 2013)   // + the unrelated "x"
        let cash = l.transactions.filter { $0.category == "cash" }
        #expect(cash.count == 1 && cash[0].amount == 4.0 && cash[0].date == "2026-10-12" && cash[0].receiptID == nil)
        let u = try l.unlinking(receiptID: "rcpt-1")
        #expect(!u.transactions.contains { $0.category == "cash" } && Self.counted(u) == 2013 + 2413 + 2013)
    }

    @Test("by hand, the bank took LESS (part cash, a voucher): no extra row; the receipt counts it all")
    func byHandPartCash() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-13", 15.00)]))
        let l = try d.linkingByHand(receipt: "rcpt-1", bank: "b")
        #expect(Self.row(l, "b").settledBy == "rcpt-1" && l.transactions.count == d.transactions.count && Self.counted(l) == 2013)
        #expect(try l.linkingByHand(receipt: "rcpt-1", bank: "b").transactions == l.transactions)   // a second tap changes nothing
    }

    @Test("a 'likely' split purchase reaches the Overview card as one purchase at its total")
    func proposal() throws {
        let d = try R.saved(R.db(rows: [Self.bank("b", "2026-10-14", 20.13, "SUMUP *SHOP")])).afterInsert(today: Self.today)
        let p = try #require(d.reconcileProposal(today: Self.today))
        #expect(p.receipt.id == "rcpt-1" && p.receipt.amount == 20.13 && p.bank.id == "b")
        let yes = try d.linking([(receipt: p.receipt.id, bank: p.bank.id)])
        #expect(Self.row(yes, "b").settledBy == "rcpt-1" && Self.counted(yes) == 2013)
    }
}
