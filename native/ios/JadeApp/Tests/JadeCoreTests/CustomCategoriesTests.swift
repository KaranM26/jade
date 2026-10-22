import Testing
import Foundation
@testable import JadeCore

// C7. The vectors are the real JS (gen_custom_cat_vectors.mjs): keys, the colour a new
// category gets, and the one-off colour repair. The rest pins the store writes.

struct CustomCategoriesTests {
    static var raw: [String: Any] {
        let url = Bundle.module.url(forResource: "custom_cat_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static var names: [String] { (raw["scenarios"] as! [[String: Any]]).map { $0["name"] as! String } }

    static func db(tx: Any, custom: Any) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "merchant_rules": ["fressnapf": "pets", "billa": "groceries"]]],
            "transactions": tx, "custom_categories": custom]))
    }

    @Test("colDist matches the JS to the last digit")
    func distances() {
        for d in Self.raw["distances"] as! [[String: Any]] {
            #expect(CustomCategories.distance(d["a"] as! String, d["b"] as! String) == d["d"] as! Double)
        }
    }

    @Test("every scenario matches the real JS: keys, live colours, the next colour, the repair", arguments: names)
    func vectors(_ name: String) throws {
        let s = (Self.raw["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let db = try Self.db(tx: s["tx"]!, custom: s["custom"]!)
        for pair in e["keys"] as! [[String]] {
            #expect(CustomCategories.newKey(pair[0], taken: db.categoryKeys, random: { "4fzz" }) == pair[1], "\(pair[0])")
        }
        #expect(CustomCategories.liveColors(db) == e["live"] as! [String])
        #expect(CustomCategories.nextColor(db) == e["next"] as! String)
        if let skip = e["nextSkipping"] as? String { #expect(CustomCategories.nextColor(db, skipKey: db.customCategories[0].key) == skip) }
        let moves = CustomCategories.dedupe(db)
        let ids = Dictionary(db.customCategories.map { ($0.key, $0.id ?? "") }, uniquingKeysWith: { a, _ in a })
        #expect(moves.map { [ids[$0.key]!, $0.color] } == (e["deduped"] as! [[String: String]]).map { [$0["id"]!, $0["color"]!] })
        let fixed = try db.dedupingCategoryColors()
        #expect(fixed.customCategories.map { $0.color ?? "" } == (e["colors"] as! [[Any]]).map { $0[1] as? String ?? "" }, "the store ends as the web's")
    }

    @Test("add, rename, delete: the key never changes, a delete moves rows to Other and drops the rules that pointed at it")
    func writes() throws {
        var db = try Self.db(tx: [["id": "t1", "date": "2026-10-02", "amount": 41, "category": "groceries", "merchant": "BILLA"]], custom: [])
        let d = CustomCategories.Draft(label: "  Pets ", emoji: "🐶🐱", color: "#3275B4", keywords: " Fressnapf, , ZOO ")!
        #expect(d.label == "Pets" && d.emoji == "🐶" && d.keywords == ["fressnapf", "zoo"])
        let (added, key) = try db.addingCategory(d)
        #expect(key == "pets")
        #expect(added.customCategories.first?.color == "#3275B4" && added.categoryKeys.last == "pets")
        db = added
        let plain = try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any]
        var tx = plain["transactions"] as! [[String: Any]]
        tx.append(["id": "t2", "date": "2026-10-03", "amount": 12, "category": "pets", "merchant": "Fressnapf"])
        db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: plain.merging(["transactions": tx]) { $1 }))

        db = try db.updatingCategory(key: "pets", CustomCategories.Draft(label: "Animals", emoji: "", color: "nope", keywords: "")!)
        #expect(db.customCategories.map { [$0.key, $0.label, $0.emoji ?? "", $0.color ?? ""] } == [["pets", "Animals", "🏷️", "#8A917D"]])
        #expect(db.transactions.first { $0.id == "t2" }?.category == "pets")       // a rename moves nothing

        db = try db.deletingCategory(key: "pets")
        #expect(db.customCategories.isEmpty)
        #expect(db.transactions.first { $0.id == "t2" }?.category == "other")
        let rules = (try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any])["profiles"] as! [[String: Any]]
        #expect(rules[0]["merchant_rules"] as! [String: String] == ["billa": "groceries"])
        #expect(try db.deletingCategory(key: "groceries").plaintext == db.plaintext)   // a built-in can never be deleted
        #expect(CustomCategories.Draft(label: "   ", emoji: "", color: "", keywords: "") == nil)
    }

    @Test("a custom label shows wherever a category is named, once the store is registered")
    func registry() {
        CategoryRegistry.register([CustomCategory(key: "pets_zz", label: "Pets", color: "#3275B4")])
        #expect(Categories.label("pets_zz") == "Pets")
        #expect(Categories.label("groceries") == "Groceries")
        CategoryRegistry.register([])
        #expect(Categories.label("pets_zz") == "pets_zz")
    }
}
