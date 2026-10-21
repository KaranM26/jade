import Foundation

/// Flow 01 — onboarding, ported from `ONB_STEPS` / `journeyPreset()` / `onbFinalizeWrite()`
/// in web/app.html and checked against `onboarding_vectors.json`
/// (scratchpad/gen_onboarding_vectors.mjs, which runs the real JS).
///
/// Native v1 asks the same questions minus three steps the phone cannot carry yet: the AI
/// concierge (needs an account mid-onboarding; native is local-first until a bank or Jade
/// is used), modules (none natively — the preset is still written), and notifications.
public enum Onboarding {
    /// Everything the steps collect. Committed to the store once, at the data step.
    public struct Draft: Equatable, Sendable {
        public var name = ""
        public var country = "AT"
        public var goal: String?                 // GOALS: budgeting | saving | debt | investing
        public var income: Double = 0
        public var cycleDay = 1
        public var stability: String?            // steady | varies | irregular
        public var fixed: [FixedExpense] = []
        public var gap = "no"                    // no | family | savings
        public init() {}

        public var fixedTotal: Double { fixed.reduce(0) { $0 + $1.amount } }
        public var preset: Preset { Onboarding.preset(income: income, stability: stability ?? "steady", goal: goal, gap: gap) }
    }

    public struct Preset: Equatable, Sendable {
        public let mods: [String]
        public let invest: Double
    }

    /// `journeyPreset(a)`. The message it also returns names web modules, so it is not ported.
    public static func preset(income: Double, stability: String, goal: String?, gap: String) -> Preset {
        var mods = ["plan"]
        var invest = 0.0
        let tight = gap != "no" || stability == "irregular" || goal == "budgeting" || goal == "debt"
        if tight {
            mods += ["subscriptions", "shop"]
            if gap == "family" { mods.append("debt") }
        } else if goal == "saving" {
            mods += ["savings", "subscriptions"]
            invest = jsRound(income * 0.05 / 10) * 10
        } else if goal == "investing" {
            mods += ["savings", "subscriptions", "portfolio", "watchlist"]
            invest = jsRound(income * 0.10 / 10) * 10
        } else {
            mods.append("subscriptions")
        }
        var seen = Set<String>()
        return Preset(mods: mods.filter { seen.insert($0).inserted }, invest: invest)
    }

    /// The income step's live line (`onbIncomePreview`): nil until income > 0, because
    /// a flickering €0 anchors nothing.
    public static func perDay(_ d: Draft) -> Double? {
        guard d.income > 0 else { return nil }
        return max(0, d.income - d.fixedTotal - d.preset.invest) / 30
    }

    /// What is left for the cycle once fixed costs and the save target come out.
    public static func cycleBudget(_ d: Draft) -> Double { d.income - d.fixedTotal - d.preset.invest }

    /// `onbFinalizeWrite()`: the profile row, in the web's exact field names, so a backup
    /// made here opens on the web and back. Fixed costs without a label are dropped.
    public static func finish(_ d: Draft, into db: JadeDB) throws -> JadeDB {
        let def = countryDefaults[d.country] ?? countryDefaults["OTHER"]!
        let p = d.preset
        let fixed = d.fixed.compactMap { e -> FixedExpense? in
            let label = e.label.trimmingCharacters(in: .whitespaces)
            return label.isEmpty ? nil : FixedExpense(label: label, amount: e.amount)
        }
        var profile = db.profile ?? Profile(income: 0, investGoal: 0, cycleDay: 1)
        profile.income = d.income
        profile.investGoal = p.invest
        profile.cycleDay = d.cycleDay
        profile.fixedExpenses = fixed
        profile.country = d.country
        profile.currency = def.currency
        profile.goal = d.goal
        let name = d.name.trimmingCharacters(in: .whitespaces)
        var raw: [String: JSONValue] = [
            "locale": .string(def.locale),
            "enabled_modules": .array(p.mods.map(JSONValue.string)),
            "onboarded": .bool(true),
        ]
        if !name.isEmpty { raw["display_name"] = .string(name) }
        return try db.settingProfile(profile).settingProfileFields(raw)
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
        ("AT", "Austria"), ("BE", "Belgium"), ("BG", "Bulgaria"), ("HR", "Croatia"), ("CY", "Cyprus"),
        ("CZ", "Czechia"), ("DK", "Denmark"), ("EE", "Estonia"), ("FI", "Finland"), ("FR", "France"),
        ("DE", "Germany"), ("GR", "Greece"), ("HU", "Hungary"), ("IS", "Iceland"), ("IE", "Ireland"),
        ("IT", "Italy"), ("LV", "Latvia"), ("LI", "Liechtenstein"), ("LT", "Lithuania"), ("LU", "Luxembourg"),
        ("MT", "Malta"), ("NL", "Netherlands"), ("NO", "Norway"), ("PL", "Poland"), ("PT", "Portugal"),
        ("RO", "Romania"), ("SK", "Slovakia"), ("SI", "Slovenia"), ("ES", "Spain"), ("SE", "Sweden"),
        ("GB", "United Kingdom"), ("CH", "Switzerland"), ("US", "United States"), ("CA", "Canada"),
        ("AU", "Australia"), ("IN", "India"), ("OTHER", "Other"),
    ]

    /// JavaScript's `Math.round`: halves go up, toward +∞ (Swift's `.rounded()` goes away from zero).
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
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
