import Foundation

/// The pay cycle learns its start from when the salary actually lands (decided 2026-10-27).
/// Austrian and German salaries arrive EARLY when payday is a weekend or a holiday, so the
/// fixed cycle day files those days' spending in the old cycle. Early only, never late: a
/// late arrival would move days back into a cycle that may already be closed.
public enum Payday {
    /// How many days before the nominal start a salary may land and still count.
    public static let window = 5
    /// A salary row is at least this share of the profile income.
    public static let minShare = 0.5

    /// One pass over the incomes. A salary row is a counted (`income` or undecided), non-excluded
    /// credit of at least half the profile income; per nominal start the LARGEST one dated
    /// 1...5 days before it wins (ties: the earlier date). A row ON the day changes nothing.
    public static func rule(profile: Profile?, incomes: [IncomeEntry]) -> CycleRule {
        guard let p = profile else { return CycleRule(day: 1) }
        var r = rule(day: p.cycleDay, learn: p.paydayLearn != false, income: p.income, incomes: incomes)
        // D-founder-31 (2026-12-14): the first cycle starts on the last pay day, not the day of setup.
        // `first_cycle_from` is still written and kept, but no longer shortens the first cycle or cuts its pay.
        return r
    }

    /// The same from loose fields, for a settings screen previewing an unsaved draft.
    public static func rule(day: Int, learn: Bool, income: Double, incomes: [IncomeEntry]) -> CycleRule {
        var r = CycleRule(day: day)
        guard learn, income > 0 else { return r }
        let floor = income * minShare
        var best: [String: (amount: Double, day: CalendarDay)] = [:]
        for e in incomes where e.excluded != true && (e.kind == nil || e.kind == "income") && e.amount >= floor {
            guard let d = CalendarDay(iso: e.date) else { continue }
            for dm in -1...1 {
                let gap = r.nominal(year: d.year, month: d.month + dm).serial - d.serial
                guard gap >= 1, gap <= window else { continue }
                let k = CycleRule.key(year: d.year, month: d.month + dm)
                if let b = best[k], b.amount > e.amount || (b.amount == e.amount && b.day.serial <= d.serial) { continue }
                best[k] = (e.amount, d)
            }
        }
        r.arrivals = best.mapValues(\.day)
        return r
    }

    /// The current cycle's learned start, or nil when it began on the nominal day.
    public static func learnedStart(_ rule: CycleRule, today: CalendarDay) -> CalendarDay? {
        let s = CycleBounds.offset(0, rule: rule, today: today).start
        // against the same rule minus the arrivals, so the day the user joined never reads as an early salary
        return s != CycleBounds.offset(0, rule: CycleRule(day: rule.day, firstFrom: rule.firstFrom), today: today).start ? s : nil
    }
}

extension JadeDB {
    /// The cycle rule for this store. Callers that use it repeatedly build it once.
    public var cycleRule: CycleRule { Payday.rule(profile: profile, incomes: incomes) }
}
