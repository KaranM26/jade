import SwiftUI
import JadeCore

/// The Ask sheet's state (Flow 05). It sequences: route the input, search
/// locally or ask Jade, apply at most one action, keep the session's undo.
/// Every decision it applies lives in JadeCore (`AskBar`, `AskContext`,
/// `AIAction`, `AskActions`); this only holds what the sheet shows.
@MainActor @Observable
final class AskModel {
    struct Message: Identifiable, Equatable {
        let id = UUID()
        let role: String          // "user" | "ai"
        let text: String
        var isError = false
        /// The `ai_log` row this message reports, when it reports a change.
        var entryID: String?
    }

    let bank: BankModel
    var input = ""
    var messages: [Message] = []
    var inflight = false
    /// Set while the sheet is showing local results instead of the thread.
    var searchQuery: String?
    var needsSignIn = false
    private var pendingQuestion: String?

    private(set) var db: JadeDB?
    private var index = AskBar.SearchIndex(merchants: [], categoryNames: [])
    /// One deep, session-lived (Flow 05 §5): only the latest change made in
    /// this session can be undone, and only until the app closes.
    private(set) var undoableID: String?
    /// The saved conversation on screen (Flow 05, amended: the tab is Chats). Nil
    /// until its first question is saved.
    private(set) var threadID: String?
    private var threadCreated: String?
    var threads: [ChatThread] { db?.chats ?? [] }

    var onStoreChanged: () -> Void = {}

    init(bank: BankModel) { self.bank = bank }

    var route: AskBar.Route { AskBar.route(input, index: index, inThread: !messages.isEmpty) }
    var currency: String { AskContext.currencySymbol(db?.profile?.currency) }
    var emptyState: AskEmptyState? { db.map { AskEmptyState.make(db: $0, today: .today()) } }
    /// Flow 12: one row per purchase.
    var results: [PurchaseRow] { searchQuery.flatMap { q in db.map { Purchases.collapse(AskBar.results(q, in: $0)) } } ?? [] }

    /// Re-read the store each time the sheet opens: a bank sync or an import
    /// may have changed it since.
    func reload() {
        db = try? DeviceStore.load()
        index = db.map(AskBar.SearchIndex.init(db:)) ?? AskBar.SearchIndex(merchants: [], categoryNames: [])
    }

    /// The submit button. Its label already told the user which of these runs.
    func submit() {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        switch route {
        case .empty: return
        case .search, .noMatch: searchQuery = q
        case .ask: Task { await ask(q) }
        }
    }

    func clearSearch() { searchQuery = nil }

    func newChat() {
        messages = []; threadID = nil; threadCreated = nil; searchQuery = nil; input = ""
    }

    func open(_ thread: ChatThread) {
        messages = thread.messages.map { Message(role: $0.role, text: $0.text, isError: $0.isError, entryID: $0.entryID) }
        threadID = thread.id; threadCreated = thread.created; searchQuery = nil; input = ""
    }

    func delete(_ id: String) {
        guard let fresh = try? DeviceStore.load(), let next = try? fresh.deletingChat(id: id) else { return }
        try? DeviceStore.save(next)
        db = next
        if threadID == id { newChat() }
    }

    /// Saves the conversation into the encrypted store after each exchange. A save
    /// that fails leaves the thread on screen; nothing else depends on it.
    private func persist() {
        let saved = messages.map { ChatMessage(role: $0.role, text: $0.text, isError: $0.isError, entryID: $0.entryID) }
        guard let fresh = try? DeviceStore.load(),
              let out = try? fresh.savingChat(id: threadID, created: threadCreated, messages: saved),
              (try? DeviceStore.save(out.db)) != nil else { return }
        db = out.db; threadID = out.thread.id; threadCreated = out.thread.created
    }

    func ask(_ question: String) async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !inflight else { return }
        defer { persist() }
        guard bank.session != nil else { pendingQuestion = q; needsSignIn = true; return }
        reload()
        guard let db, let context = AskContext.build(db: db, today: .today()) else {
            messages.append(Message(role: "ai", text: String(localized: "There is no budget on this phone yet, so there is nothing for \(Brand.name) to read."), isError: true))
            return
        }
        let history = AskAPI.history(messages.filter { !$0.isError }.map { AskAPI.Turn(role: $0.role, text: $0.text) })
        messages.append(Message(role: "user", text: q))
        input = ""; searchQuery = nil; inflight = true
        defer { inflight = false }
        do {
            let raw = try await AskAPI(client: bank.client).ask(question: q, history: history, context: context, db: db)
            // the answer FIRST, so an action that throws can never lose it
            let prose = AskReply.prose(raw)
            if !prose.isEmpty { messages.append(Message(role: "ai", text: prose)) }
            if let action = AIAction.parse(raw, currency: currency, code: db.profile?.currency) { applyAction(action, question: q) }
            else if prose.isEmpty { messages.append(Message(role: "ai", text: String(localized: "\(Brand.name) returned an empty response. Try asking again."), isError: true)) }
        } catch CloudError.gate(let denial) {
            messages.append(Message(role: "ai", text: Self.gateNote(denial)))
        } catch CloudError.notSignedIn {
            pendingQuestion = q; needsSignIn = true
        } catch CloudError.decoding {
            // not the bank's wording (2026-10-28): this is Ask's own reply that came back unreadable
            messages.append(Message(role: "ai", text: String(localized: "\(Brand.name)'s reply came back unreadable. Nothing was changed. Try asking again."), isError: true))
        } catch {
            messages.append(Message(role: "ai", text: String(localized: "Could not reach \(Brand.name): \(BankRail.message(for: error))"), isError: true))
        }
    }

    private func applyAction(_ action: AIAction, question: String) {
        do {
            guard let fresh = try DeviceStore.load() else { return }
            let out = try AskActions.apply(action, question: question, to: fresh)
            if out.db.plaintext != fresh.plaintext {
                try DeviceStore.save(out.db)
                db = out.db
                onStoreChanged()
            }
            if let entry = out.entry { undoableID = entry.id }
            messages.append(Message(role: "ai", text: out.note, entryID: out.entry?.id))
        } catch {
            // nothing was saved: the write and its log row are one store write
            messages.append(Message(role: "ai", text: String(localized: "The change could not be made, so nothing was changed. (\(error.localizedDescription))"), isError: true))
        }
    }

    func undo() {
        guard let id = undoableID else { return }
        defer { persist() }
        do {
            guard let fresh = try DeviceStore.load() else { return }
            let (restored, note) = try AskActions.revert(entryID: id, in: fresh)
            try DeviceStore.save(restored)
            db = restored
            undoableID = nil
            messages.append(Message(role: "ai", text: note))
            onStoreChanged()
        } catch {
            messages.append(Message(role: "ai", text: String(localized: "Could not undo: \(error.localizedDescription)"), isError: true))
        }
    }

    func signIn(email: String, password: String) async {
        do {
            bank.session = try await bank.client.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password)
            needsSignIn = false
            if let q = pendingQuestion { pendingQuestion = nil; await ask(q) }
        } catch {
            messages.append(Message(role: "ai", text: BankRail.message(for: error), isError: true))
            needsSignIn = false
        }
    }

    func cancelSignIn() { needsSignIn = false; pendingQuestion = nil }

    /// Flow 05 copy: `upgrade` is the free monthly allowance, `limit` the paid
    /// soft cap. Neither carries a price, ever.
    static func gateNote(_ d: GateDenial) -> String {
        let when = d.resets.flatMap { iso -> String? in
            guard let day = CalendarDay(iso: String(iso.prefix(10))) else { return nil }
            return "\(day.day) \(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][day.month - 1])"
        }
        if d.reason == "upgrade" {
            return when.map { String(localized: "You’ve used this month’s free \(Brand.name) chats. Everything else keeps working exactly as before, and they refresh on \($0).") }
                ?? String(localized: "You’ve used this month’s free \(Brand.name) chats. Everything else keeps working exactly as before, and they refresh next month.")
        }
        return when.map { String(localized: "You’ve reached this month’s \(Brand.name) limit. It resets on \($0).") }
            ?? String(localized: "You’ve reached this month’s \(Brand.name) limit. It resets next month.")
    }
}
