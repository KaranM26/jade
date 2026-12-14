import Testing
import Foundation
@testable import JadeCore

/// B5/B6 (D-founder-33): one payment edited or deleted on its own.
struct PaymentEditTests {
    static func db() throws -> JadeDB {
        try JadeDB(plaintext: JSONSerialization.data(withJSONObject: [
            "profiles": [["id": "p", "income": 2000, "invest_goal": 0, "cycle_day": 1, "currency": "EUR", "merchant_rules": ["billa": "groceries"]]],
            "transactions": [
                ["id": "a", "date": "2026-11-03", "merchant": "Billa", "amount": 40, "category": "groceries"],
                ["id": "b", "date": "2026-11-05", "merchant": "Billa", "amount": 12.5, "category": "groceries"],
                ["id": "c", "date": "2026-11-06", "merchant": "Spar", "amount": 30, "category": "groceries", "source": "bank", "external_id": "x-1"],
                ["id": "d", "date": "2026-11-07", "merchant": "Lena", "amount": 50, "category": "other", "debt_linked": "debt-1"]]]))
    }

    @Test func justThisOneLeavesTheRestAndTheRule() throws {
        let db = try Self.db().settingCategory(transactionIDs: ["b"], to: "dining")
        #expect(db.transactions.first { $0.id == "a" }?.category == "groceries")
        #expect(db.transactions.first { $0.id == "b" }?.category == "dining")
        #expect(db.merchantRulesRaw["billa"] as? String == "groceries")
    }

    @Test func movedJustThisOneLearnsNoRule() throws {
        let db = try Self.db().settingPaymentExcluded(id: "a", true)
        #expect(db.transactions.first { $0.id == "a" }?.excluded == true)
        #expect(db.transactions.first { $0.id == "b" }?.excluded != true)
        #expect(db.excludedMerchants.isEmpty)
        #expect(try db.settingPaymentExcluded(id: "a", false).transactions.first { $0.id == "a" }?.excluded == false)
    }

    @Test func deleteAndUndoPutsTheRowBackInPlace() throws {
        let before = try Self.db()
        let (gone, removed) = try before.deletingPayment(id: "b")
        #expect(gone.transactions.map(\.id) == ["a", "c", "d"])
        let back = try gone.restoringPayment(removed)
        #expect(back.transactions.map(\.id) == ["a", "b", "c", "d"])
        #expect(back.transactions == before.transactions)
        #expect(back.deletedPayments.keys.isEmpty)
        // Undo twice never makes two copies
        #expect(try back.restoringPayment(removed).transactions.count == 4)
    }

    @Test func aDebtRowCannotBeDeleted() throws {
        let db = try Self.db()
        #expect(!JadeDB.canDelete(db.transactions.first { $0.id == "d" }!))
        #expect(throws: (any Error).self) { try db.deletingPayment(id: "d") }
    }

    @Test func aDeletedBankPaymentIsNotSyncedAgain() throws {
        let db = try Self.db().deletingPayment(id: "c").db
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let plan = BankSync.plan(fetched: [
            FetchedTransaction(externalID: "x-1", date: "2026-11-06", merchant: "Spar", amount: 30, currency: "EUR", side: "DBIT", mcc: nil),
            FetchedTransaction(externalID: "x-2", date: "2026-11-08", merchant: "Spar", amount: 9, currency: "EUR", side: "DBIT", mcc: nil)],
            connection: cacc, db: db, classifier: Classifier())
        #expect(plan.transactions.map(\.externalID) == ["x-2"])
    }

    @Test func aDeletedPaymentIsNotImportedAgainButItsTwinIs() throws {
        let db = try Self.db().deletingPayment(id: "b").db
        // the same payment twice in the file: one was deleted, the second is a real second payment
        let csv = "Date;Description;Amount\n2026-11-05;Billa;-12,50\n2026-11-05;Billa;-12,50\n2026-11-09;Billa;-7,00\n"
        let rows = StatementImport.csv(csv)
        let p = StatementImport.preview(rows, columns: StatementImport.detect(rows), existing: db)
        #expect(p.duplicateCount == 1 && p.newCount == 2)
    }
}
