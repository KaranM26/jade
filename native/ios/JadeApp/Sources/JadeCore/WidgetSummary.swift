import Foundation

/// H6 — what the home-screen and Lock Screen widgets may know. The widget is another process:
/// it cannot open the encrypted store, so the app hands it this, through the App Group.
///
/// The type IS the privacy line (settled 2026-08-16, PLAN_2026-08-12_native_ios.md §7): the
/// Overview hero's own numbers and the cycle's last day, nothing else. No merchants, no
/// transactions, no categories, no account names, no user id. A field that is not here cannot
/// be shared. The App Group container is not behind the store's key, so nothing goes in it
/// that the hero does not already show on the phone's screen.
public struct WidgetSummary: Codable, Sendable, Equatable {
    /// The symbol the app formats with ("€"), so the widget prints the same string.
    public var currency: String
    /// The hero's figure: budget minus spent this cycle (`OverviewModel.remaining`).
    public var remaining: Double
    public var budget: Double
    public var spent: Double
    /// The cycle's last day, ISO. Days left are counted from it when the widget draws, so the
    /// count stays right on days the app was not opened.
    public var cycleEnd: String
    /// When the app wrote this, so a widget can say how old it is.
    public var updatedAt: Date
    /// App Lock is on: the widget shows no numbers at all, only a way in.
    public var locked: Bool
    /// The hero's own "as of" day (`OverviewModel.heroAsOf`: stale data, or a statement that ends early, walk
    /// finding 2). Nil when the number is current. Optional, so a summary from an older build still decodes.
    public var dataAsOf: String? = nil
    /// Walk finding 1: no payment at all yet, or the pay has not come in. The widget then shows no figure (a €0
    /// "left" or an "over budget" before payday would be a false claim). Optional, so older summaries decode.
    public var noPayments: Bool? = nil
    public var payExpected: Bool? = nil
    /// Bills paid last cycle and not yet this one (`Ledger.dueTotal`); nil in a blob written before it.
    public var stillToCome: Double? = nil

    public init(currency: String, remaining: Double, budget: Double, spent: Double, cycleEnd: String,
                updatedAt: Date, locked: Bool) {
        self.currency = currency; self.remaining = remaining; self.budget = budget; self.spent = spent
        self.cycleEnd = cycleEnd; self.updatedAt = updatedAt; self.locked = locked
    }

    /// The same count the hero uses (`CycleDays.left`): today still counts, so the last day is 1.
    /// 0 once the cycle is over and the app has not been opened since.
    public func daysLeft(today: CalendarDay) -> Int {
        guard let end = CalendarDay(iso: cycleEnd) else { return 0 }
        return max(0, end.serial - today.serial + 1)
    }

    /// `OverviewModel.perDay`, recomputed for the day the widget draws.
    /// D-engineering-6: the bills still to come are kept back from the day figure, as in the app.
    /// What the app publishes for the widget from Overview's model (WidgetPublisher writes it).
    public static func of(_ m: OverviewModel, locked: Bool, updatedAt: Date = Date()) -> WidgetSummary {
        var s = WidgetSummary(currency: m.currency, remaining: m.remaining, budget: m.ledger.moneyIn,   // D-founder-28: in − out
                              spent: m.ledger.out, cycleEnd: m.days.end.iso, updatedAt: updatedAt, locked: locked)
        s.dataAsOf = m.heroAsOf   // the hero's own "as of" (walk finding 2)
        s.noPayments = m.noPayments; s.payExpected = m.ledger.inIsExpected   // walk finding 1
        s.stillToCome = m.ledger.dueTotal   // D-engineering-6
        return s
    }

    public func perDay(today: CalendarDay) -> Double { (remaining - (stillToCome ?? 0)) / Double(max(daysLeft(today: today), 1)) }

    /// Written on an earlier day than `today`: the widget says "as of" rather than pass it off as now.
    /// What the widget dates its number with: the hero's own "as of" first, else the day it was written if not today.
    public func asOfDay(today: CalendarDay, in zone: TimeZone = .current) -> String? {
        if let d = dataAsOf { return String(d.prefix(10)) }
        return isStale(today: today, in: zone) ? CalendarDay.today(updatedAt, in: zone).iso : nil
    }

    public func isStale(today: CalendarDay, in zone: TimeZone = .current) -> Bool {
        CalendarDay.today(updatedAt, in: zone) < today
    }

    /// Same content, ignoring when it was written.
    public func sameNumbers(as o: WidgetSummary) -> Bool {
        var a = self; a.updatedAt = o.updatedAt; return a == o
    }
}

/// The App Group container both targets share. `defaults` is nil where the group is not
/// provisioned (a unit test on the Mac, a build signed without it); then nothing is shared.
public enum WidgetShare {
    public static let appGroup = "group.app.jade.mobile"
    static let key = "jade.widget.v1"
    nonisolated(unsafe) public static var defaults: UserDefaults? = UserDefaults(suiteName: appGroup)

    public static func read() -> WidgetSummary? {
        guard let d = defaults?.data(forKey: key) else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(WidgetSummary.self, from: d)
    }

    /// Writes `s` and says whether the widget should redraw: the numbers changed, or the old
    /// copy was written on an earlier day (its "as of" line would otherwise stay up).
    @discardableResult
    public static func write(_ s: WidgetSummary, today: CalendarDay = .today()) -> Bool {
        guard let defaults else { return false }
        let old = read()
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(s) else { return false }
        defaults.set(data, forKey: key)
        guard let old else { return true }
        return !old.sameNumbers(as: s) || old.isStale(today: today)
    }

    /// Signed out, account deleted, phone erased: the widget goes back to "open the app".
    /// Returns whether there was anything to clear.
    @discardableResult
    public static func clear() -> Bool {
        guard let defaults, defaults.data(forKey: key) != nil else { return false }
        defaults.removeObject(forKey: key)
        return true
    }
}
