package jade.core

import java.time.Instant
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put

/** D7: Jade's read of the current cycle, `ask-finly` with `kind: cycle_check`, cached in the ENCRYPTED store: a paragraph about someone's money, and a rationed check. */
object CycleSummary {
    const val KIND = "cycle_check"
    val question get() = L10n.tr("Give me a quick read of my current cycle in at most 80 words: am I on track for my budget, what's driving my spending, and one concrete suggestion for the remaining days. Plain text only.")
    data class Cached(val date: String, val cycleStart: String, val spent: Double, val text: String, val extra: Double = 0.0)
    /** Same day, same cycle, spend within one unit, same counted extra income. */
    fun valid(c: Cached?, today: CalendarDay, cycleStart: String, spent: Double, extra: Double = 0.0) =
        c?.takeIf { it.text.isNotEmpty() && it.date == today.iso && it.cycleStart == cycleStart && Math.abs(it.spent - spent) <= 1 && Math.abs(it.extra - extra) < 0.005 }
    /** This surface is read-only: an action in the reply is dropped, never run. */
    fun clean(raw: String) = AskReply.prose(raw)
}

val JadeDB.cycleSummary: CycleSummary.Cached? get() = rawObject.table("cycle_summary").firstOrNull()?.let { r ->
    val d = r.s("date") ?: return@let null; val c = r.s("cycle_start") ?: return@let null; val t = r.s("text") ?: return@let null
    CycleSummary.Cached(d, c, num(r["spent"]), t, num(r["extra"]))
}
fun JadeDB.settingCycleSummary(c: CycleSummary.Cached) = edit { o -> o["cycle_summary"] = JsonArray(listOf(JsonObject(mapOf("date" to jstr(c.date), "cycle_start" to jstr(c.cycleStart), "spent" to jnum(c.spent), "text" to jstr(c.text), "extra" to jnum(c.extra))))) }

fun checkinQuestion(start: String, end: String) = L10n.tr("My cycle from {0} to {1} just closed. Give me a short, encouraging check-in on it in at most 70 words: how it went versus my budget, my biggest movable cost, how I am doing on debt if I have any, and one concrete thing to try this cycle. Plain text only.", start, end)

fun JadeDB.settingRecapCheckin(text: String, cycle: String) = edit { o ->
    o["recap_checkin"] = JsonArray((o.objs("recap_checkin").filter { it.s("cycle") != cycle } + JsonObject(mapOf("cycle" to jstr(cycle), "text" to jstr(text)))).takeLast(6))
}

/** The onboarding concierge: optional free text and a two-sentence reflection. The call sends this question, this context line, and no history. */
object Concierge {
    val question get() = L10n.tr("In two warm, encouraging sentences, reflect on my situation and reassure me about getting started. Plain text only, no lists, no advice, and no numbers I did not give you.")
    const val TIMEOUT_MS = 9_000L
    private fun fixed0(x: Double) = Math.floor(x + 0.5).toLong().toString()
    fun context(d: Onboarding.Draft, said: String, cur: String): String {
        val s = said.trim()
        return "New user onboarding. Cycle income $cur${fixed0(d.income)}, cycle starts day ${d.cycleDay}, income ${d.stability ?: "steady"}, fixed costs $cur${fixed0(d.fixedTotal)}, goals ${if (d.goals.isEmpty()) "unset" else d.goals.joinToString(", ")}. They said: ${s.ifEmpty { "nothing specific" }}."
    }
    /** Investing outranks saving, then a debt or a shortfall reads as tight. */
    fun fallback(d: Onboarding.Draft, app: String): String = when {
        "investing" in d.goals -> L10n.tr("Growth mode: savings plus a manual investment tracker and watchlist are on. Tracking only, never advice.")
        "saving" in d.goals -> L10n.tr("Saving mode: your balances and a steady-saving projection are on, with a small monthly save target set.")
        "debt" in d.goals || d.gap != "no" -> L10n.tr("Steady first: {0} budgets to what comes in, keeps what you owe in view, and flags what repeats.", app)
        else -> L10n.tr("A simple start: your plan and a subscriptions audit are on. Add more from Settings any time.")
    }
}

/** A4: what the demo's functions answer, so no request leaves the phone. Tables generated from the real `makeDemoSb` vectors into `jade/demo_ai.json`. */
object DemoAI {
    private val t: JsonObject by lazy { Json.parseToJsonElement(DemoAI::class.java.getResourceAsStream("/jade/demo_ai.json")!!.bufferedReader(Charsets.UTF_8).readText()) as JsonObject }
    private val lastPrice = mapOf("VWCE" to 118.4, "AAPL" to 212.5, "VUSA" to 98.55, "NVDA" to 131.2)
    private val months = listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")
    private val statement = listOf(listOf(1, "Billa", 23.90, "out"), listOf(2, "Spar", 41.15, "out"), listOf(3, "ÖBB", 8.90, "out"), listOf(4, "Cafe Central", 12.40, "out"), listOf(6, "Netflix", 12.99, "out"), listOf(8, "Gehalt Arbeitgeber GmbH", 2600.00, "in"))

    internal fun series(seed: String, last: Double, today: CalendarDay): JsonArray {
        var h = -2128831035
        for (c in seed) { h = h xor c.code; h *= 16777619 }
        fun rnd(): Double { h = (h * 1103515245 + 12345) and 0x7fffffff; return h.toDouble() / 0x7fffffff }
        var v = last * (0.85 + rnd() * 0.07)
        val raw = List(90) { v *= 1 + (rnd() - 0.455) * 0.021; v }
        val f = last / raw[89]
        return JsonArray(raw.mapIndexed { i, c -> JsonObject(mapOf("d" to jstr(CalendarDay.ofSerial(today.serial - (89 - i)).iso), "c" to jnum(roundAway(c * f * 100) / 100))) })
    }

    fun answer(name: String, body: JsonElement, today: CalendarDay): JsonElement {
        val b = body as? JsonObject ?: JsonObject(emptyMap())
        val syms = (b["symbols"] as? JsonArray).orEmpty().map { (it as JsonPrimitive).content.uppercase() }
        fun ago(n: Int) = CalendarDay.ofSerial(today.serial - n).iso
        fun pick(table: String) = t[table] as JsonObject
        return when (name) {
            "quotes" -> JsonObject(mapOf("quotes" to JsonObject(syms.mapNotNull { k -> pick("quotes")[k]?.let { k to it } }.toMap())))
            "market" -> when (b.s("op") ?: "history") {
                "fundamentals" -> JsonObject(mapOf("fundamentals" to JsonObject(syms.mapNotNull { k -> pick("fundamentals")[k]?.let { k to it } }.toMap())))
                "news" -> JsonObject(mapOf("news" to JsonObject(syms.associateWith { k -> buildJsonArray { (pick("news")[k] as? JsonArray).orEmpty().forEach { e -> val r = e as JsonArray; add(buildJsonObject { put("title", (r[1] as JsonPrimitive).content); put("date", ago((r[0] as JsonPrimitive).content.toInt())); put("source", "Demo Wire"); put("sentiment", "") }) } } })))
                else -> JsonObject(mapOf("series" to JsonObject(syms.associateWith { series(it, lastPrice[it] ?: 100.0, today) })))
            }
            "stock-read" -> {
                val sym = (b["symbol"] as? JsonPrimitive)?.content?.uppercase() ?: ""
                var mv = pick("moved").s(sym) ?: ""
                val po = b["position"] as? JsonObject
                if (po != null && mv.isNotEmpty()) {
                    val pct = (po["pct"] as? JsonPrimitive)?.doubleOrNull ?: 0.0
                    val m = (po["month"] as? JsonPrimitive)?.content?.split("-")?.getOrNull(1)?.toIntOrNull() ?: 0
                    mv += " Set against your own holding, that leaves you ${if (pct >= 0) "up" else "down"} about ${JSNumber.string(Math.abs(pct))}% since you ${if (po.s("basis") == "bought") "bought in" else "added it in"} ${months.getOrElse(m - 1) { "Invalid Date" }}."
                }
                JsonObject(mapOf("moved" to jstr(mv), "read" to jstr(pick("reads").s(sym) ?: "A quick read of $sym: the figures shown are recent and for information only, not advice. (Demo mode: sign in for a live read.)")))
            }
            "discover" -> JsonObject(mapOf("discover" to t.getValue("discover")))
            "merchant-dict" -> JsonObject(mapOf("mappings" to JsonObject(emptyMap()), "accepted" to JsonPrimitive(0)))
            "entitlement" -> t.getValue("entitlement")
            "suggest-treat" -> t.getValue("treat")
            "analyze-portfolio" -> t.getValue("report")
            "ask-finly" -> t.getValue("ask")
            "parse-statement" -> JsonObject(mapOf("transactions" to JsonArray(statement.map { r -> JsonObject(mapOf("date" to jstr(ago(r[0] as Int)), "merchant" to jstr(r[1] as String), "amount" to jnum(r[2] as Double), "direction" to jstr(r[3] as String))) })))
            "parse-receipt" -> t.getValue("items")
            "bank" -> JsonObject(mapOf("error" to jstr("Banks cannot be connected in the demo. Leave the demo to connect your own.")))
            else -> JsonObject(mapOf("balances" to JsonArray(emptyList())))
        }
    }
}
