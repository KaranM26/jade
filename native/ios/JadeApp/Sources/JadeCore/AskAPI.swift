import Foundation

/// `requestAnswer()`'s call to `ask-finly`: the same four fields the web sends,
/// and nothing more — the body IS the privacy boundary (Flow 05 §6).
///
/// What leaves the phone: the question, the last eight turns and the context line, after
/// `Mask` — the user, every debt counterparty, filed senders and any name the on-device tagger
/// finds are `[You]` / `[Person n]`; IBANs, cards, emails, phones and street addresses are
/// `[IBAN]` etc. Amounts, dates, merchant names and category labels still go. The reply is
/// unmasked here, so prose and action JSON reach the caller in real names; the chat saved on
/// the phone is never masked (only what is sent is).
public struct AskAPI: Sendable {
    public struct Turn: Codable, Sendable, Equatable {
        public let role: String   // "user" | "ai"
        public let text: String
        public init(role: String, text: String) { self.role = role; self.text = text }
    }

    private let client: CloudClient
    public init(client: CloudClient) { self.client = client }

    /// The last eight turns before the question, errors dropped, each capped at
    /// 1,500 characters — `conv.messages.slice(-9,-1)` in the web.
    public static func history(_ turns: [Turn]) -> [Turn] {
        turns.suffix(8).filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { Turn(role: $0.role, text: String($0.text.prefix(1500))) }
    }

    /// `kind` picks the gate on the server: nil is a chat, "cycle_check" the summary card (D7).
    public static func body(question: String, history: [Turn], context: String, kind: String? = nil) -> [String: Any] {
        var b: [String: Any] = ["question": question, "history": history.map { ["role": $0.role, "text": $0.text] },
                                "context": context, "lang": L10n.language]
        if let kind { b["kind"] = kind }
        return b
    }

    /// The raw reply text, action block included — `AskReply.prose` and
    /// `AIAction.parse` each take their half. A gate arrives as HTTP 200 with
    /// `{error:"gate", gate}` and is thrown as `CloudError.gate`.
    public func ask(question: String, history: [Turn], context: String, kind: String? = nil, db: JadeDB? = nil, extra: [String] = []) async throws -> String {
        struct Resp: Decodable { let text: String? }
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        struct Err: Decodable { let error: String? }
        let mask = Mask(db: db, extra: [question] + history.map(\.text) + [context] + extra)
        let data = try await client.invoke("ask-finly", body: Self.body(question: question, history: history, context: context, kind: kind), masking: mask)
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        if let e = try? JSONDecoder().decode(Err.self, from: data), let m = e.error { throw CloudError.server(m) }
        guard let text = try? JSONDecoder().decode(Resp.self, from: data).text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { throw CloudError.decoding(String(localized: "\(Brand.name) returned an empty response")) }
        return text
    }
}
