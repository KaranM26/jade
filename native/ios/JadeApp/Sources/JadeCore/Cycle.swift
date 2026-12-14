import Foundation

/// The spending cycle: not a calendar month, but the window between two of the
/// user's own cycle days. Ported from `cycleBoundsOffset()` / `cycleDaysInfo()`
/// in `web/app.html` and checked against vectors generated from it.
/// Where each cycle starts: the nominal `day` of the month, or the earlier day a salary
/// actually landed (`Payday.rule`). `arrivals` is keyed "YYYY-MM" of the NOMINAL start's month.
public struct CycleRule: Sendable, Equatable {
    public var day: Int
    public var arrivals: [String: CalendarDay]
    /// The day the user joined (`Profile.firstCycleFrom`): the cycle it falls in starts there.
    public var firstFrom: CalendarDay?
    public init(day: Int, arrivals: [String: CalendarDay] = [:], firstFrom: CalendarDay? = nil) {
        self.day = day; self.arrivals = arrivals; self.firstFrom = firstFrom
    }

    public static func key(year: Int, month: Int) -> String {
        var y = year, m = month
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        return String(format: "%04d-%02d", y, m)
    }
    /// D-founder-32 (2026-12-14): a pay day past the month's end is that month's last day (31 = "last day of the
    /// month"); it no longer rolls into the next month (day 31 in February was 3 March).
    public func nominal(year: Int, month: Int) -> CalendarDay {
        let first = CalendarDay.rolled(year: year, month: month, day: 1), next = CalendarDay.rolled(year: year, month: month + 1, day: 1)
        return CalendarDay(serial: first.serial + min(day, next.serial - first.serial) - 1)
    }
    public func start(year: Int, month: Int) -> CalendarDay {
        arrivals.isEmpty ? nominal(year: year, month: month) : (arrivals[Self.key(year: year, month: month)] ?? nominal(year: year, month: month))
    }
}

public struct CycleBounds: Sendable, Equatable {
    public let start: CalendarDay
    public let end: CalendarDay
    /// The first cycle's part of a full one (days it has ÷ days the cycle has), else 1. The
    /// budget is cut by it (`Budget.sharing`), so joining on the 29th is not a month's money
    /// over three days.
    public var share: Double = 1

    public static func offset(_ offset: Int, cycleDay: Int, today: CalendarDay) -> CycleBounds {
        CycleBounds.offset(offset, rule: CycleRule(day: cycleDay), today: today)
    }

    /// `offset` 0 is the current cycle, 1 the previous, and so on.
    ///
    /// The `today.day < day` step is the one that matters: on the 3rd with a
    /// cycle day of 15, you are still inside the cycle that began LAST month, and
    /// forgetting it dates every number in the app to the wrong window. A learned
    /// early arrival can only pull the NEXT cycle's start forward into today, never
    /// push one back — so a cycle that is already closed never reopens.
    public static func offset(_ offset: Int, rule: CycleRule, today: CalendarDay) -> CycleBounds {
        var y = today.year, m = today.month
        if today.day < rule.day { m -= 1; if m < 1 { m = 12; y -= 1 } }
        if rule.start(year: y, month: m + 1).serial <= today.serial { m += 1 }
        m -= offset
        while m < 1 { m += 12; y -= 1 }
        // Both ends go through the same JS-style rollover; see CalendarDay.rolled.
        let start = rule.start(year: y, month: m), end = CalendarDay(serial: rule.start(year: y, month: m + 1).serial - 1)
        // The cycle the user joined in starts on the day they joined.
        if let f = rule.firstFrom, f.serial > start.serial, f.serial <= end.serial {
            return CycleBounds(start: f, end: end, share: Double(end.serial - f.serial + 1) / Double(end.serial - start.serial + 1))
        }
        return CycleBounds(start: start, end: end)
    }

    public func contains(iso: String) -> Bool {
        // Lexical, on the ISO strings, exactly as the JS filter does.
        iso >= start.iso && iso <= end.iso
    }
}

public struct CycleDays: Sendable, Equatable {
    public let total: Int
    public let passed: Int
    public let left: Int
    public let isCurrent: Bool
    public let start: CalendarDay
    public let end: CalendarDay

    /// `left` counts TODAY as still available — `total - passed + 1`. That is
    /// deliberate and it is what makes the per-day figure spendable rather than
    /// theoretical: on the last day you have one day left, not zero.
    /// The last day of the current cycle, where per-day IS per-cycle. It changes
    /// how two of the hero's three forms read, so it is decided here rather than
    /// re-derived in each view that needs it.
    public var isLastDay: Bool { isCurrent && left <= 1 }

    public static func of(_ bounds: CycleBounds, isCurrent: Bool, today: CalendarDay) -> CycleDays {
        let total = bounds.end.serial - bounds.start.serial + 1
        guard isCurrent else {
            return CycleDays(total: total, passed: total, left: 0, isCurrent: false,
                             start: bounds.start, end: bounds.end)
        }
        let raw = today.serial - bounds.start.serial + 1
        let passed = max(1, min(total, raw))
        return CycleDays(total: total, passed: passed, left: max(0, total - passed + 1),
                         isCurrent: true, start: bounds.start, end: bounds.end)
    }
}

public struct CycleTotals: Sendable, Equatable {
    /// Total discretionary spend in the window.
    public let spent: Double
    /// Per built-in category key, in `Categories.builtIn` order.
    public let byCategory: [String: Double]
    public let income: Double
}

public enum Cycle {
    /// Sum of the cycle's spending, matching `getCycleTotals()` including its
    /// rounding: each category is rounded to cents FIRST and the sum rounded
    /// after, because summing raw doubles and rounding once lands a cent out
    /// often enough to be noticed on a number this visible.
    ///
    /// `categoryKeys` defaults to the built-ins, but a store with custom
    /// categories must pass its own list: summing only the built-ins would drop
    /// that spend entirely and quietly flatter the budget. `getAllCats()` in the
    /// JS is the same concatenation.
    public static func totals(transactions: [Transaction], income: [IncomeEntry],
                              bounds: CycleBounds, budget: Budget,
                              categoryKeys: [String] = Categories.counted) -> CycleTotals {
        // Excluded rows are self-transfers and card bills: real money movements,
        // but not spending, and not income either.
        // B3 (2026-12-14): a row still in another currency is not added up as if it were the user's own (XAF 3,000
        // read as €3,000); it waits for "Fix foreign-currency amounts" and the hero says so (`Ledger.notCounted`)
        let base = FX.base(budget.currency)
        func own(_ c: String?) -> Bool { (FX.code(c) ?? base) == base }
        let inWindow = transactions.filter { $0.excluded != true && bounds.contains(iso: $0.date) && own($0.currency) }
        var byCategory: [String: Double] = [:]
        var spent = 0.0
        for key in categoryKeys {
            let total = round(inWindow.filter { $0.category == key }
                                      .reduce(0) { $0 + $1.amount } * 100) / 100
            byCategory[key] = total
            spent += total
        }
        // 2026-12-14 (D-founder-24): no synthetic "fixed costs" block any more. Bills are real payments in
        // their own categories; the setup's fixed costs are a plan and never enter a total (that was E1).
        let incomeTotal = round(income.filter { $0.excluded != true && bounds.contains(iso: $0.date) && own($0.currency) }
                                      .reduce(0) { $0 + $1.amount } * 100) / 100
        return CycleTotals(spent: round(spent * 100) / 100, byCategory: byCategory, income: incomeTotal)
    }
}
