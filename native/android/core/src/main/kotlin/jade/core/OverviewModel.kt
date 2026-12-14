package jade.core

import java.time.Instant
import kotlin.math.max

/**
 * The Overview, derived once. The clock and store stay outside so a test can build one by hand. Port of OverviewModel.swift.
 * shortcut: the cached AI summary and the bank balances arrive with their ports.
 */
class OverviewModel(
    profile: Profile, transactions: List<Transaction>, income: List<IncomeEntry>, banks: List<BankConnection>,
    today: CalendarDay, now: Instant, hour: Int, categoryKeys: List<String> = Categories.counted, extras: List<CycleExtra> = emptyList(),
) {
    val rule = Payday.rule(profile, income)
    val bounds = CycleBounds.offset(0, rule, today)
    val budget: Budget = Budget.of(profile).withExtra(ExtraPay.budget(extras, income, bounds, profile)).sharing(bounds)
    // every payment in counts in the ledger, so the "count this extra?" card has nothing left to decide
    val extraCard: ExtraPay.Card? = null
    val days: CycleDays = CycleDays.of(bounds, true, today)
    val totals: CycleTotals = Cycle.totals(transactions, income, bounds, budget, categoryKeys)
    /** The cycle as a statement (D-founder-24): money in, bills, everyday, left over, still to come, plan. */
    val ledger: Ledger = Ledger.of(profile, transactions, income, bounds, CycleBounds.offset(1, rule, today), categoryKeys, budget.share)
    val freshness: Freshness = Freshness.evaluate(transactions, banks, now)
    val consent: Consent? = Consent.evaluate(banks, now)
    val emphasis: HeroEmphasis = HeroEmphasis.of(days, hour)
    val lapse: Lapse.State? = Lapse.state(freshness, rule, today)
    val currency: String = Money.symbol(profile.currency ?: "EUR")
    val currencyCode: String? = profile.currency
    val transactionCount: Int = transactions.size
    private val curve = Pace.typicalCurve(transactions, rule, today)
    val usualByNow: Double? = Pace.usualByNow(curve, days)
    val rail: Pace.Rail? = Pace.rail(transactions, days, today)
    val pace: Pace.Card? = Pace.card(transactions, days, curve, profile.currency)
    val recent: List<PurchaseRow> = Purchases.collapse(loadOrder(transactions).filter { bounds.contains(it.date) }).take(4)
    val incomeRows: List<IncomeEntry> = income.filter { it.excluded != true && bounds.contains(it.date) }.sortedByDescending { it.date }
    val unplaced: Corrections.Unplaced = Corrections.unplaced(transactions, bounds, totals.spent)
    var whereItGoes: History.WhereItGoes? = null
        private set
    var reconcile: ReconcileProposal? = null
        private set
    var insights: List<Insight> = emptyList()
        private set

    /** "Left over so far": money in - everything out. The plan is never subtracted (E1). */
    val remaining: Double get() = ledger.leftOver
    val perDay: Double get() = remaining / max(days.left, 1)
    val mood: HeroMood get() = HeroMood.of(days, remaining, currencyCode)
    val perDayFloor: Double get() = FX.threshold(HERO_PER_DAY_FLOOR, currencyCode)
    /** Only a stale number gets dated. */
    val heroAsOf: String? get() = if (freshness.state == Freshness.State.stale) freshness.since else null

    companion object {
        /** From a real store. Null without a profile: inventing a zero would render a confident €0 hero. */
        fun of(db: JadeDB, today: CalendarDay, now: Instant, hour: Int): OverviewModel? {
            val p = db.profile ?: return null
            return OverviewModel(p, db.transactions, db.incomes, db.bankConnections, today, now, hour, db.categoryKeys, db.cycleExtras)
                .also {
                    it.reconcile = db.reconcileProposal(today)
                    it.whereItGoes = History.whereItGoes(db, 0, today)
                    it.insights = Insights.generate(db, today, Money.symbol(p.currency))
                }
        }
    }
}
