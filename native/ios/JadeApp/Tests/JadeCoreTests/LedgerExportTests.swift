import Testing
import Foundation
@testable import JadeCore

// The export must agree with the totals the app shows, or it is no use for checking them.
struct LedgerExportTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: Data(#"""
        {"profiles":[{"id":"p","income":2000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],
         "transactions":[
          {"id":"a","date":"2026-12-03","merchant":"Billa","amount":50.25,"category":"groceries"},
          {"id":"b","date":"2026-12-04","merchant":"A1, Telekom","amount":30,"category":"phone"},
          {"id":"c","date":"2026-12-05","merchant":"Zara","amount":-20,"category":"shopping","kind":"refund"},
          {"id":"d","date":"2026-12-06","merchant":"Own savings","amount":500,"category":"transfer","excluded":true},
          {"id":"e","date":"2026-12-07","merchant":"Prague cafe","amount":100,"category":"eating_out","currency":"CZK"},
          {"id":"f","date":"2026-12-08","merchant":"Mystery","amount":40,"category":"no_such_key"},
          {"id":"g","date":"2026-11-20","merchant":"Billa","amount":10,"category":"groceries"}],
         "incomes":[{"id":"i","date":"2026-12-01","amount":2000,"label":"Salary"},
                    {"id":"j","date":"2026-12-02","amount":300,"label":"Sister","excluded":true}]}
        """#.utf8))
    }

    @Test("each cycle's left over in the file equals Cycle.totals; every uncounted row says why")
    func agrees() throws {
        let d = try Self.db(), today = CalendarDay(iso: "2026-12-15")!
        let csv = LedgerExport.csv(d, today: today)
        let b = CycleBounds.offset(0, rule: d.cycleRule, today: today)
        let t = Cycle.totals(transactions: d.transactions, income: d.incomes, bounds: b, budget: Budget(profile: d.profile!), categoryKeys: d.categoryKeys)
        let line = try #require(csv.split(separator: "\n").first { $0.hasPrefix("\(b.start.iso) to \(b.end.iso),") })
        let cols = line.split(separator: ",").map(String.init)
        #expect(abs(Double(cols[4])! - (t.income - t.spent)) < 0.001)       // left over
        #expect(abs(Double(cols[1])! - t.income) < 0.001)
        #expect(csv.contains("NOT COUNTED,category 'no_such_key' is not one the totals add up"))
        #expect(csv.contains("not counted,\"in CZK, not converted to EUR\""))
        #expect(csv.contains(",own transfer,between own accounts,"))
        #expect(csv.contains("\"A1, Telekom\""))                              // commas in names stay one field
        #expect(csv.contains("2026-11-01 to 2026-11-30,0.00,0.00,10.00,-10.00"))
    }
}
