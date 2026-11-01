package jade.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import java.util.UUID
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.put

/** Extra income counted in this cycle: conservative by default, the verdict ignores it unless the user adds some. Port of ExtraPay.swift. */
data class CycleExtra(val id: String, val start: String, val amount: Double, val status: String) {
    val isAdded: Boolean get() = status == "added"
}

object ExtraPay {
    const val MATCH_DAYS = 6

    fun received(income: List<IncomeEntry>, bounds: CycleBounds): Double =
        income.filter { it.excluded != true && (it.kind == null || it.kind == "income") && bounds.contains(it.date) }.fold(0.0) { a, e -> a + e.amount }

    fun extra(income: List<IncomeEntry>, bounds: CycleBounds, p: Profile) = max(0.0, received(income, bounds) - p.income)

    fun offered(extra: Double, p: Profile) = p.income > 0 && extra >= max(0.25 * p.income, FX.threshold(100.0, p.currency))

    fun match(rows: List<CycleExtra>, bounds: CycleBounds): CycleExtra? = rows
        .filter { r -> CalendarDay.ofIso(r.start)?.let { abs(it.serial - bounds.start.serial) <= MATCH_DAYS } ?: false }
        .minByOrNull { abs(CalendarDay.ofIso(it.start)!!.serial - bounds.start.serial) }

    fun budget(rows: List<CycleExtra>, income: List<IncomeEntry>, bounds: CycleBounds, p: Profile): Double {
        val r = match(rows, bounds)?.takeIf { it.isAdded } ?: return 0.0
        return max(0.0, min(r.amount, extra(income, bounds, p)))
    }

    sealed interface Card {
        data class Offer(val extra: Int) : Card
        data class Added(val amount: Double, val extra: Int) : Card
    }

    fun card(rows: List<CycleExtra>, income: List<IncomeEntry>, bounds: CycleBounds, p: Profile): Card? {
        val x = extra(income, bounds, p)
        val r = match(rows, bounds)
        if (r != null && r.isAdded) {
            val amt = budget(rows, income, bounds, p)
            return if (amt > 0) Card.Added(amt, floor(x).toInt()) else null
        }
        return if (r == null && offered(x, p)) Card.Offer(floor(x).toInt()) else null
    }
}

val JadeDB.cycleExtras: List<CycleExtra> get() =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("cycle_extras") as? JsonArray).orEmpty().mapNotNull { e ->
        val r = e as? JsonObject ?: return@mapNotNull null
        fun s(k: String) = (r[k] as? JsonPrimitive)?.contentOrNull
        val id = s("id") ?: return@mapNotNull null
        val start = s("start") ?: return@mapNotNull null
        val st = s("status")?.takeIf { it == "added" || it == "kept" } ?: return@mapNotNull null
        CycleExtra(id, start, max(0.0, s("amount")?.toDoubleOrNull() ?: 0.0), st)
    }

fun JadeDB.extraBudget(bounds: CycleBounds): Double = profile?.let { ExtraPay.budget(cycleExtras, incomes, bounds, it) } ?: 0.0

fun JadeDB.budgetFor(bounds: CycleBounds): Budget? = profile?.let { Budget.of(it).withExtra(extraBudget(bounds)).sharing(bounds) }

/** Writes the one row for the cycle, replacing any matched row. "kept" is always 0. */
fun JadeDB.settingCycleExtra(bounds: CycleBounds, amount: Double, status: String): JadeDB {
    val st = if (status == "added") "added" else "kept"
    val gone = ExtraPay.match(cycleExtras, bounds)?.id
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        val rows = (o["cycle_extras"] as? JsonArray).orEmpty().filter { ((it as? JsonObject)?.get("id") as? JsonPrimitive)?.contentOrNull != gone }
        o["cycle_extras"] = JsonArray(rows + buildJsonObject {
            put("id", UUID.randomUUID().toString()); put("start", bounds.start.iso)
            put("amount", if (st == "added") max(0.0, amount) else 0.0); put("status", st)
        })
    })
}

/** Undo: back to the offer. */
fun JadeDB.removingCycleExtra(bounds: CycleBounds): JadeDB {
    val gone = ExtraPay.match(cycleExtras, bounds)?.id
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        o["cycle_extras"] = JsonArray((o["cycle_extras"] as? JsonArray).orEmpty().filter { ((it as? JsonObject)?.get("id") as? JsonPrimitive)?.contentOrNull != gone })
    })
}
