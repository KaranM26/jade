package jade.core

import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Flow 06: cycle close and recap. Port of Recap.swift. THE STREAK NEVER LEAVES THE DEVICE. */
@Serializable
data class CycleRecord(
    val start: String, val end: String, val budget: Double, val actual: Double,
    /** "under" | "over": written once at close, so late data cannot rewrite a verdict. */
    val verdict: String, val top: List<Top>,
    @SerialName("closed_at") val closedAt: String? = null,
) {
    @Serializable data class Top(val category: String, val amount: Double)
    val isUnder: Boolean get() = verdict == "under"
}

data class Streak(val current: Int, val best: Int, val total: Int)

data class RecapCard(val kind: Kind, val label: String, val big: String, val tone: Tone, val line: String, val sub: String) {
    enum class Kind { verdict, shape, surprise, streak, mood }
    enum class Tone { pop, bad, neutral, info }
}

data class Harvest(val coins: Int, val line: String)
data class Mood(val value: Int, val face: String, private val english: String) { val name: String get() = L10n.tr(english) }

@Serializable
data class MoodEntry(val cycle: String, val mood: Int, val at: String)

object Recap {
    /** `RECAP_MIN_TX`: a verdict on three transactions is not a verdict. */
    const val MIN_TRANSACTIONS = 4

    /** A sentence with slots: iOS's catalog German, with `{0}`, `{1}` for its `%@`. */
    private fun tr(english: String, vararg args: Any) = args.foldIndexed(L10n.tr(english)) { i, s, a -> s.replace("{$i}", a.toString()) }

    /** `closeCycle`: the record for one ended cycle, or null when it is too thin to judge. */
    fun close(bounds: CycleBounds, transactions: List<Transaction>, income: List<IncomeEntry>, budget: Budget, categoryKeys: List<String>, now: Instant): CycleRecord? {
        val rows = transactions.filter { it.excluded != true && bounds.contains(it.date) }
        if (rows.size < MIN_TRANSACTIONS) return null
        val actual = Cycle.totals(transactions, income, bounds, budget, categoryKeys).spent
        val view = budget.viewBudget
        val byCat = linkedMapOf<String, Double>()
        for (t in rows) { val k = t.category.ifEmpty { "other" }; byCat[k] = (byCat[k] ?: 0.0) + t.amount }   // signed: a refund reduces its category
        // sortedByDescending is stable: ties keep first-seen order, as the JS sort does
        val top = byCat.entries.sortedByDescending { it.value }.take(3).map { CycleRecord.Top(it.key, it.value) }
        return CycleRecord(bounds.start.iso, bounds.end.iso, cents(view), cents(actual), if (cents(actual) <= cents(view)) "under" else "over", top,   // in cents (X9)
            DateTimeFormatter.ISO_INSTANT.format(now.truncatedTo(ChronoUnit.SECONDS)))
    }

    /** `streak`: the run in progress and the best ever: the best survives a reset. */
    fun streak(history: List<CycleRecord>): Streak {
        var cur = 0; var best = 0
        for (r in history.sortedBy { it.start }) if (r.isUnder) { cur += 1; best = max(best, cur) } else cur = 0
        return Streak(cur, best, history.size)
    }

    /** `pendingRecap`: the most recent closed cycle not yet shown. Three cycles late is ONE recap. */
    fun pending(history: List<CycleRecord>, seen: String?): CycleRecord? = history.maxByOrNull { it.start }?.takeIf { it.start != seen }

    /** `recapCards`: verdict, shape, surprise (only when there is one), streak, mood. */
    fun cards(row: CycleRecord, history: List<CycleRecord>, transactions: List<Transaction>, currency: String, appName: String,
              label: (String) -> String = { CategoryLabels.label(it) }): List<RecapCard> {
        val cards = mutableListOf<RecapCard>()
        val amt = currency + Money.num(abs(row.actual - row.budget), 0)
        cards.add(RecapCard(RecapCard.Kind.verdict, tr("The verdict"), amt, if (row.isUnder) RecapCard.Tone.pop else RecapCard.Tone.bad,
            if (row.isUnder) tr("You closed {0} under.", amt) else tr("You closed {0} over.", amt), ""))

        row.top.firstOrNull()?.let { first ->
            val names = row.top.map { label(it.category) }
            val line = when (names.size) {
                1 -> tr("Your biggest was {0}.", names[0])
                2 -> tr("Your two biggest were {0} and {1}.", names[0], names[1])
                else -> tr("Your three biggest were {0}, {1} and {2}.", names[0], names[1], names[2])
            }
            var moved = ""
            val sorted = history.sortedBy { it.start }
            val i = sorted.indexOfFirst { it.start == row.start }
            if (i > 0) {
                val before = sorted[i - 1]
                var bestK: String? = null; var bestD = 0.0
                for (e in row.top) {
                    val d = e.amount - (before.top.firstOrNull { it.category == e.category }?.amount ?: 0.0)
                    if (abs(d) > abs(bestD)) { bestD = d; bestK = e.category }
                }
                bestK?.let { k ->
                    val by = currency + Money.num(abs(bestD), 0)
                    moved = if (bestD > 0) tr("{0} moved most — {1} up on last cycle.", label(k), by) else tr("{0} moved most — {1} down on last cycle.", label(k), by)
                }
            }
            cards.add(RecapCard(RecapCard.Kind.shape, tr("Where it went"), label(first.category), RecapCard.Tone.neutral, line, moved))
        }

        // three honest cards beat four padded ones: no repeat merchant, no card
        class Group(val label: String) { var n = 0; var total = 0.0 }
        val groups = linkedMapOf<String, Group>(); val visited = mutableSetOf<String>()
        for (t in transactions) {
            if (t.excluded == true || t.amount <= 0 || t.date < row.start || t.date > row.end) continue
            val clean = Classifier.cleanMerchant(t.merchant)
            // Swift's .whitespaces: spaces and tabs, not newlines
            val k = clean.ifEmpty { t.merchant.trim { it == '\t' || Character.getType(it) == Character.SPACE_SEPARATOR.toInt() } }
            if (k.isEmpty()) continue
            val g = groups.getOrPut(k) { Group(t.merchant) }
            if (visited.add(k + "|" + Purchases.visitKey(t))) g.n += 1   // Flow 12: a split receipt is one visit
            g.total += abs(t.amount)
        }
        groups.values.filter { it.n >= 6 }.sortedByDescending { it.total }.firstOrNull()?.let { g ->
            cards.add(RecapCard(RecapCard.Kind.surprise, tr("Worth a look"), "${g.n}×", RecapCard.Tone.info,
                tr("{0} charged you {1} times — {2} in total.", g.label, g.n, currency + Money.num(g.total, 0)), ""))
        }

        val st = streak(history)
        val line = when {
            st.total <= 1 -> tr("Cycle one. {0} will keep count from here.", appName)
            !row.isUnder -> if (st.best == 1) tr("New start. Your best is one cycle.") else tr("New start. Your best is {0} cycles.", st.best)
            st.current == 1 -> tr("One cycle within budget.")
            else -> tr("{0} cycles in a row within budget.", st.current)
        }
        // Research §4 (2026-11-25): one word, "streak"; a reset already names the best, so no second line
        cards.add(RecapCard(RecapCard.Kind.streak, tr("Your streak"), st.current.toString(),
            if (row.isUnder && st.current > 1) RecapCard.Tone.pop else RecapCard.Tone.neutral, line, if (row.isUnder && st.best > 1) tr("Best run: {0}.", st.best) else ""))
        cards.add(RecapCard(RecapCard.Kind.mood, tr("And you?"), "", RecapCard.Tone.info, tr("How do you feel about how this cycle went?"), ""))
        return cards
    }

    /** D8, on the streak card. Visual only: NO money moves and the tree does not change, so the line says only the amount. One coin per €50 under, 1 to 5; under a whole unit of currency there is nothing to harvest. */
    fun harvest(row: CycleRecord, currency: String, code: String? = null): Harvest? {
        val diff = row.budget - row.actual
        if (!row.isUnder || diff < 1) return null
        return Harvest(min(5, max(1, ceil(diff / FX.threshold(50.0, code)).toInt())), tr("{0} under budget.", currency + Money.num(diff, 0)))
    }

    /** The five faces of the reflection, with their spoken names. */
    val moods = listOf(Mood(1, "😖", "Rough"), Mood(2, "😕", "Not great"), Mood(3, "😐", "Okay"), Mood(4, "🙂", "Good"), Mood(5, "😄", "Really good"))
}

val JadeDB.cycleHistory: List<CycleRecord> get() = JadeDB.rows(plaintext, "cycle_history", CycleRecord.serializer()).sortedBy { it.start }
val JadeDB.moodLog: List<MoodEntry> get() = JadeDB.rows(plaintext, "mood_log", MoodEntry.serializer())

/**
 * Boot's close: the past three cycles, oldest first, each written once (keyed on start) and never recomputed. Unchanged when nothing new closed.
 * Recorded already = a record starting within 6 days: learning the salary day moves a start by at most 5, and must never write a second record for one cycle.
 */
fun JadeDB.closingPastCycles(today: CalendarDay, now: Instant = Instant.now()): JadeDB {
    if (profile == null) return this
    val have = cycleHistory.mapNotNull { CalendarDay.ofIso(it.start)?.serial }
    val rule = cycleRule
    val rows = listOf(3, 2, 1).map { CycleBounds.offset(it, rule, today) }
        .filter { c -> have.none { abs(it - c.start.serial) <= 6 } }
        .mapNotNull { Recap.close(it, transactions, incomes, budgetFor(it)!!, categoryKeys, now) }
    if (rows.isEmpty()) return this
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        o["cycle_history"] = JsonArray((o["cycle_history"] as? JsonArray).orEmpty() + rows.map { JadeDB.json.encodeToJsonElement(CycleRecord.serializer(), it) })
    })
}

/** `saveMood`: one answer per cycle (a second tap corrects it), the last 24 kept. In the encrypted store. */
fun JadeDB.savingMood(mood: Int, cycle: String, today: CalendarDay): JadeDB {
    val log = moodLog.filter { it.cycle != cycle } + MoodEntry(cycle, mood, today.iso)
    return JadeDB.of(StoreWrite.apply(plaintext) { o -> o["mood_log"] = JsonArray(log.takeLast(24).map { JadeDB.json.encodeToJsonElement(MoodEntry.serializer(), it) }) })
}

/** D8's prose per closed cycle, as a backup from iOS carries it. Writing it arrives with Ask (needs sign-in). */
fun JadeDB.recapCheckin(cycle: String): String? =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("recap_checkin") as? JsonArray).orEmpty()
        .firstOrNull { ((it as? JsonObject)?.get("cycle") as? JsonPrimitive)?.contentOrNull == cycle }
        ?.let { ((it as JsonObject)["text"] as? JsonPrimitive)?.contentOrNull }
