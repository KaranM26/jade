import Foundation

/// H4 — local notifications: the rule registry, quiet hours and the scheduler. Ported from the
/// NOTIFICATIONS block of web/app.html (`NOTIF_RULES`, `rescheduleNotifications`, `inQuiet`,
/// `applyQuiet`, `futureCycleBounds`) and checked against notif_vectors.json
/// (`scratchpad/gen_notif_vectors.mjs` runs the real block in Europe/Vienna).
///
/// Rules are data: each turns the facts in `Input` into the notifications it wants, and the
/// scheduler never learns what any of them means. Everything here is pure; the phone's clock,
/// time zone and notification centre live in JadeUI.
///
/// Native fix: the weekly nudge steps calendar weeks. The web adds a fixed 7×24h, so after the
/// spring clock change its Monday 09:00 lands at 10:00.
public enum Nudges {
    public struct Rule: Sendable, Equatable {
        public let id, label, desc: String
    }
    /// The web's order, which is also Settings' order.
    public static let rules: [Rule] = [
        Rule(id: "setup_nudge", label: String(localized: "Finish setup"), desc: String(localized: "One reminder, 48 hours after you defer. Never again after that.")),
        Rule(id: "consent_expiring", label: String(localized: "Bank access expiring"), desc: String(localized: "Two reminders before your bank consent runs out, so renewing never becomes urgent.")),
        Rule(id: "cycle_start", label: String(localized: "New cycle"), desc: String(localized: "When payday lands and a fresh cycle begins.")),
        Rule(id: "weekly", label: String(localized: "Weekly check-in"), desc: String(localized: "Your safe-to-spend for the week ahead.")),
        Rule(id: "harvest", label: String(localized: "Cycle close"), desc: String(localized: "When a cycle ends and your tree banks what you saved.")),
        Rule(id: "edge", label: String(localized: "Near the edge"), desc: String(localized: "A heads-up when you’re on track to overspend.")),
        Rule(id: "upcoming", label: String(localized: "Upcoming expense"), desc: String(localized: "A reminder before a planned expense is due.")),
    ]

    public struct Item: Sendable, Equatable {
        public let id: String
        /// Milliseconds since 1970, as the web keeps them.
        public var at: Double
        public let title, body: String
    }

    /// `notifQuiet()`: on, 22:00–08:00 unless changed.
    public struct Quiet: Codable, Sendable, Equatable {
        public var on: Bool, start: Int, end: Int
        public init(on: Bool = true, start: Int = 22, end: Int = 8) { self.on = on; self.start = start; self.end = end }
        /// `inQuiet`: wraps midnight; start == end is no window at all.
        public func contains(hour h: Int) -> Bool {
            guard on, start != end else { return false }
            return start < end ? (h >= start && h < end) : (h >= start || h < end)
        }
        /// `applyQuiet`: a time inside the window moves to the window's end (the next one if
        /// that hour has already passed today).
        public func apply(_ t: Double, calendar cal: Calendar) -> Double {
            let d = Date(timeIntervalSince1970: t / 1000)
            guard on, contains(hour: cal.component(.hour, from: d)) else { return t }
            var out = cal.date(bySettingHour: end, minute: 0, second: 0, of: d)!
            if Nudges.ms(out) <= t { out = cal.date(byAdding: .day, value: 1, to: out)! }
            return Nudges.ms(out)
        }
    }

    /// The facts the rules read, gathered by the caller from the store and the budget.
    public struct Input: Sendable {
        public var now: Date
        public var calendar: Calendar
        public var demo = false
        public var cycleDay: Int
        public var viewBudget: Double
        /// `planCalc().perWeek`; nil when there is no plan, which the web treats as 0.
        public var perWeek: Double?
        /// The current cycle's days and spend, for the edge rule.
        public var days: CycleDays?
        public var spent: Double
        public var transactionCount: Int
        /// `SetupState.deferred`, an ISO timestamp.
        public var setupDeferred: String?
        public var banks: [BankConnection]
        public var upcoming: [Upcoming]
        public var currency: String
        public init(now: Date, calendar: Calendar, demo: Bool = false, cycleDay: Int, viewBudget: Double, perWeek: Double?,
                    days: CycleDays?, spent: Double, transactionCount: Int, setupDeferred: String?,
                    banks: [BankConnection], upcoming: [Upcoming], currency: String) {
            self.now = now; self.calendar = calendar; self.demo = demo; self.cycleDay = cycleDay; self.viewBudget = viewBudget
            self.perWeek = perWeek; self.days = days; self.spent = spent; self.transactionCount = transactionCount
            self.setupDeferred = setupDeferred; self.banks = banks; self.upcoming = upcoming; self.currency = currency
        }
    }

    /// iOS keeps 64 pending; the web stays well under.
    public static let cap = 32

    /// `rescheduleNotifications()` minus the platform: every enabled rule, nothing within a
    /// minute of now, quiet hours applied, soonest first (rule order on a tie), at most 32.
    public static func schedule(_ i: Input, ruleOn: (String) -> Bool, quiet: Quiet) -> [Item] {
        guard !i.demo else { return [] }
        let now = ms(i.now)
        var items: [Item] = []
        for r in rules where ruleOn(r.id) { items += build(r.id, i).filter { $0.at > now + 60_000 } }
        for k in items.indices { items[k].at = quiet.apply(items[k].at, calendar: i.calendar) }
        return items.enumerated().sorted { $0.element.at != $1.element.at ? $0.element.at < $1.element.at : $0.offset < $1.offset }
            .prefix(cap).map(\.element)
    }

    public static func build(_ id: String, _ i: Input) -> [Item] {
        let now = ms(i.now), cal = i.calendar, cur = i.currency
        let today = CalendarDay(year: cal.component(.year, from: i.now), month: cal.component(.month, from: i.now), day: cal.component(.day, from: i.now))
        func at(_ d: CalendarDay, _ h: Int) -> Double {
            ms(cal.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: h))!)
        }
        func future(_ n: Int) -> CycleBounds { CycleBounds.offset(-n, cycleDay: i.cycleDay, today: today) }
        let amt = { (x: Double) in cur + JSNumber.toFixed(x, 0) }
        switch id {
        case "setup_nudge":
            // Flow 01 · exactly one nudge, 48h after the deferral; a landed rail removes the reason.
            guard let s = i.setupDeferred, let d = Freshness.isoTimestamp(s), i.transactionCount == 0 else { return [] }
            let t = ms(d) + 48 * 3_600_000
            return t <= now ? [] : [Item(id: "setup_nudge", at: t, title: String(localized: "Still want to finish setting up?"),
                                          body: String(localized: "\(Brand.name) still has no spending to work with. Two minutes makes the number real."))]
        case "consent_expiring":
            // Flow 07 · T-14 and T-3 before the EARLIEST expiry, 09:00, naming that bank.
            guard let soonest = i.banks.filter({ !($0.validUntil ?? "").isEmpty }).min(by: { $0.validUntil! < $1.validUntil! }),
                  let end = Freshness.isoTimestamp(soonest.validUntil!), ms(end) > now else { return [] }
            return [14, 3].compactMap { lead in
                let d = Date(timeIntervalSince1970: (ms(end) - Double(lead) * 86_400_000) / 1000)
                let t = ms(cal.date(bySettingHour: 9, minute: 0, second: 0, of: d)!)
                guard t > now else { return nil }
                return Item(id: "consent_\(lead)", at: t, title: String(localized: "Bank access runs out soon"),
                            body: String(localized: "\(soonest.bankName ?? String(localized: "Bank")) access runs out on \(Insights.fmtDate(soonest.validUntil!)). Renewing takes about a minute."))
            }
        case "cycle_start":
            return (1...2).map { n in Item(id: "cycle_start_\(n)", at: at(future(n).start, 9), title: String(localized: "New cycle started"),
                                          body: String(localized: "You’ve got about \(amt(max(0, i.viewBudget))) to work with this cycle.")) }
        case "weekly":
            let perWeek = max(0, i.perWeek ?? 0)
            let dow = cal.component(.weekday, from: i.now) - 1            // JS getDay: 0 is Sunday
            let monday = CalendarDay(serial: today.serial + (((8 - dow) % 7) == 0 ? 7 : (8 - dow) % 7))
            return (0..<4).map { k in Item(id: "weekly_\(k)", at: at(CalendarDay(serial: monday.serial + 7 * k), 9),
                                          title: String(localized: "This week’s spending"), body: String(localized: "\(amt(perWeek)) safe to spend this week.")) }
        case "harvest":
            return (0...1).map { n in Item(id: "harvest_\(n)", at: at(future(n).end, 19), title: String(localized: "Your cycle just closed"),
                                          body: String(localized: "Open \(Brand.name) to see how you did — and harvest your tree.")) }
        case "edge":
            // Only while projected to overspend. Rescheduled on every open, so it fires only once the
            // user has gone quiet WHILE tight.
            guard let d = i.days, d.isCurrent, d.left > 1 else { return [] }
            let remaining = i.viewBudget - i.spent
            let proj = d.passed > 0 ? i.spent / Double(d.passed) * Double(d.total) : i.spent
            guard remaining < 0 || proj > i.viewBudget else { return [] }
            var t = at(CalendarDay(serial: today.serial + 1), 18)
            if t <= now { t = now + 3_600_000 }
            let body = remaining < 0 ? String(localized: "You’re \(amt(abs(remaining))) over with \(d.left) days left — ease off where you can.")
                                     : String(localized: "\(amt(max(0, remaining))) left for \(d.left) days — you’re close to the edge.")
            return [Item(id: "edge", at: t, title: String(localized: "Watch your pace"), body: body)]
        case "upcoming":
            // A planned expense: a heads-up two days before at 09:00, within three weeks.
            return i.upcoming.compactMap { u in
                guard u.kind == "out", let day = CalendarDay(iso: u.date) else { return nil }
                let due = at(day, 9)
                guard due > now, due <= now + 21 * 86_400_000 else { return nil }
                var t = at(CalendarDay(serial: day.serial - 2), 9)
                if t <= now { t = now + 3_600_000 }
                return Item(id: "bill_\(u.id)", at: t, title: String(localized: "Coming up"),
                            body: String(localized: "\(u.label.isEmpty ? String(localized: "Expense") : u.label) (~\(amt(u.amount))) is due \(Insights.fmtDate(u.date))."))
            }
        default: return []
        }
    }

    static func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
}

/// Per-device switches, like the web's localStorage: never in the encrypted store, never synced.
public struct NudgePrefs: @unchecked Sendable {
    let d: UserDefaults
    public init(_ d: UserDefaults = .standard) { self.d = d }

    /// The master switch. Off until turned on, as on the web — except for someone who already
    /// turned price alerts on through the ladder before this switch existed: they opted in.
    public var master: Bool {
        get { d.object(forKey: "jade_notif_master") as? Bool ?? PriceTargetPrefs(d).ladderSeen }
        nonmutating set { d.set(newValue, forKey: "jade_notif_master") }
    }
    /// `notifRuleOn`: every rule is on until switched off.
    public func ruleOn(_ id: String) -> Bool { (d.dictionary(forKey: "jade_notif_rules")?[id] as? Bool) ?? true }
    public func setRule(_ id: String, _ on: Bool) {
        var m = d.dictionary(forKey: "jade_notif_rules") ?? [:]
        m[id] = on
        d.set(m, forKey: "jade_notif_rules")
    }
    public var quiet: Nudges.Quiet {
        get { d.data(forKey: "jade_notif_quiet").flatMap { try? JSONDecoder().decode(Nudges.Quiet.self, from: $0) } ?? Nudges.Quiet() }
        nonmutating set { d.set(try? JSONEncoder().encode(newValue), forKey: "jade_notif_quiet") }
    }
    public func clear() { for k in ["jade_notif_master", "jade_notif_rules", "jade_notif_quiet"] { d.removeObject(forKey: k) } }
}
