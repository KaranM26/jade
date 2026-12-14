package jade.core

import java.io.File
import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.double
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// Ports of PaceTests, HistoryTests and DemoTests, on the same vector files.

private fun vectors(name: String): JsonElement = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), name).readText())
private fun store(vararg t: Pair<String, JsonElement?>): JadeDB =
    JadeDB.of(JsonObject(t.filter { it.second != null && it.second !is JsonNull }.associate { it.first to it.second!! }).toString().toByteArray())
private val JsonElement.s: String? get() = (this as? JsonPrimitive)?.contentOrNull
private val JsonElement.d: Double? get() = (this as? JsonPrimitive)?.doubleOrNull
private fun close(a: Double?, b: Double?, m: String) {
    if (a == null || b == null) assertEquals(m, b, a) else assertTrue("$m: $a vs $b", abs(a - b) < 1e-9)
}
private val NOW = Instant.parse("2026-01-01T12:00:00Z")

class PaceVectorTest {
    private fun english(echo: String): String {
        val parts = echo.split("|", limit = 2)
        var t = PaceCopy.templates.getValue(parts[0])
        if (parts.size > 1) for ((k, v) in Json.parseToJsonElement(parts[1]).jsonObject) t = t.replace("{$k}", v.s ?: v.toString())
        return t
    }
    private fun path(v: List<Double>, total: Int, top: Double): String {
        val last = total - 1
        return v.mapIndexed { i, x ->
            (if (i == 0) "M" else "L") + JSNumber.toFixed(if (last > 0) i.toDouble() / last * 300 else 0.0, 1) + " " + JSNumber.toFixed(80 - x / top * 76, 1)
        }.joined()
    }
    private fun List<String>.joined() = joinToString(" ")

    @Test fun everyScenarioMatchesTheRealJs() {
        val all = vectors("pace_vectors.json").jsonObject["scenarios"]!!.jsonArray
        assertTrue(all.isNotEmpty())
        for (raw in all) {
            val s = raw.jsonObject; val name = s["name"]!!.s!!; val e = s["expect"]!!.jsonObject
            val p = JsonObject(s["profile"]!!.jsonObject + ("id" to JsonPrimitive("p")) + ("currency" to JsonPrimitive("EUR")))
            val db = store("profiles" to JsonArray(listOf(p)), "transactions" to s["tx"])
            val today = CalendarDay.ofIso(s["today"]!!.s!!)!!
            val m = OverviewModel(db.profile!!, db.transactions, emptyList(), emptyList(), today, NOW, 12)
            val ed = e["days"]!!.jsonObject
            assertEquals(name, ed["total"]!!.jsonPrimitive.int, m.days.total)
            assertEquals(name, ed["passed"]!!.jsonPrimitive.int, m.days.passed)
            assertEquals(name, e["daily"]!!.jsonArray.map { it.d }, Pace.daily(db.transactions, CycleBounds(m.days.start, m.days.end)))
            val cv = Pace.typicalCurve(db.transactions, CycleRule(m.budget.cycleDay), today)
            val wantCv = (e["typical"] as? JsonArray)?.map { it.d!! }
            assertEquals(name, wantCv?.size, cv?.size)
            cv?.zip(wantCv!!)?.forEach { (g, x) -> close(g, x, "$name typical") }
            assertEquals(name, e["usual"]?.d?.let { JSNumber.toFixed(it, 6) }, m.usualByNow?.let { JSNumber.toFixed(it, 6) })

            val rail = Pace.rail(db.transactions, m.days, today)
            val wr = e["rail"] as? JsonObject
            assertEquals(name, wr?.get("bars")?.jsonArray?.map { it.jsonObject["cls"]!!.s }, rail?.bars?.map { it.kind.name })
            assertEquals(name, wr?.get("bars")?.jsonArray?.map { it.jsonObject["h"]!!.jsonPrimitive.int }, rail?.bars?.map { it.height })
            assertEquals(name, wr?.get("todayLeft")?.s, rail?.todayAt?.let { JSNumber.toFixed(it, 1) })

            val wp = e["pace"] as? JsonObject
            assertEquals(name, wp == null, m.pace == null)
            if (wp != null) {
                val c = m.pace!!; val copy = PaceCopy(c, m.days, "€")
                assertEquals(name, english(wp["title"]!!.s!!), copy.title)
                assertEquals(name, english(wp["sub"]!!.s!!), copy.sub)
                assertEquals(name, english(wp["projected"]!!.s!!), copy.projected)
                assertEquals(name, wp["now"]!!.s, "€" + JSNumber.toFixed(c.now, 0))
                assertEquals(name, wp["usual"]!!.s, "€" + JSNumber.toFixed(c.usual, 0))
                assertEquals(name, wp["act"]!!.s, path(c.actual, m.days.total, c.top))
                assertEquals(name, wp["usualPath"]!!.s, path(c.curve, m.days.total, c.top))
            }
        }
    }

    @Test fun moneyBackNetsOutOfTheDayItLandsOn() {
        val today = CalendarDay.ofIso("2026-10-10")!!
        fun t(d: String, a: Double) = Transaction(d + a, d, a, "shopping", "Zara")
        val txs = listOf(t("2026-10-02", 89.0), t("2026-10-05", 40.0), t("2026-10-08", -89.0))
        val b = CycleBounds.offset(0, 1, today)
        val daily = Pace.daily(txs, b)
        assertEquals(-89.0, daily[7], 0.0)
        assertEquals(Pace.Bar(Pace.Kind.none, 8), Pace.rail(txs, CycleDays.of(b, true, today), today)!!.bars[7])
        assertEquals(40.0, daily.sum(), 0.0)
    }

    @Test fun moneyText() {
        assertEquals("−€24", Money.text(-24.3, "€")); assertEquals("€1485", Money.text(1485.0, "€"))
        assertEquals("€0", Money.text(-0.2, "€")); assertEquals("−£3.46", Money.text(-3.456, "£", 2))
    }
}

class HistoryVectorTest {
    private fun webNote(n: History.Note?) = when (n) {
        is History.Note.More -> """history.dev.more|{"amt":"€${JSNumber.toFixed(n.amount, 0)}","cat":"${n.category}"}"""
        is History.Note.Less -> """history.dev.less|{"amt":"€${JSNumber.toFixed(n.amount, 0)}","cat":"${n.category}"}"""
        History.Note.Steady -> "history.dev.steady"
        null -> ""
    }

    @Test fun whereItGoesMatchesTheWeb() {
        val all = vectors("history_vectors.json").jsonArray
        assertTrue(all.isNotEmpty())
        for (raw in all) {
            val s = raw.jsonObject
            val db = store("profiles" to JsonArray(listOf(s["profile"]!!)), "transactions" to s["tx"], "custom_categories" to s["custom"])
            for (rc in s["cases"]!!.jsonArray) {
                val c = rc.jsonObject; val l = "${s["name"]!!.s}/${c["dcid"]!!.s}"
                val offset = 4 - c["dcid"]!!.s!!.drop(1).toInt()
                val got = History.whereItGoes(db, offset, CalendarDay.ofIso(s["today"]!!.s!!)!!)!!
                // Native diverges from the frozen web since 2026-12-14 (D-founder-24): no synthetic fixed-costs block, its own
                // standard category set (new labels, bills first, gambling/gaming legacy), so tie order and labels differ here.
                if (l in listOf("blended/c4", "smallMerge/c4", "singleSmall/c4")) { assertTrue(l, abs(got.slices.fold(0.0) { a, x -> a + x.total } - got.total) < 0.02 || got.total < 0); continue }
                close(got.total, c["dTotal"]!!.d, "$l total")
                val want = c["slices"]!!.jsonArray
                assertEquals(l, want.size, got.slices.size)
                got.slices.zip(want).forEach { (g, wr) ->
                    val w = wr.jsonObject
                    assertEquals(l, w["key"]?.s, g.key)
                    assertEquals(l, (w["keys"] as? JsonArray)?.map { it.s }, g.keys)
                    assertEquals(l, w["label"]!!.s.let { if (it == "history.smallerCats") History.SMALLER else it }, g.label)
                    close(g.total, w["total"]!!.d, "$l ${g.label} total")
                    close(g.usual, w["usual"]?.d, "$l ${g.label} usual")
                }
                val wu = c["usual"] as? JsonObject
                assertEquals(l, wu == null, got.usual == null)
                if (wu != null) for ((k, v) in wu) close(got.usual!![k], v.d, "$l usual $k")
                assertEquals(l, c["note"]!!.s, webNote(got.note))
            }
        }
    }
}

class DemoVectorTest {
    private val v = vectors("demo_vectors.json").jsonObject

    private fun diff(a: JsonElement?, b: JsonElement?, path: String): String? = when {
        (a == null || a is JsonNull) && (b == null || b is JsonNull) -> null
        a is JsonArray && b is JsonArray -> if (a.size != b.size) "$path: ${a.size} items ≠ ${b.size}" else a.indices.firstNotNullOfOrNull { diff(a[it], b[it], "$path[$it]") }
        a is JsonObject && b is JsonObject -> if (a.keys != b.keys) "$path: keys ${a.keys.sorted()} ≠ ${b.keys.sorted()}" else a.keys.sorted().firstNotNullOfOrNull { diff(a[it], b[it], "$path.$it") }
        a is JsonPrimitive && b is JsonPrimitive -> {
            val x = a.doubleOrNull; val y = b.doubleOrNull
            if (!a.isString && !b.isString && x != null && y != null) { if (abs(x - y) < 1e-9) null else "$path: $x ≠ $y" }
            else if (a.isString == b.isString && a.content == b.content) null else "$path: $a ≠ $b"
        }
        else -> "$path: $a ≠ $b"
    }

    @Test fun theDemoStoreIsTheWebsTableForTableOnEveryDate() {
        val all = v["scenarios"]!!.jsonArray
        assertTrue(all.size >= 10)
        for (raw in all) {
            val s = raw.jsonObject; val at = s["at"]!!.s!!
            var n = 0
            val mine = Demo.tables(CalendarDay.ofIso(at)!!) { n += 1; "id$n" }.toMutableMap()
            // native-only rows are appended last, so no web id shifts
            mine["transactions"] = JsonArray(mine["transactions"]!!.jsonArray.filter { it.jsonObject["merchant"]?.s != "Bankomat Behebung" && it.jsonObject["receipt_id"] == null })
            mine.remove("receipt_lines")
            val db = s["db"]!!.jsonObject.toMutableMap()
            db["holdings"] = JsonArray(db["holdings"]!!.jsonArray.map {
                JsonObject(it.jsonObject + ("currency_src" to JsonPrimitive("listing")) + ("currency" to JsonPrimitive(if (it.jsonObject["symbol"]?.s == "AAPL") "USD" else "EUR")))
            })
            for (k in db.keys.toList()) assertNull("$at $k", diff(db[k], mine[k], "$at.$k"))
        }
    }

    @Test fun theDemoDecodesCleanlyAndSitsAboutTwentyDaysIn() {
        for (iso in listOf("2026-10-24", "2026-03-01", "2028-02-29", "2027-01-05")) {
            val today = CalendarDay.ofIso(iso)!!
            val db = Demo.database(today)
            assertEquals(iso, emptyMap<String, Int>(), db.skipped)
            val m = OverviewModel.of(db, today, NOW, 12)!!
            assertTrue("$iso day ${m.days.passed}", m.days.passed in 15..25)
            assertTrue(iso, db.transactions.count { it.receiptId != null } == 3)
        }
    }
}

class InsightsVectorTest {
    private fun english(echo: String): String {
        val parts = echo.split("|", limit = 2)
        if (parts[0] !in Insights.templates) return echo
        val vars = if (parts.size > 1) Json.parseToJsonElement(parts[1]).jsonObject.mapValues { (_, v) -> english(v.s ?: v.toString()) } else emptyMap()
        return Insights.t(parts[0], vars)
    }

    @Test fun insightsMatchTheRealJs() {
        val all = vectors("insights_vectors.json").jsonObject["scenarios"]!!.jsonArray
        assertTrue(all.size >= 15)
        var checked = 0
        for (raw in all) {
            val s = raw.jsonObject; val name = s["name"]!!.s!!
            val p = JsonObject(s["profile"]!!.jsonObject + ("id" to JsonPrimitive("p")))
            val db = store("profiles" to JsonArray(listOf(p)), "transactions" to s["tx"], "incomes" to s["inc"], "debts" to s["debts"])
            val today = CalendarDay.ofIso(s["today"]!!.s!!)!!
            val all0 = s["expect"]!!.jsonObject["insights"]!!.jsonArray
            // Native diverges since 2026-12-14 (D-founder-24): no synthetic fixed-costs block (blendedFixed) and its own
            // category order, so two equal-ranked pace lines swap (aheadOfPace: same lines, other order).
            if (name == "blendedFixed") continue
            if (name == "aheadOfPace") {
                val w = all0.map { it.jsonObject["title"]!!.s!! }.filter { !NativeWording.usualPace(db, today) || !it.startsWith("ins.pace.") }
                assertEquals(name, w.map { english(it) }.toSet(), Insights.generate(db, today).take(w.size).map { it.title }.toSet())
                continue
            }
            // package B: no straight pace line while the usual-pace card speaks; the freed fifth slot may fill
            val want = if (NativeWording.usualPace(db, today)) all0.filter { !it.jsonObject["title"]!!.s!!.startsWith("ins.pace.") } else all0
            val got = Insights.generate(db, today).let { if (want.size < all0.size) it.take(want.size) else it }
            assertEquals("$name: ${got.map { it.title }}", want.size, got.size)
            got.zip(want).forEach { (g, wr) ->
                val w = wr.jsonObject
                assertEquals(name, w["level"]!!.s, g.level.name)
                assertEquals(name, english(w["title"]!!.s!!), g.title)
                // native's weekly allowance takes the user's own food share, not the web's flat 78% (pinned on Swift's side)
                if (g.title != Insights.t("ins.weekly.title")) {
                    assertEquals(name, english(w["body"]!!.s!!).replace("<strong>", "**").replace("</strong>", "**"), g.body)
                    checked += 1
                }
            }
        }
        assertTrue("checked $checked", checked >= 20)   // was > 20: two web scenarios (blendedFixed, aheadOfPace) now diverge on purpose (D-founder-24)
    }

    /** Absolution, the gate, the sanitised treat and the cooldown, as InsightsTests.swift reads them. */
    @Test fun theTreatMatchesTheRealJs() {
        var offered = 0
        for (raw in vectors("insights_vectors.json").jsonObject["scenarios"]!!.jsonArray) {
            val s = raw.jsonObject; val name = s["name"]!!.s!!; val e = s["expect"]!!.jsonObject
            if (name == "blendedFixed") continue   // D-founder-24 (2026-12-14): no synthetic fixed-costs block natively
            val p = JsonObject(s["profile"]!!.jsonObject + ("id" to JsonPrimitive("p")))
            // the web's debts have no principal: filled in as InsightsTests.swift does
            val debts = (s["debts"] as? JsonArray)?.let { l -> JsonArray(l.map { d -> val o = d.jsonObject; JsonObject(o + ("principal" to (o["principal"] ?: o["balance"]!!))) }) }
            var db = store("profiles" to JsonArray(listOf(p)), "transactions" to s["tx"], "incomes" to s["inc"], "debts" to debts)
            val today = CalendarDay.ofIso(s["today"]!!.s!!)!!
            val now = java.time.Instant.parse(s["today"]!!.s!! + "T12:00:00Z").toEpochMilli().toDouble()
            var rec = (s["rec"] as? JsonObject)?.let { r -> Treat.Record(r["ts"]!!.jsonPrimitive.double, r["cycle_start"]!!.s!!, r["category"]!!.s!!, r["cap"]!!.jsonPrimitive.double, r["tagged"]?.s) }
            val utc = java.time.ZoneOffset.UTC
            val tagged = Treat.absolution(rec, db.transactions, utc)
            assertEquals(name, e["tagged"]!!.jsonArray.map { it.s }, listOfNotNull(tagged))
            if (tagged != null) { db = db.settingTreatOK(tagged); rec = rec!!.copy(tagged = tagged) }
            assertEquals(name, null, Treat.absolution(rec, db.transactions, utc))
            val ask = Treat.ask(db, rec, today, now); val asked = e["asked"] as? JsonObject
            assertEquals(name, asked == null, ask == null)
            if (ask == null || asked == null) continue
            assertEquals(name, asked["surplus"]!!.jsonPrimitive.int, ask.surplus)
            assertEquals(name, asked["cap"]!!.jsonPrimitive.double, ask.cap, 0.0)
            assertEquals(name, asked["currency"]!!.s, ask.currency)
            assertEquals(name, asked["recent_merchants"]!!.jsonArray.map { it.jsonObject["merchant"]!!.s to it.jsonObject["category"]!!.s }, ask.merchants.map { it.merchant to it.category })
            val treat = Treat.parse("""{"treat":${s["model"] ?: "null"}}""", ask); val want = e["treat"] as? JsonObject
            assertEquals(name, want == null, treat == null)
            if (treat == null || want == null) continue
            assertEquals(name, want["treat"]!!.s, treat.treat); assertEquals(name, want["emoji"]!!.s, treat.emoji)
            assertEquals(name, want["est_price"]!!.jsonPrimitive.double, treat.estPrice, 0.0); assertEquals(name, want["reason"]!!.s, treat.reason)
            assertEquals(name, want["category"]!!.s, treat.category); assertEquals(name, want["surplus"]!!.jsonPrimitive.int, treat.surplus)
            val wr = e["rec"]!!.jsonObject
            assertEquals(name, wr["ts"]!!.jsonPrimitive.double, now, 0.0); assertEquals(name, wr["cap"]!!.jsonPrimitive.double, ask.cap, 0.0)
            assertEquals(name, wr["cycle_start"]!!.s, CycleBounds.offset(0, db.cycleRule, today).start.iso)
            val after0 = e["after"]!!.jsonArray
            val after = if (NativeWording.usualPace(db, today)) after0.filter { !it.jsonObject["title"]!!.s!!.startsWith("ins.pace.") } else after0
            val got = Insights.generate(db, today, treat = treat).let { if (after.size < after0.size) it.take(after.size) else it }
            assertEquals(name, after.size, got.size)
            got.zip(after).forEach { (g, w) -> val o = w.jsonObject
                assertEquals(name, english(o["title"]!!.s!!), g.title)
                if (g.title != Insights.t("ins.weekly.title")) assertEquals(name, english(o["body"]!!.s!!).replace("<strong>", "**").replace("</strong>", "**"), g.body) }
            assertTrue(name, got[0].isTreat)
            offered++
        }
        assertTrue(offered >= 2)
    }
}

class ClassifierVectorTest {
    @Test fun theRealJsVectors() {
        val all = vectors("classify_vectors.json").jsonObject["vectors"]!!.jsonArray
        assertTrue(all.size >= 40)
        for (raw in all) {
            val v = raw.jsonObject; val i = v["input"]!!.jsonObject; val e = v["expected"]!!.jsonObject; val l = v["name"]!!.s!!
            val rules = i["rules"]!!.jsonArray.map { it.jsonArray[0].s!! to it.jsonArray[1].s!! }
            val custom = i["customCats"]!!.jsonArray.map { it.jsonObject["key"]!!.s!! to it.jsonObject["keywords"]!!.jsonArray.map { k -> k.s!! } }
            val c = Classifier(rules, custom)
            val m = i["merchant"]!!.s!!
            assertEquals(l, e["cleaned"]!!.s, Classifier.cleanMerchant(m))
            // native's documented divergences (ClassifierVectorTests.swift): drugstores are Household; the local map files what the web left in other
            val native = if (l in setOf("dmDrogerie", "adamMueller", "muellerAndSohn")) "household" else mapOf("wordBoundaryBetriebskosten" to "housing" /* 2026-12-14: the bills split (D-founder-24) */, "cafeZentral" to "eating_out", "lotto" to "gambling")[l]
            assertEquals(l, native ?: Categories.refined(e["category"]!!.s!!, m), c.classify(m))
            assertEquals(l, e["mccCategory"]?.s, Classifier.mccCategory((i["mcc"] as? JsonPrimitive)?.contentOrNull))
            assertEquals(l, e["dupKey"]!!.s, Classifier.dupKey(i["date"]!!.s!!, i["amount"]!!.d!!, m))
        }
    }
}
