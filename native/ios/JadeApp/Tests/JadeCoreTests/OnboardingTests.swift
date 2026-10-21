import Testing
import Foundation
@testable import JadeCore

// Flow 01. Under test: journeyPreset, the income step's per-day line, the country table
// and its order, all against onboarding_vectors.json (the real JS); the profile write
// in the web's field names; and when the setup card shows.

struct OnboardingTests {
    struct Vectors: Decodable {
        struct Case: Decodable {
            let goal: String?; let stability: String; let gap: String
            let income: Double; let fixed: Double
            let mods: [String]; let invest: Double; let perDay: Double?
        }
        let presets: [Case]
        let countryDefaults: [String: [String]]
        let countries: [[String]]
    }
    static let v: Vectors = {
        let url = Bundle.module.url(forResource: "onboarding_vectors", withExtension: "json")!
        return try! JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }()

    @Test("journeyPreset and the per-day line match the web on all 450 cases")
    func presets() {
        #expect(Self.v.presets.count == 450)
        for c in Self.v.presets {
            var d = Onboarding.Draft()
            d.goal = c.goal; d.stability = c.stability; d.gap = c.gap; d.income = c.income
            d.fixed = c.fixed > 0 ? [FixedExpense(label: "Rent", amount: c.fixed)] : []
            #expect(d.preset == Onboarding.Preset(mods: c.mods, invest: c.invest), "\(c.goal ?? "nil") \(c.stability) \(c.gap) \(c.income)")
            if let want = c.perDay { #expect(abs(Onboarding.perDay(d)! - want) < 1e-9) } else { #expect(Onboarding.perDay(d) == nil) }
        }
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

    @Test("finish writes the profile in the web's field names; unlabelled fixed costs drop")
    func finish() throws {
        var d = Onboarding.Draft()
        d.name = "  Karan "; d.country = "DE"; d.goal = "saving"; d.income = 2600; d.cycleDay = 25
        d.stability = "steady"; d.fixed = [FixedExpense(label: " Rent ", amount: 780), FixedExpense(label: "  ", amount: 9)]
        let db = try Onboarding.finish(d, into: JadeDB.empty())
        let row = try #require((try JSONSerialization.jsonObject(with: db.plaintext) as? [String: Any])?["profiles"] as? [[String: Any]]).first!
        #expect(row["display_name"] as? String == "Karan")
        #expect(row["country"] as? String == "DE" && row["currency"] as? String == "EUR" && row["locale"] as? String == "de-DE")
        #expect(row["income"] as? Double == 2600 && row["cycle_day"] as? Int == 25)
        #expect(row["invest_goal"] as? Double == 130 && row["goal"] as? String == "saving")
        #expect(row["onboarded"] as? Bool == true)
        #expect(row["enabled_modules"] as? [String] == ["plan", "savings", "subscriptions"])
        let fx = row["fixed_expenses"] as? [[String: Any]]
        #expect(fx?.count == 1 && fx?.first?["label"] as? String == "Rent")
        #expect(db.profile?.cycleDay == 25)
        #expect(Onboarding.cycleBudget(d) == 2600 - 789 - 130)   // the draft still holds the unlabelled €9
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
