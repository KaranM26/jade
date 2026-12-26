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
        guard learn else { return r }
        // Design 12-26 (setup check, must fix 3): setup lets income be skipped; with none typed, the salary is
        // judged against the largest payment in, as `PaydayStart` does, so an early salary still starts the month
        let top = incomes.filter { $0.excluded != true && ($0.kind == nil || $0.kind == "income") }.map(\.amount).max() ?? 0
        let base = income > 0 ? income : top
        guard base > 0 else { return r }
        let floor = base * minShare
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

/// Walk finding 10 (Design 12-26): a month that starts on the 1st with pay on the 27th shows a false loss.
/// After an import, when the salary keeps landing on one day that the current start does not put at the
/// beginning of its month, Overview offers that day once.
public enum PaydayStart {
    /// Days that count as the same pay day, across the month end (the 30th and the 2nd are close).
    public static let near = 3
    public static func distance(_ a: Int, _ b: Int) -> Int { let d = abs(a - b); return min(d, 31 - d) }

    /// The day to offer, or nil: no clear single pay day in at least 2 months, or the month already starts with it.
    public static func suggestion(profile: Profile?, incomes: [IncomeEntry]) -> Int? {
        guard let p = profile else { return nil }
        let counted = incomes.filter { $0.excluded != true && ($0.kind == nil || $0.kind == "income") }
        guard let top = counted.map(\.amount).max(), top > 0 else { return nil }
        // salary-like, as Payday learns it; with no income typed in, against the largest payment in
        let floor = (p.income > 0 ? p.income : top) * Payday.minShare
        var perMonth: [String: (amount: Double, day: CalendarDay)] = [:], days: [String: [Int]] = [:]
        for e in counted where e.amount >= floor {
            guard let d = CalendarDay(iso: e.date) else { continue }
            let k = CycleRule.key(year: d.year, month: d.month)
            days[k, default: []].append(d.day)
            if let b = perMonth[k], b.amount > e.amount || (b.amount == e.amount && b.day.serial <= d.serial) { continue }
            perMonth[k] = (e.amount, d)
        }
        // two salary-like payments far apart in one month: two pay days, no question
        if days.values.contains(where: { ds in ds.contains { a in ds.contains { distance(a, $0) > near } } }) { return nil }
        let pays = perMonth.values.map(\.day).sorted { $0.serial < $1.serial }
        guard pays.count >= 2 else { return nil }
        // one pay day only: two separate ones (the 1st and the 15th) get no question
        for a in pays { for b in pays where distance(a.day, b.day) > near { return nil } }
        // each pay at the start of its own month: on the start or at most 3 days after, one pay per month
        func fits(_ rule: CycleRule) -> Bool {
            var starts = Set<Int>()
            for d in pays {
                let s = CycleBounds.offset(0, rule: rule, today: d).start
                guard d.serial - s.serial >= 0, d.serial - s.serial <= near, starts.insert(s.serial).inserted else { return false }
            }
            return true
        }
        if fits(Payday.rule(profile: p, incomes: incomes)) { return nil }   // Payday's learned start may already do it
        func rule(_ day: Int) -> CycleRule { Payday.rule(day: day, learn: p.paydayLearn != false, income: p.income, incomes: incomes) }
        func exact(_ day: Int) -> Int { let r = rule(day); return pays.filter { CycleBounds.offset(0, rule: r, today: $0).start == $0 }.count }
        // of the pay days seen, the one that fits with the most pays exactly on the start; a tie goes to the earlier day
        return Set(pays.map(\.day)).filter { fits(rule($0)) }.sorted().max { exact($0) < exact($1) }
    }
}

extension JadeDB {
    /// The cycle rule for this store. Callers that use it repeatedly build it once.
    public var cycleRule: CycleRule { Payday.rule(profile: profile, incomes: incomes) }
}
