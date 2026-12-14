import Foundation

/// C2 — the community merchant dictionary. Ported from `mdictLookup` / `mdictGet` /
/// `contributeMerchants` / `toggleShareMerchants` in web/app.html, through the same
/// `merchant-dict` edge function, which re-filters everything and only publishes a name
/// once K independent devices agree.
///
/// What leaves the phone, and only when signed in:
/// - **lookup**: merchant keys the phone cannot place, to ask what the crowd calls them;
/// - **contribute**: a merchant key + a BUILT-IN category, only from a category the user
///   set by hand (never an AI guess), only while "Help others" is on — and never a key
///   that is a person: anyone who sent the user money, a debt-linked sender, a sender with
///   a credit rule, or anything containing the user's own name. Native filters more than
///   the web: credits and credit rules are new (2026-10-22) and are all people.
///
/// The answers are cached in the ENCRYPTED store (`crowd_cache`), not in plain storage as
/// on the web: the cache is a list of where the user shops.
public enum Crowd {
    /// A known mapping is trusted for 30 days; a miss is asked again after 7, so a name
    /// promoted meanwhile still arrives.
    static let positiveTTL: TimeInterval = 30 * 86_400, negativeTTL: TimeInterval = 7 * 86_400

    public struct Entry: Codable, Equatable, Sendable {
        public let key: String
        public let c: String?
        public let t: Double
    }

    /// `mdictLookup`: asks for the keys the cache does not know (or knows too long ago),
    /// caches every answer — misses included — and returns the updated store.
    public static func lookup(_ keys: [String], db: JadeDB, client: CloudClient, now: Date = Date()) async throws -> JadeDB {
        let ask = db.crowdStale(keys, now: now)
        guard !ask.isEmpty else { return db }
        struct Resp: Decodable { let mappings: [String: String]? }
        let data = try await client.invoke("merchant-dict", body: ["op": "lookup", "keys": ask])
        guard let r = try? JSONDecoder().decode(Resp.self, from: data), let m = r.mappings else { return db }
        return try db.storingCrowd(m, asked: ask, now: now)
    }

    /// `contributeMerchants`: fire and forget; nothing waits on it and nothing fails with it.
    public static func contribute(_ items: [(key: String, category: String)], db: JadeDB, client: CloudClient) async {
        let rows = db.contributable(items)
        guard !rows.isEmpty else { return }
        _ = try? await client.invoke("merchant-dict", body: ["op": "contribute", "items": rows.prefix(100).map { ["key": $0.key, "category": $0.category] }])
    }
}

extension JadeDB {
    var crowdEntries: [String: Crowd.Entry] {
        struct Raw: Decodable { let crowd_cache: [Failable<Crowd.Entry>]? }
        let rows = (try? JSONDecoder().decode(Raw.self, from: plaintext))?.crowd_cache?.compactMap(\.value) ?? []
        return Dictionary(rows.map { ($0.key, $0) }, uniquingKeysWith: { _, b in b })
    }

    /// `mdictGet`: a fresh, positive answer naming a category we know — else nil.
    public func crowdCategory(_ key: String, now: Date = Date()) -> String? {
        guard let e = crowdEntries[key], let c = e.c, now.timeIntervalSince1970 - e.t <= Crowd.positiveTTL,
              Categories.counted.contains(c) else { return nil }
        return c
    }

    /// Keys worth asking about: 3+ characters, unknown or past their TTL, at most 300.
    public func crowdStale(_ keys: [String], now: Date = Date()) -> [String] {
        let cache = crowdEntries, t = now.timeIntervalSince1970
        var seen = Set<String>()
        return keys.filter { k in
            guard k.count >= 3, seen.insert(k).inserted else { return false }
            guard let e = cache[k] else { return true }
            return t - e.t > (e.c != nil ? Crowd.positiveTTL : Crowd.negativeTTL)
        }.prefix(300).map { $0 }
    }

    public func storingCrowd(_ mappings: [String: String], asked: [String], now: Date = Date()) throws -> JadeDB {
        var cache = crowdEntries
        for k in asked { cache[k] = Crowd.Entry(key: k, c: mappings[k], t: now.timeIntervalSince1970) }
        let rows = try cache.values.sorted { $0.key < $1.key }.map { try Self.asDict($0) }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["crowd_cache"] = rows })
    }

    /// Unplaced expense rows the crowd now knows, retagged — WITHOUT writing a merchant rule:
    /// the crowd is advice, the user's rules are the user's.
    public func applyingCrowd(now: Date = Date()) throws -> (db: JadeDB, count: Int) {
        var n = 0
        let me = self
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where (tx[i]["amount"] as? Double ?? 0) > 0 && tx[i]["kind"] == nil && tx[i]["receipt_id"] == nil   // Flow 12: a split row's category is a line's
                && Corrections.isUnplaced(tx[i]["category"] as? String) {
                if let c = me.crowdCategory(Corrections.key(tx[i]["merchant"] as? String), now: now) { tx[i]["category"] = c; n += 1 }
            }
            o["transactions"] = tx
        })
        return (db, n)
    }

    /// D-founder-33 / E10 (2026-12-14): OFF until the user says yes (the web defaulted on). Asked once, after the
    /// user's first category fix (`sharesMerchantsAsked`).
    public var sharesMerchants: Bool { shareMerchantsChoice ?? false }
    /// True once the user has answered (either way) or set the switch in Settings.
    public var sharesMerchantsAsked: Bool { shareMerchantsChoice != nil }
    private var shareMerchantsChoice: Bool? {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return nil }
        return Self.table(o, "profiles").first?["share_merchants"] as? Bool
    }

    public func settingSharesMerchants(_ on: Bool) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var p = Self.table(o, "profiles"); guard !p.isEmpty else { return }
            p[0]["share_merchants"] = on; o["profiles"] = p
        })
    }

    /// The contribution filter. Everything here is checked again on the server.
    public func contributable(_ items: [(key: String, category: String)]) -> [(key: String, category: String)] {
        guard sharesMerchants else { return [] }
        // D-security-15 (2026-12-14): never shared: housing, debt_repayments and credit_card (payees are often people),
        // health and household (sensitive), cash (ATM names carry a location), bills and other (too vague).
        // Must match CATEGORIES in supabase/functions/merchant-dict/index.ts.
        let base = Set(Categories.builtIn).subtracting(["other", "cash", "household", "bills", "health",
                                                        "housing", "debt_repayments", "credit_card"])
        let nameTokens = (holderName ?? "").lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count >= 3 }
        // every sender of money IN is a person or an employer, never a shop to share
        var people = Set(debtLinks.keys).union(creditRules.keys)
        people.formUnion(incomes.map { Corrections.key($0.label) })
        people.formUnion(transactions.filter { $0.amount < 0 || $0.debtLinked != nil }.map { Corrections.key($0.merchant) })
        var seen = Set<String>()
        return items.filter { it in
            let k = it.key.trimmingCharacters(in: .whitespaces)
            return k.count >= 3 && base.contains(it.category) && !people.contains(k)
                && !nameTokens.contains { k.contains($0) } && seen.insert(k).inserted
        }
    }
}
