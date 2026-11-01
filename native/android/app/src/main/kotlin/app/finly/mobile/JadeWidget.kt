package app.finly.mobile

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import jade.core.CalendarDay
import jade.core.DeviceStore
import jade.core.OverviewModel
import jade.core.Voice
import jade.core.cycleExtras
import java.time.Instant
import java.time.LocalTime
import kotlin.concurrent.thread

/**
 * H6: the hero's sentence on the home screen. Android's widget runs in the app's own process, so it opens the store itself: no summary blob, nothing that can go stale.
 * With the app lock on it says only that. Real budgets never come from the demo, which is in memory only.
 */
class JadeWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, m: AppWidgetManager, ids: IntArray) {
        val done = goAsync()
        thread { try { draw(ctx, m, ids) } finally { done.finish() } }
    }

    companion object {
        fun refresh(ctx: Context) {
            val m = AppWidgetManager.getInstance(ctx) ?: return
            val ids = m.getAppWidgetIds(ComponentName(ctx, JadeWidget::class.java))
            if (ids.isNotEmpty()) thread { draw(ctx, m, ids) }
        }

        internal fun line(ctx: Context): String {
            val app = ctx.getString(R.string.app_name)
            if (ctx.getSharedPreferences("jade.lock", 0).getBoolean("enabled", false)) return Voice.closed(Voice.Closed.locked, app)
            val db = try { val dir = ctx.noBackupFilesDir; DeviceStore(dir, KeystoreSecretStore(dir)).load() } catch (_: Exception) { null }
            val p = db?.profile ?: return Voice.closed(Voice.Closed.noData, app)
            return Voice.safeToSpend(OverviewModel(p, db.transactions, db.incomes, db.bankConnections, CalendarDay.today(), Instant.now(), LocalTime.now().hour, db.categoryKeys, db.cycleExtras), app)
        }

        private fun draw(ctx: Context, m: AppWidgetManager, ids: IntArray) {
            val v = RemoteViews(ctx.packageName, R.layout.widget_jade)
            v.setTextViewText(R.id.widget_line, line(ctx))
            v.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE))
            v.setOnClickPendingIntent(R.id.widget_add, PendingIntent.getActivity(ctx, 1, Intent(Intent.ACTION_VIEW, Uri.parse("com.karan.finly://add-expense"), ctx, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE))
            m.updateAppWidget(ids, v)
        }
    }
}
