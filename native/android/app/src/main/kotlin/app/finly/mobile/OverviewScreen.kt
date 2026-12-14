package app.finly.mobile

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.size
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import jade.core.CalendarDay
import jade.core.CardLayout
import jade.core.CategoryLabels
import jade.core.Consent
import jade.core.DayText
import jade.core.ExtraPay
import jade.core.Freshness
import jade.core.History
import jade.core.Insight
import jade.core.Insights
import jade.core.JSNumber
import jade.core.JadeDB
import jade.core.Lapse
import jade.core.Money
import jade.core.OverviewModel
import jade.core.Pace
import jade.core.PaceCopy
import jade.core.ReconcileProposal
import jade.core.Transaction
import jade.core.decliningLink
import jade.core.linking
import jade.core.removingCycleExtra
import jade.core.settingCycleExtra
import java.time.Instant
import java.time.LocalTime
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The screen the whole journey turns on: "can I spend this, right now?" Layout and copy only; the numbers come from the checked core. */
@Composable
fun OverviewScreen(app: JadeApp, db: JadeDB, onImport: () -> Unit, onSeeAll: () -> Unit) {
    val c = Jade.colors
    val today = remember(db) { CalendarDay.today() }
    // Derived off the main thread: a real store is thousands of rows.
    val m by produceState<OverviewModel?>(null, db) { value = withContext(Dispatchers.Default) { OverviewModel.of(db, today, Instant.now(), LocalTime.now().hour) } }
    var correcting by remember { mutableStateOf<Transaction?>(null) }
    var sizingExtra by remember { mutableStateOf(false) }
    var reviewHidden by rememberSaveable { mutableStateOf(false) }
    var oldNumbers by rememberSaveable { mutableStateOf(false) }
    var checklist by rememberSaveable { mutableStateOf(false) }
    var adding by remember { mutableStateOf<AddKind?>(null) }
    val context = androidx.compose.ui.platform.LocalContext.current
    val setupStore = remember { SetupStore(context) }
    var setup by remember { mutableStateOf(setupStore.load()) }
    androidx.compose.runtime.LaunchedEffect(app.addOnArrival) { if (app.addOnArrival) { app.addOnArrival = false; adding = AddKind.manual } }
    var cards by remember { mutableStateOf(loadCards(context, "overview", CardLayout.overview)) }
    var editingCards by remember { mutableStateOf(false) }
    val link = app.prefill
    androidx.compose.runtime.LaunchedEffect(link) { if (link != null && !app.isDemo) adding = AddKind.manual }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(tabBottom()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        val model = m
        if (model == null) {
            if (db.profile == null) Text(stringResource(R.string.no_budget), style = jade(15f), color = c.ink3)
            return@Column
        }
        if (!app.isDemo || debugBuild(context)) Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) { GlassCircle { AddMenu { adding = it } } }
        PageTitle(stringResource(R.string.tab_overview))
        Text(DayText.range(model.days.start, model.days.end), style = jade(12.5f, FontWeight.Medium), color = c.ink3)
        // Flow 01: above the hero, because a hero built on no data is not worth reading. It never blocks.
        if (!app.isDemo && setup.cardNeeded(true, model.transactionCount, model.days.start.iso)) SetupCard({ checklist = true }) { setupStore.dismiss(model.days.start.iso); setup = setupStore.load() }
        val lapse = model.lapse
        if (lapse != null && !oldNumbers) {
            // Flow 07: a welcome-back REPLACES the hero. A hero built on six-week-old data is the lie this flow exists to prevent.
            WelcomeBack(lapse, onImport) { oldNumbers = true }
        } else {
            // The slot above the hero holds exactly one occupant: consent before staleness, because a lapsed consent is why the data went stale.
            val consent = model.consent
            if (consent != null) ConsentBanner(consent, if (app.isDemo || !consent.offersReconnect) null else ({ app.bank?.begin(consent) })) else if (model.freshness.state == Freshness.State.stale) StaleBanner(model.freshness, today, onImport)
            val proposal = model.reconcile
            if (consent == null && model.freshness.state != Freshness.State.stale) {
                if (proposal != null) ReconcileCard(proposal, model.currency, today,
                    onYes = { app.commit(db.linking(listOf(proposal.receipt.id to proposal.bank.id), today)) },
                    onNo = { app.commit(db.decliningLink(proposal.receipt.id, proposal.bank.id)) })
                else if (model.unplaced.reviewDue && !reviewHidden) ReviewCard(model, onOpen = onSeeAll, onLater = { reviewHidden = true })
            }
            model.extraCard?.let { e ->
                ExtraCard(e, model.currency, onSize = { sizingExtra = true },
                    onKeep = { app.commit(db.settingCycleExtra(model.bounds, 0.0, "kept")) },
                    onUndo = { app.commit(db.removingCycleExtra(model.bounds)) })
            }
            VerdictHero(model, today, Modifier.riseIn(0))
            jade.core.Savings.bankSummary(jade.core.Savings.accounts(db))?.let { b -> AccountsCard(b, model.currency, today) { app.moneyPick = "savings" } }
        }
        // the cards that have something to say, so an empty one takes no slot in the stagger or the spacing
        val shownCards = cards.visible.filter { when (it) { "pace" -> model.pace != null; "insights" -> app.treat != null || model.insights.isNotEmpty(); "spending" -> model.whereItGoes != null; else -> true } }
        shownCards.forEachIndexed { i, k -> Box(Modifier.riseIn(i + 1)) { when (k) {
            "pace" -> model.pace?.let { PaceCard(it, model) }
            "recent" -> RecentCard(model, today, onCorrect = { correcting = it }, onSeeAll)
            "insights" -> (app.treat?.let { jade.core.Insights.treatInsight(it, model.currency) } ?: model.insights.firstOrNull())?.let { i -> InsightCard(i, if (i.isTreat) ({ app.treat = null }) else null) }
            "spending" -> model.whereItGoes?.let { SpendingCard(it, model.currency) }
            "summary" -> SummaryCard(app, db, today)
            "ledger" -> LedgerCard(model)
        } } }
        TextButton({ editingCards = true }, Modifier.fillMaxWidth()) { Icon(androidx.compose.material.icons.Icons.Filled.Dashboard, null, Modifier.padding(end = 8.dp).size(16.dp), tint = c.ink3); Text(stringResource(R.string.cards_customise), style = jade(14f, FontWeight.Medium), color = c.ink3) }
    }
    LaunchedEffect(app.statementOnArrival) { if (app.statementOnArrival) { app.statementOnArrival = false; adding = AddKind.statement } }
    if (checklist) SetupChecklist(db, if (app.isDemo) null else ({ checklist = false; app.bank?.begin() }), { checklist = false; adding = AddKind.manual }, { checklist = false; adding = AddKind.statement }, { checklist = false; adding = AddKind.receipt }) { checklist = false }
    when (adding) {
        AddKind.manual -> AddEntryDialog(app, db, today, link) { adding = null; app.prefill = null }
        AddKind.statement -> StatementImportDialog(app, db, today) { adding = null }
        AddKind.receipt -> ReceiptScanDialog(app, db, today) { adding = null }
        null -> {}
    }
    correcting?.let { t -> val r = t.receiptId; if (r != null) PurchaseSheet(app, r, today) { correcting = null } else CategorySheet(app, db, t) { correcting = null } }
    if (editingCards) CardsEditor(cards, emptySet(), stringResource(R.string.cards_overview), stringResource(R.string.cards_overview_foot), { cards = it; saveCards(context, "overview", it) }) { editingCards = false }
    if (sizingExtra) m?.let { model -> model.extraCard?.let { e ->
        ExtraSheet(model, e, onSave = { a -> sizingExtra = false; app.commit(if (a > 0) db.settingCycleExtra(model.bounds, a, "added") else db.removingCycleExtra(model.bounds)) }) { sizingExtra = false }
    } }
}

@Composable
private fun SetupCard(onOpen: () -> Unit, onDismiss: () -> Unit) {
    val c = Jade.colors
    CardBox(pad = 16) {
        Text(stringResource(R.string.setup_title, stringResource(R.string.app_name)), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Text(stringResource(R.string.setup_body), style = jade(13f), color = c.ink2)
        ActionRow(stringResource(R.string.setup_add), stringResource(R.string.not_now), onOpen, onDismiss)
    }
}

/** "In your accounts": every connected account's latest balance, dated by the oldest. It stays out of the hero on purpose. */
@Composable
private fun AccountsCard(b: jade.core.Savings.BankSummary, cur: String, today: CalendarDay, onOpen: () -> Unit) {
    val c = Jade.colors
    Box(Modifier.bounceClick(to = 0.98f, onClick = onOpen)) { CardBox { Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(stringResource(R.string.sav_bank), style = jade(13f), color = c.ink3)
            Text(cur + Money.num(b.total, 2), style = jade(20f, FontWeight.SemiBold, tabular = true), color = c.ink)
            Text((b.banks + stringResource(R.string.hero_as_of, DayText.short(b.asOf.take(10), today)).removePrefix("· ")).joinToString(" · "), style = jade(11.5f), color = c.ink3, maxLines = 1)
        }
        Icon(androidx.compose.material.icons.Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = c.ink3)
    } } }
}

@Composable
internal fun CardBox(modifier: Modifier = Modifier, pad: Int = 14, content: @Composable ColumnScope.() -> Unit) {
    val c = Jade.colors
    val shape = RoundedCornerShape(18.dp)
    Column(modifier.fillMaxWidth().background(c.surface, shape).border(1.dp, c.hairline, shape).padding(pad.dp + 2.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
}

@Composable
private fun StaleBanner(f: Freshness, today: CalendarDay, onAction: () -> Unit) {
    val c = Jade.colors
    CardBox {
        Text(when {
            f.source == Freshness.Source.bank && f.bank != null -> stringResource(R.string.stale_bank, f.bank!!)
            f.source == Freshness.Source.bank -> stringResource(R.string.stale_bank_any)
            else -> stringResource(R.string.stale_file)
        }, style = jade(13.5f, FontWeight.SemiBold), color = c.ink)
        Text(f.since?.let { stringResource(R.string.stale_since, DayText.short(it, today)) } ?: stringResource(R.string.stale_recently), style = jade(12.5f), color = c.ink2)
        Text(stringResource(R.string.import_again), style = jade(13f, FontWeight.SemiBold), color = c.accent, modifier = Modifier.clickable(onClick = onAction))
    }
}

@Composable
private fun ConsentBanner(k: Consent, onRenew: (() -> Unit)?) {
    val c = Jade.colors
    val tint = if (k.state == Consent.State.expired) c.negative else c.warn
    val bank = k.bank ?: stringResource(R.string.your_bank)
    val shape = RoundedCornerShape(14.dp)
    Column(Modifier.fillMaxWidth().background(tint.copy(alpha = 0.10f), shape).border(1.dp, tint.copy(alpha = 0.35f), shape).padding(14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(if (k.state == Consent.State.expired) stringResource(R.string.consent_gone, bank) else stringResource(R.string.consent_soon, bank, k.date), style = jade(13.5f, FontWeight.SemiBold), color = c.ink)
        Text(when {
            k.state == Consent.State.expired -> stringResource(R.string.consent_gone_body, stringResource(R.string.app_name), k.date) + if (onRenew != null) " " + stringResource(R.string.consent_reconnect_hint) else ""
            k.days == 1 -> stringResource(R.string.consent_day)
            else -> stringResource(R.string.consent_days, k.days)
        }, style = jade(12.5f), color = c.ink2)
        if (onRenew != null) TextButton(onRenew) { Text(stringResource(R.string.consent_renew), style = jade(13f, FontWeight.SemiBold), color = c.accent) }
    }
}

@Composable
private fun WelcomeBack(l: Lapse.State, onUpdate: () -> Unit, onAnyway: () -> Unit) {
    val c = Jade.colors
    CardBox(pad = 18) {
        Text(stringResource(R.string.wb_title), style = jade(20f, FontWeight.Bold), color = c.ink)
        val since = Insights.fmtDate(l.since)
        Text(if (l.missed == 1) stringResource(R.string.wb_one, since) else stringResource(R.string.wb_many, since, l.missed), style = jade(14f), color = c.ink2)
        Text(stringResource(R.string.wb_file), style = jade(13f), color = c.ink3)
        Button(onUpdate, Modifier.fillMaxWidth()) { Text(stringResource(R.string.import_again)) }
        TextButton(onAnyway, Modifier.fillMaxWidth()) { Text(stringResource(R.string.wb_anyway), style = jade(13f), color = c.ink3) }
    }
}

@Composable
private fun ActionRow(yes: String, no: String, onYes: () -> Unit, onNo: () -> Unit) {
    val c = Jade.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        Button(onYes) { Text(yes, style = jade(14f, FontWeight.SemiBold)) }
        TextButton(onNo) { Text(no, style = jade(14f), color = c.ink3) }
    }
}

@Composable
private fun ReconcileCard(p: ReconcileProposal, cur: String, today: CalendarDay, onYes: () -> Unit, onNo: () -> Unit) {
    val c = Jade.colors
    // each row in its own currency: a USD card payment next to a EUR receipt
    val amount = (p.bank.currency?.let(Money::symbol) ?: cur) + Money.num(p.bank.amount, 2)
    val booked = DayText.short(p.bank.bookedDate ?: p.bank.date, today)
    CardBox(pad = 16) {
        Text(stringResource(if (p.twin) R.string.rc_payment else R.string.rc_purchase), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Text(if (p.twin) stringResource(R.string.rc_payment_body, amount, p.bank.merchant, booked)
            else stringResource(R.string.rc_purchase_body, p.receipt.merchant, DayText.short(p.receipt.date, today), amount, booked), style = jade(13f), color = c.ink2)
        ActionRow(stringResource(R.string.rc_yes), stringResource(R.string.rc_no), onYes, onNo)
    }
}

@Composable
private fun ReviewCard(m: OverviewModel, onOpen: () -> Unit, onLater: () -> Unit) {
    val c = Jade.colors
    val u = m.unplaced
    CardBox(pad = 16) {
        Text(if (u.count == 1) stringResource(R.string.rv_one) else stringResource(R.string.rv_many, u.count), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Text(stringResource(R.string.rv_body, m.currency + Money.num(u.amount), stringResource(R.string.app_name)), style = jade(13f), color = c.ink2)
        ActionRow(stringResource(R.string.rv_open), stringResource(R.string.later), onOpen, onLater)
    }
}

@Composable
private fun ExtraCard(e: ExtraPay.Card, cur: String, onSize: () -> Unit, onKeep: () -> Unit, onUndo: () -> Unit) {
    val c = Jade.colors
    CardBox(pad = if (e is ExtraPay.Card.Offer) 16 else 12) {
        when (e) {
            is ExtraPay.Card.Offer -> {
                Text(stringResource(R.string.ex_title), style = jade(15f, FontWeight.SemiBold), color = c.ink)
                Text(stringResource(R.string.ex_body, Money.text(e.extra.toDouble(), cur)), style = jade(13f), color = c.ink2)
                ActionRow(stringResource(R.string.ex_add), stringResource(R.string.ex_keep), onSize, onKeep)
            }
            is ExtraPay.Card.Added -> Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.ex_counts, Money.text(e.amount, cur)), style = jade(13f), color = c.ink2, modifier = Modifier.weight(1f))
                TextButton(onSize) { Text(stringResource(R.string.ex_change), style = jade(13f, FontWeight.SemiBold)) }
                TextButton(onUndo) { Text(stringResource(R.string.undo), style = jade(13f), color = c.ink3) }
            }
        }
    }
}

/** Whole units, 0...extra, with the new daily figure under the field. */
@Composable
private fun ExtraSheet(m: OverviewModel, e: ExtraPay.Card, onSave: (Double) -> Unit, onCancel: () -> Unit) {
    val c = Jade.colors
    val extra = when (e) { is ExtraPay.Card.Offer -> e.extra; is ExtraPay.Card.Added -> e.extra }
    var text by remember { mutableStateOf(if (e is ExtraPay.Card.Added) e.amount.toInt().toString() else "") }
    val amount = (text.filter(Char::isDigit).toIntOrNull() ?: 0).coerceIn(0, extra).toDouble()
    val perDay = (m.budget.viewBudget - m.budget.extra + amount - m.totals.spent) / max(m.days.left, 1)
    AlertDialog(onDismissRequest = onCancel,
        title = { Text(stringResource(R.string.ex_how, Money.text(extra.toDouble(), m.currency)), style = jade(16f, FontWeight.SemiBold)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), prefix = { Text(m.currency) }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                Text(stringResource(R.string.ex_daily, Money.text(max(0.0, perDay), m.currency)), style = jade(13f), color = c.ink2)
            }
        },
        confirmButton = { TextButton({ onSave(amount) }) { Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onCancel) { Text(stringResource(R.string.cancel)) } })
}

/** D5: cumulative spend over the average of the last completed cycles. Thick stops at today; dotted carries today's rate on; thin is normal. */
@Composable
private fun PaceCard(p: Pace.Card, m: OverviewModel) {
    val c = Jade.colors
    val tint = when (p.mood) { Pace.Mood.fast -> c.negative; Pace.Mood.slow -> c.positive; Pace.Mood.same -> c.accent }
    val copy = PaceCopy(p, m.days, m.currency)
    val days = m.days
    CardBox {
        Text(copy.title, style = jade(15f, FontWeight.Bold), color = c.ink)
        Text(copy.sub, style = jade(12f), color = c.ink3)
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            for ((l, v, col) in listOf(Triple(R.string.pace_this, p.now, tint), Triple(R.string.pace_usual, p.usual, c.ink2))) Column {
                Text(stringResource(l), style = jade(9.5f, FontWeight.SemiBold), color = c.ink3)
                Text(Money.text(v, m.currency), style = jade(23f, FontWeight.Bold, tabular = true), color = col)
            }
        }
        val usualLine = c.ink2.copy(alpha = 0.7f); val dot = c.surface
        Canvas(Modifier.fillMaxWidth().height(84.dp).drawOn()) {
            val last = max(days.total - 1, 1)
            fun pt(i: Int, v: Double) = Offset(size.width * i / last, (size.height * (80 - v / p.top * 76) / 84).toFloat())
            fun line(vals: List<Double>, col: Color, w: Float) { for (i in 1 until vals.size) drawLine(col, pt(i - 1, vals[i - 1]), pt(i, vals[i]), w, StrokeCap.Round) }
            line(p.curve, usualLine, 1.4.dp.toPx())
            // drawn from zero up: a net-negative cycle sits on the floor, not below the card
            val todayAt = pt(days.passed - 1, max(0.0, p.now))
            drawLine(tint.copy(alpha = 0.6f), todayAt, pt(days.total - 1, max(0.0, p.projected)), 1.4.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))
            line(p.actual.map { max(0.0, it) }, tint, 2.6.dp.toPx())
            drawCircle(dot, 4.5.dp.toPx(), todayAt); drawCircle(tint, 2.8.dp.toPx(), todayAt)
        }
        Row {
            Text(DayText.dm(days.start), style = jade(11f), color = c.ink3)
            Spacer(Modifier.weight(1f))
            Text(copy.projected, style = jade(11f, FontWeight.SemiBold), color = c.ink2)
            Spacer(Modifier.weight(1f))
            Text(DayText.dm(days.end), style = jade(11f), color = c.ink3)
        }
    }
}

@Composable
internal fun TxRow(t: Transaction, parts: Int, cur: String, today: CalendarDay, labels: (String) -> String, onClick: (() -> Unit)?) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(t.merchant, style = jade(15f), color = c.ink, maxLines = 1)
                if (t.treatOk == true) Text(stringResource(R.string.guilt_free), style = jade(10f, FontWeight.Bold), color = c.positive,
                    modifier = Modifier.background(c.positive.copy(alpha = 0.14f), CircleShape).padding(horizontal = 7.dp, vertical = 1.5.dp))
            }
            val what = if (parts > 1) stringResource(R.string.parts, parts) else labels(t.category)
            val tail = if (t.excluded == true) " · " + stringResource(if (t.settledBy != null) R.string.same_payment else R.string.not_counted) else ""
            Text("${DayText.short(t.date, today)} · $what$tail", style = jade(12f), color = c.ink3)
        }
        // money back is a negative row: shown as money in
        Text((if (t.amount < 0) "+" else "") + cur + Money.num(abs(t.amount), 2), style = jade(15f, tabular = true),
            color = if (t.excluded == true) c.ink3 else if (t.amount < 0) c.positive else c.ink)
    }
}

@Composable
private fun RecentCard(m: OverviewModel, today: CalendarDay, onCorrect: (Transaction) -> Unit, onSeeAll: () -> Unit) {
    val c = Jade.colors
    CardBox {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.recent), style = jade(15f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.see_all), style = jade(13f), color = c.accent, modifier = Modifier.clickable(onClick = onSeeAll))
        }
        if (m.recent.isEmpty()) Text(stringResource(R.string.recent_none), style = jade(12.5f), color = c.ink3)
        for (r in m.recent) TxRow(r.tx, r.parts, m.currency, today, { CategoryLabels.label(it) }, { onCorrect(r.tx) })
    }
}

/** D6: one insight, the most urgent thing worth knowing. `**x**` becomes bold and nothing else: a body may one day carry a model's words. */
@Composable
private fun InsightCard(i: Insight, onDismiss: (() -> Unit)? = null) {
    val c = Jade.colors
    val tint = if (i.isTreat) c.accent else when (i.level) { Insight.Level.bad -> c.negative; Insight.Level.warn -> c.warn; Insight.Level.info -> c.ink2; Insight.Level.good -> c.positive }
    val icon = when (i.level) { Insight.Level.bad, Insight.Level.warn -> Icons.Filled.Warning; Insight.Level.good -> Icons.Filled.CheckCircle; Insight.Level.info -> Icons.Outlined.Info }
    CardBox {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.size(32.dp).background(tint.copy(alpha = 0.14f), CircleShape), contentAlignment = Alignment.Center) { if (i.emoji != null) Text(i.emoji!!, fontSize = 18.sp) else Icon(icon, null, Modifier.size(17.dp), tint = tint) }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(i.title, style = jade(14.5f, FontWeight.SemiBold), color = c.ink)
                Text(buildAnnotatedString {
                    i.body.split("**").forEachIndexed { n, run -> if (n % 2 == 1) withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = c.ink)) { append(run) } else append(run) }
                }, style = jade(13f), color = c.ink2)
            }
            if (onDismiss != null) Text("✕", style = jade(14f), color = c.ink3, modifier = Modifier.clickable(onClickLabel = stringResource(R.string.close), onClick = onDismiss).padding(4.dp))
        }
    }
}

@Composable
internal fun SliceRow(s: History.Slice, total: Double, scale: Double, cur: String) {
    val c = Jade.colors
    Column(Modifier.padding(vertical = 2.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(s.label, style = jade(15f), color = c.ink, modifier = Modifier.weight(1f), maxLines = 1)
            val u = s.usual
            // A delta that rounds to €0 says nothing. Spending MORE is the negative direction.
            if (u != null && u > 0 && JSNumber.toFixed(abs(s.total - u), 0) != "0") {
                val d = s.total - u
                Text((if (d > 0) "+" else "−") + cur + Money.num(abs(d)), style = jade(12f, tabular = true), color = if (d > 0) c.negative else c.positive)
            }
            Text("$cur${Money.num(s.total)} · ${Money.num(s.total / max(total, 0.01) * 100)}%", style = jade(14f, tabular = true), color = c.ink2)
        }
        if (s.usual != null) {
            val col = categoryColor(s.key)
            Box(Modifier.fillMaxWidth().height(10.dp), contentAlignment = Alignment.CenterStart) {
                Box(Modifier.fillMaxWidth().height(6.dp).background(c.hairline, CircleShape))
                Box(Modifier.fillMaxWidth(min(1.0, s.total / max(scale, 0.01)).toFloat()).height(6.dp).background(col, CircleShape))
                Row(Modifier.fillMaxWidth()) {
                    val f = min(1.0, s.usual!! / max(scale, 0.01)).toFloat()
                    if (f > 0f) Spacer(Modifier.weight(f))
                    Box(Modifier.width(2.dp).fillMaxHeight().background(c.ink))
                    if (f < 1f) Spacer(Modifier.weight(1f - f))
                }
            }
        }
    }
}

@Composable
private fun SpendingCard(w: History.WhereItGoes, cur: String) {
    val c = Jade.colors
    CardBox {
        Text(stringResource(R.string.spending), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        val top = w.slices.firstOrNull()
        if (top != null && w.shareBase > 0) Text(stringResource(R.string.spending_top, top.label, (top.total / w.shareBase * 100).let { Math.round(it).toInt() }), style = jade(12.5f), color = c.ink2)
        if (w.slices.isEmpty()) Text(stringResource(R.string.spending_none), style = jade(12.5f), color = c.ink3)
        val scale = w.slices.maxOfOrNull { max(it.total, it.usual ?: 0.0) } ?: 1.0
        for (s in w.slices) SliceRow(s, w.shareBase, scale, cur)
    }
}

/** Money in this cycle, and the fixed costs the budget is net of. Both fold open. */
@Composable
private fun LedgerCard(m: OverviewModel) {
    val c = Jade.colors
    val cur = m.currency
    CardBox(Modifier.animateContentSize()) {
        Fold(stringResource(R.string.ledger_income), "+$cur${Money.num(m.totals.income, 2)}", c.positive) {
            if (m.incomeRows.isEmpty()) Item(stringResource(R.string.ledger_none), "")
            for (e in m.incomeRows) Item(e.date + (e.label?.let { " · $it" } ?: ""), "+$cur${Money.num(e.amount, 2)}")
        }
        Fold(stringResource(R.string.ledger_fixed), stringResource(R.string.per_month, cur + Money.num(m.budget.fixed, 2)), c.ink) {
            if (m.budget.fixedExpenses.isEmpty()) Item(stringResource(R.string.ledger_nofixed), "")
            for (f in m.budget.fixedExpenses) Item(f.label, cur + Money.num(f.amount, 2))
            Item(stringResource(R.string.ledger_goal), cur + Money.num(m.budget.investGoal, 2))
        }
    }
}

@Composable
private fun Fold(title: String, amount: String, tint: Color, content: @Composable () -> Unit) {
    val c = Jade.colors
    var open by rememberSaveable(title) { mutableStateOf(false) }
    val turn by androidx.compose.animation.core.animateFloatAsState(if (open) 180f else 0f, label = "fold")
    Row(Modifier.fillMaxWidth().bounceClick(to = 0.99f) { open = !open }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = jade(15f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
        Text(amount, style = jade(15f, FontWeight.SemiBold, tabular = true), color = tint)
        Icon(androidx.compose.material.icons.Icons.Filled.KeyboardArrowDown, null, Modifier.padding(start = 6.dp).size(20.dp).graphicsLayer { rotationZ = turn }, tint = c.ink3)
    }
    androidx.compose.animation.AnimatedVisibility(open) { Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { content() } }
}

@Composable
private fun Item(l: String, r: String) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth()) {
        Text(l, style = jade(13f), color = c.ink2, modifier = Modifier.weight(1f))
        Text(r, style = jade(13f, tabular = true), color = c.ink2)
    }
}
