package jade.core

import java.io.File
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// Port of CustomCategoriesTests.swift, on the same vectors (the real JS); the money tree's leaves against the web's seed.
class CustomCategoriesTest {
    private val raw = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), "custom_cat_vectors.json").readText()).jsonObject
    private fun db(tx: String, custom: String) = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":300,"cycle_day":1,"merchant_rules":{"fressnapf":"pets","billa":"groceries"}}],"transactions":$tx,"custom_categories":$custom}""".toByteArray())

    @Test fun distancesMatchTheJsToTheLastDigit() {
        for (d in raw["distances"]!!.jsonArray) { val o = d.jsonObject
            assertEquals(o["d"]!!.jsonPrimitive.double, CustomCategories.distance(o["a"]!!.jsonPrimitive.content, o["b"]!!.jsonPrimitive.content), 0.0) }
    }

    @Test fun everyScenarioMatchesTheRealJs() {
        for (sc in raw["scenarios"]!!.jsonArray) {
            val s = sc.jsonObject; val e = s["expect"]!!.jsonObject; val name = s["name"]!!.jsonPrimitive.content
            val d = db(s["tx"].toString(), s["custom"].toString())
            for (p in e["keys"]!!.jsonArray) { val a = p.jsonArray
                assertEquals(name, a[1].jsonPrimitive.content, CustomCategories.newKey(a[0].jsonPrimitive.content, d.categoryKeys) { "4fzz" }) }
            assertEquals(name, e["live"]!!.jsonArray.map { it.jsonPrimitive.content }, CustomCategories.liveColors(d))
            assertEquals(name, e["next"]!!.jsonPrimitive.content, CustomCategories.nextColor(d))
            (e["nextSkipping"] as? JsonPrimitive)?.contentOrNull?.let { assertEquals(name, it, CustomCategories.nextColor(d, d.customCategories[0].key)) }
            val ids = d.customCategories.associate { it.key to (it.id ?: "") }
            assertEquals(name, e["deduped"]!!.jsonArray.map { listOf(it.jsonObject["id"]!!.jsonPrimitive.content, it.jsonObject["color"]!!.jsonPrimitive.content) }, CustomCategories.dedupe(d).map { listOf(ids[it.first], it.second) })
            assertEquals(name, e["colors"]!!.jsonArray.map { (it.jsonArray[1] as? JsonPrimitive)?.contentOrNull ?: "" }, d.dedupingCategoryColors().customCategories.map { it.color ?: "" })
        }
    }

    @Test fun addRenameDelete() {
        val d = CustomCategories.Draft.of("  Pets ", "🐶🐱", "#3275B4", " Fressnapf, , ZOO ")!!
        assertEquals(listOf("Pets", "🐶"), listOf(d.label, d.emoji)); assertEquals(listOf("fressnapf", "zoo"), d.keywords)
        assertNull(CustomCategories.Draft.of("  ", "", "", ""))
        val (a, key) = db("""[{"id":"t1","date":"2026-10-02","amount":41,"category":"pets","merchant":"Fressnapf"}]""", "[]").addingCategory(d)
        assertEquals("pets", key)
        val b = a.updatingCategory("pets", CustomCategories.Draft.of("Animals", "", "nope", "")!!)
        assertEquals(listOf("pets", "Animals", "🏷️", "#8A917D"), b.customCategories.single().let { listOf(it.key, it.label, it.emoji, it.color) })
        val c = b.deletingCategory("pets")
        assertTrue(c.customCategories.isEmpty())
        assertEquals("other", c.transactions.single().category)
        assertEquals(mapOf("billa" to "groceries"), c.profile!!.merchantRules)
        assertTrue(c.deletingCategory("groceries") === c)
    }

    @Test fun theTreeHasFortyLeavesInTheWebsOrder() {
        assertEquals(5, TreeLayout.clusters.size); assertEquals(40, TreeLayout.clusters.sumOf { it.leaves.size })
        assertTrue(TreeLayout.clusters.all { c -> c.leaves.zipWithNext().all { (a, b) -> a.dy <= b.dy } })
        assertEquals(3, TreeLayout.leavesShown(0.0)); assertEquals(40, TreeLayout.leavesShown(9.0)); assertEquals(20, TreeLayout.leavesShown(0.5))
    }
}
