import Foundation

/// H1 — Settings → Profile and Settings → Budget, ported from `saveProfileFields` and
/// `saveBudgetFields` in web/app.html. They write the profile row's raw fields (the web's
/// names) so a field can also be CLEARED: the Codable model drops nils, which would make
/// "salary arrives any time" impossible to choose once month-end had been.
public enum SettingsEdit {
    public static let ageBands = ["18-24", "25-34", "35-44", "45-54", "55+"]
    /// The reasons onboarding writes (`Onboarding.reasons`, in that order), with Settings' labels.
    /// Native since 2026-10-27: several can be on at once; the web had one `GOALS` picker.
    public static let goals: [(key: String, label: String)] = [
        ("budgeting", String(localized: "Get spending under control")), ("bills", String(localized: "Bills & subscriptions")),
        ("saving", String(localized: "Build savings")), ("debt", String(localized: "Pay off debt")),
        ("investing", String(localized: "Start investing")),
    ]

    /// `goals` if the profile has it, else the old single `goal`, else none; canonical order, no unknowns.
    public static func reasons(of p: Profile) -> [String] {
        let raw = p.goals ?? p.goal.map { [$0] } ?? []
        return Onboarding.reasons.filter(raw.contains)
    }

    /// `saveProfileFields`: an empty name keeps the old one; the locale follows the country.
    public static func profileFields(name: String, currentName: String?, country: String, currency: String,
                                     ageBand: String?, goals: [String]) -> [String: JSONValue] {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let picked = Onboarding.reasons.filter(goals.contains)
        var out: [String: JSONValue] = [
            "display_name": n.isEmpty ? (currentName.map(JSONValue.string) ?? .null) : .string(n),
            "country": .string(country), "currency": .string(currency),
            "locale": .string((Onboarding.countryDefaults[country] ?? (currency: "EUR", locale: "en-GB")).locale),
            "age_band": ageBand.map(JSONValue.string) ?? .null,
        ]
        // both keys, together: `goals` (all) and `goal` (the first). Nothing picked leaves both as they were.
        if let first = picked.first { out["goals"] = .array(picked.map(JSONValue.string)); out["goal"] = .string(first) }
        return out
    }

    public struct BudgetDraft: Equatable, Sendable {
        public var income: Double
        public var fixed: [FixedExpense]
        public var invest: Double
        public var cycleDay: Int
        public var salaryMonthEnd: Bool
        public var chartsIncludeFixed: Bool
        /// `payday_learn`: nil in the store reads as on.
        public var paydayLearn: Bool
        public init(income: Double, fixed: [FixedExpense], invest: Double, cycleDay: Int, salaryMonthEnd: Bool, chartsIncludeFixed: Bool, paydayLearn: Bool = true) {
            self.income = income; self.fixed = fixed; self.invest = invest; self.cycleDay = cycleDay
            self.salaryMonthEnd = salaryMonthEnd; self.chartsIncludeFixed = chartsIncludeFixed; self.paydayLearn = paydayLearn
        }
        /// From the stored profile; legacy rent/gym/phone come through `Budget` as fixed costs.
        public init(_ p: Profile) {
            let b = Budget(profile: p)
            self.init(income: p.income, fixed: b.fixedExpenses, invest: p.investGoal, cycleDay: p.cycleDay,
                      salaryMonthEnd: p.salaryTiming == "month_end", chartsIncludeFixed: p.chartsIncludeFixed == true, paydayLearn: p.paydayLearn != false)
        }
        public var fixedTotal: Double { fixed.reduce(0) { $0 + $1.amount } }
        /// The preview line: what is left to spend each cycle.
        public var cycleBudget: Double { income - fixedTotal - invest }
    }

    /// `saveBudgetFields`: rows without a label are dropped, the cycle day is 1…28.
    public static func budgetFields(_ d: BudgetDraft) -> [String: JSONValue] {
        let fixed = d.fixed.compactMap { e -> JSONValue? in
            let l = e.label.trimmingCharacters(in: .whitespaces)
            return l.isEmpty ? nil : .object(["label": .string(l), "amount": .number(e.amount)])
        }
        return [
            "onboarded": .bool(true), "income": .number(d.income), "fixed_expenses": .array(fixed),
            "invest_goal": .number(d.invest), "cycle_day": .number(Double(min(28, max(1, d.cycleDay)))),
            "salary_timing": d.salaryMonthEnd ? .string("month_end") : .null,
            "charts_include_fixed": .bool(d.chartsIncludeFixed), "payday_learn": .bool(d.paydayLearn),
        ]
    }
}

extension JadeDB {
    /// H5 · "Data only — keep my setup" (`doReset(false)`): the web's eight tables emptied, the
    /// budget, country and modules kept. Natively the chats and the cached cycle read live in
    /// this store too (the web keeps chats in localStorage and clears them), so they go as well.
    /// Bank CONSENTS are not revoked by this — the web does not either; the rows just go.
    public static let resetTables = ["transactions", "incomes", "pantry_items", "holdings", "watchlist",
                                     "subscription_overrides", "custom_categories", "bank_connections"]

    public func resettingData() throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            for t in Self.resetTables { o[t] = [] }
            // Flow 12: a receipt's lines and the "not the same purchase" answers belong to rows that are gone
            o["chats"] = []; o["cycle_summary"] = []; o["receipt_lines"] = []; o["reconcile_declined"] = []
            var p = Self.table(o, "profiles")
            if !p.isEmpty { p[0]["savings_extra"] = 0; o["profiles"] = p }
        })
    }

    /// "Start fresh, keep my banks" (Karan, 2026-10-29): everything `resettingData` clears, plus the past cycles and the
    /// shop rules, so the numbers and the categorising start clean — but the bank connections stay, with `last_synced`
    /// cleared so the next sync fetches their whole history again (as far back as each bank still allows).
    public func resettingDataKeepingBanks() throws -> JadeDB {
        let banks = Self.table(rawObject, "bank_connections").map { c -> [String: Any] in var c = c; c["last_synced"] = nil; return c }
        return try JadeDB(plaintext: StoreWrite.apply(to: resettingData().plaintext) { o in
            o["bank_connections"] = banks; o["cycle_history"] = []
            var p = Self.table(o, "profiles")
            if !p.isEmpty { p[0]["merchant_rules"] = [String: String](); o["profiles"] = p }
        })
    }
}
