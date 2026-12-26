import Foundation

/// Flow 13 / D-founder-16: deleting the account on the server, and the small flag that lets
/// a crash between the server's "ok" and the local clean-up finish on the next launch.
public enum AccountDeletion {
    /// What happens to this phone once the server account is gone.
    public enum PhoneChoice: String, Sendable { case erase, keep }

    /// `pending-*`: the call was sent, the answer not yet seen. `done-*`: the server confirmed.
    /// Not personal: only the choice and the stage. UserDefaults, never the encrypted store
    /// (which "erase" is about to remove).
    public enum Stage: Equatable, Sendable {
        case pending(PhoneChoice), done(PhoneChoice)
        var raw: String { switch self { case .pending(let c): "pending-\(c.rawValue)"; case .done(let c): "done-\(c.rawValue)" } }
        init?(raw: String) {
            let p = raw.split(separator: "-", maxSplits: 1).map(String.init)
            guard p.count == 2, let c = PhoneChoice(rawValue: p[1]) else { return nil }
            switch p[0] { case "pending": self = .pending(c); case "done": self = .done(c); default: return nil }
        }
        public var choice: PhoneChoice { switch self { case .pending(let c), .done(let c): c } }
    }

    static let key = "jade.deleteAccount.v1"
    nonisolated(unsafe) public static var defaults = UserDefaults.standard

    public static var stage: Stage? {
        get { defaults.string(forKey: key).flatMap(Stage.init(raw:)) }
        set { if let newValue { defaults.set(newValue.raw, forKey: key) } else { defaults.removeObject(forKey: key) } }
    }

    /// The server's answer. `bankRevoked` false means at least one bank consent could not be ended
    /// at Enable Banking: the app then tells the person to remove it in their bank.
    /// `appleRevoked` (D-security-16): nil when no Apple code went with the request (not an Apple sign-in,
    /// the sheet was cancelled or failed, or the live function did not take it); otherwise the server's word.
    public struct Result: Equatable, Sendable {
        public let bankRevoked: Bool
        public var appleRevoked: Bool? = nil
        public init(bankRevoked: Bool, appleRevoked: Bool? = nil) { self.bankRevoked = bankRevoked; self.appleRevoked = appleRevoked }
    }

    /// The body is the API's guard, sent by the app and never typed by the person. An Apple sign-in adds the
    /// single-use authorization code from a fresh Apple sheet, so the server can revoke Apple's token
    /// (D-security-16, Security's revoke spec §2). Nothing stores or logs the code.
    public static func body(appleCode: String? = nil) -> [String: Any] {
        guard let c = appleCode, !c.isEmpty else { return ["confirm": "DELETE"] }
        return ["confirm": "DELETE", "apple_authorization_code": c]
    }

    /// Did this account sign in with Apple? Read from the session's access token (`app_metadata.provider`,
    /// or `providers` when several are linked). Only decides whether the Apple sheet is shown, so a token
    /// that cannot be read means no.
    public static func signedInWithApple(accessToken: String) -> Bool {
        let parts = accessToken.split(separator: ".")
        guard parts.count == 3 else { return false }
        var b = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b += String(repeating: "=", count: (4 - b.count % 4) % 4)
        guard let d = Data(base64Encoded: b), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let m = o["app_metadata"] as? [String: Any] else { return false }
        return m["provider"] as? String == "apple" || (m["providers"] as? [String])?.contains("apple") == true
    }
}

extension CloudClient {
    /// `POST delete-account`. Not an AI path, so never consent-gated. Throws on anything but
    /// `{ok:true}`: a 401 is never read as "deleted" (an expired token is a 401 too).
    ///
    /// Release order (D-security-16): the function live before the Apple step answers 400 to any body but
    /// `{"confirm":"DELETE"}`, and checks that before it deletes anything. So a 400 to a body WITH the Apple code
    /// is retried once without it: the account is still deleted, Apple's token just isn't revoked (`appleRevoked`
    /// nil). A 400 without a code, and every other error, is thrown as before.
    public func deleteAccount(appleCode: String? = nil) async throws -> AccountDeletion.Result {
        let withCode = !(appleCode ?? "").isEmpty
        let data: Data
        do {
            data = try await invoke("delete-account", body: AccountDeletion.body(appleCode: appleCode))
        } catch CloudError.http(400, _) where withCode {
            return try Self.deletionResult(try await invoke("delete-account", body: AccountDeletion.body()), sentCode: false)
        }
        return try Self.deletionResult(data, sentCode: withCode)
    }

    static func deletionResult(_ data: Data, sentCode: Bool) throws -> AccountDeletion.Result {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any], o["ok"] as? Bool == true else {
            throw CloudError.decoding("delete-account")
        }
        return .init(bankRevoked: o["bank_revoked"] as? Bool ?? false,
                     appleRevoked: sentCode ? (o["apple_revoked"] as? Bool ?? false) : nil)
    }
}
