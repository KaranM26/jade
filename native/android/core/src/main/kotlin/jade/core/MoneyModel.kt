package jade.core

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// The money model Karan agreed on 2026-12-14 (D-founder-24; product/journeys/all-flows Part 1): plain bookkeeping.
// Every payment is money in, money out, or moved between your own accounts. Money out is either a BILL or EVERYDAY,
// decided by its category (Categories.group). The month is one sum: left over = money in - bills - everyday.
// What the user said in setup (income, usual bills, savings) is the PLAN; it is never subtracted from what happened.
// Port of MoneyModel.swift.

/** One cycle as a statement: the three lines and their result. Pure, from rows already in the store. */
data class Ledger(
    /** Money that arrived in the cycle (not excluded); none yet: the plan's income, marked `inIsExpected`. */
    val moneyIn: Double, val inIsExpected: Boolean, val bills: Double, val everyday: Double,
    /** Bills paid last cycle that have not shown up in this one yet. A note, not part of the sum. */
    val stillToCome: List<Due>,
    /** The optional plan line: only when the user set what they want to save. */
    val savingsGoal: Double,
    /** D-founder-26: nothing is hidden. Money moved between the user's own accounts, shown outside in and out. A `settled_by` row is the same payment, in neither. */
    val movedOut: Double = 0.0, val movedIn: Double = 0.0,
) {
    data class Due(val name: String, val amount: Double)

    val out: Double get() = cents(bills + everyday)
    val leftOver: Double get() = cents(moneyIn - bills - everyday)
    val freeToSpend: Double? get() = if (savingsGoal > 0) cents(leftOver - stillToCome.fold(0.0) { a, d -> a + d.amount } - savingsGoal) else null

    companion object {
        /** The cycle at `bounds`, with `previous` (the cycle before) used only to find bills still to come. */
        fun of(profile: Profile, transactions: List<Transaction>, income: List<IncomeEntry>, bounds: CycleBounds,
               previous: CycleBounds?, categoryKeys: List<String>, share: Double = 1.0): Ledger {
            val t = Cycle.totals(transactions, income, bounds, Budget.of(profile), categoryKeys)
            val groups = profile.categoryGroups
            var bills = 0.0; var everyday = 0.0
            for ((k, v) in t.byCategory) if (Categories.group(k, groups) == Categories.Group.BILLS) bills += v else everyday += v
            val expected = t.income == 0.0 && profile.income > 0
            var due = emptyList<Due>()
            if (previous != null) {
                fun billRows(b: CycleBounds) = transactions.filter { it.excluded != true && it.amount > 0 && b.contains(it.date)
                    && Categories.group(it.category, groups) == Categories.Group.BILLS && it.category in categoryKeys }
                val seen = billRows(bounds).map { Corrections.key(it.merchant) }.toSet()
                val last = linkedMapOf<String, Pair<String, Double>>()
                for (r in billRows(previous)) { val k = Corrections.key(r.merchant); if (k in seen) continue; last[k] = r.merchant to ((last[k]?.second ?: 0.0) + r.amount) }
                // Swift's sort here is not stable: ties on amount are broken by name so the result is deterministic
                due = last.values.map { Due(it.first, cents(it.second)) }.sortedWith(compareByDescending<Due> { it.amount }.thenComparator { a, b -> swiftOrder(a.name, b.name) })
            }
            // the cycle the user joined in expects only its part of a month's pay (`CycleBounds.share`)
            return Ledger(if (expected) cents(profile.income * share) else t.income, expected, cents(bills), cents(everyday), due, profile.investGoal,
                cents(transactions.filter { it.excluded == true && it.amount > 0 && it.settledBy == null && bounds.contains(it.date) }.fold(0.0) { a, t -> a + t.amount }),
                cents(income.filter { it.excluded == true && bounds.contains(it.date) }.fold(0.0) { a, t -> a + t.amount }))
        }
    }
}

/** Moves a category between Bills and Everyday. Only a choice that differs from the default is stored. */
fun JadeDB.settingCategoryGroup(key: String, group: Categories.Group): JadeDB {
    val g = (profile?.categoryGroups ?: emptyMap()).toMutableMap()
    if (Categories.group(key) == group) g.remove(key) else g[key] = group.raw
    return settingProfileFields(mapOf("category_groups" to if (g.isEmpty()) JsonNull else JsonObject(g.mapValues { JsonPrimitive(it.value) })))
}

/** Swift's `String <`: canonical (NFC) form compared by unicode scalar, not Kotlin's UTF-16 units. They differ on a decomposed
 *  "O\u0308" (Ö) and on characters outside the BMP; ties in "still to come" must order the same on both phones. */
internal fun swiftOrder(a: String, b: String): Int {
    val x = java.text.Normalizer.normalize(a, java.text.Normalizer.Form.NFC).codePoints().toArray()
    val y = java.text.Normalizer.normalize(b, java.text.Normalizer.Form.NFC).codePoints().toArray()
    for (i in 0 until minOf(x.size, y.size)) if (x[i] != y[i]) return x[i].compareTo(y[i])
    return x.size.compareTo(y.size)
}
