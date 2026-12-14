import Foundation

// ══════════════════════════════════════════════════════════════════════
// History's charts (E1): spending over time with its period detail, income
// vs spending per cycle, and the category comparison. Ported from
// bucketSpending() / bucketRange() / openPeriodDetail() and the inline blocks
// of renderHistory() in web/app.html; checked against
// history_charts_vectors.json (scratchpad/gen_history_charts_vectors.mjs
// lifts those blocks verbatim).
//
// One native fix, pinned in HistoryChartsTests: the "kept / short" verdict
// counts only complete cycles with something imported in them. Statements come
// in whole (debits AND credits — decided 2026-10-22), so a cycle with spending
// and no income really was short and says so; a cycle with NOTHING in it is
// one that was never imported, and the web counted it as a loss of the fixed
// costs plus the invest goal ("€3240 short" for a user with no data at all).
// ══════════════════════════════════════════════════════════════════════

public enum HistoryCharts {
    public enum Range: String, CaseIterable, Sendable, Identifiable {
        case week, month, sixMonths = "6m", year
        public var id: String { rawValue }
        public var pill: String { ["week": String(localized: "Week"), "month": String(localized: "Month"), "6m": "6M", "year": String(localized: "Year")][rawValue]! }
        public var span: String { ["week": String(localized: "last 7 days"), "month": String(localized: "last 30 days"), "6m": String(localized: "last 6 months"), "year": String(localized: "last 12 months")][rawValue]! }
        public var byMonth: Bool { self == .sixMonths || self == .year }
    }

    /// One bar: its short axis label, its whole-euro total, and the calendar range it covers.
    public struct Bucket: Sendable, Equatable, Identifiable {
        public let short: String, label: String
        public let start: String, end: String
        public let total: Int
        public var id: String { start }
    }

    public struct Spending: Sendable, Equatable {
        public let range: Range
        public let buckets: [Bucket]
        public var total: Int { buckets.reduce(0) { $0 + $1.total } }
        /// The burn rate the bars can't state on their own.
        public func verdict(currency: String) -> String {
            let avg = buckets.isEmpty ? 0 : Double(total) / Double(buckets.count)
            return range.byMonth ? String(localized: "Averaging \(currency)\(Money.num(avg, 0)) a month.") : String(localized: "Averaging \(currency)\(Money.num(avg, 0)) a day.")
        }
    }

    static let weekdays = [String(localized: "Sunday"), String(localized: "Monday"), String(localized: "Tuesday"), String(localized: "Wednesday"), String(localized: "Thursday"), String(localized: "Friday"), String(localized: "Saturday")]
    static let months = [String(localized: "January"), String(localized: "February"), String(localized: "March"), String(localized: "April"), String(localized: "May"), String(localized: "June"), String(localized: "July"), String(localized: "August"), String(localized: "September"), String(localized: "October"), String(localized: "November"), String(localized: "December")]
    static func weekday(_ d: CalendarDay) -> Int { ((d.serial - CalendarDay(year: 1970, month: 1, day: 1).serial) % 7 + 7 + 4) % 7 }
    /// `Math.round` for the positive sums here (a half rounds up).
    static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// `bucketSpending` + `bucketRange`: days ending today, or calendar months ending this one.
    /// Signed, unlike the web's abs(): money back (refunds, friends paying back) nets out.
    public static func spending(_ range: Range, transactions: [Transaction], today: CalendarDay) -> Spending {
        var buckets: [Bucket] = []
        let counted = transactions.filter { $0.excluded != true }
        if range.byMonth {
            let n = range == .year ? 12 : 6
            for i in stride(from: n - 1, through: 0, by: -1) {
                let first = CalendarDay.rolled(year: today.year, month: today.month - i, day: 1)
                let last = CalendarDay.rolled(year: first.year, month: first.month + 1, day: 0)
                let ym = String(first.iso.prefix(7))
                let sum = counted.filter { $0.date.prefix(7) == ym }.reduce(0.0) { (s: Double, t: Transaction) in s + t.amount }
                buckets.append(Bucket(short: DayText.short[first.month - 1], label: "\(months[first.month - 1]) \(first.year)",
                                      start: first.iso, end: last.iso, total: jsRound(sum)))
            }
        } else {
            let n = range == .week ? 7 : 30
            for i in stride(from: n - 1, through: 0, by: -1) {
                let d = CalendarDay(serial: today.serial - i)
                let sum = counted.filter { $0.date == d.iso }.reduce(0.0) { (s: Double, t: Transaction) in s + t.amount }
                let wd = weekdays[weekday(d)]
                buckets.append(Bucket(short: range == .week ? String(wd.prefix(L10n.isGerman ? 2 : 3)) : String(d.day),   // "Mo", "Mon"
                                      label: L10n.isGerman ? "\(wd), \(d.day). \(months[d.month - 1])" : "\(wd), \(d.day) \(months[d.month - 1])", start: d.iso, end: d.iso, total: jsRound(sum)))
            }
        }
        return Spending(range: range, buckets: buckets)
    }

    /// `openPeriodDetail`: what was spent and received in one bar's range, newest first.
    public struct Period: Sendable, Equatable {
        public let expenses: [Transaction]
        public let incomes: [IncomeEntry]
        public var spent: Double { expenses.reduce(0) { $0 + $1.amount } }
        public var received: Double { incomes.reduce(0) { $0 + $1.amount } }
    }

    public static func period(_ b: Bucket, transactions: [Transaction], incomes: [IncomeEntry]) -> Period {
        let inR = { (d: String) in d >= b.start && d <= b.end }
        func newest<T>(_ rows: [T], _ date: (T) -> String) -> [T] {
            rows.enumerated().sorted { date($0.element) != date($1.element) ? date($0.element) > date($1.element) : $0.offset < $1.offset }.map(\.element)
        }
        return Period(expenses: newest(transactions.filter { $0.excluded != true && inR($0.date) }, \.date),
                      incomes: newest(incomes.filter { $0.excluded != true && inR($0.date) }, \.date))
    }

    // MARK: - Per cycle: income vs spending, and the category comparison

    public struct CycleColumn: Sendable, Equatable, Identifiable {
        public let offset: Int
        /// "Jul 1", or "Current".
        public let label: String
        public let spent: Double
        /// Whole euros, as charted.
        public let income: Int, outflow: Int
        public let saved: Double
        /// D-founder-24: the out side split by group (the month chart's stacked bar).
        public var bills: Double = 0, everyday: Double = 0
        /// Anything imported in this cycle, either side. A cycle with none is unknown, not a loss.
        public let hasData: Bool
        public var id: Int { offset }
    }

    public struct Comparison: Sendable, Equatable {
        public enum Verdict: Sendable, Equatable { case steady(String), rose(String, Double), fell(String, Double) }
        /// Up to six biggest categories across the four cycles, biggest first.
        public let keys: [String]
        public let labels: [String: String]
        /// Per key, oldest cycle first, whole euros.
        public let series: [String: [Int]]
        public let verdict: Verdict?
        /// Shown by default: the first three.
        public var shownByDefault: Set<String> { Set(keys.prefix(3)) }
    }

    public struct Cycles: Sendable, Equatable {
        /// Oldest first, the current cycle last.
        public let columns: [CycleColumn]
        public let comparison: Comparison
        /// Whether the complete cycles kept money overall (the verdict's colour).
        public var kept: Bool { columns.dropLast().filter(\.hasData).reduce(0) { $0 + $1.saved } >= 0 }
        /// "You kept €X across your last N complete cycles." — nil when no complete cycle has data.
        public func verdict(currency: String) -> String? {
            let done = columns.dropLast().filter(\.hasData)
            guard !done.isEmpty else { return nil }
            let total = done.reduce(0) { $0 + $1.saved }
            let amt = currency + Money.num(abs(total), 0)
            return total >= 0 ? String(localized: "You kept \(amt) across your last \(done.count) complete cycles.")
                              : String(localized: "You were \(amt) short across your last \(done.count) complete cycles.")
        }
    }

    public static func cycles(db: JadeDB, today: CalendarDay) -> Cycles? {
        guard let p = db.profile else { return nil }
        let b = Budget(profile: p)
        let cats = AskContext.chartCategories(db: db, budget: b)
        let order = cats.map(\.key), names = Dictionary(cats.map { ($0.key, $0.label) }, uniquingKeysWith: { a, _ in a })
        let rule = db.cycleRule
        var columns: [CycleColumn] = [], perCycle: [[String: Double]] = []
        for offset in stride(from: History.cyclesShown - 1, through: 0, by: -1) {
            let bounds = CycleBounds.offset(offset, rule: rule, today: today)
            let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
            let fixedOut = 0.0   // ledger (D-founder-24): left over = in − out; the plan is never subtracted
            let saved = ((t.income - fixedOut - t.spent) * 100 + 0.5).rounded(.down) / 100
            let label = offset == 0 ? String(localized: "Current") : AskContext.periodLabel(bounds).components(separatedBy: "–")[0].trimmingCharacters(in: .whitespaces)
            columns.append(CycleColumn(offset: offset, label: label, spent: t.spent, income: jsRound(t.income),
                                       outflow: jsRound(t.spent + fixedOut), saved: saved,
                                       hasData: db.incomes.contains { $0.excluded != true && bounds.contains(iso: $0.date) }
                                           || db.transactions.contains { $0.excluded != true && bounds.contains(iso: $0.date) }))
            var bills = 0.0, everyday = 0.0
            for (k, v) in t.byCategory { if Categories.group(k, overrides: p.categoryGroups) == .bills { bills += v } else { everyday += v } }
            columns[columns.count - 1].bills = (bills * 100).rounded() / 100
            columns[columns.count - 1].everyday = (everyday * 100).rounded() / 100
            perCycle.append(t.byCategory)
        }
        // biggest categories across all four cycles; JS sort is stable, so ties keep category order
        var all: [String: Double] = [:]
        for c in perCycle { for k in order { all[k, default: 0] += c[k] ?? 0 } }
        let keys = order.enumerated().filter { (all[$0.element] ?? 0) > 0 }
            .sorted { all[$0.element]! != all[$1.element]! ? all[$0.element]! > all[$1.element]! : $0.offset < $1.offset }
            .prefix(6).map(\.element)
        var series: [String: [Int]] = [:]
        for k in keys { series[k] = perCycle.map { jsRound($0[k] ?? 0) } }
        // how the biggest moved between the two most recent COMPLETE cycles — never against the current one
        var verdict: Comparison.Verdict?
        if let k = keys.first, perCycle.count >= 3 {
            let at = { (i: Int) in perCycle[i][k] ?? 0 }
            let ci = perCycle.count - 2, pi = perCycle.count - 3
            let d = at(ci) - at(pi), name = names[k] ?? k
            verdict = abs(d) < max(FX.threshold(10, currency: p.currency), at(pi) * 0.08) ? .steady(name) : d > 0 ? .rose(name, abs(d)) : .fell(name, abs(d))
        }
        return Cycles(columns: columns, comparison: Comparison(keys: keys, labels: names.filter { keys.contains($0.key) }, series: series, verdict: verdict))
    }

    /// `donutDrill`: one slice's transactions in that cycle, newest first.
    public static func drill(_ slice: History.Slice, db: JadeDB, offset: Int, today: CalendarDay) -> [Transaction] {
        let keys = Set(slice.keys ?? slice.key.map { [$0] } ?? [])
        return History.transactions(db: db, offset: offset, today: today).filter { $0.excluded != true && keys.contains($0.category) }
    }
}

extension HistoryCharts.Comparison.Verdict {
    public func sentence(currency: String) -> String {
        switch self {
        case .steady(let c): return String(localized: "\(c) is holding steady.")
        case .rose(let c, let a): return String(localized: "\(c) rose \(currency)\(Money.num(a, 0)) last cycle.")
        case .fell(let c, let a): return String(localized: "\(c) fell \(currency)\(Money.num(a, 0)) last cycle.")
        }
    }
}
