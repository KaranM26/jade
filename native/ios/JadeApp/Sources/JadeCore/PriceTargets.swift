import Foundation

/// One row of the `price_targets` table: "tell me when AAPL falls to $95". Fields as the web
/// writes them. Numbers are read the way the web's `+x` reads them, so a stored string still works.
public struct PriceTarget: Sendable, Equatable, Identifiable {
    public let id: String
    public let symbol: String
    /// nil where the web's `+target_price` is NaN.
    public let targetPrice: Double?
    /// "above" or "below". Anything that is not "below" is read as above, as on the web.
    public let direction: String
    public let createdAt, expiresAt, firedAt, ackAt: String?
    public let firedPrice: Double?
    public let note: String
    public var key: String { symbol.uppercased() }
    public var isBelow: Bool { direction == "below" }

    public init(id: String, symbol: String, targetPrice: Double?, direction: String, createdAt: String? = nil, expiresAt: String? = nil,
                firedAt: String? = nil, ackAt: String? = nil, firedPrice: Double? = nil, note: String = "") {
        self.id = id; self.symbol = symbol; self.targetPrice = targetPrice; self.direction = direction
        self.createdAt = createdAt; self.expiresAt = expiresAt; self.firedAt = firedAt; self.ackAt = ackAt
        self.firedPrice = firedPrice; self.note = note
    }

    /// From a stored row. Empty strings and nulls are "not set", as JS truthiness reads them.
    public init?(row r: [String: Any]) {
        guard let id = r["id"] as? String else { return nil }
        func s(_ k: String) -> String? { (r[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        self.init(id: id, symbol: String(describing: r["symbol"] ?? ""), targetPrice: PriceTargets.jsNum(r["target_price"]),
                  direction: r["direction"] as? String ?? "", createdAt: s("created_at"), expiresAt: s("expires_at"),
                  firedAt: s("fired_at"), ackAt: s("ack_at"),
                  firedPrice: r["fired_price"].flatMap { $0 is NSNull ? nil : PriceTargets.jsNum($0) }, note: r["note"] as? String ?? "")
    }
}

/// G8 — price targets and the delivery ladder. Ported from the price-target block of web/app.html
/// (`PT_MAX_PER_SYMBOL` … `ptOpenRead`): `evaluateTargets`, `sweepPass`, `ptExpired` / `ptLive` /
/// `ptStale` / `ptUnacked`, `ptHorizonOf`, `ptClause`, `ptWhen`, `ptFarPct` + `ptDistanceHtml`,
/// the rung state, `notifyCrossings`' text, `ptSave`'s refusals, `ptMarker` and the text of the
/// crossing card, the stale card and the stock sheet's target rows. Checked against pt_vectors.json
/// (`scratchpad/gen_pt_vectors.mjs`, the real block run in a vm).
///
/// 🔒 No target price ever leaves the device. A sweep calls `quotes` with public tickers only.
public enum PriceTargets {
    public static let maxPerSymbol = 2, defaultHorizon = 90, farPct = 50.0
    /// User-picked, defaulting to 90 days; "never" is deliberately not offered.
    public static let horizons = [30, 90, 180, 365]
    static let dayMs = 86_400_000.0

    // MARK: JS number and time semantics

    /// The web's `+x`: a number, a numeric string ('' is 0), or NaN (nil).
    public static func jsNum(_ v: Any?) -> Double? {
        switch v {
        case nil, is NSNull: return 0
        case let b as Bool: return b ? 1 : 0
        case let n as NSNumber: return n.doubleValue
        case let s as String:
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { return 0 }
            return Double(t).flatMap { $0.isFinite ? $0 : nil }
        default: return nil
        }
    }

    /// `parseFloat`: the longest leading decimal number, else nil (NaN). "95abc" → 95, "1e2" → 100.
    public static func parseFloat(_ s: String) -> Double? {
        let t = s.drop { $0.isWhitespace }
        guard let r = t.range(of: #"^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?"#, options: .regularExpression) else { return nil }
        return Double(t[r])
    }

    /// What the editor's field means. The web's `parseFloat` reads "95,5" as 95 — on a European
    /// phone the decimal key types a comma, so natively one comma is the decimal point.
    public static func parsePrice(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces)
        let commas = t.filter { $0 == "," }.count
        return parseFloat(commas == 1 && !t.contains(".") ? t.replacingOccurrences(of: ",", with: ".") : t)
    }

    /// `Math.round`: half rounds up, toward +∞ (−1.5 → −1).
    public static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// `new Date(s).getTime()` for the ISO strings the store holds; nil where JS gets NaN.
    public static func ms(_ s: String?) -> Double? {
        guard let s, !s.isEmpty else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return (d.timeIntervalSince1970 * 1000).rounded() }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return (d.timeIntervalSince1970 * 1000).rounded() }
        if let d = CalendarDay(iso: s), s.count == 10 { return Double(d.serial) * dayMs }   // date-only is UTC midnight
        return nil
    }

    public static func iso(_ ms: Double) -> String { JadeDB.isoNow(Date(timeIntervalSince1970: ms / 1000)) }

    // MARK: The lists

    /// `ptExpired`: has an end, and it has passed (an end exactly now counts as passed).
    public static func expired(_ x: PriceTarget, now: Double) -> Bool {
        guard x.expiresAt != nil, let e = ms(x.expiresAt) else { return false }
        return e <= now
    }
    /// `ptLive(sym)`: still watching — not fired, not expired.
    public static func live(_ all: [PriceTarget], symbol: String? = nil, now: Double) -> [PriceTarget] {
        let k = symbol?.uppercased()
        return all.filter { $0.firedAt == nil && !expired($0, now: now) && (k == nil || $0.key == k) }
    }
    public static func forSymbol(_ all: [PriceTarget], _ symbol: String) -> [PriceTarget] {
        let k = symbol.uppercased(); return all.filter { $0.key == k }
    }
    /// `ptUnacked`: crossings whose card has not been dismissed, newest first.
    public static func unacked(_ all: [PriceTarget]) -> [PriceTarget] {
        all.filter { $0.firedAt != nil && $0.ackAt == nil }.enumerated()
            .sorted { a, b in a.element.firedAt! != b.element.firedAt! ? a.element.firedAt! > b.element.firedAt! : a.offset < b.offset }
            .map(\.element)
    }
    /// `ptStale`: ran out of time without being reached, and not shrugged off on this device.
    public static func stale(_ all: [PriceTarget], seen: [String], now: Double) -> [PriceTarget] {
        all.filter { $0.firedAt == nil && expired($0, now: now) && !seen.contains($0.id) }.enumerated()
            .sorted { a, b in (a.element.expiresAt ?? "") != (b.element.expiresAt ?? "") ? (a.element.expiresAt ?? "") < (b.element.expiresAt ?? "") : a.offset < b.offset }
            .map(\.element)
    }

    /// `ptHorizonOf`: the horizon a target was set with, read back from its two timestamps —
    /// the nearest offered one (a tie keeps the shorter).
    public static func horizonOf(_ x: PriceTarget) -> Int {
        guard x.expiresAt != nil, x.createdAt != nil, let e = ms(x.expiresAt), let c = ms(x.createdAt) else { return defaultHorizon }
        let d = jsRound((e - c) / dayMs)
        guard d > 0 else { return defaultHorizon }
        return horizons.reduce(horizons[0]) { abs(Double($1) - d) < abs(Double($0) - d) ? $1 : $0 }
    }

    // MARK: The evaluator

    public struct Hit: Sendable, Equatable {
        public let id, symbol, direction: String
        public let target, price, at: Double
        public init(id: String, symbol: String, direction: String, target: Double, price: Double, at: Double) {
            self.id = id; self.symbol = symbol; self.direction = direction; self.target = target; self.price = price; self.at = at
        }
    }

    /// `evaluateTargets`: pure — no clock, no I/O. The foreground sweep and the background wake
    /// both hand it their own quotes and their own `now`. No price is never a crossing.
    public static func evaluate(_ targets: [PriceTarget], quotes: [String: Double], now: Double) -> [Hit] {
        targets.compactMap { tg in
            guard tg.firedAt == nil, !expired(tg, now: now) else { return nil }
            guard let price = quotes[tg.key], price.isFinite, price > 0 else { return nil }
            guard let tp = tg.targetPrice, tp.isFinite, tp > 0 else { return nil }
            let hit = tg.isBelow ? price <= tp : price >= tp
            return hit ? Hit(id: tg.id, symbol: tg.key, direction: tg.direction, target: tp, price: price, at: now) : nil
        }
    }

    /// `sweepPass`'s io: every side effect injected, so the foreground, the background and the
    /// tests run the same order of operations.
    public struct SweepIO: Sendable {
        public var now: Double
        public var targets: @Sendable () async -> [PriceTarget]
        public var quotes: @Sendable ([String]) async -> [String: Double]
        public var markFired: @Sendable (Hit) async -> Bool
        public var notify: @Sendable ([Hit]) async -> Void
        public init(now: Double, targets: @escaping @Sendable () async -> [PriceTarget], quotes: @escaping @Sendable ([String]) async -> [String: Double],
                    markFired: @escaping @Sendable (Hit) async -> Bool, notify: @escaping @Sendable ([Hit]) async -> Void) {
            self.now = now; self.targets = targets; self.quotes = quotes; self.markFired = markFired; self.notify = notify
        }
    }
    public struct SweepResult: Sendable, Equatable {
        public var checked: [String] = []
        public var hits: [Hit] = []
        public var quotes: [String: Double]?
    }

    /// `sweepPass`: read, fetch (symbols only), evaluate, record, and only then notify. A crossing
    /// that could not be written down is not announced — a late alert beats a repeating one.
    public static func sweep(_ io: SweepIO) async -> SweepResult {
        var out = SweepResult()
        let live = await io.targets().filter { $0.firedAt == nil && !expired($0, now: io.now) }
        guard !live.isEmpty else { return out }
        var seen = Set<String>()
        let syms = live.map(\.key).filter { seen.insert($0).inserted }
        let q = await io.quotes(syms)
        guard !q.isEmpty else { return out }   // provider miss: say nothing, retry next time
        out.quotes = q; out.checked = Array(q.keys)
        var fired: [Hit] = []
        for h in evaluate(live, quotes: q, now: io.now) where await io.markFired(h) { fired.append(h) }
        if !fired.isEmpty { await io.notify(fired) }
        out.hits = fired
        return out
    }

    // MARK: Words

    static let templates: [String: String] = [
        "clauseAbove": "rise to {target}", "clauseBelow": "fall to {target}",
        "dirAbove": "rises to", "dirBelow": "falls to",
        "checked": "checked {when}", "neverChecked": "not checked yet",
        "toGo": "{amt} to go ({pct})",
        "far": "That is a long way from {price}. Targets this far out usually expire before they are reached.",
        "noPrice": "No live price for {sym} right now, so the distance is hidden. The target still saves.",
        "wrongSide": "Watching for {sym} to {clause} would fire on the very next check — it is already past {price}.",
        "flip": "Watch for it to {clause} instead",
        "cap": "{n} alerts per symbol is the limit. Remove one first.",
        "errPrice": "Enter a price above zero.",
        "saved": "Watching {sym} for {price}.",
        "renewed": "Watching {sym} again for {when}.",
        "hz30": "30 days", "hz90": "90 days", "hz180": "6 months", "hz365": "1 year",
        "crossed": "{sym} hit your number", "crossedMore": "{sym} and {n} more hit their numbers",
        "crossedBody": "{sym} reached {price}. You were watching for it to {clause}.",
        "crossedBodyMore": "{sym} reached {price}, and {n} more crossed as well. You were watching for it to {clause}.",
        "crossedBodyHeld": "{sym} reached {price} at {time}, while notifications were quiet. You were watching for it to {clause}.",
        "crossedBodyHeldMore": "{sym} reached {price} at {time}, while notifications were quiet, and {n} more crossed as well.",
        "crossedCard": "You were watching for it to {clause}. It crossed at {price}.",
        "nowAt": "now {price}",
        "staleTitle": "{sym} stopped being watched",
        "staleBody": "You were waiting for it to {clause}. It never got there, and the alert ran out on {date}.",
        "staleNow": "It is at {price} now.", "staleKeep": "Keep watching ({when})",
        "stateLive": "watching · expires {date}", "stateHit": "hit {date}", "stateExpired": "expired",
        "cleanedOne": "{sym} is gone, so its price alert went with it.",
        "cleanedOther": "{n} price alerts were removed along with the symbols they were watching.",
    ]
    static func t(_ key: String, _ vars: [String: String] = [:]) -> String {
        vars.reduce(L10n.web(["cleanedOne": "pt.cleaned.one", "cleanedOther": "pt.cleaned.other"][key] ?? "pt." + key, english: templates[key]!)) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }
    /// native diverges since 2026-10-27: the web prints every target in "$"; here a price is in its
    /// symbol's LISTING currency (`cur`, default USD, "$"), so a target and a quote are always the same unit.
    /// Target text has no base to hand, so a shared symbol other than "$"-for-USD shows its code ("95.00 CAD"):
    /// never ambiguous, at worst less pretty for a CAD user's own CAD target.
    public static func money(_ v: Double, _ c: Invest.Cur = Invest.usd) -> String { Invest.money(v, c, base: "USD") }

    /// `ptClause`: the whole clause is one string, price inside — "fall to $95.00".
    public static func clause(_ direction: String, _ price: Double, cur: Invest.Cur = Invest.usd) -> String {
        t(direction == "below" ? "clauseBelow" : "clauseAbove", ["target": money(price, cur)])
    }
    /// "falls to" / "rises to", for a row title.
    public static func dirLabel(_ direction: String) -> String { t(direction == "below" ? "dirBelow" : "dirAbove") }
    /// `ptHorizonLabel`.
    public static func horizonLabel(_ n: Int) -> String {
        switch horizons.contains(n) ? n : defaultHorizon { case 30: t("hz30"); case 180: t("hz180"); case 365: t("hz365"); default: t("hz90") }
    }

    /// `ptWhen` under English `Intl.RelativeTimeFormat` with `numeric: 'auto'`.
    public static func when(_ ms: Double?, now: Double) -> String {
        guard let ms, ms != 0 else { return t("neverChecked") }
        let d = jsRound((ms - now) / 60000)
        func rel(_ v: Double, _ unit: String) -> String {
            let n = Int(v)
            if L10n.isGerman {   // the web's Intl.RelativeTimeFormat in German: "vor 5 Minuten", "gestern"
                let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "de-AT"); f.dateTimeStyle = .named
                // the unit is decided above, as on the web; the formatter must not pick its own
                let c = unit == "minute" ? DateComponents(minute: n) : unit == "hour" ? DateComponents(hour: n) : DateComponents(day: n)
                return f.localizedString(from: c)
            }
            if unit == "day" { if n == -1 { return "yesterday" }; if n == 1 { return "tomorrow" }; if n == 0 { return "today" } }
            if n == 0 { return "this \(unit)" }
            let u = abs(n) == 1 ? unit : unit + "s"
            return n < 0 ? "\(abs(n)) \(u) ago" : "in \(n) \(u)"
        }
        let a = abs(d)
        let w = a < 60 ? rel(d, "minute") : a < 1440 ? rel(jsRound(d / 60), "hour") : rel(jsRound(d / 1440), "day")
        return t("checked", ["when": w])
    }

    /// `ptIsUS`: true / false / nil (unknown). Only `false` may print the slow-cadence line.
    public static func isUS(_ f: Portfolio.Fundamentals?) -> Bool? {
        guard let f, let c = f.listedCurrency ?? f.currency, !c.isEmpty else { return nil }
        return c.uppercased() == "USD"
    }

    /// `ptPriceNow`: the best price already held, for distance and validation only — a live quote,
    /// else the last close, else the price typed on the holding. Never decides a crossing.
    public static func priceNow(_ symbol: String, quotes: [String: Quote], series: [String: [Portfolio.Close]], holdings: [Holding]) -> Double? {
        let k = symbol.uppercased()
        if let q = quotes[k], q.price.isFinite { return q.price }
        if let s = series[k], let l = s.last { return l.c }
        if let h = holdings.first(where: { $0.key == k }), h.currentPrice.isFinite { return h.currentPrice }
        return nil
    }

    // MARK: The editor

    /// `ptFarPct`: how far the typed price is from now, in percent; nil without both.
    public static func farPct(price: Double?, now: Double?) -> Double? {
        guard let now, now != 0, let p = price, p.isFinite, p > 0 else { return nil }
        return (p / now - 1) * 100
    }
    public struct Distance: Sendable, Equatable {
        public enum Kind: Sendable, Equatable { case none, noPrice, toGo }
        public let kind: Kind
        public let lines: [String]
        public let far: Bool
    }
    /// `ptDistanceHtml`: "$12.00 to go (-11.2%)", plus a warning past 50%.
    public static func distance(symbol: String, price p: Double?, now: Double?, cur: Invest.Cur = Invest.usd) -> Distance {
        guard let now else { return Distance(kind: .noPrice, lines: [t("noPrice", ["sym": symbol])], far: false) }
        guard let p, p.isFinite, p > 0 else { return Distance(kind: .none, lines: [], far: false) }
        let pct = (p / now - 1) * 100, far = abs(pct) > farPct
        var l = [t("toGo", ["amt": money(abs(p - now), cur), "pct": StockDetail.sPct(pct, 1)])]
        if far { l.append(t("far", ["price": money(now, cur)])) }
        return Distance(kind: .toGo, lines: l, far: far)
    }
    public static func wrongSide(symbol: String, direction: String, price: Double, now: Double?, cur: Invest.Cur = Invest.usd) -> (warning: String, flip: String) {
        let other = direction == "above" ? "below" : "above"
        return (t("wrongSide", ["sym": symbol, "clause": clause(direction, price, cur: cur), "price": now.map { money($0, cur) } ?? Invest.blank(cur)]),
                t("flip", ["clause": clause(other, price, cur: cur)]))
    }

    /// `openTargetEditor`'s starting state: an existing target as stored; a new one 10% under the
    /// price, watching for a fall — or blank and "rises to" when no price is known.
    public struct Draft: Sendable, Equatable {
        public var symbol: String
        public var id: String?
        public var price: String
        public var direction: String
        public var days: Int
        public var note: String
        public init(symbol: String, id: String? = nil, price: String, direction: String, days: Int, note: String) {
            self.symbol = symbol; self.id = id; self.price = price; self.direction = direction; self.days = days; self.note = note
        }
    }
    public static func draft(symbol: String, existing: PriceTarget?, now: Double?) -> Draft {
        let sym = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        if let x = existing {
            return Draft(symbol: sym, id: x.id, price: x.targetPrice.map(JSNumber.string) ?? "", direction: x.direction,
                         days: horizonOf(x), note: x.note)
        }
        return Draft(symbol: sym, price: now.map { JSNumber.toFixed(jsRound($0 * 0.9 * 100) / 100, 2) } ?? "",
                     direction: now != nil ? "below" : "above", days: defaultHorizon, note: "")
    }

    public enum SaveCheck: Sendable, Equatable {
        case error(String)
        /// On the wrong side of the price: it would fire on the next check. Offer the flip.
        case flip
        case ok(price: Double, days: Int)
    }
    /// `ptSave`'s refusals, in its order: a price above zero (rounded to cents), two live targets
    /// per symbol at most, not already past, and the horizon clamped to the offered list.
    /// native diverges since 2026-10-27: only LIVE targets count toward the cap (an expired one watches
    /// nothing); `at` is the clock in ms, `now` the symbol's price.
    public static func check(_ e: Draft, all: [PriceTarget], now: Double?, at: Double = Date().timeIntervalSince1970 * 1000) -> SaveCheck {
        let price = jsRound(max(0, parsePrice(e.price) ?? 0) * 100) / 100
        guard price > 0 else { return .error(t("errPrice")) }
        let others = live(all, symbol: e.symbol, now: at).filter { $0.id != e.id }
        if others.count >= maxPerSymbol { return .error(t("cap", ["n": "\(maxPerSymbol)"])) }
        if let now, (e.direction == "above" && price <= now) || (e.direction == "below" && price >= now) { return .flip }
        return .ok(price: price, days: horizons.contains(e.days) ? e.days : defaultHorizon)
    }
    public static func savedText(_ sym: String, _ price: Double, cur: Invest.Cur = Invest.usd) -> String { t("saved", ["sym": sym, "price": money(price, cur)]) }
    public static func renewedText(_ sym: String, days: Int) -> String { t("renewed", ["sym": sym.uppercased(), "when": horizonLabel(days)]) }
    /// `ptCleanupOrphans`' toast.
    public static func cleanedText(_ n: Int, symbol: String) -> String {
        n == 1 ? t("cleanedOne", ["sym": symbol.uppercased()]) : t("cleanedOther", ["n": "\(n)"])
    }

    // MARK: The surfaces

    /// `ptMarker`: the chip on a Portfolio / Watchlist row.
    public struct Marker: Sendable, Equatable {
        public enum Kind: String, Sendable { case hit, paused, muted, live }
        public let kind: Kind
        public let text: String
    }
    public static func marker(_ symbol: String, all: [PriceTarget], market: Bool, priceNow: Double?, checkedAt: Double?, now: Double, cur: Invest.Cur = Invest.usd) -> Marker? {
        let k = symbol.uppercased()
        if !market {
            // paused, not gone: the number stays, greyed
            guard let x = forSymbol(all, k).first(where: { $0.firedAt == nil }) else { return nil }
            return Marker(kind: .paused, text: money(x.targetPrice ?? .nan, cur))
        }
        if unacked(all).contains(where: { $0.key == k }) { return Marker(kind: .hit, text: "hit") }
        guard let x = live(all, symbol: k, now: now).first, let tp = x.targetPrice else { return nil }
        let gap = priceNow.map { " " + StockDetail.sPct((tp / $0 - 1) * 100, 0) } ?? ""
        return Marker(kind: checkedAt == nil ? .muted : .live, text: money(tp, cur) + gap)
    }

    /// Whether a card belongs on a module: its symbol is in scope, or it is in neither list (an
    /// orphan shows on both, so a dismissible card never becomes undismissable).
    static func inScope(_ k: String, scope: [String]?, owned: Set<String>) -> Bool {
        guard let scope else { return true }
        return scope.map { $0.uppercased() }.contains(k) || !owned.contains(k)
    }

    /// `ptCrossingHtml`: what crossed, at what price, where it is now and when.
    public struct CrossingCard: Sendable, Equatable, Identifiable {
        public let id, symbol, title: String
        /// "You were watching … It crossed at $201.50.", then "now $205.00", then "checked 3 hours ago".
        public let parts: [String]
        public let note: String
    }
    public static func crossingCards(_ all: [PriceTarget], scope: [String]?, owned: Set<String>, priceNow: (String) -> Double?, now: Double,
                                     cur: (String) -> Invest.Cur = { _ in Invest.usd }) -> [CrossingCard] {
        unacked(all).filter { inScope($0.key, scope: scope, owned: owned) }.map { x in
            let fp = x.firedPrice.flatMap { $0.isFinite ? $0 : nil }, now_ = priceNow(x.key), c = cur(x.key)
            var parts = [t("crossedCard", ["clause": clause(x.direction, x.targetPrice ?? .nan, cur: c), "price": fp.map { money($0, c) } ?? "—"])]
            if let now_, fp == nil || abs(now_ - fp!) >= 0.005 { parts.append(t("nowAt", ["price": money(now_, c)])) }
            if let f = x.firedAt { parts.append(when(ms(f) ?? 0, now: now)) }
            return CrossingCard(id: x.id, symbol: x.key, title: t("crossed", ["sym": x.key]), parts: parts, note: x.note)
        }
    }

    /// `ptStaleHtml`: a target that ran out, asking once — keep going, let it go, or later.
    public struct StaleCard: Sendable, Equatable, Identifiable {
        public let id, symbol, title, body, note, keepLabel: String
        public let days: Int
    }
    public static func staleCards(_ all: [PriceTarget], seen: [String], scope: [String]?, owned: Set<String>, market: Bool,
                                  priceNow: (String) -> Double?, now: Double, cur: (String) -> Invest.Cur = { _ in Invest.usd }) -> [StaleCard] {
        guard market else { return [] }
        return stale(all, seen: seen, now: now).filter { inScope($0.key, scope: scope, owned: owned) }.map { x in
            let days = horizonOf(x)
            let c = cur(x.key)
            var body = t("staleBody", ["clause": clause(x.direction, x.targetPrice ?? .nan, cur: c),
                                       "date": x.expiresAt.map { Insights.fmtDate(String($0.prefix(10))) } ?? "—"])
            if let p = priceNow(x.key) { body += " " + t("staleNow", ["price": money(p, c)]) }
            return StaleCard(id: x.id, symbol: x.key, title: t("staleTitle", ["sym": x.key]), body: body, note: x.note,
                             keepLabel: t("staleKeep", ["when": horizonLabel(days)]), days: days)
        }
    }

    /// `ptDetailHtml`: the target block on the stock sheet.
    public struct DetailRow: Sendable, Equatable, Identifiable {
        public let id, title, sub: String
    }
    public enum Detail: Sendable, Equatable {
        /// Below Max: the targets stay, read-only, with the paused line.
        case paused([DetailRow])
        /// No live target: the set button, with the explainer only before the first target anywhere.
        case empty(hint: Bool)
        case live([DetailRow], canAdd: Bool)
        case none
    }
    public static func detail(_ symbol: String, all: [PriceTarget], market: Bool, priceNow: Double?, checkedAt: Double?, now: Double, cur: Invest.Cur = Invest.usd) -> Detail {
        let k = symbol.uppercased()
        func title(_ x: PriceTarget) -> String { dirLabel(x.direction) + " " + money(x.targetPrice ?? .nan, cur) }
        if !market {
            let mine = forSymbol(all, k).filter { $0.firedAt == nil }
            return mine.isEmpty ? .none : .paused(mine.map { DetailRow(id: $0.id, title: title($0), sub: "") })
        }
        let lv = live(all, symbol: k, now: now)
        if lv.isEmpty { return .empty(hint: all.isEmpty) }
        return .live(lv.map { x in
            let tp = x.targetPrice ?? .nan
            let gap = priceNow.map { t("toGo", ["amt": money(abs(tp - $0), cur), "pct": StockDetail.sPct((tp / $0 - 1) * 100, 1)]) } ?? ""
            let chk = checkedAt.map { when($0, now: now) } ?? ""
            return DetailRow(id: x.id, title: title(x), sub: [gap, chk].filter { !$0.isEmpty }.joined(separator: " · "))
        }, canAdd: lv.count < maxPerSymbol)
    }

    /// `ptSettingsHtml`'s state line: "watching · expires 11 Jan", "hit 21 Oct", "expired".
    public static func stateLine(_ x: PriceTarget, now: Double) -> String {
        if let f = x.firedAt { return t("stateHit", ["date": Insights.fmtDate(String(f.prefix(10)))]) }
        if expired(x, now: now) { return t("stateExpired") }
        return t("stateLive", ["date": x.expiresAt.map { Insights.fmtDate(String($0.prefix(10))) } ?? "—"])
    }

    /// `notifyCrossings`: several crossings in one sweep become ONE notification. `heldAt` is the
    /// clock time when quiet hours held the banner back (none natively until H4).
    public static func notification(_ hits: [Hit], heldAt: String? = nil, cur: (String) -> Invest.Cur = { _ in Invest.usd }) -> (title: String, body: String)? {
        guard let h = hits.first else { return nil }
        let n = hits.count - 1, c = cur(h.symbol)
        let v = ["sym": h.symbol, "price": money(h.price, c), "clause": clause(h.direction, h.target, cur: c), "n": "\(n)", "time": heldAt ?? ""]
        let title = n > 0 ? t("crossedMore", v) : t("crossed", v)
        let body = t(heldAt != nil ? (n > 0 ? "crossedBodyHeldMore" : "crossedBodyHeld") : (n > 0 ? "crossedBodyMore" : "crossedBody"), v)
        return (title, body)
    }

    // MARK: The ladder

    /// Four rungs, each faster than the last and each telling the server one more thing. A and B
    /// are identical from the server's side; C needs APNs (paid enrollment); D is never offered.
    public enum Rung: String, Sendable, CaseIterable { case a = "A", b = "B", c = "C", d = "D" }
    public enum RungBlock: Sendable, Equatable {
        /// Background App Refresh is off or restricted for Jade.
        case noBackground
        case needsEnrollment
        case notBuilt
    }
    /// `ptRungState`: selectable now, or shown and explained.
    public static func rungState(_ r: Rung, background: Bool) -> RungBlock? {
        switch r {
        case .a: nil
        case .b: background ? nil : .noBackground
        case .c: .needsEnrollment
        case .d: .notBuilt
        }
    }
    /// A stored letter that is not a rung reads as A (`ptRung`).
    public static func rung(stored: String?) -> Rung { stored.flatMap(Rung.init(rawValue:)) ?? .a }
    /// `ptRungEffective`: the rung actually in force — A when the chosen one cannot run.
    public static func effective(stored: String?, background: Bool) -> Rung {
        let r = rung(stored: stored)
        return rungState(r, background: background) == nil ? r : .a
    }
}

// MARK: - Per-device facts

/// The per-device, non-financial facts the web keeps in localStorage: when each symbol was last
/// checked, the alerts switch, the rung, whether the ladder was shown, which stale targets were
/// shrugged off. Never in the encrypted store, never synced.
public struct PriceTargetPrefs: @unchecked Sendable {
    let d: UserDefaults
    public init(_ d: UserDefaults = .standard) { self.d = d }

    /// "last checked" is per symbol: a sweep that resolved 3 of 4 has not checked the fourth.
    public func checkedAt(_ sym: String) -> Double? { (d.dictionary(forKey: "jade_pt_checked")?[sym.uppercased()] as? NSNumber)?.doubleValue }
    public func setChecked(_ syms: [String], at ms: Double) {
        var m = d.dictionary(forKey: "jade_pt_checked") ?? [:]
        for s in syms { m[s.uppercased()] = ms }
        d.set(m, forKey: "jade_pt_checked")
    }
    /// Alerts have their own switch, apart from any other notification.
    public var alertsOn: Bool {
        get { d.object(forKey: "jade_pt_alerts") as? Bool ?? true }
        nonmutating set { d.set(newValue, forKey: "jade_pt_alerts") }
    }
    public var storedRung: String? {
        get { d.string(forKey: "jade_pt_rung") }
        nonmutating set { d.set(PriceTargets.rung(stored: newValue).rawValue, forKey: "jade_pt_rung") }
    }
    public var ladderSeen: Bool {
        get { d.bool(forKey: "jade_pt_ladder") }
        nonmutating set { d.set(newValue, forKey: "jade_pt_ladder") }
    }
    public var staleSeen: [String] { d.stringArray(forKey: "jade_pt_stale") ?? [] }
    public func dismissStale(_ id: String) {
        var l = staleSeen
        if !l.contains(id) { l.append(id) }
        d.set(Array(l.suffix(50)), forKey: "jade_pt_stale")
    }
}

// MARK: - The table

extension JadeDB {
    /// The `price_targets` table, in stored order.
    public var priceTargets: [PriceTarget] { Self.table(rawObject, "price_targets").compactMap(PriceTarget.init(row:)) }

    /// `ptSave`'s write, after `PriceTargets.check` said ok. Saving resets the clock — on an edit
    /// too, since "set it again" is what the expiry line offers. Natively `created_at` moves with
    /// it (as `ptRenew` already does), so the horizon still reads back right; the web's edit leaves
    /// it behind and a 30-day edit of an old target is re-labelled 90 days.
    public func savingTarget(_ e: PriceTargets.Draft, price: Double, days: Int, now: Date = Date()) throws -> (db: JadeDB, id: String) {
        let nowMs = (now.timeIntervalSince1970 * 1000).rounded()
        var id = e.id ?? ""
        let fields: [String: Any] = ["symbol": e.symbol.uppercased(), "target_price": price, "direction": e.direction == "above" ? "above" : "below",
                                     "note": String(decoding: Array(e.note.utf16.prefix(200)), as: UTF16.self),
                                     "expires_at": PriceTargets.iso(nowMs + Double(days) * PriceTargets.dayMs),
                                     "created_at": PriceTargets.iso(nowMs)]
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "price_targets")
            if let eid = e.id, let i = t.firstIndex(where: { $0["id"] as? String == eid }) {
                for (k, v) in fields { t[i][k] = v }
            } else {
                var row = fields
                id = UUID().uuidString.lowercased()
                row["id"] = id; row["fired_at"] = NSNull()
                if let uid = Self.table(o, "profiles").first?["user_id"] { row["user_id"] = uid }
                t.append(row)
            }
            o["price_targets"] = t
        })
        return (next, id)
    }

    /// One patch per id, applied to the rows that exist. Returns the ids that were written.
    func patchingTargets(_ patches: [String: [String: Any]]) throws -> (db: JadeDB, ids: [String]) {
        var done: [String] = []
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "price_targets")
            for i in t.indices { if let id = t[i]["id"] as? String, let p = patches[id] { for (k, v) in p { t[i][k] = v }; done.append(id) } }
            o["price_targets"] = t
        })
        return (next, done)
    }

    /// `ptMarkFired`, for a whole sweep in one write: `fired_at` (the crossing's time) and the price.
    public func markingFired(_ hits: [PriceTargets.Hit]) throws -> (db: JadeDB, ids: [String]) {
        try patchingTargets(Dictionary(hits.map { ($0.id, ["fired_at": PriceTargets.iso($0.at), "fired_price": $0.price] as [String: Any]) },
                                       uniquingKeysWith: { a, _ in a }))
    }
    /// `ptAck`: dismisses the CARD; the target stays in the roll-up with its fired date.
    public func ackingTarget(_ id: String, now: Date = Date()) throws -> JadeDB {
        try patchingTargets([id: ["ack_at": JadeDB.isoNow(now)]]).db
    }
    /// `ptRenew`: another run of the target's OWN horizon, `created_at` moved with it.
    /// native diverges since 2026-10-27: with two OTHER live targets on the symbol a renewal would make
    /// a third, so the db comes back unchanged with `refused` set to the cap sentence.
    public func renewingTarget(_ id: String, now: Date = Date()) throws -> (db: JadeDB, days: Int, refused: String?)? {
        guard let x = priceTargets.first(where: { $0.id == id }) else { return nil }
        let nowMs0 = (now.timeIntervalSince1970 * 1000).rounded()
        if PriceTargets.live(priceTargets, symbol: x.key, now: nowMs0).filter({ $0.id != id }).count >= PriceTargets.maxPerSymbol {
            return (self, PriceTargets.horizonOf(x), PriceTargets.t("cap", ["n": "\(PriceTargets.maxPerSymbol)"]))
        }
        let days = PriceTargets.horizonOf(x), nowMs = (now.timeIntervalSince1970 * 1000).rounded()
        let r = try patchingTargets([id: ["expires_at": PriceTargets.iso(nowMs + Double(days) * PriceTargets.dayMs), "created_at": PriceTargets.iso(nowMs)]])
        return (r.db, days, nil)
    }
    /// `ptRemove`.
    public func removingTarget(_ id: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["price_targets"] = Self.table(o, "price_targets").filter { $0["id"] as? String != id }
        })
    }
}
