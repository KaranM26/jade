import Testing
import Foundation
@testable import JadeCore

// A credit-card bill paid from the bank account: since 2026-12-14 (D-founder-24 M4) it COUNTS, as "Credit card",
// until the card's own statement is imported (LedgerTests.MovedMoneyTests). Here: which rows the rule touches at all.

struct CardBillTests {
    static func db(_ rows: [[String: Any]]) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["id": "p", "income": 2600, "invest_goal": 0, "cycle_day": 1]],
                                                                       "transactions": rows, "incomes": []]))
    }
    static func row(_ id: String, _ m: String, src: String? = "bank", extra: [String: Any] = [:]) -> [String: Any] {
        var r: [String: Any] = ["id": id, "date": "2026-10-20", "amount": 3480.5, "category": "other", "merchant": m]
        if let src { r["source"] = src }
        for (k, v) in extra { r[k] = v }
        return r
    }

    @Test("bank and statement card bills stop counting; a manual row, a refund, a shop and a decided row are left alone")
    func rule() throws {
        let d = try Self.db([
            Self.row("a", "Kreditkartenabrechnung Bank Austria"), Self.row("b", "KARTENABRECHNUNG   VISA 10/2026", src: "import"),
            Self.row("c", "Credit Card Payment - Thank you"), Self.row("m", "Kreditkartenabrechnung", src: nil),
            Self.row("r", "Kartenabrechnung Gutschrift", extra: ["kind": "refund"]), Self.row("s", "BILLA DANKT 1234"),
            Self.row("k", "Kreditkartenabrechnung Bank Austria", extra: ["excluded": false])]).afterInsert()
        let ex = Dictionary(uniqueKeysWithValues: d.transactions.map { ($0.id, $0.excluded) })
        let cat = Dictionary(uniqueKeysWithValues: d.transactions.map { ($0.id, $0.category) })
        #expect(ex["a"]! == nil && ex["b"]! == nil && ex["c"]! == nil)   // no card statement in the store: they count
        #expect(cat["a"] == "credit_card" && cat["b"] == "credit_card" && cat["c"] == "credit_card")
        #expect(cat["m"] == "other" && cat["s"] == "other")
        #expect(ex["m"]! == nil && ex["r"]! == nil && ex["s"]! == nil)
        #expect(ex["k"]! == false)                                    // "Count" was chosen: never overridden
        #expect(try d.applyingCardBills().plaintext == d.plaintext)  // a second run changes nothing
    }

    @Test("the phrases are card-bill words, not shops")
    func phrases() {
        #expect(JadeDB.isCardBill("Mastercard  Abrechnung 09/26") && JadeDB.isCardBill("ABRECHNUNG KREDITKARTE"))
        #expect(!JadeDB.isCardBill("Kartenhaus Spielwaren") && !JadeDB.isCardBill("Visa Fee Embassy"))
    }
}
