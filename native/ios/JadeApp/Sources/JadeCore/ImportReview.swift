import Foundation

/// D-founder-19 — "check what came in": after an import, every merchant (money out) and sender
/// (money in) the user has not confirmed yet, grouped so one look covers many. The AI's answers are
/// suggestions here; the user's look is what makes them final.
///
/// "Confirmed" is its own list (`profile.reviewed_merchants`), not the merchant rules: the AI and
/// the crowd write rules too (`fillingMerchantCategory`), so a rule says nothing about whether
/// the person ever saw it. Keys are "out|<merchant key>" and "in|<sender key>".
public enum ImportReview {
    public struct Out: Identifiable, Equatable, Sendable {
        public let key, label: String
        public let count: Int
        public let total: Double
        /// The category most of its rows carry; "other"/unplaced when nothing knew.
        public let category: String
        /// Every row is "don't count" (a card bill, a transfer between own accounts).
        public let excluded: Bool
        public var id: String { "out|" + key }
        public var unsure: Bool { Corrections.isUnplaced(category) }
    }

    public struct In: Identifiable, Equatable, Sendable {
        public let key, label: String
        public let count: Int
        public let total: Double
        /// nil: undecided (counted as income until someone decides).
        public let kind: CreditKind?
        /// Every row of this sender, in either table, for re-filing them together.
        public let ids: [String]
        public var id: String { "in|" + key }
        /// Walk finding 11 (D-founder-29): the part that is money back (negative payment rows). It lowers its
        /// category, so the sheet's totals take it off money out, as History does, not add it to money in.
        public var back = 0.0
        /// Rows marked moved (excluded) whatever their kind: neither money in nor out, as in the ledger.
        public var moved = 0.0
        /// Not counted anywhere: the thing a salary must never silently be.
        public var notCounted: Bool { kind?.isExcluded ?? false }
    }

    public struct Group: Identifiable, Equatable, Sendable {
        /// "unsure", "excluded", or a category key.
        public let id: String
        public let items: [Out]
        public var total: Double { items.reduce(0) { $0 + $1.total } }
    }

    public struct Model: Equatable, Sendable {
        public let ins: [In]
        public let groups: [Group]
        public var outs: [Out] { groups.flatMap(\.items) }
        public var isEmpty: Bool { ins.isEmpty && groups.isEmpty }
        public var keys: Set<String> { Set(ins.map(\.id) + outs.map(\.id)) }
        /// E2 (Design pilot walk c14): only what counts. Moved money is neither money in nor money out.
        public var inTotal: Double { ins.filter { !$0.notCounted }.reduce(0) { $0 + $1.total - $1.back - $1.moved } }
        public var outTotal: Double { outs.filter { !$0.excluded }.reduce(0) { $0 + $1.total } - ins.filter { !$0.notCounted }.reduce(0) { $0 + $1.back } }
        /// Moved money on screen, in either direction, left out of both totals.
        public var movedTotal: Double { ins.filter(\.notCounted).reduce(0) { $0 + $1.total } + ins.filter { !$0.notCounted }.reduce(0) { $0 + $1.moved } + outs.filter(\.excluded).reduce(0) { $0 + $1.total } }
        /// B9: how many payments this check covers, how many came in, and their first and last day.
        public var paymentCount = 0, inPaymentCount = 0
        public var firstDate: String?, lastDate: String?
        public init(ins: [In], groups: [Group]) { self.ins = ins; self.groups = groups }
    }

    /// One payment under a merchant or sender, for the expanded row (Karan 2026-12-13: "know what the payments are").
    public struct Payment: Identifiable, Equatable, Sendable {
        public let id, date, text: String
        /// Always positive; the side (in or out) says which way it went.
        public let amount: Double
    }

    /// A merchant's spending rows (the same rows `build` counted), newest first.
    public static func payments(_ db: JadeDB, out o: Out) -> [Payment] {
        db.transactions.filter { $0.amount > 0 && $0.receiptID == nil && $0.debtLinked == nil && Corrections.key($0.merchant) == o.key }
            .map { Payment(id: $0.id, date: $0.date, text: $0.merchant, amount: $0.amount) }
            .sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
    }

    /// A sender's money in, from either table, newest first.
    public static func payments(_ db: JadeDB, in i: In) -> [Payment] {
        let ids = Set(i.ids)
        let a = db.incomes.filter { ids.contains($0.id) }.map { Payment(id: $0.id, date: $0.date, text: $0.label ?? i.label, amount: abs($0.amount)) }
        let b = db.transactions.filter { ids.contains($0.id) }.map { Payment(id: $0.id, date: $0.date, text: $0.merchant, amount: abs($0.amount)) }
        return (a + b).sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
    }

    /// Everything not yet confirmed. Money in first (biggest first); money out grouped: the ones
    /// nothing could place, then the ones not counted, then by category, biggest group first.
    public static func build(_ db: JadeDB) -> Model {
        let done = db.reviewedMerchants

        // money out: real spending rows, one per merchant (split purchases and money back are not the shop's call)
        let outRows = db.transactions.filter { $0.amount > 0 && $0.receiptID == nil && $0.debtLinked == nil }
        let outs = Corrections.merchants(outRows)
            .filter { !done.contains("out|" + $0.key) }
            .map { Out(key: $0.key, label: $0.label, count: $0.count, total: $0.total, category: $0.category, excluded: $0.excluded) }
        var buckets: [String: [Out]] = [:]
        for o in outs { buckets[o.excluded ? "excluded" : o.unsure ? "unsure" : o.category, default: []].append(o) }
        let groups = buckets.map { Group(id: $0.key, items: $0.value.sorted { $0.total > $1.total }) }
            .sorted { a, b in
                let rank = { (g: Group) in g.id == "unsure" ? 0 : g.id == "excluded" ? 1 : 2 }
                return rank(a) != rank(b) ? rank(a) < rank(b) : (a.total != b.total ? a.total > b.total : a.id < b.id)
            }

        // money in: incomes (any kind) and money back (negative rows), per sender; debt-linked rows are their link's
        var order: [String] = []
        var g: [String: (label: String, count: Int, total: Double, back: Double, moved: Double, kinds: [String?], ids: [String])] = [:]
        func add(_ name: String, _ amount: Double, _ kind: String?, _ id: String, back: Bool = false, moved: Bool = false) {
            let k = Corrections.key(name)
            guard !done.contains("in|" + k) else { return }
            if g[k] == nil { order.append(k); g[k] = (name.isEmpty ? String(localized: "Unknown") : name, 0, 0, 0, 0, [], []) }
            g[k]!.count += 1; g[k]!.total += abs(amount); g[k]!.kinds.append(kind); g[k]!.ids.append(id)
            if back { g[k]!.back += abs(amount) }
            if moved { g[k]!.moved += abs(amount) }
        }
        for e in db.incomes where e.debtLinked == nil { add(e.label ?? "", e.amount, e.kind, e.id) }
        // a negative payment row nets its category in the ledger (Cycle.totals), unless it is moved money
        for t in db.transactions where t.amount < 0 && t.debtLinked == nil && t.receiptID == nil { add(t.merchant, t.amount, t.kind, t.id, back: t.excluded != true, moved: t.excluded == true) }
        let ins = order.map { k -> In in
            let x = g[k]!
            // the kind most of its rows carry; undecided (nil) when that is what most are
            var tally: [String: Int] = [:]
            for kind in x.kinds { tally[kind ?? "", default: 0] += 1 }
            let top = tally.max { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }?.key ?? ""
            var i = In(key: k, label: x.label, count: x.count, total: x.total, kind: CreditKind(rawValue: top), ids: x.ids)
            i.back = x.back; i.moved = x.moved
            return i
        }.sorted { a, b in a.notCounted != b.notCounted ? a.notCounted : a.total > b.total }   // not counted first: those are the ones to catch

        var m = Model(ins: ins, groups: groups)
        // B9: the payments on screen, by the same rules the rows were built with
        let outKeys = Set(outs.map(\.key)), inIDs = Set(ins.flatMap(\.ids))
        let dates = outRows.filter { outKeys.contains(Corrections.key($0.merchant)) }.map(\.date)
        let inDates = db.incomes.filter { inIDs.contains($0.id) }.map(\.date) + db.transactions.filter { inIDs.contains($0.id) }.map(\.date)
        m.paymentCount = dates.count + inDates.count; m.inPaymentCount = inDates.count
        m.firstDate = (dates + inDates).min(); m.lastDate = (dates + inDates).max()
        return m
    }
}

extension JadeDB {
    /// `profile.reviewed_merchants`: "out|key" / "in|key" the user has looked at and confirmed.
    public var reviewedMerchants: Set<String> {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return [] }
        return Set((Self.table(o, "profiles").first?["reviewed_merchants"] as? [String]) ?? [])
    }

    /// Marks keys confirmed. Money in that is still undecided is filed as income and remembered,
    /// and every confirmed sender's current kind becomes its rule — "looks right" means exactly
    /// what is on screen, from now on.
    public func confirmingReview(_ keys: Set<String>, model: ImportReview.Model) throws -> JadeDB {
        var db = self
        var rules: [String: CreditKind] = [:]
        for i in model.ins where keys.contains(i.id) {
            if let k = i.kind { rules[i.key] = k }
            else { db = try db.settingCreditKind(ids: Set(i.ids), .income, remember: true) }
        }
        if !rules.isEmpty { db = try db.rememberingCredits(rules) }
        return try db.markingReviewed(keys)
    }

    /// Bulk pick (Karan 2026-12-14): one category for many merchants in one write. A merchant that was moved is
    /// counted again, since a category means it is spending. Returns what Undo needs.
    public func settingCategory(merchants outs: [ImportReview.Out], to category: String) throws -> (db: JadeDB, snaps: [Corrections.Snapshot], wereMoved: [String]) {
        let snaps = outs.map { merchantSnapshot(key: $0.key, label: $0.label) }
        let moved = outs.filter { isMerchantExcluded($0.key) }.map(\.key)
        var db = self
        for k in moved { db = try db.settingMerchantExcluded(k, false) }
        for o in outs { db = try db.settingMerchantCategory(key: o.key, to: category) }
        return (try db.markingReviewed(Set(outs.map(\.id))), snaps, moved)
    }

    /// Undo of a bulk pick: categories and rules back, moved ones moved again, and the rows back in the review.
    public func undoingBulk(_ snaps: [Corrections.Snapshot], wereMoved: [String], ids: Set<String>) throws -> JadeDB {
        var db = self
        for s in snaps { db = try db.restoring(s) }
        for k in wereMoved { db = try db.settingMerchantExcluded(k, true) }
        return try db.unmarkingReviewed(ids)
    }

    /// Bulk money in (Karan 2026-12-14): one kind for every ticked sender, remembered, off the review.
    public func settingCreditKind(senders ins: [ImportReview.In], _ kind: CreditKind) throws -> JadeDB {
        guard !ins.isEmpty else { return self }
        return try settingCreditKind(ids: Set(ins.flatMap(\.ids)), kind, remember: true).markingReviewed(Set(ins.map(\.id)))
    }

    /// Bulk "moved to my own account": every picked merchant, and their keys off the review.
    public func settingMoved(merchants outs: [ImportReview.Out], _ on: Bool) throws -> JadeDB {
        var db = self
        for o in outs { db = try db.settingMerchantExcluded(o.key, on) }
        return on ? try db.markingReviewed(Set(outs.map(\.id))) : try db.unmarkingReviewed(Set(outs.map(\.id)))
    }

    public func unmarkingReviewed(_ keys: Set<String>) throws -> JadeDB {
        guard !keys.isEmpty else { return self }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var p = Self.table(o, "profiles"); guard !p.isEmpty else { return }
            p[0]["reviewed_merchants"] = ((p[0]["reviewed_merchants"] as? [String]) ?? []).filter { !keys.contains($0) }
            o["profiles"] = p
        })
    }

    public func markingReviewed(_ keys: Set<String>) throws -> JadeDB {
        guard !keys.isEmpty else { return self }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var p = Self.table(o, "profiles"); guard !p.isEmpty else { return }
            let had = (p[0]["reviewed_merchants"] as? [String]) ?? []
            p[0]["reviewed_merchants"] = Array(Set(had).union(keys)).sorted()
            o["profiles"] = p
        })
    }
}
