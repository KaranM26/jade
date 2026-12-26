import SwiftUI
import Charts
import JadeCore

/// E1 — History's charts. The numbers are all `JadeCore.HistoryCharts` (vector-checked);
/// these views only draw them, and every bar or slice opens what it is made of.

/// A y-axis value as amounts are written (`Money.num`: "€1.000" in German, never "€1,000"), and fewer
/// marks at the largest text so labels do not print over each other (build 6 walk, findings 5 and 7).
func axisAmount(_ v: AxisValue, _ currency: String) -> String { currency + Money.num(v.as(Double.self) ?? 0, 0) }
func axisMarkCount(_ size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 3 : 5 }

/// Spending over time: week / month by day, 6M / year by month. A bar opens that period.
struct SpendingOverTimeSection: View {
    let db: JadeDB
    let currency: String
    let onPick: (HistoryCharts.Bucket) -> Void
    @State private var range = HistoryCharts.Range.month
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let s = HistoryCharts.spending(range, transactions: db.transactions, today: .today())
        Section {
            VStack(alignment: .leading, spacing: 10) {
                // the amount never breaks over two lines; at the largest text the span goes under it
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
                layout {
                    Text("\(currency)\(Money.num(Double(s.total), 0))").font(.jade(size: 26, weight: .bold).monospacedDigit()).foregroundStyle(Jade.ink)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(range.span).font(.jade(size: 13)).foregroundStyle(Jade.ink3)
                }
                // walk finding 2 (recheck A1): an average would count the days the statement does not cover
                if DataEnd.through(transactions: db.transactions, banks: db.bankConnections, rule: db.cycleRule, today: .today()) == nil {
                    Text(s.verdict(currency: currency)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
                Picker("Range", selection: $range) {
                    ForEach(HistoryCharts.Range.allCases) { Text($0.pill).tag($0) }
                }
                .pickerStyle(.segmented)
                    .padding(.bottom, size.isAccessibilitySize ? 12 : 0)   // Design review 12-26 (6): the axis label clear of it
                // Bars sit at their index, not their date string: iOS 27 ignores a filtered value list on a
                // categorical axis and labelled all 30 days on top of each other. A numeric axis honours it.
                let n = s.buckets.count, step = max(1, n / (size.isAccessibilitySize ? 3 : 6))
                Chart(Array(s.buckets.enumerated()), id: \.offset) { i, b in spendBar(i, b.total) }
                .chartXScale(domain: -0.5...(Double(n) - 0.5))
                .chartXAxis {
                    // counted back from today's bar, so the newest is always labelled and none sit on the clipped edge
                    AxisMarks(values: (1..<max(n, 1)).filter { (n - 1 - $0) % step == 0 }) { v in
                        AxisValueLabel(anchor: .top) { Text(v.as(Int.self).map { s.buckets[$0].short } ?? "").fixedSize() }
                    }
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: axisMarkCount(size))) { v in AxisGridLine(); AxisValueLabel { Text(axisAmount(v, currency)) } } }
                .chartOverlay { proxy in indexTapLayer(proxy) { i in if s.buckets.indices.contains(i) { onPick(s.buckets[i]) } } }
                .frame(height: 170)
                .accessibilityLabel("Spending over the \(range.span), \(currency)\(Money.num(Double(s.total), 0)) in total")
                Text(range.byMonth ? String(localized: "Tap a bar to see what you spent and received that month.") : String(localized: "Tap a bar to see what you spent and received that day."))
                    .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
            }
            .padding(.vertical, 6)
        }
    }
}

/// What one cycle went to and came from, shop by shop (`MerchantSpend`). H4 (Flow 16): the cycle is the one
/// picked at the top of History, with the rows Money out counts (`History.shops`), so the shops add up to it.
struct MerchantMonthSection: View {
    let db: JadeDB
    let currency: String
    @Binding var offset: Int
    let today: CalendarDay
    /// Off when History's "This cycle" is hidden: the rest of the screen then stays on the current cycle.
    var canStep = true
    let onPick: (MerchantPick) -> Void
    @State private var showIncome = false
    @State private var showAll = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if let shop = History.shops(db: db, offset: offset, today: today) {
            let m = shop.bucket, p = shop.period
            let g = MerchantSpend.groups(p)
            let rows = showIncome ? MerchantSpend.income(g) : MerchantSpend.spending(g)
            Section {
                HStack {
                    // Design review 12-26: a 44 x 44 pt tap area
                    Button { offset += 1; showAll = false } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .disabled(!canStep || offset >= History.cyclesShown - 1).accessibilityLabel("Earlier cycle")
                    Spacer()
                    Text(offset == 0 ? String(localized: "Current cycle") : m.label).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        .multilineTextAlignment(.center)
                    Spacer()
                    Button { offset -= 1; showAll = false } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .disabled(offset == 0).accessibilityLabel("Later cycle")
                }
                .buttonStyle(.borderless)
                Picker("Show", selection: $showIncome) {
                    // recheck B4: at the largest text the segments carry only the word, the figures stack below
                    Text(size.isAccessibilitySize ? String(localized: "Spent") : String(localized: "Spent \(currency)\(Money.num(p.spent, 0))")).tag(false)
                    Text(size.isAccessibilitySize ? String(localized: "Received") : String(localized: "Received \(currency)\(Money.num(p.received, 0))")).tag(true)
                }
                .pickerStyle(.segmented)
                if size.isAccessibilitySize {
                    Text("Spent \(currency)\(Money.num(p.spent, 0))").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                    Text("Received \(currency)\(Money.num(p.received, 0))").font(.jade(size: 15)).foregroundStyle(Jade.ink2)
                }
                if rows.isEmpty { Text("Nothing in this period.").foregroundStyle(Jade.ink3) }
                ForEach(showAll ? rows : Array(rows.prefix(8))) { r in
                    Button {
                        onPick(MerchantPick(bucket: MerchantSpend.titled(r, m), period: MerchantSpend.rows(of: r.key, in: p)))
                    } label: { row(r) }
                    .buttonStyle(.plain)
                }
                if rows.count > 8 && !showAll {
                    Button("Show all \(rows.count)") { showAll = true }.font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.accent)
                }
            } footer: {
                Text("Own transfers are left out; refunds come off the shop.")
            }
        }
    }

    private func row(_ r: MerchantSpend.Group) -> some View {
        let v = showIncome ? r.received : r.spent
        // Design review 12-26 (5): at the largest text the shop's name has the full line, the amount below
        let big = size.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.label).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(big ? nil : 2).fixedSize(horizontal: false, vertical: true)
                Text("\(r.count)×").font(.jade(size: 12).monospacedDigit()).foregroundStyle(Jade.ink3)
            }
            if !big { Spacer() }
            Text("\(v < 0 || showIncome ? "+" : "−")\(currency)\(Money.num(abs(v), 2))")
                .font(.jade(size: 15).monospacedDigit()).lineLimit(1).fixedSize().foregroundStyle(v < 0 || showIncome ? Jade.positive : Jade.ink)
        }
        .contentShape(Rectangle())
    }
}

/// One shop's month, for `PeriodSheet`.
struct MerchantPick: Identifiable {
    let bucket: HistoryCharts.Bucket
    let period: HistoryCharts.Period
    var id: String { bucket.label }
}

/// The month chart (D-founder-24, map §1.6): per cycle, money in against money out, out split into bills and
/// everyday, and what was left over. Every payment counts, rent included; nothing from the plan is subtracted.
struct IncomeVsSpendingSection: View {
    let cycles: HistoryCharts.Cycles
    let currency: String
    @Environment(\.dynamicTypeSize) private var size
    private func whole(_ v: Double) -> String { (v < 0 ? "−" : "") + currency + Money.num(abs(v), 0) }
    var body: some View {
        let inLabel = String(localized: "Money in"), billsLabel = String(localized: "Bills"), dayLabel = String(localized: "Everyday")
        Section {
            VStack(alignment: .leading, spacing: 10) {
                if let v = cycles.verdict(currency: currency) {
                    Text(v).font(.jade(size: 13, weight: .medium))
                        .foregroundStyle(cycles.kept ? Jade.positive : Jade.negative)
                }
                Chart(cycles.columns) { c in
                    BarMark(x: .value(String(localized: "Cycle"), c.label), y: .value("€", c.income))
                        .position(by: .value(String(localized: "Series"), "in")).foregroundStyle(Jade.positive.opacity(0.75)).cornerRadius(4)
                    BarMark(x: .value(String(localized: "Cycle"), c.label), y: .value("€", c.bills))
                        .position(by: .value(String(localized: "Series"), "out")).foregroundStyle(Jade.ink2.opacity(0.8))
                    BarMark(x: .value(String(localized: "Cycle"), c.label), y: .value("€", c.everyday))
                        .position(by: .value(String(localized: "Series"), "out")).foregroundStyle(Jade.ink3.opacity(0.45))
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: axisMarkCount(size))) { v in AxisGridLine(); AxisValueLabel { Text(axisAmount(v, currency)) } } }
                // Design review 12-26 (6): at the largest text the list below names the months, so the axis does not
                .chartXAxis(size.isAccessibilitySize ? .hidden : .automatic)
                .padding(.top, size.isAccessibilitySize ? 12 : 0)
                .frame(height: 170)
                let legend = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 14))
                legend {
                    Legend(color: Jade.positive, label: inLabel)
                    Legend(color: Jade.ink2, label: billsLabel)
                    Legend(color: Jade.ink3.opacity(0.45), label: dayLabel)
                }
                // the statement under the chart: one line per cycle, newest first
                VStack(spacing: 6) {
                    ForEach(cycles.columns.reversed().filter(\.hasData)) { c in
                        // at the largest text: the cycle above its figures, so no amount breaks in half
                        let big = size.isAccessibilitySize
                        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
                        layout {
                            Text(c.label).font(.jade(size: 13, weight: .medium)).foregroundStyle(Jade.ink)
                            if !big { Spacer() }
                            if big {   // Design review 12-26: in and out each on its own line, never cut off
                                Text("in \(whole(Double(c.income)))").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).monospacedDigit()
                                Text("out \(whole(c.bills + c.everyday))").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).monospacedDigit()
                            } else {
                                Text("in \(whole(Double(c.income))) · out \(whole(c.bills + c.everyday))").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3).monospacedDigit()
                            }
                            Text(whole(c.saved)).font(.jade(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
                                .foregroundStyle(c.saved >= 0 ? Jade.positive : Jade.negative).frame(minWidth: big ? 0 : 64, alignment: big ? .leading : .trailing)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 4)
            }
            .padding(.vertical, 6)
        } footer: { Text("Every payment counts here, rent and bills included. Left over = money in − bills − everyday.") }
    }
}

/// The biggest categories across four cycles, three shown to start; a chip mutes a line
/// and carries the line's current value.
struct CompareSection: View {
    let cycles: HistoryCharts.Cycles
    let currency: String
    @Environment(\.dynamicTypeSize) private var size
    @State private var shown: Set<String>?

    var body: some View {
        let c = cycles.comparison
        let on = shown ?? c.shownByDefault
        Section {
            VStack(alignment: .leading, spacing: 10) {
                if let v = c.verdict { Text(v.sentence(currency: currency)).font(.jade(size: 13, weight: .medium)).foregroundStyle(Jade.ink2) }
                Chart {
                    ForEach(c.keys.filter(on.contains), id: \.self) { k in
                        let values = c.series[k] ?? []
                        ForEach(Array(zip(cycles.columns, values)), id: \.0.offset) { col, v in
                            LineMark(x: .value(String(localized: "Cycle"), col.label), y: .value("€", v), series: .value(String(localized: "Category"), k))
                                .foregroundStyle(Jade.category(k)).interpolationMethod(.monotone)
                            PointMark(x: .value(String(localized: "Cycle"), col.label), y: .value("€", v)).foregroundStyle(Jade.category(k)).symbolSize(28)
                        }
                    }
                }
                .chartYAxis { AxisMarks(values: .automatic(desiredCount: axisMarkCount(size))) { v in AxisGridLine(); AxisValueLabel { Text(axisAmount(v, currency)) } } }
                .chartXAxis(size.isAccessibilitySize ? .hidden : .automatic)   // recheck B2: they only read "2…" there
                .frame(height: 180)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(c.keys, id: \.self) { k in
                            let isOn = on.contains(k)
                            Button {
                                var next = on; if isOn { next.remove(k) } else { next.insert(k) }; shown = next
                            } label: {
                                HStack(spacing: 6) {
                                    Circle().fill(Jade.category(k)).frame(width: 9, height: 9)
                                    // the line's current value lives on its chip: end-of-line pills collide
                                    Text("\(c.labels[k] ?? k) · \(currency)\(Money.num(Double(c.series[k]?.last ?? 0), 0))").font(.jade(size: 13, weight: .medium))
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(isOn ? Jade.bg : .clear, in: Capsule())
                                .overlay(Capsule().strokeBorder(Jade.hairline))
                                .opacity(isOn ? 1 : 0.5)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }
}

/// The cycle's split as a ring, total in the middle. Tapping a slice opens it.
struct WhereItGoesDonut: View {
    let slices: [History.Slice]
    let total: Double
    let currency: String
    let onPick: (History.Slice) -> Void
    @State private var angle: Double?
    @Environment(\.dynamicTypeSize) private var size

    private var totalLabel: some View {
        VStack(spacing: 0) {
            Text("\(currency)\(Money.num(total, 0))").font(.jade(size: 22, weight: .bold).monospacedDigit()).foregroundStyle(Jade.ink)
            Text("spent").font(.jade(size: 12)).foregroundStyle(Jade.ink3)
        }
    }

    var body: some View {
        // Design review 12-26: at accessibility sizes the total goes above the ring, which it would cover
        VStack(spacing: 6) {
            if size.isAccessibilitySize { totalLabel }
            ring
        }
    }

    private var ring: some View {
        Chart(Array(slices.enumerated()), id: \.offset) { _, s in
            SectorMark(angle: .value(String(localized: "Spent"), s.total), innerRadius: .ratio(0.62), angularInset: 1.5)
                .cornerRadius(4).foregroundStyle(Jade.category(s.key))
        }
        .chartAngleSelection(value: $angle)
        .onChange(of: angle) { _, a in
            guard let a else { return }
            var run = 0.0
            for s in slices { run += s.total; if a <= run { onPick(s); break } }
            angle = nil
        }
        .chartBackground { _ in
            if !size.isAccessibilitySize { totalLabel }
        }
        .frame(height: 190)
        .padding(.vertical, 6)
        .accessibilityLabel("Where it went: \(slices.map { "\($0.label) \(currency)\(Money.num($0.total, 0))" }.joined(separator: ", "))")
    }
}

/// `openPeriodDetail`: one bar's spent and received, then every row behind it.
struct PeriodSheet: View {
    let bucket: HistoryCharts.Bucket
    let period: HistoryCharts.Period
    let currency: String
    @Environment(\.dynamicTypeSize) private var tileSize
    let onDone: () -> Void
    var body: some View {
        List {
            Group {
                Section {
                    // B4 (Design 12-26): side by side split "Ausgegeb / en" at the largest text sizes
                    (tileSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
                        Tile(label: String(localized: "Spent"), value: "\(currency)\(Money.num(period.spent, 0))", color: Jade.ink)
                        Tile(label: String(localized: "Received"), value: "\(currency)\(Money.num(period.received, 0))", color: Jade.positive)
                    }
                }
                Section {
                    if period.expenses.isEmpty && period.incomes.isEmpty {
                        Text("Nothing in this period.").foregroundStyle(Jade.ink3)
                    }
                    ForEach(period.incomes, id: \.id) { e in
                        Row(name: e.label ?? String(localized: "Income"), date: DayText.short(e.date), amount: "+\(currency)\(Money.num(e.amount, 2))", color: Jade.positive)
                    }
                    ForEach(Purchases.collapse(period.expenses), id: \.tx.id) { r in   // Flow 12: one row per purchase
                        // money back is a negative row: money in, not "−€-20"
                        Row(name: r.tx.merchant, date: DayText.short(r.tx.date), amount: "\(r.tx.amount < 0 ? "+" : "−")\(currency)\(Money.num(abs(r.tx.amount), 2))", color: r.tx.amount < 0 ? Jade.positive : Jade.ink)
                    }
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(bucket.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) } }
    }
}

/// `donutDrill`: a slice's transactions in that cycle.
struct DrillSheet: View {
    let slice: History.Slice
    let rows: [JadeCore.Transaction]
    let period: String
    let currency: String
    let onDone: () -> Void
    var body: some View {
        List {
            Group {
                Section {
                    if rows.isEmpty { Text("Nothing in this slice.").foregroundStyle(Jade.ink3) }
                    ForEach(rows, id: \.id) { t in
                        Row(name: t.merchant, date: DayText.short(t.date), amount: "\(t.amount < 0 ? "+" : "−")\(currency)\(Money.num(abs(t.amount), 2))", color: t.amount < 0 ? Jade.positive : Jade.ink)
                    }
                } header: {
                    Text("\(period) · \(currency)\(Money.num(rows.reduce(0) { $0 + $1.amount }, 2)) total")
                }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .navigationTitle(slice.label)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) } }
    }
}

// MARK: - small pieces

/// A tap on the plot, turned into the x value under it.
@ViewBuilder func tapLayer(_ proxy: ChartProxy, _ pick: @escaping (String) -> Void) -> some View {
    GeometryReader { g in
        Rectangle().fill(.clear).contentShape(Rectangle())
            .onTapGesture { p in
                guard let frame = proxy.plotFrame else { return }
                let x = p.x - g[frame].origin.x
                if let v: String = proxy.value(atX: x) { pick(v) }
            }
    }
}

/// One spending bar at index `i`, from zero to `total` (either side of it).
func spendBar(_ i: Int, _ total: Int) -> some ChartContent {
    let x0: Double = Double(i) - 0.3, x1: Double = Double(i) + 0.3, y: Double = Double(total)
    let bar = RectangleMark(xStart: .value(String(localized: "Period"), x0), xEnd: .value(String(localized: "Period"), x1),
                      yStart: .value(String(localized: "Zero"), 0.0), yEnd: .value(String(localized: "Spent"), y))
    return bar.foregroundStyle(Jade.accent.opacity(0.75)).cornerRadius(4)
}

/// `tapLayer` for a chart whose x is a bar index.
@ViewBuilder func indexTapLayer(_ proxy: ChartProxy, _ pick: @escaping (Int) -> Void) -> some View {
    GeometryReader { g in
        Rectangle().fill(.clear).contentShape(Rectangle())
            .onTapGesture { p in
                guard let frame = proxy.plotFrame else { return }
                if let v: Double = proxy.value(atX: p.x - g[frame].origin.x) { pick(Int(v.rounded())) }
            }
    }
}

private struct Legend: View {
    let color: Color, label: String
    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.7)).frame(width: 10, height: 10)
            Text(label).font(.jade(size: 12)).foregroundStyle(Jade.ink2)
        }
    }
}

private struct Tile: View {
    let label: String, value: String, color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            Text(value).font(.jade(size: 20, weight: .bold).monospacedDigit()).foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Row: View {
    let name: String, date: String, amount: String, color: Color
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Design review 12-26 (5): at the largest text the name has the full line and the amount goes below
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.jade(size: 15)).foregroundStyle(Jade.ink).lineLimit(size.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(date).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            if !size.isAccessibilitySize { Spacer() }
            Text(amount).font(.jade(size: 15).monospacedDigit()).foregroundStyle(color).lineLimit(1).fixedSize()
        }
    }
}
