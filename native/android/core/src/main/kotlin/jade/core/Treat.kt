package jade.core

import java.text.BreakIterator
import java.time.Instant
import java.time.ZoneId
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

/**
 * D6: a small, specific thing the user demonstrably enjoys, offered only when the cycle is healthy and never when a debt matters more.
 * The phone decides IF; a model picks WHAT from the user's own merchant names: names and categories only, never amounts. Port of Treat in Insights.swift.
 */
object Treat {
    val categories = listOf("eating_out", "groceries", "shopping", "travel", "fitness", "gaming", "gifting")

    /** What a model is given. Nothing else leaves the phone. */
    data class Ask(val surplus: Int, val cap: Double, val merchants: List<Merchant>, val currency: String = "EUR") {
        data class Merchant(val merchant: String, val category: String)
        val body get() = JsonObject(mapOf("surplus" to JsonPrimitive(surplus), "cap" to JsonPrimitive(cap), "currency" to JsonPrimitive(currency), "lang" to JsonPrimitive(L10n.language),
            "recent_merchants" to kotlinx.serialization.json.JsonArray(merchants.map { JsonObject(mapOf("merchant" to JsonPrimitive(it.merchant), "category" to JsonPrimitive(it.category))) })))
    }
    /** A model's answer, after the phone has checked every field. */
    data class Suggestion(val treat: String, val emoji: String, val estPrice: Double, val reason: String, val category: String, val surplus: Int)
    /** A model's answer as it came back: every field may be missing or wrong. */
    data class Raw(val treat: String?, val emoji: String?, val estPrice: Double?, val reason: String?, val category: String?)
    /** Shown: the 7-day cooldown and the 5-day guilt-free window start. `ts` in milliseconds. */
    data class Record(val ts: Double, val cycleStart: String, val category: String, val cap: Double, val tagged: String? = null)

    /** Whether to ask a model at all, and with what. Null is the normal answer. */
    fun ask(db: JadeDB, record: Record?, today: CalendarDay, nowMs: Double): Ask? {
        val p = db.profile ?: return null
        val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val budget = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
        val d = CycleDays.of(bounds, true, today)
        if (d.passed < 8) return null   // a week in, or it is noise
        val spent = Cycle.totals(db.transactions, db.incomes, bounds, budget, db.categoryKeys).spent
        val fixAdj = if (budget.chartsIncludeFixed) budget.fixed else 0.0
        val surplus = Insights.jsRound((budget.viewBudget - fixAdj) * d.passed / d.total - (spent - fixAdj)).toInt()
        if (surplus < FX.threshold(15.0, p.currency)) return null
        if ((spent - fixAdj) / d.passed * d.total + fixAdj > budget.viewBudget) return null
        // debt first, always: a debt the user is OWED is not one
        if (db.debts.any { !it.isOwed && it.balance > 0 && it.balance > 3.0 * surplus }) return null
        if (record != null && (nowMs - record.ts < 7 * 864e5 || record.cycleStart == bounds.start.iso)) return null
        val cap = min(FX.threshold(10.0, p.currency), roundAway(surplus * 0.10 * 100) / 100)
        if (cap < FX.threshold(1.0, p.currency)) return null
        val seen = hashSetOf<String>(); val rm = arrayListOf<Ask.Merchant>()
        for (t in loadOrder(db.transactions)) {
            if (t.excluded == true || t.category !in categories) continue
            val m = t.merchant.trim()
            if (m.isEmpty() || !seen.add(m.lowercase())) continue
            rm.add(Ask.Merchant(graphemes(m, Int.MAX_VALUE, count = 60), t.category))
            if (rm.size >= 15) break
        }
        return if (rm.isEmpty()) null else Ask(surplus, cap, rm, (p.currency ?: "EUR").take(3))
    }

    /** Never trust a model's shapes or ranges. */
    fun clean(raw: Raw, ask: Ask): Suggestion? {
        val treat = raw.treat?.takeIf { it.isNotEmpty() } ?: return null
        val e = raw.emoji ?: ""
        val words = (raw.reason ?: "").split(Regex("\\s+")).take(12).joinToString(" ")
        val price = raw.estPrice?.takeIf { it > 0 } ?: ask.cap
        return Suggestion(graphemes(treat, 60), if (e.isNotEmpty() && pictographic(e.codePointAt(0))) graphemes(e, 4) else "🎁",
            min(ask.cap, max(FX.threshold(0.5, ask.currency), price)), graphemes(words, 90),
            raw.category?.takeIf { it in categories } ?: "eating_out", ask.surplus)
    }

    /** The `suggest-treat` reply. `{"treat": null}` is a valid "nothing". */
    fun parse(data: String, ask: Ask): Suggestion? {
        val tr = (try { Json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null })?.get("treat") as? JsonObject ?: return null
        fun str(k: String) = (tr[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
        val t = tr["treat"]?.takeIf { it !is JsonNull }?.let { (it as? JsonPrimitive)?.content ?: it.toString() }
        return clean(Raw(t, str("emoji"), (tr["est_price"] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull, str("reason"), str("category")), ask)
    }

    /** The guilt-free tag: within five days of a shown treat, ONE matching row (same category, at most 1.5× the cap), the earliest, and never a second. */
    fun absolution(r: Record?, transactions: List<Transaction>, zone: ZoneId = ZoneId.systemDefault()): String? {
        if (r == null || r.tagged != null || r.category.isEmpty()) return null
        fun day(ms: Double) = Instant.ofEpochMilli(ms.toLong()).atZone(zone).toLocalDate().let { CalendarDay(it.year, it.monthValue, it.dayOfMonth).iso }
        val from = day(r.ts); val until = day(r.ts + 5 * 864e5)
        val cap = if (r.cap > 0) r.cap else 10.0
        // amount > 0: native stores money back negative, and a refund is not a treat
        return loadOrder(transactions).filter { it.excluded != true && it.treatOk != true && it.amount > 0 && it.category == r.category && it.date >= from && it.date <= until && it.amount <= cap * 1.5 }
            .minByOrNull { it.date }?.id   // the first of equals, as the web
    }

    /** At most `units` UTF-16 units and `count` user-perceived characters, never splitting one. */
    private fun graphemes(s: String, units: Int, count: Int = Int.MAX_VALUE): String {
        val it = BreakIterator.getCharacterInstance(); it.setText(s)
        var end = 0; var n = 0
        while (n < count) { val nx = it.next(); if (nx == BreakIterator.DONE || nx > units) break; end = nx; n++ }
        return s.substring(0, end)
    }

    /** Unicode's Extended_Pictographic. Spelled out: Android's regex and `Character` cannot be relied on below API 34. */
    private val pictographicRanges = intArrayOf(0xA9,0xA9, 0xAE,0xAE, 0x203C,0x203C, 0x2049,0x2049, 0x2122,0x2122, 0x2139,0x2139, 0x2194,0x2199, 0x21A9,0x21AA, 0x231A,0x231B, 0x2328,0x2328, 0x2388,0x2388, 0x23CF,0x23CF, 0x23E9,0x23F3, 0x23F8,0x23FA, 0x24C2,0x24C2, 0x25AA,0x25AB, 0x25B6,0x25B6, 0x25C0,0x25C0, 0x25FB,0x25FE, 0x2600,0x2605, 0x2607,0x2612, 0x2614,0x2685, 0x2690,0x2705, 0x2708,0x2712, 0x2714,0x2714, 0x2716,0x2716, 0x271D,0x271D, 0x2721,0x2721, 0x2728,0x2728, 0x2733,0x2734, 0x2744,0x2744, 0x2747,0x2747, 0x274C,0x274C, 0x274E,0x274E, 0x2753,0x2755, 0x2757,0x2757, 0x2763,0x2767, 0x2795,0x2797, 0x27A1,0x27A1, 0x27B0,0x27B0, 0x27BF,0x27BF, 0x2934,0x2935, 0x2B05,0x2B07, 0x2B1B,0x2B1C, 0x2B50,0x2B50, 0x2B55,0x2B55, 0x3030,0x3030, 0x303D,0x303D, 0x3297,0x3297, 0x3299,0x3299, 0x1F000,0x1F0FF, 0x1F10D,0x1F10F, 0x1F12F,0x1F12F, 0x1F16C,0x1F171, 0x1F17E,0x1F17F, 0x1F18E,0x1F18E, 0x1F191,0x1F19A, 0x1F1AD,0x1F1E5, 0x1F201,0x1F20F, 0x1F21A,0x1F21A, 0x1F22F,0x1F22F, 0x1F232,0x1F23A, 0x1F23C,0x1F23F, 0x1F249,0x1F3FA, 0x1F400,0x1F53D, 0x1F546,0x1F64F, 0x1F680,0x1F6FF, 0x1F774,0x1F77F, 0x1F7D5,0x1F7FF, 0x1F80C,0x1F80F, 0x1F848,0x1F84F, 0x1F85A,0x1F85F, 0x1F888,0x1F88F, 0x1F8AE,0x1F8FF, 0x1F90C,0x1F93A, 0x1F93C,0x1F945, 0x1F947,0x1FAFF, 0x1FC00,0x1FFFD)
    private fun pictographic(c: Int): Boolean { var i = 0; while (i < pictographicRanges.size) { if (c >= pictographicRanges[i] && c <= pictographicRanges[i + 1]) return true; i += 2 }; return false }
}

/** Marks one row guilt-free, leaving every other field as stored. */
fun JadeDB.settingTreatOK(id: String) = edit { o -> o.editRows("transactions") { r -> if ((r["id"] as? JsonPrimitive)?.content == id) r["treat_ok"] = JsonPrimitive(true) } }
