import Foundation

/// G5 — what replaced Portfolio Pulse. Decided 2026-09-06: the AI report (`analyze-portfolio`,
/// which had to send the holdings off the phone) is retired; its two sections that can be worked
/// out locally become cards in Plus — how concentrated the portfolio is, and which currencies it
/// is listed in against the one the user spends in. Fee drag stays out: holdings carry no TER.
/// No web JS computes these (the web only renders the model's sentences), so the rules live here
/// and in PulseTests. Weights are value (qty × current price), as `sectorSplit` weighs them.
public enum Pulse {
    // MARK: Concentration

    public struct Share: Sendable, Equatable, Identifiable {
        public let symbol: String
        public let value, pct: Double
        /// From `market`: true a fund, false one company, nil not known (Plus has no market data).
        public let fund: Bool?
        public var id: String { symbol }
    }
    public struct Concentration: Sendable, Equatable {
        /// Largest first; a symbol held on two rows is one share.
        public let shares: [Share]
        public let total: Double
        public var top: Share { shares[0] }
        /// The top three together, only from four holdings (with three it is always 100%).
        public var top3: Double? { shares.count >= 4 ? shares.prefix(3).reduce(0) { $0 + $1.pct } : nil }
        /// The part in single companies, only when every holding's kind is known.
        public var singlePct: Double? {
            shares.allSatisfy { $0.fund != nil } ? shares.filter { $0.fund == false }.reduce(0) { $0 + $1.pct } : nil
        }
        public enum Band: Sendable, Equatable { case one, high, moderate, spread }
        /// One holding; the top at half or more; at a quarter or more; under a quarter.
        public var band: Band { shares.count == 1 ? .one : top.pct >= 50 ? .high : top.pct >= 25 ? .moderate : .spread }
    }

    /// Nil with no holding worth anything. A zero or negative value drops the row, as the sector split does.
    /// native since 2026-10-27: with `ctx` each value is converted into the base first, and a holding
    /// with no rate is left out.
    public static func concentration(_ hs: [Holding], fund: [String: Portfolio.Fundamentals] = [:], ctx: Invest.Ctx? = nil) -> Concentration? {
        var vals: [(String, Double)] = []
        for h in hs {
            var v = h.qty * h.currentPrice
            if let ctx { guard let b = ctx.convert(v, h) else { continue }; v = b }
            guard v > 0, v.isFinite else { continue }
            if let i = vals.firstIndex(where: { $0.0 == h.key }) { vals[i].1 += v } else { vals.append((h.key, v)) }
        }
        let total = vals.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return nil }
        let shares = vals.enumerated()
            .sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }
            .map { Share(symbol: $0.element.0, value: $0.element.1, pct: $0.element.1 / total * 100, fund: fund[$0.element.0].map(\.isFundLike)) }
        return Concentration(shares: shares, total: total)
    }

    // MARK: Currency

    /// The app's exchange suffixes (`_shared/venues.ts`) → the currency that venue quotes in.
    /// A bare symbol is US by the same convention, and so is a suffix that is not a venue (BRK.B).
    /// London is GBP here although some of its lines quote in USD; market data, when it has
    /// arrived, says which and wins.
    static let venueCurrency: [String: String] = {
        var m: [String: String] = [:]
        for (c, ss) in ["EUR": "DE F BE DU HM HA MU SG PA AS BR LS MI MC VI HE", "GBP": "L IL", "CHF": "SW", "SEK": "ST",
                        "DKK": "CO", "NOK": "OL", "ISK": "IC", "CAD": "TO V NE CN", "JPY": "T", "HKD": "HK", "CNY": "SS SZ",
                        "AUD": "AX", "NZD": "NZ", "SGD": "SI", "KRW": "KS", "TWD": "TW", "INR": "NS BO", "BRL": "SA",
                        "MXN": "MX", "ARS": "BA"] {
            for s in ss.split(separator: " ") { m[String(s)] = c }
        }
        return m
    }()

    public enum Source: Sendable, Equatable { case market, ticker }
    /// What a symbol is listed in: the market record's listing currency (as `ptIsUS` reads it),
    /// else the ticker's exchange suffix.
    /// Delegates to `Invest.currency`, so what a holding is listed in is decided in one place.
    public static func listing(_ symbol: String, fund: Portfolio.Fundamentals?) -> (code: String, source: Source) {
        let c = Invest.currency(symbol: symbol, fund: fund, quote: nil, stored: nil)
        return (c.code, c.guessed ? .ticker : .market)
    }

    /// The profile's currency as a code; a stored symbol is read back, and nothing means EUR (the app's default).
    public static func baseCode(_ raw: String?) -> String {
        let t = (raw ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        switch t {
        case "€", "": return "EUR"
        case "$": return "USD"
        case "£": return "GBP"
        default: return t
        }
    }

    public struct Slice: Sendable, Equatable, Identifiable {
        public let code: String
        public let value, pct: Double
        public let symbols: [String]
        public var id: String { code }
    }
    public struct Currencies: Sendable, Equatable {
        /// Largest first; ties keep first-seen order.
        public let slices: [Slice]
        public let base: String
        /// The part not in `base`.
        public let foreignPct: Double
        /// How many holdings were read from the ticker rather than market data.
        public let guessed: Int
    }
    /// native since 2026-10-27: a holding's own listing marker and its quote count, and every value is
    /// converted into the base first (`live`, else the static table); a holding with no rate is left out.
    public static func currencies(_ hs: [Holding], base raw: String?, fund: [String: Portfolio.Fundamentals] = [:],
                                  quotes: [String: Quote] = [:], live: [String: Double]? = nil) -> Currencies? {
        let base = baseCode(raw), ctx = Invest.Ctx(base: raw, live: live, fund: fund, quotes: quotes)
        var sl: [(code: String, value: Double, syms: [String])] = [], guessed = Set<String>(), total = 0.0
        for h in hs {
            var v = h.qty * h.currentPrice
            guard v > 0, v.isFinite else { continue }
            let l = ctx.cur(h)
            guard let b = ctx.convert(v, h) else { continue }; v = b
            if l.guessed { guessed.insert(h.key) }
            total += v
            if let i = sl.firstIndex(where: { $0.code == l.code }) {
                sl[i].value += v
                if !sl[i].syms.contains(h.key) { sl[i].syms.append(h.key) }
            } else { sl.append((l.code, v, [h.key])) }
        }
        guard total > 0 else { return nil }
        let slices = sl.enumerated()
            .sorted { $0.element.value != $1.element.value ? $0.element.value > $1.element.value : $0.offset < $1.offset }
            .map { Slice(code: $0.element.code, value: $0.element.value, pct: $0.element.value / total * 100, symbols: $0.element.syms) }
        return Currencies(slices: slices, base: base, foreignPct: slices.filter { $0.code != base }.reduce(0) { $0 + $1.pct }, guessed: guessed.count)
    }
}

/// The cards' sentences. They describe and explain; they never say what to buy, sell or hold.
public enum PulseCopy {
    static func p(_ v: Double) -> String { JSNumber.toFixed(v, 0) + "%" }

    public static func concentrationHeadline(_ c: Pulse.Concentration) -> String {
        c.band == .one ? String(localized: "All of it is in \(c.top.symbol).") : String(localized: "\(c.top.symbol) is \(p(c.top.pct)) of your portfolio.")
    }
    public static func concentrationBody(_ c: Pulse.Concentration) -> String {
        var s: [String] = []
        if let t = c.top3 { s.append(String(localized: "Your top three are \(p(t)).")) }
        switch (c.band, c.top.fund) {
        case (.one, true), (.high, true):
            s.append(String(localized: "\(c.top.symbol) is a fund, so that share is itself spread across many companies."))
        case (.one, false):
            s.append(String(localized: "It is one company, so its own news moves the whole number."))
        case (.high, _):
            s.append(String(localized: "When one holding is half or more, how it does is most of how your portfolio does."))
        case (.moderate, _):
            s.append(String(localized: "No single holding is more than half, but the largest still moves the total noticeably."))
        case (.spread, _):
            s.append(String(localized: "No single holding is more than a quarter, so no one of them decides the total."))
        case (.one, nil):
            s.append(String(localized: "However that one does is how your portfolio does."))
        }
        if let sp = c.singlePct, c.shares.count > 1, sp > 0, sp < 100 {
            s.append(String(localized: "Single companies are \(p(sp)), funds the other \(p(100 - sp))."))
        }
        return s.joined(separator: " ")
    }

    public static func currencyHeadline(_ c: Pulse.Currencies) -> String {
        if c.foreignPct < 0.5 { return String(localized: "All of it is listed in \(c.base), the currency you spend in.") }
        if c.slices.count == 1 { return String(localized: "All of it is listed in \(c.slices[0].code); you spend in \(c.base).") }
        return String(localized: "\(p(c.foreignPct)) is listed in currencies other than \(c.base), the one you spend in.")
    }
    public static func currencyBody(_ c: Pulse.Currencies) -> String? {
        c.foreignPct < 0.5 ? nil
            : String(localized: "When those currencies move against \(c.base), what it is worth to you moves too, even on a day the prices stand still.")
    }
    public static func currencyFootnote(_ c: Pulse.Currencies) -> String? {
        c.guessed == 0 ? nil
            : c.guessed == 1 ? String(localized: "Read from the ticker’s exchange for 1 holding; a ticker with no exchange counts as US-listed.")
                              : String(localized: "Read from the ticker’s exchange for \(c.guessed) holdings; a ticker with no exchange counts as US-listed.")
    }
    public static let footnote = String(localized: "Worked out on your phone from your holdings. Educational, not investment advice.")
}
