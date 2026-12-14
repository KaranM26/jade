import Testing
import Foundation
@testable import JadeCore

// H6 widget summary + Sign in with Apple (2026-12-13).
extension CloudClientTests {
    @Test("Sign in with Apple trades the token at grant_type=id_token with the raw nonce, and stores the session")
    func appleIdToken() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["access_token": "ATA", "expires_in": 3600, "refresh_token": "RTA", "user": ["id": "u-apple", "email": "x@privaterelay.appleid.com"]]) }
        let store = InMemorySessionStore()
        let s = try await Self.makeClient(store: store).signInWithApple(idToken: "JWT", nonce: "raw-nonce")
        let stored = try store.load()
        #expect(s.accessToken == "ATA" && stored?.accessToken == "ATA")
        let r = StubURLProtocol.recorded
        #expect(r.count == 1 && r[0].url.path == "/auth/v1/token" && r[0].url.query == "grant_type=id_token")
        let body = try JSONSerialization.jsonObject(with: r[0].body!) as! [String: String]
        #expect(body == ["provider": "apple", "id_token": "JWT", "nonce": "raw-nonce"])
    }

    @Test("a refused Apple token is an error, and nothing is stored")
    func appleRefused() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(400, ["error": "invalid_request", "error_description": "Provider apple is not enabled"]) }
        let store = InMemorySessionStore()
        await #expect(throws: CloudError.self) { _ = try await Self.makeClient(store: store).signInWithApple(idToken: "JWT", nonce: "n") }
        let stored = try store.load()
        #expect(stored == nil)
    }
}

struct AppleNonceTests {
    @Test("Apple gets the SHA-256 hex of the raw nonce; each attempt gets a new one")
    func nonce() {
        #expect(AppleNonce.hashed("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(AppleNonce.make() != AppleNonce.make())
    }
}

struct WidgetSummaryTests {
    let s = WidgetSummary(currency: "€", remaining: 300, budget: 1000, spent: 700, cycleEnd: "2026-12-31",
                          updatedAt: Date(timeIntervalSince1970: 1_797_000_000), locked: false)

    @Test("days left count today, as the hero does; 0 after the cycle; per day follows")
    func days() {
        #expect(s.daysLeft(today: CalendarDay(iso: "2026-12-31")!) == 1)
        #expect(s.daysLeft(today: CalendarDay(iso: "2026-12-22")!) == 10)
        #expect(s.perDay(today: CalendarDay(iso: "2026-12-22")!) == 30)
        #expect(s.daysLeft(today: CalendarDay(iso: "2027-01-01")!) == 0)
        #expect(s.perDay(today: CalendarDay(iso: "2027-01-01")!) == 300)
    }

    @Test("written today is fresh; an earlier day is stale")
    func stale() {
        let utc = TimeZone(identifier: "UTC")!
        let written = CalendarDay.today(s.updatedAt, in: utc)
        #expect(!s.isStale(today: written, in: utc))
        #expect(s.isStale(today: CalendarDay(serial: written.serial + 1), in: utc))
    }

    @Test("write says redraw only when numbers change; clear empties; no group, nothing shared")
    func share() {
        let suite = "jade.test.widget.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let old = WidgetShare.defaults
        WidgetShare.defaults = d
        defer { WidgetShare.defaults = old; d.removePersistentDomain(forName: suite) }
        let today = CalendarDay.today(s.updatedAt)
        #expect(WidgetShare.read() == nil)
        #expect(WidgetShare.write(s, today: today))
        #expect(WidgetShare.read() == s)
        var later = s; later.updatedAt = s.updatedAt.addingTimeInterval(60)
        #expect(!WidgetShare.write(later, today: today))
        var spent = later; spent.remaining = 250; spent.spent = 750
        #expect(WidgetShare.write(spent, today: today))
        var locked = spent; locked.locked = true
        #expect(WidgetShare.write(locked, today: today))
        #expect(WidgetShare.clear() && WidgetShare.read() == nil && !WidgetShare.clear())
        WidgetShare.defaults = nil
        #expect(!WidgetShare.write(s) && WidgetShare.read() == nil)
    }

    @Test("the shared blob holds the hero's numbers and nothing else")
    func fields() throws {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let keys = Set((try JSONSerialization.jsonObject(with: enc.encode(s)) as! [String: Any]).keys)
        #expect(keys == ["currency", "remaining", "budget", "spent", "cycleEnd", "updatedAt", "locked"])
    }
}
