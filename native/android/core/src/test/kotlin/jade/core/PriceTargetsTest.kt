package jade.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.Instant

/** Ports PriceTargetsTests and PulseTests' arithmetic. The vectors are the real price-target block of the web, run in a vm. */
class PriceTargetsTest {
    private val v = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), "pt_vectors.json").readText()).jsonObject
    private val now = v["nowMs"]!!.jsonPrimitive.doubleOrNull!!
    private fun rows(k: String) = v[k]!!.jsonArray.map { it.jsonObject }
    private fun targets(a: JsonElement?) = (a as? JsonArray).orEmpty().mapNotNull { PriceTarget.of(it.jsonObject) }
    private fun JsonObject.st(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
    private fun num(a: JsonElement?) = (a as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
    private fun strs(a: JsonElement?) = (a as? JsonArray).orEmpty().map { it.jsonPrimitive.content }
    private fun bool(a: JsonElement?) = (a as JsonPrimitive).booleanOrNull!!
    private fun quotes(a: JsonElement?) = (a as? JsonObject).orEmpty().mapNotNull { (k, q) -> (q as? JsonObject)?.let { PriceTargets.jsNum(it["price"]) }?.let { k to it } }.toMap()
    private fun hits(a: JsonElement?) = a!!.jsonArray.map { val o = it.jsonObject; PriceTargets.Hit(o.st("id")!!, o.st("symbol")!!, o.st("direction")!!, num(o["target"])!!, num(o["price"])!!, num(o["at"])!!) }
    private fun priceNow(s: JsonObject): (String) -> Double? {
        val q = (s["WATCH_QUOTES"] as? JsonObject).orEmpty().mapNotNull { (k, x) -> num((x as? JsonObject)?.get("price"))?.let { k to Quote(it, null, null, null, null) } }.toMap()
        val ser = (s["MARKET_SERIES"] as? JsonObject).orEmpty().mapValues { (_, a) -> a.jsonArray.map { val o = it.jsonObject; Close(o.st("d")!!, num(o["c"])!!) } }
        val h = (s["HOLD"] as? JsonArray).orEmpty().map { val r = it.jsonObject; Holding("h", r.st("symbol")!!, "", 1.0, 1.0, num(r["current_price"]) ?: 0.0) }
        return { PriceTargets.priceNow(it, q, ser, h) }
    }
    private fun owned(s: JsonObject) = ((s["HOLD"] as? JsonArray).orEmpty() + (s["WATCH"] as? JsonArray).orEmpty()).map { it.jsonObject.st("symbol")!!.uppercase() }.toSet()
    private fun db(o: String) = JadeDB.of(o.toByteArray())

    @Test fun evaluate() { val ts = targets(v["evalTargets"]); for (r in rows("evaluate")) assertEquals(hits(r["out"]), PriceTargets.evaluate(ts, quotes(r["quotes"]), now)) }

    @Test fun words() {
        for (r in rows("horizonOf")) assertEquals(r["out"]!!.jsonPrimitive.intOrNull, PriceTargets.horizonOf(PriceTarget("x", "X", 1.0, "above", r.st("created_at"), r.st("expires_at"))))
        for (r in rows("clause")) assertEquals(r.st("out"), PriceTargets.clause(r.st("direction")!!, PriceTargets.jsNum(r["price"])!!))
        for (r in rows("horizonLabel")) assertEquals(r.st("out"), PriceTargets.horizonLabel(if (r["n"] is JsonNull) 0 else PriceTargets.jsNum(r["n"])?.toInt() ?: 0))
        for (r in rows("when")) { val m = num(r["minutes"]); assertEquals(r.st("out"), PriceTargets.whenText(m?.let { now + it * 60000 }, now)) }
    }

    @Test fun distance() {
        for (r in rows("distance")) {
            val p = PriceTargets.parseFloat(r.st("price")!!); val n = num(r["now"])
            assertEquals(r.st("text"), PriceTargets.distance("X", p, n).lines.joinToString("\n"))
            val w = num(r["farPct"]); val g = PriceTargets.farPct(p, n)
            assertEquals(w == null, g == null); assertEquals(w ?: 0.0, g ?: 0.0, 1e-9)
        }
    }

    @Test fun lists() {
        val l = v["lists"]!!.jsonObject; val ts = targets(l["targets"]); val seen = strs(l["staleSeen"])
        assertEquals(strs(l["live"]), PriceTargets.live(ts, now = now).map { it.id })
        assertEquals(strs(l["liveNVDA"]), PriceTargets.live(ts, "NVDA", now).map { it.id })
        assertEquals(strs(l["unacked"]), PriceTargets.unacked(ts).map { it.id })
        assertEquals(strs(l["stale"]), PriceTargets.stale(ts, seen, now).map { it.id })
        assertEquals(l["expired"]!!.jsonArray.map { bool(it) }, ts.map { PriceTargets.expired(it, now) })
    }

    @Test fun ladder() {
        for (r in rows("rung")) {
            val st = r.st("stored"); val bg = bool(r["wake"])
            assertEquals(r.st("chosen"), PriceTargets.rung(st).name); assertEquals(r.st("effective"), PriceTargets.effective(st, bg).name)
            assertEquals(r["states"]!!.jsonArray.map { bool(it.jsonObject["ok"]) }, PriceTargets.Rung.entries.map { PriceTargets.rungState(it, bg) == null })
        }
    }

    @Test fun sweeps() {
        for (r in rows("sweeps")) {
            val ts = targets(r["targets"]); val q = quotes(r["quotes"]); val fail = strs(r["failIds"])
            val qs = mutableListOf<List<String>>(); val marked = mutableListOf<String>(); val notified = mutableListOf<List<String>>()
            val res = PriceTargets.sweep(PriceTargets.SweepIO(now, { ts }, { qs.add(it); q }, { marked.add(it.id); it.id !in fail }, { h -> notified.add(h.map { it.id }) }))
            val out = r["out"]!!.jsonObject; val calls = r["calls"]!!.jsonObject; val n = r.st("name")
            assertEquals(n, strs(out["checked"]).sorted(), res.checked.sorted()); assertEquals(n, hits(out["hits"]), res.hits); assertEquals(n, bool(out["quotesNull"]), res.quotes == null)
            assertEquals(n, calls["quotes"]!!.jsonArray.map { strs(it) }, qs); assertEquals(n, strs(calls["marked"]), marked); assertEquals(n, calls["notified"]!!.jsonArray.map { strs(it) }, notified)
        }
    }

    @Test fun notifications() {
        for (r in rows("notify")) if ("alertsOff" !in r) {
            val w = r["out"]!!.jsonArray.first().jsonObject; val g = PriceTargets.notification(hits(r["hits"]))!!
            assertEquals(w.st("title"), g.first); assertEquals(w.st("body"), g.second)
        }
        assertNull(PriceTargets.notification(emptyList()))
    }

    @Test fun saves() {
        for (r in rows("saves")) {
            val n = r.st("name")!!; val state = r["state"]!!.jsonObject; val all = targets(state["PTARG"]); val sym = r.st("sym")!!; val id = r.st("id"); val pn = priceNow(state)(sym)
            val op = r["opened"]!!.jsonObject
            var d = PriceTargets.draft(sym, all.firstOrNull { it.id == id }, pn)
            assertEquals(n, op.st("price"), d.price); assertEquals(n, op.st("dir"), d.direction); assertEquals(n, op["days"]!!.jsonPrimitive.intOrNull, d.days); assertEquals(n, op.st("sym"), d.symbol)
            val e = r["edit"]!!.jsonObject
            e.st("price")?.let { d = d.copy(price = it) }; e.st("dir")?.let { d = d.copy(direction = it) }; (e["days"] as? JsonPrimitive)?.intOrNull?.let { d = d.copy(days = it) }; e.st("note")?.let { d = d.copy(note = it) }
            val out = r["out"]!!.jsonObject
            val c = PriceTargets.check(d, all, pn, now)
            if (n == "price comma junk") { assertEquals(PriceTargets.SaveCheck.Ok(95.5, 90), c); continue }
            when (c) {
                is PriceTargets.SaveCheck.Error -> { assertEquals(n, out.st("err"), c.msg); assertTrue(n, !bool(out["saved"])) }
                PriceTargets.SaveCheck.Flip -> assertTrue(n, bool(out["flip"]))
                is PriceTargets.SaveCheck.Ok -> {
                    assertTrue(n, bool(out["saved"])); val row = out["row"]!!.jsonObject
                    val w = db("""{"price_targets":${state["PTARG"] ?: "[]"}}""").savingTarget(d, c.price, c.days, Instant.ofEpochMilli(now.toLong()))
                    val st = w.first.rawObject.table("price_targets").first { it.st("id") == w.second }
                    for (k in listOf("symbol", "direction", "note", "expires_at")) assertEquals("$n $k", row.st(k), st.st(k))
                    assertEquals(n, num(row["target_price"]), num(st["target_price"])); assertEquals(n, out.st("toast"), PriceTargets.savedText(d.symbol, c.price))
                    if (id != null) assertEquals(n, c.days, PriceTargets.horizonOf(w.first.priceTargets.first { it.id == id }))
                }
            }
        }
    }

    @Test fun markers() {
        for (r in rows("markers")) {
            val state = r["state"]!!.jsonObject; val sym = r.st("sym")!!
            val m = PriceTargets.marker(sym, targets(state["PTARG"]), bool(r["market"]), priceNow(state)(sym), if (sym.uppercase() in strs(r["checked"])) now - 180_000 else null, now)
            assertEquals(r.st("name"), r.st("kind"), m?.kind?.name ?: "none"); assertEquals(r.st("name"), r.st("text"), m?.text ?: "")
        }
    }

    @Test fun cards() {
        for (r in rows("cards")) {
            val n = r.st("name"); val state = r["state"]!!.jsonObject; val all = targets(state["PTARG"]); val market = bool(r["market"]); val scope = (r["scope"] as? JsonArray)?.let { strs(it) }; val pn = priceNow(state); val own = owned(state)
            assertEquals(n, strs(r["crossing"]), PriceTargets.crossingCards(all, scope, own, pn, now).map { c -> (listOf(c.title, c.parts[0], "· " + c.parts.drop(1).joinToString(" · ")) + (if (c.note.isEmpty()) emptyList() else listOf(c.note)) + listOf("✕", "What moved it?")).joinToString("\n") })
            assertEquals(n, strs(r["stale"]), PriceTargets.staleCards(all, strs(r["staleSeen"]), scope, own, market, pn, now).map { c -> (listOf(c.title, c.body) + (if (c.note.isEmpty()) emptyList() else listOf(c.note)) + listOf("✕", "Let it go", c.keepLabel)).joinToString("\n") })
            val sym = r.st("detailSym") ?: continue
            val text = when (val d = PriceTargets.detail(sym, all, market, pn(sym), if (sym in strs(r["checked"])) now - 7_200_000 else null, now)) {
                PriceTargets.Detail.None -> ""
                is PriceTargets.Detail.Paused -> "Watching for\n" + d.rows.joinToString("\n") { it.title } + " Watching is paused. Price alerts need live prices, which are part of Max — your targets are kept exactly as you left them and start being checked again the moment it is back."
                is PriceTargets.Detail.Empty -> (if (d.hint) "No alert on this one. Set a price and Jade tells you when it gets there, so you do not have to keep looking. " else "") + "Alert me at a price"
                is PriceTargets.Detail.Live -> (listOf("Watching for") + d.rows.flatMap { listOf(it.title) + (if (it.sub.isEmpty()) emptyList() else listOf(it.sub)) } + (if (d.canAdd) listOf("Add a second alert") else emptyList())).joinToString("\n")
            }
            assertEquals(n, r.st("detail"), text)
        }
    }

    @Test fun writes() {
        val rn = v["renew"]!!.jsonObject; val b = rn["before"]!!.jsonObject; val p = rn["patch"]!!.jsonObject
        val d = db("""{"price_targets":[{"id":"r1","symbol":"NVDA","target_price":90,"direction":"below","created_at":"${b.st("created_at")}","expires_at":"${b.st("expires_at")}"}]}""")
        val r = d.renewingTarget("r1", Instant.ofEpochMilli(now.toLong()))!!
        val row = r.first.rawObject.table("price_targets")[0]
        assertEquals(p.st("expires_at"), row.st("expires_at")); assertEquals(p.st("created_at"), row.st("created_at")); assertEquals(rn.st("toast"), PriceTargets.renewedText("NVDA", r.second))
        val cl = v["cleanup"]!!.jsonObject
        assertEquals(cl.st("toast"), PriceTargets.cleanedText(cl["removed"]!!.jsonPrimitive.intOrNull!!, "GONE")); assertEquals(cl.st("toastOne"), PriceTargets.cleanedText(1, "gone"))
        val ts = targets(v["lists"]!!.jsonObject["targets"]).sortedByDescending { it.createdAt ?: "" }
        val lines = ts.map { "${it.key} · ${PriceTargets.dirLabel(it.direction)} $${JSNumber.toFixed(it.targetPrice!!, 2)} ${PriceTargets.stateLine(it, now)}" }
        assertEquals(lines, v["rollup"]!!.jsonPrimitive.content.split("\n").filter { it.isNotEmpty() }.takeLast(lines.size))
    }

    @Test fun store() {
        val d = db("""{"price_targets":[{"id":"a","symbol":"AAPL","target_price":200,"direction":"above"},{"id":"b","symbol":"MSFT","target_price":300,"direction":"below"}]}""")
        val f = d.markingFired(listOf(PriceTargets.Hit("a", "AAPL", "above", 200.0, 201.5, now), PriceTargets.Hit("zz", "X", "above", 1.0, 2.0, now)))
        assertEquals(listOf("a"), f.second); assertEquals(listOf(v.st("now"), null), f.first.priceTargets.map { it.firedAt }); assertEquals(201.5, f.first.priceTargets[0].firedPrice!!, 0.0)
        assertEquals(listOf("b"), PriceTargets.evaluate(f.first.priceTargets, mapOf("AAPL" to 210.0, "MSFT" to 100.0), now).map { it.id })
        val a = f.first.ackingTarget("a"); assertTrue(PriceTargets.unacked(a.priceTargets).isEmpty()); assertEquals(listOf("a"), a.removingTarget("b").priceTargets.map { it.id })
    }

    @Test fun parse() {
        assertEquals(95.0, PriceTargets.parseFloat("95abc")!!, 0.0); assertEquals(100.0, PriceTargets.parseFloat("1e2")!!, 0.0); assertEquals(0.5, PriceTargets.parseFloat(" .5")!!, 0.0); assertNull(PriceTargets.parseFloat("abc")); assertNull(PriceTargets.parseFloat(""))
        assertEquals(95.5, PriceTargets.parsePrice("95,5")!!, 0.0); assertEquals(1.095, PriceTargets.parsePrice("1.095,50")!!, 0.0); assertEquals(95.25, PriceTargets.parsePrice("95.25")!!, 0.0)
    }

    private fun h(sym: String, q: Double, p: Double) = Holding(sym, sym, "", q, p, p)
    @Test fun pulse() {
        val c = Pulse.concentration(listOf(h("A", 1.0, 50.0), h("B", 1.0, 30.0), h("C", 1.0, 15.0), h("D", 1.0, 5.0), h("A", 0.0, 9.0)))!!
        assertEquals(listOf("A", "B", "C", "D"), c.shares.map { it.symbol }); assertEquals(Pulse.Band.high, c.band); assertEquals(95.0, c.top3!!, 1e-9); assertNull(c.singlePct)
        assertNull(Pulse.concentration(listOf(h("A", 0.0, 5.0))))
        assertEquals("EUR", Pulse.baseCode("€")); assertEquals("USD", Pulse.baseCode("$"))
        val cur = Pulse.currencies(listOf(h("SAP.DE", 1.0, 100.0), h("AAPL", 1.0, 100.0)), "EUR", live = mapOf("USD" to 1.0, "EUR" to 1.0))!!
        assertEquals(2, cur.guessed); assertEquals("EUR", cur.base); assertEquals(setOf("EUR", "USD"), cur.slices.map { it.code }.toSet())
    }
}
