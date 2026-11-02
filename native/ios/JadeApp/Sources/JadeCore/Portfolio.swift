import Foundation

/// One row of the `holdings` table. Numbers may arrive as text from an old store (`+h.qty`).
public struct Holding: Sendable, Equatable, Identifiable {
    public let id: String
    public let symbol: String
    public let name: String
    public let qty: Double
    public let buyPrice: Double
    public let currentPrice: Double
    /// What the user typed, if anything (`buy_date`), and whether it was typed (`buy_date_confirmed`).
    public let buyDate: String?
    public let buyDateConfirmed: Bool
    public let createdAt: String?
    /// native since 2026-10-27: `currency` as stored and `currency_src`. Old rows stored the PROFILE
    /// currency at creation, so the code is trusted only when the row says it was learned from the listing.
    public let currency, currencySrc: String?
    public var key: String { symbol.uppercased() }
    public var listingCurrency: String? { currencySrc == "listing" ? currency : nil }

    public init(id: String, symbol: String, name: String = "", qty: Double, buyPrice: Double, currentPrice: Double,
                buyDate: String? = nil, buyDateConfirmed: Bool = false, createdAt: String? = nil,
                currency: String? = nil, currencySrc: String? = nil) {
        self.id = id; self.symbol = symbol; self.name = name; self.qty = qty; self.buyPrice = buyPrice
        self.currentPrice = currentPrice; self.buyDate = buyDate; self.buyDateConfirmed = buyDateConfirmed; self.createdAt = createdAt
        self.currency = currency; self.currencySrc = currencySrc
    }
}

/// G3 — the Portfolio module: holdings, what they cost and are worth, how long they have been
/// held, the sector split, value over time and the return bars. Ported from `holdingCalc`,
/// `holdBuyDate`, `holdDateConfirmed`, `daysHeld`, `heldLabel`, `holdCagr`, `holdSincePayload`,
/// `fundType`/`isFundLike`/`hasStats`, `secLabel`, `sectorSplit`, `sparkColor`,
/// `portfolioSeries`, `returnBarsHtml`, `saveHolding` and `deleteHolding` in web/app.html.
/// Checked against portfolio_vectors.json (`scratchpad/gen_portfolio_vectors.mjs`).
public enum Portfolio {
    public struct Calc: Sendable, Equatable {
        public let val, cost, pl, plp: Double
    }
    /// `holdingCalc(h)`.
    public static func calc(_ h: Holding) -> Calc {
        let val = h.qty * h.currentPrice, cost = h.qty * h.buyPrice, pl = val - cost
        return Calc(val: val, cost: cost, pl: pl, plp: cost > 0 ? pl / cost * 100 : 0)
    }

    public struct Totals: Sendable, Equatable {
        public let val, cost: Double
        public var pl: Double { val - cost }
        public var plp: Double { cost > 0 ? pl / cost * 100 : 0 }
    }
    public static func totals(_ hs: [Holding]) -> Totals {
        hs.reduce(Totals(val: 0, cost: 0)) { a, h in let c = calc(h); return Totals(val: a.val + c.val, cost: a.cost + c.cost) }
    }

    // MARK: The purchase date

    /// `holdBuyDate(h)`: the typed date, else the day the row was made; nil if neither is a date.
    public static func buyDate(_ h: Holding) -> String? {
        let raw = (h.buyDate?.isEmpty == false ? h.buyDate : h.createdAt).map { String($0.prefix(10)) }
        guard let raw, raw.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return raw
    }
    /// `holdDateConfirmed(h)`: typed by the user, so safe to annualise from.
    public static func confirmed(_ h: Holding) -> Bool { h.buyDate?.isEmpty == false && h.buyDateConfirmed }

    /// `daysHeld(h)`: whole calendar days, nil for no date or a future one. The web subtracts
    /// two local midnights and floors, so across a spring-forward it says one day fewer.
    public static func daysHeld(_ h: Holding, today: CalendarDay) -> Int? {
        guard let d = buyDate(h).flatMap(CalendarDay.init(iso:)) else { return nil }
        let n = today.serial - d.serial
        return n >= 0 ? n : nil
    }

    /// `Math.round`.
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// `heldLabel(days)`: days under a month, months under a year, then years and months.
    public static func heldLabel(_ days: Int?) -> String {
        guard let days else { return "" }
        func pl(_ n: Int, _ w: String) -> String { "\(n) \(w)\(n == 1 ? "" : "s")" }
        if days < 31 { return pl(days, "day") }
        let mo = jsRound(Double(days) / 30.44)
        if mo < 12 { return pl(mo, "month") }
        var y = Int((Double(days) / 365.25).rounded(.down)), m = jsRound((Double(days) - Double(y) * 365.25) / 30.44)
        if m >= 12 { y += 1; m = 0 }
        return m > 0 ? "\(y)y \(m)m" : pl(y, "year")
    }

    /// `holdCagr(h)`: annualised, only past a full year and only from a confirmed date.
    public static func cagr(_ h: Holding, today: CalendarDay) -> Double? {
        let c = calc(h)
        guard let d = daysHeld(h, today: today), d >= 365, confirmed(h), c.cost > 0, c.val > 0 else { return nil }
        let r = (pow(c.val / c.cost, 365.25 / Double(d)) - 1) * 100
        return r.isFinite ? r : nil
    }

    /// `holdSincePayload(sym)`: the one user fact `stock-read` may receive — a percentage, a
    /// month, a rounded number of months, and whether the date was typed ("bought") or not ("added").
    public struct Since: Sendable, Equatable {
        public let basis: String, month: String
        public let monthsHeld: Int
        public let pct: Double
    }
    public static func since(_ symbol: String, in hs: [Holding], today: CalendarDay) -> Since? {
        guard let h = hs.first(where: { $0.key == symbol.uppercased() }) else { return nil }
        let c = calc(h)
        guard let date = buyDate(h), let d = daysHeld(h, today: today), c.cost > 0, c.plp.isFinite else { return nil }
        return Since(basis: confirmed(h) ? "bought" : "added", month: String(date.prefix(7)),
                     monthsHeld: max(0, jsRound(Double(d) / 30.44)), pct: (c.plp * 10 + 0.5).rounded(.down) / 10)
    }

    // MARK: Market data (the `market` function's records)

    /// What the `market` function says a symbol is. A JSON null and an untyped legacy object
    /// resolve as `fundType()` does: unknown and equity.
    public struct Fundamentals: Sendable, Equatable {
        public let type: String
        public let sector: String?
        public let name: String?
        /// The stock sheet's stats (`statCells`); nil where the provider has none.
        public var eps, pe, peg, pb, marketCap, divYield, profitMargin, beta, wk52hi, wk52lo: Double?
        public var industry, description: String?
        /// `currency` is what the company figures are reported in; `listedCurrency` the price's, when
        /// the figures were borrowed from another listing (`viaSymbol`).
        public var currency, listedCurrency, viaSymbol: String?
        /// The price's currency was pence (GBp/GBX), so its history is in pence too.
        public var pence = false
        /// Set by the server when it sends an expired record because a refresh failed: when the record was saved.
        public var staleAsOf: String?
        public init(type: String, sector: String? = nil, name: String? = nil) { self.type = type; self.sector = sector; self.name = name }
        public init(json: Any?) {
            guard let o = json as? [String: Any] else { self.init(type: "unknown"); return }
            let t = o["type"] as? String
            self.init(type: (t?.isEmpty == false ? t! : "equity"), sector: o["sector"] as? String, name: o["name"] as? String)
            func n(_ k: String) -> Double? { (o[k] as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite ? $0 : nil } }
            func s(_ k: String) -> String? { (o[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
            eps = n("eps"); pe = n("pe"); peg = n("peg"); pb = n("pb"); marketCap = n("marketCap"); divYield = n("divYield")
            profitMargin = n("profitMargin"); beta = n("beta"); wk52hi = n("wk52hi"); wk52lo = n("wk52lo")
            industry = s("industry"); description = s("description")
            pence = Invest.isPence(s("listedCurrency") ?? s("currency"))
            currency = Invest.pounds(s("currency")); listedCurrency = Invest.pounds(s("listedCurrency")); viaSymbol = s("viaSymbol"); staleAsOf = s("stale_as_of")
        }
        public var isFundLike: Bool { type == "etf" || type == "fund" }
        public var hasStats: Bool { type == "equity" }
        /// A saved 52-week range can be older than today's prices: a close this app has seen stretches it, so the price is never outside its own range.
        public func widened(_ seen: [Double]) -> Fundamentals {
            guard let lo = wk52lo, let hi = wk52hi, let a = seen.min(), let b = seen.max() else { return self }
            var f = self; f.wk52lo = min(lo, a); f.wk52hi = max(hi, b); return f
        }
    }

    /// One daily close from `market` history.
    public struct Close: Sendable, Equatable, Codable {
        public let d: String
        public let c: Double
        public init(d: String, c: Double) { self.d = d; self.c = c }
    }

    /// `secLabel(s)`: lower-case, then each a–z after a word boundary upper-cased.
    public static func secLabel(_ s: String) -> String {
        func word(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber || c == "_") }
        var out = "", prev: Character? = nil
        for ch in s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            out.append(ch >= "a" && ch <= "z" && (prev.map { !word($0) } ?? true) ? Character(ch.uppercased()) : ch)
            prev = ch
        }
        return out
    }

    public struct Bucket: Sendable, Equatable {
        public enum Slot: Sendable, Equatable { case sector(Int), etf, unclassified }   // sector(8) is Other
        public let label: String
        public let value, pct: Double
        public let slot: Slot
    }
    public struct Split: Sendable, Equatable {
        public let buckets: [Bucket]
        public let total: Double
        public let n, classified: Int
    }

    /// `sectorSplit(items, valueFn)`: weighted by value when `weights` is given (a zero or
    /// negative weight drops the item), else one each. Funds get one bucket; not-yet-fetched and
    /// sector-less listings are unclassified; past seven sectors the rest fold into Other.
    public static func sectorSplit(_ symbols: [String], weights: [Double]? = nil, fund: [String: Fundamentals]) -> Split {
        var secs: [(String, Double)] = []
        var etf = 0.0, nc = 0.0, other = 0.0, total = 0.0, n = 0, classified = 0
        for (i, raw) in symbols.enumerated() {
            let w = weights?[i] ?? 1
            if weights != nil, !(w > 0) { continue }
            n += 1; total += w
            guard let f = fund[raw.uppercased()] else { nc += w; continue }
            if f.isFundLike { classified += 1; etf += w; continue }
            let s = f.hasStats && f.sector?.isEmpty == false ? secLabel(f.sector!) : ""
            if s.isEmpty { nc += w; continue }
            classified += 1
            if let j = secs.firstIndex(where: { $0.0 == s }) { secs[j].1 += w } else { secs.append((s, w)) }
        }
        // a stable sort, as Array.prototype.sort is: equal values keep first-seen order
        var arr = secs.enumerated().sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }.map(\.element)
        if arr.count > 7 { other = arr[7...].reduce(0) { $0 + $1.1 }; arr = Array(arr.prefix(7)) }
        var out = arr.enumerated().map { (label: $0.element.0, value: $0.element.1, slot: Bucket.Slot.sector($0.offset + 1)) }
        if other > 0 { out.append((String(localized: "Other"), other, .sector(8))) }
        if etf > 0 { out.append(("ETFs", etf, .etf)) }
        if nc > 0 { out.append((String(localized: "Unclassified"), nc, .unclassified)) }
        return Split(buckets: out.map { Bucket(label: $0.label, value: $0.value, pct: total > 0 ? $0.value / total * 100 : 0, slot: $0.slot) },
                     total: total, n: n, classified: classified)
    }
    /// native since 2026-10-27: with `ctx` the weights are in the base currency; one with no rate weighs nothing and drops out.
    public static func sectorSplit(_ hs: [Holding], fund: [String: Fundamentals], ctx: Invest.Ctx? = nil) -> Split {
        sectorSplit(hs.map(\.symbol), weights: hs.map { h in let v = h.qty * h.currentPrice; return ctx.map { $0.convert(v, h) ?? 0 } ?? v }, fund: fund)
    }

    /// `sparkColor(s)`: nil (neutral) under two points, else whether it ended at or above its start.
    public static func sparkUp(_ s: [Close]?) -> Bool? {
        guard let s, s.count >= 2 else { return nil }
        return s.last!.c >= s.first!.c
    }

    /// `portfolioSeries()`: today's holdings valued over the dates every charted symbol shares;
    /// a symbol without a series is held flat at its current price. Under five dates, nothing.
    /// native diverges since 2026-10-27: when `today` is past the last close and every holding has a
    /// current price, a final point (Σ qty × currentPrice) is appended so "now" equals the hero; when
    /// `today` IS the last close's date that point is replaced instead. With `ctx`, every holding's
    /// contribution is converted into the base at each point, and a holding with no rate is left out.
    public static func series(_ hs: [Holding], history: [String: [Close]], today: CalendarDay? = nil, ctx: Invest.Ctx? = nil) -> (dates: [String], vals: [Double])? {
        guard !hs.isEmpty else { return nil }
        let parts = hs.compactMap { h -> (qty: Double, cur: Double, map: [String: Double], has: Bool)? in
            var k = 1.0
            if let ctx { guard let f = ctx.convert(1, h) else { return nil }; k = f }
            let s = history[h.key]
            var m: [String: Double] = [:]
            for p in s ?? [] { m[p.d] = p.c }
            return (h.qty * k, h.currentPrice, m, (s?.count ?? 0) > 1)
        }
        let withS = parts.filter(\.has)
        guard let first = withS.first else { return nil }
        let dates = first.map.keys.sorted().filter { d in withS.dropFirst().allSatisfy { $0.map[d] != nil } }
        guard dates.count >= 5 else { return nil }
        var vals = dates.map { d in parts.reduce(0) { $0 + $1.qty * ($1.has ? $1.map[d]! : $1.cur) } }
        var ds = dates
        if let t = today?.iso, t >= dates.last!, parts.allSatisfy({ $0.cur > 0 }) {
            let now = parts.reduce(0) { $0 + $1.qty * $1.cur }
            if t == dates.last! { vals[vals.count - 1] = now } else { ds.append(t); vals.append(now) }
        }
        return (ds, vals)
    }

    /// `returnBarsHtml()`'s geometry: every holding's return on one scale, in percent of the
    /// track. The zero line is centred only when returns straddle it.
    public struct Bars: Sendable, Equatable {
        public struct Row: Sendable, Equatable, Identifiable {
            public let symbol: String
            public let plp, left, width: Double
            public var id: String { symbol }
        }
        public let rows: [Row]
        public let zero, ref, total: Double
        public var best: Row { rows[0] }
    }
    /// native since 2026-10-27: with `ctx` the whole-portfolio return (the ref line) is the base-currency one;
    /// each holding's own return is a ratio and needs no currency.
    public static func returnBars(_ hs: [Holding], ctx: Invest.Ctx? = nil) -> Bars? {
        guard hs.count >= 2 else { return nil }
        let rows = hs.enumerated().map { (i: $0.offset, sym: $0.element.key, plp: calc($0.element).plp) }
            .filter { $0.plp.isFinite }
            .sorted { $0.plp != $1.plp ? $0.plp > $1.plp : $0.i < $1.i }
        guard rows.count >= 2 else { return nil }
        let tot = ctx.map { Invest.totals(hs, $0).plp } ?? totals(hs).plp
        let mx = max(5, rows.map { abs($0.plp) }.max()!, abs(tot))
        let neg = rows.contains { $0.plp < 0 }, pos = rows.contains { $0.plp >= 0 }
        let zero: Double = neg && pos ? 50 : (neg ? 100 : 0), span: Double = neg && pos ? 49 : 98
        func w(_ v: Double) -> Double { min(span, abs(v) / mx * span) }
        return Bars(rows: rows.map { r in Bars.Row(symbol: r.sym, plp: r.plp, left: r.plp >= 0 ? zero : zero - w(r.plp), width: w(r.plp)) },
                    zero: zero, ref: zero + (tot >= 0 ? 1 : -1) * w(tot), total: tot)
    }

    // MARK: The form

    /// `saveHolding`'s checks, in its order. Returns the row's fields or the reason it can't be saved.
    public struct Draft: Sendable, Equatable {
        public let symbol, name: String
        public let qty, buyPrice: Double
        /// nil: left blank — a quote fills it, else the buy price.
        public let currentPrice: Double?
        public let buyDate: String
        /// True only when the user changed the date field: `buy_date_confirmed` means "typed".
        public let dateTouched: Bool
    }
    public static func draft(symbol: String, name: String, qty: String, buyPrice: String, currentPrice: String,
                             buyDate: String, dateTouched: Bool = false, today: CalendarDay) -> Result<Draft, DraftError> {
        let sym = String(symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().prefix(8))
        let q = parse(qty), b = parse(buyPrice)
        guard !sym.isEmpty, let q, q > 0, let b, b >= 0 else { return .failure(.fill) }
        let date = buyDate.isEmpty ? today.iso : String(buyDate.prefix(10))
        if date > today.iso { return .failure(.futureDate) }
        let cur = currentPrice.trimmingCharacters(in: .whitespaces).isEmpty ? nil : parse(currentPrice)
        return .success(Draft(symbol: sym, name: name.trimmingCharacters(in: .whitespacesAndNewlines), qty: q, buyPrice: b,
                              currentPrice: cur, buyDate: date, dateTouched: dateTouched))
    }
    public enum DraftError: Error, Sendable, Equatable {
        case fill, futureDate
        public var message: String {
            switch self {
            case .fill: String(localized: "Please fill symbol, quantity and buy price")
            case .futureDate: String(localized: "A purchase date in the future is not a holding. Pick today or earlier.")
            }
        }
    }
    /// `parseFloat` on a typed field (a comma decimal accepted, as the keypad may offer one).
    static func parse(_ s: String) -> Double? { JSONValue.string(s.replacingOccurrences(of: ",", with: ".")).parseFloat }
}

/// The Portfolio tab's sentences, as the web's English strings say them.
public enum PortfolioCopy {
    /// "+3.0%" / "−3.0%" (a real minus sign), as the return bars print a return.
    public static func pct(_ v: Double) -> String { (v >= 0 ? "+" : "−") + Money.num(abs(v), 1) + "%" }
    /// `pf.returns.ref`.
    public static func barsRef(_ total: Double) -> String { String(localized: "Whole portfolio: \(pct(total))") }
    /// `pf.returns.verdict` when the best holding is up. When every holding is down the web
    /// still says the least-bad one "is doing the most work"; here it has held up best.
    public static func barsVerdict(_ b: Portfolio.Bars) -> String {
        b.best.plp >= 0 ? String(localized: "\(b.best.symbol) is doing the most work at \(pct(b.best.plp)).")
                        : String(localized: "\(b.best.symbol) has held up best at \(pct(b.best.plp)).")
    }
}

extension JadeDB {
    /// The `holdings` table, in stored order.
    public var holdings: [Holding] {
        Self.table(rawObject, "holdings").compactMap { r -> Holding? in
            guard let id = r["id"] as? String else { return nil }
            func s(_ k: String) -> String? { (r[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
            return Holding(id: id, symbol: r["symbol"] as? String ?? "", name: r["name"] as? String ?? "",
                           qty: Savings.num(r["qty"]), buyPrice: Savings.num(r["buy_price"]), currentPrice: Savings.num(r["current_price"]),
                           buyDate: s("buy_date"), buyDateConfirmed: Self.truthy(r["buy_date_confirmed"]), createdAt: s("created_at"),
                           currency: s("currency"), currencySrc: s("currency_src"))
        }
    }

    /// JS truthiness of a stored flag.
    static func truthy(_ v: Any?) -> Bool {
        switch JSONValue(any: v) {
        case .bool(let b): return b
        case .number(let n): return n != 0 && !n.isNaN
        case .string(let s): return !s.isEmpty
        case .array, .object: return true
        case .null: return false
        }
    }

    /// `saveHolding`, new or edited. Only a date the user changed is a real purchase date (confirmed);
    /// an untouched date on a new row writes none (`created_at` is the basis), on an edit keeps the stored one.
    /// native diverges since 2026-10-27: the web confirmed whatever the field held.
    /// native since 2026-10-27: `currency` is the listing's code when a quote or the market record gave
    /// one (stored with `currency_src: "listing"`); nil leaves the row's currency as it was.
    public func savingHolding(id: String?, _ d: Portfolio.Draft, currentPrice: Double, currency: String? = nil) throws -> (db: JadeDB, id: String) {
        var fields: [String: Any] = ["symbol": d.symbol, "name": d.name, "qty": d.qty, "buy_price": d.buyPrice,
                                     "current_price": currentPrice]
        if let currency { fields["currency"] = currency; fields["currency_src"] = "listing" }
        if d.dateTouched { fields["buy_date"] = d.buyDate; fields["buy_date_confirmed"] = true }
        else if id == nil { fields["buy_date_confirmed"] = false }
        if let id {
            return (try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
                var t = Self.table(o, "holdings")
                guard let i = t.firstIndex(where: { $0["id"] as? String == id }) else { throw StoreWriteError.rowNotFound(id) }
                for (k, v) in fields { t[i][k] = v }
                o["holdings"] = t
            }), id)
        }
        let id = UUID().uuidString.lowercased()
        var row = fields
        row["id"] = id; if row["currency"] == nil { row["currency"] = profile?.currency ?? "EUR" }; row["created_at"] = Self.isoNow(Date())
        return (try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["holdings"] = Self.table(o, "holdings") + [row] }), id)
    }

    /// Ask's `add_holdings`: rows with no purchase date (so the date shown is when they were added).
    func addingHoldings(_ items: [HoldingDraft], now: Date) throws -> (db: JadeDB, ids: [String]) {
        let cur = profile?.currency ?? "EUR", at = Self.isoNow(now)
        let rows: [[String: Any]] = items.map { i in
            ["id": UUID().uuidString.lowercased(), "symbol": i.symbol, "name": i.name, "qty": i.qty, "buy_price": i.buyPrice,
             "current_price": i.currentPrice, "currency": cur, "created_at": at]
        }
        return (try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["holdings"] = Self.table(o, "holdings") + rows }),
                rows.map { $0["id"] as! String })
    }

    /// Marks holdings by id with their learned listing currency (`currency` + `currency_src: "listing"`).
    public func settingHoldingCurrencies(_ byId: [String: String]) throws -> JadeDB {
        guard !byId.isEmpty else { return self }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "holdings")
            for i in t.indices { if let c = byId[t[i]["id"] as? String ?? ""] { t[i]["currency"] = c; t[i]["currency_src"] = "listing" } }
            o["holdings"] = t
        })
    }

    /// Refresh prices: each symbol with a quote above zero takes it. Returns how many moved.
    /// native since 2026-10-27: `currencies` (symbol → code a quote or the market record gave) is
    /// written as `currency` + `currency_src: "listing"`, whether or not the price moved.
    public func settingHoldingPrices(_ prices: [String: Double], currencies: [String: String] = [:]) throws -> (db: JadeDB, updated: Int) {
        var n = 0
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "holdings")
            for i in t.indices {
                let k = String(describing: t[i]["symbol"] ?? "").uppercased()
                if let p = prices[k], p > 0 { t[i]["current_price"] = p; n += 1 }
                if let c = currencies[k] { t[i]["currency"] = c; t[i]["currency_src"] = "listing" }
            }
            o["holdings"] = t
        })
        return (next, n)
    }

    /// `deleteHolding` + `ptCleanupOrphans`, in one write: an unfired price target on a symbol
    /// no longer held or watched goes with it. Returns how many targets went.
    public func deletingHoldings(ids: [String]) throws -> (db: JadeDB, targetsRemoved: Int) {
        var removed = 0
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            let kept = Self.table(o, "holdings").filter { !ids.contains($0["id"] as? String ?? "") }
            o["holdings"] = kept
            removed = Self.droppingOrphanTargets(&o)
        })
        return (next, removed)
    }
}
