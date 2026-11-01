import Testing
import Foundation
@testable import JadeCore

// Writes what the REAL Swift classifier says for the corpora, so the Android port is checked against
// behaviour the web vectors cannot pin (native keyword maps, compound heads). scratchpad/verify_android_classifier.sh; skipped otherwise.
struct AndroidClassifierFixtureTests {
    @Test("dump the classifier's answers", .enabled(if: ProcessInfo.processInfo.environment["JADE_CLASSIFIER_OUT"] != nil))
    func dump() throws {
        let env = ProcessInfo.processInfo.environment
        let input = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env["JADE_CLASSIFIER_IN"]!))) as! [String]
        let c = Classifier()
        let rows: [[String: String]] = input.map { m in
            ["m": m, "c": c.classify(m), "clean": Classifier.cleanMerchant(m), "key": Corrections.key(m), "fold": Classifier.fold(m.lowercased()),
             "bill": JadeDB.isCardBill(m) ? "1" : "0"]
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys, .withoutEscapingSlashes]).write(to: URL(fileURLWithPath: env["JADE_CLASSIFIER_OUT"]!))
    }
}
