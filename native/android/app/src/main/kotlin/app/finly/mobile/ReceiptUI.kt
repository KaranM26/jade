package app.finly.mobile

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import jade.core.CalendarDay
import jade.core.CategoryLabels
import jade.core.Classifier
import jade.core.CloudError
import jade.core.DayText
import jade.core.JadeDB
import jade.core.Money
import jade.core.NewTransaction
import jade.core.PantrySnapshot
import jade.core.PurchaseSnapshot
import jade.core.Receipt
import jade.core.ReceiptItems
import jade.core.ReceiptLines
import jade.core.Settlement
import jade.core.StatementImport
import jade.core.addingPantry
import jade.core.addingReceiptItems
import jade.core.addingToPantry
import jade.core.afterInsert
import jade.core.bankCandidates
import jade.core.deletingPurchase
import jade.core.enabledModules
import jade.core.holderName
import jade.core.inserting
import jade.core.isDuplicateReceipt
import jade.core.learningPantry
import jade.core.linkingByHand
import jade.core.movingLine
import jade.core.pantry
import jade.core.pantryHas
import jade.core.pantrySnapshot
import jade.core.purchase
import jade.core.restoringPantry
import jade.core.restoringPurchase
import jade.core.savingPurchase
import jade.core.settlement
import jade.core.snapshotOfPurchase
import jade.core.unlinkingReceipt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

private const val MAX_FILE = 32 * 1024 * 1024
private sealed interface ScanPhase {
    data object Pick : ScanPhase
    data object Reading : ScanPhase
    data object Form : ScanPhase
    data class Failed(val msg: String) : ScanPhase
    data object Offer : ScanPhase
    data object Finding : ScanPhase
    data object Ticks : ScanPhase
    data class Note(val msg: String) : ScanPhase
}

/**
 * B5 and Flow 12: scan a receipt into one purchase, on the phone. The photo never leaves it. iOS files lines with Apple's model; Android has none, so the keyword
 * classifier files what it knows and the rest follows the main category, which the form says. `parse-receipt` is sent only on a tap, only with the name model.
 */
@Composable
fun ReceiptScanDialog(app: JadeApp, db0: JadeDB, today: CalendarDay, onClose: () -> Unit) {
    val c = Jade.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val appName = stringResource(R.string.app_name)
    val names = app.ask?.names
    var phase by remember { mutableStateOf<ScanPhase>(ScanPhase.Pick) }
    var raw by remember { mutableStateOf("") }
    var dateText by remember { mutableStateOf(today.iso) }
    var merchant by remember { mutableStateOf("") }
    var amountText by remember { mutableStateOf("") }
    var category by remember { mutableStateOf("other") }
    var lines by remember { mutableStateOf<List<ReceiptLines.Line>>(emptyList()) }
    var askDup by remember { mutableStateOf(false) }
    var serverNote by remember { mutableStateOf<String?>(null) }
    var serverBusy by remember { mutableStateOf(false) }
    var showText by remember { mutableStateOf(false) }
    var savedIso by remember { mutableStateOf("") }
    var items by remember { mutableStateOf<List<ReceiptItems.Item>>(emptyList()) }
    var ticked by remember { mutableStateOf(setOf<Int>()) }
    var tracked by remember { mutableStateOf(setOf<String>()) }
    var photo by remember { mutableStateOf<File?>(null) }
    val db = app.db ?: db0
    val keys = db.categoryKeys
    val cur = db.profile?.currency
    fun label(k: String) = CategoryLabels.label(k, db.customCategories)
    fun money(v: Double) = (if (v < 0) "−" else "") + Money.symbol(cur) + Money.num(Math.abs(v), 2)
    val amount = StatementImport.amount(amountText)?.takeIf { it > 0 }
    val iso = StatementImport.date(dateText)?.takeIf { it <= today.iso }
    val plan = if (lines.isEmpty() || amount == null) null else ReceiptLines.plan(lines, amount, category)

    fun run(read: () -> PdfText.Result) {
        phase = ScanPhase.Reading
        scope.launch {
            val r = withContext(Dispatchers.Default) { try { read() } catch (_: Exception) { PdfText.Result.Unreadable } }
            when (r) {
                is PdfText.Result.Text -> {
                    val text = r.text
                    val d = app.db ?: db0
                    val got = withContext(Dispatchers.Default) {
                        val read1 = Receipt.read(text, today, d.profile?.currency)
                        val parsed = ReceiptLines.parse(text).first
                        Triple(read1, Classifier.of(d).classify(read1.merchant), if (parsed.isEmpty()) parsed else ReceiptLines.filing(parsed, d.categoryKeys, ReceiptLines.keywordFiler(d)))
                    }
                    raw = text; merchant = if (got.first.merchant == "Receipt") "" else got.first.merchant
                    amountText = got.first.amount?.let { jade.core.JSNumber.toFixed(it, 2) } ?: ""
                    dateText = got.first.date; category = got.second; lines = got.third; serverNote = null
                    phase = ScanPhase.Form
                }
                PdfText.Result.Locked -> phase = ScanPhase.Failed(context.getString(R.string.st_locked))
                else -> phase = ScanPhase.Failed(context.getString(R.string.rc_no_text))
            }
        }
    }
    fun bytes(uri: Uri) = try { context.contentResolver.openInputStream(uri)?.use { it.readNBytes(MAX_FILE + 1) }?.takeIf { it.size <= MAX_FILE } } catch (_: Exception) { null }
    fun runBytes(uri: Uri): PdfText.Result {
        val b = bytes(uri) ?: return PdfText.Result.Unreadable
        return if (PdfText.isPdf(b)) PdfText.read(context, b) else PdfText.image(b)
    }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val f = photo
        if (ok && f != null) run { try { PdfText.image(f.readBytes()) } finally { f.delete() } } else f?.delete()
    }
    val gallery = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u -> if (u != null) run { runBytes(u) } }
    val file = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u -> if (u != null) run { runBytes(u) } }

    fun save(force: Boolean) {
        val fresh = app.db ?: return
        val name = merchant.trim(); val total = amount ?: return; val day = iso ?: return
        if (!force && fresh.isDuplicateReceipt(day, total, name)) { askDup = true; return }
        scope.launch {
            try {
                val split = plan
                val next = withContext(Dispatchers.Default) {
                    val inserted = if (split != null) fresh.savingPurchase(day, name, fresh.profile?.currency, split)
                        else fresh.inserting(listOf(NewTransaction(day, name, total, category, source = "ocr", currency = fresh.profile?.currency)), emptyList(), null)
                    var learned = inserted.afterInsert(today).learningPantry(raw, day).first
                    if (split != null) learned = learned.addingPantry(split.lines, raw, day).first
                    learned
                }
                app.commit(next)
                if (split == null && app.signedIn && "shop" in next.enabledModules) { savedIso = day; phase = ScanPhase.Offer } else onClose()
            } catch (_: Exception) { phase = ScanPhase.Failed(context.getString(R.string.rc_not_saved)) }
        }
    }
    /** The one call, on a tap. A failure never touches what is on the form or already saved. */
    suspend fun fetchItems(): List<ReceiptItems.Item> {
        val d = app.db ?: db0
        val tagger = names!!.tagger()
        return withContext(Dispatchers.IO) { ReceiptItems.fetch(raw, d.holderName.orEmpty(), d.profile?.currency, d.categoryKeys, app.cloud, d, tagger::persons) }
    }
    fun why(e: Exception, gate: Int, signIn: Int, other: Int) = when (e) {
        is CloudError.Gate -> context.getString(gate)
        is CloudError.NotSignedIn -> context.getString(signIn)
        is CloudError -> context.getString(other, jade.core.BankRail.message(e, appName))
        else -> context.getString(other, context.getString(R.string.as_names_failed))
    }
    fun readWithServer() {
        serverBusy = true
        scope.launch {
            try {
                val got = fetchItems().filter { it.price > 0 }.map { ReceiptLines.Line(it.name, it.price, category = it.category) }
                if (got.isEmpty()) serverNote = context.getString(R.string.rc_srv_none) else { lines = got; serverNote = null }
            } catch (e: kotlinx.coroutines.CancellationException) { throw e
            } catch (e: Exception) { serverNote = why(e, R.string.rc_srv_gate, R.string.rc_srv_sign, R.string.rc_srv_failed) }
            serverBusy = false
        }
    }
    fun findItems() {
        phase = ScanPhase.Finding
        scope.launch {
            try {
                val found = fetchItems()
                if (found.isEmpty()) phase = ScanPhase.Note(context.getString(R.string.rc_items_none))
                else {
                    tracked = (app.db ?: db0).pantry.map { it.name.lowercase().trim() }.toSet()
                    items = found; ticked = found.indices.filter { found[it].name.lowercase() !in tracked }.toSet(); phase = ScanPhase.Ticks
                }
            } catch (e: kotlinx.coroutines.CancellationException) { throw e
            } catch (e: Exception) { phase = ScanPhase.Note(why(e, R.string.rc_items_gate, R.string.rc_items_sign, R.string.rc_items_failed)) }
        }
    }
    /** Sign-in and the name model both stand before anything is sent. */
    @Composable fun ServerGate(onReady: @Composable () -> Unit) {
        when {
            !app.signedIn -> AccountSection(app)
            names?.state == NameModel.State.downloading -> LinearProgressIndicator({ names.progress }, Modifier.fillMaxWidth(), color = c.accent)
            names?.state != NameModel.State.ready -> {
                Text(stringResource(R.string.nm_body, appName), style = jade(13f), color = c.ink2)
                OutlinedButton({ names?.download() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.nm_download)) }
            }
            else -> onReady()
        }
    }

    val p = phase
    val saved = p is ScanPhase.Offer || p is ScanPhase.Finding || p is ScanPhase.Ticks || p is ScanPhase.Note
    AlertDialog(onDismissRequest = { if (!saved) onClose() }, title = { Text(stringResource(R.string.add_receipt)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                when (p) {
                    ScanPhase.Pick -> {
                        OutlinedButton({
                            val f = File.createTempFile("receipt", ".jpg", context.cacheDir); photo = f
                            camera.launch(FileProvider.getUriForFile(context, context.packageName + ".receipts", f))
                        }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.rc_camera)) }
                        OutlinedButton({ gallery.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.rc_photo)) }
                        OutlinedButton({ file.launch(arrayOf("application/pdf", "image/*")) }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.rc_file)) }
                        Text(stringResource(R.string.rc_pick_foot), style = jade(12.5f), color = c.ink3)
                    }
                    ScanPhase.Reading -> { Text(stringResource(R.string.rc_reading), style = jade(14f), color = c.ink2); LinearProgressIndicator(Modifier.fillMaxWidth(), color = c.accent) }
                    is ScanPhase.Failed -> { Text(p.msg, style = jade(14f), color = c.negative); TextButton({ phase = ScanPhase.Pick }) { Text(stringResource(R.string.rc_another)) } }
                    ScanPhase.Form -> {
                        Text(stringResource(R.string.rc_check), style = jade(12.5f), color = c.ink3)
                        OutlinedTextField(dateText, { dateText = it }, Modifier.fillMaxWidth(), singleLine = true, isError = iso == null, label = { Text(stringResource(R.string.add_date)) })
                        OutlinedTextField(amountText, { amountText = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.add_amount)) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                        OutlinedTextField(merchant, { merchant = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.col_merchant)) })
                        CategoryPick(stringResource(if (lines.isEmpty()) R.string.add_cat else R.string.rc_main), category, keys, ::label) { category = it }
                        val sp = plan
                        if (sp != null) {
                            Text(stringResource(R.string.rc_unplaced), style = jade(12f), color = c.ink3)
                            Text(stringResource(R.string.rc_review), style = jade(14f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.padding(top = 6.dp))
                            for (g in sp.groups) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(label(g.category), style = jade(14f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.weight(1f))
                                    Text(money(g.amount), style = jade(14f, FontWeight.SemiBold, tabular = true), color = c.ink)
                                }
                                sp.lines.forEachIndexed { i, l -> if (l.category == g.category) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(Modifier.weight(1f)) {
                                            var menu by remember { mutableStateOf(false) }
                                            Text(l.name, style = jade(13f), color = c.accent, modifier = Modifier.clickable { menu = true }.padding(vertical = 3.dp))
                                            DropdownMenu(menu, { menu = false }) { for (k in keys) DropdownMenuItem({ Text(label(k)) }, {
                                                menu = false
                                                lines = if (i < lines.size) lines.mapIndexed { x, y -> if (x == i) y.copy(category = k) else y } else lines + l.copy(category = k)
                                            }) }
                                        }
                                        Text(money(l.amount), style = jade(13f, tabular = true), color = if (l.amount < 0) c.positive else c.ink2)
                                    }
                                } }
                            }
                            Text(stringResource(if (sp.isSplit) R.string.rc_split_foot else R.string.rc_one_foot), style = jade(12f), color = c.ink3)
                        } else if (lines.isEmpty() && app.signedIn) {
                            Text(serverNote ?: stringResource(R.string.rc_srv_body, appName), style = jade(12.5f), color = c.ink3)
                            ServerGate {
                                OutlinedButton({ readWithServer() }, Modifier.fillMaxWidth(), enabled = !serverBusy) { Text(stringResource(if (serverBusy) R.string.rc_srv_busy else R.string.rc_srv_go, appName)) }
                            }
                        }
                        TextButton({ showText = !showText }) { Text(stringResource(R.string.rc_show_text), style = jade(13f)) }
                        if (showText) Text(raw, style = jade(12f), color = c.ink2)
                        if (askDup) {
                            Text(stringResource(R.string.rc_dup), style = jade(13f), color = c.warn)
                            TextButton({ askDup = false; save(true) }) { Text(stringResource(R.string.add_again)) }
                        }
                    }
                    ScanPhase.Offer -> {
                        Text(stringResource(R.string.rc_saved), style = jade(14f, FontWeight.SemiBold), color = c.ink)
                        Text(stringResource(R.string.rc_offer_body, appName), style = jade(12.5f), color = c.ink3)
                        ServerGate { OutlinedButton({ findItems() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.rc_find)) } }
                    }
                    ScanPhase.Finding -> { Text(stringResource(R.string.rc_finding), style = jade(14f), color = c.ink2); LinearProgressIndicator(Modifier.fillMaxWidth(), color = c.accent) }
                    ScanPhase.Ticks -> {
                        Text(stringResource(R.string.rc_ticks_foot), style = jade(12.5f), color = c.ink3)
                        items.forEachIndexed { i, it ->
                            val known = it.name.lowercase() in tracked
                            Row(Modifier.fillMaxWidth().clickable(enabled = !known) { ticked = if (i in ticked) ticked - i else ticked + i }, verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(i in ticked, null, Modifier.padding(end = 8.dp), enabled = !known)
                                Column(Modifier.weight(1f)) {
                                    Text(it.emoji + " " + it.name, style = jade(14f), color = c.ink)
                                    if (known) Text(stringResource(R.string.rc_tracked), style = jade(12f), color = c.ink3)
                                }
                                if (it.price > 0) Text(money(it.price), style = jade(13f, tabular = true), color = c.ink2)
                            }
                        }
                        OutlinedButton({
                            val picked = ticked.sorted().map { items[it] }; val d = app.db
                            if (picked.isEmpty() || d == null) onClose() else {
                                val out = d.addingReceiptItems(picked, raw, savedIso)
                                if (out.second.isNotEmpty()) app.commit(out.first)
                                phase = ScanPhase.Note(if (out.second.isEmpty()) context.getString(R.string.rc_already) else context.getString(R.string.rc_added, out.second.joinToString(", ")))
                            }
                        }, Modifier.fillMaxWidth()) { Text(if (ticked.isEmpty()) stringResource(R.string.rc_add_none) else stringResource(R.string.rc_add_n, ticked.size)) }
                    }
                    is ScanPhase.Note -> Text(p.msg, style = jade(14f), color = c.ink2)
                }
            }
        },
        confirmButton = {
            if (saved) TextButton(onClose) { Text(stringResource(R.string.done)) }
            else if (p == ScanPhase.Form) TextButton({ save(false) }, enabled = merchant.isNotBlank() && amount != null && iso != null) { Text(stringResource(R.string.save)) }
        },
        dismissButton = { if (!saved) TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}

@Composable
private fun CategoryPick(title: String, value: String, keys: List<String>, label: (String) -> String, onPick: (String) -> Unit) {
    var menu by remember { mutableStateOf(false) }
    Box {
        OutlinedButton({ menu = true }, Modifier.fillMaxWidth()) { Text(title + ": " + label(value)) }
        DropdownMenu(menu, { menu = false }) { for (k in keys) DropdownMenuItem({ Text(label(k)) }, { onPick(k); menu = false }) }
    }
}

private sealed interface PurchaseUndo {
    data class Rows(val s: PurchaseSnapshot, val note: String) : PurchaseUndo
    data class Pantry(val s: PantrySnapshot, val note: String) : PurchaseUndo
}

/** Flow 12: one receipt as the purchase it is. The total, where it went, every line with a menu to move it, and the card payment it was paid with. */
@Composable
fun PurchaseSheet(app: JadeApp, receiptId: String, today: CalendarDay, onClose: () -> Unit) {
    val c = Jade.colors
    val context = LocalContext.current
    val db = app.db ?: return
    val p = db.purchase(receiptId)
    val cur = Money.symbol(db.profile?.currency)
    fun label(k: String) = CategoryLabels.label(k, db.customCategories)
    fun money(v: Double) = (if (v < 0) "−" else "") + cur + Money.num(Math.abs(v), 2)
    var confirm by remember { mutableStateOf(false) }
    var undo by remember { mutableStateOf<PurchaseUndo?>(null) }
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(R.string.rc_purchase)) },
        text = {
            Column(Modifier.heightIn(max = 520.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (p == null) { Text(stringResource(R.string.rc_gone), style = jade(14f), color = c.ink3); return@Column }
                Text(money(p.total), style = jade(30f, FontWeight.SemiBold, tabular = true), color = c.ink)
                Text(p.merchant + " · " + DayText.short(p.date, today), style = jade(14f), color = c.ink2)
                for ((k, v) in p.shares) Row {
                    Text(label(k), style = jade(14f), color = c.ink, modifier = Modifier.weight(1f))
                    Text(money(v), style = jade(14f, tabular = true), color = c.ink2)
                }
                Text(stringResource(R.string.rc_share_foot), style = jade(12f), color = c.ink3)
                undo?.let { u ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(when (u) { is PurchaseUndo.Rows -> u.note; is PurchaseUndo.Pantry -> u.note }, style = jade(13f), color = c.ink, modifier = Modifier.weight(1f))
                        TextButton({
                            val d = app.db ?: return@TextButton
                            app.commit(when (u) { is PurchaseUndo.Rows -> d.restoringPurchase(u.s); is PurchaseUndo.Pantry -> d.restoringPantry(u.s) }); undo = null
                        }) { Text(stringResource(R.string.undo)) }
                    }
                }
                Text(stringResource(R.string.rc_lines), style = jade(14f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.padding(top = 6.dp))
                if (p.lines.isEmpty()) Text(stringResource(R.string.rc_no_lines), style = jade(13f), color = c.ink3)
                for (l in p.lines) Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(l.name, style = jade(14f), color = c.ink, maxLines = 2)
                        Box {
                            var menu by remember { mutableStateOf(false) }
                            Text(label(l.category), style = jade(12.5f), color = c.accent, modifier = Modifier.clickable { menu = true }.padding(vertical = 2.dp))
                            DropdownMenu(menu, { menu = false }) {
                                for (k in db.categoryKeys) DropdownMenuItem({ Text(label(k), style = jade(14f, if (k == l.category) FontWeight.Bold else FontWeight.Normal)) }, {
                                    menu = false
                                    if (k != l.category) { val s = db.snapshotOfPurchase(receiptId); app.commit(db.movingLine(l.id, k)); undo = PurchaseUndo.Rows(s, context.getString(R.string.rc_moved, l.name, label(k))) }
                                })
                                if (l.amount > 0) DropdownMenuItem({ Text(stringResource(if (db.pantryHas(l.name)) R.string.rc_pantry_again else R.string.rc_pantry_add)) }, {
                                    menu = false
                                    val s = db.pantrySnapshot
                                    db.addingToPantry(l.id)?.let { (next, isNew) -> app.commit(next); undo = PurchaseUndo.Pantry(s, context.getString(if (isNew) R.string.rc_pantry_added else R.string.rc_pantry_logged, l.name)) }
                                })
                            }
                        }
                    }
                    Text(money(l.amount), style = jade(14f, tabular = true), color = if (l.amount < 0) c.positive else c.ink)
                }
                val st = db.settlement(receiptId)
                if (st is Settlement.Receipt) {
                    Text(stringResource(R.string.rc_paid_card, DayText.short(st.bookedDate, today)), style = jade(13f), color = c.ink2, modifier = Modifier.padding(top = 6.dp))
                    TextButton({ app.commit(db.unlinkingReceipt(receiptId)) }) { Text(stringResource(R.string.rc_unlink)) }
                } else {
                    val cand = db.bankCandidates(receiptId)
                    if (cand.isNotEmpty()) {
                        var menu by remember { mutableStateOf(false) }
                        Box(Modifier.padding(top = 6.dp)) {
                            OutlinedButton({ menu = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.rc_link)) }
                            DropdownMenu(menu, { menu = false }) { for (b in cand) DropdownMenuItem({ Text(money(b.amount) + " · " + b.merchant + " · " + DayText.short(b.txDate ?: b.date, today)) }, { menu = false; app.commit(db.linkingByHand(receiptId, b.id)) }) }
                        }
                        Text(stringResource(R.string.rc_link_foot), style = jade(12f), color = c.ink3)
                    }
                }
                if (confirm) {
                    Text(stringResource(R.string.rc_delete_q), style = jade(13f), color = c.negative, modifier = Modifier.padding(top = 6.dp))
                    TextButton({ app.commit(db.deletingPurchase(receiptId, today)); onClose() }) { Text(stringResource(R.string.rc_delete), color = c.negative) }
                } else TextButton({ confirm = true }) { Text(stringResource(R.string.rc_delete), color = c.negative) }
            }
        },
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.done)) } })
}
