import Foundation

/// A pure editing layer over the plaintext store: no I/O, no Keychain — just the
/// same raw-JSON edit the web build's local shim does (`web/app.html:2786-2800`),
/// so a table `JadeDB` does not decode round-trips through a write unchanged.
public enum StoreWriteError: Error {
    case notAnObject
    case unknownTable(String)
    case rowNotFound(String)
}

public enum StoreWrite {
    /// Parses `plaintext` as a JSON object, hands the mutable dictionary to
    /// `edit`, then serializes it back. Key order is not semantic — the web side
    /// reads it with `JSON.parse` — but `.sortedKeys` keeps the bytes
    /// deterministic for anything that diffs them.
    public static func apply(to plaintext: Data, _ edit: (inout [String: Any]) throws -> Void) throws -> Data {
        guard var object = try JSONSerialization.jsonObject(with: plaintext) as? [String: Any] else {
            throw StoreWriteError.notAnObject
        }
        try edit(&object)
        return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}

extension JadeDB {
    /// Encodes a Codable row to the `[String: Any]` shape `JSONSerialization`
    /// deals in, by round-tripping through `JSONEncoder`. Never hand-build the
    /// dictionary — this is what keeps the CodingKeys (snake_case JSON names)
    /// as the single source of truth for a row's shape.
    static func asDict<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw StoreWriteError.notAnObject
        }
        return dict
    }

    /// `new Date().toISOString()`'s format: internet date-time with three
    /// fractional-second digits and a literal `Z`.
    static func isoNow(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static func table(_ object: [String: Any], _ key: String) -> [[String: Any]] {
        (object[key] as? [[String: Any]]) ?? []
    }

    // MARK: - Inserts

    /// Appends new transaction and income rows, mirroring the local shim's
    /// insert (`web/app.html:2786-2788`): each row gets a fresh lowercase UUID
    /// `id` and an ISO-8601 `created_at`, plus `user_id` when one is given.
    public func inserting(transactions: [NewTransaction], incomes: [NewIncome],
                           userID: String?, now: Date = Date()) throws -> JadeDB {
        let createdAt = Self.isoNow(now)
        func row<T: Encodable>(_ value: T) throws -> [String: Any] {
            var dict = try Self.asDict(value)
            dict["id"] = UUID().uuidString.lowercased()
            dict["created_at"] = createdAt
            if let userID { dict["user_id"] = userID }
            return dict
        }
        let newTx = try transactions.map(row)
        let newInc = try incomes.map(row)
        let edited = try StoreWrite.apply(to: plaintext) { object in
            object["transactions"] = Self.table(object, "transactions") + newTx
            object["incomes"] = Self.table(object, "incomes") + newInc
        }
        return try JadeDB(plaintext: edited)
    }

    // MARK: - Bank connections

    /// Upserts bank connection rows, mirroring the local shim's
    /// `.upsert(rows,{onConflict:'user_id,account_uid'})` as it behaves here:
    /// a row whose `account_uid` matches an existing one REPLACES that row's
    /// fields with the new row's fields while keeping the existing `id` and
    /// `created_at`; a row with no match, or no `account_uid` at all, is
    /// appended with a fresh `id`/`created_at`.
    /// `renewing`: the old consent session a Reconnect replaces. A returned account that matches no
    /// `account_uid` then takes over that session's row for the same bank and masked IBAN, so the
    /// id (and every transaction linked to it) stays and no second row appears (Security, 2026-11-24).
    public func upserting(bankConnections rows: [BankConnection], userID: String?, renewing: String? = nil,
                          now: Date = Date()) throws -> JadeDB {
        let createdAt = Self.isoNow(now)
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "bank_connections")
            for row in rows {
                var dict = try Self.asDict(row)
                if let userID { dict["user_id"] = userID }
                let accountUID = dict["account_uid"] as? String
                let renewed = renewing.flatMap { old -> Int? in
                    let same = { (r: [String: Any], k: String) in (r[k] as? String ?? "") == (dict[k] as? String ?? "") }
                    let mine = table.indices.filter { (table[$0]["session_id"] as? String) == old && same(table[$0], "bank_name") }
                    if let iban = dict["iban_masked"] as? String, !iban.isEmpty { return mine.first { same(table[$0], "iban_masked") } }
                    // a card or other IBAN-less account: name, currency and type, and only when exactly one row fits (Security, 2026-11-24)
                    let fit = mine.filter { (table[$0]["iban_masked"] as? String ?? "").isEmpty && same(table[$0], "account_name") && same(table[$0], "currency") && same(table[$0], "account_type") }
                    return fit.count == 1 ? fit[0] : nil
                }
                if let index = accountUID.flatMap({ uid in table.firstIndex(where: { ($0["account_uid"] as? String) == uid }) }) ?? renewed {
                    let existingID = table[index]["id"]
                    let existingCreatedAt = table[index]["created_at"]
                    for (key, value) in dict { table[index][key] = value }
                    if let existingID { table[index]["id"] = existingID }
                    if let existingCreatedAt { table[index]["created_at"] = existingCreatedAt }
                } else {
                    if dict["id"] == nil { dict["id"] = UUID().uuidString.lowercased() }
                    if dict["created_at"] == nil { dict["created_at"] = createdAt }
                    table.append(dict)
                }
            }
            object["bank_connections"] = table
        }
        return try JadeDB(plaintext: edited)
    }

    /// Sets `last_synced` on one bank connection. Throws `rowNotFound` when `id`
    /// is not present rather than silently doing nothing to a sync timestamp.
    public func settingLastSynced(connectionID id: String, to iso: String) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "bank_connections")
            guard let index = table.firstIndex(where: { ($0["id"] as? String) == id }) else {
                throw StoreWriteError.rowNotFound(id)
            }
            table[index]["last_synced"] = iso
            object["bank_connections"] = table
        }
        return try JadeDB(plaintext: edited)
    }

    /// Removes one bank connection. Throws `rowNotFound` when `id` is absent —
    /// disconnecting a connection that is not there is a bug, not a no-op.
    public func removingBankConnection(id: String) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            let table = Self.table(object, "bank_connections")
            guard table.contains(where: { ($0["id"] as? String) == id }) else {
                throw StoreWriteError.rowNotFound(id)
            }
            object["bank_connections"] = table.filter { ($0["id"] as? String) != id }
        }
        return try JadeDB(plaintext: edited)
    }

    // MARK: - Categorisation

    /// Sets `category` on every listed transaction id. Ids that do not exist are
    /// ignored, matching the shim's filtered update: a missing row is not an error.
    public func settingCategory(transactionIDs ids: [String], to category: String) throws -> JadeDB {
        let idSet = Set(ids)
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "transactions")
            for index in table.indices {
                if let rowID = table[index]["id"] as? String, idSet.contains(rowID) {
                    table[index]["category"] = category
                }
            }
            object["transactions"] = table
        }
        return try JadeDB(plaintext: edited)
    }

    // MARK: - Profile

    /// Merges the profile's encoded keys into the first `profiles` row, keeping
    /// unknown keys (`merchant_rules`, `id`, `user_id`, …) the app does not model
    /// yet. Appends a new row with a fresh `id`/`created_at` when there is none.
    public func settingProfile(_ profile: Profile) throws -> JadeDB {
        let edited = try StoreWrite.apply(to: plaintext) { object in
            var table = Self.table(object, "profiles")
            let dict = try Self.asDict(profile)
            if table.isEmpty {
                var row = dict
                row["id"] = UUID().uuidString.lowercased()
                row["created_at"] = Self.isoNow(Date())
                table.append(row)
            } else {
                for (key, value) in dict { table[0][key] = value }
            }
            object["profiles"] = table
        }
        return try JadeDB(plaintext: edited)
    }
}
