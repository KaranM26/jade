package jade.core

import java.io.File
import java.time.Instant
import java.time.ZoneOffset
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// Port of HeroVectorTests.swift, reading the same hero_vectors.json: every expected number came out of web/app.html.

@Serializable private data class BoundsV(val start: String, val end: String)
@Serializable private data class DaysV(val total: Int, val passed: Int, val left: Int)
@Serializable private data class BudgetV(val income: Double, val fixed: Double, val investGoal: Double, val ccBudget: Double, val viewBudget: Double)
@Serializable private data class FreshV(val state: String, val since: String? = null, val source: String? = null, val bank: String? = null)
@Serializable private data class ConsentV(val expired: Boolean, val bank: String? = null, val date: String, val days: Int)
@Serializable private data class Expected(
    val bounds: List<BoundsV>, val days: DaysV, val budget: BudgetV, val ccTotal: Double, val remaining: Double, val incomeTotal: Double,
    val mood: String, val freshness: FreshV, val cyclesMissed: Int, val lastDay: Boolean, val emphasis: String, val consent: ConsentV? = null,
)
@Serializable private data class Input(
    val today: String, val now: String, val profile: Profile, val tx: List<Transaction>,
    val income: List<IncomeEntry>, val banks: List<BankConnection>, val lapsedSince: String? = null,
)
@Serializable private data class Case(val name: String, val why: String, val input: Input, val expected: Expected)
@Serializable private data class Vectors(val catKeys: List<String>, val vectors: List<Case>)

class HeroVectorTest {
    private val json = Json { ignoreUnknownKeys = true }
    private val v: Vectors = json.decodeFromString(File(System.getProperty("jade.vectors"), "hero_vectors.json").readText())

    @Test fun categoryKeysHaveNotDrifted() {
        // native diverges since 2026-12-14 (D-founder-24): its own standard set; gambling and gaming are legacy keys
        // that still count. What must hold: every web key is still summed natively.
        assertTrue(Categories.counted.containsAll(v.catKeys))
    }

    @Test fun everyScenarioMatchesTheShippingJs() {
        assertTrue(v.vectors.size >= 31)
        for (c in v.vectors) {
            val l = "${c.name} — ${c.why}"
            val e = c.expected
            val today = CalendarDay.ofIso(c.input.today)!!
            val budget = Budget.of(c.input.profile)
            assertEquals("$l: income", e.budget.income, budget.income, 0.0)
            assertEquals("$l: fixed", e.budget.fixed, budget.fixed, 0.0)
            assertEquals("$l: invest goal", e.budget.investGoal, budget.investGoal, 0.0)
            assertEquals("$l: ccBudget", e.budget.ccBudget, budget.ccBudget, 0.0)
            assertEquals("$l: viewBudget", e.budget.viewBudget, budget.viewBudget, 0.0)

            e.bounds.forEachIndexed { i, want ->
                val b = CycleBounds.offset(i, budget.cycleDay, today)
                assertEquals("$l: cycle -$i start", want.start, b.start.iso)
                assertEquals("$l: cycle -$i end", want.end, b.end.iso)
            }

            val bounds = CycleBounds.offset(0, budget.cycleDay, today)
            val days = CycleDays.of(bounds, true, today)
            assertEquals("$l: total", e.days.total, days.total)
            assertEquals("$l: passed", e.days.passed, days.passed)
            assertEquals("$l: left", e.days.left, days.left)

            val totals = Cycle.totals(c.input.tx, c.input.income, bounds, budget)
            // native diverges since 2026-12-14 (D-founder-24): no synthetic fixed-costs block and the plan is
            // never subtracted, so the web's blended total and its remaining are not native's numbers.
            val blended = c.input.profile.chartsIncludeFixed == true && budget.fixed > 0
            if (!blended) assertEquals("$l: cycle total", e.ccTotal, totals.spent, 0.0)
            assertEquals("$l: income total", e.incomeTotal, totals.income, 0.0)

            val remaining = roundAway((budget.viewBudget - totals.spent) * 100) / 100
            if (!blended) assertEquals("$l: remaining", e.remaining, remaining, 0.0)
            if (!blended) assertEquals("$l: mood", e.mood, HeroMood.of(days, remaining).name)

            val now = Instant.parse(c.input.now)
            val f = Freshness.evaluate(c.input.tx, c.input.banks, now)
            assertEquals("$l: freshness", e.freshness.state, f.state.name)
            assertEquals("$l: as-of", e.freshness.since, f.since)
            assertEquals("$l: rail", e.freshness.source, f.source?.name)
            assertEquals("$l: bank", e.freshness.bank, f.bank)

            assertEquals("$l: missed", e.cyclesMissed, Lapse.cyclesMissed(c.input.lapsedSince, CycleRule(budget.cycleDay), today))
            assertEquals("$l: last day", e.lastDay, days.isLastDay)
            assertEquals("$l: emphasis", e.emphasis, HeroEmphasis.of(days, now.atOffset(ZoneOffset.UTC).hour).name)

            val consent = Consent.evaluate(c.input.banks, now)
            if (e.consent == null) assertNull("$l: consent", consent) else {
                assertEquals("$l: consent expired", e.consent.expired, consent!!.state == Consent.State.expired)
                assertEquals("$l: consent bank", e.consent.bank, consent.bank)
                assertEquals("$l: consent date", e.consent.date, consent.date)
                assertEquals("$l: consent days", e.consent.days, consent.days)
            }
        }
    }

    @Test fun aDayIsItsOwnSerialRoundTrip() {
        for (iso in listOf("2026-01-01", "2026-02-28", "2028-02-29", "2028-03-01", "2026-12-31", "2027-01-01", "1999-12-31", "2100-02-28")) {
            assertEquals(iso, CalendarDay.ofSerial(CalendarDay.ofIso(iso)!!.serial).iso)
        }
    }

    @Test fun malformedDatesAreRejected() {
        for (s in listOf("", "not-a-date", "2026-13-01", "2026-00-10")) assertNull(s, CalendarDay.ofIso(s))
        assertEquals("2026-09-05", CalendarDay.ofIso("2026-09-05T09:00:00Z")?.iso)
    }

    @Test fun roundingIsAwayFromZeroNotHalfEven() {
        assertEquals(3.0, roundAway(2.5), 0.0)      // kotlin.math.round would say 2
        assertEquals(-3.0, roundAway(-2.5), 0.0)
        assertEquals("13", JSNumber.toFixed(12.5, 0))
        assertEquals("1.00", JSNumber.toFixed(1.005, 2))   // really 1.00499…
    }
}
