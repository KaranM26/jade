import Foundation

/// A10 — the module registry and the tabs it makes, ported from `MODULES`, `TAB_GROUPS`,
/// `enabledModules`, `tierModules`, `topLevelTabs` and `toggleModule` in web/app.html.
/// Checked against modules_vectors.json (`scratchpad/gen_modules_vectors.mjs` runs the real JS).
///
/// The switches are the web's own `enabled_modules`, so a profile set on the web carries over.
/// A module whose screen is not native yet still gets its tab; the tab says what it will do.
/// Turning a module off only hides the tab — its data is never touched (Flow 11).
public enum Modules {
    public struct Info: Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
        /// SF Symbol for the web's icon.
        public let icon: String
        /// `mod.<id>.desc`, the web's English copy.
        public let description: String
        /// Whether a native screen exists for it yet.
        public let built: Bool
    }

    /// `MODULES`, in the web's order (Settings → Modules lists them in this order).
    public static let all: [Info] = [
        Info(id: "plan", label: String(localized: "Plan"), icon: "target",
             description: String(localized: "A forward look at the rest of your cycle: safe-to-spend per week, plus upcoming income and planned expenses. Ask \(Brand.name) to plan your month."), built: true),
        Info(id: "shop", label: String(localized: "Smart Shop"), icon: "cart",
             description: String(localized: "Pantry tracker that learns what you buy regularly and auto-builds your shopping list before you run out."), built: true),
        Info(id: "portfolio", label: String(localized: "Portfolio"), icon: "chart.line.uptrend.xyaxis",
             description: String(localized: "Track investments you own: value and profit/loss. Tracking only, never advice."), built: true),
        Info(id: "subscriptions", label: String(localized: "Subscriptions"), icon: "repeat",
             description: String(localized: "Finds recurring payments in your transactions and shows what they really cost per month and year."), built: true),
        Info(id: "savings", label: String(localized: "Savings"), icon: "dollarsign.circle",
             description: String(localized: "All your balances in one place, plus a projection of where steady saving takes you."), built: true),
        Info(id: "debt", label: String(localized: "Loans"), icon: "creditcard",
             description: String(localized: "Track money you owe - to family, friends, or anyone - as a real balance you pay down over time."), built: true),
        Info(id: "watchlist", label: String(localized: "Watchlist"), icon: "sparkles",
             description: String(localized: "Stocks and ETFs you are keeping an eye on, with notes from your own research chats."), built: true),
    ]
    public static func info(_ id: String) -> Info? { all.first { $0.id == id } }
    public static let footnote = String(localized: "Modules add tabs to your app. Turn on only what you use, keep it lean.")

    /// `TAB_GROUPS`: a group forms only when 2+ of its members are present.
    public struct Group: Sendable, Equatable {
        public let id: String, label: String, icon: String, members: [String]
    }
    public static let groups: [Group] = [
        Group(id: "money", label: String(localized: "Money"), icon: "wallet.bifold",
              members: ["history", "mod_plan", "mod_shop", "mod_subscriptions", "mod_savings", "mod_debt"]),
        Group(id: "invest", label: String(localized: "Invest"), icon: "chart.line.uptrend.xyaxis",
              members: ["mod_portfolio", "mod_watchlist"]),
    ]

    /// `enabledModules()`: the stored list, unknown keys dropped. Natively also deduplicated
    /// (the web keeps a repeat, and a repeated flat module would draw two tabs).
    public static func enabled(_ stored: JSONValue?) -> [String] {
        guard case .array(let a)? = stored else { return [] }
        var seen = Set<String>()
        return a.compactMap { $0.stringValue }.filter { info($0) != nil && seen.insert($0).inserted }
    }

    /// The phone's tier. TEMPORARY (Karan, 2026-10-23): tier logic is off so Portfolio can be
    /// tested by hand — every phone reads as Max, so Portfolio shows and the market calls are made
    /// (the server still gates them by the account's real tier). Put back before release: return
    /// "free" here until Flow 09 reads the real entitlement. A DEBUG build launched with
    /// `-jadeTier free|plus|max` reads that instead.
    public static var phoneTier: String {
        #if DEBUG
        if let t = UserDefaults.standard.string(forKey: "jadeTier"), ["free", "plus", "max"].contains(t) { return t }
        #endif
        return "max"
    }

    /// `tierModules()`: Portfolio is Plus/Max — hidden on Free, not teased.
    public static func visible(_ enabled: [String], tier: String = phoneTier) -> [String] {
        enabled.filter { !($0 == "portfolio" && tier == "free") }
    }
    /// Whether a module can be switched on here (`pageModules`' lock).
    public static func locked(_ id: String, tier: String = phoneTier) -> Bool { id == "portfolio" && tier == "free" }

    /// One entry of the tab bar, before Settings is appended: a view ("cycle", "history",
    /// "mod_<id>", "ai" — the web's ids) or a group with the members that are present.
    public enum Nav: Equatable, Sendable {
        case view(String)
        case group(Group, present: [String])
    }

    /// `topLevelTabs()`.
    public static func topLevel(_ visible: [String]) -> [Nav] {
        let flat = ["cycle", "history"] + visible.map { "mod_" + $0 }
        let avail = flat + ["ai"]
        var formed: [(Group, [String])] = []
        for g in groups {
            let present = g.members.filter(avail.contains)
            if present.count >= 2 { formed.append((g, present)) }
        }
        var tabs: [Nav] = []
        for id in flat {
            if let (g, present) = formed.first(where: { $0.1.contains(id) }) {
                if !tabs.contains(where: { if case .group(let x, _) = $0 { return x.id == g.id }; return false }) {
                    tabs.append(.group(g, present: present))
                }
            } else { tabs.append(.view(id)) }
        }
        return tabs + [.view("ai")]
    }

    /// `toggleModule(key, on)`: the list it writes (unknown keys fall out, as on the web).
    public static func toggled(_ enabled: [String], _ key: String, on: Bool) -> [String] {
        on ? (enabled.contains(key) ? enabled : enabled + [key]) : enabled.filter { $0 != key }
    }

    public static func field(_ list: [String]) -> [String: JSONValue] {
        ["enabled_modules": .array(list.map(JSONValue.string))]
    }
}

extension JadeDB {
    /// The profile's modules, as `enabledModules()` reads them.
    public var enabledModules: [String] { Modules.enabled(profileValues(["enabled_modules"])["enabled_modules"]) }

    /// Settings → Modules. Only the switch moves: a module's own rows are never touched.
    public func settingModule(_ key: String, on: Bool) throws -> JadeDB {
        try settingProfileFields(Modules.field(Modules.toggled(enabledModules, key, on: on)))
    }
}
