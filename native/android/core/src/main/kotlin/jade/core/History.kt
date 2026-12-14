package jade.core

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

object CategoryLabels {
    private val english = mapOf(
        "eating_out" to "Eating out", "groceries" to "Groceries", "subscriptions" to "Subscriptions", "shopping" to "Shopping",
        "travel" to "Travel", "gambling" to "Gambling", "gaming" to "Gaming",
        "other" to "Other", "fixed_costs" to "Fixed costs",
    )
    fun label(key: String, custom: List<CustomCategory> = emptyList()): String {
        // native-only keys, then the standard set agreed 2026-12-14 (D-founder-24), as Categories.label in AskContext.swift
        when (key) {
            "cash" -> return L10n.tr("Cash"); "household" -> return L10n.tr("Household & personal care")
            "housing" -> return L10n.tr("Rent & housing"); "utilities" -> return L10n.tr("Utilities"); "phone_internet" -> return L10n.tr("Phone & internet")
            "insurance" -> return L10n.tr("Insurance"); "debt_repayments" -> return L10n.tr("Loans & debts"); "fun" -> return L10n.tr("Going out & fun")
            "credit_card" -> return L10n.tr("Credit card"); "fitness" -> return L10n.tr("Gym & memberships"); "gifting" -> return L10n.tr("Gifts")
            "bills" -> return L10n.tr("Other bills"); "health" -> return L10n.tr("Health & pharmacy"); "transport" -> return L10n.tr("Transport")
        }
        return english[key]?.let { L10n.web("cat.$key", L10n.tr(it)) } ?: custom.firstOrNull { it.key == key }?.label ?: key
    }
}

/** `chartCats()`: counted, not builtIn: legacy keys (gambling, gaming) on old rows must still show. No fixed-costs block (D-founder-24). */
internal fun chartCategories(db: JadeDB, @Suppress("UNUSED_PARAMETER") b: Budget): List<Pair<String, String>> = buildList {
    Categories.counted.forEach { add(it to CategoryLabels.label(it)) }
    db.customCategories.filter { it.key !in Categories.counted }.forEach { add(it.key to it.label) }
}

/** Newest first, equal dates in store order: `.order('date', desc)` as the web loads it. */
fun loadOrder(tx: List<Transaction>): List<Transaction> =
    tx.withIndex().sortedWith(compareByDescending<IndexedValue<Transaction>> { it.value.date }.thenBy { it.index }).map { it.value }

/** The History tab's numbers. Port of History.swift, checked against history_vectors.json. Offset 0 is the current cycle. */
object History {
    const val CYCLES_SHOWN = 4
    const val SMALLER = "Smaller categories"

    data class Summary(val offset: Int, val bounds: CycleBounds, val days: CycleDays, val spent: Double, val budget: Double, val income: Double)

    fun summary(db: JadeDB, offset: Int, today: CalendarDay): Summary? {
        val p = db.profile ?: return null
        val bounds = CycleBounds.offset(offset, db.cycleRule, today)
        val b = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
        val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
        return Summary(offset, bounds, CycleDays.of(bounds, offset == 0, today), t.spent, b.viewBudget, t.income)
    }

    /** Every row in the window, newest first, excluded rows too: this is what happened, not the spend total. */
    fun transactions(db: JadeDB, offset: Int, today: CalendarDay): List<Transaction> {
        if (db.profile == null) return emptyList()
        val bounds = CycleBounds.offset(offset, db.cycleRule, today)
        return loadOrder(db.transactions).filter { bounds.contains(it.date) }
    }

    /** `key` is null for the merged slice, whose members are `keys`. */
    data class Slice(val key: String?, val keys: List<String>?, val label: String, val total: Double, val usual: Double?)

    sealed interface Note {
        data class More(val amount: Double, val category: String) : Note
        data class Less(val amount: Double, val category: String) : Note
        data object Steady : Note
    }

    /** `shareBase` is the cycle total, unless money back made a category negative: then the sum of the slices drawn, or a −€24 cycle reads "281000%". */
    data class WhereItGoes(val slices: List<Slice>, val total: Double, val usual: Map<String, Double>?, val note: Note?, val shareBase: Double)

    fun whereItGoes(db: JadeDB, offset: Int, today: CalendarDay): WhereItGoes? {
        val p = db.profile ?: return null
        val b = Budget.of(p)
        val bounds = CycleBounds.offset(offset, db.cycleRule, today)
        val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
        val cats = chartCategories(db, b)
        val rows = cats.withIndex().mapNotNull { (i, c) -> (t.byCategory[c.first] ?: 0.0).takeIf { it > 0 }?.let { Triple(i, c, it) } }
            .sortedWith(compareByDescending<Triple<Int, Pair<String, String>, Double>> { it.third }.thenBy { it.first })
        val anyNegative = cats.any { (t.byCategory[it.first] ?: 0.0) < 0 }
        val base = if (anyNegative) rows.sumOf { it.third } else t.spent

        class Raw(val key: String?, val keys: List<String>?, val label: String, val total: Double)
        var raw = rows.map { Raw(it.second.first, null, it.second.second, it.third) }
        val small = raw.filter { it.total < base * 0.03 }
        if (small.size > 1) {
            // merge the tail, never as "Other", which is a real category
            raw = raw.filter { it.total >= base * 0.03 } + Raw(null, small.mapNotNull { it.key }, L10n.tr(SMALLER), cents(small.fold(0.0) { a, s -> a + s.total }))
        }
        val u = usual(db, offset, today)
        val slices = raw.map { s ->
            val keys = s.keys ?: listOfNotNull(s.key)
            Slice(s.key, s.keys, s.label, s.total, if (u == null || keys.isEmpty()) null else keys.fold(0.0) { a, k -> a + (u[k] ?: 0.0) })
        }
        // the pinned annotation: the single biggest move, only if worth a sentence. First of equals wins.
        var top: Triple<Slice, Double, Double>? = null
        for (s in slices) {
            val us = s.usual?.takeIf { it > 0 } ?: continue
            val d = s.total - us
            if (top == null || abs(d) > abs(top.third)) top = Triple(s, us, d)
        }
        val note: Note? = if (top != null && abs(top.third) >= max(FX.threshold(12.0, p.currency), top.second * 0.12)) {
            if (top.third > 0) Note.More(abs(top.third), top.first.label) else Note.Less(abs(top.third), top.first.label)
        } else if (u != null) Note.Steady else null
        return WhereItGoes(slices, t.spent, u, note, base)
    }

    /** For each category, the average of the OTHER complete cycles' running spend at the same day. Null under two cycles or with no spending. */
    fun usual(db: JadeDB, offset: Int, today: CalendarDay): Map<String, Double>? {
        if (db.profile == null) return null
        val ids = listOf(3, 2, 1).filter { it != offset }
        if (ids.size < 2) return null
        val rule = db.cycleRule
        val series = ids.map { catDaily(db.transactions, CycleBounds.offset(it, rule, today)) }
        if (series.all { it.isEmpty() }) return null
        val shown = CycleDays.of(CycleBounds.offset(offset, rule, today), offset == 0, today)
        val day = (if (shown.isCurrent) shown.passed else shown.total) - 1
        val out = linkedMapOf<String, Double>()
        for (s in series) for ((k, a) in s.toSortedMap()) out[k] = (out[k] ?: 0.0) + a[max(0, min(day, a.size - 1))]
        return out.mapValues { it.value / series.size }
    }

    /** Per category, the running total for each day of the cycle. Signed: money back nets out. */
    internal fun catDaily(txs: List<Transaction>, bounds: CycleBounds): Map<String, List<Double>> {
        val n = min(bounds.end.serial - bounds.start.serial + 1, 63)
        if (n <= 0) return emptyMap()
        val daily = mutableMapOf<String, DoubleArray>()
        for (t in txs) {
            if (t.excluded == true || !bounds.contains(t.date)) continue
            val d = CalendarDay.ofIso(t.date) ?: continue
            val i = d.serial - bounds.start.serial
            if (i < 0 || i >= n) continue
            daily.getOrPut(t.category) { DoubleArray(n) }[i] += t.amount
        }
        return daily.mapValues { (_, a) -> var s = 0.0; a.map { s += it; s } }
    }
}
