import SwiftUI
import JadeCore

/// The first native screen, and the one the whole journey turns on: "can I spend
/// this, right now?"
///
/// Everything shown is computed by JadeCore, which is a checked port of the
/// shipping web logic — this file decides layout and copy and nothing else. If a
/// number here is wrong, the vector test in JadeCoreTests failed first.
public struct OverviewScreen: View {
    /// A plain `let`, deliberately not `@State`. A value copied into `@State` is
    /// captured the first time the view is built and never again — so replacing
    /// the store would leave the OLD numbers on screen under the new data. On a
    /// budget screen that is the worst possible bug and the cheapest to avoid.
    let model: OverviewModel
    /// The stale banner's one action. There is no bank rail in this build, so
    /// the way to make a number current is to import a fresher backup.
    let onImportAgain: () -> Void
    /// Flow 01's setup card, when the root decides it is due; nil hides it.
    let setup: (open: () -> Void, dismiss: () -> Void)?
    /// Flow 04's review card, when the root decides it is due.
    var review: (open: () -> Void, dismiss: () -> Void)? = nil
    /// Walk finding 10: start the month on pay day? (day offered, the current start, yes, keep)
    var paydayAsk: (day: Int, current: Int, yes: () -> Void, keep: () -> Void)? = nil
    /// Flow 12: the answer to "same purchase?" (the pair itself is `model.reconcile`).
    var onReconcile: (yes: () -> Void, no: () -> Void)? = nil
    /// Extra income card's three writes (the root owns the store): count `amount` (whole units) in this cycle, keep it out, undo.
    var extra: (add: (Double) -> Void, keep: () -> Void, undo: () -> Void)? = nil
    @State private var sizingExtra = false
    /// The "+" menu: by hand (B6), a receipt (B5), a statement (B4). Nil on sample data.
    let onAdd: ((AddKind) -> Void)?
    var onConnectBank: (() -> Void)? = nil
    enum AddKind { case manual, receipt, statement }
    /// A recent row opens the category control (Flow 04); "See all" goes to History.
    var onCorrect: ((JadeCore.Transaction) -> Void)? = nil
    var onSeeAll: (() -> Void)? = nil
    /// D6: an unlocked treat leads the insights card until it is dismissed.
    var treat: Treat.Suggestion? = nil
    var onDismissTreat: (() -> Void)? = nil
    /// D7: the summary card's state and its two actions, owned by the root (it needs the cloud).
    var summary: SummaryState = .idle
    var onSummary: (run: (Bool) -> Void, toChat: (String) -> Void)? = nil
    /// Flow 07: bring the data up to date (reconnect the bank, or import), or start fresh.
    var onWelcomeBack: (update: () -> Void, fresh: () -> Void)? = nil
    /// The consent banner's Reconnect (nil on sample data, where there is no bank rail).
    var onReconnect: ((Consent) -> Void)? = nil
    /// "In your accounts" opens where the per-account balances live.
    var onBankTotal: (() -> Void)? = nil
    /// "Show the old numbers anyway" — for this visit only, as the web's WB_OVERRIDE.
    @State private var showingOldNumbers = false
    /// D4's arrangeable band, kept on the device (flags only, like the setup state).
    @State private var cards = OverviewCardsStore.load()
    @State private var editingCards = false

    public init(model: OverviewModel, onImportAgain: @escaping () -> Void) {
        self.init(model: model, onImportAgain: onImportAgain, setup: nil, onAdd: nil)
    }

    init(model: OverviewModel, onImportAgain: @escaping () -> Void,
         setup: (open: () -> Void, dismiss: () -> Void)?,
         review: (open: () -> Void, dismiss: () -> Void)? = nil,
         paydayAsk: (day: Int, current: Int, yes: () -> Void, keep: () -> Void)? = nil,
         onReconcile: (yes: () -> Void, no: () -> Void)? = nil,
         extra: (add: (Double) -> Void, keep: () -> Void, undo: () -> Void)? = nil, onAdd: ((AddKind) -> Void)?,
         onCorrect: ((JadeCore.Transaction) -> Void)? = nil, onSeeAll: (() -> Void)? = nil,
         treat: Treat.Suggestion? = nil, onDismissTreat: (() -> Void)? = nil,
         onWelcomeBack: (update: () -> Void, fresh: () -> Void)? = nil,
         onBankTotal: (() -> Void)? = nil, onReconnect: ((Consent) -> Void)? = nil, onConnectBank: (() -> Void)? = nil,
         summary: SummaryState = .idle, onSummary: (run: (Bool) -> Void, toChat: (String) -> Void)? = nil) {
        self.model = model; self.onImportAgain = onImportAgain; self.setup = setup; self.onAdd = onAdd; self.review = review; self.paydayAsk = paydayAsk; self.onReconcile = onReconcile; self.extra = extra
        self.onCorrect = onCorrect; self.onSeeAll = onSeeAll; self.treat = treat; self.onDismissTreat = onDismissTreat
        self.onWelcomeBack = onWelcomeBack; self.onBankTotal = onBankTotal; self.onReconnect = onReconnect
        self.summary = summary; self.onSummary = onSummary; self.onConnectBank = onConnectBank
    }

    var bankSummary: Savings.BankSummary? {
        #if DEBUG
        // Simulator-only (`-JadeBalanceDemo YES`): a canned two-bank total to look at the card.
        if model.bankSummary == nil, UserDefaults.standard.bool(forKey: "JadeBalanceDemo") {
            return Savings.bankSummary([
                .init(id: "d1", accountUID: nil, bankName: "Bank Austria", accountName: nil, ibanMasked: "", isCard: false,
                      balance: 1842.17, balanceAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-3600)),
                      balanceType: "CLBD", reported: [], adjustment: 0),
                .init(id: "d2", accountUID: nil, bankName: "Revolut", accountName: nil, ibanMasked: "", isCard: false,
                      balance: 412.50, balanceAt: ISO8601DateFormatter().string(from: Date()), balanceType: "CLAV", reported: [], adjustment: 0)])
        }
        #endif
        return model.bankSummary
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(model.cycleLabel)
                    .font(.jade(size: 12.5, weight: .medium))
                    .foregroundStyle(Jade.ink3)

                if let lapse = model.lapse, !showingOldNumbers {
                    // Flow 07: a welcome-back REPLACES the slot and the hero — a hero built on
                    // six-week-old data is the lie this flow exists to prevent.
                    WelcomeBackCard(lapse: lapse, onUpdate: onWelcomeBack?.update, onAnyway: { showingOldNumbers = true },
                                    onFresh: lapse.veryOld ? onWelcomeBack?.fresh : nil)
                } else {
                    if let setup { SetupCard(onOpen: setup.open, onDismiss: setup.dismiss) }

                    // The slot above the hero holds EXACTLY ONE occupant, in the
                    // order Flow 07 §8 sets: consent before staleness. A consent
                    // that has run out is why the data went stale, so saying both
                    // is saying the same thing twice and burying the cause.
                    if let consent = model.consent {
                        ConsentBanner(consent: consent, onReconnect: onReconnect.map { f in { f(consent) } })
                    } else {
                        // B7 (2026-12-14): this once opened Restore backup, which REPLACES everything on the phone
                        StaleBanner(freshness: model.freshness,
                                    actionTitle: model.freshness.source == .bank ? String(localized: "Sync now") : String(localized: "Import a statement"),
                                    onRefresh: onImportAgain)
                    }
                    // Flow 04: shares the slot, below consent and staleness, which explain the number first.
                    if let p = model.reconcile, let onReconcile, model.consent == nil, model.freshness.state != .stale {
                        ReconcileCard(proposal: p, currency: model.currency, onYes: onReconcile.yes, onNo: onReconcile.no)
                    } else if let paydayAsk, model.consent == nil, model.freshness.state != .stale {
                        // above "needs a category", one card at a time: it changes the numbers below it
                        PaydayCard(day: paydayAsk.day, current: paydayAsk.current, onYes: paydayAsk.yes, onKeep: paydayAsk.keep)
                    } else if let review, model.consent == nil, model.freshness.state != .stale {
                        ReviewCard(unplaced: model.unplaced, currency: model.currency, onOpen: review.open, onDismiss: review.dismiss)
                    }

                    if let extra, let c = model.extraCard {
                        ExtraPayCard(card: c, currency: model.currency, onSize: { sizingExtra = true }, onKeep: extra.keep, onUndo: extra.undo)
                    }

                    if model.noPayments {
                        // Flow 15 §2 Empty: no sum before any payment, only what will appear and the ways in
                        EmptyMonthCard(expected: model.ledger.expectedIn.map { Money.text($0, model.currency) }, payday: model.days.start.day,
                                       onBank: onConnectBank, onImport: onImportAgain, onAdd: onAdd)
                    } else {
                        hero.riseIn(0)
                    }

                    // The day-by-day SpentRow / RhythmRail left Overview (Karan, 2026-10-28): the hero's strip
                    // already says spent and budget, and History draws the days. The pace card still speaks to pace.

                    // Kept OUT of the hero on purpose: a bank total still holds money already
                    // promised (rent, bills), and beside the per-day number people trust the bigger one.
                    if let b = bankSummary {
                        BankTotalCard(summary: b, currency: model.currency, onOpen: onBankTotal)
                    }
                }

                // Everything above is pinned: the slot, the hero and the budget line are what
                // make this the Overview. Only the band below can be hidden or reordered.
                ForEach(Array(cards.visible.enumerated()), id: \.element) { i, k in card(k).riseIn(i + 2) }

                Button { editingCards = true } label: {
                    Label("Customise this screen", systemImage: "square.grid.2x2")
                        .font(.jade(size: 13, weight: .medium)).foregroundStyle(Jade.ink3)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .padding(16)
        }
        .sheet(isPresented: $sizingExtra) {
            if let extra, let c = model.extraCard { ExtraPaySheet(model: model, card: c, onSave: { if $0 > 0 { extra.add($0) } else { extra.undo() }; sizingExtra = false }, onCancel: { sizingExtra = false }) }
        }
        .sheet(isPresented: $editingCards) {
            NavigationStack {
                CardsEditor(cards: $cards) { editingCards = false }
            }
            .presentationDetents([.medium])
        }
        .onChange(of: cards) { _, c in OverviewCardsStore.save(c) }
        .background(Jade.bg)
        .navigationTitle("Overview")
        .toolbar {
            if let onAdd {
                Menu {
                    Button { onAdd(.manual) } label: { Label("Add by hand", systemImage: "square.and.pencil") }
                    Button { onAdd(.receipt) } label: { Label("Scan a receipt", systemImage: "doc.viewfinder") }
                    Button { onAdd(.statement) } label: { Label("Import a statement", systemImage: "doc.text") }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add spending")
            }
        }
    }
}

extension OverviewScreen {
    /// D-founder-24 (2026-12-14): the hero is the cycle as a statement (LedgerHero). The per-day VerdictHero
    /// and its "budget" strip are retired here: the setup plan is never subtracted from what happened.
    var hero: some View {
        LedgerHero(ledger: model.ledger, days: model.days, currency: model.currency, asOf: model.heroAsOf, standing: bankSummary.map { model.standing(inAccounts: $0.total) },
                   payMayHaveComeAfter: model.payMayHaveCome ? model.dataEnd : nil)
    }

    @ViewBuilder func card(_ k: OverviewCardKey) -> some View {
        switch k {
        case .pace:
            if model.paceStopped, let e = model.dataEnd {
                // walk finding 2: no pace claim after the day a statement ends
                DataEndCard(through: e, onImport: onImportAgain)
            } else if let p = model.pace { PaceCard(card: p, days: model.days, currency: model.currency) }
        case .recent:
            RecentCard(rows: model.recent, parts: model.recentParts, currency: model.currency, onCorrect: onCorrect, onSeeAll: onSeeAll)
        case .insights:
            // the web shows the first one only: the most urgent, or the treat
            if let i = treat.map({ Insights.treatInsight($0, currency: model.currency) }) ?? model.insights.first {
                InsightCard(insight: i, onDismiss: i.isTreat ? onDismissTreat : nil)
            }
        case .summary:
            if let onSummary {
                // a cached read that still stands shows without a call
                let st: SummaryState = { if case .idle = summary, let c = model.cachedSummary { return .done(c.text) }; return summary }()
                SummaryCard(state: st, onRun: onSummary.run, onChat: onSummary.toChat)
            }
        case .spending:
            if let w = model.whereItGoes { SpendingCard(where: w, currency: model.currency) }
        case .ledger:
            LedgerCard(income: model.incomeRows, incomeTotal: model.totals.income,
                       budget: model.budget, currency: model.currency)
        }
    }
}

/// Overview's card look, shared by every card in the band.
struct OverviewCardShape: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}
extension View { func overviewCard() -> some View { modifier(OverviewCardShape()) } }

struct StatCell: Hashable { let label: String; let value: String; var tint: Color? = nil }

/// Fey's strip: a row of small label-over-value cells.
struct StatStrip: View {
    let cells: [StatCell]
    /// On the dark hero card (trial): light label and value, a faint divider.
    var onHero = false
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Group {
            // E7/M8: at the largest text sizes one cell per line, label left and amount right, so an amount never breaks
            if typeSize.isAccessibilitySize {
                VStack(spacing: 6) {
                    ForEach(cells, id: \.self) { c in
                        HStack(alignment: .firstTextBaseline) {
                            Text(c.label).font(.jade(size: 11)).foregroundStyle(onHero ? Jade.heroInk2 : Jade.ink3)
                            Spacer(minLength: 8)
                            value(c)
                        }
                    }
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(cells, id: \.self) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.label).font(.jade(size: 11)).foregroundStyle(onHero ? Jade.heroInk2 : Jade.ink3)
                            value(c)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(onHero ? Jade.heroInk.opacity(0.18) : Jade.hairline).frame(height: 1) }
    }
    private func value(_ c: StatCell) -> some View {
        Text(c.value).font(.jade(size: 14, weight: .semibold)).monospacedDigit()
            .foregroundStyle(c.tint ?? (onHero ? Jade.heroInk : Jade.ink))
            .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// "In your accounts": every connected account's latest balance, added up, dated by the oldest.
struct BankTotalCard: View {
    let summary: Savings.BankSummary
    let currency: String
    let onOpen: (() -> Void)?

    var body: some View {
        Button { onOpen?() } label: {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Current balance").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                    Text(currency + Money.num(summary.total, 2))
                        .font(.jade(size: 20, weight: .semibold)).monospacedDigit().foregroundStyle(Jade.ink)
                    Text((summary.banks + [asOf]).joined(separator: " · "))
                        .font(.jade(size: 11.5)).foregroundStyle(Jade.ink3).lineLimit(1)
                }
                Spacer(minLength: 4)
                if onOpen != nil {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Jade.ink3)
                }
            }
            .padding(14)
            .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Current balance, \(currency)\(Money.num(summary.total, 2)), \(summary.banks.joined(separator: " and ")), \(asOf)")
    }

    /// "as of 16:40" today, "as of Oct 21" before.
    var asOf: String {
        guard let d = summary.asOfDate else { return "" }
        let when = Calendar.current.isDateInToday(d) ? d.formatted(date: .omitted, time: .shortened)
                                                     : d.formatted(.dateTime.month(.abbreviated).day())
        return String(localized: "as of \(when)")
    }
}

struct SpentRow: View {
    let spent: Double
    let budget: Double
    let currency: String
    /// D5: the day-by-day rail replaces the plain bar once anything is spent.
    var rail: Pace.Rail? = nil
    var days: CycleDays? = nil

    var fraction: Double { budget > 0 ? min(1.3, spent / budget) : 0 }
    var over: Bool { spent > budget }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Spent").font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                Spacer()
                Text("\(Money.text(spent, currency)) of \(Money.text(budget, currency))")
                    .font(.jade(size: 13.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Jade.ink)
            }
            if let rail, let days {
                RhythmRail(rail: rail, days: days)
            } else {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Jade.hairline)
                        Capsule().fill(over ? Jade.negative : Jade.accent)
                            .frame(width: geo.size.width * min(1, fraction))
                    }
                }
                .frame(height: 6)
            }
        }
        .padding(14)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// Flow 07 · the return. States the gap and offers the way back; says nothing at all about
/// where they were. A return screen that tuts is the fastest way to make a lapse permanent.
struct WelcomeBackCard: View {
    let lapse: Lapse.State
    let onUpdate: (() -> Void)?
    let onAnyway: () -> Void
    /// After six months: the setup checklist, to bring new data in. (The web's label says
    /// "clear the history"; its button only opens the checklist, so this one says that.)
    let onFresh: (() -> Void)?

    var isBank: Bool { lapse.source == .bank }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Welcome back.").font(.jade(size: 20, weight: .bold)).foregroundStyle(Jade.ink)
            Text(lapse.missed == 1 ? String(localized: "Last updated \(Insights.fmtDate(lapse.since)). One cycle has closed since.")
                 : String(localized: "Last updated \(Insights.fmtDate(lapse.since)). \(lapse.missed) cycles have closed since."))
                .font(.jade(size: 14)).foregroundStyle(Jade.ink2)
            Text(isBank ? (lapse.bank.map { String(localized: "Reconnecting \($0) brings it up to date — about a minute.") } ?? String(localized: "Reconnecting your bank brings it up to date — about a minute."))
                 : String(localized: "Importing a recent statement brings it up to date."))
                .font(.jade(size: 13)).foregroundStyle(Jade.ink3)
            if let onUpdate {
                Button(action: onUpdate) {
                    Text(isBank ? String(localized: "Reconnect") : String(localized: "Import a statement")).font(.jade(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                }
                .target44(v: 1)
                .padding(.top, 4)
            }
            Button("Show the old numbers anyway", action: onAnyway)
                .font(.jade(size: 13)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            if let onFresh {
                Button("Or start fresh with new data", action: onFresh)
                    .font(.jade(size: 13)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// Flow 12: a receipt and a card payment that look like one purchase. Yes counts it once; No is never asked again.
struct ReconcileCard: View {
    let proposal: ReconcileProposal
    let currency: String
    let onYes: () -> Void
    let onNo: () -> Void
    /// each row in its own currency (a USD card payment next to a EUR receipt)
    func money(_ t: JadeCore.Transaction) -> String { "\(t.currency.map { AskContext.currencySymbol($0) } ?? currency)\(Money.num(t.amount, 2))" }
    var body: some View {
        let amount = money(proposal.bank)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "doc.on.doc").foregroundStyle(Jade.warn)
                VStack(alignment: .leading, spacing: 4) {
                    if proposal.twin {
                        Text("Same payment?").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text("Your bank and your statement both show \(amount) at \(proposal.bank.merchant) on \(DayText.short(proposal.bank.bookedDate ?? proposal.bank.date)). Count it once?")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    } else {
                        Text("Same purchase?").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text("Your \(proposal.receipt.merchant) receipt from \(DayText.short(proposal.receipt.date)) and the \(amount) card payment booked \(DayText.short(proposal.bank.bookedDate ?? proposal.bank.date)) look like the same shop.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                }
            }
            HStack {
                Button(action: onYes) {
                    Text("Yes, count once").font(.jade(size: 14, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                }
                .target44(v: 4.5)
                Button("No, they’re different", action: onNo).font(.jade(size: 14)).foregroundStyle(Jade.ink3).target44()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// Flow 04 §4: a count and an amount, because the amount is what makes it worth tapping.
struct ReviewCard: View {
    let unplaced: Corrections.Unplaced
    let currency: String
    let onOpen: () -> Void
    let onDismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "questionmark.circle").foregroundStyle(Jade.warn)
                VStack(alignment: .leading, spacing: 4) {
                    Text(unplaced.count == 1 ? String(localized: "1 transaction needs a category") : String(localized: "\(unplaced.count) transactions need a category")).font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                    Text("That’s \(currency)\(Money.num(unplaced.amount, 0)) of this cycle \(Brand.name) can’t place. Fixing it makes the number right.")
                        .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                }
            }
            HStack {
                Button(action: onOpen) {
                    Text("Sort them out").font(.jade(size: 14, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                }
                .target44(v: 4.5)
                Button("Later", action: onDismiss).font(.jade(size: 14)).foregroundStyle(Jade.ink3).target44()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// An extra salary or other large income landed: offer to count a share of it. Contextual like the review card, never in the band.
struct ExtraPayCard: View {
    let card: ExtraPay.Card
    let currency: String
    let onSize: () -> Void
    let onKeep: () -> Void
    let onUndo: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch card {
            case .offer(let x):
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "gift").foregroundStyle(Jade.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Extra money came in").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink)
                        Text("An extra \(Money.text(Double(x), currency)) came in this cycle. It isn’t in your daily number.")
                            .font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    }
                }
                HStack {
                    Button(action: onSize) {
                        Text("Add some to this cycle").font(.jade(size: 14, weight: .semibold))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Jade.accent, in: Capsule()).foregroundStyle(Jade.onAccent)
                    }
                    .target44(v: 4.5)
                    Button("Keep it out", action: onKeep).font(.jade(size: 14)).foregroundStyle(Jade.ink3).target44()
                }
            case .added(let a, _):
                HStack(spacing: 10) {
                    Image(systemName: "gift").foregroundStyle(Jade.accent)
                    Text("\(Money.text(a, currency)) of the extra counts this cycle.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                    Spacer(minLength: 4)
                    HStack(spacing: 24) {   // 24 pt between the two hit areas (WCAG 2.5.8)
                        Button("Change", action: onSize).font(.jade(size: 13, weight: .semibold)).foregroundStyle(Jade.accent).target44()
                        Button("Undo", action: onUndo).font(.jade(size: 13)).foregroundStyle(Jade.ink3).target44()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding({ if case .offer = card { return 16 } else { return 12 } }() as CGFloat)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
    }
}

/// How much of the extra counts: whole units, 0…extra, with the new daily figure under the field.
struct ExtraPaySheet: View {
    let model: OverviewModel
    let card: ExtraPay.Card
    let onSave: (Double) -> Void
    let onCancel: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var extra: Int { switch card { case .offer(let x): return x; case .added(_, let x): return x } }
    /// Whole units, clamped to 0…extra; empty or junk reads as 0.
    var amount: Double { Double(min(max(Int(text.filter(\.isNumber)) ?? 0, 0), extra)) }
    var perDay: Double {
        (model.budget.viewBudget - model.budget.extra + amount - model.totals.spent) / Double(max(model.days.left, 1))
    }
    init(model: OverviewModel, card: ExtraPay.Card, onSave: @escaping (Double) -> Void, onCancel: @escaping () -> Void) {
        self.model = model; self.card = card; self.onSave = onSave; self.onCancel = onCancel
        if case .added(let a, _) = card { _text = State(initialValue: String(Int(a.rounded(.down)))) }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("How much of \(Money.text(Double(extra), model.currency)) should count this cycle?")
                    .font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                HStack {
                    Text(model.currency).font(.jade(size: 22, weight: .semibold)).foregroundStyle(Jade.ink3)
                    TextField(text: $text, prompt: Text(verbatim: "0")) { EmptyView() }.focused($focused)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                        .font(.jade(size: 22, weight: .semibold))
                }
                .padding(12).background(Jade.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text("That makes \(Money.text(max(0, perDay), model.currency)) a day.").font(.jade(size: 13)).foregroundStyle(Jade.ink2)
                Spacer()
            }
            .padding(16)
            .background(Jade.bg)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(amount) } }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}

/// Walk finding 2 (Flow 15 §2): in the pace card's place when a statement ends early.
struct DataEndCard: View {
    let through: CalendarDay
    let onImport: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your payments go up to \(DayText.short(through.iso)). Add newer ones to see your pace.")
                .font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
            Button(action: onImport) {
                Label("Import a statement", systemImage: "doc.text").font(.jade(size: 15, weight: .semibold))
            }
            .foregroundStyle(Jade.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Jade.hairline))
        .accessibilityElement(children: .contain)
    }
}

/// Flow 15 §2 Empty: before any payment there is no sum (never a €0 hero), only what will appear here and the
/// ways to add payments. The plan's pay may show, labelled as plan.
struct EmptyMonthCard: View {
    let expected: String?
    let payday: Int
    let onBank: (() -> Void)?
    let onImport: () -> Void
    let onAdd: ((OverviewScreen.AddKind) -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your month shows here once payments are in: money in, bills, everyday and what is left over.")
                .font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
            if let expected {
                Text("Expected: about \(expected) around the \(DayText.ordinal(payday)) (your plan)")
                    .font(.jade(size: 13)).foregroundStyle(Jade.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if let onBank { door("building.columns", String(localized: "Connect a bank"), onBank) }
            door("doc.text", String(localized: "Import a statement"), onImport)
            if let onAdd {
                door("doc.viewfinder", String(localized: "Snap a receipt")) { onAdd(.receipt) }
                door("square.and.pencil", String(localized: "Add one by hand")) { onAdd(.manual) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Jade.hairline))
    }
    private func door(_ icon: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon).font(.jade(size: 15, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
        }
        .foregroundStyle(Jade.accent)
    }
}

/// Walk finding 10 (Design 12-26): the month starts on a day that does not match pay day, which shows a false loss.
struct PaydayCard: View {
    let day: Int, current: Int
    let onYes: () -> Void, onKeep: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your pay lands around the \(DayText.ordinal(day)). Start your month then?")
                .font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.ink).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { yes; keep }
                VStack(alignment: .leading, spacing: 8) { yes; keep }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Jade.surface, in: RoundedRectangle(cornerRadius: 14))
    }
    private var yes: some View {
        Button(action: onYes) {
            Text("Start on the \(DayText.ordinal(day))").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.onAccent)
                .padding(.horizontal, 14).padding(.vertical, 10).background(Jade.accent, in: Capsule())
        }.buttonStyle(.plain)
    }
    private var keep: some View {
        Button(action: onKeep) {
            Text("Keep the \(DayText.ordinal(current))").font(.jade(size: 15, weight: .semibold)).foregroundStyle(Jade.accent)
                .padding(.horizontal, 14).padding(.vertical, 10)
        }.buttonStyle(.plain)
    }
}

/// The pay days already answered; a day within 3 of one of them counts as the same (27 then 28 asks once).
enum PaydayAskStore {
    static let key = "jade.paydayAsk.v1"
    static func load() -> [Int] { UserDefaults.standard.array(forKey: key) as? [Int] ?? [] }
    static func answered(_ day: Int, in list: [Int]) -> Bool { list.contains { PaydayStart.distance($0, day) <= PaydayStart.near } }
    static func answer(_ day: Int) -> [Int] { let l = load() + [day]; UserDefaults.standard.set(l, forKey: key); return l }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
