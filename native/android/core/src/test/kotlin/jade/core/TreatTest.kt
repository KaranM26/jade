package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.ZoneOffset

class TreatTest {
    private val ask = Treat.Ask(120, 10.0, emptyList())
    private fun row(id: String, amt: Double) = """{"id":"$id","date":"2026-10-16","amount":$amt,"merchant":"m","category":"eating_out"}"""

    @Test fun aRefundIsNeverTheGuiltFreeRow() {
        val db = JadeDB.of("""{"profiles":[],"transactions":[${row("back", -9.0)},${row("t", 9.0)}]}""".toByteArray())
        val r = Treat.Record(java.time.Instant.parse("2026-10-16T10:00:00Z").toEpochMilli().toDouble(), "2026-10-01", "eating_out", 10.0)
        assertEquals("t", Treat.absolution(r, db.transactions, ZoneOffset.UTC))
    }

    @Test fun cleanChecksEveryField() {
        val s = Treat.clean(Treat.Raw("A slice", "not emoji", 99.0, "one two three four five six seven eight nine ten eleven twelve thirteen", "casino"), ask)!!
        assertEquals("🎁", s.emoji); assertEquals(10.0, s.estPrice, 0.0); assertEquals("eating_out", s.category)
        assertEquals("one two three four five six seven eight nine ten eleven twelve", s.reason)
        assertEquals("🍕", Treat.clean(Treat.Raw("A slice", "🍕", 4.5, "", "eating_out"), ask)!!.emoji)
        assertNull(Treat.clean(Treat.Raw("", "🍕", 4.5, "", null), ask))
        assertNull(Treat.parse("""{"treat":{"treat":null}}""", ask)); assertNull(Treat.parse("""{"treat":null}""", ask))
    }
}
