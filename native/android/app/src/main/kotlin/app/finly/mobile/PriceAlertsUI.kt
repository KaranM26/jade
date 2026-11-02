package app.finly.mobile

import androidx.compose.material.icons.outlined.NotificationsActive

import android.Manifest
import android.app.ActivityManager
import android.content.Context
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.EventBusy
import androidx.compose.material.icons.filled.GpsFixed
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import jade.core.CalendarDay
import jade.core.CloudError
import jade.core.DiscoverItem
import jade.core.Holding
import jade.core.Invest
import jade.core.JadeDB
import jade.core.Money
import jade.core.Portfolio
import jade.core.PriceTarget
import jade.core.PriceTargets
import jade.core.Pulse
import jade.core.ackingTarget
import jade.core.holdings
import jade.core.markingFired
import jade.core.oldestAsOf
import jade.core.priceTargets
import jade.core.removingTarget
import jade.core.renewingTarget
import jade.core.savingHolding
import jade.core.savingTarget
import jade.core.savingWatch
import jade.core.watchlist
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** The per-device facts: when each symbol was last checked, the switch, the rung, which stale targets were shrugged off. Never in the encrypted store, never synced. */
class PriceAlertPrefs(ctx: Context) {
    private val p = ctx.getSharedPreferences("jade.pt", 0)
    fun checkedAt(sym: String): Double? = JSONObject(p.getString("checked", "{}")!!).optDouble(sym.uppercase()).takeIf { !it.isNaN() }
    fun setChecked(syms: Collection<String>, at: Double) { val o = JSONObject(p.getString("checked", "{}")!!); syms.forEach { o.put(it.uppercase(), at) }; p.edit { putString("checked", o.toString()) } }
    var alertsOn: Boolean get() = p.getBoolean("alerts", true); set(v) = p.edit { putBoolean("alerts", v) }
    var storedRung: String? get() = p.getString("rung", null); set(v) = p.edit { putString("rung", PriceTargets.rung(v).name) }
    var ladderSeen: Boolean get() = p.getBoolean("ladder", false); set(v) = p.edit { putBoolean("ladder", v) }
    val staleSeen: List<String> get() = p.getString("stale", "")!!.split(",").filter { it.isNotEmpty() }
    fun dismissStale(id: String) = p.edit { putString("stale", (staleSeen.filter { it != id } + id).takeLast(50).joinToString(",")) }
    fun clear() = p.edit { clear() }
    companion object {
        /** WorkManager runs unless the user restricted this app's background use. */
        fun background(ctx: Context) = !ctx.getSystemService(ActivityManager::class.java).isBackgroundRestricted
    }
}

/** One local notification per sweep, on its own switch, under the master and quiet hours. A held banner names the clock time it crossed. */
fun notifyCrossings(ctx: Context, hits: List<PriceTargets.Hit>, cur: (String) -> Invest.Cur) {
    val prefs = NudgePrefs(ctx)
    if (hits.isEmpty() || !PriceAlertPrefs(ctx).alertsOn || !prefs.master) return
    val q = prefs.quiet
    val held = q.contains(LocalTime.now().hour)
    val n = PriceTargets.notification(hits, if (held) LocalTime.now().format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)) else null, cur) ?: return
    if (held) NudgeScheduler.showAt(ctx, "pt-" + hits[0].id, q.apply(System.currentTimeMillis(), ZoneId.systemDefault()), n.first, n.second)
    else NudgeScheduler.show(ctx, hits[0].id.hashCode(), n.first, n.second)
}

/** Rung A, on every return to the app. Public tickers only; no target price leaves. The card is the whole of it while the app is open, so no banner. */
suspend fun MarketCache.sweep(app: JadeApp, c: Context) {
    if (!enabled || gated) return
    val d = app.db ?: return
    val prefs = PriceAlertPrefs(c); val now = System.currentTimeMillis().toDouble()
    val live = PriceTargets.live(d.priceTargets, now = now); if (live.isEmpty()) return
    val q = try { withContext(Dispatchers.IO) { api.quotes(live.map { it.key }.distinct()) } } catch (_: Exception) { return }
    if (q.isEmpty()) return
    quotes.putAll(q); prefs.setChecked(q.keys, now)
    val hits = PriceTargets.evaluate(live, q.mapValues { it.value.price }, now)
    val cur = app.db ?: return
    if (hits.isNotEmpty()) app.commit(cur.markingFired(hits).first)
}

private fun MarketCache.now(sym: String, db: JadeDB) = PriceTargets.priceNow(sym, quotes, series, db.holdings)

private fun rungName(c: Context, r: PriceTargets.Rung, app: String) = when (r) { PriceTargets.Rung.A -> c.getString(R.string.pt_rung_a, app); PriceTargets.Rung.B -> c.getString(R.string.pt_rung_b, app); PriceTargets.Rung.C -> c.getString(R.string.pt_rung_c, app); PriceTargets.Rung.D -> c.getString(R.string.pt_rung_d) }

/** The stock sheet's target block. */
@Composable
fun TargetBlock(app: JadeApp, db: JadeDB, sym: String, cur: Invest.Cur, onLadder: () -> Unit) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val prefs = remember { PriceAlertPrefs(ctx) }; val appName = stringResource(R.string.app_name)
    var editing by remember { mutableStateOf<PriceTargets.Draft?>(null) }
    val all = db.priceTargets; val now = System.currentTimeMillis().toDouble()
    fun open(x: PriceTarget?) { editing = PriceTargets.draft(sym, x, m.now(sym, db)) }
    when (val d = PriceTargets.detail(sym, all, m.enabled && !m.gated, m.now(sym, db), prefs.checkedAt(sym), now, cur)) {
        PriceTargets.Detail.None -> {}
        is PriceTargets.Detail.Paused -> Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(stringResource(R.string.pt_watching), style = jade(15f, FontWeight.SemiBold), color = c.ink)
            for (r in d.rows) Text(r.title, style = jade(14f), color = c.ink3)
            Text(stringResource(R.string.pt_paused), style = jade(12.5f), color = c.warn)
        }
        is PriceTargets.Detail.Empty -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (d.hint) Text(stringResource(R.string.pt_hint, appName), style = jade(12.5f), color = c.ink3)
            Row(Modifier.fillMaxWidth().bounceClick(to = 0.98f) { open(null) }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Outlined.NotificationsActive, null, Modifier.size(20.dp).width(28.dp), tint = c.accent)
                Text(stringResource(R.string.pt_set), style = jade(16f), color = c.accent)
            }
        }
        is PriceTargets.Detail.Live -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.pt_watching), style = jade(15f, FontWeight.SemiBold), color = c.ink)
            for (r in d.rows) Column(Modifier.fillMaxWidth().clickable { open(all.first { it.id == r.id }) }.padding(vertical = 3.dp)) {
                Text(r.title, style = jade(14f, FontWeight.Medium), color = c.accent)
                if (r.sub.isNotEmpty()) Text(r.sub, style = jade(12f), color = c.ink3)
            }
            if (d.canAdd) TextButton({ open(null) }) { Text(stringResource(R.string.pt_second)) }
        }
    }
    editing?.let { e -> TargetEditor(app, db, e, cur, { editing = null }) { first -> editing = null; if (first && !prefs.ladderSeen) onLadder() } }
}

@Composable
private fun TargetEditor(app: JadeApp, db: JadeDB, start: PriceTargets.Draft, cur: Invest.Cur, onClose: () -> Unit, onSaved: (Boolean) -> Unit) {
    val c = Jade.colors; val m = app.market
    var d by remember { mutableStateOf(start) }; var err by remember { mutableStateOf<String?>(null) }; var flip by remember { mutableStateOf(false) }
    val now = m.now(d.symbol, db); val dist = PriceTargets.distance(d.symbol, PriceTargets.parsePrice(d.price), now, cur)
    val all = db.priceTargets
    fun save() {
        when (val r = PriceTargets.check(d, all, now)) {
            is PriceTargets.SaveCheck.Error -> err = r.msg
            PriceTargets.SaveCheck.Flip -> flip = true
            is PriceTargets.SaveCheck.Ok -> { val first = all.isEmpty(); app.commit(db.savingTarget(d, r.price, r.days).first); onSaved(first) }
        }
    }
    AlertDialog(onDismissRequest = onClose, title = { Text(d.symbol) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.pt_which_way), style = jade(13f, FontWeight.SemiBold), color = c.ink2)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(d.direction == "below", { d = d.copy(direction = "below"); flip = false }, { Text(stringResource(R.string.pt_falls)) })
                    FilterChip(d.direction != "below", { d = d.copy(direction = "above"); flip = false }, { Text(stringResource(R.string.pt_rises)) })
                }
                OutlinedTextField(d.price, { d = d.copy(price = it); flip = false; err = null }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.pt_price, Invest.label(cur))) })
                for (l in dist.lines) Text(l, style = jade(12.5f), color = if (dist.far) c.warn else c.ink3)
                if (flip) {
                    val p = PriceTargets.parsePrice(d.price) ?: 0.0
                    val (warn, label) = PriceTargets.wrongSide(d.symbol, d.direction, p, now, cur)
                    Text(warn, style = jade(12.5f), color = c.warn)
                    TextButton({ d = d.copy(direction = if (d.direction == "above") "below" else "above"); flip = false }) { Text(label) }
                }
                Text(stringResource(R.string.pt_how_long), style = jade(13f, FontWeight.SemiBold), color = c.ink2)
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { for (n in PriceTargets.horizons) FilterChip(d.days == n, { d = d.copy(days = n) }, { Text(PriceTargets.horizonLabel(n), style = jade(11f)) }) }
                if (PriceTargets.isUS(m.fund[d.symbol]) == false) Text(stringResource(R.string.pt_not_us, d.symbol), style = jade(12f), color = c.warn)
                else Text(stringResource(R.string.pt_watches_for, PriceTargets.horizonLabel(d.days)), style = jade(12f), color = c.ink3)
                OutlinedTextField(d.note, { d = d.copy(note = it.take(200)) }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.wl_note)) })
                err?.let { Text(it, style = jade(13f, FontWeight.SemiBold), color = c.negative) }
                d.id?.let { id -> TextButton({ app.commit(db.removingTarget(id)); onClose() }) { Text(stringResource(R.string.pt_remove), color = c.negative) } }
            }
        },
        confirmButton = { TextButton(::save) { Text(stringResource(if (dist.far) R.string.pt_save_anyway else R.string.pt_save)) } },
        dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}

/** Shown once, at the first target, and from Settings. Faster costs privacy, so each rung says what the server learns. */
@Composable
fun LadderDialog(onClose: () -> Unit) {
    val c = Jade.colors; val ctx = LocalContext.current; val prefs = remember { PriceAlertPrefs(ctx).also { it.ladderSeen = true } }; val appName = stringResource(R.string.app_name)
    val bg = remember { PriceAlertPrefs.background(ctx) }
    var chosen by remember { mutableStateOf(PriceTargets.rung(prefs.storedRung)) }
    var note by remember { mutableStateOf<String?>(null) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) { NudgePrefs(ctx).master = true; prefs.alertsOn = true; onClose() } else { prefs.storedRung = "A"; chosen = PriceTargets.Rung.A; note = ctx.getString(R.string.pt_no_problem, appName) }
    }
    val body = mapOf(PriceTargets.Rung.A to R.string.pt_body_a, PriceTargets.Rung.B to R.string.pt_body_b, PriceTargets.Rung.C to R.string.pt_body_c, PriceTargets.Rung.D to R.string.pt_body_d)
    val learns = mapOf(PriceTargets.Rung.A to R.string.pt_learn_a, PriceTargets.Rung.B to R.string.pt_learn_b, PriceTargets.Rung.C to R.string.pt_learn_c, PriceTargets.Rung.D to R.string.pt_learn_d)
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(R.string.pt_ladder)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(stringResource(R.string.pt_ladder_intro), style = jade(12.5f), color = c.ink3)
                for (r in PriceTargets.Rung.entries) {
                    val block = PriceTargets.rungState(r, bg)
                    Row(Modifier.fillMaxWidth().clickable(enabled = block == null) { chosen = r; prefs.storedRung = r.name; BackgroundWork.schedule(ctx) }, verticalAlignment = Alignment.Top) {
                        RadioButton(chosen == r, null, enabled = block == null, modifier = Modifier.padding(end = 8.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(rungName(ctx, r, appName), style = jade(14f, FontWeight.SemiBold), color = if (block == null) c.ink else c.ink3)
                            Text(stringResource(body.getValue(r)), style = jade(12.5f), color = c.ink2)
                            Text(stringResource(R.string.pt_learns) + " " + stringResource(learns.getValue(r)), style = jade(12f), color = c.ink3)
                            block?.let { Text(stringResource(when (it) { PriceTargets.RungBlock.noBackground -> R.string.pt_block_bg; PriceTargets.RungBlock.needsEnrollment -> R.string.pt_block_push; PriceTargets.RungBlock.notBuilt -> R.string.pt_block_d }, appName), style = jade(12f), color = c.warn) }
                        }
                    }
                }
                Text(stringResource(R.string.pt_ladder_foot, appName), style = jade(12f), color = c.ink3)
                note?.let { Text(it, style = jade(12.5f), color = c.ink2) }
            }
        },
        confirmButton = {
            if (!NudgePrefs(ctx).master || !NudgeScheduler.permitted(ctx)) TextButton({ if (Build.VERSION.SDK_INT >= 33 && !NudgeScheduler.permitted(ctx)) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else { NudgePrefs(ctx).master = true; prefs.alertsOn = true; onClose() } }) { Text(stringResource(R.string.pt_turn_on)) }
            else TextButton(onClose) { Text(stringResource(R.string.done)) }
        },
        dismissButton = { if (!NudgePrefs(ctx).master) TextButton(onClose) { Text(stringResource(R.string.done)) } })
}

/** The crossing and stale cards, on Portfolio and Watchlist. An orphan shows on both, so a dismissible card never becomes undismissable. */
@Composable
fun AlertCards(app: JadeApp, db: JadeDB, scope: List<String>) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val prefs = remember { PriceAlertPrefs(ctx) }
    var tick by remember { mutableStateOf(0) }; var note by remember { mutableStateOf<String?>(null) }
    val now = System.currentTimeMillis().toDouble(); val all = db.priceTargets
    val owned = (db.holdings.map { it.key } + db.watchlist.map { it.symbol.uppercase() }).toSet()
    val pn = { s: String -> m.now(s, db) }; val cur = { s: String -> m.cur(s, db.holdings.firstOrNull { it.key == s }) }
    for (x in PriceTargets.crossingCards(all, scope, owned, pn, now, cur)) StripeCard(androidx.compose.material.icons.Icons.Filled.GpsFixed, x.title, c.warn, { app.commit(db.ackingTarget(x.id)) }) {
        Text(x.parts.joinToString(" · "), style = jade(14f), color = c.ink2)
        if (x.note.isNotEmpty()) Text(x.note, style = jade(13f), color = c.ink3)
        Button({ app.stock = x.symbol }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.pt_what_moved), style = jade(15f, FontWeight.SemiBold)) }
    }
    @Suppress("UNUSED_EXPRESSION") tick
    for (x in PriceTargets.staleCards(all, prefs.staleSeen, scope, owned, m.enabled && !m.gated, pn, now, cur)) StripeCard(androidx.compose.material.icons.Icons.Filled.EventBusy, x.title, c.ink3, { prefs.dismissStale(x.id); tick++ }) {
        Text(x.body, style = jade(14f), color = c.ink2)
        if (x.note.isNotEmpty()) Text(x.note, style = jade(12.5f), color = c.ink3)
        Row {
            TextButton({ app.commit(db.removingTarget(x.id)); note = ctx.getString(R.string.pt_removed) }) { Text(stringResource(R.string.pt_let_go)) }
            TextButton({ db.renewingTarget(x.id)?.let { r -> if (r.third == null) app.commit(r.first); note = r.third ?: PriceTargets.renewedText(x.symbol, r.second) } }) { Text(x.keepLabel, maxLines = 2) }
        }
    }
    note?.let { Text(it, style = jade(12.5f), color = c.ink2) }
}

/** A card that wants a decision: a colour down its edge, an icon, a way to dismiss it. */
@Composable
private fun StripeCard(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, stripe: androidx.compose.ui.graphics.Color, onClose: () -> Unit, content: @Composable () -> Unit) {
    val c = Jade.colors
    CardBox(androidx.compose.ui.Modifier.height(androidx.compose.foundation.layout.IntrinsicSize.Min), pad = 14) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            androidx.compose.foundation.layout.Box(Modifier.width(3.dp).fillMaxHeight().background(stripe, androidx.compose.foundation.shape.CircleShape))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    androidx.compose.material3.Icon(icon, null, Modifier.size(24.dp), tint = c.ink)
                    Text(title, Modifier.weight(1f), style = jade(16.5f, FontWeight.SemiBold), color = c.ink)
                    androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Filled.Close, stringResource(R.string.dismiss), Modifier.size(22.dp).bounceClick(to = 0.85f, onClick = onClose), tint = c.ink2)
                }
                content()
            }
        }
    }
}

@Composable
fun RowMarker(app: JadeApp, db: JadeDB, sym: String, cur: Invest.Cur) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val prefs = remember { PriceAlertPrefs(ctx) }
    val x = PriceTargets.marker(sym, db.priceTargets, m.enabled && !m.gated, m.now(sym, db), prefs.checkedAt(sym), System.currentTimeMillis().toDouble(), cur) ?: return
    Text(x.text, style = jade(11.5f, FontWeight.SemiBold), color = when (x.kind) { PriceTargets.MarkerKind.hit -> c.warn; PriceTargets.MarkerKind.live -> c.accent; else -> c.ink3 })
}

/** "Prices as of 16:40" today, a day before: the oldest stamp among the quotes shown. Nothing when none has one. */
@Composable
fun PricesAsOf(qs: List<jade.core.Quote>) {
    val o = oldestAsOf(qs) ?: return
    val z = ZoneId.systemDefault(); val d = o.first.atZone(z); val today = java.time.LocalDate.now(z)
    val w = if (o.second && d.toLocalDate() == today) d.toLocalTime().format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)) else jade.core.DayText.dm(CalendarDay.ofIso(d.toLocalDate().toString())!!)
    Text(stringResource(R.string.mk_as_of, w), style = jade(12f), color = Jade.colors.ink3)
}

private fun pct(v: Double) = Money.num(v, 0) + "%"

/** G5's replacement. Describes and explains; never says what to buy, sell or hold. Nothing leaves the phone. */
@Composable
fun PulseCards(hs: List<Holding>, x: Invest.Ctx, base: String?, m: MarketCache) {
    val c = Jade.colors
    Pulse.concentration(hs, m.fund, x)?.let { k -> CardBox {
        Text(stringResource(R.string.pu_conc), style = jade(12.5f), color = c.ink3)
        Text(if (k.band == Pulse.Band.one) stringResource(R.string.pu_all_in, k.top.symbol) else stringResource(R.string.pu_top_is, k.top.symbol, pct(k.top.pct)), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        for (s in k.shares.take(5)) Row(Modifier.fillMaxWidth()) { Text(s.symbol, Modifier.weight(1f), style = jade(13f), color = c.ink2); Text(pct(s.pct), style = jade(13f, tabular = true), color = c.ink2) }
        val rest = k.shares.drop(5).sumOf { it.pct }; if (rest > 0) Row(Modifier.fillMaxWidth()) { Text(stringResource(R.string.pu_rest), Modifier.weight(1f), style = jade(13f), color = c.ink3); Text(pct(rest), style = jade(13f, tabular = true), color = c.ink3) }
        val parts = buildList {
            k.top3?.let { add(stringResource(R.string.pu_top3, pct(it))) }
            val fund = k.top.fund
            add(when {
                (k.band == Pulse.Band.one || k.band == Pulse.Band.high) && fund == true -> stringResource(R.string.pu_fund, k.top.symbol)
                k.band == Pulse.Band.one && fund == false -> stringResource(R.string.pu_one_co)
                k.band == Pulse.Band.high -> stringResource(R.string.pu_high)
                k.band == Pulse.Band.moderate -> stringResource(R.string.pu_mod)
                k.band == Pulse.Band.spread -> stringResource(R.string.pu_spread)
                else -> stringResource(R.string.pu_one)
            })
            k.singlePct?.takeIf { k.shares.size > 1 && it > 0 && it < 100 }?.let { add(stringResource(R.string.pu_split, pct(it), pct(100 - it))) }
        }
        Text(parts.joinToString(" "), style = jade(12.5f), color = c.ink2)
        Text(stringResource(R.string.pu_foot), style = jade(11.5f), color = c.ink3)
    } }
    Pulse.currencies(hs, base, m.fund, m.quotes)?.let { k -> CardBox {
        Text(stringResource(R.string.pu_cur), style = jade(12.5f), color = c.ink3)
        Text(when { k.foreignPct < 0.5 -> stringResource(R.string.pu_cur_all, k.base); k.slices.size == 1 -> stringResource(R.string.pu_cur_one, k.slices[0].code, k.base); else -> stringResource(R.string.pu_cur_part, pct(k.foreignPct), k.base) }, style = jade(15f, FontWeight.SemiBold), color = c.ink)
        for (s in k.slices) Row(Modifier.fillMaxWidth()) { Text(s.code, Modifier.weight(1f), style = jade(13f), color = c.ink2); Text(pct(s.pct), style = jade(13f, tabular = true), color = c.ink2) }
        if (k.foreignPct >= 0.5) Text(stringResource(R.string.pu_cur_body, k.base), style = jade(12.5f), color = c.ink2)
        if (k.guessed > 0) Text(androidx.compose.ui.res.pluralStringResource(R.plurals.pu_guessed, k.guessed, k.guessed), style = jade(11.5f), color = c.ink3)
    } }
}

/** G6. A tap opens the stock sheet. Held for this run only. */
@Composable
fun DiscoverSection(app: JadeApp, db: JadeDB) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val scope = rememberCoroutineScope(); val appName = stringResource(R.string.app_name)
    var busy by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }
    val items = db.watchlist; val onWatch = items.map { it.symbol.uppercase() }.toSet()
    fun run() { busy = true; note = null; scope.launch {
        try { m.discover = withContext(Dispatchers.IO) { m.api.discover(items) } }
        catch (e: CloudError.Gate) { note = ctx.getString(if (e.denial.reason == "upgrade") R.string.dc_max else R.string.dc_limit, appName) }
        catch (_: CloudError.NotSignedIn) { note = ctx.getString(R.string.dc_sign) }
        catch (e: kotlinx.coroutines.CancellationException) { throw e }
        catch (_: Exception) { note = ctx.getString(R.string.dc_failed) }
        busy = false
    } }
    if (!m.enabled || m.gated || items.isEmpty()) return
    CardBox {
        Text(stringResource(R.string.dc_title), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        for (d in m.discover.orEmpty()) Column(Modifier.fillMaxWidth().clickable { app.stock = d.symbol }.padding(vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(d.symbol + " · " + d.name.ifEmpty { d.symbol }, style = jade(14f, FontWeight.SemiBold), color = c.ink, maxLines = 1)
            if (d.category.isNotEmpty()) Text(d.category, style = jade(12f), color = c.ink3)
            if (d.why.isNotEmpty()) Text(d.why, style = jade(12.5f), color = c.ink2)
            for (p in d.pros) Text("+ $p", style = jade(12.5f), color = c.positive)
            for (p in d.cons) Text("– $p", style = jade(12.5f), color = c.negative)
            if (d.symbol in onWatch) Text(stringResource(R.string.mk_on_watch), style = jade(12.5f), color = c.ink3)
            else TextButton({ db.savingWatch(d.symbol, d.name, d.watchNote)?.let { app.commit(it.first) } }) { Text(stringResource(R.string.wl_add)) }
        }
        OutlinedButton(::run, Modifier.fillMaxWidth(), enabled = !busy) { Text(stringResource(if (busy) R.string.dc_busy else if (m.discover.isNullOrEmpty()) R.string.dc_find else R.string.dc_again)) }
        note?.let { Text(it, style = jade(12.5f), color = c.warn) }
        Text(if (m.discover.isNullOrEmpty()) stringResource(R.string.dc_intro, appName) else stringResource(R.string.dc_foot), style = jade(11.5f), color = c.ink3)
    }
}

private data class Topic(val title: Int, val body: List<Int>)
private val topics = listOf(
    Topic(R.string.le_portfolio, listOf(R.string.le_portfolio_1, R.string.le_portfolio_2, R.string.le_portfolio_3)), Topic(R.string.le_market, listOf(R.string.le_market_1, R.string.le_market_2, R.string.le_market_3)),
    Topic(R.string.le_etf, listOf(R.string.le_etf_1, R.string.le_etf_2, R.string.le_etf_3)), Topic(R.string.le_div, listOf(R.string.le_div_1, R.string.le_div_2, R.string.le_div_3)),
    Topic(R.string.le_dividend, listOf(R.string.le_dividend_1, R.string.le_dividend_2, R.string.le_dividend_3)), Topic(R.string.le_vol, listOf(R.string.le_vol_1, R.string.le_vol_2, R.string.le_vol_3)))

/** Static and offline; nothing leaves the device. */
@Composable
fun LearnSection() {
    val c = Jade.colors; val appName = stringResource(R.string.app_name); var open by remember { mutableStateOf<Topic?>(null) }
    CardBox {
        Text(stringResource(R.string.le_title), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Text(stringResource(R.string.le_blurb), style = jade(12.5f), color = c.ink3)
        for (t in topics) Text(stringResource(t.title), Modifier.fillMaxWidth().clickable { open = t }.padding(vertical = 7.dp), style = jade(14f), color = c.accent)
    }
    open?.let { t -> AlertDialog(onDismissRequest = { open = null }, title = { Text(stringResource(t.title)) },
        text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) { for (b in t.body) Text(stringResource(b, appName), style = jade(14f), color = c.ink); Text(stringResource(R.string.le_foot, appName), style = jade(12f), color = c.ink3) } },
        confirmButton = { TextButton({ open = null }) { Text(stringResource(R.string.done)) } }) }
}

/** Edit a holding: name, quantity, what was paid, the price, and a real purchase date. A date left alone writes none. */
@Composable
fun HoldingEditor(app: JadeApp, h: Holding, onClose: () -> Unit) {
    val c = Jade.colors; val today = remember { CalendarDay.today() }
    var name by remember { mutableStateOf(h.name) }; var qty by remember { mutableStateOf(jade.core.JSNumber.string(h.qty)) }; var buy by remember { mutableStateOf(jade.core.JSNumber.string(h.buyPrice)) }
    var now by remember { mutableStateOf(jade.core.JSNumber.string(h.currentPrice)) }; var date by remember { mutableStateOf(if (Portfolio.confirmed(h)) h.buyDate!!.take(10) else "") }; var err by remember { mutableStateOf<Int?>(null) }
    val start = remember { date }
    AlertDialog(onDismissRequest = onClose, title = { Text(h.key) },
        text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            @Composable fun F(v: String, l: Int, on: (String) -> Unit) = OutlinedTextField(v, on, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(l)) })
            F(name, R.string.pf_name) { name = it }; F(qty, R.string.pf_qty) { qty = it }; F(buy, R.string.pf_buy) { buy = it }; F(now, R.string.pf_now) { now = it }; F(date, R.string.pf_date) { date = it }
            err?.let { Text(stringResource(it), style = jade(13f, FontWeight.SemiBold), color = c.negative) }
        } },
        confirmButton = { TextButton({
            when (val d = Portfolio.draft(h.symbol, name, qty, buy, now, date, date.isNotBlank() && date != start, today)) {
                is Portfolio.DraftResult.Ok -> { app.db?.let { app.commit(it.savingHolding(h.id, d.copy(symbol = h.symbol), d.currentPrice ?: h.currentPrice).first) }; onClose() }
                Portfolio.DraftResult.Fill -> err = R.string.pf_fill
                Portfolio.DraftResult.Future -> err = R.string.pf_future
            }
        }) { Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}

/** Settings: the switch, the rung in force, every target with its state. */
@Composable
fun PriceAlertsPage(app: JadeApp, db: JadeDB, onBack: () -> Unit) {
    val c = Jade.colors; val ctx = LocalContext.current; val prefs = remember { PriceAlertPrefs(ctx) }; val appName = stringResource(R.string.app_name); val m = app.market
    var on by remember { mutableStateOf(prefs.alertsOn) }; var ladder by remember { mutableStateOf(false) }
    BackHandler(onBack = onBack)
    SettingsHead(stringResource(R.string.pt_title), onBack)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) { Text(stringResource(R.string.pt_title), style = jade(15f), color = c.ink); Text(stringResource(R.string.pt_switch_note), style = jade(12f), color = c.ink3) }
        Switch(on, { on = it; prefs.alertsOn = it })
    }
    val chosen = PriceTargets.rung(prefs.storedRung); val cur = PriceTargets.effective(prefs.storedRung, PriceAlertPrefs.background(ctx))
    Text(rungName(ctx, cur, appName), style = jade(14f, FontWeight.SemiBold), color = c.ink)
    if (chosen != cur) Text(stringResource(R.string.pt_not_running, rungName(ctx, chosen, appName), appName, rungName(ctx, cur, appName)), style = jade(12.5f), color = c.warn)
    OutlinedButton({ ladder = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.pt_ladder)) }
    val now = System.currentTimeMillis().toDouble(); val all = db.priceTargets.sortedByDescending { it.createdAt ?: "" }
    if (all.isEmpty()) Text(stringResource(R.string.pt_none), style = jade(13f), color = c.ink3)
    for (x in all) Column(Modifier.fillMaxWidth().clickable { app.stock = x.key }.padding(vertical = 4.dp)) {
        Text(x.key + " · " + PriceTargets.dirLabel(x.direction) + " " + PriceTargets.money(x.targetPrice ?: Double.NaN, m.cur(x.key, db.holdings.firstOrNull { it.key == x.key })), style = jade(15f), color = c.ink)
        Text(PriceTargets.stateLine(x, now), style = jade(12.5f), color = c.ink3)
    }
    if (ladder) LadderDialog { ladder = false }
}
