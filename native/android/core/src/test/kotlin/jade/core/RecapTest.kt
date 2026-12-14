package jade.core

import java.io.File
import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlinx.serialization.Serializable

// Port of RecapTests.swift, on the same vectors (the real JS).

class RecapTest {
    private val now = Instant.parse("2026-10-22T12:00:00Z")
    private fun bounds(s: String, e: String) = CycleBounds(CalendarDay.ofIso(s)!!, CalendarDay.ofIso(e)!!)
    private fun rec(budget: Double, actual: Double) = CycleRecord("2026-09-15", "2026-10-14", budget, actual, if (actual <= budget) "under" else "over", emptyList())
    private fun budget(income: Double) = Budget.of(Profile(income, 0.0, 15, currency = "EUR"))

    @Serializable private data class Cyc(val start: String, val end: String)
    @Serializable private data class Card(val kind: String, val label: String, val big: String, val tone: String, val line: String, val sub: String)
    @Serializable private data class Expect(val history: List<CycleRecord>, val closed: List<String?>, val pending: String? = null, val streak: Map<String, Int>, val cards: List<Card>)
    @Serializable private data class Scenario(val name: String, val budget: Double, val seen: String? = null, val history: List<CycleRecord>, val cycles: List<Cyc>, val tx: List<Transaction>, val expect: Expect)
    @Serializable private data class VectorFile(val scenarios: List<Scenario>)

    @Test fun everyScenarioMatchesTheRealJs() {
        val j = Json { ignoreUnknownKeys = true; explicitNulls = false }
        val f = j.decodeFromString(VectorFile.serializer(), File(System.getProperty("jade.vectors"), "recap_vectors.json").readText())
        assertTrue(f.scenarios.isNotEmpty())
        for (s in f.scenarios) {
            val b = budget(s.budget)
            var history = s.history
            val closed = mutableListOf<String?>()
            for (c in s.cycles) {
                val r = if (history.any { it.start == c.start }) null else Recap.close(bounds(c.start, c.end), s.tx, emptyList(), b, Categories.builtIn, now)
                if (r != null) history = history + r
                closed.add(r?.start)
            }
            history = history.sortedBy { it.start }
            assertEquals(s.name, s.expect.closed, closed)
            assertEquals(s.name, s.expect.history.size, history.size)
            for ((a, w) in history.zip(s.expect.history)) {
                assertEquals(s.name, listOf(w.start, w.end, w.verdict), listOf(a.start, a.end, a.verdict))
                assertTrue("${s.name}: ${a.actual} vs ${w.actual}", abs(a.budget - w.budget) < 1e-9 && abs(a.actual - w.actual) < 1e-9)
                assertEquals(s.name, w.top.map { it.category }, a.top.map { it.category })
                assertTrue(s.name, a.top.zip(w.top).all { (x, y) -> abs(x.amount - y.amount) < 1e-9 })
            }
            val st = Recap.streak(history)
            assertEquals(s.name, listOf(s.expect.streak["current"], s.expect.streak["best"], s.expect.streak["total"]), listOf(st.current, st.best, st.total))
            val p = Recap.pending(history, s.seen)
            assertEquals(s.name, s.expect.pending, p?.start)
            val cards = p?.let { Recap.cards(it, history, s.tx, "€", "Jade") } ?: emptyList()
            assertEquals(s.name, s.expect.cards.size, cards.size)
            for ((a, w) in cards.zip(s.expect.cards)) {
                assertEquals(s.name, listOf(NativeWording.recap(w.label), w.big, w.tone, NativeWording.recapSub(w.sub, w.line)), listOf(a.label, a.big, a.tone.name, a.sub))
                // native fix: the web pads a short top list with "—"
                if (w.line.contains("—") && w.line.startsWith("Your three")) assertEquals(s.name, "Your biggest was Shopping.", a.line) else assertEquals(s.name, NativeWording.recap(w.line), a.line)
            }
        }
    }

    @Test fun blendedFixedCostsCountOnBothSidesOfTheVerdict() {
        val b = Budget.of(Profile(1000.0, 0.0, 15, listOf(FixedExpense("Rent", 600.0)), chartsIncludeFixed = true))
        val txs = (1..5).map { Transaction("t$it", "2026-09-2$it", 90.0, "shopping", "Zara") }
        val r = Recap.close(bounds("2026-09-15", "2026-10-14"), txs, emptyList(), b, Categories.builtIn, now)!!
        // D-founder-24 (2026-12-14): no synthetic fixed block in any total; the rent is a plan, not a payment
        assertEquals(listOf(1000.0, 450.0), listOf(r.budget, r.actual))
        assertEquals("under", r.verdict)
    }

    @Test fun bootCloseIsIdempotentAndThreeCyclesLateIsOneRecap() {
        val today = CalendarDay(2026, 10, 22)
        val rows = listOf("07", "08", "09").flatMapIndexed { i, m -> (16..20).map { d -> """{"id":"$m$d","date":"2026-$m-$d","merchant":"BILLA","amount":${20 + i * 30},"category":"groceries"}""" } }
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":300,"invest_goal":0,"cycle_day":15,"currency":"EUR"}],"transactions":[${rows.joinToString(",")}],"incomes":[],"cycle_history":[]}""".toByteArray())
        val once = db.closingPastCycles(today, now)
        assertEquals(listOf("2026-07-15", "2026-08-15", "2026-09-15"), once.cycleHistory.map { it.start })
        assertEquals(listOf("under", "under", "over"), once.cycleHistory.map { it.verdict })   // 100, 250, 400 against 300
        assertEquals("2026-10-22T12:00:00Z", once.cycleHistory[0].closedAt)
        assertEquals("2026-09-15", Recap.pending(once.cycleHistory, null)?.start)
        assertNull(Recap.pending(once.cycleHistory, "2026-09-15"))
        assertArrayEquals(once.plaintext, once.closingPastCycles(today, now).plaintext)
        assertEquals(Streak(0, 2, 3), Recap.streak(once.cycleHistory))
    }

    @Test fun oneMoodPerCycleAndASecondTapCorrectsIt() {
        val t = CalendarDay(2026, 10, 22)
        val a = JadeDB.of("""{"profiles":[],"transactions":[]}""".toByteArray()).savingMood(2, "2026-09-15", t).savingMood(4, "2026-09-15", t).savingMood(5, "2026-08-15", t)
        assertEquals(listOf(4, 5), a.moodLog.map { it.mood })
        assertEquals("2026-09-15", a.moodLog[0].cycle)
    }

    @Test fun harvestsOnlyWhatThereIsToBank() {
        assertEquals(Harvest(1, "€10 under budget."), Recap.harvest(rec(1000.0, 990.0), "€"))
        assertEquals(2, Recap.harvest(rec(1000.0, 900.0), "€")?.coins)
        assertEquals(3, Recap.harvest(rec(1000.0, 899.0), "€")?.coins)
        assertEquals(5, Recap.harvest(rec(1485.0, 185.99), "€")?.coins)
        assertNull(Recap.harvest(rec(1000.0, 1001.0), "€"))
        assertNull(Recap.harvest(rec(1000.0, 1000.0), "€"))
        assertNull(Recap.harvest(rec(1000.0, 999.5), "€"))
    }

    @Test fun germanSlotsAreAllFilled() {
        L10n.language = "de"
        try {
            val r = CycleRecord("2026-09-15", "2026-10-14", 1000.0, 400.0, "under", listOf(CycleRecord.Top("shopping", 300.0), CycleRecord.Top("groceries", 100.0)))
            val before = r.copy(start = "2026-08-15", top = listOf(CycleRecord.Top("shopping", 100.0)))
            val txs = (1..6).map { Transaction("t$it", "2026-09-2$it", 9.0, "shopping", "Zara") }
            val text = Recap.cards(r, listOf(before, r), txs, "€", "Jade").flatMap { listOf(it.label, it.line, it.sub) } + Recap.harvest(r, "€")!!.line
            assertTrue(text.toString(), text.none { it.contains("{") })
            assertTrue(text.toString(), text.contains("Du hast €600 unter dem Plan abgeschlossen."))
            assertTrue(text.toString(), text.contains("Zara hat dir 6-mal etwas abgebucht — insgesamt €54."))
        } finally { L10n.language = "en" }
    }
}
