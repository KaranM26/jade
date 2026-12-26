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

// D-security-16: the Apple step. The code rides with the delete request; a cancelled or failed Apple sheet (no code)
// and the function live before this change (400 to any second key) never block deletion.
extension CloudClientTests {
    static func sentBody(_ r: StubURLProtocol.Recorded) throws -> [String: Any] { try JSONSerialization.jsonObject(with: r.body!) as! [String: Any] }

    @Test("Apple user: the code goes with the request and the server's apple_revoked is read")
    func deleteAccountApple() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true, "bank_revoked": true, "apple_revoked": true]) }
        let r = try await Self.gatedClient(Allowed()).deleteAccount(appleCode: "c-123")
        #expect(r == .init(bankRevoked: true, appleRevoked: true))
        let b = try Self.sentBody(StubURLProtocol.recorded[0])
        #expect(StubURLProtocol.recorded.count == 1 && b.count == 2 && b["confirm"] as? String == "DELETE" && b["apple_authorization_code"] as? String == "c-123")
    }

    @Test("Apple revoke failed on the server: still deleted, appleRevoked false")
    func deleteAccountAppleRevokeFailed() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true, "bank_revoked": true, "apple_revoked": false]) }
        #expect(try await Self.gatedClient(Allowed()).deleteAccount(appleCode: "c-123") == .init(bankRevoked: true, appleRevoked: false))
    }

    @Test("cancelled or failed Apple sheet (no code), and non-Apple users: exactly {confirm: DELETE}, appleRevoked nil")
    func deleteAccountNoCode() async throws {
        for code in [nil, ""] as [String?] {
            StubURLProtocol.reset()
            StubURLProtocol.handler = { _ in Self.jsonResponse(200, ["ok": true, "bank_revoked": true]) }
            let r = try await Self.gatedClient(Allowed()).deleteAccount(appleCode: code)
            #expect(r == .init(bankRevoked: true, appleRevoked: nil))
            let b = try Self.sentBody(StubURLProtocol.recorded[0])
            #expect(StubURLProtocol.recorded.count == 1 && b.count == 1 && b["confirm"] as? String == "DELETE")
        }
    }

    @Test("release order: the live function's 400 to a second key is retried once without the code, and deletes")
    func deleteAccountOldFunction() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            // the stub records each request before it answers: answer as the live v1 guard does
            let b = (StubURLProtocol.recorded.last?.body).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            return b.count == 1 ? Self.jsonResponse(200, ["ok": true, "bank_revoked": true])
                                : Self.jsonResponse(400, ["error": "Send exactly {\"confirm\":\"DELETE\"}"])
        }
        let r = try await Self.gatedClient(Allowed()).deleteAccount(appleCode: "c-123")
        #expect(r == .init(bankRevoked: true, appleRevoked: nil))
        let rec = StubURLProtocol.recorded
        #expect(rec.count == 2)
        #expect(try Self.sentBody(rec[0]).count == 2 && Self.sentBody(rec[1]).count == 1)
    }

    @Test("no retry otherwise: a 400 without a code, or a 500 with one, is an error")
    func deleteAccountNoRetry() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(400, ["error": "x"]) }
        await #expect(throws: CloudError.self) { _ = try await Self.gatedClient(Allowed()).deleteAccount() }
        #expect(StubURLProtocol.recorded.count == 1)
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in Self.jsonResponse(500, ["error": "x"]) }
        await #expect(throws: CloudError.self) { _ = try await Self.gatedClient(Allowed()).deleteAccount(appleCode: "c-123") }
        #expect(StubURLProtocol.recorded.count == 1)
    }
}

struct AccountDeletionAppleTests {
    static func token(_ appMetadata: [String: Any]?) -> String {
        func b64(_ o: [String: Any]) -> String {
            (try! JSONSerialization.data(withJSONObject: o)).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
        var claims: [String: Any] = ["sub": "u-1", "role": "authenticated"]
        if let appMetadata { claims["app_metadata"] = appMetadata }
        return "\(b64(["alg": "HS256"])).\(b64(claims)).sig"
    }

    @Test("only an Apple sign-in shows the Apple sheet")
    func provider() {
        #expect(AccountDeletion.signedInWithApple(accessToken: Self.token(["provider": "apple", "providers": ["apple"]])))
        #expect(AccountDeletion.signedInWithApple(accessToken: Self.token(["provider": "email", "providers": ["email", "apple"]])))
        #expect(!AccountDeletion.signedInWithApple(accessToken: Self.token(["provider": "google", "providers": ["google"]])))
        #expect(!AccountDeletion.signedInWithApple(accessToken: Self.token(["provider": "email"])))
        #expect(!AccountDeletion.signedInWithApple(accessToken: Self.token(nil)))
        #expect(!AccountDeletion.signedInWithApple(accessToken: "not-a-jwt"))
        #expect(!AccountDeletion.signedInWithApple(accessToken: "a.%%%.c"))
    }

    @Test("the body: confirm alone, or confirm and the code; an empty code is no code")
    func body() {
        #expect(AccountDeletion.body().count == 1)
        #expect(AccountDeletion.body(appleCode: "").count == 1)
        #expect(AccountDeletion.body(appleCode: "c")["apple_authorization_code"] as? String == "c")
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
