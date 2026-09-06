import Testing
import Foundation
@testable import JadeCore
import JadeStore

// Every test that touches the DEVICE — the store file, the Keychain — lives
// here, in one serialized suite.
//
// That is not fussiness: `DeviceStore` addresses one fixed path and one fixed
// Keychain item, so two of these running at once would write over each other and
// fail for a reason that has nothing to do with the code. Keeping them in a
// single `.serialized` suite, and keeping every other suite off the disk, is
// what makes the results mean something.
//
// The KEYCHAIN half is not here. It cannot be: a host-less test bundle has no
// application identity, so every Keychain call in one fails with
// errSecMissingEntitlement (-34018) — on the Mac AND on a simulator. Those tests
// live in `native/ios/JadeDevice/JadeTests`, hosted in the app itself:
//
//   xcodebuild test -scheme Jade -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
//
// Everything below needs neither, so it runs anywhere `swift test` does.
@Suite(.serialized)
struct DeviceStoreTests {

    static func portableBytes() throws -> Data {
        try JSONEncoder().encode(ImportPipelineTests.fixture.portable.store)
    }
    static var passphrase: String { ImportPipelineTests.fixture.portable.passphrase }

    @Test("a wrong passphrase leaves the device untouched")
    func wrongPassphraseWritesNothing() throws {
        let before = DeviceStore.hasStore
        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try DeviceStore.decode(portableFile: try Self.portableBytes(), passphrase: "not it")
        }
        #expect(DeviceStore.hasStore == before, "a failed open must not have written a store")
    }

    @Test("re-sealing under a device secret round-trips")
    func persistRoundTrip() throws {
        let opened = try DeviceStore.decode(portableFile: try Self.portableBytes(),
                                            passphrase: Self.passphrase)
        let secret = "dGVzdC1zZWNyZXQtbm90LWEtcmVhbC1vbmU="
        defer { try? FileManager.default.removeItem(at: DeviceStore.fileURL) }
        try DeviceStore.persist(plaintext: opened.plaintext, secret: secret)
        #expect(DeviceStore.hasStore)
        let back = try #require(try DeviceStore.read(secret: secret))
        #expect(back.transactions.count == opened.db.transactions.count)
        #expect(back.profile?.income == opened.db.profile?.income)
        // and the device store is v1 — the portable format is for travelling, not
        // for sitting on a disk
        let env = try JSONDecoder().decode(JadeStore.Envelope.self, from: try Data(contentsOf: DeviceStore.fileURL))
        #expect(env.v == 1)
        #expect(env.rounds == JadeStore.deviceRounds)
        // a different secret must not open it
        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try DeviceStore.read(secret: "b3RoZXItc2VjcmV0LXRoYXQtaXMtd3Jvbmc=")
        }
    }

}
