package app.finly.mobile

import androidx.compose.foundation.layout.heightIn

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
import jade.core.unhidingLoansAndRepayments
import jade.core.closingPastCycles
import jade.core.cycleHistory
import jade.core.moodLog
import jade.core.recapCheckin
import jade.core.settingRecapCheckin
import jade.core.savingMood
import androidx.fragment.app.FragmentActivity
import jade.core.enabledModules
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.navigationBarsPadding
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
        noLoginFlag = intent.getBooleanExtra("jade_no_login", false); showLoginFlag = debugBuild(this) && intent.getBooleanExtra("jade_login", false); LoginScenery.forced = if (debugBuild(this)) intent.getStringExtra("jade_season") else null
        // debug: the in-memory demo over any store, which it never touches, so a screen can be run without the real data
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0 && intent.getBooleanExtra("jade_demo", false)) lifecycleScope.launch { a.open(withContext(Dispatchers.Default) { Demo.started(CalendarDay.today()) }, demo = true) }
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) intent.getStringExtra("jade_stock")?.let { a.stock = it }   // opens the sheet on a public ticker; writes nothing
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE == 0 || !intent.getBooleanExtra("jade_demo_treat", false)) return
        a.treat = jade.core.Treat.clean(jade.core.Treat.Raw("A slice at Pizza Mari", "🍕", 4.5, "you keep going back to Pizza Mari", "eating_out"), jade.core.Treat.Ask(120, 10.0, emptyList()))
    }

    override fun onNewIntent(intent: android.content.Intent) { super.onNewIntent(intent); takeLink(intent) }

    private var seenRevision = 0
    override fun onStop() { super.onStop(); if (!isChangingConfigurations) { BackgroundWork.appOpen.set(false); seenRevision = BackgroundWork.revision.get(); backgroundedAt = System.currentTimeMillis(); reschedule() } }
    override fun onStart() {
        super.onStart()
        if (LockPolicy.relock(lock.enabled, lock.canAuthenticate, backgroundedAt, System.currentTimeMillis())) lock.locked = true
        backgroundedAt = null
        BackgroundWork.appOpen.set(true)
        val a = app
        if (a != null && !a.isDemo && BackgroundWork.revision.get() != seenRevision) {
            // the worker wrote while the app was away: the copy held here is older than the file
            val dir = noBackupFilesDir; lifecycleScope.launch(Dispatchers.Default) { try { DeviceStore(dir, KeystoreSecretStore(dir)).load()?.let { d -> withContext(Dispatchers.Main) { a.open(d) } } } catch (_: Exception) {} }
        }
        if (a != null) lifecycleScope.launch { a.market.sweep(a, applicationContext) }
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
        BackgroundWork.schedule(applicationContext)
        lock.locked = LockPolicy.lockedAtLaunch(lock.enabled, lock.canAuthenticate)
        Appearance.load(applicationContext)
        setContent { JadeTheme(Appearance.dark()) { if (lock.locked) LockScreen(lock) else JadeRoot(store, lock) { app = it; demoTreat(it); pendingLink?.let { l -> it.prefill = l; pendingLink = null }; pendingBank?.let { b -> it.bankReturn = b; pendingBank = null }; pendingLogin?.let { l -> it.loginReturn = l; pendingLogin = null } } }
        takeLink(intent) }
    }
}

/** Debug only: `--ez jade_no_login true` passes the front door, for driving screens. */
internal var noLoginFlag = false
/** Debug only: `--ez jade_login true` shows the front door to a signed-in phone, so it can be looked at without signing out. */
internal var showLoginFlag = false
internal fun noLogin(c: android.content.Context) = noLoginFlag && debugBuild(c)

private const val NOHIDDEN = "jade.nohidden.v1"
private const val RECAP_SEEN = "finly_recap_seen"
private const val TREE_NET = "jade.treeNet.v1"   // the last-total key TREE_HEALTH replaced (2026-11-07); only ever removed now
private const val TREE_HEALTH = "jade.treeHealth.v1"   // last health (2026-11-07 to 2026-11-25); only ever removed now
private const val TREE_CASH = "jade.treeCash.v1"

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

    fun open(d: JadeDB, demo: Boolean = false) {
        if (isDemo && !demo) return   // a store finishing its load never replaces a demo already up
        db = d; isDemo = demo
        cloud.demo = if (demo) ({ name, body -> jade.core.DemoAI.answer(name, body, CalendarDay.today()).toString() }) else null
    }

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

    suspend fun clear() { withContext(Dispatchers.Default) { saving.withLock { store.clear() } }; prefs.edit { remove(RECAP_SEEN); remove(TREE_NET); remove(TREE_HEALTH); remove(TREE_CASH) }; onCleared(); recap = null; treat = null; treatAsked = false; db = null; isDemo = false }
    fun leaveDemo() { recap = null; treat = null; demoSeen = null; db = null; isDemo = false; cloud.demo = null; market.discover = null; market.series.clear(); market.fund.clear(); market.quotes.clear(); market.reads.clear() }

    /**
     * Cash (bank + other savings) against last visit's, so the tree grows once (from the returned last health) or says a kind
     * word when it shrank. Cash, not health or the total: a raise that lifts the goal is not shrinking, stocks alone are not
     * saving (X17, 2026-11-25). A new key, so an upgrading user's first visit says nothing. Cleared with the store; the demo keeps none.
     */
    fun treeChange(h: jade.core.Savings.Health, currency: String?): Pair<jade.core.SavingsTree.Change, Double?> {
        if (isDemo) return jade.core.SavingsTree.Change.first to null
        val last = prefs.getString(TREE_CASH, null)?.toDoubleOrNull()
        prefs.edit { putString(TREE_CASH, jade.core.JSNumber.toFixed(h.net, 2)); remove(TREE_NET); remove(TREE_HEALTH) }
        return jade.core.SavingsTree.change(last, h.net, currency) to last?.let { if (h.target > 0) (it / h.target).coerceIn(0.0, 1.0) else 0.0 }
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
    /** C2: a category the USER set, offered to the crowd. Filtered on the phone and again on the server; needs the account and the name model. */
    fun contribute(items: List<Pair<String, String>>) {
        val d = db ?: return; val names = ask?.names
        if (isDemo || !signedIn || names?.state != NameModel.State.ready || items.isEmpty()) return
        scope.launch(Dispatchers.IO) { try { val t = names.tagger(); jade.core.Crowd.contribute(items, d, cloud, t::persons) } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { } }
    }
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

    /** A chip the Money tab should open on, then forgets. */
    var moneyPick by mutableStateOf<String?>(null)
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
        if (isDemo) {   // the canned one, and no cooldown or tag follows the user out of the demo
            if (!treatAsked) { treatAsked = true; val today = CalendarDay.today(); jade.core.Treat.ask(d, null, today, System.currentTimeMillis().toDouble())?.let { a -> treat = jade.core.Treat.parse(cloud.invoke("suggest-treat", a.body), a) } }
            return
        }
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

    /** D-founder-26: once per device, un-hide what the old rules hid without a reason the user can see (Swift `repairHiddenMoney`). */
    suspend fun repairHiddenMoney() {
        val d = db ?: return
        if (isDemo || prefs.getBoolean(NOHIDDEN, false)) return
        val fixed = withContext(Dispatchers.Default) { d.unhidingLoansAndRepayments() }
        if (db !== d) return   // the user wrote meanwhile: the next open repairs it
        if (!fixed.plaintext.contentEquals(d.plaintext)) commit(fixed)
        prefs.edit { putBoolean(NOHIDDEN, true) }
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
            now.moodLog.firstOrNull { it.cycle == r.start }?.mood, now.recapCheckin(r.start), Recap.harvest(r, cur, now.profile?.currency), jade.core.Savings.health(now).h)
        scope.launch { recapProse(r) }
    }
    /** D8: fetched while the recap already plays, signed in with the name model only, no prompt over a recap. A gate, an error or offline shows nothing. One a week free, shared with the cycle check. */
    private suspend fun recapProse(r: jade.core.CycleRecord) {
        val d = db ?: return
        if (d.recapCheckin(r.start) != null) return
        val names = ask?.names
        if (!isDemo && (!signedIn || names?.state != NameModel.State.ready)) return
        val ctx = jade.core.AskContext.build(d, CalendarDay.today()) ?: return
        val text = try {
            val tagger = if (isDemo) null else names!!.tagger()
            val raw = withContext(Dispatchers.IO) { jade.core.AskApi(cloud).ask(jade.core.checkinQuestion(r.start, r.end), emptyList(), ctx, d, { s -> tagger?.persons(s) ?: emptyList() }, jade.core.CycleSummary.KIND) }
            jade.core.CycleSummary.clean(raw)
        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { return }
        if (text.isEmpty()) return
        db?.let { commit(it.settingRecapCheckin(text, r.start)) }
        if (recap?.id == r.start) recap = recap?.copy(prose = text)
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
    // leaving the demo: back to the real store if there is one, so onboarding can never start over it
    LaunchedEffect(db == null, boot) { if (db == null && boot == Boot.Ready && !importing) try { withContext(Dispatchers.Default) { store.load() }?.let { app.open(it) } } catch (_: Exception) {} }
    val inApp = db != null && !importing && !app.pendingOnboarding && (app.signedIn || app.isDemo || noLogin(context))
    val bank = remember { BankModel(app, context.applicationContext, scope, appName).also { app.bank = it } }
    val ask = remember { AskModel(app, context.applicationContext, scope, appName).also { app.ask = it } }
    app.sortFailed = stringResource(R.string.so_failed); app.sortNeeds = stringResource(R.string.so_needs, appName); app.sortChange = stringResource(R.string.so_change)
    LaunchedEffect(inApp, app.isDemo) { if (inApp) { app.convertForeign(); app.closeCycles(); app.repairHiddenMoney(); if (jade.core.BankRail.isStale(bank.connections, java.time.Instant.now())) bank.sync(silently = true) } }
    LaunchedEffect(app.loginReturn) { app.loginReturn?.let { url -> app.loginReturn = null; GoogleLogin.finish(context.applicationContext, app, url) } }
    LaunchedEffect(inApp, app.bankReturn) { if (inApp && !app.isDemo) app.bankReturn?.let { app.bankReturn = null; bank.receive(it) } }
    LaunchedEffect(inApp, app.db) { if (inApp) app.treatCheck(TreatStore(context)) }
    Box(Modifier.fillMaxSize().background(c.bg)) {
        when {
            // A4 and the front door: no session means this and nothing else, at once, while the store opens behind it
            (!app.signedIn || showLoginFlag) && !app.isDemo && !app.pendingOnboarding && !noLogin(context) -> LoginScreen(app) { scope.launch { app.open(withContext(Dispatchers.Default) { Demo.started(CalendarDay.today()) }, demo = true) } }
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

private enum class Tab { overview, money, invest, chats, settings }

@Composable
private fun MainTabs(app: JadeApp, db: JadeDB, store: DeviceStore, lock: AppLock, onImport: () -> Unit) {
    val c = Jade.colors
    var tab by rememberSaveable { mutableStateOf(Tab.overview) }
    LaunchedEffect(app.prefill, app.statementOnArrival) { if (app.prefill != null || app.statementOnArrival) tab = Tab.overview }
    LaunchedEffect(app.moneyPick) { if (app.moneyPick != null) tab = Tab.money }
    val mods = db.enabledModules
    val items = buildList {
        add(TabItem(Tab.overview.name, stringResource(R.string.tab_overview), tabOverview)); add(TabItem(Tab.money.name, stringResource(R.string.tab_money), tabMoney))
        if (mods.any { it in investModules }) add(TabItem(Tab.invest.name, stringResource(R.string.tab_invest), tabInvest))
        add(TabItem(Tab.chats.name, stringResource(R.string.as_chats), tabChats)); add(TabItem(Tab.settings.name, stringResource(R.string.tab_settings), tabSettings))
    }
    val holder = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    val asking = tab == Tab.overview
    CompositionLocalProvider(LocalTabInset provides if (asking) 170.dp else 110.dp, LocalPageTop provides { if (app.isDemo) DemoBanner(onLeave = app::leaveDemo) }) {
        Box(Modifier.fillMaxSize().background(c.bg)) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                androidx.compose.animation.AnimatedContent(tab, Modifier.weight(1f), transitionSpec = {
                    (androidx.compose.animation.fadeIn(androidx.compose.animation.core.tween(220, 40)) + androidx.compose.animation.slideInVertically(androidx.compose.animation.core.tween(320, easing = androidx.compose.animation.core.CubicBezierEasing(0.22f, 1f, 0.36f, 1f))) { it / 40 }) togetherWith androidx.compose.animation.fadeOut(androidx.compose.animation.core.tween(120))
                }, label = "tabs") { t ->
                    holder.SaveableStateProvider(t.name) {
                        when (t) {
                            Tab.overview -> OverviewScreen(app, db, onImport, onSeeAll = { app.moneyPick = "history" })
                            Tab.money -> ModulesScreen(app, db, listOf("history") + moneyModules)
                            Tab.invest -> ModulesScreen(app, db, investModules)
                            Tab.chats -> app.ask?.let { m -> Column(Modifier.fillMaxSize().padding(tabBottom())) { Box(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) { PageTitle(stringResource(R.string.as_chats)) }; ChatsPage(app, m) } }
                            Tab.settings -> SettingsScreen(app, db, lock, onImport)
                        }
                    }
                }
            }
            Column(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 16.dp).padding(bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                app.notice?.let { n ->
                    LaunchedEffect(n) { kotlinx.coroutines.delay(8000); app.notice = null }
                    Text(n, Modifier.fillMaxWidth().background(c.surface, androidx.compose.foundation.shape.RoundedCornerShape(16.dp)).padding(horizontal = 16.dp, vertical = 10.dp), style = jade(13f), color = c.ink2)
                }
                androidx.compose.animation.AnimatedVisibility(asking, enter = androidx.compose.animation.fadeIn() + androidx.compose.animation.expandVertically(), exit = androidx.compose.animation.fadeOut() + androidx.compose.animation.shrinkVertically()) {
                    FloatingSearch(stringResource(R.string.as_bar, stringResource(R.string.app_name))) { app.ask?.open = true }
                }
                FloatingTabBar(items, tab.name) { tab = Tab.valueOf(it) }
            }
        }
    }
}

/** On top of every tab while the demo runs: what this is, and the one way back out. */
@Composable
private fun DemoBanner(onLeave: () -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.demo_tag), style = jade(11f, FontWeight.Bold), color = c.warn,
            modifier = Modifier.background(c.warn.copy(alpha = 0.18f), CircleShape).padding(horizontal = 7.dp, vertical = 3.dp))
        Text(stringResource(R.string.demo_note), Modifier.weight(1f), style = jade(13f, FontWeight.Medium), color = c.warn, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        Text(stringResource(R.string.demo_leave), Modifier.bounceClick(to = 0.95f, onClick = onLeave).padding(vertical = 8.dp), style = jade(13f, FontWeight.SemiBold), color = c.accent)
    }
}
