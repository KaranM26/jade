package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// Ports of HistoryCardsTests and the DeepLink rules. Voice wording against OverviewModel.
class CardsAndLinksTest {
    @Test fun historyStandardIsTodaysLayout() = assertEquals(CardLayout.history, CardLayout.of(CardLayout.history).visible)
    @Test fun hideMoveAndRoundTrip() {
        val c = CardLayout.of(CardLayout.history).toggled("compare").moved(6, -1)
        assertEquals(listOf("overTime", "incomeVsSpending", "cycle", "whereItGoes", "transactions", "byMerchant"), c.visible)
        assertEquals(c, CardLayout.of(CardLayout.history, c.json()))
        val odd = CardLayout.of(CardLayout.history, """{"order":["transactions","weather"],"off":["cycle"]}""")
        assertEquals("transactions", odd.order.first()); assertEquals(7, odd.order.size); assertEquals(false, odd.isOn("cycle"))
        assertEquals(CardLayout.history, CardLayout.of(CardLayout.history, "not json").order)
        assertEquals(c, c.moved(0, -1)); assertEquals(c, c.moved(6, 1))
    }
    @Test fun aLinkOnlyPrefillsAndDropsWhatItCannotRead() {
        assertEquals(ExpenseLink(12.5, "Coffee"), ExpenseLink.parse("com.karan.finly", "add-expense", mapOf("amount" to "12,50", "note" to "Coffee")))
        assertEquals(ExpenseLink(12.5, "Zara"), ExpenseLink.parse("COM.KARAN.FINLY", "ADD-EXPENSE", mapOf("AMOUNT" to "12.50", "merchant" to "Zara")))
        assertNull(ExpenseLink.parse("https", "add-expense", emptyMap())); assertNull(ExpenseLink.parse("com.karan.finly", "other", emptyMap()))
        for (bad in listOf("-5", "0", "1e3", "12.345", "1,000.50", "1.000,50", "abc", "", "1000000")) assertNull(bad, ExpenseLink.amount(bad))
        assertEquals("ab", ExpenseLink.note(" a\nb\t "))
        assertEquals(80, ExpenseLink.note("x".repeat(99)).length)
    }
    @Test fun voiceSaysWhatTheHeroSays() {
        val p = Profile(1000.0, 0.0, 1, currency = "EUR"); val t = CalendarDay(2026, 10, 21)
        val now = java.time.Instant.parse("2026-10-21T10:00:00Z")
        fun m(a: Double) = OverviewModel(p, listOf(Transaction("t", "2026-10-20", a, "other", "x", source = "manual")), emptyList(), emptyList(), t, now, 10)
        assertEquals("€600 left for 11 days, about €55 a day.", Voice.safeToSpend(m(400.0), "Jade"))
        assertEquals("You’re €100 over budget, with 11 days to go.", Voice.safeToSpend(m(1100.0), "Jade"))
        assertEquals("Jade is locked. Open it to see your numbers.", Voice.closed(Voice.Closed.locked, "Jade"))
    }
}
