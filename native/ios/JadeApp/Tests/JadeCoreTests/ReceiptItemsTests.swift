import Testing
import Foundation
@testable import JadeCore

// B5 → G2. The vectors are the real JS (gen_receipt_items_vectors.mjs): what is sent
// (`redactPII`), the clamp on what comes back (`sanitizeReceiptItems`), and the pantry tail of
// `saveReceiptExpense` (`addReceiptItemsToPantry` then `learnPantryFromReceipt`).

struct ReceiptItemsTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "receipt_items_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static func allowed(_ s: [String: Any]) -> Set<String> {
        Set(Categories.builtIn + ((s["customCats"] as? [[String: Any]]) ?? []).map { $0["key"] as! String })
    }

    @Test("every scenario matches the real receipt → Smart Shop path", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let items = ReceiptItems.sanitize(JSONValue(any: s["items"]), allowed: Self.allowed(s))
        let want = e["items"] as! [[String: Any]]
        #expect(items.count == want.count)
        for (g, w) in zip(items, want) {
            #expect(g.name == w["name"] as! String)
            #expect(g.emoji == w["emoji"] as! String, "\(g.name)")
            #expect(g.price == (w["price"] as! NSNumber).doubleValue, "\(g.name)")
            #expect(g.freqDays == w["freq_days"] as! Int, "\(g.name)")
            #expect(g.category == w["category"] as! String, "\(g.name)")
        }
        if let sent = e["sent"] as? String {
            let raw = s["text"] as! String, holder = s["holder"] as? String ?? ""
            #expect(StatementImport.redact(raw, holder: holder).text == sent)   // the web's own scrub, exactly
            // native fix: the asterisk-masked card the web's \b misses is gone too, and nothing else differs
            #expect(ReceiptItems.sendable(raw, holder: holder) == sent.replacingOccurrences(of: "**** **** **** 4821", with: "[CARD]"))
        }
        guard let picked = s["picked"] as? [Int] else { return }
        let text = s["text"] as! String, date = s["date"] as! String
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["income": 1]], "pantry_items": s["pantry"]!]))
        // natively the pantry learns at save, then the ticked items are added on a tap
        let saved = try db.learningPantry(fromReceipt: text, date: date)
        let out = try saved.db.addingReceiptItems(picked.map { items[$0] }, receiptText: text, date: date)
        #expect(out.added == e["added"] as! [String])
        #expect(Set(out.added + saved.matched) == Set(e["touched"] as! [String]))
        let wantP = e["pantry"] as! [[String: Any]]
        #expect(out.db.pantry.count == wantP.count)
        for (g, w) in zip(out.db.pantry, wantP) {
            #expect(g.name == w["name"] as! String)
            #expect(g.emoji == w["emoji"] as! String, "\(g.name)")
            #expect(g.lastBought == w["last_bought"] as! String, "\(g.name)")
            #expect(g.freqDays == w["freq_days"] as! Int, "\(g.name)")
            #expect(abs(g.price - (w["price"] as! NSNumber).doubleValue) < 1e-9, "\(g.name)")
            #expect(g.log == w["bought_log"] as! [String], "\(g.name)")
        }
    }

    @Test("the body is the web's three fields and the text is the redacted one")
    func body() {
        let raw = "BILLA\nMILCH 1,19\nVISA ••••••••••••4821\nmail me@x.at\nIBAN AT61 1904 3002 3457 3201"
        let b = ReceiptItems.body(raw: raw, holder: "", currency: "EUR", categories: ["groceries", "pets"])
        #expect(Set(b.keys) == ["text", "currency", "categories"])
        let t = b["text"] as! String
        #expect(!t.contains("AT61") && !t.contains("4821") && !t.contains("me@x.at"))
        #expect(t.contains("MILCH 1,19"))
        #expect(ReceiptItems.body(raw: raw, holder: "", currency: nil, categories: []).keys.contains("currency") == false)
        // a price or date is never taken for a masked card
        #expect(ReceiptItems.sendable("SUMME 1234,56\n24.10.2026", holder: "") == "SUMME 1234,56\n24.10.2026")
    }

    @Test("a gate, an error and junk are told apart")
    func responses() throws {
        let gate = #"{"error":"gate","gate":{"reason":"upgrade","tier":"free","remaining":0,"feature":"receipt"}}"#.data(using: .utf8)!
        #expect(throws: CloudError.self) { try ReceiptItems.items(fromResponse: gate, allowed: ["groceries"]) }
        do { _ = try ReceiptItems.items(fromResponse: gate, allowed: []); Issue.record("no throw") }
        catch CloudError.gate(let g) { #expect(g.reason == "upgrade") }
        #expect(throws: CloudError.server("boom")) { try ReceiptItems.items(fromResponse: #"{"error":"boom"}"#.data(using: .utf8)!, allowed: []) }
        #expect(throws: CloudError.self) { try ReceiptItems.items(fromResponse: Data("<html>".utf8), allowed: []) }
        let ok = try ReceiptItems.items(fromResponse: #"{"items":[{"name":"Milk","emoji":"🥛","price":1.2,"freq_days":7}]}"#.data(using: .utf8)!, allowed: ["groceries"])
        #expect(ok == [ReceiptItems.Item(name: "Milk", emoji: "🥛", price: 1.2, freqDays: 7, category: "groceries")])
    }

    @Test("emoji: the first whole emoji (the web's two code points split a family)")
    func emoji() {
        let it = ReceiptItems.sanitize(JSONValue(any: [["name": "Family pack", "emoji": "👨‍👩‍👧"]]), allowed: [])
        #expect(it.first?.emoji == "👨‍👩‍👧")
    }

    @Test("an item already in the pantry is never added twice")
    func noDuplicate() throws {
        let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [["income": 1]],
            "pantry_items": [["id": "a", "name": "Milk ", "emoji": "🥛", "freq_days": 7, "last_bought": "2026-10-01", "price": 1]]]))
        let it = ReceiptItems.Item(name: "milk", emoji: "🥛", price: 1, freqDays: 7, category: "groceries")
        let out = try db.addingReceiptItems([it, it], receiptText: "", date: "2026-10-20")
        #expect(out.added.isEmpty && out.db.pantry.count == 1)
    }
}
