package jade.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull

/** D4: which cards show and in what order. Unknown keys dropped, missing ones appended: whatever was saved, every card appears once. Port of CardLayout in Pace.swift. */
data class CardLayout(val all: List<String>, val order: List<String>, val off: List<String>) {
    val visible: List<String> get() = order.filter { it !in off }
    fun isOn(k: String) = k !in off
    fun toggled(k: String) = copy(off = if (k in off) off - k else off + k)
    fun moved(i: Int, dir: Int): CardLayout {
        val j = i + dir
        if (i !in order.indices || j !in order.indices) return this
        return copy(order = order.toMutableList().also { val x = it[i]; it[i] = it[j]; it[j] = x })
    }
    fun json(): String = buildJsonObject { put("order", JsonArray(order.map(::JsonPrimitive))); put("off", JsonArray(off.map(::JsonPrimitive))) }.toString()

    companion object {
        val overview = listOf("pace", "recent", "insights", "summary", "spending", "ledger")
        val history = listOf("overTime", "incomeVsSpending", "compare", "cycle", "whereItGoes", "byMerchant", "transactions")
        fun of(all: List<String>, order: List<String> = emptyList(), off: List<String> = emptyList()): CardLayout {
            val saved = order.filter { it in all }.distinct()
            return CardLayout(all, saved + all.filter { it !in saved }, all.filter { it in off })
        }
        /** Tolerant of anything on disk: a key from another build is skipped, not fatal. */
        fun of(all: List<String>, json: String?): CardLayout {
            val o = try { json?.let { Json.parseToJsonElement(it) as? JsonObject } } catch (_: Exception) { null }
            fun list(k: String) = (o?.get(k) as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.contentOrNull }
            return of(all, list("order"), list("off"))
        }
        private val labels = mapOf("pace" to "Spending pace", "recent" to "Recent transactions", "insights" to "Insights", "summary" to "Cycle summary", "spending" to "Where it goes", "ledger" to "Income and fixed costs",
            "overTime" to "Spending over time", "incomeVsSpending" to "Income vs spending", "compare" to "Compare categories", "cycle" to "This cycle", "whereItGoes" to "Where it goes", "byMerchant" to "By merchant", "transactions" to "Transactions")
        fun label(k: String) = L10n.tr(labels[k] ?: k)
    }
}
