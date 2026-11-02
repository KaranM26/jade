package jade.core

import kotlin.math.abs
import kotlin.math.floor
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/**
 * C3: AI categorisation after an import or a sync. Port of Categorize.swift. Only what the phone could not settle is sent: merchants still in "other" and credits nobody has filed, one row per merchant, a name, a direction, an average. No account-holder name.
 * Every answer is validated, and it only fills gaps: a filed row stays filed, a user's rule is never replaced, and a credit RULE is only ever the user's choice. Answers come back by index, so nothing needs mapping back.
 * shortcut: no on-device model step; Android goes rules, the crowd, then this function. The cloud step REQUIRES the name tagger, like Ask: without it, nothing is sent.
 */
object Categorize {
    data class Item(val i: Int, val key: String, val name: String, val credit: Boolean, val amount: Int)
    data class Result(val i: Int, val category: String, val type: String)
    data class Summary(val categorised: Int = 0, val excluded: Int = 0, val credits: Map<CreditKind, Int> = emptyMap(), val fromRules: Int = 0, val fromCrowd: Int = 0) {
        val isEmpty get() = categorised == 0 && excluded == 0 && credits.isEmpty() && fromRules == 0 && fromCrowd == 0
        fun sentence(app: String): String {
            val parts = buildList {
                if (categorised > 0) add("$categorised " + L10n.tr("categorised"))
                for (k in CreditKind.entries) credits[k]?.takeIf { it > 0 }?.let { n -> add("$n " + L10n.tr(creditLabels.getValue(k)).lowercase()) }
                if (excluded > 0) add(L10n.tr("{0} not counted (transfers, card bills, fixed costs)", excluded))
                if (fromRules > 0) add(L10n.tr("{0} by shop names it knows", fromRules))
                if (fromCrowd > 0) add(L10n.tr("{0} from other {1} users' shop names", fromCrowd, app))
            }
            return "$app " + L10n.tr("sorted") + " " + parts.joinToString(", ") + "."
        }
    }
    private val creditLabels = mapOf(CreditKind.income to "Income", CreditKind.refund to "Refund", CreditKind.repaid to "Paid back", CreditKind.transfer to "Own transfer", CreditKind.debt to "Loan or debt")
    private val expenseTypes = setOf("expense", "transfer", "card_payment", "fixed")
    private val creditKinds = mapOf("income" to CreditKind.income, "refund" to CreditKind.refund, "reimbursement" to CreditKind.repaid, "transfer" to CreditKind.transfer, "card_payment" to CreditKind.transfer, "debt" to CreditKind.debt)

    /** A keyword-filed bill the AI has not looked at, while the user budgets fixed costs: it may BE one of them, which must not count twice. Its "expense" answer writes a rule, which ends the asking. */
    private fun billToCheck(t: Transaction, db: JadeDB, rules: Map<String, String>) = t.category == "bills" && Corrections.key(t.merchant) !in rules && (db.profile?.let { Budget.of(it).fixed > 0 } ?: false)

    /** One item per merchant and direction, biggest first. `billChecks` false: only what has no category at all, what Find & edit counts. */
    fun pending(db: JadeDB, billChecks: Boolean = true): List<Item> {
        val rules = if (billChecks) db.profile?.merchantRules.orEmpty() else emptyMap()
        class G(val name: String, val credit: Boolean, val key: String) { var n = 0; var total = 0.0 }
        val groups = linkedMapOf<String, G>()
        fun add(key: String, name: String, credit: Boolean, amount: Double) { groups.getOrPut((if (credit) "in|" else "out|") + key) { G(name, credit, key) }.let { it.n++; it.total += abs(amount) } }
        val excluded = db.excludedMerchants.toSet()
        for (t in db.transactions) if (t.amount > 0 && t.kind == null && t.excluded != true && t.receiptId == null && (Corrections.isUnplaced(t.category) || (billChecks && billToCheck(t, db, rules)))) {
            val k = Corrections.key(t.merchant); if (k !in excluded) add(k, t.merchant, false, t.amount)
        }
        for (e in db.undecidedCredits) add(Corrections.key(e.label), e.label ?: "", true, e.amount)
        return groups.values.sortedByDescending { it.total }.mapIndexed { i, g -> Item(i, g.key, g.name.take(80), g.credit, floor(g.total / maxOf(g.n, 1) + 0.5).toInt()) }
    }

    fun body(items: List<Item>, db: JadeDB): JsonObject {
        val p = db.profile; val budget = p?.let(Budget::of)
        val seen = hashSetOf<String>(); val examples = arrayListOf<Transaction>()
        for (t in db.transactions.asReversed()) if (t.amount > 0 && t.kind == null && t.excluded != true && !Corrections.isUnplaced(t.category)) {
            if (seen.add(Corrections.key(t.merchant))) examples.add(t); if (examples.size == 80) break
        }
        val cats = chartCategories(db, budget ?: Budget(0.0, emptyList(), 0.0, 0.0, 1, false)).filter { it.first != Categories.FIXED_COSTS }
        return buildJsonObject {
            putJsonArray("merchants") { items.forEach { m -> add(buildJsonObject { put("i", m.i); put("name", m.name); put("side", if (m.credit) "CRDT" else "DBIT"); put("amount", m.amount) }) } }
            putJsonArray("categories") { cats.forEach { c -> add(buildJsonObject { put("key", c.first); put("label", c.second) }) } }
            putJsonArray("fixed_expenses") { budget?.fixedExpenses.orEmpty().forEach { f -> add(buildJsonObject { put("label", f.label); put("amount", f.amount) }) } }
            putJsonArray("examples") { examples.forEach { t -> add(buildJsonObject { put("merchant", t.merchant); put("category", t.category) }) } }
            p?.country?.let { c -> put("country", Onboarding.countries.firstOrNull { it.first == c }?.second ?: c) }
        }
    }

    fun parse(data: String): List<Result> {
        val bad = CloudError.Decoding(L10n.tr("The categoriser sent back something unreadable"))
        val o = try { JadeDB.json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null } ?: throw bad
        fun str(j: JsonObject, k: String) = (j[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
        val error = str(o, "error")
        if (error == "gate") (o["gate"] as? JsonObject)?.let { g -> str(g, "reason")?.let { r -> throw CloudError.Gate(GateDenial(r, str(g, "tier"), (g["remaining"] as? JsonPrimitive)?.doubleOrNull?.toInt(), str(g, "feature"), str(g, "resets"))) } }
        if (error != null) throw CloudError.Server(error)
        return (o["results"] as? JsonArray).orEmpty().map { e ->
            val r = e as? JsonObject ?: throw bad
            Result((r["i"] as? JsonPrimitive)?.intOrNull ?: throw bad, str(r, "category") ?: throw bad, str(r, "type") ?: throw bad)
        }
    }

    /** Files the answers. Unknown indices, categories and types change nothing. */
    fun apply(results: List<Result>, items: List<Item>, start: JadeDB, today: CalendarDay = CalendarDay.today()): Pair<JadeDB, Summary> {
        var db = start; var sum = Summary(); val keys = db.categoryKeys.toSet(); val byIndex = items.associateBy { it.i }
        for (r in results) {
            val item = byIndex[r.i] ?: continue
            val category = if (r.category in keys) r.category else "other"
            if (item.credit) {
                val kind = creditKinds[r.type] ?: continue
                val ids = db.undecidedCredits.filter { Corrections.key(it.label) == item.key }.map { it.id }.toSet()
                if (ids.isEmpty()) continue
                // a refund's shop says what was refunded; what a friend paid back, no model can know: the matching earlier payment can
                db = db.settingCreditKind(ids, kind, if (kind == CreditKind.refund && category != "other") category else null)
                sum = sum.copy(credits = sum.credits + (kind to (sum.credits[kind] ?: 0) + ids.size))
            } else {
                if (r.type !in expenseTypes) continue
                if (r.type == "expense") {
                    if (category == "other") continue
                    val before = db.transactions.count { it.amount > 0 && it.receiptId == null && Corrections.key(it.merchant) == item.key && Corrections.isUnplaced(it.category) }
                    db = db.fillingMerchantCategory(item.key, category); sum = sum.copy(categorised = sum.categorised + before)
                } else {
                    // a transfer, a card bill or a budgeted fixed cost: kept, not counted. Only unplaced rows or a bill still to check: one the user filed is theirs to count
                    val rules = db.profile?.merchantRules.orEmpty(); val cur = db
                    val ids = cur.transactions.filter { it.amount > 0 && it.excluded != true && it.receiptId == null && Corrections.key(it.merchant) == item.key && (Corrections.isUnplaced(it.category) || billToCheck(it, cur, rules)) }.map { it.id }.toSet()
                    val (next, skipped) = db.settingExcluded(ids, true); db = next; sum = sum.copy(excluded = sum.excluded + ids.size - skipped)
                }
            }
        }
        return db.afterInsert(today) to sum
    }

    /** Blocking. Rules first, on the phone; then the edge function only with both an account and the tagger. A cloud failure with nothing else done throws. Null when nothing changed. */
    fun run(start: JadeDB, client: CloudClient?, tagger: ((String) -> List<IntRange>)?, today: CalendarDay = CalendarDay.today()): Pair<JadeDB, Summary>? {
        val (ruled0, count) = start.applyingClassifier()
        val looked = if (client != null && tagger != null) pending(ruled0).filter { !it.credit }.map { it.key }.takeIf { it.isNotEmpty() }?.let { try { Crowd.lookup(it, ruled0, client, tagger) } catch (_: Exception) { null } } ?: ruled0 else ruled0
        val (ruled, placed) = looked.applyingCrowd()
        val items = pending(ruled); val results = arrayListOf<Result>()
        if (client != null && tagger != null && items.isNotEmpty()) {
            try {
                for (chunk in items.chunked(120)) results += parse(client.invoke("categorize", body(chunk, ruled), Mask(ruled, chunk.map { it.name }, chunk.filter { it.credit }.map { it.name }, tagger)))
            } catch (e: Exception) { if (results.isEmpty() && count == 0 && placed == 0) throw e }
        }
        val (out, sum) = apply(results, items, ruled, today)
        return if (sum.isEmpty && count == 0 && placed == 0) null else out to sum.copy(fromRules = count, fromCrowd = placed)
    }
}

/** Unplaced expense rows the user's rules or the keyword maps place now, without writing a rule. A filed row is never touched. */
fun JadeDB.applyingClassifier(): Pair<JadeDB, Int> {
    val rules = (profile?.merchantRules ?: emptyMap()).toSortedMap().map { it.key to it.value }
    val c = Classifier(rules, customCategories.mapNotNull { x -> x.keywords?.takeIf { it.isNotEmpty() }?.let { x.key to it } }, null)
    var n = 0
    val out = edit { o -> o.editRows("transactions") { r ->
        if (((r["amount"] as? JsonPrimitive)?.doubleOrNull ?: 0.0) > 0 && "kind" !in r && "receipt_id" !in r && (r["excluded"] as? JsonPrimitive)?.content != "true" && Corrections.isUnplaced(r.str("category"))) {
            val k = c.classify(r.str("merchant") ?: ""); if (!Corrections.isUnplaced(k)) { r["category"] = jstr(k); n++ }
        }
    } }
    return out to n
}
