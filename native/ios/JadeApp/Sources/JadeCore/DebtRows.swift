import Foundation

/// Karan 2026-12-15 (D-founder-36): a debt is fed one payment at a time, not only by "everything from this sender".
/// A deposit is a debt someone owes you, fed by the one payment out and the one back. A payment that landed on the
/// wrong debt comes off it, and a sender link never claims it again (`debt_skip`).
extension JadeDB {
    /// L4: bank wording for money moving between the user's own pots. Never a person, so never a debt's sender.
    public static func isGenericKey(_ k: String) -> Bool {
        let s = k.lowercased().trimmingCharacters(in: .whitespaces)
        if s.isEmpty || s == "unknown" { return true }
        let starts = ["exchanged to", "exchanged from", "exchange to", "top-up", "top up", "topup", "to instant access",
                      "from instant access", "to savings", "from savings", "to pocket", "from pocket", "einzahlung",
                      "auszahlung", "kreditkartenabrechnung", "sepa lastschrift a/kreditkarten", "e-comm", "atm ", "bargeld"]
        return starts.contains { s.hasPrefix($0) }
    }

    private struct Side { let table: String; let i: Int; let date: String; let amt: Double; let isIn: Bool }

    /// Every row linked to `debtID`, date order, money in first on a day (as `applyingDebtLinksCounted`).
    private static func sides(_ tx: [[String: Any]], _ inc: [[String: Any]], _ debtID: String) -> [Side] {
        var s: [Side] = []
        for i in tx.indices where tx[i]["debt_linked"] as? String == debtID {
            let a = tx[i]["amount"] as? Double ?? 0
            s.append(Side(table: "transactions", i: i, date: tx[i]["date"] as? String ?? "", amt: abs(a), isIn: a < 0))
        }
        for i in inc.indices where inc[i]["debt_linked"] as? String == debtID {
            s.append(Side(table: "incomes", i: i, date: inc[i]["date"] as? String ?? "", amt: abs(inc[i]["amount"] as? Double ?? 0), isIn: true))
        }
        return s.sorted { $0.date != $1.date ? $0.date < $1.date : ($0.isIn != $1.isIn ? $0.isIn : $0.i < $1.i) }
    }

    /// Links exactly these payments to the debt. Money in on a debt you owe (or out on one owed to you) grows it;
    /// the other way pays it down. Moved per D-founder-35: what came through, and paybacks up to it.
    /// Rows already on a debt are left alone. Returns how many were linked.
    public func linkingRows(_ ids: Set<String>, to debtID: String) throws -> (db: JadeDB, linked: Int) {
        guard let debt = debts.first(where: { $0.id == debtID }) else { throw StoreWriteError.rowNotFound(debtID) }
        var linked = 0
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var debtsT = Self.table(o, "debts"), tx = Self.table(o, "transactions"), inc = Self.table(o, "incomes")
            guard let di = debtsT.firstIndex(where: { $0["id"] as? String == debtID }) else { return }
            var fresh = Set<String>()
            for i in tx.indices where ids.contains(tx[i]["id"] as? String ?? "") && tx[i]["debt_linked"] == nil && (tx[i]["amount"] as? Double ?? 0) != 0 {
                tx[i]["debt_linked"] = debtID; tx[i].removeValue(forKey: "debt_skip"); fresh.insert("t" + (tx[i]["id"] as? String ?? ""))
            }
            for i in inc.indices where ids.contains(inc[i]["id"] as? String ?? "") && inc[i]["debt_linked"] == nil {
                inc[i]["debt_linked"] = debtID; inc[i].removeValue(forKey: "debt_skip"); inc[i]["kind"] = CreditKind.debt.rawValue
                fresh.insert("i" + (inc[i]["id"] as? String ?? ""))
            }
            linked = fresh.count
            guard linked > 0 else { return }
            var bal = max(0, debtsT[di]["balance"] as? Double ?? 0), prin = max(0, debtsT[di]["principal"] as? Double ?? 0)
            var through = 0.0
            for s in Self.sides(tx, inc, debtID) {
                let row = s.table == "transactions" ? tx[s.i] : inc[s.i]
                let key = (s.table == "transactions" ? "t" : "i") + (row["id"] as? String ?? "")
                let opens = s.isIn != debt.isOwed          // owe: money in opens; owed: money out opens
                let isNew = fresh.contains(key)
                if isNew { if opens { bal += s.amt; prin += s.amt } else { bal = max(0, bal - s.amt) } }
                let moved: Bool
                if isNew {
                    if opens { through += s.amt; moved = true }
                    else if s.amt <= through + 0.005 { through = max(0, through - s.amt); moved = true }
                    else { moved = false }
                    if s.table == "transactions" { tx[s.i]["excluded"] = moved } else { inc[s.i]["excluded"] = moved }
                } else {
                    let was = row["excluded"] as? Bool == true
                    if opens { if was { through += s.amt } } else if was { through = max(0, through - s.amt) }
                }
            }
            debtsT[di]["balance"] = (bal * 100).rounded() / 100; debtsT[di]["principal"] = (prin * 100).rounded() / 100
            o["debts"] = debtsT; o["transactions"] = tx; o["incomes"] = inc
        })
        return (db, linked)
    }

    /// Takes these payments off whatever debt they fed and undoes what they did to its balance.
    /// `moved`: it was the user's own money moving (stays out of in and out); otherwise it counts.
    /// A sender link never claims them again.
    public func unlinkingRows(_ ids: Set<String>, moved: Bool) throws -> (db: JadeDB, unlinked: Int) {
        let byID = Dictionary(debts.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var n = 0
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var debtsT = Self.table(o, "debts"), tx = Self.table(o, "transactions"), inc = Self.table(o, "incomes")
            func undo(_ debtID: String, amt: Double, isIn: Bool) {
                guard let d = byID[debtID], let di = debtsT.firstIndex(where: { $0["id"] as? String == debtID }) else { return }
                let bal = debtsT[di]["balance"] as? Double ?? 0, prin = debtsT[di]["principal"] as? Double ?? 0
                if isIn != d.isOwed { debtsT[di]["balance"] = max(0, ((bal - amt) * 100).rounded() / 100); debtsT[di]["principal"] = max(0, ((prin - amt) * 100).rounded() / 100) }
                else { debtsT[di]["balance"] = ((bal + amt) * 100).rounded() / 100 }
            }
            for i in tx.indices where ids.contains(tx[i]["id"] as? String ?? "") {
                guard let d = tx[i]["debt_linked"] as? String else { continue }
                let a = tx[i]["amount"] as? Double ?? 0
                undo(d, amt: abs(a), isIn: a < 0)
                tx[i].removeValue(forKey: "debt_linked"); tx[i]["debt_skip"] = true; tx[i]["excluded"] = moved
                if tx[i]["kind"] as? String == CreditKind.debt.rawValue { tx[i].removeValue(forKey: "kind") }
                n += 1
            }
            for i in inc.indices where ids.contains(inc[i]["id"] as? String ?? "") {
                guard let d = inc[i]["debt_linked"] as? String else { continue }
                undo(d, amt: abs(inc[i]["amount"] as? Double ?? 0), isIn: true)
                inc[i].removeValue(forKey: "debt_linked"); inc[i]["debt_skip"] = true; inc[i]["excluded"] = moved
                inc[i]["kind"] = moved ? CreditKind.transfer.rawValue : CreditKind.income.rawValue
                n += 1
            }
            o["debts"] = debtsT; o["transactions"] = tx; o["incomes"] = inc
        })
        return (db, n)
    }
}
