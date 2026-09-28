import Testing
import Foundation
@testable import JadeCore
import JadeStore

// StoreWrite edits the plaintext directly, so the nine tables JadeDB does not
// decode (pantry_items, holdings, subscription_overrides, watchlist, debts,
// upcoming, pf_reviews, cycle_history, price_targets) have to round-trip
// unchanged through every write here. That is the property most of these
// tests are actually checking — the visible-table assertions are secondary.

struct StoreWriteTests {

    static func fixturePlaintext() throws -> Data {
        try DeviceStore.decode(portableFile: try ImportPipelineTests.portableFileBytes(),
                                passphrase: ImportPipelineTests.fixture.portable.passphrase).plaintext
    }

    static func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static let allTableKeys = [
        "profiles", "transactions", "incomes", "pantry_items", "custom_categories",
        "holdings", "bank_connections", "subscription_overrides", "watchlist",
        "debts", "upcoming", "pf_reviews", "cycle_history", "price_targets",
    ]

    // ── untouched tables ──────────────────────────────────────────────────

    @Test("every table but the one written to survives an insert unchanged")
    func untouchedTablesSurvive() throws {
        let before = try Self.fixturePlaintext()
        let beforeObj = try Self.object(before)
        let db = try JadeDB(plaintext: before)
        let after = try db.inserting(
            transactions: [NewTransaction(date: "2026-09-01", merchant: "Test", amount: -5, category: "other")],
            incomes: [], userID: "u1")
        let afterObj = try Self.object(after.plaintext)
        for key in beforeObj.keys where key != "transactions" {
            let b = try #require(beforeObj[key])
            let a = try #require(afterObj[key])
            #expect((b as AnyObject).isEqual(a as AnyObject), "table '\(key)' changed but was never written to")
        }
    }

    // ── insert shape ─────────────────────────────────────────────────────

    @Test("an inserted transaction gets a fresh id, created_at, user_id and keeps its fields")
    func insertShape() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let before = db.transactions.count
        let after = try db.inserting(
            transactions: [NewTransaction(date: "2026-09-01", merchant: "Test Merchant", amount: -42.5,
                                          category: "other", externalID: "ext-1")],
            incomes: [], userID: "u1")
        #expect(after.transactions.count == before + 1)
        let obj = try Self.object(after.plaintext)
        let rows = try #require(obj["transactions"] as? [[String: Any]])
        let row = try #require(rows.last)
        let id = try #require(row["id"] as? String)
        #expect(id.count == 36)
        #expect(id == id.lowercased())
        let createdAt = try #require(row["created_at"] as? String)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        #expect(formatter.date(from: createdAt) != nil, "created_at must parse back as a Date")
        #expect(row["user_id"] as? String == "u1")
        #expect(row["source"] as? String == "bank")
        #expect(row["external_id"] as? String == "ext-1")
        #expect(row["amount"] as? Double == -42.5)
    }

    // ── upsert on account_uid ────────────────────────────────────────────

    @Test("upserting a matching account_uid updates in place and keeps the existing id")
    func upsertMatches() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let before = db.bankConnections.count
        let existing = try #require(db.bankConnections.first { $0.accountUID == "acct-1" })
        let existingID = try #require(existing.id)
        let updated = try db.upserting(
            bankConnections: [BankConnection(bankName: "New Bank Name", lastSynced: nil, accountUID: "acct-1")],
            userID: nil)
        #expect(updated.bankConnections.count == before)
        let row = try #require(updated.bankConnections.first { $0.accountUID == "acct-1" })
        #expect(row.bankName == "New Bank Name")
        #expect(row.id == existingID)
    }

    @Test("upserting a new account_uid appends a row")
    func upsertAppendsOnNoMatch() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let before = db.bankConnections.count
        let updated = try db.upserting(
            bankConnections: [BankConnection(bankName: "Brand New Bank", lastSynced: nil, accountUID: "acct-new")],
            userID: "u1")
        #expect(updated.bankConnections.count == before + 1)
        let row = try #require(updated.bankConnections.first { $0.accountUID == "acct-new" })
        #expect(row.id != nil)
    }

    // ── settingLastSynced ────────────────────────────────────────────────

    @Test("settingLastSynced touches only that field on the matching connection")
    func settingLastSyncedUpdatesOnlyThatField() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let existing = try #require(db.bankConnections.first)
        let id = try #require(existing.id)
        let updated = try db.settingLastSynced(connectionID: id, to: "2026-09-11T00:00:00.000Z")
        let row = try #require(updated.bankConnections.first { $0.id == id })
        #expect(row.lastSynced == "2026-09-11T00:00:00.000Z")
        #expect(row.bankName == existing.bankName)
        #expect(row.validUntil == existing.validUntil)
    }

    @Test("settingLastSynced on an unknown id throws rowNotFound")
    func settingLastSyncedUnknownIDThrows() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        #expect(throws: StoreWriteError.self) {
            _ = try db.settingLastSynced(connectionID: "does-not-exist", to: "2026-09-11T00:00:00.000Z")
        }
    }

    // ── settingCategory ──────────────────────────────────────────────────

    @Test("settingCategory changes only the listed transaction ids")
    func settingCategoryChangesOnlyListed() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let target = try #require(db.transactions.first { $0.id == "t1" })
        let untouched = try #require(db.transactions.first { $0.id == "t2" })
        let updated = try db.settingCategory(transactionIDs: ["t1"], to: "groceries")
        #expect(updated.transactions.first { $0.id == "t1" }?.category == "groceries")
        #expect(updated.transactions.first { $0.id == "t2" }?.category == untouched.category)
        #expect(target.category != "groceries", "sanity: the fixture row did not already have this category")
    }

    // ── empty() and settingProfile ───────────────────────────────────────

    @Test("empty() has all fourteen tables and no profile")
    func emptyHasFourteenTables() throws {
        let db = JadeDB.empty()
        #expect(db.profile == nil)
        let obj = try Self.object(db.plaintext)
        for key in Self.allTableKeys {
            let arr = try #require(obj[key] as? [Any], "missing table '\(key)'")
            #expect(arr.isEmpty)
        }
    }

    @Test("settingProfile on an empty store creates the first profile row")
    func settingProfileOnEmptyCreatesRow() throws {
        let db = JadeDB.empty()
        let updated = try db.settingProfile(Profile(income: 3000, investGoal: 200, cycleDay: 1))
        let profile = try #require(updated.profile)
        #expect(profile.income == 3000)
        let obj = try Self.object(updated.plaintext)
        let rows = try #require(obj["profiles"] as? [[String: Any]])
        #expect(rows.count == 1)
        #expect(rows[0]["id"] is String)
        #expect(rows[0]["created_at"] is String)
    }

    @Test("settingProfile on an existing store merges and keeps unknown keys")
    func settingProfileMergesOntoExisting() throws {
        let db = try JadeDB(plaintext: try Self.fixturePlaintext())
        let updated = try db.settingProfile(Profile(income: 5000, investGoal: 999, cycleDay: 15))
        #expect(updated.profile?.income == 5000)
        let obj = try Self.object(updated.plaintext)
        let rows = try #require(obj["profiles"] as? [[String: Any]])
        #expect(rows.count == 1)
        // unknown keys the model does not decode survive the merge
        #expect(rows[0]["display_name"] as? String == "Karan")
        #expect(rows[0]["country"] as? String == "AT")
    }

    // ── determinism ──────────────────────────────────────────────────────

    @Test("an identity edit produces plaintext that decodes to equal table contents")
    func identityEditIsLossless() throws {
        let before = try Self.fixturePlaintext()
        let after = try StoreWrite.apply(to: before) { _ in }
        let beforeObj = try Self.object(before)
        let afterObj = try Self.object(after)
        #expect((beforeObj as AnyObject).isEqual(afterObj as AnyObject))
    }
}
