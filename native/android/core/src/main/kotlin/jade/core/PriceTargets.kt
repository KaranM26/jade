package jade.core

import java.time.Instant
import java.time.format.DateTimeParseException
import java.util.UUID
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull

/** One row of `price_targets`. Numbers read as the web's `+x` reads them. */
data class PriceTarget(val id: String, val symbol: String, val targetPrice: Double?, val direction: String, val createdAt: String? = null, val expiresAt: String? = null, val firedAt: String? = null, val ackAt: String? = null, val firedPrice: Double? = null, val note: String = "") {
    val key get() = symbol.uppercase()
    val isBelow get() = direction == "below"
    companion object {
        fun of(r: JsonObject): PriceTarget? {
            val id = r.s("id") ?: return null
            fun s(k: String) = r.s(k)?.takeIf { it.isNotEmpty() }
            val fp = r["fired_price"]
            return PriceTarget(id, (r["symbol"] as? JsonPrimitive)?.content ?: "", PriceTargets.jsNum(r["target_price"]), r.s("direction") ?: "", s("created_at"), s("expires_at"), s("fired_at"), s("ack_at"),
                if (fp == null || fp is JsonNull) null else PriceTargets.jsNum(fp), r.s("note") ?: "")
        }
    }
}

/** G8: price targets and the delivery ladder. Port of PriceTargets.swift, checked against pt_vectors.json. No target price ever leaves the device: a sweep sends public tickers only. */
object PriceTargets {
    const val MAX_PER_SYMBOL = 2; const val DEFAULT_HORIZON = 90; const val FAR_PCT = 50.0
    val horizons = listOf(30, 90, 180, 365)
    private const val DAY_MS = 86_400_000.0
    val usd = Invest.Cur("USD", false)

    fun jsNum(v: JsonElement?): Double? = when {
        v == null || v is JsonNull -> 0.0
        v !is JsonPrimitive -> null
        !v.isString -> v.booleanOrNull?.let { if (it) 1.0 else 0.0 } ?: v.doubleOrNull
        else -> v.content.trim().let { t -> if (t.isEmpty()) 0.0 else t.toDoubleOrNull()?.takeIf { it.isFinite() } }
    }
    private val leading = Regex("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?")
    fun parseFloat(s: String) = leading.find(s.trimStart())?.value?.toDoubleOrNull()
    /** One comma is the decimal point: the decimal key on a European phone types it. */
    fun parsePrice(s: String): Double? { val t = s.trim(); return parseFloat(if (t.count { it == ',' } == 1 && '.' !in t) t.replace(",", ".") else t) }
    fun jsRound(x: Double) = Math.floor(x + 0.5)

    fun ms(s: String?): Double? {
        if (s.isNullOrEmpty()) return null
        return try { Instant.parse(s).toEpochMilli().toDouble() } catch (_: DateTimeParseException) {
            if (s.length == 10) CalendarDay.ofIso(s)?.let { it.serial * DAY_MS } else null
        }
    }
    fun iso(ms: Double): String = isoMillis(Instant.ofEpochMilli(ms.toLong()))

    fun expired(x: PriceTarget, now: Double): Boolean { val e = ms(x.expiresAt) ?: return false; return e <= now }
    fun live(all: List<PriceTarget>, symbol: String? = null, now: Double): List<PriceTarget> { val k = symbol?.uppercase(); return all.filter { it.firedAt == null && !expired(it, now) && (k == null || it.key == k) } }
    fun forSymbol(all: List<PriceTarget>, symbol: String): List<PriceTarget> { val k = symbol.uppercase(); return all.filter { it.key == k } }
    fun unacked(all: List<PriceTarget>) = all.filter { it.firedAt != null && it.ackAt == null }.sortedByDescending { it.firedAt }
    fun stale(all: List<PriceTarget>, seen: List<String>, now: Double) = all.filter { it.firedAt == null && expired(it, now) && it.id !in seen }.sortedBy { it.expiresAt ?: "" }

    /** Read back from the two timestamps: the nearest offered one, a tie keeping the shorter. */
    fun horizonOf(x: PriceTarget): Int {
        val e = ms(x.expiresAt) ?: return DEFAULT_HORIZON; val c = ms(x.createdAt) ?: return DEFAULT_HORIZON
        val d = jsRound((e - c) / DAY_MS)
        if (d <= 0) return DEFAULT_HORIZON
        return horizons.fold(horizons[0]) { a, b -> if (Math.abs(b - d) < Math.abs(a - d)) b else a }
    }

    data class Hit(val id: String, val symbol: String, val direction: String, val target: Double, val price: Double, val at: Double)

    /** Pure. No price is never a crossing. */
    fun evaluate(targets: List<PriceTarget>, quotes: Map<String, Double>, now: Double) = targets.mapNotNull { tg ->
        if (tg.firedAt != null || expired(tg, now)) return@mapNotNull null
        val price = quotes[tg.key]?.takeIf { it.isFinite() && it > 0 } ?: return@mapNotNull null
        val tp = tg.targetPrice?.takeIf { it.isFinite() && it > 0 } ?: return@mapNotNull null
        if (if (tg.isBelow) price <= tp else price >= tp) Hit(tg.id, tg.key, tg.direction, tp, price, now) else null
    }

    class SweepIO(val now: Double, val targets: () -> List<PriceTarget>, val quotes: (List<String>) -> Map<String, Double>, val markFired: (Hit) -> Boolean, val notify: (List<Hit>) -> Unit)
    data class SweepResult(val checked: List<String> = emptyList(), val hits: List<Hit> = emptyList(), val quotes: Map<String, Double>? = null)

    /** Read, fetch symbols only, evaluate, record, and only then notify: a crossing that could not be written down is not announced. */
    fun sweep(io: SweepIO): SweepResult {
        val live = io.targets().filter { it.firedAt == null && !expired(it, io.now) }
        if (live.isEmpty()) return SweepResult()
        val q = io.quotes(live.map { it.key }.distinct())
        if (q.isEmpty()) return SweepResult()
        val fired = evaluate(live, q, io.now).filter { io.markFired(it) }
        if (fired.isNotEmpty()) io.notify(fired)
        return SweepResult(q.keys.toList(), fired, q)
    }

    private val templates = mapOf(
        "clauseAbove" to "rise to {target}", "clauseBelow" to "fall to {target}", "dirAbove" to "rises to", "dirBelow" to "falls to",
        "checked" to "checked {when}", "neverChecked" to "not checked yet", "toGo" to "{amt} to go ({pct})",
        "far" to "That is a long way from {price}. Targets this far out usually expire before they are reached.",
        "noPrice" to "No live price for {sym} right now, so the distance is hidden. The target still saves.",
        "wrongSide" to "Watching for {sym} to {clause} would fire on the very next check — it is already past {price}.",
        "flip" to "Watch for it to {clause} instead", "cap" to "{n} alerts per symbol is the limit. Remove one first.", "errPrice" to "Enter a price above zero.",
        "saved" to "Watching {sym} for {price}.", "renewed" to "Watching {sym} again for {when}.",
        "hz30" to "30 days", "hz90" to "90 days", "hz180" to "6 months", "hz365" to "1 year",
        "crossed" to "{sym} hit your number", "crossedMore" to "{sym} and {n} more hit their numbers",
        "crossedBody" to "{sym} reached {price}. You were watching for it to {clause}.",
        "crossedBodyMore" to "{sym} reached {price}, and {n} more crossed as well. You were watching for it to {clause}.",
        "crossedBodyHeld" to "{sym} reached {price} at {time}, while notifications were quiet. You were watching for it to {clause}.",
        "crossedBodyHeldMore" to "{sym} reached {price} at {time}, while notifications were quiet, and {n} more crossed as well.",
        "crossedCard" to "You were watching for it to {clause}. It crossed at {price}.", "nowAt" to "now {price}",
        "staleTitle" to "{sym} stopped being watched", "staleBody" to "You were waiting for it to {clause}. It never got there, and the alert ran out on {date}.",
        "staleNow" to "It is at {price} now.", "staleKeep" to "Keep watching ({when})",
        "stateLive" to "watching · expires {date}", "stateHit" to "hit {date}", "stateExpired" to "expired",
        "cleanedOne" to "{sym} is gone, so its price alert went with it.", "cleanedOther" to "{n} price alerts were removed along with the symbols they were watching.",
    )
    private val webKey = mapOf("cleanedOne" to "pt.cleaned.one", "cleanedOther" to "pt.cleaned.other")
    internal fun t(key: String, vars: Map<String, String> = emptyMap()) = vars.entries.fold(L10n.web(webKey[key] ?: "pt.$key", templates.getValue(key))) { s, e -> s.replace("{${e.key}}", e.value) }

    /** A price is always in its symbol's listing currency, so a target and a quote are the same unit. */
    fun money(v: Double, c: Invest.Cur = usd) = Invest.money(v, c, base = "USD")
    fun clause(direction: String, price: Double, cur: Invest.Cur = usd) = t(if (direction == "below") "clauseBelow" else "clauseAbove", mapOf("target" to money(price, cur)))
    fun dirLabel(direction: String) = t(if (direction == "below") "dirBelow" else "dirAbove")
    fun horizonLabel(n: Int) = when (if (n in horizons) n else DEFAULT_HORIZON) { 30 -> t("hz30"); 180 -> t("hz180"); 365 -> t("hz365"); else -> t("hz90") }

    /** `ptWhen` under English `Intl.RelativeTimeFormat` with `numeric: 'auto'`. */
    fun whenText(ms: Double?, now: Double): String {
        if (ms == null || ms == 0.0) return t("neverChecked")
        val d = jsRound((ms - now) / 60000)
        fun rel(v: Double, unit: String): String {
            val n = v.toInt()
            if (L10n.isGerman) {
                val u = when (unit) { "minute" -> if (Math.abs(n) == 1) "Minute" else "Minuten"; "hour" -> if (Math.abs(n) == 1) "Stunde" else "Stunden"; else -> if (Math.abs(n) == 1) "Tag" else "Tagen" }
                if (unit == "day") { if (n == -1) return "gestern"; if (n == 1) return "morgen"; if (n == 0) return "heute" }
                return if (n <= 0) "vor ${Math.abs(n)} $u" else "in $n $u"
            }
            if (unit == "day") { if (n == -1) return "yesterday"; if (n == 1) return "tomorrow"; if (n == 0) return "today" }
            if (n == 0) return "this $unit"
            val u = if (Math.abs(n) == 1) unit else unit + "s"
            return if (n < 0) "${Math.abs(n)} $u ago" else "in $n $u"
        }
        val a = Math.abs(d)
        return t("checked", mapOf("when" to if (a < 60) rel(d, "minute") else if (a < 1440) rel(jsRound(d / 60), "hour") else rel(jsRound(d / 1440), "day")))
    }

    /** Only `false` may print the slow-cadence line. */
    fun isUS(f: Fundamentals?): Boolean? = f?.let { it.listedCurrency ?: it.currency }?.takeIf { it.isNotEmpty() }?.let { it.uppercase() == "USD" }

    /** The best price held, for distance and validation only. Never decides a crossing. */
    fun priceNow(symbol: String, quotes: Map<String, Quote>, series: Map<String, List<Close>>, holdings: List<Holding>): Double? {
        val k = symbol.uppercase()
        quotes[k]?.price?.takeIf { it.isFinite() }?.let { return it }
        series[k]?.lastOrNull()?.let { return it.c }
        return holdings.firstOrNull { it.key == k }?.currentPrice?.takeIf { it.isFinite() }
    }

    fun farPct(price: Double?, now: Double?): Double? { if (now == null || now == 0.0 || price == null || !price.isFinite() || price <= 0) return null; return (price / now - 1) * 100 }
    enum class DistanceKind { none, noPrice, toGo }
    data class Distance(val kind: DistanceKind, val lines: List<String>, val far: Boolean)
    fun distance(symbol: String, price: Double?, now: Double?, cur: Invest.Cur = usd): Distance {
        if (now == null) return Distance(DistanceKind.noPrice, listOf(t("noPrice", mapOf("sym" to symbol))), false)
        if (price == null || !price.isFinite() || price <= 0) return Distance(DistanceKind.none, emptyList(), false)
        val pct = (price / now - 1) * 100; val far = Math.abs(pct) > FAR_PCT
        val l = mutableListOf(t("toGo", mapOf("amt" to money(Math.abs(price - now), cur), "pct" to StockDetail.sPct(pct, 1))))
        if (far) l.add(t("far", mapOf("price" to money(now, cur))))
        return Distance(DistanceKind.toGo, l, far)
    }
    fun wrongSide(symbol: String, direction: String, price: Double, now: Double?, cur: Invest.Cur = usd): Pair<String, String> {
        val other = if (direction == "above") "below" else "above"
        return t("wrongSide", mapOf("sym" to symbol, "clause" to clause(direction, price, cur), "price" to (now?.let { money(it, cur) } ?: "—"))) to t("flip", mapOf("clause" to clause(other, price, cur)))
    }

    data class Draft(val symbol: String, val id: String? = null, val price: String, val direction: String, val days: Int, val note: String)
    /** An existing target as stored; a new one 10% under the price watching for a fall, or blank and "rises to" with no price. */
    fun draft(symbol: String, existing: PriceTarget?, now: Double?): Draft {
        val sym = symbol.trim().uppercase()
        if (existing != null) return Draft(sym, existing.id, existing.targetPrice?.let(JSNumber::string) ?: "", existing.direction, horizonOf(existing), existing.note)
        return Draft(sym, null, now?.let { JSNumber.toFixed(jsRound(it * 0.9 * 100) / 100, 2) } ?: "", if (now != null) "below" else "above", DEFAULT_HORIZON, "")
    }

    sealed interface SaveCheck {
        data class Error(val msg: String) : SaveCheck
        data object Flip : SaveCheck
        data class Ok(val price: Double, val days: Int) : SaveCheck
    }
    /** Only LIVE targets count toward the cap: an expired one watches nothing. */
    fun check(e: Draft, all: List<PriceTarget>, now: Double?, at: Double = System.currentTimeMillis().toDouble()): SaveCheck {
        val price = jsRound(maxOf(0.0, parsePrice(e.price) ?: 0.0) * 100) / 100
        if (price <= 0) return SaveCheck.Error(t("errPrice"))
        if (live(all, e.symbol, at).count { it.id != e.id } >= MAX_PER_SYMBOL) return SaveCheck.Error(t("cap", mapOf("n" to "$MAX_PER_SYMBOL")))
        if (now != null && ((e.direction == "above" && price <= now) || (e.direction == "below" && price >= now))) return SaveCheck.Flip
        return SaveCheck.Ok(price, if (e.days in horizons) e.days else DEFAULT_HORIZON)
    }
    fun savedText(sym: String, price: Double, cur: Invest.Cur = usd) = t("saved", mapOf("sym" to sym, "price" to money(price, cur)))
    fun renewedText(sym: String, days: Int) = t("renewed", mapOf("sym" to sym.uppercase(), "when" to horizonLabel(days)))
    fun cleanedText(n: Int, symbol: String) = if (n == 1) t("cleanedOne", mapOf("sym" to symbol.uppercase())) else t("cleanedOther", mapOf("n" to "$n"))

    enum class MarkerKind { hit, paused, muted, live }
    data class Marker(val kind: MarkerKind, val text: String)
    fun marker(symbol: String, all: List<PriceTarget>, market: Boolean, priceNow: Double?, checkedAt: Double?, now: Double, cur: Invest.Cur = usd): Marker? {
        val k = symbol.uppercase()
        if (!market) return forSymbol(all, k).firstOrNull { it.firedAt == null }?.let { Marker(MarkerKind.paused, money(it.targetPrice ?: Double.NaN, cur)) }
        if (unacked(all).any { it.key == k }) return Marker(MarkerKind.hit, "hit")
        val x = live(all, k, now).firstOrNull() ?: return null; val tp = x.targetPrice ?: return null
        val gap = priceNow?.let { " " + StockDetail.sPct((tp / it - 1) * 100, 0) } ?: ""
        return Marker(if (checkedAt == null) MarkerKind.muted else MarkerKind.live, money(tp, cur) + gap)
    }

    /** An orphan shows on both modules, so a dismissible card never becomes undismissable. */
    private fun inScope(k: String, scope: List<String>?, owned: Set<String>) = scope == null || scope.any { it.uppercase() == k } || k !in owned

    data class CrossingCard(val id: String, val symbol: String, val title: String, val parts: List<String>, val note: String)
    fun crossingCards(all: List<PriceTarget>, scope: List<String>?, owned: Set<String>, priceNow: (String) -> Double?, now: Double, cur: (String) -> Invest.Cur = { usd }) =
        unacked(all).filter { inScope(it.key, scope, owned) }.map { x ->
            val fp = x.firedPrice?.takeIf { it.isFinite() }; val n = priceNow(x.key); val c = cur(x.key)
            val parts = mutableListOf(t("crossedCard", mapOf("clause" to clause(x.direction, x.targetPrice ?: Double.NaN, c), "price" to (fp?.let { money(it, c) } ?: "—"))))
            if (n != null && (fp == null || Math.abs(n - fp) >= 0.005)) parts.add(t("nowAt", mapOf("price" to money(n, c))))
            x.firedAt?.let { parts.add(whenText(ms(it) ?: 0.0, now)) }
            CrossingCard(x.id, x.key, t("crossed", mapOf("sym" to x.key)), parts, x.note)
        }

    data class StaleCard(val id: String, val symbol: String, val title: String, val body: String, val note: String, val keepLabel: String, val days: Int)
    fun staleCards(all: List<PriceTarget>, seen: List<String>, scope: List<String>?, owned: Set<String>, market: Boolean, priceNow: (String) -> Double?, now: Double, cur: (String) -> Invest.Cur = { usd }): List<StaleCard> {
        if (!market) return emptyList()
        return stale(all, seen, now).filter { inScope(it.key, scope, owned) }.map { x ->
            val days = horizonOf(x); val c = cur(x.key)
            var body = t("staleBody", mapOf("clause" to clause(x.direction, x.targetPrice ?: Double.NaN, c), "date" to (x.expiresAt?.let { Insights.fmtDate(it.take(10)) } ?: "—")))
            priceNow(x.key)?.let { body += " " + t("staleNow", mapOf("price" to money(it, c))) }
            StaleCard(x.id, x.key, t("staleTitle", mapOf("sym" to x.key)), body, x.note, t("staleKeep", mapOf("when" to horizonLabel(days))), days)
        }
    }

    data class DetailRow(val id: String, val title: String, val sub: String)
    sealed interface Detail {
        data class Paused(val rows: List<DetailRow>) : Detail
        data class Empty(val hint: Boolean) : Detail
        data class Live(val rows: List<DetailRow>, val canAdd: Boolean) : Detail
        data object None : Detail
    }
    fun detail(symbol: String, all: List<PriceTarget>, market: Boolean, priceNow: Double?, checkedAt: Double?, now: Double, cur: Invest.Cur = usd): Detail {
        val k = symbol.uppercase()
        fun title(x: PriceTarget) = dirLabel(x.direction) + " " + money(x.targetPrice ?: Double.NaN, cur)
        if (!market) return forSymbol(all, k).filter { it.firedAt == null }.let { m -> if (m.isEmpty()) Detail.None else Detail.Paused(m.map { DetailRow(it.id, title(it), "") }) }
        val lv = live(all, k, now)
        if (lv.isEmpty()) return Detail.Empty(all.isEmpty())
        return Detail.Live(lv.map { x ->
            val tp = x.targetPrice ?: Double.NaN
            val gap = priceNow?.let { t("toGo", mapOf("amt" to money(Math.abs(tp - it), cur), "pct" to StockDetail.sPct((tp / it - 1) * 100, 1))) } ?: ""
            DetailRow(x.id, title(x), listOf(gap, checkedAt?.let { whenText(it, now) } ?: "").filter { it.isNotEmpty() }.joinToString(" · "))
        }, lv.size < MAX_PER_SYMBOL)
    }

    fun stateLine(x: PriceTarget, now: Double) = when {
        x.firedAt != null -> t("stateHit", mapOf("date" to Insights.fmtDate(x.firedAt.take(10))))
        expired(x, now) -> t("stateExpired")
        else -> t("stateLive", mapOf("date" to (x.expiresAt?.let { Insights.fmtDate(it.take(10)) } ?: "—")))
    }

    /** Several crossings in one sweep become ONE notification. */
    fun notification(hits: List<Hit>, heldAt: String? = null, cur: (String) -> Invest.Cur = { usd }): Pair<String, String>? {
        val h = hits.firstOrNull() ?: return null
        val n = hits.size - 1; val c = cur(h.symbol)
        val v = mapOf("sym" to h.symbol, "price" to money(h.price, c), "clause" to clause(h.direction, h.target, c), "n" to "$n", "time" to (heldAt ?: ""))
        return t(if (n > 0) "crossedMore" else "crossed", v) to t(if (heldAt != null) (if (n > 0) "crossedBodyHeldMore" else "crossedBodyHeld") else (if (n > 0) "crossedBodyMore" else "crossedBody"), v)
    }

    enum class Rung { A, B, C, D }
    enum class RungBlock { noBackground, needsEnrollment, notBuilt }
    fun rungState(r: Rung, background: Boolean) = when (r) { Rung.A -> null; Rung.B -> if (background) null else RungBlock.noBackground; Rung.C -> RungBlock.needsEnrollment; Rung.D -> RungBlock.notBuilt }
    fun rung(stored: String?) = Rung.entries.firstOrNull { it.name == stored } ?: Rung.A
    fun effective(stored: String?, background: Boolean): Rung { val r = rung(stored); return if (rungState(r, background) == null) r else Rung.A }
}

val JadeDB.priceTargets: List<PriceTarget> get() = rawObject.table("price_targets").mapNotNull(PriceTarget::of)

/** Saving resets the clock, and `created_at` moves with it so the horizon reads back as picked. */
fun JadeDB.savingTarget(e: PriceTargets.Draft, price: Double, days: Int, now: Instant = Instant.now()): Pair<JadeDB, String> {
    val nowMs = now.toEpochMilli().toDouble(); var id = e.id ?: ""
    val fields = mapOf("symbol" to jstr(e.symbol.uppercase()), "target_price" to jnum(price), "direction" to jstr(if (e.direction == "above") "above" else "below"), "note" to jstr(e.note.take(200)),
        "expires_at" to jstr(PriceTargets.iso(nowMs + days * 86_400_000.0)), "created_at" to jstr(PriceTargets.iso(nowMs)))
    val next = edit { o ->
        val t = o.objs("price_targets").toMutableList()
        val i = e.id?.let { eid -> t.indexOfFirst { it.s("id") == eid } } ?: -1
        if (i >= 0) t[i] = JsonObject(t[i] + fields)
        else {
            id = UUID.randomUUID().toString().lowercase()
            t.add(JsonObject(buildMap { putAll(fields); put("id", jstr(id)); put("fired_at", JsonNull); o.objs("profiles").firstOrNull()?.get("user_id")?.let { put("user_id", it) } }))
        }
        o["price_targets"] = JsonArray(t)
    }
    return next to id
}

private fun JadeDB.patchingTargets(patches: Map<String, Map<String, JsonElement>>): Pair<JadeDB, List<String>> {
    val done = mutableListOf<String>()
    val next = edit { o -> o.editRows("price_targets") { r -> r.str("id")?.let { id -> patches[id]?.let { r.putAll(it); done.add(id) } } } }
    return next to done
}
fun JadeDB.markingFired(hits: List<PriceTargets.Hit>) = patchingTargets(hits.reversed().associate { it.id to mapOf("fired_at" to jstr(PriceTargets.iso(it.at)), "fired_price" to jnum(it.price)) })
fun JadeDB.ackingTarget(id: String, now: Instant = Instant.now()) = patchingTargets(mapOf(id to mapOf("ack_at" to jstr(isoMillis(now))))).first
/** Another run of the target's own horizon. With two OTHER live targets it refuses, with the cap sentence. */
fun JadeDB.renewingTarget(id: String, now: Instant = Instant.now()): Triple<JadeDB, Int, String?>? {
    val x = priceTargets.firstOrNull { it.id == id } ?: return null
    val ms = now.toEpochMilli().toDouble(); val days = PriceTargets.horizonOf(x)
    if (PriceTargets.live(priceTargets, x.key, ms).count { it.id != id } >= PriceTargets.MAX_PER_SYMBOL) return Triple(this, days, PriceTargets.t("cap", mapOf("n" to "${PriceTargets.MAX_PER_SYMBOL}")))
    return Triple(patchingTargets(mapOf(id to mapOf("expires_at" to jstr(PriceTargets.iso(ms + days * 86_400_000.0)), "created_at" to jstr(PriceTargets.iso(ms))))).first, days, null)
}
fun JadeDB.removingTarget(id: String) = edit { o -> o["price_targets"] = JsonArray(o.objs("price_targets").filter { it.s("id") != id }) }

/** G5's replacement: two cards worked out on the phone. The AI report was retired 2026-09-06 because it sent holdings away. Port of Pulse.swift. */
object Pulse {
    data class Share(val symbol: String, val value: Double, val pct: Double, val fund: Boolean?)
    enum class Band { one, high, moderate, spread }
    data class Concentration(val shares: List<Share>, val total: Double) {
        val top get() = shares[0]
        val top3 get() = if (shares.size >= 4) shares.take(3).sumOf { it.pct } else null
        val singlePct get() = if (shares.all { it.fund != null }) shares.filter { it.fund == false }.sumOf { it.pct } else null
        val band get() = if (shares.size == 1) Band.one else if (top.pct >= 50) Band.high else if (top.pct >= 25) Band.moderate else Band.spread
    }
    fun concentration(hs: List<Holding>, fund: Map<String, Fundamentals> = emptyMap(), ctx: Invest.Ctx? = null): Concentration? {
        val vals = linkedMapOf<String, Double>()
        for (h in hs) {
            var v = h.qty * h.currentPrice
            if (ctx != null) v = ctx.convert(v, h) ?: continue
            if (v <= 0 || !v.isFinite()) continue
            vals[h.key] = (vals[h.key] ?: 0.0) + v
        }
        val total = vals.values.sum()
        if (total <= 0) return null
        return Concentration(vals.entries.sortedByDescending { it.value }.map { Share(it.key, it.value, it.value / total * 100, fund[it.key]?.isFundLike) }, total)
    }
    fun baseCode(raw: String?): String = when (val t = (raw ?: "").trim().uppercase()) { "€", "" -> "EUR"; "$" -> "USD"; "£" -> "GBP"; else -> t }
    data class Slice(val code: String, val value: Double, val pct: Double, val symbols: List<String>)
    data class Currencies(val slices: List<Slice>, val base: String, val foreignPct: Double, val guessed: Int)
    fun currencies(hs: List<Holding>, base: String?, fund: Map<String, Fundamentals> = emptyMap(), quotes: Map<String, Quote> = emptyMap(), live: Map<String, Double>? = null): Currencies? {
        val b = baseCode(base); val ctx = Invest.Ctx(base, live, fund, quotes)
        val vals = linkedMapOf<String, Double>(); val syms = hashMapOf<String, MutableList<String>>(); val guessed = hashSetOf<String>(); var total = 0.0
        for (h in hs) {
            val raw = h.qty * h.currentPrice
            if (raw <= 0 || !raw.isFinite()) continue
            val l = ctx.cur(h); val v = ctx.convert(raw, h) ?: continue
            if (l.guessed) guessed.add(h.key)
            total += v; vals[l.code] = (vals[l.code] ?: 0.0) + v
            syms.getOrPut(l.code) { mutableListOf() }.let { if (h.key !in it) it.add(h.key) }
        }
        if (total <= 0) return null
        val sl = vals.entries.sortedByDescending { it.value }.map { Slice(it.key, it.value, it.value / total * 100, syms.getValue(it.key)) }
        return Currencies(sl, b, sl.filter { it.code != b }.sumOf { it.pct }, guessed.size)
    }
}
