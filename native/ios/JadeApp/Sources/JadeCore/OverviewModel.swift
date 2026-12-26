import Foundation

// Lives in JadeCore, not JadeUI, and the test is the argument: this is money
// arithmetic with no SwiftUI anywhere in it, so it belongs on the side that runs
// under `swift test` on a Mac. A view model that can only be exercised by
// launching a simulator is a view model whose numbers nobody checks.

/// Everything the screen needs, derived once. Deliberately a plain value: the
/// store, the network and the clock all stay outside it, which is what lets a
/// preview and a test build one by hand.
public struct OverviewModel: Sendable {
    public let budget: Budget
    public let days: CycleDays
    public let totals: CycleTotals
    public let freshness: Freshness
    /// Flow 07 · G1. Nil unless there is something worth saying — see `Consent`.
    public let consent: Consent?
    /// Flow 03 · G3. Which noun the verdict's headline uses at this hour.
    public let emphasis: HeroEmphasis
    public let cyclesMissed: Int
    /// Flow 07: the number is no longer about now. Takes the slot and replaces the hero.
    public let lapse: Lapse.State?
    /// Extra income this cycle: the offer, or the "counts" line once some is added. Nil otherwise.
    public let extraCard: ExtraPay.Card?
    public let currency: String
    /// The profile's currency code, for scaling euro thresholds.
    public let currencyCode: String?
    /// Every transaction ever stored, any cycle. Flow 01's setup card shows while it is 0.
    public let transactionCount: Int
    /// Flow 04's review card: this cycle's unplaced rows, grouped by merchant.
    public let unplaced: Corrections.Unplaced
    /// D5: what a normal cycle had spent by today (nil without two past cycles), the
    /// day-by-day rail, and the pace card. All three read the same daily sums.
    public let usualByNow: Double?
    public let rail: Pace.Rail?
    public let pace: Pace.Card?
    /// D4's cards: the four newest rows of this cycle, and the money in it.
    public let recent: [Transaction]
    /// Flow 12: transaction id → categories, for a recent row that stands for a split purchase.
    public let recentParts: [String: Int]
    public let incomeRows: [IncomeEntry]
    /// "Where it goes" needs the whole store (custom categories, usual per category), so
    /// only the store init fills it; a hand-built model shows no spending card.
    public internal(set) var whereItGoes: History.WhereItGoes?
    /// Flow 12: one receipt/bank pair that looks like the same purchase, asked about on Overview.
    public internal(set) var reconcile: ReconcileProposal?
    /// D6, most urgent first. Store init only, like whereItGoes. A treat is UI state and leads when there is one.
    public internal(set) var insights: [Insight] = []
    /// D7: today's read of this cycle, when one is cached and still stands.
    public internal(set) var cachedSummary: CycleSummary.Cached?
    /// "In your accounts": the connected banks' latest balances, added up. Store init only.
    public internal(set) var bankSummary: Savings.BankSummary?
    /// D-founder-36: what you have, in one line. Nil until bank balances are known.
    public var standing: Standing? { bankSummary.map { standing(inAccounts: $0.total) } }
    public func standing(inAccounts: Double) -> Standing { Standing(inAccounts: inAccounts, owedToYou: owedToYou, youOwe: youOwe) }
    /// Outstanding debts each way (never netted against each other).
    public internal(set) var owedToYou = 0.0
    public internal(set) var youOwe = 0.0
    public struct Standing: Sendable, Equatable {
        public let inAccounts: Double, owedToYou: Double, youOwe: Double
        public var net: Double { ((inAccounts + owedToYou - youOwe) * 100).rounded() / 100 }
        public init(inAccounts: Double, owedToYou: Double, youOwe: Double) { self.inAccounts = inAccounts; self.owedToYou = owedToYou; self.youOwe = youOwe }
    }

    /// The cycle as a statement (D-founder-24): money in, bills, everyday, left over, still to come, plan.
    public let ledger: Ledger
    /// "Left over so far": money in − everything out. The plan is never subtracted (E1).
    public var remaining: Double { ledger.leftOver }
    /// D-founder-34: what earlier cycles left over (in − out), added up; nil when no earlier cycle has data.
    public let carriedOver: Double?
    /// The hero's number since D-founder-34: carried over + this cycle's left over.
    public var runningTotal: Double { (carriedOver ?? 0) + remaining }

    /// Every complete cycle before `today`'s, back to the first payment Jade holds: in − out each, added up.
    /// Cycles with nothing in them add nothing. Moved and excluded rows count as neither (same as the ledger).
    public static func carriedOver(transactions: [Transaction], income: [IncomeEntry], rule: CycleRule, today: CalendarDay,
                                   budget: Budget, categoryKeys: [String]) -> Double? {
        let dates = transactions.filter { $0.excluded != true }.map(\.date) + income.filter { $0.excluded != true }.map(\.date)
        guard let first = dates.min() else { return nil }
        var sum = 0.0, any = false
        for offset in 1...240 {
            let b = CycleBounds.offset(offset, rule: rule, today: today)
            if b.end.iso < String(first.prefix(10)) { break }
            let has = transactions.contains { $0.excluded != true && b.contains(iso: $0.date) } || income.contains { $0.excluded != true && b.contains(iso: $0.date) }
            guard has else { continue }
            let t = Cycle.totals(transactions: transactions, income: income, bounds: b, budget: budget, categoryKeys: categoryKeys)
            sum += t.income - t.spent; any = true
        }
        return any ? (sum * 100).rounded() / 100 : nil
    }
    public var perDay: Double { remaining / Double(max(days.left, 1)) }
    public var mood: HeroMood { HeroMood.of(days: days, remaining: remaining, currency: currencyCode) }
    /// The per-day floor in the profile's currency.
    public var perDayFloor: Double { FX.threshold(heroPerDayFloor, currency: currencyCode) }
    /// Only a stale number gets dated. A fresh one saying "as of today" is noise.
    /// Walk finding 2: a statement that ends early is dated too, from 3 days (`DataEnd`), not only from 14.
    public var heroAsOf: String? { freshness.state == .stale ? freshness.since : dataEnd?.iso }
    /// Walk finding 2: the day the imported payments go up to, when that is 3+ days ago (`DataEnd.through`).
    public private(set) var dataEnd: CalendarDay?
    /// The pace card's place shows "Your payments go up to …" instead; from day 15 the stale banner says it alone.
    public var paceStopped: Bool { dataEnd != nil && freshness.state != .stale }
    /// Flow 15 §2 Empty: with no payments at all there is no sum, only the ways to add data (never a €0 hero).
    public var noPayments: Bool { transactionCount == 0 }
    /// The plan's pay is still expected and its day falls in the days the statement does not cover.
    public var payMayHaveCome: Bool {
        guard ledger.inIsExpected, let e = dataEnd else { return false }
        return days.start.serial > e.serial
    }
    /// Bills still to come that may have been paid after `dataEnd` (their second line).
    public func mayHavePaid(_ d: Ledger.Due) -> Bool { dataEnd.map { DataEnd.mayHavePaid(d, through: $0, today: today) } ?? false }
    public private(set) var today: CalendarDay
    public var cycleLabel: String { DayText.range(days.start, days.end) }

    /// `JadeCore.Transaction` is spelled out because SwiftUI ships its own
    /// `Transaction` (the animation one) and an unqualified name here is
    /// ambiguous. Renaming ours would be worse: the domain word is the right
    /// word, and the JS calls it the same thing.
    /// `calendar` is here for one reason: the evening tilt reads the hour off
    /// `now`, and a test that cannot say which hour it means is testing the
    /// machine it runs on.
    /// Walk finding 10: the pay day to offer as the month's start, or nil.
    public let paydaySuggestion: Int?
    /// The profile's cycle start day (the "Keep the 1st" answer).
    public let cycleDay: Int

    public init(profile: Profile, transactions: [Transaction], income: [IncomeEntry],
                banks: [BankConnection], today: CalendarDay, now: Date, currency: String = "€",
                categoryKeys: [String] = Categories.counted, extras: [CycleExtra] = [], calendar: Calendar = .current) {
        let rule = Payday.rule(profile: profile, incomes: income)
        let bounds = CycleBounds.offset(0, rule: rule, today: today)
        let budget = Budget(profile: profile).with(extra: ExtraPay.budget(rows: extras, income: income, bounds: bounds, profile: profile)).sharing(bounds)
        // every payment in counts in the ledger, so the "count this extra?" card has nothing left to decide
        self.extraCard = nil
        self.budget = budget
        self.days = CycleDays.of(bounds, isCurrent: true, today: today)
        self.totals = Cycle.totals(transactions: transactions, income: income,
                                   bounds: bounds, budget: budget, categoryKeys: categoryKeys)
        self.ledger = Ledger.of(profile: profile, transactions: transactions, income: income, bounds: bounds,
                                previous: CycleBounds.offset(1, rule: rule, today: today), categoryKeys: categoryKeys, share: budget.share)
        self.carriedOver = Self.carriedOver(transactions: transactions, income: income, rule: rule, today: today,
                                            budget: Budget(profile: profile), categoryKeys: categoryKeys)
        self.freshness = Freshness.evaluate(transactions: transactions, banks: banks, now: now)
        self.today = today
        self.dataEnd = DataEnd.through(transactions: transactions, banks: banks, rule: rule, today: today)
        self.paydaySuggestion = PaydayStart.suggestion(profile: profile, incomes: income)
        self.cycleDay = profile.cycleDay
        self.consent = Consent.evaluate(banks: banks, now: now)
        self.emphasis = HeroEmphasis.of(days: self.days, hour: calendar.component(.hour, from: now))
        self.cyclesMissed = Lapse.cyclesMissed(since: self.freshness.since,
                                               rule: rule, today: today)
        self.lapse = Lapse.state(self.freshness, rule: rule, today: today)
        self.currency = currency
        self.currencyCode = profile.currency
        self.transactionCount = transactions.count
        self.unplaced = Corrections.unplaced(transactions, bounds: bounds, cycleSpend: totals.spent)
        // D-founder-28: everyday spending against the usual by this day; bills never move pace
        let everyday = Categories.everydayRows(transactions, overrides: profile.categoryGroups)
        let curve = Pace.typicalCurve(everyday, rule: rule, today: today)
        self.usualByNow = Pace.usualByNow(curve, days: days)
        // walk finding 2: no pace claim after the day the statement ends; the rail stops there
        self.rail = Pace.rail(everyday, days: days, today: today, through: dataEnd)
        self.pace = dataEnd == nil ? Pace.card(everyday, days: days, curve: curve, currency: profile.currency) : nil
        // Flow 12: a split receipt is one row; `recent` holds its head (total amount), `recentParts` how many categories
        let recentRows = Array(Purchases.collapse(AskContext.loadOrder(transactions).filter { bounds.contains(iso: $0.date) }).prefix(4))
        self.recent = recentRows.map(\.tx)
        self.recentParts = Dictionary(recentRows.filter { $0.parts > 1 }.map { ($0.tx.id, $0.parts) }, uniquingKeysWith: { a, _ in a })
        self.incomeRows = income.filter { $0.excluded != true && bounds.contains(iso: $0.date) }
            .sorted { $0.date > $1.date }
    }

    /// From a real store. Nil when the store has no profile — there is no budget
    /// without one, and inventing a zero would render a confident €0 hero.
    public init?(db: JadeDB, today: CalendarDay = .today(), now: Date = Date(),
                 calendar: Calendar = .current) {
        guard let profile = db.profile else { return nil }
        self.init(profile: profile, transactions: db.transactions, income: db.incomes,
                  banks: db.bankConnections, today: today, now: now,
                  currency: AskContext.currencySymbol(profile.currency ?? "EUR"),
                  categoryKeys: db.categoryKeys, extras: db.cycleExtras, calendar: calendar)
        self.reconcile = db.reconcileProposal(today: today)
        self.whereItGoes = History.whereItGoes(db: db, offset: 0, today: today)
        self.insights = Insights.generate(db: db, today: today, currency: AskContext.currencySymbol(profile.currency))
        self.cachedSummary = CycleSummary.valid(db.cycleSummary, today: today, cycleStart: days.start.iso, spent: totals.spent, extra: budget.extra)
        self.bankSummary = Savings.bankSummary(Savings.accounts(db), base: db.profile?.currency, live: FX.cachedLive)
        self.owedToYou = DebtSummary(db.debts, owed: true).total
        self.youOwe = DebtSummary(db.debts, owed: false).total
    }
}
