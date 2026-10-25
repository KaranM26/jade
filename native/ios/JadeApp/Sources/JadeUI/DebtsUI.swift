import SwiftUI
import JadeCore

/// G11 + C8 — debts both ways, and the senders that feed them. Every write goes through
/// `write`, the root's one load → change → save → reload path.
struct DebtsScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var debts: [Debt] = []
    @State private var currency = "€"
    @State private var adding = false
    @State private var adjusting: (debt: Debt, repay: Bool)?
    @State private var removing: Debt?
    /// G11 · `openLinkSenderModal`: link a sender from the debt itself.
    @State private var linkingTo: Debt?
    @State private var linked: String?
    @State private var amountText = ""


    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                Section {
                    hero
                } footer: {
                    Text("Money to and from a linked person moves these balances and never counts as income or spending.")
                }
                if debts.isEmpty {
                    Section {
                        Text("No debts tracked yet. Add money you owe - like a loan from family - to keep it visible and pay it down on purpose.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                }
                ForEach(debts) { d in
                    Section { row(d) }
                }
                Section { Button { adding = true } label: { Label("Add a debt", systemImage: "plus") } }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Debts")
        .task(id: revision) { load() }
        .sheet(isPresented: $adding) {
            NavigationStack {
                NewDebtForm(currency: currency, linking: nil) { label, amount, owedToMe, note in
                    adding = false
                    _ = write { try $0.addingDebt(label: label, amount: amount, owed: owedToMe, note: note).db }
                    load()
                } onCancel: { adding = false }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $linkingTo) { d in
            NavigationStack {
                LinkSenderSheet(debt: d) { name in
                    linkingTo = nil
                    let key = Corrections.key(name)
                    var preview = (count: 0, total: 0.0), consumed = 0
                    if write({ db in
                        preview = db.debtLinkPreview(keys: [key])
                        let r = try db.linkingSenders([key], to: d.id); consumed = r.consumed; return r.db
                    }) {
                        linked = preview.count > 0
                            ? (consumed == 1 ? String(localized: "Linked. 1 past transfer totalling \(currency)\(JSNumber.toFixed(preview.total, 2)) added to the debt.")
                               : String(localized: "Linked. \(consumed) past transfers totalling \(currency)\(JSNumber.toFixed(preview.total, 2)) added to the debt."))
                            : String(localized: "Linked. New transfers from this sender will feed the debt automatically.")
                    }
                    load()
                } onCancel: { linkingTo = nil }
            }
            .presentationDetents([.medium, .large])
        }
        .alert(linked ?? "", isPresented: Binding(get: { linked != nil }, set: { if !$0 { linked = nil } })) { Button("OK") { linked = nil } }
        .alert(adjusting?.repay == true ? String(localized: "Record a repayment") : (adjusting?.debt.isOwed == true ? String(localized: "Lent more") : String(localized: "Borrowed more")),
               isPresented: Binding(get: { adjusting != nil }, set: { if !$0 { adjusting = nil } })) {
            // the text lives HERE: @State inside an alert's own subview never reaches Save
            TextField("0.00", text: $amountText)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
            Button("Save") {
                let v = OnboardingFlow.number(amountText)
                if let a = adjusting, v > 0 { _ = write { try $0.adjustingDebt(id: a.debt.id, repay: a.repay, amount: v) }; load() }
                adjusting = nil
            }
            Button("Cancel", role: .cancel) { adjusting = nil }
        } message: {
            if let d = adjusting?.debt { Text("\(d.label) - \(currency)\(JSNumber.toFixed(max(0, d.balance), 2)) \(d.isOwed ? "owed to you" : "owed") right now.") }
        }
        .confirmationDialog("Remove \(removing?.label ?? "this debt")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if let d = removing { _ = write { try $0.deletingDebt(id: d.id) }; load() }; removing = nil }
        } message: {
            Text("Transfers it already absorbed stay out of your totals.")
        }
    }

    /// `renderDebt`'s hero: what the user owes (the web's only direction), with the money owed
    /// TO them alongside, never netted against it.
    private var hero: some View {
        let s = DebtSummary(debts, owed: false), o = DebtSummary(debts, owed: true)
        let m = { (v: Double) in currency + JSNumber.toFixed(v, 0) }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("TOTAL YOU OWE").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                Text(s.count > 0 ? "\(s.count) \(s.count == 1 ? "debt" : "debts")" : String(localized: "all clear"))
                    .font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(s.total > 0 ? Jade.negative : Jade.positive, in: Capsule())
            }
            Text(m(s.total)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
            Text(s.count > 0 ? String(localized: "pay it down on purpose - send windfalls here first") : String(localized: "nothing owed right now"))
                .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            StatStrip(cells: [StatCell(label: String(localized: "Owed"), value: m(s.total)),
                              StatCell(label: String(localized: "Paid down"), value: m(s.paidDown), tint: Jade.positive),
                              StatCell(label: String(localized: "Debts"), value: String(s.count))]
                      + (o.count > 0 ? [StatCell(label: String(localized: "Owed to you"), value: m(o.total), tint: Jade.positive)] : []))
                .padding(.top, 8)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func row(_ d: Debt) -> some View {
        let bal = max(0, d.balance), prin = max(bal, d.principal)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.label).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text(d.isOwed ? String(localized: "Owes you") : String(localized: "You owe")).font(.jade(size: 12)).foregroundStyle(d.isOwed ? Jade.positive : Jade.negative)
                }
                Spacer()
                Text(bal <= 0 ? String(localized: "Cleared") : String(localized: "\(currency)\(JSNumber.toFixed(bal, 2)) of \(currency)\(JSNumber.toFixed(prin, 2))"))
                    .font(.jade(size: 14).monospacedDigit()).foregroundStyle(Jade.ink2)
            }
            if let note = d.note, !note.isEmpty {
                Text(note).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            ProgressView(value: Double(DebtSummary.repaidPercent(d)) / 100).tint(Jade.positive)
                .accessibilityLabel("\(DebtSummary.repaidPercent(d))% repaid")
            if let keys = d.linkedKeys, !keys.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(keys, id: \.self) { k in
                            Button { _ = write { try $0.unlinkingSender(k, from: d.id) }; load() } label: {
                                Label(k.capitalized, systemImage: "xmark").font(.jade(size: 12, weight: .medium))
                                    .padding(.horizontal, 8).padding(.vertical, 4).background(Jade.bg, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Stop linking \(k)")
                        }
                    }
                }
            }
            HStack {
                Button("Repayment") { amountText = ""; adjusting = (d, true) }
                Spacer()
                Button(d.isOwed ? String(localized: "Lent more") : String(localized: "Borrowed more")) { amountText = ""; adjusting = (d, false) }
                Spacer()
                Button("Remove", role: .destructive) { removing = d }
            }
            .buttonStyle(.borderless).font(.jade(size: 14, weight: .medium))
            Button { linkingTo = d } label: { Label("Link a sender…", systemImage: "link") }
                .buttonStyle(.borderless).font(.jade(size: 14, weight: .medium))
        }
        .padding(.vertical, 4)
    }

    private func load() {
        let db = (try? DeviceStore.load()) ?? nil
        debts = (db?.debts ?? []).sorted { $0.balance > $1.balance }
        currency = AskContext.currencySymbol(db?.profile?.currency)
    }
}

/// `openSendToDebtModal`: the selected rows' senders go to an existing debt or a new one;
/// everything from them, past and future, then feeds it.
struct SendToDebtSheet: View {
    let keys: Set<String>
    /// An existing debt's id, or a new one's label, starting balance and direction.
    let onLink: (_ debtID: String?, _ newLabel: String?, _ startingAmount: Double, _ owedToMe: Bool) -> Void
    let onCancel: () -> Void
    @State private var debts: [Debt] = []
    @State private var preview = (count: 0, total: 0.0)
    @State private var currency = "€"
    @State private var creating = false

    var body: some View {
        List {
            Group {
                Section {
                    Text("Everything from \(keys.sorted().map(\.capitalized).joined(separator: ", ")) — what is here and what comes later — moves the debt instead of counting as income or spending.\(preview.count > 0 ? " \(preview.count) transfer\(preview.count == 1 ? "" : "s") found (\(currency)\(JSNumber.toFixed(preview.total, 2)))." : "")")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
                if !debts.isEmpty {
                    Section("Add to") {
                        ForEach(debts) { d in
                            Button { onLink(d.id, nil, 0, d.isOwed) } label: {
                                LabeledContent(d.label, value: "\(d.isOwed ? "owes you" : "you owe") \(currency)\(JSNumber.toFixed(max(0, d.balance), 0))")
                            }
                        }
                    }
                }
                Section { Button { creating = true } label: { Label("A new debt", systemImage: "plus") } }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Send to a debt")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) } }
        .navigationDestination(isPresented: $creating) {
            NewDebtForm(currency: currency, linking: keys.sorted().first) { label, amount, owedToMe, _ in onLink(nil, label, amount, owedToMe) } onCancel: { creating = false }
        }
        .task {
            let db = (try? DeviceStore.load()) ?? nil
            debts = db?.debts ?? []
            preview = db?.debtLinkPreview(keys: keys) ?? (0, 0)
            currency = AskContext.currencySymbol(db?.profile?.currency)
        }
    }
}

/// Who, which way, and (for a debt typed in by hand) how much is outstanding today.
struct NewDebtForm: View {
    let currency: String
    /// Set when the debt is being created to link a sender: its amount comes from the transfers.
    let linking: String?
    let onSave: (String, Double, Bool, String?) -> Void
    let onCancel: () -> Void
    @State private var note = ""
    @State private var label = ""
    @State private var amount = ""
    @State private var owedToMe = false

    var body: some View {
        Form {
            Group {
                LabeledContent("Who or what") { TextField("Anna, car loan…", text: $label).multilineTextAlignment(.trailing) }
                Picker("Direction", selection: $owedToMe) {
                    Text("I owe them").tag(false)
                    Text("They owe me").tag(true)
                }
                // when linking, the transfers move the balance from HERE: without a starting
                // figure, a repayment on a debt Jade never saw would clamp at 0 and vanish
                LabeledContent(linking == nil ? String(localized: "Owed now (\(currency.trimmingCharacters(in: .whitespaces)))")
                                              : String(localized: "Owed before these (\(currency.trimmingCharacters(in: .whitespaces)))")) {
                    TextField("0.00", text: $amount).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                }
                LabeledContent("Note (optional)") { TextField("e.g. covering rent", text: $note).multilineTextAlignment(.trailing) }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("New debt")
        .toolbar {
            if linking == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let n = note.trimmingCharacters(in: .whitespaces)
                    onSave(label.trimmingCharacters(in: .whitespaces), OnboardingFlow.number(amount), owedToMe, n.isEmpty ? nil : n)
                }
                    .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty || (linking == nil && OnboardingFlow.number(amount) <= 0))
            }
        }
        .onAppear { if label.isEmpty, let l = linking { label = l.capitalized } }
    }
}

/// `openLinkSenderModal`: a sender name as it appears on transfers, with the names on money
/// in that feeds no debt yet as suggestions.
struct LinkSenderSheet: View {
    let debt: Debt
    let onLink: (String) -> Void
    let onCancel: () -> Void
    @State private var name = ""
    @State private var suggestions: [String] = []

    var body: some View {
        Form {
            Group {
                Section {
                    TextField("e.g. Marius Adam Uhrig", text: $name)
                } header: {
                    Text("Sender name (as it appears on transfers)")
                } footer: {
                    Text("Transfers from this person feed the debt automatically - never counted as income. Money you send back counts as a repayment.")
                }
                let q = name.trimmingCharacters(in: .whitespaces).lowercased()
                let shown = suggestions.filter { q.isEmpty || $0.lowercased().contains(q) }.prefix(8)
                if !shown.isEmpty {
                    Section("Recent senders") {
                        ForEach(Array(shown), id: \.self) { s in Button(s) { name = s } }
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Link a sender to \(debt.label)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) {
                Button("Link") { onLink(name.trimmingCharacters(in: .whitespaces)) }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .task { suggestions = ((try? DeviceStore.load()) ?? nil)?.linkableSenders ?? [] }
    }
}
