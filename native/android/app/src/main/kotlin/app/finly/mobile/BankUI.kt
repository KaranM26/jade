package app.finly.mobile

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.edit
import jade.core.BankApi
import jade.core.BankConnection
import jade.core.BankListing
import jade.core.BankRail
import jade.core.BankSync
import jade.core.CalendarDay
import jade.core.Consent
import jade.core.JadeDB
import jade.core.SupabaseConfig
import jade.core.Savings
import jade.core.removingBankConnection
import jade.core.settingBalances
import jade.core.upserting
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext

/**
 * The bank rail's state. It sequences calls and holds what the screens show; every decision lives in core's BankRail and BankSync.
 * shortcut: the system browser, not Custom Tabs (no new dependency), and an initial instead of the bank's logo (the logo would be a request to a third party).
 */
class BankModel(private val app: JadeApp, private val context: Context, private val scope: CoroutineScope, private val appName: String) {
    sealed interface Step {
        data object Trust : Step
        data object SignIn : Step
        data object Pick : Step
        /** `waiting`: the bank's page is open in the browser. Backing out sends no signal, so this one can be cancelled. */
        data class Working(val text: String, val waiting: Boolean = false) : Step
        data class Done(val text: String) : Step
        data class Failed(val text: String) : Step
    }
    private val config = SupabaseConfig.production
    private val api = BankApi(app.cloud)
    private val prefs = context.getSharedPreferences("jade.bank", 0)

    var open by mutableStateOf(false)
    var step by mutableStateOf<Step>(Step.Pick)
    var country by mutableStateOf("AT")
    var historyDays by mutableStateOf(BankSync.DEFAULT_HISTORY_DAYS)
    var query by mutableStateOf("")
    var banks by mutableStateOf<List<BankListing>>(emptyList())
    var loadingBanks by mutableStateOf(false)
    var listError by mutableStateOf<String?>(null)
    var syncing by mutableStateOf(false)
    var note by mutableStateOf<String?>(null)

    val connections: List<BankConnection> get() = app.db?.bankConnections.orEmpty()

    /** The consent a Reconnect is renewing (the banner's), or null for a new bank: while set, Pick goes straight to that bank. */
    var renewing by mutableStateOf<Consent?>(null)

    fun begin(renewing: Consent? = null) { this.renewing = renewing; note = null; open = true; step = if (BankRail.needsTrustScreen(connections)) Step.Trust else afterTrust() }

    /** Reconnect: a fresh consent for the SAME bank; the old connection is untouched unless the new one is approved (Security, 2026-11-24). */
    fun renew() { val r = renewing; val name = r?.bank; if (r == null || name == null) { renewing = null; return }; connect(name, r.country ?: country, r.sessionId) }
    fun afterTrust(): Step = if (app.signedIn) Step.Pick else Step.SignIn
    fun close() { if (step is Step.Working && (step as Step.Working).waiting) savePending(null); open = false }
    fun cancelWaiting() { savePending(null); renewing = null; step = Step.Pick }

    suspend fun loadBanks() {
        loadingBanks = true; listError = null
        try { banks = withContext(Dispatchers.IO) { api.listBanks(country) } }
        catch (e: Exception) { banks = emptyList(); listError = BankRail.message(e, appName) }
        loadingBanks = false
    }

    fun connect(bank: BankListing) { renewing = null; connect(bank.name, country, null) }

    private fun connect(name: String, country: String, old: String?) = scope.launch {
        step = Step.Working(context.getString(R.string.bk_opening, name))
        try {
            val url = withContext(Dispatchers.IO) {
                try { api.connect(name, country, config.bankCallbackUrl) }
                catch (e: Exception) {
                    // the old session still fills a cap slot: free THAT one only, only now the cap has refused, and try once more
                    if (old == null || !BankRail.isCapDenial(e)) throw e
                    try { api.forgetSession(old) } catch (_: Exception) {}
                    api.connect(name, country, config.bankCallbackUrl)
                }
            }
            savePending(BankRail.PendingConnect(name, System.currentTimeMillis(), old))
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            step = Step.Working(context.getString(R.string.bk_waiting, name), waiting = true)
        } catch (e: Exception) {
            savePending(null); step = Step.Failed(BankRail.message(e, appName))
        }
    }

    /** A return that is not the one this phone is waiting for is ignored, so a stray link can never reach `finalize`. */
    fun receive(url: String) {
        val pending = loadPending()
        if (!BankRail.accepts(url, pending, System.currentTimeMillis())) return
        savePending(null); open = true
        val bank = pending!!.bankName
        when (val c = BankRail.parse(url)) {
            is BankRail.Callback.Code -> scope.launch { finalize(c.code, bank, pending.renewing) }
            is BankRail.Callback.Denied -> step = Step.Failed(context.getString(R.string.bk_denied, bank) + (c.why?.let { " ($it)" } ?: "") + " " + context.getString(R.string.bk_nothing))
            BankRail.Callback.Invalid -> {}
        }
    }

    private suspend fun finalize(code: String, bank: String, old: String? = null) {
        step = Step.Working(context.getString(R.string.bk_getting, bank))
        try {
            val accounts = withContext(Dispatchers.IO) { api.finalize(code) }
            if (accounts.isEmpty()) { step = Step.Failed(context.getString(R.string.bk_no_accounts)); return }
            val db = app.db ?: return
            val next = db.upserting(accounts, app.cloud.currentSession()?.userID, renewing = old)
            app.commit(next); renewing = null
            // the renewed session's last account moved to the new one: free its cap slot so the ledger is exact (idempotent)
            if (old != null && next.bankConnections.none { it.sessionId == old }) try { withContext(Dispatchers.IO) { api.forgetSession(old) } } catch (_: Exception) {}
            val ids = next.bankConnections.filter { c -> accounts.any { it.accountUid == c.accountUid } }.mapNotNull { it.id }
            step = Step.Working(context.getString(R.string.bk_importing, bank))
            val o = runSync(ids)
            step = if (o.failures.isEmpty()) Step.Done(context.getString(R.string.bk_connected, bank, added(o)))
                else Step.Failed(context.getString(R.string.bk_import_stopped, bank, o.failures.joinToString("; ")))
            refreshBalances(); app.autoCategorize()
        } catch (e: Exception) { step = Step.Failed(BankRail.message(e, appName)) }
    }

    /** "Sync now", and the silent launch sync when the data is 6h+ old. */
    suspend fun sync(silently: Boolean = false) {
        if (syncing || connections.isEmpty() || !app.signedIn || app.isDemo) return
        val o = runSync(null)
        if (!silently || o.failures.isNotEmpty()) note = if (o.failures.isEmpty()) added(o) else o.failures.joinToString("\n")
        if (o.connectionsSynced > 0) { refreshBalances(); app.autoCategorize() }
    }

    private suspend fun runSync(ids: List<String>?): BankSync.Outcome {
        syncing = true
        try {
            val db = app.db ?: return BankSync.Outcome(failures = listOf(context.getString(R.string.bk_store)))
            return withContext(Dispatchers.IO) {
                BankSync.run(db, api, app.cloud.currentSession()?.userID, historyDays, ids, fx = { runBlocking { FXRates.current() } }) { f ->
                    runBlocking(Dispatchers.Main) { f(app.db!!).also(app::commit) }
                }.second
            }
        } finally { syncing = false }
    }

    /** G10: the latest balance per account. A failure keeps the cached ones and says so. */
    suspend fun refreshBalances() {
        val db = app.db ?: return
        if (!app.signedIn || app.isDemo) return
        val uids = Savings.accounts(db).mapNotNull { it.accountUid }
        if (uids.isEmpty()) return
        try {
            val got = withContext(Dispatchers.IO) { api.balances(uids) }
            app.db?.let { app.commit(it.settingBalances(got)) }
        } catch (e: Exception) { note = BankRail.message(e, appName) }
    }

    /** Imported transactions stay; the server-side cap slot is freed only with the consent's last account. */
    fun disconnect(id: String) = scope.launch {
        try {
            val db = app.db ?: return@launch
            val forget = BankRail.sessionToForget(id, db.bankConnections)
            app.commit(db.removingBankConnection(id))
            if (forget != null) try { withContext(Dispatchers.IO) { api.forgetSession(forget) } } catch (_: Exception) {}
        } catch (e: Exception) { note = BankRail.message(e, appName) }
    }

    private fun added(o: BankSync.Outcome): String {
        val n = o.addedTransactions + o.addedIncomes
        return if (n == 0) context.getString(R.string.bk_up_to_date) else context.resources.getQuantityString(R.plurals.bk_added, n, n)
    }

    private fun loadPending(): BankRail.PendingConnect? {
        val name = prefs.getString("name", null) ?: return null
        return BankRail.PendingConnect(name, prefs.getLong("at", 0), prefs.getString("renewing", null))
    }
    /** The bank's name, a time and the old session id, nothing personal, so plain preferences. */
    internal fun savePending(p: BankRail.PendingConnect?) = prefs.edit(commit = true) { if (p == null) clear() else { putString("name", p.bankName); putLong("at", p.startedAtMs); if (p.renewing != null) putString("renewing", p.renewing) else remove("renewing") } }
}

/** Flow 02, as one screen: trust (first bank only), sign in if needed, pick the bank, the bank's own pages, back here to finalize and import. */
@Composable
fun ConnectBankFlow(app: JadeApp, m: BankModel, onImport: () -> Unit) {
    val c = Jade.colors
    Dialog(onDismissRequest = { if ((m.step as? BankModel.Step.Working)?.waiting != false) m.close() }, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Column(Modifier.fillMaxSize().background(c.bg).safeDrawingPadding()) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                val busy = (m.step as? BankModel.Step.Working)?.waiting == false
                TextButton({ m.close() }, enabled = !busy) { Text(stringResource(R.string.close)) }
                Text(stringResource(R.string.bk_title), Modifier.weight(1f).padding(end = 64.dp), style = jade(15f, FontWeight.SemiBold), color = c.ink, textAlign = TextAlign.Center)
            }
            when (val s = m.step) {
                BankModel.Step.Trust -> TrustStep(m, onImport)
                BankModel.Step.SignIn -> SignInStep(app, m)
                BankModel.Step.Pick -> if (m.renewing != null) Centered {
                    CircularProgressIndicator(color = c.accent)
                    LaunchedEffect(m.renewing) { m.renew() }
                } else PickStep(m)
                is BankModel.Step.Working -> Centered {
                    CircularProgressIndicator(color = c.accent)
                    Text(s.text, style = jade(14f), color = c.ink2, textAlign = TextAlign.Center)
                    if (s.waiting) TextButton(m::cancelWaiting) { Text(stringResource(R.string.cancel)) }
                }
                is BankModel.Step.Done -> Centered {
                    Text("✓", style = jade(34f), color = c.positive)
                    Text(s.text, style = jade(14f), color = c.ink2, textAlign = TextAlign.Center)
                    Primary(stringResource(R.string.bk_done)) { m.close() }
                }
                is BankModel.Step.Failed -> Centered {
                    Text("!", style = jade(34f, FontWeight.Bold), color = c.warn)
                    Text(s.text, style = jade(14f), color = c.ink2, textAlign = TextAlign.Center)
                    Primary(stringResource(R.string.bk_try_again), m::begin)
                }
            }
        }
    }
}

@Composable
private fun Centered(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().padding(28.dp), verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically), horizontalAlignment = Alignment.CenterHorizontally) { content() }
}

@Composable
private fun Primary(label: String, onClick: () -> Unit) {
    val c = Jade.colors
    Button(onClick, Modifier.fillMaxWidth(), shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = c.accent, contentColor = c.onAccent)) { Text(label, style = jade(15f, FontWeight.SemiBold), modifier = Modifier.padding(vertical = 4.dp)) }
}

@Composable
private fun TrustStep(m: BankModel, onImport: () -> Unit) {
    val c = Jade.colors; val name = stringResource(R.string.app_name)
    var how by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Text(stringResource(R.string.bk_trust, name), style = jade(20f, FontWeight.Bold), color = c.ink)
        for (f in listOf(stringResource(R.string.bk_fact_read, name), stringResource(R.string.bk_fact_licensed), stringResource(R.string.bk_fact_90, name), stringResource(R.string.bk_fact_leave)))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { Text("•", style = jade(14f, FontWeight.Bold), color = c.accent); Text(f, style = jade(14f), color = c.ink2) }
        Primary(stringResource(R.string.bk_continue)) { m.step = m.afterTrust() }
        TextButton({ how = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.bk_how), style = jade(14f, FontWeight.SemiBold), color = c.accent) }
        TextButton({ m.close(); onImport() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.bk_import_instead), style = jade(13f), color = c.ink2, textAlign = TextAlign.Center) }
        TextButton({ m.close() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.bk_not_now), style = jade(14f), color = c.ink3) }
    }
    if (how) AlertDialog(onDismissRequest = { how = false }, title = { Text(stringResource(R.string.bk_how_title)) },
        text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (p in listOf(stringResource(R.string.bk_how_1, name), stringResource(R.string.bk_how_2), stringResource(R.string.bk_how_3), stringResource(R.string.bk_how_4, name))) Text(p, style = jade(14f), color = c.ink2)
        } },
        confirmButton = { TextButton({ how = false }) { Text(stringResource(R.string.bk_back)) } })
}

@Composable
private fun SignInStep(app: JadeApp, m: BankModel) {
    val c = Jade.colors
    LaunchedEffect(app.signedIn) { if (app.signedIn) m.step = BankModel.Step.Pick }
    Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(stringResource(R.string.bk_sign_in_foot, stringResource(R.string.app_name)), style = jade(14f), color = c.ink2)
        AccountSection(app)
    }
}

@Composable
private fun PickStep(m: BankModel) {
    val c = Jade.colors
    LaunchedEffect(m.country) { m.loadBanks() }
    var picking by remember { mutableStateOf(false) }
    val labels = mapOf(90 to R.string.bk_h3, 365 to R.string.bk_h12, 730 to R.string.bk_h24, 1825 to R.string.bk_hmax)
    Column(Modifier.fillMaxSize().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Box {
            TextButton({ picking = true }) { Text(stringResource(R.string.bk_country) + ": " + (BankRail.countries.firstOrNull { it.first == m.country }?.second ?: m.country), style = jade(14f, FontWeight.SemiBold), color = c.accent) }
            DropdownMenu(picking, { picking = false }) { for ((code, name) in BankRail.countries) DropdownMenuItem({ Text(name) }, { m.country = code; picking = false }) }
        }
        Text(stringResource(R.string.bk_history), style = jade(13f, FontWeight.SemiBold), color = c.ink)
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (d in BankSync.historyDays) FilterChip(m.historyDays == d, { m.historyDays = d }, { Text(stringResource(labels.getValue(d))) })
        }
        Text(stringResource(R.string.bk_history_foot, stringResource(R.string.app_name)), style = jade(12f), color = c.ink3)
        OutlinedTextField(m.query, { m.query = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.your_bank)) })
        val list = BankRail.filter(m.banks, m.query)
        when {
            m.loadingBanks -> Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { CircularProgressIndicator(Modifier.size(18.dp), color = c.accent, strokeWidth = 2.dp); Text(stringResource(R.string.bk_loading), style = jade(14f), color = c.ink3) }
            m.listError != null -> { Text(m.listError!!, style = jade(14f), color = c.negative); val s = androidx.compose.runtime.rememberCoroutineScope(); TextButton({ s.launch { m.loadBanks() } }) { Text(stringResource(R.string.bk_try_again)) } }
            list.isEmpty() -> Text(stringResource(R.string.bk_no_match), style = jade(14f), color = c.ink3)
            else -> LazyColumn(Modifier.weight(1f)) {
                items(list, key = { it.name }) { b ->
                    Row(Modifier.fillMaxWidth().clickable { m.connect(b) }.padding(vertical = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(28.dp).background(c.surface, CircleShape), contentAlignment = Alignment.Center) { Text(b.name.take(1).uppercase(), style = jade(13f, FontWeight.SemiBold), color = c.ink2) }
                        Text(b.name, style = jade(15f), color = c.ink)
                    }
                }
            }
        }
    }
}

/** The connected banks, in Settings: what is linked, when it last synced, how long the consent has left, and what you can do about it. */
@Composable
fun BankConnectionsSection(app: JadeApp, db: JadeDB) {
    val c = Jade.colors; val m = app.bank ?: return
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var removing by remember { mutableStateOf<BankConnection?>(null) }
    Text(stringResource(R.string.bk_banks), style = jade(15f, FontWeight.SemiBold), color = c.ink)
    val today = CalendarDay.today()
    for (k in db.bankConnections) Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(listOfNotNull(k.bankName ?: stringResource(R.string.your_bank), k.ibanMasked?.takeIf { it.isNotEmpty() }).joinToString("  "), style = jade(15f, FontWeight.SemiBold), color = c.ink)
            val until = k.validUntil?.let(CalendarDay::ofIso)?.let { it.serial - today.serial }
            val parts = listOfNotNull(k.lastSynced?.let { stringResource(R.string.bk_synced, it.take(10)) } ?: stringResource(R.string.bk_never), until?.let { if (it > 0) stringResource(R.string.bk_consent_left, it) else stringResource(R.string.bk_consent_out) })
            Text(parts.joinToString(" · "), style = jade(12f), color = c.ink3)
        }
        TextButton({ removing = k }) { Text(stringResource(R.string.bk_disconnect), color = c.negative) }
    }
    if (db.bankConnections.isNotEmpty()) TextButton({ scope.launch { m.sync() } }, enabled = !m.syncing && app.signedIn) { Text(stringResource(if (m.syncing) R.string.bk_syncing else R.string.bk_sync_now)) }
    TextButton(m::begin) { Text(stringResource(if (db.bankConnections.isEmpty()) R.string.bk_title else R.string.bk_add)) }
    when {
        m.note != null -> Text(m.note!!, style = jade(12f), color = c.ink3)
        db.bankConnections.isNotEmpty() && !app.signedIn -> Text(stringResource(R.string.bk_sign_in_again), style = jade(12f), color = c.ink3)
    }
    removing?.let { r -> AlertDialog(onDismissRequest = { removing = null }, title = { Text(stringResource(R.string.bk_disconnect_q, r.bankName ?: stringResource(R.string.your_bank))) }, text = { Text(stringResource(R.string.bk_disconnect_note)) },
        confirmButton = { TextButton({ removing = null; r.id?.let(m::disconnect) }) { Text(stringResource(R.string.bk_disconnect), color = c.negative) } },
        dismissButton = { TextButton({ removing = null }) { Text(stringResource(R.string.cancel)) } }) }
}
