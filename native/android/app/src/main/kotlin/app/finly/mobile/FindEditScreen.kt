package app.finly.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import jade.core.CalendarDay
import jade.core.CategoryLabels
import jade.core.Corrections
import jade.core.CreditKind
import jade.core.DayText
import jade.core.JadeDB
import jade.core.Money
import jade.core.Purchases
import jade.core.addingDebt
import jade.core.debtLinkPreview
import jade.core.debts
import jade.core.linkingSenders
import jade.core.settingCategory
import jade.core.settingCreditKind
import jade.core.settingExcluded
import jade.core.settingMerchantCategory
import jade.core.togglingMerchantExcluded

/** `category` null: an income row. `credit`: what a row of money IN is. `parts` > 1: one purchase split over that many categories. */
private data class Item(val id: String, val name: String, val date: String, val amount: Double, val category: String?, val excluded: Boolean, val credit: CreditKind?, val parts: Int)

/** C4: every row, searchable, many at once. Setting a category remembers it for the merchant. shortcut: "Sort the rest automatically" arrives with AI categorising. */
@Composable
fun FindEditScreen(app: JadeApp, db: JadeDB, onClose: () -> Unit) {
    val c = Jade.colors
    val ctx = LocalContext.current
    val today = remember { CalendarDay.today() }
    val cur = Money.symbol(db.profile?.currency)
    var query by remember { mutableStateOf("") }
    var picked by remember { mutableStateOf(setOf<String>()) }
    var merchants by remember { mutableStateOf(false) }
    var banner by remember { mutableStateOf<String?>(null) }
    var converting by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    var debtKeys by remember { mutableStateOf<Set<String>?>(null) }
    BackHandler { if (merchants) merchants = false else onClose() }
    fun label(k: String) = CategoryLabels.label(k, db.customCategories)
    val items = remember(db) {
        (Purchases.collapse(db.transactions).map { r -> val t = r.tx
            Item(t.id, t.merchant, t.date, kotlin.math.abs(t.amount), t.category, t.excluded == true, if (t.amount < 0) (t.kind?.let { k -> CreditKind.entries.firstOrNull { it.name == k } } ?: CreditKind.refund) else null, r.parts)
        } + db.incomes.map { e ->
            Item(e.id, e.label ?: ctx.getString(R.string.kind_income), e.date, kotlin.math.abs(e.amount), null, e.excluded == true, e.kind?.let { k -> CreditKind.entries.firstOrNull { it.name == k } } ?: CreditKind.income, 1)
        }).sortedByDescending { it.date }
    }
    val q = query.trim().lowercase()
    val shown = items.filter { q.isEmpty() || it.name.lowercase().contains(q) || (it.category?.let { k -> label(k).lowercase().contains(q) } ?: false) }.take(500)
    val expenses = picked.filter { id -> items.any { it.id == id && it.category != null } }.toSet()
    val credits = picked.filter { id -> items.any { it.id == id && it.credit != null } }.toSet()
    Column(Modifier.fillMaxSize().background(c.bg)) {
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(if (merchants) R.string.ch_merchant else R.string.fe_title), Modifier.weight(1f), style = jade(22f, FontWeight.Bold), color = c.ink)
            if (!merchants) TextButton({ merchants = true }) { Text(stringResource(R.string.ch_merchant)) }
            TextButton({ if (merchants) merchants = false else onClose() }) { Text(stringResource(R.string.done)) }
        }
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp), singleLine = true, label = { Text(stringResource(R.string.fe_search)) })
        // C3 by hand: what has no category at all
        if (!merchants && !app.isDemo) { val open = jade.core.Categorize.pending(db, billChecks = false).size
            var sorting by remember { mutableStateOf(false) }
            TextButton({ sorting = true; scope.launch { app.autoCategorize(byHand = true); sorting = false } }, Modifier.padding(horizontal = 8.dp), enabled = open > 0 && !sorting) {
                Text(stringResource(if (sorting) R.string.so_sorting else if (open == 0) R.string.so_done else R.string.so_sort), style = jade(14f, FontWeight.SemiBold))
            } }
        // A7: launch already converts; this is the retry, shown only while some row is still in another currency
        if (jade.core.FXConvert.hasForeign(db) && !app.isDemo) Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
            TextButton({ converting = true; scope.launch { val n = app.convertForeign(); banner = jade.core.FXConvert.toast(n, db.profile?.currency); converting = false } }, enabled = !converting) {
                Text(stringResource(if (converting) R.string.fx_converting else R.string.fx_fix), style = jade(15f, FontWeight.SemiBold))
            }
            Text(stringResource(R.string.fx_note), style = jade(12.5f), color = c.ink3)
        }
        banner?.let { Text(it, Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp).background(c.accent.copy(alpha = 0.12f)).padding(8.dp), style = jade(13f), color = c.ink) }
        if (merchants) { MerchantList(app, db, q, cur, ::label); return@Column }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(if (picked.isEmpty()) stringResource(R.string.fe_shown, shown.size) else stringResource(R.string.fe_selected, picked.size, shown.size), Modifier.weight(1f), style = jade(12.5f), color = c.ink3)
            // `manageSelectAll`: every row the search is showing, or none
            val all = shown.isNotEmpty() && shown.all { it.id in picked }
            TextButton({ picked = if (all) emptySet() else shown.map { it.id }.toSet() }, enabled = shown.isNotEmpty()) { Text(stringResource(if (all) R.string.fe_none else R.string.fe_all), style = jade(13f, FontWeight.SemiBold)) }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth()) {
            items(shown, key = { it.id }) { it2 ->
                val on = it2.id in picked
                Row(Modifier.fillMaxWidth().clickable { picked = if (on) picked - it2.id else picked + it2.id }.padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(on, { picked = if (on) picked - it2.id else picked + it2.id })
                    Column(Modifier.weight(1f)) {
                        Text(it2.name, style = jade(15f), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        val k = it2.credit
                        val d = when { it2.parts > 1 -> stringResource(R.string.fe_parts, it2.parts)
                            k == null -> label(it2.category ?: "other")
                            k.isMoneyBack -> stringResource(kindLabel(k)) + " · " + label(it2.category ?: "other")
                            else -> stringResource(kindLabel(k)) }
                        Text(DayText.short(it2.date, today) + " · " + d + if (it2.excluded) " · " + stringResource(R.string.fe_not_counted) else "", style = jade(12f), color = c.ink3, maxLines = 1)
                    }
                    Text((if (it2.credit != null) "+" else "−") + cur + Money.num(it2.amount, 2), style = jade(15f, tabular = true), color = if (it2.excluded) c.ink3 else if (it2.credit != null) c.positive else c.ink)
                }
            }
        }
        HorizontalDivider(color = c.hairline)
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Menu(stringResource(R.string.fe_set_cat), expenses.isNotEmpty()) { close ->
                for (k in db.categoryKeys) DropdownMenuItem({ Text(label(k)) }, {
                    close(); val shops = db.transactions.filter { it.id in expenses && it.amount > 0 && it.receiptId == null }.map { jade.core.Corrections.key(it.merchant) to k }.distinct(); app.commit(db.settingCategory(expenses, k)); app.contribute(shops); picked = emptySet()
                    banner = ctx.resources.getQuantityString(R.plurals.fe_set_done, expenses.size, expenses.size, label(k))
                })
            }
            Menu(stringResource(R.string.fe_money_in), credits.isNotEmpty()) { close ->
                for (k in CreditKind.entries) DropdownMenuItem({ Text(stringResource(kindLabel(k))) }, {
                    close(); app.commit(db.settingCreditKind(credits, k, remember = true)); picked = emptySet()
                    banner = ctx.getString(if (k.isExcluded) R.string.fe_filed_out else R.string.fe_filed, credits.size, ctx.getString(kindLabel(k)).lowercase(), ctx.getString(R.string.app_name))
                })
            }
            Box(Modifier.weight(1f))
            Menu(stringResource(R.string.fe_more), picked.isNotEmpty()) { close ->
                for (on in listOf(true, false)) DropdownMenuItem({ Text(stringResource(if (on) R.string.fe_dont_count else R.string.fe_count_again)) }, {
                    close(); val (d, skipped) = db.settingExcluded(picked, on); app.commit(d)
                    val n = picked.size - skipped
                    banner = ctx.getString(if (on) R.string.fe_not_counting else R.string.fe_counting, n) + if (skipped > 0) " " + ctx.getString(R.string.fe_skipped, skipped) else ""
                    picked = emptySet()
                })
                DropdownMenuItem({ Text(stringResource(R.string.fe_send_debt)) }, { close(); debtKeys = items.filter { it.id in picked }.map { Corrections.key(it.name) }.toSet(); picked = emptySet() })
            }
        }
    }
    debtKeys?.let { keys -> SendToDebt(db, keys, cur, { debtKeys = null }) { d, name, n ->
        app.commit(d); debtKeys = null
        banner = ctx.resources.getQuantityString(R.plurals.fe_linked, n, name, n)
    } }
}

@Composable
private fun Menu(title: String, enabled: Boolean, items: @Composable (close: () -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton({ open = true }, enabled = enabled) { Text(title, style = jade(14f, FontWeight.SemiBold)) }
        DropdownMenu(open, { open = false }) { items { open = false } }
    }
}

/** C4: every merchant at once, the unplaced first, then the busiest. One choice per merchant, remembered for future imports. */
@Composable
private fun MerchantList(app: JadeApp, db: JadeDB, q: String, cur: String, label: (String) -> String) {
    val c = Jade.colors
    val all = remember(db) { Corrections.merchants(db.transactions) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        items(all.filter { q.isEmpty() || it.label.lowercase().contains(q) || label(it.category).lowercase().contains(q) }, key = { it.key }) { m ->
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(m.label, style = jade(15f, FontWeight.SemiBold), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("${m.count}× · $cur${Money.num(m.total)}" + if (m.excluded) " · " + stringResource(R.string.fe_not_counted) else "", style = jade(12.5f, tabular = true), color = c.ink3)
                }
                if (m.excluded) TextButton({ app.commit(db.togglingMerchantExcluded(m.key)) }) { Text(stringResource(R.string.fe_count_it)) }
                else Menu(label(m.category), true) { close ->
                    for (k in db.categoryKeys) DropdownMenuItem({ Text(label(k), style = jade(15f, if (k == m.category) FontWeight.Bold else FontWeight.Normal)) }, { close(); app.commit(db.settingMerchantCategory(m.key, k)); app.contribute(listOf(m.key to k)) })
                    HorizontalDivider()
                    DropdownMenuItem({ Text(stringResource(R.string.fe_dont_count_these)) }, { close(); app.commit(db.togglingMerchantExcluded(m.key)) })
                }
            }
        }
        item { Text(stringResource(R.string.fe_merchant_foot, stringResource(R.string.app_name)), Modifier.padding(vertical = 12.dp), style = jade(12.5f), color = c.ink3) }
    }
}

/** C8: everything from these senders, here and to come, moves a debt instead of counting as income or spending. */
@Composable
private fun SendToDebt(db: JadeDB, keys: Set<String>, cur: String, onCancel: () -> Unit, onDone: (JadeDB, String, Int) -> Unit) {
    val c = Jade.colors
    val (count, total) = remember(db, keys) { db.debtLinkPreview(keys) }
    var creating by remember { mutableStateOf(false) }
    var name by remember { mutableStateOf(keys.minOrNull()?.replaceFirstChar { it.uppercase() } ?: "") }; var amount by remember { mutableStateOf("") }; var owed by remember { mutableStateOf(true) }
    val start = jade.core.StatementImport.amount(amount)?.takeIf { it >= 0 } ?: if (amount.isBlank()) 0.0 else null
    AlertDialog(onDismissRequest = onCancel, title = { Text(stringResource(R.string.fe_send_debt_title)) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(stringResource(R.string.fe_send_note, keys.sorted().joinToString(", ") { it.replaceFirstChar(Char::uppercase) }, count, cur + Money.num(total)), style = jade(13f), color = c.ink2)
            if (creating) {
                OutlinedTextField(name, { name = it }, singleLine = true, label = { Text(stringResource(R.string.name_label)) })
                OutlinedTextField(amount, { amount = it }, singleLine = true, label = { Text(stringResource(R.string.amount_label)) })
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(!owed, { owed = false }, { Text(stringResource(R.string.debt_i_owe)) }); FilterChip(owed, { owed = true }, { Text(stringResource(R.string.debt_they_owe)) })
                }
            } else {
                for (d in db.debts) Text(d.label + " · " + cur + Money.num(maxOf(0.0, d.balance)), Modifier.fillMaxWidth().clickable { val (x, n) = db.linkingSenders(keys, d.id); onDone(x, d.label, n) }.padding(vertical = 10.dp), style = jade(15f), color = c.accent)
                TextButton({ creating = true }) { Text(stringResource(R.string.fe_new_debt)) }
            }
        }
    }, confirmButton = {
        if (creating) TextButton({ val (x0, id) = db.addingDebt(name.trim(), start ?: 0.0, owed); val (x, n) = x0.linkingSenders(keys, id); onDone(x, name.trim(), n) }, enabled = name.isNotBlank() && start != null) { Text(stringResource(R.string.save)) }
    }, dismissButton = { TextButton(onCancel) { Text(stringResource(R.string.cancel)) } })
}
