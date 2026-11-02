package jade.core

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** As StockDetailTests and PortfolioTests. The vectors are the real JS; never copied, read in place. */
class MarketTest {
    private fun vectors(n: String) = Json.parseToJsonElement(generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "native/ios/JadeApp/Tests/JadeCoreTests/$n") }.first { it.exists() }.readText()).jsonObject
    private val stock by lazy { vectors("stock_vectors.json") }
    private val port by lazy { vectors("portfolio_vectors.json") }
    private fun closes(e: JsonElement?) = e!!.jsonArray.map { val o = it.jsonObject; Close(o.getValue("d").jsonPrimitive.content, o.getValue("c").jsonPrimitive.doubleOrNull!!) }
    private fun near(a: Double?, b: JsonElement?) { if (a == null) assertTrue(b == null || b is JsonNull) else assertEquals(b!!.jsonPrimitive.doubleOrNull!!, a, 1e-9 * maxOf(1.0, kotlin.math.abs(a))) }
    private fun same(a: JsonElement?, b: JsonElement?): Boolean = when {
        a is JsonObject && b is JsonObject -> a.keys == b.keys && a.keys.all { same(a[it], b[it]) }
        a is JsonArray && b is JsonArray -> a.size == b.size && a.indices.all { same(a[it], b[it]) }
        a is JsonPrimitive && b is JsonPrimitive && a.doubleOrNull != null && b.doubleOrNull != null && !a.isString -> a.doubleOrNull == b.doubleOrNull
        else -> a == b
    }

    @Test fun formattingMatchesTheRealJs() {
        for (r in stock.getValue("fmtBig").jsonArray) { val o = r.jsonObject; assertEquals(r.toString(), o["out"]?.jsonPrimitive?.contentOrNull, StockDetail.fmtBig(o["n"]?.jsonPrimitive?.doubleOrNull)) }
        for (r in stock.getValue("sPct").jsonArray) { val o = r.jsonObject; assertEquals(o.getValue("out").jsonPrimitive.content, StockDetail.sPct(o.getValue("n").jsonPrimitive.doubleOrNull!!, o.getValue("d").jsonPrimitive.content.toInt())) }
        for (r in stock.getValue("clampDesc").jsonArray) { val o = r.jsonObject; assertEquals(o.getValue("out").jsonPrimitive.content, StockDetail.clampDesc(o.getValue("s").jsonPrimitive.content)) }
    }

    @Test fun statsMatchTheRealJs() {
        for (r in stock.getValue("stats").jsonArray) { val o = r.jsonObject
            val want = o.getValue("out").jsonArray.map { val x = it.jsonObject; StockDetail.Stat(x.getValue("label").jsonPrimitive.content, x.getValue("value").jsonPrimitive.content, x.getValue("sub").jsonPrimitive.content, x.getValue("wide").jsonPrimitive.content == "true") }
            assertEquals(o.getValue("name").toString(), want, StockDetail.stats(Fundamentals.of(o["f"]), o.getValue("cur").jsonPrimitive.content))
        }
    }

    @Test fun trendMatchesTheRealJs() {
        val all = stock.getValue("trend").jsonArray; assertTrue(all.size >= 8)
        for (r in all) { val o = r.jsonObject; val got = StockDetail.trend(closes(o["s"])); val want = o["out"]
            if (want == null || want is JsonNull) assertNull(o.getValue("name").toString(), got) else assertTrue(o.getValue("name").toString() + "\n$got\n$want", same(want, got)) }
    }

    @Test fun theReadSendsAPositionOnlyForWhatYouHoldAndNeverAnAmount() {
        val s = closes(stock.getValue("trend").jsonArray.first { it.jsonObject.getValue("name").jsonPrimitive.content == "two jumps" }.jsonObject["s"])
        val w = StockDetail.readPayload("aapl", "Apple", null, s, null, null, "EUR")
        assertEquals(JsonNull, w["position"]); assertEquals(JsonNull, w["news"]); assertEquals(JsonNull, w["fundamentals"]); assertEquals("AAPL", w.getValue("symbol").jsonPrimitive.content); assertEquals("EUR", w.getValue("currency").jsonPrimitive.content); assertTrue(w["trend"] is JsonObject)
        val h = StockDetail.readPayload("AAPL", "Apple", Fundamentals("equity"), s, List(10) { StockDetail.Headline("h$it", "2026-10-01", "x") }, MarketPortfolio.Since("bought", "2026-03", 7, 12.3), "EUR")
        assertEquals(setOf("basis", "month", "months_held", "pct"), h.getValue("position").jsonObject.keys); assertEquals(8, h.getValue("news").jsonArray.size)
        val chg = (s.last().c / s[0].c - 1) * 100; assertEquals(kotlin.math.floor(chg * 10 + 0.5) / 10, h.getValue("change_3mo_pct").jsonPrimitive.doubleOrNull!!, 0.0)
    }

    @Test fun theHeroFallsBackFromSeriesToQuoteToTypedPrice() {
        val a = StockDetail.hero(listOf(Close("2026-10-01", 100.0), Close("2026-10-02", 90.0), Close("2026-10-03", 99.0)), null, null)
        assertEquals(99.0, a.price!!, 0.0); assertEquals(10.0, a.dayPct!!, 1e-9); assertEquals(-1.0, a.moPct!!, 1e-9); assertFalse(a.up)
        val b = StockDetail.hero(null, Quote(5.0, changePct = 1.5), null); assertEquals(5.0, b.price!!, 0.0); assertNull(b.moPct); assertTrue(b.up); assertNull(StockDetail.hero(null, null, null).price)
    }

    private fun db(h: JsonElement) = JadeDB.of(buildJsonObject { put("profiles", Json.parseToJsonElement("[{\"income\":2600,\"invest_goal\":0,\"cycle_day\":1,\"currency\":\"EUR\"}]")); put("transactions", JsonArray(emptyList())); put("holdings", h) }.toString().toByteArray())

    @Test fun portfolioScenariosMatchTheRealJs() {
        val all = port.getValue("scenarios").jsonArray; assertTrue(all.size >= 17)
        for (sc in all) { val s = sc.jsonObject; val name = s.getValue("name").toString(); val e = s.getValue("expect").jsonObject; val today = CalendarDay.ofIso(s.getValue("today").jsonPrimitive.content)!!; val hs = db(s.getValue("holdings")).holdings
            hs.zip(e.getValue("holdings").jsonArray).forEach { (h, w) -> val since = MarketPortfolio.since(h.symbol, hs, today); val ws = w.jsonObject["since"]
                if (ws is JsonObject) { assertEquals(name, ws.getValue("basis").jsonPrimitive.content, since?.basis); assertEquals(name, ws.getValue("month").jsonPrimitive.content, since?.month); assertEquals(name, ws.getValue("months_held").jsonPrimitive.content.toInt(), since?.monthsHeld); assertEquals(name, ws.getValue("pct").jsonPrimitive.doubleOrNull!!, since!!.pct, 0.0) } else assertNull(name, since) }
            val fund = (s["fund"] as? JsonObject).orEmpty().mapValues { Fundamentals.of(it.value) }
            fun check(sp: MarketPortfolio.Split, w: JsonObject) {
                assertEquals(name, w.getValue("n").jsonPrimitive.content.toInt(), sp.n); assertEquals(name, w.getValue("classified").jsonPrimitive.content.toInt(), sp.classified); near(sp.total, w["total"])
                val wb = w.getValue("buckets").jsonArray; assertEquals(name, wb.size, sp.buckets.size)
                sp.buckets.zip(wb).forEach { (b, x) -> val o = x.jsonObject; assertEquals(name, o.getValue("label").jsonPrimitive.content, b.label); near(b.value, o["value"]); near(b.pct, o["pct"])
                    assertEquals(name, o.getValue("color").jsonPrimitive.content, when (b.slot) { -1 -> "--sec-etf"; -2 -> "--sec-nc"; else -> "--sec-${b.slot}" }) }
            }
            check(MarketPortfolio.sectorSplit(hs, fund), e.getValue("sectors").jsonObject); check(MarketPortfolio.sectorSplit(hs.map { it.symbol }, fund = fund), e.getValue("watchSectors").jsonObject)
            val hist = (s["series"] as? JsonObject).orEmpty().mapValues { closes(it.value) }; val ser = MarketPortfolio.series(hs, hist); val ws = e["series"]
            if (ws is JsonObject) { assertEquals(name, ws.getValue("dates").jsonArray.map { it.jsonPrimitive.content }, ser?.first); ser!!.second.zip(ws.getValue("vals").jsonArray).forEach { (a, b) -> assertEquals(name, b.jsonPrimitive.doubleOrNull!!, a, 1e-9) } } else assertNull(name, ser)
            (e["spark"] as? JsonObject).orEmpty().forEach { (k, v) -> val c = v.jsonPrimitive.content; assertEquals(name, if (c == "--ink-3") null else c == "--pos", MarketPortfolio.sparkUp(hist[k])) }
            val bars = MarketPortfolio.returnBars(hs); val wb = e["bars"]
            if (wb !is JsonObject) { assertNull(name, bars); continue }
            val rows = wb.getValue("rows").jsonArray; assertEquals(name, rows.map { it.jsonObject.getValue("sym").jsonPrimitive.content }, bars!!.rows.map { it.symbol })
            bars.rows.zip(rows).forEach { (r, w) -> val o = w.jsonObject; assertEquals(name, o.getValue("zero").jsonPrimitive.doubleOrNull!!, bars.zero, 0.0); assertEquals(name, o.getValue("ref").jsonPrimitive.content, JSNumber.toFixed(bars.ref, 1)); assertEquals(name, o.getValue("left").jsonPrimitive.content, JSNumber.toFixed(r.left, 1)); assertEquals(name, o.getValue("width").jsonPrimitive.content, JSNumber.toFixed(r.width, 1)); assertEquals(name, o.getValue("label").jsonPrimitive.content, MarketPortfolio.pct(r.plp)) }
            assertEquals(name, wb.getValue("ref").jsonPrimitive.content, MarketPortfolio.barsRef(bars.total))
            if (bars.best.plp >= 0) assertEquals(name, wb.getValue("verdict").jsonPrimitive.content, MarketPortfolio.barsVerdict(bars)) else assertEquals("${bars.best.symbol} has held up best at ${MarketPortfolio.pct(bars.best.plp)}.", MarketPortfolio.barsVerdict(bars))
        }
    }

    @Test fun refreshWritesOnlyPositiveQuotesAndKeepsTheCurrency() {
        val d = db(Json.parseToJsonElement("[{\"id\":\"a\",\"symbol\":\"aapl\",\"qty\":1,\"buy_price\":1,\"current_price\":1},{\"id\":\"b\",\"symbol\":\"MSFT\",\"qty\":1,\"buy_price\":1,\"current_price\":5}]"))
        val (o, n) = d.settingHoldingPrices(mapOf("AAPL" to 190.5, "MSFT" to 0.0), mapOf("AAPL" to "USD"))
        assertEquals(1, n); assertEquals(listOf(190.5, 5.0), o.holdings.map { it.currentPrice }); assertEquals("USD", o.holdings[0].listingCurrency); assertNull(o.holdings[1].listingCurrency)
    }

    @Test fun aPriceIsNeverOutsideItsOwn52WeekRange() {
        val f = Fundamentals.of(Json.parseToJsonElement("{\"type\":\"equity\",\"wk52lo\":234.16,\"wk52hi\":344.27,\"stale_as_of\":\"2026-09-11T11:48:48+00:00\"}"))
        assertEquals("2026-09-11T11:48:48+00:00", f.staleAsOf)
        val w = f.widened(listOf(302.2, 348.98)); assertEquals(348.98, w.wk52hi!!, 0.0); assertEquals(234.16, w.wk52lo!!, 0.0)
        assertEquals(200.0, f.widened(listOf(200.0)).wk52lo!!, 0.0); assertEquals(f, f.widened(emptyList())); assertNull(Fundamentals("equity").widened(listOf(1.0)).wk52hi)
        val p = StockDetail.readPayload("AAPL", "Apple", f, listOf(Close("2026-10-01", 300.0), Close("2026-10-02", 348.98)), null, null, "USD")
        assertEquals(348.98, p.getValue("fundamentals").jsonObject.getValue("wk52hi").jsonPrimitive.doubleOrNull!!, 0.0)
    }

    @Test fun currencyOrderAndPence() {
        val f = Fundamentals("equity", currency = "USD", listedCurrency = "EUR")
        assertEquals(Invest.Cur("GBP", false), Invest.currency("X.L", f, Quote(1.0, currency = "GBp").normalised(), null)); assertEquals(Invest.Cur("EUR", false), Invest.currency("X", f, null, null)); assertEquals(Invest.Cur("CHF", false), Invest.currency("X.DE", null, null, "CHF"))
        assertEquals(Invest.Cur("EUR", true), Invest.currency("X.DE", null, null, null)); assertEquals(Invest.Cur("USD", true), Invest.currency("X", null, null, null)); assertNull(Invest.learned("X.DE", null, null))
        val p = Quote(1000.0, 10.0, 1.0, "GBX").normalised(); assertEquals(10.0, p.price, 0.0); assertEquals(0.1, p.change!!, 0.0); assertEquals(1.0, p.changePct!!, 0.0); assertEquals("GBP", p.currency)
        assertEquals("120.00 CAD", Invest.money(120.0, Invest.Cur("CAD", false), base = "EUR")); assertEquals("€95.00", Invest.money(95.0, Invest.Cur("EUR", false), base = "EUR"))
    }

    private fun api(reply: String, sent: MutableList<String> = arrayListOf()) = MarketApi(CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.url + " " + r.body); HttpReply(200, reply) }))

    @Test fun theApiSendsOnlySymbolsAndReadsItsReplies() {
        assertEquals(listOf("AAPL", "MSFT"), MarketApi.symbols(listOf(" aapl", "AAPL", "", "msft "))); assertEquals(25, MarketApi.symbols(List(40) { "S$it" }).size)
        val sent = arrayListOf<String>()
        assertEquals(mapOf("AAPL" to Quote(10.0, changePct = 1.0, currency = "USD")), api("""{"quotes":{"AAPL":{"price":10,"changePct":1,"currency":"USD"},"BAD":{"nope":1}}}""", sent).quotes(listOf("aapl")))
        assertTrue(sent.single(), "quotes" in sent.single() && "\"symbols\":[\"AAPL\"]" in sent.single())
        val h = api("""{"series":{"A":[{"d":"2026-10-01","c":5}],"B":[]}}""").history(listOf("A", "B", "C")); assertEquals(listOf(Close("2026-10-01", 5.0)), h["A"]); assertEquals(emptyList<Close>(), h["B"]); assertFalse("C" in h)
        assertThrows(CloudError.Gate::class.java) { api("""{"error":"gate","gate":{"reason":"upgrade"}}""").quotes(listOf("A")) }
        assertEquals("GBP", api("""{"results":[{"symbol":"X.L","name":"X","currency":"GBX"},{"name":"no symbol"}]}""").search("x").single().currency)
        assertEquals("a, b", api("""{"moved":"a — b","read":""}""").stockRead(JsonObject(emptyMap())).moved); assertThrows(CloudError.Decoding::class.java) { api("""{"moved":"","read":""}""").stockRead(JsonObject(emptyMap())) }
        assertEquals("unknown", Fundamentals.of(JsonNull).type); assertTrue(Fundamentals.of(Json.parseToJsonElement("{\"sector\":\"X\"}")).hasStats); assertEquals("Health Care", MarketPortfolio.secLabel(" HEALTH CARE ")); assertEquals("Sector C & Co", MarketPortfolio.secLabel("sector c & co"))
    }
}
