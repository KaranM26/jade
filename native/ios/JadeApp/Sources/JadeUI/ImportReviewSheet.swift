import SwiftUI
import JadeCore

/// D-founder-19 — "Check what came in". Opens after an import when there are merchants or senders
/// the person has not confirmed: money in first (a salary must never be silently not counted),
/// then money out grouped by what Jade suggests, so a whole group is one look. Every change is
/// remembered for future imports; "Looks right" confirms everything still on screen.
/// Ask Jade sits at the bottom, for "Billa and Spar are groceries" without leaving.
struct ImportReviewSheet: View {
    let revision: Int
    let ask: AskModel
    let onPickOut: (ImportReview.Out, String) -> Void
    let onToggleOut: (ImportReview.Out) -> Void
    let onKind: (ImportReview.In, CreditKind) -> Void
    let onConfirm: (ImportReview.Model) -> Void
    let onLater: (ImportReview.Model) -> Void
    /// Karan 2026-12-14: tick many, file them in one go.
    var onPickMany: ([ImportReview.Out], String) -> Void = { _, _ in }
    var onMoveMany: ([ImportReview.Out]) -> Void = { _ in }
    var onKindMany: ([ImportReview.In], CreditKind) -> Void = { _, _ in }
    @State private var selecting = false
    @State private var picked: Set<String> = []
    @State private var model = ImportReview.Model(ins: [], groups: [])
    @State private var keys: [String] = Categories.builtIn
    @State private var currency = "€"
    @State private var asking = false
    @State private var loaded = false
    /// Karan 2026-12-13: make a category right here instead of filing into a near-miss one.
    @State private var creatingFor: ImportReview.Out?
    /// Rows opened to show their payments (and their full name), by row id.
    @State private var expanded: Set<String> = []
    @State private var db: JadeDB?

    var body: some View {
        // Karan 2026-12-14: the system's own list selection, so a finger dragged down the circles (or two fingers
        // anywhere) ticks every row it passes, as in Mail and Files
        List(selection: $picked) {
            Group {
                if loaded && model.isEmpty {
                    Text("Everything is checked. \(Brand.name) will ask again when something new comes in.")
                        .font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                }
                if !model.isEmpty {
                    // Karan 2026-12-13: money in and money out must never read as one list
                    Section { summary }
                }
                if !model.ins.isEmpty {
                    Section {
                        if selecting && model.ins.count > 1 {
                            let all = model.ins.allSatisfy { picked.contains($0.id) }
                            Button(all ? String(localized: "Clear") : String(localized: "Select all")) {
                                if all { picked.subtract(model.ins.map(\.id)) } else { picked.formUnion(model.ins.map(\.id)) }
                            }
                            .font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                        }
                        ForEach(model.ins) { i in Group { if selecting { pickInRow(i) } else { inRow(i) } }.tag(i.id).selectionDisabled(!selecting) }
                    } header: {
                        sideHeader(String(localized: "Money in"), String(localized: "Income, refunds, transfers to you"),
                                   icon: "arrow.down.left", total: model.inTotal, incoming: true)
                    } footer: {
                        Text("Own transfers are shown but count as neither money in nor money out. Your salary should say Income.")
                    }
                }
                if !model.groups.isEmpty {
                    Section {
                        EmptyView()
                    } header: {
                        sideHeader(String(localized: "Money out"), String(localized: "What you spent, by category"),
                                   icon: "arrow.up.right", total: model.outTotal, incoming: false)
                    }
                }
                ForEach(model.groups) { g in
                    Section {
                        ForEach(g.items) { o in Group { if selecting { pickRow(o) } else { outRow(o) } }.tag(o.id).selectionDisabled(!selecting) }
                    } header: {
                        HStack {
                            Text(title(g.id))
                            Spacer()
                            if selecting {
                                let all = g.items.allSatisfy { picked.contains($0.id) }
                                Button(all ? String(localized: "Clear") : String(localized: "Select all")) {
                                    if all { picked.subtract(g.items.map(\.id)) } else { picked.formUnion(g.items.map(\.id)) }
                                }
                                .font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.accent).textCase(nil)
                            }
                            Text(verbatim: signed(g.total, incoming: false)).monospacedDigit().lineLimit(1).fixedSize()
                        }
                    } footer: {
                        if g.id == "unsure" { Text("Nothing could tell what these are. Pick a category, or ask \(Brand.name) below.") }
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        #if os(iOS)
        .environment(\.editMode, .constant(selecting ? .active : .inactive))
        #endif
        .tint(Jade.listTick)   // the same system tick as Find & edit (Design 12-30, dark 4)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .navigationTitle("Check what came in")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Later") { onLater(model) } }
            if !model.outs.isEmpty || !model.ins.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button(selecting ? String(localized: "Cancel") : String(localized: "Select")) {
                        withAnimation(.snappy) { selecting.toggle(); picked = [] }
                    }
                }
            }
        }
        .task(id: revision) { reload() }
        .sheet(item: $creatingFor) { o in
            // made, saved, and this merchant filed into it in one move; it then shows in every menu here
            NewCategorySheet { key in
                creatingFor = nil
                if let key { onPickOut(o, key) }
                reload()
            }
        }
        .sheet(isPresented: $asking, onDismiss: { ask.extraContext = nil; reload() }) {
            NavigationStack { AskSheet(model: ask) { asking = false } }
        }
    }

    private func reload() {
        guard let db = (try? DeviceStore.load()) ?? nil else { loaded = true; return }
        self.db = db
        model = ImportReview.build(db)
        keys = db.pickerKeys
        currency = AskContext.currencySymbol(db.profile?.currency)
        loaded = true
    }

    private func title(_ id: String) -> String {
        switch id {
        case "unsure": return String(localized: "Needs a category")
        case "excluded": return String(localized: "Own transfers")
        default: return Categories.label(id)
        }
    }

    private func amount(_ count: Int, _ total: Double, incoming: Bool) -> String {
        let v = signed(total, incoming: incoming)
        return count == 1 ? String(localized: "1 payment · \(v)") : String(localized: "\(count) payments · \(v)")
    }

    private func name(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// Always to the cent, so group totals visibly add up to their side's total (rounded parts did not: 385+221+44 ≠ 649).
    private func signed(_ v: Double, incoming: Bool) -> String {
        "\(incoming ? "+" : "−")\(currency)\(Money.num(v, 2))"
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// B9: what this check covers. E2: totals of what counts; moved money said apart.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let a = model.firstDate, let b = model.lastDate {
                let range = a == b ? DayText.short(a) : "\(DayText.short(a)) – \(DayText.short(b))"
                Text(model.paymentCount == 1 ? String(localized: "1 payment · \(range)")
                                             : String(localized: "\(model.paymentCount) payments · \(range) · \(model.inPaymentCount) money in"))
                    .font(.jade(size: 13.5, weight: .medium)).foregroundStyle(Jade.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // E7: side by side, stacked at the largest text sizes so an amount never breaks
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                tile(String(localized: "Money in"), signed(model.inTotal, incoming: true), model.ins.count, incoming: true)
                tile(String(localized: "Money out"), signed(model.outTotal, incoming: false), model.outs.count, incoming: false)
            }
            if model.movedTotal > 0 {
                Text("\(currency)\(Money.num(model.movedTotal, 2)) in own transfers is in neither total.")
                    .font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).fixedSize(horizontal: false, vertical: true)
            }
        }
        // walk finding 4: with no side inset the first character was cut ("87" read "37", "€" lost); the rows' own margin
        .listRowInsets(EdgeInsets(top: 4, leading: ImportReviewSheet.rowInset, bottom: 4, trailing: ImportReviewSheet.rowInset))
        .listRowBackground(Color.clear)
    }
    /// The inset-grouped list's own row margin on iPhone.
    static let rowInset: CGFloat = 20

    private func tile(_ title: String, _ value: String, _ n: Int, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: incoming ? "arrow.down.left" : "arrow.up.right")
                .font(.jade(size: 13, weight: .semibold)).foregroundStyle(incoming ? Jade.positive : Jade.ink2)
            Text(verbatim: value).font(.jade(size: 22, weight: .bold).monospacedDigit())
                .foregroundStyle(incoming ? Jade.positive : Jade.ink).minimumScaleFactor(0.6).lineLimit(1)
            Text(n == 0 ? String(localized: "All checked") : n == 1 ? String(localized: "1 to check") : String(localized: "\(n) to check"))
                .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func sideHeader(_ title: String, _ sub: String, icon: String, total: Double, incoming: Bool) -> some View {
        // M8: at the largest sizes the total goes under the title instead of squeezing it mid-word
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: icon).font(.jade(size: 17, weight: .bold))
                    .foregroundStyle(incoming ? Jade.positive : Jade.ink)
                Text(sub).font(.jade(size: 12)).foregroundStyle(Jade.ink3).textCase(nil)
            }
            if !typeSize.isAccessibilitySize { Spacer() }
            Text(verbatim: signed(total, incoming: incoming)).font(.jade(size: 15, weight: .semibold).monospacedDigit())
                .foregroundStyle(incoming ? Jade.positive : Jade.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .textCase(nil)
        .padding(.top, 8)
    }

    /// The name and count; tap to open the payments (and the whole name, however long), long-press to read it.
    private func nameBlock(id: String, label: String, count: Int, total: Double, incoming: Bool) -> some View {
        let open = expanded.contains(id)
        return Button {
            withAnimation(.snappy) { if open { expanded.remove(id) } else { expanded.insert(id) } }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Jade.ink3)
                    .rotationEffect(.degrees(open ? 90 : 0))
                VStack(alignment: .leading, spacing: 3) {
                    Text(name(label)).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        .lineLimit(open ? nil : 2).fixedSize(horizontal: false, vertical: open)
                    Text(amount(count, total, incoming: incoming)).font(.jade(size: 12.5).monospacedDigit()).foregroundStyle(Jade.ink3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Text(name(label)) }
        .accessibilityHint(open ? Text("Hides the payments") : Text("Shows each payment"))
    }

    @ViewBuilder private func paymentList(_ list: [ImportReview.Payment], incoming: Bool, label: String) -> some View {
        VStack(spacing: 8) {
            ForEach(list) { p in
                HStack(alignment: .firstTextBaseline) {
                    Text(DayText.short(p.date))
                        .font(.jade(size: 13).monospacedDigit()).foregroundStyle(Jade.ink2)
                        .frame(minWidth: 64, alignment: .leading)
                    // the bank's own text when it differs from the grouped name (e.g. a branch number)
                    Text(name(p.text) == name(label) ? "" : name(p.text)).font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).lineLimit(2)
                    Spacer()
                    Text(verbatim: signed(p.amount, incoming: incoming)).font(.jade(size: 13.5, weight: .medium).monospacedDigit()).lineLimit(1).fixedSize()
                        .foregroundStyle(incoming ? Jade.positive : Jade.ink)
                }
            }
        }
        .padding(.leading, 18).padding(.top, 4)
    }

    @ViewBuilder private func inRow(_ i: ImportReview.In) -> some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                nameBlock(id: i.id, label: i.label, count: i.count, total: i.total, incoming: true)
                if i.notCounted {
                    // E9: decided and correctly not counted, so neutral, not a warning
                    Label("Own transfer, not money in", systemImage: "arrow.left.arrow.right")
                        .font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                } else if i.back > 0 {
                    // walk finding 11: money back nets spending, so it is not in the money-in total above (Design 12-26)
                    Label("Lowers your spending, not money in", systemImage: "arrow.uturn.backward")
                        .font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                }
            }
            Spacer()
            Menu {
                ForEach(CreditKind.choices, id: \.self) { k in
                    Button { onKind(i, k) } label: {
                        if k == (i.kind ?? .income).asChoice { Label(k.label, systemImage: "checkmark") } else { Text(k.label) }
                    }
                }
            } label: {
                Text(i.kind?.label ?? String(localized: "Income?"))
                    .font(.jade(size: 14, weight: .semibold))
                    .foregroundStyle(Jade.accent)
            }
            .accessibilityLabel(Text("What \(name(i.label)) is"))
        }
        if expanded.contains(i.id), let db {
            paymentList(ImportReview.payments(db, in: i), incoming: true, label: i.label)
        }
        }
    }

    @ViewBuilder private func outRow(_ o: ImportReview.Out) -> some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(alignment: .firstTextBaseline) {
            nameBlock(id: o.id, label: o.label, count: o.count, total: o.total, incoming: false)
            Spacer()
            if o.excluded {
                // Design pilot walk M5: the tag says what the row IS (moved, not counted); counting it is a menu choice,
                // never a one-tap toggle
                Menu {
                    Button("Count it as spending") { onToggleOut(o) }
                } label: {
                    Text("Own transfer").font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                }
            } else {
                Menu {
                    Button { creatingFor = o } label: { Label("New category…", systemImage: "plus") }
                    Divider()
                    ForEach(keys.filter { !Corrections.isUnplaced($0) }, id: \.self) { k in
                        Button { onPickOut(o, k) } label: {
                            if k == o.category { Label(Categories.label(k), systemImage: "checkmark") } else { Text(Categories.label(k)) }
                        }
                    }
                    Divider()
                    Button("Own transfer") { onToggleOut(o) }
                } label: {
                    Text(o.unsure ? String(localized: "Choose") : Categories.label(o.category))
                        .font(.jade(size: 14, weight: .semibold))
                        .foregroundStyle(o.unsure ? Jade.warn : Jade.accent)
                }
                .accessibilityLabel(Text("Category for \(name(o.label))"))
            }
        }
        if expanded.contains(o.id), let db {
            paymentList(ImportReview.payments(db, out: o), incoming: false, label: o.label)
        }
        }
    }

    /// Select mode's row: content only; the list draws the circle and handles taps and swipes.
    private func pickRow(_ o: ImportReview.Out) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name(o.label)).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(2)
                Text(amount(o.count, o.total, incoming: false)).font(.jade(size: 12.5).monospacedDigit()).foregroundStyle(Jade.ink3)
            }
            Spacer()
            Text(o.excluded ? String(localized: "Own transfer") : o.unsure ? String(localized: "Choose") : Categories.label(o.category))
                .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
        }
    }

    private func pickInRow(_ i: ImportReview.In) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name(i.label)).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).lineLimit(2)
                Text(amount(i.count, i.total, incoming: true)).font(.jade(size: 12.5).monospacedDigit()).foregroundStyle(Jade.ink3)
            }
            Spacer()
            Text(i.kind?.label ?? String(localized: "Income?")).font(.jade(size: 13)).foregroundStyle(Jade.ink3)
        }
    }

    private var pickedOuts: [ImportReview.Out] { model.outs.filter { picked.contains($0.id) } }
    private var pickedIns: [ImportReview.In] { model.ins.filter { picked.contains($0.id) } }

    /// Applies to one side; the other side's ticks stay so a mixed selection can be finished in two picks.
    private func done(_ ids: [String]) {
        picked.subtract(ids)
        if picked.isEmpty { selecting = false }
    }

    private var bulkBar: some View {
        let n = picked.count
        let ins = pickedIns, outs = pickedOuts
        return Menu {
            if !ins.isEmpty {
                Section(ins.count == 1 ? String(localized: "Money in: 1") : String(localized: "Money in: \(ins.count)")) {
                    ForEach(CreditKind.choices, id: \.self) { k in
                        Button(k.label) { onKindMany(ins, k); done(ins.map(\.id)) }
                    }
                }
            }
            if !outs.isEmpty {
                Section(outs.count == 1 ? String(localized: "Money out: 1") : String(localized: "Money out: \(outs.count)")) {
                    ForEach(keys.filter { !Corrections.isUnplaced($0) }, id: \.self) { k in
                        Button(Categories.label(k)) { onPickMany(outs, k); done(outs.map(\.id)) }
                    }
                    Divider()
                    Button("Own transfer") { onMoveMany(outs); done(outs.map(\.id)) }
                }
            }
        } label: {
            Text(n == 0 ? String(localized: "Tick the ones that belong together")
                 : ins.isEmpty ? (n == 1 ? String(localized: "Set category for 1") : String(localized: "Set category for \(n)"))
                 : outs.isEmpty ? (n == 1 ? String(localized: "Set what 1 is") : String(localized: "Set what \(n) are"))
                 : String(localized: "Set for \(n)"))
                .font(.jade(size: 16.5, weight: .semibold))
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(n == 0 ? Jade.hairline : Jade.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .foregroundStyle(n == 0 ? Jade.ink3 : Jade.onAccent)
        }
        .disabled(n == 0)
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
        .background(Jade.bg)
    }

    @ViewBuilder private var bottomBar: some View {
        if selecting { bulkBar } else { normalBar }
    }

    private var normalBar: some View {
        VStack(spacing: 10) {
            Button { ask.extraContext = AskContext.review(model, currency: currency); asking = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkle.magnifyingglass").foregroundStyle(Jade.accent)
                    Text("Tell \(Brand.name) what these are").foregroundStyle(Jade.ink3)
                    Spacer(minLength: 0)
                }
                .font(.jade(size: 15)).padding(.horizontal, 16).frame(height: 46)
                .background(Jade.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            if !model.isEmpty {
                Button { onConfirm(model) } label: {
                    Text("Looks right").font(.jade(size: 16.5, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(Jade.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .foregroundStyle(Jade.onAccent)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
        .background(Jade.bg)
    }
}

/// What "Later" put off, so the review does not reopen for the same merchants after every sync.
/// Only stops it opening by itself; Find & edit → Check what came in still shows them.
enum ImportReviewDeferral {
    private static let key = "jade.importReview.later.v1"
    static var keys: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func add(_ k: Set<String>) { UserDefaults.standard.set(Array(keys.union(k)), forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
