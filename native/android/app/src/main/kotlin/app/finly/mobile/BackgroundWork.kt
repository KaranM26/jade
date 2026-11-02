package app.finly.mobile

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import jade.core.BankApi
import jade.core.BankRail
import jade.core.BankSync
import jade.core.CloudClient
import jade.core.DeviceStore
import jade.core.Invest
import jade.core.MarketApi
import jade.core.Modules
import jade.core.PriceTargets
import jade.core.SupabaseConfig
import jade.core.holdings
import jade.core.markingFired
import jade.core.priceTargets
import kotlinx.coroutines.runBlocking
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Bank refresh and rung B's sweep while the app is closed, WorkManager in place of BGAppRefreshTask. The same calls as in the foreground: public tickers, no target price, and the bank's own rows.
 * Never runs over an open app, whose copy of the store is the one being written; the app reloads when it returns if this wrote meanwhile.
 */
object BackgroundWork {
    private const val NAME = "jade-refresh"
    val appOpen = AtomicBoolean(false)
    val revision = AtomicInteger(0)
    /** Enqueued once per launch; KEEP leaves a running schedule alone. */
    fun schedule(ctx: Context) {
        val r = PeriodicWorkRequestBuilder<RefreshWorker>(6, TimeUnit.HOURS).setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build()
        WorkManager.getInstance(ctx).enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.KEEP, r)
    }
    fun cancel(ctx: Context) { WorkManager.getInstance(ctx).cancelUniqueWork(NAME) }
}

class RefreshWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        if (BackgroundWork.appOpen.get()) return Result.success()
        val c = applicationContext; val dir = c.noBackupFilesDir
        val store = DeviceStore(dir, KeystoreSecretStore(dir))
        val cloud = CloudClient(SupabaseConfig.production, KeystoreSessionStore(dir))
        try {
            var db = store.load() ?: return Result.success()
            val session = cloud.currentSession() ?: return Result.success()
            var wrote = false
            if (db.bankConnections.isNotEmpty() && BankRail.isStale(db.bankConnections, java.time.Instant.now())) {
                val before = db
                db = BankSync.run(db, BankApi(cloud), session.userID, BankSync.DEFAULT_HISTORY_DAYS, null, fx = { runBlocking { FXRates.current() } }) { f -> f(db).also { db = it } }.first
                wrote = !db.plaintext.contentEquals(before.plaintext)
            }
            val prefs = PriceAlertPrefs(c); val now = System.currentTimeMillis().toDouble()
            if (Modules.PHONE_TIER == "max" && PriceTargets.effective(prefs.storedRung, PriceAlertPrefs.background(c)) == PriceTargets.Rung.B) {
                val api = MarketApi(cloud); var hits = emptyList<PriceTargets.Hit>()
                val res = PriceTargets.sweep(PriceTargets.SweepIO(now, { db.priceTargets }, { s -> try { api.quotes(s).mapValues { it.value.price } } catch (_: Exception) { emptyMap() } },
                    { h -> val (next, ids) = db.markingFired(listOf(h)); db = next; wrote = true; h.id in ids }, { hits = it }))
                prefs.setChecked(res.checked, now)
                if (hits.isNotEmpty() && !BackgroundWork.appOpen.get()) { if (wrote) store.save(db); wrote = false; BackgroundWork.revision.incrementAndGet(); notifyCrossings(c, hits) { s -> Invest.currency(db.holdings.firstOrNull { it.key == s }?.symbol ?: s, null, null, db.holdings.firstOrNull { it.key == s }?.listingCurrency) } }
            }
            // the app opened while this ran: its copy wins, and the next run or its own launch sync does this again
            if (wrote && !BackgroundWork.appOpen.get()) { store.save(db); BackgroundWork.revision.incrementAndGet() }
            NudgeScheduler.reschedule(c, db)
            return Result.success()
        } catch (_: Exception) { return Result.success() }
    }
}
