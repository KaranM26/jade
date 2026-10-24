import Testing
import Foundation
@testable import JadeCore

// C4's all-merchants review. The vectors are the real merchantGroups + merchantExcluded
// (gen_merchant_groups_vectors.mjs): the key, label, count, total, category and order.

struct MerchantGroupsTests {
    static var scenarios: [[String: Any]] {
        let url = Bundle.module.url(forResource: "merchant_groups_vectors", withExtension: "json")!
        return (try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any])["scenarios"] as! [[String: Any]]
    }
    static var names: [String] { scenarios.map { $0["name"] as! String } }

    @Test("every scenario groups and orders merchants as the web does", arguments: names)
    func vectors(_ name: String) throws {
        let s = Self.scenarios.first { $0["name"] as? String == name }!
        let tx = (s["tx"] as! [[String: Any]]).map {
            Transaction(id: $0["id"] as! String, date: $0["date"] as! String, amount: ($0["amount"] as! NSNumber).doubleValue,
                        category: $0["category"] as! String, merchant: $0["merchant"] as! String, excluded: $0["excluded"] as? Bool)
        }
        let got = Corrections.merchants(tx)
        let want = s["groups"] as! [[String: Any]]
        #expect(got.map(\.key) == want.map { $0["key"] as! String })
        for (g, w) in zip(got, want) {
            #expect(g.label == w["label"] as! String && g.count == w["count"] as! Int && g.category == w["cat"] as! String, "\(g.key)")
            #expect(abs(g.total - (w["total"] as! NSNumber).doubleValue) < 1e-9 && g.excluded == w["excluded"] as! Bool, "\(g.key)")
        }
    }
}
