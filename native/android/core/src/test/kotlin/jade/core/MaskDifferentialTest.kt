package jade.core

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/** Real Swift against Kotlin. iOS has Apple's tagger and Android does not, so a case where the tagger found more is counted apart and printed: that count IS the privacy gap. */
class MaskDifferentialTest {
    @Test fun kotlinMasksAsSwiftDoes() {
        val dir = File(System.getProperty("user.home"), "Library/Caches/jade-android/fixtures")
        val i = File(dir, "mask_inputs.json"); val o = File(dir, "mask_swift.json"); assumeTrue(i.exists() && o.exists())
        val inputs = Json.parseToJsonElement(i.readText()).jsonArray; val swift = Json.parseToJsonElement(o.readText()).jsonArray
        var compared = 0; val bad = arrayListOf<String>(); val taggerCases = arrayListOf<String>(); var fewer = 0
        val person = Regex("\\[(?:You|Person \\d+)\\]"); val ident = Regex("\\[(?:IBAN|CARD|EMAIL|PHONE|ADDRESS)\\]")
        inputs.zip(swift).forEachIndexed { n, (c, w) ->
            val cx = c.jsonObject; val want = w.jsonObject
            val db = JadeDB.of(cx["store"]!!.toString().toByteArray())
            val extra = cx["extra"]!!.jsonArray.map { it.jsonPrimitive.content }; val senders = cx["senders"]!!.jsonArray.map { it.jsonPrimitive.content }
            val texts = cx["texts"]!!.jsonArray.map { it.jsonPrimitive.content }
            val free = (extra + (db.profile?.let { Budget.of(it).fixedExpenses.map { f -> f.label } } ?: emptyList()) + senders + texts).joinToString("\n")
            val swiftNames = want["names"]!!.jsonArray.map { it.jsonPrimitive.content }
            val sameNames = swiftNames == Mask.listedNames(free)
            if (sameNames) compared++ else taggerCases.add((swiftNames - Mask.listedNames(free).toSet()).joinToString(","))
            val m = Mask(db, extra, senders)
            texts.zip(want["masked"]!!.jsonArray).forEach { (s, e) ->
                val x = m.mask(s); val y = e.jsonPrimitive.content
                // identifiers never depend on the tagger; Android must never mask a person iOS would not
                if (ident.findAll(x).count() != ident.findAll(y).count()) bad.add("$n identifiers [$s] kotlin [$x] swift [$y]")
                val px = person.findAll(x).count(); val py = person.findAll(y).count()
                if (px > py && sameNames) bad.add("$n over-masks [$s] kotlin [$x] swift [$y]")
                if (x != y && px < py) fewer++   // the tagger found a word the list cannot
                else if (x != y && sameNames) bad.add("$n mask [$s]\n  kotlin [$x]\n  swift  [$y]")
                if (x == y && m.unmask(x).isEmpty() != s.isEmpty()) bad.add("$n unmask [$s]")
            }
        }
        println("mask differential: ${inputs.size} cases, $compared with the same names, ${bad.size} differences; iOS's tagger found more in ${taggerCases.size} cases and masked more in $fewer strings: ${taggerCases.flatMap { it.split(",") }.filter { it.isNotEmpty() }.distinct().take(25)}")
        assertTrue(bad.take(10).joinToString("\n"), bad.isEmpty())
        assertTrue("too few compared: $compared", compared >= 100)
    }
}
