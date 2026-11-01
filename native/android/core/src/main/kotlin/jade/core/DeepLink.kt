package jade.core

/**
 * A5: `com.karan.finly://add-expense?amount=12,50&note=Coffee`. A link is third-party input: it only ever PRE-FILLS the add sheet, never writes.
 * For money, an amount landing unseen is the wrong default, and anything can open a URL. Port of DeepLink.swift; the app hands in the parsed URL.
 */
data class ExpenseLink(val amount: Double?, val note: String) {
    companion object {
        const val SCHEME = "com.karan.finly"
        private val plain = Regex("""^\d{1,10}(\.\d{1,2})?$""")

        fun parse(scheme: String?, host: String?, query: Map<String, String>, currency: String? = null): ExpenseLink? {
            if (scheme?.lowercase() != SCHEME || host?.lowercase() != "add-expense") return null
            val q = query.entries.reversed().associate { it.key.lowercase() to it.value }
            return ExpenseLink(q["amount"]?.let { amount(it, currency) }, note(q["note"] ?: q["merchant"] ?: ""))
        }

        /** "12,50" and "12.50" are both twelve fifty; anything not a plain positive amount under a million is dropped, not guessed. */
        fun amount(raw: String, currency: String? = null): Double? {
            var s = raw.trim { it == ' ' || it == '\t' }
            if (s.count { it == ',' } == 1 && '.' !in s) s = s.replace(',', '.')
            if (!plain.matches(s)) return null
            return s.toDouble().takeIf { it > 0 && it < FX.threshold(1_000_000.0, currency) }
        }

        /** Printable text only, one line, at most 80 characters. */
        fun note(raw: String) = raw.filter { !Character.isISOControl(it) }.trim().take(80)
    }
}
