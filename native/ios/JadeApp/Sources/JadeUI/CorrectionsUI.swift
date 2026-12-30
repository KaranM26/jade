import SwiftUI
import JadeCore

/// Flow 04's screens. Every write goes through `Corrections` (JadeCore); these only show
/// and ask. The root owns the store write so one place reloads Overview afterwards.

/// The one confirmation surface (the web's `toast`), with an optional Undo: a single tap
/// that retags a whole merchant and writes a rule has to be recoverable.
struct Banner: Equatable {
    let message: String
    var undoLabel: String? = nil
    let id = UUID()
    static func == (a: Banner, b: Banner) -> Bool { a.id == b.id }
}

struct BannerView: View {
    let banner: Banner
    let onUndo: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Jade.positive)
            Text(banner.message).font(.jade(size: 14)).foregroundStyle(Jade.ink).frame(maxWidth: .infinity, alignment: .leading)
            if let u = banner.undoLabel {
                Button(u, action: onUndo).font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent).target44()
            }
        }
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

/// What a correction is aimed at: a merchant, by its grouping key.
struct PickTarget: Identifiable {
    let key: String, label: String, current: String
    /// The tapped row, when there is one: the purchase sheet's reconciliation line reads it.
    var txID: String? = nil
    /// B5/B6: the tapped payment itself, when the sheet should offer "just this one" and Delete.
    var tx: JadeCore.Transaction? = nil
    var id: String { key }
}

/// B5/B6: what the payment sheet can do to the one tapped row, beside the merchant-wide picks.
struct PaymentActions {
    let currency: String
    let onPickOne: (String) -> Void
    let onMoveOne: (Bool) -> Void
    /// nil when this row may not be deleted (feeds a debt, counted once with a receipt).
    let onDelete: (() -> Void)?
}

/// C5 — the inline category control, opened from the row where the mistake is noticed.
struct CategoryPicker: View {
    let target: PickTarget
    let categories: [String]
    let excluded: Bool
    let onPick: (String) -> Void
    let onToggleExcluded: () -> Void
    /// Flow 12: this row is one purchase counted once (receipt <-> bank row), with the way back.
    var settlement: (line: String, onUnlink: () -> Void)? = nil
    var payment: PaymentActions? = nil
    @State private var creating = false
    /// B5/B6: false = every payment from this merchant (and future imports), true = only the tapped one.
    @State private var justThis = false

    private var one: Bool { payment != nil && target.tx != nil && justThis }
    private var current: String { one ? target.tx!.category : target.current }

    var body: some View {
        List {
            Group {
                if let tx = target.tx, let p = payment {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(tx.merchant.split(whereSeparator: \.isWhitespace).joined(separator: " "))
                                .font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
                            Text(DayText.short(tx.date)).font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                            Text("\(tx.amount < 0 ? "+" : "−")\(p.currency)\(Money.num(abs(tx.amount), 2))")
                                .font(.jade(size: 26, weight: .semibold).monospacedDigit())
                                .foregroundStyle(tx.excluded == true ? Jade.ink3 : tx.amount < 0 ? Jade.positive : Jade.ink)
                                .lineLimit(1).minimumScaleFactor(0.5)
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                        Picker("Change", selection: $justThis) {
                            Text("All from here").tag(false)
                            Text("Just this one").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    ForEach(categories, id: \.self) { k in
                        Button { if one { payment!.onPickOne(k) } else { onPick(k) } } label: {
                            HStack {
                                Text(Categories.label(k)).font(.jade(size: 16)).foregroundStyle(Jade.ink)
                                Spacer()
                                if k == current { Image(systemName: "checkmark").foregroundStyle(Jade.accent) }
                            }
                        }
                        .accessibilityAddTraits(k == current ? .isSelected : [])
                    }
                    // C7: a category that does not exist yet, made and picked in one move
                    Button { creating = true } label: {
                        Label("New category…", systemImage: "plus").font(.jade(size: 16)).foregroundStyle(Jade.accent)
                    }
                } footer: {
                    Text(one ? String(localized: "Only this payment changes. Others from here stay as they are.")
                             : String(localized: "Applies to every transaction from this merchant, now and in future imports."))
                }
                if let settlement {
                    Section {
                        Text(settlement.line).font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                        Button("Unlink", action: settlement.onUnlink).font(.jade(size: 16, weight: .medium)).foregroundStyle(Jade.accent)
                    }
                }
                Section {
                    if one, let tx = target.tx {
                        if tx.settledBy == nil {
                            let moved = tx.excluded == true
                            Button(moved ? String(localized: "Count this one as money out") : String(localized: "This one was an own transfer")) { payment!.onMoveOne(!moved) }
                                .font(.jade(size: 16, weight: .medium)).foregroundStyle(moved ? Jade.accent : Jade.warn)
                        }
                    } else {
                        Button(excluded ? String(localized: "Count as money out") : String(localized: "Own transfer"), action: onToggleExcluded)
                            .font(.jade(size: 16, weight: .medium)).foregroundStyle(excluded ? Jade.accent : Jade.warn)
                    }
                }
                if let del = payment?.onDelete {
                    Section {
                        Button(role: .destructive, action: del) {
                            Label("Delete this payment", systemImage: "trash").font(.jade(size: 16, weight: .medium)).foregroundStyle(Jade.negative)
                        }
                    } footer: {
                        Text("For a payment that is wrong or in twice. You can undo it right after.")
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(payment != nil && target.tx != nil ? String(localized: "Payment") : String(localized: "Category for \(target.label)"))
        .sheet(isPresented: $creating) {
            NewCategorySheet { key in
                creating = false
                if let key { if one { payment!.onPickOne(key) } else { onPick(key) } }
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// C6 — the review sheet: this cycle's unplaced rows, one decision per merchant, the
/// biggest first, with the size of each decision shown before it is made.
struct ReviewSheet: View {
    let revision: Int
    let onPick: (PickTarget, String) -> Void
    let onExclude: (PickTarget) -> Void
    let onFixCurrencies: () async -> Void
    let onClose: () -> Void
    @State private var model: OverviewModel?
    @State private var foreign = false
    @State private var converting = false
    @State private var keys: [String] = Categories.builtIn

    var body: some View {
        List {
            Group {
                if let s = model?.unplaced, !s.byMerchant.isEmpty {
                    Section {
                        ForEach(s.byMerchant) { g in
                            let cur = model?.currency ?? "€"
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    // the bank's own text: padded with runs of spaces, the shop often at the END ("E-COMM 15,00 IE D20 … O REVOLUT")
                                    Text(g.label.split(whereSeparator: \.isWhitespace).joined(separator: " "))
                                        .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                                    Text(g.count == 1 ? String(localized: "1 transaction · \(cur)\(Money.num(g.total, 2))") : String(localized: "\(g.count) transactions · \(cur)\(Money.num(g.total, 2))"))
                                        .font(.jade(size: 12.5).monospacedDigit()).foregroundStyle(Jade.ink3)
                                }
                                Spacer()
                                let t = PickTarget(key: g.key, label: g.label, current: "other")
                                Menu {
                                    ForEach(keys.filter { !Corrections.isUnplaced($0) }, id: \.self) { k in
                                        Button(Categories.label(k)) { onPick(t, k) }
                                    }
                                    Divider()
                                    Button("Own transfer") { onExclude(t) }
                                } label: {
                                    Text("Choose").font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent).target44()
                                }
                            }
                        }
                    } header: {
                        Text("\(s.count) transactions · \(model?.currency ?? "€")\(Money.num(s.amount, 0)) this cycle")
                    } footer: {
                        Text("Each choice applies to every transaction from that merchant, now and in future imports.")
                    }
                } else {
                    Text("Everything this cycle has a category.").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                }
                // A7 `fixCurrenciesBtn`: launch and every sync already convert; this is the retry,
                // shown only while some row is still in another currency (the web shows it always)
                if foreign {
                    Section {
                        Button {
                            converting = true
                            Task { await onFixCurrencies(); converting = false }
                        } label: {
                            Label(converting ? String(localized: "Converting…") : String(localized: "Fix foreign-currency amounts"), systemImage: "arrow.triangle.2.circlepath")
                                .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent)
                        }
                        .disabled(converting)
                    } footer: {
                        Text("Some amounts are in another currency. Converting puts them in yours at today’s ECB rate and keeps the original in the name.")
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("Sort them out")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) } }
        .task(id: revision) {
            let db = try? DeviceStore.load()
            model = db.flatMap { OverviewModel(db: $0) }
            keys = db?.pickerKeys ?? Categories.builtIn
            foreign = db.map(FX.hasForeign) ?? false
        }
    }
}

/// C4 — Find & edit: every row, searchable, many at once. Setting a category remembers
/// it per merchant; "don't count" learns a merchant rule only when all of it was picked.
struct FindEditScreen: View {

    @Environment(\.colorScheme) private var scheme
    #if os(iOS)
    private var setCategoryMenu: some View {
        Menu("Set category") {
            // Karan 2026-12-15: a new category and "moved" belong where the category is chosen, not under More
            Button { creatingFor = pickedExpenses } label: { Label("New category…", systemImage: "plus") }
            Divider()
            ForEach(keys, id: \.self) { k in Button(Categories.label(k)) { setCategory(pickedExpenses, k) } }
            Divider()
            Button("Own transfer") { onExclude(pickedExpenses, true); selection = [] }
        }
        .disabled(pickedExpenses.isEmpty)
    }
    private var whatIsMenu: some View {
        // Karan 2026-12-15: one menu for what a payment is, one name per idea (docs/plans/PLAN_labels_glossary.md)
        Menu("What is this?") {
            if !pickedCredits.isEmpty {
                Button("Income") { onSetKind(pickedCredits, .income); selection = [] }
                Button("Money back") { onSetKind(pickedCredits, .refund); selection = [] }
            }
            if !pickedExpenses.isEmpty {
                Button("Spending") { onExclude(pickedExpenses, false); selection = [] }
            }
            Button("Own transfer") { onExclude(selection, true); selection = [] }
            Divider()
            Button("Loan") { onSendToDebt(Set(items.filter { selection.contains($0.id) }.map { Corrections.key($0.name) }), selection, false); selection = [] }
            Button("Rental deposit") { onSendToDebt(Set(items.filter { selection.contains($0.id) }.map { Corrections.key($0.name) }), selection, true); selection = [] }
            if items.contains(where: { selection.contains($0.id) && $0.debt != nil }) {
                Menu("Not a loan") {
                    Button("Own transfer") { onUnlinkDebt(selection, true); selection = [] }
                    Button("Money in or out") { onUnlinkDebt(selection, false); selection = [] }
                }
            }
        }
        .disabled(selection.isEmpty)
    }
    #endif
    let revision: Int
    let onSetCategory: (Set<String>, String) -> Void
    let onExclude: (Set<String>, Bool) -> Void
    /// C8: the selected rows' senders feed a debt from now on.
    /// Sender keys, the selected rows, and whether it is a deposit (D-founder-36).
    var onSendToDebt: (Set<String>, Set<String>, Bool) -> Void = { _, _, _ in }
    /// Takes payments off their debt: `moved` = it was the user's own money.
    var onUnlinkDebt: (Set<String>, Bool) -> Void = { _, _ in }
    /// Re-files the selected money in (and remembers it for those senders).
    var onSetKind: (Set<String>, CreditKind) -> Void = { _, _ in }
    /// The all-merchants review (`openCategorizeModal()` without the unplaced filter).
    var onPickMerchant: (PickTarget, String) -> Void = { _, _ in }
    var onToggleMerchant: (PickTarget) -> Void = { _ in }
    /// C3 by hand (Karan, 2026-10-29: "where is the option to auto re-categorise?"): the same pass
    /// that runs after an import or a sync, on whatever still has no category.
    var onSortRest: (() async -> Void)? = nil
    /// D-founder-19: the import review, on demand (after "Later", or to look again).
    var onCheckNew: (() -> Void)? = nil
    let onClose: () -> Void

    /// `category` nil: an income row. `credit`: what a row of money IN is (incomes and money back).
    struct Item: Identifiable { let id: String, name: String, date: String, amount: Double, category: String?, excluded: Bool, credit: CreditKind?
        /// Flow 12: more than 1 = one purchase split over that many categories (shown once, at its total).
        var parts = 1
        /// The debt this payment feeds, if any (D-founder-36).
        var debt: String? = nil }
    @State private var items: [Item] = []
    @State private var keys: [String] = Categories.builtIn
    @State private var currency = "€"
    @State private var query = ""
    @State private var selection = Set<String>()
    /// The ticked expenses a new category is being made for (Karan 2026-12-15).
    @State private var creatingFor: Set<String>?
    /// Merchants (and senders) still without a category — what "Sort the rest" would work on.
    @State private var unsorted = 0
    @State private var sorting = false

    private var shown: [Item] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        let list = q.isEmpty ? items : items.filter {
            $0.name.lowercased().contains(q) || ($0.category.map { Categories.label($0).lowercased().contains(q) } ?? false)
        }
        return Array(list.prefix(500))
    }
    private var pickedExpenses: Set<String> { selection.filter { id in items.contains { $0.id == id && $0.category != nil } } }
    private var pickedCredits: Set<String> { selection.filter { id in items.contains { $0.id == id && $0.credit != nil } } }

    private func detail(_ it: Item) -> String {
        if it.parts > 1 { return String(localized: "\(it.parts) categories") }
        guard let k = it.credit else { return Categories.label(it.category ?? "other") }
        return k.isMoneyBack ? "\(k.label) · \(Categories.label(it.category ?? "other"))" : k.label
    }

    /// Loans & debts is a category AND a balance to pay down: after filing, ask which debt these pay
    /// (Karan 2026-12-15: "why does it not automatically move to the debts tab?").
    private func setCategory(_ ids: Set<String>, _ k: String) {
        onSetCategory(ids, k)
        if k == "debt_repayments" {
            let names = Set(items.filter { ids.contains($0.id) }.map { Corrections.key($0.name) })
            if !names.isEmpty { Task { try? await Task.sleep(for: .milliseconds(350)); onSendToDebt(names, ids, false) } }
        }
        selection = []
    }

    var body: some View {
        List(selection: $selection) {
            Group {
                if let onCheckNew {
                    Section {
                        Button(action: onCheckNew) {
                            Label("Check what came in", systemImage: "checklist")
                                .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent)
                        }
                    } footer: {
                        Text("Merchants and senders you haven’t confirmed yet, grouped, with \(Brand.name)’s suggestions.")
                    }
                }
                if let onSortRest {
                    Section {
                        Button {
                            Task { sorting = true; await onSortRest(); sorting = false }
                        } label: {
                            HStack {
                                Label(unsorted == 0 ? String(localized: "Everything has a category") : String(localized: "Sort the rest automatically"),
                                      systemImage: unsorted == 0 ? "checkmark.circle" : "sparkles")
                                    .font(.jade(size: 15, weight: .semibold))
                                Spacer()
                                if sorting { ProgressView().controlSize(.small) }
                            }
                        }
                        .foregroundStyle(unsorted == 0 ? Jade.ink3 : Jade.accent)
                        .disabled(unsorted == 0 || sorting)
                    } footer: {
                        if unsorted > 0 {
                            Text(unsorted == 1 ? String(localized: "1 merchant has no category yet. \(Brand.name) tries on this phone first; what is left goes to its AI when you are signed in, with people’s names masked.")
                                               : String(localized: "\(unsorted) merchants have no category yet. \(Brand.name) tries on this phone first; what is left goes to its AI when you are signed in, with people’s names masked."))
                        }
                    }
                }
                Section {
                    ForEach(shown) { it in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(2)
                                Text("\(DayText.short(it.date)) · \(detail(it))\(RowTag.text(it.debt != nil ? (detail(it) == Categories.label("debt_repayments") ? nil : String(localized: " · loan")) : it.excluded ? String(localized: " · not counted") : nil))")
                                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                            }
                            Spacer()
                            Text("\(it.credit != nil ? "+" : "−")\(currency)\(Money.num(it.amount, 2))")
                                .font(.jade(size: 15).monospacedDigit()).lineLimit(1).fixedSize()
                                .foregroundStyle(it.excluded ? Jade.ink3 : it.credit != nil ? Jade.positive : Jade.ink)
                        }
                    }
                } header: {
                    HStack {
                        Text(selection.isEmpty ? String(localized: "\(shown.count) shown · select rows to edit") : String(localized: "\(selection.count) of \(shown.count) selected"))
                        Spacer()
                        // `manageSelectAll`: every row the search is showing, or none
                        let all = !shown.isEmpty && shown.allSatisfy { selection.contains($0.id) }
                        Button(all ? String(localized: "Deselect all") : String(localized: "Select all shown")) { selection = all ? [] : Set(shown.map(\.id)) }
                            .font(.jade(size: 13, weight: .semibold)).textCase(nil)
                            .foregroundStyle(shown.isEmpty ? Jade.ink3 : Jade.accent)   // not the list tick tint: 3.39:1 as text
                            .disabled(shown.isEmpty)
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        .tint(Jade.listTick)   // the ticked circle: white tick reads in dark (Design 12-30, dark 4)
        #endif
        .searchable(text: $query, prompt: String(localized: "Search merchant or category"))
        .navigationTitle("Find & edit")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done", action: onClose) }
            ToolbarItem(placement: .cancellationAction) {
                NavigationLink(String(localized: "By merchant")) { MerchantsReview(revision: revision, onPick: onPickMerchant, onToggle: onToggleMerchant) }
            }
            #if os(iOS)
            if scheme != .dark {
                ToolbarItemGroup(placement: .bottomBar) { setCategoryMenu; Spacer(); whatIsMenu }
            }
            #endif
        }
        #if os(iOS)
        // dark: a solid bar, not see-through over the rows, built as Import review's (Design 12-30, dark 5; toolbarBackground
        // had no effect here). Light keeps the system bottom bar as before.
        .safeAreaInset(edge: .bottom) {
            if scheme == .dark {
                HStack {
                    setCategoryMenu.foregroundStyle(pickedExpenses.isEmpty ? Jade.ink3 : Jade.ink)
                    Spacer()
                    whatIsMenu.foregroundStyle(selection.isEmpty ? Jade.ink3 : Jade.ink)
                }
                .font(.jade(size: 16, weight: .semibold))
                .padding(.horizontal, 20).frame(minHeight: 52)
                .background(Jade.bg)
            }
        }
        #endif
        .sheet(isPresented: Binding(get: { creatingFor != nil }, set: { if !$0 { creatingFor = nil } })) {
            NewCategorySheet { key in
                if let key, let ids = creatingFor { setCategory(ids, key) }
                creatingFor = nil
            }
        }
        .task(id: revision) {
            guard let db = try? DeviceStore.load() else { return }
            keys = db.pickerKeys
            currency = AskContext.currencySymbol(db.profile?.currency)
            unsorted = Categorize.pending(db, billChecks: false).count
            items = (Purchases.collapse(db.transactions).map { r in
                        let t = r.tx
                        return Item(id: t.id, name: t.merchant, date: t.date, amount: abs(t.amount), category: t.category, excluded: t.excluded == true,
                             credit: t.amount < 0 ? (t.kind.flatMap(CreditKind.init(rawValue:)) ?? .refund) : nil, parts: r.parts, debt: t.debtLinked)
                     }
                   + db.incomes.map { e in
                        Item(id: e.id, name: e.label ?? String(localized: "Income"), date: e.date, amount: abs(e.amount), category: nil, excluded: e.excluded == true,
                             credit: e.kind.flatMap(CreditKind.init(rawValue:)) ?? .income, debt: e.debtLinked)
                     })
                .sorted { $0.date > $1.date }
        }
    }
}

/// C4 — every merchant at once (`openCategorizeModal()`): the unplaced first, then the busiest.
/// One choice per merchant, remembered for future imports, exactly like the review card's sheet.
struct MerchantsReview: View {
    let revision: Int
    let onPick: (PickTarget, String) -> Void
    let onToggle: (PickTarget) -> Void
    @State private var merchants: [Corrections.Merchant] = []
    @State private var keys: [String] = Categories.builtIn
    @State private var currency = "€"
    @State private var query = ""

    private var shown: [Corrections.Merchant] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? merchants : merchants.filter { $0.label.lowercased().contains(q) || Categories.label($0.category).lowercased().contains(q) }
    }

    var body: some View {
        List {
            Group {
                Section {
                    ForEach(shown) { m in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.label).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(2)
                                Text("\(m.count)× · \(currency)\(Money.num(m.total, 0))\(RowTag.text(m.excluded ? String(localized: " · not counted") : nil))")
                                    .font(.jade(size: 12.5).monospacedDigit()).foregroundStyle(Jade.ink3)
                            }
                            Spacer()
                            let t = PickTarget(key: m.key, label: m.label, current: m.category)
                            if m.excluded {
                                Button("Money out") { onToggle(t) }.font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                            } else {
                                Menu {
                                    ForEach(keys, id: \.self) { k in
                                        Button { onPick(t, k) } label: { k == m.category ? Label(Categories.label(k), systemImage: "checkmark") : Label(Categories.label(k), systemImage: "") }
                                    }
                                    Divider()
                                    Button("Own transfer") { onToggle(t) }
                                } label: {
                                    Text(Categories.label(m.category)).font(.jade(size: 14, weight: .semibold))
                                        .foregroundStyle(Corrections.isUnplaced(m.category) ? Jade.warn : Jade.accent)
                                }
                            }
                        }
                    }
                } footer: {
                    Text("Set the right category for each merchant. \(Brand.name) remembers your choice and applies it to future imports automatically.")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .searchable(text: $query, prompt: String(localized: "Search merchant or category"))
        .navigationTitle("By merchant")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: revision) {
            guard let db = try? DeviceStore.load() else { return }
            keys = db.pickerKeys
            currency = AskContext.currencySymbol(db.profile?.currency)
            merchants = Corrections.merchants(db.transactions)
        }
    }
}

/// A row's state ("· loan", "· not counted") reads quieter than its category: light weight, lighter ink.
enum RowTag {
    static func text(_ tag: String?) -> Text {
        guard let tag else { return Text(verbatim: "") }
        return Text(tag).fontWeight(.light).foregroundStyle(Jade.ink3.opacity(0.75))
    }
}
