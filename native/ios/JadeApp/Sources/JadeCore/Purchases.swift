import Foundation

/// Flow 12 — a scanned receipt as ONE purchase: one `transactions` row per category (all sharing `receipt_id`, each
/// carrying that category's share, so every consumer that sums by `row.category` stays right without a change) plus the
/// receipt's lines in `receipt_lines`. This file is the storage and the lists' view of it; the reading is `ReceiptLines`.
///
/// To the bank a purchase is ONE receipt (`Reconcile.receipts(in:)`: total = the sum of its rows), and a bank row it absorbs
/// carries `settled_by` = the `receipt_id`, so moving a line (which can delete a row) never breaks the link.

/// A line of a saved receipt. `id` is the row id; `receiptID` ties it to its transactions rows.
public struct ReceiptLine: Codable, Sendable, Equatable {
    public var id: String
    public var receiptID: String
    public var name: String
    public var amount: Double
    public var category: String
    public var qty: Double?
    enum CodingKeys: String, CodingKey { case id, name, amount, category, qty, receiptID = "receipt_id" }
    public init(id: String, receiptID: String, name: String, amount: Double, category: String, qty: Double? = nil) {
        self.id = id; self.receiptID = receiptID; self.name = name; self.amount = amount; self.category = category; self.qty = qty
    }
}

/// One purchase, as the lists and the purchase sheet see it.
public struct Purchase: Equatable, Sendable, Identifiable {
    public let receiptID: String
    public let rows: [Transaction]            // one per category, in store order
    public let lines: [ReceiptLine]
    public var id: String { receiptID }
    public var total: Double { Double(rows.reduce(0) { $0 + ReceiptLines.cents($1.amount) }) / 100 }
    public var date: String { rows.first?.date ?? "" }
    public var merchant: String { rows.first?.merchant ?? "" }
    public var excluded: Bool { rows.allSatisfy { $0.excluded == true } }
    /// Category shares, biggest first.
    public var shares: [(category: String, amount: Double)] {
        rows.map { (category: $0.category, amount: $0.amount) }.sorted { $0.amount > $1.amount }
    }
}

/// A list row: a plain transaction, or a whole purchase standing for its rows.
public struct PurchaseRow: Equatable, Sendable {
    /// The transaction to show. For a split purchase: the first row, its `amount` the purchase total and its
    /// `category` the biggest share.
    public let tx: Transaction
    /// How many categories the purchase spans; 1 for an ordinary row.
    public let parts: Int
}

/// What undoes a purchase edit: the raw rows and lines of one `receipt_id`, exactly as they were.
public struct PurchaseSnapshot {
    public let receiptID: String
    let rows: [[String: Any]]
    let lines: [[String: Any]]
}

/// What undoes a by-hand pantry add: the pantry rows as they were.
public struct PantrySnapshot { let rows: [[String: Any]] }

public enum Purchases {
    /// One list row per purchase (`receipt_id`), in the order its first row appears; every other row as it is.
    public static func collapse(_ rows: [Transaction]) -> [PurchaseRow] {
        var by: [String: [Transaction]] = [:]
        for t in rows { if let r = t.receiptID { by[r, default: []].append(t) } }
        var seen = Set<String>(), out: [PurchaseRow] = []
        for t in rows {
            guard let r = t.receiptID, let g = by[r] else { out.append(PurchaseRow(tx: t, parts: 1)); continue }
            guard seen.insert(r).inserted else { continue }
            var head = t
            head.amount = Double(g.reduce(0) { $0 + ReceiptLines.cents($1.amount) }) / 100
            head.category = g.max { $0.amount < $1.amount }?.category ?? t.category
            head.excluded = g.allSatisfy { $0.excluded == true } ? true : nil
            out.append(PurchaseRow(tx: head, parts: g.count))
        }
        return out
    }

    /// Visits: a split receipt is one visit however many rows it has.
    public static func visitKey(_ t: Transaction) -> String { t.receiptID.map { "receipt:" + $0 } ?? t.id }
}

extension JadeDB {
    public var receiptLines: [ReceiptLine] {
        struct Raw: Decodable { let receipt_lines: [Failable<ReceiptLine>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.receipt_lines?.compactMap(\.value) ?? []
    }

    public func purchase(_ receiptID: String) -> Purchase? {
        let rows = transactions.filter { $0.receiptID == receiptID }
        return rows.isEmpty ? nil : Purchase(receiptID: receiptID, rows: rows, lines: receiptLines.filter { $0.receiptID == receiptID })
    }

    /// The receipt-level duplicate check: the same date + TOTAL + merchant already saved, as a plain row (`Reconcile.isDuplicate`)
    /// or as a purchase whose rows add up to it.
    public func isDuplicateReceipt(date: String, total: Double, merchant: String) -> Bool {
        if Reconcile.isDuplicate(in: self, date: date, amount: total, merchant: merchant) { return true }
        let k = Classifier.dupKey(date: date, amount: total, merchant: merchant)
        return Purchases.collapse(transactions).contains { $0.parts > 1 && Classifier.dupKey(date: $0.tx.date, amount: $0.tx.amount, merchant: $0.tx.merchant) == k }
    }

    // MARK: save

    /// Saves a read receipt as one purchase, in ONE store write: a row per category group (same date, merchant, source
    /// "ocr", currency; `amount` = the group's share; `receipt_id` = `receiptID`) plus every line. A one-group receipt
    /// writes one row WITH its receipt_id and lines, so the purchase sheet can still show them.
    public func savingPurchase(date: String, merchant: String, currency: String?, plan: ReceiptLines.Plan,
                               receiptID: String = UUID().uuidString.lowercased(), now: Date = Date()) throws -> JadeDB {
        let createdAt = Self.isoNow(now)
        let rows = try plan.groups.map { g -> [String: Any] in
            var d = try Self.asDict(NewTransaction(date: date, merchant: merchant, amount: g.amount, category: g.category,
                                                   source: "ocr", currency: currency, receiptID: receiptID))
            d["id"] = UUID().uuidString.lowercased(); d["created_at"] = createdAt
            return d
        }
        let lines = try plan.lines.map { l -> [String: Any] in
            var d = try Self.asDict(ReceiptLine(id: UUID().uuidString.lowercased(), receiptID: receiptID, name: l.name,
                                                amount: l.amount, category: l.category ?? plan.groups[0].category, qty: l.qty))
            d["created_at"] = createdAt
            return d
        }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["transactions"] = Self.table(o, "transactions") + rows
            o["receipt_lines"] = Self.table(o, "receipt_lines") + lines
        })
    }

    /// Step 8: with Smart Shop on (the module enabled), a saved receipt's food and household lines go to the pantry through
    /// `addingReceiptItems` (bought on the receipt's date; a known item learns, a new one is added). Off: nothing is written.
    public func addingPantry(from lines: [ReceiptLines.Line], receiptText: String, date: String) throws -> (db: JadeDB, added: [String]) {
        guard enabledModules.contains("shop") else { return (self, []) }
        let items = ReceiptLines.pantryItems(lines)
        return items.isEmpty ? (self, []) : try addingReceiptItems(items, receiptText: receiptText, date: date)
    }

    // MARK: pantry by hand

    /// Is a pantry item called this already there (any case)?
    public func pantryHas(_ name: String) -> Bool {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        return pantry.contains { $0.name.lowercased().trimmingCharacters(in: .whitespaces) == n }
    }

    /// The purchase sheet's "Add to pantry" on one line (any category — the wine too): a new pantry item bought on the
    /// receipt's day at the line's price, 14-day cadence until it learns; a name the pantry already has gets the purchase
    /// logged instead, so the cadence learns. nil: no such line, or money back (a discount, a Pfand return).
    public func addingToPantry(line lineID: String) throws -> (db: JadeDB, isNew: Bool)? {
        guard let l = receiptLines.first(where: { $0.id == lineID }), l.amount > 0, let p = purchase(l.receiptID) else { return nil }
        let name = String(l.name.trimmingCharacters(in: .whitespaces).prefix(40))
        if let it = pantry.first(where: { $0.name.lowercased().trimmingCharacters(in: .whitespaces) == name.lowercased() }) {
            return (try loggingPantryBought(id: it.id, on: p.date, price: l.amount), false)
        }
        return (try addingPantryItem(emoji: "", name: name, price: l.amount, freqDays: 14, lastBought: p.date).db, true)
    }

    /// The pantry exactly as it is, for Undo.
    public var pantrySnapshot: PantrySnapshot { PantrySnapshot(rows: Self.table(rawObject, "pantry_items")) }
    public func restoring(pantry s: PantrySnapshot) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["pantry_items"] = s.rows })
    }

    // MARK: edit

    public func snapshot(ofPurchase id: String) -> PurchaseSnapshot {
        let o = rawObject
        return PurchaseSnapshot(receiptID: id, rows: Self.table(o, "transactions").filter { $0["receipt_id"] as? String == id },
                                lines: Self.table(o, "receipt_lines").filter { $0["receipt_id"] as? String == id })
    }

    /// Puts a purchase's rows and lines back exactly as the snapshot held them (Undo for a move or a delete).
    public func restoring(purchase s: PurchaseSnapshot) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["transactions"] = Self.table(o, "transactions").filter { $0["receipt_id"] as? String != s.receiptID } + s.rows
            o["receipt_lines"] = Self.table(o, "receipt_lines").filter { $0["receipt_id"] as? String != s.receiptID } + s.lines
        })
    }

    /// "Delete purchase": every row and every line of the receipt. A bank row the receipt had absorbed is released by the
    /// orphan clean-up in `applyingReconciliation`.
    public func deleting(purchase id: String) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["transactions"] = Self.table(o, "transactions").filter { $0["receipt_id"] as? String != id }
            o["receipt_lines"] = Self.table(o, "receipt_lines").filter { $0["receipt_id"] as? String != id }
        }).applyingReconciliation()
    }

    /// Moves one line to another category and rewrites that receipt's category rows to match — in one write. The purchase
    /// still totals what it did: the groups are planned again from the lines, against the current total.
    public func moving(line lineID: String, to category: String) throws -> JadeDB {
        guard let line = receiptLines.first(where: { $0.id == lineID }), line.category != category,
              let p = purchase(line.receiptID) else { return self }
        let main = p.shares.first?.category ?? category
        let lines = p.lines.map { l in ReceiptLines.Line(name: l.name, amount: l.amount, qty: l.qty, category: l.id == lineID ? category : l.category) }
        let plan = ReceiptLines.plan(lines, total: p.total, main: main)
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var tx = Self.table(o, "transactions")
            let mine = tx.indices.filter { tx[$0]["receipt_id"] as? String == p.receiptID }
            var keep: [Int] = []
            for g in plan.groups {
                if let i = mine.first(where: { tx[$0]["category"] as? String == g.category && !keep.contains($0) }) { tx[i]["amount"] = g.amount; keep.append(i) }
                else if let first = mine.first {
                    var d = tx[first]; d["id"] = UUID().uuidString.lowercased(); d["category"] = g.category; d["amount"] = g.amount
                    d["settled_by"] = nil; d["external_id"] = nil
                    tx.append(d); keep.append(tx.count - 1)
                }
            }
            let drop = Set(mine).subtracting(keep)
            o["transactions"] = tx.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
            var rows = Self.table(o, "receipt_lines")
            let ids = Dictionary(uniqueKeysWithValues: zip(p.lines.map(\.id), plan.lines.map { $0.category ?? category }))
            for i in rows.indices { if let id = rows[i]["id"] as? String, let c = ids[id] { rows[i]["category"] = c } }
            o["receipt_lines"] = rows
        })
    }
}
