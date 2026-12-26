import Foundation

/// A calendar day, held as three integers rather than a `Date`.
///
/// CLAUDE.md's rule for the web build is "dates are ISO strings compared
/// lexically — never mix `Date` objects into stored dates", and the reason
/// carries over unchanged: a `Date` is an instant and carries a time zone, while
/// a purchase on the 14th is the 14th wherever you open the app. The cycle
/// arithmetic below is therefore integer arithmetic, with no calendar, no locale
/// and no zone in it at all.
public struct CalendarDay: Codable, Sendable, Equatable, Comparable, CustomStringConvertible {
    public let year: Int
    public let month: Int   // 1...12
    public let day: Int     // 1...31

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    /// Parses the leading `yyyy-MM-dd` of an ISO date or timestamp. Returns nil
    /// rather than a guess: a malformed date must not become a plausible one.
    public init?(iso: String) {
        let p = iso.prefix(10).split(separator: "-")
        guard p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    /// The device's current day, in its own calendar. The app passes this; tests
    /// pass a fixed day, which is why it is a parameter everywhere below.
    public static func today(_ now: Date = Date(), in zone: TimeZone = .current) -> CalendarDay {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: now)
        return CalendarDay(year: c.year!, month: c.month!, day: c.day!)
    }

    public var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }
    public var description: String { iso }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool { a.serial < b.serial }

    /// Days since an arbitrary fixed epoch, for differences only. A civil-date
    /// algorithm (Howard Hinnant's), so it needs no Foundation calendar and
    /// cannot be perturbed by a time zone.
    public var serial: Int {
        var y = year
        let m = month
        y -= m <= 2 ? 1 : 0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /// The inverse of `serial`.
    public init(serial: Int) {
        let z = serial + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        self.init(year: y + (m <= 2 ? 1 : 0), month: m, day: d)
    }

    /// `new Date(y, m, d)` with JavaScript's rollover, kept rather than fixed.
    ///
    /// A day of 0 means "the last day of the previous month" and a day of 31 in
    /// a 30-day month means the 1st of the next — and `cycleBoundsOffset()`
    /// RELIES on the first of those to end a cycle. Clamping instead would be
    /// more defensible in isolation and would silently move a boundary by a day
    /// for anyone whose cycle starts on the 31st, so the JS behaviour is
    /// reproduced exactly and pinned by the cycleDay31 vector.
    public static func rolled(year: Int, month: Int, day: Int) -> CalendarDay {
        var y = year, m = month
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        return CalendarDay(serial: CalendarDay(year: y, month: m, day: 1).serial + day - 1)
    }
}

/// I3 — the one way a day is written for people (`fmtDate` on the web: "31 Oct"). Every row,
/// label and spoken answer goes through here, so no screen shows a raw `2026-10-31`.
/// Fixed English month names, like every native string until A8.
public enum DayText {
    public static var short: [String] { L10n.monthsShort[L10n.language]! }
    /// "31 Oct" / "31. Okt." (the web's de-AT); German puts a dot after the day.
    public static func dm(_ d: CalendarDay) -> String { L10n.isGerman ? "\(d.day). \(short[d.month - 1])" : "\(d.day) \(short[d.month - 1])" }

    /// "31 Oct"; a day from another year carries it ("31 Oct 2025"), so a row from last
    /// October cannot pass for this one. Anything unparseable is the web's "–".
    public static func short(_ iso: String, today: CalendarDay = .today()) -> String {
        guard let d = CalendarDay(iso: iso) else { return "–" }
        return d.year == today.year ? dm(d) : "\(dm(d)) \(d.year)"
    }

    /// "28th" / "28." — a day of the month on its own ("around the 28th").
    public static func ordinal(_ n: Int) -> String {
        if L10n.isGerman { return "\(n)." }
        let suffix = (11...13).contains(n % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th"
        return "\(n)\(suffix)"
    }

    /// "31 October" / "31. Oktober" — read out by Siri.
    public static func long(_ d: CalendarDay) -> String {
        let m = L10n.monthsLong[L10n.language]![d.month - 1]
        return L10n.isGerman ? "\(d.day). \(m)" : "\(d.day) \(m)"
    }

    /// A cycle: "1 – 31 Oct" inside one month, "15 Oct – 14 Nov" across two, years only when they differ.
    public static func range(_ a: CalendarDay, _ b: CalendarDay) -> String {
        if a.year != b.year { return "\(dm(a)) \(a.year) – \(dm(b)) \(b.year)" }
        if a.month == b.month { return L10n.isGerman ? "\(a.day). – \(dm(b))" : "\(a.day) – \(dm(b))" }
        return "\(dm(a)) – \(dm(b))"
    }
}
