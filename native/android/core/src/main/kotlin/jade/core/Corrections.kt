package jade.core

import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonObject

// Raw-row helpers. A key holding JSON null is "present", as on Swift's side (NSNull is not nil): `"excluded": null` is not `excluded` absent.
internal typealias Row = MutableMap<String, JsonElement>
internal typealias Store = MutableMap<String, JsonElement>
internal fun Row.str(k: String): String? = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
internal fun Row.num(k: String): Double? = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
internal fun Row.bool(k: String): Boolean? = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
internal fun jstr(s: String) = JsonPrimitive(s)
/** Edits each object row of a table in place. A row that is not an object stays where it is. */
internal fun Store.editRows(table: String, f: (Row) -> Unit) {
    // an absent table comes back empty, as Swift's edits write it
    this[table] = JsonArray((this[table] as? JsonArray).orEmpty().map { e -> (e as? JsonObject)?.toMutableMap()?.let { m -> f(m); JsonObject(m) } ?: e })
}
internal fun Store.objs(table: String): List<JsonObject> = (this[table] as? JsonArray).orEmpty().filterIsInstance<JsonObject>()
internal fun JsonObject.s(k: String): String? = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
internal fun JsonObject.n(k: String): Double? = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
internal fun Store.editProfile(f: (Row) -> Unit) {
    val p = (this["profiles"] as? JsonArray)?.toMutableList() ?: return
    val first = p.firstOrNull() as? JsonObject ?: return
    val m = first.toMutableMap(); f(m); p[0] = JsonObject(m)
    this["profiles"] = JsonArray(p)
}
internal fun JadeDB.edit(f: (Store) -> Unit): JadeDB = JadeDB.of(StoreWrite.apply(plaintext, f))
internal val JadeDB.rawProfile: JsonObject? get() =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("profiles") as? JsonArray)?.firstOrNull() as? JsonObject

/** Flow 04, trust and correct. One function owns merchant → category: it retags every row AND writes the rule `classify()` reads first. Port of Corrections.swift. */
object Corrections {
    /** `mKey`: the merchant grouping key every correction is keyed on. */
    fun key(merchant: String?): String {
        val m = merchant ?: ""
        val clean = Classifier.cleanMerchant(m)
        if (clean.isNotEmpty()) return clean
        val low = m.lowercase().trim()
        return low.ifEmpty { "unknown" }
    }

    fun isUnplaced(category: String?) = (category ?: "").lowercase() in setOf("", "other", "unclassified", "uncategorised", "uncategorized")

    data class Snapshot(val key: String, val label: String, val prevRule: String?, val categories: Map<String, String>)
    data class Group(val key: String, val label: String, val count: Int, val total: Double)
    data class Unplaced(val count: Int, val amount: Double, val share: Double, val byMerchant: List<Group>) {
        /** At least 5 rows or 10% of the cycle's spend: a card for two rows is noise. */
        val reviewDue: Boolean get() = count >= 5 || share >= 0.10
    }
    data class Merchant(val key: String, val label: String, val count: Int, val total: Double, val category: String, val excluded: Boolean)

    /** `other` first, then most rows; equal ones in first-seen order. */
    fun merchants(transactions: List<Transaction>): List<Merchant> {
        class G(val label: String) { var count = 0; var total = 0.0; val tally = linkedMapOf<String, Int>(); var allExcluded = true }
        val g = linkedMapOf<String, G>()
        for (t in transactions) {
            val x = g.getOrPut(key(t.merchant)) { G(t.merchant.ifEmpty { "Unknown" }) }
            x.count += 1; x.total += abs(t.amount)
            x.tally[t.category] = (x.tally[t.category] ?: 0) + 1
            if (t.excluded != true) x.allExcluded = false
        }
        val list = g.map { (k, x) ->
            var top = x.tally.keys.first()
            for (c in x.tally.keys) if (x.tally[c]!! > x.tally[top]!!) top = c   // strictly more: a tie keeps the first seen
            Merchant(k, x.label, x.count, x.total, top, x.allExcluded)
        }
        return list.sortedWith(compareBy<Merchant> { if (it.category == "other") 0 else 1 }.thenByDescending { it.count })
    }

    fun unplaced(transactions: List<Transaction>, bounds: CycleBounds, cycleSpend: Double): Unplaced {
        // a split receipt's rows are a line's category, not the shop's: fixed in the purchase sheet, not here
        val rows = transactions.filter { it.excluded != true && it.receiptId == null && bounds.contains(it.date) && isUnplaced(it.category) }
        val amount = rows.fold(0.0) { a, t -> a + abs(t.amount) }
        val groups = linkedMapOf<String, Group>()
        for (t in rows) {
            val k = key(t.merchant); val o = groups[k]
            groups[k] = Group(k, o?.label ?: t.merchant.ifEmpty { "Unknown" }, (o?.count ?: 0) + 1, (o?.total ?: 0.0) + abs(t.amount))
        }
        return Unplaced(rows.size, amount, if (cycleSpend > 0) amount / cycleSpend else 0.0, groups.values.sortedByDescending { it.total })
    }

    /** A credit-card bill paid from the bank account: the purchases are already counted one by one. */
    val cardBillPhrases = listOf("kreditkartenabrechnung", "kartenabrechnung", "kreditkartenrechnung", "kreditkarte abrechnung", "abrechnung kreditkarte",
        "visa abrechnung", "mastercard abrechnung", "amex abrechnung", "credit card payment", "credit card bill", "card bill payment")
    fun isCardBill(merchant: String): Boolean {
        val l = merchant.lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        return cardBillPhrases.any { l.contains(it) }
    }
}

private fun Row.isKey(table: String, key: String) = Corrections.key(str(if (table == "transactions") "merchant" else "label")) == key

val JadeDB.excludedMerchants: List<String> get() = (rawProfile?.get("excluded_merchants") as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
private val JadeDB.merchantRulesRaw: Map<String, JsonElement> get() = (rawProfile?.get("merchant_rules") as? JsonObject) ?: emptyMap()

private fun Store.setRule(key: String, category: String?) = editProfile { p ->
    val rules = (p["merchant_rules"] as? JsonObject)?.toMutableMap() ?: linkedMapOf()
    if (category == null) rules.remove(key) else rules[key] = jstr(category)
    p["merchant_rules"] = JsonObject(rules)
}
private fun Store.setExcludedRule(key: String, on: Boolean) = editProfile { p ->
    val ex = (p["excluded_merchants"] as? JsonArray).orEmpty().toMutableList()
    if (on && ex.none { (it as? JsonPrimitive)?.content == key }) ex.add(jstr(key)) else if (!on) ex.removeAll { (it as? JsonPrimitive)?.content == key }
    p["excluded_merchants"] = JsonArray(ex)
}

fun JadeDB.merchantSnapshot(key: String, label: String) = Corrections.Snapshot(key, label, (merchantRulesRaw[key] as? JsonPrimitive)?.takeIf { it.isString }?.content,
    transactions.filter { Corrections.key(it.merchant) == key && it.receiptId == null }.associate { it.id to it.category })

/** Every row from the merchant, plus the rule for future imports. A split-receipt row is a line's share, never the shop's: left alone. */
fun JadeDB.settingMerchantCategory(key: String, category: String) = edit { o ->
    o.editRows("transactions") { r -> if (r.isKey("transactions", key) && "receipt_id" !in r) r["category"] = jstr(category) }
    o.setRule(key, category)
}

/** What the AI may do: file still-unplaced rows, add a rule only where the user has none. Never overrides a hand edit. */
fun JadeDB.fillingMerchantCategory(key: String, category: String): JadeDB {
    val hasRule = key in merchantRulesRaw
    return edit { o ->
        o.editRows("transactions") { r -> if (r.isKey("transactions", key) && "receipt_id" !in r && Corrections.isUnplaced(r.str("category"))) r["category"] = jstr(category) }
        if (!hasRule) o.setRule(key, category)
    }
}

fun JadeDB.restoring(s: Corrections.Snapshot) = edit { o ->
    o.editRows("transactions") { r -> r.str("id")?.let { s.categories[it] }?.let { r["category"] = jstr(it) } }
    o.setRule(s.key, s.prevRule)
}

fun JadeDB.isMerchantExcluded(key: String): Boolean {
    val rel = transactions.filter { Corrections.key(it.merchant) == key && (it.debtLinked == null || it.amount > 0) }
    return rel.isNotEmpty() && rel.all { it.excluded == true }
}

fun JadeDB.togglingMerchantExcluded(key: String): JadeDB {
    val on = !isMerchantExcluded(key)
    return edit { o ->
        if (!on) o.unlinkRows(o.objs("transactions").filter { Corrections.key(it.s("merchant")) == key }.mapNotNull { it.s("id") }.toSet(), decline = true)
        o.editRows("transactions") { r -> if (r.isKey("transactions", key) && ("debt_linked" !in r || (r.num("amount") ?: 0.0) > 0)) r["excluded"] = JsonPrimitive(on) }
        o.setExcludedRule(key, on)
    }
}

/** The picked rows, and a rule per merchant among them. */
fun JadeDB.settingCategory(rows: Set<String>, category: String) = edit { o ->
    val rules = mutableListOf<String>()
    o.editRows("transactions") { r ->
        if (r.str("id") in rows && "receipt_id" !in r) {
            r["category"] = jstr(category)
            Classifier.cleanMerchant(r.str("merchant") ?: "").takeIf { it.isNotEmpty() }?.let(rules::add)
        }
    }
    rules.forEach { o.setRule(it, category) }
}

internal fun Store.expandingReceipts(ids: Set<String>): Set<String> {
    val tx = objs("transactions")
    val receipts = tx.filter { it.s("id") in ids }.mapNotNull { it.s("receipt_id") }.toSet()
    return if (receipts.isEmpty()) ids else ids + tx.filter { it.s("receipt_id") in receipts }.mapNotNull { it.s("id") }
}

/** The picked rows. A merchant-wide rule is learned ONLY when every row of it was picked: one refund must not exclude a shop forever. Returns debt-linked rows left alone. */
fun JadeDB.settingExcluded(rows: Set<String>, on: Boolean): Pair<JadeDB, Int> {
    var skipped = 0
    val db = edit { o ->
        val ids = o.expandingReceipts(rows)
        if (!on) o.unlinkRows(ids, decline = true)
        val picked = linkedMapOf<String, Int>()
        for ((table, name) in listOf("transactions" to "merchant", "incomes" to "label")) {
            o.editRows(table) { r ->
                if (r.str("id") !in ids) return@editRows
                if ("debt_linked" in r && !(table == "transactions" && (r.num("amount") ?: 0.0) > 0)) { skipped += 1; return@editRows }
                r["excluded"] = JsonPrimitive(on)
                val k = Corrections.key(r.str(name)); picked[k] = (picked[k] ?: 0) + 1
            }
        }
        for ((k, n) in picked) {
            val total = o.objs("transactions").count { Corrections.key(it.s("merchant")) == k } + o.objs("incomes").count { Corrections.key(it.s("label")) == k }
            if (on && n >= total) o.setExcludedRule(k, true) else if (!on) o.setExcludedRule(k, false)
        }
    }
    return db to skipped
}

/** Card bills from a bank or statement are not counted. Only rows nobody decided on: "Count" writes false, and that is never overridden. */
fun JadeDB.applyingCardBills(): JadeDB {
    if (transactions.none { it.excluded == null && Corrections.isCardBill(it.merchant) }) return this
    return edit { o ->
        o.editRows("transactions") { r ->
            if ("excluded" !in r && "kind" !in r && "receipt_id" !in r && r.str("source") in setOf("bank", "import") && (r.num("amount") ?: 0.0) > 0 && Corrections.isCardBill(r.str("merchant") ?: "")) {
                r["excluded"] = JsonPrimitive(true)
            }
        }
    }
}

/** Run after every import, so a merchant marked "don't count" stays that way. */
fun JadeDB.applyingExcludeRules(): JadeDB {
    val ex = excludedMerchants.toSet()
    if (ex.isEmpty()) return this
    return edit { o ->
        for ((table, name) in listOf("transactions" to "merchant", "incomes" to "label")) {
            o.editRows(table) { r -> if (Corrections.key(r.str(name)) in ex && r.bool("excluded") != true) r["excluded"] = JsonPrimitive(true) }
        }
    }
}

// ── Crowd: C2, the answers cached in the encrypted store. The network half arrives with the cloud port. ──

data class CrowdEntry(val key: String, val c: String?, val t: Double)

val JadeDB.crowdEntries: Map<String, CrowdEntry> get() =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("crowd_cache") as? JsonArray).orEmpty().mapNotNull { e ->
        val o = e as? JsonObject ?: return@mapNotNull null
        val k = o.s("key") ?: return@mapNotNull null
        val t = o.n("t") ?: return@mapNotNull null
        CrowdEntry(k, o.s("c"), t)
    }.associateBy { it.key }

object Crowd { const val POSITIVE_TTL = 30 * 86_400.0; const val NEGATIVE_TTL = 7 * 86_400.0 }

/** A fresh, positive answer naming a category we know, else null. */
fun JadeDB.crowdCategory(key: String, now: Instant = Instant.now()): String? {
    val e = crowdEntries[key] ?: return null
    val c = e.c ?: return null
    return if (now.toEpochMilli() / 1000.0 - e.t <= Crowd.POSITIVE_TTL && c in Categories.builtIn) c else null
}
