package app.finly.mobile

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import jade.core.holderName
import jade.core.StatementReader
import jade.core.CloudError
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import jade.core.CalendarDay
import jade.core.Categories
import jade.core.CategoryLabels
import jade.core.Classifier
import jade.core.CreditKind
import jade.core.DayText
import jade.core.JadeDB
import jade.core.Money
import jade.core.NewIncome
import jade.core.NewTransaction
import jade.core.StatementImport
import jade.core.XLSX
import jade.core.afterInsert
import jade.core.inserting
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

enum class AddKind { manual, statement }

@Composable
fun AddMenu(onPick: (AddKind) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ open = true }) { Icon(Icons.Filled.Add, stringResource(R.string.add_menu), tint = Jade.colors.accent) }
        DropdownMenu(open, { open = false }) {
            DropdownMenuItem({ Text(stringResource(R.string.add_hand)) }, { open = false; onPick(AddKind.manual) })
            DropdownMenuItem({ Text(stringResource(R.string.add_statement)) }, { open = false; onPick(AddKind.statement) })
        }
    }
}

/** B6. The classifier suggests a category until the user chooses one. An identical expense is asked about, not silently doubled. */
@Composable
fun AddEntryDialog(app: JadeApp, db: JadeDB, today: CalendarDay, prefill: jade.core.ExpenseLink? = null, onClose: () -> Unit) {
    val c = Jade.colors
    var income by remember { mutableStateOf(false) }
    var what by remember { mutableStateOf(prefill?.note ?: "") }
    var amountText by remember { mutableStateOf(prefill?.amount?.let(jade.core.JSNumber::string) ?: "") }
    var dateText by remember { mutableStateOf(today.iso) }
    var chosen by remember { mutableStateOf<String?>(null) }
    var askDup by remember { mutableStateOf(false) }
    val classifier = remember(db) { Classifier.of(db) }
    val category = chosen ?: if (what.isBlank()) "other" else classifier.classify(what)
    val amount = StatementImport.amount(amountText)?.takeIf { it > 0 }
    val iso = StatementImport.date(dateText)?.takeIf { it <= today.iso }
    val cur = db.profile?.currency
    val valid = what.isNotBlank() && amount != null && iso != null
    fun save(force: Boolean) {
        val name = what.trim().take(80)
        if (income) { app.commit(db.inserting(emptyList(), listOf(NewIncome(iso!!, name, amount!!, cur)), null).afterInsert(today)); onClose(); return }
        val key = Classifier.dupKey(iso!!, amount!!, name)
        if (!force && db.transactions.any { Classifier.dupKey(it.date, it.amount, it.merchant) == key }) { askDup = true; return }
        app.commit(db.inserting(listOf(NewTransaction(iso, name, amount, category, source = "manual", currency = cur)), emptyList(), null).afterInsert(today))
        onClose()
    }
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(R.string.add_hand)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(!income, { income = false }, { Text(stringResource(R.string.add_expense)) })
                    FilterChip(income, { income = true }, { Text(stringResource(R.string.add_income)) })
                }
                OutlinedTextField(what, { what = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(if (income) R.string.add_what_inc else R.string.add_what_exp)) })
                OutlinedTextField(amountText, { amountText = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.add_amount)) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                OutlinedTextField(dateText, { dateText = it }, Modifier.fillMaxWidth(), singleLine = true, isError = iso == null, label = { Text(stringResource(R.string.add_date)) })
                if (!income) {
                    var menu by remember { mutableStateOf(false) }
                    Box {
                        OutlinedButton({ menu = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.add_cat) + ": " + CategoryLabels.label(category, db.customCategories)) }
                        DropdownMenu(menu, { menu = false }) {
                            for (k in Categories.builtIn + db.customCategories.map { it.key }) DropdownMenuItem({ Text(CategoryLabels.label(k, db.customCategories)) }, { chosen = k; menu = false })
                        }
                    }
                }
                if (askDup) {
                    Text(stringResource(R.string.add_dup), style = jade(13f), color = c.warn)
                    TextButton({ save(true) }) { Text(stringResource(R.string.add_again)) }
                }
            }
        },
        confirmButton = { TextButton({ save(false) }, enabled = valid) { Text(stringResource(R.string.save)) } },
        dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}

private const val MAX_FILE = 32 * 1024 * 1024

/** B4. A CSV or Excel file is read on this phone and never leaves it. The preview shows every row, with what is already here unticked. */
@Composable
fun StatementImportDialog(app: JadeApp, db: JadeDB, today: CalendarDay, onClose: () -> Unit) {
    val c = Jade.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<List<String>>?>(null) }
    var cols by remember { mutableStateOf<StatementImport.Columns?>(null) }
    var preview by remember { mutableStateOf<StatementImport.Preview?>(null) }
    var failed by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var signsKnown by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    /** PDFs chosen and held until the account and the name model are there. A finished download never sends them by itself. */
    var waiting by remember { mutableStateOf<List<ByteArray>?>(null) }
    val appName = stringResource(R.string.app_name)
    val names = app.ask?.names

    fun readDocs(docs: List<ByteArray>) {
        if (!app.signedIn || names?.state != NameModel.State.ready) { waiting = docs; return }
        waiting = null; busy = true; failed = false; note = context.getString(R.string.st_reading); rows = null; cols = null; preview = null
        scope.launch {
            try {
                val tagger = names.tagger()
                val holder = db.holderName.orEmpty()
                var removed = 0
                val texts = withContext(Dispatchers.Default) { docs.map { if (PdfText.isPdf(it)) PdfText.read(context, it) else PdfText.image(it) } }.mapNotNull { r ->
                    when (r) {
                        is PdfText.Result.Text -> withContext(Dispatchers.Default) { StatementImport.redact(r.text, holder) }.let { removed += it.total; it.text }
                        PdfText.Result.Empty -> throw CloudError.Server(context.getString(R.string.st_no_text))
                        PdfText.Result.Locked -> throw CloudError.Server(context.getString(R.string.st_locked))
                        PdfText.Result.Unreadable -> throw CloudError.Server(context.getString(R.string.st_pdf_bad))
                    }
                }
                note = context.resources.getQuantityString(R.plurals.st_removed, removed, removed)
                val parsed = withContext(Dispatchers.IO) { StatementReader.parse(texts, db.profile?.country, app.cloud, db, tagger::persons, today) }
                signsKnown = true; note = null; rows = parsed; cols = StatementImport.Columns(0, 1, 2)
            } catch (e: CloudError.Gate) {
                note = context.getString(if (e.denial.reason == "upgrade") R.string.st_free_used else R.string.st_limit); failed = false
            } catch (e: CloudError.NotSignedIn) { waiting = docs; note = null
            } catch (e: CloudError) { note = context.getString(R.string.st_could_not, jade.core.BankRail.message(e, appName))
            } catch (e: kotlinx.coroutines.CancellationException) { throw e
            } catch (_: Exception) { note = context.getString(R.string.as_names_failed) }
            busy = false
        }
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris: List<Uri> ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        busy = true; failed = false; note = null; waiting = null
        scope.launch {
            val files = withContext(Dispatchers.Default) { uris.map { uri -> try { context.contentResolver.getType(uri) to context.contentResolver.openInputStream(uri)?.use { it.readNBytes(MAX_FILE + 1) }?.takeIf { it.size <= MAX_FILE } } catch (_: Exception) { null to null } } }
            busy = false
            val pdfs = files.mapNotNull { f -> f.second?.takeIf { PdfText.isPdf(it) || PdfText.isImage(it, f.first) } }
            when {
                pdfs.isNotEmpty() -> readDocs(pdfs)
                files.size > 1 -> { note = context.getString(R.string.st_one_sheet); rows = null; cols = null; preview = null }
                else -> {
                    val bytes = files[0].second
                    val r = withContext(Dispatchers.Default) {
                        try {
                            if (bytes == null) null
                            // a zip is an Excel file, whatever it is called
                            else if (bytes.size > 2 && bytes[0] == 'P'.code.toByte() && bytes[1] == 'K'.code.toByte()) XLSX.rows(bytes) else StatementImport.csv(StatementImport.decode(bytes))
                        } catch (_: Exception) { null }
                    }
                    signsKnown = false
                    if (r.isNullOrEmpty()) { failed = true; rows = null; cols = null; preview = null } else { rows = r; cols = withContext(Dispatchers.Default) { StatementImport.detect(r) } }
                }
            }
        }
    }
    LaunchedEffect(rows, cols, signsKnown) {
        val r = rows; val k = cols
        preview = if (r != null && k != null) withContext(Dispatchers.Default) { StatementImport.preview(r, k, signsKnown = signsKnown, db = db, today = today) } else null
    }
    val p = preview
    val n = p?.rows?.count { it.included } ?: 0
    AlertDialog(onDismissRequest = onClose, title = { Text(stringResource(R.string.st_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (p == null) Text(stringResource(R.string.st_body), style = jade(13f), color = c.ink2)
                if (failed) Text(stringResource(R.string.st_unreadable), style = jade(13f, FontWeight.SemiBold), color = c.negative)
                note?.let { Text(it, style = jade(13f), color = c.ink2) }
                if (busy) LinearProgressIndicator(Modifier.fillMaxWidth(), color = c.accent)
                waiting?.let { docs ->
                    when {
                        !app.signedIn -> { Text(stringResource(R.string.st_sign_in, appName), style = jade(13f), color = c.ink2); AccountSection(app) }
                        names?.state == NameModel.State.downloading -> { Text(stringResource(R.string.nm_progress, (names.progress * 100).toInt()), style = jade(13f), color = c.ink3); LinearProgressIndicator({ names.progress }, Modifier.fillMaxWidth(), color = c.accent) }
                        names?.state != NameModel.State.ready -> {
                            Text(stringResource(R.string.nm_body, appName), style = jade(13f), color = c.ink2)
                            if (names?.state == NameModel.State.failed) Text(stringResource(R.string.nm_failed), style = jade(13f), color = c.negative)
                            OutlinedButton({ names?.download() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.nm_download)) }
                        }
                        else -> OutlinedButton({ readDocs(docs) }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.st_read_now)) }
                    }
                }
                OutlinedButton({ picker.launch(arrayOf("*/*")) }, Modifier.fillMaxWidth(), enabled = !busy) { Text(stringResource(if (rows == null) R.string.st_choose else R.string.st_another)) }
                val k = cols; val r = rows
                if (k != null && r != null && !signsKnown) {
                    Text(stringResource(if (k.amount == null && k.moneyOut == null && k.moneyIn == null) R.string.st_need_amount else if (k.detected) R.string.st_detected else R.string.st_columns), style = jade(12f), color = c.ink3)
                    val head = r.getOrNull(k.header.coerceAtLeast(0)) ?: emptyList()
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        ColumnPick(stringResource(R.string.col_date), k.date, head, Modifier.weight(1f)) { cols = k.copy(date = it, detected = false) }
                        ColumnPick(stringResource(R.string.col_merchant), k.merchant, head, Modifier.weight(1f)) { cols = k.copy(merchant = it, detected = false) }
                        ColumnPick(stringResource(R.string.col_amount), k.amount ?: -1, head, Modifier.weight(1f)) { cols = k.copy(amount = it, moneyOut = null, moneyIn = null, detected = false) }
                    }
                }
                if (p != null) {
                    Text(stringResource(R.string.st_summary, p.newCount, p.duplicateCount, p.unreadable, p.skipped), style = jade(12.5f, FontWeight.SemiBold), color = c.ink2)
                    val cur = Money.symbol(db.profile?.currency)
                    LazyColumn(Modifier.heightIn(max = 320.dp)) {
                        items(p.rows, key = { it.id }) { row ->
                            Row(Modifier.fillMaxWidth().clickable { preview = p.copy(rows = p.rows.map { if (it.id == row.id) it.copy(included = !it.included) else it }) }, verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(row.included, null, Modifier.padding(end = 8.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(row.merchant, style = jade(14f), color = c.ink, maxLines = 1)
                                    val tag = when {
                                        row.repeatInFile -> stringResource(R.string.st_repeat)
                                        row.duplicate -> stringResource(R.string.st_dup)
                                        row.credit != null -> stringResource(kindLabel(row.credit!!))
                                        else -> CategoryLabels.label(row.category, db.customCategories)
                                    }
                                    Text("${DayText.short(row.date, today)} · $tag", style = jade(11.5f), color = c.ink3)
                                }
                                Text((if (row.isCredit) "+" else "") + (row.currency?.let(Money::symbol) ?: cur) + Money.num(row.amount, 2), style = jade(14f, FontWeight.SemiBold, tabular = true), color = if (row.isCredit) c.positive else c.ink)
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton({
                val pv = p ?: return@TextButton
                val background = app.backgroundScope; scope.launch { app.commit(withContext(Dispatchers.Default) { StatementImport.commit(pv, db, today).first }); background.launch { app.autoCategorize() }; onClose() }
            }, enabled = n > 0) { Text(stringResource(R.string.st_import, n)) }
        },
        dismissButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } })
}

internal fun kindLabel(k: CreditKind) = when (k) {
    CreditKind.income -> R.string.kind_income; CreditKind.refund -> R.string.kind_refund; CreditKind.repaid -> R.string.kind_repaid
    CreditKind.transfer -> R.string.kind_transfer; CreditKind.debt -> R.string.kind_debt
}

@Composable
private fun ColumnPick(label: String, value: Int, head: List<String>, modifier: Modifier, onPick: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        Column(Modifier.fillMaxWidth().clickable { open = true }.padding(4.dp)) {
            Text(label, style = jade(10.5f, FontWeight.SemiBold), color = Jade.colors.ink3)
            Text(head.getOrNull(value)?.ifBlank { "#${value + 1}" } ?: "—", style = jade(12.5f), color = Jade.colors.ink, maxLines = 1)
        }
        DropdownMenu(open, { open = false }) { head.forEachIndexed { i, h -> DropdownMenuItem({ Text(h.ifBlank { "#${i + 1}" }) }, { onPick(i); open = false }) } }
    }
}
