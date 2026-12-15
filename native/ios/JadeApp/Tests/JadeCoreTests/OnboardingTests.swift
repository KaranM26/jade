import Testing
import Foundation
@testable import JadeCore

// Flow 01. Under test: the reasons-to-modules preset and the per-day line (a native table: the
// web's journeyPreset vectors no longer apply, onboarding_vectors.json keeps them on disk), the
// country table against the vectors, the profile write in the web's field names, the concierge's
// context and fallback, the modules step's write, and when the setup card shows.

struct OnboardingTests {
    struct Vectors: Decodable {
        let countryDefaults: [String: [String]]
        let countries: [[String]]
        struct MCase: Decodable { let picked: [String]?; let preset: [String]; let written: [String] }
        let modules: [MCase]
    }
    static let v: Vectors = {
        let url = Bundle.module.url(forResource: "onboarding_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }()

    static func preset(_ goals: [String], income: Double = 2000, stability: String = "steady", gap: String = "no", tier: String = "max") -> Onboarding.Preset {
        Onboarding.preset(income: income, stability: stability, goals: goals, gap: gap, tier: tier)
    }

    @Test("each single reason sets its modules and set-aside")
    func singleReasons() {
        #expect(Self.preset(["budgeting"]) == .init(mods: ["plan", "subscriptions"], invest: 0))
        #expect(Self.preset(["bills"]) == .init(mods: ["plan", "subscriptions"], invest: 0))
        #expect(Self.preset(["saving"]) == .init(mods: ["plan", "savings"], invest: 0))   // Design pilot walk M3: a reason never sets a goal
        #expect(Self.preset(["debt"]) == .init(mods: ["plan", "debt"], invest: 0))
        #expect(Self.preset(["investing"]) == .init(mods: ["plan", "portfolio", "savings", "watchlist"], invest: 0))
        #expect(Self.preset([]) == .init(mods: ["plan"], invest: 0))
        #expect(Self.preset(["debt"]).mods.contains("debt"))   // regression: debt alone used to lack the Debt tab
    }

    @Test("a shortfall zeroes the set-aside and adds tabs, never removes them")
    func shortfall() {
        #expect(Self.preset(["saving"], gap: "family") == .init(mods: ["plan", "savings", "debt"], invest: 0))
        #expect(Self.preset(["saving"], gap: "family").mods == ["plan", "savings", "debt"])
        #expect(Self.preset(["investing"], income: 3000, stability: "irregular") == .init(mods: ["plan", "portfolio", "savings", "watchlist"], invest: 0))
        #expect(Self.preset(["budgeting"], gap: "savings").mods == ["plan", "subscriptions", "savings"])
    }

    @Test("Portfolio is locked on Free, so investing gets no Portfolio there")
    func freeTier() {
        let p = Self.preset(["investing"], tier: "free")
        #expect(!p.mods.contains("portfolio") && p.mods.contains("watchlist") && p.mods.contains("savings"))
    }

    @Test("Smart Shop is never in any preset")
    func neverShop() {
        for mask in 0..<32 {
            let goals = Onboarding.reasons.enumerated().filter { mask >> $0.offset & 1 == 1 }.map(\.element)
            for st in ["steady", "varies", "irregular"] { for gap in ["no", "family", "savings"] { for tier in ["free", "max"] {
                #expect(!Self.preset(goals, stability: st, gap: gap, tier: tier).mods.contains("shop"), "\(goals) \(st) \(gap)")
            } } }
        }
    }

    @Test("goals keep canonical order; modules follow the answers until one is toggled")
    func backNav() {
        var d = Onboarding.Draft()
        d.tier = "max"; d.income = 2000
        d.goals = ["investing", "budgeting"]
        #expect(d.goals == ["budgeting", "investing"] && d.goal == "budgeting")
        d.goals = ["budgeting"]
        #expect(d.modules == nil && Onboarding.writtenModules(d) == ["plan", "subscriptions"])
        d.goals = ["investing"]   // back-navigation: the written set re-flows
        #expect(Onboarding.writtenModules(d) == ["plan", "portfolio", "savings", "watchlist"])
        d.modules = Onboarding.toggling("debt", in: d)   // a toggle freezes it
        d.goals = ["budgeting"]
        #expect(Onboarding.writtenModules(d) == ["plan", "portfolio", "savings", "watchlist", "debt"])
    }

    @Test("toggling a locked module changes nothing")
    func lockedToggle() {
        var d = Onboarding.Draft()
        d.tier = "free"; d.goals = ["budgeting"]
        #expect(Onboarding.toggling("portfolio", in: d) == ["plan", "subscriptions"])
        d.modules = ["plan"]
        #expect(Onboarding.toggling("portfolio", in: d) == ["plan"])
    }

    @Test("per-day and cycle budget, worked by hand")
    func perDay() {
        var d = Onboarding.Draft()
        d.tier = "max"
        #expect(Onboarding.perDay(d) == nil)
        d.income = 3000; d.goals = ["investing"]; d.fixed = [FixedExpense(label: "Rent", amount: 900)]
        #expect(Onboarding.cycleBudget(d) == 3000 - 900)   // M3: no silent save target
        #expect(abs(Onboarding.perDay(d)! - 2100 / 30) < 1e-9)
        d.gap = "family"   // set-aside drops to zero
        #expect(Onboarding.cycleBudget(d) == 2100 && abs(Onboarding.perDay(d)! - 70) < 1e-9)
        d.income = 500; d.fixed = [FixedExpense(label: "Rent", amount: 900)]
        #expect(Onboarding.perDay(d) == 0)   // never negative
    }

    @Test("the country table and its order are the web's")
    func countries() {
        #expect(Onboarding.countries.map { [$0.code, $0.name] } == Self.v.countries)
        #expect(Onboarding.countryDefaults.count == Self.v.countryDefaults.count)
        for (k, want) in Self.v.countryDefaults {
            let got = Onboarding.countryDefaults[k]
            #expect(got.map { [$0.currency, $0.locale] } == want, "\(k)")
        }
    }

    @Test("finish writes the profile in the web's field names; an unlabelled amount stays, a blank row goes")
    func finish() throws {
        var d = Onboarding.Draft()
        d.name = "  Joren "; d.country = "DE"; d.tier = "max"; d.goals = ["debt", "saving"]; d.income = 2600; d.cycleDay = 25
        d.stability = "steady"; d.fixed = [FixedExpense(label: " Rent ", amount: 780), FixedExpense(label: "  ", amount: 9), FixedExpense(label: " ", amount: 0)]
        let db = try Onboarding.finish(d, into: JadeDB.empty())
        let row = try #require((try JSONSerialization.jsonObject(with: db.plaintext) as? [String: Any])?["profiles"] as? [[String: Any]]).first!
        #expect(row["display_name"] as? String == "Joren")
        #expect(row["country"] as? String == "DE" && row["currency"] as? String == "EUR" && row["locale"] as? String == "de-DE")
        #expect(row["income"] as? Double == 2600 && row["cycle_day"] as? Int == 25)
        #expect(row["invest_goal"] as? Double == 0 && row["goal"] as? String == "saving")
        #expect(row["goals"] as? [String] == ["saving", "debt"])
        #expect(row["onboarded"] as? Bool == true)
        #expect(row["enabled_modules"] as? [String] == ["plan", "savings", "debt"])
        let fx = row["fixed_expenses"] as? [[String: Any]]
        #expect(fx?.count == 2 && fx?.first?["label"] as? String == "Rent")
        #expect(fx?.last?["label"] as? String == "Fixed cost" && fx?.last?["amount"] as? Double == 9)
        #expect(db.profile?.cycleDay == 25)
        #expect(Onboarding.cycleBudget(d) == 2600 - 789)
        #expect(Budget(profile: db.profile!).viewBudget == Onboarding.cycleBudget(d))   // the preview is what gets stored
    }

    @Test("the concierge's context line, said text and fallback")
    func concierge() {
        var d = Onboarding.Draft()
        d.income = 2000; d.cycleDay = 25; d.stability = "varies"; d.fixed = [FixedExpense(label: "Rent", amount: 780)]
        #expect(Concierge.context(d, cur: "€") == "New user onboarding. Cycle income €2000, cycle starts day 25, income varies, fixed costs €780, goals unset. They said: nothing specific.")
        d.goals = ["investing", "budgeting"]; d.situationText = "  new job  "
        #expect(Concierge.said(d) == "new job")
        #expect(Concierge.context(d, cur: "€").hasSuffix("goals budgeting, investing. They said: new job."))
        func fb(_ g: [String], _ gap: String = "no") -> String { var x = Onboarding.Draft(); x.goals = g; x.gap = gap; return Concierge.fallback(x) }
        #expect(fb(["investing", "debt"]) == Concierge.messages["investing"])
        #expect(fb(["saving", "debt"]) == Concierge.messages["saving"])
        #expect(fb(["debt"]) == Concierge.messages["tight"] && fb(["budgeting"], "family") == Concierge.messages["tight"])
        #expect(fb(["budgeting", "bills"]) == Concierge.messages["simple"] && fb([]) == Concierge.messages["simple"])
        #expect(Concierge.question.hasPrefix("In two warm"))
    }

    @Test("the extra goals field survives the store and a re-save of the profile")
    func goalsRoundTrip() throws {
        var d = Onboarding.Draft(); d.goals = ["saving", "bills"]; d.income = 1000
        let db = try Onboarding.finish(d, into: JadeDB.empty())
        #expect(db.profileValues(["goals"])["goals"] == .array([.string("bills"), .string("saving")]))
        let again = try JadeDB(plaintext: db.plaintext).settingProfile(try #require(db.profile))
        #expect(again.profileValues(["goals"])["goals"] == .array([.string("bills"), .string("saving")]))
    }

    @Test("the modules step: picks are written, none falls back to the preset; toggling")
    func modules() throws {
        for c in Self.v.modules {
            var d = Onboarding.Draft(); d.tier = "max"; d.goals = ["budgeting"]   // its preset is plan + subscriptions
            d.modules = c.picked
            #expect(d.preset.mods == c.preset)
            #expect(Onboarding.writtenModules(d) == c.written)
            let db = try Onboarding.finish(d, into: JadeDB.empty())
            let row = try #require((try JSONSerialization.jsonObject(with: db.plaintext) as? [String: Any])?["profiles"] as? [[String: Any]]).first!
            #expect(row["enabled_modules"] as? [String] == c.written)
        }
        var d = Onboarding.Draft(); d.tier = "max"; d.goals = ["budgeting"]
        d.modules = Onboarding.toggling("shop", in: d)
        #expect(d.modules == ["plan", "subscriptions", "shop"])
        d.modules = Onboarding.toggling("plan", in: d)
        #expect(d.modules == ["subscriptions", "shop"])
    }

    @Test("the setup card: deferred, no data, not dismissed this cycle")
    func setupCard() {
        let s = SetupState(deferred: "2026-10-21T10:00:00Z")
        #expect(s.cardNeeded(hasProfile: true, transactionCount: 0, cycleStart: "2026-10-01"))
        #expect(!s.cardNeeded(hasProfile: true, transactionCount: 1, cycleStart: "2026-10-01"))   // any rail removes it
        #expect(!SetupState().cardNeeded(hasProfile: true, transactionCount: 0, cycleStart: "2026-10-01"))
        let dismissed = SetupState(deferred: s.deferred, dismissedCycle: "2026-10-01")
        #expect(!dismissed.cardNeeded(hasProfile: true, transactionCount: 0, cycleStart: "2026-10-01"))
        #expect(dismissed.cardNeeded(hasProfile: true, transactionCount: 0, cycleStart: "2026-11-01"))  // back next cycle
    }
}
