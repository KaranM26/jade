import SwiftUI
import Charts
import JadeCore

/// G10 — the Savings tab (`renderSavings`), the money tree (`moneyTree`), the accounts sheet
/// (`openBalancesModal`) and the projection (`updateProjection`). Figures from `JadeCore/Savings.swift`.

/// Remembers the last net position seen, so a rise can be celebrated once (`finly_treenet_*`).
/// One number, nothing personal beyond the store itself; cleared with the store.
enum TreeNetStore {
    static let key = "jade.treeNet.v1"
    static func load() -> Double? { UserDefaults.standard.object(forKey: key) as? Double }
    static func save(_ v: Double) { UserDefaults.standard.set((v * 100).rounded() / 100, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// The jade plant in its pot, drawn from the web's SVG geometry (a 140 × 152 box). Leaves fill
/// the branch tips in order as the safety net fills; the canopy and each cluster sway on their
/// own phase. `grew` sprouts the newest leaf and brightens the canopy once. Still under Reduce Motion.
struct MoneyTree: View {
    let h: Double
    var size: CGFloat = 148
    var grew = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var born = Date()

    // per cluster: sway amplitude (deg), period (s), phase delay (s) — TREE_CLUSTERS
    private static let sway: [(a: Double, d: Double, dl: Double)] = [(2.9, 5.2, -1.1), (3.3, 6.1, -0.3), (3.1, 5.6, -2.0), (3.6, 4.8, -0.8), (4.0, 5.9, -1.6)]
    private static let shades: [[Color]] = [
        [Color(hex: 0x529A76), Color(hex: 0x2C6E52), Color(hex: 0x154533)],
        [Color(hex: 0x6FBF93), Color(hex: 0x3E9370), Color(hex: 0x1E5943)],
        [Color(hex: 0x93D2AE), Color(hex: 0x5FB588), Color(hex: 0x2F7357)],
    ]

    var body: some View {
        TimelineView(.animation(paused: reduced)) { tl in
            Canvas { ctx, sz in draw(&ctx, sz, t: reduced ? 0 : tl.date.timeIntervalSince(born)) }
        }
        .frame(width: size, height: size * 152 / 140)
        .accessibilityElement()
        .accessibilityLabel("Jade money tree reflecting your savings health")
    }

    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, t: Double) {
        ctx.scaleBy(x: sz.width / 140, y: sz.height / 152)
        let wood = Gradient(colors: [Color(hex: 0x5E4230), Color(hex: 0x8A6448), Color(hex: 0x5E4230)])
        // shadow, pot, highlight, shade, rim, soil, trunk
        ctx.fill(Path(ellipseIn: CGRect(x: 39, y: 143, width: 62, height: 8)), with: .color(Color(red: 20/255, green: 30/255, blue: 20/255, opacity: 0.14)))
        var pot = Path()
        pot.move(to: .init(x: 50, y: 118)); pot.addLine(to: .init(x: 54, y: 143)); pot.addQuadCurve(to: .init(x: 58, y: 146), control: .init(x: 54.5, y: 146))
        pot.addLine(to: .init(x: 82, y: 146)); pot.addQuadCurve(to: .init(x: 86, y: 143), control: .init(x: 85.5, y: 146)); pot.addLine(to: .init(x: 90, y: 118)); pot.closeSubpath()
        ctx.fill(pot, with: .linearGradient(Gradient(stops: [.init(color: Color(hex: 0x8A5230), location: 0), .init(color: Color(hex: 0xC08658), location: 0.35),
                                                             .init(color: Color(hex: 0xC08658), location: 0.62), .init(color: Color(hex: 0x8A5230), location: 1)]),
                                            startPoint: .init(x: 50, y: 0), endPoint: .init(x: 90, y: 0)))
        ctx.fill(Path(roundedRect: CGRect(x: 56, y: 119, width: 4.5, height: 23), cornerRadius: 2.2), with: .color(.white.opacity(0.2)))
        var potShade = Path()
        potShade.move(to: .init(x: 83, y: 120)); potShade.addLine(to: .init(x: 87, y: 141)); potShade.addQuadCurve(to: .init(x: 85, y: 143.5), control: .init(x: 87, y: 143))
        potShade.addQuadCurve(to: .init(x: 86, y: 120), control: .init(x: 88, y: 132)); potShade.closeSubpath()
        ctx.fill(potShade, with: .color(Color(red: 60/255, green: 30/255, blue: 15/255, opacity: 0.18)))
        ctx.fill(Path(roundedRect: CGRect(x: 47, y: 113, width: 46, height: 7.5), cornerRadius: 3.6),
                 with: .linearGradient(Gradient(colors: [Color(hex: 0xD6A176), Color(hex: 0xB07445)]), startPoint: .init(x: 0, y: 113), endPoint: .init(x: 0, y: 120.5)))
        ctx.fill(Path(ellipseIn: CGRect(x: 51, y: 113.9, width: 38, height: 5.2)), with: .color(Color(hex: 0x4A3527)))
        var trunk = Path()
        trunk.move(to: .init(x: 67, y: 116)); trunk.addQuadCurve(to: .init(x: 70, y: 102), control: .init(x: 68.5, y: 108))
        trunk.addQuadCurve(to: .init(x: 73, y: 116), control: .init(x: 71.5, y: 108)); trunk.closeSubpath()
        ctx.fill(trunk, with: .linearGradient(wood, startPoint: .init(x: 67, y: 0), endPoint: .init(x: 73, y: 0)))

        // the canopy sways from its foot: -2° … +2.1° over 7 s
        var canopy = ctx
        rotate(&canopy, by: 0.05 - 2.05 * cos(2 * .pi * t / 7), around: .init(x: 70, y: 102))
        if grew, t < 1.4 { canopy.addFilter(.brightness(0.13 * sin(.pi * min(1, t / 1.4)))) }
        for c in Savings.layout {
            var b = Path()
            b.move(to: .init(x: 70, y: 102)); b.addQuadCurve(to: .init(x: c.bx, y: c.by), control: .init(x: ((70 + c.bx) / 2).rounded(), y: (c.by + 14).rounded()))
            canopy.stroke(b, with: .linearGradient(wood, startPoint: .init(x: min(70, c.bx), y: 0), endPoint: .init(x: max(70, c.bx) + 0.1, y: 0)),
                          style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        }
        var left = Savings.leavesShown(h)
        for (i, c) in Savings.layout.enumerated() where left > 0 {
            let take = min(c.leaves.count, left), isLast = left - take <= 0
            left -= take
            var cl = canopy
            cl.translateBy(x: c.bx, y: c.by)
            let s = Self.sway[i]
            rotate(&cl, by: -s.a * cos(2 * .pi * (t - s.dl) / s.d), around: .zero)
            for (k, l) in c.leaves.prefix(take).enumerated() {
                // the newest leaf pops in (scale 0 → 1.16 → 1) after a growth
                var scale = 1.0
                if grew, isLast, k == take - 1 {
                    let p = max(0, min(1, (t - 0.1) / 0.8))
                    scale = p < 0.62 ? 1.16 * p / 0.62 : 1.16 - 0.16 * (p - 0.62) / 0.38
                }
                leaf(&cl, l, scale: scale)
            }
        }
    }

    func rotate(_ ctx: inout GraphicsContext, by deg: Double, around p: CGPoint) {
        ctx.translateBy(x: p.x, y: p.y); ctx.rotate(by: .degrees(deg)); ctx.translateBy(x: -p.x, y: -p.y)
    }

    /// `jadeLeaf(l)`: a fleshy ellipse with a radial sheen, a shaded underside and a soft highlight.
    func leaf(_ parent: inout GraphicsContext, _ l: Savings.Leaf, scale: Double) {
        guard scale > 0 else { return }
        var ctx = parent
        ctx.translateBy(x: l.dx, y: l.dy); ctx.rotate(by: .degrees(l.rot)); ctx.scaleBy(x: scale, y: scale)
        let rx = 5.4 + l.sc * 1.4, ry = 8.2 + l.sc * 2.2
        let box = CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)
        let c = Self.shades[l.shade]
        ctx.fill(Path(ellipseIn: box), with: .radialGradient(Gradient(stops: [.init(color: c[0], location: 0), .init(color: c[1], location: 0.52), .init(color: c[2], location: 1)]),
                                                         center: .init(x: box.minX + box.width * 0.34, y: box.minY + box.height * 0.26), startRadius: 0,
                                                         endRadius: 0.82 * hypot(box.width, box.height) / sqrt(2)))
        var under = Path()
        under.move(to: .init(x: -rx * 0.7, y: ry * 0.2)); under.addQuadCurve(to: .init(x: rx * 0.7, y: ry * 0.2), control: .init(x: 0, y: ry))
        ctx.fill(under, with: .color(Color(red: 8/255, green: 40/255, blue: 26/255, opacity: 0.18)))
        ctx.fill(Path(ellipseIn: CGRect(x: -rx * 0.28 - rx * 0.3, y: -ry * 0.4 - ry * 0.3, width: rx * 0.6, height: ry * 0.6)), with: .color(.white.opacity(0.24)))
    }
}

private extension Color {
    init(hex: UInt32) { self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}

struct SavingsScreen: View {
    let revision: Int
    let bank: BankModel
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    @State private var totals = Savings.Totals(bank: 0, portfolio: 0, extra: 0)
    /// The ECB map if this run already holds it, else nil (the static table): the portfolio is in the base currency.
    @State private var live: [String: Double]?
    @State private var health = Savings.Health(net: 0, target: 6000, h: 0)
    @State private var accounts: [Savings.Account] = []
    @State private var holdings = 0
    @State private var currency = "€"
    @State private var grew = false
    @State private var monthlyText = ""
    @State private var rateText = "5"
    @State private var years = 10
    @State private var editingExtra = false
    @State private var extraText = ""
    @State private var showingAccounts = false
    @State private var loaded = false

    private func m(_ v: Double) -> String { Money.text(v, currency) }
    private func grouped(_ v: Double) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
        return (v < 0 ? "−" : "") + currency + (f.string(from: NSNumber(value: abs(v.rounded()))) ?? "0")
    }
    private var projection: Savings.Projection {
        Savings.project(start: totals.total, monthly: OnboardingFlow.number(monthlyText), rate: Double(rateText.replacingOccurrences(of: ",", with: ".")) ?? 0, years: years)
    }

    var body: some View {
        List {
            GroupHeaderRow()
            Group {
                Section { hero }
                Section("Where it sits") {
                    ForEach(accounts) { a in
                        Button { showingAccounts = true } label: {
                            row(icon: "building.columns", label: a.bankName,
                                sub: [a.ibanMasked, a.balanceAt.map { String(localized: "as of \(day($0))") }, a.adjustment != 0 ? "adjusted" : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
                                amount: a.balance == nil ? "–" : currency + JSNumber.toFixed(a.effective, 2))
                        }
                        .buttonStyle(.plain)
                    }
                    if holdings > 0 {
                        row(icon: "chart.line.uptrend.xyaxis", label: String(localized: "Portfolio"), sub: "\(holdings) \(holdings == 1 ? "holding" : "holdings")",
                            amount: currency + JSNumber.toFixed(totals.portfolio, 2))
                    }
                    Button { extraText = totals.extra == 0 ? "" : JSNumber.string(totals.extra); editingExtra = true } label: {
                        row(icon: "dollarsign.circle", label: String(localized: "Other savings"), sub: String(localized: "tap to edit · cash, other accounts"), amount: currency + JSNumber.toFixed(totals.extra, 2))
                    }
                    .buttonStyle(.plain)
                }
                Section("If you keep saving") { projectionCard }
            }
            .listRowBackground(Jade.surface)
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Savings")
        .task(id: revision) { live = await FXRates.shared.current(); load() }
        .task {
            // balances older than six hours (or never fetched) refresh quietly, as on the web
            if bank.session != nil, Savings.balancesStale(accounts, now: Date()) { await bank.refreshBalances() }
        }
        .alert("Other savings", isPresented: $editingExtra) {
            TextField("Amount (\(currency.trimmingCharacters(in: .whitespaces)))", text: $extraText)
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
            Button("Cancel", role: .cancel) {}
            Button("Save") { _ = write { try $0.settingSavingsExtra(OnboardingFlow.number(extraText)) }; load() }
        } message: {
            Text("Money outside your connected accounts and portfolio: a savings account elsewhere, cash, a deposit. One number, counted into your net position.")
        }
        .sheet(isPresented: $showingAccounts) {
            NavigationStack { AccountsSheet(bank: bank, revision: revision, write: write) { showingAccounts = false } }
        }
    }

    var hero: some View {
        let tier = Savings.tier(health.h)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("NET POSITION").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                if !accounts.isEmpty, bank.session != nil {
                    Button(bank.refreshingBalances ? String(localized: "Updating…") : String(localized: "Refresh")) { Task { await bank.refreshBalances() } }
                        .font(.jade(size: 12, weight: .semibold)).buttonStyle(.borderless)
                        .disabled(bank.refreshingBalances)
                }
            }
            Text(m(totals.total)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
                .contentTransition(.numericText())
            Text("bank accounts + portfolio + other savings").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            StatStrip(cells: [StatCell(label: String(localized: "Bank"), value: m(totals.bank))]
                      + (holdings > 0 ? [StatCell(label: String(localized: "Portfolio"), value: m(totals.portfolio))] : [])
                      + (totals.extra != 0 ? [StatCell(label: String(localized: "Other"), value: m(totals.extra))] : [])
                      + [StatCell(label: String(localized: "Total"), value: m(totals.total))]).padding(.top, 8)
            MoneyTree(h: health.h, grew: grew).frame(maxWidth: .infinity).padding(.top, 10)
            (Text(tier.title).bold() + Text(" - " + tier.line)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            ProgressView(value: health.h).tint(Jade.positive)
                .accessibilityLabel("\(health.percent)% of a 3-month safety net")
            Text("\(grouped(health.net)) of \(grouped(health.target)) · 3-month safety net, cash only")
                .font(.jade(size: 12)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
        }
        .padding(.vertical, 6)
    }

    var projectionCard: some View {
        let p = projection
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                field("Monthly (\(currency.trimmingCharacters(in: .whitespaces)))", text: $monthlyText)
                field("Return %/yr", text: $rateText)
            }
            Picker("Years", selection: $years) { ForEach([5, 10, 20, 30], id: \.self) { Text("\($0)Y").tag($0) } }
                .pickerStyle(.segmented)
            Chart {
                ForEach(Array(p.grow.enumerated()), id: \.offset) { y, v in
                    AreaMark(x: .value(String(localized: "Year"), y), y: .value(String(localized: "Projected"), v)).foregroundStyle(Jade.accent.opacity(0.12))
                    LineMark(x: .value(String(localized: "Year"), y), y: .value(String(localized: "Projected"), v), series: .value(String(localized: "Line"), String(localized: "Projected")))
                        .foregroundStyle(Jade.accent).interpolationMethod(.catmullRom)
                }
                ForEach(Array(p.flat.enumerated()), id: \.offset) { y, v in
                    LineMark(x: .value(String(localized: "Year"), y), y: .value(String(localized: "Contributions only"), v), series: .value(String(localized: "Line"), String(localized: "Contributions only")))
                        .foregroundStyle(Jade.ink3).lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) { v in
                AxisGridLine(); AxisValueLabel { if let y = v.as(Int.self) { Text(y == 0 ? "now" : "+\(y)y") } }
            } }
            .chartYAxis { AxisMarks { v in
                AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(currency + (abs(d) >= 1000 ? JSNumber.string(d / 1000) + "k" : JSNumber.string(d))) } }
            } }
            .frame(height: 190)
            .accessibilityLabel("Projected savings over \(p.years) years: \(grouped(p.end))")
            // the web prints "€-7,755 of that is growth" when the return is negative
            Text(summary(p)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            Text("Assumes a steady \(JSNumber.string(p.rate))% yearly return compounded monthly. Real returns vary and can be negative; this is an illustration, not a promise or advice.")
                .font(.jade(size: 11)).foregroundStyle(Jade.ink3)
        }
        .padding(.vertical, 6)
    }

    func summary(_ p: Savings.Projection) -> AttributedString {
        let tail = p.growth >= 0 ? String(localized: "\(grouped(p.growth)) of that is growth, not contributions.")
                                 : String(localized: "That is \(grouped(-p.growth)) less than you put in.")
        let md = String(localized: "Saving **\(currency)\(JSNumber.toFixed(p.monthly, 0))/month** at \(JSNumber.string(p.rate))% from today's **\(m(totals.total))** grows to **\(grouped(p.end))** in \(p.years) years. \(tail)")
        return (try? AttributedString(markdown: md)) ?? AttributedString(md)
    }

    func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.jade(size: 11.5)).foregroundStyle(Jade.ink3)
            TextField("0", text: text)
                .font(.jade(size: 15, weight: .semibold)).monospacedDigit()
                .padding(8).background(Jade.bg, in: RoundedRectangle(cornerRadius: 8))
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
        }
    }

    func row(icon: String, label: String, sub: String, amount: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.jade(size: 15)).foregroundStyle(Jade.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.jade(size: 15)).foregroundStyle(Jade.ink)
                if !sub.isEmpty { Text(sub).font(.jade(size: 12)).foregroundStyle(Jade.ink3) }
            }
            Spacer()
            Text(amount).font(.jade(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
        }
        .contentShape(Rectangle())
    }

    func day(_ iso: String) -> String { CalendarDay(iso: String(iso.prefix(10))).map(shortDay) ?? String(iso.prefix(10)) }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        currency = AskContext.currencySymbol(db.profile?.currency)
        totals = Savings.totals(db, fund: MarketCache.enabled ? MarketCache.shared.fund : [:], quotes: MarketCache.shared.quotes, live: live)
        health = Savings.health(db)
        accounts = Savings.accounts(db)
        holdings = ((try? JSONSerialization.jsonObject(with: db.plaintext) as? [String: Any])?["holdings"] as? [Any])?.count ?? 0
        if !loaded {
            loaded = true
            monthlyText = JSNumber.string(Savings.defaultMonthly(db))
            // the growth moment: only ever when the net position went UP since last seen
            if let last = TreeNetStore.load(), totals.total > last + 0.5 { grew = true }
        } else if let last = TreeNetStore.load(), totals.total > last + 0.5 { grew = true }
        TreeNetStore.save(totals.total)
    }
}

/// `openBalancesModal`: every account, which balance type the bank reported and which one is
/// used, and the per-account adjustment for banks that fold an overdraft frame into the number.
struct AccountsSheet: View {
    let bank: BankModel
    let revision: Int
    let write: ((JadeDB) throws -> JadeDB) -> Bool
    let onClose: () -> Void
    @State private var accounts: [Savings.Account] = []
    @State private var currency = "€"
    @State private var adjusting: Savings.Account?
    @State private var adjText = ""

    var body: some View {
        List {
            Group {
                if accounts.isEmpty { Text("No connected accounts.").foregroundStyle(Jade.ink2) }
                ForEach(accounts) { a in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text([a.bankName, a.accountName].compactMap { $0 }.joined(separator: " · ") + " " + a.ibanMasked + (a.isCard ? " · card" : ""))
                                .font(.jade(size: 15)).foregroundStyle(Jade.ink)
                            Spacer()
                            Text(a.balance == nil ? "-" : currency + JSNumber.toFixed(a.effective, 2))
                                .font(.jade(size: 15, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(a.effective < 0 ? Jade.negative : Jade.ink)
                        }
                        Text((a.balanceAt.map { String(localized: "as of \(String($0.prefix(10)))") } ?? String(localized: "never refreshed")) + (a.balanceType.map { " · using \($0)" } ?? ""))
                            .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                        if !a.reported.isEmpty {
                            a.reported.reduce(Text("bank reports: ")) { acc, r in
                                let used = r.type == a.balanceType && abs(r.amount - (a.balance ?? .nan)) < 0.005
                                let piece = Text("\(r.type) \(currency)\(JSNumber.toFixed(r.amount, 2))\(r.creditLimit ? " (incl. limit)" : "")")
                                return acc + (acc == Text("bank reports: ") ? Text("") : Text(" · ")) + (used ? piece.bold().foregroundColor(Jade.accent) : piece)
                            }
                            .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3)
                        }
                        if a.adjustment != 0 {
                            Text("−\(currency)\(JSNumber.toFixed(a.adjustment, 2)) your adjustment (drawing frame)").font(.jade(size: 11.5)).foregroundStyle(Jade.warn)
                        }
                        Button(a.adjustment != 0 ? String(localized: "Edit adjustment") : String(localized: "Add adjustment")) {
                            adjText = a.adjustment == 0 ? "" : JSNumber.string(a.adjustment); adjusting = a
                        }
                        .font(.jade(size: 13, weight: .semibold)).buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
                if !accounts.isEmpty {
                    LabeledContent("Total on the Overview", value: currency + JSNumber.toFixed(accounts.reduce(0) { $0 + $1.effective }, 2))
                        .font(.jade(size: 15, weight: .semibold))
                }
            }
            .listRowBackground(Jade.surface)
            Section {} footer: {
                Text("If an amount differs from your banking app: refresh first. If it is still off because your bank bakes an overdraft / drawing frame into the only balance it reports, use \"Add adjustment\" on that account - \(Brand.name) subtracts it everywhere, permanently.")
            }
        }
        .jadeList()
        .tint(Jade.accent)
        .navigationTitle("Your accounts")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Close", action: onClose) }
            if bank.session != nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button(bank.refreshingBalances ? String(localized: "Updating…") : String(localized: "Refresh now")) { Task { await bank.refreshBalances(); load() } }
                        .disabled(bank.refreshingBalances)
                }
            }
        }
        .task(id: revision) { load() }
        .alert("Adjustment", isPresented: Binding(get: { adjusting != nil }, set: { if !$0 { adjusting = nil } })) {
            TextField("0.00", text: $adjText)
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                #endif
            Button("Cancel", role: .cancel) { adjusting = nil }
            Button("Save") {
                if let a = adjusting { _ = write { try $0.settingBalanceAdjustment(connectionID: a.id, OnboardingFlow.number(adjText)) }; load() }
                adjusting = nil
            }
        } message: {
            Text("Amount to subtract from the balance \(adjusting?.bankName ?? "this bank") reports - e.g. an overdraft / drawing frame it bakes into the number. Enter 0 to remove the adjustment.")
        }
    }

    func load() {
        guard let db = (try? DeviceStore.load()) ?? nil else { return }
        currency = AskContext.currencySymbol(db.profile?.currency)
        accounts = Savings.accounts(db)
    }
}
