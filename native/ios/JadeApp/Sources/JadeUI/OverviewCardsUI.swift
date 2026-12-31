import SwiftUI
import JadeCore

/// D4's card order, on the device beside the store (the web's `finly_cycle_cards`).
/// Flags only, nothing personal, so UserDefaults; cleared with the store.
enum OverviewCardsStore {
    static let key = "jade.overviewCards.v1"
    static func load() -> OverviewCards { OverviewCards(json: UserDefaults.standard.data(forKey: key)) }
    static func save(_ c: OverviewCards) { UserDefaults.standard.set(try? JSONEncoder().encode(c), forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key); HistoryCardsStore.clear() }
}

/// History's card order, the same way.
enum HistoryCardsStore {
    static let key = "jade.historyCards.v1"
    static func load() -> HistoryCards { HistoryCards(json: UserDefaults.standard.data(forKey: key)).settled }
    static func save(_ c: HistoryCards) { UserDefaults.standard.set(try? JSONEncoder().encode(c), forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// "Oct 18" — the web's fmtDate for a day in this cycle.
func shortDay(_ d: CalendarDay) -> String { L10n.isGerman ? DayText.dm(d) : "\(AskContext.shortMonths[d.month - 1]) \(d.day)" }

/// D5: one bar per day of the cycle. Answers "which days were heavy"; the pace card
/// answers "is this cycle unusual". Different questions, kept apart.
struct RhythmRail: View {
    let rail: Pace.Rail
    let days: CycleDays
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// `animateRail`: once per arrival, not on every re-render under the user's thumb.
    @State private var grown = false

    func fill(_ k: Pace.Rail.Kind) -> some ShapeStyle {
        switch k {
        case .heavy: return AnyShapeStyle(Jade.negative)
        case .today: return AnyShapeStyle(Jade.ink)
        case .future: return AnyShapeStyle(Jade.hairline)
        case .spent: return AnyShapeStyle(Jade.accent)
        case .none: return AnyShapeStyle(Jade.accent.opacity(0.35))
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array(rail.bars.enumerated()), id: \.offset) { i, b in
                    RoundedRectangle(cornerRadius: 2).fill(fill(b.kind))
                        .frame(maxWidth: .infinity).frame(height: 32 * CGFloat(b.height) / 100)
                        .scaleEffect(x: 1, y: grown || reduce ? 1 : 0.06, anchor: .bottom)
                        // bars at most 40ms apart, so a 31-day cycle does not take over a second
                        .animation(Motion.spring.delay(Double(i) * min(0.04, 0.6 / Double(max(rail.bars.count, 1)))), value: grown)
                }
            }
            .frame(height: 32, alignment: .bottom)
            .onAppear { if !reduce { grown = true } }
            GeometryReader { g in
                ZStack(alignment: .topLeading) {
                    Text(shortDay(days.start).uppercased())
                    if let at = rail.todayAt {
                        Text("TODAY").foregroundStyle(Jade.accent).fixedSize()
                            .position(x: g.size.width * at / 100, y: 6)
                    }
                    Text(shortDay(days.end).uppercased()).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .font(.jade(size: 9.5, weight: .bold)).kerning(0.8).foregroundStyle(Jade.ink3)
            .frame(height: 12)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Spending by day, \(rail.bars.filter { $0.kind == .heavy }.count) heavy days so far")
    }
}

/// D5: cumulative spend this cycle over the average of the last completed cycles.
/// The thick line stops at a dot on today; a dotted line carries today's rate to the
/// end; the thin line is what normal looks like.
struct PaceCard: View {
    let card: Pace.Card
    let days: CycleDays
    let currency: String

    var tint: Color { card.mood == .fast ? Jade.negative : card.mood == .slow ? Jade.positive : Jade.accent }
    var copy: PaceCopy { PaceCopy(card: card, days: days, currency: currency) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(copy.title).font(.jade(size: 15, weight: .bold)).foregroundStyle(Jade.ink)
                Text(copy.sub).font(.jade(size: 12)).foregroundStyle(Jade.ink3)
            }
            HStack(spacing: 24) {
                figure(String(localized: "EVERYDAY SO FAR"), card.now, tint)
                figure(String(localized: "USUAL BY DAY \(days.passed)"), card.usual, Jade.ink2)   // E6: "Sonst" alone meant nothing
            }
            chart.frame(height: 84).drawOn()
            HStack {
                Text(shortDay(days.start))
                Spacer()
                Text(copy.projected).font(.jade(size: 11, weight: .semibold)).foregroundStyle(Jade.ink2)
                Spacer()
                Text(shortDay(days.end))
            }
            .font(.jade(size: 11)).foregroundStyle(Jade.ink3)
        }
        .overviewCard()
        .accessibilityElement(children: .combine)
    }

    func figure(_ label: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.jade(size: 9.5, weight: .semibold)).kerning(0.5).foregroundStyle(Jade.ink3)
            Text(Money.text(v, currency)).font(.jade(size: 23, weight: .bold)).monospacedDigit().foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    var chart: some View {
        GeometryReader { g in
            let last = max(days.total - 1, 1)
            let pt = { (i: Int, v: Double) in
                CGPoint(x: g.size.width * CGFloat(i) / CGFloat(last), y: g.size.height * (80 - v / card.top * 76) / 84)
            }
            let line = { (vals: [Double]) in
                Path { p in for (i, v) in vals.enumerated() { i == 0 ? p.move(to: pt(i, v)) : p.addLine(to: pt(i, v)) } }
            }
            // drawn from zero up: a net-negative cycle (money back) sits on the floor, not below the card
            let today = pt(days.passed - 1, max(0, card.now))
            ZStack {
                line(card.curve).stroke(Jade.ink2.opacity(0.7), lineWidth: 1.4)
                Path { p in p.move(to: today); p.addLine(to: pt(days.total - 1, max(0, card.projected))) }
                    .stroke(tint.opacity(0.6), style: StrokeStyle(lineWidth: 1.4, dash: [3, 4]))
                line(card.actual.map { max(0, $0) }).stroke(tint, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                Circle().fill(Jade.surface).frame(width: 9, height: 9).position(today)
                Circle().fill(tint).frame(width: 5.6, height: 5.6).position(today)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The four newest rows of this cycle. A row opens its category, as in History.
struct RecentCard: View {
    let rows: [JadeCore.Transaction]
    var parts: [String: Int] = [:]
    let currency: String
    let onCorrect: ((JadeCore.Transaction) -> Void)?
    let onSeeAll: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                Spacer()
                if let onSeeAll { Button("See all", action: onSeeAll).font(.jade(size: 13)).foregroundStyle(Jade.accent).target44() }
            }
            if rows.isEmpty {
                Text("No transactions yet this cycle.").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                    .frame(maxWidth: .infinity)
            }
            ForEach(rows, id: \.id) { tx in
                Button { onCorrect?(tx) } label: { TxRow(tx: tx, currency: currency, parts: parts[tx.id] ?? 1).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(onCorrect == nil)
            }
        }
        .overviewCard()
    }
}

/// "Where it goes" for this cycle, with the list's own verdict: which category carries it.
struct SpendingCard: View {
    let `where`: History.WhereItGoes
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Spending").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
            if let top = `where`.slices.first, `where`.shareBase > 0 {
                Text("\(top.label) is \(Int((top.total / `where`.shareBase * 100).rounded()))% of it.")
                    .font(.jade(size: 12.5)).foregroundStyle(Jade.ink2)
            }
            if `where`.slices.isEmpty {
                Text("No expenses yet this cycle.").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
            }
            let scale = `where`.slices.map { max($0.total, $0.usual ?? 0) }.max() ?? 1
            ForEach(`where`.slices) { s in SliceRow(slice: s, total: `where`.shareBase, scale: scale, currency: currency) }
        }
        .overviewCard()
    }
}

/// Money in this cycle, and the fixed costs the budget is net of. Both fold open.
struct LedgerCard: View {
    let income: [IncomeEntry]
    let incomeTotal: Double
    let budget: Budget
    let currency: String
    @State private var incomeOpen = false
    @State private var fixedOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            fold(String(localized: "Income this cycle"), "+\(currency)\(Money.num(incomeTotal, 2))", Jade.positive, $incomeOpen) {
                if income.isEmpty { item(String(localized: "Nothing received yet"), "") }
                ForEach(income, id: \.id) { e in
                    item("\(e.date)\(e.label.map { " · " + $0 } ?? "")", "+\(currency)\(Money.num(e.amount, 2))")
                }
            }
            Divider().overlay(Jade.hairline)
            fold(String(localized: "Fixed costs"), String(localized: "\(currency + Money.num(budget.fixed, 2))/mo"), Jade.ink, $fixedOpen) {
                if budget.fixedExpenses.isEmpty { item(String(localized: "No fixed costs set"), "") }
                ForEach(Array(budget.fixedExpenses.enumerated()), id: \.offset) { _, f in
                    item(f.label, "\(currency)\(Money.num(f.amount, 2))")
                }
                item(String(localized: "Invest goal"), "\(currency)\(Money.num(budget.investGoal, 2))")
            }
        }
        .overviewCard()
    }

    func fold<C: View>(_ title: String, _ amount: String, _ tint: Color, _ open: Binding<Bool>,
                       @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { open.wrappedValue.toggle() } } label: {
                HStack {
                    Text(title).font(.jade(size: 14, weight: .semibold)).foregroundStyle(Jade.ink)
                    Spacer()
                    Text(amount).font(.jade(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(tint)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Jade.ink3)
                        .rotationEffect(.degrees(open.wrappedValue ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open.wrappedValue { content() }
        }
    }

    func item(_ l: String, _ r: String) -> some View {
        HStack {
            Text(l).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            Spacer()
            Text(r).font(.jade(size: 13)).monospacedDigit().foregroundStyle(Jade.ink2)
        }
    }
}

/// "Customise Overview" / "Customise History". Up/down rather than drag, as on the web: arrows
/// work with a thumb and with VoiceOver without inventing a gesture. The eye hides a card.
struct CardsEditor<Key: CardKey>: View {
    @Binding var cards: CardLayout<Key>
    var title = String(localized: "Customise Overview")
    var footer = String(localized: "Choose which cards you see and what order they come in. The verdict and your budget always stay at the top.")
    let onDone: () -> Void

    var body: some View {
        List {
            Section {
                ForEach(Array(cards.order.enumerated()), id: \.element) { i, k in
                    HStack(spacing: 12) {
                        Button { cards.toggle(k) } label: {
                            Image(systemName: cards.isOn(k) ? "eye" : "eye.slash")
                                .foregroundStyle(cards.isOn(k) ? Jade.accent : Jade.ink3)
                        }
                        .accessibilityLabel(cards.isOn(k) ? String(localized: "Hide \(k.label)") : String(localized: "Show \(k.label)"))
                        Text(k.label).foregroundStyle(cards.isOn(k) ? Jade.ink : Jade.ink3)
                        Spacer()
                        Button { cards.move(i, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(i == 0).accessibilityLabel("Move \(k.label) up")
                        Button { cards.move(i, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(i == cards.order.count - 1).accessibilityLabel("Move \(k.label) down")
                    }
                    .buttonStyle(.borderless)
                    .listRowBackground(Jade.surface)
                }
            } footer: {
                Text(footer)
            }
        }
        .jadeList()
        .navigationTitle(title)
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Reset") { cards = .standard } }
            ToolbarItem(placement: .confirmationAction) { Button("Done", action: onDone) }
        }
    }
}

/// D6: one insight — the most urgent thing worth knowing, or an unlocked treat.
struct InsightCard: View {
    let insight: Insight
    let onDismiss: (() -> Void)?

    var tint: Color {
        if insight.isTreat { return Jade.accent }
        switch insight.level {
        case .bad: return Jade.negative
        case .warn: return Jade.warn
        case .info: return Jade.ink2
        case .good: return Jade.positive
        }
    }
    /// The web's icon names → SF Symbols; a category's own icon falls back to a tag.
    var symbol: String {
        ["alert": "exclamationmark.triangle", "check": "checkmark.circle", "wallet": "wallet.bifold", "cart": "cart",
         "trend": "chart.line.uptrend.xyaxis", "calendar": "calendar", "coins": "eurosign.circle"][insight.icon] ?? "tag"
    }

    /// `**x**` → bold, and nothing else: a body can carry a model's words (the treat), so it is
    /// never parsed as Markdown, where a link or an image could ride along.
    static func bold(_ s: String) -> AttributedString {
        var out = AttributedString()
        for (i, run) in s.components(separatedBy: "**").enumerated() {
            var a = AttributedString(run)
            if i % 2 == 1 { a.font = .jade(size: 13, weight: .semibold); a.foregroundColor = Jade.ink }
            out += a
        }
        return out
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if let e = insight.emoji { Text(e).font(.system(size: 18)) }
                else { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint) }
            }
            .frame(width: 32, height: 32)
            .background(tint.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(insight.title).font(.jade(size: 14.5, weight: .semibold)).foregroundStyle(Jade.ink)
                Text(Self.bold(insight.body)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let onDismiss {
                Button(action: onDismiss) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3).target44(h: 14, v: 14) }
                    .accessibilityLabel("Dismiss")
            }
        }
        .overviewCard()
    }
}

/// D7's states. `gate` carries the server's denial (its reset date).
enum SummaryState: Equatable {
    case idle, loading, done(String), error(String), gate(GateDenial)
}

/// "Jade's read": one tap, the AI's paragraph on this cycle, right on the Overview. Read-only:
/// an action in the reply is dropped, never run. Follow-ups continue in a saved chat.
struct SummaryCard: View {
    let state: SummaryState
    let onRun: (Bool) -> Void
    let onChat: (String) -> Void

    var body: some View {
        switch state {
        case .idle:
            Button { onRun(false) } label: {
                Label("Cycle check", systemImage: "sparkles").font(.jade(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Jade.surface, in: Capsule()).overlay(Capsule().strokeBorder(Jade.hairline))
                    .foregroundStyle(Jade.accent)
            }
            .buttonStyle(.plain)
        case .loading:
            HStack(spacing: 10) { ProgressView(); Text("Reading your cycle…").font(.jade(size: 14)).foregroundStyle(Jade.ink2) }
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(Jade.surface, in: Capsule())
        case .done(let text):
            card(title: String(localized: "\(Brand.name)’s read · today"), text: text, color: Jade.ink) {
                Button("Continue in chat") { onChat(text) }.font(.jade(size: 13, weight: .semibold)).target44()
                Spacer()
                Button("Refresh") { onRun(true) }.font(.jade(size: 13)).foregroundStyle(Jade.ink3).target44()
            }
        case .error(let m):
            card(title: String(localized: "\(Brand.name)’s read"), text: m, color: Jade.ink2) {
                Button("Try again") { onRun(true) }.font(.jade(size: 13, weight: .semibold)).target44()
                Spacer()
            }
        case .gate(let g):
            card(title: String(localized: "\(Brand.name)’s read"), text: Self.gateText(g), color: Jade.ink2) { EmptyView() }
        }
    }

    /// The web's two lines: a free week's check used, or a paid day's.
    static func gateText(_ g: GateDenial) -> String {
        let when = g.resets.flatMap { CalendarDay(iso: String($0.prefix(10))) }.map { Insights.fmtDate($0.iso) }
        return (g.tier == "free" || g.reason == "upgrade")
            ? String(localized: "This week's check is used. The next one unlocks \(when ?? String(localized: "Monday")). Plus gives one a day.")
            : String(localized: "Today's check is done - a fresh one arrives tomorrow.")
    }

    func card<A: View>(title: String, text: String, color: Color, @ViewBuilder actions: () -> A) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "sparkles").font(.jade(size: 12.5, weight: .semibold)).foregroundStyle(Jade.accent)
            Text(text).font(.jade(size: 14)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            HStack { actions() }.tint(Jade.accent)
        }
        .overviewCard()
    }
}
