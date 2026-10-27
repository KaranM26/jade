import Testing
import Foundation
@testable import JadeCore

// G5. No web JS computes the replacement cards (the retired Pulse only printed the model's
// sentences), so these are the rules from the 2026-09-06 decision, written down as cases.

struct PulseTests {
    static func h(_ s: String, _ q: Double, _ p: Double) -> Holding { Holding(id: s + "\(q)", symbol: s, qty: q, buyPrice: p, currentPrice: p) }
    static let etf = Portfolio.Fundamentals(type: "etf"), stock = Portfolio.Fundamentals(type: "equity", sector: "Technology")

    @Test("shares are by value, largest first, a repeated symbol is one share, worthless rows drop")
    func shares() throws {
        let c = try #require(Pulse.concentration([Self.h("aapl", 5, 200), Self.h("VWCE", 10, 100), Self.h("AAPL", 5, 200),
                                                  Self.h("ZERO", 3, 0), Self.h("NEG", -1, 50)]))
        #expect(c.shares.map(\.symbol) == ["AAPL", "VWCE"])
        #expect(c.total == 3000)
        #expect(abs(c.top.pct - 200.0 / 3) < 1e-9)
        #expect(c.band == .high && c.top3 == nil)
        #expect(Pulse.concentration([]) == nil && Pulse.concentration([Self.h("X", 1, 0)]) == nil)
    }

    @Test("bands: one, half or more, a quarter or more, under a quarter; ties keep order")
    func bands() throws {
        #expect(try #require(Pulse.concentration([Self.h("A", 1, 10)])).band == .one)
        #expect(try #require(Pulse.concentration([Self.h("A", 1, 50), Self.h("B", 1, 50)])).band == .high)
        let m = try #require(Pulse.concentration([Self.h("A", 1, 25), Self.h("B", 1, 25), Self.h("C", 1, 25), Self.h("D", 1, 25)]))
        #expect(m.band == .moderate && m.shares.map(\.symbol) == ["A", "B", "C", "D"] && m.top3 == 75)
        let s = try #require(Pulse.concentration((0..<5).map { Self.h("S\($0)", 1, 20 + Double($0) * 0.0001) }))
        #expect(s.band == .spread && s.top.symbol == "S4")
        #expect(try #require(Pulse.concentration([Self.h("A", 1, 50), Self.h("B", 1, 30), Self.h("C", 1, 20)])).top3 == nil)   // always 100%
    }

    @Test("the single-company part shows only when every kind is known")
    func singles() throws {
        let hs = [Self.h("AAPL", 1, 30), Self.h("VWCE", 1, 70)]
        #expect(try #require(Pulse.concentration(hs)).singlePct == nil)
        #expect(try #require(Pulse.concentration(hs, fund: ["AAPL": Self.stock])).singlePct == nil)
        let c = try #require(Pulse.concentration(hs, fund: ["AAPL": Self.stock, "VWCE": Self.etf]))
        #expect(c.singlePct == 30)
        #expect(PulseCopy.concentrationHeadline(c) == "VWCE is 70% of your portfolio.")
        #expect(PulseCopy.concentrationBody(c) == "VWCE is a fund, so that share is itself spread across many companies. Single companies are 30%, funds the other 70%.")
    }

    @Test("concentration sentences for each band")
    func concentrationCopy() throws {
        let one = try #require(Pulse.concentration([Self.h("AAPL", 2, 100)], fund: ["AAPL": Self.stock]))
        #expect(PulseCopy.concentrationHeadline(one) == "All of it is in AAPL.")
        #expect(PulseCopy.concentrationBody(one) == "It is one company, so its own news moves the whole number.")
        #expect(PulseCopy.concentrationBody(try #require(Pulse.concentration([Self.h("X", 1, 1)]))) == "However that one does is how your portfolio does.")
        let hi = try #require(Pulse.concentration([Self.h("A", 1, 60), Self.h("B", 1, 40)]))
        #expect(PulseCopy.concentrationBody(hi) == "When one holding is half or more, how it does is most of how your portfolio does.")
        let mid = try #require(Pulse.concentration([Self.h("A", 1, 40), Self.h("B", 1, 30), Self.h("C", 1, 20), Self.h("D", 1, 10)]))
        #expect(PulseCopy.concentrationBody(mid) == "Your top three are 90%. No single holding is more than half, but the largest still moves the total noticeably.")
        let sp = try #require(Pulse.concentration((0..<5).map { Self.h("S\($0)", 1, 20) }))
        #expect(PulseCopy.concentrationBody(sp) == "Your top three are 60%. No single holding is more than a quarter, so no one of them decides the total.")
        // never a word of advice
        for c in [one, hi, mid, sp] {
            let t = (PulseCopy.concentrationHeadline(c) + PulseCopy.concentrationBody(c)).lowercased()
            for w in ["buy", "sell", "should", "rebalance", "recommend"] { #expect(!t.contains(w), "\(w) in \(t)") }
        }
    }

    @Test("listing currency: market data wins, then the ticker's venue, a bare ticker or share class is USD")
    func listing() {
        #expect(Pulse.listing("SAP.DE", fund: nil) == ("EUR", .ticker))
        #expect(Pulse.listing("vusa.l", fund: nil) == ("GBP", .ticker))
        #expect(Pulse.listing("NESN.SW", fund: nil) == ("CHF", .ticker))
        #expect(Pulse.listing("AAPL", fund: nil) == ("USD", .ticker))
        #expect(Pulse.listing("BRK.B", fund: nil) == ("USD", .ticker))
        var f = Portfolio.Fundamentals(type: "equity"); f.currency = "EUR"; f.listedCurrency = "usd"
        #expect(Pulse.listing("SAP.DE", fund: f) == ("USD", .market))
        f.listedCurrency = nil
        #expect(Pulse.listing("AAPL", fund: f) == ("EUR", .market))
        #expect(Pulse.listing("CSPX.L", fund: Self.etf) == ("GBP", .ticker))   // a record without a currency says nothing
    }

    @Test("base currency from the profile")
    func base() {
        #expect(Pulse.baseCode(nil) == "EUR" && Pulse.baseCode("€") == "EUR" && Pulse.baseCode("gbp") == "GBP" && Pulse.baseCode("$") == "USD")
    }

    @Test("currency split by value with the foreign part and how many were guessed")
    func split() throws {
        var usd = Portfolio.Fundamentals(type: "etf"); usd.listedCurrency = "USD"
        let hs = [Self.h("AAPL", 1, 300), Self.h("VWCE.DE", 1, 500), Self.h("CSPX.L", 1, 200), Self.h("MSFT", 1, 0)]
        let c = try #require(Pulse.currencies(hs, base: "EUR", fund: ["CSPX.L": usd]))
        // native diverges since 2026-10-27: the weights are in the BASE currency (static table: USD 0.92 EUR), so
        // AAPL 300 USD = 276 and CSPX.L 200 USD = 184 against VWCE.DE 500 EUR: USD is 460 of 960, no longer half
        #expect(c.slices.map(\.code) == ["EUR", "USD"])
        #expect(c.slices[1].symbols == ["AAPL", "CSPX.L"] && abs(c.slices[1].pct - 460.0 / 960 * 100) < 1e-9)
        #expect(abs(c.foreignPct - 460.0 / 960 * 100) < 1e-9 && c.guessed == 2)
        #expect(PulseCopy.currencyHeadline(c) == "48% is listed in currencies other than EUR, the one you spend in.")
        #expect(PulseCopy.currencyBody(c) != nil)
        #expect(PulseCopy.currencyFootnote(c) == "Read from the ticker’s exchange for 2 holdings; a ticker with no exchange counts as US-listed.")
        #expect(Pulse.currencies([Self.h("X", 1, 0)], base: "EUR") == nil)
    }

    @Test("currency sentences when nothing or everything is foreign")
    func currencyCopy() throws {
        let home = try #require(Pulse.currencies([Self.h("SAP.DE", 1, 100), Self.h("ASML.AS", 1, 100)], base: "EUR"))
        #expect(home.foreignPct == 0 && PulseCopy.currencyHeadline(home) == "All of it is listed in EUR, the currency you spend in.")
        #expect(PulseCopy.currencyBody(home) == nil)
        let away = try #require(Pulse.currencies([Self.h("AAPL", 1, 100)], base: "EUR"))
        #expect(PulseCopy.currencyHeadline(away) == "All of it is listed in USD; you spend in EUR.")
        #expect(PulseCopy.currencyFootnote(away) == "Read from the ticker’s exchange for 1 holding; a ticker with no exchange counts as US-listed.")
        var f = Portfolio.Fundamentals(type: "equity"); f.currency = "USD"
        #expect(PulseCopy.currencyFootnote(try #require(Pulse.currencies([Self.h("AAPL", 1, 100)], base: "EUR", fund: ["AAPL": f]))) == nil)
    }
}
