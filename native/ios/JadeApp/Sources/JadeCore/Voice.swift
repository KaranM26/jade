import Foundation

/// H6 — what Jade says out loud, for Siri and the Shortcuts app (`JadeAppIntents.swift` in the
/// device app). The Capacitor app read a summary blob the web pushed on every render; natively
/// the intent runs in the app's own process and the store's key is `AfterFirstUnlock`, so it
/// opens the store itself and says what the hero says. No blob, nothing that can go stale.
///
/// Plain values in, one sentence out, so `swift test` pins every wording.
public enum Voice {
    /// Why there is no number to say. Each is answered honestly rather than with a zero.
    public enum Closed: Equatable, Sendable { case noData, locked, demo }

    public static func closed(_ c: Closed) -> String {
        switch c {
        case .noData: String(localized: "There’s nothing to read yet. Open \(Brand.name) once to set it up, then ask me again.")
        // A2: the owner chose a lock, so a voice answer must not walk round it
        case .locked: String(localized: "\(Brand.name) is locked. Open it to see your numbers.")
        case .demo: String(localized: "\(Brand.name) is showing sample numbers. Leave the demo to hear your own.")
        }
    }

    /// "Check safe to spend" — the hero's figure: left over this cycle (in − out), and the day rate after bills still to come.
    public static func safeToSpend(_ m: OverviewModel) -> String {
        if let l = m.lapse { return lapsed(l) }
        let left = m.remaining, d = m.days.left
        let line: String
        if m.ledger.inIsExpected {
            // walk finding 1: the plan's pay is not money you have, and nothing is "over" before it arrives
            return BeforePay.sentence(moneyIn: m.ledger.moneyIn, out: m.ledger.out, daysLeft: d, currency: m.currency, asOf: m.dataEnd)
        } else if left <= 0 {
            // the ledger's words, as the hero and the insight say it (no "budget" since D-founder-24)
            line = left == 0 ? String(localized: "Nothing is left over this cycle, with \(days(d)) to go.")
                : String(localized: "\(money(-left, m)) more has gone out than came in, with \(days(d)) to go.")
        } else if m.days.isLastDay {
            line = String(localized: "\(money(left, m)) left, and today is the last day of this cycle.")
        } else if m.ledger.dueTotal > 0 {
            // D-engineering-6: the bills still to come are not money to spend
            line = m.perDay > 0
                ? String(localized: "\(money(left, m)) left for \(days(d)). After \(money(m.ledger.dueTotal, m)) of bills still to come, that’s about \(money(m.perDay, m)) a day.")
                : String(localized: "\(money(left, m)) left for \(days(d)), and \(money(m.ledger.dueTotal, m)) of bills are still to come.")
        } else {
            line = String(localized: "\(money(left, m)) left for \(days(d)), about \(money(m.perDay, m)) a day.")
        }
        return line + asOf(m)
    }

    /// "Check days left in cycle".
    public static func daysLeft(_ m: OverviewModel) -> String {
        let end = spoken(m.days.end)
        if m.days.isLastDay { return String(localized: "Today is the last day of this cycle. The next one starts tomorrow.") }
        return String(localized: "\(days(m.days.left).capitalizedFirst) left in this cycle, including today. It ends on \(end).")
    }

    // MARK: -

    /// D3: past a lapse the hero will not show the old number as current, so neither does Siri.
    static func lapsed(_ l: Lapse.State) -> String {
        String(localized: "Your numbers haven’t been updated since \(day(l.since).map(spoken) ?? "a while"). Open \(Brand.name) to bring them up to date.")
    }

    /// Stale but not lapsed: the number stands, with the date it is as of (the hero's "as of").
    static func asOf(_ m: OverviewModel) -> String {
        guard let s = m.heroAsOf, let d = day(s) else { return "" }
        return String(localized: " That’s as of \(spoken(d)).")
    }

    /// `since` can be a date or a full timestamp (a bank's last sync); the day is its first ten characters.
    static func day(_ s: String) -> CalendarDay? { CalendarDay(iso: String(s.prefix(10))) }
    static func money(_ v: Double, _ m: OverviewModel) -> String { Money.text(v, m.currency) }
    static func days(_ n: Int) -> String { n == 1 ? String(localized: "1 day") : String(localized: "\(n) days") }

    static func spoken(_ d: CalendarDay) -> String { DayText.long(d) }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
