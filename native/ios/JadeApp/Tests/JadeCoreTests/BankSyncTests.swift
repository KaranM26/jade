import Testing
import Foundation
@testable import JadeCore

// BankSync ports the merge half of `syncBanks()` (`web/app.html:11756-11822`).
// Fixtures here are small literal JSON objects built straight from JadeDB's
// own shape — the big migration-vector fixture is for the import pipeline,
// not this — because what these tests need is precise control over existing
// rows' `source`/`external_id`/date/amount/merchant, one field at a time.

struct BankSyncTests {

    static func db(_ json: String) throws -> JadeDB {
        try JadeDB(plaintext: Data(json.utf8))
    }

    // ── 1. dateFrom ──────────────────────────────────────────────────────

    @Test("dateFrom subtracts the overlap window from last_synced, in UTC")
    func dateFromIncremental() {
        let now = Vectors.instant("2026-09-11T00:00:00Z")!
        let from = BankSync.dateFrom(lastSynced: "2026-09-04T10:00:00.000Z", historyDays: 365, now: now)
        #expect(from == "2026-08-28")
    }

    @Test("dateFrom with no last_synced reaches back historyDays from now")
    func dateFromFirstSync() {
        let now = Vectors.instant("2026-09-11T12:00:00Z")!
        let from = BankSync.dateFrom(lastSynced: nil, historyDays: 365, now: now)
        #expect(from == "2025-09-11")
    }

    // ── 2. classification ────────────────────────────────────────────────

    @Test("a DBIT row is classified by MCC first")
    func classifiesByMCC() throws {
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Zzz Unknown",
                                           amount: -10, currency: "EUR", side: "DBIT", mcc: "5411")]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.transactions.first?.category == "groceries")
    }

    @Test("a DBIT row with no MCC falls back to the keyword map")
    func classifiesByKeywordWhenNoMCC() throws {
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Billa Dankt 123",
                                           amount: -10, currency: "EUR", side: "DBIT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.transactions.first?.category == "groceries")
    }

    @Test("an unmatched merchant with no MCC lands in other")
    func classifiesUnknownAsOther() throws {
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Zzz Totally Unknown Co",
                                           amount: -10, currency: "EUR", side: "DBIT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.transactions.first?.category == "other")
    }

    // ── 3. CRDT branch: card vs ordinary account ─────────────────────────

    @Test("a CRDT row on a CARD connection is an excluded transaction, not income")
    func crdtOnCardIsExcludedTransaction() throws {
        let card = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CARD")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Bill Payment",
                                           amount: 100, currency: "EUR", side: "CRDT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: card, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.incomes.isEmpty)
        let row = try #require(plan.transactions.first)
        #expect(row.category == "other")
        #expect(row.excluded == true)
        #expect(row.source == "bank")
    }

    @Test("a CRDT row on an ordinary account is income, labelled with the merchant")
    func crdtOnOrdinaryAccountIsIncome() throws {
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Employer GmbH",
                                           amount: 3000, currency: "EUR", side: "CRDT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.transactions.isEmpty)
        let row = try #require(plan.incomes.first)
        #expect(row.label == "Employer GmbH")
        #expect(row.amount == 3000)
    }

    // ── 4. dedupe by external_id ─────────────────────────────────────────

    @Test("external_id dedupe only counts existing source=='bank' transactions")
    func externalIDDedupeOnlyCountsBankSource() throws {
        let existing = """
        {"profiles":[],"custom_categories":[],
         "transactions":[
           {"id":"t1","date":"2026-08-01","amount":-5,"category":"other","merchant":"A","source":"bank","external_id":"ext-1"},
           {"id":"t2","date":"2026-08-01","amount":-5,"category":"other","merchant":"B","external_id":"ext-2"}
         ],
         "incomes":[]}
        """
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [
            FetchedTransaction(externalID: "ext-1", date: "2026-09-01", merchant: "A again",
                                amount: -5, currency: "EUR", side: "DBIT", mcc: nil),
            FetchedTransaction(externalID: "ext-2", date: "2026-09-01", merchant: "B again",
                                amount: -5, currency: "EUR", side: "DBIT", mcc: nil),
        ]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: try Self.db(existing), classifier: Classifier())
        #expect(plan.transactions.count == 1, "ext-1 is a duplicate of an existing BANK row; ext-2 is not, because its match is not source=='bank'")
        #expect(plan.transactions.first?.externalID == "ext-2")
    }

    // ── 5. dedupe by dup key when external_id is nil ─────────────────────

    @Test("dup-key dedupe blocks a fetched row matching an existing manual transaction")
    func dupKeyDedupeBlocksManualMatch() throws {
        let existing = """
        {"profiles":[],"custom_categories":[],
         "transactions":[{"id":"t1","date":"2026-09-01","amount":-12.5,"category":"groceries","merchant":"Spar"}],
         "incomes":[]}
        """
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "  spar  ",
                                           amount: -12.50, currency: "EUR", side: "DBIT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: try Self.db(existing), classifier: Classifier())
        #expect(plan.transactions.isEmpty)
    }

    @Test("income dup-key dedupe matches on (date, amount, label)")
    func incomeDupKeyDedupeBlocksMatch() throws {
        let existing = """
        {"profiles":[],"custom_categories":[],"transactions":[],
         "incomes":[{"id":"i1","date":"2026-09-02","amount":50,"label":"Employer"}]}
        """
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-02", merchant: "Employer",
                                           amount: 50, currency: "EUR", side: "CRDT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: try Self.db(existing), classifier: Classifier())
        #expect(plan.incomes.isEmpty)
    }

    // ── 6. two identical fetched rows are two payments (B14, Karan 2026-12-14) ───────────

    @Test("two identical fetched rows without an id are two payments; a re-sync adds none")
    func identicalFetchedRowsAreTwoPayments() throws {
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let row = FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Same Merchant",
                                      amount: -20, currency: "EUR", side: "DBIT", mcc: nil)
        let plan = BankSync.plan(fetched: [row, row], connection: cacc, db: JadeDB.empty(), classifier: Classifier())
        #expect(plan.transactions.count == 2)
        let stored = try JadeDB.empty().inserting(transactions: plan.transactions, incomes: [], userID: nil)
        let again = BankSync.plan(fetched: [row, row], connection: cacc, db: stored, classifier: Classifier())
        #expect(again.transactions.isEmpty)
        let oneMore = BankSync.plan(fetched: [row, row, row], connection: cacc, db: stored, classifier: Classifier())
        #expect(oneMore.transactions.count == 1)
    }

    // ── 7. a taught merchant rule beats the built-in keyword map ─────────

    @Test("classifier(for:) prefers the profile's merchant rule over the keyword map")
    func merchantRuleWinsOverKeywordMap() throws {
        let existing = """
        {"profiles":[{"income":3000,"invest_goal":0,"cycle_day":1,"merchant_rules":{"billa":"gifting"}}],
         "custom_categories":[],"transactions":[],"incomes":[]}
        """
        let db = try Self.db(existing)
        let classifier = BankSync.classifier(for: db)
        let cacc = BankConnection(bankName: "Test Bank", lastSynced: nil, accountType: "CACC")
        let fetched = [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Billa Dankt 123",
                                           amount: -10, currency: "EUR", side: "DBIT", mcc: nil)]
        let plan = BankSync.plan(fetched: fetched, connection: cacc, db: db, classifier: classifier)
        #expect(plan.transactions.first?.category == "gifting")
    }

    // ── 8. the runner ─────────────────────────────────────────────────────

    /// Sequential stub: connection N's `fetchTransactions` call answers with
    /// `steps[N]`. An actor because `TransactionSource` requires `Sendable`
    /// and calls are awaited one at a time inside `run`'s loop anyway.
    actor StubSource: BankSync.TransactionSource {
        private(set) var calledAccountUIDs: [String] = []
        private var index = 0
        private let steps: [@Sendable () async throws -> (rows: [FetchedTransaction], from: String)]
        init(steps: [@Sendable () async throws -> (rows: [FetchedTransaction], from: String)]) { self.steps = steps }
        func fetchTransactions(accountUID: String, dateFrom: String) async throws -> (rows: [FetchedTransaction], from: String) {
            calledAccountUIDs.append(accountUID)
            defer { index += 1 }
            return try await steps[index]()
        }
    }

    /// Records every `persist` call, guarded by a lock — `persist` is a plain
    /// synchronous `@Sendable` closure, not `async`, so an actor cannot back it.
    final class PersistLog: @unchecked Sendable {
        private let lock = NSLock()
        private var saved: [JadeDB] = []
        func record(_ db: JadeDB) { lock.lock(); saved.append(db); lock.unlock() }
        var all: [JadeDB] { lock.lock(); defer { lock.unlock() }; return saved }
    }

    static let twoConnections = """
    {"profiles":[],"custom_categories":[],"transactions":[],"incomes":[],
     "bank_connections":[
       {"id":"conn-1","account_uid":"acct-1","bank_name":"Bank One","account_type":"CACC"},
       {"id":"conn-2","account_uid":"acct-2","bank_name":"Bank Two","account_type":"CACC"}
     ]}
    """

    @Test("a failure on the second connection keeps the first connection's rows, persisted")
    func secondConnectionFailureKeepsFirst() async throws {
        let db = try Self.db(Self.twoConnections)
        let source = StubSource(steps: [
            { (rows: [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Coffee",
                                          amount: -5, currency: "EUR", side: "DBIT", mcc: nil)], from: "2026-08-01") },
            { throw CloudError.server("boom") },
        ])
        let persistLog = PersistLog()
        let now = Vectors.instant("2026-09-11T00:00:00Z")!
        let (result, outcome) = await BankSync.run(db: db, source: source, userID: "u1", historyDays: 365,
                                                     now: { now }, persist: { persistLog.record($0) })
        #expect(outcome.connectionsSynced == 1)
        #expect(outcome.addedTransactions == 1)
        #expect(outcome.failures.count == 1)
        #expect(outcome.failures.first?.hasPrefix("Bank Two:") == true)
        #expect(result.transactions.count == 1)
        #expect(result.bankConnections.first { $0.id == "conn-1" }?.lastSynced != nil)
        #expect(result.bankConnections.first { $0.id == "conn-2" }?.lastSynced == nil)
        #expect(persistLog.all.count == 1, "persist runs once, after the connection that succeeded")
        #expect(await source.calledAccountUIDs == ["acct-1", "acct-2"])
    }

    @Test("a gate denial stops the run before the next connection is even fetched")
    func gateDenialStopsRun() async throws {
        let db = try Self.db(Self.twoConnections)
        let source = StubSource(steps: [
            { throw CloudError.gate(GateDenial(reason: "upgrade", tier: "free", remaining: 0, feature: "bank")) },
            { (rows: [FetchedTransaction(externalID: nil, date: "2026-09-01", merchant: "Never",
                                          amount: -5, currency: "EUR", side: "DBIT", mcc: nil)], from: "2026-08-01") },
        ])
        let persistLog = PersistLog()
        let now = Vectors.instant("2026-09-11T00:00:00Z")!
        let (result, outcome) = await BankSync.run(db: db, source: source, userID: "u1", historyDays: 365,
                                                     now: { now }, persist: { persistLog.record($0) })
        #expect(outcome.connectionsSynced == 0)
        #expect(outcome.failures.count == 1)
        #expect(outcome.failures.first?.hasPrefix("gate:") == true)
        #expect(result.transactions.isEmpty)
        #expect(persistLog.all.isEmpty)
        #expect(await source.calledAccountUIDs == ["acct-1"], "the second connection is never fetched")
    }
}
