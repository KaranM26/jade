import Foundation

/// A saved conversation with Jade (Flow 05, amended 2026-10-21: the Log tab became
/// Chats). It lives in the store's `chats` table, so it is encrypted with everything
/// else. The web keeps its chats in plain localStorage (`finly_chats_<uid>`); this
/// deliberately does not, because a chat holds the user's numbers.
public struct ChatThread: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var title: String
    public let created: String
    public var updated: String
    public var messages: [ChatMessage]

    public init(id: String, title: String, created: String, updated: String, messages: [ChatMessage]) {
        self.id = id; self.title = title; self.created = created; self.updated = updated; self.messages = messages
    }
}

public struct ChatMessage: Codable, Equatable, Sendable {
    public let role: String            // "user" | "ai"
    public let text: String
    public var isError: Bool
    /// The `ai_log` row this message reports, when Jade changed something.
    public var entryID: String?

    public init(role: String, text: String, isError: Bool = false, entryID: String? = nil) {
        self.role = role; self.text = text; self.isError = isError; self.entryID = entryID
    }

    enum CodingKeys: String, CodingKey { case role, text; case isError = "is_error"; case entryID = "entry_id" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        role = try c.decode(String.self, forKey: .role)
        text = try c.decode(String.self, forKey: .text)
        isError = try c.decodeIfPresent(Bool.self, forKey: .isError) ?? false
        entryID = try c.decodeIfPresent(String.self, forKey: .entryID)
    }
}

public enum Chats {
    /// The web's caps (`saveChat`): 30 conversations, 200 messages each. Oldest go first.
    public static let maxThreads = 30
    public static let maxMessages = 200

    /// The web's `convTitleFrom`: whitespace collapsed, cut at 42 characters.
    public static func title(from text: String) -> String {
        let t = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if t.isEmpty { return String(localized: "New chat") }
        return t.count > 42 ? String(t.prefix(42)) + "…" : t
    }

    static func capped(_ threads: [ChatThread]) -> [ChatThread] {
        threads.suffix(maxThreads).map { t in
            var t = t
            t.messages = Array(t.messages.suffix(maxMessages))
            return t
        }
    }
}

extension JadeDB {
    /// Saved chats, most recently active first. Decoded on demand, so a malformed
    /// row can never stop the store from opening.
    public var chats: [ChatThread] {
        storedChats.sorted { $0.updated > $1.updated }
    }

    /// Saves a live conversation: a thread exists from its first question, keeps its id
    /// and `created`, and is titled from that question. Nil when there is no question yet.
    public func savingChat(id: String?, created: String?, messages: [ChatMessage],
                           now: Date = Date()) throws -> (db: JadeDB, thread: ChatThread)? {
        guard let first = messages.first(where: { $0.role == "user" }) else { return nil }
        let stamp = Self.isoNow(now)
        let thread = ChatThread(id: id ?? UUID().uuidString.lowercased(), title: Chats.title(from: first.text),
                                created: created ?? stamp, updated: stamp, messages: messages)
        return (try savingChat(thread), thread)
    }

    /// Inserts or replaces `thread` and applies the caps, in one store write.
    public func savingChat(_ thread: ChatThread) throws -> JadeDB {
        var threads = storedChats
        if let i = threads.firstIndex(where: { $0.id == thread.id }) { threads[i] = thread } else { threads.append(thread) }
        return try writingChats(Chats.capped(threads))
    }

    public func deletingChat(id: String) throws -> JadeDB {
        try writingChats(storedChats.filter { $0.id != id })
    }

    private var storedChats: [ChatThread] {
        struct Raw: Decodable { let chats: [Failable<ChatThread>]? }
        return (try? JSONDecoder().decode(Raw.self, from: plaintext))?.chats?.compactMap(\.value) ?? []
    }

    private func writingChats(_ threads: [ChatThread]) throws -> JadeDB {
        let rows = try threads.map { try Self.asDict($0) }
        let edited = try StoreWrite.apply(to: plaintext) { object in object["chats"] = rows }
        return try JadeDB(plaintext: edited)
    }
}
