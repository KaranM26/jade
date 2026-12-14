import SwiftUI
import Charts
import JadeCore

/// G10 — the Savings tab (`renderSavings`), the money tree (`moneyTree`), the accounts sheet
/// (`openBalancesModal`) and the projection (`updateProjection`). Figures from `JadeCore/Savings.swift`.

/// Remembers the cash seen last visit (bank + other savings), so the tree can grow from it once,
/// or say a kind word when it shrank. Cash, not health or the total: a raise that lifts the goal
/// is not shrinking, a stock rally alone is not growth (X17, 2026-11-25). A new key, so an
/// upgrading user's first visit says nothing. One number; cleared with the store.
enum TreeCashStore {
    static let key = "jade.treeCash.v1"
    static func load() -> Double? { UserDefaults.standard.object(forKey: key) as? Double }
    static func save(_ cash: Double) { UserDefaults.standard.set((cash * 100).rounded() / 100, forKey: key) }
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        // the keys it replaced: last health (2026-11-07 to 2026-11-25), last total (before that)
        for old in ["jade.treeHealth.v1", "jade.treeNet.v1"] { UserDefaults.standard.removeObject(forKey: old) }
    }
}

/// The Savings tree (journey `watch-my-safety-net-grow`): the login tree grown as far as the
/// safety net is full (`SavingsTree.growth`), dressed for the season, on the season's warm paper
/// in both appearances. `from` grows it from last visit's health to today's, once. Still under
/// Reduce Motion. The old potted `MoneyTree` it replaced was the web's.
struct SavingsTreeView: View {
    let h: Double
    var from: Double? = nil
    var height: CGFloat = 200
    var scene = LoginScenery.now
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var born = Date()

    var body: some View {
        TimelineView(.animation(paused: reduced)) { tl in
            let t = reduced ? 0 : tl.date.timeIntervalSince(born)
            TreeArt(t: t, settled: false, still: reduced, scene: scene, growth: SavingsTree.growth(shown(t)))
        }
        .padding(.top, height * 0.06)
        .frame(maxWidth: .infinity).frame(height: height)
        .background(LinearGradient(colors: scene.paper, startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Today's health, or on the way to it from last visit's: a beat, then about 2.4 s.
    func shown(_ t: Double) -> Double {
        guard let from, !reduced else { return h }
        return from + (h - from) * Ease.inOut(min(1, max(0, (t - 0.4) / 2.4)))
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
    @State private var change = SavingsTree.Change.first
    @State private var growFrom: Double?
    @State private var growKey = 0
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
                                amount: a.balance == nil ? "–" : currency + Money.num(a.effective, 2))
                        }
                        .buttonStyle(.plain)
                    }
                    if holdings > 0 {
                        row(icon: "chart.line.uptrend.xyaxis", label: String(localized: "Portfolio"), sub: "\(holdings) \(holdings == 1 ? "holding" : "holdings")",
                            amount: currency + Money.num(totals.portfolio, 2))
                    }
                    Button { extraText = totals.extra == 0 ? "" : Typed.prefill(totals.extra); editingExtra = true } label: {
                        row(icon: "dollarsign.circle", label: String(localized: "Other savings"), sub: String(localized: "tap to edit · cash, other accounts"), amount: currency + Money.num(totals.extra, 2))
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
            Text("Money outside your connected accounts and portfolio: a savings account elsewhere, cash, a deposit. One number, counted into all your money.")
        }
        .sheet(isPresented: $showingAccounts) {
            NavigationStack { AccountsSheet(bank: bank, revision: revision, write: write) { showingAccounts = false } }
        }
    }

    var hero: some View {
        let tier = Savings.tier(health.h)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("All your money").font(.jade(size: 12, weight: .semibold)).kerning(0.8).foregroundStyle(Jade.ink3)
                Spacer()
                if !accounts.isEmpty, bank.session != nil {
                    Button(bank.refreshingBalances ? String(localized: "Updating…") : String(localized: "Refresh")) { Task { await bank.refreshBalances() } }
                        .font(.jade(size: 12, weight: .semibold)).buttonStyle(.borderless)
                        .disabled(bank.refreshingBalances)
                }
            }
            Text(m(totals.total)).font(.jade(size: 44, weight: .bold)).monospacedDigit().foregroundStyle(Jade.ink)
                .contentTransition(.numericText())
            Text("accounts + portfolio + other savings. Debts are not subtracted.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
            StatStrip(cells: [StatCell(label: String(localized: "Bank"), value: m(totals.bank))]
                      + (holdings > 0 ? [StatCell(label: String(localized: "Portfolio"), value: m(totals.portfolio))] : [])
                      + (totals.extra != 0 ? [StatCell(label: String(localized: "Other"), value: m(totals.extra))] : [])).padding(.top, 8)
            SavingsTreeView(h: health.h, from: growFrom).id(growKey).padding(.top, 10)
                .accessibilityElement().accessibilityLabel(String(localized: "Savings tree") + ", " + tier.title)
            if change == .grew {
                Text("Grew since last time").font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.positive)
                    .frame(maxWidth: .infinity)
            } else if change == .shrank {
                Text("You used some of your safety net. That’s what it’s for.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
            (Text(tier.title).bold() + Text(" - " + tier.line)).font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            ProgressView(value: health.h).tint(Jade.positive)
                .accessibilityHidden(true)
            // Research §3: the goal and the percent are visible, not VoiceOver-only
            Text("Your safety net: \(grouped(health.net)) of \(grouped(health.target)) goal")
                .font(.jade(size: 12.5, weight: .medium)).foregroundStyle(Jade.ink2).frame(maxWidth: .infinity)
            Text("\(health.percent)% of your goal")
                .font(.jade(size: 12)).monospacedDigit().foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
            if health.h < 0.3, totals.extra == 0 {
                // the tree only counts what it can see: a well-saved person with an unconnected account gets a sapling
                Button { extraText = ""; editingExtra = true } label: {
                    Text("This counts only the accounts you connected. Savings somewhere else? Add them.")
                        .font(.jade(size: 12.5, weight: .medium)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderless).padding(.top, 2)
            }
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
        let md = String(localized: "Saving **\(currency)\(Money.num(p.monthly, 0))/month** at \(JSNumber.string(p.rate))% from today's **\(m(totals.total))** grows to **\(grouped(p.end))** in \(p.years) years. \(tail)")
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
            monthlyText = Typed.prefill(Savings.defaultMonthly(db))
        }
        // the growth moment: cash against last visit's (never health or the total, X17).
        // A reload that changes nothing keeps the line already shown; the demo never celebrates.
        let last = TreeCashStore.load()
        let c = Demo.isOn ? .first : SavingsTree.change(lastCash: last, nowCash: health.net, currency: db.profile?.currency)
        if c == .grew, let last { growFrom = health.target > 0 ? max(0, min(1, last / health.target)) : 0; growKey += 1 }
        if c != .same { change = c }
        if !Demo.isOn { TreeCashStore.save(health.net) }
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
                            Text(a.balance == nil ? "-" : currency + Money.num(a.effective, 2))
                                .font(.jade(size: 15, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(a.effective < 0 ? Jade.negative : Jade.ink)
                        }
                        Text((a.balanceAt.map { String(localized: "as of \(String($0.prefix(10)))") } ?? String(localized: "never refreshed")) + (a.balanceType.map { " · using \($0)" } ?? ""))
                            .font(.jade(size: 12)).foregroundStyle(Jade.ink3)
                        if !a.reported.isEmpty {
                            a.reported.reduce(Text("bank reports: ")) { acc, r in
                                let used = r.type == a.balanceType && abs(r.amount - (a.balance ?? .nan)) < 0.005
                                let piece = Text("\(r.type) \(currency)\(Money.num(r.amount, 2))\(r.creditLimit ? " (incl. limit)" : "")")
                                return acc + (acc == Text("bank reports: ") ? Text("") : Text(" · ")) + (used ? piece.bold().foregroundColor(Jade.accent) : piece)
                            }
                            .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3)
                        }
                        if a.adjustment != 0 {
                            Text("−\(currency)\(Money.num(a.adjustment, 2)) your adjustment (drawing frame)").font(.jade(size: 11.5)).foregroundStyle(Jade.warn)
                        }
                        Button(a.adjustment != 0 ? String(localized: "Edit adjustment") : String(localized: "Add adjustment")) {
                            adjText = a.adjustment == 0 ? "" : Typed.prefill(a.adjustment); adjusting = a
                        }
                        .font(.jade(size: 13, weight: .semibold)).buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
                if !accounts.isEmpty {
                    LabeledContent("Total on the Overview", value: currency + Money.num(accounts.reduce(0) { $0 + $1.effective }, 2))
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
                if let a = adjusting { _ = write { try $0.settingBalanceAdjustment(connectionID: a.id, Typed.signed(adjText)) }; load() }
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
