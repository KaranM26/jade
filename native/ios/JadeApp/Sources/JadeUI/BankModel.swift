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
    /// False until the Keychain has been read once, so the login gate never flashes at launch.
    var sessionKnown = false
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
        sessionKnown = true
        connections = (try? DeviceStore.load())?.bankConnections ?? []
    }

    /// Where the connect sheet opens: trust before the first bank, then
    /// sign-in if needed, then the bank list.
    func begin(renewing consent: Consent? = nil) {
        renewing = consent
        if BankRail.needsTrustScreen(existing: connections) { step = .trust }
        else { afterTrust() }
    }

    /// The consent a Reconnect is renewing (the banner's), or nil for a new bank. While it is set the
    /// flow skips the bank list and goes straight to that bank.
    var renewing: Consent?

    /// Reconnect: a fresh consent for the SAME bank. Nothing about the old connection changes unless
    /// the new one is approved (Security's rule, 2026-11-24).
    func renew(auth: WebAuthenticationSession) async {
        guard let r = renewing, let name = r.bank else { renewing = nil; step = .pick; return }
        await connect(name: name, country: r.country ?? country, renewing: r.sessionID, auth: auth)
    }

    func afterTrust() { step = session == nil ? .signIn : .pick }

    func signIn(email: String, password: String) async {
        step = .working(String(localized: "Signing in…"))
        do {
            session = try await client.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
            step = .pick
        } catch {
            step = .failed(BankRail.message(for: error))
        }
    }

    /// A6: an account from the phone. Returns what to say when the address must be confirmed
    /// first, or an error; nil once signed in.
    static let confirmEmail = String(localized: "Check your email to confirm your account, then sign in.")
    func signUp(email: String, password: String, name: String) async -> String? {
        let e = email.trimmingCharacters(in: .whitespaces)
        do {
            let n = name.trimmingCharacters(in: .whitespaces)
            guard let s = try await client.signUp(email: e, password: password, name: n.isEmpty ? String(e.split(separator: "@").first ?? "") : n) else {
                return Self.confirmEmail
            }
            session = s
            return nil
        } catch { return BankRail.message(for: error) }
    }

    /// A6: Continue with Google / Apple — the provider's page in a web-auth sheet, back on
    /// `login-callback`, exchanged with this phone's PKCE verifier. Nil on success or when the
    /// person backs out; otherwise what to say.
    func signIn(with provider: CloudClient.OAuthProvider, auth: WebAuthenticationSession) async -> String? {
        let verifier = PKCE.verifier()
        do {
            let back = try await auth.authenticate(using: client.oauthURL(provider, challenge: PKCE.challenge(verifier)),
                                                   callback: .customScheme(DeepLink.scheme),
                                                   preferredBrowserSession: .shared, additionalHeaderFields: [:])
            session = try await client.finishOAuth(back, verifier: verifier)
            return nil
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            return nil
        } catch { return BankRail.message(for: error) }
    }

    /// Sign in with Apple: Apple's own sheet has already run; this trades its token for a session.
    /// Nil on success or when the person backs out; otherwise what to say.
    func signInWithApple(_ result: Result<ASAuthorization, Error>, nonce: String) async -> String? {
        switch result {
        case .failure(let e):
            if let e = e as? ASAuthorizationError, e.code == .canceled { return nil }
            return BankRail.message(for: e)
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8)
            else { return String(localized: "Sign-in returned no session.") }
            do { session = try await client.signInWithApple(idToken: token, nonce: nonce); return nil }
            catch { return BankRail.message(for: error) }
        }
    }

    func signOut() async {
        await client.signOut()
        session = nil
        WidgetPublisher.clear()   // H6: a signed-out phone shows no numbers on its home screen
    }

    func loadBanks() async {
        loadingBanks = true; listError = nil
        defer { loadingBanks = false }
        do { banks = try await api.listBanks(country: country) }
        catch { banks = []; listError = BankRail.message(for: error) }
    }

    /// The whole round trip: consent URL → the bank, in a web-auth sheet →
    /// the bridge's redirect back → finalize → store → first sync. The redirect
    /// arrives one of two ways, whichever is first: inside the web-auth session,
    /// or — when the bank hands off to its own app — through `onOpenURL`
    /// (`receive(_:)`), which then closes the abandoned session.
    func connect(_ bank: BankListing, auth: WebAuthenticationSession) async {
        renewing = nil
        await connect(name: bank.name, country: country, renewing: nil, auth: auth)
    }

    private func connect(name: String, country: String, renewing old: String?, auth: WebAuthenticationSession) async {
        step = .working(String(localized: "Opening \(name)…"))
        let callback: URL
        do {
            let consent: URL
            do { consent = try await api.connect(bankName: name, country: country, redirectURL: config.bankCallbackURL) }
            catch let e where old != nil && BankRail.isCapDenial(e) {
                // The old session still fills a cap slot. Free THAT one only, only now that the cap has
                // refused, and try once more; a second refusal shows the normal limit message.
                try? await api.forgetSession(old!, releaseOnly: true)
                consent = try await api.connect(bankName: name, country: country, redirectURL: config.bankCallbackURL)
            }
            Self.savePending(BankRail.PendingConnect(bankName: name, startedAt: Date(), renewing: old))
            callback = try await withCheckedThrowingContinuation { c in
                waiting = c
                // `.shared`: the user's Safari session, so a bank that remembers
                // the device does not make them log in from scratch.
                authTask = Task {
                    do {
                        let url = try await auth.authenticate(using: consent, callback: .customScheme(BankRail.callbackScheme),
                                                              preferredBrowserSession: .shared, additionalHeaderFields: [:])
                        resume(.success(url))
                    } catch { resume(.failure(error)) }
                }
            }
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            Self.savePending(nil)
            renewing = nil
            step = .pick   // backing out is not a failure; a renewal backed out of leaves the old connection as it was
            return
        } catch {
            Self.savePending(nil)
            step = .failed(BankRail.message(for: error))
            return
        }
        await finish(callback, bankName: name, renewing: old)
    }

    /// The web-auth session's answer and `receive(_:)` race; the first wins.
    private var waiting: CheckedContinuation<URL, Error>?
    private var authTask: Task<Void, Never>?
    private func resume(_ result: Result<URL, Error>) {
        guard let c = waiting else { return }
        waiting = nil
        c.resume(with: result)
    }

    /// Whether a URL opened into the app is the bank return this device is
    /// waiting for. Anything else (no pending connect, too old, not a
    /// callback) is ignored, so a stray link can never reach `finalize`.
    func accepts(_ url: URL) -> Bool { BankRail.accepts(url, pending: Self.loadPending(), now: Date()) }

    /// Takes an accepted bank return (`accepts` first).
    func receive(_ url: URL) async {
        guard let pending = Self.loadPending(), BankRail.accepts(url, pending: pending, now: Date()) else { return }
        if waiting != nil {
            resume(.success(url))      // `connect` carries on from here
            authTask?.cancel()         // and the abandoned web-auth sheet goes away
            return
        }
        // A cold return: the app was relaunched while the bank's app was in front.
        step = .working(String(localized: "Getting your accounts from \(pending.bankName)…"))
        if session == nil { await refresh() }
        await finish(url, bankName: pending.bankName, renewing: pending.renewing)
    }

    private func finish(_ callback: URL, bankName: String, renewing old: String? = nil) async {
        Self.savePending(nil)
        switch BankRail.parse(callback: callback) {
        case .code(let code): await finalize(code: code, bankName: bankName, renewing: old)
        case .denied(let why): step = .failed(String(localized: "\(bankName) did not grant access\(why.map { " (\($0))" } ?? ""). Nothing was connected."))
        case .invalid: step = .failed(String(localized: "The bank sent back something \(Brand.name) can't read. Nothing was connected."))
        }
    }

    private static let pendingKey = "jade_bank_pending"
    static func loadPending() -> BankRail.PendingConnect? {
        UserDefaults.standard.data(forKey: pendingKey).flatMap { try? JSONDecoder().decode(BankRail.PendingConnect.self, from: $0) }
    }
    static func savePending(_ p: BankRail.PendingConnect?) {
        if let p { UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: pendingKey) }
        else { UserDefaults.standard.removeObject(forKey: pendingKey) }
    }

    private func finalize(code: String, bankName: String, renewing old: String? = nil) async {
        step = .working(String(localized: "Getting your accounts from \(bankName)…"))
        do {
            let accounts = try await api.finalize(code: code)
            guard !accounts.isEmpty else {
                step = .failed(String(localized: "Your bank didn't return any accounts. Nothing was connected — try again."))
                return
            }
            let db = try (DeviceStore.load() ?? DeviceStore.createEmpty())
                .upserting(bankConnections: accounts, userID: session?.userID, renewing: old)
            try DeviceStore.save(db)
            let newIDs = db.bankConnections.filter { c in accounts.contains { $0.accountUID == c.accountUID } }.compactMap(\.id)
            connections = db.bankConnections
            renewing = nil
            onStoreChanged()
            // the renewed session's last account moved to the new one: free its cap slot so the ledger is exact (idempotent)
            if let old, !db.bankConnections.contains(where: { $0.sessionID == old }) { try? await api.forgetSession(old) }
            step = .working(String(localized: "Connected. Importing from \(bankName)…"))
            let outcome = await runSync(only: newIDs)
            step = outcome.failures.isEmpty
                ? .done(String(localized: "\(bankName) is connected. \(Self.added(outcome))"))
                : .failed(String(localized: "\(bankName) is connected, but the first import stopped: \(outcome.failures.joined(separator: "; "))"))
        } catch {
            step = .failed(BankRail.message(for: error))
        }
    }

    /// Manual "Sync now", and the silent launch sync when data is 6h+ old.
    func sync(silently: Bool = false) async {
        guard !syncing, !connections.isEmpty, session != nil, !Demo.isOn else { return }   // A4: the demo's banks are canned
        let outcome = await runSync(only: nil)
        if !silently || !outcome.failures.isEmpty {
            note = outcome.failures.isEmpty ? Self.added(outcome) : outcome.failures.joined(separator: "\n")
        }
    }

    private func runSync(only ids: [String]?) async -> BankSync.Outcome {
        syncing = true
        defer { syncing = false }
        guard let db = try? DeviceStore.load() else {
            return BankSync.Outcome(failures: [String(localized: "The store on this device could not be opened.")])
        }
        let (after, outcome) = await BankSync.run(db: db, source: api, userID: session?.userID,
                                                   historyDays: historyDays, connectionIDs: ids,
                                                   fx: { await FXRates.shared.current() },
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
        guard !refreshingBalances, session != nil, !Demo.isOn, let db = (try? DeviceStore.load()) ?? nil else { return false }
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
        return n == 0 ? String(localized: "Already up to date.") : n == 1 ? String(localized: "1 new transaction imported.") : String(localized: "\(n) new transactions imported.")
    }
}
