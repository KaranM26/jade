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
        public let daysLeft: Int
        public let weeksLeft, perWeek: Double
        public let end: String
        /// Items between today and the cycle's last day, inclusive — the ones counted.
        public let inWindow: [String]

        /// The hero's badge: `perWeek>0 ? (safe>60 ? good : warn) : bad`.
        public enum Tone: Sendable { case good, warn, bad }
        public var tone: Tone { perWeek > 0 ? (safe > 60 ? .good : .warn) : .bad }
    }

    /// `planCalc()`. Upcoming INCOME is left out of `safe` on purpose: a lump that has not
    /// landed is earmarked for debt or a buffer, never spread into the weekly figure.
    public static func calc(db: JadeDB, today: CalendarDay) -> Result? {
        guard let p = db.profile else { return nil }
        let b = Budget(profile: p)
        let bounds = CycleBounds.offset(0, cycleDay: b.cycleDay, today: today)
        let d = CycleDays.of(bounds, isCurrent: true, today: today)
        let t = Cycle.totals(transactions: db.transactions, income: db.incomes, bounds: bounds,
                             budget: b, categoryKeys: db.categoryKeys)
        let base = b.viewBudget - t.spent
        let window = db.upcoming.filter { $0.date >= today.iso && $0.date <= bounds.end.iso }
        let upIn = window.filter(\.isIn).reduce(0) { $0 + $1.amount }
        let upOut = window.filter { $0.kind == "out" }.reduce(0) { $0 + $1.amount }
        let weeks = max(1, Double(d.left) / 7)
        let safe = base - upOut
        return Result(budget: b.viewBudget, spent: t.spent, baseRemaining: base, upIn: upIn, upOut: upOut, safe: safe,
                      daysLeft: d.left, weeksLeft: weeks, perWeek: safe / weeks, end: bounds.end.iso, inWindow: window.map(\.id))
    }

    /// The `Ask Jade to plan my month` question, word for word.
    public static let askQuestion = String(localized: "Plan my month: using my income, what I have already spent this cycle, my upcoming income and planned expenses, and my debts, how much can I safely spend per week for the rest of the cycle, and what should I do with any income that is landing and with my debt? Show the short maths.")

    // MARK: D9 — the pause moment

    /// `pauseThreshold()`: a quarter of the cycle budget, never under €50.
    public static func pauseThreshold(_ plan: Result) -> Double { max(50, plan.budget * 0.25) }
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

    /// `openPauseMoment`'s two figures.
    public static func pause(amount: Double, plan: Result) -> Pause {
        let left = plan.baseRemaining
        let raw = left / Double(max(plan.daysLeft, 1))
        let perDay = max(1, raw)
        let days = max(1, Int((amount / perDay + 0.5).rounded(.down)))   // Math.round
        return Pause(days: raw >= 1 ? days : nil, after: left - amount)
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
