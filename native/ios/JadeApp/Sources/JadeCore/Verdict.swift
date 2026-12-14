import Foundation

// ══════════════════════════════════════════════════════════════════════
// FLOW 03 · WHICH FORM OF THE VERDICT LEADS
// FLOW 07 · IS THIS NUMBER STILL ABOUT NOW
//
// The spine of the whole product is one sentence: "can I spend this, right
// now?" These types decide which form of that sentence to say, and whether it
// is safe to say it at all. A confidently wrong number is worse than no number.
//
// Ported from heroMood() / dataFreshness() / cyclesMissed() in web/app.html and
// checked against hero_vectors.json, which is generated from those functions.
// ══════════════════════════════════════════════════════════════════════

/// Below this many currency units per day, the per-day figure is not worth
/// leading with — it is arithmetic noise dressed as guidance.
public let heroPerDayFloor: Double = 3

public enum HeroMood: String, Sendable, Equatable {
    /// Form A. Payday, or a per-day figure too small to lead with: show the
    /// shape of the month.
    case shape
    /// Form B. The sentence this product exists to say: what today is worth.
    case verdict
    /// Past the budget. Said once, factually, with no adjective.
    case over

    /// `currency` is the profile's code; the per-day floor is scaled to it (nil is euros).
    public static func of(days: CycleDays?, remaining: Double, currency: String? = nil) -> HeroMood {
        guard let d = days, d.isCurrent else { return .shape }
        if remaining < 0 { return .over }
        if d.passed <= 3 { return .shape }              // payday wants the month's shape
        if remaining / Double(max(d.left, 1)) < FX.threshold(heroPerDayFloor, currency: currency) { return .shape }
        return .verdict
    }
}

public struct Freshness: Sendable, Equatable {
    public enum State: String, Sendable { case empty, fresh, stale }
    public enum Source: String, Sendable { case bank, file }

    public let state: State
    /// The date the number is actually AS OF — a bank's last sync, or the newest
    /// transaction. Nil only when there is nothing at all.
    public let since: String?
    public let source: Source?
    public let bank: String?

    /// Decision D1: 7 days for a bank rail, 14 for a file rail. Short enough that
    /// a wrong number cannot survive a week; long enough that someone importing a
    /// statement once a fortnight is not nagged for doing nothing wrong.
    public static let bankStaleDays = 7
    public static let fileStaleDays = 14

    /// `now` is an instant because a bank's `last_synced` is a timestamp; the
    /// transaction side is compared as a UTC day so it cannot drift with a zone.
    public static func evaluate(transactions: [Transaction], banks: [BankConnection], now: Date) -> Freshness {
        guard !transactions.isEmpty else {
            return Freshness(state: .empty, since: nil, source: nil, bank: nil)
        }
        // The STALEST connection dates the number: one bank syncing today does
        // not make a second bank's five-week-old data current.
        let synced = banks.filter { ($0.lastSynced ?? "").isEmpty == false }
        let oldest = synced.min { ($0.lastSynced ?? "") < ($1.lastSynced ?? "") }
        let everBank = !banks.isEmpty
        let syncAge = oldest?.lastSynced.flatMap(Self.isoTimestamp).map { Self.wholeDays(from: $0, to: now) }

        let newestTx = transactions.map(\.date).max() ?? ""
        let txAge = CalendarDay(iso: newestTx).map {
            Self.wholeDays(from: Date(timeIntervalSince1970: Double($0.serial) * 86_400), to: now)
        }

        // A connection that has NEVER synced is stale, not fresh — the absence of
        // a sync date is not evidence of a recent one.
        // ...and that holds beside a bank that did sync (X8, 2026-11-24): the never-synced one names the banner.
        let never = banks.first { ($0.lastSynced ?? "").isEmpty }
        if everBank && (never != nil || syncAge == nil || syncAge! > bankStaleDays) {
            let byNever = never != nil && syncAge != nil && syncAge! <= bankStaleDays   // only the never-synced bank makes it stale
            return Freshness(state: .stale, since: byNever ? nil : oldest?.lastSynced.map { String($0.prefix(10)) },
                             source: .bank, bank: byNever ? never?.bankName : oldest?.bankName)
        }
        if !everBank, let age = txAge, age > fileStaleDays {
            return Freshness(state: .stale, since: newestTx, source: .file, bank: nil)
        }
        return Freshness(state: .fresh, since: newestTx.isEmpty ? nil : newestTx,
                         source: everBank ? .bank : .file, bank: oldest?.bankName)
    }

    static func wholeDays(from: Date, to: Date) -> Int {
        Int(floor(to.timeIntervalSince(from) / 86_400))
    }

    static func isoTimestamp(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        // Fall back to the date part: a timestamp we cannot parse in full is
        // still better placed at its own midnight than treated as never synced.
        return CalendarDay(iso: s).map { Date(timeIntervalSince1970: Double($0.serial) * 86_400) }
    }
}

public enum Lapse {
    /// The gap measured the way the user experiences it: whole cycles, not days.
    /// The current, unclosed cycle is not "missed", which is why one is taken off.
    public static func cyclesMissed(since iso: String?, rule: CycleRule, today: CalendarDay) -> Int {
        guard let since = iso, !since.isEmpty else { return 0 }
        var n = 0
        for offset in 0..<24 {
            let b = CycleBounds.offset(offset, rule: rule, today: today)
            if b.start.iso <= since { break }
            n += 1
        }
        return max(0, n - 1)
    }

    /// `LAPSE_DAYS` / `LAPSE_FRESH_DAYS`: past a month (or a whole cycle) the number is no
    /// longer about now; past six months a fresh start is worth offering.
    public static let lapseDays = 30, veryOldDays = 180

    /// `lapseState()`: the third rung after fresh and stale. Nil while the stale banner
    /// is the right size of message (7–30 days, nothing missed).
    public struct State: Equatable, Sendable {
        public let since: String
        public let days: Int
        public let missed: Int
        public let veryOld: Bool
        public let source: Freshness.Source?
        public let bank: String?
    }
    public static func state(_ f: Freshness, rule: CycleRule, today: CalendarDay) -> State? {
        guard f.state == .stale, let since = f.since, let s = CalendarDay(iso: String(since.prefix(10))) else { return nil }
        let days = today.serial - s.serial
        let missed = cyclesMissed(since: since, rule: rule, today: today)
        if days <= lapseDays && missed < 1 { return nil }
        return State(since: s.iso, days: days, missed: missed, veryOld: days > veryOldDays, source: f.source, bank: f.bank)
    }
}
