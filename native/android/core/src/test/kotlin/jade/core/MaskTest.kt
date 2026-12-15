package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The cases of PseudonymiseTests.swift that do not need Apple's tagger. */
class MaskTest {
    private fun db(rules: String = """{"billa":"groceries"}""") = JadeDB.of("""
        {"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","display_name":"Joren Ostrow","fixed_expenses":[{"label":"Rent to Hans Müller","amount":700}],"merchant_rules":$rules}],
         "transactions":[{"id":"t1","date":"2026-10-03","merchant":"BILLA 1234","amount":20,"category":"groceries"},{"id":"t2","date":"2026-10-04","merchant":"Müller","amount":9,"category":"other"},{"id":"t3","date":"2026-10-05","merchant":"Annahof Café","amount":6,"category":"other"}],
         "incomes":[{"id":"i1","date":"2026-10-02","amount":50,"label":"Lukas Steiner","kind":"debt"},{"id":"i2","date":"2026-10-06","amount":75,"label":"Lukas Steiner"}],
         "debts":[{"id":"d1","label":"Anna Huber","principal":300,"balance":200}]}""".toByteArray())

    @Test fun roundTrip() { val m = Mask(db())
        for (s in listOf("Joren Ostrow owes Anna Huber €200 and Lukas Steiner paid €50", "Rent 700, Anna Huber, Anna Huber again; Billa 12.40", "Transfer from Lukas Steiner, fine", "no names at all: 1,234.56 € on groceries")) {
            val x = m.mask(s); for (n in listOf("Joren Ostrow", "Anna Huber", "Lukas Steiner")) assertFalse(x, n in x); assertEquals(s, m.unmask(x)) } }
    @Test fun placeholders() { val m = Mask(db())
        assertEquals("[You], [Person 1], [Person 2], [Person 1], [You]", m.mask("Joren Ostrow, Anna Huber, Lukas Steiner, Anna Huber, Ostrow"))
        assertEquals("[Person 1]", m.mask("anna huber")); assertEquals("[Person 2]", m.mask("LUKAS STEINER"))
        assertEquals("You owe Anna Huber €200", m.unmask("You owe [Person 1] €200")); assertEquals("[Person 9] is not ours", m.unmask("[Person 9] is not ours")) }
    @Test fun order() { val m = Mask(db(), extra = listOf("what does Lukas Steiner owe, and Anna?"))
        assertEquals("[Person 2] and [Person 1]", m.mask("Anna Huber and Lukas Steiner")); assertEquals("[Person 2]", m.mask("anna")) }
    @Test fun wholeWordsAndKnownMerchants() { val m = Mask(db("""{"billa":"groceries","annahof":"eating_out"}"""))
        assertEquals("Annahof Café", m.mask("Annahof Café")); assertEquals("[Person 1] at Annahof Café", m.mask("Anna Huber at Annahof Café"))
        assertEquals("BILLA 1234", m.mask("BILLA 1234")) }
    @Test fun identifiers() { val m = Mask(null)
        val s = m.mask("IBAN AT61 1904 3002 3457 3201, card 4111 1111 1111 1111, mail hans@example.com, tel +43 660 1234567, lives at Hauptstraße 12 and 221 Baker Street, ****4821")
        for (l in listOf("AT61", "4111", "hans@", "660 1234567", "Hauptstraße", "Baker", "4821")) assertFalse(s, l in s)
        for (t in listOf("[IBAN]", "[CARD]", "[EMAIL]", "[PHONE]", "[ADDRESS]")) assertTrue(s, t in s)
        assertEquals(s, m.unmask(s)); assertEquals("Spar 12,40 on 2026-10-03, 1,234.56", m.mask("Spar 12,40 on 2026-10-03, 1,234.56")) }
    @Test fun aListedNameIsFoundWithoutAnyData() { val m = Mask(null, extra = listOf("Did I pay Maria Gonzalez back?")); val x = m.mask("Maria Gonzalez sent 20")
        assertFalse(x, "Gonzalez" in x); assertEquals("Maria Gonzalez sent 20", m.unmask(x)) }
    @Test fun aNameInAFencedBlockStaysParseable() { val d = JadeDB.of("""{"profiles":[],"transactions":[],"incomes":[],"debts":[{"id":"a","label":"Anna \"Annie\" Huber","principal":1,"balance":1}]}""".toByteArray())
        val m = Mask(d); m.mask("Anna \"Annie\" Huber"); assertTrue(m.unmask("```json\n{\"n\":\"[Person 1]\"}\n```").contains("Anna \\\"Annie\\\" Huber")) }
}
