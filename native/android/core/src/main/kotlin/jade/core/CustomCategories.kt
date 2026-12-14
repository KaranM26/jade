package jade.core

import java.text.BreakIterator
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.math.pow
import kotlin.math.sqrt
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** C7: the user's own categories. Port of CustomCategories.swift. A label is the user's own words; a key is minted once and never changes, so a rename moves nothing. */
object CustomCategories {
    val palette = listOf("#01785B", "#C5953B", "#9862A4", "#749742", "#3275B4", "#BB6546", "#35AFC9", "#C66B89")
    const val FALLBACK_COLOR = "#8A917D"
    private val builtInColors = mapOf("eating_out" to "#BB6546", "groceries" to "#749742", "subscriptions" to "#9862A4", "shopping" to "#C66B89",
        "travel" to "#01785B", "fitness" to "#3275B4", "gambling" to "#C5953B", "gaming" to "#35AFC9", "gifting" to "#8F5F7E", "other" to "#8494A8")

    /** The order colours are measured in: the web's CATS first (the vectors pin it), then native's own keys. */
    private val colorOrder: List<String> = run {
        val web = listOf("eating_out", "groceries", "subscriptions", "shopping", "travel", "fitness", "gambling", "gaming", "gifting", "other")
        web + Categories.counted.filter { it !in web }
    }

    /** `colDist`: enough to keep two slices from reading as one wedge. */
    fun distance(a: String, b: String): Double {
        fun rgb(h: String): Triple<Double, Double, Double> { val v = h.drop(1).toIntOrNull(16) ?: 0; return Triple((v shr 16 and 255).toDouble(), (v shr 8 and 255).toDouble(), (v and 255).toDouble()) }
        val (r1, g1, b1) = rgb(a); val (r2, g2, b2) = rgb(b); val rm = (r1 + r2) / 2
        return sqrt((2 + rm / 256) * (r1 - r2).pow(2) + 4 * (g1 - g2).pow(2) + (2 + (255 - rm) / 256) * (b1 - b2).pow(2))
    }
    private val hex = Regex("^#[0-9A-F]{6}$")
    private fun isHex(s: String) = hex.containsMatchIn(s)

    private fun used(db: JadeDB, cats: List<CustomCategory>, skipKey: String?): List<String> {
        val live = db.transactions.map { it.category }.toSet(); val custom = db.customCategories.map { it.key }.toSet()
        return (colorOrder.map { it to (builtInColors[it] ?: "") } + cats.map { it.key to (it.color ?: FALLBACK_COLOR) })
            .filter { it.first != skipKey && (it.first in custom || it.first in live) }.map { it.second.uppercase() }.filter(::isHex)
    }
    /** `liveCatColors`: every custom category, plus the built-ins that carry spend. */
    fun liveColors(db: JadeDB, skipKey: String? = null) = used(db, db.customCategories, skipKey)
    fun nextColor(db: JadeDB, skipKey: String? = null) = nextColor(liveColors(db, skipKey))
    /** `nextCatColor`: the slot furthest from everything already on screen. */
    private fun nextColor(used: List<String>): String {
        if (used.isEmpty()) return palette[0]
        var best = palette[0]; var bestD = -1.0
        for (c in palette) { val d = used.minOf { distance(c, it) }; if (d > bestD) { bestD = d; best = c } }
        return best
    }

    /** `newCatKey`: never a built-in's (that would shadow its translated label), never another custom one's. */
    fun newKey(label: String, taken: List<String>, random: () -> String = ::randomSuffix): String {
        var base = label.lowercase().trim().replace(Regex("[^a-z0-9]+"), "_").replace(Regex("^_+|_+$"), "")
        if (base.isEmpty()) base = "cat_" + random()
        if (base !in taken) return base
        var i = 2
        while ("${base}_$i" in taken) i += 1
        return "${base}_$i"
    }
    private fun randomSuffix() = (1..4).map { "abcdefghijklmnopqrstuvwxyz0123456789".random() }.joinToString("")

    /** `dedupeCatColors`: the FIRST category to claim a colour keeps it; only later duplicates move. */
    fun dedupe(db: JadeDB): List<Pair<String, String>> {
        val custom = db.customCategories.map { it.key }.toSet()
        val seen = colorOrder.filter { k -> k !in custom && db.transactions.any { it.category == k } }.mapNotNull { builtInColors[it]?.uppercase() }.toMutableSet()
        val cats = db.customCategories.toMutableList(); val moves = mutableListOf<Pair<String, String>>()
        for (i in cats.indices) {
            val col = (cats[i].color ?: "").uppercase()
            if (isHex(col) && col !in seen) { seen.add(col); continue }
            // as the web: measured with this category skipped, and earlier moves already applied
            val next = nextColor(used(db, cats, cats[i].key))
            cats[i] = cats[i].copy(color = next); seen.add(next.uppercase()); moves.add(cats[i].key to next)
        }
        return moves
    }

    private fun graphemes(s: String, n: Int): String {
        val b = BreakIterator.getCharacterInstance(java.util.Locale.ROOT); b.setText(s)
        var end = 0
        repeat(n) { val e = b.next(); if (e == BreakIterator.DONE) return s; end = e }
        return s.substring(0, end)
    }

    /** The form's fields, cleaned as `saveCategory` cleans them. */
    data class Draft(val label: String, val emoji: String, val color: String, val keywords: List<String>) {
        companion object {
            /** Null when there is no name. */
            fun of(label: String, emoji: String, color: String, keywords: String): Draft? {
                val l = label.trim(); if (l.isEmpty()) return null
                val e = emoji.trim()
                return Draft(graphemes(l, 40), if (e.isEmpty()) "🏷️" else graphemes(e, 1), if (isHex(color.uppercase())) color else FALLBACK_COLOR,
                    keywords.split(",").map { it.trim().lowercase() }.filter { it.isNotEmpty() }.take(20))
            }
        }
    }
}

private fun strings(l: List<String>) = buildJsonArray { l.forEach { add(JsonPrimitive(it)) } }

fun JadeDB.addingCategory(d: CustomCategories.Draft, now: Instant = Instant.now()): Pair<JadeDB, String> {
    val key = CustomCategories.newKey(d.label, categoryKeys)
    val db = edit { o ->
        val uid = (o.objs("profiles").firstOrNull())?.get("user_id")
        o["custom_categories"] = JsonArray((o["custom_categories"] as? JsonArray).orEmpty() + buildJsonObject {
            put("id", UUID.randomUUID().toString().lowercase()); put("key", key); put("label", d.label); put("emoji", d.emoji); put("color", d.color)
            put("keywords", strings(d.keywords)); put("created_at", DateTimeFormatter.ISO_INSTANT.format(now.truncatedTo(ChronoUnit.SECONDS)))
            if (uid != null) put("user_id", uid)
        })
    }
    return db to key
}

/** By KEY: the key never changes, so nothing else moves. */
fun JadeDB.updatingCategory(key: String, d: CustomCategories.Draft) = edit { o ->
    o.editRows("custom_categories") { r -> if (r.str("key") == key) { r["label"] = jstr(d.label); r["emoji"] = jstr(d.emoji); r["color"] = jstr(d.color); r["keywords"] = strings(d.keywords) } }
}

/** Its transactions move to "other", and every merchant rule pointing at it goes too, or the next import would file those under a key that no longer exists. */
fun JadeDB.deletingCategory(key: String): JadeDB {
    if (key in Categories.builtIn) return this
    return edit { o ->
        o["custom_categories"] = JsonArray((o["custom_categories"] as? JsonArray).orEmpty().filter { (it as? JsonObject)?.s("key") != key })
        o.editRows("transactions") { r -> if (r.str("category") == key) r["category"] = jstr("other") }
        // a split receipt's lines too: moving one later re-plans from its category (X7, 2026-11-24)
        if (o["receipt_lines"] != null) o.editRows("receipt_lines") { r -> if (r.str("category") == key) r["category"] = jstr("other") }
        o.editProfile { p -> (p["merchant_rules"] as? JsonObject)?.let { rules -> p["merchant_rules"] = JsonObject(rules.filterValues { (it as? JsonPrimitive)?.takeIf { x -> x.isString }?.content != key }) } }
    }
}

fun JadeDB.dedupingCategoryColors(): JadeDB {
    val moves = CustomCategories.dedupe(this).reversed().toMap()
    if (moves.isEmpty()) return this
    return edit { o -> o.editRows("custom_categories") { r -> r.str("key")?.let(moves::get)?.let { r["color"] = jstr(it) } } }
}
