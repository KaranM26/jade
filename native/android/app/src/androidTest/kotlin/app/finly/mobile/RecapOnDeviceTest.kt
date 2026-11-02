package app.finly.mobile

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.CalendarDay
import jade.core.CycleBounds
import jade.core.DeviceStore
import jade.core.JadeDB
import jade.core.cycleHistory
import jade.core.moodLog
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith

// The real path the demo cannot show: the close and the mood reach the sealed file, and a seen recap stays seen after a restart.
@RunWith(AndroidJUnit4::class)
class RecapOnDeviceTest {
    private val ctx = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File(ctx.noBackupFilesDir, "test-recap")
    private val prefs = ctx.getSharedPreferences("jade.test.recap", 0)
    private fun store() = DeviceStore(dir, KeystoreSecretStore(dir, "jade.test.recap"))
    private fun app() = JadeApp(store(), CoroutineScope(Dispatchers.Default), prefs, "Jade", jade.core.CloudClient(jade.core.SupabaseConfig("https://127.0.0.1:1", "k"), jade.core.InMemorySessionStore()))

    @After fun tidy() { store().clear(); dir.deleteRecursively(); prefs.edit().clear().commit() }

    @Test fun closesOncePersistsAndDoesNotReplay() = runBlocking {
        dir.mkdirs()
        val start = CycleBounds.offset(1, 1, CalendarDay.today()).start
        val rows = (0..4).joinToString(",") { """{"id":"t$it","date":"${CalendarDay.ofSerial(start.serial + it).iso}","amount":20,"category":"groceries","merchant":"BILLA"}""" }
        store().apply { createEmpty(); save(JadeDB.of("""{"profiles":[{"id":"p","income":1000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[$rows],"incomes":[],"cycle_history":[]}""".toByteArray())) }

        val first = app().apply { open(store().load()!!) }
        first.closeCycles()
        assertEquals(start.iso, assertNotNullRecap(first))
        first.saveMood(4)
        first.recapDone()
        assertNull(first.recap)
        var saved = store().load()!!
        repeat(50) { if (saved.moodLog.isEmpty()) { delay(100); saved = store().load()!! } }
        assertEquals(listOf(start.iso), saved.cycleHistory.map { it.start })
        assertEquals(4, saved.moodLog.single().mood)

        val second = app().apply { open(store().load()!!) }
        second.closeCycles()
        assertNull(second.recap)
        assertEquals(1, second.db!!.cycleHistory.size)
    }

    private fun assertNotNullRecap(a: JadeApp): String { assertNotNull(a.recap); return a.recap!!.id }
}
