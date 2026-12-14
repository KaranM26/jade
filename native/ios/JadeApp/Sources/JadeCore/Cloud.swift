import Foundation
import CryptoKit
import Security

// ══════════════════════════════════════════════════════════════════════
// A dependency-free client for Supabase Auth (GoTrue) and edge functions,
// so the native app can call `bank` the same way `web/app.html` does —
// no third-party SDK, `URLSession` only.
// ══════════════════════════════════════════════════════════════════════

public struct SupabaseConfig: Sendable {
    public let url: URL
    public let anonKey: String
    public init(url: URL, anonKey: String) { self.url = url; self.anonKey = anonKey }

    /// The exact address `connectBank()` in `web/app.html` hands Enable Banking
    /// on native (Safari cannot land on a custom scheme, so the bank redirects
    /// here first, and this function bounces into the app via a deep link).
    public var bankCallbackURL: URL { url.appendingPathComponent("functions/v1/bank-callback") }
}

public struct CloudSession: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAt: Date
    public var userID: String
    public var email: String?

    public init(accessToken: String, refreshToken: String, expiresAt: Date, userID: String, email: String?) {
        self.accessToken = accessToken; self.refreshToken = refreshToken
        self.expiresAt = expiresAt; self.userID = userID; self.email = email
    }

    public func isExpiring(within seconds: TimeInterval = 60, now: Date = Date()) -> Bool {
        expiresAt.timeIntervalSince(now) <= seconds
    }
}

public protocol SessionStore: Sendable {
    func load() throws -> CloudSession?
    func save(_ s: CloudSession) throws
    func clear() throws
}

/// A session store that lives only for the life of the process — the default
/// for tests, and for callers that supply their own persistence.
public final class InMemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var session: CloudSession?
    public init(_ session: CloudSession? = nil) { self.session = session }
    public func load() throws -> CloudSession? { lock.lock(); defer { lock.unlock() }; return session }
    public func save(_ s: CloudSession) throws { lock.lock(); defer { lock.unlock() }; session = s }
    public func clear() throws { lock.lock(); defer { lock.unlock() }; session = nil }
}

/// One generic-password Keychain item holding the JSON-encoded session.
///
/// A DIFFERENT service/account from `DeviceStore`'s device secret, so the two
/// Keychain items never collide — this one is the cloud session, that one is
/// the local store's encryption key, and losing one must never touch the other.
public final class KeychainSessionStore: SessionStore, @unchecked Sendable {
    static let service = "app.finly.mobile.cloud"
    static let account = "session"
    public init() {}

    public func load() throws -> CloudSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else {
            throw CloudError.network(String(localized: "keychain load failed (\(status))"))
        }
        do { return try JSONDecoder().decode(CloudSession.self, from: data) }
        catch { throw CloudError.decoding(String(localized: "stored session: \(error)")) }
    }

    public func save(_ s: CloudSession) throws {
        let data = try JSONEncoder().encode(s)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw CloudError.network(String(localized: "keychain save failed (\(status))")) }
    }

    public func clear() throws {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
        ] as CFDictionary)
    }
}

public struct GateDenial: Codable, Sendable, Equatable {
    public let reason: String
    public let tier: String?
    public let remaining: Int?
    public let feature: String?
    /// ISO date the window reopens — sent on denials only.
    public var resets: String? = nil
}

public enum CloudError: Error, Equatable {
    case notSignedIn
    case http(Int, String)
    case auth(String)
    case gate(GateDenial)
    case server(String)
    case decoding(String)
    case network(String)
    /// D-legal-5: this AI path is not allowed on this device; nothing was sent.
    case consent(AiConsent.Path)
}

public actor CloudClient {
    private let config: SupabaseConfig
    private let store: SessionStore
    private let session: URLSession
    private let now: @Sendable () -> Date

    private var cachedSession: CloudSession?
    private var loadedFromStore = false

    /// D-legal-5: whether an AI path is allowed on this device. Tests pass their own.
    public nonisolated let consent: @Sendable (AiConsent.Path) -> Bool

    public init(config: SupabaseConfig, store: SessionStore, session: URLSession = .shared,
                now: @escaping @Sendable () -> Date = Date.init,
                consent: @escaping @Sendable (AiConsent.Path) -> Bool = { AiConsent.isAllowed($0) }) {
        self.config = config; self.store = store; self.session = session; self.now = now; self.consent = consent
    }

    /// Loads from `store` on first call, then answers from the actor's own
    /// cache — the store is the source of truth, not something re-read on
    /// every call.
    public func currentSession() -> CloudSession? {
        if Demo.isOn { return Demo.session }   // A4: never cached, never saved
        if !loadedFromStore {
            cachedSession = try? store.load()
            loadedFromStore = true
        }
        return cachedSession
    }

    public func signIn(email: String, password: String) async throws -> CloudSession {
        if Demo.isOn { throw CloudError.auth(Self.demoNote) }
        let req = try tokenRequest(grantType: "password", body: ["email": email, "password": password])
        let (data, http) = try await send(req)
        let s = try decodeSession(data: data, http: http)
        cachedSession = s
        loadedFromStore = true
        try store.save(s)
        return s
    }

    /// `sb.auth.signUp` as index.html calls it, with the display name in the user's metadata.
    /// nil when the project wants the address confirmed first: there is no session yet, and the
    /// caller says "check your email" (the web's `auth.confirmEmail`).
    public func signUp(email: String, password: String, name: String) async throws -> CloudSession? {
        if Demo.isOn { throw CloudError.auth(Self.demoNote) }
        var req = URLRequest(url: config.url.appendingPathComponent("auth/v1/signup"))
        req.httpMethod = "POST"
        req.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password, "data": ["display_name": name]])
        let (data, http) = try await send(req)
        if http.statusCode == 422 { throw CloudError.auth(authErrorMessage(data)) }   // the server's own reason: weak password, address already registered
        if (200..<300).contains(http.statusCode),
           (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["access_token"] == nil { return nil }
        let s = try decodeSession(data: data, http: http)
        cachedSession = s
        loadedFromStore = true
        try store.save(s)
        return s
    }

    /// A6 — Continue with Google / Apple: index.html's `signInWithOAuth` with
    /// `skipBrowserRedirect`, done by hand. The provider's page opens in a web-auth sheet and
    /// returns to `login-callback` (already allowed in Supabase Auth for the Capacitor app).
    /// PKCE, so the code that comes back is useless without the verifier kept on this phone.
    public enum OAuthProvider: String, Sendable { case google, apple }
    /// The one switch for the Apple and Google buttons (App Review 4.8: Apple wherever Google is).
    /// On since 2026-12-13 (Karan: "add the login via google and apple id"). Apple signs in
    /// natively (`signInWithApple`), not through the web sheet: Supabase's Apple provider needs
    /// only this app's bundle id as a client id for that, no Services ID or rotating secret.
    public static let appleEnabled = true
    public static let loginCallback = URL(string: "com.karan.finly://login-callback")!

    public nonisolated func oauthURL(_ provider: OAuthProvider, challenge: String) -> URL {
        var c = URLComponents(url: config.url.appendingPathComponent("auth/v1/authorize"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "provider", value: provider.rawValue),
                        URLQueryItem(name: "redirect_to", value: Self.loginCallback.absoluteString),
                        URLQueryItem(name: "code_challenge", value: challenge),
                        URLQueryItem(name: "code_challenge_method", value: "s256")]
        return c.url!
    }

    /// The return, either shape the web's handler accepts: a PKCE `?code=` (exchanged with the
    /// verifier), or an implicit `#access_token=…&refresh_token=…` (the refresh token is traded
    /// for a full session, so the user id and email come from GoTrue rather than the URL).
    public func finishOAuth(_ callback: URL, verifier: String) async throws -> CloudSession {
        if Demo.isOn { throw CloudError.auth(Self.demoNote) }
        let c = URLComponents(url: callback, resolvingAgainstBaseURL: false)
        let q = Dictionary((c?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        var h = URLComponents(); h.query = c?.fragment
        let f = Dictionary((h.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        if let e = q["error_description"] ?? f["error_description"] { throw CloudError.auth(e) }
        let req: URLRequest
        if let code = q["code"], !code.isEmpty {
            req = try tokenRequest(grantType: "pkce", body: ["auth_code": code, "code_verifier": verifier])
        } else if let r = f["refresh_token"], !r.isEmpty {
            req = try tokenRequest(grantType: "refresh_token", body: ["refresh_token": r])
        } else { throw CloudError.auth(String(localized: "Sign-in returned no session.")) }
        let (data, http) = try await send(req)
        let s = try decodeSession(data: data, http: http)
        cachedSession = s
        loadedFromStore = true
        try store.save(s)
        return s
    }

    /// Sign in with Apple, native: Apple's sheet hands back a signed identity token, and GoTrue
    /// trades it for a session (`signInWithIdToken`). `nonce` is the raw value; Apple was given
    /// its SHA-256 (`AppleNonce.hashed`), and GoTrue checks the token carries that hash, so a
    /// token lifted from elsewhere cannot be replayed here.
    public func signInWithApple(idToken: String, nonce: String) async throws -> CloudSession {
        if Demo.isOn { throw CloudError.auth(Self.demoNote) }
        let req = try tokenRequest(grantType: "id_token", body: ["provider": "apple", "id_token": idToken, "nonce": nonce])
        let (data, http) = try await send(req)
        let s = try decodeSession(data: data, http: http)
        cachedSession = s
        loadedFromStore = true
        try store.save(s)
        return s
    }

    /// Clears the session everywhere first — a failed logout call must never
    /// leave the app looking signed in. Best-effort: the token is one-time use
    /// on the wire either way once the store is cleared.
    public func signOut() async {
        if Demo.isOn { return }   // the real session (if any) is not the demo's to remove
        let token = currentSession()?.accessToken
        cachedSession = nil
        loadedFromStore = true
        try? store.clear()
        guard let token else { return }
        var req = URLRequest(url: config.url.appendingPathComponent("auth/v1/logout"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        _ = try? await send(req)
    }

    /// Refreshes when the cached token is expiring within 60s. Throws
    /// `.notSignedIn` when there is no session to refresh.
    public func validAccessToken() async throws -> String {
        guard let s = currentSession() else { throw CloudError.notSignedIn }
        if !s.isExpiring(now: now()) { return s.accessToken }
        return try await refresh(using: s).accessToken
    }

    /// `POST {url}/functions/v1/{function}`. A single retry after a forced
    /// refresh on 401 — never more than one, so a function that is simply
    /// broken cannot spin the client in a refresh loop.
    public func invoke(_ function: String, body: [String: Any]) async throws -> Data {
        if Demo.isOn { return Demo.respond(function, body: body) }   // A4: canned, never sent
        // D-legal-5: the one gate. Refused before any request is built, for every caller.
        if let p = AiConsent.path(for: function), !consent(p) { throw CloudError.consent(p) }
        let token = try await validAccessToken()
        let (data, http) = try await send(try functionRequest(function: function, body: body, token: token))
        if http.statusCode == 401 {
            guard let s = currentSession() else { throw CloudError.notSignedIn }
            let refreshed = try await refresh(using: s)
            let (data2, http2) = try await send(try functionRequest(function: function, body: body, token: refreshed.accessToken))
            guard (200..<300).contains(http2.statusCode) else {
                throw CloudError.http(http2.statusCode, String(data: data2, encoding: .utf8) ?? "")
            }
            return data2
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CloudError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    static let demoNote = String(localized: "Signing in is off in the demo. Leave the demo first.")

    // MARK: - GoTrue plumbing

    @discardableResult
    private func refresh(using s: CloudSession) async throws -> CloudSession {
        let req = try tokenRequest(grantType: "refresh_token", body: ["refresh_token": s.refreshToken])
        let (data, http) = try await send(req)
        do {
            let new = try decodeSession(data: data, http: http)
            cachedSession = new
            loadedFromStore = true
            try store.save(new)
            return new
        } catch let e as CloudError {
            if case .auth = e {
                cachedSession = nil
                loadedFromStore = true
                try? store.clear()
            }
            throw e
        }
    }

    private func tokenRequest(grantType: String, body: [String: String]) throws -> URLRequest {
        var comps = URLComponents(url: config.url.appendingPathComponent("auth/v1/token"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "grant_type", value: grantType)]
        var req = URLRequest(url: comps.url!)
        req.httpMethod = "POST"
        req.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }

    private func functionRequest(function: String, body: [String: Any], token: String) throws -> URLRequest {
        var req = URLRequest(url: config.url.appendingPathComponent("functions/v1/\(function)"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }

    private func send(_ req: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw CloudError.network(String(localized: "no HTTP response")) }
            return (data, http)
        } catch let e as CloudError { throw e }
        catch { throw CloudError.network(error.localizedDescription) }
    }

    private struct GoTrueUser: Decodable { let id: String; let email: String? }
    private struct GoTrueTokenResponse: Decodable {
        let access_token: String
        let refresh_token: String
        let expires_in: Double?
        let expires_at: Double?
        let user: GoTrueUser?
    }
    private struct GoTrueAuthError: Decodable {
        let error: String?
        let error_description: String?
        let code: Int?
        let error_code: String?
        let msg: String?
    }

    private func authErrorMessage(_ data: Data) -> String {
        guard let e = try? JSONDecoder().decode(GoTrueAuthError.self, from: data) else { return String(localized: "Sign-in failed") }
        return e.error_description ?? e.msg ?? e.error ?? String(localized: "Sign-in failed")
    }

    /// Decodes a GoTrue token response, or throws `.auth` for the two 400/401
    /// error shapes GoTrue is known to send, or `.http` for anything else.
    private func decodeSession(data: Data, http: HTTPURLResponse) throws -> CloudSession {
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 400 || http.statusCode == 401 {
                throw CloudError.auth(authErrorMessage(data))
            }
            throw CloudError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let body: GoTrueTokenResponse
        do { body = try JSONDecoder().decode(GoTrueTokenResponse.self, from: data) }
        catch { throw CloudError.decoding(String(localized: "token response: \(error)")) }
        guard let user = body.user else { throw CloudError.decoding(String(localized: "token response missing user")) }
        let expiresAt: Date
        if let at = body.expires_at { expiresAt = Date(timeIntervalSince1970: at) }
        else if let inSec = body.expires_in { expiresAt = now().addingTimeInterval(inSec) }
        else { expiresAt = now().addingTimeInterval(3600) }
        return CloudSession(accessToken: body.access_token, refreshToken: body.refresh_token,
                             expiresAt: expiresAt, userID: user.id, email: user.email)
    }
}

/// index.html's `PW_RULES`, plus the symbol Supabase Auth also requires (its error names exactly
/// this set; index.html lacks it): the ticks under the password field on sign-up.
public enum PasswordRules {
    private static let symbols = "!@#$%^&*()_+-=[]{};\\':\"|<>?,./`~"
    public static let all: [(label: String, test: @Sendable (String) -> Bool)] = [
        (String(localized: "At least 8 characters"), { $0.utf16.count >= 8 }),   // JS length counts UTF-16 units
        (String(localized: "One capital letter"), { $0.range(of: "[A-Z]", options: .regularExpression) != nil }),
        (String(localized: "One lowercase letter"), { $0.range(of: "[a-z]", options: .regularExpression) != nil }),
        (String(localized: "One number"), { $0.range(of: "[0-9]", options: .regularExpression) != nil }),
        (String(localized: "One symbol"), { $0.contains(where: symbols.contains) }),
    ]
    public static func ok(_ p: String) -> Bool { all.allSatisfy { $0.test(p) } }
}

/// RFC 7636 with S256, as supabase-js does it: 32 random bytes as base64url, hashed for the challenge.
/// The nonce for Sign in with Apple: a fresh random value per attempt, sent hashed to Apple.
public enum AppleNonce {
    public static func make() -> String { PKCE.verifier() }
    public static func hashed(_ raw: String) -> String {
        SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

public enum PKCE {
    public static func verifier() -> String {
        var b = [UInt8](repeating: 0, count: 32)
        for i in b.indices { b[i] = UInt8.random(in: 0...255) }
        return base64url(Data(b))
    }
    public static func challenge(_ verifier: String) -> String { base64url(Data(SHA256.hash(data: Data(verifier.utf8)))) }
    static func base64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
