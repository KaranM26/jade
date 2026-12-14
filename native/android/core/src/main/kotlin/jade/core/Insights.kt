package jade.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/** D6. Overview shows the first, ranked bad → warn → info → good. The copy lives here so the vector test checks the words. Port of Insights.swift. */
data class Insight(val level: Level, val icon: String, val title: String, val body: String, val emoji: String? = null) {
    enum class Level { bad, warn, info, good }
    val isTreat: Boolean get() = emoji != null
}

object Insights {
    internal val templates = mapOf(
        "ins.treat.title" to "Treat unlocked",
        "ins.treat.body" to "You're **{amt}** under pace. {treat} ({price}) is on the house. {why}",
        "ins.over.title" to "Over budget: caution mode",
        "ins.over.body" to "You're **{over} over** the {budget} budget with **{n} days left**. Essentials only from here: groceries, transport, existing commitments.",
        "ins.track.titleTight" to "Running tight",
        "ins.track.titleOk" to "On track",
        "ins.track.body" to "**{amt}** left over {n} days - **{daily}/day**. {tail}",
        "ins.track.tailTight" to "Skip non-essentials this week.",
        "ins.track.tailOk" to "Comfortable headroom at this rhythm.",
        "ins.weekly.title" to "Suggested weekly allowance",
        "ins.weekly.body" to "Based on your habits: **~{wG}/week groceries** and **~{wE}/week eating out**, keeping a buffer for subscriptions and surprises.",
        "ins.essentials.title" to "Essentials-only plan",
        "ins.essentials.body" to "Keep groceries to **~{amt}/week** (basics, cook at home) and pause eating out until the new cycle starts {date}.",
        "ins.pace.titleAhead" to "Spending ahead of pace",
        "ins.pace.titleUnder" to "Under pace, nice",
        "ins.pace.bodyAhead" to "You've spent **{amt} more** than the even-pace line for day {n}. Slow down slightly to land on budget.",
        "ins.pace.bodyUnder" to "You're **{amt} under** the even-pace line. Keep it up and you'll bank the difference.",
        "ins.catHigh.title" to "{cat} trending high",
        "ins.catHigh.body" to "On pace for **{proj}** this cycle vs your usual **{avg}** (+{pct}%). Worth a look.",
        "ins.bill.title" to "Upcoming bill",
        "ins.bill.body" to "{label} of **~{amt}** lands mid-month. Already counted in fixed costs - just don't let it surprise the bank balance.",
        "ins.incomeLow.title" to "Income below normal",
        "ins.incomeLow.body" to "Only **{amt}** in this cycle vs your usual {usual}. {tail}",
        "ins.incomeLow.tailDue" to "Salary was expected around {date} - worth checking.",
        "ins.incomeLow.tailNone" to "Fine if salary is pending; otherwise tighten discretionary spend.",
        "ins.salaryPending.title" to "Salary not due yet",
        "ins.salaryPending.body" to "Salary usually lands on the **last working day** ({date} this month), so income showing low right now is expected.",
    )

    internal fun t(key: String, vars: Map<String, String> = emptyMap()) = vars.entries.fold(L10n.web(key, templates.getValue(key))) { s, (k, v) -> s.replace("{$k}", v) }

    fun fmtDate(iso: String) = CalendarDay.ofIso(iso)?.let(DayText::dm) ?: "–"

    /** The last Monday to Friday of a month. */
    internal fun lastWorkingDay(year: Int, month: Int): CalendarDay {
        var d = CalendarDay.rolled(year, month + 1, 0)
        while (Math.floorMod(d.serial + 4, 7) in setOf(0, 6)) d = CalendarDay.ofSerial(d.serial - 1)
        return d
    }

    /** Over those of the last three cycles with any spending at all. No such cycle: all zeros, so the callers' fallbacks apply. */
    internal fun catAverages(db: JadeDB, today: CalendarDay): Map<String, Double> {
        val sums = linkedMapOf<String, Double>(); var n = 0
        val rule = db.cycleRule
        for (offset in listOf(3, 2, 1)) {
            val b = CycleBounds.offset(offset, rule, today)
            if (db.transactions.any { it.excluded != true && b.contains(it.date) }) n += 1
            for (k in db.categoryKeys) {
                sums[k] = (sums[k] ?: 0.0) + db.transactions.filter { it.excluded != true && it.category == k && b.contains(it.date) }.fold(0.0) { a, t -> a + t.amount }
            }
        }
        return sums.mapValues { if (n > 0) it.value / n else 0.0 }
    }

    /** JavaScript's Math.round: halves go UP, also below zero. */
    internal fun jsRound(x: Double): Long = floor(x + 0.5).toLong()

    private val phoneRe = Regex("phone|mobile|handy|sim|telekom|magenta|drei|yesss", RegexOption.IGNORE_CASE)

    /** Up to five, most urgent first. */
    fun generate(db: JadeDB, today: CalendarDay, c: String = "€", treat: Treat.Suggestion? = null): List<Insight> {
        val p = db.profile ?: return emptyList()
        val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val budget = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
        val d = CycleDays.of(bounds, true, today)
        val totals = Cycle.totals(db.transactions, db.incomes, bounds, budget, db.categoryKeys)
        val cc = totals.spent; val vb = budget.viewBudget; val remaining = cents(vb - cc)   // in cents, as the hero (X9)
        val avg = catAverages(db, today)
        val weeksLeft = max(d.left / 7.0, 0.15)
        fun money(v: Double, n: Int) = c + Money.num(v, n)
        val out = mutableListOf<Insight>()

        if (remaining < 0) {
            out.add(Insight(Insight.Level.bad, "alert", t("ins.over.title"), t("ins.over.body", mapOf("over" to money(abs(remaining), 0), "budget" to money(vb, 0), "n" to "${d.left}"))))
        } else {
            val daily = remaining / max(d.left, 1); val tight = daily < FX.threshold(8.0, p.currency)
            out.add(Insight(if (tight) Insight.Level.warn else Insight.Level.good, if (tight) "alert" else "check", t(if (tight) "ins.track.titleTight" else "ins.track.titleOk"),
                t("ins.track.body", mapOf("amt" to money(remaining, 0), "n" to "${d.left}", "daily" to money(daily, 2), "tail" to t(if (tight) "ins.track.tailTight" else "ins.track.tailOk")))))
        }
        // `|| 60`: a category with no history counts as €60, scaled to the currency
        val dflt = FX.threshold(60.0, p.currency)
        val food = (avg["groceries"] ?: 0.0) + (avg["eating_out"] ?: 0.0); val all = avg.values.fold(0.0) { a, v -> a + v }
        val share = if (all > 0 && food > 0) min(0.8, max(0.2, food / all)) else 0.5
        val gAvg = avg["groceries"]?.takeIf { it != 0.0 } ?: dflt
        val eAvg = avg["eating_out"]?.takeIf { it != 0.0 } ?: dflt
        // refunds can net a category below zero, or the two to zero: an even split says something true (iOS traps on Int(-inf))
        val gShare = if (gAvg <= 0 || gAvg + eAvg <= 0) 0.5 else min(1.0, gAvg / (gAvg + eAvg))
        if (remaining > 0) {
            val weekly = remaining * share / weeksLeft
            out.add(Insight(Insight.Level.info, "wallet", t("ins.weekly.title"), t("ins.weekly.body", mapOf("wG" to c + jsRound(weekly * gShare), "wE" to c + jsRound(weekly * (1 - gShare))))))
        } else {
            out.add(Insight(Insight.Level.warn, "cart", t("ins.essentials.title"),
                t("ins.essentials.body", mapOf("amt" to c + max(FX.thresholdInt(25.0, p.currency).toLong(), jsRound(gAvg / 4.4 * 0.8)), "date" to fmtDate(d.end.iso)))))
        }
        // one pace message (X4, 2026-11-25): once Overview's usual-pace card has history, the straight even-pace line stays quiet
        val usual = Pace.card(db.transactions, d, Pace.typicalCurve(db.transactions, db.cycleRule, today), p.currency)
        if (remaining >= 0 && usual == null) {
            val fixAdj = if (budget.chartsIncludeFixed) budget.fixed else 0.0
            val pace = (cc - fixAdj) - (vb - fixAdj) * d.passed / d.total
            if (abs(pace) > FX.threshold(15.0, p.currency)) {
                out.add(Insight(if (pace > 0) Insight.Level.warn else Insight.Level.good, "trend", t(if (pace > 0) "ins.pace.titleAhead" else "ins.pace.titleUnder"),
                    if (pace > 0) t("ins.pace.bodyAhead", mapOf("amt" to money(pace, 0), "n" to "${d.passed}")) else t("ins.pace.bodyUnder", mapOf("amt" to money(abs(pace), 0)))))
            }
        }
        val labels = chartCategories(db, budget).reversed().toMap()
        for (k in db.categoryKeys) {
            val cur = totals.byCategory[k] ?: 0.0; val a = avg[k] ?: 0.0
            if (a < FX.threshold(25.0, p.currency) || cur < FX.threshold(15.0, p.currency)) continue
            val projected = cur / d.passed * d.total
            if (projected > a * 1.35) {
                out.add(Insight(Insight.Level.warn, k, t("ins.catHigh.title", mapOf("cat" to (labels[k] ?: k))),
                    t("ins.catHigh.body", mapOf("proj" to money(projected, 0), "avg" to money(a, 0), "pct" to "${jsRound((projected / a - 1) * 100)}"))))
            }
        }
        val phone = budget.fixedExpenses.firstOrNull { phoneRe.containsMatchIn(it.label) }
        if (today.day in 8 until 15 && phone != null && phone.amount > 0) {
            out.add(Insight(Insight.Level.info, "calendar", t("ins.bill.title"), t("ins.bill.body", mapOf("label" to phone.label, "amt" to money(phone.amount, 2)))))
        }
        // not in the cycle the user joined in: its salary landed before they did
        if (bounds.share == 1.0 && totals.income < budget.income * 0.95) {
            val due = if (p.salaryTiming == "month_end") lastWorkingDay(today.year, today.month).iso else null
            if (due == null || today.iso >= due) {
                out.add(Insight(Insight.Level.warn, "coins", t("ins.incomeLow.title"), t("ins.incomeLow.body", mapOf("amt" to money(totals.income, 0), "usual" to money(budget.income, 0),
                    "tail" to (due?.let { t("ins.incomeLow.tailDue", mapOf("date" to fmtDate(it))) } ?: t("ins.incomeLow.tailNone"))))))
            } else {
                out.add(Insight(Insight.Level.info, "coins", t("ins.salaryPending.title"), t("ins.salaryPending.body", mapOf("date" to fmtDate(due)))))
            }
        }
        // stable: equal levels keep the order they were added in; a treat, when there is one, leads
        return (listOfNotNull(treat?.let { treatInsight(it, c) }) + out.sortedBy { it.level.ordinal }).take(5)
    }

    fun treatInsight(tc: Treat.Suggestion, c: String = "€"): Insight {
        val why = if (tc.reason.isEmpty()) "" else tc.reason.take(1).uppercase() + tc.reason.drop(1)
        val why2 = why + if (why.isNotEmpty() && why.last() in ".!?") "" else "."
        return Insight(Insight.Level.good, "gift", t("ins.treat.title"),
            t("ins.treat.body", mapOf("amt" to c + Money.num(tc.surplus.toDouble()), "treat" to tc.treat, "price" to c + Money.num(tc.estPrice, 2), "why" to why2)), tc.emoji)
    }
}
