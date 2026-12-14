package jade.core

import kotlin.math.max

/** What a person typed into a number field, read the same way on both platforms (iOS: Typed.swift). */
object Typed {
    /** An amount that is never below zero (income, costs, prices, repayments): a typed minus gives 0. */
    fun amount(s: String): Double = max(0.0, StatementImport.amount(s) ?: 0.0)
    /** The one field where a minus is real: a bank balance adjustment. */
    fun signed(s: String): Double = StatementImport.amount(s) ?: 0.0
    /** Whole days from a digits-only field; null when empty or too long to be a number. */
    fun days(s: String): Int? = s.filter { it in '0'..'9' }.toIntOrNull()
    /** Text to put back in a field: rounded to cents, so it reads back the same (1.125 would read as 1125). */
    fun prefill(x: Double): String = JSNumber.string(cents(x))
}
