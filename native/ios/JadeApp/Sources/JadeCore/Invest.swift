import Foundation

/// Native since 2026-10-27 (the web prices every holding in "$"): each holding and target is shown
/// in its LISTING currency, and every total is converted into the user's BASE currency.
public enum Invest {
    /// A currency code and whether it was only inferred (read from the ticker's exchange, or a US default).
    public typealias Cur = (code: String, guessed: Bool)
    public static let usd: Cur = ("USD", false)
    /// What follows a guessed code: "120.00 USD?". One place to change it.
    public static let guessMark = "?"

    static func code(_ s: String?) -> String? {
        guard let c = s?.trimmingCharacters(in: .whitespaces).uppercased(), c.count == 3, c.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        return c
    }

    /// The currency a symbol's price is in. In order: the quote's; the market record's listing
    /// currency; `stored` (the caller passes it ONLY when the row is marked `currency_src: "listing"`,
    /// since older rows kept the profile currency); the exchange suffix; then `legacy`, an unmarked row's stored
    /// currency (the profile's at creation: right for a bare "VWCE" in an EUR book, so old books keep their
    /// numbers); else USD. The last three are guesses.
    public static func currency(symbol: String, fund: Portfolio.Fundamentals?, quote: Quote?, stored: String?, legacy: String? = nil) -> Cur {
        if let c = code(quote?.currency) { return (c, false) }
        if let f = fund, let c = code(f.listedCurrency ?? f.currency) { return (c, false) }
        if let c = code(stored) { return (c, false) }
        let s = symbol.uppercased()
        if let dot = s.lastIndex(of: "."), let c = Pulse.venueCurrency[String(s[s.index(after: dot)...])] { return (c, true) }
        if let c = code(legacy) { return (c, true) }
        return ("USD", true)
    }
    /// A holding's: its own marker is trusted, nothing else it stores is.
    public static func currency(for h: Holding, fund: Portfolio.Fundamentals?, quote: Quote?) -> Cur {
        currency(symbol: h.symbol, fund: fund, quote: quote, stored: h.listingCurrency, legacy: h.listingCurrency == nil ? h.currency : nil)
    }
    /// The code to write to a row (`currency` + `currency_src: "listing"`): only one learned from a
    /// quote or the market record, never a guess.
    public static func learned(symbol: String, fund: Portfolio.Fundamentals?, quote: Quote?) -> String? {
        let c = currency(symbol: symbol, fund: fund, quote: quote, stored: nil)
        return c.guessed ? nil : c.code
    }

    /// Holdings whose row should now be marked `currency_src: "listing"`: not marked yet, and the market
    /// record (or a quote) names the listing currency. A guess is never written. id → code; empty when nothing changed.
    public static func backfill(holdings: [Holding], fund: [String: Portfolio.Fundamentals], quotes: [String: Quote] = [:]) -> [String: String] {
        var out: [String: String] = [:]
        for h in holdings where h.currencySrc != "listing" {
            if let c = learned(symbol: h.symbol, fund: fund[h.key], quote: quotes[h.key]) { out[h.id] = c }
        }
        return out
    }

    /// London lines can arrive in pence ("GBp", "GBX", "GBx"): the same listing in pounds is GBP, 100 pence each.
    static func isPence(_ c: String?) -> Bool { c == "GBp" || c == "GBX" || c == "GBx" }
    /// A provider currency with pence mapped to "GBP".
    static func pounds(_ c: String?) -> String? { isPence(c) ? "GBP" : c }
    /// A pence listing's history, in pounds (the market record said GBp; its closes come from the same feed).
    public static func pounds(_ s: [Portfolio.Close]) -> [Portfolio.Close] { s.map { Portfolio.Close(d: $0.d, c: $0.c / 100) } }

    // MARK: Formatting

    /// Symbols the app's table gives to more than one code ("$" = USD/CAD/AUD, "kr " = SEK/DKK/NOK/ISK), built from the table itself.
    static let sharedSymbols: Set<String> = {
        var n: [String: Int] = [:]
        for s in AskContext.currencySymbols.values { n[s, default: 0] += 1 }
        return Set(n.filter { $0.value > 1 }.keys)
    }()
    /// True when `c` is not the user's base and its symbol is shared: "$" could be USD, CAD or AUD, so it is shown as the code.
    /// `base` nil (the caller does not know it) never triggers this.
    public static func ambiguous(_ c: Cur, base: String?) -> Bool {
        guard let base, c.code != Pulse.baseCode(base) else { return false }
        return sharedSymbols.contains(AskContext.currencySymbol(c.code))
    }

    /// "€95.00", "CHF 95.00", for a guess "95.00 USD?", and for a shared symbol away from the base "120.00 CAD".
    /// The symbols are the app's own (`AskContext.currencySymbol`).
    public static func money(_ v: Double, _ c: Cur, digits: Int = 2, base: String? = nil) -> String {
        c.guessed || ambiguous(c, base: base) ? Money.text(v, "", digits: digits) + " \(label(c))" : Money.text(v, AskContext.currencySymbol(c.code), digits: digits)
    }
    /// No price known: "€—", or "— USD?" for a guess.
    public static func blank(_ c: Cur, base: String? = nil) -> String { c.guessed || ambiguous(c, base: base) ? "— \(label(c))" : AskContext.currencySymbol(c.code) + "—" }
    /// "+€121.50" / "−€393.00": the sign goes before the currency.
    public static func signed(_ v: Double, _ c: Cur, digits: Int = 2, base: String? = nil) -> String {
        let s = JSNumber.toFixed(abs(v), digits), sign = v >= 0 ? "+" : "−"
        return c.guessed || ambiguous(c, base: base) ? "\(sign)\(s) \(label(c))" : sign + AskContext.currencySymbol(c.code) + s
    }
    /// For a chart axis: the symbol and the number; a guess or a shared symbol is a bare number (the header names the code).
    public static func axis(_ v: Double, _ c: Cur, base: String? = nil) -> String {
        c.guessed || ambiguous(c, base: base) ? JSNumber.string(v) : AskContext.currencySymbol(c.code) + JSNumber.string(v)
    }
    /// A field label's currency: "EUR", or "USD?" for a guess.
    public static func label(_ c: Cur) -> String { c.code + (c.guessed ? guessMark : "") }

    // MARK: Totals in the base currency

    /// Everything a total needs: the base, the rates (the live ECB map if the app holds one, else
    /// the static table) and what is known about each listing.
    public struct Ctx: Sendable {
        public let base: String
        public var live: [String: Double]?
        public var fund: [String: Portfolio.Fundamentals]
        public var quotes: [String: Quote]
        public init(base profileCurrency: String?, live: [String: Double]? = nil, fund: [String: Portfolio.Fundamentals] = [:], quotes: [String: Quote] = [:]) {
            base = Pulse.baseCode(profileCurrency); self.live = live; self.fund = fund; self.quotes = quotes
        }
        public func cur(_ h: Holding) -> Cur { Invest.currency(for: h, fund: fund[h.key], quote: quotes[h.key]) }
        /// `amt` (in the holding's listing currency) in the base; nil when a rate is missing.
        public func convert(_ amt: Double, _ h: Holding) -> Double? { FX.convert(amt, from: cur(h).code, to: base, live: live) }
        public var baseCur: Cur { (base, false) }
    }

    public struct BaseTotals: Sendable, Equatable {
        public let val, cost: Double
        public var pl: Double { val - cost }
        public var plp: Double { cost > 0 ? pl / cost * 100 : 0 }
        /// Holdings with no rate to the base, and the codes they are in (sorted): left out of every figure.
        public let excluded: Int
        public let excludedCodes: [String]
        /// True when any holding's listing currency is not the base: the P/L then excludes currency moves.
        public let mixed: Bool
    }
    public static func totals(_ hs: [Holding], _ x: Ctx) -> BaseTotals {
        var val = 0.0, cost = 0.0, ex = 0, codes = Set<String>(), mixed = false
        for h in hs {
            let c = x.cur(h), k = Portfolio.calc(h)
            if c.code != x.base { mixed = true }
            guard let v = x.convert(k.val, h), let b = x.convert(k.cost, h) else { ex += 1; codes.insert(c.code); continue }
            val += v; cost += b
        }
        return BaseTotals(val: val, cost: cost, excluded: ex, excludedCodes: codes.sorted(), mixed: mixed)
    }

    /// "2 holdings not included: no rate for ARS." — nil when none were left out.
    public static func excludedLine(_ t: BaseTotals) -> String? {
        guard t.excluded > 0 else { return nil }
        let codes = t.excludedCodes.joined(separator: ", ")
        return t.excluded == 1 ? String(localized: "1 holding not included: no rate for \(codes).")
                               : String(localized: "\(t.excluded) holdings not included: no rate for \(codes).")
    }
    /// Under the P/L when something is listed in another currency.
    public static func mixedFootnote(_ t: BaseTotals, base: String) -> String? {
        t.mixed ? String(localized: "In \(base) at today’s rate; currency moves since you bought are not included.") : nil
    }
}
