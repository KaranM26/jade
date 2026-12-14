package jade.core

import java.time.Instant
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.addJsonObject

/**
 * C2: the community merchant dictionary, through `merchant-dict`, which re-filters everything and publishes a name only once K devices agree. Port of Crowd.swift.
 * Stricter than iOS on purpose: both calls REQUIRE the name tagger, and a key it reads a person in never leaves. iOS sends lookups untagged; Android has no always-there name tagger, so the same promise needs the model.
 */
object Crowd {
    const val POSITIVE_TTL = 30 * 86_400.0
    const val NEGATIVE_TTL = 7 * 86_400.0

    fun lookup(keys: List<String>, db: JadeDB, client: CloudClient, tagger: (String) -> List<IntRange>, now: Instant = Instant.now()): JadeDB {
        val ask = db.crowdStale(keys, now).filter { tagger(it).isEmpty() }
        if (ask.isEmpty()) return db
        val data = client.invoke("merchant-dict", buildJsonObject { put("op", "lookup"); putJsonArray("keys") { ask.forEach { add(JsonPrimitive(it)) } } })
        val m = (try { JadeDB.json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null })?.get("mappings") as? JsonObject ?: return db
        return db.storingCrowd(m.mapNotNull { (k, v) -> (v as? JsonPrimitive)?.takeIf { it.isString }?.let { k to it.content } }.toMap(), ask, now)
    }

    /** Fire and forget; nothing waits on it and nothing fails with it. */
    fun contribute(items: List<Pair<String, String>>, db: JadeDB, client: CloudClient, tagger: (String) -> List<IntRange>) {
        val rows = db.contributable(items).filter { tagger(it.first).isEmpty() }
        if (rows.isEmpty()) return
        try {
            client.invoke("merchant-dict", buildJsonObject { put("op", "contribute"); putJsonArray("items") { rows.take(100).forEach { (k, c) -> addJsonObject { put("key", k); put("category", c) } } } })
        } catch (_: Exception) { }
    }
}

/** Worth asking about: 3+ characters, unknown or past their TTL, at most 300. */
fun JadeDB.crowdStale(keys: List<String>, now: Instant = Instant.now()): List<String> {
    val cache = crowdEntries; val t = now.toEpochMilli() / 1000.0; val seen = hashSetOf<String>()
    return keys.filter { k ->
        if (k.length < 3 || !seen.add(k)) return@filter false
        val e = cache[k] ?: return@filter true
        t - e.t > (if (e.c != null) Crowd.POSITIVE_TTL else Crowd.NEGATIVE_TTL)
    }.take(300)
}

fun JadeDB.storingCrowd(mappings: Map<String, String>, asked: List<String>, now: Instant = Instant.now()): JadeDB {
    val cache = crowdEntries.toMutableMap(); val t = now.toEpochMilli() / 1000.0
    for (k in asked) cache[k] = CrowdEntry(k, mappings[k], t)
    return edit { o -> o["crowd_cache"] = JsonArray(cache.values.sortedBy { it.key }.map { e -> JsonObject(buildMap { put("key", jstr(e.key)); e.c?.let { put("c", jstr(it)) }; put("t", jnum(e.t)) }) }) }
}

/** Unplaced expense rows the crowd now knows, retagged, WITHOUT a rule: the crowd is advice, the user's rules are the user's. */
fun JadeDB.applyingCrowd(now: Instant = Instant.now()): Pair<JadeDB, Int> {
    var n = 0; val me = this
    val out = edit { o -> o.editRows("transactions") { r ->
        if ((r.num("amount") ?: 0.0) > 0 && "kind" !in r && "receipt_id" !in r && Corrections.isUnplaced(r.str("category")))
            me.crowdCategory(Corrections.key(r.str("merchant")), now)?.let { r["category"] = jstr(it); n++ }
    } }
    return out to n
}

val JadeDB.sharesMerchants: Boolean get() = (rawProfile?.get("share_merchants") as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull ?: true
fun JadeDB.settingSharesMerchants(on: Boolean) = settingProfileFields(mapOf("share_merchants" to JsonPrimitive(on)))

/** The contribution filter; checked again on the server. Every sender of money in is a person or an employer, never a shop to share. */
fun JadeDB.contributable(items: List<Pair<String, String>>): List<Pair<String, String>> {
    if (!sharesMerchants) return emptyList()
    // 2026-12-14: payees here are often people (a landlord, family), and the merchant-dict function accepts none of the new bill keys yet
    val base = Categories.builtIn.toSet() - setOf("other", "cash", "household", "bills", "health", "transport",
        "housing", "debt_repayments", "credit_card", "utilities", "phone_internet", "insurance", "fun")
    val tokens = (holderName ?: "").lowercase().split(Regex("[^\\p{L}]+")).filter { it.length >= 3 }
    val people = (debtLinks.keys + creditRules.keys + incomes.map { Corrections.key(it.label) } + transactions.filter { it.amount < 0 || it.debtLinked != null }.map { Corrections.key(it.merchant) }).toSet()
    val seen = hashSetOf<String>()
    return items.filter { (key, cat) ->
        val k = key.trim()
        k.length >= 3 && cat in base && k !in people && tokens.none { k.contains(it) } && seen.add(k)
    }
}
