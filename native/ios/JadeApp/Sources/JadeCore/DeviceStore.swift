import Foundation
import Security
import JadeStore

/// Where the native app keeps the data after an import.
///
/// The imported file is sealed with a PASSPHRASE, which is right for something
/// that travels between devices and wrong for something sitting on one. So the
/// passphrase is used exactly once — to open the file — and the plaintext is then
/// re-sealed under a **random 32-byte device secret** in the Keychain, which is
/// the same arrangement `web/app.html` uses and the reason a v1 envelope only
/// ever opens on the device that made it.
///
/// The passphrase is never stored. Nothing here is written anywhere but this
/// device: no iCloud (`ThisDeviceOnly`), no server, no App Group.
public enum DeviceStore {
    public enum StoreError: Error, Equatable {
        case keychain(OSStatus)
        case noSecret
        /// A4: the demo is running, so the real store is not to be written or removed.
        case demo
    }

    // MARK: - Where

    /// Application Support, not Documents: this is Jade's own state, not a file
    /// the user manages, and it should not appear in the Files app.
    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("jade-store.json")
    }

    static let keychainService = "app.finly.native.store"
    static let keychainAccount = "device-secret"

    // MARK: - The device secret

    /// Reads the secret, creating one on first use.
    ///
    /// `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, deliberately, and the
    /// two halves of that matter for different reasons. `ThisDeviceOnly` keeps it
    /// out of iCloud Keychain and out of an encrypted backup restored onto
    /// someone else's phone. `AfterFirstUnlock` rather than `WhenUnlocked` is what
    /// will let a background wake read it later without a Face ID prompt — the
    /// wall that stopped rung B in the web build.
    public static func secret() throws -> String {
        if Demo.isOn { throw StoreError.demo }   // the one door to the real key: the demo never reads or makes it (Security 2026-12-21)
        if let existing = try readSecret() { return existing }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw StoreError.noSecret
        }
        let secret = Data(bytes).base64EncodedString()
        try writeSecret(secret)
        return secret
    }

    static func readSecret() throws -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
        ]
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data,
              let s = String(data: data, encoding: .utf8) else {
            throw StoreError.keychain(status)
        }
        return s
    }

    static func writeSecret(_ secret: String) throws {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(secret.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw StoreError.keychain(status) }
    }

    // MARK: - The store

    /// A4: while the demo runs, the store is `Demo.memory` — every read and save below goes
    /// there, and nothing may write, adopt over or clear the real file.
    public static var hasStore: Bool { Demo.isOn || FileManager.default.fileExists(atPath: fileURL.path) }

    /// Opens a portable (v2) backup with its passphrase and adopts it as this
    /// device's store. Returns the decoded DB.
    ///
    /// The order matters: decode BEFORE writing anything. A file that opens but
    /// is not a Jade store should leave the device exactly as it was, rather than
    /// replacing working data with something unreadable.
    @discardableResult
    public static func adopt(portableFile bytes: Data, passphrase: String) throws -> JadeDB {
        if Demo.isOn { throw StoreError.demo }   // before `secret()`, as createEmpty
        let opened = try decode(portableFile: bytes, passphrase: passphrase)
        try persist(plaintext: opened.plaintext, secret: try secret())
        return opened.db
    }

    /// Reads the store back. Returns nil when there is none — an unreadable one
    /// throws, because that is a different situation and must not look like
    /// "you have not imported yet".
    public static func load() throws -> JadeDB? {
        if let demo = Demo.memory { return try JadeDB(plaintext: demo) }
        guard hasStore else { return nil }
        guard let secret = try readSecret() else { throw StoreError.noSecret }
        return try read(secret: secret)
    }

    // MARK: - The parts without a Keychain in them
    //
    // Split out so the whole path — open a JS-sealed file, decode it, re-seal it,
    // read it back — is testable on a Mac with `swift test`. The Keychain is the
    // one piece that needs a real device, and it is now the ONLY piece: everything
    // above it is exercised by JadeCoreTests against bytes the JS actually wrote.

    /// Opens a portable file and decodes it. Touches no disk and no Keychain, so a
    /// bad passphrase or a file that is not a Jade store leaves the device exactly
    /// as it was.
    public static func decode(portableFile bytes: Data, passphrase: String) throws -> (db: JadeDB, plaintext: Data) {
        let plaintext = try JadeStore.open(rawEnvelopeJSON: bytes, secret: passphrase)
        return (try JadeDB(plaintext: plaintext), plaintext)
    }

    /// Re-seals under a device secret and writes it down. `.atomic` so a crash
    /// mid-write cannot leave a truncated store, and file protection so the bytes
    /// are unreadable until the phone has been unlocked once since boot.
    public static func persist(plaintext: Data, secret: String) throws {
        if Demo.isOn { throw StoreError.demo }
        let envelope = try JadeStore.seal(plaintext: plaintext, secret: secret)
        try JSONEncoder().encode(envelope)
            .write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public static func read(secret: String) throws -> JadeDB? {
        guard !Demo.isOn, hasStore else { return nil }
        let plaintext = try JadeStore.open(rawEnvelopeJSON: try Data(contentsOf: fileURL), secret: secret)
        let db = try JadeDB(plaintext: plaintext)
        CategoryRegistry.register(db.customCategories)   // C7: labels and colours everywhere follow the store
        return db
    }

    /// Seals `db.plaintext` under the SAME device secret `load()` uses, and
    /// writes it the way `persist(plaintext:secret:)` does. Throws `noSecret`
    /// when there is none yet — a store must have been adopted (or created with
    /// `createEmpty()`) before anything can be saved to it.
    public static func save(_ db: JadeDB) throws {
        if Demo.isOn { Demo.memory = db.plaintext; CategoryRegistry.register(db.customCategories); return }
        guard let secret = try readSecret() else { throw StoreError.noSecret }
        try persist(plaintext: db.plaintext, secret: secret)
        CategoryRegistry.register(db.customCategories)
    }

    /// Generates a fresh device secret the same way `adopt` does, persists
    /// `JadeDB.empty()`'s plaintext under it, and returns the decoded DB — the
    /// on-device equivalent of `localCreate()` in `web/app.html`, for a device
    /// that has never adopted a backup.
    @discardableResult
    public static func createEmpty() throws -> JadeDB {
        if Demo.isOn { throw StoreError.demo }   // before `secret()`: the demo never reads or makes the real keychain key
        let db = JadeDB.empty()
        try persist(plaintext: db.plaintext, secret: try secret())
        return db
    }

    /// Removes the store AND the key. Both, always: leaving the key behind is how
    /// "remove my data" turns into "the data is still there, just orphaned".
    public static func clear() throws {
        if Demo.isOn { throw StoreError.demo }
        try? FileManager.default.removeItem(at: fileURL)
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ] as CFDictionary)
    }
}
