import Testing
import Foundation
@testable import JadeCore

// Joren, 2026-10-29: "I classified stuff by hand but then the auto classification messed it up again."
// The AI pass runs after every sync on whatever is still unplaced — it may FILL gaps, never undo a choice.
struct AIKeepsHandEditsTests {
    typealias C = CorrectionsTests

    @Test func theAIFillsOnlyTheUnplacedRowsAndKeepsTheUsersRule() throws {
        // the user filed one Hofer row as household (and so made a rule); a later row came in unplaced
        let d = try C.db([C.row("hand", "HOFER DANKT", 30, "household"), C.row("new", "HOFER DANKT", 12)].joined(separator: ","),
                         profile: #""merchant_rules":{"hofer dankt":"household"}"#)
        let item = try #require(Categorize.pending(d).first { $0.key == "hofer dankt" })
        let (out, sum) = try Categorize.apply([Categorize.Result(i: item.i, category: "groceries", type: "expense")], items: [item], to: d)
        #expect(out.transactions.first { $0.id == "hand" }?.category == "household")   // the user's choice stands
        #expect(out.transactions.first { $0.id == "new" }?.category == "groceries")    // the gap is filled
        #expect(out.profile?.merchantRules?["hofer dankt"] == "household")
        #expect(sum.categorised == 1)
    }

    @Test func aRuleIsWrittenOnlyWhereThereWasNone() throws {
        let d = try C.db(C.row("a", "ZORRO KEBAP", 9), profile: #""merchant_rules":{}"#)
        let item = try #require(Categorize.pending(d).first)
        let (out, _) = try Categorize.apply([Categorize.Result(i: item.i, category: "eating_out", type: "expense")], items: [item], to: d)
        #expect(out.profile?.merchantRules?["zorro kebap"] == "eating_out")
    }

    @Test func aTransferAnswerExcludesOnlyTheUnplacedRows() throws {
        let d = try C.db([C.row("kept", "PAYPAL EUROPE", 20, "shopping"), C.row("open", "PAYPAL EUROPE", 15)].joined(separator: ","),
                         profile: #""merchant_rules":{}"#)
        let item = try #require(Categorize.pending(d).first { $0.key == "paypal europe" })
        let (out, _) = try Categorize.apply([Categorize.Result(i: item.i, category: "other", type: "transfer")], items: [item], to: d)
        #expect(out.transactions.first { $0.id == "kept" }?.excluded != true)          // the user counted it as shopping
        #expect(out.transactions.first { $0.id == "open" }?.excluded == true)
    }
}

extension AIKeepsHandEditsTests {
    @Test func rowsImportedBeforeAKeywordExistedAreFiledByTheClassifierFirst() throws {
        let d = try C.db([C.row("old", "WIEN ENERGIE GMBH", 80), C.row("mine", "WIEN ENERGIE GMBH", 70, "household"), C.row("odd", "ZQX 7781", 5)].joined(separator: ","),
                         profile: #""merchant_rules":{}"#)
        let r = try d.applyingClassifier()
        #expect(r.count == 1)
        #expect(r.db.transactions.first { $0.id == "old" }?.category == "utilities")   // D-founder-24 bills split
        #expect(r.db.transactions.first { $0.id == "mine" }?.category == "household")   // filed by the user: untouched
        #expect(r.db.transactions.first { $0.id == "odd" }?.category == "other")
        #expect(r.db.profile?.merchantRules?.isEmpty ?? true)                             // no rule written
    }
}

extension AIKeepsHandEditsTests {
    /// The rent is a fixed cost: subtracted from the budget once, so its bank row must not count again.
    static func withRent(_ tx: String) throws -> JadeDB {
        try C.db(tx, profile: #""merchant_rules":{},"fixed_expenses":[{"label":"Rent","amount":780}]"#)
    }

    @Test func aKeywordBillStillGoesPastTheAIWhenTheUserBudgetsFixedCosts() throws {
        let d = try Self.withRent(C.row("r", "Hausverwaltung Mueller", 780, "bills"))
        let item = try #require(Categorize.pending(d).first { $0.key == "hausverwaltung mueller" })
        #expect(Categorize.pending(d, billChecks: false).isEmpty)                         // not "no category"
        let (fixed, _) = try Categorize.apply([Categorize.Result(i: item.i, category: "other", type: "fixed")], items: [item], to: d)
        #expect(fixed.transactions.first { $0.id == "r" }?.excluded == true)               // counted once, in the budget
        // an ordinary bill: stays a bill, and the rule it writes ends the asking
        let (kept, _) = try Categorize.apply([Categorize.Result(i: item.i, category: "bills", type: "expense")], items: [item], to: d)
        #expect(kept.transactions.first { $0.id == "r" }?.category == "bills")
        #expect(Categorize.pending(kept).isEmpty)
    }

    @Test func withoutFixedCostsABillIsNotAsked() throws {
        let d = try C.db(C.row("r", "WIEN ENERGIE GMBH", 80, "bills"), profile: #""merchant_rules":{}"#)
        #expect(Categorize.pending(d).isEmpty)
    }
}
