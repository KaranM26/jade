import Testing
import Foundation
@testable import JadeCore

// Every test in this suite installs a request handler on the ONE shared
// `StubURLProtocol` and reads back what it recorded, so they cannot run
// concurrently with each other — the same reason `DeviceStoreTests` is
// `.serialized`.
@Suite(.serialized)
struct CloudClientTests {

    static let anonKey = "anon-key"
    static let base = URL(string: "https://x.supabase.co")!
    static let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)

    static func makeClient(store: SessionStore = InMemorySessionStore(), now: @escaping @Sendable () -> Date = { fixedNow }) -> CloudClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config)
        return CloudClient(config: SupabaseConfig(url: base, anonKey: anonKey), store: store, session: session, now: now, consent: { _ in true })
    }

    static func jsonResponse(_ status: Int, _ object: Any) -> (Int, [String: String], Data) {
        (status, ["Content-Type": "application/json"], try! JSONSerialization.data(withJSONObject: object))
    }

    // MARK: - 1. signIn — password grant

    @Test("signIn posts the password grant with apikey and stores the session")
    func signInPostsPasswordGrant() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, [
                "access_token": "AT1", "token_type": "bearer", "expires_in": 3600,
                "refresh_token": "RT1", "user": ["id": "user-1", "email": "a@b.com"],
            ])
        }
        let store = InMemorySessionStore()
        let client = Self.makeClient(store: store)
        let s = try await client.signIn(email: "a@b.com", password: "secret")

        #expect(s.userID == "user-1")
        #expect(s.accessToken == "AT1")
        #expect(s.expiresAt == Self.fixedNow.addingTimeInterval(3600))

        let rec = StubURLProtocol.recorded
        #expect(rec.count == 1)
        #expect(rec[0].url.path == "/auth/v1/token")
        #expect(rec[0].url.query == "grant_type=password")
        #expect(rec[0].method == "POST")
        #expect(rec[0].headers["apikey"] == Self.anonKey)
        #expect(rec[0].headers["Content-Type"] == "application/json")
        let sentBody = try JSONSerialization.jsonObject(with: rec[0].body!) as! [String: String]
        #expect(sentBody["email"] == "a@b.com")
        #expect(sentBody["password"] == "secret")

        let stored = try #require(try store.load())
        #expect(stored.userID == "user-1")
    }

    // MARK: - A6. signUp

    @Test("signUp posts email, password and display_name; a session comes back signed in")
    func signUpWithSession() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["access_token": "AT9", "expires_in": 3600, "refresh_token": "RT9", "user": ["id": "u9", "email": "n@b.com"]])
        }
        let store = InMemorySessionStore()
        let s = try await Self.makeClient(store: store).signUp(email: "n@b.com", password: "Secret12", name: "Nia")
        #expect(s?.userID == "u9")
        #expect(try store.load()?.userID == "u9")
        let rec = StubURLProtocol.recorded
        #expect(rec.count == 1 && rec[0].url.path == "/auth/v1/signup" && rec[0].method == "POST" && rec[0].headers["apikey"] == Self.anonKey)
        let body = try JSONSerialization.jsonObject(with: rec[0].body!) as! [String: Any]
        #expect(body["email"] as? String == "n@b.com" && body["password"] as? String == "Secret12")
        #expect((body["data"] as? [String: String])?["display_name"] == "Nia")
    }

    @Test("signUp that needs the email confirmed returns nil and stores nothing")
    func signUpNeedsConfirmation() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["id": "u9", "email": "n@b.com", "confirmation_sent_at": "2026-10-24T10:00:00Z"]) }
        let store = InMemorySessionStore()
        let s = try await Self.makeClient(store: store).signUp(email: "n@b.com", password: "Secret12", name: "Nia")
        #expect(s == nil)
        #expect(try store.load() == nil)
    }

    @Test("signUp surfaces a GoTrue error")
    func signUpError() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(422, ["code": 422, "error_code": "user_already_exists", "msg": "User already registered"]) }
        await #expect(throws: CloudError.self) { _ = try await Self.makeClient().signUp(email: "n@b.com", password: "Secret12", name: "") }
    }

    @Test("password rules match what Supabase Auth requires")
    func passwordRules() {
        #expect(PasswordRules.all.map(\.label) == ["At least 8 characters", "One capital letter", "One lowercase letter", "One number", "One symbol"])
        #expect(PasswordRules.ok("Secret12!") && !PasswordRules.ok("Secret12") && !PasswordRules.ok("Secret12€") && !PasswordRules.ok("secret12!") && !PasswordRules.ok("SECRET12!") && !PasswordRules.ok("Secretxx!") && !PasswordRules.ok("Secr1!"))
        #expect(PasswordRules.all[0].test("Aa1😀😀ab"))   // 8 UTF-16 units, as JS counts
    }

    // MARK: - 2. signIn — the newer GoTrue error shape

    @Test("signIn surfaces the newer GoTrue error shape and stores nothing")
    func signInAuthErrorNewShape() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(400, ["code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"])
        }
        let store = InMemorySessionStore()
        let client = Self.makeClient(store: store)
        await #expect(throws: CloudError.auth("Invalid login credentials")) {
            _ = try await client.signIn(email: "a@b.com", password: "wrong")
        }
        #expect(try store.load() == nil)
    }

    // MARK: - 3. validAccessToken — refresh near expiry

    @Test("validAccessToken refreshes when the cached token is within 60s of expiring")
    func validAccessTokenRefreshesNearExpiry() async throws {
        StubURLProtocol.reset()
        let expiring = CloudSession(accessToken: "OLD", refreshToken: "OLDRT",
                                     expiresAt: Self.fixedNow.addingTimeInterval(30), userID: "user-1", email: nil)
        let store = InMemorySessionStore(expiring)
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["access_token": "NEW", "refresh_token": "NEWRT", "expires_in": 3600, "user": ["id": "user-1"]])
        }
        let client = Self.makeClient(store: store)
        let token = try await client.validAccessToken()
        #expect(token == "NEW")

        let rec = StubURLProtocol.recorded
        #expect(rec.count == 1)
        #expect(rec[0].url.query == "grant_type=refresh_token")
        let sentBody = try JSONSerialization.jsonObject(with: rec[0].body!) as! [String: String]
        #expect(sentBody["refresh_token"] == "OLDRT")

        let stored = try #require(try store.load())
        #expect(stored.accessToken == "NEW")
        #expect(stored.refreshToken == "NEWRT")
    }

    // MARK: - 4. invoke — headers, and exactly one refresh + retry on 401

    @Test("invoke sends bearer + apikey to /functions/v1/bank and retries once after a 401")
    func invokeRetriesOnceAfter401() async throws {
        StubURLProtocol.reset()
        let good = CloudSession(accessToken: "AT-OLD", refreshToken: "RT-OLD",
                                 expiresAt: Self.fixedNow.addingTimeInterval(3600), userID: "user-1", email: nil)
        let store = InMemorySessionStore(good)
        StubURLProtocol.handler = { req in
            if req.url!.path == "/functions/v1/bank" {
                let callNumber = StubURLProtocol.recorded.filter { $0.url.path == "/functions/v1/bank" }.count
                if callNumber == 1 { return Self.jsonResponse(401, ["message": "jwt expired"]) }
                return Self.jsonResponse(200, ["banks": []])
            }
            return Self.jsonResponse(200, ["access_token": "AT-NEW", "refresh_token": "RT-NEW", "expires_in": 3600, "user": ["id": "user-1"]])
        }
        let client = Self.makeClient(store: store)
        let data = try await client.invoke("bank", body: ["op": "list_banks", "country": "AT"])
        #expect((try JSONSerialization.jsonObject(with: data) as! [String: Any])["banks"] != nil)

        let rec = StubURLProtocol.recorded
        let functionCalls = rec.filter { $0.url.path == "/functions/v1/bank" }
        let refreshCalls = rec.filter { $0.url.path == "/auth/v1/token" }
        #expect(functionCalls.count == 2)
        #expect(refreshCalls.count == 1)
        #expect(functionCalls[0].method == "POST")
        #expect(functionCalls[0].headers["Authorization"] == "Bearer AT-OLD")
        #expect(functionCalls[0].headers["apikey"] == Self.anonKey)
        #expect(functionCalls[0].headers["Content-Type"] == "application/json")
        #expect(functionCalls[1].headers["Authorization"] == "Bearer AT-NEW")

        let stored = try #require(try store.load())
        #expect(stored.accessToken == "AT-NEW")
    }

    // MARK: - 5. invoke — no session, no request

    @Test("invoke throws notSignedIn without making any request when there is no session")
    func invokeWithNoSessionThrowsWithoutARequest() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, [String: String]()) }
        let client = Self.makeClient(store: InMemorySessionStore())
        await #expect(throws: CloudError.notSignedIn) {
            _ = try await client.invoke("bank", body: ["op": "list_banks"])
        }
        #expect(StubURLProtocol.recorded.isEmpty)
    }

    // MARK: - 6. BankAPI decoding

    static func makeBankAPI() -> BankAPI {
        let session = CloudSession(accessToken: "AT", refreshToken: "RT",
                                    expiresAt: Self.fixedNow.addingTimeInterval(3600), userID: "user-1", email: nil)
        return BankAPI(client: Self.makeClient(store: InMemorySessionStore(session)))
    }

    @Test("BankAPI.listBanks decodes {banks:[...]}")
    func listBanksDecodes() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["banks": [
                ["name": "Erste", "country": "AT", "logo": "https://x/logo.png"],
                ["name": "Revolut", "country": "AT"],
            ]])
        }
        let banks = try await Self.makeBankAPI().listBanks(country: "AT")
        #expect(banks.count == 2)
        #expect(banks[0] == BankListing(name: "Erste", country: "AT", logo: "https://x/logo.png"))
        #expect(banks[1].logo == nil)
    }

    @Test("BankAPI.finalize decodes {accounts:[...]} into BankConnection with accountUID and validUntil set")
    func finalizeDecodesBankConnection() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["accounts": [[
                "session_id": "sess-1", "account_uid": "acc-1", "bank_name": "Erste",
                "bank_country": "AT", "account_name": "Giro", "iban_masked": "····1234",
                "currency": "EUR", "account_type": "CACC", "account_usage": "PRIV",
                "valid_until": "2026-12-01T00:00:00.000Z",
            ]]])
        }
        let accounts = try await Self.makeBankAPI().finalize(code: "abc")
        #expect(accounts.count == 1)
        #expect(accounts[0].accountUID == "acc-1")
        #expect(accounts[0].validUntil == "2026-12-01T00:00:00.000Z")
        #expect(accounts[0].bankName == "Erste")
        #expect(accounts[0].sessionID == "sess-1")
    }

    @Test("BankAPI.fetchTransactions decodes a numeric mcc as a string")
    func fetchTransactionsNumericMCC() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["transactions": [[
                "external_id": "e1", "date": "2026-09-01", "merchant": "Shop",
                "amount": 12.5, "currency": "EUR", "side": "DBIT", "mcc": 5411,
            ]], "from": "2026-06-01"])
        }
        let (rows, from) = try await Self.makeBankAPI().fetchTransactions(accountUID: "acc-1", dateFrom: "2026-06-01")
        #expect(from == "2026-06-01")
        #expect(rows.count == 1)
        #expect(rows[0].mcc == "5411")
        #expect(rows[0].externalID == "e1")
    }

    @Test("a gate denial from the bank function throws .gate with its reason")
    func bankAPIGateDenial() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            Self.jsonResponse(200, ["error": "gate", "gate": ["ok": false, "reason": "upgrade", "tier": "free", "remaining": 0, "feature": "bank"]])
        }
        await #expect(throws: CloudError.gate(GateDenial(reason: "upgrade", tier: "free", remaining: 0, feature: "bank"))) {
            _ = try await Self.makeBankAPI().listBanks(country: "AT")
        }
    }

    // MARK: - 7. bankCallbackURL

    @Test("bankCallbackURL matches the redirect web/app.html uses on native")
    func bankCallbackURLMatchesWebBuild() {
        let config = SupabaseConfig(url: URL(string: "https://x.supabase.co")!, anonKey: "anon")
        #expect(config.bankCallbackURL.absoluteString == "https://x.supabase.co/functions/v1/bank-callback")
    }
}

// MARK: - The URLProtocol stub

/// Records every request it sees and answers with whatever `handler` returns.
/// State is process-global by construction (`URLProtocol` subclasses are
/// registered, not instantiated, by the caller) — guarded by a lock and
/// reset at the top of every test in this file.
// MARK: - ask-finly

extension CloudClientTests {
    static func signedInClient() -> CloudClient {
        makeClient(store: InMemorySessionStore(CloudSession(accessToken: "AT", refreshToken: "RT",
            expiresAt: fixedNow.addingTimeInterval(3600), userID: "u1", email: nil)))
    }

    @Test("ask-finly receives exactly question, history, context and lang — nothing else")
    func askSendsOnlyTheFourFields() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["text": "  You're on track.  "]) }
        let api = AskAPI(client: Self.signedInClient())
        let text = try await api.ask(question: "Am I on track?", history: [AskAPI.Turn(role: "user", text: "hi")], context: "CTX")
        #expect(text == "You're on track.")
        let rec = StubURLProtocol.recorded
        #expect(rec.count == 1)
        #expect(rec[0].url.path == "/functions/v1/ask-finly")
        let body = try JSONSerialization.jsonObject(with: rec[0].body!) as! [String: Any]
        #expect(Set(body.keys) == ["question", "history", "context", "lang"])
        #expect(body["context"] as? String == "CTX")
        #expect(body["lang"] as? String == "en")
    }

    @Test("a gate comes back as HTTP 200 and is thrown as .gate")
    func askGate() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["error": "gate", "gate": ["reason": "upgrade", "tier": "free", "remaining": 0, "feature": "chat"]]) }
        let api = AskAPI(client: Self.signedInClient())
        await #expect(throws: CloudError.gate(GateDenial(reason: "upgrade", tier: "free", remaining: 0, feature: "chat"))) {
            _ = try await api.ask(question: "q", history: [], context: "c")
        }
    }

    @Test("history keeps the last eight non-empty turns, each capped at 1500 chars")
    func askHistory() {
        let turns = (0..<12).map { AskAPI.Turn(role: $0 % 2 == 0 ? "user" : "ai", text: $0 == 10 ? "  " : String(repeating: "x", count: 2000)) }
        let h = AskAPI.history(turns)
        #expect(h.count == 7)
        #expect(h.allSatisfy { $0.text.count <= 1500 })
    }

    // MARK: A6 — OAuth

    @Test("PKCE: S256 challenge matches openssl (printf v | openssl dgst -sha256 -binary | base64url)")
    func pkceVector() {
        #expect(PKCE.challenge("dBjftJeZ4CVP-mTNHrOcS1bFzxpJtzwJ0rLyWZ7I7Mk") == "5S4QIycLG1Zy--NHvwnvuqf-9DhJz9JLLkEEvpm1bHU")
        let v = PKCE.verifier()
        #expect(v.count == 43 && !v.contains("=") && !v.contains("+") && !v.contains("/"))
        #expect(PKCE.verifier() != v)
    }

    @Test("the authorize URL names the provider, the app's login-callback and the S256 challenge")
    func oauthURL() {
        let u = Self.makeClient().oauthURL(.apple, challenge: "CH")
        let q = Dictionary(uniqueKeysWithValues: URLComponents(url: u, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        #expect(u.path == "/auth/v1/authorize")
        #expect(q == ["provider": "apple", "redirect_to": "com.karan.finly://login-callback", "code_challenge": "CH", "code_challenge_method": "s256"])
    }

    @Test("a ?code= return is exchanged with the verifier (grant_type=pkce) and stored")
    func oauthCode() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["access_token": "AT", "expires_in": 3600, "refresh_token": "RT", "user": ["id": "u-g", "email": "g@x.com"]]) }
        let store = InMemorySessionStore()
        let s = try await Self.makeClient(store: store).finishOAuth(URL(string: "com.karan.finly://login-callback?code=C0DE")!, verifier: "VER")
        #expect(s.userID == "u-g")
        let r = StubURLProtocol.recorded
        #expect(r.count == 1 && r[0].url.query == "grant_type=pkce")
        #expect((try JSONSerialization.jsonObject(with: r[0].body!) as! [String: String]) == ["auth_code": "C0DE", "code_verifier": "VER"])
        #expect(try store.load()?.userID == "u-g")
    }

    @Test("an implicit #access_token return trades its refresh token for a full session")
    func oauthImplicit() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["access_token": "AT2", "expires_in": 3600, "refresh_token": "RT2", "user": ["id": "u-a"]]) }
        _ = try await Self.makeClient().finishOAuth(URL(string: "com.karan.finly://login-callback#access_token=X&refresh_token=R1&expires_in=3600")!, verifier: "V")
        let r = StubURLProtocol.recorded
        #expect(r[0].url.query == "grant_type=refresh_token")
        #expect((try JSONSerialization.jsonObject(with: r[0].body!) as! [String: String]) == ["refresh_token": "R1"])
    }

    @Test("an error return or an empty one sends nothing and stores nothing")
    func oauthErrors() async throws {
        StubURLProtocol.reset()
        let store = InMemorySessionStore()
        let c = Self.makeClient(store: store)
        await #expect(throws: CloudError.self) { try await c.finishOAuth(URL(string: "com.karan.finly://login-callback?error=access_denied&error_description=User%20cancelled")!, verifier: "V") }
        await #expect(throws: CloudError.self) { try await c.finishOAuth(URL(string: "com.karan.finly://login-callback")!, verifier: "V") }
        #expect(StubURLProtocol.recorded.isEmpty)
        #expect(try store.load() == nil)
    }
}

final class StubURLProtocol: URLProtocol {
    struct Recorded: Sendable {
        let url: URL
        let method: String
        let headers: [String: String]
        let body: Data?
    }
    typealias Handler = @Sendable (URLRequest) -> (status: Int, headers: [String: String], body: Data)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _handler: Handler?
    nonisolated(unsafe) private static var _recorded: [Recorded] = []

    static var handler: Handler? {
        get { lock.lock(); defer { lock.unlock() }; return _handler }
        set { lock.lock(); defer { lock.unlock() }; _handler = newValue }
    }
    static var recorded: [Recorded] {
        lock.lock(); defer { lock.unlock() }; return _recorded
    }
    static func reset() {
        lock.lock(); _handler = nil; _recorded = []; lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        var headers: [String: String] = [:]
        for (k, v) in request.allHTTPHeaderFields ?? [:] { headers[k] = v }
        // URLSession hands the protocol the body as a STREAM, not `httpBody`,
        // once the request has gone through the session — `httpBody` reads
        // back nil even though the caller set it.
        let body = request.httpBody ?? Self.drain(request.httpBodyStream)
        let recorded = Recorded(url: url, method: request.httpMethod ?? "GET", headers: headers, body: body)

        Self.lock.lock()
        Self._recorded.append(recorded)
        let handler = Self._handler
        Self.lock.unlock()

        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        let (status, respHeaders, data) = handler(request)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: respHeaders)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func drain(_ stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buf, maxLength: buf.count)
            if read <= 0 { break }
            data.append(buf, count: read)
        }
        return data
    }
}
