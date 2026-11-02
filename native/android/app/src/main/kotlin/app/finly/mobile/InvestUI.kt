package app.finly.mobile

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.shape.CircleShape

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import jade.core.BankRail
import jade.core.CalendarDay
import jade.core.Close
import jade.core.CloudError
import jade.core.DayText
import jade.core.Fundamentals
import jade.core.Holding
import jade.core.Invest
import jade.core.MarketApi
import jade.core.MarketPortfolio
import jade.core.Modules
import jade.core.Portfolio
import jade.core.Quote
import jade.core.SearchHit
import jade.core.StockDetail
import jade.core.holdings
import jade.core.savingWatch
import jade.core.settingHoldingCurrencies
import jade.core.settingHoldingPrices
import jade.core.watchlist
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What this run knows about the market. Held for the session, never stored; only a holding's price and listing currency reach the store. Max-only on the server. */
class MarketCache(private val app: JadeApp) {
    val api = MarketApi(app.cloud)
    val series = mutableStateMapOf<String, List<Close>>()
    val fund = mutableStateMapOf<String, Fundamentals>()
    val quotes = mutableStateMapOf<String, Quote>()
    val reads = mutableStateMapOf<String, StockDetail.Read>()
    private val news = HashMap<String, List<StockDetail.Headline>>()
    private val searches = HashMap<String, List<SearchHit>>()
    private val inPounds = HashSet<String>()
    private val asking = HashSet<String>()
    var gated by mutableStateOf(false)
        private set
    var discover by mutableStateOf<List<jade.core.DiscoverItem>?>(null)
    val enabled get() = app.isDemo || (Modules.PHONE_TIER == "max" && app.signedIn)

    /** Only symbols not yet settled. A failed call leaves them unmarked, so a later visit retries. */
    suspend fun ensure(symbols: List<String>) {
        if (!enabled || gated) return
        val all = MarketApi.symbols(symbols)
        val s = all.filter { it !in series && asking.add("s$it") }; val f = all.filter { it !in fund && asking.add("f$it") }
        try {
            withContext(Dispatchers.IO) { Pair(if (s.isEmpty()) emptyMap() else api.history(s), if (f.isEmpty()) emptyMap() else api.fundamentals(f)) }.let { (h, u) -> series.putAll(h); fund.putAll(u) }
        } catch (_: CloudError.Gate) { gated = true } catch (_: Exception) {}
        s.forEach { asking.remove("s$it") }; f.forEach { asking.remove("f$it") }
        // a pence listing's closes are pence: put them in pounds once, whichever of the two arrived first
        for (k in all) if (fund[k]?.pence == true && k !in inPounds) series[k]?.let { series[k] = MarketPortfolio.pounds(it); inPounds.add(k) }
    }

    /** Every holding with a quote takes it; a currency learned is kept on the row. Returns what to say, or null when all moved. */
    suspend fun refreshHoldings(c: Context): String? {
        val hs = app.db?.holdings.orEmpty()
        return try {
            val q = withContext(Dispatchers.IO) { api.quotes(hs.map { it.symbol }) }
            quotes.putAll(q)
            val learned = q.keys.mapNotNull { k -> Invest.learned(k, fund[k], q[k])?.let { k to it } }.toMap()
            val (next, n) = (app.db ?: return null).settingHoldingPrices(q.mapValues { it.value.price }, learned)
            app.commit(next)
            if (n == 0) c.getString(R.string.mk_none_own) else if (n < hs.size) c.getString(R.string.mk_some, n, hs.size) else null
        } catch (e: CloudError.Gate) { c.getString(R.string.mk_max_own) } catch (e: CloudError.NotSignedIn) { c.getString(R.string.mk_sign_in_own) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { c.getString(R.string.mk_failed_own) }
    }

    suspend fun refreshWatch(c: Context): String? {
        val items = app.db?.watchlist.orEmpty()
        return try {
            val q = withContext(Dispatchers.IO) { api.quotes(items.map { it.symbol }) }
            quotes.putAll(q); val got = items.count { it.symbol.uppercase() in q }
            if (q.isEmpty()) c.getString(R.string.mk_none) else if (got < items.size) c.getString(R.string.mk_some, got, items.size) else null
        } catch (e: CloudError.Gate) { c.getString(R.string.mk_max) } catch (e: CloudError.NotSignedIn) { c.getString(R.string.mk_sign_in) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { c.getString(R.string.mk_failed) }
    }

    /** Marks rows whose listing currency the market has since named. A guess is never written. */
    fun backfill() { val d = app.db ?: return; val b = Invest.backfill(d.holdings, fund, quotes); if (b.isNotEmpty()) app.commit(d.settingHoldingCurrencies(b)) }

    suspend fun search(q: String): List<SearchHit> {
        val k = q.trim().lowercase(); if (k.isEmpty() || !enabled || gated) return emptyList()
        searches[k]?.let { return it }
        return try { withContext(Dispatchers.IO) { api.search(q) }.also { searches[k] = it } } catch (_: Exception) { emptyList() }
    }

    /** Headlines first, only when a read is asked for, so browsing spends nothing. Best effort: without them the read describes the move and says it cannot name a cause. */
    suspend fun read(c: Context, sym: String, name: String, today: CalendarDay): String? {
        if (sym !in news) try { withContext(Dispatchers.IO) { api.news(sym) }?.let { news[sym] = it } } catch (_: Exception) {}
        val d = app.db ?: return null; val hs = d.holdings; val h = hs.firstOrNull { it.key == sym }
        val body = StockDetail.readPayload(sym, name, fund[sym], series[sym], news[sym], MarketPortfolio.since(sym, hs, today), d.profile?.currency ?: "EUR", cur(sym, h).code)
        return try { reads[sym] = withContext(Dispatchers.IO) { api.stockRead(body) }; null }
        catch (e: CloudError.Gate) { if (e.denial.reason == "upgrade") c.getString(R.string.mk_read_max, c.getString(R.string.app_name)) else c.getString(R.string.mk_read_limit, e.denial.resets?.let(CalendarDay::ofIso)?.let(DayText::dm) ?: "—") }
        catch (e: CloudError.NotSignedIn) { c.getString(R.string.mk_read_sign_in) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { c.getString(R.string.mk_read_failed) }
    }

    fun cur(sym: String, h: Holding?): Invest.Cur = Invest.currency(sym, fund[sym], quotes[sym], h?.listingCurrency, h?.takeIf { it.listingCurrency == null }?.currency)
}

/** Area and line in the move's colour; a thin line alone for a sparkline. */
@Composable
fun LineChart(vals: List<Double>, up: Boolean?, modifier: Modifier = Modifier.fillMaxWidth().height(172.dp), area: Boolean = true) {
    val c = Jade.colors; val col = when (up) { true -> c.positive; false -> c.negative; null -> c.ink3 }
    Canvas(modifier) {
        if (vals.size < 2) return@Canvas
        val lo0 = vals.min(); val hi0 = vals.max(); val pad = maxOf(0.01, (hi0 - lo0) * 0.08); val lo = lo0 - pad; val hi = hi0 + pad
        fun pt(i: Int) = Offset(size.width * i / (vals.size - 1), size.height * (1 - ((vals[i] - lo) / (hi - lo)).toFloat()))
        val line = Path().apply { moveTo(pt(0).x, pt(0).y); for (i in 1 until vals.size) { val a = pt(i - 1); val b = pt(i); val mx = (a.x + b.x) / 2; cubicTo(mx, a.y, mx, b.y, b.x, b.y) } }
        if (area) drawPath(Path().apply { addPath(line); lineTo(size.width, size.height); lineTo(0f, size.height); close() }, Brush.verticalGradient(listOf(col.copy(alpha = 0.22f), Color.Transparent)))
        drawPath(line, col, style = Stroke(width = (if (area) 1.8.dp else 1.4.dp).toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** One shared scale; the zero line is centred only when returns straddle it, and the portfolio's own return is a reference tick. */
@Composable
fun ReturnBars(b: MarketPortfolio.Bars) {
    val c = Jade.colors
    for (r in b.rows) Row(Modifier.fillMaxWidth().padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(r.symbol, Modifier.width(64.dp), style = jade(12.5f), color = c.ink2, maxLines = 1)
        Canvas(Modifier.weight(1f).height(12.dp)) {
            val u = size.width / 100f
            drawLine(c.ink3.copy(alpha = 0.4f), Offset(b.zero.toFloat() * u, 0f), Offset(b.zero.toFloat() * u, size.height), 1.dp.toPx())
            drawRoundRect(if (r.plp >= 0) c.positive else c.negative, Offset(r.left.toFloat() * u, 1.dp.toPx()), androidx.compose.ui.geometry.Size(maxOf(r.width.toFloat() * u, 2.dp.toPx()), size.height - 2.dp.toPx()), androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()))
            drawLine(c.ink, Offset(b.ref.toFloat() * u, 0f), Offset(b.ref.toFloat() * u, size.height), 1.5.dp.toPx())
        }
        Text(MarketPortfolio.pct(r.plp), Modifier.width(58.dp), style = jade(12.5f, FontWeight.SemiBold, tabular = true), color = if (r.plp >= 0) c.positive else c.negative)
    }
    Text(MarketPortfolio.barsRef(b.total), style = jade(12f), color = c.ink3)
    Text(MarketPortfolio.barsVerdict(b), style = jade(13f), color = c.ink2)
}

@Composable
fun SectorSplit(s: MarketPortfolio.Split) {
    val c = Jade.colors
    for (b in s.buckets) Column(Modifier.padding(vertical = 3.dp)) {
        Row(Modifier.fillMaxWidth()) { Text(b.label, Modifier.weight(1f), style = jade(13f), color = c.ink); Text(jade.core.Money.num(b.pct, 0) + "%", style = jade(13f, FontWeight.SemiBold, tabular = true), color = c.ink2) }
        Canvas(Modifier.fillMaxWidth().height(5.dp)) {
            drawRoundRect(c.ink3.copy(alpha = 0.15f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()))
            drawRoundRect(if (b.slot < 0) c.ink3 else c.accent, size = androidx.compose.ui.geometry.Size(size.width * (b.pct / 100).toFloat(), size.height), cornerRadius = androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()))
        }
    }
}

/** Listings the app can price, as the user types. What is typed goes to the data provider and is never stored. */
@Composable
fun SymbolHits(app: JadeApp, query: String, chosen: String?, onPick: (SearchHit) -> Unit) {
    val c = Jade.colors; val m = app.market; var hits by remember { mutableStateOf<List<SearchHit>>(emptyList()) }
    LaunchedEffect(query) { hits = emptyList(); val q = query.trim(); if (q.length >= 2 && !q.equals(chosen, true)) { delay(350); hits = m.search(q) } }
    for (h in hits.take(5)) Row(Modifier.fillMaxWidth().clickable { hits = emptyList(); onPick(h) }.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(h.symbol, style = jade(13f, FontWeight.SemiBold), color = c.ink)
        Text(listOf(h.name, h.exchange).filter { it.isNotEmpty() }.joinToString(" · "), style = jade(12.5f), color = c.ink3, maxLines = 1)
    }
}

/** G4 and G8: the price, targets, the since-you-bought block, the 3-month chart, Jade's read, key stats and About. */
@Composable
fun StockSheet(app: JadeApp, symbol: String, onClose: () -> Unit) {
    val c = Jade.colors; val m = app.market; val sym = symbol.uppercase(); val db = app.db ?: return; val name = stringResource(R.string.app_name); val ctx = LocalContext.current; val scope = rememberCoroutineScope()
    val today = CalendarDay.today(); val hold = db.holdings.firstOrNull { it.key == sym }; val watch = db.watchlist
    var loading by remember { mutableStateOf(true) }; var reading by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }
    var ladder by remember { mutableStateOf(false) }; var editingHolding by remember { mutableStateOf(false) }
    LaunchedEffect(sym) { m.ensure(listOf(sym)); loading = false }
    val s = m.series[sym]; val f = m.fund[sym]; val rc = m.cur(sym, hold); val hero = StockDetail.hero(s, m.quotes[sym], hold); val base = db.profile?.currency
    SheetPage(onClose) { close ->
        if (ladder) LadderDialog { ladder = false }
        if (editingHolding && hold != null) HoldingEditor(app, hold) { editingHolding = false }
        Column(Modifier.fillMaxSize().background(c.bg).safeDrawingPadding()) {
            SheetToolbar(sym) { TextButton(close) { Text(stringResource(R.string.done)) } }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                val cur = f?.listedCurrency ?: f?.currency ?: ""
                Pad {
                    Text(StockDetail.displayName(sym, f, db.holdings, watch) + if (cur.isEmpty()) "" else " · $cur", style = jade(13.5f), color = c.ink3, maxLines = 1)
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(hero.price?.let { Invest.money(it, rc, base = base) } ?: "—", Modifier.weight(1f), style = jade(36f, FontWeight.Bold, tabular = true), color = if (hero.up) c.positive else c.negative, maxLines = 1)
                        Column(Modifier.padding(bottom = 6.dp), horizontalAlignment = Alignment.End) {
                            hero.dayPct?.let { Text(stringResource(R.string.mk_day) + " " + StockDetail.sPct(it), style = jade(12.5f, FontWeight.SemiBold, tabular = true), color = if (it >= 0) c.positive else c.negative) }
                            hero.moPct?.let { Text("3-mo " + StockDetail.sPct(it), style = jade(12.5f, FontWeight.SemiBold, tabular = true), color = if (it >= 0) c.positive else c.negative) }
                        }
                    }
                }
                GroupCard {
                    Column(Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) { TargetBlock(app, db, sym, rc) { ladder = true } }
                    if (hold != null) ActionRow(stringResource(R.string.pf_edit), Icons.Outlined.Edit) { editingHolding = true }
                    if (watch.none { it.symbol.uppercase() == sym }) ActionRow(stringResource(R.string.wl_add), Icons.Outlined.Visibility) { db.savingWatch(sym, f?.name ?: hold?.name ?: "", "")?.let { app.commit(it.first) } }
                    else ItemRow(stringResource(R.string.mk_on_watch), icon = Icons.Outlined.Visibility, iconTint = c.ink3, divider = false)
                }
                if (hold != null) Pad { Since(hold, today, rc, base) }
                when {
                    !m.enabled || m.gated -> Pad { Text(stringResource(R.string.mk_sheet_max, name), style = jade(13.5f), color = c.ink2) }
                    loading && s == null -> Pad { Text(stringResource(R.string.mk_loading), style = jade(12.5f), color = c.ink3) }
                    !s.isNullOrEmpty() -> {
                        Pad {
                            LineChart(s.map { it.c }, hero.up)
                            Row { Text(Invest.axis(s.minOf { it.c }, rc, base), Modifier.weight(1f), style = jade(11f), color = c.ink3); Text(Invest.axis(s.maxOf { it.c }, rc, base), style = jade(11f), color = c.ink3) }
                        }
                        val r = m.reads[sym]
                        if (r != null) Pad {
                            if (r.moved.isNotEmpty()) { Head(stringResource(R.string.mk_moved)); Text(r.moved, style = jade(14f), color = c.ink) }
                            if (r.read.isNotEmpty()) { Head(stringResource(R.string.mk_read_title, name)); Text(r.read, style = jade(14f), color = c.ink) }
                        } else Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button({ reading = true; note = null; scope.launch { note = m.read(ctx, sym, StockDetail.displayName(sym, f, db.holdings, watch), today); reading = false } }, Modifier.fillMaxWidth(), enabled = !reading, shape = CircleShape, colors = ButtonDefaults.buttonColors(containerColor = c.accent, contentColor = c.onAccent)) {
                                if (reading) CircularProgressIndicator(Modifier.size(16.dp).padding(end = 4.dp), color = c.onAccent, strokeWidth = 2.dp)
                                Text(stringResource(if (reading) R.string.mk_reading else R.string.mk_get_read, name), style = jade(14f, FontWeight.SemiBold))
                            }
                            // a read on a stock you hold sends your return and the month; the button that does it says so
                            MarketPortfolio.since(sym, db.holdings, today)?.let { p -> Text(stringResource(if (p.basis == "bought") R.string.mk_sends_bought else R.string.mk_sends_added), style = jade(12f), color = c.ink3) }
                            note?.let { Text(it, style = jade(12.5f), color = c.warn) }
                        }
                        Pad { Stats(f?.widened(s.map { it.c } + listOfNotNull(hero.price)), loading, today) }
                    }
                    else -> Pad { Text(stringResource(R.string.mk_no_data), style = jade(12.5f), color = c.ink3) }
                }
                SectionFooter(stringResource(R.string.mk_disclaimer))
            }
        }
    }
}

@Composable private fun Head(t: String) = Text(t, style = jade(15.5f, FontWeight.SemiBold), color = Jade.colors.ink)

/** One block of the sheet on its own card, as iOS's grouped sections. */
@Composable private fun Pad(content: @Composable ColumnScope.() -> Unit) = GroupCard { Column(Modifier.padding(horizontal = 18.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content) }

/** The heading agrees with the date under it: "added" is never "bought". */
@Composable
private fun Since(h: Holding, today: CalendarDay, cur: Invest.Cur, base: String?) {
    val c = Jade.colors; val k = Portfolio.calc(h); val conf = Portfolio.confirmed(h); val up = k.pl >= 0
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Head(stringResource(if (conf) R.string.mk_since_bought else R.string.mk_since_added))
        Text((if (up) "+" else "−") + Invest.money(kotlin.math.abs(k.pl), cur, base = base) + " (" + MarketPortfolio.pct(k.plp) + ")", style = jade(17f, FontWeight.Bold, tabular = true), color = if (up) c.positive else c.negative)
        val date = Portfolio.buyDate(h)?.let { DayText.short(it, today) }
        Text(listOfNotNull(Portfolio.daysHeld(h, today)?.let { stringResource(R.string.pf_held, Portfolio.heldLabel(it)) }, date).joinToString(" · "), style = jade(12f), color = c.ink3)
        Portfolio.cagr(h, today)?.let { Text(stringResource(R.string.mk_a_year, MarketPortfolio.pct(it)), style = jade(12f), color = c.ink2); Text(stringResource(R.string.mk_annualised), style = jade(11f), color = c.ink3) }
    }
}

@Composable
private fun Stats(f: Fundamentals?, loading: Boolean, today: CalendarDay) {
    val c = Jade.colors
    if (f != null && f.hasStats) {
        Head(stringResource(R.string.mk_stats))
        f.staleAsOf?.let { Text(stringResource(R.string.mk_stale, DayText.short(it.take(10), today)), style = jade(12f), color = c.warn) }
        val cells = StockDetail.stats(f, f.currency ?: "")
        cells.filter { !it.wide }.chunked(2).forEach { row -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) { row.forEach { Cell(it, Modifier.weight(1f)) }; if (row.size == 1) Box(Modifier.weight(1f)) } }
        cells.filter { it.wide }.forEach { Cell(it, Modifier.fillMaxWidth()) }
        f.viaSymbol?.let { Text(stringResource(R.string.mk_via, it, f.currency ?: "USD"), style = jade(11.5f), color = c.ink3) }
        f.description?.takeIf { it.isNotEmpty() }?.let { Head(stringResource(R.string.mk_about)); Text(StockDetail.clampDesc(it), style = jade(12.5f), color = c.ink2) }
    } else if (loading && f == null) Text(stringResource(R.string.mk_loading), style = jade(12f), color = c.ink3)
    // no record at all means the server could not ask right now, and it asks again next time: not the same as "not published"
    else Text(stringResource(if (f == null) R.string.mk_stats_later else if (f.isFundLike) R.string.mk_fund_none else R.string.mk_stats_none), style = jade(12f), color = c.ink3)
}

@Composable
private fun Cell(s: StockDetail.Stat, modifier: Modifier) {
    val c = Jade.colors; val sector = s.label == StockDetail.sectorLabel
    Column(modifier) {
        Text(s.label, style = jade(11f), color = c.ink3)
        Text(if (sector) MarketPortfolio.secLabel(s.value) else s.value, style = jade(15f, FontWeight.SemiBold, tabular = true), color = c.ink)
        if (s.sub.isNotEmpty()) Text(if (sector) MarketPortfolio.secLabel(s.sub) else s.sub, style = jade(11f), color = c.ink2)
    }
}
