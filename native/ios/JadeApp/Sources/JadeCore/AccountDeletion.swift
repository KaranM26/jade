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
    public struct Result: Equatable, Sendable { public let bankRevoked: Bool }

    /// The body is the API's guard, sent by the app and never typed by the person.
    public static var body: [String: Any] { ["confirm": "DELETE"] }
}

extension CloudClient {
    /// `POST delete-account`. Not an AI path, so never consent-gated. Throws on anything but
    /// `{ok:true}`: a 401 is never read as "deleted" (an expired token is a 401 too).
    public func deleteAccount() async throws -> AccountDeletion.Result {
        let data = try await invoke("delete-account", body: AccountDeletion.body)
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any], o["ok"] as? Bool == true else {
            throw CloudError.decoding("delete-account")
        }
        return .init(bankRevoked: o["bank_revoked"] as? Bool ?? false)
    }
}
