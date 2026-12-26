import SwiftUI
import JadeCore

/// Flow 01 §4's deferral, kept on the device beside the store (the web's `finly_setup_v1`).
/// Flags only, nothing personal, so UserDefaults; cleared with the store.
enum SetupStore {
    static let key = "jade.setup.v1"
    static func load() -> SetupState {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SetupState.self, from: $0) } ?? SetupState()
    }
    static func save(_ s: SetupState) {
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: key)
    }
    /// Written once, when onboarding ends with no data: the first deferral is the one that counts.
    static func deferIfFirst() {
        var s = load()
        guard s.deferred == nil else { return }
        s.deferred = ISO8601DateFormatter().string(from: Date())
        save(s)
    }
    static func dismiss(cycleStart: String) {
        var s = load(); s.dismissedCycle = cycleStart; save(s)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Above the hero, because a hero built on no data is not worth reading. States the
/// fact, does not scold; never blocks, counts down or shows a percentage.
struct SetupCard: View {
    let onOpen: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles").foregroundStyle(Jade.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Brand.name) has nothing to work with yet").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("Your cycle budget is a plan until some real spending lands. Two minutes closes it.")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
            }
            HStack {
                Button(action: onOpen) {
                    Text("Add your spending").font(.jade(size: 14, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                }
                Button("Not now", action: onDismiss).font(.jade(size: 14)).foregroundStyle(Jade.ink3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// The rails the phone has today, each with its state on the right (Telegram's pattern:
/// readable without opening anything). All four of Flow 01's rails.
struct SetupChecklist: View {
    let bankState: String
    let onBank: () -> Void
    let onManual: () -> Void
    let onStatement: () -> Void
    let onReceipt: () -> Void
    let onClose: () -> Void
    @State private var manualCount = 0
    @State private var importedCount = 0
    @State private var scannedCount = 0

    var body: some View {
        List {
            Group {
                Section {
                    row("building.columns", String(localized: "Connect a bank"), String(localized: "Automatic, keeps itself up to date"), bankState, onBank)
                    row("doc.text", String(localized: "Import a statement"), String(localized: "CSV free, always; PDF or photo read for you"),
                        importedCount > 0 ? String(localized: "\(importedCount) imported") : String(localized: "not started"), onStatement)
                    row("doc.viewfinder", String(localized: "Snap a receipt"), String(localized: "Read on this phone, never sent"),
                        scannedCount > 0 ? String(localized: "\(scannedCount) scanned") : String(localized: "not started"), onReceipt)
                    row("square.and.pencil", String(localized: "Add one by hand"), String(localized: "About thirty seconds"),
                        manualCount > 0 ? String(localized: "\(manualCount) added") : String(localized: "not started"), onManual)
                } footer: {
                    Text("Any one of them is enough to make the number real.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Finish setting up")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: onClose) } }
        .task {
            let tx = (try? DeviceStore.load())??.transactions ?? []
            manualCount = tx.filter { $0.source == "manual" }.count
            importedCount = tx.filter { $0.source == "import" }.count
            scannedCount = tx.filter { $0.source == "ocr" }.count
        }
    }

    private func row(_ icon: String, _ name: String, _ desc: String, _ state: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Jade.accent).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text(desc).font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                }
                Spacer()
                Text(state).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                Image(systemName: "chevron.right").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
            }
        }
        .buttonStyle(.plain)
    }
}

/// B6 — an expense or income by hand, written to the encrypted store as the web's
/// `saveExpense()` / `saveIncome()` write it (`source: "manual"`, the profile's currency).
struct AddEntrySheet: View {
    /// A5: an expense link's values, shown for confirmation — never saved unseen.
    var prefill: (amount: Double?, note: String)? = nil
    let onSaved: () -> Void
    let onCancel: () -> Void

    @State private var income = false
    @State private var date = Date()
    @State private var what = ""
    @State private var amountText = ""
    @State private var category = "other"
    @State private var pickedCategory = false
    @State private var creatingCategory = false
    @State private var confirmDup = false
    @State private var error: String?
    @State private var db: JadeDB?

    private var amount: Double { OnboardingFlow.number(amountText) }
    private var cur: String { AskContext.currencySymbol(db?.profile?.currency).trimmingCharacters(in: .whitespaces) }
    private var valid: Bool { !what.trimmingCharacters(in: .whitespaces).isEmpty && amount > 0 }
    private var iso: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso
    }

    var body: some View {
        Form {
            Group {
                Picker("Type", selection: $income) {
                    Text("Expense").tag(false)
                    // Design 12-26: here "Income" is any money in („Einnahme“), not the kind („Einkommen“)
                    Text(String(localized: "Money in (item)", defaultValue: "Income")).tag(true)
                }
                .pickerStyle(.segmented)
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                LabeledContent(income ? String(localized: "Description") : String(localized: "Merchant")) {
                    TextField(income ? "e.g. Salary" : "e.g. BILLA", text: $what).multilineTextAlignment(.trailing)
                }
                .onChange(of: what) {
                    // the web's autoClassify(): follow the merchant until a category is picked by hand
                    if !income, !pickedCategory, let db { category = BankSync.classifier(for: db).classify(what) }
                }
                LabeledContent("Amount (\(cur))") {
                    TextField("0.00", text: $amountText).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                }
                if !income {
                    Picker("Category", selection: Binding(get: { category }, set: { v in
                        if v == NewCategorySheet.tag { creatingCategory = true } else { category = v; pickedCategory = true }
                    })) {
                        ForEach(db?.pickerKeys ?? Categories.builtIn, id: \.self) { Text(Categories.label($0)).tag($0) }
                        Text("＋ New category…").tag(NewCategorySheet.tag)
                    }
                    .sheet(isPresented: $creatingCategory) {
                        NewCategorySheet { key in
                            creatingCategory = false
                            if let key { db = (try? DeviceStore.load()) ?? db; category = key; pickedCategory = true }
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(Jade.negative) }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(income ? String(localized: "Add income") : String(localized: "Add expense"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save(force: false) }.disabled(!valid) }
        }
        .confirmationDialog("You already have an identical expense (same merchant, date, and amount). Add it again anyway?",
                            isPresented: $confirmDup, titleVisibility: .visible) {
            Button("Add it again") { save(force: true) }
            Button("Cancel", role: .cancel) {}
        }
        .task {
            db = try? DeviceStore.load()
            if let p = prefill {
                what = p.note
                if let a = p.amount { amountText = JSNumber.toFixed(a, 2).replacingOccurrences(of: ".00", with: "") }
            }
        }
    }

    private func save(force: Bool) {
        guard let fresh = try? DeviceStore.load() else { error = String(localized: "There is no budget on this phone yet."); return }
        let name = what.trimmingCharacters(in: .whitespaces)
        let currency = fresh.profile?.currency
        do {
            let next: JadeDB
            if income {
                next = try fresh.inserting(transactions: [], incomes: [NewIncome(date: iso, label: name, amount: amount, currency: currency)], userID: nil)
            } else {
                let key = Classifier.dupKey(date: iso, amount: amount, merchant: name)
                if !force, fresh.transactions.contains(where: { Classifier.dupKey(date: $0.date, amount: $0.amount, merchant: $0.merchant) == key }) {
                    confirmDup = true; return
                }
                next = try fresh.inserting(transactions: [NewTransaction(date: iso, merchant: name, amount: amount, category: category,
                                                                         source: "manual", currency: currency)], incomes: [], userID: nil)
            }
            try DeviceStore.save(next.afterInsert())
            onSaved()
        } catch {
            self.error = String(localized: "Not saved: \(error.localizedDescription)")
        }
    }
}
