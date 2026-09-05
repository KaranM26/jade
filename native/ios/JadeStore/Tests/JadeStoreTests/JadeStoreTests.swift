import Testing
import Foundation
import CryptoKit
@testable import JadeStore

/// Gate rows 4, 5, 9 and 10 of `docs/plans/MIGRATION_GATE_native_store.md`.
///
/// Everything here is driven by `migration_vectors.json`, which is generated from the real
/// functions in `web/app.html` — not from a spec, and not from this file's assumptions. If
/// app.html's crypto changes, regenerate the fixture and these tests fail loudly:
///
///     node scratchpad/gen_migration_vectors.mjs web/app.html
///     cp scratchpad/migration_vectors.json native/ios/JadeStore/Tests/JadeStoreTests/
struct JadeStoreTests {

    // MARK: - Fixture

    struct Vectors: Decodable {
        let uid: String
        let secret: String
        let store: JadeStore.Envelope
        let plaintext_sha256: String
        let plaintext_utf8_bytes: Int
        let localstorage_keys: LocalStorageKeys

        struct LocalStorageKeys: Decodable {
            let store: String
            let secret_fallback: String
            let bio_flag: String
        }
    }

    static let vectors: Vectors = {
        guard let url = Bundle.module.url(forResource: "migration_vectors", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("migration_vectors.json missing — run scratchpad/gen_migration_vectors.mjs")
        }
        return try! JSONDecoder().decode(Vectors.self, from: data)
    }()

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Row 4: Swift decrypts what JS wrote

    @Test("decrypts the JS-produced envelope to the exact expected bytes")
    func decryptsFixture() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)

        #expect(Self.sha256Hex(plaintext) == v.plaintext_sha256)
        #expect(plaintext.count == v.plaintext_utf8_bytes)
    }

    @Test("plaintext is valid JSON carrying all 13 emptyDB() tables")
    func plaintextShape() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)
        let db = try #require(
            try JSONSerialization.jsonObject(with: plaintext) as? [String: Any]
        )

        let expected = [
            "profiles", "transactions", "incomes", "pantry_items", "custom_categories",
            "holdings", "bank_connections", "subscription_overrides", "watchlist",
            "debts", "upcoming", "pf_reviews", "cycle_history",
        ]
        for table in expected {
            #expect(db[table] != nil, "table \(table) missing from decrypted store")
        }
    }

    // MARK: - The encoding trap

    @Test("non-ASCII, emoji, quotes, backslashes and newlines survive byte-exact")
    func hostileStringsSurvive() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)
        let db = try #require(try JSONSerialization.jsonObject(with: plaintext) as? [String: Any])
        let txs = try #require(db["transactions"] as? [[String: Any]])
        let merchants = txs.compactMap { $0["merchant"] as? String }

        // Each of these breaks a different naive port: latin1-vs-utf8, surrogate pairs,
        // JSON escaping, and literal control characters.
        #expect(merchants.contains("Café Größenwahn"))
        #expect(merchants.contains(#"BILLA "Plus" \ Wien"#))
        #expect(merchants.contains { $0.hasPrefix("☕️") })
        #expect(merchants.contains { $0.contains("\n") })
    }

    // MARK: - Row 10: fails closed

    @Test("a wrong secret fails closed rather than returning partial plaintext")
    func wrongSecretFailsClosed() throws {
        let v = Self.vectors
        let wrong = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()

        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try JadeStore.open(envelope: v.store, secret: wrong)
        }
    }

    @Test("a flipped ciphertext bit is rejected by the GCM tag")
    func tamperedCiphertextRejected() throws {
        let v = Self.vectors
        var ct = try #require(Data(base64Encoded: v.store.ct))
        ct[ct.count / 2] ^= 0x01

        let tampered = JadeStore.Envelope(
            v: v.store.v, salt: v.store.salt, iv: v.store.iv,
            ct: ct.base64EncodedString()
        )
        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try JadeStore.open(envelope: tampered, secret: v.secret)
        }
    }

    @Test("malformed envelopes are rejected with a specific error, not a crash")
    func malformedEnvelopes() throws {
        let v = Self.vectors

        // Short salt
        #expect(throws: (any Error).self) {
            _ = try JadeStore.open(
                envelope: .init(salt: Data([1, 2, 3]).base64EncodedString(), iv: v.store.iv, ct: v.store.ct),
                secret: v.secret)
        }
        // Short IV
        #expect(throws: (any Error).self) {
            _ = try JadeStore.open(
                envelope: .init(salt: v.store.salt, iv: Data([1, 2, 3]).base64EncodedString(), ct: v.store.ct),
                secret: v.secret)
        }
        // ct shorter than its own GCM tag
        #expect(throws: (any Error).self) {
            _ = try JadeStore.open(
                envelope: .init(salt: v.store.salt, iv: v.store.iv, ct: Data([1, 2, 3]).base64EncodedString()),
                secret: v.secret)
        }
        // Unsupported version
        #expect(throws: JadeStore.StoreError.unsupportedVersion(99)) {
            _ = try JadeStore.open(
                envelope: .init(v: 99, salt: v.store.salt, iv: v.store.iv, ct: v.store.ct),
                secret: v.secret)
        }
        // Not an envelope at all (the "user picked the wrong file" case)
        #expect(throws: (any Error).self) {
            _ = try JadeStore.open(rawEnvelopeJSON: Data(#"{"hello":"world"}"#.utf8), secret: v.secret)
        }
    }

    // MARK: - Row 5: Swift → JS direction

    @Test("Swift-sealed envelopes are shaped exactly like JS-sealed ones")
    func sealMatchesJSShape() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)
        let resealed = try JadeStore.seal(plaintext: plaintext, secret: v.secret)

        #expect(resealed.v == 1)
        #expect(Data(base64Encoded: resealed.salt)?.count == JadeStore.saltBytes)
        #expect(Data(base64Encoded: resealed.iv)?.count == JadeStore.nonceBytes)
        // ct == ciphertext + 16-byte tag, same as WebCrypto
        #expect(Data(base64Encoded: resealed.ct)?.count == plaintext.count + JadeStore.tagBytes)

        // And Swift can read its own output back, byte-for-byte.
        let reopened = try JadeStore.open(envelope: resealed, secret: v.secret)
        #expect(reopened == plaintext)
    }

    /// Proving Swift can read its own output is circular. The real row-5 question is whether
    /// *JavaScript* can open a Swift-sealed envelope, and only `localUnlock()` in app.html can
    /// answer that. So: emit the envelope, and let `scratchpad/verify_swift_interop.mjs`
    /// finish the check. Opt in with JADE_EMIT_INTEROP=1 so a plain `swift test` writes nothing.
    @Test("emits a Swift-sealed envelope for the JS interop check", .enabled(if: ProcessInfo.processInfo.environment["JADE_EMIT_INTEROP"] == "1"))
    func emitForJSInterop() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)
        let sealed = try JadeStore.seal(plaintext: plaintext, secret: v.secret)

        let out = try #require(ProcessInfo.processInfo.environment["JADE_INTEROP_OUT"])
        let payload: [String: Any] = [
            "_comment": "Sealed by Swift (JadeStore.seal). verify_swift_interop.mjs opens it with app.html's real localUnlock().",
            "uid": v.uid,
            "secret": v.secret,
            "expected_sha256": v.plaintext_sha256,
            "store": ["v": sealed.v, "salt": sealed.salt, "iv": sealed.iv, "ct": sealed.ct],
        ]
        try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: out))
    }

    @Test("a fresh salt and nonce are used on every seal")
    func sealIsNonDeterministic() throws {
        let v = Self.vectors
        let plaintext = try JadeStore.open(envelope: v.store, secret: v.secret)

        let a = try JadeStore.seal(plaintext: plaintext, secret: v.secret)
        let b = try JadeStore.seal(plaintext: plaintext, secret: v.secret)

        #expect(a.salt != b.salt)
        #expect(a.iv != b.iv)
        #expect(a.ct != b.ct)
    }

    // MARK: - Gate row 8: a REAL .finlybackup
    //
    // Driven entirely by environment variables so that neither the file nor the device
    // secret is ever committed, pasted into a transcript, or written to the repo:
    //
    //   JADE_BACKUP_FILE    path to a real .finlybackup
    //   JADE_BACKUP_SECRET  the device secret (optional — omit and only the fail-closed
    //                       and structural checks run)
    //
    // Run it with scratchpad/verify_real_backup.sh.

    static var backupEnvelope: JadeStore.Envelope? {
        guard let path = ProcessInfo.processInfo.environment["JADE_BACKUP_FILE"],
              let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(JadeStore.Envelope.self, from: data)
    }

    @Test("a real .finlybackup parses as an envelope and fails closed on a wrong secret",
          .enabled(if: ProcessInfo.processInfo.environment["JADE_BACKUP_FILE"] != nil))
    func realBackupStructure() throws {
        let env = try #require(Self.backupEnvelope, "file is not a Jade envelope")
        #expect(env.v == 1)
        #expect(Data(base64Encoded: env.salt)?.count == JadeStore.saltBytes)
        #expect(Data(base64Encoded: env.iv)?.count == JadeStore.nonceBytes)

        let wrong = Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try JadeStore.open(envelope: env, secret: wrong)
        }
    }

    /// The real thing: Swift opens Karan's actual store. Prints only table and row counts —
    /// never a merchant, an amount or a name. If this passes, gate row 8 is closed and the
    /// native app can adopt an existing account from a backup file.
    @Test("Swift opens a real .finlybackup with the real device secret",
          .enabled(if: ProcessInfo.processInfo.environment["JADE_BACKUP_SECRET"] != nil))
    func realBackupDecrypts() throws {
        let env = try #require(Self.backupEnvelope)
        let secret = try #require(ProcessInfo.processInfo.environment["JADE_BACKUP_SECRET"])

        let plaintext = try JadeStore.open(envelope: env, secret: secret)
        let db = try #require(try JSONSerialization.jsonObject(with: plaintext) as? [String: Any])

        print("  decrypted \(plaintext.count) bytes, \(db.keys.count) tables")
        for table in db.keys.sorted() {
            let n = (db[table] as? [Any])?.count ?? -1
            print(String(format: "    %-26s %6d rows", (table as NSString).utf8String!, n))
        }

        // Round-trip it back out and prove it still opens — this is what the native app
        // will do on every save.
        let resealed = try JadeStore.seal(plaintext: plaintext, secret: secret)
        #expect(try JadeStore.open(envelope: resealed, secret: secret) == plaintext)
    }

    // MARK: - Key names

    @Test("key names match what the webview build actually writes")
    func keyNames() {
        let v = Self.vectors
        #expect(JadeStore.Keys.store(uid: v.uid) == v.localstorage_keys.store)
        #expect(JadeStore.Keys.secretFallback(uid: v.uid) == v.localstorage_keys.secret_fallback)
        #expect(JadeStore.Keys.biometricFlag(uid: v.uid) == v.localstorage_keys.bio_flag)
    }
}
