import Foundation

// ══════════════════════════════════════════════════════════════════════
// The History tab's numbers: one cycle's summary, its transactions, and
// "Where it goes" — the category split read against what is USUAL for this
// point in a cycle. Ported from renderHistory() / usualCats() /
// cycleCatDaily() in web/app.html and checked against history_vectors.json
// (scratchpad/gen_history_vectors.mjs), which lifts the web's inline slice
// and verdict lines verbatim.
//
// Offsets match CycleBounds: 0 is the current cycle (the web's c4), 3 the
// oldest shown (c1).
// ══════════════════════════════════════════════════════════════════════

public enum History {
    public static let cyclesShown = 4

    public struct Summary: Sendable, Equatable {
        public let offset: Int
        public let bounds: CycleBounds
        public let days: CycleDays
        public let spent: Double
        public let budget: Double
        public let income: Double
        /// "Sept 1 – Sept 30", as the web labels a cycle.
        public var period: String { AskContext.periodLabel(bounds) }
    }

    public static func summary(db: JadeDB, offset: Int, today: CalendarDay) -> Summary? {
        guard let p = db.profile else { return nil }
        let bounds = CycleBounds.offset(offset, rule: db.cycleRule, today: today)
        let b = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
        return Summary(offset: offset, bounds: bounds, days: CycleDays.of(bounds, isCurrent: offset == 0, today: today),
                       spent: t.spent, budget: t.income, income: t.income)   // D-founder-28: compared with what came in
    }

    /// Every row in the cycle's window, newest first — excluded rows included,
    /// because this is the list of what happened, not the spend total.
    public static func transactions(db: JadeDB, offset: Int, today: CalendarDay) -> [Transaction] {
        guard let p = db.profile else { return [] }
        let bounds = CycleBounds.offset(offset, rule: db.cycleRule, today: today)
        return AskContext.loadOrder(db.transactions).filter { bounds.contains(iso: $0.date) }
    }

    /// H2: the payments list shows this many newest first, then "Show all".
    public static let firstPayments = 10

    /// H4 (Flow 16): "By shop" over the cycle the screen shows, with exactly the rows Money in and Money out
    /// count (`Cycle.totals`): not excluded, inside the cycle, in the user's own currency, and for spending a
    /// counted category. So the shops add up to the same cycle's Money out, and the received side to Money in.
    public static func shops(db: JadeDB, offset: Int, today: CalendarDay) -> (bucket: HistoryCharts.Bucket, period: HistoryCharts.Period)? {
        guard let p = db.profile else { return nil }
        let bounds = CycleBounds.offset(offset, rule: db.cycleRule, today: today)
        let base = FX.base(Budget(profile: p).currency)
        func own(_ c: String?) -> Bool { (FX.code(c) ?? base) == base }
        let counted = Set(db.categoryKeys)
        let label = AskContext.periodLabel(bounds)
        let bucket = HistoryCharts.Bucket(short: label, label: label, start: bounds.start.iso, end: bounds.end.iso, total: 0)
        let all = HistoryCharts.period(bucket, transactions: db.transactions, incomes: db.incomes)
        return (bucket, HistoryCharts.Period(expenses: all.expenses.filter { own($0.currency) && counted.contains($0.category) },
                                             incomes: all.incomes.filter { own($0.currency) }))
    }

    // MARK: - Where it goes

    public struct Slice: Sendable, Equatable {
        /// nil for the merged "Smaller categories" slice, whose members are `keys`.
        public let key: String?
        public let keys: [String]?
        public let label: String
        public let total: Double
        /// What this slice usually is by this day of a cycle; nil when unknowable.
        public let usual: Double?
    }

    public enum Note: Sendable, Equatable {
        case more(amount: Double, category: String)
        case less(amount: Double, category: String)
        case steady

        public func sentence(currency cur: String) -> String {
            switch self {
            case .more(let a, let c): return String(localized: "\(cur)\(Money.num(a, 0)) more than usual on \(c)")
            case .less(let a, let c): return String(localized: "\(cur)\(Money.num(a, 0)) less than usual on \(c)")
            case .steady: return String(localized: "Every category is close to its usual.")
            }
        }
    }

    public struct WhereItGoes: Sendable, Equatable {
        public let slices: [Slice]
        public let total: Double
        public let usual: [String: Double]?
        public let note: Note?
        /// What a share is OF: the cycle total — unless money back made a category net
        /// negative (natively a refund nets out; the web's abs() never lets this happen).
        /// Then it is the sum of the slices drawn, or a −€24 cycle reads "281000%".
        public var shareBase: Double = 0
    }

    public static func whereItGoes(db: JadeDB, offset: Int, today: CalendarDay) -> WhereItGoes? {
        guard let p = db.profile else { return nil }
        let b = Budget(profile: p)
        let bounds = CycleBounds.offset(offset, rule: db.cycleRule, today: today)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds, budget: b, categoryKeys: db.categoryKeys)
        let dTotal = t.spent

        struct Row { let i: Int; let key: String; let label: String; let total: Double }
        var rows: [Row] = []
        for (i, c) in AskContext.chartCategories(db: db, budget: b).enumerated() {
            let v = t.byCategory[c.key] ?? 0
            if v > 0 { rows.append(Row(i: i, key: c.key, label: c.label, total: v)) }
        }
        rows.sort { $0.total != $1.total ? $0.total > $1.total : $0.i < $1.i }     // JS sort is stable
        let anyNegative = AskContext.chartCategories(db: db, budget: b).contains { (t.byCategory[$0.key] ?? 0) < 0 }
        let base = anyNegative ? rows.reduce(0) { $0 + $1.total } : dTotal

        var raw: [(key: String?, keys: [String]?, label: String, total: Double)] =
            rows.map { (key: $0.key, keys: nil, label: $0.label, total: $0.total) }
        let small = raw.filter { $0.total < base * 0.03 }
        if small.count > 1 {
            // merge the tail — never as "Other", which is a real category
            raw = raw.filter { $0.total >= base * 0.03 }
            raw.append((key: nil, keys: small.compactMap(\.key), label: String(localized: "Smaller categories"),
                        total: (small.reduce(0) { $0 + $1.total } * 100).rounded() / 100))
        }

        // walk finding 2 (Design 2026-12-26): after a statement that ends early, no "€203 less than usual": it would
        // compare a few days of data with a full month
        let ended = offset == 0 && DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today) != nil
        let u = ended ? nil : usual(db: db, offset: offset, today: today)
        func usualFor(_ s: (key: String?, keys: [String]?, label: String, total: Double)) -> Double? {
            guard let u else { return nil }
            let keys = s.keys ?? (s.key.map { [$0] } ?? [])
            guard !keys.isEmpty else { return nil }
            return keys.reduce(0) { $0 + (u[$1] ?? 0) }
        }
        let slices = raw.map { Slice(key: $0.key, keys: $0.keys, label: $0.label, total: $0.total, usual: usualFor($0)) }

        // the pinned annotation: the single biggest move, only if worth a sentence
        let devs = slices.compactMap { s -> (Slice, Double, Double)? in
            guard let us = s.usual, us > 0 else { return nil }
            return (s, us, s.total - us)
        }
        var top: (Slice, Double, Double)?
        for d in devs where top == nil || abs(d.2) > abs(top!.2) { top = d }   // first of equals wins, as a stable sort does
        var note: Note?
        if let (s, us, diff) = top, abs(diff) >= max(FX.threshold(12, currency: p.currency), us * 0.12) {
            note = diff > 0 ? .more(amount: abs(diff), category: s.label) : .less(amount: abs(diff), category: s.label)
        } else if u != nil {
            note = .steady
        }
        var out = WhereItGoes(slices: slices, total: dTotal, usual: u, note: note)
        out.shareBase = base
        return out
    }

    /// `usualCats(showCid)`: for each category, the average of the OTHER
    /// complete cycles' cumulative spend at the same day index. nil when fewer
    /// than two such cycles had any spending: an empty cycle is left out, not averaged in as zero
    /// (D-engineering-9, pilot fixes group 4), as `Pace.typicalCurve` already does.
    public static func usual(db: JadeDB, offset: Int, today: CalendarDay) -> [String: Double]? {
        guard let p = db.profile else { return nil }
        // c1, c2, c3 in that order (offsets 3, 2, 1), minus the one shown.
        let ids = [3, 2, 1].filter { $0 != offset }
        guard ids.count >= 2 else { return nil }
        let rule = db.cycleRule
        let series = ids.map { catDaily(transactions: db.transactions, bounds: CycleBounds.offset($0, rule: rule, today: today)) }
            .filter { !$0.isEmpty }
        guard series.count >= 2 else { return nil }
        let shown = CycleDays.of(CycleBounds.offset(offset, rule: rule, today: today), isCurrent: offset == 0, today: today)
        let day = (shown.isCurrent ? shown.passed : shown.total) - 1
        var out: [String: Double] = [:]
        var order: [String] = []
        for s in series {
            for (k, a) in s.sorted(by: { $0.key < $1.key }) {
                if out[k] == nil { order.append(k) }
                out[k, default: 0] += a[max(0, min(day, a.count - 1))]
            }
        }
        for k in order { out[k] = out[k]! / Double(series.count) }
        return out
    }

    /// `cycleCatDaily(c)`: per category, the running total of |amount| for
    /// each day of the cycle (capped at 63 days, as the web is).
    static func catDaily(transactions: [Transaction], bounds: CycleBounds) -> [String: [Double]] {
        let n = min(bounds.end.serial - bounds.start.serial + 1, 63)
        guard n > 0 else { return [:] }
        var daily: [String: [Double]] = [:]
        for t in transactions where t.excluded != true && bounds.contains(iso: t.date) {
            guard let d = CalendarDay(iso: t.date) else { continue }
            let i = d.serial - bounds.start.serial
            guard i >= 0 && i < n else { continue }
            daily[t.category, default: Array(repeating: 0, count: n)][i] += t.amount   // signed: money back nets out
        }
        return daily.mapValues { a in
            var s = 0.0
            return a.map { s += $0; return s }
        }
    }
}
