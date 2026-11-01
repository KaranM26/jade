package jade.core

import java.io.File
import java.security.MessageDigest
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

// Reads the store vectors JadeStoreTests.swift reads: generated from web/app.html by gen_migration_vectors.mjs.

@Serializable private data class Portable(val passphrase: String, val store: JadeStore.Envelope)
@Serializable private data class StoreVectors(
    val secret: String, val store: JadeStore.Envelope, val portable: Portable,
    val plaintext_sha256: String, val plaintext_utf8_bytes: Int,
)

class StoreTest {
    private val v: StoreVectors = Json { ignoreUnknownKeys = true }
        .decodeFromString(File(System.getProperty("jade.store.vectors"), "migration_vectors.json").readText())

    private fun sha(b: ByteArray) = MessageDigest.getInstance("SHA-256").digest(b).joinToString("") { "%02x".format(it) }

    @Test fun decryptsWhatJsWrote() {
        val p = JadeStore.open(v.store, v.secret)
        assertEquals(v.plaintext_sha256, sha(p))
        assertEquals(v.plaintext_utf8_bytes, p.size)
    }

    @Test fun decryptsThePassphraseBackupIncludingNonAscii() {
        assertEquals(v.plaintext_sha256, sha(JadeStore.open(v.portable.store, v.portable.passphrase)))
    }

    @Test fun wrongSecretAndTamperingFailClosed() {
        assertThrows(JadeStore.StoreError.DecryptionFailed::class.java) { JadeStore.open(v.store, "wrong") }
        val ct = v.store.ct.toCharArray().also { it[10] = if (it[10] == 'A') 'B' else 'A' }.concatToString()
        assertThrows(JadeStore.StoreError.DecryptionFailed::class.java) { JadeStore.open(v.store.copy(ct = ct), v.secret) }
    }

    @Test fun v2WithOutOfBandRoundsIsCorrupt() {
        assertThrows(JadeStore.StoreError.Malformed::class.java) { JadeStore.open(v.portable.store.copy(it = 1), v.portable.passphrase) }
    }

    @Test fun sealRoundTripsAndNeverReusesNonce() {
        val data = "Müller ☕".toByteArray()
        val a = JadeStore.seal(data, v.secret); val b = JadeStore.seal(data, v.secret)
        assertArrayEquals(data, JadeStore.open(a, v.secret))
        assertTrue(a.iv != b.iv && a.salt != b.salt)
    }

    @Test fun theVectorStoreDecodesIntoTheModel() {
        val db = JadeDB.of(JadeStore.open(v.store, v.secret))
        assertEquals(3200.0, db.profile!!.income, 0.0)
        assertEquals(emptyMap<String, Int>(), db.skipped)
    }
}
