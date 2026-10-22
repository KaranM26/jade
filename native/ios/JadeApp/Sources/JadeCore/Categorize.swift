import Foundation

/// C3 — AI categorisation after an import or a sync. Ported from `aiReconcile` /
/// `maybeAutoCategorize` in web/app.html, through the same `categorize` edge function.
///
/// Only what the phone could NOT settle is sent: expense merchants still in "other", and
/// credits nobody has filed yet (`CreditKind`, decided 2026-10-22). One row per merchant,
/// never per transaction: a name, a direction, an average amount. Native sends LESS than
/// the web — no account-holder name; transfers to oneself are spotted on the phone.
///
/// Every field that comes back is validated: a category must be one of the user's keys, a
/// type one of the known ones; anything else leaves the row as it was. An AI answer sets
/// categories and merchant rules as the web does, but never a credit RULE — a sender's
/// kind only sticks when the user chooses it.
public enum Categorize {
    public struct Item: Equatable, Sendable {
        public let i: Int
        public let key: String, name: String
        public let credit: Bool
        public let amount: Int
    }

    public struct Result: Decodable, Equatable, Sendable {
        public let i: Int
        public let category: String
        public let type: String
    }

    public struct Summary: Equatable, Sendable {
        public var categorised = 0, excluded = 0
        public var credits: [CreditKind: Int] = [:]
        public var isEmpty: Bool { categorised == 0 && excluded == 0 && credits.isEmpty }
    }

    static let expenseTypes: Set<String> = ["expense", "transfer", "card_payment", "fixed"]
    static func creditKind(_ type: String) -> CreditKind? {
        ["income": .income, "refund": .refund, "reimbursement": .repaid, "transfer": .transfer,
         "card_payment": .transfer, "debt": .debt][type]
    }

    /// What is left for the AI, one item per merchant and direction, biggest first.
    public static func pending(_ db: JadeDB) -> [Item] {
        var groups: [String: (name: String, credit: Bool, n: Int, total: Double)] = [:], order: [String] = []
        func add(_ key: String, _ name: String, _ credit: Bool, _ amount: Double) {
            let g = (credit ? "in|" : "out|") + key
            if groups[g] == nil { order.append(g); groups[g] = (name, credit, 0, 0) }
            groups[g]!.n += 1; groups[g]!.total += abs(amount)
        }
        let excluded = Set(db.excludedMerchants)
        for t in db.transactions where t.amount > 0 && t.kind == nil && t.excluded != true && Corrections.isUnplaced(t.category) {
            let k = Corrections.key(t.merchant)
            if !excluded.contains(k) { add(k, t.merchant, false, t.amount) }
        }
        for e in db.undecidedCredits { add(Corrections.key(e.label), e.label ?? "", true, e.amount) }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let sorted: [String] = order.sorted { a, b in
            groups[a]!.total != groups[b]!.total ? groups[a]!.total > groups[b]!.total : rank[a]! < rank[b]!   // ties: first seen first
        }
        var out: [Item] = []
        for (i, g) in sorted.enumerated() {
            let v = groups[g]!
            let key = String(g.drop { $0 != "|" }.dropFirst())
            let avg: Double = v.total / Double(max(v.n, 1))
            out.append(Item(i: i, key: key, name: String(v.name.prefix(80)), credit: v.credit, amount: Int(avg.rounded())))
        }
        return out
    }

    /// The request, as the web builds it — minus `account_holder`.
    public static func body(_ items: [Item], db: JadeDB) -> [String: Any] {
        let p = db.profile
        var examples: [[String: String]] = [], seen = Set<String>()
        for t in db.transactions.reversed() where t.amount > 0 && t.kind == nil && t.excluded != true && !Corrections.isUnplaced(t.category) {
            let k = Corrections.key(t.merchant)
            if seen.insert(k).inserted { examples.append(["merchant": t.merchant, "category": t.category]) }
            if examples.count == 80 { break }
        }
        var b: [String: Any] = [
            "merchants": items.map { ["i": $0.i, "name": $0.name, "side": $0.credit ? "CRDT" : "DBIT", "amount": $0.amount] as [String: Any] },
            "categories": AskContext.chartCategories(db: db, budget: p.map(Budget.init) ?? Budget(profile: Profile(income: 0, investGoal: 0, cycleDay: 1)))
                .filter { $0.key != Categories.fixedCostsKey }.map { ["key": $0.key, "label": $0.label] },
            "fixed_expenses": (p.map { Budget(profile: $0).fixedExpenses } ?? []).map { ["label": $0.label, "amount": $0.amount] as [String: Any] },
            "examples": examples,
        ]
        if let c = p?.country { b["country"] = Onboarding.countries.first { $0.code == c }?.name ?? c }
        return b
    }

    public static func parse(_ data: Data) throws -> [Result] {
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        struct Resp: Decodable { let results: [Result]?; let error: String? }
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        guard let r = try? JSONDecoder().decode(Resp.self, from: data) else { throw CloudError.decoding("The categoriser sent back something unreadable") }
        if let e = r.error { throw CloudError.server(e) }
        return r.results ?? []
    }

    /// Files the answers. Unknown indices, categories and types change nothing.
    public static func apply(_ results: [Result], items: [Item], to start: JadeDB) throws -> (db: JadeDB, summary: Summary) {
        var db = start, sum = Summary()
        let keys = Set(db.categoryKeys)
        let byIndex = Dictionary(items.map { ($0.i, $0) }, uniquingKeysWith: { a, _ in a })
        for r in results {
            guard let item = byIndex[r.i] else { continue }
            let category = keys.contains(r.category) ? r.category : "other"
            if item.credit {
                guard let kind = creditKind(r.type) else { continue }
                let ids = Set(db.undecidedCredits.filter { Corrections.key($0.label) == item.key }.map(\.id))
                guard !ids.isEmpty else { continue }
                db = try db.settingCreditKind(ids: ids, kind, category: kind.isMoneyBack && category != "other" ? category : nil)
                sum.credits[kind, default: 0] += ids.count
            } else {
                guard expenseTypes.contains(r.type) else { continue }
                if r.type == "expense" {
                    guard category != "other" else { continue }
                    let before = db.transactions.filter { $0.amount > 0 && Corrections.key($0.merchant) == item.key && $0.category != category }.count
                    db = try db.settingMerchantCategory(key: item.key, to: category)
                    sum.categorised += before
                } else {
                    // a transfer, a card bill or a budgeted fixed cost: kept, not counted as spending
                    let ids = Set(db.transactions.filter { $0.amount > 0 && $0.excluded != true && Corrections.key($0.merchant) == item.key }.map(\.id))
                    let (next, skipped) = try db.settingExcluded(rows: ids, true)
                    db = next; sum.excluded += ids.count - skipped
                }
            }
        }
        return (try db.applyingExcludeRules(), sum)
    }

    /// The whole run: nil when there is nothing to send. A gate or a network failure
    /// throws; callers running it after an import stay quiet about it — the review card
    /// and Find & edit still let the user do it by hand.
    public static func run(db: JadeDB, client: CloudClient) async throws -> (db: JadeDB, summary: Summary)? {
        let items = pending(db)
        guard !items.isEmpty else { return nil }
        var results: [Result] = []
        for start in stride(from: 0, to: items.count, by: 120) {
            let chunk = Array(items[start..<min(start + 120, items.count)])
            results += try parse(try await client.invoke("categorize", body: body(chunk, db: db)))
        }
        return try apply(results, items: items, to: db)
    }
}

extension Categorize.Summary {
    /// "Jade sorted 7: 4 categorised, 1 refund, 2 own transfers."
    public func sentence() -> String {
        var parts: [String] = []
        if categorised > 0 { parts.append("\(categorised) categorised") }
        for k in CreditKind.allCases { if let n = credits[k], n > 0 { parts.append("\(n) \(k.label.lowercased())") } }
        if excluded > 0 { parts.append("\(excluded) not counted (transfers, card bills, fixed costs)") }
        return "\(Brand.name) sorted \(parts.joined(separator: ", "))."
    }
}
