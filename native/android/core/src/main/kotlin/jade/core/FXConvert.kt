package jade.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlin.math.floor

/** A7: a foreign row is converted ONCE, in the store, and the original "(32906.00 INR)" kept in the name; every total then reads the converted amount. Port of FX.swift, checked against fx_vectors.json. */
object FXConvert {
    /** The one request: nothing in it but from=EUR. No amount, merchant or currency of the user's leaves the phone. */
    const val RATES_URL = "https://api.frankfurter.app/latest?from=EUR"

    /** Frankfurter's units per EUR turned into EUR per unit. Null unless more than five came back, then the static table is used. */
    fun liveMap(data: String): Map<String, Double>? {
        val o = try { Json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null } ?: return null
        val m = hashMapOf("EUR" to 1.0)
        (o["rates"] as? JsonObject)?.forEach { (k, v) -> (v as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull?.takeIf { it > 0 }?.let { m[k] = 1 / it } }
        return if (m.size > 5) m else null
    }

    private fun code(c: String?) = c?.takeIf { it.isNotEmpty() }?.uppercase()
    fun base(profileCurrency: String?) = code(profileCurrency) ?: "EUR"

    /** `amt` in `cur` to the base. Unknown on either side: unchanged. */
    fun toBase(amt: Double, cur: String?, profileCurrency: String?, live: Map<String, Double>?): Double {
        val b = base(profileCurrency); val c = code(cur) ?: b
        if (c == b) return amt
        val fx = live ?: FX.staticToEUR
        val re = fx[c]; val rb = fx[b]
        if (re == null || rb == null || re == 0.0 || rb == 0.0) return amt
        return amt * re / rb
    }

    /** `Math.round(x*100)/100`: a half goes toward +infinity. */
    fun round2(x: Double): Double { val v = x * 100; val f = floor(v); return (if (v - f >= 0.5) f + 1 else f) / 100 }

    fun toast(n: Int, profileCurrency: String?): String {
        val b = profileCurrency?.takeIf { it.isNotEmpty() } ?: "EUR"
        return when { n == 1 -> L10n.tr("Converted 1 foreign-currency entry to {0}. Amounts now count correctly.", b)
            n > 1 -> L10n.tr("Converted {0} foreign-currency entries to {1}. Amounts now count correctly.", n, b)
            else -> L10n.tr("Nothing to convert - everything is already in your base currency.") }
    }

    private val marker = Regex("""\([0-9.,]+\s[A-Z]{3}\)""")

    /** `+x||0` for a stored amount: a number, or a numeric string. Java's parser also takes "1d": Swift's does not. */
    internal fun amount(v: JsonElement?): Double {
        val p = v as? JsonPrimitive ?: return 0.0
        val d = if (p.isString) p.content.trim().let { t -> if (t.isEmpty() || t.last() in "dDfF") null else t.toDoubleOrNull() }
            else p.doubleOrNull ?: p.booleanOrNull?.let { if (it) 1.0 else 0.0 }
        return d?.takeIf { !it.isNaN() } ?: 0.0
    }

    /** True when some row is still in another currency: only then are rates asked for. */
    fun hasForeign(db: JadeDB): Boolean {
        val b = base(db.profile?.currency)
        return db.transactions.any { code(it.currency)?.let { c -> c != b } ?: false } || db.incomes.any { code(it.currency)?.let { c -> c != b } ?: false }
    }

    /** Converts every transaction and income in a currency both the rate map and the base know. Idempotent: a converted row carries the base. */
    fun normalizing(db: JadeDB, live: Map<String, Double>?): Pair<JadeDB, Int> {
        val fx = live ?: FX.staticToEUR
        var n = 0
        val out = db.edit { o ->
            val b = base(o.objs("profiles").firstOrNull()?.s("currency"))
            fun convertible(row: Map<String, JsonElement>): String? {
                val c = code((row["currency"] as? JsonPrimitive)?.takeIf { it.isString }?.content) ?: b
                return if (c != b && (fx[c] ?: 0.0) != 0.0 && (fx[b] ?: 0.0) != 0.0) c else null
            }
            o.editRows("transactions") { r ->
                val c = convertible(r) ?: return@editRows
                val amt = amount(r["amount"])
                val orig = JSNumber.toFixed(amt, 2) + " " + c
                // truncate the NAME, never the marker: the marker is what keeps this idempotent
                val m = (r["merchant"] as? JsonPrimitive)?.takeIf { it.isString }?.content ?: ""
                r["amount"] = JsonPrimitive(round2(toBase(amt, c, b, live))); r["currency"] = jstr(b)
                r["merchant"] = jstr(if (marker.containsMatchIn(m)) m else slice16(m, maxOf(10, 77 - orig.length)) + " (" + orig + ")")
                n++
            }
            o.editRows("incomes") { r ->
                val c = convertible(r) ?: return@editRows
                r["amount"] = JsonPrimitive(round2(toBase(amount(r["amount"]), c, b, live))); r["currency"] = jstr(b)
                n++
            }
        }
        return (if (n > 0) out else db) to n
    }

    /** Never cuts a surrogate pair in half. */
    private fun slice16(s: String, n: Int): String {
        if (s.length <= n) return s
        return s.substring(0, if (n > 0 && s[n - 1].isHighSurrogate()) n - 1 else n)
    }
}
