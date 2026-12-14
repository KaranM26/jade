import Foundation

/// Port of the merge half of `syncBanks()` (`web/app.html:11756-11822`) as a
/// pure function, plus the small async runner that strings the network call
/// (`BankAPI.fetchTransactions`) and the persistence calls (`JadeDB.inserting`,
/// `settingLastSynced`, `DeviceStore.save`) together.
public enum BankSync {
    /// Banks book transactions days after their transaction date, so an
    /// incremental sync that started strictly from `last_synced` would miss
    /// anything booked late. Re-fetching this many days of overlap and
    /// dedupeing absorbs it (`web/app.html:11773-11778`).
    public static let overlapDays = 7
    /// `web/app.html:4104`.
    public static let historyOptions: [(days: Int, label: String)] = [
        (90, "3 months"), (365, "1 year"), (730, "2 years"), (1825, String(localized: "Max available")),
    ]
    public static let defaultHistoryDays = 365

    /// Fresh instances per call, deliberately — `ISO8601DateFormatter` and
    /// `DateFormatter` are not `Sendable`, and `JadeDB.isoNow` (`StoreWrite.swift`)
    /// makes the same choice for the same reason.
    static func parseISO(_ s: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: s) { return d }
        let noFraction = ISO8601DateFormatter()
        noFraction.formatOptions = [.withInternetDateTime]
        return noFraction.date(from: s)
    }

    /// Port of `web/app.html:11772-11781`. `lastSynced` is the connection's
    /// ISO instant, or nil for a first sync. Always answers in UTC, matching
    /// `.toISOString().slice(0,10)`.
    public static func dateFrom(lastSynced: String?, historyDays: Int, now: Date) -> String {
        let base: Date
        if let lastSynced, let parsed = parseISO(lastSynced) {
            base = parsed.addingTimeInterval(-Double(overlapDays) * 86400)
        } else {
            base = now.addingTimeInterval(-Double(historyDays) * 86400)
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: base)
    }

    public struct Plan: Sendable, Equatable {
        public var transactions: [NewTransaction]
        public var incomes: [NewIncome]
        public init(transactions: [NewTransaction] = [], incomes: [NewIncome] = []) {
            self.transactions = transactions; self.incomes = incomes
        }
    }

    /// The merge, pure. Mirrors the loop at `web/app.html:11786-11810` exactly,
    /// including its two dedupe layers:
    ///  - by `external_id`, when the fetched row has one — against existing
    ///    `source == "bank"` transactions (for DBIT and card-credit rows) or
    ///    existing incomes (for income rows);
    ///  - by `Classifier.dupKey`, when it does not — against ALL existing
    ///    transactions (`existingTxKeys()`, `web/app.html:9214`, not just bank
    ///    ones) for DBIT/card-credit rows, or against existing incomes' keys
    ///    built from (date, amount, label) for income rows.
    /// Native departs from the web here (B14, Karan 2026-12-14): a row without an id is a repeat
    /// only while a STORED copy is left to cover it, so two identical fetched rows insert twice
    /// on a first sync and not at all on a re-sync. Order is preserved as fetched.
    public static func plan(fetched: [FetchedTransaction], connection: BankConnection,
                             db: JadeDB, classifier: Classifier) -> Plan {
        var seenTx = Set(db.transactions.compactMap { t -> String? in
            guard t.source == "bank", let ext = t.externalID else { return nil }
            return ext
        }).union(db.deletedPayments.externalIDs)   // B5/B6: a payment the user deleted stays deleted
        var seenInc = Set(db.incomes.compactMap(\.externalID))
        // B14 (2026-12-14): rows without a bank id are matched one for one, not by "seen before" — two identical
        // payments in one fetch are two coffees. The store's copies cover re-fetched rows; nothing else does.
        var dupTx = RepeatMatcher(db.transactions.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) } + db.deletedPayments.keys)
        var dupInc = RepeatMatcher(db.incomes.map { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.label ?? "") })
        let isCard = connection.accountType == "CARD"

        var txRows: [NewTransaction] = []
        var incRows: [NewIncome] = []
        for t in fetched {
            let dupKey = Classifier.dupKey(date: t.date, amount: t.amount, merchant: t.merchant)
            if t.side == "DBIT" {
                if let ext = t.externalID { if seenTx.contains(ext) { continue } }
                else if dupTx.known(dupKey) { continue }
                if let ext = t.externalID { seenTx.insert(ext) }
                let category = Classifier.mccCategory(t.mcc) ?? classifier.classify(t.merchant)
                txRows.append(NewTransaction(date: t.date, merchant: t.merchant, amount: t.amount, category: category,
                                              source: "bank", currency: t.currency, externalID: t.externalID,
                                              txDate: t.txDate, bookedDate: t.bookingDate ?? t.valueDate))
            } else if isCard {
                // Credits on a CREDIT CARD are bill payments or refunds, never income -
                // the bill payment already left the current account, counting it here
                // would double-count. Keep it visible but excluded from all totals.
                if let ext = t.externalID { if seenTx.contains(ext) { continue } }
                else if dupTx.known(dupKey) { continue }
                if let ext = t.externalID { seenTx.insert(ext) }
                txRows.append(NewTransaction(date: t.date, merchant: t.merchant, amount: t.amount, category: "other",
                                              source: "bank", currency: t.currency, externalID: t.externalID, excluded: true,
                                              txDate: t.txDate, bookedDate: t.bookingDate ?? t.valueDate))
            } else {
                if let ext = t.externalID { if seenInc.contains(ext) { continue } }
                else if dupInc.known(dupKey) { continue }
                if let ext = t.externalID { seenInc.insert(ext) }
                incRows.append(NewIncome(date: t.date, label: t.merchant, amount: t.amount,
                                          currency: t.currency, externalID: t.externalID))
            }
        }
        return Plan(transactions: txRows, incomes: incRows)
    }

    /// Builds the classifier the way `classify()` reads its inputs in the JS:
    /// the profile's `merchant_rules` and the custom categories' keywords
    /// (categories with no keywords are skipped — they can never match).
    ///
    /// The web keeps `merchant_rules` in JSON insertion order and breaks a
    /// same-length tie by whichever rule was taught first; `JSONDecoder`
    /// cannot reproduce that (`Dictionary` iteration order is unspecified), so
    /// this sorts the pairs by key instead — deterministic, but not always the
    /// same winner the web would pick on an exact-length tie.
    public static func classifier(for db: JadeDB) -> Classifier {
        let rules = (db.profile?.merchantRules ?? [:])
            .sorted { $0.key < $1.key }
            .map { Classifier.MerchantRule(key: $0.key, category: $0.value) }
        let customs = db.customCategories.compactMap { cat -> Classifier.CustomRule? in
            guard let keywords = cat.keywords, !keywords.isEmpty else { return nil }
            return Classifier.CustomRule(key: cat.key, keywords: keywords)
        }
        // C2: the crowd answers already cached on this phone (looked up when signed in)
        var known: [String: String] = [:]
        for key in db.crowdEntries.keys { if let c = db.crowdCategory(key) { known[key] = c } }
        let crowd = known
        var c = Classifier(merchantRules: rules, customCategories: customs)
        if !crowd.isEmpty { c.crowd = { @Sendable k in crowd[k] } }
        return c
    }

    /// Mockable seam over `BankAPI.fetchTransactions` — `BankAPI` is a struct
    /// over `CloudClient` and stays as it is; this lets tests supply a stub.
    public protocol TransactionSource: Sendable {
        func fetchTransactions(accountUID: String, dateFrom: String) async throws -> (rows: [FetchedTransaction], from: String)
    }

    public struct Outcome: Sendable, Equatable {
        public var connectionsSynced: Int
        public var addedTransactions: Int
        public var addedIncomes: Int
        public var failures: [String]
        public init(connectionsSynced: Int = 0, addedTransactions: Int = 0,
                    addedIncomes: Int = 0, failures: [String] = []) {
            self.connectionsSynced = connectionsSynced; self.addedTransactions = addedTransactions
            self.addedIncomes = addedIncomes; self.failures = failures
        }
    }

    /// The runner. For each connection in `db.bankConnections` (or only
    /// `connectionIDs` when given): `dateFrom` → `source.fetchTransactions` →
    /// `plan` → `db.inserting(...)` → `db.settingLastSynced(...)` →
    /// `persist(db)` — in that order (with `fx`, rows in another currency are converted
    /// after the insert, as the web's `normalizeCurrencies` runs after an import), so a failure on a later connection keeps
    /// an earlier connection's rows both in memory and on disk.
    ///
    /// A `CloudError.gate` STOPS the whole run (web: "one denial covers every
    /// connection") and is recorded as a single failure `"gate: <reason>"`; no
    /// further connections are even fetched. Any other error is recorded in
    /// `failures` as `"<bank name>: <message>"` and the loop continues (web:
    /// `continue`). A connection with no `id` or no `accountUID` is skipped
    /// with a failure entry and never reaches the network.
    public static func run(db: JadeDB, source: any TransactionSource, userID: String?, historyDays: Int,
                            connectionIDs: [String]? = nil, now: @Sendable () -> Date = Date.init,
                            fx: (@Sendable () async -> [String: Double]?)? = nil,
                            persist: @Sendable (JadeDB) throws -> Void) async -> (db: JadeDB, outcome: Outcome) {
        var db = db
        var outcome = Outcome()
        let targets: [BankConnection]
        if let connectionIDs {
            let ids = Set(connectionIDs)
            targets = db.bankConnections.filter { $0.id.map(ids.contains) == true }
        } else {
            targets = db.bankConnections
        }

        for connection in targets {
            guard let id = connection.id, let accountUID = connection.accountUID else {
                outcome.failures.append(String(localized: "\(connection.bankName ?? "bank"): missing id or account_uid"))
                continue
            }
            do {
                let from = dateFrom(lastSynced: connection.lastSynced, historyDays: historyDays, now: now())
                let (rows, _) = try await source.fetchTransactions(accountUID: accountUID, dateFrom: from)
                let cls = classifier(for: db)
                let syncPlan = plan(fetched: rows, connection: connection, db: db, classifier: cls)
                let nowDate = now()
                var next = try db.inserting(transactions: syncPlan.transactions, incomes: syncPlan.incomes,
                                             userID: userID, now: nowDate)
                // A7: foreign rows in the base currency BEFORE debt links read their amounts (web order)
                if let fx, !(syncPlan.transactions.isEmpty && syncPlan.incomes.isEmpty), FX.hasForeign(next) {
                    next = try next.normalizingCurrencies(live: await fx()).db
                }
                next = try next.afterInsert().sortingCredits()   // credits the phone is sure about: refunds, own transfers, salary
                next = try next.settingLastSynced(connectionID: id, to: JadeDB.isoNow(nowDate))
                try persist(next)
                db = next
                outcome.connectionsSynced += 1
                outcome.addedTransactions += syncPlan.transactions.count
                outcome.addedIncomes += syncPlan.incomes.count
            } catch let CloudError.gate(denial) {
                outcome.failures.append("gate: \(denial.reason)")
                break
            } catch {
                outcome.failures.append("\(connection.bankName ?? "bank"): \(describe(error))")
                continue
            }
        }
        return (db, outcome)
    }

    private static func describe(_ error: Error) -> String {
        guard let cloudError = error as? CloudError else { return error.localizedDescription }
        switch cloudError {
        case .notSignedIn: return String(localized: "not signed in")
        case .http(let code, let body): return "http \(code): \(body)"
        case .auth(let message): return message
        case .gate(let denial): return "gate: \(denial.reason)"
        case .server(let message): return message
        case .decoding(let message): return message
        case .network(let message): return message
        case .consent(let p): return "consent: \(p.rawValue)"
        }
    }
}

extension BankAPI: BankSync.TransactionSource {}
