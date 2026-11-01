import Testing
import Foundation
@testable import JadeCore

// A backup sealed by the Android app must open here. Driven by scratchpad/verify_android_interop.sh; skipped otherwise.
struct AndroidInteropTests {
    @Test("a portable backup Kotlin sealed and edited opens on iOS", .enabled(if: ProcessInfo.processInfo.environment["JADE_ANDROID_BACKUP"] != nil))
    func opensKotlinFile() throws {
        let path = ProcessInfo.processInfo.environment["JADE_ANDROID_BACKUP"]!
        let db = try DeviceStore.decode(portableFile: Data(contentsOf: URL(fileURLWithPath: path)), passphrase: "correct horse").db
        #expect(db.skipped.isEmpty)
        #expect(db.transactions.count == 3 && db.incomes.count == 1)
        #expect(db.transactions.first { $0.id == "a" }?.category == "groceries", "Kotlin's edit came through")
        #expect(db.transactions.first { $0.id == "a" }?.amount == 64.2)
        #expect(db.transactions.contains { $0.merchant == "Pizza \"Mari\"" })
        #expect(db.profile?.fixedExpenses?.last?.amount == 35.5)
    }
}
