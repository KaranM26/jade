package app.finly.mobile

import kotlinx.coroutines.withContext
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import jade.core.settingHoldingCurrencies
import androidx.compose.ui.platform.LocalContext
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import jade.core.Budget
import jade.core.CalendarDay
import jade.core.DayText
import jade.core.Debt
import jade.core.DebtSummary
import jade.core.Invest
import jade.core.JadeDB
import jade.core.Modules
import jade.core.Money
import jade.core.Plan
import jade.core.Portfolio
import jade.core.Savings
import jade.core.Shop
import jade.core.StatementImport
import jade.core.Subscriptions
import jade.core.addingDebt
import jade.core.addingPantryItem
import jade.core.addingUpcoming
import jade.core.adjustingDebt
import jade.core.debts
import jade.core.deletingDebt
import jade.core.deletingHoldings
import jade.core.deletingPantryItem
import jade.core.deletingUpcoming
import jade.core.enabledModules
import jade.core.holdings
import jade.core.loggingPantryBought
import jade.core.removingWatch
import jade.core.savingHolding
import jade.core.savingWatch
import jade.core.settingSubOverride
import jade.core.upcoming
import jade.core.watchlist
import kotlin.math.abs
import kotlinx.coroutines.delay

val moneyModules = listOf("plan", "subscriptions", "debt", "savings", "shop")
val investModules = listOf("portfolio", "watchlist")

/** A tab group: the enabled modules in it, one at a time, picked by chips. Turning a module off only hides it; its data is never touched. */
@Composable
fun ModulesScreen(app: JadeApp, db: JadeDB, group: List<String>) {
    val c = Jade.colors
    val on = group.filter { it in db.enabledModules }
    var picked by rememberSaveable(group) { mutableStateOf(on.firstOrNull()) }
    val cur = picked?.takeIf { it in on } ?: on.firstOrNull()
    val today = remember(db) { CalendarDay.today() }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        if (cur == null) { Text(stringResource(R.string.mod_none), style = jade(15f), color = c.ink3); return@Column }
        if (on.size > 1) Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (m in on) FilterChip(m == cur, { picked = m }, { Text(Modules.all.first { it.id == m }.label, style = jade(11.5f), maxLines = 1) })
        }
        when (cur) {
            "plan" -> PlanPage(app, db, today)
            "subscriptions" -> SubsPage(app, db, today)
            "debt" -> DebtPage(app, db)
            "savings" -> SavingsPage(app, db)
            "shop" -> ShopPage(app, db, today)
            "portfolio" -> PortfolioPage(app, db, today)
            "watchlist" -> WatchPage(app, db)
        }
    }
}

@Composable private fun H(t: String) = Text(t, style = jade(28f, FontWeight.Bold), color = Jade.colors.ink)
@Composable private fun Big(t: String, color: androidx.compose.ui.graphics.Color = Jade.colors.ink) = Text(t, style = jade(30f, FontWeight.Bold, tabular = true), color = color)
@Composable private fun Sub(t: String) = Text(t, style = jade(13f), color = Jade.colors.ink2)
@Composable private fun Muted(t: String) = Text(t, style = jade(12.5f), color = Jade.colors.ink3)
@Composable private fun Row2(l: String, r: String, sub: String? = null) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) { Text(l, style = jade(15f), color = c.ink, maxLines = 1); sub?.let { Text(it, style = jade(12f), color = c.ink3) } }
        Text(r, style = jade(14.5f, tabular = true), color = c.ink)
    }
}
@Composable private fun Field(v: String, label: String, number: Boolean = false, on: (String) -> Unit) = OutlinedTextField(v, on, Modifier.fillMaxWidth(), singleLine = true, label = { Text(label) },
    keyboardOptions = if (number) KeyboardOptions(keyboardType = KeyboardType.Decimal) else KeyboardOptions.Default)
@Composable private fun AddDialog(title: String, canSave: Boolean, onClose: () -> Unit, onSave: () -> Unit, body: @Composable ColumnScope.() -> Unit) = AlertDialog(onDismissRequest = onClose, title = { Text(title) },
    text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp), content = body) }, confirmButton = { TextButton(onSave, enabled = canSave) { Text(stringResource(R.string.save)) } }, dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
private fun amt(s: String) = StatementImport.amount(s)?.takeIf { it > 0 }

@Composable
private fun PlanPage(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors
    val p = remember(db) { Plan.calc(db, today) } ?: return
    val cur = Money.symbol(db.profile?.currency)
    var adding by remember { mutableStateOf<String?>(null) }
    var label by remember { mutableStateOf("") }; var amount by remember { mutableStateOf("") }; var date by remember { mutableStateOf(today.iso) }
    var pausing by remember { mutableStateOf<Plan.Pause?>(null) }
    H(stringResource(R.string.plan_title))
    val tone = when (p.tone) { Plan.Result.Tone.good -> c.positive; Plan.Result.Tone.warn -> c.warn; Plan.Result.Tone.bad -> c.negative }
    CardBox {
        Muted(stringResource(R.string.plan_safe))
        Big(Money.text(p.perWeek, cur), tone)
        Sub(stringResource(R.string.plan_left, Money.text(p.safe, cur), p.daysLeft))
        Row2(stringResource(R.string.plan_base), Money.text(p.baseRemaining, cur))
        Row2(stringResource(R.string.plan_out), Money.text(p.upOut, cur))
        Row2(stringResource(R.string.plan_in), Money.text(p.upIn, cur))
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedButton({ adding = "out"; label = ""; amount = ""; date = today.iso }, Modifier.weight(1f)) { Text(stringResource(R.string.plan_add_out), maxLines = 1) }
        OutlinedButton({ adding = "in"; label = ""; amount = ""; date = today.iso }, Modifier.weight(1f)) { Text(stringResource(R.string.plan_add_in), maxLines = 1) }
    }
    val items = db.upcoming.sortedBy { it.date }
    CardBox {
        if (items.isEmpty()) Muted(stringResource(R.string.plan_none))
        for (u in items) {
            val note = when { u.id in p.settled -> " · " + stringResource(R.string.plan_settled); u.id !in p.inWindow -> " · " + stringResource(R.string.plan_outside); else -> "" }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Row2(u.label, (if (u.isIn) "+" else "") + cur + Money.num(u.amount, 2), DayText.short(u.date, today) + note) }
                TextButton({ app.commit(db.deletingUpcoming(u.id)) }) { Text("✕", color = c.ink3) }
            }
        }
    }
    val a = adding
    val iso = StatementImport.date(date)
    if (a != null && pausing == null) AddDialog(stringResource(if (a == "out") R.string.plan_add_out else R.string.plan_add_in), label.isNotBlank() && amt(amount) != null && iso != null, { adding = null }, {
        // D9: a large planned outflow gets a moment, not a block
        if (Plan.needsPause(a, amt(amount)!!, p)) pausing = Plan.pause(amt(amount)!!, p)
        else { app.commit(db.addingUpcoming(a, label.trim(), amt(amount)!!, iso!!)); adding = null }
    }) {
        Field(label, stringResource(R.string.name_label)) { label = it }; Field(amount, stringResource(R.string.amount_label), true) { amount = it }; Field(date, stringResource(R.string.date_label)) { date = it }
    }
    pausing?.let { z ->
        var left by remember { mutableStateOf(Plan.PAUSE_SECONDS) }
        LaunchedEffect(Unit) { while (left > 0) { delay(1000); left -= 1 } }
        AlertDialog(onDismissRequest = { pausing = null }, title = { Text(stringResource(R.string.pause_title)) },
            text = { Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                z.days?.let { Sub(stringResource(R.string.pause_days, it)) }
                Sub(if (z.after >= 0) stringResource(R.string.pause_after, cur + Money.num(z.after)) else stringResource(R.string.pause_over, cur + Money.num(abs(z.after))))
            } },
            confirmButton = { TextButton({ app.commit(db.addingUpcoming(a ?: "out", label.trim(), amt(amount)!!, iso!!)); pausing = null; adding = null }, enabled = left == 0) { Text(if (left > 0) stringResource(R.string.pause_wait, left) else stringResource(R.string.pause_confirm)) } },
            dismissButton = { TextButton({ pausing = null }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
private fun SubsPage(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors
    val subs = remember(db) { Subscriptions.detect(db, today) }
    val cur = Money.symbol(db.profile?.currency)
    H(stringResource(R.string.subs_title))
    val active = subs.filter { it.active }; val total = active.fold(0.0) { a, s -> a + s.monthly }
    CardBox {
        Big(cur + Money.num(total, 2))
        Sub(stringResource(R.string.subs_total, cur + Money.num(total, 2), cur + Money.num(total * 12)))
        db.profile?.let { Muted(stringResource(R.string.subs_pct, Subscriptions.pctOfBudget(total, Budget.of(it)))) }
    }
    CardBox {
        if (subs.isEmpty()) Muted(stringResource(R.string.subs_none))
        for (s in subs) {
            val tags = listOfNotNull(if (s.crept) stringResource(R.string.subs_up) else null, if (!s.active) stringResource(R.string.subs_quiet) else null).joinToString(" · ", prefix = " ").trimEnd()
            Row2(s.label, stringResource(R.string.subs_month, cur + Money.num(s.monthly, 2)), stringResource(R.string.subs_charges, s.count, DayText.short(s.lastDate, today)) + tags)
            TextButton({ app.commit(db.settingSubOverride(s.key, "excluded")) }) { Text(stringResource(R.string.subs_not), style = jade(12f), color = c.ink3) }
        }
    }
}

@Composable
private fun DebtPage(app: JadeApp, db: JadeDB) {
    val c = Jade.colors
    val ds = db.debts; val cur = Money.symbol(db.profile?.currency)
    var adding by remember { mutableStateOf(false) }; var owed by remember { mutableStateOf(false) }
    var label by remember { mutableStateOf("") }; var amount by remember { mutableStateOf("") }
    var moving by remember { mutableStateOf<Pair<Debt, Boolean>?>(null) }
    H(stringResource(R.string.debt_title))
    val owe = DebtSummary(ds, false); val dueBack = DebtSummary(ds, true)
    // money owed TO the user is summed apart and never nets against what they owe
    CardBox { Big(stringResource(R.string.debt_owe, cur + Money.num(owe.total, 2))); if (dueBack.count > 0) Sub(stringResource(R.string.debt_owed, cur + Money.num(dueBack.total, 2))) }
    OutlinedButton({ adding = true; label = ""; amount = ""; owed = false }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.debt_add)) }
    CardBox {
        if (ds.isEmpty()) Muted(stringResource(R.string.debt_none))
        for (d in ds) {
            Row2(d.label, cur + Money.num(d.balance, 2), stringResource(R.string.debt_repaid, DebtSummary.repaidPercent(d)) + if (d.isOwed) " · " + stringResource(R.string.debt_they_owe) else "")
            Row {
                TextButton({ moving = d to true; amount = "" }) { Text(stringResource(R.string.debt_pay), style = jade(12.5f)) }
                TextButton({ moving = d to false; amount = "" }) { Text(stringResource(R.string.debt_more), style = jade(12.5f)) }
                TextButton({ app.commit(db.deletingDebt(d.id)) }) { Text(stringResource(R.string.delete), style = jade(12.5f), color = c.ink3) }
            }
        }
    }
    if (adding) AddDialog(stringResource(R.string.debt_add), label.isNotBlank() && amt(amount) != null, { adding = false }, { app.commit(db.addingDebt(label.trim(), amt(amount)!!, owed).first); adding = false }) {
        Field(label, stringResource(R.string.name_label)) { label = it }; Field(amount, stringResource(R.string.amount_label), true) { amount = it }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { FilterChip(!owed, { owed = false }, { Text(stringResource(R.string.debt_i_owe)) }); FilterChip(owed, { owed = true }, { Text(stringResource(R.string.debt_they_owe)) }) }
    }
    moving?.let { (d, repay) -> AddDialog(stringResource(if (repay) R.string.debt_pay else R.string.debt_more), amt(amount) != null, { moving = null }, { app.commit(db.adjustingDebt(d.id, repay, amt(amount)!!)); moving = null }) { Field(amount, stringResource(R.string.amount_label), true) { amount = it } } }
}

@Composable
private fun SavingsPage(app: JadeApp, db: JadeDB) {
    val c = Jade.colors
    val cur = Money.symbol(db.profile?.currency)
    val t = remember(db) { Savings.totals(db) }; val h = remember(db) { Savings.health(db) }; val tier = Savings.tier(h.h); val accounts = remember(db) { Savings.accounts(db) }
    var monthly by remember { mutableStateOf(Money.num(Savings.defaultMonthly(db)).filter(Char::isDigit)) }; var rate by remember { mutableStateOf("5") }; var years by remember { mutableStateOf("10") }
    H(stringResource(R.string.sav_title))
    val grew = remember { app.treeGrew(t.total) }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) { MoneyTree(h.h, grew = grew) }
    CardBox {
        Text(tier.emoji + " " + tier.title, style = jade(16f, FontWeight.SemiBold), color = c.positive)
        Muted(stringResource(R.string.sav_net))
        Big(Money.text(h.net, cur))
        Sub(stringResource(R.string.sav_of, Money.text(h.net, cur), cur + Money.num(h.target)) + " · ${h.percent}%")
        Sub(tier.line)
    }
    CardBox {
        Row2(stringResource(R.string.sav_bank), Money.text(t.bank, cur, 2))
        for (a in accounts) Row2("  " + (a.accountName ?: a.bankName), a.balance?.let { Money.text(a.effective, cur, 2) } ?: stringResource(R.string.sav_never), a.ibanMasked.ifEmpty { null })
        Row2(stringResource(R.string.sav_extra), cur + Money.num(t.extra, 2))
        Row2(stringResource(R.string.sav_portfolio), cur + Money.num(t.portfolio, 2))
    }
    CardBox {
        Text(stringResource(R.string.sav_project), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Field(monthly, stringResource(R.string.sav_monthly), true) { monthly = it }; Field(rate, stringResource(R.string.sav_rate), true) { rate = it }; Field(years, stringResource(R.string.sav_years), true) { years = it }
        val p = Savings.project(h.net, StatementImport.amount(monthly) ?: 0.0, StatementImport.amount(rate) ?: 0.0, years.filter(Char::isDigit).toIntOrNull() ?: 1)
        Sub(stringResource(R.string.sav_result, Money.text(p.end, cur), p.years, Money.text(p.growth, cur)))
    }
}

@Composable
private fun ShopPage(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors
    val p = remember(db) { Shop.page(db, today) } ?: return
    val cur = Money.symbol(db.profile?.currency)
    var adding by remember { mutableStateOf(false) }; var name by remember { mutableStateOf("") }; var price by remember { mutableStateOf("") }; var every by remember { mutableStateOf("14") }
    H(stringResource(R.string.shop_title))
    CardBox { Sub(stringResource(R.string.shop_week, cur + Money.num(p.week.actual), cur + Money.num(p.week.budget))); if (p.list.isNotEmpty()) Text(stringResource(R.string.shop_list, cur + Money.num(p.listTotal, 2)), style = jade(15f, FontWeight.SemiBold), color = c.ink) }
    OutlinedButton({ adding = true; name = ""; price = ""; every = "14" }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.shop_add)) }
    CardBox {
        if (p.pantry.isEmpty()) Muted(stringResource(R.string.shop_none))
        for (r in p.pantry) {
            val due = if (r.days < 0) pluralStringResource(R.plurals.shop_due_over, -r.days, -r.days) else pluralStringResource(R.plurals.shop_due_in, r.days, r.days)
            Row2(r.item.emoji + " " + r.item.name, cur + Money.num(r.item.price, 2), due)
            Row {
                TextButton({ app.commit(db.loggingPantryBought(r.item.id, today.iso)) }) { Text(stringResource(R.string.shop_bought), style = jade(12.5f)) }
                TextButton({ app.commit(db.deletingPantryItem(r.item.id)) }) { Text(stringResource(R.string.delete), style = jade(12.5f), color = c.ink3) }
            }
        }
    }
    if (adding) AddDialog(stringResource(R.string.shop_add), name.isNotBlank(), { adding = false }, { app.commit(db.addingPantryItem("", name.trim(), StatementImport.amount(price) ?: 0.0, every.filter(Char::isDigit).toIntOrNull() ?: 14, today.iso).first); adding = false }) {
        Field(name, stringResource(R.string.name_label)) { name = it }; Field(price, stringResource(R.string.shop_price), true) { price = it }; Field(every, stringResource(R.string.shop_every), true) { every = it }
    }
}

@Composable
private fun PortfolioPage(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val scope = rememberCoroutineScope()
    val hs = db.holdings; val x = Invest.Ctx(db.profile?.currency, null, m.fund, m.quotes); val t = Invest.totals(hs, x)
    val base = Invest.Cur(x.base, false)
    var adding by remember { mutableStateOf(false) }; var sym by remember { mutableStateOf("") }; var nameIn by remember { mutableStateOf("") }; var picked by remember { mutableStateOf<String?>(null) }; var qty by remember { mutableStateOf("") }; var buy by remember { mutableStateOf("") }; var now by remember { mutableStateOf("") }; var date by remember { mutableStateOf("") }; var err by remember { mutableStateOf<Int?>(null) }
    var refreshing by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(hs.map { it.key }) { m.ensure(hs.map { it.symbol }); m.backfill() }
    H(stringResource(R.string.pf_title))
    CardBox {
        Muted(stringResource(R.string.pf_value))
        Big(Invest.money(t.value, base))
        if (t.cost > 0) Text((if (t.pl >= 0) "+" else "") + Invest.money(t.pl, base) + " · " + (if (t.plp >= 0) "+" else "−") + Money.num(abs(t.plp), 1) + "%", style = jade(14f, FontWeight.SemiBold), color = if (t.pl >= 0) c.positive else c.negative)
        if (t.excluded > 0) Text(stringResource(R.string.pf_excluded, t.excluded, t.excludedCodes.joinToString(", ")), style = jade(12.5f), color = c.warn)
        if (t.mixed) Muted(stringResource(R.string.pf_mixed, x.base))
        if (!m.enabled) Muted(stringResource(R.string.pf_live))
    }
    if (m.enabled && hs.isNotEmpty()) {
        TextButton({ refreshing = true; note = null; scope.launch { note = m.refreshHoldings(ctx); refreshing = false } }, enabled = !refreshing) { Text(stringResource(if (refreshing) R.string.mk_refreshing else R.string.mk_refresh)) }
        note?.let { Text(it, style = jade(12.5f), color = c.warn) }
    }
    jade.core.MarketPortfolio.series(hs, m.series, today, x)?.let { (_, vals) -> CardBox { Muted(stringResource(R.string.mk_value_time)); LineChart(vals, vals.last() >= t.cost) } }
    jade.core.MarketPortfolio.returnBars(hs, x)?.let { CardBox { Muted(stringResource(R.string.mk_returns)); ReturnBars(it) } }
    if (m.fund.isNotEmpty()) jade.core.MarketPortfolio.sectorSplit(hs, m.fund, x).takeIf { it.classified > 0 }?.let { CardBox { Muted(stringResource(R.string.mk_sectors)); SectorSplit(it) } }
    OutlinedButton({ adding = true; sym = ""; nameIn = ""; picked = null; qty = ""; buy = ""; now = ""; date = ""; err = null }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.pf_add)) }
    CardBox {
        if (hs.isEmpty()) Muted(stringResource(R.string.pf_none))
        for (h in hs) {
            val k = Portfolio.calc(h); val cu = x.cur(h)
            val held = Portfolio.heldLabel(Portfolio.daysHeld(h, today))
            Box(Modifier.fillMaxWidth().clickable { app.stock = h.key }) { Row2(h.key, Invest.money(k.value, cu, base = x.base), (if (k.pl >= 0) "+" else "−") + Money.num(abs(k.plp), 1) + "%" + if (held.isNotEmpty()) " · " + stringResource(R.string.pf_held, held) else "") }
            TextButton({ app.commit(db.deletingHoldings(listOf(h.id)).first) }) { Text(stringResource(R.string.delete), style = jade(12f), color = c.ink3) }
        }
    }
    if (adding) AddDialog(stringResource(R.string.pf_add), true, { adding = false }, {
        when (val d = Portfolio.draft(sym, "", qty, buy, now, date, date.isNotBlank(), today)) {
            is Portfolio.DraftResult.Ok -> { adding = false
                // a blank current price takes the latest quote, else the buy price. A public ticker only; a failure never blocks the save
                scope.launch {
                    val q = if (d.currentPrice == null && m.enabled) try { withContext(Dispatchers.IO) { m.api.quotes(listOf(d.symbol)) }[d.symbol]?.takeIf { it.price > 0 } } catch (_: Exception) { null } else null
                    val cur = app.db ?: return@launch; val (next, id) = cur.savingHolding(null, d.copy(name = nameIn.trim().ifEmpty { d.name }), d.currentPrice ?: q?.price ?: d.buyPrice)
                    if (q != null) m.quotes[d.symbol] = q
                    app.commit(Invest.learned(d.symbol, m.fund[d.symbol], q)?.let { next.settingHoldingCurrencies(mapOf(id to it)) } ?: next)
                } }
            Portfolio.DraftResult.Fill -> err = R.string.pf_fill
            Portfolio.DraftResult.Future -> err = R.string.pf_future
        }
    }) {
        Field(sym, stringResource(R.string.pf_symbol)) { sym = it }; SymbolHits(app, sym, picked) { h -> sym = h.symbol; picked = h.symbol; nameIn = h.name }; Field(qty, stringResource(R.string.pf_qty), true) { qty = it }; Field(buy, stringResource(R.string.pf_buy), true) { buy = it }
        Field(now, stringResource(R.string.pf_now), true) { now = it }; Field(date, stringResource(R.string.pf_date)) { date = it }
        err?.let { Text(stringResource(it), style = jade(13f, FontWeight.SemiBold), color = c.negative) }
    }
}

@Composable
private fun WatchPage(app: JadeApp, db: JadeDB) {
    val c = Jade.colors; val m = app.market; val ctx = LocalContext.current; val scope = rememberCoroutineScope()
    val items = db.watchlist
    var adding by remember { mutableStateOf(false) }; var sym by remember { mutableStateOf("") }; var nameIn by remember { mutableStateOf("") }; var picked by remember { mutableStateOf<String?>(null) }; var note by remember { mutableStateOf("") }
    var refreshing by remember { mutableStateOf(false) }; var said by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(items.map { it.symbol }) { m.ensure(items.map { it.symbol }) }
    H(stringResource(R.string.wl_title))
    OutlinedButton({ adding = true; sym = ""; nameIn = ""; picked = null; note = "" }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.wl_add)) }
    if (m.enabled && items.isNotEmpty()) {
        TextButton({ refreshing = true; said = null; scope.launch { said = m.refreshWatch(ctx); refreshing = false } }, enabled = !refreshing) { Text(stringResource(if (refreshing) R.string.mk_refreshing else R.string.mk_refresh)) }
        said?.let { Text(it, style = jade(12.5f), color = c.warn) }
    }
    CardBox {
        if (items.isEmpty()) Muted(stringResource(R.string.wl_none))
        for (w in items) {
            val k = w.symbol.uppercase(); val q = m.quotes[k]; val s = m.series[k]
            Row(Modifier.fillMaxWidth().clickable { app.stock = k }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(w.symbol, style = jade(15f, FontWeight.SemiBold), color = c.ink)
                    val sub = listOfNotNull(w.note.ifEmpty { null }, jade.core.MarketPortfolio.chip(k, m.fund)).joinToString(" · ")
                    if (sub.isNotEmpty()) Text(sub, style = jade(12f), color = c.ink3, maxLines = 2)
                }
                if (s != null && s.size >= 2) LineChart(s.map { it.c }, jade.core.MarketPortfolio.sparkUp(s), Modifier.width(56.dp).height(24.dp), area = false)
                if (q != null) Column(horizontalAlignment = Alignment.End) {
                    Text(Invest.money(q.price, m.cur(k, null), base = db.profile?.currency), style = jade(14f, FontWeight.SemiBold, tabular = true), color = c.ink)
                    q.changePct?.let { Text(jade.core.StockDetail.sPct(it), style = jade(12f, tabular = true), color = if (it >= 0) c.positive else c.negative) }
                }
            }
            TextButton({ app.commit(db.removingWatch(listOf(w.id)).first) }) { Text(stringResource(R.string.delete), style = jade(12f), color = c.ink3) }
        }
    }
    if (adding) AddDialog(stringResource(R.string.wl_add), sym.isNotBlank(), { adding = false }, { db.savingWatch(sym, nameIn, note)?.let { app.commit(it.first) }; adding = false }) {
        Field(sym, stringResource(R.string.pf_symbol)) { sym = it }; SymbolHits(app, sym, picked) { h -> sym = h.symbol; picked = h.symbol; nameIn = h.name }; Field(note, stringResource(R.string.wl_note)) { note = it }
    }
}
