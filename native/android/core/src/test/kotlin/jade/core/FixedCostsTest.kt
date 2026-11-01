package jade.core

import org.junit.Assert.assertEquals
import org.junit.Test

class FixedCostsTest {
    @Test fun thePreviewIsWhatGetsStored() {
        val d = Onboarding.Draft(income = 2600.0, stability = "steady", fixed = listOf(FixedExpense(" Rent ", 780.0), FixedExpense("  ", 9.0), FixedExpense(" ", 0.0)))
        val p = Onboarding.finish(d, JadeDB.empty(), CalendarDay(2026, 11, 1)).profile!!
        assertEquals(listOf(FixedExpense("Rent", 780.0), FixedExpense("Fixed cost", 9.0)), p.fixedExpenses)
        assertEquals(Onboarding.cycleBudget(d), Budget.of(p).viewBudget, 1e-9)
    }
}
