import Foundation

/// Flow 01 — onboarding, ported from `ONB_STEPS` / `onbFinalizeWrite()` in web/app.html and
/// checked against `onboarding_vectors.json` (scratchpad/gen_onboarding_vectors.mjs, which runs the
/// real JS). The reason step and module preset have diverged from the web since 2026-10-27.
///
/// Every web step is here (B1 finished 2026-10-24): the AI concierge shows only when the phone
/// is already signed in — native is local-first, so a fresh install skips it rather than asking
/// for an account mid-onboarding.
public enum Onboarding {
    /// Everything the steps collect. Committed to the store once, at the data step.
    public struct Draft: Equatable, Sendable {
        public var name = ""
        public var country = "AT"
        /// The reasons picked (`Onboarding.reasons`), always in that canonical order, not tap order.
        public var goals: [String] = [] { didSet { goals = Onboarding.reasons.filter(goals.contains) } }
        /// The primary reason: the first in canonical order. What the profile's `goal` holds.
        public var goal: String? { goals.first }
        public var income: Double = 0
        public var cycleDay = 1
        public var stability: String?            // steady | varies | irregular; nil = skipped (Flow 16: all may be skipped)
        public var fixed: [FixedExpense] = []
        public var gap: String?                  // no | family | savings; nil = skipped
        /// Flow 16 S6 (M6): "I'd like to save (optional)", a month. Stored as the plan's savings goal (`invest_goal`).
        public var save: Double = 0
        /// The modules step's switches. Nil until the user toggles one: until then the step follows the preset live.
        public var modules: [String]?
        /// The phone's tier; the preset drops modules it locks.
        public var tier = Modules.phoneTier
        /// The concierge step's free text. Never written to the store.
        public var situationText = ""
        public init() {}

        public var fixedTotal: Double { fixed.reduce(0) { $0 + $1.amount } }
        public var preset: Preset { Onboarding.preset(income: income, stability: stability ?? "steady", goals: goals, gap: gap ?? "no", tier: tier) }
        /// Flow 16 step 6, "For everything else": in − usual bills − to save.
        public var everythingElse: Double { income - fixedTotal - save }
        /// Money questions all skipped: step 6 says "No plan yet", never a €0.
        public var hasPlan: Bool { income > 0 }
    }

    public struct Preset: Equatable, Sendable {
        public let mods: [String]
        public let invest: Double
    }

    /// The goal step's reasons, in canonical order.
    public static let reasons = ["budgeting", "bills", "saving", "debt", "investing"]

    /// Reasons to modules. Native-owned since 2026-10-27; no longer the web's `journeyPreset`.
    /// The web picked one goal and a "tight" shortfall swapped the whole set (and switched on Smart
    /// Shop). Here the modules are the union of every reason picked, so a second reason never loses
    /// the first one's tabs; a shortfall (gap, irregular income) only zeroes or halves the set-aside
    /// and never removes tabs. Smart Shop is never picked for the user. Modules the tier locks drop out.
    public static func preset(income: Double, stability: String, goals: [String], gap: String, tier: String) -> Preset {
        var ids: Set<String> = ["plan"]
        for g in goals {
            switch g {
            case "budgeting", "bills": ids.insert("subscriptions")
            case "saving": ids.insert("savings")
            case "debt": ids.insert("debt")
            case "investing": ids.formUnion(["savings", "portfolio", "watchlist"])
            default: break
            }
        }
        if gap == "family" { ids.insert("debt") } else if gap == "savings" { ids.insert("savings") }
        let mods = Modules.all.map(\.id).filter { ids.contains($0) && $0 != "shop" && !Modules.locked($0, tier: tier) }
        var rate = goals.contains("investing") ? 0.10 : goals.contains("saving") ? 0.05 : 0
        if gap != "no" { rate = 0 } else if stability == "irregular" { rate /= 2 }
        // Design pilot walk M3 (2026-12-14): a savings goal is only one the user sets (D-founder-24 M3); a reason
        // picked in setup no longer sets one silently ("a €160 save target I was never asked for")
        _ = rate
        return Preset(mods: mods, invest: 0)
    }

    /// The income step's live line (`onbIncomePreview`): nil until income > 0, because
    /// a flickering €0 anchors nothing.
    public static func perDay(_ d: Draft) -> Double? {
        guard d.income > 0 else { return nil }
        return max(0, d.everythingElse) / 30
    }

    /// What is left for the cycle once fixed costs and the save target come out.
    public static func cycleBudget(_ d: Draft) -> Double { d.everythingElse }

    /// What gets stored from a list of fixed costs. The preview counts every amount, so an amount with no name keeps
    /// it under a default name (dropping it would change the budget just shown). Only a row with neither goes.
    /// Native-only: the web still drops it.
    public static func keptFixed(_ rows: [FixedExpense]) -> [FixedExpense] {
        rows.compactMap { e in
            let label = e.label.trimmingCharacters(in: .whitespaces)
            if !label.isEmpty { return FixedExpense(label: label, amount: e.amount) }
            return e.amount > 0 ? FixedExpense(label: String(localized: "Fixed cost"), amount: e.amount) : nil
        }
    }

    /// `onbFinalizeWrite()`: the profile row, in the web's exact field names, so a backup
    /// made here opens on the web and back.
    public static func finish(_ d: Draft, into db: JadeDB, today: CalendarDay = .today()) throws -> JadeDB {
        let def = countryDefaults[d.country] ?? countryDefaults["OTHER"]!
        let p = d.preset
        let fixed = keptFixed(d.fixed)
        var profile = db.profile ?? Profile(income: 0, investGoal: 0, cycleDay: 1)
        profile.income = d.income
        profile.investGoal = max(0, d.save)   // Flow 16 S6: the goal the user typed; never one set for them
        profile.cycleDay = d.cycleDay
        profile.fixedExpenses = fixed
        profile.country = d.country
        profile.currency = def.currency
        profile.goal = d.goal   // the primary reason; every reason is in `goals` below
        let name = d.name.trimmingCharacters(in: .whitespaces)
        var raw: [String: JSONValue] = [
            "locale": .string(def.locale),
            "enabled_modules": .array(writtenModules(d).map(JSONValue.string)),
            "onboarded": .bool(true),
            "goals": .array(d.goals.map(JSONValue.string)),
            // the cycle this falls in starts today, its budget cut to the days left (`CycleRule.firstFrom`)
            "first_cycle_from": .string(today.iso),
        ]
        // Flow 16 S7: kept on the phone (this store) to help plan; a skipped answer writes nothing
        if let s = d.stability { raw["income_stability"] = .string(s) }
        if let g = d.gap { raw["income_gap"] = .string(g) }
        if !name.isEmpty { raw["display_name"] = .string(name) }
        return try db.settingProfile(profile).settingProfileFields(raw)
    }

    /// `onbFinalizeWrite`'s module set: the user's picks when there are any, else the preset.
    /// Switching every module off writes the preset back, as on the web.
    public static func writtenModules(_ d: Draft) -> [String] {
        if let m = d.modules, !m.isEmpty { return m }
        return d.preset.mods
    }

    /// `onbToggleModule`: on goes to the end, off is removed.
    public static func toggling(_ id: String, in d: Draft) -> [String] {
        var on = d.modules ?? d.preset.mods
        if Modules.locked(id, tier: d.tier) { return on }   // a locked module cannot be switched on
        if let i = on.firstIndex(of: id) { on.remove(at: i) } else { on.append(id) }
        return on
    }

    /// `COUNTRY_DEFAULTS`: currency and number locale per country.
    public static let countryDefaults: [String: (currency: String, locale: String)] = [
        "AT": ("EUR", "de-AT"), "BE": ("EUR", "nl-BE"), "BG": ("EUR", "bg-BG"), "HR": ("EUR", "hr-HR"),
        "CY": ("EUR", "el-CY"), "CZ": ("CZK", "cs-CZ"), "DK": ("DKK", "da-DK"), "EE": ("EUR", "et-EE"),
        "FI": ("EUR", "fi-FI"), "FR": ("EUR", "fr-FR"), "DE": ("EUR", "de-DE"), "GR": ("EUR", "el-GR"),
        "HU": ("HUF", "hu-HU"), "IS": ("ISK", "is-IS"), "IE": ("EUR", "en-IE"), "IT": ("EUR", "it-IT"),
        "LV": ("EUR", "lv-LV"), "LI": ("CHF", "de-LI"), "LT": ("EUR", "lt-LT"), "LU": ("EUR", "fr-LU"),
        "MT": ("EUR", "en-MT"), "NL": ("EUR", "nl-NL"), "NO": ("NOK", "nb-NO"), "PL": ("PLN", "pl-PL"),
        "PT": ("EUR", "pt-PT"), "RO": ("RON", "ro-RO"), "SK": ("EUR", "sk-SK"), "SI": ("EUR", "sl-SI"),
        "ES": ("EUR", "es-ES"), "SE": ("SEK", "sv-SE"), "GB": ("GBP", "en-GB"), "CH": ("CHF", "de-CH"),
        "US": ("USD", "en-US"), "CA": ("CAD", "en-CA"), "AU": ("AUD", "en-AU"), "IN": ("INR", "en-IN"),
        "OTHER": ("EUR", "en-GB"),
    ]

    /// `COUNTRIES`, in the web's order.
    public static let countries: [(code: String, name: String)] = [
        ("AT", String(localized: "Austria")), ("BE", String(localized: "Belgium")), ("BG", String(localized: "Bulgaria")), ("HR", String(localized: "Croatia")), ("CY", String(localized: "Cyprus")),
        ("CZ", String(localized: "Czechia")), ("DK", String(localized: "Denmark")), ("EE", String(localized: "Estonia")), ("FI", String(localized: "Finland")), ("FR", String(localized: "France")),
        ("DE", String(localized: "Germany")), ("GR", String(localized: "Greece")), ("HU", String(localized: "Hungary")), ("IS", String(localized: "Iceland")), ("IE", String(localized: "Ireland")),
        ("IT", String(localized: "Italy")), ("LV", String(localized: "Latvia")), ("LI", String(localized: "Liechtenstein")), ("LT", String(localized: "Lithuania")), ("LU", String(localized: "Luxembourg")),
        ("MT", String(localized: "Malta")), ("NL", String(localized: "Netherlands")), ("NO", String(localized: "Norway")), ("PL", String(localized: "Poland")), ("PT", String(localized: "Portugal")),
        ("RO", String(localized: "Romania")), ("SK", String(localized: "Slovakia")), ("SI", String(localized: "Slovenia")), ("ES", String(localized: "Spain")), ("SE", String(localized: "Sweden")),
        ("GB", String(localized: "United Kingdom")), ("CH", String(localized: "Switzerland")), ("US", String(localized: "United States")), ("CA", String(localized: "Canada")),
        ("AU", String(localized: "Australia")), ("IN", String(localized: "India")), ("OTHER", String(localized: "Other")),
    ]

    /// JavaScript's `Math.round`: halves go up, toward +∞ (Swift's `.rounded()` goes away from zero).
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
}

/// The concierge step (`ai_intro` / `onbAskJade`): optional free text and an
/// optional two-sentence reflection from `ask-finly`. Checked against onboarding_vectors.json.
/// What the call sends is exactly the web's: the question, this context line, no history.
public enum Concierge {
    public static let question = String(localized: "In two warm, encouraging sentences, reflect on my situation and reassure me about getting started. Plain text only, no lists, no advice, and no numbers I did not give you.")
    /// The web waits nine seconds, then falls back.
    public static let timeout: TimeInterval = 9

    /// What they typed, trimmed.
    public static func said(_ d: Onboarding.Draft) -> String { d.situationText.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// `ctx`. `cur` is the currency symbol. Natively it is the drafted country's — the web
    /// still had the pre-onboarding currency at this step, because its profile is written later.
    public static func context(_ d: Onboarding.Draft, cur: String) -> String {
        let s = said(d)
        return "New user onboarding. Cycle income \(cur)\(fixed0(d.income)), cycle starts day \(d.cycleDay), income \(d.stability ?? "steady"), fixed costs \(cur)\(fixed0(d.fixedTotal)), goals \(d.goals.isEmpty ? "unset" : d.goals.joined(separator: ", ")). They said: \(s.isEmpty ? "nothing specific" : s)."
    }

    /// What shows when the call fails, times out, or hits a gate. Native's own choice: investing
    /// outranks saving, then a debt or a shortfall reads as "tight".
    public static func fallback(_ d: Onboarding.Draft) -> String {
        let k = d.goals.contains("investing") ? "investing" : d.goals.contains("saving") ? "saving"
            : (d.goals.contains("debt") || (d.gap ?? "no") != "no") ? "tight" : "simple"
        return messages[k]!
    }
    static let messages = [
        "tight": String(localized: "Steady first: \(Brand.name) budgets to what comes in, keeps what you owe in view, and flags what repeats."),
        "saving": String(localized: "Saving mode: your balances and a steady-saving projection are on, with a small monthly save target set."),
        "investing": String(localized: "Growth mode: savings plus a manual investment tracker and watchlist are on. Tracking only, never advice."),
        "simple": String(localized: "A simple start: your plan and a subscriptions audit are on. Add more from Settings any time."),
    ]

    /// JavaScript's `x.toFixed(0)` for the amounts a person types (halves up).
    static func fixed0(_ x: Double) -> String { String(Int(Onboarding.jsRound(x))) }
}

/// Flow 01 §4, the leak's fix: leaving onboarding with no data leaves a trace.
/// `deferred` is written once; a dismissal hides the card for the rest of that cycle only.
public struct SetupState: Codable, Equatable, Sendable {
    public var deferred: String?
    public var dismissedCycle: String?
    public init(deferred: String? = nil, dismissedCycle: String? = nil) {
        self.deferred = deferred; self.dismissedCycle = dismissedCycle
    }

    /// `setupNeeded()`: on a fact (deferred, nothing has ever landed), not a timer.
    public func cardNeeded(hasProfile: Bool, transactionCount: Int, cycleStart: String) -> Bool {
        hasProfile && transactionCount == 0 && deferred != nil && dismissedCycle != cycleStart
    }
}
