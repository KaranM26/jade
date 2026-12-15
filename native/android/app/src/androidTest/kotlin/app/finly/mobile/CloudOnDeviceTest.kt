package app.finly.mobile

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.CloudClient
import jade.core.CloudSession
import jade.core.JadeDB
import jade.core.Mask
import jade.core.SupabaseConfig
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/** Android's regex and Unicode differ from the Mac's: the mask's privacy cases, on Android. And the session really sealed, in its own file. No network. */
@RunWith(AndroidJUnit4::class)
class CloudOnDeviceTest {
    private val db = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"display_name":"Joren Ostrow","fixed_expenses":[{"label":"Rent to Hans Müller","amount":700}],"merchant_rules":{"billa":"groceries","annahof":"eating_out"}}],
        "transactions":[{"id":"t1","date":"2026-10-03","merchant":"BILLA 1234","amount":20,"category":"groceries"}],"incomes":[{"id":"i1","date":"2026-10-02","amount":50,"label":"Lukas Steiner","kind":"debt"}],"debts":[{"id":"d1","label":"Anna Huber","principal":300,"balance":200}]}""".toByteArray())

    @Test fun theMaskHoldsOnAndroid() {
        val m = Mask(db)
        assertEquals("[You], [Person 1], [Person 2], [Person 1], [You]", m.mask("Joren Ostrow, Anna Huber, Lukas Steiner, Anna Huber, Ostrow"))
        assertEquals("[Person 1]", m.mask("ANNA HUBER"))
        assertEquals("[Person 1] at Annahof Café", m.mask("Anna Huber at Annahof Café"))
        val h = m.mask("Hans Müller and JÜRGEN"); assertFalse(h, "Hans" in h)
        val s = Mask(null).mask("IBAN AT61 1904 3002 3457 3201, card 4111 1111 1111 1111, mail hans@example.com, tel +43 660 1234567, lives at Hauptstraße 12 and 221 Baker Street, ****4821")
        for (l in listOf("AT61", "4111", "hans@", "660 1234567", "Hauptstraße", "Baker", "4821")) assertFalse(s, l in s)
        assertEquals("Spar 12,40 on 2026-10-03, 1,234.56", Mask(null).mask("Spar 12,40 on 2026-10-03, 1,234.56"))
    }

    @Test fun theSessionIsSealedAndClears() {
        val dir = File(InstrumentationRegistry.getInstrumentation().targetContext.cacheDir, "cloud-test").apply { deleteRecursively(); mkdirs() }
        val st = KeystoreSessionStore(dir)
        val s = CloudSession("access-secret", "refresh-secret", 123L, "u", "e@x")
        st.save(s)
        assertEquals(s, KeystoreSessionStore(dir).load())
        val raw = File(dir, "jade-session.bin").readBytes().toString(Charsets.ISO_8859_1)
        assertFalse("access-secret" in raw); assertFalse("refresh-secret" in raw)
        assertEquals(s, CloudClient(SupabaseConfig("https://127.0.0.1:1", "k"), KeystoreSessionStore(dir)).currentSession())
        st.clear(); assertNull(st.load()); assertFalse(File(dir, "jade-session.bin").exists()); assertTrue(dir.delete())
    }
}
