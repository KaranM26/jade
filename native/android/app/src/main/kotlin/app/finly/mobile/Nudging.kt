package app.finly.mobile

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.content.edit
import jade.core.Budget
import jade.core.CalendarDay
import jade.core.Cycle
import jade.core.CycleBounds
import jade.core.CycleDays
import jade.core.DeviceStore
import jade.core.JadeDB
import jade.core.Money
import jade.core.Nudges
import jade.core.Plan
import jade.core.budgetFor
import jade.core.upcoming
import java.time.Instant
import java.time.ZoneId
import kotlin.concurrent.thread

/** Per-device switches: never in the encrypted store, never synced. The master is off until turned on. */
class NudgePrefs(ctx: Context) {
    private val p: SharedPreferences = ctx.getSharedPreferences("jade.nudges", 0)
    var master: Boolean get() = p.getBoolean("jade_notif_master", false); set(v) = p.edit { putBoolean("jade_notif_master", v) }
    fun ruleOn(id: String) = p.getBoolean("rule_$id", true)
    fun setRule(id: String, on: Boolean) = p.edit { putBoolean("rule_$id", on) }
    var quiet: Nudges.Quiet
        get() = Nudges.Quiet(p.getBoolean("quiet_on", true), p.getInt("quiet_start", 22), p.getInt("quiet_end", 8))
        set(q) = p.edit { putBoolean("quiet_on", q.on); putInt("quiet_start", q.start); putInt("quiet_end", q.end) }
    var pending: Set<String> get() = p.getStringSet("pending", emptySet())!!; set(v) = p.edit { putStringSet("pending", v) }
    fun clear() = p.edit { clear() }
}

/** H4, the platform half: gather the facts, ask core what to schedule, replace our pending alarms with that. Inexact on purpose: a nudge needs no exact-alarm permission. */
object NudgeScheduler {
    private const val CHANNEL = "jade-nudges"

    fun permitted(ctx: Context) = Build.VERSION.SDK_INT < 33 || ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun intent(ctx: Context, id: String, title: String? = null, body: String? = null): PendingIntent {
        val i = Intent(ctx, NudgeReceiver::class.java).setData(Uri.parse("jade-nudge://$id")).putExtra("id", id).putExtra("title", title).putExtra("body", body)
        return PendingIntent.getBroadcast(ctx, 0, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun removePending(ctx: Context) {
        val prefs = NudgePrefs(ctx); val am = ctx.getSystemService(AlarmManager::class.java)
        for (id in prefs.pending) am.cancel(intent(ctx, id))
        prefs.pending = emptySet()
    }

    /** Never prompts; does nothing without the master switch and permission. On every return to the app, on leaving it, after a toggle, and after a reboot wipes the alarms. */
    fun reschedule(ctx: Context, db: JadeDB?, demo: Boolean = false) {
        val prefs = NudgePrefs(ctx)
        val profile = db?.profile
        if (demo || profile == null || !prefs.master || !permitted(ctx)) return
        val today = CalendarDay.today(); val rule = db.cycleRule; val bounds = CycleBounds.offset(0, rule, today)
        val b: Budget = db.budgetFor(bounds)!!
        val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
        val input = Nudges.Input(Instant.now(), ZoneId.systemDefault(), false, rule, b.viewBudget, Plan.calc(db, today)?.perWeek, CycleDays.of(bounds, true, today), t.spent, db.transactions.size,
            SetupStore(ctx).load().deferred, db.bankConnections, db.upcoming, Money.symbol(profile.currency), ctx.getString(R.string.app_name))
        val items = Nudges.schedule(input, prefs::ruleOn, prefs.quiet)
        removePending(ctx)
        val am = ctx.getSystemService(AlarmManager::class.java)
        for (n in items) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, n.at, intent(ctx, n.id, n.title, n.body))
        prefs.pending = items.map { it.id }.toSet()
    }

    /** A banner held back by quiet hours, delivered at the window's end. Not in `pending`, so a nudge reschedule leaves it. */
    fun showAt(ctx: Context, id: String, at: Long, title: String, body: String) = ctx.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent(ctx, id, title, body))

    fun show(ctx: Context, id: Int, title: String, body: String): Boolean {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, ctx.getString(R.string.nt_title), NotificationManager.IMPORTANCE_DEFAULT))
        if (!permitted(ctx)) return false
        val open = PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
        // a money figure: Android's default hides the body on a secure lock screen, and that stays
        nm.notify(id, android.app.Notification.Builder(ctx, CHANNEL).setSmallIcon(R.drawable.ic_stat_jade).setContentTitle(title).setContentText(body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(body)).setContentIntent(open).setAutoCancel(true).setVisibility(android.app.Notification.VISIBILITY_PRIVATE).build())
        return true
    }
}

class NudgeReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, i: Intent) {
        val id = i.getStringExtra("id") ?: return
        NudgeScheduler.show(ctx, id.hashCode(), i.getStringExtra("title") ?: return, i.getStringExtra("body") ?: return)
    }
}

/** A reboot wipes alarms. Opening the store needs no user: the gate is the app, not the key. */
class NudgeBootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, i: Intent) {
        if (i.action != Intent.ACTION_BOOT_COMPLETED) return
        val done = goAsync()
        thread {
            try {
                val dir = ctx.noBackupFilesDir
                NudgeScheduler.reschedule(ctx, DeviceStore(dir, KeystoreSecretStore(dir)).load())
            } catch (_: Exception) {} finally { done.finish() }
        }
    }
}
