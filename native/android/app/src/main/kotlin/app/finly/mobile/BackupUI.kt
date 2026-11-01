package app.finly.mobile

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import jade.core.Backup
import jade.core.CalendarDay
import jade.core.DeviceStore
import jade.core.JadeDB
import jade.core.JadeStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// A real store is megabytes. Past this it is not a backup, and reading it would risk running out of memory.
private const val MAX_BACKUP_BYTES = 64 * 1024 * 1024

@Composable
private fun PassphraseField(value: String, label: String, onChange: (String) -> Unit) {
    OutlinedTextField(
        value, onChange, Modifier.fillMaxWidth(), label = { Text(label) }, singleLine = true,
        visualTransformation = PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
    )
}

/** Flow 02's secondary door: a portable backup and its passphrase. The bank rail arrives with the cloud port. */
@Composable
fun ImportScreen(store: DeviceStore, unreadable: Boolean, onBack: (() -> Unit)? = null, onOpened: (JadeDB) -> Unit) {
    val c = Jade.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val appName = stringResource(R.string.app_name)
    val errs = ImportErrors(
        stringResource(R.string.err_read), stringResource(R.string.err_passphrase), stringResource(R.string.err_not_backup, appName),
        stringResource(R.string.err_not_store, appName), stringResource(R.string.err_no_profile), stringResource(R.string.err_open_failed),
    )
    val versionErr = stringResource(R.string.err_version)
    // Deliberately `remember`, not `rememberSaveable`: a passphrase must not go into saved instance state.
    var file by remember { mutableStateOf<Uri?>(null) }
    var pass by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var opening by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri -> if (uri != null) { file = uri; error = null } }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(stringResource(R.string.import_heading), style = jade(28f, FontWeight.Bold), color = c.ink)
        if (unreadable) Text(stringResource(R.string.err_store_unreadable), style = jade(15f, FontWeight.SemiBold), color = c.negative)
        Text(stringResource(R.string.import_body, appName), style = jade(15f), color = c.ink2)
        OutlinedButton({ picker.launch(arrayOf("*/*")) }, Modifier.fillMaxWidth()) {
            Text(stringResource(if (file == null) R.string.import_choose else R.string.import_choose_other))
        }
        if (file != null) {
            PassphraseField(pass, stringResource(R.string.passphrase)) { pass = it; error = null }
            Button(
                onClick = {
                    val uri = file!!; val p = pass
                    opening = true; error = null
                    scope.launch {
                        val r = withContext(Dispatchers.Default) { adopt(context, store, uri, p, errs, versionErr) }
                        opening = false
                        r.db?.let { pass = ""; onOpened(it) } ?: run { error = r.error }
                    }
                },
                modifier = Modifier.fillMaxWidth(), enabled = pass.isNotEmpty() && !opening,
            ) { Text(stringResource(if (opening) R.string.opening else R.string.open)) }
        }
        error?.let { Text(it, style = jade(14f, FontWeight.SemiBold), color = c.negative) }
        Text(stringResource(R.string.import_replace_note), style = jade(13f), color = c.ink3)
        Text(stringResource(R.string.import_passphrase_note, appName), style = jade(13f), color = c.ink3)
        onBack?.let { TextButton(it, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_back)) } }
    }
}

private class ImportErrors(val read: String, val passphrase: String, val notBackup: String, val notStore: String, val noProfile: String, val failed: String)
private class Adopted(val db: JadeDB? = null, val error: String? = null)

private fun adopt(context: android.content.Context, store: DeviceStore, uri: Uri, pass: String, e: ImportErrors, versionErr: String): Adopted {
    val bytes = try {
        context.contentResolver.openInputStream(uri)?.use { it.readNBytes(MAX_BACKUP_BYTES + 1) }?.takeIf { it.size <= MAX_BACKUP_BYTES }
    } catch (_: Exception) { null } ?: return Adopted(error = e.read)
    return try {
        // Checked before adopting, so a backup that could not show a budget does not replace one that can.
        val db = DeviceStore.decode(bytes, pass)
        if (db.profile == null) Adopted(error = e.noProfile) else Adopted(store.adopt(bytes, pass))
    } catch (_: JadeStore.StoreError.DecryptionFailed) { Adopted(error = e.passphrase) }
    catch (_: JadeStore.StoreError.Malformed) { Adopted(error = e.notBackup) }
    catch (x: JadeStore.StoreError.UnsupportedVersion) { Adopted(error = versionErr.format(x.version)) }
    catch (_: IllegalArgumentException) { Adopted(error = e.notStore) }   // opened, but the JSON is not a store
    catch (_: Exception) { Adopted(error = e.failed) }
}

/** A3. The data lives only on this phone; this is how it survives a lost one. */
@Composable
fun BackupExportButton(db: JadeDB, today: CalendarDay) {
    val c = Jade.colors
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var open by remember { mutableStateOf(false) }
    var pass by remember { mutableStateOf("") }
    var again by remember { mutableStateOf("") }
    var problem by remember { mutableStateOf<Backup.PassphraseProblem?>(null) }
    var status by remember { mutableStateOf<Int?>(null) }
    val saver = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/octet-stream")) { uri ->
        val p = pass
        pass = ""; again = ""
        if (uri == null) { status = null; return@rememberLauncherForActivityResult }
        status = R.string.export_sealing
        scope.launch {
            // 600,000 PBKDF2 rounds: off the main thread. "wt" truncates: plain "w" can leave a longer old file's tail.
            val ok = withContext(Dispatchers.Default) {
                try {
                    val bytes = Backup.portable(db, p)
                    context.contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
                    true
                } catch (_: Exception) {
                    try { android.provider.DocumentsContract.deleteDocument(context.contentResolver, uri) } catch (_: Exception) {}
                    false
                }
            }
            status = if (ok) R.string.export_done else R.string.export_failed
        }
    }
    OutlinedButton({ open = true; status = null }, Modifier.fillMaxWidth().padding(top = 8.dp)) { Text(stringResource(R.string.export_button)) }
    status?.let { Text(stringResource(it), style = jade(13f, FontWeight.SemiBold), color = if (it == R.string.export_failed) c.negative else c.ink2) }
    if (open) AlertDialog(
        onDismissRequest = { open = false; pass = ""; again = ""; problem = null },
        title = { Text(stringResource(R.string.export_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PassphraseField(pass, stringResource(R.string.passphrase)) { pass = it; problem = null }
                PassphraseField(again, stringResource(R.string.passphrase_again)) { again = it; problem = null }
                problem?.let {
                    Text(stringResource(if (it == Backup.PassphraseProblem.tooShort) R.string.err_too_short else R.string.err_mismatch), style = jade(13f, FontWeight.SemiBold), color = c.negative)
                }
                Text(stringResource(R.string.export_note), style = jade(13f), color = c.ink3)
            }
        },
        confirmButton = {
            TextButton({
                problem = Backup.passphraseProblem(pass, again)
                if (problem == null) { open = false; saver.launch(Backup.fileName(today)) }
            }) { Text(stringResource(R.string.export_go)) }
        },
        dismissButton = { TextButton({ open = false; pass = ""; again = ""; problem = null }) { Text(stringResource(R.string.cancel)) } },
    )
}
