package app.finly.mobile

import android.content.SharedPreferences
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import androidx.lifecycle.lifecycleScope
import jade.core.CalendarDay
import jade.core.afterInsert
import jade.core.settingTreatOK
import jade.core.CategoryLabels
import jade.core.Demo
import jade.core.DeviceStore
import jade.core.JadeDB
import jade.core.LockPolicy
import jade.core.Money
import jade.core.Recap
import jade.core.applyingCardBills
import jade.core.closingPastCycles
import jade.core.cycleHistory
import jade.core.moodLog
import jade.core.recapCheckin
import jade.core.savingMood
import androidx.fragment.app.FragmentActivity
import jade.core.enabledModules
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

class MainActivity : FragmentActivity() {
    private val lock by lazy { AppLock(this) }
    private var backgroundedAt: Long? = null
    private var app: JadeApp? = null

    /** H4: on every return to the app and on leaving it. */
    private fun reschedule() {
        val c = applicationContext; JadeWidget.refresh(c)
        val a = app ?: return; val d = a.db; val demo = a.isDemo; lifecycleScope.launch(Dispatchers.Default) { NudgeScheduler.reschedule(c, d, demo) }
    }

    private var pendingLink: jade.core.ExpenseLink? = null
    private var pendingBank: String? = null
    private var pendingLogin: String? = null
    private fun takeLink(i: android.content.Intent?) {
        val u = i?.data ?: return
        if (u.host?.lowercase() == "login-callback") { app?.let { it.loginReturn = u.toString() } ?: run { pendingLogin = u.toString() }; return }
        if (u.host?.lowercase() == "bank-callback") { app?.let { it.bankReturn = u.toString() } ?: run { pendingBank = u.toString() }; return }
        val q = u.queryParameterNames.associateWith { u.getQueryParameter(it) ?: "" }
        val l = jade.core.ExpenseLink.parse(u.scheme, u.host, q, app?.db?.profile?.currency) ?: return
        app?.let { it.prefill = l } ?: run { pendingLink = l }
    }
    /** Debug builds: no model answers yet, so `--ez jade_demo_treat true` shows a canned one, through the same sanitiser. */
    private fun demoTreat(a: JadeApp) {
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) intent.getStringExtra("jade_stock")?.let { a.stock = it }   // opens the sheet on a public ticker; writes nothing
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE == 0 || !intent.getBooleanExtra("jade_demo_treat", false)) return
        a.treat = jade.core.Treat.clean(jade.core.Treat.Raw("A slice at Pizza Mari", "🍕", 4.5, "you keep going back to Pizza Mari", "eating_out"), jade.core.Treat.Ask(120, 10.0, emptyList()))
    }

    override fun onNewIntent(intent: android.content.Intent) { super.onNewIntent(intent); takeLink(intent) }

    override fun onStop() { super.onStop(); if (!isChangingConfigurations) { backgroundedAt = System.currentTimeMillis(); reschedule() } }
    override fun onStart() {
        super.onStart()
        if (LockPolicy.relock(lock.enabled, lock.canAuthenticate, backgroundedAt, System.currentTimeMillis())) lock.locked = true
        backgroundedAt = null
        reschedule()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        jade.core.Money.locale = resources.configuration.locales[0]
        jade.core.L10n.language = if (resources.configuration.locales[0].language == "de") "de" else "en"
        // noBackupFilesDir: Jade's own state, in the one directory Android's backup never copies.
        val dir = noBackupFilesDir
        val store = DeviceStore(dir, KeystoreSecretStore(dir))
        lock.locked = LockPolicy.lockedAtLaunch(lock.enabled, lock.canAuthenticate)
        setContent { JadeTheme { if (lock.locked) LockScreen(lock) else JadeRoot(store, lock) { app = it; demoTreat(it); pendingLink?.let { l -> it.prefill = l; pendingLink = null }; pendingBank?.let { b -> it.bankReturn = b; pendingBank = null }; pendingLogin?.let { l -> it.loginReturn = l; pendingLogin = null } } }
        takeLink(intent) }
    }
}

private const val RECAP_SEEN = "finly_recap_seen"
private const val TREE_NET = "jade.treeNet.v1"

private sealed interface Boot {
    data object Loading : Boot
    data object NoStore : Boot
    data object Unreadable : Boot
    data object Ready : Boot
}

/** The one place the store is written. The screen shows the new DB at once; saves run in order, off the main thread. The demo saves nothing. */
class JadeApp(private val store: DeviceStore, private val scope: CoroutineScope, private val prefs: SharedPreferences, private val appName: String, val cloud: jade.core.CloudClient, private val onCleared: () -> Unit = {}) {
    var db by mutableStateOf<JadeDB?>(null)
        private set
    var isDemo by mutableStateOf(false)
        private set
    var saveFailed by mutableStateOf(false)
        private set
    private val saving = Mutex()

    fun open(d: JadeDB, demo: Boolean = false) { db = d; isDemo = demo }

    fun commit(d: JadeDB) {
        db = d
        if (isDemo) return
        scope.launch(Dispatchers.Default) {
            saving.withLock { saveFailed = try { store.save(d); false } catch (_: Exception) { true } }
        }
    }

    /** The first write of a new device: a fresh secret, the empty store, then the profile. The root keeps onboarding up until its last card is done. */
    suspend fun createWith(build: (JadeDB) -> JadeDB) {
        pendingOnboarding = true
        open(withContext(Dispatchers.Default) { saving.withLock { val e = store.createEmpty(); build(e).also { store.save(it) } } })
    }
    var pendingOnboarding by mutableStateOf(false)
        private set
    fun finishOnboarding() { pendingOnboarding = false }
    /** Onboarding's "by hand" door: the add sheet opens once the app is up. */
    var addOnArrival by mutableStateOf(false)

    suspend fun clear() { withContext(Dispatchers.Default) { saving.withLock { store.clear() } }; prefs.edit { remove(RECAP_SEEN); remove(TREE_NET) }; onCleared(); recap = null; treat = null; treatAsked = false; db = null; isDemo = false }
    fun leaveDemo() { recap = null; treat = null; demoSeen = null; db = null; isDemo = false }

    /** Whether the net position rose since last seen, so a rise is celebrated once. One number, cleared with the store; the demo keeps none. */
    fun treeGrew(total: Double): Boolean {
        if (isDemo) return false
        val last = prefs.getString(TREE_NET, null)?.toDoubleOrNull()
        prefs.edit { putString(TREE_NET, jade.core.JSNumber.toFixed(total, 2)) }
        return last != null && total > last + 0.5
    }

    /** Flow 02. Held here so a return from the bank reaches it from anywhere, once the store is open. */
    var bank: BankModel? = null
    var ask: AskModel? = null
    val market by lazy { MarketCache(this) }
    /** The stock sheet's symbol. */
    var stock by mutableStateOf<String?>(null)
    var bankReturn by mutableStateOf<String?>(null)
    /** The trust screen's escape: the add sheet's statement door, on Overview. */
    var statementOnArrival by mutableStateOf(false)

    /** One passing sentence above the Ask bar. */
    var notice by mutableStateOf<String?>(null)
    /** Outlives the dialog that started the work. */
    val backgroundScope get() = scope
    /** C3: after an import or a sync, and from Find & edit's button (`byHand`, which says so when nothing could be done). A failure otherwise says nothing: the review card and Find & edit still do it by hand. */
    suspend fun autoCategorize(byHand: Boolean = false) {
        val d = db ?: return
        if (isDemo || jade.core.Categorize.pending(d).isEmpty() && !byHand) return
        val names = ask?.names
        val tagger = if (signedIn && names?.state == NameModel.State.ready) try { names.tagger() } catch (_: Exception) { null } else null
        val out = try { withContext(Dispatchers.IO) { jade.core.Categorize.run(d, if (signedIn) cloud else null, tagger?.let { it::persons }) } } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { if (byHand) notice = sortFailed; return }
        if (out == null) { if (byHand) notice = if (tagger == null) sortNeeds else sortFailed; return }
        if (db !== d) return   // the user wrote meanwhile: never overwrite that; the next import or button sorts it
        commit(out.first); notice = out.second.sentence(appName) + " " + sortChange
    }
    var sortFailed = ""; var sortNeeds = ""; var sortChange = ""

    /** A5: an expense link waiting for the add sheet. */
    var prefill by mutableStateOf<jade.core.ExpenseLink?>(null)
    var recap by mutableStateOf<PendingRecap?>(null)
        private set
    /** The web's `finly_recap_seen`: a date, nothing personal, so plain preferences. The demo keeps its own, so playing it never hides a real recap. */
    private var demoSeen: String? = null
    private val recapSeen get() = if (isDemo) demoSeen else prefs.getString(RECAP_SEEN, null)

    /** Flow 06: close every cycle that ended since the last open, then show exactly ONE recap, the most recent. Local and free. */
    /** A7: rows stored in another currency, in the base one, then the exclude rules and debt links, as after any insert. Rates are asked for only when such a row exists. Returns how many changed. */
    suspend fun convertForeign(): Int {
        val d = db ?: return 0
        if (isDemo || !jade.core.FXConvert.hasForeign(d)) return 0
        val live = FXRates.current()
        val now = db ?: return 0
        val (out, n) = withContext(Dispatchers.Default) { jade.core.FXConvert.normalizing(now, live).let { (o, c) -> (if (c > 0) o.afterInsert(CalendarDay.today()) else o) to c } }
        if (db !== now) return 0   // the user wrote meanwhile: never overwrite that; the next open converts it
        if (n > 0) commit(out)
        return n
    }

    var signedIn by mutableStateOf(cloud.currentSession() != null)
    var loginReturn by mutableStateOf<String?>(null)

    /** D6: the treat on show, this launch only. */
    var treat by mutableStateOf<jade.core.Treat.Suggestion?>(null)
    private var treatAsked = false

    /** On every change: first the guilt-free tag (one row, once per treat), then, once a launch, whether a treat is earned. Showing one arms the 7-day cooldown. */
    suspend fun treatCheck(store: TreatStore) {
        var d = db ?: return
        if (isDemo) return
        var rec = store.load()
        jade.core.Treat.absolution(rec, d.transactions)?.let { id ->
            rec = rec!!.copy(tagged = id); store.save(rec!!)   // mark first: never tag twice
            d = d.settingTreatOK(id); commit(d)
        }
        if (treatAsked) return
        treatAsked = true
        val today = CalendarDay.today(); val now = System.currentTimeMillis().toDouble()
        val ask = withContext(Dispatchers.Default) { jade.core.Treat.ask(d, rec, today, now) } ?: return
        val found = withContext(Dispatchers.IO) { TreatModel.suggest(cloud, d, ask) } ?: return
        store.save(jade.core.Treat.Record(now, jade.core.CycleBounds.offset(0, d.cycleRule, today).start.iso, found.category, ask.cap))
        treat = found
    }

    suspend fun closeCycles() {
        val d = db ?: return
        val now = withContext(Dispatchers.Default) { d.applyingCardBills().closingPastCycles(CalendarDay.today()) }
        if (db !== d) return   // the user wrote meanwhile: never overwrite that; the next open closes it
        if (!now.plaintext.contentEquals(d.plaintext)) commit(now)
        val history = now.cycleHistory
        val r = Recap.pending(history, recapSeen) ?: return
        val cur = Money.symbol(now.profile?.currency)
        recap = PendingRecap(r.start, Recap.cards(r, history, now.transactions, cur, appName) { CategoryLabels.label(it, now.customCategories) },
            now.moodLog.firstOrNull { it.cycle == r.start }?.mood, now.recapCheckin(r.start), Recap.harvest(r, cur, now.profile?.currency))
    }
    fun saveMood(v: Int) { val r = recap ?: return; db?.let { commit(it.savingMood(v, r.id, CalendarDay.today())) }; recap = r.copy(mood = v) }
    /** Leaving mid-way counts as seen. */
    fun recapDone() {
        val id = recap?.id ?: return
        if (isDemo) demoSeen = id else prefs.edit { putString(RECAP_SEEN, id) }
        recap = null
    }
}

@Composable
private fun JadeRoot(store: DeviceStore, lock: AppLock, onApp: (JadeApp) -> Unit) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val appName = stringResource(R.string.app_name)
    val app = remember { JadeApp(store, scope, context.getSharedPreferences("jade.recap", 0), appName, jade.core.CloudClient(jade.core.SupabaseConfig.production, KeystoreSessionStore(context.noBackupFilesDir)), onCleared = { NudgeScheduler.removePending(context); NudgePrefs(context).clear(); SetupStore(context).clear(); TreatStore(context).clear() }) }
    LaunchedEffect(app) { onApp(app) }
    var boot by remember { mutableStateOf<Boot>(Boot.Loading) }
    var importing by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        // 150,000 PBKDF2 rounds: off the main thread.
        boot = withContext(Dispatchers.Default) {
            try { store.load()?.let { app.open(it); Boot.Ready } ?: Boot.NoStore } catch (_: Exception) { Boot.Unreadable }
        }
    }
    val db = app.db
    val inApp = db != null && !importing && !app.pendingOnboarding
    val bank = remember { BankModel(app, context.applicationContext, scope, appName).also { app.bank = it } }
    val ask = remember { AskModel(app, context.applicationContext, scope, appName).also { app.ask = it } }
    app.sortFailed = stringResource(R.string.so_failed); app.sortNeeds = stringResource(R.string.so_needs, appName); app.sortChange = stringResource(R.string.so_change)
    LaunchedEffect(inApp, app.isDemo) { if (inApp) { app.convertForeign(); app.closeCycles(); if (jade.core.BankRail.isStale(bank.connections, java.time.Instant.now())) bank.sync(silently = true) } }
    LaunchedEffect(app.loginReturn) { app.loginReturn?.let { url -> app.loginReturn = null; GoogleLogin.finish(context.applicationContext, app, url) } }
    LaunchedEffect(inApp, app.bankReturn) { if (inApp && !app.isDemo) app.bankReturn?.let { app.bankReturn = null; bank.receive(it) } }
    LaunchedEffect(inApp, app.db) { if (inApp) app.treatCheck(TreatStore(context)) }
    Box(Modifier.fillMaxSize().background(c.bg)) {
        when {
            boot == Boot.Loading -> {}
            (db == null && !importing && boot != Boot.Unreadable) || app.pendingOnboarding -> Box(Modifier.safeDrawingPadding()) {
                OnboardingScreen(app, onImport = { importing = true },
                    onDemo = { scope.launch { app.open(withContext(Dispatchers.Default) { Demo.started(CalendarDay.today()) }, demo = true) } })
            }
            db == null || importing -> Box(Modifier.safeDrawingPadding()) {
                ImportScreen(store, unreadable = boot == Boot.Unreadable && db == null, onBack = if (boot != Boot.Unreadable || db != null) ({ importing = false }) else null) { importing = false; app.open(it) }
            }
            else -> MainTabs(app, db, store, lock) { importing = true }
        }
        if (inApp) app.recap?.let { RecapScreen(it, app::saveMood, app::recapDone) }
        if (inApp && !app.isDemo && bank.open) ConnectBankFlow(app, bank) { app.statementOnArrival = true }
        if (inApp && ask.open) AskScreen(app, ask)
        if (inApp) app.stock?.let { sym -> StockSheet(app, sym) { app.stock = null } }
    }
}

private enum class Tab { overview, history, money, invest, settings }

@Composable
private fun MainTabs(app: JadeApp, db: JadeDB, store: DeviceStore, lock: AppLock, onImport: () -> Unit) {
    val c = Jade.colors
    var tab by rememberSaveable { mutableStateOf(Tab.overview) }
    LaunchedEffect(app.prefill, app.statementOnArrival) { if (app.prefill != null || app.statementOnArrival) tab = Tab.overview }
    Scaffold(
        containerColor = c.bg,
        bottomBar = { Column {
            app.notice?.let { n ->
                LaunchedEffect(n) { kotlinx.coroutines.delay(8000); app.notice = null }
                Text(n, Modifier.fillMaxWidth().background(c.surface).padding(horizontal = 16.dp, vertical = 8.dp), style = jade(13f), color = c.ink2)
            }
            AskBarButton { app.ask?.open = true }
            NavigationBar(containerColor = c.surface) {
                val mods = db.enabledModules
                buildList {
                    add(Triple(Tab.overview, Icons.Filled.Home, R.string.tab_overview)); add(Triple(Tab.history, Icons.Filled.DateRange, R.string.tab_history))
                    if (mods.any { it in moneyModules }) add(Triple(Tab.money, Icons.Filled.ShoppingCart, R.string.tab_money))
                    if (mods.any { it in investModules }) add(Triple(Tab.invest, Icons.Filled.Star, R.string.tab_invest))
                    add(Triple(Tab.settings, Icons.Filled.Settings, R.string.tab_settings))
                }.forEach { (t, icon, label) ->
                    NavigationBarItem(tab == t, { tab = t }, { Icon(icon, null) }, label = { Text(stringResource(label), style = jade(11f, FontWeight.Medium)) })
                }
            }
        } },
    ) { inner ->
        Column(Modifier.fillMaxSize().padding(bottom = inner.calculateBottomPadding()).statusBarsPadding()) {
            if (app.isDemo) DemoBanner(onLeave = app::leaveDemo)
            when (tab) {
                Tab.overview -> OverviewScreen(app, db, onImport, onSeeAll = { tab = Tab.history })
                Tab.history -> HistoryScreen(app, db)
                Tab.money -> ModulesScreen(app, db, moneyModules)
                Tab.invest -> ModulesScreen(app, db, investModules)
                Tab.settings -> SettingsScreen(app, db, lock, onImport)
            }
        }
    }
}

/** On top of every tab while the demo runs: what this is, and the one way back out. */
@Composable
private fun DemoBanner(onLeave: () -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().background(c.warn.copy(alpha = 0.10f)).padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.demo_tag), style = jade(11f, FontWeight.Bold), color = c.warn,
            modifier = Modifier.background(c.warn.copy(alpha = 0.18f), CircleShape).padding(horizontal = 7.dp, vertical = 3.dp))
        Text(stringResource(R.string.demo_note), style = jade(12f, FontWeight.Medium), color = c.warn, maxLines = 1)
        Spacer(Modifier.weight(1f))
        TextButton(onLeave) { Text(stringResource(R.string.demo_leave), style = jade(12f, FontWeight.SemiBold), color = c.accent) }
    }
}
