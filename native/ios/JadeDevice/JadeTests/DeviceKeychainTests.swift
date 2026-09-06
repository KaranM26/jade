import Testing
import Foundation
import Security
@testable import JadeCore

// The device leg of the store, run INSIDE the app.
//
// These tests live here, in an app-hosted bundle, for one reason: the Keychain
// refuses a process with no application identity. A host-less SPM test bundle —
// what `swift test` and `xcodebuild test -scheme JadeApp-Package` produce —
// fails every one of these with errSecMissingEntitlement (-34018), which says
// nothing about Jade. Hosted in Jade.app, the same calls are the real ones.
//
//   xcodebuild test -scheme Jade -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
//
// Everything that does NOT need a device — the envelope, the decode, the model —
// stays in JadeApp/Tests/JadeCoreTests so it keeps running on the Mac with no
// simulator at all. This bundle holds only what genuinely cannot.
//
// Serialized, and every test clears up after itself: there is one store path and
// one Keychain item on a device, so two of these at once would be testing each
// other.
@Suite(.serialized)
struct DeviceKeychainTests {

    /// The portable backup the WEB BUILD sealed, carried over from
    /// `scratchpad/gen_migration_vectors.mjs` — the same bytes JadeCoreTests
    /// uses, so this suite proves the device half of one continuous path.
    static let fixture: (bytes: Data, passphrase: String) = {
        final class Token {}
        guard let url = Bundle(for: Token.self).url(forResource: "migration_vectors", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let portable = json["portable"] as? [String: Any],
              let passphrase = portable["passphrase"] as? String,
              let store = portable["store"],
              let bytes = try? JSONSerialization.data(withJSONObject: store)
        else { fatalError("migration_vectors.json missing — run scratchpad/gen_migration_vectors.mjs") }
        return (bytes, passphrase)
    }()

    init() { try? DeviceStore.clear() }

    @Test("the device secret is created once and then reused")
    func secretIsStable() throws {
        defer { try? DeviceStore.clear() }
        #expect(try DeviceStore.readSecret() == nil, "clear() has to take the key with it")
        let first = try DeviceStore.secret()
        #expect(Data(base64Encoded: first)?.count == 32, "32 random bytes, not a passphrase")
        #expect(try DeviceStore.secret() == first, "a second call must not roll the key")
        #expect(try DeviceStore.readSecret() == first)
    }

    @Test("import once, and every launch after it reads the store")
    func adoptAndLoad() throws {
        defer { try? DeviceStore.clear() }
        let adopted = try DeviceStore.adopt(portableFile: Self.fixture.bytes,
                                            passphrase: Self.fixture.passphrase)
        #expect(DeviceStore.hasStore)
        // A fresh launch: nothing held in memory, nothing but the file and the key.
        let reopened = try #require(try DeviceStore.load())
        #expect(reopened.transactions.count == adopted.transactions.count)
        #expect(reopened.profile?.income == adopted.profile?.income)
        #expect(reopened.customCategories == adopted.customCategories)
        // and the passphrase is not what opens it any more — it was used once.
        #expect(throws: (any Error).self) { _ = try DeviceStore.read(secret: Self.fixture.passphrase) }
    }

    @Test("the screen's numbers survive the round trip through the device")
    func modelSurvivesTheRoundTrip() throws {
        defer { try? DeviceStore.clear() }
        let adopted = try DeviceStore.adopt(portableFile: Self.fixture.bytes,
                                            passphrase: Self.fixture.passphrase)
        let day = CalendarDay(iso: "2026-08-30")!
        let direct = try #require(OverviewModel(db: adopted, today: day))
        // Two statements, not one: `#require` inside `#require` is a recursive
        // macro expansion and does not compile.
        let fromDisk = try #require(try DeviceStore.load())
        let reloaded = try #require(OverviewModel(db: fromDisk, today: day))
        #expect(direct.remaining == reloaded.remaining)
        #expect(direct.totals.spent == reloaded.totals.spent)
        #expect(direct.mood == reloaded.mood)
    }

    @Test("the store sits where the user cannot stumble into it")
    func storeIsNotInTheFilesApp() throws {
        defer { try? DeviceStore.clear() }
        _ = try DeviceStore.adopt(portableFile: Self.fixture.bytes, passphrase: Self.fixture.passphrase)
        #expect(DeviceStore.fileURL.path.contains("Application Support"),
                "not Documents: this is Jade's own state, not a file the user manages")
    }

    /// Skipped on a simulator, and the skip is the honest outcome: the simulator
    /// has no data protection at all — it is the Mac's filesystem — so
    /// `.protectionKey` comes back nil there whether or not the app asked for it.
    /// A test that "passed" on a simulator would be asserting nothing. This one
    /// stays red-or-green only where the answer means something: a real phone.
    @Test("the stored bytes are protected until first unlock", .enabled(if: !isSimulator))
    func fileIsProtected() throws {
        defer { try? DeviceStore.clear() }
        _ = try DeviceStore.adopt(portableFile: Self.fixture.bytes, passphrase: Self.fixture.passphrase)
        let attrs = try FileManager.default.attributesOfItem(atPath: DeviceStore.fileURL.path)
        #expect(attrs[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
    }

    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    @Test("the key is not in iCloud, and not in a backup restored elsewhere")
    func keyIsThisDeviceOnly() throws {
        defer { try? DeviceStore.clear() }
        _ = try DeviceStore.secret()
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: DeviceStore.keychainService,
            kSecAttrAccount as String: DeviceStore.keychainAccount,
            kSecReturnAttributes as String: true,
        ]
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess)
        let attrs = try #require(out as? [String: Any])
        #expect(attrs[kSecAttrAccessible as String] as? String
                == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String,
                "ThisDeviceOnly keeps it out of iCloud Keychain; AfterFirstUnlock is what a background wake will need")
        #expect(attrs[kSecAttrSynchronizable as String] as? Bool != true)
    }

    @Test("clear removes the data AND the key")
    func clearTakesBoth() throws {
        _ = try DeviceStore.adopt(portableFile: Self.fixture.bytes, passphrase: Self.fixture.passphrase)
        #expect(DeviceStore.hasStore)
        try DeviceStore.clear()
        #expect(!DeviceStore.hasStore)
        #expect(try DeviceStore.readSecret() == nil, "an orphaned key is not 'removed'")
        #expect(try DeviceStore.load() == nil, "and the app has to read this as 'no data yet'")
    }

    @Test("a store whose key is gone reads as broken, not as empty")
    func keyGoneIsNotEmpty() throws {
        defer { try? DeviceStore.clear() }
        _ = try DeviceStore.adopt(portableFile: Self.fixture.bytes, passphrase: Self.fixture.passphrase)
        // Exactly the state a restored-from-backup phone lands in: the file came
        // across, the ThisDeviceOnly key did not. Telling that person they have
        // no data would invite them to overwrite what is still there.
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: DeviceStore.keychainService,
            kSecAttrAccount as String: DeviceStore.keychainAccount,
        ] as CFDictionary)
        #expect(throws: DeviceStore.StoreError.noSecret) { _ = try DeviceStore.load() }
    }
}

/// Not a test — a tool, and the only way to get a REAL store onto a simulator
/// without hand-driving the document picker.
///
/// It runs inside the app, so it can write the app's Keychain item and the app's
/// store file; the next launch of Jade then reads its own data and draws the
/// Overview from it. That is what makes a screenshot worth taking.
///
///   TEST_RUNNER_JADE_SEED_STORE=1 xcodebuild test -scheme Jade \
///     -only-testing:JadeTests/StoreSeeding \
///     -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
///   xcrun simctl launch booted app.finly.mobile.preview
///
/// Disabled unless that variable is set, because it deliberately leaves state
/// behind — the one thing every test above is careful not to do.
@Suite(.serialized)
struct StoreSeeding {
    static var asked: Bool { ProcessInfo.processInfo.environment["JADE_SEED_STORE"] == "1" }

    @Test("seed this simulator with the fixture store", .enabled(if: asked))
    func seed() throws {
        try DeviceStore.clear()
        let db = try DeviceStore.adopt(portableFile: DeviceKeychainTests.fixture.bytes,
                                       passphrase: DeviceKeychainTests.fixture.passphrase)
        print("seeded: \(db.transactions.count) transactions, income \(db.profile?.income ?? 0)")
        #expect(DeviceStore.hasStore)
    }

    @Test("wipe this simulator's store", .enabled(if: ProcessInfo.processInfo.environment["JADE_WIPE_STORE"] == "1"))
    func wipe() throws {
        try DeviceStore.clear()
        #expect(!DeviceStore.hasStore)
    }
}
