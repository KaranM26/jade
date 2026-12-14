import Foundation

// ══════════════════════════════════════════════════════════════════════
// FLOW 07 · G1 · CONSENT EXPIRY IS INVISIBLE
//
// A bank grants access 90 days at a time. Before this existed, day 90 arrived
// with no warning anywhere the user looks: the connection simply stopped
// returning transactions, and the app went on rendering a confident number
// built on data that had quietly stopped arriving.
//
// Ported from `consentWarning()` in web/app.html and checked against vectors
// generated from it.
// ══════════════════════════════════════════════════════════════════════

public struct Consent: Sendable, Equatable {
    public enum State: String, Sendable {
        /// Inside the warning window, still working.
        case warning
        /// Past the date. The repair route leads; the warning has nothing left to say.
        case expired
    }

    public let state: State
    public let bank: String?
    /// The date itself, `yyyy-MM-dd`, for saying out loud.
    public let date: String
    /// Whole days from now, negative once it has expired.
    public let days: Int
    /// The consent session being renewed, and its bank's country: what Reconnect needs (Security, 2026-11-24).
    public let sessionID: String?
    public let country: String?

    public init(state: State, bank: String?, date: String, days: Int, sessionID: String? = nil, country: String? = nil) {
        self.state = state; self.bank = bank; self.date = date; self.days = days; self.sessionID = sessionID; self.country = country
    }

    /// Reconnect is offered only in the last week or once it has run out: the old session still counts
    /// toward the bank cap, and a slot freed early would sit unused (Security's rule, 2026-11-24).
    public static let reconnectWithinDays = 7
    public var offersReconnect: Bool { (state == .expired || days <= Self.reconnectWithinDays) && bank != nil }

    /// T-14. Long enough that renewing never becomes urgent, short enough that
    /// the banner is not permanent furniture — a warning that is always on
    /// screen is one nobody reads on the day it matters.
    public static let warnWithinDays = 14

    /// The soonest expiry among the connections, or nil when there is nothing
    /// worth saying yet.
    ///
    /// The EARLIEST date wins and names its own bank: two warnings on one
    /// morning is how a channel gets muted, and "one of your banks" is not
    /// something a person can act on.
    public static func evaluate(banks: [BankConnection], now: Date) -> Consent? {
        let live = banks.filter { !($0.validUntil ?? "").isEmpty }
        guard let soonest = live.min(by: { ($0.validUntil ?? "") < ($1.validUntil ?? "") }),
              let until = soonest.validUntil else { return nil }
        guard let at = Freshness.isoTimestamp(until) else { return nil }
        // `Math.round` in the JS, which rounds .5 UP rather than away from zero.
        // `floor(x + 0.5)` is that, and it matters only for a consent that
        // expired exactly twelve hours ago — but the two rules disagree there,
        // and a port that disagrees anywhere is a port nobody can trust.
        let days = Int(floor(at.timeIntervalSince(now) / 86_400 + 0.5))
        let date = String(until.prefix(10))
        if days < 0 { return Consent(state: .expired, bank: soonest.bankName, date: date, days: days, sessionID: soonest.sessionID, country: soonest.bankCountry) }
        if days > warnWithinDays { return nil }
        return Consent(state: .warning, bank: soonest.bankName, date: date, days: days, sessionID: soonest.sessionID, country: soonest.bankCountry)
    }
}

/// Which noun the verdict's headline uses — Flow 03's evening tilt.
///
/// Before 17:00 someone is planning on a sofa and "a day" is the useful frame;
/// after it they are standing at a till, and the only question is what is left
/// for TODAY. The last day of a cycle takes the same sharper label for a
/// different reason: per-day and per-cycle are the same number by then.
///
/// The app decides this, never a control. Asking someone which mood they are in
/// is exactly the work this screen exists to remove.
public enum HeroEmphasis: String, Sendable, Equatable {
    case perDay, today
}

/// The hour the phrasing sharpens, from `HERO_EVENING_HOUR` in web/app.html.
public let heroEveningHour = 17

extension HeroEmphasis {
    /// `hour` is the LOCAL hour, 0–23. It is passed in rather than read off a
    /// clock in here for the same reason `today` is: a decision that reads the
    /// world cannot be checked against a vector.
    public static func of(days: CycleDays, hour: Int) -> HeroEmphasis {
        (hour >= heroEveningHour || days.isLastDay) ? .today : .perDay
    }
}
