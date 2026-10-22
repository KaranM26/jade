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

    @Test("every scenario matches the real detectSubscriptions and clean_subscriptions", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let db = try Self.db(tx: s["tx"]!, overrides: s["overrides"])
        let got = Subscriptions.detect(db), want = e["subs"] as! [[String: Any]]
        #expect(got.map(\.key) == want.map { $0["key"] as! String })
        for (g, w) in zip(got, want) {
            #expect(g.label == w["label"] as! String && g.monthly == w["monthly"] as! Double && g.perCharge == w["perCharge"] as! Double)
            #expect(g.count == w["count"] as! Int && g.months == w["months"] as! Int && g.lastDate == w["lastDate"] as! String)
            #expect(g.crept == w["crept"] as! Bool && g.isSubCat == w["isSubCat"] as! Bool, "\(g.key)")
        }
        guard let c = e["clean"] as? [String: Any] else { return }
        let action = AIAction.parse("ok\n```json\n" + String(data: try JSONSerialization.data(withJSONObject: ["action": "clean_subscriptions", "exclude": s["clean"]!]), encoding: .utf8)! + "\n```", currency: "€")
        if c["note"] is NSNull { #expect(action == nil); return }
        let out = try AskActions.apply(try #require(action), question: "q", to: db)
        // the list that remains is the web's; native writes only keys that were on it
        #expect(Subscriptions.detect(out.db).map(\.key) == c["after"] as! [String])
        #expect(out.note == "✓ Removed from subscriptions: McFit Wien, NETFLIX.COM 4412*. Undo puts them back.")
        let back = try AskActions.revert(entryID: try #require(out.entry).id, in: out.db)
        #expect(Subscriptions.detect(back.db).map(\.key) == got.map(\.key))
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
        let subs = Subscriptions.detect(try Self.db(tx: rows))
        #expect(subs.map(\.key) == ["spotify"] && subs[0].monthly == 10.99)
    }

    @Test("excluding by hand and putting it back; a name that is on no list changes nothing")
    func overrides() throws {
        let s = Self.scenarios.first { $0["name"] as? String == "mixed" }!
        let db = try Self.db(tx: s["tx"]!)
        let off = try db.settingSubOverride("spotify ab", "excluded")
        #expect(!Subscriptions.detect(off).map(\.key).contains("spotify ab"))
        #expect(Subscriptions.detect(try off.settingSubOverride("spotify ab", nil)).count == 4)
        let none = try AskActions.apply(.cleanSubscriptions(["Nope"]), question: "q", to: db)
        #expect(none.entry == nil && none.db.plaintext == db.plaintext)
        #expect(Subscriptions.pctOfBudget(108.88, budget: Budget(profile: db.profile!)) == 7)
    }
}
