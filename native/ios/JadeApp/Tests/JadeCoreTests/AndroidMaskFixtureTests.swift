import Testing
import Foundation
@testable import JadeCore

/// Test-only: what the real Swift mask says, for Kotlin's differential. Off unless the env says where.
struct AndroidMaskFixtureTests {
    @Test("dump the mask's answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_MASK_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let input = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_MASK_IN"]!))) as! [[String: Any]]
        let out: [[String: Any]] = try input.map { c in
            let db = try JadeDB(plaintext: JSONSerialization.data(withJSONObject: c["store"]!))
            let extra = c["extra"] as! [String], senders = c["senders"] as! [String], texts = c["texts"] as! [String]
            let fixed = db.profile.map(Budget.init)?.fixedExpenses.map(\.label) ?? []
            let m = Mask(db: db, extra: extra, senders: senders)
            return ["masked": texts.map { m.mask($0) }, "names": Mask.taggedNames((extra + fixed + senders + texts).joined(separator: "\n"))]
        }
        try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]).write(to: URL(fileURLWithPath: env["JADE_MASK_OUT"]!))
    }
}
