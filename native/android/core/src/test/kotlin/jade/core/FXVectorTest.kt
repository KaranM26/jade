package jade.core

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The real FX block of web/app.html (gen_fx_vectors.mjs), read in place, as FXTests.swift reads it. */
class FXVectorTest {
    private val v = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), "fx_vectors.json").readText()).jsonObject

    private fun feed(s: JsonObject) = when (s["feed"]!!.jsonPrimitive.content) { "live" -> FXConvert.liveMap(v["live"].toString()); "short" -> FXConvert.liveMap(v["short"].toString()); else -> null }
    private fun same(a: JsonElement?, b: JsonElement?): Boolean {
        val x = a as? JsonPrimitive; val y = b as? JsonPrimitive
        if ((a == null || a is JsonNull) && (b == null || b is JsonNull)) return true
        if (x == null || y == null) return false
        return if (x.isString || y.isString) x.isString && y.isString && x.content == y.content else kotlin.math.abs(x.double - y.double) < 1e-9
    }

    @Test fun everyScenarioConvertsExactlyTheRowsTheWebDoes() {
        for (sc in v["scenarios"]!!.jsonArray) {
            val s = sc.jsonObject; val e = s["expect"]!!.jsonObject; val name = s["name"]!!.jsonPrimitive.content
            val live = feed(s)
            assertEquals(name, e["live"]!!.jsonPrimitive.boolean, live != null)
            assertEquals(e["url"]!!.jsonPrimitive.content, FXConvert.RATES_URL)
            val db = JadeDB.of("""{"profiles":[${s["profile"]}],"transactions":${s["tx"]},"incomes":${s["inc"]}}""".toByteArray())
            val (out, n) = FXConvert.normalizing(db, live)
            assertEquals(name, e["n"]!!.jsonPrimitive.int, n)
            val base = s["profile"]!!.jsonObject["currency"]?.jsonPrimitive?.contentOrNull
            assertEquals(name, e["toast"]!!.jsonPrimitive.content, FXConvert.toast(n, base))
            val got = Json.parseToJsonElement(String(out.plaintext)).jsonObject
            for ((t, w, keys) in listOf(Triple("transactions", "tx", listOf("id", "amount", "currency", "merchant", "date", "category")), Triple("incomes", "inc", listOf("id", "amount", "currency", "label", "date")))) {
                val g = got[t]!!.jsonArray; val want = e[w]!!.jsonArray
                assertEquals(name, want.size, g.size)
                for ((a, b) in g.zip(want)) for (k in keys) {
                    val ao = a.jsonObject; val bo = b.jsonObject
                    // native fix, as on iOS: an unparseable amount is noted as what was counted (0.00), not "NaN"
                    if (k == "merchant" && ao["id"]?.jsonPrimitive?.content == "h") { assertEquals("Bad amount (0.00 USD)", ao[k]!!.jsonPrimitive.content); continue }
                    assertTrue("$name ${ao["id"]} $k: ${ao[k]} vs ${bo[k]}", same(ao[k], bo[k]))
                }
            }
            for (c in e["toBase"]!!.jsonArray) { val o = c.jsonObject
                assertEquals("$name $o", o["out"]!!.jsonPrimitive.double, FXConvert.toBase(o["amt"]!!.jsonPrimitive.double, o["cur"]?.jsonPrimitive?.contentOrNull, base, live), 1e-12) }
            val (again, m) = FXConvert.normalizing(out, live)
            assertEquals(name, 0, m); assertArrayEquals(name, out.plaintext, again.plaintext)
        }
    }

    @Test fun aShortAnswerIsNotTrusted() {
        assertNull(FXConvert.liveMap(v["short"].toString())); assertNull(FXConvert.liveMap("nope"))
        assertEquals(30, FXConvert.liveMap(v["live"].toString())!!.size)
        assertEquals(1 / 1.1193, FXConvert.liveMap(v["live"].toString())!!["USD"]!!, 0.0)
    }

    @Test fun mathRoundTiesGoUp() {
        assertEquals(0.13, FXConvert.round2(0.125), 0.0); assertEquals(-0.12, FXConvert.round2(-0.125), 0.0); assertEquals(2.68, FXConvert.round2(2.675), 0.0)
    }

    @Test fun ratesAreAskedForOnlyWhenARowIsForeign() {
        fun db(c: String) = JadeDB.of("""{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1,"currency":"eur"}],"transactions":[{"id":"a","date":"2026-10-01","amount":1,"merchant":"m","category":"other","currency":$c}],"incomes":[]}""".toByteArray())
        assertFalse(FXConvert.hasForeign(db("\"EUR\""))); assertFalse(FXConvert.hasForeign(db("null"))); assertFalse(FXConvert.hasForeign(db("\"\"")))
        assertTrue(FXConvert.hasForeign(db("\"usd\"")))
    }
}
