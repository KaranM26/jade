import Testing
import Foundation
@testable import JadeCore

// D-legal-5 / Flow 14 §8: no request to an AI function leaves until its path is allowed.
// In CloudClientTests' suite (an extension), because they share the one StubURLProtocol.
extension CloudClientTests {
    final class Allowed: @unchecked Sendable {
        private let lock = NSLock(); private var set = Set<AiConsent.Path>()
        func allow(_ p: AiConsent.Path, _ on: Bool = true) { lock.lock(); if on { set.insert(p) } else { set.remove(p) }; lock.unlock() }
        func has(_ p: AiConsent.Path) -> Bool { lock.lock(); defer { lock.unlock() }; return set.contains(p) }
    }

    static func gatedClient(_ a: Allowed) -> CloudClient {
        let c = URLSessionConfiguration.ephemeral
        c.protocolClasses = [StubURLProtocol.self]
        return CloudClient(config: SupabaseConfig(url: base, anonKey: anonKey),
                           store: InMemorySessionStore(CloudSession(accessToken: "AT", refreshToken: "RT", expiresAt: fixedNow.addingTimeInterval(3600), userID: "u1", email: nil)),
                           session: URLSession(configuration: c), now: { fixedNow }, consent: { a.has($0) })
    }

    @Test("a fresh install: all five AI functions are refused and nothing reaches the network")
    func freshInstallSendsNothing() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true]) }
        let client = Self.gatedClient(Allowed())
        let map: [(String, AiConsent.Path)] = [("ask-jade", .ask), ("ask-finly", .ask), ("parse-statement", .stmt), ("parse-receipt", .rcpt), ("categorize", .sort), ("suggest-treat", .treat), ("stock-read", .invest), ("discover", .invest)]
        for (fn, p) in map {
            await #expect(throws: CloudError.consent(p)) { _ = try await client.invoke(fn, body: ["x": 1]) }
        }
        #expect(StubURLProtocol.recorded.isEmpty)
    }

    @Test("allow lets that path through, others stay refused; stop sharing refuses again")
    func allowThenStop() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true]) }
        let a = Allowed()
        let client = Self.gatedClient(a)
        a.allow(.stmt)
        _ = try await client.invoke("parse-statement", body: [:])
        await #expect(throws: CloudError.consent(.ask)) { _ = try await client.invoke("ask-jade", body: [:]) }
        #expect(StubURLProtocol.recorded.count == 1)
        a.allow(.stmt, false)
        await #expect(throws: CloudError.consent(.stmt)) { _ = try await client.invoke("parse-statement", body: [:]) }
        #expect(StubURLProtocol.recorded.count == 1)
    }

    @Test("merchant-dict and bank are not AI paths and are never gated")
    func nonAiPathsPass() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true]) }
        let client = Self.gatedClient(Allowed())
        _ = try await client.invoke("merchant-dict", body: [:])
        _ = try await client.invoke("bank", body: [:])
        #expect(StubURLProtocol.recorded.count == 2)
        #expect(AiConsent.path(for: "merchant-dict") == nil && AiConsent.path(for: "bank") == nil)
    }

}

extension PseudonymiseTests {
    @Test("sorting not allowed: the rules still run and the categorize request never leaves")
    func categorizeSkipsTheCloudStep() async throws {
        let db = try Self.db()
        PseudoStub.reset { _ in Data(#"{"results":[]}"#.utf8) }
        let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [PseudoStub.self]
        let s = CloudSession(accessToken: "t", refreshToken: "r", expiresAt: Date().addingTimeInterval(3600), userID: "u", email: nil)
        let client = CloudClient(config: SupabaseConfig(url: URL(string: "https://x.supabase.co")!, anonKey: "k"), store: InMemorySessionStore(s),
                                 session: URLSession(configuration: c), consent: { _ in false })
        _ = try? await Categorize.run(db: db, client: client)
        #expect(PseudoStub.bodies("categorize").isEmpty)
        #expect(!Categorize.pending(db).isEmpty)   // there was something it could have sent
    }
}

/// The device store of answers: versioned, per path, clearable (UserDefaults suite, not the encrypted store).
@Suite(.serialized)
struct AiConsentStoreTests {
    @Test("answers are per path, versioned, and cleared")
    func storeRoundTrip() {
        let suite = "jade.test.aiConsent.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let old = AiConsent.defaults
        AiConsent.defaults = d
        defer { AiConsent.defaults = old; d.removePersistentDomain(forName: suite) }
        #expect(AiConsent.Path.allCases.allSatisfy { !AiConsent.isAllowed($0) && AiConsent.answer($0) == nil })
        AiConsent.set(.ask, allowed: true)
        #expect(AiConsent.isAllowed(.ask) && !AiConsent.isAllowed(.sort))
        AiConsent.set(.ask, allowed: false)
        #expect(!AiConsent.isAllowed(.ask) && AiConsent.answer(.ask)?.allowed == false)
        // an answer stored for an older wording counts as never asked (E2)
        let stale = try! JSONEncoder().encode(["sort": AiConsent.Answer(allowed: true, version: 0, date: "2026-01-01")])
        d.set(stale, forKey: AiConsent.key)
        #expect(!AiConsent.isAllowed(.sort) && AiConsent.answer(.sort) == nil)
        AiConsent.set(.treat, allowed: true)
        AiConsent.clear()
        #expect(!AiConsent.isAllowed(.treat))
    }
}
