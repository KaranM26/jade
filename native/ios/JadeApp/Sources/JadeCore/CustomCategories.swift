import Foundation

/// C7 — the user's own categories: create, colour, rename, delete. Ported from
/// `newCatKey`, `colDist`, `liveCatColors`, `nextCatColor`, `dedupeCatColors`,
/// `saveCategory` and `deleteCategory` in web/app.html, checked against
/// `custom_cat_vectors.json`.
///
/// A custom category's label is the user's own words: never translated, never
/// "tidied". Its key is minted once and never changes, so a rename moves nothing.
public enum CustomCategories {
    /// The eight family slots the picker offers — the built-in hues, so a category the
    /// user invents cannot land outside the chart system.
    public static let palette = ["#01785B", "#C5953B", "#9862A4", "#749742", "#3275B4", "#BB6546", "#35AFC9", "#C66B89"]
    /// What a custom category without a colour draws in (`getAllCats`'s fallback).
    public static let fallbackColor = "#8A917D"

    /// The built-in colours, as `CATS` holds them (light).
    static let builtInColors = ["eating_out": "#BB6546", "groceries": "#749742", "subscriptions": "#9862A4", "shopping": "#C66B89",
                                "travel": "#01785B", "fitness": "#3275B4", "gambling": "#C5953B", "gaming": "#35AFC9",
                                "gifting": "#8F5F7E", "other": "#8494A8"]
    /// The order colours are measured in: the web's CATS first (the vectors pin it), then native's own keys.
    static let colorOrder: [String] = {
        let web = ["eating_out", "groceries", "subscriptions", "shopping", "travel", "fitness", "gambling", "gaming", "gifting", "other"]
        return web + Categories.counted.filter { !web.contains($0) }
    }()

    /// Weighted-RGB distance (`colDist`): enough to keep two slices from reading as one wedge.
    public static func distance(_ a: String, _ b: String) -> Double {
        func rgb(_ h: String) -> (Double, Double, Double) {
            let v = Int(h.dropFirst(), radix: 16) ?? 0
            return (Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255))
        }
        let (r1, g1, b1) = rgb(a), (r2, g2, b2) = rgb(b), rm = (r1 + r2) / 2
        return ((2 + rm / 256) * pow(r1 - r2, 2) + 4 * pow(g1 - g2, 2) + (2 + (255 - rm) / 256) * pow(b1 - b2, 2)).squareRoot()
    }

    static func isHex(_ s: String) -> Bool { s.range(of: "^#[0-9A-F]{6}$", options: .regularExpression) != nil }

    /// The colours that can actually sit side by side: every custom category, plus the
    /// built-ins that carry spend (`liveCatColors`).
    public static func liveColors(_ db: JadeDB, skipKey: String? = nil) -> [String] {
        let live = Set(db.transactions.map(\.category)), custom = Set(db.customCategories.map(\.key))
        let all = colorOrder.map { ($0, builtInColors[$0] ?? "") } + db.customCategories.map { ($0.key, $0.color ?? fallbackColor) }
        return all.filter { $0.0 != skipKey && (custom.contains($0.0) || live.contains($0.0)) }
            .map { $0.1.uppercased() }.filter(isHex)
    }

    /// The slot furthest from everything already on screen (`nextCatColor`).
    public static func nextColor(_ db: JadeDB, skipKey: String? = nil) -> String {
        nextColor(used: liveColors(db, skipKey: skipKey))
    }
    static func nextColor(used: [String]) -> String {
        guard !used.isEmpty else { return palette[0] }
        var best = palette[0], bestD = -1.0
        for c in palette {
            let d = used.map { distance(c, $0) }.min()!
            if d > bestD { bestD = d; best = c }
        }
        return best
    }

    /// A stable, unique key (`newCatKey`): never a built-in's (that would shadow its
    /// translated label), never another custom one's.
    public static func newKey(_ label: String, taken: [String], random: () -> String = randomSuffix) -> String {
        let lower = label.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        var base = lower.replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .replacingOccurrences(of: "^_+|_+$", with: "", options: .regularExpression)
        if base.isEmpty { base = "cat_" + random() }
        let set = Set(taken)
        guard set.contains(base) else { return base }
        var i = 2
        while set.contains("\(base)_\(i)") { i += 1 }
        return "\(base)_\(i)"
    }
    public static func randomSuffix() -> String {
        String((0..<4).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! })
    }

    /// One-off repair (`dedupeCatColors`): the FIRST category to claim a colour keeps it —
    /// a colour is an identity the user has learned — and only later duplicates move.
    /// Returns the moves, in order; the caller writes them.
    public static func dedupe(_ db: JadeDB) -> [(key: String, color: String)] {
        let custom = Set(db.customCategories.map(\.key))
        var seen = Set(colorOrder.filter { k in !custom.contains(k) && db.transactions.contains { $0.category == k } }
            .compactMap { builtInColors[$0]?.uppercased() })
        var cats = db.customCategories, moves: [(key: String, color: String)] = []
        for i in cats.indices {
            let col = (cats[i].color ?? "").uppercased()
            if isHex(col) && !seen.contains(col) { seen.insert(col); continue }
            // as the web: measured with this category skipped, and earlier moves already applied
            let live = Set(db.transactions.map(\.category))
            let used = (colorOrder.map { ($0, builtInColors[$0] ?? "") } + cats.map { ($0.key, $0.color ?? fallbackColor) })
                .filter { $0.0 != cats[i].key && (custom.contains($0.0) || live.contains($0.0)) }
                .map { $0.1.uppercased() }.filter(isHex)
            let next = nextColor(used: used)
            cats[i].color = next; seen.insert(next.uppercased())
            moves.append((cats[i].key, next))
        }
        return moves
    }

    /// The form's fields, cleaned as `saveCategory` cleans them. Nil when there is no name.
    public struct Draft: Equatable, Sendable {
        public var label: String
        public var emoji: String
        public var color: String
        public var keywords: [String]

        public init?(label: String, emoji: String, color: String, keywords: String) {
            let l = label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !l.isEmpty else { return nil }
            self.label = String(l.prefix(40))   // native cap: it is drawn in chart legends
            let e = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
            self.emoji = e.isEmpty ? "🏷️" : String(e.prefix(1))   // one grapheme, however many scalars
            self.color = isHex(color.uppercased()) ? color : fallbackColor
            self.keywords = Array(keywords.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .filter { !$0.isEmpty }.prefix(20))
        }
    }
}

extension JadeDB {
    /// Adds a category; returns the store and the new key.
    public func addingCategory(_ d: CustomCategories.Draft) throws -> (db: JadeDB, key: String) {
        let key = CustomCategories.newKey(d.label, taken: categoryKeys)
        let edited = try StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "custom_categories")
            var row: [String: Any] = ["id": UUID().uuidString.lowercased(), "key": key, "label": d.label, "emoji": d.emoji,
                                      "color": d.color, "keywords": d.keywords, "created_at": ISO8601DateFormatter().string(from: Date())]
            if let uid = Self.table(o, "profiles").first?["user_id"] { row["user_id"] = uid }
            t.append(row); o["custom_categories"] = t
        }
        return (try JadeDB(plaintext: edited), key)
    }

    /// Renames/recolours by KEY (the key never changes, so nothing else moves).
    public func updatingCategory(key: String, _ d: CustomCategories.Draft) throws -> JadeDB {
        try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "custom_categories")
            for i in t.indices where t[i]["key"] as? String == key {
                t[i]["label"] = d.label; t[i]["emoji"] = d.emoji; t[i]["color"] = d.color; t[i]["keywords"] = d.keywords
            }
            o["custom_categories"] = t
        })
    }

    /// Deletes a category. Its transactions move to "other" (the web does this), and —
    /// natively — every merchant rule pointing at it goes too, or the next import would
    /// file those merchants under a key that no longer exists.
    public func deletingCategory(key: String) throws -> JadeDB {
        guard !Categories.builtIn.contains(key) else { return self }
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["custom_categories"] = Self.table(o, "custom_categories").filter { $0["key"] as? String != key }
            var tx = Self.table(o, "transactions")
            for i in tx.indices where tx[i]["category"] as? String == key { tx[i]["category"] = "other" }
            o["transactions"] = tx
            // a split receipt's lines too: moving one later re-plans from its category (X7, 2026-11-24)
            if o["receipt_lines"] != nil {
                var lines = Self.table(o, "receipt_lines")
                for i in lines.indices where lines[i]["category"] as? String == key { lines[i]["category"] = "other" }
                o["receipt_lines"] = lines
            }
            var p = Self.table(o, "profiles")
            if !p.isEmpty, var rules = p[0]["merchant_rules"] as? [String: Any] {
                rules = rules.filter { $0.value as? String != key }
                p[0]["merchant_rules"] = rules; o["profiles"] = p
            }
        })
    }

    /// Applies `CustomCategories.dedupe`'s moves.
    public func dedupingCategoryColors() throws -> JadeDB {
        let moves = CustomCategories.dedupe(self)
        guard !moves.isEmpty else { return self }
        let to = Dictionary(moves.map { ($0.key, $0.color) }, uniquingKeysWith: { a, _ in a })
        return try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "custom_categories")
            for i in t.indices { if let k = t[i]["key"] as? String, let c = to[k] { t[i]["color"] = c } }
            o["custom_categories"] = t
        })
    }
}

/// The user's categories as the rest of the app sees them, by key: every
/// `Categories.label` and every chart colour reads through this. Refreshed whenever
/// the store is read or written (DeviceStore), so a rename shows everywhere at once.
public enum CategoryRegistry {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var byKey: [String: CustomCategory] = [:]

    public static func register(_ cats: [CustomCategory]) {
        lock.lock(); defer { lock.unlock() }
        byKey = Dictionary(cats.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }
    public static func custom(_ key: String) -> CustomCategory? {
        lock.lock(); defer { lock.unlock() }
        return byKey[key]
    }
}
