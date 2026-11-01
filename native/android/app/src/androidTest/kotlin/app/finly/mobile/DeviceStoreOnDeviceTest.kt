package app.finly.mobile

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.Backup
import jade.core.DeviceStore
import jade.core.JadeDB
import jade.core.JadeStore
import java.io.File
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

// What the Mac tests cannot reach: real Keystore, and Android's own crypto providers.
@RunWith(AndroidJUnit4::class)
class DeviceStoreOnDeviceTest {
    private val dir = File(InstrumentationRegistry.getInstrumentation().targetContext.noBackupFilesDir, "test-store")
    private val alias = "jade.test.store"
    private fun secrets() = KeystoreSecretStore(dir, alias)
    private val plain = """{"profiles":[],"transactions":[{"id":"a","date":"2026-10-01","amount":1,"category":"other","merchant":"Figlmüller"}]}""".toByteArray()

    @After fun tidy() { DeviceStore(dir, secrets()).clear(); dir.deleteRecursively() }

    @Test fun keystoreRoundTripsAcrossInstances() {
        assertNull(secrets().read())
        secrets().write("c2VjcmV0")
        assertEquals("c2VjcmV0", secrets().read())
        assertFalse(File(dir, "jade-secret.bin").readText(Charsets.ISO_8859_1).contains("c2VjcmV0"))
    }

    @Test fun aLostKeyThrowsRatherThanLookingLikeNoSecret() {
        val s = secrets(); s.write("c2VjcmV0")
        java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry(alias)
        assertThrows(IllegalStateException::class.java) { s.read() }
    }

    @Test fun storeSurvivesANewInstanceAndClearRemovesEverything() {
        val file = Backup.portable(JadeDB.of(plain), "correct horse ölkanne")
        DeviceStore(dir, secrets()).adopt(file, "correct horse ölkanne")
        val again = DeviceStore(dir, secrets())
        assertArrayEquals(plain, again.load()!!.plaintext)
        again.clear()
        assertFalse(again.hasStore)
        assertNull(secrets().read())
    }

    /** The JS-sealed vector, opened with Android's providers rather than the Mac JVM's. Non-ASCII passphrase on purpose. */
    @Test fun androidOpensWhatTheWebSealed() {
        val env = JadeStore.Envelope(
            v = BuildVector.V, it = BuildVector.IT, salt = BuildVector.SALT, iv = BuildVector.IV, ct = BuildVector.CT,
        )
        val t = System.currentTimeMillis()
        val p = JadeStore.open(env, BuildVector.PASS)
        Log.i("JadeStoreTest", "600000 rounds on this device: ${System.currentTimeMillis() - t} ms")
        val hash = java.security.MessageDigest.getInstance("SHA-256").digest(p).joinToString("") { "%02x".format(it) }
        assertEquals(BuildVector.SHA, hash)
        assertTrue(JadeDB.of(p).profile != null)
    }
}
