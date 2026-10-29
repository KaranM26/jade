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
///
/// What leaves the phone (after `Mask`): merchant and sender names, a direction, an average
/// amount, the category list, fixed-cost labels with amounts, example merchants. A sender the
/// phone filed as a person, a name the on-device tagger finds in a credit sender or a fixed-cost
/// label, and the user's own name are `[Person n]` / `[You]`; a known merchant is never masked.
/// Answers come back keyed by index, so nothing needs mapping back.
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
        public init(i: Int, category: String, type: String) { self.i = i; self.category = category; self.type = type }
    }

    public struct Summary: Equatable, Sendable {
        public var categorised = 0, excluded = 0
        public var credits: [CreditKind: Int] = [:]
        /// Rows the crowd placed, and merchants answered on this phone (nothing sent).
        public var fromCrowd = 0, onDevice = 0
        public var isEmpty: Bool { categorised == 0 && excluded == 0 && credits.isEmpty && fromCrowd == 0 }
    }

    /// What a categoriser needs besides the merchants. Built once per run.
    public struct Context: Sendable {
        public let categories: [(key: String, label: String)]
        public let country: String?
        public let fixedExpenses: [(label: String, amount: Double)]
        public let examples: [(merchant: String, category: String)]
    }

    public static func context(_ db: JadeDB) -> Context {
        let p = db.profile
        var examples: [(merchant: String, category: String)] = [], seen = Set<String>()
        for t in db.transactions.reversed() where t.amount > 0 && t.kind == nil && t.excluded != true && !Corrections.isUnplaced(t.category) {
            let k = Corrections.key(t.merchant)
            if seen.insert(k).inserted { examples.append((t.merchant, t.category)) }
            if examples.count == 80 { break }
        }
        let budget = p.map(Budget.init) ?? Budget(profile: Profile(income: 0, investGoal: 0, cycleDay: 1))
        return Context(categories: AskContext.chartCategories(db: db, budget: budget).filter { $0.key != Categories.fixedCostsKey },
                       country: p?.country.map { c in Onboarding.countries.first { $0.code == c }?.name ?? c },
                       fixedExpenses: budget.fixedExpenses.map { ($0.label, $0.amount) },
                       examples: examples)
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
        for t in db.transactions where t.amount > 0 && t.kind == nil && t.excluded != true && t.receiptID == nil && Corrections.isUnplaced(t.category) {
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
        let ctx = context(db)
        var b: [String: Any] = [
            "merchants": items.map { ["i": $0.i, "name": $0.name, "side": $0.credit ? "CRDT" : "DBIT", "amount": $0.amount] as [String: Any] },
            "categories": ctx.categories.map { ["key": $0.key, "label": $0.label] },
            "fixed_expenses": ctx.fixedExpenses.map { ["label": $0.label, "amount": $0.amount] as [String: Any] },
            "examples": ctx.examples.map { ["merchant": $0.merchant, "category": $0.category] },
        ]
        if let c = ctx.country { b["country"] = c }
        return b
    }

    public static func parse(_ data: Data) throws -> [Result] {
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        struct Resp: Decodable { let results: [Result]?; let error: String? }
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        guard let r = try? JSONDecoder().decode(Resp.self, from: data) else { throw CloudError.decoding(String(localized: "The categoriser sent back something unreadable")) }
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
                // a refund's shop says what was refunded; what a friend paid back, no model can know —
                // the matching earlier payment can (Credits.category), so a model's guess is ignored
                db = try db.settingCreditKind(ids: ids, kind, category: kind == .refund && category != "other" ? category : nil)
                sum.credits[kind, default: 0] += ids.count
            } else {
                guard expenseTypes.contains(r.type) else { continue }
                if r.type == "expense" {
                    guard category != "other" else { continue }
                    let before = db.transactions.filter { $0.amount > 0 && $0.receiptID == nil && Corrections.key($0.merchant) == item.key && $0.category != category }.count
                    db = try db.settingMerchantCategory(key: item.key, to: category)
                    sum.categorised += before
                } else {
                    // a transfer, a card bill or a budgeted fixed cost: kept, not counted as spending
                    let ids = Set(db.transactions.filter { $0.amount > 0 && $0.excluded != true && $0.receiptID == nil && Corrections.key($0.merchant) == item.key }.map(\.id))
                    let (next, skipped) = try db.settingExcluded(rows: ids, true)
                    db = next; sum.excluded += ids.count - skipped
                }
            }
        }
        return (try db.afterInsert(), sum)
    }

    /// The whole run, cheapest and most private first, as the web orders it:
    /// 1. the crowd (C2) — cached answers, plus a lookup when signed in;
    /// 2. the phone's own model — nothing leaves the device;
    /// 3. the edge function for whatever is left — only when signed in (`client`).
    /// Nil when nothing changed. A cloud failure after the phone answered keeps the
    /// phone's answers; with nothing answered it throws, and callers after an import stay
    /// quiet — the review card and Find & edit still do it by hand.
    public static func run(db start: JadeDB, client: CloudClient?, local: LocalCategorizer? = nil) async throws -> (db: JadeDB, summary: Summary)? {
        var db = start
        if let client {
            let keys = pending(db).filter { !$0.credit }.map(\.key)
            if !keys.isEmpty, let looked = try? await Crowd.lookup(keys, db: db, client: client) { db = looked }
        }
        let placed = try db.applyingCrowd()
        db = placed.db

        let items = pending(db)
        var results: [Result] = [], onDevice = 0
        if let local, local.isAvailable, !items.isEmpty {
            results = await local.categorize(items, context: context(db))
            onDevice = Set(results.map(\.i)).count
        }
        let answered = Set(results.map(\.i))
        let rest = items.filter { !answered.contains($0.i) }
        if let client, !rest.isEmpty {
            do {
                for s in stride(from: 0, to: rest.count, by: 120) {
                    let chunk = Array(rest[s..<min(s + 120, rest.count)])
                    let mask = Mask(db: db, extra: chunk.map(\.name), senders: chunk.filter(\.credit).map(\.name))   // a money-in sender is a person unless a merchant, company or brand
                    results += try parse(try await client.invoke("categorize", body: body(chunk, db: db), masking: mask))
                }
            } catch {
                if results.isEmpty && placed.count == 0 { throw error }
            }
        }
        var (out, sum) = try apply(results, items: items, to: db)
        sum.fromCrowd = placed.count; sum.onDevice = onDevice
        return sum.isEmpty ? nil : (out, sum)
    }
}

extension Categorize.Summary {
    /// "Jade sorted 7: 4 categorised, 1 refund, 2 own transfers."
    public func sentence() -> String {
        var parts: [String] = []
        if categorised > 0 { parts.append("\(categorised) categorised") }
        for k in CreditKind.allCases { if let n = credits[k], n > 0 { parts.append("\(n) \(k.label.lowercased())") } }
        if excluded > 0 { parts.append(String(localized: "\(excluded) not counted (transfers, card bills, fixed costs)")) }
        if fromCrowd > 0 { parts.append(String(localized: "\(fromCrowd) from other \(Brand.name) users' shop names")) }
        var out = "\(Brand.name) sorted \(parts.joined(separator: ", "))."
        if onDevice > 0 { out += String(localized: " \(onDevice) worked out on this phone; nothing sent.") }
        return out
    }
}

/// A categoriser that runs on the phone (the Apple on-device model, in JadeUI). It answers
/// what it can; anything missing falls through to the edge function. Its answers go
/// through the same validation in `Categorize.apply` as the cloud's.
public protocol LocalCategorizer: Sendable {
    var isAvailable: Bool { get }
    func categorize(_ items: [Categorize.Item], context: Categorize.Context) async -> [Categorize.Result]
}
