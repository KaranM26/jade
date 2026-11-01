package jade.core

import java.time.Instant
import java.util.UUID
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * Debts, and senders linked to them. Port of Debts.swift. A linked sender's money moves the balance and never counts as income;
 * money OUT counts against the cycle unless a fixed cost names it. Every consumed row gets `debt_linked`, the idempotency marker.
 */
@Serializable
data class Debt(
    val id: String, val label: String, val principal: Double, val balance: Double, val currency: String? = null, val note: String? = null,
    @SerialName("linked_keys") val linkedKeys: List<String>? = null,
    @SerialName("link_repay") val linkRepay: Boolean? = null,
    val direction: String? = null,
) { val isOwed: Boolean get() = direction == "owed" }

class DebtSummary(debts: List<Debt>, owed: Boolean) {
    private val ds = debts.filter { it.isOwed == owed }
    val total: Double = ds.fold(0.0) { a, d -> a + max(0.0, d.balance) }
    val paidDown: Double = max(0.0, ds.fold(0.0) { a, d -> a + max(d.balance, d.principal) } - total)
    val count: Int = ds.size

    companion object {
        fun repaidPercent(d: Debt): Int {
            val bal = max(0.0, d.balance); val prin = max(bal, d.principal)
            return if (prin > 0) floor((1 - bal / prin) * 100 + 0.5).toInt() else 0
        }
    }
}

val JadeDB.debts: List<Debt> get() =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("debts") as? JsonArray).orEmpty()
        .mapNotNull { try { JadeDB.json.decodeFromJsonElement(Debt.serializer(), it) } catch (_: Exception) { null } }

/** First debt wins, as on the web. */
val JadeDB.debtLinks: Map<String, Debt> get() {
    val m = linkedMapOf<String, Debt>()
    for (d in debts) for (k in d.linkedKeys ?: emptyList()) if (k.isNotEmpty() && k !in m) m[k] = d
    return m
}

val JadeDB.linkableSenders: List<String> get() = incomes.filter { it.debtLinked == null }.mapNotNull { it.label?.takeIf(String::isNotEmpty) }.distinct().take(40)

fun JadeDB.debtLinkPreview(keys: Set<String>): Pair<Int, Double> {
    var n = 0; var total = 0.0
    for (t in transactions) if (t.debtLinked == null && Corrections.key(t.merchant) in keys) { n += 1; total += abs(t.amount) }
    for (e in incomes) if (e.debtLinked == null && Corrections.key(e.label) in keys) { n += 1; total += abs(e.amount) }
    return n to total
}

fun JadeDB.addingDebt(label: String, amount: Double, owed: Boolean, note: String? = null, now: Instant = Instant.now()): Pair<JadeDB, String> {
    val id = UUID.randomUUID().toString()
    val row = JsonObject(mapOf("id" to jstr(id), "label" to jstr(label), "principal" to JsonPrimitive(cents(amount)), "balance" to JsonPrimitive(cents(amount)),
        "currency" to jstr(profile?.currency ?: "EUR"), "note" to jstr(note ?: ""), "linked_keys" to JsonArray(emptyList()), "link_repay" to JsonPrimitive(true),
        "direction" to jstr(if (owed) "owed" else "owe"), "created_at" to jstr(isoMillis(now))))
    return edit { o -> o["debts"] = JsonArray((o["debts"] as? JsonArray).orEmpty() + row) } to id
}

private fun JadeDB.editDebt(id: String, f: (Row) -> Unit) = edit { o -> o.editRows("debts") { d -> if (d.str("id") == id) f(d) } }

/** A repayment lowers the balance, never below 0; more borrowed or lent raises balance and principal together. */
fun JadeDB.adjustingDebt(id: String, repay: Boolean, amount: Double) = editDebt(id) { d -> d.moveDebt(amount, grows = !repay) }

private fun Row.moveDebt(delta: Double, grows: Boolean) {
    val bal = max(0.0, num("balance") ?: 0.0); val prin = max(0.0, num("principal") ?: 0.0)
    if (grows) { this["balance"] = JsonPrimitive(cents(bal + delta)); this["principal"] = JsonPrimitive(cents(prin + delta)) }
    else this["balance"] = JsonPrimitive(cents(max(0.0, bal - delta)))
}

/** Rows it consumed keep `debt_linked` and `excluded`, so nothing reappears as income or spending. */
fun JadeDB.deletingDebt(id: String) = edit { o -> o["debts"] = JsonArray((o["debts"] as? JsonArray).orEmpty().filter { (it as? JsonObject)?.s("id") != id }) }

fun JadeDB.linkingSenders(keys: Set<String>, id: String): Pair<JadeDB, Int> {
    val clean = keys.filter { it.isNotEmpty() }.sorted()
    return editDebt(id) { d ->
        val ks = (d["linked_keys"] as? JsonArray).orEmpty().toMutableList()
        for (k in clean) if (ks.none { (it as? JsonPrimitive)?.content == k }) ks.add(jstr(k))
        d["linked_keys"] = JsonArray(ks)
        if ("link_repay" !in d) d["link_repay"] = JsonPrimitive(true)
    }.applyingDebtLinksCounted()
}

/** Future money stops feeding the debt; what it absorbed stays. */
fun JadeDB.unlinkingSender(key: String, id: String) = editDebt(id) { d ->
    d["linked_keys"] = JsonArray((d["linked_keys"] as? JsonArray).orEmpty().filter { (it as? JsonPrimitive)?.content != key })
}

fun JadeDB.applyingDebtLinks(): JadeDB = applyingDebtLinksCounted().first

fun JadeDB.applyingDebtLinksCounted(): Pair<JadeDB, Int> {
    val links = debtLinks
    if (links.isEmpty()) return this to 0
    val fixed = profile?.let { Budget.of(it).fixedExpenses } ?: emptyList()
    /** Budgeted = a fixed cost whose name matches the merchant or the debt. The amount is not compared. */
    fun budgeted(merchant: String?, d: Debt): Boolean {
        val m = Corrections.key(merchant); val dl = Corrections.key(d.label)
        return fixed.any { f ->
            if (f.label.isBlank()) return@any false
            val k = Corrections.key(f.label)
            k != "unknown" && (Plan.keyMatch(k, m) || Plan.keyMatch(k, dl))
        }
    }
    // money back from a linked person is really their side of the debt: file it as debt first
    val back = transactions.filter { it.amount < 0 && it.debtLinked == null && Corrections.key(it.merchant) in links }.map { it.id }.toSet()
    val start = if (back.isEmpty()) this else settingCreditKind(back, CreditKind.debt)
    var consumed = 0
    val db = start.edit { o ->
        val debtRows = (o["debts"] as? JsonArray).orEmpty().map { (it as JsonObject).toMutableMap() }
        val tx = (o["transactions"] as? JsonArray).orEmpty().map { (it as? JsonObject)?.toMutableMap() }
        val inc = (o["incomes"] as? JsonArray).orEmpty().map { (it as? JsonObject)?.toMutableMap() }
        fun move(id: String, delta: Double, grows: Boolean) = debtRows.firstOrNull { it.str("id") == id }?.moveDebt(delta, grows)
        // In DATE order, both sides together: the web's all-out-then-all-in replays a repayment before its loan, and the clamp at 0 loses it.
        class Step(val date: String, val out: Boolean, val i: Int)
        val steps = mutableListOf<Step>()
        tx.forEachIndexed { i, r -> if (r != null && "debt_linked" !in r && (r.num("amount") ?: 0.0) > 0) steps.add(Step(r.str("date") ?: "", true, i)) }
        inc.forEachIndexed { i, r -> if (r != null && "debt_linked" !in r) steps.add(Step(r.str("date") ?: "", false, i)) }
        steps.sortWith(compareBy<Step> { it.date }.thenBy { it.out }.thenBy { it.i })   // same day: money in first
        for (s in steps) {
            if (s.out) {
                val r = tx[s.i]!!
                val d = links[Corrections.key(r.str("merchant"))] ?: continue
                // owed: lent more; owe: a repayment, only while link_repay
                if (!d.isOwed && d.linkRepay == false) continue
                move(d.id, abs(r.num("amount") ?: 0.0), grows = d.isOwed)
                r["debt_linked"] = jstr(d.id)
                if (budgeted(r.str("merchant"), d)) r["excluded"] = JsonPrimitive(true)
                consumed += 1
            } else {
                val r = inc[s.i]!!
                val d = links[Corrections.key(r.str("label"))] ?: continue
                // owe: borrowed more; owed: they paid back
                move(d.id, abs(r.num("amount") ?: 0.0), grows = !d.isOwed)
                r["debt_linked"] = jstr(d.id); r["excluded"] = JsonPrimitive(true); r["kind"] = jstr(CreditKind.debt.name); consumed += 1
            }
        }
        o["debts"] = JsonArray(debtRows.map { JsonObject(it) })
        o["transactions"] = JsonArray((o["transactions"] as JsonArray).mapIndexed { i, e -> tx[i]?.let { JsonObject(it) } ?: e })
        o["incomes"] = JsonArray((o["incomes"] as JsonArray).mapIndexed { i, e -> inc[i]?.let { JsonObject(it) } ?: e })
    }
    return db to consumed
}
