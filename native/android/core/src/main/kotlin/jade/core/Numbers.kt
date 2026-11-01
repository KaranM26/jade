package jade.core

import java.math.BigDecimal
import java.math.RoundingMode
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow

/**
 * Swift's `round()`: a half goes away from zero. NOT `kotlin.math.round`, which rounds a half to even
 * (2.5 → 2) and would put a cycle total a cent out. Every rounding ported from Swift goes through here.
 */
internal fun roundAway(x: Double): Double = if (x < 0) -floor(-x + 0.5) else floor(x + 0.5)

internal fun cents(x: Double): Double = roundAway(x * 100) / 100

object JSNumber {
    /** `String(x)`: no ".0" on a whole number. */
    fun string(x: Double): String = if (x == floor(x) && abs(x) < 1e15) x.toLong().toString() else x.toString()
    /** `Number.prototype.toFixed`: an exact tie goes to the larger magnitude, on the double's exact expansion. */
    fun toFixed(x: Double, digits: Int): String {
        val s = BigDecimal(abs(x)).setScale(digits, RoundingMode.HALF_UP).toPlainString()
        return if (x < 0) "-$s" else s
    }
}

object Money {
    /**
     * On screen, numbers follow the phone's format ("€1.560" in Germany, "€1,560" in the US): the app sets this at launch. The rounding stays
     * the web's toFixed; only the separators change. Left null (tests, the AI's context, backups, matching keys), the web's plain "1560.50".
     */
    @Volatile var locale: java.util.Locale? = null

    fun num(v: Double, digits: Int = 0): String {
        val plain = JSNumber.toFixed(v, digits)
        val l = locale ?: return plain
        return java.text.NumberFormat.getNumberInstance(l).apply { minimumFractionDigits = digits; maximumFractionDigits = digits }.format(java.math.BigDecimal(plain))
    }

    fun text(v: Double, currency: String, digits: Int = 0): String {
        val neg = v < 0 && JSNumber.toFixed(abs(v), digits).toDouble() != 0.0
        return (if (neg) "−" else "") + currency + num(abs(v), digits)
    }

    private val symbols = mapOf(
        "EUR" to "€", "USD" to "$", "GBP" to "£", "CHF" to "CHF ", "SEK" to "kr ", "DKK" to "kr ", "NOK" to "kr ", "PLN" to "zł ",
        "CZK" to "Kč ", "HUF" to "Ft ", "RON" to "lei ", "ISK" to "kr ", "CAD" to "$", "AUD" to "$", "INR" to "₹",
    )
    fun symbol(code: String?): String = symbols[code] ?: ((code ?: "EUR") + " ")
}

object FX {
    /** Rough EUR per unit, used when live rates cannot be had. */
    val staticToEUR = mapOf(
        "EUR" to 1.0, "USD" to 0.92, "GBP" to 1.17, "CHF" to 1.06, "SEK" to 0.088, "DKK" to 0.134, "NOK" to 0.086, "PLN" to 0.23,
        "CZK" to 0.040, "HUF" to 0.0025, "RON" to 0.20, "ISK" to 0.0068, "CAD" to 0.68, "AUD" to 0.61, "INR" to 0.011,
        "BGN" to 0.51, "HRK" to 0.133, "TRY" to 0.028, "JPY" to 0.0060,
        "HKD" to 0.118, "CNY" to 0.127, "NZD" to 0.55, "SGD" to 0.68, "KRW" to 0.00067, "TWD" to 0.028, "BRL" to 0.165, "MXN" to 0.05,
    )

    /** A euro threshold, rounded: Swift's `Int(x.rounded())`. */
    internal fun thresholdInt(eur: Double, currency: String?) = roundAway(threshold(eur, currency)).toInt()

    /** `amt` in `from` → `to`; null when a rate is missing. The live map first, the static table for a code it lacks. */
    fun convert(amt: Double, from: String, to: String, live: Map<String, Double>?): Double? {
        val f = from.takeIf { it.isNotEmpty() }?.uppercase() ?: return null
        val t = to.takeIf { it.isNotEmpty() }?.uppercase() ?: return null
        if (f == t) return amt
        fun rate(c: String) = listOfNotNull(live?.get(c), staticToEUR[c]).firstOrNull { it > 0 }
        val rf = rate(f) ?: return null
        val rt = rate(t) ?: return null
        return amt * rf / rt
    }

    /** A euro threshold in `currency`, to two significant figures. EUR or unknown is unchanged. */
    fun threshold(eur: Double, currency: String?): Double {
        val c = currency?.takeIf { it.isNotEmpty() }?.uppercase() ?: return eur
        val r = staticToEUR[c]
        if (c == "EUR" || r == null || r <= 0 || eur <= 0) return eur
        val v = eur / r
        val e = floor(log10(v)).toInt() - 1
        return if (e >= 0) roundAway(v / 10.0.pow(e)) * 10.0.pow(e) else roundAway(v * 10.0.pow(-e)) / 10.0.pow(-e)
    }
}
