package app.finly.mobile

import androidx.test.ext.junit.runners.AndroidJUnit4
import jade.core.FXConvert
import jade.core.JadeDB
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** The one network call the app makes today, for real, then a foreign row through it. Needs the emulator online. */
@RunWith(AndroidJUnit4::class)
class FXOnDeviceTest {
    @Test fun liveRatesArriveAndConvertARow() = runBlocking {
        val live = FXRates.current()!!
        assertTrue(live.size > 5 && live["USD"]!! > 0)
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":1,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[{"id":"a","date":"2026-10-01","amount":100,"merchant":"Shop","category":"other","currency":"USD"}],"incomes":[]}""".toByteArray())
        val (out, n) = FXConvert.normalizing(db, live)
        assertEquals(1, n)
        val t = out.transactions.single()
        assertEquals("EUR", t.currency); assertEquals("Shop (100.00 USD)", t.merchant)
        assertEquals(FXConvert.round2(100 * live["USD"]!!), t.amount, 0.0)
    }
}
