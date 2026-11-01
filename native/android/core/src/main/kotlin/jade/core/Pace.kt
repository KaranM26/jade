package jade.core

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Overview's rhythm rail and pace curve (D5). Port of Pace.swift, checked against pace_vectors.json.
 * Every day is summed SIGNED, where the web abs()es: money back is stored negative and nets out, as in the cycle total.
 */
object Pace {
    fun daily(txs: List<Transaction>, bounds: CycleBounds): List<Double> {
        val s0 = bounds.start.serial
        val out = DoubleArray(max(0, min(63, bounds.end.serial - s0 + 1)))   // the web's guard against a bad range
        for (t in txs) {
            if (t.excluded == true || !bounds.contains(t.date)) continue
            val d = CalendarDay.ofIso(t.date) ?: continue
            val i = d.serial - s0
            if (i < out.size) out[i] += t.amount
        }
        return out.toList()
    }

    /** The cumulative average of the last three completed cycles with spending. Null under two: one is an anecdote. */
    fun typicalCurve(txs: List<Transaction>, rule: CycleRule, today: CalendarDay): List<Double>? {
        val series = listOf(3, 2, 1).map { daily(txs, CycleBounds.offset(it, rule, today)) }.filter { a -> a.any { it > 0 } }
        if (series.size < 2) return null
        val cum = series.map { a -> var s = 0.0; a.map { s += it; s } }
        val len = cum.maxOf { it.size }
        return (0 until len).map { i -> cum.fold(0.0) { acc, c -> acc + c[min(i, c.size - 1)] } / cum.size }
    }

    fun usualByNow(curve: List<Double>?, days: CycleDays): Double? {
        if (curve.isNullOrEmpty()) return null
        return curve[min(days.passed - 1, curve.size - 1)]
    }

    data class Bar(val kind: Kind, val height: Int)
    enum class Kind { none, spent, heavy, today, future }
    data class Rail(val bars: List<Bar>, val todayAt: Double?)

    /** "Which days were heavy." Null while nothing is spent: a row of identical stubs is noise. */
    fun rail(txs: List<Transaction>, days: CycleDays, today: CalendarDay): Rail? {
        val vals = daily(txs, CycleBounds(days.start, days.end)).map { max(0.0, it) }
        if (vals.none { it > 0 }) return null
        val top = max(vals.max(), 1.0)
        val spent = vals.filter { it > 0 }
        val mean = spent.sum() / spent.size
        val bars = vals.mapIndexed { i, v ->
            val s = days.start.serial + i
            val kind = when {
                s > today.serial -> Kind.future
                s == today.serial -> Kind.today
                v > mean * 1.8 -> Kind.heavy
                v > 0 -> Kind.spent
                else -> Kind.none
            }
            Bar(kind, if (kind == Kind.future) 8 else max(8, roundAway(v / top * 100).toInt()))
        }
        val idx = today.serial - days.start.serial
        val pct = if (idx >= 0 && idx < vals.size) (idx + 0.5) / vals.size * 100 else null
        return Rail(bars, pct?.takeIf { it > 18 && it < 82 })
    }

    enum class Mood { same, fast, slow }
    data class Card(
        val mood: Mood, val now: Double, val usual: Double, val band: Double, val projected: Double,
        val actual: List<Double>, val curve: List<Double>, val top: Double,
    ) { val diff: Double get() = now - usual }

    /** "Is this cycle unusual for me." Null before day 3, without two past cycles, or when usual is nothing yet. */
    fun card(txs: List<Transaction>, days: CycleDays, curve: List<Double>?, currency: String? = null): Card? {
        if (!days.isCurrent || days.passed < 3 || curve.isNullOrEmpty()) return null
        var run = 0.0
        val act = daily(txs, CycleBounds(days.start, days.end)).map { run += it; run }.take(days.passed)
        val now = act.lastOrNull() ?: 0.0
        val usual = curve[min(days.passed - 1, curve.size - 1)]
        if (usual <= 0) return null
        val diff = now - usual
        // a band, not a threshold: "the same" has to have width or the copy flips on a single coffee
        val band = max(FX.threshold(15.0, currency), usual * 0.06)
        val mood = if (abs(diff) < band) Mood.same else if (diff > 0) Mood.fast else Mood.slow
        val proj = now / days.passed * days.total
        val full = (0 until days.total).map { curve[min(it, curve.size - 1)] }
        val top = maxOf(full.lastOrNull() ?: 0.0, proj, now, 1.0) * 1.06
        return Card(mood, now, usual, band, proj, act, full, top)
    }
}

/** The pace card's words: here rather than in the view so the vector test checks them. English until German is ported. */
class PaceCopy(c: Pace.Card, days: CycleDays, currency: String) {
    private fun t(k: String) = L10n.web(k, templates.getValue(k))
    val title: String = t("pace.title.${c.mood.name}")
    val sub: String = if (c.mood == Pace.Mood.same) t("pace.sub.same").replace("{amt}", currency + Money.num(c.band))
        else t(if (c.mood == Pace.Mood.fast) "pace.sub.more" else "pace.sub.less")
            .replace("{amt}", currency + Money.num(abs(c.diff))).replace("{n}", days.passed.toString())
    val projected: String = t("pace.projected").replace("{amt}", Money.text(c.projected, currency))

    companion object {
        val templates = mapOf(
            "pace.title.fast" to "You're spending faster than usual by now.",
            "pace.title.slow" to "You're spending slower than usual by now.",
            "pace.title.same" to "You're spending about as usual by now.",
            "pace.sub.more" to "{amt} more than usual by day {n}.", "pace.sub.less" to "{amt} less than usual by day {n}.",
            "pace.sub.same" to "Within {amt} of what you usually spend.",
            "pace.projected" to "At this rate: {amt}",
        )
    }
}
