package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** The same cases as PackageBTests.swift. */
class PackageBTest {
    private fun db(profile: String, tx: String = "") =
        JadeDB.of("""{"profiles":[{"id":"p","currency":"EUR",$profile}],"transactions":[$tx],"incomes":[]}""".toByteArray())
    private fun tx(id: String, date: String, amt: Double) = """{"id":"$id","date":"$date","amount":$amt,"category":"shopping","merchant":"M"}"""
    private fun rec(s: String, e: String, budget: Double, actual: Double) = CycleRecord(s, e, budget, actual, if (actual <= budget) "under" else "over", emptyList())

    @Test fun stageWordsAtEveryBandEdge() {
        val want = listOf(
            0.0 to ("Just starting" to "Every euro you keep counts."), 0.099 to ("Just starting" to "Every euro you keep counts."),
            0.10 to ("Building up" to "A small start. Keep going."), 0.299 to ("Building up" to "A small start. Keep going."),
            0.30 to ("Under way" to "A good part of your goal is saved."), 0.549 to ("Under way" to "A good part of your goal is saved."),
            0.55 to ("Over halfway" to "More than half of your goal is saved."), 0.849 to ("Over halfway" to "More than half of your goal is saved."),
            0.85 to ("Well covered" to "At or close to your goal."), 1.0 to ("Well covered" to "At or close to your goal."),
        )
        for ((h, w) in want) assertEquals("$h", w, Savings.tier(h).title to Savings.tier(h).line)
        assertEquals(listOf("tree.t1", "tree.t2", "tree.t3", "tree.t4", "tree.t5"), listOf(0.0, 0.1, 0.3, 0.55, 0.85).map { Savings.tier(it).key })
    }

    @Test fun aRaiseIsNotShrinking() {
        val before = Savings.health(db(""""income":2300,"invest_goal":300,"cycle_day":1,"savings_extra":3000"""))
        val after = Savings.health(db(""""income":3300,"invest_goal":300,"cycle_day":1,"savings_extra":3000"""))
        assertTrue(before.net == after.net && after.h < before.h)
        assertEquals(SavingsTree.Change.same, SavingsTree.change(before.net, after.net, "EUR"))
    }

    @Test fun onePaceMessage() {
        val today = CalendarDay.ofIso("2026-11-10")!!
        val p = """"income":1000,"invest_goal":0,"cycle_day":1"""
        val now = tx("now", "2026-11-05", 400.0)
        val past = listOf("2026-08-05", "2026-09-05", "2026-10-05").mapIndexed { k, d -> tx("p$k", d, 500.0) }
        val pace = listOf(Insights.t("ins.pace.titleAhead"), Insights.t("ins.pace.titleUnder"))
        val withHistory = db(p, (listOf(now) + past).joinToString(","))
        assertEquals(Pace.Mood.slow, OverviewModel.of(withHistory, today, Instant.now(), 12)?.pace?.mood)
        assertFalse(Insights.generate(withHistory, today).any { it.title in pace })
        val fresh = db(p, now)
        assertNull(OverviewModel.of(fresh, today, Instant.now(), 12)?.pace)
        assertTrue(Insights.generate(fresh, today).any { it.title == Insights.t("ins.pace.titleAhead") })
    }

    @Test fun remindersQuoteNoAmount() {
        val zone = java.time.ZoneId.of("Europe/Vienna")
        val today = CalendarDay.ofIso("2026-11-20")!!
        val i = Nudges.Input(java.time.ZonedDateTime.of(2026, 11, 20, 10, 0, 0, 0, zone).toInstant(), zone, false, CycleRule(1), 1500.0,
            CycleDays(30, 20, 11, true, today, today), 1600.0, 10, null, emptyList(), emptyList(), "€", "Jade")
        val got = Nudges.schedule(i, { it in setOf("cycle_start", "weekly", "edge") }, Nudges.Quiet(on = false))
        assertEquals(setOf("cycl", "week", "edge"), got.map { it.id.take(4) }.toSet())
        for (n in got) assertFalse("${n.id}: ${n.body}", n.body.contains("€") || Regex("""\d""").containsMatchIn(n.body))
        assertEquals("You’re over budget this cycle — ease off where you can.", got.first { it.id == "edge" }.body)
    }

    @Test fun recapWords() {
        assertEquals("€40 under budget.", Recap.harvest(rec("2026-10-01", "2026-10-31", 1000.0, 960.0), "€")?.line)
        val h = listOf(rec("2026-09-01", "2026-09-30", 1000.0, 900.0), rec("2026-10-01", "2026-10-31", 1000.0, 1100.0))
        val streak = Recap.cards(h[1], h, emptyList(), "€", "Jade").first { it.kind == RecapCard.Kind.streak }
        assertEquals("Your streak", streak.label)
        assertEquals("New start. Your best is one cycle.", streak.line)
        assertEquals("", streak.sub)
    }
}
