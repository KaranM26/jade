import Foundation

/// The decrypted store, as `web/app.html` writes it — `emptyDB()`'s shape.
///
/// Only the tables the Overview spine needs are decoded. The rest (pantry,
/// holdings, debts, watchlist, price targets…) are still in the bytes and will be
/// added as the screens that use them arrive; decoding them now would be
/// speculative structure with nothing reading it.
public struct JadeDB: Sendable {
    public let profiles: [Profile]
    public let transactions: [Transaction]
    public let incomes: [IncomeEntry]
    public let bankConnections: [BankConnection]
    public let customCategories: [CustomCategory]

    /// The exact bytes this DB was decoded from. Writes (`StoreWrite`) edit these
    /// bytes directly rather than re-deriving JSON from the nine tables JadeDB
    /// does not decode — that is what lets an unrelated table round-trip
    /// unchanged through a write this type has no model for.
    public let plaintext: Data

    /// Rows that could not be decoded, per table.
    ///
    /// They are skipped rather than fatal — one malformed row must not cost the
    /// user their whole import — but the count is carried out to the UI and shown.
    /// Silently dropping rows from a financial total is the failure mode this
    /// field exists to make impossible.
    public let skipped: [String: Int]

    public var profile: Profile? { profiles.first }

    /// Every category key a total should sum over: the built-ins plus whatever
    /// the user invented. Missing the second half is how a custom category's
    /// spend quietly vanishes from the budget — `getAllCats()` in the JS is the
    /// same concatenation.
    public var categoryKeys: [String] {
        var seen = Set<String>()   // a legacy custom "cash" must not be summed twice
        // the legacy keys (gambling, gaming) always count, so old rows and receipt lines never vanish from a total
        return (Categories.counted + customCategories.map(\.key)).filter { seen.insert($0).inserted }
    }
    /// What a category picker offers: everything counted except the legacy keys, which left the standard set.
    public var pickerKeys: [String] { categoryKeys.filter { !Categories.legacy.contains($0) } }
}

public struct CustomCategory: Codable, Sendable, Equatable {
    public var id: String?
    public var key: String
    public var label: String
    public var keywords: [String]?
    /// C7: the user's emoji and one of `CustomCategories.palette` (nil draws grey).
    public var emoji: String?
    public var color: String?
    public init(key: String, label: String, keywords: [String]? = nil, emoji: String? = nil, color: String? = nil, id: String? = nil) {
        self.key = key; self.label = label; self.keywords = keywords; self.emoji = emoji; self.color = color; self.id = id
    }
}

extension JadeDB {
    /// Decodes the plaintext `JadeStore.open()` returns.
    public init(plaintext: Data) throws {
        let raw = try JSONDecoder().decode(Raw.self, from: plaintext)
        self.profiles = raw.profiles?.compactMap(\.value) ?? []
        self.transactions = raw.transactions?.compactMap(\.value) ?? []
        self.incomes = raw.incomes?.compactMap(\.value) ?? []
        self.bankConnections = raw.bank_connections?.compactMap(\.value) ?? []
        self.customCategories = raw.custom_categories?.compactMap(\.value) ?? []
        self.skipped = [
            "profiles": (raw.profiles?.count ?? 0) - profiles.count,
            "transactions": (raw.transactions?.count ?? 0) - transactions.count,
            "incomes": (raw.incomes?.count ?? 0) - incomes.count,
            "bank_connections": (raw.bank_connections?.count ?? 0) - bankConnections.count,
            "custom_categories": (raw.custom_categories?.count ?? 0) - customCategories.count,
        ].filter { $0.value > 0 }
        self.plaintext = plaintext
    }

    /// The shape `emptyDB()` writes in `web/app.html` — all fifteen tables
    /// (plus native's `receipt_lines`) present as empty arrays, decoding to a JadeDB with no profile.
    public static func empty() -> JadeDB {
        let json = """
        {"profiles":[],"transactions":[],"incomes":[],"pantry_items":[],"custom_categories":[],\
        "holdings":[],"bank_connections":[],"subscription_overrides":[],"watchlist":[],"debts":[],\
        "upcoming":[],"pf_reviews":[],"cycle_history":[],"price_targets":[],"reconcile_declined":[],"receipt_lines":[]}
        """
        // A hand-written literal that must decode — a failure here is a bug in this file, not runtime input.
        return try! JadeDB(plaintext: Data(json.utf8))
    }

    struct Raw: Decodable {
        let profiles: [Failable<Profile>]?
        let transactions: [Failable<Transaction>]?
        let incomes: [Failable<IncomeEntry>]?
        let bank_connections: [Failable<BankConnection>]?
        let custom_categories: [Failable<CustomCategory>]?
    }

    /// Decodes an element, or records it as unreadable — without taking the whole
    /// array down with it.
    struct Failable<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
}
