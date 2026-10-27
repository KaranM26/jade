import Testing
import Foundation
@testable import JadeCore

// Flow 04 · trust and correct. These follow the flow's own "Done when" list, the most
// important line first: a correction must stick, and the NEXT import of that merchant
// must land right with no prompt.

struct CorrectionsTests {
    static func db(_ tx: String, profile: String = #""merchant_rules":{"billa":"groceries"}"#, incomes: String = "") throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR",\#(profile)}],"transactions":[\#(tx)],"incomes":[\#(incomes)]}"#.utf8))
    }
    static func row(_ id: String, _ m: String, _ a: Double, _ c: String = "other", date: String = "2026-10-10", extra: String = "") -> String {
        #"{"id":"\#(id)","date":"\#(date)","merchant":"\#(m)","amount":\#(a),"category":"\#(c)"\#(extra)}"#
    }
    static let oct = CycleBounds.offset(0, cycleDay: 1, today: CalendarDay(year: 2026, month: 10, day: 22))

    @Test("a correction sticks: every row of the merchant retagged, and the next import lands right unprompted")
    func sticks() throws {
        // a merchant the classifier would NOT place on its own, so only the rule can put it there
        let k = Corrections.key("MUELLER HANDELS GMBH 4711")
        let d = try Self.db([Self.row("a", "MUELLER HANDELS GMBH 4711", 4.6), Self.row("b", "Mueller Handels GmbH 4711", 5.9), Self.row("c", "BILLA DANKT", 9, "groceries")].joined(separator: ","))
        #expect(Corrections.key("Mueller Handels GmbH 4711") == k)
        #expect(BankSync.classifier(for: d).classify("MUELLER HANDELS GMBH 4711") == "other")
        let fixed = try d.settingMerchantCategory(key: k, to: "shopping")
        #expect(fixed.transactions.map(\.category) == ["shopping", "shopping", "groceries"])
        // the next statement import, with no prompt
        let p = StatementImport.preview([["Date", "Merchant", "Amount"], ["15.10.2026", "MUELLER HANDELS GMBH 4711", "-3,80"]],
                                        columns: .init(date: 0, merchant: 1, amount: 2), existing: fixed)
        #expect(p.rows.first?.category == "shopping")
    }

    @Test("undo puts every row and the rule back exactly — a rule that did not exist is removed again")
    func undo() throws {
        let d = try Self.db([Self.row("a", "Zara", 30, "shopping"), Self.row("b", "Zara", 20, "other")].joined(separator: ","))
        let k = Corrections.key("Zara")
        let snap = d.merchantSnapshot(key: k, label: "Zara")
        let back = try d.settingMerchantCategory(key: k, to: "gifting").restoring(snap)
        #expect(back.transactions.map(\.category) == ["shopping", "other"])
        #expect(back.merchantRulesRaw[k] == nil && back.merchantRulesRaw["billa"] as? String == "groceries")
        // and an existing rule comes back as it was
        let b2 = try d.settingMerchantCategory(key: "billa", to: "other")
        #expect(try b2.restoring(d.merchantSnapshot(key: "billa", label: "BILLA")).merchantRulesRaw["billa"] as? String == "groceries")
    }

    @Test("don't count: the whole merchant, remembered, re-applied on the next import; debt-linked money out flips, its link stays")
    func exclude() throws {
        let d = try Self.db([Self.row("a", "Bruder Max", 50), Self.row("b", "Bruder Max", 40, extra: #","debt_linked":"d1""#)].joined(separator: ","))
        let k = Corrections.key("Bruder Max")
        let ex = try d.togglingMerchantExcluded(k)
        // native diverges since 2026-10-27: a linked money-OUT row is a counted row the user may un-count, so it flips too
        #expect(ex.transactions.map { $0.excluded == true } == [true, true] && ex.transactions[1].debtLinked == "d1")
        #expect(ex.excludedMerchants == [k])
        let next = try ex.inserting(transactions: [NewTransaction(date: "2026-10-20", merchant: "Bruder Max", amount: 60, category: "other")], incomes: [], userID: nil)
            .applyingExcludeRules()
        #expect(next.transactions.last?.excluded == true)
        #expect(try next.togglingMerchantExcluded(k).excludedMerchants.isEmpty)   // and back
    }

    @Test("bulk 'don't count' learns a merchant rule only when every row of it was picked")
    func bulkExclude() throws {
        let d = try Self.db([Self.row("a", "Amazon", 30, "shopping"), Self.row("b", "Amazon", 25, "shopping"), Self.row("c", "Spar", 9, "groceries")].joined(separator: ","))
        let one = try d.settingExcluded(rows: ["a"], true).db
        #expect(one.transactions.map { $0.excluded == true } == [true, false, false] && one.excludedMerchants.isEmpty)
        let all = try d.settingExcluded(rows: ["a", "b"], true).db
        #expect(all.excludedMerchants == [Corrections.key("Amazon")])
        #expect(try d.settingCategory(rows: ["c"], to: "eating_out").merchantRulesRaw[Classifier.cleanMerchant("Spar")] as? String == "eating_out")
    }

    @Test("the review card: 6 unplaced raise it, 2 do not, one row worth 12% raises it alone; grouped by merchant, biggest first")
    func review() throws {
        let six = try Self.db((1...6).map { Self.row("u\($0)", $0 <= 4 ? "Hofer" : "Kiosk", 5) }.joined(separator: ","))
        let s6 = Corrections.unplaced(six, bounds: Self.oct, cycleSpend: 1000)
        #expect(s6.count == 6 && s6.reviewDue)
        #expect(s6.byMerchant.map(\.count) == [4, 2] && s6.byMerchant.first?.total == 20)
        let two = try Self.db([Self.row("a", "X", 5), Self.row("b", "Y", 5)].joined(separator: ","))
        #expect(!Corrections.unplaced(two, bounds: Self.oct, cycleSpend: 1000).reviewDue)
        let big = try Self.db(Self.row("a", "Moebel", 120))
        #expect(Corrections.unplaced(big, bounds: Self.oct, cycleSpend: 1000).reviewDue)          // 12%
        // excluded and out-of-cycle rows never count
        let quiet = try Self.db([Self.row("a", "X", 900, extra: #","excluded":true"#), Self.row("b", "Y", 900, date: "2026-09-10")].joined(separator: ","))
        #expect(Corrections.unplaced(quiet, bounds: Self.oct, cycleSpend: 1000).count == 0)
    }

    @Test("a merchant name with a quote character survives a correction")
    func quotes() throws {
        let d = try Self.db(Self.row("a", #"O\"Neill's Pub"#, 12))
        let k = Corrections.key(#"O"Neill's Pub"#)
        #expect(try d.settingMerchantCategory(key: k, to: "eating_out").transactions.first?.category == "eating_out")
    }
}
