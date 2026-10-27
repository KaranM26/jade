import Testing
import Foundation
@testable import JadeCore

// G3. The vectors are the real JS (gen_portfolio_vectors.mjs, run in UTC): each holding's
// figures and dates, the sector split, value over time, the return bars and the spark colour.

struct PortfolioTests {
    static var raw: [String: Any] {
        let url = Bundle.module.url(forResource: "portfolio_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static var names: [String] { (raw["scenarios"] as! [[String: Any]]).map { $0["name"] as! String } }
    static func db(_ holdings: [[String: Any]]) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 0, "cycle_day": 1, "currency": "EUR"]], "transactions": [], "holdings": holdings]))
    }
    static func close(_ a: Double?, _ b: Any?) -> Bool {
        guard let a else { return b == nil || b is NSNull }
        guard let b = b as? Double else { return false }
        return abs(a - b) < 1e-9 * max(1, abs(b))
    }

    @Test("heldLabel matches the web for every boundary")
    func held() {
        for c in Self.raw["held"] as! [[String: Any]] {
            #expect(Portfolio.heldLabel(c["d"] as? Int) == c["label"] as! String, "\(c)")
        }
        #expect(Portfolio.heldLabel(nil) == "")
    }

    @Test("every scenario matches the real JS", arguments: names)
    func vectors(_ name: String) throws {
        let s = (Self.raw["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let today = CalendarDay(iso: s["today"] as! String)!
        let hs = try Self.db(s["holdings"] as! [[String: Any]]).holdings
        // holdings
        for (h, w) in zip(hs, e["holdings"] as! [[String: Any]]) {
            let c = Portfolio.calc(h), wc = w["calc"] as! [String: Double]
            #expect(Self.close(c.val, wc["val"]) && Self.close(c.cost, wc["cost"]) && Self.close(c.pl, wc["pl"]) && Self.close(c.plp, wc["plp"]), "\(h.symbol)")
            #expect(Portfolio.buyDate(h) == w["buyDate"] as? String && Portfolio.confirmed(h) == w["confirmed"] as! Bool, "\(h.symbol)")
            #expect(Portfolio.daysHeld(h, today: today) == w["days"] as? Int, "\(h.symbol)")
            #expect(Portfolio.heldLabel(Portfolio.daysHeld(h, today: today)) == w["held"] as! String)
            #expect(Self.close(Portfolio.cagr(h, today: today), w["cagr"]), "\(h.symbol) cagr")
            let since = Portfolio.since(h.symbol, in: hs, today: today)
            if let ws = w["since"] as? [String: Any] {
                #expect(since?.basis == ws["basis"] as? String && since?.month == ws["month"] as? String
                        && since?.monthsHeld == ws["months_held"] as? Int && since?.pct == ws["pct"] as? Double, "\(h.symbol)")
            } else { #expect(since == nil, "\(h.symbol)") }
        }
        // sectors, by value and by count
        var fund: [String: Portfolio.Fundamentals] = [:]
        for (k, v) in s["fund"] as? [String: Any] ?? [:] { fund[k] = Portfolio.Fundamentals(json: v) }
        func check(_ sp: Portfolio.Split, _ w: [String: Any]) {
            #expect(sp.n == w["n"] as! Int && sp.classified == w["classified"] as! Int && Self.close(sp.total, w["total"]))
            let wb = w["buckets"] as! [[String: Any]]
            #expect(sp.buckets.count == wb.count)
            for (b, x) in zip(sp.buckets, wb) {
                let slot: String = switch b.slot { case .sector(let i): "--sec-\(i)"; case .etf: "--sec-etf"; case .unclassified: "--sec-nc" }
                #expect(b.label == x["label"] as! String && Self.close(b.value, x["value"]) && Self.close(b.pct, x["pct"]) && slot == x["color"] as! String, "\(b)")
            }
        }
        check(Portfolio.sectorSplit(hs, fund: fund), e["sectors"] as! [String: Any])
        check(Portfolio.sectorSplit(hs.map(\.symbol), fund: fund), e["watchSectors"] as! [String: Any])
        // value over time
        var history: [String: [Portfolio.Close]] = [:]
        for (k, v) in s["series"] as? [String: [[String: Any]]] ?? [:] { history[k] = v.map { .init(d: $0["d"] as! String, c: $0["c"] as! Double) } }
        let ser = Portfolio.series(hs, history: history)
        if let ws = e["series"] as? [String: Any] {
            #expect(ser?.dates == ws["dates"] as? [String])
            #expect(ser.map { zip($0.vals, ws["vals"] as! [Double]).allSatisfy { abs($0 - $1) < 1e-9 } } == true)
        } else { #expect(ser == nil) }
        for (k, v) in e["spark"] as? [String: String] ?? [:] {
            #expect(Portfolio.sparkUp(history[k]) == (v == "--ink-3" ? nil : v == "--pos"), "\(k)")
        }
        // return bars, compared as the web prints them (one decimal)
        let bars = Portfolio.returnBars(hs)
        guard let wb = e["bars"] as? [String: Any] else { #expect(bars == nil); return }
        let b = try #require(bars)
        let rows = wb["rows"] as! [[String: Any]]
        #expect(b.rows.map(\.symbol) == rows.map { $0["sym"] as! String })
        for (r, w) in zip(b.rows, rows) {
            #expect(b.zero == w["zero"] as! Double && JSNumber.toFixed(b.ref, 1) == w["ref"] as! String)
            #expect(JSNumber.toFixed(r.left, 1) == w["left"] as! String && JSNumber.toFixed(r.width, 1) == w["width"] as! String, "\(r)")
            #expect(PortfolioCopy.pct(r.plp) == w["label"] as! String && (r.plp >= 0) == w["pos"] as! Bool)
        }
        #expect(PortfolioCopy.barsRef(b.total) == wb["ref"] as! String)
        // the verdict: the web's sentence when the best is up; a down portfolio gets its own (native fix)
        if b.best.plp >= 0 { #expect(PortfolioCopy.barsVerdict(b) == wb["verdict"] as! String) }
        else { #expect(PortfolioCopy.barsVerdict(b) == "\(b.best.symbol) has held up best at \(PortfolioCopy.pct(b.best.plp)).") }
    }

    @Test("the form: saveHolding's checks and a typed date confirmed")
    func form() throws {
        let today = CalendarDay(iso: "2026-10-23")!
        func d(_ sym: String = "vwce ", qty: String = "10", buy: String = "98,5", cur: String = "", date: String = "2025-01-02", touched: Bool = true) -> Result<Portfolio.Draft, Portfolio.DraftError> {
            Portfolio.draft(symbol: sym, name: " All-World ", qty: qty, buyPrice: buy, currentPrice: cur, buyDate: date, dateTouched: touched, today: today)
        }
        #expect(d("") == .failure(.fill) && d(qty: "0") == .failure(.fill) && d(qty: "x") == .failure(.fill) && d(buy: "") == .failure(.fill))
        #expect(d(date: "2026-10-24") == .failure(.futureDate))
        let ok = try d(cur: "abc").get()
        #expect(ok.symbol == "VWCE" && ok.name == "All-World" && ok.buyPrice == 98.5 && ok.currentPrice == nil)
        #expect(try d(buy: "0").get().buyPrice == 0)   // a free share is a holding
        #expect(try d("abcdefghij").get().symbol == "ABCDEFGH")
        var db = try Self.db([])
        let made = try db.savingHolding(id: nil, ok, currentPrice: 112.3)
        db = made.db
        let h = db.holdings[0]
        #expect(h.symbol == "VWCE" && h.currentPrice == 112.3 && h.buyDate == "2025-01-02" && Portfolio.confirmed(h))
        db = try db.savingHolding(id: made.id, try d(qty: "12").get(), currentPrice: 120).db
        #expect(db.holdings.count == 1 && db.holdings[0].qty == 12 && db.holdings[0].currentPrice == 120)
    }

    @Test("refresh writes only positive quotes; delete takes unfired orphan targets with it")
    func writes() throws {
        var db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 0, "cycle_day": 1]], "transactions": [],
            "holdings": [["id": "a", "symbol": "aapl", "qty": 1, "buy_price": 1, "current_price": 1],
                         ["id": "b", "symbol": "MSFT", "qty": 1, "buy_price": 1, "current_price": 5]],
            "watchlist": [["id": "w", "symbol": "NVDA"]],
            "price_targets": [["id": "t1", "symbol": "AAPL"], ["id": "t2", "symbol": "AAPL", "fired_at": "2026-10-01"],
                              ["id": "t3", "symbol": "msft"], ["id": "t4", "symbol": "NVDA"]]]))
        let r = try db.settingHoldingPrices(["AAPL": 190.5, "MSFT": 0])
        #expect(r.updated == 1 && r.db.holdings.map(\.currentPrice) == [190.5, 5])
        db = r.db
        let del = try db.deletingHoldings(ids: ["a"])
        #expect(del.targetsRemoved == 1 && del.db.holdings.map(\.id) == ["b"])
        let left = JadeDB.table(del.db.rawObject, "price_targets").map { $0["id"] as! String }
        #expect(left == ["t2", "t3", "t4"])   // fired kept, still-held kept, watched kept
    }

    @Test("Ask add_holdings: the web's clamps, refused on Free, undone exactly on Plus")
    func askAction() throws {
        let reply = "```json\n" + #"{"action":"add_holdings","items":[{"symbol":"vwce","name":"Vanguard FTSE All-World","qty":"10","buy_price":98.5},{"symbol":"aapl","qty":2,"buy_price":-3,"current_price":190},{"symbol":"nope"},{"qty":1}]}"# + "\n```"
        guard case .addHoldings(let items)? = AIAction.parse(reply, currency: "€") else { Issue.record("not parsed"); return }
        // no quantity → dropped (the web adds 0.000001 of a share); no symbol → dropped
        #expect(items == [HoldingDraft(symbol: "VWCE", name: "Vanguard FTSE All-World", qty: 10, buyPrice: 98.5, currentPrice: 98.5),
                          HoldingDraft(symbol: "AAPL", name: "", qty: 2, buyPrice: 0, currentPrice: 190)])
        let db = try Self.db([["id": "old", "symbol": "MSFT", "qty": 1, "buy_price": 1, "current_price": 1]])
        let free = try AskActions.apply(.addHoldings(items), question: "add my etf", to: db, tier: "free")
        #expect(free.entry == nil && free.db.holdings.count == 1 && free.note.contains("part of Plus"))
        let plus = try AskActions.addHoldings(items, question: "add my etf", db: db, now: Date(), tier: "plus")
        let entry = try #require(plus.entry)
        #expect(plus.db.holdings.map(\.symbol) == ["MSFT", "VWCE", "AAPL"] && plus.db.enabledModules.contains("portfolio"))
        #expect(plus.note == "✓ Added 2 holdings to your Portfolio tab: VWCE, AAPL. I also switched on the Portfolio tab for you. Find it in the tab bar.")
        #expect(!Portfolio.confirmed(plus.db.holdings[1]) && Portfolio.buyDate(plus.db.holdings[1]) != nil)   // "added", not "bought"
        #expect(AskActions.diffLine(entry.changes[0], cur: "€") == "Portfolio: 2 holdings added")
        let undone = try AskActions.revert(entryID: entry.id, in: plus.db)
        #expect(undone.db.holdings.map(\.id) == ["old"] && !undone.db.enabledModules.contains("portfolio"))
        #expect(undone.note == "Reverted. Those holdings are off your Portfolio tab.")
    }

    @Test("market symbols: trimmed, upper-cased, unique, at most 25")
    func symbols() {
        #expect(MarketAPI.symbols([" aapl", "AAPL", "", "msft "]) == ["AAPL", "MSFT"])
        #expect(MarketAPI.symbols((0..<40).map { "S\($0)" }).count == 25)
        #expect(Portfolio.Fundamentals(json: NSNull()).type == "unknown" && Portfolio.Fundamentals(json: ["sector": "X"]).hasStats)
        #expect(Portfolio.secLabel(" HEALTH CARE ") == "Health Care" && Portfolio.secLabel("sector c & co") == "Sector C & Co")
    }
}
