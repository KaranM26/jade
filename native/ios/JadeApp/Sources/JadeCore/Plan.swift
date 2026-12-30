import Foundation

/// G1 — the Plan module: money the user expects in or plans to spend before the cycle ends,
/// and what that leaves per week. Ported from `planCalc`, `saveUpcoming` and `deleteUpcoming`
/// in web/app.html; D9 — the pause before planning a large outflow — from `pauseThreshold`,
/// `needsPause` and `openPauseMoment`. Checked against plan_vectors.json
/// (`scratchpad/gen_plan_vectors.mjs` runs the real JS).
public struct Upcoming: Sendable, Equatable, Identifiable {
    public let id: String
    /// "in" or "out".
    public let kind: String
    public let label: String
    public let amount: Double
    /// ISO day, compared lexically like every stored date.
    public let date: String
    public let note: String
    public var isIn: Bool { kind == "in" }
}

public enum Plan {
    public struct Result: Sendable, Equatable {
        public let budget, spent, baseRemaining, upIn, upOut, safe: Double
        /// Design re-walk 2026-12-14: bills still to come and the savings goal, each in its own cell
        public var due = 0.0, savingsGoal = 0.0
        /// Design check 12-30: typed bills marked "Not this cycle": the way back into the bills sheet when `due` is 0.
        public var skippedBills = 0
        /// Walk finding 1: the pay has not come in yet, so the free figures make no claim (Design 2026-12-26).
        public var payExpected = false
        /// Walk finding 2 (Design recheck 12-26): the newest imported day when the statement ends early, so Plan dates its figures.
        public var asOf: String?
        public let daysLeft: Int
        public let weeksLeft, perWeek: Double
        public let end: String
        /// Items between today and the cycle's last day, inclusive — the ones counted.
        public let inWindow: [String]
        /// "out" items in the window that already posted as a transaction (ids). Not in `upOut`.
        public let settled: [String]
        /// The profile's currency code, for scaling the euro thresholds below.
        public let currency: String?

        /// The hero's badge: `perWeek>0 ? (safe>60 ? good : warn) : bad` (the 60 scaled to the currency).
        public enum Tone: Sendable { case good, warn, bad }
        /// Walk finding 12: under a week left, a per-week figure invites spending a month's money in days;
        /// the plan shows the total until the cycle's last day instead.
        public var showsTotal: Bool { daysLeft < 7 }
        public var tone: Tone { perWeek > 0 ? (safe > FX.threshold(60, currency: currency) ? .good : .warn) : .bad }
    }

    /// `planCalc()`. Upcoming INCOME is left out of `safe` on purpose: a lump that has not
    /// landed is earmarked for debt or a buffer, never spread into the weekly figure.
    public static func calc(db: JadeDB, today: CalendarDay) -> Result? {
        guard let p = db.profile else { return nil }
        let bounds = CycleBounds.offset(0, rule: db.cycleRule, today: today)
        let b = Budget(profile: p).with(extra: db.extraBudget(for: bounds)).sharing(bounds)
        let d = CycleDays.of(bounds, isCurrent: true, today: today)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds,
                             budget: b, categoryKeys: db.categoryKeys)
        // D-founder-28: start from the hero's left over (never the plan budget minus real spending: that counted rent twice)
        let ledger = Ledger.of(profile: p, transactions: db.transactions, income: db.incomes, bounds: bounds,
                               previous: CycleBounds.offset(1, rule: db.cycleRule, today: today), categoryKeys: db.categoryKeys, share: b.share)
        let base = ledger.leftOver
        let window = db.upcoming.filter { $0.date >= today.iso && $0.date <= bounds.end.iso }
        let upIn = window.filter(\.isIn).reduce(0) { $0 + $1.amount }
        // Native-owned since 2026-10-27: a planned bill that already posted this cycle is not
        // counted twice (once as spent, once as upcoming). One transaction settles one item.
        var used = Set<Int>(), settled: [String] = []
        let cycleTx = db.transactions.enumerated().filter { $0.element.excluded != true && $0.element.amount > 0 && bounds.contains(iso: $0.element.date) }
        for item in window where item.kind == "out" {
            let k = Subscriptions.key(item.label)
            guard !k.isEmpty, let day = CalendarDay(iso: item.date) else { continue }
            let from = CalendarDay(serial: day.serial - 10).iso
            if let m = cycleTx.first(where: { !used.contains($0.offset) && Plan.keyMatch(k, Subscriptions.key($0.element.merchant))
                && abs($0.element.amount - item.amount) <= 0.1 * item.amount && $0.element.date >= from && $0.element.date <= today.iso }) {
                used.insert(m.offset); settled.append(item.id)
            }
        }
        let due = ledger.stillToCome.reduce(0) { $0 + $1.amount }
        // Flow 15 §1.4a rule 8: a planned expense with the same name as a bill still to come is counted once, the larger
        // amount: the planned item counts only for what it adds beyond that bill. One bill pairs with one item.
        var paired = Set<Int>(), overlap = 0.0
        for item in window where item.kind == "out" && !settled.contains(item.id) {
            let k = Subscriptions.key(item.label)
            if let j = ledger.stillToCome.indices.first(where: { !paired.contains($0) && Plan.keyMatch(k, Subscriptions.key(ledger.stillToCome[$0].name)) }) {
                paired.insert(j); overlap += min(item.amount, ledger.stillToCome[j].amount)
            }
        }
        let upOut = window.filter { $0.kind == "out" && !settled.contains($0.id) }.reduce(0) { $0 + $1.amount } - overlap
        let weeks = max(1, Double(d.left) / 7)
        // Design pilot walk M4 (2026-12-14): the same free-to-spend as Overview's: left over − bills still to come
        // − planned items − the savings goal
        let safe = base - due - upOut - ledger.savingsGoal
        var r = Result(budget: ledger.moneyIn, spent: t.spent, baseRemaining: base, upIn: upIn, upOut: upOut, safe: safe,
                      daysLeft: d.left, weeksLeft: weeks, perWeek: safe / weeks, end: bounds.end.iso, inWindow: window.map(\.id),
                      settled: settled, currency: p.currency)
        r.skippedBills = ledger.typedBills.filter(\.skipped).count
        r.due = due; r.savingsGoal = ledger.savingsGoal; r.payExpected = ledger.inIsExpected
        r.asOf = DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today)?.iso
        return r
    }

    /// Native-owned since 2026-10-27: a label settles against a merchant when the keys are equal,
    /// one is a prefix of the other at a word edge (the shorter ≥ 4 characters, the next character not a letter or digit), or the label is a whole word of
    /// the merchant (≥ 4 characters): "Netflix" ↔ "NETFLIX.COM 4412". The amount and date guards stay.
    static func keyMatch(_ lk: String, _ mk: String) -> Bool {
        guard !lk.isEmpty, !mk.isEmpty else { return false }
        if lk == mk { return true }
        if min(lk.count, mk.count) >= 4 {
            // a prefix counts only when the longer key's next character is not a letter or digit: rent ↔ "rent 2026", not "rentokil"
            let (s, l) = lk.count <= mk.count ? (lk, mk) : (mk, lk)
            if l.hasPrefix(s), let n = l.dropFirst(s.count).first, !(n.isLetter || n.isNumber) { return true }
        }
        return lk.count >= 4 && mk.split(whereSeparator: { $0 == " " || $0 == "." || $0.isWhitespace }).contains { String($0) == lk }
    }

    /// The `Ask Jade to plan my month` question, word for word.
    public static let askQuestion = String(localized: "Plan my month: using my income, what I have already spent this cycle, my upcoming income and planned expenses, and my debts, how much can I safely spend per week for the rest of the cycle, and what should I do with any income that is landing and with my debt? Show the short maths.")

    // MARK: D9 — the pause moment

    /// `pauseThreshold()`: a quarter of the cycle budget, never under €50 (scaled to the currency).
    public static func pauseThreshold(_ plan: Result) -> Double { max(FX.threshold(50, currency: plan.currency), plan.budget * 0.25) }
    /// `needsPause(kind, amount)`: only planned OUTFLOWS that large.
    public static func needsPause(kind: String, amount: Double, plan: Result) -> Bool {
        kind == "out" && amount >= pauseThreshold(plan)
    }
    /// How long the confirm button waits (`PAUSE_MS`).
    public static let pauseSeconds = 8

    public struct Pause: Sendable, Equatable {
        /// "about {n} days of your everyday spending" — nil when there is no everyday
        /// spending left to measure against (the web floors it at €1/day and says
        /// "about 380 days" for €380; native leaves the sentence out instead).
        public let days: Int?
        /// What is left after it; negative is over.
        public let after: Double
    }

    /// Design check 12-30: the Free to spend Plan would show once this planned item is added (same-name rule included),
    /// worked out on a copy of `db`; the store is not touched. `pause(...).after` stays the web's figure.
    public static func freeAfter(adding label: String, amount: Double, date: String, db: JadeDB, today: CalendarDay) -> Double? {
        calc(db: (try? db.addingUpcoming(kind: "out", label: label, amount: amount, date: date)) ?? db, today: today)?.safe
    }

    /// `openPauseMoment`'s two figures.
    public static func pause(amount: Double, plan: Result) -> Pause {
        let left = plan.baseRemaining
        let raw = left / Double(max(plan.daysLeft, 1))
        let floor = FX.threshold(1, currency: plan.currency)
        let perDay = max(floor, raw)
        let days = max(1, Int((amount / perDay + 0.5).rounded(.down)))   // Math.round
        return Pause(days: raw >= floor ? days : nil, after: left - amount)
    }
}

extension JadeDB {
    /// The `upcoming` table. Amounts arrive as numbers or numeric strings (`+u.amount||0`).
    public var upcoming: [Upcoming] {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [] }
        return Self.table(o, "upcoming").compactMap { r in
            guard let id = r["id"] as? String, let date = r["date"] as? String else { return nil }
            return Upcoming(id: id, kind: r["kind"] as? String == "out" ? "out" : "in", label: r["label"] as? String ?? "",
                            amount: JSONValue(any: r["amount"]).jsNumber ?? 0, date: date, note: r["note"] as? String ?? "")
        }
    }

    /// `saveUpcoming`: a label and an amount are required; the amount is never negative.
    public func addingUpcoming(kind: String, label: String, amount: Double, date: String) throws -> JadeDB {
        let row: [String: Any] = ["id": UUID().uuidString.lowercased(), "kind": kind == "out" ? "out" : "in",
                                  "label": label, "amount": max(0, amount), "date": date, "note": "",
                                  "currency": profile?.currency ?? "EUR", "created_at": Self.isoNow(Date())]
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["upcoming"] = Self.table(o, "upcoming") + [row] })
    }

    public func deletingUpcoming(id: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["upcoming"] = Self.table(o, "upcoming").filter { $0["id"] as? String != id } })
    }
}
