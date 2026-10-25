import SwiftUI
import JadeCore

/// G2 — the Smart Shop tab (`renderShop`) and its add form (`openAddPantryModal`). The
/// figures and the learning live in `JadeCore/Shop.swift`.
struct ShopScreen: View {
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var page: Shop.Page?
    @State private var currency = "€"
    @State private var adding = false

    private var today: CalendarDay { .today() }
    private func whole(_ v: Double) -> String { (v < 0 ? "−" : "") + currency + JSNumber.toFixed(abs(v), 0) }

    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                if let p = page {
                    Section { hero(p) }
                    Section {
                        insight(p)
                    }
                    Section {
                        if p.list.isEmpty {
                            Text("All stocked up, nothing due.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                        }
                        ForEach(p.list) { r in
                            HStack(spacing: 8) {
                                Text(r.item.emoji)
                                Text(r.item.name).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                urgency(r)
                                Spacer()
                                Text(currency + JSNumber.toFixed(r.item.price, 2)).font(.jade(size: 14)).monospacedDigit().foregroundStyle(Jade.ink2)
                            }
                        }
                        if !p.list.isEmpty {
                            LabeledContent("Estimated total", value: currency + JSNumber.toFixed(p.listTotal, 2))
                                .font(.jade(size: 15, weight: .semibold))
                        }
                    } header: {
                        Text("Shopping list")
                    } footer: {
                        Text("Auto-generated from pantry")
                    }
                    Section {
                        if p.pantry.isEmpty {
                            Text("No pantry items yet. Add the things you buy regularly.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                        }
                        ForEach(p.pantry) { r in
                            row(r).swipeActions {
                                Button("Remove", role: .destructive) { _ = write { try $0.deletingPantryItem(id: r.id) }; load() }
                            }
                        }
                        Button { adding = true } label: { Label("Add item", systemImage: "plus") }
                    } header: {
                        Text("Pantry tracker")
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Smart Shop")
        .task(id: revision) { load() }
        .sheet(isPresented: $adding) {
            NavigationStack {
                PantryForm(currency: currency) { emoji, name, price, freq, last in
                    adding = false
                    _ = write { try $0.addingPantryItem(emoji: emoji, name: name, price: price, freqDays: freq, lastBought: last).db }
                    load()
                } onCancel: { adding = false }
            }
            .presentationDetents([.medium, .large])
        }
    }

    func hero(_ p: Shop.Page) -> some View {
        let w = p.week
        let tone: Color = switch w.tone { case .good: Jade.positive; case .warn: Jade.warn; case .bad: Jade.negative }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("WEEKLY GROCERY BUDGET").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                Text("\(w.pctUsed)% used").font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.onAccent)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(tone, in: Capsule())
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // the web prints "€-91 left"; the sign goes before the currency here
                Text(whole(w.left)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(tone)
                Text("left").font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink2)
            }
            Text("of \(whole(w.budget))/week · avg \(whole(w.actual))/week this cycle").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            StatStrip(cells: [StatCell(label: String(localized: "Spent"), value: whole(w.actual)),
                              StatCell(label: String(localized: "Budget"), value: whole(w.budget)),
                              StatCell(label: String(localized: "Left"), value: whole(w.left), tint: w.left < 0 ? Jade.negative : nil),
                              StatCell(label: String(localized: "Cycle"), value: whole(p.cycleBudget))]).padding(.top, 8)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    func insight(_ p: Shop.Page) -> some View {
        let md = String(localized: "Groceries are running at **\(whole(p.week.actual))/week** this cycle, **\(p.week.pctUsed)%** of your weekly budget.")
        return Text((try? AttributedString(markdown: md)) ?? AttributedString(md)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
    }

    func urgency(_ r: Shop.Row) -> some View {
        let text = r.days < 0 ? String(localized: "\(-r.days)d overdue") : String(localized: "due in \(r.days)d")
        let c = r.status == .overdue ? Jade.negative : Jade.warn
        return Text(text).font(.jade(size: 11, weight: .semibold)).foregroundStyle(c)
            .padding(.horizontal, 6).padding(.vertical, 2).background(c.opacity(0.14), in: Capsule())
    }

    func row(_ r: Shop.Row) -> some View {
        let i = r.item
        let due = r.days < 0 ? String(localized: "\(-r.days)d overdue") : r.days == 0 ? String(localized: "Due today") : String(localized: "Due in \(r.days)d")
        let last = CalendarDay(iso: i.lastBought).map(shortDay) ?? i.lastBought
        let tone: Color = r.status == .overdue ? Jade.negative : r.status == .soon ? Jade.warn : Jade.ink3
        return HStack(alignment: .center, spacing: 12) {
            Text(i.emoji).font(.jade(size: 22)).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(i.name).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                Text("Every \(i.freqDays)d\(i.learned ? " · learned" : "") · last bought \(last) · ~\(currency)\(JSNumber.toFixed(i.price, 2))")
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 4) {
                Text(due).font(.jade(size: 12, weight: .semibold)).foregroundStyle(tone)
                Button("Just bought") { _ = write { try $0.loggingPantryBought(id: i.id, on: today.iso) }; load() }
                    .font(.jade(size: 12, weight: .semibold)).buttonStyle(.bordered).controlSize(.small)
            }
        }
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        currency = AskContext.currencySymbol(db.profile?.currency)
        page = Shop.page(db: db, today: today)
    }
}

/// `openAddPantryModal` + `saveNewPantryItem`.
struct PantryForm: View {
    let currency: String
    let onSave: (String, String, Double, Int, String) -> Void
    let onCancel: () -> Void
    @State private var emoji = "🛒"
    @State private var name = ""
    @State private var price = ""
    @State private var freq = ""
    @State private var last = Date()

    var body: some View {
        Form {
            Group {
                LabeledContent("Emoji") { TextField("🛒", text: $emoji).multilineTextAlignment(.trailing).frame(maxWidth: 60) }
                LabeledContent("Item name") { TextField("e.g. Greek Yoghurt", text: $name).multilineTextAlignment(.trailing) }
                LabeledContent("Avg price (\(currency.trimmingCharacters(in: .whitespaces)))") {
                    TextField("2.49", text: $price).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                }
                LabeledContent("Refill every (days)") {
                    TextField("14", text: $freq).multilineTextAlignment(.trailing)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                }
                DatePicker("Last bought", selection: $last, in: ...Date(), displayedComponents: .date)
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Add pantry item")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") {
                    let c = Calendar.current.dateComponents([.year, .month, .day], from: last)
                    onSave(emoji, name.trimmingCharacters(in: .whitespaces), max(0, OnboardingFlow.number(price)),
                           Int(OnboardingFlow.number(freq)), CalendarDay(year: c.year!, month: c.month!, day: c.day!).iso)
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}
