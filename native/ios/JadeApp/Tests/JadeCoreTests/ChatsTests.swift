import Testing
import Foundation
@testable import JadeCore

// Flow 05 (amended 2026-10-21): chats are saved in the encrypted store. Under test:
// a save leaves every other table byte-for-byte alone, replaces by id, keeps the
// web's caps (30 threads, 200 messages) and title rule, and delete removes one.

struct ChatsTests {

    static func db() throws -> JadeDB {
        try JadeDB(plaintext: Data(#"{"profiles":[{"id":"p1","income":2600}],"transactions":[],"ai_log":[{"id":"a1"}]}"#.utf8))
    }
    static func thread(_ id: String, updated: String = "2026-10-21T10:00:00Z", messages n: Int = 2) -> ChatThread {
        ChatThread(id: id, title: "t", created: "2026-10-21T09:00:00Z", updated: updated,
                   messages: (0..<n).map { ChatMessage(role: $0 % 2 == 0 ? "user" : "ai", text: "m\($0)") })
    }
    static func others(_ db: JadeDB) throws -> NSDictionary {
        var o = try JSONSerialization.jsonObject(with: db.plaintext) as! [String: Any]
        o["chats"] = nil
        return o as NSDictionary
    }

    @Test("a save round-trips, with entry ids and error flags, and touches no other table")
    func roundTrip() throws {
        let before = try Self.db()
        var t = Self.thread("c1")
        t.messages.append(ChatMessage(role: "ai", text: "Income set.", entryID: "a1"))
        t.messages.append(ChatMessage(role: "ai", text: "Offline.", isError: true))
        let after = try before.savingChat(t)
        #expect(after.chats == [t])
        #expect(try Self.others(after) == Self.others(before))
    }

    @Test("saving the same id replaces it; chats list most recently active first")
    func replaceAndOrder() throws {
        var d = try Self.db().savingChat(Self.thread("old", updated: "2026-10-20T08:00:00Z"))
        d = try d.savingChat(Self.thread("new", updated: "2026-10-21T08:00:00Z"))
        d = try d.savingChat(Self.thread("old", updated: "2026-10-22T08:00:00Z", messages: 4))
        #expect(d.chats.map(\.id) == ["old", "new"])
        #expect(d.chats[0].messages.count == 4)
    }

    @Test("the web's caps: 30 threads (oldest saved go first) and 200 messages each")
    func caps() throws {
        var d = try Self.db()
        for i in 0..<31 { d = try d.savingChat(Self.thread("c\(i)", updated: "2026-10-21T10:\(String(format: "%02d", i)):00Z")) }
        #expect(d.chats.count == 30)
        #expect(!d.chats.contains { $0.id == "c0" })
        d = try d.savingChat(Self.thread("long", updated: "2026-10-22T00:00:00Z", messages: 250))
        let long = d.chats.first { $0.id == "long" }!
        #expect(long.messages.count == 200)
        #expect(long.messages.first?.text == "m50")   // the newest 200 are kept
    }

    @Test("a live chat is saved from its first question, keeping its id and created across saves")
    func live() throws {
        let d = try Self.db()
        #expect(try d.savingChat(id: nil, created: nil, messages: [ChatMessage(role: "ai", text: "error")]) == nil)
        let q = [ChatMessage(role: "user", text: "Set my income to 2800")]
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let (d1, first) = try #require(try d.savingChat(id: nil, created: nil, messages: q, now: t0))
        #expect(first.title == "Set my income to 2800")
        let more = q + [ChatMessage(role: "ai", text: "Done.", entryID: "a1")]
        let (d2, second) = try #require(try d1.savingChat(id: first.id, created: first.created, messages: more, now: t0.addingTimeInterval(60)))
        #expect(second.id == first.id && second.created == first.created && second.updated > first.updated)
        #expect(d2.chats.count == 1 && d2.chats[0].messages.count == 2)
    }

    @Test("delete removes only that thread")
    func delete() throws {
        let d = try Self.db().savingChat(Self.thread("a")).savingChat(Self.thread("b")).deletingChat(id: "a")
        #expect(d.chats.map(\.id) == ["b"])
    }

    @Test("title: whitespace collapsed, 42 characters then an ellipsis, 'New chat' when empty")
    func title() {
        #expect(Chats.title(from: "  why is\n billa   so high ") == "why is billa so high")
        #expect(Chats.title(from: String(repeating: "a", count: 50)) == String(repeating: "a", count: 42) + "…")
        #expect(Chats.title(from: "   ") == "New chat")
    }
}
