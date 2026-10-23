import Testing
import Foundation
@testable import JadeCore

// G8. The vectors are the real price-target block of web/app.html run in a vm
// (gen_pt_vectors.mjs, UTC, en-AT, a fixed clock): evaluateTargets, sweepPass with fake io,
// ptHorizonOf, the lists, ptClause, ptWhen, the distance line, the ladder, notifyCrossings,
// ptSave, openTargetEditor, ptMarker, and the text of the cards and the sheet's target rows.

struct PriceTargetsTests {
    nonisolated(unsafe) static let v: [String: Any] = {
        let url = Bundle.module.url(forResource: "pt_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }()
    static var now: Double { (v["nowMs"] as! NSNumber).doubleValue }
    static func rows(_ k: String) -> [[String: Any]] { v[k] as! [[String: Any]] }
    static func targets(_ a: Any?) -> [PriceTarget] { ((a as? [[String: Any]]) ?? []).compactMap(PriceTarget.init(row:)) }
    static func num(_ a: Any?) -> Double? { (a as? NSNumber)?.doubleValue }
    /// `{AAPL:{price:205}}` → what a decoded quote would hold (a non-number price is dropped).
    static func quotes(_ a: Any?) -> [String: Double] {
        ((a as? [String: Any]) ?? [:]).compactMapValues { q in
            (q as? [String: Any]).flatMap { PriceTargets.jsNum($0["price"]) }
        }
    }
    static func hits(_ a: Any?) -> [PriceTargets.Hit] {
        (a as! [[String: Any]]).map { .init(id: $0["id"] as! String, symbol: $0["symbol"] as! String, direction: $0["direction"] as! String,
                                            target: num($0["target"])!, price: num($0["price"])!, at: num($0["at"])!) }
    }
    /// The web's quote / series / holding globals of a scenario, as `ptPriceNow` reads them.
    static func priceNow(_ state: [String: Any]) -> (String) -> Double? {
        let q = Dictionary(uniqueKeysWithValues: ((state["WATCH_QUOTES"] as? [String: Any]) ?? [:]).compactMap { k, v in
            num((v as? [String: Any])?["price"]).map { (k, Quote(price: $0, change: nil, changePct: nil, currency: nil, asOf: nil)) } })
        let s = ((state["MARKET_SERIES"] as? [String: Any]) ?? [:]).mapValues { a in
            (a as! [[String: Any]]).map { Portfolio.Close(d: $0["d"] as! String, c: num($0["c"])!) } }
        let h = ((state["HOLD"] as? [[String: Any]]) ?? []).map { r in
            Holding(id: "h", symbol: r["symbol"] as! String, qty: 1, buyPrice: 1, currentPrice: num(r["current_price"]) ?? 0) }
        return { PriceTargets.priceNow($0, quotes: q, series: s, holdings: h) }
    }
    static func owned(_ state: [String: Any]) -> Set<String> {
        Set((((state["HOLD"] as? [[String: Any]]) ?? []) + ((state["WATCH"] as? [[String: Any]]) ?? [])).map { ($0["symbol"] as! String).uppercased() })
    }

    static func db(_ o: [String: Any]) throws -> JadeDB { try JadeDB(plaintext: JSONSerialization.data(withJSONObject: o)) }

    @Test("evaluateTargets matches the real JS")
    func evaluate() {
        let ts = Self.targets(Self.v["evalTargets"])
        for r in Self.rows("evaluate") {
            #expect(PriceTargets.evaluate(ts, quotes: Self.quotes(r["quotes"]), now: Self.now) == Self.hits(r["out"]), "\(r["quotes"]!)")
        }
    }

    @Test("ptHorizonOf, ptClause, ptHorizonLabel and ptWhen match the real JS")
    func words() {
        for r in Self.rows("horizonOf") {
            let x = PriceTarget(id: "x", symbol: "X", targetPrice: 1, direction: "above", createdAt: r["created_at"] as? String, expiresAt: r["expires_at"] as? String)
            #expect(PriceTargets.horizonOf(x) == r["out"] as! Int, "\(r)")
        }
        for r in Self.rows("clause") {
            #expect(PriceTargets.clause(r["direction"] as! String, PriceTargets.jsNum(r["price"])!) == r["out"] as! String)
        }
        for r in Self.rows("horizonLabel") {
            let n = r["n"] is NSNull ? 0 : Int(PriceTargets.jsNum(r["n"])!)
            #expect(PriceTargets.horizonLabel(n) == r["out"] as! String)
        }
        for r in Self.rows("when") {
            let m = Self.num(r["minutes"])
            #expect(PriceTargets.when(m.map { Self.now + $0 * 60000 }, now: Self.now) == r["out"] as! String, "\(m ?? .nan) min")
        }
    }

    @Test("ptFarPct and the distance line match the real JS")
    func distance() {
        for r in Self.rows("distance") {
            let p = PriceTargets.parseFloat(r["price"] as! String), now = Self.num(r["now"])
            let d = PriceTargets.distance(symbol: "X", price: p, now: now)
            #expect(d.lines.joined(separator: "\n") == r["text"] as! String, "\(r["price"]!)")
            let want = Self.num(r["farPct"]), got = PriceTargets.farPct(price: p, now: now)
            #expect((want == nil) == (got == nil) && abs((want ?? 0) - (got ?? 0)) < 1e-9, "\(r["price"]!)")
        }
    }

    @Test("live, stale, unacked and expired match the real JS")
    func lists() {
        let l = Self.v["lists"] as! [String: Any], ts = Self.targets(l["targets"]), seen = l["staleSeen"] as! [String]
        #expect(PriceTargets.live(ts, now: Self.now).map(\.id) == l["live"] as! [String])
        #expect(PriceTargets.live(ts, symbol: "NVDA", now: Self.now).map(\.id) == l["liveNVDA"] as! [String])
        #expect(PriceTargets.unacked(ts).map(\.id) == l["unacked"] as! [String])
        #expect(PriceTargets.stale(ts, seen: seen, now: Self.now).map(\.id) == l["stale"] as! [String])
        #expect(ts.map { PriceTargets.expired($0, now: Self.now) } == l["expired"] as! [Bool])
    }

    @Test("the ladder's rung state matches the real JS")
    func ladder() {
        for r in Self.rows("rung") {
            let stored = r["stored"] as? String, bg = r["wake"] as! Bool
            #expect(PriceTargets.rung(stored: stored).rawValue == r["chosen"] as! String)
            #expect(PriceTargets.effective(stored: stored, background: bg).rawValue == r["effective"] as! String, "\(stored ?? "nil") \(bg)")
            let ok = (r["states"] as! [[String: Any]]).map { $0["ok"] as! Bool }
            #expect(PriceTargets.Rung.allCases.map { PriceTargets.rungState($0, background: bg) == nil } == ok)
        }
    }

    @Test("sweepPass: the order of operations matches the real JS", arguments: rows("sweeps").map { $0["name"] as! String })
    func sweep(_ name: String) async {
        let r = Self.rows("sweeps").first { $0["name"] as? String == name }!
        let ts = Self.targets(r["targets"]), q = Self.quotes(r["quotes"]), fail = r["failIds"] as! [String]
        final class Log: @unchecked Sendable { var quotes: [[String]] = [], marked: [String] = [], notified: [[String]] = [] }
        let log = Log()
        let res = await PriceTargets.sweep(.init(now: Self.now, targets: { ts }, quotes: { log.quotes.append($0); return q },
                                                 markFired: { log.marked.append($0.id); return !fail.contains($0.id) },
                                                 notify: { log.notified.append($0.map(\.id)) }))
        let out = r["out"] as! [String: Any], calls = r["calls"] as! [String: Any]
        #expect(res.checked.sorted() == (out["checked"] as! [String]).sorted())
        #expect(res.hits == Self.hits(out["hits"]))
        #expect((res.quotes == nil) == (out["quotesNull"] as! Bool))
        #expect(log.quotes == calls["quotes"] as! [[String]])
        #expect(log.marked == calls["marked"] as! [String])
        #expect(log.notified == calls["notified"] as! [[String]])
    }

    @Test("notifyCrossings: one notification, its title and body match the real JS")
    func notification() {
        for r in Self.rows("notify") where r["alertsOff"] == nil {
            let want = (r["out"] as! [[String: Any]]).first!
            let got = PriceTargets.notification(Self.hits(r["hits"]))!
            #expect(got.title == want["title"] as! String)
            #expect(got.body == want["body"] as! String)
        }
        #expect(PriceTargets.notification([]) == nil)
    }

    @Test("ptSave and openTargetEditor match the real JS", arguments: rows("saves").map { $0["name"] as! String })
    func save(_ name: String) throws {
        let r = Self.rows("saves").first { $0["name"] as? String == name }!
        let state = r["state"] as! [String: Any], all = Self.targets(state["PTARG"])
        let sym = r["sym"] as! String, id = r["id"] as? String
        let now = Self.priceNow(state)(sym)
        // the editor's starting state
        let opened = r["opened"] as! [String: Any]
        var d = PriceTargets.draft(symbol: sym, existing: all.first { $0.id == id }, now: now)
        #expect(d.price == opened["price"] as! String)
        #expect(d.direction == opened["dir"] as! String)
        #expect(d.days == opened["days"] as! Int)
        #expect(d.symbol == opened["sym"] as! String)
        // the user's edits, then the save
        let edit = r["edit"] as! [String: Any]
        if let p = edit["price"] as? String { d.price = p }
        if let p = edit["dir"] as? String { d.direction = p }
        if let p = edit["days"] as? Int { d.days = p }
        if let p = edit["note"] as? String { d.note = p }
        let out = r["out"] as! [String: Any]
        let check = PriceTargets.check(d, all: all, now: now)
        if name == "price comma junk" {
            // native fix: "95,5" is 95.5 (the decimal key on a European phone), the web's parseFloat says 95
            #expect(check == .ok(price: 95.5, days: 90)); return
        }
        switch check {
        case .error(let m): #expect(m == out["err"] as! String); #expect(out["saved"] as! Bool == false)
        case .flip: #expect(out["flip"] as! Bool)
        case .ok(let price, let days):
            #expect(out["saved"] as! Bool)
            let row = out["row"] as! [String: Any]
            let base = try Self.db(["price_targets": state["PTARG"] ?? []])
            let nowDate = Date(timeIntervalSince1970: Self.now / 1000)
            let w = try base.savingTarget(d, price: price, days: days, now: nowDate)
            let stored = JadeDB.table(w.db.rawObject, "price_targets").first { $0["id"] as? String == w.id }!
            for k in ["symbol", "direction", "note", "expires_at"] { #expect(stored[k] as? String == row[k] as? String, "\(k)") }
            #expect(Self.num(stored["target_price"]) == Self.num(row["target_price"]))
            #expect(PriceTargets.savedText(d.symbol, price) == out["toast"] as! String)
            // native fix: an edit moves created_at with the new end, so the horizon reads back as picked
            if id != nil { #expect(PriceTargets.horizonOf(w.db.priceTargets.first { $0.id == id }!) == days) }
        }
    }

    @Test("ptMarker matches the real JS", arguments: rows("markers").map { $0["name"] as! String })
    func marker(_ name: String) {
        let r = Self.rows("markers").first { $0["name"] as? String == name }!
        let state = r["state"] as! [String: Any], sym = r["sym"] as! String
        let checked = (r["checked"] as! [String]).contains(sym.uppercased()) ? Self.now - 180_000 : nil
        let m = PriceTargets.marker(sym, all: Self.targets(state["PTARG"]), market: r["market"] as! Bool,
                                    priceNow: Self.priceNow(state)(sym), checkedAt: checked, now: Self.now)
        #expect((m?.kind.rawValue ?? "none") == r["kind"] as! String)
        #expect((m?.text ?? "") == r["text"] as! String)
    }

    @Test("the crossing card, the stale card and the sheet's target rows match the real JS", arguments: rows("cards").map { $0["name"] as! String })
    func cards(_ name: String) {
        let r = Self.rows("cards").first { $0["name"] as? String == name }!
        let state = r["state"] as! [String: Any], all = Self.targets(state["PTARG"]), market = r["market"] as! Bool
        let scope = r["scope"] as? [String], pn = Self.priceNow(state), own = Self.owned(state)
        let cross = PriceTargets.crossingCards(all, scope: scope, owned: own, priceNow: pn, now: Self.now).map { c in
            ([c.title, c.parts[0], "· " + c.parts.dropFirst().joined(separator: " · ")] + (c.note.isEmpty ? [] : [c.note]) + ["✕", "What moved it?"])
                .joined(separator: "\n")
        }
        #expect(cross == r["crossing"] as! [String])
        let stale = PriceTargets.staleCards(all, seen: r["staleSeen"] as! [String], scope: scope, owned: own, market: market, priceNow: pn, now: Self.now).map { c in
            ([c.title, c.body] + (c.note.isEmpty ? [] : [c.note]) + ["✕", "Let it go", c.keepLabel]).joined(separator: "\n")
        }
        #expect(stale == r["stale"] as! [String])
        guard let sym = r["detailSym"] as? String else { return }
        let checked = (r["checked"] as! [String]).contains(sym) ? Self.now - 7_200_000 : nil
        let text: String
        switch PriceTargets.detail(sym, all: all, market: market, priceNow: pn(sym), checkedAt: checked, now: Self.now) {
        case .none: text = ""
        case .paused(let rows):
            text = "Watching for\n" + rows.map(\.title).joined(separator: "\n") + " Watching is paused. Price alerts need live prices, which are part of Max — your targets are kept exactly as you left them and start being checked again the moment it is back."
        case .empty(let hint):
            text = (hint ? "No alert on this one. Set a price and Jade tells you when it gets there, so you do not have to keep looking. " : "") + "Alert me at a price"
        case .live(let rows, let canAdd):
            text = (["Watching for"] + rows.flatMap { [$0.title] + ($0.sub.isEmpty ? [] : [$0.sub]) } + (canAdd ? ["Add a second alert"] : [])).joined(separator: "\n")
        }
        #expect(text == r["detail"] as! String)
    }

    @Test("ptRenew, the cleanup toast and the roll-up's state lines match the real JS")
    func writes() throws {
        let rn = Self.v["renew"] as! [String: Any], before = rn["before"] as! [String: Any], patch = rn["patch"] as! [String: Any]
        let db = try Self.db(["price_targets": [["id": "r1", "symbol": "NVDA", "target_price": 90, "direction": "below",
                                                    "created_at": before["created_at"]!, "expires_at": before["expires_at"]!]]])
        let r = try #require(try db.renewingTarget("r1", now: Date(timeIntervalSince1970: Self.now / 1000)))
        let row = JadeDB.table(r.db.rawObject, "price_targets")[0]
        #expect(row["expires_at"] as? String == patch["expires_at"] as? String)
        #expect(row["created_at"] as? String == patch["created_at"] as? String)
        #expect(PriceTargets.renewedText("NVDA", days: r.days) == rn["toast"] as! String)

        let cl = Self.v["cleanup"] as! [String: Any]
        #expect(PriceTargets.cleanedText(cl["removed"] as! Int, symbol: "GONE") == cl["toast"] as! String)
        #expect(PriceTargets.cleanedText(1, symbol: "gone") == cl["toastOne"] as! String)

        // the roll-up lists every target newest-created first, each with its state line
        let ts = Self.targets((Self.v["lists"] as! [String: Any])["targets"])
        let lines = ts.enumerated().sorted { a, b in (a.element.createdAt ?? "") != (b.element.createdAt ?? "") ? (a.element.createdAt ?? "") > (b.element.createdAt ?? "") : a.offset < b.offset }
            .map { "\($0.element.key) · \(PriceTargets.dirLabel($0.element.direction)) $\(JSNumber.toFixed($0.element.targetPrice!, 2)) \(PriceTargets.stateLine($0.element, now: Self.now))" }
        let roll = (Self.v["rollup"] as! String).split(separator: "\n").map(String.init)
        #expect(Array(roll.suffix(lines.count)) == lines)
    }

    @Test("marking fired, acking and removing write only the rows asked for")
    func store() throws {
        let db = try Self.db(["price_targets": [["id": "a", "symbol": "AAPL", "target_price": 200, "direction": "above"],
                                                   ["id": "b", "symbol": "MSFT", "target_price": 300, "direction": "below"]]])
        let hit = PriceTargets.Hit(id: "a", symbol: "AAPL", direction: "above", target: 200, price: 201.5, at: Self.now)
        let f = try db.markingFired([hit, .init(id: "zz", symbol: "X", direction: "above", target: 1, price: 2, at: Self.now)])
        #expect(f.ids == ["a"])
        #expect(f.db.priceTargets.map(\.firedAt) == [Self.v["now"] as? String, nil])
        #expect(f.db.priceTargets[0].firedPrice == 201.5)
        // a fired target leaves the live list and the next sweep: it cannot fire twice
        #expect(PriceTargets.evaluate(f.db.priceTargets, quotes: ["AAPL": 210, "MSFT": 100], now: Self.now).map(\.id) == ["b"])
        let a = try f.db.ackingTarget("a")
        #expect(PriceTargets.unacked(a.priceTargets).isEmpty)
        #expect(try a.removingTarget("b").priceTargets.map(\.id) == ["a"])
    }

    @Test("the per-device facts: checked per symbol, rung clamped, stale list capped at 50")
    func prefs() {
        let d = UserDefaults(suiteName: "pt-tests-\(UUID().uuidString)")!
        let p = PriceTargetPrefs(d)
        #expect(p.alertsOn && p.storedRung == nil && !p.ladderSeen && p.checkedAt("AAPL") == nil)
        p.setChecked(["aapl", "MSFT"], at: 42)
        #expect(p.checkedAt("AAPL") == 42 && p.checkedAt("msft") == 42 && p.checkedAt("NVDA") == nil)
        p.storedRung = "C"; #expect(p.storedRung == "C")   // stored as picked; `effective` is what runs
        p.storedRung = "Z"; #expect(p.storedRung == "A")
        for i in 0..<60 { p.dismissStale("t\(i)") }
        p.dismissStale("t59")
        #expect(p.staleSeen.count == 50 && p.staleSeen.first == "t10" && p.staleSeen.last == "t59")
    }

    @Test("parsePrice: parseFloat, plus one comma as the decimal point")
    func parse() {
        #expect(PriceTargets.parseFloat("95abc") == 95 && PriceTargets.parseFloat("1e2") == 100 && PriceTargets.parseFloat(" .5") == 0.5)
        #expect(PriceTargets.parseFloat("abc") == nil && PriceTargets.parseFloat("") == nil)
        #expect(PriceTargets.parsePrice("95,5") == 95.5 && PriceTargets.parsePrice("1.095,50") == 1.095 && PriceTargets.parsePrice("95.25") == 95.25)
    }
}
