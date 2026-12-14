import Foundation

/// B5/B6 (D-founder-33, 2026-12-14): one payment, edited or deleted on its own.
/// Category for "just this one" is `settingCategory(transactionIDs:)`; moved / counted for one row is
/// `settingExcluded(rows:)`. This file adds delete, its undo, and the record that keeps a deleted
/// payment from coming back on the next bank sync or statement re-import.
public struct RemovedPayment: @unchecked Sendable {
    /// The stored row exactly as it was, and where it sat.
    let row: [String: Any]
    let index: Int
    public let id: String
}

extension JadeDB {
    /// A row that may be deleted: not part of a scanned purchase (that has its own sheet), not feeding a
    /// debt (its balance would go wrong), not counted once with a receipt (unlink first).
    public static func canDelete(_ t: Transaction) -> Bool { t.receiptID == nil && t.debtLinked == nil && t.settledBy == nil }

    /// Takes one payment out and remembers it. Throws when the row is missing or may not be deleted.
    public func deletingPayment(id: String) throws -> (db: JadeDB, removed: RemovedPayment) {
        guard let t = transactions.first(where: { $0.id == id }) else { throw StoreWriteError.rowNotFound(id) }
        guard Self.canDelete(t) else { throw StoreWriteError.rowNotFound(id) }
        var removed: RemovedPayment?
        let db = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions")
            guard let i = tx.firstIndex(where: { $0["id"] as? String == id }) else { return }
            removed = RemovedPayment(row: tx[i], index: i, id: id)
            tx.remove(at: i); o["transactions"] = tx
            var gone = Self.table(o, "deleted_payments")
            var mark: [String: Any] = ["id": id, "date": t.date, "amount": t.amount, "merchant": t.merchant]
            if let e = t.externalID { mark["external_id"] = e }
            gone.append(mark); o["deleted_payments"] = gone
        })
        guard let removed else { throw StoreWriteError.rowNotFound(id) }
        return (db, removed)
    }

    /// "Just this one" moved / counted: this row only, no merchant rule learned or cleared. A row counted once with a
    /// receipt, or money in that a debt owns, is left alone (returns the store unchanged).
    public func settingPaymentExcluded(id: String, _ on: Bool) throws -> JadeDB {
        guard let t = transactions.first(where: { $0.id == id }), t.settledBy == nil, t.receiptID == nil,
              !(t.debtLinked != nil && t.amount < 0) else { return self }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions")
            for i in tx.indices where tx[i]["id"] as? String == id { tx[i]["excluded"] = on }
            o["transactions"] = tx
        })
    }

    /// Undo: the row back where it was, and its record gone.
    public func restoringPayment(_ r: RemovedPayment) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions")
            if !tx.contains(where: { $0["id"] as? String == r.id }) { tx.insert(r.row, at: min(r.index, tx.count)) }
            o["transactions"] = tx
            o["deleted_payments"] = Self.table(o, "deleted_payments").filter { $0["id"] as? String != r.id }
        })
    }

    /// What imports must not bring back: bank ids, and one-for-one repeat keys (`Classifier.dupKey`,
    /// "in|" in front for money back, the way `StatementImport.preview` keys credits).
    public var deletedPayments: (externalIDs: Set<String>, keys: [String], statementKeys: [String]) {
        guard let o = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else { return ([], [], []) }
        var ext = Set<String>(), keys: [String] = [], st: [String] = []
        for d in Self.table(o, "deleted_payments") {
            if let e = d["external_id"] as? String { ext.insert(e) }
            let a = (d["amount"] as? Double) ?? (d["amount"] as? NSNumber)?.doubleValue ?? 0
            let k = Classifier.dupKey(date: d["date"] as? String ?? "", amount: a, merchant: d["merchant"] as? String ?? "")
            keys.append(k); st.append(a < 0 ? "in|" + k : k)
        }
        return (ext, keys, st)
    }
}
