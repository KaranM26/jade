package app.finly.mobile

import android.app.NotificationManager
import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.CalendarDay
import jade.core.DeviceStore
import jade.core.JadeDB
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

// What only the phone can answer: real alarms, a real notification, and the widget's sentence from the sealed store.
@RunWith(AndroidJUnit4::class)
class PlatformOnDeviceTest {
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val ctx = inst.targetContext
    private val dir = ctx.noBackupFilesDir
    private fun store() = DeviceStore(dir, KeystoreSecretStore(dir))
    private val nm get() = ctx.getSystemService(NotificationManager::class.java)
    private fun db() = JadeDB.of("""{"profiles":[{"id":"p","income":1000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[{"id":"t","date":"${CalendarDay.today().iso}","amount":100,"category":"other","merchant":"x","source":"manual"}],"incomes":[]}""".toByteArray())

    @Before fun grant() { inst.uiAutomation.executeShellCommand("pm grant ${ctx.packageName} android.permission.POST_NOTIFICATIONS").close(); Thread.sleep(500); tidy() }
    @After fun tidy() { NudgeScheduler.removePending(ctx); NudgePrefs(ctx).clear(); nm.cancelAll(); store().clear(); ctx.getSharedPreferences("jade.lock", 0).edit().clear().commit() }

    @Test fun masterOffSchedulesNothingMasterOnSchedulesAndOffClears() {
        NudgeScheduler.reschedule(ctx, db())
        assertTrue(NudgePrefs(ctx).pending.isEmpty())
        NudgePrefs(ctx).master = true
        NudgeScheduler.reschedule(ctx, db(), demo = true)
        assertTrue("the demo never schedules", NudgePrefs(ctx).pending.isEmpty())
        NudgeScheduler.reschedule(ctx, db())
        val p = NudgePrefs(ctx).pending
        assertTrue(p.toString(), p.contains("weekly_0") && p.contains("cycle_start_1"))
        NudgeScheduler.removePending(ctx)
        assertTrue(NudgePrefs(ctx).pending.isEmpty())
    }

    @Test fun anAlarmBecomesANotification() {
        NudgeReceiver().onReceive(ctx, Intent().putExtra("id", "weekly_0").putExtra("title", "T").putExtra("body", "B"))
        Thread.sleep(500)
        val n = nm.activeNotifications.single { it.id == "weekly_0".hashCode() }
        assertEquals("T", n.notification.extras.getString("android.title"))
    }

    @Test fun theWidgetSaysTheHeroAndRespectsTheLock() {
        assertTrue(JadeWidget.line(ctx), JadeWidget.line(ctx).contains("no budget") || JadeWidget.line(ctx).contains("Budget"))
        store().apply { createEmpty(); save(db()) }
        assertTrue(JadeWidget.line(ctx), JadeWidget.line(ctx).contains("900"))
        ctx.getSharedPreferences("jade.lock", 0).edit().putBoolean("enabled", true).commit()
        assertTrue(!JadeWidget.line(ctx).contains("900"))
    }
}
