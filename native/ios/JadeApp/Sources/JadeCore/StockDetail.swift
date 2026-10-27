import Foundation

/// G4 — the stock detail sheet and "Jade's read". Ported from `stockDisplayName`, `fmtBig`, `sPct`,
/// `clampDesc`, `statCells`, `trendShape`, the hero of `renderStockDetail` and the payload of
/// `getStockRead` in web/app.html; checked against stock_vectors.json (`scratchpad/gen_stock_vectors.mjs`).
public enum StockDetail {
    /// The fundamentals row the view styles differently (sector names go through `Portfolio.secLabel`); one constant so the comparison holds in any language.
    public static let sectorLabel = String(localized: "Sector")
    /// `stockDisplayName`: the provider's name, else the holding's, else the watch entry's, else the symbol.
    public static func displayName(_ sym: String, fund: Portfolio.Fundamentals?, holdings: [Holding], watch: [WatchItem]) -> String {
        let k = sym.uppercased()
        if let n = fund?.name, !n.isEmpty { return n }
        if let n = holdings.first(where: { $0.key == k })?.name, !n.isEmpty { return n }
        if let n = watch.first(where: { $0.key == k })?.name, !n.isEmpty { return n }
        return k
    }

    /// `fmtBig`: 2.95T, 412.3B, 870M, else the whole number.
    public static func fmtBig(_ n: Double?) -> String? {
        guard let n, n.isFinite else { return nil }
        let a = abs(n)
        if a >= 1e12 { return JSNumber.toFixed(n / 1e12, 2) + "T" }
        if a >= 1e9 { return JSNumber.toFixed(n / 1e9, 1) + "B" }
        if a >= 1e6 { return JSNumber.toFixed(n / 1e6, 0) + "M" }
        let r = (n + 0.5).rounded(.down)
        return String(Int(r == 0 ? 0 : r))
    }

    /// `sPct`: "+1.23%" / "-4.50%" (the web's own hyphen-minus, as on its sheet).
    public static func sPct(_ n: Double, _ d: Int = 2) -> String { (n >= 0 ? "+" : "") + JSNumber.toFixed(n, d) + "%" }

    /// `clampDesc`: the provider slices descriptions at ~600 characters, often mid-word. End on a
    /// whole sentence where one finishes past 300 characters, else on a whole word and an ellipsis.
    public static func clampDesc(_ raw: String) -> String {
        let s = Array(raw.trimmingCharacters(in: .whitespacesAndNewlines).utf16)
        func str(_ a: ArraySlice<UInt16>) -> String { String(decoding: a, as: UTF16.self) }
        guard s.count > 520 else { return str(s[...]) }
        let cut = s[0..<520]
        func last(_ p: String) -> Int {
            let n = Array(p.utf16)
            var i = cut.count - n.count
            while i >= 0 { if Array(cut[i..<(i + n.count)]) == n { return i }; i -= 1 }
            return -1
        }
        let end = max(last(". "), last("! "), last("? "))
        if end > 300 { return str(cut[0...end]).trimmingCharacters(in: .whitespacesAndNewlines) }
        let sp = last(" ")
        return str(cut[0..<(sp > 0 ? sp : 520)]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    public struct Stat: Sendable, Equatable, Codable {
        public let label, value: String
        public let sub: String
        public let wide: Bool
    }

    /// `statCells(f, cur)`: only the stats the provider published, in the sheet's order.
    public static func stats(_ f: Portfolio.Fundamentals, currency cur: String) -> [Stat] {
        let c = cur.isEmpty ? "" : " " + cur
        var out: [Stat] = []
        func push(_ l: String, _ v: String?, _ sub: String = "", wide: Bool = false) {
            if let v, !v.isEmpty { out.append(Stat(label: l, value: v, sub: sub, wide: wide)) }
        }
        push("EPS", f.eps.map { JSNumber.toFixed($0, 2) + c })
        push(String(localized: "P/E ratio"), f.pe.map { JSNumber.toFixed($0, 1) }, f.peg.map { "PEG " + JSNumber.toFixed($0, 2) } ?? "")
        push(String(localized: "Market cap"), fmtBig(f.marketCap).map { $0 + c })
        push(String(localized: "Dividend yield"), f.divYield.map { JSNumber.toFixed($0 * 100, 2) + "%" })
        push(String(localized: "Profit margin"), f.profitMargin.map { JSNumber.toFixed($0 * 100, 1) + "%" })
        push(String(localized: "Beta"), f.beta.map { JSNumber.toFixed($0, 2) }, f.pb.map { "P/B " + JSNumber.toFixed($0, 1) } ?? "")
        if let lo = f.wk52lo, let hi = f.wk52hi { push(String(localized: "52-week range"), JSNumber.toFixed(lo, 2) + " – " + JSNumber.toFixed(hi, 2)) }
        push(sectorLabel, f.sector, f.industry ?? "", wide: true)
        return out
    }

    /// The sheet's hero: the last close, the day's and the three months' change. With no series,
    /// a live quote, else the price typed on the holding.
    public struct Hero: Sendable, Equatable {
        public let price, dayPct, moPct: Double?
        /// `up` colours the price: the 3-month move when there is one, else the day's.
        public var up: Bool { (moPct ?? dayPct ?? 0) >= 0 }
    }
    public static func hero(series s: [Portfolio.Close]?, quote: Quote?, holding: Holding?) -> Hero {
        if let s, let lastP = s.last {
            let last = lastP.c, prev = s.count > 1 ? s[s.count - 2].c : last, first = s[0].c
            return Hero(price: last, dayPct: prev != 0 ? (last / prev - 1) * 100 : 0, moPct: first != 0 ? (last / first - 1) * 100 : 0)
        }
        if let q = quote { return Hero(price: q.price, dayPct: q.changePct, moPct: nil) }
        if let h = holding { return Hero(price: h.currentPrice, dayPct: nil, moPct: nil) }
        return Hero(price: nil, dayPct: nil, moPct: nil)
    }

    // MARK: trendShape

    /// `trendShape(s)`: the shape of the recent move, from the closes already held — the three
    /// horizons, the sessions that did it, where the price sits in its range, whether it got
    /// choppier and the current streak. Pure arithmetic; nothing extra is fetched.
    public struct Trend: Sendable, Equatable, Codable {
        public struct Window: Sendable, Equatable, Codable { public let from, to: String; public let sessions: Int }
        public struct Jump: Sendable, Equatable, Codable { public let date: String; public let pct: Double? }
        public struct Range: Sendable, Equatable, Codable {
            public let high, low: Double?
            public let positionPct: Double?
            enum CodingKeys: String, CodingKey { case high, low, positionPct = "position_pct" }
        }
        public let window: Window
        public let change1wPct, change1wAbs, change1mPct, change1mAbs, change3mPct, change3mAbs: Double?
        public let biggestDailyMoves: [Jump]
        public let range3m: Range
        public let dailyVolRecentPct, dailyVolPriorPct: Double?
        public let streakSessions: Int
        enum CodingKeys: String, CodingKey {
            case window, change1wPct = "change_1w_pct", change1wAbs = "change_1w_abs", change1mPct = "change_1m_pct",
                 change1mAbs = "change_1m_abs", change3mPct = "change_3m_pct", change3mAbs = "change_3m_abs",
                 biggestDailyMoves = "biggest_daily_moves", range3m = "range_3m",
                 dailyVolRecentPct = "daily_vol_recent_pct", dailyVolPriorPct = "daily_vol_prior_pct", streakSessions = "streak_sessions"
        }
    }

    public static func trend(_ s: [Portfolio.Close]?) -> Trend? {
        guard let s, s.count >= 6 else { return nil }
        let last = s[s.count - 1].c
        func back(_ n: Int) -> Double { s[max(0, s.count - 1 - n)].c }
        func pct(_ a: Double, _ b: Double) -> Double? { b != 0 ? (a / b - 1) * 100 : nil }
        func r(_ v: Double?) -> Double? { guard let v, v.isFinite else { return nil }; return (v * 10 + 0.5).rounded(.down) / 10 }
        var rets: [Double] = []
        for i in 1..<s.count { if let d = pct(s[i].c, s[i - 1].c) { rets.append(d) } }
        func sd(_ a: [Double]) -> Double? {
            guard a.count >= 2 else { return nil }
            let m = a.reduce(0, +) / Double(a.count)
            return (a.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(a.count)).squareRoot()
        }
        // a session counts only if it is at least 1.5% and twice the typical daily swing, so
        // "no single session did it" can be the honest answer
        let typical = sd(rets) ?? 0, floor = max(1.5, typical * 2)
        var jumps: [(i: Int, j: Trend.Jump, a: Double)] = []
        for i in max(1, s.count - 30)..<s.count {
            if let d = pct(s[i].c, s[i - 1].c), abs(d) >= floor { let p = r(d); jumps.append((i, .init(date: s[i].d, pct: p), abs(p ?? 0))) }
        }
        jumps.sort { $0.a != $1.a ? $0.a > $1.a : $0.i < $1.i }   // the web's sort is stable
        let closes = s.map(\.c), hi = closes.max()!, lo = closes.min()!
        var run = 0
        var i = s.count - 1
        while i > 0 {
            let d = s[i].c - s[i - 1].c
            if d == 0 { break }
            if run == 0 { run = d > 0 ? 1 : -1 }
            else if (run > 0) == (d > 0) { run += run > 0 ? 1 : -1 }
            else { break }
            i -= 1
        }
        return Trend(
            window: .init(from: s[0].d, to: s[s.count - 1].d, sessions: s.count),
            change1wPct: r(pct(last, back(5))), change1wAbs: r(last - back(5)),
            change1mPct: r(pct(last, back(21))), change1mAbs: r(last - back(21)),
            change3mPct: r(pct(last, s[0].c)), change3mAbs: r(last - s[0].c),
            biggestDailyMoves: jumps.prefix(3).map(\.j),
            range3m: .init(high: r(hi), low: r(lo), positionPct: hi > lo ? r((last - lo) / (hi - lo) * 100) : nil),
            dailyVolRecentPct: r(sd(Array(rets.suffix(21)))), dailyVolPriorPct: r(sd(Array(rets.dropLast(21)))),
            streakSessions: run)
    }

    // MARK: Jade's read

    public struct Headline: Sendable, Equatable, Codable { public let title, date, source: String }

    /// `getStockRead`'s request body. Public data about the instrument, plus — only when the user
    /// holds it — `Portfolio.since`: a percentage and a month, never an amount.
    public static func readPayload(symbol sym: String, name: String, fund f: Portfolio.Fundamentals?, series s: [Portfolio.Close]?,
                                   news: [Headline]?, position: Portfolio.Since?, fallbackCurrency: String, listing: String? = nil) -> [String: Any] {
        var price: Any = NSNull(), chg3: Any = NSNull()
        if let s, let last = s.last?.c {
            price = last
            let first = s[0].c
            if first != 0 { let p: Double = (last / first - 1) * 100, x: Double = p * 10; chg3 = (x + 0.5).rounded(.down) / 10 }
        }
        var tr: Any = NSNull()
        if let t = Self.trend(s), let d = try? JSONEncoder().encode(t), let o = try? JSONSerialization.jsonObject(with: d) { tr = o }
        var o: [String: Any] = ["symbol": sym.uppercased(), "name": name, "lang": L10n.language, "price": price, "change_3mo_pct": chg3, "trend": tr]
        o["currency"] = listing ?? f?.currency ?? fallbackCurrency   // native since 2026-10-27: the resolved listing code wins
        o["fundamentals"] = f.map(fundJSON) ?? NSNull()
        let heads: [[String: String]]? = news.map { $0.prefix(8).map { ["title": $0.title, "date": $0.date, "source": $0.source] } }
        o["news"] = heads ?? NSNull()
        if let p = position { o["position"] = ["basis": p.basis, "month": p.month, "months_held": p.monthsHeld, "pct": p.pct] as [String: Any] }
        else { o["position"] = NSNull() }
        return o
    }

    static func fundJSON(_ f: Portfolio.Fundamentals) -> [String: Any] {
        var o: [String: Any] = ["type": f.type]
        let nums: [(String, Double?)] = [("eps", f.eps), ("pe", f.pe), ("peg", f.peg), ("pb", f.pb), ("marketCap", f.marketCap),
                                         ("divYield", f.divYield), ("profitMargin", f.profitMargin), ("beta", f.beta),
                                         ("wk52hi", f.wk52hi), ("wk52lo", f.wk52lo)]
        for (k, v) in nums { if let v { o[k] = v } }
        let strs: [(String, String?)] = [("name", f.name), ("sector", f.sector), ("industry", f.industry), ("currency", f.currency)]
        for (k, v) in strs { if let v { o[k] = v } }
        return o
    }

    /// The two halves of a read; either may be empty (a stock with no series has no "moved").
    public struct Read: Sendable, Equatable {
        public let moved, read: String
        public init(moved: String, read: String) { self.moved = moved; self.read = read }
    }
    /// `deDash`: the model is told not to use em dashes; any that slip through become commas.
    public static func deDash(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s*—\s*"#, with: ", ", options: .regularExpression)
    }
}

/// G6 — Discover (`runDiscover`, `addDiscoverToWatch`, `discoverHtml`): related instruments to
/// research, each with two pros and two cons. Only the watchlist's symbols and names are sent.
public struct DiscoverItem: Sendable, Equatable, Identifiable {
    public let symbol, name, category, why: String
    public let pros, cons: [String]
    public var id: String { symbol }

    public init(symbol: String, name: String, category: String, why: String, pros: [String], cons: [String]) {
        self.symbol = symbol; self.name = name; self.category = category; self.why = why; self.pros = pros; self.cons = cons
    }
    init?(json: Any) {
        guard let o = json as? [String: Any] else { return nil }
        let d = { (k: String) in StockDetail.deDash(o[k] as? String ?? "") }
        let sym = (o["symbol"] as? String ?? "").trimmingCharacters(in: .whitespaces).uppercased()
        guard !sym.isEmpty else { return nil }
        let list = { (k: String) in (o[k] as? [Any] ?? []).compactMap { $0 as? String }.map(StockDetail.deDash).prefix(3).map { $0 } }
        self.init(symbol: sym, name: d("name"), category: d("category"), why: d("why"), pros: list("pros"), cons: list("cons"))
    }

    /// `addDiscoverToWatch`: the note keeps the model's "why" (a factual takeaway, never a verdict).
    public var watchNote: String { why.isEmpty ? category : why }
}

/// The explainer library (`LEARN`, `openLearn`): static, offline, nothing leaves the device.
public enum Learn {
    public struct Topic: Sendable, Identifiable { public let id, title: String; public let body: [String] }
    public static let blurb = String(localized: "Short explanations of the words this screen uses. No jargon, no advice — just what they mean.")
    public static var foot: String { String(localized: "Explanation only. \(Brand.name) tracks and explains, it does not advise.") }
    public static var topics: [Topic] { [
        Topic(id: "portfolio", title: String(localized: "What is a portfolio?"), body: [
            String(localized: "Your portfolio is simply everything you own that you bought as an investment, counted together. Three ETFs and one share of a company is a portfolio. So is one ETF."),
            String(localized: "The reason to look at it as one thing rather than as separate holdings is that the total is what actually matters to you. A holding down 30% barely registers if it is 2% of the total, and a holding up 3% matters a lot if it is most of what you own."),
            String(localized: "In \(Brand.name), the portfolio value is just the price of each holding multiplied by how many units you own, added up. Nothing is predicted and nothing is recommended — it is arithmetic on numbers you entered and prices we look up.")]),
        Topic(id: "market", title: String(localized: "What is the stock market?"), body: [
            String(localized: "A stock is a small piece of ownership in a company. The stock market is the set of places where people buy and sell those pieces from each other."),
            String(localized: "When you buy a share, you are almost never buying it from the company — you are buying it from someone else who wants to sell. The price is simply whatever a buyer and a seller last agreed on. That is why it moves all day: it is a running record of what people are willing to pay right now."),
            String(localized: "Companies are worth something because they earn money. Over long periods, prices tend to follow that. Over short periods, they follow mood, news and everyone guessing what everyone else will do.")]),
        Topic(id: "etf", title: String(localized: "What is an ETF?"), body: [
            String(localized: "An ETF is a single thing you can buy that holds a basket of many other things. Buy one share of a world ETF and you own a sliver of a few thousand companies at once."),
            String(localized: "That is the appeal for most people: it takes one decision instead of a thousand, and it spreads what happens to any single company very thin."),
            String(localized: "ETFs charge a small ongoing fee, usually written as a percentage per year — the \"ongoing charge\" or \"TER\". It comes out of the value quietly rather than as a bill, which is exactly why it is worth looking up before you buy.")]),
        Topic(id: "diversify", title: String(localized: "What does “diversification” mean?"), body: [
            String(localized: "Not having everything depend on the same thing going right."),
            String(localized: "If all of your holdings are technology companies, then you do not own eight different investments — you own one bet, eight times. When that sector has a bad year, every line goes red together."),
            String(localized: "This is why \(Brand.name) shows you a sector breakdown rather than only a list. The point is not that concentration is wrong; plenty of people choose it deliberately. The point is that you should be able to see it, so it is a decision rather than an accident.")]),
        Topic(id: "dividend", title: String(localized: "What is a dividend?"), body: [
            String(localized: "Some companies pay out part of their profit to the people who own their shares. That payment is a dividend, and it usually arrives a few times a year as cash."),
            String(localized: "A dividend is not free money. On the day it is paid, the share price typically drops by roughly the same amount — the company now holds less cash. You have moved value from the share price into your account, not created it."),
            String(localized: "Dividend yield is the yearly dividend as a percentage of the price. A very high yield is worth a second look rather than a celebration: it often means the price has fallen, not that the payment has grown.")]),
        Topic(id: "volatility", title: String(localized: "Why does the price move every day?"), body: [
            String(localized: "Because the price is not a measurement of what a company is worth. It is the last price at which two people agreed to trade, and that changes constantly."),
            String(localized: "Earnings, interest rates, news, and plain sentiment all push it around. Most daily movement is noise: it tells you almost nothing about the next year and quite a lot about today's mood."),
            String(localized: "The practical consequence is that checking a price often mostly makes you feel things. What actually changes your outcome — how much you put in, how spread out it is, how long you leave it — moves very slowly and is not visible on a chart.")]),
    ] }
}
