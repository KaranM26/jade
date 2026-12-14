import Foundation

/// What the user has to spend, derived from the profile. Port of `buildB()`.
public struct Budget: Sendable, Equatable {
    public let income: Double
    public let fixedExpenses: [FixedExpense]
    public let fixed: Double
    public let investGoal: Double
    public let cycleDay: Int
    public let chartsIncludeFixed: Bool

    /// Extra income the user chose to count in THIS cycle (`ExtraPay`). `Budget(profile:)` leaves it 0
    /// (web-pinned); a cycle's consumer adds it with `with(extra:)`.
    public private(set) var extra: Double = 0
    public func with(extra e: Double) -> Budget { var b = self; b.extra = max(0, e); return b }

    /// The cycle's part of a full one (`CycleBounds.share`): below 1 only for the cycle the user
    /// joined in. It cuts the planned pot; the counted extra is real money and stays whole.
    public private(set) var share: Double = 1
    public func sharing(_ bounds: CycleBounds) -> Budget { var b = self; b.share = bounds.share; return b }
    /// A whole cycle's budget, before any counted extra: what a cut first cycle grows into.
    public var whole: Budget { var b = self; b.share = 1; b.extra = 0; return b }

    /// Income minus fixed costs minus the investing goal: the discretionary pot (plus the cycle's counted extra).
    public var ccBudget: Double { (income - fixed - investGoal) * share + extra }

    /// The figure the UI compares against. When fixed costs are blended INTO the
    /// cycle totals they must not also be subtracted from the budget, or they are
    /// counted twice and the hero reads low by exactly the rent.
    /// D-founder-24 (2026-12-14): the Overview hero and charts no longer read this (they are the Ledger). It still feeds
    /// pace, insights, nudges, Plan, Recap and Treat: OPEN — those must compare EVERYDAY spending against
    /// (income − usual bills − savings goal); see the overnight PROGRESS.md "Left for Design + Engineering".
    public var viewBudget: Double { chartsIncludeFixed ? (income - investGoal) * share + extra : ccBudget }

    /// B3 (2026-12-14): the profile's currency. A row still in another currency with no rate is left out of totals.
    public private(set) var currency: String? = nil

    public init(profile: Profile) {
        self.currency = profile.currency
        self.income = profile.income
        self.investGoal = profile.investGoal
        self.cycleDay = profile.cycleDay
        self.chartsIncludeFixed = profile.chartsIncludeFixed ?? false
        // Port of fixedExpensesList(): the list if present, otherwise the three
        // legacy fields, which are still sitting in stores created before it.
        if let list = profile.fixedExpenses {
            self.fixedExpenses = list.filter { !$0.label.trimmingCharacters(in: .whitespaces).isEmpty }
        } else {
            var legacy: [FixedExpense] = []
            if let r = profile.rent, r != 0 { legacy.append(FixedExpense(label: String(localized: "Rent"), amount: r)) }
            if let g = profile.gym, g != 0 { legacy.append(FixedExpense(label: String(localized: "Gym"), amount: g)) }
            if let p = profile.phone, p != 0 { legacy.append(FixedExpense(label: String(localized: "Phone"), amount: p)) }
            self.fixedExpenses = legacy
        }
        self.fixed = self.fixedExpenses.reduce(0) { $0 + $1.amount }
    }
}
