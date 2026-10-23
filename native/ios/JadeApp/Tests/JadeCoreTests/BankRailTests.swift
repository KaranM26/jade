import Testing
import Foundation
@testable import JadeCore

// BankRail holds the connect screens' decisions (Flow 02). The callback
// parser is the one that matters most: it is the only thing standing between
// an arbitrary URL opened into the app and a `finalize` call.

struct BankRailTests {

    // ── 1. the callback ──────────────────────────────────────────────────

    @Test("the bridge's success redirect yields the code")
    func parsesCode() {
        let url = URL(string: "com.karan.finly://bank-callback?code=abc-123&state=xyz")!
        #expect(BankRail.parse(callback: url) == .code("abc-123"))
    }

    @Test("an error from the bank is a denial, carrying its description")
    func parsesDenial() {
        let url = URL(string: "com.karan.finly://bank-callback?error=access_denied&error_description=User%20cancelled")!
        #expect(BankRail.parse(callback: url) == .denied("User cancelled"))
    }

    @Test("an error wins over a code — never finalize a refused consent")
    func errorBeatsCode() {
        let url = URL(string: "com.karan.finly://bank-callback?code=abc&error=server_error")!
        #expect(BankRail.parse(callback: url) == .denied("server_error"))
    }

    @Test("wrong scheme, wrong host, or no code is invalid")
    func rejectsOthers() {
        #expect(BankRail.parse(callback: URL(string: "https://evil.example/bank-callback?code=a")!) == .invalid)
        #expect(BankRail.parse(callback: URL(string: "com.karan.finly://other?code=a")!) == .invalid)
        #expect(BankRail.parse(callback: URL(string: "com.karan.finly://bank-callback")!) == .invalid)
        #expect(BankRail.parse(callback: URL(string: "com.karan.finly://bank-callback?code=")!) == .invalid)
    }

    // ── 1b. a return that came back outside the web-auth session ─────────

    @Test("a callback is acted on only while a fresh connect is pending")
    func acceptsOnlyPending() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let p = BankRail.PendingConnect(bankName: "Erste Bank", startedAt: t0)
        let ok = URL(string: "com.karan.finly://bank-callback?code=c")!
        #expect(BankRail.accepts(ok, pending: p, now: t0.addingTimeInterval(120)))
        #expect(BankRail.accepts(URL(string: "com.karan.finly://bank-callback?error=access_denied")!, pending: p, now: t0))
        #expect(!BankRail.accepts(ok, pending: nil, now: t0))                                  // nobody asked
        #expect(!BankRail.accepts(ok, pending: p, now: t0.addingTimeInterval(31 * 60)))        // too old
        #expect(!BankRail.accepts(ok, pending: p, now: t0.addingTimeInterval(-5)))              // clock went back
        #expect(!BankRail.accepts(URL(string: "com.karan.finly://other?code=c")!, pending: p, now: t0))
        #expect(!BankRail.accepts(URL(string: "com.karan.finly://bank-callback")!, pending: p, now: t0))
    }

    @Test("a pending connect survives a relaunch (round-trips through JSON)")
    func pendingCodable() throws {
        let p = BankRail.PendingConnect(bankName: "Bank Austria", startedAt: Date(timeIntervalSince1970: 1_800_000_000))
        let back = try JSONDecoder().decode(BankRail.PendingConnect.self, from: JSONEncoder().encode(p))
        #expect(back == p)
    }

    // ── 2. gating and lists ──────────────────────────────────────────────

    @Test("the trust screen shows before the first bank only")
    func trustOnce() {
        #expect(BankRail.needsTrustScreen(existing: []))
        #expect(!BankRail.needsTrustScreen(existing: [BankConnection(bankName: "A", lastSynced: nil)]))
    }

    @Test("bank filter is case-insensitive and capped at 30")
    func filter() {
        let banks = (0..<40).map { BankListing(name: "Bank \($0)", country: "AT", logo: nil) }
            + [BankListing(name: "Erste Bank", country: "AT", logo: nil)]
        #expect(BankRail.filter(banks, query: "").count == 30)
        #expect(BankRail.filter(banks, query: "  ERSTE ").map(\.name) == ["Erste Bank"])
    }

    // ── 3. staleness (web autoSyncIfStale) ───────────────────────────────

    @Test("stale when the NEWEST sync is 6h old or more; never-synced is stale")
    func staleness() {
        let now = Vectors.instant("2026-09-28T12:00:00Z")!
        let fresh = BankConnection(bankName: "A", lastSynced: "2026-09-28T07:00:00.000Z")
        let old = BankConnection(bankName: "B", lastSynced: "2026-09-27T00:00:00Z")
        #expect(!BankRail.isStale([], now: now))
        #expect(BankRail.isStale([BankConnection(bankName: "A", lastSynced: nil)], now: now))
        #expect(!BankRail.isStale([fresh, old], now: now))
        #expect(BankRail.isStale([old], now: now))
    }

    // ── 4. disconnect frees the cap slot only with the session's last account ──

    @Test("forget the session only when its last account goes")
    func sessionToForget() {
        let a = BankConnection(bankName: "A", lastSynced: nil, id: "1", sessionID: "s1")
        let b = BankConnection(bankName: "A", lastSynced: nil, id: "2", sessionID: "s1")
        let c = BankConnection(bankName: "C", lastSynced: nil, id: "3", sessionID: "s2")
        #expect(BankRail.sessionToForget(removing: "1", from: [a, b, c]) == nil)
        #expect(BankRail.sessionToForget(removing: "1", from: [a, c]) == "s1")
        #expect(BankRail.sessionToForget(removing: "9", from: [a]) == nil)
    }

    // ── 5. a gate is never shown as an error ─────────────────────────────

    @Test("upgrade and limit gates read as plan facts, with no price")
    func gateCopy() {
        let upgrade = BankRail.message(for: CloudError.gate(GateDenial(reason: "upgrade", tier: "free", remaining: 0, feature: "bank")))
        let limit = BankRail.message(for: CloudError.gate(GateDenial(reason: "limit", tier: "max", remaining: 0, feature: "bank")))
        #expect(upgrade.contains("paid plan"))
        #expect(limit.contains("limit"))
        for s in [upgrade, limit] { #expect(!s.contains("€") && !s.lowercased().contains("error")) }
    }
}
