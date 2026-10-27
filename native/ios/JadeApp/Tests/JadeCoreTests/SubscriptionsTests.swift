import Testing
import Foundation
@testable import JadeCore

// G9. The vectors are the real JS (gen_subs_vectors.mjs): detectSubscriptions on mixed,
// duplicate, edge and overridden histories, and the clean_subscriptions action.

struct SubscriptionsTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "subs_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }
    static func db(tx: Any, overrides: Any? = nil) throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 300, "cycle_day": 1, "currency": "EUR", "fixed_expenses": [["label": "Rent", "amount": 780]]]],
            "transactions": tx, "subscription_overrides": overrides ?? []]))
    }

    /// The newest charge's day: every vector series is "live" on it.
    static func asOf(_ tx: Any) -> CalendarDay {
        CalendarDay(iso: (tx as! [[String: Any]]).compactMap { $0["date"] as? String }.max() ?? "2026-01-01")!
    }

    // 2026-10-27: native `monthly` is the CURRENT price (last event at its cadence), not the web's total / months;
    // `nativeMonthly` re-pins the vectors where that differs, with the web value in a comment.
    static let nativeMonthly: [String: Double] = [
        "clean action|netflix.com": 17.99, "clean nothing|netflix.com": 17.99, "mixed|netflix.com": 17.99, "overrides|netflix.com": 17.99,  // web 15.32 (total / months); native = last charge
        "median and creep|a very long merchant name th": 13.44,   // web 11.61
        "median and creep|ten": 5.61,                             // web 5.31
        "spread edge|gym a": 28.4,                                // web 26.7
    ]

    @Test("every scenario matches the real detectSubscriptions and clean_subscriptions", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let db = try Self.db(tx: s["tx"]!, overrides: s["overrides"])
        let today = Self.asOf(s["tx"]!)
        let got = Subscriptions.detect(db, today: today), want = e["subs"] as! [[String: Any]]
        #expect(got.map(\.key) == want.map { $0["key"] as! String })
        for (g, w) in zip(got, want) {
            #expect(g.label == w["label"] as! String && g.monthly == (Self.nativeMonthly["\(name)|\(g.key)"] ?? (w["monthly"] as! Double)) && g.perCharge == w["perCharge"] as! Double)
            #expect(g.count == w["count"] as! Int && g.months == w["months"] as! Int && g.lastDate == w["lastDate"] as! String)
            #expect(g.crept == w["crept"] as! Bool && g.isSubCat == w["isSubCat"] as! Bool, "\(g.key)")
        }
        guard let c = e["clean"] as? [String: Any] else { return }
        let action = AIAction.parse("ok\n```json\n" + String(data: try JSONSerialization.data(withJSONObject: ["action": "clean_subscriptions", "exclude": s["clean"]!]), encoding: .utf8)! + "\n```", currency: "€")
        if c["note"] is NSNull { #expect(action == nil); return }
        let out = try AskActions.apply(try #require(action), question: "q", to: db)
        // the list that remains is the web's; native writes only keys that were on it
        #expect(Subscriptions.detect(out.db, today: today).map(\.key) == c["after"] as! [String])
        #expect(out.note == "✓ Removed from subscriptions: McFit Wien, NETFLIX.COM 4412*. Undo puts them back.")
        let back = try AskActions.revert(entryID: try #require(out.entry).id, in: out.db)
        #expect(Subscriptions.detect(back.db, today: today).map(\.key) == got.map(\.key))
        #expect(back.db.subscriptionOverrides.isEmpty)
    }

    @Test("money in and debt repayments are never subscriptions")
    func nativeOnly() throws {
        let rows: [[String: Any]] = [
            ["id": "1", "date": "2026-08-05", "amount": 10.99, "merchant": "Spotify", "category": "subscriptions"],
            ["id": "2", "date": "2026-09-05", "amount": -10.99, "merchant": "Spotify", "category": "subscriptions", "kind": "refund"],
            ["id": "3", "date": "2026-08-15", "amount": 250, "merchant": "Anna", "category": "other", "debt_linked": "d1"],
            ["id": "4", "date": "2026-09-15", "amount": 250, "merchant": "Anna", "category": "other", "debt_linked": "d1"],
        ]
        let subs = Subscriptions.detect(try Self.db(tx: rows), today: CalendarDay(iso: "2026-09-05")!)
        #expect(subs.map(\.key) == ["spotify"] && subs[0].monthly == 10.99)
    }

    @Test("excluding by hand and putting it back; a name that is on no list changes nothing")
    func overrides() throws {
        let s = Self.scenarios.first { $0["name"] as? String == "mixed" }!
        let db = try Self.db(tx: s["tx"]!)
        let today = Self.asOf(s["tx"]!)
        let off = try db.settingSubOverride("spotify ab", "excluded")
        #expect(!Subscriptions.detect(off, today: today).map(\.key).contains("spotify ab"))
        #expect(Subscriptions.detect(try off.settingSubOverride("spotify ab", nil), today: today).count == 4)
        let none = try AskActions.apply(.cleanSubscriptions(["Nope"]), question: "q", to: db)
        #expect(none.entry == nil && none.db.plaintext == db.plaintext)
        #expect(Subscriptions.pctOfBudget(108.88, budget: Budget(profile: db.profile!)) == 7)
    }

    // Native-owned (2026-10-27): cadence-aware monthly and the active flag.
    static func sub(_ rows: [(String, Double)], today: String, cat: String = "other") throws -> Subscriptions.Sub? {
        let tx = rows.enumerated().map { ["id": "\($0.offset)", "date": $0.element.0, "amount": $0.element.1, "merchant": "Acme", "category": cat] as [String: Any] }
        return Subscriptions.detect(try Self.db(tx: tx), today: CalendarDay(iso: today)!).first
    }

    @Test("monthly equals the charge for a monthly series; an annual one is a twelfth; a quarterly one a third")
    func cadence() throws {
        let m = try #require(try Self.sub([("2026-01-05", 9.99), ("2026-02-05", 9.99), ("2026-03-05", 9.99), ("2026-04-05", 9.99)], today: "2026-04-20"))
        #expect(m.monthly == 9.99 && m.cadenceDays == 30.44 && m.active)
        let y = try #require(try Self.sub([("2025-01-10", 120), ("2026-01-10", 120)], today: "2026-03-01"))
        #expect(y.monthly == 10.00 && y.cadenceDays == 365.25 && y.active)
        // 30 * 30.44 / 91.31 is 10.00; the brief said 9.86, which no reading of the formula gives
        // last charge x 30.44 / 91.31 = 10.00
        let q = try #require(try Self.sub([("2025-10-10", 30), ("2026-01-10", 30), ("2026-04-11", 30)], today: "2026-04-20"))
        #expect(q.monthly == 10.00 && q.cadenceDays == 91.31)
    }

    @Test("a second charge in the same month does not double a monthly series")
    func notDoubled() throws {
        let s = try #require(try Self.sub([("2026-01-05", 10), ("2026-02-05", 10), ("2026-02-20", 10), ("2026-03-05", 10)], today: "2026-03-10"))
        // the double charge reads as the single price (was 13.33); the list still shows the charge count
        #expect(s.monthly == 10 && s.cadenceDays == 30.44)
    }

    @Test("a monthly subscription last charged 60 days ago is inactive, ranks last and leaves the total")
    func inactive() throws {
        let stale = try Self.sub([("2026-01-05", 9.99), ("2026-02-05", 9.99), ("2026-03-05", 9.99)], today: "2026-05-04")
        #expect(stale?.active == false)   // 60 days > round(30.44 * 1.5) + 7 = 53
        let rows: [[String: Any]] = [
            ["id": "1", "date": "2026-01-05", "amount": 40.0, "merchant": "Old", "category": "other"],
            ["id": "2", "date": "2026-02-05", "amount": 40.0, "merchant": "Old", "category": "other"],
            ["id": "3", "date": "2026-03-05", "amount": 40.0, "merchant": "Old", "category": "other"],
            ["id": "4", "date": "2026-04-05", "amount": 5.0, "merchant": "New", "category": "subscriptions"],
            ["id": "5", "date": "2026-05-04", "amount": 5.0, "merchant": "New", "category": "subscriptions"]]
        let subs = Subscriptions.detect(try Self.db(tx: rows), today: CalendarDay(iso: "2026-05-04")!)
        #expect(subs.map(\.key) == ["new", "old"] && subs.map(\.active) == [true, false])
        #expect(subs.filter(\.active).reduce(0) { $0 + $1.monthly } == 5)
    }

    @Test("a single subscriptions-category charge has no cadence and its monthly is the amount")
    func single() throws {
        let s = try #require(try Self.sub([("2026-03-01", 7.5)], today: "2026-03-20", cat: "subscriptions"))
        #expect(s.cadenceDays == nil && s.monthly == 7.5 && s.active)
    }
}
