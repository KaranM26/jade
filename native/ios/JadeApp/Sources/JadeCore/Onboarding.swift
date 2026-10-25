import Foundation

/// Flow 01 — onboarding, ported from `ONB_STEPS` / `journeyPreset()` / `onbFinalizeWrite()`
/// in web/app.html and checked against `onboarding_vectors.json`
/// (scratchpad/gen_onboarding_vectors.mjs, which runs the real JS).
///
/// Every web step is here (B1 finished 2026-10-24): the AI concierge shows only when the phone
/// is already signed in — native is local-first, so a fresh install skips it rather than asking
/// for an account mid-onboarding.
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
        /// The modules step's switches. Nil until that step first shows (it starts from the preset).
        public var modules: [String]?
        /// The concierge step: a situation (`situations`) and free text. Never written to the store.
        public var situation: String?
        public var situationText = ""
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
            "enabled_modules": .array(writtenModules(d).map(JSONValue.string)),
            "onboarded": .bool(true),
        ]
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

/// The concierge step (`ai_intro` / `onbAskJade`): a situation, optional free text, and an
/// optional two-sentence reflection from `ask-finly`. Checked against onboarding_vectors.json.
/// What the call sends is exactly the web's: the question, this context line, no history.
public enum Concierge {
    /// `ONB_SITUATIONS` with `onb.sit.*`.
    public static let situations: [(key: String, label: String)] = [
        ("control", String(localized: "Just want to stop leaking money")), ("save", String(localized: "Saving for something specific")),
        ("debt", String(localized: "Getting out from under debt")), ("invest", String(localized: "Ready to start investing")),
    ]
    public static let question = String(localized: "In two warm, encouraging sentences, reflect on my situation and reassure me about getting started. Plain text only, no lists, no advice, and no numbers I did not give you.")
    /// The web waits nine seconds, then falls back.
    public static let timeout: TimeInterval = 9

    /// `sit`: the picked situation and the free text, joined by " — ".
    public static func said(_ d: Onboarding.Draft) -> String {
        [d.situation.flatMap { k in situations.first { $0.key == k }?.label } ?? "",
         d.situationText.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }.joined(separator: " — ")
    }

    /// `ctx`. `cur` is the currency symbol. Natively it is the drafted country's — the web
    /// still had the pre-onboarding currency at this step, because its profile is written later.
    public static func context(_ d: Onboarding.Draft, cur: String) -> String {
        let s = said(d)
        return "New user onboarding. Cycle income \(cur)\(fixed0(d.income)), cycle starts day \(d.cycleDay), income \(d.stability ?? "steady"), fixed costs \(cur)\(fixed0(d.fixedTotal)), goal \(d.goal ?? "unset"). They said: \(s.isEmpty ? "nothing specific" : s)."
    }

    /// What shows when the call fails, times out, or hits a gate: `jn.msg.*` by goal.
    /// Not journeyPreset's choice — irregular income alone does not make it "tight" here.
    public static func fallback(_ d: Onboarding.Draft) -> String {
        let k = d.goal == "saving" ? "saving" : d.goal == "investing" ? "investing"
            : (d.goal == "debt" || d.goal == "budgeting" || d.gap != "no") ? "tight" : "simple"
        return messages[k]!
    }
    static let messages = [
        "tight": String(localized: "Stability-first: budget to your income, watch subscriptions and groceries for leaks, and track what you owe. Investing stays off until you are steady."),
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
