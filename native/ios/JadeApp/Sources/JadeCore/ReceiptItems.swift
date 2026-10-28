import Foundation

/// B5 → G2 — a receipt's line items into the Smart Shop pantry. Ported from `handleReceiptFile`'s
/// `parse-receipt` call, `sanitizeReceiptItems`, `addReceiptItemsToPantry` and the tail of
/// `saveReceiptExpense` in web/app.html; checked against receipt_items_vectors.json
/// (`scratchpad/gen_receipt_items_vectors.mjs` runs the real JS).
///
/// What leaves the phone is the OCR text after `StatementImport.redact` (the web's `redactPII`,
/// same holder name), plus the currency code and the category keys — exactly the web's body.
/// The web asks before the form; natively it is offered AFTER the expense is saved and only on a
/// tap, so the expense never waits on the server and nothing is sent unasked.
///
/// Native fixes over the web, pinned in ReceiptItemsTests:
/// - a card mask that starts with asterisks ("**** **** **** 4821", how a till prints it) is
///   removed too; the web's `\b` cannot sit before `*`, so its last four were sent;
/// - the emoji is the first whole emoji, not the first two code points (which split 👨‍👩‍👧).
public enum ReceiptItems {
    public struct Item: Equatable, Sendable {
        public let name: String
        public let emoji: String
        public let price: Double
        public let freqDays: Int
        public let category: String
    }

    /// A masked card the shared redactor misses: asterisk or bullet groups ending in the last four.
    static let maskedCard = try! NSRegularExpression(pattern: #"(?:[*•]{2,}[ -]?){1,3}\d{4}(?!\d)"#)

    /// The text `parse-receipt` receives: the web's `redactPII(rawText, holder)`, then the masked
    /// card tail. The local parse and the pantry matcher keep reading the raw text on the phone.
    public static func sendable(_ raw: String, holder: String) -> String {
        let s = StatementImport.redact(raw, holder: holder).text
        return maskedCard.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "[CARD]")
    }

    /// The request body, field for field what the web sends (`currency` only when there is one).
    public static func body(raw: String, holder: String, currency: String?, categories: [String]) -> [String: Any] {
        var b: [String: Any] = ["text": sendable(raw, holder: holder), "categories": categories]
        if let currency { b["currency"] = currency }
        return b
    }

    /// `sanitizeReceiptItems`: never trust the model's shapes or ranges. Names cleaned and cut to
    /// 40, at least 2 long, no redaction placeholders, no repeats (any case); price 0…1000 else 0,
    /// to the cent; cadence 1…120 days (14 unreadable); an unknown category is groceries; 25 at most.
    public static func sanitize(_ v: JSONValue?, allowed: Set<String>) -> [Item] {
        guard case .array(let arr)? = v else { return [] }
        var seen = Set<String>(), out: [Item] = []
        for it in arr {
            guard case .object(let o) = it else { continue }
            let rawName: String
            switch o["name"] {
            case .string(let s)?: rawName = s
            case .number(let n)? where n != 0: rawName = n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
            case .bool(true)?: rawName = "true"
            default: rawName = ""
            }
            let name = String(rawName.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            guard name.count >= 2, name.range(of: #"\[[A-Z ]+\]"#, options: .regularExpression) == nil,
                  seen.insert(name.lowercased()).inserted else { continue }
            let em = (o["emoji"]?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var price = o["price"]?.parseFloat ?? 0
            if !(0...1000).contains(price) { price = 0 }
            price = (price * 100).rounded() / 100
            let freq = parseInt(o["freq_days"]) ?? 14
            let cat = o["category"]?.stringValue.flatMap { allowed.contains($0) ? $0 : nil } ?? "groceries"
            out.append(Item(name: name, emoji: em.isEmpty ? "🛒" : String(em.prefix(1)), price: price,
                            freqDays: max(1, min(120, freq)), category: cat))
            if out.count >= 25 { break }
        }
        return out
    }

    /// JS `parseInt` on a JSON value: a number truncates, a string reads its leading integer.
    static func parseInt(_ v: JSONValue?) -> Int? {
        switch v {
        case .number(let n)?: return n.isFinite && abs(n) < 1e15 ? Int(n) : nil
        case .string(let s)?:
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let r = t.range(of: #"^[+-]?\d+"#, options: .regularExpression) else { return nil }
            return Int(t[r].prefix(16))
        default: return nil
        }
    }

    /// The function's answer: the clamped items, a `.gate` denial, or a server error.
    public static func items(fromResponse data: Data, allowed: Set<String>) throws -> [Item] {
        struct Gate: Decodable { let gate: GateDenial }
        if let g = try? JSONDecoder().decode(Gate.self, from: data) { throw CloudError.gate(g.gate) }
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CloudError.decoding("The receipt reader sent back something unreadable")
        }
        if let e = o["error"] as? String { throw CloudError.server(e) }
        return sanitize(JSONValue(any: o["items"]), allowed: allowed)
    }

    public static func fetch(raw: String, holder: String, currency: String?, categories: [String], client: CloudClient, db: JadeDB? = nil) async throws -> [Item] {
        let b = body(raw: raw, holder: holder, currency: currency, categories: categories)
        let data = try await client.invoke("parse-receipt", body: b, masking: Mask(db: db, extra: [b["text"] as? String ?? ""]))
        return try items(fromResponse: data, allowed: Set(categories))
    }
}

extension JadeDB {
    /// `addReceiptItemsToPantry` + the learning that follows it: each picked item not already in
    /// the pantry (by name, any case) becomes a pantry item bought on `date`, then the receipt's
    /// text teaches those NEW items (`learnPantryFromReceipt`). Items already in the pantry learned
    /// from the same text when the expense was saved, so they are not counted twice.
    public func addingReceiptItems(_ items: [ReceiptItems.Item], receiptText: String, date: String) throws -> (db: JadeDB, added: [String]) {
        var known = Set(pantry.map { $0.name.lowercased().trimmingCharacters(in: .whitespaces) })
        var rows: [[String: Any]] = [], added: [String] = [], ids = Set<String>()
        for it in items where known.insert(it.name.lowercased()).inserted {
            let id = UUID().uuidString.lowercased()
            rows.append(["id": id, "emoji": it.emoji, "name": it.name, "price": it.price, "freq_days": it.freqDays,
                         "last_bought": date, "bought_log": [date], "created_at": Self.isoNow(Date())])
            added.append(it.name); ids.insert(id)
        }
        guard !rows.isEmpty else { return (self, []) }
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in o["pantry_items"] = Self.table(o, "pantry_items") + rows })
        return (try next.learningPantry(fromReceipt: receiptText, date: date, only: ids).db, added)
    }
}
