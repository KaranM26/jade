package app.finly.mobile

import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.width

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import jade.core.CalendarDay
import jade.core.CategoryLabels
import jade.core.DayText
import jade.core.History
import jade.core.HistoryCharts
import jade.core.JadeDB
import jade.core.MerchantSpend
import jade.core.Money
import jade.core.Transaction
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max

/** The bars tap through to what they hold. Chart text stays outside the Canvas so it scales with the phone's font size. */
@Composable
fun SpendingOverTime(db: JadeDB, today: CalendarDay, cur: String) {
    val c = Jade.colors
    var range by remember { mutableStateOf(HistoryCharts.Range.month) }
    var pick by remember { mutableStateOf<HistoryCharts.Bucket?>(null) }
    val s = remember(db, range) { HistoryCharts.spending(range, db.transactions, today) }
    CardBox {
        Text(stringResource(R.string.ch_over), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for ((r, l) in listOf(HistoryCharts.Range.week to stringResource(R.string.ch_week), HistoryCharts.Range.month to stringResource(R.string.ch_month), HistoryCharts.Range.sixMonths to "6M", HistoryCharts.Range.year to stringResource(R.string.ch_year)))
                FilterChip(range == r, { range = r }, { Text(l, style = jade(12f)) })
        }
        Text(Money.text(s.total.toDouble(), cur), style = jade(26f, FontWeight.Bold, tabular = true), color = c.ink)
        Text(stringResource(if (range.byMonth) R.string.ch_avg_month else R.string.ch_avg_day, cur + Money.num(s.average)), style = jade(12.5f), color = c.ink2)
        val bar = c.accent; val top = max(s.buckets.maxOfOrNull { it.total } ?: 1, 1)
        Canvas(Modifier.fillMaxWidth().height(110.dp).pointerInput(s) {
            detectTapGestures { p -> s.buckets.getOrNull((p.x / size.width * s.buckets.size).toInt().coerceIn(0, s.buckets.size - 1))?.let { pick = it } }
        }) {
            val w = size.width / s.buckets.size; val gap = w * 0.22f
            s.buckets.forEachIndexed { i, b ->
                val h = max(0, b.total).toFloat() / top * size.height   // a net-refund day sits on the floor
                drawRoundRect(bar, Offset(i * w + gap / 2, size.height - h), Size(w - gap, max(h, 2f)), CornerRadius(3.dp.toPx()))
            }
        }
        if (s.buckets.size > 12) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text(s.buckets.first().short, style = jade(10f), color = c.ink3); Text(s.buckets.last().short, style = jade(10f), color = c.ink3) }
        else Row { for (b in s.buckets) Text(b.short, style = jade(10f), color = c.ink3, modifier = Modifier.weight(1f), maxLines = 1) }
        Text(stringResource(R.string.ch_tap), style = jade(11.5f), color = c.ink3)
    }
    pick?.let { b -> PeriodDialog(b.label, HistoryCharts.period(b, db.transactions, db.incomes), cur, today) { pick = null } }
}

@Composable
private fun Key(col: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(Modifier.size(9.dp).background(col, CircleShape)); Text(label, style = jade(11.5f), color = Jade.colors.ink2)
    }
}

@Composable
fun IncomeVsSpending(db: JadeDB, today: CalendarDay, cur: String) {
    val c = Jade.colors
    val label = stringResource(R.string.ch_current)
    val cy = remember(db) { HistoryCharts.cycles(db, today, label) } ?: return
    CardBox {
        Text(stringResource(R.string.ch_ivs), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        if (cy.doneCount > 0) {
            val amt = cur + Money.num(abs(cy.keptTotal))
            Text(if (cy.keptTotal >= 0) stringResource(R.string.ch_kept, amt, cy.doneCount) else stringResource(R.string.ch_short, amt, cy.doneCount), style = jade(13f, FontWeight.SemiBold), color = if (cy.kept) c.positive else c.negative)
        }
        // a value axis at the right, as iOS: round steps (1, 2 or 5 of a power of ten), the top one at or above the tallest bar
        val most = max(cy.columns.maxOf { max(it.income, it.outflow) }, 1)
        val step = niceStep(most / 3.0); val ticks = kotlin.math.ceil(most / step).toInt().coerceAtLeast(1); val top = step * ticks
        val inC = c.positive.copy(alpha = 0.68f); val outC = c.ink3.copy(alpha = 0.68f); val grid = c.hairline
        Row {
        Canvas(Modifier.weight(1f).height(180.dp).drawOn()) {
            for (g in 0..ticks) { val y = size.height * g / ticks; drawLine(grid, Offset(0f, y), Offset(size.width, y), 1.dp.toPx()) }
            val w = size.width / cy.columns.size
            cy.columns.forEachIndexed { i, k ->
                val bw = w * 0.26f; val x = i * w + w * 0.2f
                val a = k.income.toFloat() / top.toFloat() * size.height; val b = max(0, k.outflow).toFloat() / top.toFloat() * size.height
                drawRoundRect(inC, Offset(x, size.height - a), Size(bw, max(a, 2f)), CornerRadius(3.dp.toPx()))
                drawRoundRect(outC, Offset(x + bw + 5.dp.toPx(), size.height - b), Size(bw, max(b, 2f)), CornerRadius(3.dp.toPx()))
            }
        }
        androidx.compose.foundation.layout.BoxWithConstraints(Modifier.width(54.dp).height(180.dp)) {
            for (g in 0..ticks) Text(cur + Money.num(top - step * g), Modifier.padding(start = 6.dp).offset(y = maxHeight * g / ticks - 7.dp), style = jade(10.5f, tabular = true), color = c.ink3, maxLines = 1)
        }
        }
        Row(Modifier.padding(end = 54.dp)) { for (k in cy.columns) Text(k.label, style = jade(10.5f), color = c.ink3, modifier = Modifier.weight(1f), maxLines = 1, textAlign = androidx.compose.ui.text.style.TextAlign.Center) }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { Key(inC, stringResource(R.string.ch_income)); Key(outC, stringResource(R.string.ch_spending)) }
        Text(stringResource(R.string.ch_ivs_foot), style = jade(11.5f), color = c.ink3)
    }
}

@Composable
fun CompareCard(db: JadeDB, today: CalendarDay, cur: String) {
    val c = Jade.colors
    val label = stringResource(R.string.ch_current)
    val cy = remember(db) { HistoryCharts.cycles(db, today, label) } ?: return
    val k = cy.comparison
    if (k.keys.isEmpty()) return
    var shown by remember(db) { mutableStateOf(k.keys.take(3).toSet()) }
    val cols = k.keys.associateWith { categoryColor(it) }
    CardBox {
        Text(stringResource(R.string.ch_compare), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        when (val v = k.verdict) {
            is HistoryCharts.Verdict.Steady -> Text(stringResource(R.string.ch_steady, v.c), style = jade(12.5f), color = c.ink2)
            is HistoryCharts.Verdict.Rose -> Text(stringResource(R.string.ch_rose, v.c, cur + Money.num(v.a)), style = jade(12.5f), color = c.ink2)
            is HistoryCharts.Verdict.Fell -> Text(stringResource(R.string.ch_fell, v.c, cur + Money.num(v.a)), style = jade(12.5f), color = c.ink2)
            null -> {}
        }
        val top = max(k.series.filterKeys { it in shown }.values.flatten().maxOrNull() ?: 1, 1)
        Canvas(Modifier.fillMaxWidth().height(110.dp)) {
            for (key in shown) {
                val pts = k.series[key] ?: continue
                val col = cols.getValue(key)
                fun at(i: Int) = Offset(size.width * (i + 0.5f) / pts.size, size.height * (1 - max(0, pts[i]).toFloat() / top) * 0.94f + size.height * 0.03f)
                for (i in 1 until pts.size) drawLine(col, at(i - 1), at(i), 2.dp.toPx())
                for (i in pts.indices) drawCircle(col, 3.dp.toPx(), at(i))
            }
        }
        Row { for (x in cy.columns) Text(x.label, style = jade(10.5f), color = c.ink3, modifier = Modifier.weight(1f), maxLines = 1) }
        for (key in k.keys) Row(Modifier.fillMaxWidth().clickable { shown = if (key in shown) (if (shown.size > 1) shown - key else shown) else shown + key }.padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(10.dp).background(if (key in shown) cols.getValue(key) else c.hairline, CircleShape))
            Text(CategoryLabels.label(key, db.customCategories), style = jade(13f), color = if (key in shown) c.ink else c.ink3, modifier = Modifier.weight(1f))
            Text(cur + (k.series[key]?.last() ?: 0), style = jade(13f, tabular = true), color = c.ink2)
        }
    }
}

/** Calendar months, shops biggest first (top 8, Show all); a shop opens its rows. Counts what the chart counts, so groups add up to the month. */
@Composable
fun ByMerchant(db: JadeDB, today: CalendarDay, cur: String) {
    val c = Jade.colors
    val months = remember(db) { MerchantSpend.months(db.transactions, db.incomes, today) }
    var i by remember(db) { mutableStateOf(0) }
    var showIncome by remember { mutableStateOf(false) }
    var all by remember { mutableStateOf(false) }
    var pick by remember { mutableStateOf<MerchantSpend.Group?>(null) }
    val m = months[i.coerceIn(0, months.size - 1)]
    val p = remember(db, m) { HistoryCharts.period(m, db.transactions, db.incomes) }
    val gs = remember(p) { MerchantSpend.groups(p) }
    val rows = if (showIncome) MerchantSpend.income(gs) else MerchantSpend.spending(gs)
    CardBox {
        Text(stringResource(R.string.ch_merchant), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextButton({ i += 1 }, enabled = i < months.size - 1) { Text("‹") }
            Text(m.label, style = jade(14f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
            TextButton({ i -= 1 }, enabled = i > 0) { Text("›") }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            FilterChip(!showIncome, { showIncome = false }, { Text(stringResource(R.string.ch_spent, cur + Money.num(p.spent)), style = jade(12f)) })
            FilterChip(showIncome, { showIncome = true }, { Text(stringResource(R.string.ch_received, cur + Money.num(p.received)), style = jade(12f)) })
        }
        if (rows.isEmpty()) Text(stringResource(R.string.ch_nothing), style = jade(13f), color = c.ink3)
        for (g in if (all) rows else rows.take(8)) {
            val v = if (showIncome) g.received else g.spent
            Row(Modifier.fillMaxWidth().clickable { pick = g }.padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(g.label, style = jade(14.5f), color = c.ink, modifier = Modifier.weight(1f), maxLines = 1)
                Text("${g.count}×", style = jade(12f, tabular = true), color = c.ink3)
                Text((if (v < 0 || showIncome) "+" else "") + cur + Money.num(abs(v), 2), style = jade(14f, tabular = true), color = if (v < 0 || showIncome) c.positive else c.ink)
            }
        }
        if (!all && rows.size > 8) TextButton({ all = true }) { Text(stringResource(R.string.ch_all)) }
        Text(stringResource(R.string.ch_merchant_foot), style = jade(11.5f), color = c.ink3)
    }
    pick?.let { g -> PeriodDialog("${g.label} · ${m.label}", MerchantSpend.rows(g.key, p), cur, today) { pick = null } }
}

/** The Where it goes ring. A tap on a slice opens its rows. */
@Composable
internal fun WhereItGoesDonut(slices: List<History.Slice>, total: Double, cur: String, onPick: (History.Slice) -> Unit) {
    val c = Jade.colors
    val sum = slices.sumOf { it.total }.takeIf { it > 0 } ?: 1.0
    val desc = stringResource(R.string.spending) + ": " + slices.joinToString(", ") { it.label + " " + cur + Money.num(it.total) }
    Box(Modifier.fillMaxWidth().height(190.dp).padding(vertical = 6.dp).semantics { contentDescription = desc }, contentAlignment = Alignment.Center) {
        val colors = slices.map { categoryColor(it.key) }
        Canvas(Modifier.size(178.dp).pointerInput(slices) {
            detectTapGestures { p ->
                val dx = p.x - size.width / 2f; val dy = p.y - size.height / 2f
                val r = hypot(dx, dy); val outer = size.width / 2f
                if (r > outer || r < outer * 0.62f) return@detectTapGestures
                val turn = ((Math.toDegrees(atan2(dy, dx).toDouble()) + 90 + 360) % 360) / 360 * sum
                var run = 0.0
                for (s in slices) { run += s.total; if (turn <= run) { onPick(s); break } }
            }
        }) {
            val w = size.width * 0.19f
            var start = -90f
            val gap = if (slices.size > 1) 1.5f else 0f
            slices.forEachIndexed { i, s ->
                val sweep = (s.total / sum * 360).toFloat()
                drawArc(colors[i], start + gap / 2, (sweep - gap).coerceAtLeast(0.5f), false, topLeft = Offset(w / 2, w / 2), size = Size(size.width - w, size.height - w), style = Stroke(w))
                start += sweep
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(cur + Money.num(total), style = jade(22f, FontWeight.Bold, tabular = true), color = c.ink)
            Text(stringResource(R.string.hd_spent), style = jade(12f), color = c.ink3)
        }
    }
}

/** One slice's transactions in that cycle, newest first. */
@Composable
internal fun DrillDialog(slice: History.Slice, rows: List<Transaction>, period: String, cur: String, today: CalendarDay, onClose: () -> Unit) {
    val c = Jade.colors
    AlertDialog(onDismissRequest = onClose, title = { Text(slice.label, style = jade(16f, FontWeight.SemiBold)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.hd_total, period, cur, Money.num(rows.sumOf { it.amount }, 2)), style = jade(13f, FontWeight.SemiBold), color = c.ink)
                if (rows.isEmpty()) Text(stringResource(R.string.hd_none), style = jade(13f), color = c.ink3)
                LazyColumn(Modifier.heightIn(max = 340.dp)) {
                    items(rows, key = { it.id }) { t -> Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
                        Text(t.merchant + " · " + DayText.short(t.date, today), style = jade(13f), color = c.ink2, modifier = Modifier.weight(1f))
                        Text(cur + Money.num(t.amount, 2), style = jade(13f, tabular = true), color = c.ink)
                    } }
                }
            }
        },
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.close)) } })
}

@Composable
private fun PeriodDialog(title: String, p: HistoryCharts.Period, cur: String, today: CalendarDay, onClose: () -> Unit) {
    val c = Jade.colors
    AlertDialog(onDismissRequest = onClose, title = { Text(title, style = jade(16f, FontWeight.SemiBold)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Text(stringResource(R.string.ch_spent, cur + Money.num(p.spent)), style = jade(13f, FontWeight.SemiBold), color = c.ink)
                    Text(stringResource(R.string.ch_received, cur + Money.num(p.received)), style = jade(13f, FontWeight.SemiBold), color = c.positive)
                }
                if (p.expenses.isEmpty() && p.incomes.isEmpty()) Text(stringResource(R.string.ch_nothing), style = jade(13f), color = c.ink3)
                LazyColumn(Modifier.heightIn(max = 340.dp)) {
                    items(p.incomes, key = { it.id }) { e -> Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) { Text((e.label ?: "") + " · " + DayText.short(e.date, today), style = jade(13f), color = c.ink2, modifier = Modifier.weight(1f), maxLines = 1); Text("+$cur${Money.num(e.amount, 2)}", style = jade(13f, tabular = true), color = c.positive) } }
                    items(p.expenses, key = { it.id }) { t -> Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) { Text(t.merchant + " · " + DayText.short(t.date, today), style = jade(13f), color = c.ink2, modifier = Modifier.weight(1f), maxLines = 1); Text((if (t.amount < 0) "+" else "") + cur + Money.num(abs(t.amount), 2), style = jade(13f, tabular = true), color = if (t.amount < 0) c.positive else c.ink) } }
                }
            }
        },
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.close)) } })
}

/** 1, 2 or 5 times a power of ten, the smallest at or above `raw`. */
internal fun niceStep(raw: Double): Double {
    if (raw <= 0) return 1.0
    val p = Math.pow(10.0, kotlin.math.floor(kotlin.math.log10(raw)))
    return listOf(1.0, 2.0, 5.0, 10.0).first { it * p >= raw } * p
}
