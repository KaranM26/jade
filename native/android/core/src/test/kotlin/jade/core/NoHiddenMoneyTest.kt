package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** D-founder-26 (2026-12-14): no hidden money. As NoHiddenMoneyTests (Swift) plus the changed Debts / Credits / Categorize expectations. */
class NoHiddenMoneyTest {
    private fun db(json: String) = JadeDB.of(json.toByteArray())
    private val today = CalendarDay(2026, 11, 20)

    @Test fun movedMoneyIsShownOutsideInAndOut() {
        val d = db("""{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}],
            "transactions":[{"id":"s","date":"2026-11-02","merchant":"Umbuchung Sparkonto","amount":300,"category":"other","excluded":true},
                {"id":"g","date":"2026-11-03","merchant":"Billa","amount":50,"category":"groceries"},
                {"id":"d","date":"2026-11-04","merchant":"Billa","amount":50,"category":"groceries","excluded":true,"settled_by":"r1"}],
            "incomes":[{"id":"p","date":"2026-11-01","label":"Gehalt","amount":2000},
                {"id":"t","date":"2026-11-05","label":"Übertrag","amount":100,"kind":"transfer","excluded":true}]}""")
        val b = CycleBounds.offset(0, 1, today)
        val l = Ledger.of(d.profile!!, d.transactions, d.incomes, b, null, d.categoryKeys)
        assertEquals(1950.0, l.leftOver, 0.0); assertEquals(300.0, l.movedOut, 0.0); assertEquals(100.0, l.movedIn, 0.0)
    }

    @Test fun aLoanIsMoneyIn() { assertFalse(CreditKind.debt.isExcluded); assertTrue(CreditKind.transfer.isExcluded) }

    @Test fun theRepairUnhidesLoansAndRepaymentsOnly() {
        val d = db("""{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}],
            "transactions":[{"id":"r","date":"2026-11-02","merchant":"Sister","amount":200,"category":"debt_repayments","excluded":true,"debt_linked":"d1"},
                {"id":"s","date":"2026-11-02","merchant":"Umbuchung Sparkonto","amount":300,"category":"other","excluded":true}],
            "incomes":[{"id":"l","date":"2026-11-01","label":"Kredit","amount":1000,"kind":"debt","excluded":true},
                {"id":"t","date":"2026-11-05","label":"Übertrag","amount":100,"kind":"transfer","excluded":true}]}""")
        val f = d.unhidingLoansAndRepayments()
        assertEquals(null, f.transactions.first { it.id == "r" }.excluded); assertEquals(null, f.incomes.first { it.id == "l" }.excluded)
        assertEquals(true, f.transactions.first { it.id == "s" }.excluded); assertEquals(true, f.incomes.first { it.id == "t" }.excluded)
        assertTrue(f.unhidingLoansAndRepayments().plaintext.contentEquals(f.plaintext))
    }

    private fun debtDB(fixed: String = "[]", owed: Boolean = false, tx: String = "[]", inc: String = "[]") =
        db("""{"profiles":[{"id":"p","income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","fixed_expenses":$fixed}],"transactions":$tx,"incomes":$inc,
            "debts":[{"id":"d1","label":"Sister","principal":500,"balance":500,"linked_keys":["${Corrections.key("Sister")}"],"link_repay":true,"direction":"${if (owed) "owed" else "owe"}"}]}""")
    private fun spent(d: JadeDB) = Cycle.totals(d.transactions, d.incomes, CycleBounds.offset(0, 1, today), Budget.of(d.profile!!), d.categoryKeys).spent
    private val sis = """[{"id":"1","date":"2026-11-05","amount":200,"category":"other","merchant":"Sister"}]"""

    @Test fun aRepaymentIsNeverHiddenByAPlannedBill() {
        for (fx in listOf("[]", """[{"label":"Sister","amount":200}]""", """[{"label":"Sister","amount":160}]""", """[{"label":"Sister rent","amount":200}]""")) {
            val o = debtDB(fx, tx = sis).applyingDebtLinks()
            assertNotEquals(true, o.transactions[0].excluded); assertEquals("d1", o.transactions[0].debtLinked)
            assertEquals(200.0, spent(o), 0.0); assertEquals(300.0, o.debts[0].balance, 0.0)
        }
    }

    @Test fun linkedMoneyInIsCountedAndFiledAsDebt() {
        val back = debtDB(inc = """[{"id":"i1","date":"2026-10-06","amount":80,"label":"Sister"}]""").applyingDebtLinks()
        assertNotEquals(true, back.incomes[0].excluded); assertEquals("d1", back.incomes[0].debtLinked); assertEquals("debt", back.incomes[0].kind)
        assertEquals(580.0, back.debts[0].balance, 0.0)
    }

    @Test fun categorizeSummaryWording() {
        assertTrue(Categorize.Summary(excluded = 1).sentence("Jade").contains("1 moved (own transfers, covered card bills)"))
    }
}
