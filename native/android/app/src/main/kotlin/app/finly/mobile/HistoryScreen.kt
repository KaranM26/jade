package app.finly.mobile

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import jade.core.CalendarDay
import jade.core.Categories
import jade.core.CategoryLabels
import jade.core.Corrections
import jade.core.DayText
import jade.core.History
import jade.core.HistoryCharts
import jade.core.JadeDB
import jade.core.Money
import jade.core.PurchaseRow
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.shadow
import androidx.compose.material.icons.filled.Search
import jade.core.Purchases
import jade.core.Transaction
import jade.core.loadOrder
import jade.core.merchantSnapshot
import jade.core.restoring
import jade.core.settingMerchantCategory
import kotlin.math.max
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private class HistoryData(val summary: History.Summary, val where: History.WhereItGoes?, val rows: List<PurchaseRow>)

/** One cycle at a time: its total, where it went against what is usual, and every transaction. Search filters this list in place, on the phone. */
@Composable
fun HistoryScreen(app: JadeApp, db: JadeDB) {
    val c = Jade.colors
    val today = remember(db) { CalendarDay.today() }
    val cur = Money.symbol(db.profile?.currency)
    var offset by rememberSaveable { mutableStateOf(0) }
    var query by rememberSaveable { mutableStateOf("") }
    var correcting by remember { mutableStateOf<Transaction?>(null) }
    var finding by rememberSaveable { mutableStateOf(false) }
    val context = androidx.compose.ui.platform.LocalContext.current
    var cards by remember { mutableStateOf(loadCards(context, "history", jade.core.CardLayout.history)) }
    var editingCards by remember { mutableStateOf(false) }
    var drill by remember { mutableStateOf<History.Slice?>(null) }
    if (finding) { FindEditScreen(app, db) { finding = false }; return }
    val data by produceState<HistoryData?>(null, db, offset) {
        value = withContext(Dispatchers.Default) {
            History.summary(db, offset, today)?.let { HistoryData(it, History.whereItGoes(db, offset, today), Purchases.collapse(History.transactions(db, offset, today))) }
        }
    }
    val found by produceState<List<PurchaseRow>>(emptyList(), db, query) {
        value = withContext(Dispatchers.Default) {
            val q = query.trim().lowercase()
            if (q.isEmpty()) emptyList() else Purchases.collapse(loadOrder(db.transactions).filter { t ->
                t.merchant.lowercase().contains(q) || CategoryLabels.label(t.category, db.customCategories).lowercase().contains(q)
            }).take(300)
        }
    }
    fun label(k: String) = CategoryLabels.label(k, db.customCategories)
    LazyColumn(Modifier.fillMaxWidth().padding(horizontal = 16.dp), contentPadding = tabBottom(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item {
            Column(Modifier.padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                PageTitle(stringResource(R.string.tab_history), top = false, trailing = {
                    Box(Modifier.shadow(6.dp, RoundedCornerShape(24.dp)).background(c.surface, RoundedCornerShape(24.dp)).bounceClick(to = 0.95f) { finding = true }.padding(horizontal = 16.dp, vertical = 11.dp)) { Text(stringResource(R.string.fe_title), style = jade(15f, FontWeight.Medium), color = c.accent) }
                })
                androidx.compose.foundation.text.BasicTextField(query, { query = it }, Modifier.fillMaxWidth().height(50.dp).background(c.ink.copy(alpha = 0.07f), RoundedCornerShape(25.dp)).padding(horizontal = 16.dp), singleLine = true, textStyle = jade(16.5f).copy(color = c.ink), cursorBrush = androidx.compose.ui.graphics.SolidColor(c.accent), decorationBox = { inner ->
                    Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        androidx.compose.material3.Icon(androidx.compose.material.icons.Icons.Filled.Search, null, tint = c.ink2)
                        Box { if (query.isEmpty()) Text(stringResource(R.string.hist_search), style = jade(16.5f), color = c.ink3); inner() }
                    }
                })
                LocalPageTop.current()
            }
        }
        if (query.isNotBlank()) {
            if (found.isEmpty()) item { Text(stringResource(R.string.hist_nothing), style = jade(14f), color = c.ink3) }
            items(found, key = { it.tx.id }) { r -> TxRow(r.tx, r.parts, cur, today, ::label, { correcting = r.tx }) }
        } else {
            val d = data
            if (d == null) { if (db.profile == null) item { Text(stringResource(R.string.no_budget), color = c.ink3) } }
            else {
                for (k in cards.visible) when (k) {
                    "cycle" -> {
                item {
                    Row(Modifier.horizontalScroll(androidx.compose.foundation.rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        for (o in 0 until History.CYCLES_SHOWN) {
                            val b = jade.core.CycleBounds.offset(o, db.cycleRule, today)
                            FilterChip(offset == o, { offset = o }, { Text(if (o == 0) stringResource(R.string.hist_current) else DayText.dm(b.start), style = jade(12f), maxLines = 1) })
                        }
                    }
                }
                item {
                    CardBox {
                        Text(DayText.range(d.summary.bounds.start, d.summary.bounds.end), style = jade(12.5f, FontWeight.Medium), color = c.ink3)
                        Text(stringResource(R.string.hist_spent_of, Money.text(d.summary.spent, cur), Money.text(d.summary.budget, cur)), style = jade(20f, FontWeight.Bold, tabular = true), color = c.ink)
                    }
                }
                    }
                    "whereItGoes" -> {
                d.where?.let { w ->
                    item {
                        CardBox {
                            Text(stringResource(R.string.spending), style = jade(15f, FontWeight.SemiBold), color = c.ink)
                            when (val n = w.note) {
                                is History.Note.More -> Text(stringResource(R.string.note_more, cur + Money.num(n.amount), n.category), style = jade(12.5f), color = c.ink2)
                                is History.Note.Less -> Text(stringResource(R.string.note_less, cur + Money.num(n.amount), n.category), style = jade(12.5f), color = c.ink2)
                                History.Note.Steady -> Text(stringResource(R.string.note_steady), style = jade(12.5f), color = c.ink2)
                                null -> {}
                            }
                            val scale = w.slices.maxOfOrNull { max(it.total, it.usual ?: 0.0) } ?: 1.0
                            if (w.slices.isNotEmpty()) WhereItGoesDonut(w.slices, w.shareBase, cur) { drill = it }
                            for (s in w.slices) Box(Modifier.clickable { drill = s }) { SliceRow(s, w.shareBase, scale, cur) }
                            if (w.slices.isNotEmpty()) Text(stringResource(R.string.hd_tap), style = jade(12.5f), color = c.ink3)
                        }
                    }
                }
                    }
                    "overTime" -> item { SpendingOverTime(db, today, cur) }
                    "incomeVsSpending" -> item { IncomeVsSpending(db, today, cur) }
                    "compare" -> item { CompareCard(db, today, cur) }
                    "byMerchant" -> item { ByMerchant(db, today, cur) }
                    "transactions" -> {
                        item { Text(stringResource(R.string.hist_tx), style = jade(15f, FontWeight.SemiBold), color = c.ink) }
                        items(d.rows, key = { it.tx.id }) { r -> TxRow(r.tx, r.parts, cur, today, ::label, { correcting = r.tx }) }
                    }
                }
                item { TextButton({ editingCards = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.cards_screen), style = jade(13f, FontWeight.Medium), color = c.ink3) } }
            }
        }
        item { androidx.compose.foundation.layout.Spacer(Modifier.padding(bottom = 12.dp)) }
    }
    correcting?.let { t -> val r = t.receiptId; if (r != null) PurchaseSheet(app, r, today) { correcting = null } else CategorySheet(app, db, t) { correcting = null } }
    drill?.let { s -> DrillDialog(s, HistoryCharts.drill(s, db, offset, today), data?.summary?.bounds?.let { DayText.range(it.start, it.end) } ?: "", cur, today) { drill = null } }
    if (editingCards) CardsEditor(cards, emptySet(), stringResource(R.string.cards_history), stringResource(R.string.cards_history_foot), { cards = it; saveCards(context, "history", it); if (!it.isOn("cycle")) offset = 0 }) { editingCards = false }
}

/** Flow 04: choosing a category moves every row from that merchant and teaches the next import. The screen says so, and offers Undo. */
@Composable
fun CategorySheet(app: JadeApp, db: JadeDB, t: Transaction, onClose: () -> Unit) {
    val c = Jade.colors
    val key = Corrections.key(t.merchant)
    var undo by remember { mutableStateOf<Pair<Corrections.Snapshot, String>?>(null) }
    val keys = remember(db) { Categories.builtIn + db.customCategories.map { it.key } }
    AlertDialog(onDismissRequest = onClose,
        title = { Text(stringResource(R.string.cat_title, t.merchant), style = jade(16f, FontWeight.SemiBold)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                val u = undo
                if (u != null) {
                    Text(stringResource(R.string.cat_moved, t.merchant, u.second), style = jade(14f), color = c.ink)
                    TextButton({ app.commit(app.db!!.restoring(u.first)); undo = null }) { Text(stringResource(R.string.undo)) }
                } else {
                    Text(stringResource(R.string.cat_note, t.merchant), style = jade(12.5f), color = c.ink3, modifier = Modifier.padding(bottom = 6.dp))
                    LazyColumn(Modifier.fillMaxWidth().padding(end = 4.dp)) {
                        items(keys) { k ->
                            val name = CategoryLabels.label(k, db.customCategories)
                            Row(Modifier.fillMaxWidth().clickable {
                                val snap = db.merchantSnapshot(key, t.merchant)
                                app.commit(db.settingMerchantCategory(key, k)); app.contribute(listOf(key to k))
                                undo = snap to name
                            }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text(name, style = jade(15f, if (k == t.category) FontWeight.Bold else FontWeight.Normal), color = if (k == t.category) c.accent else c.ink)
                            }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.cancel).takeIf { undo == null } ?: stringResource(R.string.save)) } })
}
