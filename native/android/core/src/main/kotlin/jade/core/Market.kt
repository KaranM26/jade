package jade.core

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** G3, G4, G7: live market data. Port of MarketAPI, StockDetail and the market half of Portfolio and Watchlist. Only public ticker symbols are sent, never a quantity, a price paid or a value. Max-only on the server. */
private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun JsonObject.num(k: String) = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull?.takeIf { it.isFinite() }

data class Close(val d: String, val c: Double)

data class Quote(val price: Double, val change: Double? = null, val changePct: Double? = null, val currency: String? = null, val asOf: String? = null) {
    /** A quote in pence becomes pounds; the percentage is a ratio and stays. */
    fun normalised() = if (!Invest.isPence(currency)) this else Quote(price / 100, change?.div(100), changePct, "GBP", asOf)
    companion object { fun of(e: JsonElement?): Quote? = (e as? JsonObject)?.let { o -> o.num("price")?.let { Quote(it, o.num("change"), o.num("changePct"), o.str("currency"), o.str("asOf")).normalised() } } }
}

/** What the `market` function says a symbol is. A null resolves as unknown; an untyped object as equity. */
data class Fundamentals(val type: String, val sector: String? = null, val name: String? = null, val eps: Double? = null, val pe: Double? = null, val peg: Double? = null, val pb: Double? = null, val marketCap: Double? = null, val divYield: Double? = null,
                        val profitMargin: Double? = null, val beta: Double? = null, val wk52hi: Double? = null, val wk52lo: Double? = null, val industry: String? = null, val description: String? = null,
                        val currency: String? = null, val listedCurrency: String? = null, val viaSymbol: String? = null, val pence: Boolean = false, val staleAsOf: String? = null) {
    val isFundLike get() = type == "etf" || type == "fund"
    val hasStats get() = type == "equity"
    /** A saved 52-week range can be older than today's prices: a close this app has seen stretches it, so the price is never outside its own range. */
    fun widened(seen: List<Double>): Fundamentals {
        if (wk52lo == null || wk52hi == null || seen.isEmpty()) return this
        return copy(wk52lo = minOf(wk52lo, seen.min()), wk52hi = maxOf(wk52hi, seen.max()))
    }
    companion object {
        fun of(e: JsonElement?): Fundamentals {
            val o = e as? JsonObject ?: return Fundamentals("unknown")
            fun s(k: String) = o.str(k)?.takeIf { it.isNotEmpty() }
            return Fundamentals(o.str("type")?.takeIf { it.isNotEmpty() } ?: "equity", o.str("sector"), o.str("name"), o.num("eps"), o.num("pe"), o.num("peg"), o.num("pb"), o.num("marketCap"), o.num("divYield"), o.num("profitMargin"), o.num("beta"), o.num("wk52hi"), o.num("wk52lo"),
                s("industry"), s("description"), Invest.pounds(s("currency")), Invest.pounds(s("listedCurrency")), s("viaSymbol"), Invest.isPence(s("listedCurrency") ?: s("currency")), s("stale_as_of"))
        }
    }
}

data class SearchHit(val symbol: String, val name: String, val exchange: String, val type: String, val currency: String)

class MarketApi(private val client: CloudClient) {
    /** A gate arrives as HTTP 200. */
    private fun call(fn: String, body: JsonElement): JsonObject {
        val o = try { JadeDB.json.parseToJsonElement(client.invoke(fn, body)) as? JsonObject } catch (e: CloudError) { throw e } catch (_: Exception) { null } ?: throw CloudError.Decoding(fn)
        val error = o.str("error")
        if (error == "gate") (o["gate"] as? JsonObject)?.let { g -> g.str("reason")?.let { r -> throw CloudError.Gate(GateDenial(r, g.str("tier"), g.num("remaining")?.toInt(), g.str("feature"), g.str("resets"))) } }
        if (error != null) throw CloudError.Server(error)
        return o
    }
    private fun op(op: String, syms: List<String>) = buildJsonObject { put("op", op); putJsonArray("symbols") { syms.forEach { add(JsonPrimitive(it)) } } }

    /** Only the watchlist's symbols and names leave the phone, never a note. */
    fun discover(watch: List<WatchItem>): List<DiscoverItem> {
        if (watch.isEmpty()) return emptyList()
        val o = call("discover", buildJsonObject { putJsonArray("watchlist") { watch.forEach { w -> add(buildJsonObject { put("symbol", w.symbol.uppercase()); put("name", w.name) }) } }; put("lang", L10n.language) })
        val items = (o["discover"] as? JsonArray).orEmpty().mapNotNull(DiscoverItem::of)
        if (items.isEmpty()) throw CloudError.Decoding("discover")
        return items
    }

    fun quotes(raw: List<String>): Map<String, Quote> {
        val s = symbols(raw); if (s.isEmpty()) return emptyMap()
        val q = call("quotes", buildJsonObject { putJsonArray("symbols") { s.forEach { add(JsonPrimitive(it)) } } })["quotes"] as? JsonObject ?: return emptyMap()
        return q.mapNotNull { (k, v) -> Quote.of(v)?.let { k to it } }.toMap()
    }
    /** ~90 daily closes. A symbol the server omitted is left out so the next ask retries it; one present with [] stays []. */
    fun history(raw: List<String>): Map<String, List<Close>> {
        val s = symbols(raw); if (s.isEmpty()) return emptyMap()
        val r = call("market", op("history", s))["series"] as? JsonObject ?: return emptyMap()
        return s.filter { it in r }.associateWith { k -> (r[k] as? JsonArray).orEmpty().mapNotNull { p -> (p as? JsonObject)?.let { o -> o.str("d")?.let { d -> o.num("c")?.let { c -> Close(d, c) } } } } }
    }
    fun fundamentals(raw: List<String>): Map<String, Fundamentals> {
        val s = symbols(raw); if (s.isEmpty()) return emptyMap()
        val r = call("market", op("fundamentals", s))["fundamentals"] as? JsonObject ?: return emptyMap()
        return s.filter { it in r }.associateWith { Fundamentals.of(r[it]) }
    }
    /** Dated public headlines, fetched only when a read is asked for. */
    fun news(symbol: String): List<StockDetail.Headline>? {
        val k = symbols(listOf(symbol)).firstOrNull() ?: return null
        val r = call("market", op("news", listOf(k)))["news"] as? JsonObject ?: return null
        if (k !in r) return null
        return (r[k] as? JsonArray).orEmpty().mapNotNull { h -> (h as? JsonObject)?.let { o -> o.str("title")?.let { t -> o.str("date")?.let { d -> StockDetail.Headline(t, d, o.str("source") ?: "") } } } }
    }
    /** What is typed goes to the data provider and is never stored. */
    fun search(query: String): List<SearchHit> {
        val q = query.trim(); if (q.isEmpty()) return emptyList()
        val r = call("market", buildJsonObject { put("op", "search"); put("q", q.take(40)) })["results"] as? JsonArray ?: return emptyList()
        return r.mapNotNull { h -> (h as? JsonObject)?.let { o -> o.str("symbol")?.takeIf { it.isNotEmpty() }?.let { s -> SearchHit(s, o.str("name") ?: "", o.str("exchange") ?: "", o.str("type") ?: "", Invest.pounds(o.str("currency")) ?: "") } } }
    }
    fun stockRead(payload: JsonObject): StockDetail.Read {
        val o = call("stock-read", payload)
        val r = StockDetail.Read(StockDetail.deDash(o.str("moved") ?: ""), StockDetail.deDash(o.str("read") ?: ""))
        if (r.moved.isEmpty() && r.read.isEmpty()) throw CloudError.Decoding("stock-read")
        return r
    }
    companion object {
        /** Upper-cased, trimmed, unique, first 25: the server's own cap. */
        fun symbols(raw: List<String>) = raw.map { it.trim().uppercase() }.filter { it.isNotEmpty() }.distinct().take(25)
    }
}

object MarketPortfolio {
    /** The one user fact `stock-read` may receive: a percentage, a month, a rounded number of months, and whether the date was typed. */
    data class Since(val basis: String, val month: String, val monthsHeld: Int, val pct: Double)
    fun since(symbol: String, hs: List<Holding>, today: CalendarDay): Since? {
        val h = hs.firstOrNull { it.key == symbol.uppercase() } ?: return null
        val c = Portfolio.calc(h); val date = Portfolio.buyDate(h) ?: return null; val d = Portfolio.daysHeld(h, today) ?: return null
        if (c.cost <= 0 || !c.plp.isFinite()) return null
        return Since(if (Portfolio.confirmed(h)) "bought" else "added", date.take(7), max(0, floor(d / 30.44 + 0.5).toInt()), floor(c.plp * 10 + 0.5) / 10)
    }

    /** `secLabel(s)`: lower-case, then each a to z after a word boundary upper-cased. */
    fun secLabel(s: String): String {
        val out = StringBuilder(); var prev: Char? = null
        for (ch in s.trim().lowercase()) { val word = prev?.let { it.code < 128 && (it.isLetterOrDigit() || it == '_') } ?: false; out.append(if (ch in 'a'..'z' && !word) ch.uppercaseChar() else ch); prev = ch }
        return out.toString()
    }

    /** 0 a sector's slot (1..8, 8 being Other), -1 ETFs, -2 unclassified. */
    data class Bucket(val label: String, val value: Double, val pct: Double, val slot: Int)
    data class Split(val buckets: List<Bucket>, val total: Double, val n: Int, val classified: Int)
    /** Weighted by value when `weights` is given (a zero or negative weight drops the item), else one each. Past seven sectors the rest fold into Other. */
    fun sectorSplit(symbols: List<String>, weights: List<Double>? = null, fund: Map<String, Fundamentals>): Split {
        val secs = linkedMapOf<String, Double>(); var etf = 0.0; var nc = 0.0; var total = 0.0; var n = 0; var classified = 0
        symbols.forEachIndexed { i, raw ->
            val w = weights?.get(i) ?: 1.0
            if (weights != null && !(w > 0)) return@forEachIndexed
            n++; total += w
            val f = fund[raw.uppercase()]
            if (f == null) nc += w
            else if (f.isFundLike) { classified++; etf += w }
            else { val s = if (f.hasStats && !f.sector.isNullOrEmpty()) secLabel(f.sector) else ""; if (s.isEmpty()) nc += w else { classified++; secs[s] = (secs[s] ?: 0.0) + w } }
        }
        var arr = secs.entries.map { it.key to it.value }.sortedByDescending { it.second }; var other = 0.0
        if (arr.size > 7) { other = arr.drop(7).sumOf { it.second }; arr = arr.take(7) }
        val rows = arr.mapIndexed { i, p -> Triple(p.first, p.second, i + 1) } + listOfNotNull(if (other > 0) Triple(L10n.tr("Other"), other, 8) else null, if (etf > 0) Triple("ETFs", etf, -1) else null, if (nc > 0) Triple(L10n.tr("Unclassified"), nc, -2) else null)
        return Split(rows.map { Bucket(it.first, it.second, if (total > 0) it.second / total * 100 else 0.0, it.third) }, total, n, classified)
    }
    fun sectorSplit(hs: List<Holding>, fund: Map<String, Fundamentals>, ctx: Invest.Ctx? = null) = sectorSplit(hs.map { it.symbol }, hs.map { h -> val v = h.qty * h.currentPrice; if (ctx != null) ctx.convert(v, h) ?: 0.0 else v }, fund)

    fun sparkUp(s: List<Close>?): Boolean? = if (s == null || s.size < 2) null else s.last().c >= s.first().c

    /** Today's holdings valued over the dates every charted symbol shares; one without a series is flat at its current price. Under five dates, nothing. With `today`, a final point so "now" equals the hero. */
    fun series(hs: List<Holding>, history: Map<String, List<Close>>, today: CalendarDay? = null, ctx: Invest.Ctx? = null): Pair<List<String>, List<Double>>? {
        if (hs.isEmpty()) return null
        class P(val qty: Double, val cur: Double, val map: Map<String, Double>, val has: Boolean)
        val parts = hs.mapNotNull { h ->
            val k = if (ctx != null) ctx.convert(1.0, h) ?: return@mapNotNull null else 1.0
            val s = history[h.key]; P(h.qty * k, h.currentPrice, s.orEmpty().associate { it.d to it.c }, (s?.size ?: 0) > 1)
        }
        val with = parts.filter { it.has }; val first = with.firstOrNull() ?: return null
        val dates = first.map.keys.sorted().filter { d -> with.drop(1).all { d in it.map } }
        if (dates.size < 5) return null
        val vals = dates.map { d -> parts.sumOf { it.qty * if (it.has) it.map.getValue(d) else it.cur } }.toMutableList(); val ds = dates.toMutableList(); val t = today?.iso
        if (t != null && t >= dates.last() && parts.all { it.cur > 0 }) { val now = parts.sumOf { it.qty * it.cur }; if (t == dates.last()) vals[vals.size - 1] = now else { ds.add(t); vals.add(now) } }
        return ds to vals
    }

    /** Every holding's return on one scale, in percent of the track. The zero line is centred only when returns straddle it. */
    data class BarRow(val symbol: String, val plp: Double, val left: Double, val width: Double)
    data class Bars(val rows: List<BarRow>, val zero: Double, val ref: Double, val total: Double) { val best get() = rows[0] }
    fun returnBars(hs: List<Holding>, ctx: Invest.Ctx? = null): Bars? {
        if (hs.size < 2) return null
        val rows = hs.map { it.key to Portfolio.calc(it).plp }.filter { it.second.isFinite() }.sortedByDescending { it.second }
        if (rows.size < 2) return null
        val c = ctx; val tot = if (c != null) Invest.totals(hs, c).plp else hs.fold(0.0 to 0.0) { a, h -> val k = Portfolio.calc(h); (a.first + k.value) to (a.second + k.cost) }.let { (v, co) -> if (co > 0) (v - co) / co * 100 else 0.0 }
        val mx = max(max(5.0, rows.maxOf { abs(it.second) }), abs(tot)); val neg = rows.any { it.second < 0 }; val pos = rows.any { it.second >= 0 }
        val zero = if (neg && pos) 50.0 else if (neg) 100.0 else 0.0; val span = if (neg && pos) 49.0 else 98.0
        fun w(v: Double) = min(span, abs(v) / mx * span)
        return Bars(rows.map { (s, p) -> BarRow(s, p, if (p >= 0) zero else zero - w(p), w(p)) }, zero, zero + (if (tot >= 0) 1 else -1) * w(tot), tot)
    }
    fun pct(v: Double) = (if (v >= 0) "+" else "−") + Money.num(abs(v), 1) + "%"
    fun barsRef(total: Double) = L10n.tr("Whole portfolio: {0}", pct(total))
    fun barsVerdict(b: Bars) = if (b.best.plp >= 0) L10n.tr("{0} is doing the most work at {1}.", b.best.symbol, pct(b.best.plp)) else L10n.tr("{0} has held up best at {1}.", b.best.symbol, pct(b.best.plp))

    /** `secChip`: "ETFs" for a fund, the sector for a stock that has one, nothing otherwise, never a wrong label. */
    fun chip(symbol: String, fund: Map<String, Fundamentals>): String? {
        val f = fund[symbol.uppercase()] ?: return null
        if (f.isFundLike) return "ETFs"
        return if (f.hasStats && !f.sector.isNullOrEmpty()) secLabel(f.sector).takeIf { it.isNotEmpty() } else null
    }
    fun pounds(s: List<Close>) = s.map { Close(it.d, it.c / 100) }
}

object StockDetail {
    data class Headline(val title: String, val date: String, val source: String)
    data class Read(val moved: String, val read: String)
    data class Stat(val label: String, val value: String, val sub: String, val wide: Boolean)
    data class Hero(val price: Double?, val dayPct: Double?, val moPct: Double?) { val up get() = (moPct ?: dayPct ?: 0.0) >= 0 }
    val sectorLabel: String get() = L10n.tr("Sector")

    fun displayName(sym: String, fund: Fundamentals?, holdings: List<Holding>, watch: List<WatchItem>): String {
        val k = sym.uppercase()
        return fund?.name?.takeIf { it.isNotEmpty() } ?: holdings.firstOrNull { it.key == k }?.name?.takeIf { it.isNotEmpty() } ?: watch.firstOrNull { it.symbol.uppercase() == k }?.name?.takeIf { it.isNotEmpty() } ?: k
    }
    fun fmtBig(n: Double?): String? {
        if (n == null || !n.isFinite()) return null
        val a = abs(n)
        return when { a >= 1e12 -> Money.num(n / 1e12, 2) + "T"; a >= 1e9 -> Money.num(n / 1e9, 1) + "B"; a >= 1e6 -> Money.num(n / 1e6, 0) + "M"; else -> floor(n + 0.5).toLong().toString() }
    }
    fun sPct(n: Double, d: Int = 2) = (if (n >= 0) "+" else "") + Money.num(n, d) + "%"
    fun clampDesc(raw: String): String {
        val s = raw.trim(); if (s.length <= 520) return s
        val cut = s.substring(0, 520); val end = maxOf(cut.lastIndexOf(". "), cut.lastIndexOf("! "), cut.lastIndexOf("? "))
        if (end > 300) return cut.substring(0, end + 1).trim()
        val sp = cut.lastIndexOf(" ")
        return cut.substring(0, if (sp > 0) sp else 520).trim() + "…"
    }
    fun stats(f: Fundamentals, cur: String): List<Stat> {
        val c = if (cur.isEmpty()) "" else " $cur"; val out = arrayListOf<Stat>()
        fun push(l: String, v: String?, sub: String = "", wide: Boolean = false) { if (!v.isNullOrEmpty()) out.add(Stat(l, v, sub, wide)) }
        push("EPS", f.eps?.let { Money.num(it, 2) + c })
        push(L10n.tr("P/E ratio"), f.pe?.let { Money.num(it, 1) }, f.peg?.let { "PEG " + Money.num(it, 2) } ?: "")
        push(L10n.tr("Market cap"), fmtBig(f.marketCap)?.let { it + c })
        push(L10n.tr("Dividend yield"), f.divYield?.let { Money.num(it * 100, 2) + "%" })
        push(L10n.tr("Profit margin"), f.profitMargin?.let { Money.num(it * 100, 1) + "%" })
        push(L10n.tr("Beta"), f.beta?.let { Money.num(it, 2) }, f.pb?.let { "P/B " + Money.num(it, 1) } ?: "")
        if (f.wk52lo != null && f.wk52hi != null) push(L10n.tr("52-week range"), Money.num(f.wk52lo, 2) + " – " + Money.num(f.wk52hi, 2))
        push(sectorLabel, f.sector, f.industry ?: "", true)
        return out
    }
    /** The last close, the day's and the three months' change. With no series, a live quote, else the price typed on the holding. */
    fun hero(s: List<Close>?, quote: Quote?, holding: Holding?): Hero {
        if (!s.isNullOrEmpty()) { val last = s.last().c; val prev = if (s.size > 1) s[s.size - 2].c else last; val first = s[0].c
            return Hero(last, if (prev != 0.0) (last / prev - 1) * 100 else 0.0, if (first != 0.0) (last / first - 1) * 100 else 0.0) }
        if (quote != null) return Hero(quote.price, quote.changePct, null)
        return Hero(holding?.currentPrice, null, null)
    }

    /** `trendShape(s)`: the shape of the recent move, from the closes already held. Pure arithmetic; nothing extra is fetched. Returned as the JSON `stock-read` takes. */
    fun trend(s: List<Close>?): JsonObject? {
        if (s == null || s.size < 6) return null
        val last = s.last().c
        fun back(n: Int) = s[max(0, s.size - 1 - n)].c
        fun pct(a: Double, b: Double) = if (b != 0.0) (a / b - 1) * 100 else null
        fun r(v: Double?) = if (v == null || !v.isFinite()) null else floor(v * 10 + 0.5) / 10
        val rets = (1 until s.size).mapNotNull { pct(s[it].c, s[it - 1].c) }
        fun sd(a: List<Double>): Double? { if (a.size < 2) return null; val m = a.sum() / a.size; return sqrt(a.sumOf { (it - m) * (it - m) } / a.size) }
        // a session counts only if it is at least 1.5% and twice the typical daily swing, so "no single session did it" can be the honest answer
        val floorMove = max(1.5, (sd(rets) ?: 0.0) * 2)
        class J(val date: String, val pct: Double?, val a: Double)
        val jumps = (max(1, s.size - 30) until s.size).mapNotNull { i -> pct(s[i].c, s[i - 1].c)?.takeIf { abs(it) >= floorMove }?.let { d -> val p = r(d); J(s[i].d, p, abs(p ?: 0.0)) } }.sortedByDescending { it.a }
        val hi = s.maxOf { it.c }; val lo = s.minOf { it.c }; var run = 0; var i = s.size - 1
        while (i > 0) { val d = s[i].c - s[i - 1].c; if (d == 0.0) break; if (run == 0) run = if (d > 0) 1 else -1 else if ((run > 0) == (d > 0)) run += if (run > 0) 1 else -1 else break; i-- }
        fun n(v: Double?): JsonElement = v?.let { JsonPrimitive(it) } ?: JsonNull
        return buildJsonObject {
            put("window", buildJsonObject { put("from", s[0].d); put("to", s.last().d); put("sessions", s.size) })
            put("change_1w_pct", n(r(pct(last, back(5))))); put("change_1w_abs", n(r(last - back(5)))); put("change_1m_pct", n(r(pct(last, back(21))))); put("change_1m_abs", n(r(last - back(21)))); put("change_3m_pct", n(r(pct(last, s[0].c)))); put("change_3m_abs", n(r(last - s[0].c)))
            putJsonArray("biggest_daily_moves") { jumps.take(3).forEach { j -> add(buildJsonObject { put("date", j.date); put("pct", n(j.pct)) }) } }
            put("range_3m", buildJsonObject { put("high", n(r(hi))); put("low", n(r(lo))); put("position_pct", n(if (hi > lo) r((last - lo) / (hi - lo) * 100) else null)) })
            put("daily_vol_recent_pct", n(r(sd(rets.takeLast(21))))); put("daily_vol_prior_pct", n(r(sd(rets.dropLast(21))))); put("streak_sessions", run)
        }
    }

    /** Public data about the instrument, plus, only when the user holds it, a percentage and a month, never an amount. */
    fun readPayload(symbol: String, name: String, fund: Fundamentals?, series: List<Close>?, news: List<Headline>?, position: MarketPortfolio.Since?, fallbackCurrency: String, listing: String? = null, lang: String = L10n.language): JsonObject = buildJsonObject {
        val last = series?.lastOrNull()?.c; val first = series?.firstOrNull()?.c
        put("symbol", symbol.uppercase()); put("name", name); put("lang", lang); put("price", last?.let { JsonPrimitive(it) } ?: JsonNull)
        put("change_3mo_pct", if (last != null && first != null && first != 0.0) JsonPrimitive(floor((last / first - 1) * 100 * 10 + 0.5) / 10) else JsonNull)
        put("trend", trend(series) ?: JsonNull); put("currency", listing ?: fund?.currency ?: fallbackCurrency)
        put("fundamentals", fund?.widened(series.orEmpty().map { it.c })?.let { f -> buildJsonObject {
            put("type", f.type)
            for ((k, v) in listOf("eps" to f.eps, "pe" to f.pe, "peg" to f.peg, "pb" to f.pb, "marketCap" to f.marketCap, "divYield" to f.divYield, "profitMargin" to f.profitMargin, "beta" to f.beta, "wk52hi" to f.wk52hi, "wk52lo" to f.wk52lo)) v?.let { put(k, it) }
            for ((k, v) in listOf("name" to f.name, "sector" to f.sector, "industry" to f.industry, "currency" to f.currency)) v?.let { put(k, it) }
        } } ?: JsonNull)
        put("news", news?.let { JsonArray(it.take(8).map { h -> buildJsonObject { put("title", h.title); put("date", h.date); put("source", h.source) } }) } ?: JsonNull)
        put("position", position?.let { p -> buildJsonObject { put("basis", p.basis); put("month", p.month); put("months_held", p.monthsHeld); put("pct", p.pct) } } ?: JsonNull)
    }
    fun deDash(s: String) = s.replace(Regex("""\s*—\s*"""), ", ")
}

/** Each symbol with a quote above zero takes it; `currencies` (symbol to a code a quote or the market record gave) is written with `currency_src: "listing"`, whether or not the price moved. Returns how many moved. */
fun JadeDB.settingHoldingPrices(prices: Map<String, Double>, currencies: Map<String, String> = emptyMap()): Pair<JadeDB, Int> {
    var n = 0
    val out = edit { o -> o.editRows("holdings") { r ->
        val k = (r.str("symbol") ?: "").uppercase()
        prices[k]?.takeIf { it > 0 }?.let { r["current_price"] = JsonPrimitive(it); n++ }
        currencies[k]?.let { r["currency"] = JsonPrimitive(it); r["currency_src"] = JsonPrimitive("listing") }
    } }
    return out to n
}
fun JadeDB.settingHoldingCurrencies(byId: Map<String, String>): JadeDB = if (byId.isEmpty()) this else edit { o -> o.editRows("holdings") { r -> byId[r.str("id")]?.let { c -> r["currency"] = JsonPrimitive(c); r["currency_src"] = JsonPrimitive("listing") } } }

/** G6: related instruments to research, each with pros and cons. */
data class DiscoverItem(val symbol: String, val name: String, val category: String, val why: String, val pros: List<String>, val cons: List<String>) {
    /** The note keeps the model's "why": a factual takeaway, never a verdict. */
    val watchNote get() = why.ifEmpty { category }
    companion object {
        private fun dash(s: String) = s.replace(Regex("\\s*—\\s*"), ", ")
        fun of(e: kotlinx.serialization.json.JsonElement): DiscoverItem? {
            val o = e as? JsonObject ?: return null
            fun d(k: String) = dash(o.str(k) ?: "")
            val sym = (o.str("symbol") ?: "").trim().uppercase(); if (sym.isEmpty()) return null
            fun list(k: String) = (o[k] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }.map(::dash).take(3)
            return DiscoverItem(sym, d("name"), d("category"), d("why"), list("pros"), list("cons"))
        }
    }
}

/** The OLDEST stamp among the quotes. First: epoch ms of the stamp; second: whether it carries a clock time. Null when none has one: a stored price has no time and none is invented. */
fun oldestAsOf(qs: List<Quote>, zone: java.time.ZoneId = java.time.ZoneId.systemDefault()): Pair<java.time.Instant, Boolean>? = qs.mapNotNull { q ->
    val s = q.asOf ?: return@mapNotNull null
    (try { java.time.OffsetDateTime.parse(s).toInstant() } catch (_: Exception) { null })?.let { it to true }
        ?: (try { java.time.LocalDate.parse(s).atStartOfDay(zone).toInstant() } catch (_: Exception) { null })?.let { it to false }
}.minByOrNull { it.first }
