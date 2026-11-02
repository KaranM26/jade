package app.finly.mobile

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import jade.core.CalendarDay
import jade.core.JadeDB
import jade.core.Modules
import jade.core.enabledModules
import jade.core.resettingData
import jade.core.settingModule
import kotlinx.coroutines.launch

/** A sub-page's title with its way back. */
@Composable
internal fun SettingsHead(title: String, onBack: () -> Unit) = Row(verticalAlignment = Alignment.CenterVertically) {
    TextButton(onBack) { Text("‹", style = jade(24f), color = Jade.colors.accent) }
    Text(title, style = jade(26f, FontWeight.Bold), color = Jade.colors.ink)
}

/** The hub and its pages. "Keep my banks" and bank rows arrive with the bank rail. */
@Composable
fun SettingsScreen(app: JadeApp, db: JadeDB, lock: AppLock, onImport: () -> Unit) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    var confirming by remember { mutableStateOf(false) }
    var resetting by remember { mutableStateOf(false) }
    val today = remember { CalendarDay.today() }
    var page by rememberSaveable { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        when (page) {
            "categories" -> { CategoriesPage(app, db) { page = null }; return@Column }
            "notifications" -> { NotificationsPage(app, db) { page = null }; return@Column }
            "profile" -> { ProfilePage(app, db) { page = null }; return@Column }
            "budget" -> { BudgetPage(app, db) { page = null }; return@Column }
            "privacy", "terms" -> { LegalPage(page!!) { page = null }; return@Column }
        }
        Text(stringResource(R.string.tab_settings), style = jade(34f, FontWeight.Bold), color = c.ink)
        if (db.profile != null) {
            OutlinedButton({ page = "profile" }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.pr_title)) }
            OutlinedButton({ page = "budget" }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.bd_title)) }
        }
        OutlinedButton({ page = "categories" }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.cats_title)) }
        OutlinedButton({ page = "notifications" }, Modifier.fillMaxWidth(), enabled = !app.isDemo) { Text(stringResource(R.string.nt_title)) }
        if (!app.isDemo) {
            Text(stringResource(R.string.set_data), style = jade(15f, FontWeight.SemiBold), color = c.ink)
            BackupExportButton(db, today)
            OutlinedButton(onImport, Modifier.fillMaxWidth()) { Text(stringResource(R.string.set_import)) }
            Text(stringResource(R.string.st_over), style = jade(15f, FontWeight.SemiBold), color = c.ink)
            TextButton({ resetting = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.st_keep), color = c.negative) }
            TextButton({ confirming = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.set_remove), color = c.negative) }
        }
        if (!app.isDemo) {
            val name = stringResource(R.string.app_name); val reason = stringResource(R.string.lock_title, name)
            var on by remember { mutableStateOf(lock.enabled) }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.lock_toggle, name), style = jade(15f), color = c.ink)
                    Text(if (lock.canAuthenticate) stringResource(R.string.lock_note, name) else stringResource(R.string.lock_unavailable), style = jade(12f), color = c.ink3)
                }
                // changing it asks too, so someone holding an unlocked phone cannot just turn it off
                Switch(on, { want -> lock.authenticate(reason) { if (it) { lock.enabled = want; on = want } } }, enabled = lock.canAuthenticate)
            }
        }
        Text(stringResource(R.string.set_modules), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        val on = db.enabledModules
        for (m in Modules.all) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.weight(1f)) {
                Text(m.label, style = jade(15f), color = c.ink)
                Text(m.description, style = jade(12f), color = c.ink3)
            }
            Switch(m.id in on, { app.commit(db.settingModule(m.id, it)) }, enabled = !Modules.locked(m.id))
        }
        Text(stringResource(R.string.set_modules_foot), style = jade(12f), color = c.ink3)
        if (!app.isDemo) { BankConnectionsSection(app, db); AccountSection(app); app.ask?.let { NameModelSection(it) } }
        Text(stringResource(R.string.set_about), style = jade(15f, FontWeight.SemiBold), color = c.ink)
        Text(stringResource(R.string.set_font), style = jade(13f), color = c.ink3)
        Text(stringResource(R.string.set_credit_model), style = jade(13f), color = c.ink3)
        TextButton({ page = "privacy" }) { Text(stringResource(R.string.st_privacy)) }
        TextButton({ page = "terms" }) { Text(stringResource(R.string.st_terms)) }
        Text(stringResource(R.string.st_line, stringResource(R.string.app_name)), style = jade(12f), color = c.ink3)
    }
    if (resetting) AlertDialog(onDismissRequest = { resetting = false },
        title = { Text(stringResource(R.string.st_keep_q)) }, text = { Text(stringResource(R.string.st_keep_note)) },
        confirmButton = { TextButton({ resetting = false; app.commit(db.resettingData()) }) { Text(stringResource(R.string.st_go), color = c.negative) } },
        dismissButton = { TextButton({ resetting = false }) { Text(stringResource(R.string.cancel)) } })
    if (confirming) AlertDialog(onDismissRequest = { confirming = false },
        title = { Text(stringResource(R.string.set_remove_title)) },
        text = { Text(stringResource(R.string.set_remove_body)) },
        confirmButton = { TextButton({ confirming = false; scope.launch { app.clear() } }) { Text(stringResource(R.string.set_remove_yes), color = c.negative) } },
        dismissButton = { TextButton({ confirming = false }) { Text(stringResource(R.string.cancel)) } })
}
