import SwiftUI
import JadeCore

/// History: one cycle at a time — its total, where it went against what is
/// usual, and every transaction — with the inline search field at the top
/// (Flow 05 §3). The field runs the same `AskBar.route` as the floating bar;
/// only where the answer appears differs: a search filters this list in
/// place, and a question opens the Ask sheet.
struct HistoryScreen: View {
    @Environment(\.dynamicTypeSize) private var size
    let revision: Int
    let onAsk: (String) -> Void
    /// Flow 04: a row opens the category control for its merchant.
    var onCorrect: (JadeCore.Transaction) -> Void = { _ in }
    var onFindEdit: () -> Void = {}
    /// Flow 16 states: with no payments at all, the four ways to add them instead of empty charts.
    var onDoor: ((HistoryDoor) -> Void)? = nil

    @State private var db: JadeDB?
    @State private var offset = 0
    @State private var query = ""
    @State private var drillSlice: History.Slice?
    /// H2: the ten newest payments until "Show all"; back to ten on another cycle.
    @State private var showAllPayments = false
    @State private var cards = HistoryCardsStore.load()
    @State private var editingCards = false

    private var today: CalendarDay { .today() }
    private var currency: String { AskContext.currencySymbol(db?.profile?.currency) }
    private var index: AskBar.SearchIndex { db.map(AskBar.SearchIndex.init(db:)) ?? AskBar.SearchIndex(merchants: [], categoryNames: []) }
    private var route: AskBar.Route { AskBar.route(query, index: index) }

    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                if db?.profile == nil {
                    Text("No budget on this device yet.").foregroundStyle(Jade.ink3)
                } else if route == .empty {
                    cycleView
                } else {
                    searchView
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle("History")
        .toolbar { Button("Find & edit", action: onFindEdit).font(.jade(size: 15)) }
        .searchable(text: $query, prompt: String(localized: "Search or ask \(Brand.name)"))
        .onSubmit(of: .search) { if route == .ask { ask(query) } }
        .task(id: revision) { db = try? DeviceStore.load() }
        .sheet(item: $drillSlice) { s in
            NavigationStack {
                DrillSheet(slice: s, rows: db.map { HistoryCharts.drill(s, db: $0, offset: offset, today: today) } ?? [],
                           period: offset == 0 ? String(localized: "Current cycle") : History.summary(db: db!, offset: offset, today: today)?.period ?? "",
                           currency: currency) { drillSlice = nil }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $editingCards) {
            NavigationStack {
                CardsEditor(cards: $cards, title: String(localized: "Customise History"),
                            footer: String(localized: "Choose which sections you see and what order they come in. Hiding “This cycle” keeps the rest on the current cycle.")) { editingCards = false }
            }
            .presentationDetents([.medium])
        }
        .onChange(of: cards) { _, c in
            // a chart moved above another section goes back after it: "More charts" is always last
            if c.settled != c { cards = c.settled; return }
            HistoryCardsStore.save(c)
            if !c.isOn(.cycle) { offset = 0 }   // no picker on screen, so no other cycle either
        }
        .onChange(of: offset) { _, _ in showAllPayments = false }
    }

    private func ask(_ q: String) {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        onAsk(text)
        query = ""
    }

    // MARK: - Search, in place

    @ViewBuilder private var searchView: some View {
        if route == .ask {
            // A question: nothing is sent until this row is tapped (or Return).
            Section {
                Button { ask(query) } label: {
                    Label("Ask \(Brand.name): “\(query.trimmingCharacters(in: .whitespaces))”", systemImage: "sparkles")
                        .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent)
                }
            } footer: {
                Text("This reads as a question, so \(Brand.name) answers it. Searching your own transactions never uses a chat.")
            }
        } else if let db {
            let rows = Purchases.collapse(AskBar.results(query, in: db))   // Flow 12: one row per purchase
            Section {
                if rows.isEmpty {
                    Text("Nothing matches “\(query)”.").foregroundStyle(Jade.ink3)
                }
                ForEach(rows.prefix(300), id: \.tx.id) { r in
                    Button { onCorrect(r.tx) } label: { TxRow(tx: r.tx, currency: currency, parts: r.parts) }.buttonStyle(.plain)
                }
                Button { ask(query) } label: {
                    Label("Ask \(Brand.name) instead", systemImage: "sparkles").foregroundStyle(Jade.accent)
                }
            } header: {
                if !rows.isEmpty {
                    Text("\(rows.count) · \(currency)\(Money.num(rows.reduce(0) { $0 + $1.tx.amount }, 2))")
                }
            }
        }
    }

    // MARK: - One cycle

    @ViewBuilder private var cycleView: some View {
        if let db, db.transactions.isEmpty && db.incomes.isEmpty, let onDoor {
            // "No payments at all: the four doors instead of empty charts."
            Section {
                door("building.columns", String(localized: "Connect a bank")) { onDoor(.bank) }
                door("doc.text", String(localized: "Import a statement")) { onDoor(.statement) }
                door("doc.viewfinder", String(localized: "Snap a receipt")) { onDoor(.receipt) }
                door("square.and.pencil", String(localized: "Add one by hand")) { onDoor(.manual) }
            } header: {
                Text("Where's your money?")
            } footer: {
                Text("Your months and where the money went show up here.")
            }
        } else if let db, let s = History.summary(db: db, offset: offset, today: today) {
            let w = History.whereItGoes(db: db, offset: offset, today: today)
            ForEach(HistoryCardKey.slots(cards.visible, nothingSpent: w?.slices.isEmpty ?? true), id: \.self) { slot in
                switch slot {
                case .picker: picker(db: db, s: s)
                case .figures: figures(db: db, s: s)
                case .card(let k): section(k, db: db, w: w)
                case .moreCharts(let g):
                    // H3: each chart is one tap away; nothing is removed
                    let cycles = HistoryCharts.cycles(db: db, today: today)
                    let shown = g.filter { available($0, cycles: cycles) }
                    if !shown.isEmpty {
                        Section("More charts") {
                            ForEach(shown, id: \.self) { k in
                                NavigationLink { HistoryChartPage(key: k, db: db, cycles: cycles, currency: currency, offset: $offset, today: today, canStep: cards.isOn(.cycle)) } label: {
                                    Text(k.label).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                Button { editingCards = true } label: {
                    Label("Customise this screen", systemImage: "square.grid.2x2")
                        .font(.jade(size: 13, weight: .medium)).foregroundStyle(Jade.ink3)
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
    }

    private func door(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink)
        }
    }

    /// Flow 16 states: "Only one month of data: Compare categories and month by month are hidden until there are two."
    private func available(_ k: HistoryCardKey, cycles: HistoryCharts.Cycles?) -> Bool {
        switch k {
        case .incomeVsSpending: return (cycles?.columns.filter(\.hasData).count ?? 0) >= 2
        case .compare: return (cycles?.columns.filter(\.hasData).count ?? 0) >= 2 && !(cycles?.comparison.keys.isEmpty ?? true)
        default: return true
        }
    }

    /// "This cycle", top half: which cycle. Hidden with "This cycle", as before.
    @ViewBuilder private func picker(db: JadeDB, s: History.Summary) -> some View {
        Section {
            let big = size.isAccessibilitySize
            Picker("Cycle", selection: $offset) {
                ForEach(0..<History.cyclesShown, id: \.self) { o in
                    // Design review 12-26 (7, 9): every cycle shows its dates, in one date style; at the largest
                    // text (recheck B1) the dates get their own line below, so the picker shows a short name
                    let b = CycleBounds.offset(o, rule: db.cycleRule, today: today)
                    let r = HistoryRange.text(b)
                    Text(big ? (o == 0 ? String(localized: "Current") : DayText.short(b.start.iso)) : (o == 0 ? String(localized: "Current, \(r)") : r)).tag(o)
                }
            }
            if big { Text(HistoryRange.text(s.bounds)).font(.jade(size: 15)).foregroundStyle(Jade.ink2) }
        }
    }

    /// "This cycle", bottom half: the month's figures, under the chart when there is one to show.
    @ViewBuilder private func figures(db: JadeDB, s: History.Summary) -> some View {
        Section {
            // walk finding 2 (recheck A1): this month's figures stop where the payments do
            if offset == 0, let e = DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: today) {
                Text("as of \(DayText.short(e.iso))").font(.jade(size: 13)).foregroundStyle(Jade.ink3)
            }
            // D-founder-24: the cycle as a statement; no budget to measure against
            LabeledContent(String(localized: "Money in"), value: "\(currency)\(Money.num(s.income, 0))")
            LabeledContent(String(localized: "Money out"), value: "\(currency)\(Money.num(s.spent, 0))")
            LabeledContent(String(localized: "Left over"), value: (s.income - s.spent < 0 ? "−" : "") + "\(currency)\(Money.num(abs(s.income - s.spent), 0))")
            LabeledContent(s.days.isCurrent ? String(localized: "Day") : String(localized: "Cycle"), value: s.days.isCurrent ? String(localized: "\(s.days.passed) of \(s.days.total)") : String(localized: "\(HistoryRange.text(s.bounds)), closed"))
        }
    }

    /// One of History's other sections, in the order (and with the ones hidden) the user chose.
    @ViewBuilder private func section(_ k: HistoryCardKey, db: JadeDB, w: History.WhereItGoes?) -> some View {
        switch k {
        case .whereItGoes:
            if let w {
                Section {
                    if w.slices.isEmpty {
                        Text(offset == 0 ? String(localized: "Nothing spent yet this cycle.") : String(localized: "No spending in this cycle.")).foregroundStyle(Jade.ink3)
                    }
                    if !w.slices.isEmpty {
                        WhereItGoesDonut(slices: w.slices, total: w.shareBase, currency: currency) { drillSlice = $0 }
                    }
                    ForEach(Array(w.slices.enumerated()), id: \.offset) { _, slice in
                        Button { drillSlice = slice } label: {
                            SliceRow(slice: slice, total: w.shareBase, scale: w.slices.map { max($0.total, $0.usual ?? 0) }.max() ?? 1, currency: currency)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Where it went")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let note = w.note { Text(note.sentence(currency: currency)) }
                        if !w.slices.isEmpty { Text("Tap a slice or row to see those transactions.") }
                    }
                }
            }
        case .transactions:
            let rows = Purchases.collapse(History.transactions(db: db, offset: offset, today: today))   // Flow 12: one row per purchase
            Section("Transactions") {
                if rows.isEmpty { Text("None in this cycle.").foregroundStyle(Jade.ink3) }
                // H2: the ten newest, then "Show all"; fewer than eleven are all shown, with no button
                ForEach(showAllPayments ? rows : Array(rows.prefix(History.firstPayments)), id: \.tx.id) { r in
                    Button { onCorrect(r.tx) } label: { TxRow(tx: r.tx, currency: currency, parts: r.parts) }.buttonStyle(.plain)
                }
                if rows.count > History.firstPayments && !showAllPayments {
                    Button("Show all \(rows.count)") { showAllPayments = true }
                        .font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                }
            }
        default:
            EmptyView()   // the four charts are pages (HistoryChartPage)
        }
    }
}

/// One category against its usual: the bar is this cycle, the tick is what
/// it normally is by this point — on ONE scale across every row, so a full
/// bar means a big category, not just a full one.
struct SliceRow: View {
    let slice: History.Slice
    let total: Double
    let scale: Double
    let currency: String
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Flow 16 at the largest text: each label sits above its amount, and no amount breaks in half
            let big = size.isAccessibilitySize
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())) {
                Text(slice.label).foregroundStyle(Jade.ink)
                if !big { Spacer() }
                // A delta that rounds to €0 says nothing; the web prints "−€0" here.
                if let u = slice.usual, u > 0, JSNumber.toFixed(abs(slice.total - u), 0) != "0" {
                    let d = slice.total - u
                    // spending MORE is the negative direction, as on the web
                    Text("\(d > 0 ? "+" : "−")\(currency)\(Money.num(abs(d), 0))")
                        .font(.jade(size: 12).monospacedDigit()).lineLimit(1).fixedSize()
                        .foregroundStyle(d > 0 ? Jade.negative : Jade.positive)
                }
                Text("\(currency)\(Money.num(slice.total, 0)) · \(Money.num(slice.total / max(total, 0.01) * 100, 0))%")
                    .font(.jade(size: 14).monospacedDigit()).foregroundStyle(Jade.ink2).lineLimit(1).fixedSize()
            }
            if slice.usual != nil {
                GeometryReader { g in
                    let w = g.size.width
                    ZStack(alignment: .leading) {
                        Capsule().fill(Jade.hairline)
                        Capsule().fill(Jade.category(slice.key)).frame(width: w * min(1, slice.total / max(scale, 0.01)))
                        Rectangle().fill(Jade.ink).frame(width: 2, height: 10)
                            .offset(x: w * min(1, (slice.usual ?? 0) / max(scale, 0.01)) - 1)
                    }
                }
                .frame(height: 6)
                .accessibilityLabel("Usually \(currency)\(Money.num(slice.usual ?? 0, 0)) by now")
            }
        }
        .padding(.vertical, 2)
    }
}

struct TxRow: View {
    let tx: JadeCore.Transaction
    let currency: String
    /// Flow 12: more than 1 = this row is a whole purchase split over that many categories.
    var parts = 1
    var back: CreditKind? { tx.kind.flatMap(CreditKind.init(rawValue:)) }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Design review 12-26 (5): at the largest text the name has the full line and the amount goes below
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(tx.merchant.split(whereSeparator: \.isWhitespace).joined(separator: " ")).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                        .lineLimit(size.isAccessibilitySize ? nil : 2).fixedSize(horizontal: false, vertical: true)
                    // D6: the one row a treat made guilt-free
                    if tx.treatOk == true {
                        Text("guilt-free ✓").font(.jade(size: 10, weight: .bold)).foregroundStyle(Jade.positive)
                            .padding(.horizontal, 7).padding(.vertical, 1.5)
                            .background(Jade.positive.opacity(0.14), in: Capsule())
                    }
                }
                Text("\(DayText.short(tx.date)) · \(parts > 1 ? String(localized: "\(parts) categories") : Categories.label(tx.category))\(back.map { " · \($0.label.lowercased())" } ?? "")\(RowTag.text(tx.excluded == true ? (tx.settledBy != nil ? String(localized: " · same payment as your receipt") : tx.debtLinked != nil ? (tx.category == "debt_repayments" ? nil : String(localized: " · loan")) : String(localized: " · not counted")) : nil))")
                    .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            if !size.isAccessibilitySize { Spacer() }
            // money back (a refund, a friend paying back) is a negative row: shown as money in
            // P2: − on money out, + on money in; E7: an amount never breaks over two lines
            Text("\(tx.amount < 0 ? "+" : "−")\(currency)\(Money.num(abs(tx.amount), 2))")
                .font(.jade(size: 15).monospacedDigit()).lineLimit(1).fixedSize()
                .foregroundStyle(tx.excluded == true ? Jade.ink3 : tx.amount < 0 ? Jade.positive : Jade.ink)
        }
    }
}

/// The four ways to add payments, as on Overview's setup list.
enum HistoryDoor { case bank, statement, receipt, manual }

/// H3: one chart on its own page, reached from "More charts". Its taps open their sheets here.
struct HistoryChartPage: View {
    let key: HistoryCardKey
    let db: JadeDB
    let cycles: HistoryCharts.Cycles?
    let currency: String
    /// H4: "By shop" follows the cycle picked at the top of History, and steps it.
    @Binding var offset: Int
    let today: CalendarDay
    var canStep = true
    @State private var periodBucket: HistoryCharts.Bucket?
    @State private var merchantPick: MerchantPick?

    var body: some View {
        List {
            Group {
                switch key {
                case .overTime: SpendingOverTimeSection(db: db, currency: currency) { periodBucket = $0 }
                case .incomeVsSpending: if let cycles { IncomeVsSpendingSection(cycles: cycles, currency: currency) }
                case .compare: if let cycles, !cycles.comparison.keys.isEmpty { CompareSection(cycles: cycles, currency: currency) }
                case .byMerchant: MerchantMonthSection(db: db, currency: currency, offset: $offset, today: today, canStep: canStep) { merchantPick = $0 }
                default: EmptyView()
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(key.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $periodBucket) { b in
            NavigationStack {
                PeriodSheet(bucket: b, period: HistoryCharts.period(b, transactions: db.transactions, incomes: db.incomes),
                            currency: currency) { periodBucket = nil }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $merchantPick) { p in
            NavigationStack {
                PeriodSheet(bucket: p.bucket, period: p.period, currency: currency) { merchantPick = nil }
            }
            .presentationDetents([.medium, .large])
        }
    }
}

extension History.Slice: Identifiable {
    public var id: String { key ?? "smaller:" + (keys ?? []).joined(separator: ",") }
}

/// Design review 12-26 (9): a cycle's dates in the app's one short style ("28 Nov – 27 Dec").
enum HistoryRange {
    static func text(_ b: CycleBounds) -> String { "\(DayText.short(b.start.iso)) – \(DayText.short(b.end.iso))" }
}
