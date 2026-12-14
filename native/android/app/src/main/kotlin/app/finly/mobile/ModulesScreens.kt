package app.finly.mobile

import androidx.compose.foundation.background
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.runtime.key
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
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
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
import androidx.compose.ui.unit.sp
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.foundation.shape.RoundedCornerShape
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
import jade.core.SavingsTree
import jade.core.settingSavingsExtra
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.ArrowCircleDown
import androidx.compose.material.icons.filled.MonetizationOn
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.ui.text.withStyle
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.Icon

val moneyModules = listOf("plan", "subscriptions", "debt", "savings", "shop")
val investModules = listOf("portfolio", "watchlist")

/** A tab group: the enabled modules in it, one at a time, picked by chips under the title. Turning a module off only hides it; its data is never touched. */
@Composable
fun ModulesScreen(app: JadeApp, db: JadeDB, group: List<String>) {
    val c = Jade.colors; val historyLabel = stringResource(R.string.tab_history)
    val on = (if ("history" in group) listOf("history") else emptyList()) + group.filter { it in db.enabledModules }
    var picked by rememberSaveable(group) { mutableStateOf(on.firstOrNull()) }
    androidx.compose.runtime.LaunchedEffect(app.moneyPick) { app.moneyPick?.let { p -> if (p in on) { picked = p; app.moneyPick = null } } }
    val cur = picked?.takeIf { it in on } ?: on.firstOrNull()
    val today = remember(db) { CalendarDay.today() }
    fun label(id: String) = if (id == "history") historyLabel else Modules.all.first { it.id == id }.label
    if (cur == null) { Text(stringResource(R.string.mod_none), Modifier.padding(16.dp), style = jade(15f), color = c.ink3); return }
    // the chips are the page's own first row, so they scroll with it (iOS's GroupHeaderRow)
    val outer = LocalPageTop.current
    androidx.compose.runtime.CompositionLocalProvider(LocalPageTop provides { outer(); if (on.size > 1) GroupChips(on, cur, ::label) { picked = it } }) {
        if (cur == "history") HistoryScreen(app, db)
        else androidx.compose.runtime.key(cur) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(tabBottom()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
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
    }
}

@Composable private fun H(t: String) = PageTitle(t)
@Composable private fun Sub(t: String) = Text(t, style = jade(13f), color = Jade.colors.ink2)
@Composable private fun Muted(t: String) = Text(t, style = jade(12.5f), color = Jade.colors.ink3)
@Composable private fun Field(v: String, label: String, number: Boolean = false, on: (String) -> Unit) = JadeField(v, on, label = label, placeholder = if (number) "0" else "", number = number)
@Composable private fun AddDialog(title: String, canSave: Boolean, onClose: () -> Unit, onSave: () -> Unit, body: @Composable ColumnScope.() -> Unit) = AlertDialog(onDismissRequest = onClose, title = { Text(title) },
    text = { Column(verticalArrangement = Arrangement.spacedBy(10.dp), content = body) }, confirmButton = { TextButton(onSave, enabled = canSave) { Text(stringResource(R.string.save)) } }, dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
private fun amt(s: String) = StatementImport.amount(s)?.takeIf { it > 0 }
/** A thin capsule bar, as iOS's linear ProgressView. */
@Composable private fun Meter(v: Double, color: androidx.compose.ui.graphics.Color = Jade.colors.positive) =
    Box(Modifier.fillMaxWidth().height(6.dp).background(Jade.colors.hairline, RoundedCornerShape(3.dp))) { Box(Modifier.fillMaxWidth(v.coerceIn(0.0, 1.0).toFloat()).height(6.dp).background(color, RoundedCornerShape(3.dp))) }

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
    HeroCard(stringResource(R.string.mh_plan_label), Money.text(maxOf(0.0, p.perWeek), cur), figureColor = tone,
        pill = if (p.perWeek > 0) pluralStringResource(R.plurals.mh_days_left, p.daysLeft, p.daysLeft) else stringResource(R.string.mh_over), pillColor = tone,
        sub = stringResource(R.string.mh_plan_sub, Money.num(p.weeksLeft, 1)),
        stats = listOf(Stat(stringResource(R.string.mh_budget), Money.text(p.baseRemaining, cur)), Stat(stringResource(R.string.mh_planned), "−" + cur + Money.num(p.upOut), if (p.upOut > 0) c.negative else null),
            Stat(stringResource(R.string.mh_safe), Money.text(maxOf(0.0, p.safe), cur)), Stat(stringResource(R.string.mh_days), "${p.daysLeft}")))
    if (p.upIn > 0) GroupCard { CardNote(stringResource(R.string.mh_plan_in, Money.text(p.upIn, cur))) }
    val items = db.upcoming.sortedBy { it.date }
    Section(stringResource(R.string.mh_coming)) {
        if (items.isEmpty()) CardNote(stringResource(R.string.plan_none))
        for (u in items) SwipeAction(stringResource(R.string.mh_remove), { app.commit(db.deletingUpcoming(u.id)) }) {
            val paid = u.id in p.settled
            val note = when { paid -> " · " + stringResource(R.string.plan_settled); u.id !in p.inWindow -> " · " + stringResource(R.string.plan_outside); else -> "" }
            ItemRow(u.label, icon = if (u.isIn) Icons.Filled.ArrowCircleDown else Icons.Filled.ShoppingCart, iconTint = if (u.isIn) c.positive else c.negative, sub = DayText.short(u.date, today) + note,
                value = (if (u.isIn) "+" else "−") + cur + Money.num(u.amount, 2), valueColor = if (paid) c.ink3 else if (u.isIn) c.positive else c.negative)
        }
        ActionRow(stringResource(R.string.plan_add_in)) { adding = "in"; label = ""; amount = ""; date = today.iso }
        ActionRow(stringResource(R.string.plan_add_out)) { adding = "out"; label = ""; amount = ""; date = today.iso }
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
    fun whole(v: Double) = cur + Money.num(v)
    H(stringResource(R.string.subs_title))
    val active = subs.filter { it.active }; val total = active.fold(0.0) { a, s -> a + s.monthly }
    val pct = db.profile?.let { Subscriptions.pctOfBudget(total, Budget.of(it)) }
    HeroCard(stringResource(R.string.mh_subs_label), whole(total), unit = stringResource(R.string.mh_per_mo),
        pill = if (subs.isNotEmpty() && pct != null) stringResource(R.string.mh_pct_budget, pct) else null, pillColor = if ((pct ?: 0) > 20) c.warn else c.positive,
        sub = stringResource(R.string.mh_subs_sub, whole(total * 12)),
        stats = listOf(Stat(stringResource(R.string.mh_per_month), whole(total)), Stat(stringResource(R.string.mh_per_year), whole(total * 12)), Stat(stringResource(R.string.mh_active), "${active.size}")))
    Section(stringResource(R.string.mh_subs_head), stringResource(R.string.mh_subs_foot, stringResource(R.string.app_name))) {
        if (subs.isEmpty()) CardNote(stringResource(R.string.subs_none))
        subs.forEachIndexed { i, s ->
            SwipeAction(stringResource(R.string.subs_not), { app.commit(db.settingSubOverride(s.key, "excluded")) }) {
                ItemRow(s.label, icon = Icons.Filled.Repeat, badge = if (s.crept) stringResource(R.string.subs_up) else null, dim = !s.active, divider = i < subs.lastIndex,
                    sub = stringResource(R.string.subs_charges, s.count, DayText.short(s.lastDate, today)) + if (!s.active) " · " + stringResource(R.string.subs_quiet) else "",
                    value = stringResource(R.string.subs_month, cur + Money.num(s.monthly, 2)), valueSub = stringResource(R.string.mh_year, whole(s.monthly * 12)))
            }
        }
    }
}

@Composable
private fun DebtPage(app: JadeApp, db: JadeDB) {
    val c = Jade.colors
    val ds = db.debts; val cur = Money.symbol(db.profile?.currency)
    fun whole(v: Double) = cur + Money.num(v)
    var adding by remember { mutableStateOf(false) }; var owed by remember { mutableStateOf(false) }
    var label by remember { mutableStateOf("") }; var amount by remember { mutableStateOf("") }
    var moving by remember { mutableStateOf<Pair<Debt, Boolean>?>(null) }
    H(stringResource(R.string.debt_title))
    // money owed TO the user is summed apart and never nets against what they owe
    val owe = DebtSummary(ds, false); val dueBack = DebtSummary(ds, true)
    HeroCard(stringResource(R.string.mh_debt_label), whole(owe.total),
        pill = if (owe.count > 0) pluralStringResource(R.plurals.mh_debts, owe.count, owe.count) else stringResource(R.string.mh_clear), pillColor = if (owe.total > 0) c.negative else c.positive,
        sub = stringResource(if (owe.count > 0) R.string.mh_debt_sub else R.string.mh_debt_sub0),
        stats = listOf(Stat(stringResource(R.string.mh_owed), whole(owe.total)), Stat(stringResource(R.string.mh_paid), whole(owe.paidDown), c.positive), Stat(stringResource(R.string.mh_debts_n), "${owe.count}")) +
            (if (dueBack.count > 0) listOf(Stat(stringResource(R.string.mh_owed_you), whole(dueBack.total), c.positive)) else emptyList()))
    if (ds.isEmpty()) GroupCard { CardNote(stringResource(R.string.debt_none)) }
    for (d in ds) GroupCard {
        val bal = maxOf(0.0, d.balance); val prin = maxOf(bal, d.principal)
        Column(Modifier.padding(horizontal = 18.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(d.label, style = jade(16.5f, FontWeight.SemiBold), color = c.ink, maxLines = 1)
                    Text(stringResource(if (d.isOwed) R.string.mh_owes_you else R.string.mh_you_owe), style = jade(12.5f), color = if (d.isOwed) c.positive else c.negative)
                }
                Text(if (bal <= 0) stringResource(R.string.mh_cleared) else stringResource(R.string.mh_of, cur + Money.num(bal, 2), cur + Money.num(prin, 2)), style = jade(14f, tabular = true), color = c.ink2)
            }
            Meter(DebtSummary.repaidPercent(d) / 100.0)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                for ((t, col, act) in listOf(Triple(stringResource(R.string.debt_pay), c.accent, { moving = d to true; amount = "" }), Triple(stringResource(R.string.debt_more), c.accent, { moving = d to false; amount = "" }), Triple(stringResource(R.string.mh_remove), c.negative, { app.commit(db.deletingDebt(d.id)) })))
                    Text(t, Modifier.bounceClick(to = 0.95f, onClick = act).padding(vertical = 6.dp), style = jade(14.5f, FontWeight.Medium), color = col)
            }
        }
    }
    GroupCard { ActionRow(stringResource(R.string.debt_add)) { adding = true; label = ""; amount = ""; owed = false } }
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
    fun whole(v: Double) = Money.text(v, cur)
    val t = remember(db) { Savings.totals(db) }; val h = remember(db) { Savings.health(db) }; val tier = Savings.tier(h.h); val accounts = remember(db) { Savings.accounts(db) }
    val held = db.holdings.size
    var monthly by remember { mutableStateOf(Money.num(Savings.defaultMonthly(db)).filter(Char::isDigit)) }; var rate by remember { mutableStateOf("5") }; var years by remember { mutableStateOf(10) }
    H(stringResource(R.string.sav_title))
    val ch = remember(h) { app.treeChange(h, db.profile?.currency) }   // cash, not health or the total (X17)
    var extraIn by remember { mutableStateOf<String?>(null) }
    val treeLabel = stringResource(R.string.tree_savings_label, tier.title)
    HeroCard(stringResource(R.string.mh_net_label), whole(t.total), sub = stringResource(R.string.mh_net_sub),
        stats = listOf(Stat(stringResource(R.string.mh_bank), whole(t.bank))) + (if (held > 0) listOf(Stat(stringResource(R.string.mh_portfolio), whole(t.portfolio))) else emptyList()) +
            (if (t.extra != 0.0) listOf(Stat(stringResource(R.string.mh_other), whole(t.extra))) else emptyList())) {
        key(ch) { SavingsTreeArt(h.h, Modifier.padding(top = 10.dp).clearAndSetSemantics { contentDescription = treeLabel }, from = ch.second.takeIf { ch.first == SavingsTree.Change.grew }) }
        when (ch.first) {
            SavingsTree.Change.grew -> Text(stringResource(R.string.tree_grew), Modifier.fillMaxWidth(), style = jade(13.5f, FontWeight.SemiBold).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.positive)
            SavingsTree.Change.shrank -> Text(stringResource(R.string.tree_shrank), Modifier.fillMaxWidth(), style = jade(13.5f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.ink2)
            else -> {}
        }
        Text(androidx.compose.ui.text.buildAnnotatedString { withStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold)) { append(tier.title) }; append(" - " + tier.line) },
            Modifier.fillMaxWidth(), style = jade(13.5f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.ink2)
        Meter(h.h)
        // Research §3: the goal and the percent are visible
        Text(stringResource(R.string.mh_net_of, cur + Money.num(h.net), cur + Money.num(h.target)), Modifier.fillMaxWidth(), style = jade(12.5f, FontWeight.Medium).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.ink2)
        Text(stringResource(R.string.mh_goal_pct, h.percent), Modifier.fillMaxWidth(), style = jade(12f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.ink3)
        // the tree only counts what it can see: a well-saved person with an unconnected account gets a sapling
        if (h.h < 0.3 && t.extra == 0.0) Text(stringResource(R.string.tree_hint), Modifier.fillMaxWidth().clickable { extraIn = "" }.padding(top = 2.dp), style = jade(12.5f, FontWeight.Medium).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.accent)
    }
    Section(stringResource(R.string.mh_where)) {
        for (a in accounts) ItemRow(a.accountName ?: a.bankName, icon = Icons.Filled.AccountBalance, sub = listOf(a.bankName.takeIf { a.accountName != null }, a.ibanMasked.ifEmpty { null }).filterNotNull().joinToString(" · ").ifEmpty { null },
            value = a.balance?.let { Money.text(a.effective, cur, 2) } ?: stringResource(R.string.sav_never), valueColor = if ((a.balance?.let { a.effective } ?: 0.0) < 0) c.negative else c.ink)
        if (held > 0) ItemRow(stringResource(R.string.mh_portfolio), icon = Icons.AutoMirrored.Filled.ShowChart, value = Money.text(t.portfolio, cur, 2))
        ItemRow(stringResource(R.string.sav_extra), icon = Icons.Filled.MonetizationOn, value = Money.text(t.extra, cur, 2), divider = false, onClick = { extraIn = if (t.extra == 0.0) "" else jade.core.Typed.prefill(t.extra) })
    }
    // iOS's "Other savings" editor (parity, 2026-11-07): one number, 0 clears it
    extraIn?.let { v -> AddDialog(stringResource(R.string.sav_extra), v.isBlank() || StatementImport.amount(v) != null, { extraIn = null }, { app.commit(db.settingSavingsExtra(StatementImport.amount(v) ?: 0.0)); extraIn = null }) {
        Sub(stringResource(R.string.sav_extra_help)); Field(v, stringResource(R.string.amount_label), true) { extraIn = it } } }
    Section(stringResource(R.string.sav_project)) {
        Column(Modifier.padding(horizontal = 18.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            JadeField(monthly, { monthly = it }, label = stringResource(R.string.sav_monthly), placeholder = "0", number = true, fill = c.bg)
            JadeField(rate, { rate = it }, label = stringResource(R.string.sav_rate), placeholder = "0", number = true, fill = c.bg)
            Segmented(listOf(5, 10, 20, 30), years, { "${it}Y" }) { years = it }
            val p = Savings.project(t.total, StatementImport.amount(monthly) ?: 0.0, rate.trim().replace(',', '.').toDoubleOrNull() ?: 0.0, years)   // a rate is not money: "7.125" is 7.125, as on iOS
            if (p.grow.size >= 2) LineChart(p.grow, true, Modifier.fillMaxWidth().height(150.dp))
            Sub(stringResource(R.string.sav_result, Money.text(p.end, cur), p.years, Money.text(p.growth, cur)))
        }
    }
}

@Composable
private fun ShopPage(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors
    val p = remember(db) { Shop.page(db, today) } ?: return
    val cur = Money.symbol(db.profile?.currency)
    fun whole(v: Double) = Money.text(v, cur)
    var adding by remember { mutableStateOf(false) }; var name by remember { mutableStateOf("") }; var price by remember { mutableStateOf("") }; var every by remember { mutableStateOf("14") }
    H(stringResource(R.string.shop_title))
    val w = p.week; val tone = if (w.left > 15) c.positive else if (w.left > 0) c.warn else c.negative
    HeroCard(stringResource(R.string.mh_shop_label), whole(w.left), figureColor = tone, unit = stringResource(R.string.mh_left_w), pill = stringResource(R.string.mh_used, w.pctUsed), pillColor = tone,
        sub = stringResource(R.string.mh_shop_sub, whole(w.budget), whole(w.actual)),
        stats = listOf(Stat(stringResource(R.string.mh_spent), whole(w.actual)), Stat(stringResource(R.string.mh_budget), whole(w.budget)), Stat(stringResource(R.string.mh_left), whole(w.left), if (w.left < 0) c.negative else null), Stat(stringResource(R.string.mh_cycle), whole(p.cycleBudget))))
    Section(stringResource(R.string.mh_list), stringResource(R.string.mh_list_foot)) {
        if (p.list.isEmpty()) CardNote(stringResource(R.string.mh_stocked))
        for (r in p.list) ItemRow(r.item.name, lead = { Text(r.item.emoji, style = jade(20f)) }, value = cur + Money.num(r.item.price, 2), valueColor = c.ink2)
        if (p.list.isNotEmpty()) Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 14.dp)) {
            Text(stringResource(R.string.mh_total_est), Modifier.weight(1f), style = jade(15.5f, FontWeight.SemiBold), color = c.ink)
            Text(cur + Money.num(p.listTotal, 2), style = jade(15.5f, FontWeight.SemiBold, tabular = true), color = c.ink)
        }
    }
    Section(stringResource(R.string.mh_pantry)) {
        if (p.pantry.isEmpty()) CardNote(stringResource(R.string.shop_none))
        for (r in p.pantry) SwipeAction(stringResource(R.string.mh_remove), { app.commit(db.deletingPantryItem(r.item.id)) }) {
            val due = if (r.days < 0) pluralStringResource(R.plurals.shop_due_over, -r.days, -r.days) else pluralStringResource(R.plurals.shop_due_in, r.days, r.days)
            val dueTone = when (r.status) { Shop.Status.overdue -> c.negative; Shop.Status.soon -> c.warn; else -> c.ink3 }
            ItemRow(r.item.name, lead = { Text(r.item.emoji, style = jade(22f)) }, sub = stringResource(R.string.mh_pantry_sub, r.item.freqDays, DayText.short(r.item.lastBought, today), cur + Money.num(r.item.price, 2)),
                trailing = { Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(due, style = jade(12f, FontWeight.SemiBold), color = dueTone)
                    Text(stringResource(R.string.shop_bought), Modifier.background(c.accent.copy(alpha = 0.12f), CircleShape).bounceClick(to = 0.94f) { app.commit(db.loggingPantryBought(r.item.id, today.iso)) }.padding(horizontal = 10.dp, vertical = 5.dp), style = jade(12f, FontWeight.SemiBold), color = c.accent)
                } })
        }
        ActionRow(stringResource(R.string.shop_add)) { adding = true; name = ""; price = ""; every = "14" }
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
    AlertCards(app, db, hs.map { it.key })
    HeroCard(stringResource(R.string.pf_value), Invest.money(t.value, base, digits = 0),
        pill = if (t.cost > 0) (if (t.plp >= 0) "+" else "−") + Money.num(abs(t.plp), 1) + "%" else null, pillColor = if (t.pl >= 0) c.positive else c.negative,
        sub = pluralStringResource(R.plurals.pf_tracking, hs.size, hs.size),
        stats = listOf(Stat(stringResource(R.string.pf_invested), Invest.money(t.cost, base, digits = 0)), Stat(stringResource(R.string.pf_value_s), Invest.money(t.value, base, digits = 0)),
            Stat(stringResource(R.string.pf_pl), (if (t.pl >= 0) "+" else "") + Invest.money(t.pl, base, digits = 0), if (t.pl >= 0) c.positive else c.negative), Stat(stringResource(R.string.pf_holdings), "${hs.size}"))) {
        if (t.excluded > 0) Text(stringResource(R.string.pf_excluded, t.excluded, t.excludedCodes.joinToString(", ")), style = jade(12.5f), color = c.warn)
        if (t.mixed) Muted(stringResource(R.string.pf_mixed, x.base))
        if (!m.enabled) Muted(stringResource(R.string.pf_live))
    }
    if (m.enabled && hs.isNotEmpty()) Column {
        GroupCard { ActionRow(stringResource(if (refreshing) R.string.mk_refreshing else R.string.mk_refresh), Icons.Filled.Refresh, enabled = !refreshing) { refreshing = true; note = null; scope.launch { note = m.refreshHoldings(ctx); refreshing = false } } }
        note?.let { SectionFooter(it) }
        Column(Modifier.padding(start = 18.dp, top = 6.dp)) { PricesAsOf(hs.mapNotNull { h -> m.quotes[h.key]?.takeIf { it.price == h.currentPrice } }) }
    }
    jade.core.MarketPortfolio.series(hs, m.series, today, x)?.let { (_, vals) -> Section(stringResource(R.string.mk_value_time)) { Box(Modifier.padding(14.dp)) { LineChart(vals, vals.last() >= t.cost) } } }
    jade.core.MarketPortfolio.returnBars(hs, x)?.let { Section(stringResource(R.string.mk_returns)) { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { ReturnBars(it) } } }
    if (m.fund.isNotEmpty()) jade.core.MarketPortfolio.sectorSplit(hs, m.fund, x).takeIf { it.classified > 0 }?.let { Section(stringResource(R.string.mk_sectors)) { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { SectorSplit(it) } } }
    if (hs.isNotEmpty()) PulseCards(hs, x, db.profile?.currency, m)
    Section(stringResource(R.string.pf_holdings)) {
        if (hs.isEmpty()) CardNote(stringResource(R.string.pf_none))
        for (h in hs) SwipeAction(stringResource(R.string.mh_remove), { app.commit(db.deletingHoldings(listOf(h.id)).first) }) {
            val k = Portfolio.calc(h); val cu = x.cur(h)
            val held = Portfolio.heldLabel(Portfolio.daysHeld(h, today))
            ItemRow(h.key, sub = h.name.ifEmpty { null }?.let { n -> n + if (held.isNotEmpty()) " · " + stringResource(R.string.pf_held, held) else "" } ?: held.ifEmpty { null }?.let { stringResource(R.string.pf_held, it) },
                value = Invest.money(k.value, cu, base = x.base), valueSub = (if (k.pl >= 0) "+" else "−") + Money.num(abs(k.plp), 1) + "%", onClick = { app.stock = h.key }, below = { RowMarker(app, db, h.key, cu) })
        }
        ActionRow(stringResource(R.string.pf_add)) { adding = true; sym = ""; nameIn = ""; picked = null; qty = ""; buy = ""; now = ""; date = ""; err = null }
    }
    LearnSection()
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
    AlertCards(app, db, items.map { it.symbol.uppercase() })
    Column {
        GroupCard {
            if (items.isEmpty()) CardNote(stringResource(R.string.wl_none))
            for (w in items) SwipeAction(stringResource(R.string.mh_remove), { app.commit(db.removingWatch(listOf(w.id)).first) }) {
                val k = w.symbol.uppercase(); val q = m.quotes[k]; val s = m.series[k]
                ItemRow(w.symbol, sub = listOfNotNull(w.note.ifEmpty { null }, jade.core.MarketPortfolio.chip(k, m.fund)).joinToString(" · ").ifEmpty { null }, onClick = { app.stock = k },
                    trailing = {
                        if (s != null && s.size >= 2) LineChart(s.map { it.c }, jade.core.MarketPortfolio.sparkUp(s), Modifier.width(56.dp).height(24.dp), area = false)
                        if (q != null) Column(horizontalAlignment = Alignment.End) {
                            Text(Invest.money(q.price, m.cur(k, null), base = db.profile?.currency), style = jade(15f, FontWeight.SemiBold, tabular = true), color = c.ink)
                            q.changePct?.let { Text(jade.core.StockDetail.sPct(it), style = jade(12f, tabular = true), color = if (it >= 0) c.positive else c.negative) }
                        }
                    }, below = { RowMarker(app, db, k, m.cur(k, db.holdings.firstOrNull { it.key == k })) })
            }
            if (m.enabled && items.isNotEmpty()) ActionRow(stringResource(if (refreshing) R.string.mk_refreshing else R.string.mk_refresh), Icons.Filled.Refresh, enabled = !refreshing, divider = true) { refreshing = true; said = null; scope.launch { said = m.refreshWatch(ctx); refreshing = false } }
            ActionRow(stringResource(R.string.wl_add)) { adding = true; sym = ""; nameIn = ""; picked = null; note = "" }
        }
        said?.let { SectionFooter(it) }
        if (m.enabled && items.isNotEmpty()) Column(Modifier.padding(start = 18.dp, top = 6.dp)) { PricesAsOf(items.mapNotNull { m.quotes[it.symbol.uppercase()] }) }
    }
    DiscoverSection(app, db)
    LearnSection()
    if (adding) AddDialog(stringResource(R.string.wl_add), sym.isNotBlank(), { adding = false }, { db.savingWatch(sym, nameIn, note)?.let { app.commit(it.first) }; adding = false }) {
        Field(sym, stringResource(R.string.pf_symbol)) { sym = it }; SymbolHits(app, sym, picked) { h -> sym = h.symbol; picked = h.symbol; nameIn = h.name }; Field(note, stringResource(R.string.wl_note)) { note = it }
    }
}
