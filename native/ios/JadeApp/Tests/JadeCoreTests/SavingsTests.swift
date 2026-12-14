import Testing
import Foundation
@testable import JadeCore

// G10. The vectors are the real JS (gen_savings_vectors.mjs): totals, the tree's health, tier
// and leaf count, the leaf layout itself, and the projection.

struct SavingsTests {
    static var raw: [String: Any] {
        let url = Bundle.module.url(forResource: "savings_vectors", withExtension: "json")!
        return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static var names: [String] { (raw["scenarios"] as! [[String: Any]]).map { $0["name"] as! String } }
    /// native diverges since 2026-10-27: the portfolio is in the base currency, and a row with no symbol and no
    /// currency would be read as a USD guess. The fixture is an all-EUR book, so its rows say so (and carry the id every stored row has); the numbers stay the web's.
    static func db(_ s: [String: Any]) throws -> JadeDB {
        var p = s["profile"] as! [String: Any]
        p["invest_goal"] = 0; p["cycle_day"] = 1
        return try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [p], "transactions": [], "bank_connections": s["banks"] ?? [], "holdings": ((s["holdings"] as? [[String: Any]]) ?? []).enumerated().map { $1.merging(["id": "h\($0)", "currency": "EUR", "currency_src": "listing"]) { a, _ in a } }]))
    }
    /// "€46,585" / "€-7,755" → the number
    static func euros(_ s: Any?) -> Double { Double((s as! String).filter { $0.isNumber || $0 == "-" || $0 == "." })! }

    @Test("the leaf layout is the web's, to the last digit the trig allows")
    func layout() {
        let want = Self.raw["layout"] as! [[String: Any]]
        #expect(Savings.layout.count == want.count && Self.raw["total"] as! Int == Savings.leafTotal)
        for (c, w) in zip(Savings.layout, want) {
            #expect(c.bx == w["bx"] as! Double && c.by == w["by"] as! Double)
            for (l, wl) in zip(c.leaves, w["leaves"] as! [[String: Double]]) {
                #expect(abs(l.dx - wl["dx"]!) < 1e-9 && abs(l.dy - wl["dy"]!) < 1e-9 && abs(l.rot - wl["rot"]!) < 1e-9)
                // JSONSerialization can read a 17-digit decimal back one ulp off; the LCG itself is exact
                #expect(abs(l.sc - wl["sc"]!) < 1e-15 && Double(l.shade) == wl["shade"]!, "\(l.sc) vs \(wl["sc"]!)")
            }
        }
    }

    @Test("every scenario matches the real JS", arguments: names)
    func vectors(_ name: String) throws {
        let s = (Self.raw["scenarios"] as! [[String: Any]]).first { $0["name"] as? String == name }!, e = s["expect"] as! [String: Any]
        let db = try Self.db(s)
        let t = Savings.totals(db), wt = e["totals"] as! [String: Double]
        #expect(abs(t.bank - wt["bank"]!) < 1e-9 && abs(t.portfolio - wt["pf"]!) < 1e-9 && t.extra == wt["extra"]! && abs(t.total - wt["total"]!) < 1e-9)
        let h = Savings.health(db), wh = e["health"] as! [String: Double]
        // native diverges since 2026-10-27: the tree is the CASH safety net (bank + other savings), not the
        // web's total with the portfolio. The target is unchanged here (invest goal 0), so re-pin h from it.
        let wantH = max(0, min(1, wh["target"]! > 0 ? (t.bank + t.extra) / wh["target"]! : 0))
        #expect(h.target == wh["target"]! && abs(h.h - wantH) < 1e-12)
        if t.portfolio == 0 {   // no portfolio: the web's own tier and leaf count still hold
            #expect(abs(h.h - wh["h"]!) < 1e-12)
            #expect(Savings.tier(h.h).key == e["tier"] as! String)
            #expect(Savings.leavesShown(h.h) == e["leavesShown"] as! Int)
        }
        let sav = e["sav"] as! [String: Double], sum = e["summary"] as! [String: Any]
        let p = Savings.project(start: t.total, monthly: s["monthly"] as! Double, rate: s["rate"] as! Double, years: s["years"] as! Int)
        #expect(p.monthly == sav["monthly"]! && p.rate == sav["rate"]! && Double(p.years) == sav["years"]!)
        #expect(p.end == Self.euros(sum["end"]) && p.growth == Self.euros(sum["interest"]), "\(p.end) \(p.growth)")
    }

    @Test("refresh writes balances by account; a failed account keeps its cache; the adjustment subtracts")
    func writes() throws {
        let start = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 300, "cycle_day": 1]], "transactions": [],
            "bank_connections": [["id": "c1", "account_uid": "u1", "bank_name": "Erste", "balance": 100],
                                 ["id": "c2", "account_uid": "u2", "bank_name": "Bank Austria", "balance": 50]]]))
        let fetched = [FetchedBalance(accountUID: "u1", amount: 1840.55, currency: "EUR", type: "CLBD",
                                      all: [.init(type: "CLBD", amount: 1840.55, cl: false, name: nil), .init(type: "ITAV", amount: 3340.55, cl: true, name: nil)]),
                       FetchedBalance(accountUID: "u2", amount: nil, currency: nil, type: nil, all: nil)]
        let next = try start.settingBalances(fetched, now: Date(timeIntervalSince1970: 1_792_000_000))
        let a = Savings.accounts(next)
        #expect(a[0].balance == 1840.55 && a[0].balanceType == "CLBD" && a[0].reported.count == 2 && a[0].balanceAt != nil)
        #expect(a[1].balance == 50 && a[1].balanceAt == nil)
        let adj = try next.settingBalanceAdjustment(connectionID: "c2", 1500)
        #expect(Savings.totals(adj).bank == 1840.55 + 50 - 1500)
        #expect(Savings.totals(try adj.settingSavingsExtra(-20)).extra == 0)
        #expect(Savings.balancesStale(a, now: Date(timeIntervalSince1970: 1_792_000_000 + 3600)))   // c2 never refreshed
        #expect(!Savings.balancesStale([a[0]], now: Date(timeIntervalSince1970: 1_792_000_000 + 3600)))
        #expect(Savings.defaultMonthly(start) == 300)
    }
}

// Overview's "In your accounts" card.
struct BankSummaryTests {
    static func acct(_ id: String, _ bank: String, _ bal: Double?, at: String?, adj: Double = 0) -> Savings.Account {
        Savings.Account(id: id, accountUID: id, bankName: bank, accountName: nil, ibanMasked: "", isCard: false,
                        balance: bal, balanceAt: at, balanceType: "CLBD", reported: [], adjustment: adj)
    }

    @Test("adds every reported balance minus its adjustment, names each bank once, dates by the oldest")
    func sums() throws {
        let s = try #require(Savings.bankSummary([
            Self.acct("1", "Bank Austria", 1210.40, at: "2026-10-23T14:00:00Z", adj: 200),
            Self.acct("2", "Revolut", 380.25, at: "2026-10-23T16:40:00Z"),
            Self.acct("3", "Revolut", 19.10, at: "2026-10-23T16:40:00Z"),
        ]))
        #expect(s.total == 1409.75)                 // 1010.40 + 380.25 + 19.10
        #expect(s.banks == ["Bank Austria", "Revolut"])
        #expect(s.asOf == "2026-10-23T14:00:00Z")   // never fresher than the stalest account
        #expect(s.accounts == 3)
    }

    @Test("a bank that never reported is left out, not counted as zero; none at all is no card")
    func missing() {
        #expect(Savings.bankSummary([]) == nil)
        #expect(Savings.bankSummary([Self.acct("1", "Revolut", nil, at: nil)]) == nil)
        let s = Savings.bankSummary([Self.acct("1", "Revolut", nil, at: nil), Self.acct("2", "Bank Austria", 50, at: "2026-10-23T10:00:00Z")])
        #expect(s?.banks == ["Bank Austria"] && s?.total == 50 && s?.accounts == 1)
    }
}

// Karan 2026-12-15 (Pilot tester's Revolut): each account in its own currency, totals converted, the user's names, several other savings.
struct SavingsCurrencyTests {
    static let live: [String: Double] = ["EUR": 1, "CZK": 0.04, "RON": 0.2]
    static func db(profileCurrency: String = "EUR") throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["income": 2600, "invest_goal": 0, "cycle_day": 1, "currency": profileCurrency, "savings_extra": 300]], "transactions": [],
            "bank_connections": [["id": "c1", "account_uid": "u1", "bank_name": "Revolut", "currency": "EUR", "balance": 100],
                                 ["id": "c2", "account_uid": "u2", "bank_name": "Revolut", "currency": "EUR", "balance": 1000],
                                 ["id": "c3", "account_uid": "u3", "bank_name": "Revolut", "currency": "EUR", "balance": 500]]]))
    }

    @Test("the balance's own currency is kept and wins over the account's; totals convert, never add raw")
    func converts() throws {
        let fetched = [FetchedBalance(accountUID: "u2", amount: 1000, currency: "czk", type: "CLBD", all: nil),
                       FetchedBalance(accountUID: "u3", amount: 500, currency: "RON", type: "CLBD", all: nil)]
        let db = try Self.db().settingBalances(fetched)
        let a = Savings.accounts(db)
        #expect(a.map(\.currency) == ["EUR", "CZK", "RON"])
        let t = Savings.totals(db, live: Self.live)
        #expect(abs(t.bank - (100 + 40 + 100)) < 0.001 && t.skipped == 0)
        #expect(abs(Savings.health(db, live: Self.live).net - (240 + 300)) < 0.001)
        let s = try #require(Savings.bankSummary(a.map { Savings.Account(id: $0.id, accountUID: $0.accountUID, bankName: $0.bankName, accountName: nil, ibanMasked: "", isCard: false, balance: $0.balance, balanceAt: "2026-12-15T10:00:00Z", balanceType: nil, reported: [], adjustment: 0, currency: $0.currency) }, base: "EUR", live: Self.live))
        #expect(s.total == 240)
    }

    @Test("a currency with no rate is left out and counted, not added as if it were the base")
    func unknownLeftOut() throws {
        let db = try Self.db().settingBalances([FetchedBalance(accountUID: "u3", amount: 500, currency: "XYZ", type: nil, all: nil)])
        let t = Savings.totals(db, live: Self.live)
        #expect(t.bank == 1100 && t.skipped == 1)
    }

    @Test("an own name shows instead of the bank's, survives a re-sync, and clearing it brings the bank's back")
    func names() throws {
        let named = try Self.db().settingAccountName(connectionID: "c2", "  Holiday pocket  ")
        #expect(Savings.accounts(named)[1].name == "Holiday pocket" && Savings.accounts(named)[0].name == "Revolut")
        let synced = try named.upserting(bankConnections: [BankConnection(bankName: "Revolut", lastSynced: nil, accountUID: "u2", currency: "EUR")], userID: nil)
        #expect(Savings.accounts(synced)[1].displayName == "Holiday pocket")
        #expect(Savings.accounts(try synced.settingAccountName(connectionID: "c2", " ")).map(\.name)[1] == "Revolut")
        #expect(throws: StoreWriteError.self) { try named.settingAccountName(connectionID: "nope", "x") }
    }

    @Test("the old single number reads as one item; a list replaces it and keeps the total in savings_extra")
    func extras() throws {
        let db = try Self.db()
        #expect(Savings.extras(db).map(\.amount) == [300])
        let list = try db.settingSavingsExtras([.init(label: " Cash ", amount: 200), .init(label: "Czech account", amount: 5000, currency: "CZK"),
                                                 .init(label: "neg", amount: -5)], live: Self.live)
        let e = Savings.extras(list)
        #expect(e.map(\.label) == ["Cash", "Czech account", "neg"] && e.map(\.currency) == ["EUR", "CZK", "EUR"] && e[2].amount == 0)
        #expect(abs(Savings.totals(list, live: Self.live).extra - 400) < 0.001)
        #expect(list.profile.map { _ in (JadeDB.table(list.rawObject, "profiles")[0]["savings_extra"] as? Double) } == 400)
        #expect(Savings.extras(try list.settingSavingsExtras([])).isEmpty)
        #expect(Savings.extras(try list.resettingData()).isEmpty)
    }
}
