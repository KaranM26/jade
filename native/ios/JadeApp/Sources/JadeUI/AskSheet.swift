import SwiftUI
import JadeCore

/// The one line above the tab bar (Flow 05 §3). A button, not a field: the
/// field lives in the sheet, so the keyboard never covers the screen the
/// question is about.
struct AskBarButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "sparkle.magnifyingglass").foregroundStyle(Jade.accent)
                Text("Search or ask \(Brand.name)").foregroundStyle(Jade.ink3)
                Spacer(minLength: 0)
            }
            .font(.jade(size: 15))
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search or ask \(Brand.name)")
    }
}

/// Opens over the screen it was called from: the empty state, local search
/// results, or the thread with its diff and Undo.
struct AskSheet: View {
    @Bindable var model: AskModel
    let onClose: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if model.needsSignIn {
                SignInForm(footer: String(localized: "\(Brand.name) answers through your \(Brand.name) account. Before anything is sent, \(Brand.name) asks you first.")) { e, p in
                    await model.signIn(email: e, password: p)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        content.padding(16)
                        Color.clear.frame(height: 1).id("end")
                    }
                    .onChange(of: model.messages.count) { withAnimation { proxy.scrollTo("end") } }
                }
                AskComposer(model: model, focused: $focused)
            }
        }
        .background(Jade.bg)
        .navigationTitle("\(Brand.name)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(model.needsSignIn ? String(localized: "Cancel") : String(localized: "Close")) { model.needsSignIn ? model.cancelSignIn() : onClose() }
            }
            if !model.needsSignIn && !model.messages.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button { model.newChat(); focused = true } label: { Image(systemName: "square.and.pencil") }
                        .accessibilityLabel("New chat")
                }
            }
        }
        .onAppear { model.reload(); focused = model.messages.isEmpty }
        .aiConsent(model.consent)
        // WCAG 4.1.3: the wait and the reply arrive without focus, so they are spoken.
        .onChange(of: model.inflight) { _, on in if on { A11y.announce(String(localized: "\(Brand.name) is reading your numbers…")) } }
        .onChange(of: model.messages.count) { old, new in
            guard new == old + 1, let m = model.messages.last, m.role != "user" else { return }
            let lines = m.entryID.flatMap { id in model.db?.aiLog.first { $0.id == id } }?.changes.map { AskActions.diffLine($0, cur: model.currency) } ?? []
            A11y.announce(([m.text] + lines).joined(separator: ". "))
        }
    }

    @ViewBuilder var content: some View {
        if let q = model.searchQuery {
            SearchResults(query: q, rows: model.results, currency: model.currency,
                          onAsk: { Task { await model.ask(q) } }, onBack: model.clearSearch)
        } else if model.messages.isEmpty, let empty = model.emptyState {
            EmptyStateView(state: empty) { prompt in Task { await model.ask(prompt) } }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(model.messages) { m in
                    Bubble(message: m, currency: model.currency,
                           diff: m.entryID.flatMap { id in model.db?.aiLog.first { $0.id == id } },
                           canUndo: m.entryID != nil && m.entryID == model.undoableID,
                           onUndo: model.undo)
                }
                if model.inflight {
                    HStack(spacing: 8) { ProgressView(); Text("\(Brand.name) is reading your numbers…").foregroundStyle(Jade.ink3) }
                        .font(.jade(size: 13))
                }
            }
        }
    }
}

/// The text field and its button, as their own view holding the draft. Typing redraws only this,
/// never the sheet above it, so the field keeps up with the keyboard (suggestions, autocorrect and
/// dictation all edit the text in place). The model hears the text on submit, and the draft
/// follows the model when something else sets it (cleared after a question, voice).
private struct AskComposer: View {
    @Bindable var model: AskModel
    var focused: FocusState<Bool>.Binding
    @State private var draft = ""
    /// D-founder-20: speech lands in the box; the person sends it.
    @State private var voice = VoiceInput()
    @State private var voiceBase = ""

    private var route: AskBar.Route { model.route(for: draft) }

    private func submit() {
        voice.stop()
        model.input = draft.replacingOccurrences(of: "\n", with: "")
        model.submit()
    }

    var body: some View {
        VStack(spacing: 6) {
            if model.askOff {
                // S4: Ask is off; search still answers on the phone
                HStack {
                    Text("Asking \(Brand.name) is off.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    Spacer()
                    Button(String(localized: "Turn on")) { Task { await model.turnOn() } }
                        .font(.jade(size: 13, weight: .semibold)).tint(Jade.accent)
                }
            }
            if case .failed(let why) = voice.phase {
                Text(why).font(.jade(size: 12.5)).foregroundStyle(Jade.warn)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if voice.phase == .preparing {
                Text("Getting voice ready…").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if voice.phase == .listening {
                Text("Listening. Your voice stays on this phone.").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                VoiceButton(voice: voice)
                    .disabled(model.inflight)
                TextField("Search or ask \(Brand.name)", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused(focused)
                    .submitLabel(route == .ask ? .send : .search)
                    .onSubmit(submit)
                    // A vertical field takes Return as a newline; here Return means submit.
                    .onChange(of: draft) { _, new in
                        guard new.contains("\n") else { return }
                        submit()
                    }
                    .accessibilityLabel("Search or ask \(Brand.name)")
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                // The button names the route BEFORE anything is spent (§3).
                Button(route == .ask ? String(localized: "Ask \(Brand.name)") : String(localized: "Search"), action: submit)
                    .font(.jade(size: 14, weight: .semibold))
                    .foregroundStyle(route == .empty ? Jade.ink3 : Jade.accent)
                    .target44()
                    .disabled(route == .empty || model.inflight)
            }
            Text("\(Brand.name) works from your own numbers and can make mistakes. It will always show you what it changes.")
                .font(.jade(size: 11)).foregroundStyle(Jade.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Jade.bg)
        .onAppear { draft = model.input }
        .onDisappear { voice.stop() }
        .onChange(of: voice.phase) { old, new in
            if new == .preparing { voiceBase = draft.trimmingCharacters(in: .whitespaces); focused.wrappedValue = false }
            if new == .idle, old == .listening { focused.wrappedValue = true }   // ready to check, edit and send
        }
        .onChange(of: voice.text) { _, heard in
            guard !heard.isEmpty else { return }
            draft = voiceBase.isEmpty ? heard : voiceBase + " " + heard
        }
        .onChange(of: model.input) { _, new in if new != draft { draft = new } }
    }
}

private struct EmptyStateView: View {
    let state: AskEmptyState
    let onPick: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(state.opener).font(.jade(size: 17, weight: .semibold)).foregroundStyle(Jade.ink)
            if !state.questions.isEmpty {
                Group_(title: String(localized: "Ask"), items: state.questions, icon: "questionmark.bubble", onPick: onPick)
            }
            if !state.tasks.isEmpty {
                Group_(title: String(localized: "Do"), items: state.tasks, icon: "wand.and.stars", onPick: onPick)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Questions and tasks look like different kinds of thing on purpose:
    /// questions get answers, tasks change the app (§4).
    private struct Group_: View {
        let title: String; let items: [String]; let icon: String; let onPick: (String) -> Void
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased()).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink3)
                ForEach(items, id: \.self) { item in
                    Button { onPick(item) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: icon).foregroundStyle(Jade.accent)
                            Text(item).foregroundStyle(Jade.ink).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .font(.jade(size: 14))
                        .padding(12)
                        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct SearchResults: View {
    let query: String
    let rows: [PurchaseRow]
    let currency: String
    let onAsk: () -> Void
    let onBack: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(rows.isEmpty ? String(localized: "Nothing matches “\(query)”.") : String(localized: "\(rows.count) for “\(query)”"))
                    .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                Spacer()
                Button("Clear", action: onBack).font(.jade(size: 13)).target44()
            }
            if !rows.isEmpty {
                let total = rows.reduce(0) { $0 + $1.tx.amount }
                Text("Total \(currency)\(Money.num(total, 2))").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            }
            ForEach(rows.prefix(200), id: \.tx.id) { r in
                let t = r.tx
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.merchant).font(.jade(size: 14)).foregroundStyle(Jade.ink).lineLimit(1)
                        Text("\(DayText.short(t.date)) · \(r.parts > 1 ? String(localized: "\(r.parts) categories") : Categories.label(t.category))").font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                    }
                    Spacer()
                    Text("\(currency)\(Money.num(t.amount, 2))").font(.jade(size: 14).monospacedDigit()).foregroundStyle(Jade.ink)
                }
                .padding(.vertical, 4)
                Divider()
            }
            // The only way from a search to a chat: a tap, never automatic (§3).
            Button(action: onAsk) {
                Label("Ask \(Brand.name) instead", systemImage: "sparkles").font(.jade(size: 14, weight: .semibold))
            }
            .foregroundStyle(Jade.accent)
            .padding(.top, 4)
        }
    }
}

private struct Bubble: View {
    let message: AskModel.Message
    let currency: String
    let diff: AILogEntry?
    let canUndo: Bool
    let onUndo: () -> Void
    var isUser: Bool { message.role == "user" }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 8) {
                Text(message.text).font(.jade(size: 14))
                    .foregroundStyle(isUser ? Jade.onAccent : (message.isError ? Jade.negative : Jade.ink))
                    .textSelection(.enabled)
                if let diff {
                    // One line per changed field, before → after (§5).
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(diff.changes, id: \.field) { c in
                            Text(AskActions.diffLine(c, cur: currency)).font(.jade(size: 13, weight: .medium).monospacedDigit())
                        }
                    }
                    .foregroundStyle(Jade.ink2)
                    if canUndo && diff.status == "applied" {
                        Button("Undo", action: onUndo).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.accent)
                            .target44()
                    } else {
                        Text(diff.status == "reverted" ? String(localized: "Reverted") : String(localized: "Undo no longer available"))
                            .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                    }
                }
            }
            .padding(12)
            .background(isUser ? Jade.accent : Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(([isUser ? String(localized: "You said: \(message.text)") : String(localized: "\(Brand.name) said: \(message.text)")] + (diff?.changes.map { AskActions.diffLine($0, cur: currency) } ?? [])).joined(separator: ". "))
            .accessibilityActions { if canUndo && diff?.status == "applied" { Button("Undo", action: onUndo) } }
            if !isUser { Spacer(minLength: 40) }
        }
    }
}

/// The tab that replaced "Jade" (Flow 05 §3, amended 2026-10-21): the saved
/// conversations, newest first, each reopening in the Ask sheet. What Jade changed
/// stays one tap away in "Changes by Jade", and each change also sits in its chat.
struct ChatsScreen: View {
    @Bindable var model: AskModel
    let revision: Int
    let onOpen: () -> Void

    var body: some View {
        List {
            Group {
                Section {
                    if model.threads.isEmpty {
                        Text("No chats yet. Ask \(Brand.name) something from Overview, and the conversation is kept here, encrypted on this phone.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                    }
                    ForEach(model.threads) { t in
                        Button { model.open(t); onOpen() } label: { ChatRow(thread: t) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        for i in offsets { model.delete(model.threads[i].id) }
                    }
                }
                Section {
                    NavigationLink(String(localized: "Changes by \(Brand.name)")) { ChangesScreen(revision: revision) }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Chats")
        .toolbar {
            Button { model.newChat(); onOpen() } label: { Image(systemName: "square.and.pencil") }
                .accessibilityLabel("New chat")
        }
        .task(id: revision) { model.reload() }
    }
}

private struct ChatRow: View {
    let thread: ChatThread
    var changes: Int { thread.messages.filter { $0.entryID != nil }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(thread.title).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(1)
                Spacer()
                Text(thread.updated.prefix(10)).font(.jade(size: 12).monospacedDigit()).foregroundStyle(Jade.ink3)
            }
            if let last = thread.messages.last {
                Text(last.text).font(.jade(size: 13)).foregroundStyle(Jade.ink2).lineLimit(1)
            }
            if changes > 0 {
                Text(changes == 1 ? "1 change" : "\(changes) changes")
                    .font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.accent)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// Everything Jade has changed, newest first, from the store's `ai_log`, so it
/// survives a restart. The trust half of Flow 05: what was done, not what was said.
struct ChangesScreen: View {
    let revision: Int
    @State private var db: JadeDB?
    var body: some View {
        let entries = db?.aiLog ?? []
        let cur = AskContext.currencySymbol(db?.profile?.currency)
        List {
            Group {
                Section {
                    if entries.isEmpty {
                        Text("Nothing changed yet. When \(Brand.name) changes something, it shows up here, with what it was before.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                    }
                    ForEach(entries) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(e.question).font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(2)
                            ForEach(e.changes, id: \.field) { c in
                                Text(AskActions.diffLine(c, cur: cur)).font(.jade(size: 13).monospacedDigit()).foregroundStyle(Jade.ink2)
                            }
                            Text("\(e.createdAt.prefix(10)) · \(e.status == "reverted" ? "reverted" : "applied")")
                                .font(.jade(size: 11)).foregroundStyle(Jade.ink3)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Changes by \(Brand.name)")
        .task(id: revision) { db = try? DeviceStore.load() }
    }
}
