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
        case .noData: "There’s no budget to read yet. Open \(Brand.name) once to set it up, then ask me again."
        // A2: the owner chose a lock, so a voice answer must not walk round it
        case .locked: "\(Brand.name) is locked. Open it to see your numbers."
        case .demo: "\(Brand.name) is showing its sample budget. Leave the demo to hear your own numbers."
        }
    }

    /// "Check safe to spend" — the hero's figure: the cycle's budget less what is spent, and the day rate.
    public static func safeToSpend(_ m: OverviewModel) -> String {
        if let l = m.lapse { return lapsed(l) }
        let left = m.remaining, d = m.days.left
        let line: String
        if left <= 0 {
            line = left == 0 ? "Your budget for this cycle is used up, with \(days(d)) to go."
                : "You’re \(money(-left, m)) over budget, with \(days(d)) to go."
        } else if m.days.isLastDay {
            line = "\(money(left, m)) left, and today is the last day of this cycle."
        } else {
            line = "\(money(left, m)) left for \(days(d)), about \(money(m.perDay, m)) a day."
        }
        return line + asOf(m)
    }

    /// "Check days left in cycle".
    public static func daysLeft(_ m: OverviewModel) -> String {
        let end = spoken(m.days.end)
        if m.days.isLastDay { return "Today is the last day of this cycle. The next one starts tomorrow." }
        return "\(days(m.days.left).capitalizedFirst) left in this cycle, including today. It ends on \(end)."
    }

    // MARK: -

    /// D3: past a lapse the hero will not show the old number as current, so neither does Siri.
    static func lapsed(_ l: Lapse.State) -> String {
        "Your numbers haven’t been updated since \(day(l.since).map(spoken) ?? "a while"). Open \(Brand.name) to bring them up to date."
    }

    /// Stale but not lapsed: the number stands, with the date it is as of (the hero's "as of").
    static func asOf(_ m: OverviewModel) -> String {
        guard let s = m.heroAsOf, let d = day(s) else { return "" }
        return " That’s as of \(spoken(d))."
    }

    /// `since` can be a date or a full timestamp (a bank's last sync); the day is its first ten characters.
    static func day(_ s: String) -> CalendarDay? { CalendarDay(iso: String(s.prefix(10))) }
    static func money(_ v: Double, _ m: OverviewModel) -> String { Money.text(v, m.currency) }
    static func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }

    /// "31 October" — a date read out, not an ISO string. Fixed English, like every native string today (A8).
    static func spoken(_ d: CalendarDay) -> String {
        let months = ["January", "February", "March", "April", "May", "June", "July", "August",
                      "September", "October", "November", "December"]
        return "\(d.day) \(months[d.month - 1])"
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
