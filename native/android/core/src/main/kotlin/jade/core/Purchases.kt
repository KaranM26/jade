package jade.core

/** A list row: a plain transaction, or a whole split receipt standing for its rows. `parts` is how many categories it spans. */
data class PurchaseRow(val tx: Transaction, val parts: Int)

internal fun centsInt(x: Double): Long = roundAway(x * 100).toLong()

object Purchases {
    /** Flow 12: a split receipt is one visit. */
    fun visitKey(t: Transaction) = t.receiptId?.let { "receipt:$it" } ?: t.id

    /** One row per `receipt_id`, where its first row appears: its amount the total, its category the biggest share. */
    fun collapse(rows: List<Transaction>): List<PurchaseRow> {
        val by = rows.filter { it.receiptId != null }.groupBy { it.receiptId!! }
        val seen = mutableSetOf<String>()
        val out = mutableListOf<PurchaseRow>()
        for (t in rows) {
            val r = t.receiptId
            val g = r?.let { by[it] }
            if (r == null || g == null) { out.add(PurchaseRow(t, 1)); continue }
            if (!seen.add(r)) continue
            out.add(PurchaseRow(t.copy(
                amount = g.sumOf { centsInt(it.amount) } / 100.0,
                category = g.maxByOrNull { it.amount }?.category ?: t.category,
                excluded = if (g.all { it.excluded == true }) true else null,
            ), g.size))
        }
        return out
    }
}
