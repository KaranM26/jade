import Testing
import Foundation
@testable import JadeCore

// A10. The vectors are the real JS (gen_modules_vectors.mjs): the registry's copy, the tabs
// topLevelTabs() builds for each set of modules and tier, toggleModule's write, and the
// enable_module action. The rest pins the store write and the Undo.

struct ModulesTests {
    static var raw: [String: Any] {
        let url = Bundle.module.url(forResource: "modules_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static var names: [String] { (raw["scenarios"] as! [[String: Any]]).map { $0["name"] as! String } }

    static func db(_ mods: Any?) throws -> JadeDB {
        var p: [String: Any] = ["id": "p", "income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": "EUR"]
        if let m = mods { p["enabled_modules"] = m }
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: ["profiles": [p], "transactions": [], "debts": [["id": "d1", "label": "Mum", "principal": 500, "balance": 300]]]))
    }

    @Test("the registry is the web's, in its order, with its English copy")
    func registry() {
        let r = Self.raw["modules"] as! [[String: String]]
        #expect(Modules.all.map(\.id) == r.map { $0["id"]! })
        // Joren 2026-12-15 (PLAN_labels_glossary): one name deliberately differs from the frozen web
        let renamed = ["Debt": "Loans"]
        #expect(Modules.all.map(\.label) == r.map { renamed[$0["label"]!] ?? $0["label"]! })
        #expect(Modules.all.map(\.description) == r.map { $0["description"]! })
        #expect(Modules.footnote == Self.raw["footnote"] as? String)
    }

    @Test("every scenario matches the real JS: enabled, tier filter, tabs, toggle, Ask", arguments: names)
    func vectors(_ name: String) throws {
        let s = (Self.raw["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!
        let db = try Self.db(s["enabled"] is NSNull ? nil : s["enabled"])
        let tier = (s["demo"] as! Bool) ? "demo" : s["tier"] as! String
        // the web keeps a repeated key; native drops it (documented in Modules.enabled)
        var seen = Set<String>()
        #expect(db.enabledModules == (s["enabledModules"] as! [String]).filter { seen.insert($0).inserted })
        let vis = Modules.visible(db.enabledModules, tier: tier)
        seen = []
        #expect(vis == (s["tierModules"] as! [String]).filter { seen.insert($0).inserted })
        let tabs = Modules.topLevel(vis).map { n -> [String: Any] in
            switch n {
            case .view(let v): return ["id": v]
            case .group(let g, let present): return ["group": g.id, "label": g.label, "present": present]
            }
        }
        let want = s["tabs"] as! [[String: Any]]
        #expect(tabs.count == want.count)
        for (a, b) in zip(tabs, want) {
            #expect(a["id"] as? String == b["id"] as? String)
            #expect(a["group"] as? String == b["group"] as? String)
            #expect(a["present"] as? [String] == b["present"] as? [String])
            if a["group"] != nil { #expect(a["label"] as? String == b["label"] as? String) }
        }
        if let t = s["toggle"] as? [String: Any] {
            let next = try db.settingModule(t["key"] as! String, on: t["on"] as! Bool)
            #expect(next.enabledModules == t["wrote"] as! [String])
        }
        if let a = s["ask"] as? [String: Any] {
            let m = a["module"] as! String
            let action = AIAction.parse("ok\n```json\n{\"action\":\"enable_module\",\"module\":\"\(m)\"}\n```", currency: "€")
            guard let note = a["note"] as? String else { #expect(action == nil); return }
            let out = try AskActions.apply(try #require(action), question: "q", to: db)
            if let wrote = a["wrote"] as? [String] {
                #expect(out.db.enabledModules == wrote)
                #expect(out.entry != nil)
                // the web says "in the top bar"; here it names the tab bar or the group
                #expect(note.hasPrefix(String(out.note.prefix(while: { $0 != "." }))))
            } else {
                #expect(out.note == note && out.entry == nil && out.db.plaintext == db.plaintext)
            }
        }
    }

    @Test("Ask enables a module, says where it is, and Undo puts the list back")
    func askUndo() throws {
        let start = try Self.db(["plan"])
        let out = try AskActions.apply(.enableModule("savings"), question: "turn on savings", to: start)
        #expect(out.db.enabledModules == ["plan", "savings"])
        #expect(out.note == "✓ Savings tab enabled. Find it under Money.")
        let e = try #require(out.entry)
        #expect(AskActions.diffLine(e.changes[0], cur: "€") == "Modules: Plan → Plan, Savings")
        let back = try AskActions.revert(entryID: e.id, in: out.db)
        #expect(back.db.enabledModules == ["plan"])
        #expect(back.note == "Reverted. Modules is back to Plan.")
        // a profile with no list at all reverts to none
        let bare = try AskActions.apply(.enableModule("watchlist"), question: "q", to: try Self.db(nil))
        #expect(bare.note == "✓ Watchlist tab enabled. Find it in the tab bar.")
        #expect(try AskActions.revert(entryID: bare.entry!.id, in: bare.db).db.enabledModules == [])
    }

    @Test("Portfolio is Plus: Ask does not switch on a tab Free would hide")
    func portfolioLocked() throws {
        let start = try Self.db(["plan"])
        let out = try AskActions.apply(.enableModule("portfolio"), question: "q", to: start, tier: "free")
        #expect(out.entry == nil && out.db.plaintext == start.plaintext)
        #expect(out.note.contains("Nothing was changed"))
    }

    @Test("turning a module off never touches its data")
    func offKeepsData() throws {
        let start = try Self.db(["debt"])
        let off = try start.settingModule("debt", on: false)
        #expect(off.enabledModules == [])
        #expect(off.debts.map(\.id) == start.debts.map(\.id) && !off.debts.isEmpty)
    }
}
