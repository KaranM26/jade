package jade.core

import java.io.File
import java.time.Instant
import java.time.ZoneOffset
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/** Real Swift against Kotlin on stores built to sit on the gate's boundaries. scratchpad/verify_android_classifier.sh makes the fixture. */
class TreatDifferentialTest {
    private val dir = File(System.getProperty("user.home"), "Library/Caches/jade-android/fixtures")

    @Test fun kotlinAnswersAsSwiftDoes() {
        val i = File(dir, "treat_inputs.json"); val o = File(dir, "treat_swift.json")
        assumeTrue(i.exists() && o.exists())
        val inputs = Json.parseToJsonElement(i.readText()).jsonArray; val swift = Json.parseToJsonElement(o.readText()).jsonArray
        assertEquals(inputs.size, swift.size)
        var asked = 0; var tagged = 0; val bad = arrayListOf<String>()
        inputs.zip(swift).forEachIndexed { n, (c, w) ->
            val cx = c.jsonObject; val want = w.jsonObject
            val db = JadeDB.of(cx["store"].toString().toByteArray())
            val iso = cx["today"]!!.jsonPrimitive.content
            val rec = (cx["rec"] as? JsonObject)?.let { r -> Treat.Record(r["ts"]!!.jsonPrimitive.double, r["cycle_start"]!!.jsonPrimitive.content, r["category"]!!.jsonPrimitive.content, r["cap"]!!.jsonPrimitive.double, r["tagged"]?.takeIf { it !is JsonNull }?.jsonPrimitive?.contentOrNull) }
            val tag = Treat.absolution(rec, db.transactions, ZoneOffset.UTC)
            if (tag != want["tag"]?.takeIf { it !is JsonNull }?.jsonPrimitive?.content) bad.add("$n tag $tag vs ${want["tag"]}")
            if (tag != null) tagged++
            val a = Treat.ask(db, rec, CalendarDay.ofIso(iso)!!, Instant.parse(iso + "T12:00:00Z").toEpochMilli().toDouble())
            val wa = want["ask"]?.jsonObject
            if ((a == null) != (wa == null)) { bad.add("$n ask $a vs $wa"); return@forEachIndexed }
            if (a == null || wa == null) return@forEachIndexed
            asked++
            if (a.surplus != wa["surplus"]!!.jsonPrimitive.int || a.cap != wa["cap"]!!.jsonPrimitive.double || a.currency != wa["currency"]!!.jsonPrimitive.content) bad.add("$n numbers $a vs $wa")
            val ms = wa["merchants"]!!.jsonArray.map { it.jsonArray[0].jsonPrimitive.content to it.jsonArray[1].jsonPrimitive.content }
            if (a.merchants.map { it.merchant to it.category } != ms) bad.add("$n merchants ${a.merchants} vs $ms")
            val p = want["price"]!!.jsonArray.map { it.jsonPrimitive.double }
            val s = Treat.clean(Treat.Raw("A slice", "🍕", a.cap * 2, "you keep going", "shopping"), a)!!; val l = Treat.clean(Treat.Raw("A slice", "x", 0.01, null, null), a)!!
            if (s.estPrice != p[0] || l.estPrice != p[1]) bad.add("$n price ${s.estPrice},${l.estPrice} vs $p")
        }
        println("treat differential: ${inputs.size} stores, $asked asked, $tagged tagged, ${bad.size} differences")
        assertTrue(bad.take(12).joinToString("\n"), bad.isEmpty())
        assertTrue("the gate must open often enough to mean something: $asked", asked >= 40)
        assertTrue("and the guilt-free tag: $tagged", tagged >= 5)
    }
}
