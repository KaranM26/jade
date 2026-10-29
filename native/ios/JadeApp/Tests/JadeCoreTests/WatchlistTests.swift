import Testing
import Foundation
@testable import JadeCore

// G7. The vectors are the real JS (gen_watch_vectors.mjs): each row's sector chip and the
// "2 Technology · 1 ETFs" strip, by count.

struct WatchlistTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "watch_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static func db(_ watch: [[String: Any]] = [], targets: [[String: Any]] = [], holdings: [[String: Any]] = []) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["user_id": "u1", "income": 2600, "invest_goal": 0, "cycle_day": 1]], "transactions": [],
            "watchlist": watch, "price_targets": targets, "holdings": holdings]))
    }

    @Test("chips and the sector strip match the real JS", arguments: names)
    func vectors(_ name: String) {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        var fund: [String: Portfolio.Fundamentals] = [:]
        for (k, v) in s["fund"] as! [String: Any] { fund[k] = Portfolio.Fundamentals(json: v) }
        let items = (s["watch"] as! [String]).enumerated().map { WatchItem(id: "\($0.offset)", symbol: $0.element, name: "", note: "", createdAt: "") }
        for (sym, want) in e["chips"] as! [String: Any] {
            #expect(Watchlist.chip(sym, fund: fund) == want as? String, "\(sym)")
        }
        let strip = Watchlist.strip(items, fund: fund)
        let want = (e["strip"] as! [[String: Any]]).map { ($0["n"] as! Int, $0["label"] as! String) }
        #expect(strip.map(\.n) == want.map(\.0) && strip.map(\.label) == want.map(\.1))
    }

    @Test("saveWatch is an upsert by symbol: new rows carry the owner, a repeat keeps its id and date")
    func upsert() throws {
        var db = try Self.db()
        #expect(try db.savingWatch(symbol: "  ", name: "x", note: "") == nil)
        let a = try #require(try db.savingWatch(symbol: " vwce ", name: " All-World ", note: " broad ", now: Date(timeIntervalSince1970: 1_790_000_000)))
        db = a.db
        let w = db.watchlist[0]
        #expect(w.symbol == "VWCE" && w.name == "All-World" && w.note == "broad" && w.createdAt.hasPrefix("2026-09"))
        #expect(JadeDB.table(db.rawObject, "watchlist")[0]["user_id"] as? String == "u1")
        let b = try #require(try db.savingWatch(symbol: "VWCE", name: "Vanguard", note: String(repeating: "n", count: 400)))
        #expect(b.id == a.id && b.db.watchlist.count == 1 && b.db.watchlist[0].name == "Vanguard")
        #expect(b.db.watchlist[0].note.count == 300 && b.db.watchlist[0].createdAt == w.createdAt)
        #expect(try b.db.savingWatch(symbol: "ABCDEFGHIJKLMN", name: "", note: "")!.db.watchlist[1].symbol == "ABCDEFGHIJKL")
        #expect(try b.db.savingWatch(symbol: "novo-b.co", name: "", note: "")!.db.watchlist[1].symbol == "NOVO-B.CO")   // 9: was cut to "NOVO-B.C"
    }

    @Test("remove takes unfired targets on symbols no longer held or watched")
    func remove() throws {
        let db = try Self.db([["id": "w1", "symbol": "NVDA"], ["id": "w2", "symbol": "AAPL"]],
                             targets: [["id": "t1", "symbol": "nvda"], ["id": "t2", "symbol": "NVDA", "fired_at": "2026-10-01"], ["id": "t3", "symbol": "AAPL"]],
                             holdings: [["id": "h", "symbol": "AAPL", "qty": 1, "buy_price": 1, "current_price": 1]])
        let r = try db.removingWatch(ids: ["w1", "w2"])
        #expect(r.targetsRemoved == 1 && r.db.watchlist.isEmpty)
        #expect(JadeDB.table(r.db.rawObject, "price_targets").map { $0["id"] as! String } == ["t2", "t3"])   // fired kept; AAPL still held
    }

    @Test("Ask add_watchlist: the web's clamps, an upsert, and Undo that restores an updated entry")
    func askAction() throws {
        let reply = "```json\n" + #"{"action":"add_watchlist","items":[{"symbol":"vwce","name":"Vanguard FTSE All-World","note":"Broad global ETF"},{"symbol":"nvda","note":"AI chips"},{"name":"no symbol"}]}"# + "\n```"
        guard case .addWatchlist(let items)? = AIAction.parse(reply, currency: "€") else { Issue.record("not parsed"); return }
        #expect(items == [WatchDraft(symbol: "VWCE", name: "Vanguard FTSE All-World", note: "Broad global ETF"),
                          WatchDraft(symbol: "NVDA", name: "", note: "AI chips")])
        let db = try Self.db([["id": "old", "symbol": "NVDA", "name": "Nvidia", "note": "mine", "created_at": "2026-01-01T00:00:00Z"]])
        let out = try AskActions.apply(.addWatchlist(items), question: "watch these", to: db)
        let entry = try #require(out.entry)
        #expect(out.note == "✓ Added to your Watchlist tab: VWCE, NVDA.")
        #expect(out.db.watchlist.map(\.symbol) == ["NVDA", "VWCE"] && out.db.watchlist[0].note == "AI chips" && out.db.enabledModules.contains("watchlist"))
        #expect(AskActions.diffLine(entry.changes[0], cur: "€") == "Watchlist: 2 added or updated")
        let undone = try AskActions.revert(entryID: entry.id, in: out.db)
        #expect(undone.db.watchlist.map(\.symbol) == ["NVDA"] && undone.db.watchlist[0].note == "mine" && undone.db.watchlist[0].name == "Nvidia")
        #expect(!undone.db.enabledModules.contains("watchlist") && undone.note == "Reverted. Your Watchlist is as it was.")
    }
}
