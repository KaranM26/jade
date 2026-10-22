import SwiftUI
import AuthenticationServices
import JadeCore

/// The bank rail's state, owned by the root view and shared by the connect
/// sheet and the Settings section. It sequences calls and holds what the
/// screens show; every decision it applies lives in `BankRail` / `BankSync`.
@MainActor @Observable
public final class BankModel {
    public enum Step: Equatable {
        case trust, signIn, pick
        case working(String)
        case done(String)
        case failed(String)
    }

    let client: CloudClient
    let api: BankAPI
    let config: SupabaseConfig

    var step: Step = .pick
    var session: CloudSession?
    var connections: [BankConnection] = []

    var country = "AT"
    var historyDays = BankSync.defaultHistoryDays
    var query = ""
    var banks: [BankListing] = []
    var loadingBanks = false
    var listError: String?

    var syncing = false
    /// The last thing a sync or disconnect had to say, shown under the list.
    var note: String?

    /// Called after anything lands in the store, so the root can rebuild the
    /// Overview from disk rather than trusting a copy held here.
    var onStoreChanged: () -> Void = {}

    public init(config: SupabaseConfig = .production, sessionStore: SessionStore = KeychainSessionStore()) {
        self.config = config
        self.client = CloudClient(config: config, store: sessionStore)
        self.api = BankAPI(client: client)
    }

    var filtered: [BankListing] { BankRail.filter(banks, query: query) }

    func refresh() async {
        session = await client.currentSession()
        connections = (try? DeviceStore.load())?.bankConnections ?? []
    }

    /// Where the connect sheet opens: trust before the first bank, then
    /// sign-in if needed, then the bank list.
    func begin() {
        if BankRail.needsTrustScreen(existing: connections) { step = .trust }
        else { afterTrust() }
    }

    func afterTrust() { step = session == nil ? .signIn : .pick }

    func signIn(email: String, password: String) async {
        step = .working("Signing in…")
        do {
            session = try await client.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
            step = .pick
        } catch {
            step = .failed(BankRail.message(for: error))
        }
    }

    func signOut() async {
        await client.signOut()
        session = nil
    }

    func loadBanks() async {
        loadingBanks = true; listError = nil
        defer { loadingBanks = false }
        do { banks = try await api.listBanks(country: country) }
        catch { banks = []; listError = BankRail.message(for: error) }
    }

    /// The whole round trip: consent URL → the bank, in a web-auth sheet →
    /// the bridge's redirect back → finalize → store → first sync.
    func connect(_ bank: BankListing, auth: WebAuthenticationSession) async {
        step = .working("Opening \(bank.name)…")
        let callback: URL
        do {
            let consent = try await api.connect(bankName: bank.name, country: country, redirectURL: config.bankCallbackURL)
            // `.shared`: the user's Safari session, so a bank that remembers
            // the device does not make them log in from scratch.
            callback = try await auth.authenticate(using: consent, callback: .customScheme(BankRail.callbackScheme),
                                                   preferredBrowserSession: .shared, additionalHeaderFields: [:])
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            step = .pick   // backing out is not a failure
            return
        } catch {
            step = .failed(BankRail.message(for: error))
            return
        }
        switch BankRail.parse(callback: callback) {
        case .code(let code): await finalize(code: code, bankName: bank.name)
        case .denied(let why): step = .failed("\(bank.name) did not grant access\(why.map { " (\($0))" } ?? ""). Nothing was connected.")
        case .invalid: step = .failed("The bank sent back something \(Brand.name) can't read. Nothing was connected.")
        }
    }

    private func finalize(code: String, bankName: String) async {
        step = .working("Getting your accounts from \(bankName)…")
        do {
            let accounts = try await api.finalize(code: code)
            guard !accounts.isEmpty else {
                step = .failed("Your bank didn't return any accounts. Nothing was connected — try again.")
                return
            }
            let db = try (DeviceStore.load() ?? DeviceStore.createEmpty())
                .upserting(bankConnections: accounts, userID: session?.userID)
            try DeviceStore.save(db)
            let newIDs = db.bankConnections.filter { c in accounts.contains { $0.accountUID == c.accountUID } }.compactMap(\.id)
            connections = db.bankConnections
            onStoreChanged()
            step = .working("Connected. Importing from \(bankName)…")
            let outcome = await runSync(only: newIDs)
            step = outcome.failures.isEmpty
                ? .done("\(bankName) is connected. \(Self.added(outcome))")
                : .failed("\(bankName) is connected, but the first import stopped: \(outcome.failures.joined(separator: "; "))")
        } catch {
            step = .failed(BankRail.message(for: error))
        }
    }

    /// Manual "Sync now", and the silent launch sync when data is 6h+ old.
    func sync(silently: Bool = false) async {
        guard !syncing, !connections.isEmpty, session != nil else { return }
        let outcome = await runSync(only: nil)
        if !silently || !outcome.failures.isEmpty {
            note = outcome.failures.isEmpty ? Self.added(outcome) : outcome.failures.joined(separator: "\n")
        }
    }

    private func runSync(only ids: [String]?) async -> BankSync.Outcome {
        syncing = true
        defer { syncing = false }
        guard let db = try? DeviceStore.load() else {
            return BankSync.Outcome(failures: ["The store on this device could not be opened."])
        }
        let (after, outcome) = await BankSync.run(db: db, source: api, userID: session?.userID,
                                                   historyDays: historyDays, connectionIDs: ids,
                                                   persist: { try DeviceStore.save($0) })
        connections = after.bankConnections
        if outcome.addedTransactions + outcome.addedIncomes > 0 || outcome.connectionsSynced > 0 { onStoreChanged() }
        return outcome
    }

    /// G10 · `refreshBalances`: the latest balance per account into the store. Signed in only;
    /// a failure keeps the cached balances and says so. Returns whether anything was written.
    var refreshingBalances = false
    @discardableResult
    func refreshBalances() async -> Bool {
        guard !refreshingBalances, session != nil, let db = (try? DeviceStore.load()) ?? nil else { return false }
        let uids = Savings.accounts(db).compactMap(\.accountUID)
        guard !uids.isEmpty else { return false }
        refreshingBalances = true
        defer { refreshingBalances = false }
        do {
            let fetched = try await api.balances(accountUIDs: uids)
            guard let fresh = (try? DeviceStore.load()) ?? nil else { return false }
            try DeviceStore.save(try fresh.settingBalances(fetched))
            onStoreChanged()
            return true
        } catch {
            note = BankRail.message(for: error)
            return false
        }
    }

    /// Web `removeBankConn`: imported transactions stay; the server-side cap
    /// slot is freed only with the consent's last account.
    func disconnect(_ id: String) async {
        do {
            guard let db = try DeviceStore.load() else { return }
            let forget = BankRail.sessionToForget(removing: id, from: db.bankConnections)
            let next = try db.removingBankConnection(id: id)
            try DeviceStore.save(next)
            connections = next.bankConnections
            onStoreChanged()
            if let forget { try? await api.forgetSession(forget) }
        } catch {
            note = BankRail.message(for: error)
        }
    }

    static func added(_ o: BankSync.Outcome) -> String {
        let n = o.addedTransactions + o.addedIncomes
        return n == 0 ? "Already up to date." : "\(n) new transaction\(n == 1 ? "" : "s") imported."
    }
}
