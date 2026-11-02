import Testing
import Foundation
@testable import JadeCore

// G4 + G6. The vectors are the real JS (gen_stock_vectors.mjs): fmtBig, sPct, clampDesc,
// statCells (read back from its HTML) and trendShape.

struct StockDetailTests {
    static var v: [String: Any] {
        let url = Bundle.module.url(forResource: "stock_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static func rows(_ k: String) -> [[String: Any]] { v[k] as! [[String: Any]] }
    static func closes(_ a: Any?) -> [Portfolio.Close] {
        (a as! [[String: Any]]).map { Portfolio.Close(d: $0["d"] as! String, c: ($0["c"] as! NSNumber).doubleValue) }
    }

    @Test("fmtBig, sPct and clampDesc match the real JS")
    func formatting() {
        for r in Self.rows("fmtBig") {
            #expect(StockDetail.fmtBig((r["n"] as? NSNumber)?.doubleValue) == r["out"] as? String, "\(r["n"] ?? "nil")")
        }
        for r in Self.rows("sPct") {
            #expect(StockDetail.sPct((r["n"] as! NSNumber).doubleValue, r["d"] as! Int) == r["out"] as! String)
        }
        for r in Self.rows("clampDesc") {
            #expect(StockDetail.clampDesc(r["s"] as! String) == r["out"] as! String)
        }
    }

    @Test("statCells match the real JS", arguments: rows("stats").map { $0["name"] as! String })
    func stats(_ name: String) {
        let r = Self.rows("stats").first { $0["name"] as? String == name }!
        let got = StockDetail.stats(Portfolio.Fundamentals(json: r["f"]), currency: r["cur"] as! String)
        let want = (r["out"] as! [[String: Any]]).map {
            StockDetail.Stat(label: $0["label"] as! String, value: $0["value"] as! String, sub: $0["sub"] as! String, wide: $0["wide"] as! Bool)
        }
        #expect(got == want)
    }

    @Test("trendShape matches the real JS", arguments: rows("trend").map { $0["name"] as! String })
    func trend(_ name: String) throws {
        let r = Self.rows("trend").first { $0["name"] as? String == name }!
        let got = StockDetail.trend(Self.closes(r["s"]))
        guard let o = r["out"], !(o is NSNull) else { #expect(got == nil); return }
        let want = try JSONDecoder().decode(StockDetail.Trend.self, from: JSONSerialization.data(withJSONObject: o))
        #expect(got == want)
    }

    @Test("the read sends a position only for a symbol you hold, and never an amount")
    func payload() throws {
        let s = Self.closes(Self.rows("trend").first { $0["name"] as? String == "two jumps" }!["s"])
        let watch = StockDetail.readPayload(symbol: "aapl", name: "Apple", fund: nil, series: s, news: nil, position: nil, fallbackCurrency: "EUR")
        #expect(watch["position"] is NSNull && watch["news"] is NSNull && watch["fundamentals"] is NSNull)
        #expect(watch["symbol"] as? String == "AAPL" && watch["currency"] as? String == "EUR" && watch["trend"] is [String: Any])
        let held = StockDetail.readPayload(symbol: "AAPL", name: "Apple", fund: .init(type: "equity"), series: s,
                                           news: (0..<10).map { .init(title: "h\($0)", date: "2026-10-0\($0 % 9 + 1)", source: "x") },
                                           position: .init(basis: "bought", month: "2026-03", monthsHeld: 7, pct: 12.3), fallbackCurrency: "EUR")
        let p = try #require(held["position"] as? [String: Any])
        #expect(Set(p.keys) == ["basis", "month", "months_held", "pct"])
        #expect((held["news"] as? [Any])?.count == 8)
        // the same arithmetic as the web: Math.round(chg3 * 10) / 10
        let chg = (s.last!.c / s[0].c - 1) * 100
        #expect(held["change_3mo_pct"] as? Double == ((chg * 10 + 0.5).rounded(.down)) / 10)
        let data = try JSONSerialization.data(withJSONObject: held)   // it must serialise as sent
        #expect(!data.isEmpty)
    }

    @Test("the hero falls back from series to quote to the typed price")
    func hero() {
        let s = [Portfolio.Close(d: "2026-10-01", c: 100), .init(d: "2026-10-02", c: 90), .init(d: "2026-10-03", c: 99)]
        let a = StockDetail.hero(series: s, quote: nil, holding: nil)
        #expect(a.price == 99 && abs(a.dayPct! - 10) < 1e-9 && abs(a.moPct! + 1) < 1e-9 && !a.up)
        let b = StockDetail.hero(series: nil, quote: Quote(price: 5, change: nil, changePct: 1.5, currency: nil, asOf: nil), holding: nil)
        #expect(b.price == 5 && b.dayPct == 1.5 && b.moPct == nil && b.up)
        #expect(StockDetail.hero(series: nil, quote: nil, holding: nil).price == nil)
    }

    @Test("a price is never outside its own 52-week range, and an expired record says how old it is")
    func widenedRange() {
        let f = Portfolio.Fundamentals(json: ["type": "equity", "wk52lo": 234.16, "wk52hi": 344.27, "stale_as_of": "2026-09-11T11:48:48+00:00"])
        #expect(f.staleAsOf == "2026-09-11T11:48:48+00:00")
        let w = f.widened([302.2, 348.98])
        #expect(w.wk52hi == 348.98 && w.wk52lo == 234.16)
        #expect(f.widened([200]).wk52lo == 200 && f.widened([]) == f && Portfolio.Fundamentals(type: "equity").widened([1]).wk52hi == nil)
    }

    @Test("Discover items parse, de-dash and cap pros and cons; the note is the why")
    func discover() {
        let d = DiscoverItem(json: ["symbol": " vuaa ", "name": "S&P 500 — UCITS", "why": "", "category": "Broad US ETF",
                                    "pros": ["a", "b", "c", "d"], "cons": ["x — y"]])!
        #expect(d.symbol == "VUAA" && d.name == "S&P 500, UCITS" && d.pros == ["a", "b", "c"] && d.cons == ["x, y"])
        #expect(d.watchNote == "Broad US ETF")
        #expect(DiscoverItem(json: ["symbol": " "]) == nil)
    }
}
