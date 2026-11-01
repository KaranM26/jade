package jade.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * What money coming IN actually is. Port of Credits.swift. Storage keeps every total a plain sum: income, transfer and debt stay in
 * `incomes` (the last two excluded); refund and repaid live in `transactions` as a NEGATIVE amount in the category they offset.
 */
enum class CreditKind {
    income, refund, repaid, transfer, debt;
    val isMoneyBack: Boolean get() = this == refund || this == repaid
    val isExcluded: Boolean get() = this == transfer || this == debt
}

object Credits {
    data class Guess(val kind: CreditKind, val category: String?, val sure: Boolean)

    private val transferWords = listOf("umbuchung", "eigenübertrag", "eigenuebertrag", "übertrag", "uebertrag", "top-up", "topup", "aufladung", "sparkonto", "savings", "own account", "eigenes konto", "exchanged to", "vault", "pocket")
    private val refundWords = listOf("refund", "erstattung", "rückerstattung", "rueckerstattung", "retoure", "storno", "gutschrift", "chargeback", "return")
    private val incomeWords = listOf("gehalt", "lohn", "salary", "payroll", "wages", "bezüge", "bezuege", "pension", "rente", "zinsen", "interest", "dividend", "dividende", "honorar", "kindergeld", "familienbeihilfe", "ams")
    private val debtWords = listOf("darlehen", "loan", "kreditauszahlung", "kredit auszahlung")

    /** The phone's own reading, strongest signal first: the user's rule, their own name, the bank's words, then whether the sender is a shop. */
    fun guess(name: String, amount: Double, date: String, db: JadeDB, holder: String? = null): Guess {
        val key = Corrections.key(name); val low = name.lowercase()
        fun hits(w: List<String>) = w.any { Classifier.keywordMatch(low, it) }
        db.creditRules[key]?.let { raw -> CreditKind.entries.firstOrNull { it.name == raw } }?.let { k ->
            return Guess(k, if (k.isMoneyBack) category(k, name, amount, date, db) else null, true)
        }
        if (key in db.debtLinks) return Guess(CreditKind.debt, null, true)
        if (holder != null && isHolder(low, holder)) return Guess(CreditKind.transfer, null, true)
        if (hits(transferWords)) return Guess(CreditKind.transfer, null, true)
        if (hits(debtWords)) return Guess(CreditKind.debt, null, true)
        if (hits(refundWords)) return Guess(CreditKind.refund, category(CreditKind.refund, name, amount, date, db), true)
        if (hits(incomeWords)) return Guess(CreditKind.income, null, true)
        // money in from somewhere the user BUYS from is a refund
        shopCategory(key, name, db)?.let { return Guess(CreditKind.refund, it, true) }
        return Guess(CreditKind.income, null, false)
    }

    private fun isHolder(low: String, holder: String): Boolean {
        val parts = holder.lowercase().split(Regex("[^\\p{L}]+")).filter { it.length >= 2 }
        return parts.size >= 2 && parts.all { Classifier.keywordMatch(low, it) }
    }

    private fun shopCategory(key: String, name: String, db: JadeDB): String? {
        db.transactions.lastOrNull { it.amount > 0 && Corrections.key(it.merchant) == key && !Corrections.isUnplaced(it.category) }?.let { return it.category }
        return Classifier.of(db).classify(name).takeIf { !Corrections.isUnplaced(it) }
    }

    /** A refund: the shop's. Paid back: the most recent payment in the 30 days before that was at least as big. */
    fun category(kind: CreditKind, name: String, amount: Double, date: String, db: JadeDB): String {
        if (kind == CreditKind.refund) return shopCategory(Corrections.key(name), name, db) ?: "other"
        val d = CalendarDay.ofIso(date) ?: return "other"
        val from = CalendarDay.ofSerial(d.serial - 30).iso
        return db.transactions.filter { it.amount >= amount && it.excluded != true && it.kind == null && it.date >= from && it.date <= date }
            .maxWithOrNull(compareBy<Transaction> { it.date }.thenByDescending { it.amount })?.category ?: "other"
    }
}

val JadeDB.creditRules: Map<String, String> get() = (rawProfile?.get("credit_rules") as? JsonObject).orEmpty().mapNotNull { (k, v) -> (v as? JsonPrimitive)?.takeIf { it.isString }?.let { k to it.content } }.toMap()

val JadeDB.holderName: String? get() = rawProfile?.s("display_name")?.takeIf { it.isNotBlank() }

/** Re-files credits as `kind`, moving rows between the tables, keeping id, date, amount and source. `remember` only for decisions the user made. */
fun JadeDB.settingCreditKind(ids: Set<String>, kind: CreditKind, category: String? = null, remember: Boolean = false): JadeDB {
    val movable = incomes.any { it.id in ids && it.debtLinked == null } || transactions.any { it.id in ids && it.debtLinked == null && it.amount < 0 }
    if (!movable) return this
    val me = this
    return edit { o ->
        val moved = mutableListOf<JsonObject>(); val keys = linkedSetOf<String>()
        val inc = (o["incomes"] as? JsonArray).orEmpty().filter { r ->
            val x = r as? JsonObject ?: return@filter true
            if (x.s("id") in ids && "debt_linked" !in x) { moved.add(x); false } else true
        }.toMutableList()
        val tx = (o["transactions"] as? JsonArray).orEmpty().filter { r ->
            val x = r as? JsonObject ?: return@filter true
            if (x.s("id") in ids && "debt_linked" !in x && (x.n("amount") ?: 0.0) < 0) { moved.add(x); false } else true
        }.toMutableList()
        for (r in moved) {
            val name = r.s("merchant") ?: r.s("label") ?: ""
            val amount = kotlin.math.abs(r.n("amount") ?: 0.0)
            val date = r.s("date") ?: ""
            keys.add(Corrections.key(name))
            val out = r.toMutableMap()
            for (f in listOf("merchant", "label", "category", "excluded", "kind", "amount")) out.remove(f)
            out["kind"] = jstr(kind.name)
            if (kind.isMoneyBack) {
                out["merchant"] = jstr(name); out["amount"] = JsonPrimitive(-amount)
                out["category"] = jstr(category ?: Credits.category(kind, name, amount, date, me))
                tx.add(JsonObject(out))
            } else {
                out["label"] = jstr(name); out["amount"] = JsonPrimitive(amount)
                if (kind.isExcluded) out["excluded"] = JsonPrimitive(true)
                inc.add(JsonObject(out))
            }
        }
        o["transactions"] = JsonArray(tx); o["incomes"] = JsonArray(inc)
        if (remember) o.editProfile { p ->
            val rules = (p["credit_rules"] as? JsonObject)?.toMutableMap() ?: linkedMapOf()
            for (k in keys) rules[k] = jstr(kind.name)
            p["credit_rules"] = JsonObject(rules)
        }
    }
}

fun JadeDB.rememberingCredits(rules: Map<String, CreditKind>) = edit { o ->
    o.editProfile { p ->
        val all = (p["credit_rules"] as? JsonObject)?.toMutableMap() ?: linkedMapOf()
        for ((k, v) in rules) all[k] = jstr(v.name)
        p["credit_rules"] = JsonObject(all)
    }
}

val JadeDB.undecidedCredits: List<IncomeEntry> get() = incomes.filter { it.kind == null && it.excluded != true }

/** After a bank sync: files every undecided credit the phone is SURE about. The rest stay income, undecided, for the AI or the user. */
fun JadeDB.sortingCredits(): JadeDB {
    var db = this
    val holder = holderName
    for (e in undecidedCredits) {
        val g = Credits.guess(e.label ?: "", e.amount, e.date, db, holder)
        if (g.sure) db = db.settingCreditKind(setOf(e.id), g.kind, g.category)
    }
    return db
}
