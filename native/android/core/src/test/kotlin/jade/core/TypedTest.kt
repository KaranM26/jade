package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The same values as TypedTests.swift. */
class TypedTest {
    @Test fun amounts() {
        val v = listOf("2600" to 2600.0, "2.600" to 2600.0, "2,600" to 2600.0, "1.200,50" to 1200.5, "1,200.50" to 1200.5,
            "12,50" to 12.5, "12.50" to 12.5, "2 600" to 2600.0, "€2.600" to 2600.0, "1'200" to 1200.0,
            "0,5" to 0.5, ".5" to 0.5, "" to 0.0, "abc" to 0.0, "-240" to 0.0, "(240)" to 0.0)
        for ((s, x) in v) assertEquals(s, x, Typed.amount(s), 0.0)
    }
    @Test fun signed() {
        assertEquals(-240.0, Typed.signed("-240"), 0.0)
        assertEquals(-240.0, Typed.signed("−240"), 0.0)
        assertEquals(-240.0, Typed.signed("(240)"), 0.0)
        assertEquals(1200.5, Typed.signed("1.200,50"), 0.0)
        assertEquals(0.0, Typed.signed(""), 0.0)
    }
    @Test fun days() {
        assertEquals(14, Typed.days("14"))
        assertNull(Typed.days("9999999999999999999999999"))
        assertNull(Typed.days(""))
        assertEquals(7, Typed.days("7 days"))
    }
    @Test fun prefillReadsBack() {
        for (x in listOf(1.125, 12.345, 999.999, 0.125, 2600.0, 1200.5, -240.0, 0.0)) assertEquals("$x", cents(x), Typed.signed(Typed.prefill(x)), 0.0)
        assertEquals("1.13", Typed.prefill(1.125))
        assertEquals("2600", Typed.prefill(2600.0))
    }
}
