package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/** Ports DebtsCrowdTests' crowd cases, plus Android's stricter rule that a key the tagger reads a person in never leaves. */
class CrowdTest {
    private val now = Instant.ofEpochSecond(2_000_000_000)
    private fun db(tx: String, inc: String = "", profile: String = "") = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"display_name":"Joren Ostrow"$profile}],"transactions":[$tx],"incomes":[$inc]}""".toByteArray())

    @Test fun cache() {
        val d = db("""{"id":"a","date":"2026-10-01","merchant":"Fressnapf 123","amount":20,"category":"other"}""")
        val cached = d.storingCrowd(mapOf("fressnapf" to "shopping"), listOf("fressnapf", "ab", "nowhere"), now)
        assertEquals("shopping", cached.crowdCategory("fressnapf", now)); assertNull(cached.crowdCategory("nowhere", now))
        assertEquals(listOf("new shop"), cached.crowdStale(listOf("fressnapf", "nowhere", "ab", "new shop"), now))
        assertEquals(listOf("nowhere"), cached.crowdStale(listOf("nowhere"), now.plusSeconds(8 * 86_400)))
        assertNull(cached.crowdCategory("fressnapf", now.plusSeconds(31 * 86_400)))
        val (placed, n) = cached.applyingCrowd(now)
        assertEquals(Corrections.key("Fressnapf 123"), "fressnapf"); assertEquals(1, n); assertEquals("shopping", placed.transactions[0].category); assertTrue(placed.profile?.merchantRules.isNullOrEmpty())
        assertNull(d.storingCrowd(mapOf("x shop" to "crypto"), listOf("x shop"), now).crowdCategory("x shop", now))
    }

    @Test fun contributable() {
        val d = db("""{"id":"r","date":"2026-10-12","merchant":"Lisa Berg","amount":-10,"category":"eating_out","kind":"repaid"}""", """{"id":"i","date":"2026-10-01","amount":2600,"label":"GEHALT FIRMA"}""", ""","credit_rules":{"tom weber":"debt"}""")
        val items = listOf("billa" to "groceries", "ab" to "groceries", "zara" to "other", "my pets" to "pets", "lisa berg" to "eating_out", "gehalt firma" to "shopping", "tom weber" to "gifting", "joren ostrow" to "shopping", "billa" to "groceries")
        assertEquals(listOf("billa"), d.contributable(items).map { it.first })
        assertTrue(d.settingSharesMerchants(false).contributable(items).isEmpty())
    }

    @Test fun aPersonNeverLeaves() {
        val sent = arrayListOf<String>()
        val store = InMemorySessionStore().apply { save(CloudSession("a", "r", Long.MAX_VALUE, "u")) }
        val client = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), store, Transport { r -> sent.add(r.body ?: ""); HttpReply(200, """{"mappings":{"billa":"groceries"}}""") })
        val tagger = { t: String -> if (t.contains("huber")) listOf(0..4) else emptyList() }
        val d = db("")
        val out = Crowd.lookup(listOf("billa", "anna huber"), d, client, tagger, now)
        assertEquals(1, sent.size); assertTrue(sent[0].contains("billa")); assertTrue(!sent[0].contains("huber"))
        assertEquals("groceries", out.crowdCategory("billa", now)); assertTrue("anna huber" !in out.crowdEntries)
        sent.clear()
        Crowd.contribute(listOf("anna huber" to "gifting", "zara" to "shopping"), d, client, tagger)
        assertTrue(sent[0].contains("zara") && !sent[0].contains("huber"))
    }
}

/** The real `makeDemoSb` answers, frozen at the vector's date. Vector AAPL and NVDA quotes predate Demo.swift's 2026-10-27 listing currencies, which win. */
class AiProseTest {
    private val v = kotlinx.serialization.json.Json.parseToJsonElement(java.io.File(System.getProperty("jade.vectors"), "demo_vectors.json").readText()) as kotlinx.serialization.json.JsonObject
    /** 212 and 212.0 are one number: JSON keeps each literal, JS printed the short one. */
    private fun canon(e: kotlinx.serialization.json.JsonElement): Any? = when (e) {
        is kotlinx.serialization.json.JsonObject -> e.mapValues { canon(it.value) }
        is kotlinx.serialization.json.JsonArray -> e.map(::canon)
        is kotlinx.serialization.json.JsonPrimitive -> if (e.isString) e.content else e.content.toDoubleOrNull() ?: e.content
    }
    @Test fun demoAnswers() {
        val aft = v["afternoon"] as kotlinx.serialization.json.JsonObject; val today = CalendarDay.ofIso((aft["at"] as kotlinx.serialization.json.JsonPrimitive).content.take(10))!!
        for (c in aft["calls"] as kotlinx.serialization.json.JsonArray) {
            val o = c as kotlinx.serialization.json.JsonObject; val name = (o["name"] as kotlinx.serialization.json.JsonPrimitive).content
            if (name == "bank") continue   // native says why it cannot, deliberately
            var want = o["data"]!!; if (name == "quotes") want = kotlinx.serialization.json.Json.parseToJsonElement(want.toString().replace(Regex("(\"(?:AAPL|NVDA)\":\\{[^}]*\"currency\":)\"EUR\""), "$1\"USD\""))
            assertEquals(name + " " + o["body"], canon(want), canon(DemoAI.answer(name, o["body"]!!, today)))
        }
    }
    @Test fun summaryCacheRules() {
        val t = CalendarDay.ofIso("2026-10-20")!!; val c = CycleSummary.Cached("2026-10-20", "2026-10-01", 100.0, "ok", 0.0)
        assertEquals(c, CycleSummary.valid(c, t, "2026-10-01", 100.9)); assertNull(CycleSummary.valid(c, t, "2026-10-01", 101.5)); assertNull(CycleSummary.valid(c, CalendarDay.ofIso("2026-10-21")!!, "2026-10-01", 100.0)); assertNull(CycleSummary.valid(c, t, "2026-10-01", 100.0, 5.0))
        val d = JadeDB.of("""{"profiles":[]}""".toByteArray()).settingCycleSummary(c); assertEquals(c, d.cycleSummary)
        var r = d; for (i in 1..8) r = r.settingRecapCheckin("t$i", "c$i"); assertEquals("t8", r.recapCheckin("c8")); assertNull(r.recapCheckin("c1"))
    }
    @Test fun conciergeFallback() {
        val o = kotlinx.serialization.json.Json.parseToJsonElement(java.io.File(System.getProperty("jade.vectors"), "onboarding_vectors.json").readText()) as kotlinx.serialization.json.JsonObject
        for (e in o["concierge"] as kotlinx.serialization.json.JsonArray) {
            val s = e as kotlinx.serialization.json.JsonObject; assertEquals((s["q"] as kotlinx.serialization.json.JsonPrimitive).content, Concierge.question)
        }
        assertTrue(Concierge.context(Onboarding.Draft(), "", "€").endsWith("They said: nothing specific."))
    }
}
