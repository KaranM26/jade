package jade.core

import kotlin.math.max
import kotlin.math.min

/** Where each cycle starts: the nominal day, or the earlier day a salary landed. `arrivals` is keyed by the nominal "YYYY-MM". */
data class CycleRule(val day: Int, val arrivals: Map<String, CalendarDay> = emptyMap(), val firstFrom: CalendarDay? = null) {
    fun nominal(year: Int, month: Int) = CalendarDay.rolled(year, month, day)
    fun start(year: Int, month: Int) = arrivals[key(year, month)] ?: nominal(year, month)

    companion object {
        fun key(year: Int, month: Int): String {
            var y = year; var m = month
            while (m > 12) { m -= 12; y += 1 }
            while (m < 1) { m += 12; y -= 1 }
            return "%04d-%02d".format(java.util.Locale.ROOT, y, m)
        }
    }
}

data class CycleBounds(val start: CalendarDay, val end: CalendarDay, val share: Double = 1.0) {
    fun contains(iso: String) = iso >= start.iso && iso <= end.iso

    companion object {
        fun offset(offset: Int, cycleDay: Int, today: CalendarDay) = offset(offset, CycleRule(cycleDay), today)

        /** 0 is the current cycle, 1 the previous. On the 3rd with a cycle day of 15 you are in the cycle that began LAST month. */
        fun offset(offset: Int, rule: CycleRule, today: CalendarDay): CycleBounds {
            var y = today.year; var m = today.month
            if (today.day < rule.day) { m -= 1; if (m < 1) { m = 12; y -= 1 } }
            // A learned early arrival can pull the next start into today, never push one back.
            if (rule.start(y, m + 1).serial <= today.serial) m += 1
            m -= offset
            while (m < 1) { m += 12; y -= 1 }
            val start = rule.start(y, m)
            val end = CalendarDay.ofSerial(rule.start(y, m + 1).serial - 1)
            val f = rule.firstFrom
            if (f != null && f.serial > start.serial && f.serial <= end.serial) {
                return CycleBounds(f, end, (end.serial - f.serial + 1).toDouble() / (end.serial - start.serial + 1))
            }
            return CycleBounds(start, end)
        }
    }
}

data class CycleDays(val total: Int, val passed: Int, val left: Int, val isCurrent: Boolean, val start: CalendarDay, val end: CalendarDay) {
    val isLastDay: Boolean get() = isCurrent && left <= 1

    companion object {
        /** `left` counts TODAY: on the last day you have one day left, which keeps per-day spendable. */
        fun of(b: CycleBounds, isCurrent: Boolean, today: CalendarDay): CycleDays {
            val total = b.end.serial - b.start.serial + 1
            if (!isCurrent) return CycleDays(total, total, 0, false, b.start, b.end)
            val passed = max(1, min(total, today.serial - b.start.serial + 1))
            return CycleDays(total, passed, max(0, total - passed + 1), true, b.start, b.end)
        }
    }
}

data class CycleTotals(val spent: Double, val byCategory: Map<String, Double>, val income: Double)

object Cycle {
    /** Each category is rounded to cents FIRST and the sum after, matching getCycleTotals(). */
    fun totals(transactions: List<Transaction>, income: List<IncomeEntry>, bounds: CycleBounds, budget: Budget,
               categoryKeys: List<String> = Categories.counted): CycleTotals {
        val inWindow = transactions.filter { it.excluded != true && bounds.contains(it.date) }
        val by = linkedMapOf<String, Double>()
        var spent = 0.0
        for (key in categoryKeys) {
            val t = cents(inWindow.filter { it.category == key }.fold(0.0) { a, r -> a + r.amount })
            by[key] = t
            spent += t
        }
        // 2026-12-14 (D-founder-24): no synthetic "fixed costs" block any more. Bills are real payments in their own
        // categories; the setup's fixed costs are a plan and never enter a total (that was E1).
        val inc = cents(income.filter { it.excluded != true && bounds.contains(it.date) }.fold(0.0) { a, r -> a + r.amount })
        return CycleTotals(cents(spent), by, inc)
    }
}

/** What the user has to spend. Port of `buildB()`. */
data class Budget(
    val income: Double, val fixedExpenses: List<FixedExpense>, val fixed: Double, val investGoal: Double,
    val cycleDay: Int, val chartsIncludeFixed: Boolean, val extra: Double = 0.0, val share: Double = 1.0,
) {
    fun withExtra(e: Double) = copy(extra = max(0.0, e))
    fun sharing(b: CycleBounds) = copy(share = b.share)

    val ccBudget: Double get() = (income - fixed - investGoal) * share + extra
    /** Fixed costs blended into the totals must not also come off the budget, or rent counts twice.
     *  D-founder-24 (2026-12-14): the Overview hero and charts no longer read this (they are the Ledger). It still feeds
     *  pace, insights, nudges, Plan, Recap and Treat: OPEN: those must compare EVERYDAY spending against
     *  (income - usual bills - savings goal). */
    val viewBudget: Double get() = if (chartsIncludeFixed) (income - investGoal) * share + extra else ccBudget

    companion object {
        fun of(p: Profile): Budget {
            val list = p.fixedExpenses?.filter { it.label.trim().isNotEmpty() } ?: buildList {
                p.rent?.takeIf { it != 0.0 }?.let { add(FixedExpense("Rent", it)) }
                p.gym?.takeIf { it != 0.0 }?.let { add(FixedExpense("Gym", it)) }
                p.phone?.takeIf { it != 0.0 }?.let { add(FixedExpense("Phone", it)) }
            }
            return Budget(p.income, list, list.fold(0.0) { a, f -> a + f.amount }, p.investGoal, p.cycleDay, p.chartsIncludeFixed ?: false)
        }
    }
}

/** The cycle learns its start from when the salary lands. Early only: a late arrival could reopen a closed cycle. */
object Payday {
    const val WINDOW = 5
    const val MIN_SHARE = 0.5

    fun rule(profile: Profile?, incomes: List<IncomeEntry>): CycleRule {
        val p = profile ?: return CycleRule(1)
        return rule(p.cycleDay, p.paydayLearn != false, p.income, incomes).copy(firstFrom = p.firstCycleFrom?.let(CalendarDay::ofIso))
    }

    /** Per nominal start the LARGEST counted credit of at least half the income, dated 1...5 days before it (ties: the earlier). */
    fun rule(day: Int, learn: Boolean, income: Double, incomes: List<IncomeEntry>): CycleRule {
        val r = CycleRule(day)
        if (!learn || income <= 0) return r
        val floor = income * MIN_SHARE
        val best = mutableMapOf<String, Pair<Double, CalendarDay>>()
        for (e in incomes) {
            if (e.excluded == true || !(e.kind == null || e.kind == "income") || e.amount < floor) continue
            val d = CalendarDay.ofIso(e.date) ?: continue
            for (dm in -1..1) {
                val gap = r.nominal(d.year, d.month + dm).serial - d.serial
                if (gap < 1 || gap > WINDOW) continue
                val k = CycleRule.key(d.year, d.month + dm)
                val b = best[k]
                if (b != null && (b.first > e.amount || (b.first == e.amount && b.second.serial <= d.serial))) continue
                best[k] = e.amount to d
            }
        }
        return r.copy(arrivals = best.mapValues { it.value.second })
    }
}
