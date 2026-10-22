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

    private var owe: Double { debts.filter { !$0.isOwed }.reduce(0) { $0 + max(0, $1.balance) } }
    private var owed: Double { debts.filter(\.isOwed).reduce(0) { $0 + max(0, $1.balance) } }

    var body: some View {
        List {
            Group {
                Section {
                    LabeledContent("You owe", value: "\(currency)\(JSNumber.toFixed(owe, 0))")
                    LabeledContent("Owed to you", value: "\(currency)\(JSNumber.toFixed(owed, 0))")
                } footer: {
                    Text("Money to and from a linked person moves these balances and never counts as income or spending.")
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
                NewDebtForm(currency: currency, linking: nil) { label, amount, owedToMe in
                    adding = false
                    _ = write { try $0.addingDebt(label: label, amount: amount, owed: owedToMe).db }
                    load()
                } onCancel: { adding = false }
            }
            .presentationDetents([.medium])
        }
        .alert(adjusting?.repay == true ? "Record a repayment" : (adjusting?.debt.isOwed == true ? "Lent more" : "Borrowed more"),
               isPresented: Binding(get: { adjusting != nil }, set: { if !$0 { adjusting = nil } })) {
            AmountAlert { v in
                if let a = adjusting, v > 0 { _ = write { try $0.adjustingDebt(id: a.debt.id, repay: a.repay, amount: v) }; load() }
                adjusting = nil
            }
        }
        .confirmationDialog("Remove \(removing?.label ?? "this debt")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if let d = removing { _ = write { try $0.deletingDebt(id: d.id) }; load() }; removing = nil }
        } message: {
            Text("Transfers it already absorbed stay out of your totals.")
        }
    }

    private func row(_ d: Debt) -> some View {
        let bal = max(0, d.balance), prin = max(bal, d.principal)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.label).font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text(d.isOwed ? "Owes you" : "You owe").font(.jade(size: 12)).foregroundStyle(d.isOwed ? Jade.positive : Jade.negative)
                }
                Spacer()
                Text(bal <= 0 ? "Cleared" : "\(currency)\(JSNumber.toFixed(bal, 2)) of \(currency)\(JSNumber.toFixed(prin, 2))")
                    .font(.jade(size: 14).monospacedDigit()).foregroundStyle(Jade.ink2)
            }
            ProgressView(value: prin > 0 ? 1 - bal / prin : 1).tint(Jade.positive)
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
                Button("Repayment") { adjusting = (d, true) }
                Spacer()
                Button(d.isOwed ? "Lent more" : "Borrowed more") { adjusting = (d, false) }
                Spacer()
                Button("Remove", role: .destructive) { removing = d }
            }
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
            NewDebtForm(currency: currency, linking: keys.sorted().first) { label, amount, owedToMe in onLink(nil, label, amount, owedToMe) } onCancel: { creating = false }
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
    let onSave: (String, Double, Bool) -> Void
    let onCancel: () -> Void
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
                LabeledContent(linking == nil ? "Owed now (\(currency.trimmingCharacters(in: .whitespaces)))"
                                              : "Owed before these (\(currency.trimmingCharacters(in: .whitespaces)))") {
                    TextField("0.00", text: $amount).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("New debt")
        .toolbar {
            if linking == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(label.trimmingCharacters(in: .whitespaces), OnboardingFlow.number(amount), owedToMe) }
                    .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty || (linking == nil && OnboardingFlow.number(amount) <= 0))
            }
        }
        .onAppear { if label.isEmpty, let l = linking { label = l.capitalized } }
    }
}

private struct AmountAlert: View {
    let onDone: (Double) -> Void
    @State private var text = ""
    var body: some View {
        TextField("0.00", text: $text)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
        Button("Save") { onDone(OnboardingFlow.number(text)) }
        Button("Cancel", role: .cancel) { onDone(0) }
    }
}
