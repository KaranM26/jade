import Foundation

// The stored shapes, as they exist in the encrypted blob JadeStore opens. Field
// names match the JS exactly — this decodes the same JSON `web/app.html` writes,
// so a native launch reads a store the webview build made without a conversion
// step. That is the whole reason Phase 0.1 built the store layer first.

public struct Profile: Codable, Sendable, Equatable {
    public var income: Double
    public var investGoal: Double
    public var cycleDay: Int
    public var fixedExpenses: [FixedExpense]?
    public var chartsIncludeFixed: Bool?
    // Pre-2026 profiles predate `fixed_expenses` and carry three loose fields.
    // They are still in real stores, so they are still read here.
    public var rent: Double?
    public var gym: Double?
    public var phone: Double?

    enum CodingKeys: String, CodingKey {
        case income
        case investGoal = "invest_goal"
        case cycleDay = "cycle_day"
        case fixedExpenses = "fixed_expenses"
        case chartsIncludeFixed = "charts_include_fixed"
        case rent, gym, phone
    }

    public init(income: Double, investGoal: Double, cycleDay: Int,
                fixedExpenses: [FixedExpense]? = nil, chartsIncludeFixed: Bool? = nil,
                rent: Double? = nil, gym: Double? = nil, phone: Double? = nil) {
        self.income = income; self.investGoal = investGoal; self.cycleDay = cycleDay
        self.fixedExpenses = fixedExpenses; self.chartsIncludeFixed = chartsIncludeFixed
        self.rent = rent; self.gym = gym; self.phone = phone
    }
}

public struct FixedExpense: Codable, Sendable, Equatable {
    public var label: String
    public var amount: Double
    public init(label: String, amount: Double) { self.label = label; self.amount = amount }
}

/// Dates are ISO `yyyy-MM-dd` STRINGS and are compared lexically, never parsed
/// into a `Date` for comparison. That is the rule in CLAUDE.md and it exists
/// because a `Date` carries a time zone that a stored calendar day does not.
public struct Transaction: Codable, Sendable, Equatable {
    public var id: String
    public var date: String
    public var amount: Double
    public var category: String
    public var merchant: String
    /// Self-transfers and credit-card bill payments: real money movements, but
    /// not spending. Excluded from the cycle total on both sides.
    public var excluded: Bool?

    public init(id: String, date: String, amount: Double, category: String,
                merchant: String = "", excluded: Bool? = nil) {
        self.id = id; self.date = date; self.amount = amount
        self.category = category; self.merchant = merchant; self.excluded = excluded
    }
}

public struct IncomeEntry: Codable, Sendable, Equatable {
    public var id: String
    public var date: String
    public var amount: Double
    public var excluded: Bool?
    public init(id: String, date: String, amount: Double, excluded: Bool? = nil) {
        self.id = id; self.date = date; self.amount = amount; self.excluded = excluded
    }
}

public struct BankConnection: Codable, Sendable, Equatable {
    public var bankName: String?
    /// Full ISO-8601 timestamp, unlike the date-only fields above.
    public var lastSynced: String?
    /// When the bank's PSD2 consent runs out — 90 days at a time, granted once
    /// and then silently expiring. See `Consent`.
    public var validUntil: String?
    enum CodingKeys: String, CodingKey {
        case bankName = "bank_name", lastSynced = "last_synced", validUntil = "valid_until"
    }
    public init(bankName: String?, lastSynced: String?, validUntil: String? = nil) {
        self.bankName = bankName; self.lastSynced = lastSynced; self.validUntil = validUntil
    }
}

/// The built-in category keys, in `CATS` order.
///
/// A cycle total is the sum over THESE keys, not over every key present in the
/// data — a transaction carrying a key that is not here is skipped, exactly as
/// `getCycleTotals()` skips it. `deleteCategory()` reassigns orphans to `other`
/// so it should not arise, but the two implementations have to agree if it does.
///
/// This list is checked against the one generated out of `web/app.html`
/// (`catKeys` in hero_vectors.json), because a copy that drifts produces a total
/// that is wrong without any single scenario necessarily noticing.
public enum Categories {
    public static let builtIn: [String] = [
        "eating_out", "groceries", "subscriptions", "shopping", "travel",
        "fitness", "gambling", "gaming", "gifting", "other",
    ]
    public static let fixedCostsKey = "fixed_costs"
}
