package jade.core

import java.io.File
import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Test

// The money model (D-founder-24) against the REAL Swift: seeded adversarial stores, lines, repeat streams and multi-file imports.
// The Swift side is company/reports/engineering/2026-12-14-android-money-differential/run.sh; without its output these skip.
class MoneyDifferentialTest {
    private val file = File(System.getProperty("user.home"), "Library/Caches/jade-android/fixtures/money_swift.json")
    private val all by lazy { assumeTrue("run the money differential's run.sh", file.exists()); Json.parseToJsonElement(file.readText()).jsonObject }
    private val JsonElement.s: String get() = jsonPrimitive.content
    private fun f(x: Double) = JSNumber.toFixed(x, 6)
    private fun strs(l: List<String>) = JsonArray(l.map { JsonPrimitive(it) })

    private fun diff(a: JsonElement?, b: JsonElement?, path: String, out: MutableList<String>) {
        when {
            (a == null || a is JsonNull) && (b == null || b is JsonNull) -> {}
            a is JsonArray && b is JsonArray -> if (a.size != b.size) out.add("$path: ${a.size} vs ${b.size}: swift=$a kotlin=$b") else a.indices.forEach { diff(a[it], b[it], "$path[$it]", out) }
            a is JsonObject && b is JsonObject -> for (k in a.keys + b.keys) {
                val x = a[k]; val y = b[k]
                if ((x == null || x is JsonNull) != (y == null || y is JsonNull)) out.add("$path.$k: one side only: swift=$x kotlin=$y") else diff(x, y, "$path.$k", out)
            }
            a is JsonPrimitive && b is JsonPrimitive -> {
                val x = a.doubleOrNull; val y = b.doubleOrNull
                val same = if (!a.isString && !b.isString && x != null && y != null) abs(x - y) < 1e-9 else a.isString == b.isString && a.contentOrNull == b.contentOrNull
                if (!same) out.add("$path: swift=$a kotlin=$b")
            }
            else -> out.add("$path: swift=$a kotlin=$b")
        }
    }
    private fun obj(d: JadeDB) = Json.parseToJsonElement(d.plaintext.toString(Charsets.UTF_8))
    private fun op(fn: () -> JadeDB): JsonElement = try { obj(fn()) } catch (_: Exception) { JsonPrimitive("THROW") }
    private fun ledger(l: Ledger) = listOf(f(l.movedOut), f(l.movedIn), f(l.moneyIn), if (l.inIsExpected) "1" else "0", f(l.bills), f(l.everyday), f(l.out), f(l.leftOver), l.freeToSpend?.let(::f) ?: "-") + l.stillToCome.map { "${it.name}=${f(it.amount)}" }
    private fun check(bad: List<String>, n: Int, what: String) { println("money differential $what: $n cases, ${bad.size} differences"); assertEquals("${bad.size} differences:\n" + bad.take(30).joinToString("\n") { it.take(400) }, 0, bad.size) }

    @Test fun storesAnswerAsSwiftDoes() {
        val inputs = all["inputs"]!!.jsonArray; val swift = all["swift"]!!.jsonArray
        val bad = mutableListOf<String>()
        inputs.forEachIndexed { n, raw ->
            val c = raw.jsonObject; val want = swift[n].jsonObject
            val db = JadeDB.of(c["store"].toString().toByteArray()); val day = CalendarDay.ofIso(c["today"]!!.s)!!
            val grp = Categories.Group.entries.first { it.raw == c["group"]!!.s }
            val got = linkedMapOf<String, JsonElement>()
            got["moved"] = op { db.applyingMoved() }; got["cards"] = op { db.applyingCardBills() }; got["after"] = op { db.afterInsert(day) }
            got["setGroup"] = op { db.settingCategoryGroup(c["key"]!!.s, grp) }
            got["unhide"] = op { db.unhidingLoansAndRepayments() }; got["links"] = op { db.applyingDebtLinks() }
            got["excludedKinds"] = strs(CreditKind.entries.map { "${it.name}=${if (it.isExcluded) 1 else 0}" })
            got["keys"] = strs(db.categoryKeys); got["picker"] = strs(db.pickerKeys)
            db.profile?.let { p ->
                got["groups"] = strs((Categories.counted + "pets").map { "$it=${Categories.group(it, p.categoryGroups).raw}" })
                val a = db.afterInsert(day)
                for (o in 0..2) {
                    val b = CycleBounds.offset(o, db.cycleRule, day); val prev = CycleBounds.offset(o + 1, db.cycleRule, day)
                    got["ledger$o"] = strs(ledger(Ledger.of(p, a.transactions, a.incomes, b, prev, a.categoryKeys, b.share)))
                    val t = Cycle.totals(a.transactions, a.incomes, b, Budget.of(p), a.categoryKeys)
                    got["totals$o"] = strs(listOf(f(t.spent), f(t.income)) + t.byCategory.keys.sorted().map { "$it=${f(t.byCategory[it]!!)}" })
                }
                OverviewModel.of(a, day, Instant.ofEpochSecond(1_792_152_000), 12)?.let { m -> got["overview"] = strs(listOf(f(m.remaining), f(m.perDay), m.mood.name) + ledger(m.ledger)) }
            }
            for (k in want.keys + got.keys) diff(want[k], got[k], "#$n.$k", bad)
        }
        check(bad, inputs.size, "stores")
    }

    @Test fun linesAnswerAsSwiftDoes() {
        val c = Classifier(); val bad = mutableListOf<String>(); val lines = all["lines"]!!.jsonArray
        for (l in lines) {
            val m = l.jsonArray[0].s
            val got = strs(listOf(m, c.classify(m), Categories.refineBills(m), Categories.refined("bills", m), Categories.refined("groceries", m), if (Corrections.isOwnTransfer(m)) "1" else "0"))
            diff(l, got, "[$m]", bad)
        }
        check(bad, lines.size, "lines")
    }

    @Test fun repeatsMatchOneForOneAsSwiftDoes() {
        val bad = mutableListOf<String>(); val streams = all["repeat"]!!.jsonArray
        streams.forEachIndexed { n, raw ->
            val o = raw.jsonObject
            val m = RepeatMatcher(o["store"]!!.jsonArray.map { it.s }); val e = RepeatMatcher(emptyList())
            val ans = mutableListOf<String>(); var acc = mutableListOf<String>()
            o["files"]!!.jsonArray.forEachIndexed { i, file ->
                if (i > 0) { e.nextBatch(acc); acc = mutableListOf() }
                for (k in file.jsonArray.map { it.s }) { val inS = m.known(k); val rp = !inS && e.known(k); if (!inS && !rp) acc.add(k); ans.add("$k:${if (inS) 1 else 0}${if (rp) 1 else 0}") }
            }
            diff(o["ans"], strs(ans), "#$n", bad)
        }
        check(bad, streams.size, "repeat streams")
    }

    @Test fun multiFileImportsFlagRepeatsAsSwiftDoes() {
        val bad = mutableListOf<String>(); val imps = all["import"]!!.jsonArray
        fun b(x: Boolean) = if (x) "1" else "0"
        imps.forEachIndexed { n, raw ->
            val o = raw.jsonObject
            val db = JadeDB.of(o["store"].toString().toByteArray())
            val srcs = o["files"]!!.jsonArray.map { val rows = StatementImport.csv(it.s); StatementImport.Source(rows, StatementImport.detect(rows)) }
            val p = StatementImport.preview(srcs, db, CalendarDay(2026, 12, 14))
            diff(o["rows"], JsonArray(p.rows.map { strs(listOf(it.date, it.merchant, f(it.amount), b(it.duplicate), b(it.repeatInFile), b(it.included))) }), "#$n", bad)
        }
        check(bad, imps.size, "imports")
    }

    // Equal amounts in "still to come" are ordered by name; Swift's String < and Kotlin's compareTo must agree on umlauts,
    // decomposed letters, ligatures and characters outside the BMP (Founder 2026-12-14).
    @Test fun stillToComeTiesOrderAsSwiftDoes() {
        val bad = mutableListOf<String>(); val ties = all["ties"]!!.jsonArray
        for (t in ties) {
            val o = t.jsonObject; val db = JadeDB.of(o["store"].toString().toByteArray()); val day = CalendarDay(2026, 12, 14)
            val l = Ledger.of(db.profile!!, db.transactions, db.incomes, CycleBounds.offset(0, db.cycleRule, day), CycleBounds.offset(1, db.cycleRule, day), db.categoryKeys)
            diff(o["dues"], strs(l.stillToCome.map { "${it.name}=${f(it.amount)}" }), "#${o["n"]}", bad)
        }
        check(bad, ties.size, "ties")
    }
}
