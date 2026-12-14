import Testing
import Foundation
@testable import JadeCore

// Flow 13 / D-founder-16. In CloudClientTests' suite (an extension): they share the one StubURLProtocol.
extension CloudClientTests {
    @Test("delete-account sends exactly {confirm: DELETE}, is never consent-gated, and reads bank_revoked")
    func deleteAccountCall() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true, "bank_revoked": false]) }
        let client = Self.gatedClient(Allowed())   // every AI path refused
        let r = try await client.deleteAccount()
        #expect(r == .init(bankRevoked: false))
        let rec = StubURLProtocol.recorded
        #expect(rec.count == 1 && rec[0].url.path == "/functions/v1/delete-account" && rec[0].method == "POST")
        let body = try JSONSerialization.jsonObject(with: rec[0].body!) as! [String: Any]
        #expect(body.count == 1 && body["confirm"] as? String == "DELETE")
    }

    @Test("anything but {ok:true} is not a deletion")
    func deleteAccountNotOk() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": false]) }
        await #expect(throws: CloudError.self) { _ = try await Self.gatedClient(Allowed()).deleteAccount() }
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(500, ["error": "x"]) }
        await #expect(throws: CloudError.self) { _ = try await Self.gatedClient(Allowed()).deleteAccount() }
    }
}

struct AccountDeletionFlagTests {
    @Test("the flag round-trips pending/done with the phone choice, and clears")
    func flag() {
        let suite = "jade.test.deleteAccount.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        let old = AccountDeletion.defaults
        AccountDeletion.defaults = d
        defer { AccountDeletion.defaults = old; d.removePersistentDomain(forName: suite) }
        #expect(AccountDeletion.stage == nil)
        AccountDeletion.stage = .pending(.erase)
        #expect(AccountDeletion.stage == .pending(.erase) && AccountDeletion.stage?.choice == .erase)
        AccountDeletion.stage = .done(.keep)
        #expect(AccountDeletion.stage == .done(.keep))
        AccountDeletion.stage = nil
        #expect(AccountDeletion.stage == nil)
        d.set("garbage", forKey: AccountDeletion.key)
        #expect(AccountDeletion.stage == nil)
    }
}
