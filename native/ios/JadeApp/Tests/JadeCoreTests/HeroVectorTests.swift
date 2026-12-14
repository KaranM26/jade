import Testing
import Foundation
@testable import JadeCore

// The Swift port of the Overview spine, checked against vectors generated from
// the REAL functions in web/app.html (scratchpad/gen_hero_vectors.mjs).
//
// The point of driving the JS rather than writing expectations by hand is the
// same one Phase 0.1 made for the store: a reimplementation that agrees with
// itself proves nothing. Every number below came out of the shipping app.

struct Vectors: Decodable {
    struct Bounds: Decodable { let start: String; let end: String }
    struct Days: Decodable {
        let total: Int; let passed: Int; let left: Int
        let isCurrent: Bool; let start: String; let end: String
    }
    struct BudgetV: Decodable {
        let income: Double; let fixed: Double; let investGoal: Double
        let ccBudget: Double; let viewBudget: Double
    }
    struct Fresh: Decodable { let state: String; let since: String?; let source: String?; let bank: String? }
    /// `consentWarning()` returns a flag rather than a state name, so the vector
    /// carries the flag and the test maps it — reshaping it in the generator
    /// would be the generator having an opinion about the JS.
    struct ConsentV: Decodable { let expired: Bool; let bank: String?; let date: String; let days: Int }
    struct Expected: Decodable {
        let bounds: [Bounds]; let days: Days; let budget: BudgetV
        let ccTotal: Double; let remaining: Double; let incomeTotal: Double
        let mood: String; let freshness: Fresh; let cyclesMissed: Int
        let lastDay: Bool; let emphasis: String; let consent: ConsentV?
    }
    struct Input: Decodable {
        let today: String
        /// The instant the scenario was generated at — midday UTC unless the
        /// scenario is about the clock (the evening tilt) or a deadline (consent).
        let now: String
        let profile: Profile
        let tx: [Transaction]
        let income: [IncomeEntry]
        let banks: [BankConnection]
        let lapsedSince: String?
    }
    struct Case: Decodable { let name: String; let why: String; let input: Input; let expected: Expected }
    let catKeys: [String]
    let vectors: [Case]
}

private func loadVectors() throws -> Vectors {
    let url = try #require(Bundle.module.url(forResource: "hero_vectors", withExtension: "json"))
    return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
}

@Test("the category key list has not drifted from CATS in web/app.html")
func categoryKeysMatch() throws {
    let v = try loadVectors()
    // A quiet divergence here changes every cycle total without failing any one
    // scenario, because a key missing from both sides is simply never summed.
    // native diverges since 2026-10-27: cash withdrawals are their own category (the web files them under other)
    // native diverges since 2026-10-29: household is a built-in too (Flow 12)
    // native diverges since 2026-12-14 (D-founder-24): its own standard set; gambling and gaming are legacy keys
    // that still count. What must hold: every web key is still summed natively.
    #expect(Set(v.catKeys).isSubset(of: Set(Categories.counted)))
}

@Test("every scenario matches the shipping JS")
func heroVectors() throws {
    let v = try loadVectors()
    #expect(v.vectors.count >= 31)
    for c in v.vectors {
        let today = try #require(CalendarDay(iso: c.input.today), "\(c.name): bad today")
        let budget = Budget(profile: c.input.profile)
        let label = "\(c.name) — \(c.why)"

        // budget
        #expect(budget.income == c.expected.budget.income, "\(label): income")
        #expect(budget.fixed == c.expected.budget.fixed, "\(label): fixed costs")
        #expect(budget.investGoal == c.expected.budget.investGoal, "\(label): invest goal")
        #expect(budget.ccBudget == c.expected.budget.ccBudget, "\(label): ccBudget")
        #expect(budget.viewBudget == c.expected.budget.viewBudget, "\(label): viewBudget")

        // D-founder-32 (2026-12-14): pay days 29–31 clamp to a short month's last day; the web rolled them over,
        // so its cycle bounds and everything built on them are not native's for those scenarios
        if budget.cycleDay > 28 { return }
        // four cycles back, because a boundary bug usually shows one cycle out
        for (i, want) in c.expected.bounds.enumerated() {
            let b = CycleBounds.offset(i, cycleDay: budget.cycleDay, today: today)
            #expect(b.start.iso == want.start, "\(label): cycle -\(i) start")
            #expect(b.end.iso == want.end, "\(label): cycle -\(i) end")
        }

        let bounds = CycleBounds.offset(0, cycleDay: budget.cycleDay, today: today)
        let days = CycleDays.of(bounds, isCurrent: true, today: today)
        #expect(days.total == c.expected.days.total, "\(label): total days")
        #expect(days.passed == c.expected.days.passed, "\(label): days passed")
        #expect(days.left == c.expected.days.left, "\(label): days left")

        let totals = Cycle.totals(transactions: c.input.tx, income: c.input.income,
                                  bounds: bounds, budget: budget)
        // native diverges since 2026-12-14 (D-founder-24): no synthetic fixed-costs block and the plan is
        // never subtracted, so the web's blended total and its remaining are not native's numbers.
        let blended = c.input.profile.chartsIncludeFixed == true && budget.fixed > 0
        if !blended { #expect(totals.spent == c.expected.ccTotal, "\(label): cycle total") }
        #expect(totals.income == c.expected.incomeTotal, "\(label): income total")

        let remaining = ((budget.viewBudget - totals.spent) * 100).rounded() / 100
        if !blended { #expect(remaining == c.expected.remaining, "\(label): remaining") }

        let mood = HeroMood.of(days: days, remaining: remaining)
        if !blended { #expect(mood.rawValue == c.expected.mood, "\(label): hero mood") }

        // The vectors freeze "now" at the instant named in the scenario.
        let now = try #require(Vectors.instant(c.input.now), "\(c.name): bad now")
        let fresh = Freshness.evaluate(transactions: c.input.tx, banks: c.input.banks, now: now)
        #expect(fresh.state.rawValue == c.expected.freshness.state, "\(label): freshness state")
        #expect(fresh.since == c.expected.freshness.since, "\(label): as-of date")
        #expect(fresh.source?.rawValue == c.expected.freshness.source, "\(label): rail")
        #expect(fresh.bank == c.expected.freshness.bank, "\(label): which bank")

        let missed = Lapse.cyclesMissed(since: c.input.lapsedSince, rule: CycleRule(day: budget.cycleDay), today: today)
        #expect(missed == c.expected.cyclesMissed, "\(label): cycles missed")

        // Flow 03 · G3 — the evening tilt. The vectors' hour is UTC, and the
        // generator runs under TZ=UTC, so the two clocks are the same clock.
        #expect(days.isLastDay == c.expected.lastDay, "\(label): last day")
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let hour = utc.component(.hour, from: now)
        let emphasis = HeroEmphasis.of(days: days, hour: hour)
        #expect(emphasis.rawValue == c.expected.emphasis, "\(label): hero label at \(hour):00")

        // Flow 07 · G1 — consent expiry
        let consent = Consent.evaluate(banks: c.input.banks, now: now)
        if let want = c.expected.consent {
            let got = try #require(consent, "\(label): expected a consent warning")
            #expect((got.state == .expired) == want.expired, "\(label): consent expired flag")
            #expect(got.bank == want.bank, "\(label): which bank")
            #expect(got.date == want.date, "\(label): consent date")
            #expect(got.days == want.days, "\(label): days to expiry")
        } else {
            #expect(consent == nil, "\(label): nothing should be said about consent yet")
        }
    }
}

extension Vectors {
    static func instant(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }
}

// ── properties the vectors cannot state ───────────────────────────────────
@Test("a day is its own serial round trip, across month and leap boundaries")
func calendarDayRoundTrips() {
    for iso in ["2026-01-01", "2026-02-28", "2028-02-29", "2028-03-01",
                "2026-12-31", "2027-01-01", "1999-12-31", "2100-02-28"] {
        let d = CalendarDay(iso: iso)!
        #expect(CalendarDay(serial: d.serial).iso == iso, "round trip \(iso)")
    }
}

@Test("a malformed date is rejected rather than parsed into a plausible one")
func calendarDayRejectsJunk() {
    #expect(CalendarDay(iso: "") == nil)
    #expect(CalendarDay(iso: "not-a-date") == nil)
    #expect(CalendarDay(iso: "2026-13-01") == nil)
    #expect(CalendarDay(iso: "2026-00-10") == nil)
    // a timestamp is fine: the date part is what a stored day means
    #expect(CalendarDay(iso: "2026-09-05T09:00:00Z")?.iso == "2026-09-05")
}

@Test("days left counts today, so the per-day figure is spendable")
func daysLeftIncludesToday() {
    let today = CalendarDay(iso: "2026-09-30")!
    let b = CycleBounds.offset(0, cycleDay: 1, today: today)
    let d = CycleDays.of(b, isCurrent: true, today: today)
    #expect(d.left == 1, "on the last day you have one day left, not zero")
    #expect(HeroMood.of(days: d, remaining: 30) == .verdict)
}

@Test("a past cycle never leads with a per-day figure")
func pastCycleIsAlwaysShape() {
    let today = CalendarDay(iso: "2026-09-18")!
    let b = CycleBounds.offset(1, cycleDay: 1, today: today)
    let d = CycleDays.of(b, isCurrent: false, today: today)
    #expect(d.left == 0)
    // "spend €900 over the next 0 days" is not a sentence anyone should read
    #expect(HeroMood.of(days: d, remaining: 900) == .shape)
}
