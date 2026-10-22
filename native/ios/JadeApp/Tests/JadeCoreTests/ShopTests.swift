import Testing
import Foundation
@testable import JadeCore

// G2. The vectors are the real JS (gen_shop_vectors.mjs): due days and status, the weekly
// grocery budget, the list and its order, the cadence/price learning, the receipt matcher,
// and add_pantry_items.

struct ShopTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "shop_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static func db(_ s: [String: Any]) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [s["profile"]!], "transactions": s["tx"]!, "pantry_items": s["pantry"]!]))
    }
    static func rows(_ db: JadeDB) -> [[String: Any]] {
        db.pantry.map { ["id": $0.id, "last_bought": $0.lastBought, "freq_days": $0.freqDays, "price": $0.price, "bought_log": $0.log] }
    }
    static func same(_ got: [[String: Any]], _ want: [[String: Any]]) {
        #expect(got.count == want.count)
        for (g, w) in zip(got, want) {
            #expect(g["id"] as! String == w["id"] as! String)
            #expect(g["last_bought"] as! String == w["last_bought"] as! String, "\(g["id"]!)")
            #expect(g["freq_days"] as! Int == w["freq_days"] as! Int, "\(g["id"]!)")
            #expect(abs((g["price"] as! Double) - Double("\(w["price"]!)")!) < 1e-9, "\(g["id"]!)")
            #expect(g["bought_log"] as! [String] == w["bought_log"] as! [String], "\(g["id"]!)")
        }
    }

    @Test("every scenario matches the real Smart Shop", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let today = CalendarDay(iso: s["today"] as! String)!
        let db = try Self.db(s)
        let page = try #require(Shop.page(db: db, today: today))
        for w in e["items"] as! [[String: Any]] {
            let r = page.pantry.first { $0.id == w["id"] as! String }!
            #expect(r.days == w["days"] as! Int && r.status.rawValue == w["status"] as! String, "\(r.id)")
        }
        let hero = e["hero"] as! [String: Any], strip = hero["strip"] as! [[String]]
        let wk = page.week
        #expect(wk.pctUsed == hero["pctUsed"] as! Int)
        #expect("€" + JSNumber.toFixed(wk.actual, 0) == strip[0][1] && "€" + JSNumber.toFixed(wk.budget, 0) == strip[1][1])
        #expect((wk.left < 0 ? "−" : "") + "€" + JSNumber.toFixed(abs(wk.left), 0) == strip[2][1])
        #expect("€" + JSNumber.toFixed(page.cycleBudget, 0) == strip[3][1])
        #expect(JSNumber.toFixed(wk.left, 0) == hero["left"] as! String)
        #expect(["good": Shop.Week.Tone.good, "warn": .warn, "bad": .bad][hero["badge"] as! String] == wk.tone)
        #expect(page.list.map(\.item.name) == e["shoppingList"] as! [String])
        if let t = e["shoppingTotal"] as? String { #expect(JSNumber.toFixed(page.listTotal, 2) == t) }
        #expect(page.pantry.map(\.item.name) == e["pantryOrder"] as! [String])
        if let m = e["medians"] as? [Any] {
            for (d, w) in zip(s["medians"] as! [[String]], m) { #expect(Shop.medianGap(d) == w as? Int, "\(d)") }
        }
        if let after = e["afterBought"] as? [[String: Any]] {
            var next = db
            for b in s["bought"] as! [[Any]] { next = try next.loggingPantryBought(id: b[0] as! String, on: b[1] as! String, price: Double("\(b[2])")!) }
            Self.same(Self.rows(next), after)
        }
        if let r = e["receipt"] as? [String: Any] {
            let rc = s["receipt"] as! [String: String]
            let out = try db.learningPantry(fromReceipt: rc["text"]!, date: rc["date"]!)
            #expect(out.matched == r["matched"] as! [String])
            Self.same(Self.rows(out.db), r["after"] as! [[String: Any]])
        }
        if let a = e["ask"] as? [String: Any] {
            let ask = s["ask"] as! [String: Any]
            let raw = "ok\n```json\n" + String(data: try JSONSerialization.data(withJSONObject: ["action": "add_pantry_items", "items": ask["items"]!]), encoding: .utf8)! + "\n```"
            let out = try AskActions.apply(try #require(AIAction.parse(raw, currency: "€")), question: "q", to: db, today: today)
            let added = out.db.pantry
            let want = a["added"] as! [[String: Any]]
            #expect(added.map(\.name) == want.map { $0["name"] as! String })
            #expect(added.map(\.emoji) == want.map { $0["emoji"] as! String })
            #expect(added.map(\.price) == want.map { $0["price"] as! Double })
            #expect(added.map(\.freqDays) == want.map { $0["freq_days"] as! Int })
            #expect(added.map(\.lastBought) == want.map { $0["last_bought"] as! String })
            #expect(out.db.enabledModules == a["enabled"] as! [String])
            #expect(out.note.hasPrefix(String((a["note"] as! String).prefix(while: { $0 != "C" }))))   // up to "Check the Smart Shop tab."
            let back = try AskActions.revert(entryID: try #require(out.entry).id, in: out.db)
            #expect(back.db.pantry.isEmpty && back.db.enabledModules == ["plan"])
        }
    }

    @Test("adding and removing by hand")
    func writes() throws {
        let db = try JadeDB(plaintext: Data(#"{"profiles":[{"income":2600,"invest_goal":300,"cycle_day":1}],"transactions":[]}"#.utf8))
        let made = try db.addingPantryItem(emoji: " ", name: "Bread", price: -1, freqDays: 0, lastBought: "2026-10-19")
        let i = made.db.pantry[0]
        #expect(i.emoji == "📦" && i.price == 0 && i.freqDays == 14 && !i.learned)
        #expect(try made.db.deletingPantryItem(id: made.id).pantry.isEmpty)
    }
}
