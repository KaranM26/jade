package jade.core

import java.time.Instant
import kotlin.math.abs
import kotlin.math.max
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

    /**
     * Do some consecutive days of one batch add up to the bill? A run of days, not the whole batch, so two monthly statements imported
     * together each still match their own bill (Design C3). The bill may be up to 5% (+2) MORE than the purchases, for fees and interest
     * the statement charges without a row (C1); never more than 1% less.
     */
    internal fun coversBill(bill: Double, rows: List<Pair<String, Double>>): Boolean {
        if (rows.isEmpty()) return false
        fun fits(net: Double) = net > 0 && bill >= net - max(1.0, net * 0.01) && bill <= net * 1.05 + 2
        for (i in rows.indices) {
            if (i > 0 && rows[i - 1].first == rows[i].first) continue   // start a run at the first row of a day
            var net = 0.0
            for (j in i until rows.size) {
                net += rows[j].second
                if ((j + 1 == rows.size || rows[j + 1].first != rows[j].first) && fits(net)) return true   // end a run at the last row of a day
            }
        }
        return false
    }

    /** Money moved to your own account is not spending. Same words as a credit's transfer guess; only undecided bank and statement rows. */
    fun isOwnTransfer(merchant: String): Boolean { val low = merchant.lowercase(); return ownTransferWords.any { Classifier.keywordMatch(low, it) } }
    /** The credit list minus words that on a DEBIT are usually spending: "Aufladung"/"top-up" (phone credit), "pocket", "vault". */
    val ownTransferWords = listOf("umbuchung", "eigenübertrag", "eigenuebertrag", "übertrag", "uebertrag", "sparkonto", "savings",
        "own account", "eigenes konto", "kontoübertrag", "kontouebertrag")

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

/**
 * The card rule (D-founder-24 M4, Karan 2026-12-14): most banks in Europe don't share card statements over the API, so a card
 * bill paid from the current account COUNTS as money out ("Credit card") until the card's own statement is imported. Then its
 * purchases replace it and the bill becomes moved (excluded). A statement "covers" a bill when one import batch (rows sharing
 * `created_at`) holds purchases from the two months before the bill that add up to it within 1%. Only rows nobody decided on
 * (`excluded` absent) are touched: "Count" writes false and wins.
 */
fun JadeDB.applyingCardBills(): JadeDB {
    if (transactions.none { it.excluded == null && Corrections.isCardBill(it.merchant) }) return this
    return edit { o ->
        // Each import batch (rows sharing `created_at`), as (date, signed amount), date order. Purchases count plus, refunds on the card
        // (money back, stored negative) count minus (Design C2).
        val batches = HashMap<String, MutableList<Pair<String, Double>>>()
        for (r in o.objs("transactions")) {
            val c = r.s("created_at") ?: continue; val a = r.n("amount") ?: continue; val d = r.s("date") ?: continue
            if (a == 0.0 || (r["excluded"] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull == true || "debt_linked" in r || Corrections.isCardBill(r.s("merchant") ?: "")) continue
            if (a > 0 && "kind" in r) continue
            batches.getOrPut(c) { mutableListOf() }.add(d to a)
        }
        // A batch that holds a card bill or any money in is a BANK statement, never the card statement: a run of its ordinary
        // payments can add up to the bill by chance (oracle V4a, 2026-12-14).
        for (r in o.objs("transactions")) if (Corrections.isCardBill(r.s("merchant") ?: "")) r.s("created_at")?.let { batches.remove(it) }
        for (r in o.objs("incomes")) r.s("created_at")?.let { batches.remove(it) }
        for (v in batches.values) v.sortBy { it.first }
        o.editRows("transactions") { r ->
            if ("excluded" !in r && "kind" !in r && "receipt_id" !in r && r.str("source") in setOf("bank", "import") && (r.num("amount") ?: 0.0) > 0 && Corrections.isCardBill(r.str("merchant") ?: "")) {
                val a = r.num("amount") ?: 0.0; val d = r.str("date") ?: ""
                val day = CalendarDay.ofIso(d) ?: return@editRows
                val from = CalendarDay.rolled(day.year, day.month - 2, day.day).iso
                if (batches.values.any { b -> Corrections.coversBill(a, b.filter { it.first >= from && it.first <= d }) }) r["excluded"] = JsonPrimitive(true)
                else if ((r.str("category") ?: "") in setOf("other", "bills", "")) r["category"] = JsonPrimitive("credit_card")
            }
        }
    }
}

/** Money moved to your own account (savings, a pocket, a top-up) is not spending (D-founder-24 M4, oracle L2b). Only undecided bank and statement rows. */
fun JadeDB.applyingMoved(): JadeDB {
    if (transactions.none { it.excluded == null && it.amount > 0 && Corrections.isOwnTransfer(it.merchant) }) return this
    return edit { o ->
        o.editRows("transactions") { r ->
            if ("excluded" !in r && "kind" !in r && "receipt_id" !in r && r.str("source") in setOf("bank", "import") && (r.num("amount") ?: 0.0) > 0 && Corrections.isOwnTransfer(r.str("merchant") ?: "")) {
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


/** A fresh, positive answer naming a category we know, else null. */
fun JadeDB.crowdCategory(key: String, now: Instant = Instant.now()): String? {
    val e = crowdEntries[key] ?: return null
    val c = e.c ?: return null
    return if (now.toEpochMilli() / 1000.0 - e.t <= Crowd.POSITIVE_TTL && c in Categories.counted) c else null
}

/** D-founder-26 repair: borrowed money filed as a loan was hidden (it is money in now), and a repayment to a linked person that matched a planned bill was hidden (it is money out now). Only those two; own transfers stay moved. */
fun JadeDB.unhidingLoansAndRepayments(): JadeDB {
    val hit = incomes.any { it.kind == CreditKind.debt.name && it.excluded == true }
        || transactions.any { it.debtLinked != null && it.amount > 0 && it.excluded == true && it.settledBy == null }
    if (!hit) return this
    return edit { o ->
        o.editRows("incomes") { r -> if (r.str("kind") == CreditKind.debt.name && r.bool("excluded") == true) r.remove("excluded") }
        o.editRows("transactions") { r -> if ("debt_linked" in r && (r.num("amount") ?: 0.0) > 0 && r.bool("excluded") == true && "settled_by" !in r) r.remove("excluded") }
    }
}
