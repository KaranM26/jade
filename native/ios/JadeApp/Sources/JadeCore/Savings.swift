import Foundation

/// G10 — the Savings module: net position, the jade money tree, the projection, and the bank
/// balances under them. Ported from `bankBal`, `savingsTotals`, `treeHealth`, `treeTier`,
/// `TREE_LAYOUT`, `moneyTree`, `updateProjection`, `refreshBalances`, `editBalanceAdj` and
/// `saveSavingsExtra` in web/app.html. Checked against savings_vectors.json
/// (`scratchpad/gen_savings_vectors.mjs` runs the real JS).
public enum Savings {
    /// One connected account as the Savings tab shows it. Balance fields are read raw from
    /// the store: `BankConnection` (the sync model) does not carry them.
    public struct Account: Sendable, Equatable, Identifiable {
        public let id: String
        public let accountUID: String?
        public let bankName: String
        public let accountName: String?
        public let ibanMasked: String
        public let isCard: Bool
        /// What the bank reported; nil until a refresh has landed.
        public let balance: Double?
        public let balanceAt: String?
        public let balanceType: String?
        /// Every balance type the bank reported (type, amount, credit limit included).
        public let reported: [(type: String, amount: Double, creditLimit: Bool)]
        /// The user's correction (an overdraft frame some banks bake into the only balance).
        public let adjustment: Double
        /// `bankBal(c)`: reported minus the adjustment; a bank that never reported is 0.
        public var effective: Double { (balance ?? 0) - adjustment }

        public init(id: String, accountUID: String?, bankName: String, accountName: String?, ibanMasked: String, isCard: Bool,
                    balance: Double?, balanceAt: String?, balanceType: String?,
                    reported: [(type: String, amount: Double, creditLimit: Bool)], adjustment: Double) {
            self.id = id; self.accountUID = accountUID; self.bankName = bankName; self.accountName = accountName
            self.ibanMasked = ibanMasked; self.isCard = isCard; self.balance = balance; self.balanceAt = balanceAt
            self.balanceType = balanceType; self.reported = reported; self.adjustment = adjustment
        }

        public static func == (a: Account, b: Account) -> Bool {
            a.id == b.id && a.balance == b.balance && a.balanceAt == b.balanceAt && a.adjustment == b.adjustment && a.balanceType == b.balanceType
        }
    }

    public struct Totals: Sendable, Equatable {
        public let bank, portfolio, extra: Double
        public var total: Double { bank + portfolio + extra }
        public init(bank: Double, portfolio: Double, extra: Double) { self.bank = bank; self.portfolio = portfolio; self.extra = extra }
    }

    /// `savingsTotals()`.
    /// native since 2026-10-27: the portfolio is the holdings' value in the BASE currency (each in its
    /// listing's, converted with `live` or else the static table); one with no rate is left out.
    public static func totals(_ db: JadeDB, fund: [String: Portfolio.Fundamentals] = [:], quotes: [String: Quote] = [:], live: [String: Double]? = nil) -> Totals {
        let o = db.rawObject
        let pf = Invest.totals(db.holdings, Invest.Ctx(base: db.profile?.currency, live: live, fund: fund, quotes: quotes)).val
        let extra = JadeDB.table(o, "profiles").first.map { num($0["savings_extra"]) } ?? 0
        return Totals(bank: accounts(db).reduce(0) { $0 + $1.effective }, portfolio: pf, extra: extra)
    }

    public static func accounts(_ db: JadeDB) -> [Account] {
        JadeDB.table(db.rawObject, "bank_connections").compactMap { r in
            guard let id = r["id"] as? String else { return nil }
            let all = (r["balance_all"] as? [[String: Any]] ?? []).map { a in
                (type: a["type"] as? String ?? "?", amount: num(a["amount"]), creditLimit: a["cl"] as? Bool ?? false)
            }
            return Account(id: id, accountUID: r["account_uid"] as? String, bankName: r["bank_name"] as? String ?? String(localized: "Bank"),
                           accountName: r["account_name"] as? String, ibanMasked: r["iban_masked"] as? String ?? "",
                           isCard: r["account_type"] as? String == "CARD",
                           balance: r["balance"].flatMap { $0 is NSNull ? nil : num($0) },
                           balanceAt: r["balance_at"] as? String, balanceType: r["balance_type"] as? String,
                           reported: all, adjustment: num(r["balance_adj"]))
        }
    }

    /// `+v||0` for a stored number that may arrive as text.
    static func num(_ v: Any?) -> Double { JSONValue(any: v).jsNumber ?? 0 }

    // MARK: The money tree

    /// `treeHealth()`: the CASH safety net. Native diverges since 2026-10-27: `net` is bank (effective)
    /// + other savings only; the portfolio is invested, not a safety net, and is shown beside the tree
    /// but not in its number. Target = 3 × (income − invest goal), floored at 0; when that is 0, a
    /// scaled €6000 default.
    public struct Health: Sendable, Equatable {
        public let net, target, h: Double
        public init(net: Double, target: Double, h: Double) { self.net = net; self.target = target; self.h = h }
        public var percent: Int { Int((h * 100 + 0.5).rounded(.down)) }
    }
    public static func health(_ db: JadeDB) -> Health {
        let t = totals(db), net = t.bank + t.extra
        let b = db.profile.map { Budget(profile: $0) }
        let spare = max(0, (b?.income ?? 0) - (b?.investGoal ?? 0))
        let target = spare > 0 ? spare * 3 : FX.threshold(6000, currency: db.profile?.currency)
        return Health(net: net, target: target, h: max(0, min(1, target > 0 ? net / target : 0)))
    }

    /// `treeTier(h)`.
    public struct Tier: Sendable, Equatable { public let key, emoji, title, line: String }
    public static func tier(_ h: Double) -> Tier {
        // Research §3 (2026-11-22): money words, one per band; every line true at both band edges
        if h < 0.10 { return Tier(key: "tree.t1", emoji: "🌱", title: String(localized: "Just starting"), line: String(localized: "Every euro you keep counts.")) }
        if h < 0.30 { return Tier(key: "tree.t2", emoji: "🌿", title: String(localized: "Building up"), line: String(localized: "A small start. Keep going.")) }
        if h < 0.55 { return Tier(key: "tree.t3", emoji: "🌳", title: String(localized: "Under way"), line: String(localized: "A good part of your goal is saved.")) }
        if h < 0.85 { return Tier(key: "tree.t4", emoji: "🌳", title: String(localized: "Over halfway"), line: String(localized: "More than half of your goal is saved.")) }
        return Tier(key: "tree.t5", emoji: "🌳✨", title: String(localized: "Well covered"), line: String(localized: "At or close to your goal."))
    }

    public struct Leaf: Sendable, Equatable { public let dx, dy, rot: Double; public let shade: Int; public let sc: Double }
    public struct Cluster: Sendable, Equatable { public let bx, by: Double; public let leaves: [Leaf] }

    /// `TREE_CLUSTERS` + `TREE_LAYOUT`: five branch tips, eight leaves each, from a seeded LCG.
    /// The JS multiplies past 2^53 in a double before `& 0x7fffffff`; this does the same
    /// arithmetic so every leaf lands where the web draws it.
    public static let layout: [Cluster] = {
        let tips: [(Double, Double)] = [(70, 92), (50, 80), (91, 77), (60, 58), (80, 46)]
        return tips.enumerated().map { i, tip in
            var s = Double(i * 97 + 13)
            func rnd() -> Double {
                let d = s * 1103515245 + 12345                          // a JS double, rounded
                s = Double(UInt32(fmod(d, 4294967296)) & 0x7fffffff)  // ToInt32, then & 0x7fffffff
                return s / 0x7fffffff
            }
            var leaves: [Leaf] = []
            for k in 0..<8 {
                let ang = (-140 + Double(k) * (280.0 / 7)) + (rnd() - 0.5) * 16, dist = 6 + rnd() * 9, rad = ang * .pi / 180
                let dy = -abs(sin(rad)) * dist - rnd() * 3
                leaves.append(Leaf(dx: cos(rad) * dist, dy: dy, rot: ang * 0.35 + (rnd() - 0.5) * 10, shade: k % 3, sc: rnd()))
            }
            // higher / back leaves first, so lower ones overlap on top (a stable sort, as JS)
            let sorted = leaves.enumerated().sorted { $0.element.dy != $1.element.dy ? $0.element.dy < $1.element.dy : $0.offset < $1.offset }.map(\.element)
            return Cluster(bx: tip.0, by: tip.1, leaves: sorted)
        }
    }()
    public static let leafTotal = 40

    /// `moneyTree`'s leaf count: never fewer than three, filling the clusters in order.
    public static func leavesShown(_ h: Double) -> Int { max(3, Int((max(0, min(1, h)) * Double(leafTotal) + 0.5).rounded(.down))) }

    // MARK: The projection

    public struct Projection: Sendable, Equatable {
        public let monthly, rate: Double
        public let years: Int
        /// One point a year, year 0 = today.
        public let grow: [Double]
        public let flat: [Double]
        public var end: Double { grow.last ?? 0 }
        public var contributed: Double { flat.last ?? 0 }
        public var growth: Double { end - contributed }
    }

    /// `updateProjection()`: monthly ≥ 0, the rate clamped to −5…20 %, 1…40 years, compounded
    /// monthly; every point rounded to the euro, as the web rounds them.
    public static func project(start: Double, monthly: Double, rate: Double, years: Int) -> Projection {
        let m = max(0, monthly), r = min(20, max(-5, rate)), y = min(40, max(1, years))
        let i = r / 100 / 12
        var grow: [Double] = [], flat: [Double] = []
        for year in 0...y {
            let n = Double(year * 12)
            let fv = i != 0 ? start * pow(1 + i, n) + m * ((pow(1 + i, n) - 1) / i) : start + m * n
            grow.append(jsRound(fv)); flat.append(jsRound(start + m * n))
        }
        return Projection(monthly: m, rate: r, years: y, grow: grow, flat: flat)
    }
    /// `Math.round`: halves go up, including negative halves.
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// Where the projection starts, as the web seeds it: the invest goal, else €100.
    public static func defaultMonthly(_ db: JadeDB) -> Double {
        db.profile.map { max(0, Budget(profile: $0).investGoal) }.flatMap { $0 > 0 ? $0 : nil } ?? 100
    }

    /// Overview's "In your accounts" card: the same total as Savings' Bank figure (adjustments
    /// subtracted), the banks it covers, and the OLDEST "as of" among them, so the card never
    /// looks fresher than its stalest account. Nil until at least one balance has landed: a
    /// connected bank that never reported is not €0.
    public struct BankSummary: Sendable, Equatable {
        public let total: Double
        public let banks: [String]
        public let asOf: String
        public let accounts: Int
        public var asOfDate: Date? { ISO8601DateFormatter.flexible(asOf) }
    }
    public static func bankSummary(_ accounts: [Account]) -> BankSummary? {
        let have = accounts.filter { $0.balance != nil && $0.balanceAt != nil }
        guard !have.isEmpty else { return nil }
        var banks: [String] = []
        for a in have where !banks.contains(a.bankName) { banks.append(a.bankName) }
        let oldest = have.compactMap(\.balanceAt).min { (ISO8601DateFormatter.flexible($0) ?? .distantPast) < (ISO8601DateFormatter.flexible($1) ?? .distantPast) }!
        return BankSummary(total: (have.reduce(0) { $0 + $1.effective } * 100).rounded() / 100,
                           banks: banks, asOf: oldest, accounts: have.count)
    }

    /// The web refreshes balances older than six hours, or never fetched, when Savings opens.
    public static func balancesStale(_ accounts: [Account], now: Date) -> Bool {
        accounts.contains { a in
            guard let at = a.balanceAt, let d = ISO8601DateFormatter.flexible(at) else { return true }
            return now.timeIntervalSince(d) > 6 * 3600
        }
    }
}

/// One account's answer from the `bank` function's `balances` op.
public struct FetchedBalance: Decodable, Sendable, Equatable {
    public let accountUID: String
    public let amount: Double?
    public let currency: String?
    public let type: String?
    public let all: [Reported]?
    public struct Reported: Decodable, Sendable, Equatable { public let type: String?; public let amount: Double; public let cl: Bool?; public let name: String? }
    enum CodingKeys: String, CodingKey { case accountUID = "account_uid", amount, currency, type, all }
}

extension ISO8601DateFormatter {
    /// Stored timestamps come with or without fractional seconds.
    static func flexible(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}

extension JadeDB {
    var rawObject: [String: Any] { (try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any]) ?? [:] }

    /// `saveSavingsExtra`: one number outside the connected accounts, never negative.
    public func settingSavingsExtra(_ v: Double) throws -> JadeDB {
        try settingProfileFields(["savings_extra": .number(max(0, (v * 100).rounded() / 100))])
    }

    /// `editBalanceAdj`: the amount subtracted from what this bank reports; 0 removes it.
    public func settingBalanceAdjustment(connectionID id: String, _ adj: Double) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "bank_connections")
            guard let i = t.firstIndex(where: { $0["id"] as? String == id }) else { throw StoreWriteError.rowNotFound(id) }
            t[i]["balance_adj"] = (adj * 100).rounded() / 100
            o["bank_connections"] = t
        })
    }

    /// `refreshBalances`: each answer with an amount lands on its account; a null amount
    /// (the bank failed for that account) keeps the cached value.
    public func settingBalances(_ fetched: [FetchedBalance], now: Date = Date()) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "bank_connections")
            let at = Self.isoNow(now)
            for b in fetched {
                guard let amount = b.amount, let i = t.firstIndex(where: { $0["account_uid"] as? String == b.accountUID }) else { continue }
                t[i]["balance"] = amount
                t[i]["balance_at"] = at
                t[i]["balance_type"] = b.type ?? NSNull()
                t[i]["balance_all"] = (b.all ?? []).prefix(8).map { r -> [String: Any] in
                    var d: [String: Any] = ["type": r.type ?? "?", "amount": r.amount, "cl": r.cl ?? false]
                    if let n = r.name { d["name"] = n }
                    return d
                }
            }
            o["bank_connections"] = t
        })
    }
}
