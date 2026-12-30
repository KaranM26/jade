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
    // Pre-2026 profiles predate `fixed_expenses` and carry three loose fields.
    // They are still in real stores, so they are still read here.
    public var rent: Double?
    public var gym: Double?
    public var phone: Double?
    public var country: String?
    /// What the user taught `classify()`: a cleaned/lowercased merchant key to
    /// a category. JSON preserves insertion order; `Dictionary` cannot — see
    /// `BankSync.classifier(for:)`, which sorts by key for determinism.
    public var merchantRules: [String: String]?
    /// Read by `AskContext` (the `buildAIContext()` port) and by the profile
    /// actions Jade can take. Optional: older stores do not carry them.
    public var currency: String?
    public var ageBand: String?
    public var goal: String?
    /// Every reason onboarding or Settings picked (canonical order); `goal` is the first. Older stores have only `goal`.
    public var goals: [String]?
    /// `"month_end"` or nil — the `set_salary_timing` action writes it.
    public var salaryTiming: String?
    /// nil or true: the cycle starts on the day the salary lands when that is up to 5 days early (`Payday`).
    public var paydayLearn: Bool?
    /// The day onboarding finished (ISO). The cycle it falls in starts THAT day, with its budget cut
    /// to the days left (Karan, 2026-10-29). Native only; absent in older and imported stores.
    public var firstCycleFrom: String?
    /// Category key → "bills" or "everyday", where the user moved a category from its default (D-founder-24).
    public var categoryGroups: [String: String]?
    /// Flow 16 S7 (D-research-2): the setup's "how steady" (steady | varies | irregular) and "gap" (no | family | savings)
    /// answers, kept on the phone only to help plan. nil when skipped or set up before Flow 16.
    public var incomeStability: String?
    public var incomeGap: String?
    /// Flow 15 §1.4a, typed bills: payee → bill → Yes/No; cycle start → skipped bills; cycle start → bill → chosen payment.
    /// nil in stores and backups written before them. See `TypedBills.Memory`.
    public var billAnswers: [String: [String: Bool]]?
    public var billSkips: [String: [String]]?
    public var billPicks: [String: [String: String]]?
    /// "Very irregular" pay has no day to expect it on: the plan's pay is shown without a date.
    public var payDayIsLoose: Bool { incomeStability == "irregular" }

    enum CodingKeys: String, CodingKey {
        case income
        case investGoal = "invest_goal"
        case cycleDay = "cycle_day"
        case fixedExpenses = "fixed_expenses"
        case rent, gym, phone, country
        case merchantRules = "merchant_rules"
        case currency, goal, goals
        case ageBand = "age_band"
        case salaryTiming = "salary_timing"
        case paydayLearn = "payday_learn"
        case firstCycleFrom = "first_cycle_from"
        case categoryGroups = "category_groups"
        case incomeStability = "income_stability"
        case incomeGap = "income_gap"
        case billAnswers = "bill_answers"
        case billSkips = "bill_skips"
        case billPicks = "bill_picks"
    }

    public init(income: Double, investGoal: Double, cycleDay: Int,
                fixedExpenses: [FixedExpense]? = nil,
                rent: Double? = nil, gym: Double? = nil, phone: Double? = nil,
                country: String? = nil, merchantRules: [String: String]? = nil,
                currency: String? = nil, ageBand: String? = nil, goal: String? = nil,
                salaryTiming: String? = nil, goals: [String]? = nil, paydayLearn: Bool? = nil) {
        self.income = income; self.investGoal = investGoal; self.cycleDay = cycleDay
        self.fixedExpenses = fixedExpenses
        self.rent = rent; self.gym = gym; self.phone = phone
        self.country = country; self.merchantRules = merchantRules
        self.currency = currency; self.ageBand = ageBand; self.goal = goal
        self.salaryTiming = salaryTiming; self.goals = goals; self.paydayLearn = paydayLearn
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
    /// Where the row came from — `"bank"` for anything a sync inserted, nil
    /// for a manual entry or a file import. `BankSync`'s dedupe only counts
    /// external ids on `source == "bank"` rows.
    public var source: String?
    public var externalID: String?
    public var currency: String?
    /// Money BACK, stored as a negative row in the category it offsets: "refund" (a shop
    /// paid back) or "repaid" (a friend paid back their share). Nil for ordinary spending.
    public var kind: String?
    /// The debt this row fed (C8). Set once; a linked row is never processed again.
    public var debtLinked: String?
    /// Taken off a debt by hand: a sender link never claims it again (Karan 2026-12-15).
    public var debtSkip: Bool?
    /// D6: the one row a shown treat made guilt-free. Set once, never cleared.
    public var treatOk: Bool?
    /// Flow 12: the bank's transaction date (when the bank gives one) and booking date, kept beside the display `date`.
    public var txDate: String?
    public var bookedDate: String?
    /// Flow 12: set on a bank/import row that a scanned receipt now counts instead (the purchase's `receipt_id`, or a plain receipt row's `id`); the row is also `excluded`.
    public var settledBy: String?
    /// Flow 12: rows sharing one are ONE purchase (a scanned receipt split by category); `amount` is that category's share.
    public var receiptID: String?

    enum CodingKeys: String, CodingKey {
        case id, date, amount, category, merchant, excluded, source, currency, kind
        case externalID = "external_id", debtLinked = "debt_linked", treatOk = "treat_ok", debtSkip = "debt_skip"
        case txDate = "tx_date", bookedDate = "booked_date", settledBy = "settled_by", receiptID = "receipt_id"
    }

    public init(id: String, date: String, amount: Double, category: String,
                merchant: String = "", excluded: Bool? = nil,
                source: String? = nil, externalID: String? = nil, currency: String? = nil, kind: String? = nil) {
        self.id = id; self.date = date; self.amount = amount
        self.category = category; self.merchant = merchant; self.excluded = excluded
        self.source = source; self.externalID = externalID; self.currency = currency; self.kind = kind
    }
}

public struct IncomeEntry: Codable, Sendable, Equatable {
    public var id: String
    public var date: String
    public var amount: Double
    public var excluded: Bool?
    public var label: String?
    public var externalID: String?
    public var currency: String?
    /// What this money in IS: "income", "transfer" (own accounts) or "debt" (a loan in, or
    /// one repaid to you) — the last two are kept but not counted. Nil: not decided yet.
    public var kind: String?
    public var debtLinked: String?
    /// Taken off a debt by hand: a sender link never claims it again (Karan 2026-12-15).
    public var debtSkip: Bool?

    enum CodingKeys: String, CodingKey {
        case id, date, amount, excluded, label, currency, kind
        case externalID = "external_id", debtLinked = "debt_linked", debtSkip = "debt_skip"
    }

    public init(id: String, date: String, amount: Double, excluded: Bool? = nil,
                label: String? = nil, externalID: String? = nil, currency: String? = nil, kind: String? = nil) {
        self.id = id; self.date = date; self.amount = amount; self.excluded = excluded
        self.label = label; self.externalID = externalID; self.currency = currency; self.kind = kind
    }
}

public struct BankConnection: Codable, Sendable, Equatable {
    public var id: String?
    public var sessionID: String?
    public var accountUID: String?
    public var bankCountry: String?
    public var accountName: String?
    public var ibanMasked: String?
    public var currency: String?
    public var accountType: String?
    public var accountUsage: String?
    public var createdAt: String?
    public var bankName: String?
    /// Full ISO-8601 timestamp, unlike the date-only fields above.
    public var lastSynced: String?
    /// When the bank's PSD2 consent runs out — 90 days at a time, granted once
    /// and then silently expiring. See `Consent`.
    public var validUntil: String?
    enum CodingKeys: String, CodingKey {
        case id
        case sessionID = "session_id"
        case accountUID = "account_uid"
        case bankCountry = "bank_country"
        case accountName = "account_name"
        case ibanMasked = "iban_masked"
        case currency
        case accountType = "account_type"
        case accountUsage = "account_usage"
        case createdAt = "created_at"
        case bankName = "bank_name", lastSynced = "last_synced", validUntil = "valid_until"
    }
    public init(bankName: String?, lastSynced: String?, validUntil: String? = nil,
                id: String? = nil, sessionID: String? = nil, accountUID: String? = nil,
                bankCountry: String? = nil, accountName: String? = nil, ibanMasked: String? = nil,
                currency: String? = nil, accountType: String? = nil, accountUsage: String? = nil,
                createdAt: String? = nil) {
        self.bankName = bankName; self.lastSynced = lastSynced; self.validUntil = validUntil
        self.id = id; self.sessionID = sessionID; self.accountUID = accountUID
        self.bankCountry = bankCountry; self.accountName = accountName; self.ibanMasked = ibanMasked
        self.currency = currency; self.accountType = accountType; self.accountUsage = accountUsage
        self.createdAt = createdAt
    }
}

/// A transaction the app is about to insert — no `id`, `user_id` or `created_at`:
/// those are assigned at insert time, mirroring `web/app.html`'s local shim.
public struct NewTransaction: Codable, Sendable, Equatable {
    public var date: String
    public var merchant: String
    public var amount: Double
    public var category: String
    public var source: String
    public var currency: String?
    public var externalID: String?
    public var excluded: Bool?
    public var kind: String?
    public var txDate: String?
    public var bookedDate: String?
    /// Flow 12: the purchase this row is one category of (see `Transaction.receiptID`).
    public var receiptID: String?
    enum CodingKeys: String, CodingKey {
        case date, merchant, amount, category, source, currency
        case externalID = "external_id", txDate = "tx_date", bookedDate = "booked_date", receiptID = "receipt_id"
        case excluded, kind
    }
    public init(date: String, merchant: String, amount: Double, category: String,
                source: String = "bank", currency: String? = nil, externalID: String? = nil,
                excluded: Bool? = nil, kind: String? = nil, txDate: String? = nil, bookedDate: String? = nil, receiptID: String? = nil) {
        self.receiptID = receiptID
        self.date = date; self.merchant = merchant; self.amount = amount; self.category = category
        self.source = source; self.currency = currency; self.externalID = externalID; self.excluded = excluded; self.kind = kind
        self.txDate = txDate; self.bookedDate = bookedDate
    }
}

/// An income entry the app is about to insert — same rule as `NewTransaction`.
public struct NewIncome: Codable, Sendable, Equatable {
    public var date: String
    public var label: String
    public var amount: Double
    public var currency: String?
    public var externalID: String?
    public var excluded: Bool?
    public var kind: String?
    enum CodingKeys: String, CodingKey {
        case date, label, amount, currency, excluded, kind
        case externalID = "external_id"
    }
    public init(date: String, label: String, amount: Double, currency: String? = nil, externalID: String? = nil,
                excluded: Bool? = nil, kind: String? = nil) {
        self.date = date; self.label = label; self.amount = amount
        self.currency = currency; self.externalID = externalID; self.excluded = excluded; self.kind = kind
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
    // cash got its own chart colour in the moss re-tune (2026-10-28, JadePalette.categoryColors);
    // household is native-only (2026-10-29, Flow 12: a receipt's toiletries and cleaning are not food)
    // bills, health and transport are native-only (Karan, 2026-10-29): energy, phone, insurance and rent;
    // pharmacy and doctor; fuel, public transport and taxis had no home and landed in Other
    // 2026-12-14 (D-founder-24): the standard set Karan agreed: bills first, then everyday. Gambling and
    // gaming left the standard list (`legacy`, MoneyModel.swift) but still count where rows carry them.
    // `bills` stays as "Other bills" for what the split in `refineBills` does not place.
    public static let builtIn: [String] = [
        "housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills",
        "groceries", "eating_out", "transport", "shopping", "health", "fun", "travel", "gifting", "household", "cash", "credit_card", "other",
    ]
    public static let fixedCostsKey = "fixed_costs"
}
