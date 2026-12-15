import Foundation

/// G11 + C8 — debts, and senders linked to them. Ported from the web's debt module and
/// `debtLinkMap` / `applyDebtLinks` / `linkSenderToDebt` / `unlinkSender`.
///
/// The web's debts run one way: money the USER owes. Native adds `direction` (2026-10-22,
/// with "money in is not all income"): "owe" (the web's meaning) or "owed" — money the
/// user lent and is getting back. A linked sender's money moves the balance and never
/// counts as income or spending:
///
/// |                   | owe (I owe them)       | owed (they owe me)       |
/// |-------------------|------------------------|--------------------------|
/// | money in, theirs  | borrowed more: up      | they paid back: down     |
/// | money out, to them| I repaid: down*        | I lent more: up          |
/// (*only while `link_repay` is on, as on the web)
/// D-founder-26 (2026-12-14): a linked row is never hidden. Money out to them is money out, money in from them
/// is money in; the debt's balance moves either way. (The 2026-10-27 "skip a repayment that matches a planned
/// fixed cost" rule is gone: the plan is never subtracted, so there is nothing to double count.)
/// Rows are replayed in date order (a native fix: see `applyingDebtLinksCounted`).
///
/// Every consumed row gets `debt_linked` = the debt id: the idempotency marker. A marked
/// row is never processed again, never re-filed, and never contributed to the crowd.
public struct Debt: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var principal: Double
    public var balance: Double
    public var currency: String?
    public var note: String?
    public var linkedKeys: [String]?
    public var linkRepay: Bool?
    /// "owe" (default) or "owed".
    public var direction: String?

    public var isOwed: Bool { direction == "owed" }

    enum CodingKeys: String, CodingKey {
        case id, label, principal, balance, currency, note, direction
        case linkedKeys = "linked_keys", linkRepay = "link_repay"
    }
}

/// The module page's hero (`debtTotal` + `renderDebt`), for one direction. The web has only
/// "owe", so its figures are the `.owe` summary; money owed TO the user is summed apart and
/// never nets against it.
public struct DebtSummary: Sendable, Equatable {
    /// `debtTotal()`: outstanding balances, never below zero.
    public let total: Double
    /// Principal repaid so far: Σ max(balance, principal) − total.
    public let paidDown: Double
    public let count: Int

    public init(_ debts: [Debt], owed: Bool) {
        let ds = debts.filter { $0.isOwed == owed }
        total = ds.reduce(0) { $0 + max(0, $1.balance) }
        paidDown = max(0, ds.reduce(0) { $0 + max($1.balance, $1.principal) } - total)
        count = ds.count
    }

    /// One debt's bar: `Math.round((1 − bal/prin) × 100)`, 0 with no principal.
    public static func repaidPercent(_ d: Debt) -> Int {
        let bal = max(0, d.balance), prin = max(bal, d.principal)
        return prin > 0 ? Int(((1 - bal / prin) * 100 + 0.5).rounded(.down)) : 0
    }
}

extension JadeDB {
    /// `openLinkSenderModal`'s suggestions: names on money in that feeds no debt yet,
    /// distinct, first 40 in store order.
    public var linkableSenders: [String] {
        var seen = Set<String>(), out: [String] = []
        for e in incomes where e.debtLinked == nil {
            if let l = e.label, !l.isEmpty, seen.insert(l).inserted { out.append(l) }
            if out.count == 40 { break }
        }
        return out
    }

    public var debts: [Debt] {
        struct Raw: Decodable { let debts: [Failable<Debt>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.debts?.compactMap(\.value) ?? []
    }

    /// `debtLinkMap`: sender key → the debt it feeds (first debt wins, as on the web).
    public var debtLinks: [String: Debt] {
        var m: [String: Debt] = [:]
        let own = holderName.map { Corrections.key($0) }
        for d in debts { for k in d.linkedKeys ?? [] where !k.isEmpty && m[k] == nil && !Self.isGenericKey(k) && k != own { m[k] = d } }
        return m
    }

    /// `debtLinkPreview`: what linking these senders would absorb, before doing it.
    public func debtLinkPreview(keys: Set<String>) -> (count: Int, total: Double) {
        var n = 0, total = 0.0
        for t in transactions where t.debtLinked == nil && keys.contains(Corrections.key(t.merchant)) { n += 1; total += abs(t.amount) }
        for e in incomes where e.debtLinked == nil && keys.contains(Corrections.key(e.label)) { n += 1; total += abs(e.amount) }
        return (n, total)
    }

    public func addingDebt(label: String, amount: Double, owed: Bool, note: String? = nil) throws -> (db: JadeDB, id: String) {
        let id = UUID().uuidString.lowercased()
        let row: [String: Any] = ["id": id, "label": label, "principal": cents(amount), "balance": cents(amount),
                                  "currency": profile?.currency ?? "EUR", "note": note ?? "", "linked_keys": [String](),
                                  "link_repay": true, "direction": owed ? "owed" : "owe", "created_at": Self.isoNow(Date())]
        return (try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["debts"] = Self.table(o, "debts") + [row] }), id)
    }

    /// `applyDebtDelta`: a repayment lowers the balance (never below 0); more borrowed or
    /// lent raises balance and principal together.
    public func adjustingDebt(id: String, repay: Bool, amount: Double) throws -> JadeDB {
        try editDebt(id) { d in
            let bal = max(0, d["balance"] as? Double ?? 0), prin = max(0, d["principal"] as? Double ?? 0)
            if repay { d["balance"] = cents(max(0, bal - amount)) }
            else { d["balance"] = cents(bal + amount); d["principal"] = cents(prin + amount) }
        }
    }

    /// Removes the debt. Rows it consumed keep `debt_linked` and their `excluded` flag, so
    /// nothing suddenly reappears as income or spending.
    public func deletingDebt(id: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["debts"] = Self.table(o, "debts").filter { $0["id"] as? String != id } })
    }

    /// `linkSenderToDebt` for several senders, then `applyDebtLinks` — returns rows consumed.
    public func linkingSenders(_ keys: Set<String>, to id: String) throws -> (db: JadeDB, consumed: Int) {
        let own = holderName.map { Corrections.key($0) }
        let clean = keys.filter { !$0.isEmpty && !Self.isGenericKey($0) && $0 != own }
        let linked = try editDebt(id) { d in
            var ks = (d["linked_keys"] as? [String]) ?? []
            for k in clean.sorted() where !ks.contains(k) { ks.append(k) }
            d["linked_keys"] = ks
            if d["link_repay"] == nil { d["link_repay"] = true }
        }
        return try linked.applyingDebtLinksCounted()
    }

    /// `unlinkSender`: future money stops feeding the debt; what it already absorbed stays.
    public func unlinkingSender(_ key: String, from id: String) throws -> JadeDB {
        try editDebt(id) { d in d["linked_keys"] = ((d["linked_keys"] as? [String]) ?? []).filter { $0 != key } }
    }

    /// `applyDebtLinks`: run after every import, sync and entry. Idempotent.
    public func applyingDebtLinks() throws -> JadeDB { try applyingDebtLinksCounted().db }

    func applyingDebtLinksCounted() throws -> (db: JadeDB, consumed: Int) {
        let links = debtLinks
        guard !links.isEmpty else { return (self, 0) }
        // money back from a linked person is really their side of the debt: file it as debt first
        let back = Set(transactions.filter { $0.amount < 0 && $0.debtLinked == nil && $0.debtSkip != true && links[Corrections.key($0.merchant)] != nil }.map(\.id))
        let start = back.isEmpty ? self : try settingCreditKind(ids: back, .debt)
        var consumed = 0
        let db = try JadeDB(plaintext: StoreWrite.apply(to: start.plaintext) { o in
            var debts = Self.table(o, "debts"), tx = Self.table(o, "transactions"), inc = Self.table(o, "incomes")
            func move(_ id: String, _ delta: Double, grows: Bool) {
                guard let i = debts.firstIndex(where: { $0["id"] as? String == id }) else { return }
                let bal = max(0, debts[i]["balance"] as? Double ?? 0), prin = max(0, debts[i]["principal"] as? Double ?? 0)
                if grows { debts[i]["balance"] = cents(bal + delta); debts[i]["principal"] = cents(prin + delta) }
                else { debts[i]["balance"] = cents(max(0, bal - delta)) }
            }
            // In DATE order, both sides together. The web does all money out, then all money in,
            // so linking a history replays a repayment before the loan it repays: the balance is
            // clamped at 0, the repayment is lost, and the debt reads too high for good.
            // D-founder-35: money that passed through the account on a loan is neither in nor out, both ways.
            // `through[debt]` = what came in on the loan (or went out, when the user lent) and is not yet paid back;
            // a payback up to that amount is Moved; one beyond it (a car loan, an opening balance) stays money out/in.
            // Already-linked rows are replayed only to keep that tally right; their in/out/moved state is left as it is,
            // so a repayment the user marked Moved by hand stays so.
            var steps: [(date: String, out: Bool, i: Int)] = []
            for i in tx.indices {
                let amt: Double = tx[i]["amount"] as? Double ?? 0
                let linked: Bool = tx[i]["debt_linked"] != nil
                let key: String = Corrections.key(tx[i]["merchant"] as? String)
                let skip: Bool = tx[i]["debt_skip"] as? Bool == true
                if amt > 0 && (linked || (!skip && links[key] != nil)) { steps.append((tx[i]["date"] as? String ?? "", true, i)) }
            }
            for i in inc.indices {
                let linked: Bool = inc[i]["debt_linked"] != nil
                let key: String = Corrections.key(inc[i]["label"] as? String)
                let skip: Bool = inc[i]["debt_skip"] as? Bool == true
                if linked || (!skip && links[key] != nil) { steps.append((inc[i]["date"] as? String ?? "", false, i)) }
            }
            steps.sort { $0.date != $1.date ? $0.date < $1.date : ($0.out == $1.out ? $0.i < $1.i : !$0.out) }   // same day: money in first
            let byID: [String: Debt] = Dictionary(self.debts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            var through: [String: Double] = [:]
            /// Does this row put loan money through the account (true) or pay it back (false)?
            func settle(_ d: Debt, amt: Double, opens: Bool) -> Bool {
                if opens { through[d.id, default: 0] += amt; return true }
                let have = through[d.id] ?? 0
                guard amt <= have + 0.005 else { return false }
                through[d.id] = max(0, have - amt); return true
            }
            func replay(_ d: Debt, amt: Double, opens: Bool, moved: Bool) {
                if opens { if moved { through[d.id, default: 0] += amt } }
                else if moved { through[d.id] = max(0, (through[d.id] ?? 0) - amt) }
            }
            for s in steps {
                if s.out {
                    let amt = abs(tx[s.i]["amount"] as? Double ?? 0)
                    if let id = tx[s.i]["debt_linked"] as? String {
                        if let d = byID[id] { replay(d, amt: amt, opens: d.isOwed, moved: tx[s.i]["excluded"] as? Bool == true) }
                        continue
                    }
                    guard let d = links[Corrections.key(tx[s.i]["merchant"] as? String)] else { continue }
                    // money out to them: owed → lent more; owe → a repayment, only while link_repay
                    if !d.isOwed && d.linkRepay == false { continue }
                    move(d.id, amt, grows: d.isOwed)
                    tx[s.i]["debt_linked"] = d.id
                    tx[s.i]["excluded"] = settle(d, amt: amt, opens: d.isOwed)
                    consumed += 1
                } else {
                    let amt = abs(inc[s.i]["amount"] as? Double ?? 0)
                    if let id = inc[s.i]["debt_linked"] as? String {
                        if let d = byID[id] { replay(d, amt: amt, opens: !d.isOwed, moved: inc[s.i]["excluded"] as? Bool == true) }
                        continue
                    }
                    guard let d = links[Corrections.key(inc[s.i]["label"] as? String)] else { continue }
                    // money in from them: owe → borrowed more; owed → they paid back
                    move(d.id, amt, grows: !d.isOwed)
                    inc[s.i]["debt_linked"] = d.id; inc[s.i]["kind"] = CreditKind.debt.rawValue; consumed += 1
                    inc[s.i]["excluded"] = settle(d, amt: amt, opens: !d.isOwed)
                }
            }
            o["debts"] = debts; o["transactions"] = tx; o["incomes"] = inc
        })
        return (db, consumed)
    }

    /// Exclude rules, card bills, then debt links: what every insert path runs before saving.
    /// Then Flow 12: a scanned receipt and its bank/statement row are one purchase, counted once.
    public func afterInsert(today: CalendarDay = .today()) throws -> JadeDB { try applyingExcludeRules().applyingMoved().applyingCardBills().applyingDebtLinks().applyingReconciliation(today: today) }

    private func editDebt(_ id: String, _ f: (inout [String: Any]) -> Void) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var ds = Self.table(o, "debts")
            if let i = ds.firstIndex(where: { $0["id"] as? String == id }) { f(&ds[i]) }
            o["debts"] = ds
        })
    }
}

private func cents(_ x: Double) -> Double { (x * 100).rounded() / 100 }
