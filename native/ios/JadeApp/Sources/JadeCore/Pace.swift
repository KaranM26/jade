import Foundation

/// Overview's rhythm rail and pace curve (D5). Ported from `cycleRail`,
/// `cycleDailyTotals`, `typicalCurve`, `usualByNow` and `paceCardHtml` in
/// `web/app.html`, checked against `pace_vectors.json`.
///
/// One deliberate difference: every day is summed SIGNED, where the web abs()es
/// each row. Money back is stored negative (Credits.swift), so the web would count
/// a refund as more spending; here it nets out, the same as the cycle total does.
public enum Pace {
    /// Each day of a cycle, its spend. Excluded rows (own transfers, card bills) never count.
    public static func daily(_ txs: [Transaction], bounds: CycleBounds) -> [Double] {
        let s0 = bounds.start.serial
        // the web's guard against a bad range: at most 63 days
        var out = Array(repeating: 0.0, count: max(0, min(63, bounds.end.serial - s0 + 1)))
        for t in txs where t.excluded != true && bounds.contains(iso: t.date) {
            if let d = CalendarDay(iso: t.date), d.serial - s0 < out.count { out[d.serial - s0] += t.amount }
        }
        return out
    }

    /// What a normal cycle has spent by each day: the cumulative average of the last
    /// three completed cycles that had any spending. Nil under two — one past cycle
    /// is an anecdote, not a habit. A shorter cycle holds its final total.
    public static func typicalCurve(_ txs: [Transaction], rule: CycleRule, today: CalendarDay) -> [Double]? {
        // oldest first, as the web's c1, c2, c3: the order the sums are added in
        let series = [3, 2, 1].map { daily(txs, bounds: CycleBounds.offset($0, rule: rule, today: today)) }
            .filter { $0.contains { $0 > 0 } }
        guard series.count >= 2 else { return nil }
        let cum = series.map { a -> [Double] in var s = 0.0; return a.map { s += $0; return s } }
        let len = cum.map(\.count).max() ?? 0
        return (0..<len).map { i in cum.reduce(0) { $0 + $1[min(i, $1.count - 1)] } / Double(cum.count) }
    }

    /// The hero strip's "Usual": what a normal cycle had spent by today.
    public static func usualByNow(_ curve: [Double]?, days: CycleDays) -> Double? {
        guard let cv = curve, !cv.isEmpty else { return nil }
        return cv[min(days.passed - 1, cv.count - 1)]
    }

    // MARK: - The rail

    public struct Rail: Sendable, Equatable {
        public enum Kind: String, Sendable { case none, spent, heavy, today, future }
        public struct Bar: Sendable, Equatable { public let kind: Kind; public let height: Int }
        /// One per day of the cycle; height is a percentage, never under 8.
        public let bars: [Bar]
        /// Where "Today" is labelled, 0…100 — nil near the ends, where it would hit the dates.
        public let todayAt: Double?
    }

    /// "Which days were heavy." Nil while nothing is spent: a row of identical stubs is noise.
    /// `through` (walk finding 2): days after it, up to today, are drawn as not yet known, like the future.
    public static func rail(_ txs: [Transaction], days: CycleDays, today: CalendarDay, through: CalendarDay? = nil) -> Rail? {
        let vals = daily(txs, bounds: CycleBounds(start: days.start, end: days.end)).map { max(0, $0) }
        guard vals.contains(where: { $0 > 0 }) else { return nil }
        let top = max(vals.max() ?? 0, 1)
        let spentDays = vals.filter { $0 > 0 }
        let mean = spentDays.reduce(0, +) / Double(spentDays.count)
        let bars = vals.enumerated().map { i, v -> Rail.Bar in
            let s = days.start.serial + i
            let kind: Rail.Kind = s > today.serial || (through.map { s > $0.serial && s < today.serial } ?? false) ? .future : s == today.serial ? .today
                : v > mean * 1.8 ? .heavy : v > 0 ? .spent : .none
            return Rail.Bar(kind: kind, height: kind == .future ? 8 : max(8, Int((v / top * 100).rounded())))
        }
        let idx = today.serial - days.start.serial
        let pct = (idx >= 0 && idx < vals.count) ? (Double(idx) + 0.5) / Double(vals.count) * 100 : nil
        return Rail(bars: bars, todayAt: pct.flatMap { $0 > 18 && $0 < 82 ? $0 : nil })
    }

    // MARK: - The pace card

    public struct Card: Sendable, Equatable {
        public enum Mood: String, Sendable { case same, fast, slow }
        public let mood: Mood
        /// Spent so far this cycle, and what a normal cycle had spent by today.
        public let now: Double
        public let usual: Double
        /// How wide "about the same" is: €15, or 6% of usual if that is more.
        public let band: Double
        /// Today's rate carried to the end of the cycle.
        public let projected: Double
        /// Cumulative spend, one per day passed.
        public let actual: [Double]
        /// The usual curve, one per day of THIS cycle (a short history holds its last value).
        public let curve: [Double]
        /// The top of the chart: the highest of the three lines, plus 6% headroom.
        public let top: Double
        public var diff: Double { now - usual }
    }

    /// "Is this cycle unusual for me." Nil before day 3, without two past cycles, or
    /// when a normal cycle had spent nothing by today.
    public static func card(_ txs: [Transaction], days: CycleDays, curve: [Double]?, currency: String? = nil) -> Card? {
        guard days.isCurrent, days.passed >= 3, let cv = curve, !cv.isEmpty else { return nil }
        var run = 0.0
        let act = daily(txs, bounds: CycleBounds(start: days.start, end: days.end))
            .map { run += $0; return run }.prefix(days.passed)
        let now = act.last ?? 0
        let usual = cv[min(days.passed - 1, cv.count - 1)]
        guard usual > 0 else { return nil }
        let diff = now - usual
        // a band, not a threshold: "the same" has to have width or the copy flips on a single coffee
        let band = max(FX.threshold(15, currency: currency), usual * 0.06)
        let mood: Card.Mood = abs(diff) < band ? .same : diff > 0 ? .fast : .slow
        let proj = now / Double(days.passed) * Double(days.total)
        let curve = (0..<days.total).map { cv[min($0, cv.count - 1)] }
        let top = max(curve.last ?? 0, proj, now, 1) * 1.06
        return Card(mood: mood, now: now, usual: usual, band: band, projected: proj,
                    actual: Array(act), curve: curve, top: top)
    }
}

/// The pace card's words — here rather than in the view so the vector test checks them.
public struct PaceCopy: Sendable {
    static let templates = [
        "pace.title.fast": "You're spending faster than usual by now.",
        "pace.title.slow": "You're spending slower than usual by now.",
        "pace.title.same": "You're spending about as usual by now.",
        "pace.sub.more": "{amt} more than usual by day {n}.", "pace.sub.less": "{amt} less than usual by day {n}.",
        "pace.sub.same": "Within {amt} of what you usually spend.",
        "pace.projected": "At this rate: {amt}",
    ]
    public let title, sub, projected: String

    public init(card c: Pace.Card, days: CycleDays, currency: String) {
        func fill(_ k: String, _ v: [String: String]) -> String {
            v.reduce(L10n.web(k, english: Self.templates[k]!)) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
        }
        title = fill("pace.title.\(c.mood.rawValue)", [:])
        sub = c.mood == .same ? fill("pace.sub.same", ["amt": currency + Money.num(c.band, 0)])
            : fill(c.mood == .fast ? "pace.sub.more" : "pace.sub.less",
                   ["amt": currency + Money.num(abs(c.diff), 0), "n": "\(days.passed)"])
        projected = fill("pace.projected", ["amt": Money.text(c.projected, currency)])
    }
}

/// The arrangeable band of Overview ("Customise this screen"). Port of
/// `cycleCards` / `toggleCycleCard` / `moveCycleCard`. Stored as {order, off} rather
/// than "what is visible", so a card added in a later build arrives visible at the
/// end instead of hidden from everyone who ever opened the editor.
public struct CardLayout<Key: CardKey>: Codable, Sendable, Equatable {
    public private(set) var order: [Key]
    public private(set) var off: [Key]

    public static var standard: CardLayout<Key> { CardLayout(order: Key.allCases, off: []) }

    /// Unknown keys dropped, missing ones appended — whatever was saved, every card appears once.
    public init(order: [Key], off: [Key]) {
        var seen = Set<Key>()
        let saved = order.filter { seen.insert($0).inserted }
        self.order = saved + Key.allCases.filter { !seen.contains($0) }
        self.off = Key.allCases.filter { off.contains($0) }
    }

    /// Tolerant of anything on disk: a key from a newer or older build is skipped, not fatal.
    public init(json: Data?) {
        let raw = json.flatMap { try? JSONDecoder().decode(CardLayoutRaw.self, from: $0) }
        self.init(order: (raw?.order ?? []).compactMap(Key.init(rawValue:)),
                  off: (raw?.off ?? []).compactMap(Key.init(rawValue:)))
    }

    public var visible: [Key] { order.filter { !off.contains($0) } }
    public func isOn(_ k: Key) -> Bool { !off.contains(k) }

    public mutating func toggle(_ k: Key) {
        if let i = off.firstIndex(of: k) { off.remove(at: i) } else { off.append(k) }
    }

    public mutating func move(_ i: Int, by dir: Int) {
        let j = i + dir
        guard order.indices.contains(i), order.indices.contains(j) else { return }
        order.swapAt(i, j)
    }
}

/// What `CardLayout(json:)` reads: plain strings, so unknown keys are skipped rather than fatal.
private struct CardLayoutRaw: Decodable { var order: [String]?; var off: [String]? }

/// A card a screen lets the user hide or move.
public protocol CardKey: RawRepresentable, Codable, CaseIterable, Hashable, Sendable where RawValue == String, AllCases == [Self] {
    var label: String { get }
}

public enum OverviewCardKey: String, CardKey {
    case pace, recent, insights, summary, spending, ledger
    public var label: String {
        switch self {
        case .pace: return String(localized: "Spending pace")
        case .recent: return String(localized: "Recent transactions")
        case .insights: return String(localized: "Insights")
        case .summary: return String(localized: "Cycle summary")
        case .spending: return String(localized: "Where it goes")
        case .ledger: return String(localized: "Income and fixed costs")
        }
    }
}
public typealias OverviewCards = CardLayout<OverviewCardKey>

/// History's sections (Karan, 2026-10-29: customisable like the Overview). "This cycle" holds
/// the cycle picker; hidden, the rest show the current cycle.
/// Flow 16 (D-research-2 H1, H3): the case order IS the default order, so History opens on the month,
/// where it went, then the payments; the four charts come after, each one tap away. Someone who saved
/// a layout keeps its order and hidden sections, except that the charts always come last (`settled`);
/// raw values never change, so stored layouts still decode.
public enum HistoryCardKey: String, CardKey {
    case cycle, whereItGoes, transactions, incomeVsSpending, overTime, compare, byMerchant
    public var label: String {
        switch self {
        case .cycle: return String(localized: "This cycle")
        case .whereItGoes: return String(localized: "Where it went")
        case .transactions: return String(localized: "Transactions")
        case .incomeVsSpending: return String(localized: "Money in and out, month by month")
        case .overTime: return String(localized: "Spending over time")
        case .compare: return String(localized: "Compare categories")
        case .byMerchant: return String(localized: "By shop")
        }
    }
    /// H3: shown as a row under "More charts" that opens the chart, not drawn in place.
    public var isChart: Bool { [.incomeVsSpending, .overTime, .compare, .byMerchant].contains(self) }
    /// The default order before Flow 16 (cafbbfa8). Saved as it was, it is read as the new default.
    public static let oldDefault: [HistoryCardKey] = [.overTime, .incomeVsSpending, .compare, .cycle, .whereItGoes, .byMerchant, .transactions]

    /// 2026-12-31 (Karan: "the other charts should not be the first thing a user sees"): what History
    /// draws, top to bottom. "This cycle" is two pieces, the picker and the month's figures; when "Where it
    /// went" comes straight after it and has something to show, the chart sits between them. With nothing
    /// spent the figures come first, so they never sit under an empty chart. "More charts" is always last.
    public static func slots(_ visible: [HistoryCardKey], nothingSpent: Bool) -> [HistorySlot] {
        let rest = visible.filter { !$0.isChart }, charts = visible.filter(\.isChart)
        var out: [HistorySlot] = []
        var i = 0
        while i < rest.count {
            if rest[i] == .cycle {
                out.append(.picker)
                if !nothingSpent, i + 1 < rest.count, rest[i + 1] == .whereItGoes {
                    out += [.card(.whereItGoes), .figures]
                    i += 2
                    continue
                }
                out.append(.figures)
            } else {
                out.append(.card(rest[i]))
            }
            i += 1
        }
        if !charts.isEmpty { out.append(.moreCharts(charts)) }
        return out
    }
}

/// One piece of History, in the order `HistoryCardKey.slots` gives.
public enum HistorySlot: Hashable, Sendable {
    case picker, figures
    case card(HistoryCardKey)
    case moreCharts([HistoryCardKey])
}

extension CardLayout where Key == HistoryCardKey {
    /// History as saved, settled: the pre-Flow 16 default becomes the new default, and the charts go after
    /// the other sections (their own order kept), so a saved layout cannot put "More charts" on top.
    /// Hidden sections stay hidden. Raw values are unchanged, so every stored layout still decodes.
    public var settled: HistoryCards {
        let o = order == HistoryCardKey.oldDefault ? HistoryCardKey.allCases : order
        return HistoryCards(order: o.filter { !$0.isChart } + o.filter(\.isChart), off: off)
    }
}
public typealias HistoryCards = CardLayout<HistoryCardKey>
