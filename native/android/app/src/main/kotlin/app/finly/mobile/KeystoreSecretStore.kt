package app.finly.mobile

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import jade.core.DeviceStore
import jade.core.SecretStore
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The device secret, wrapped by a non-exportable AES key in Android Keystore. Keystore holds keys rather than
 * arbitrary bytes, so the wrapped secret sits in a file beside the store.
 *
 * No user authentication on the key, as on iOS (`AfterFirstUnlockThisDeviceOnly`): background refresh has to
 * open the store with no prompt. The app lock is the gate for display. Credential-encrypted storage means
 * neither file is readable until the first unlock since boot.
 */
class KeystoreSecretStore(dir: File, private val alias: String = "app.finly.native.store", fileName: String = "jade-secret.bin") : SecretStore {
    private val file = File(dir, fileName)
    private val keystore get() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    override fun read(): String? {
        if (!file.exists()) return null
        val blob = file.readBytes()
        val key = keystore.getKey(alias, null) as? SecretKey ?: throw IllegalStateException("the wrapping key is gone")
        val c = Cipher.getInstance(TRANSFORM)
        c.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, blob, 0, IV_BYTES))
        return c.doFinal(blob, IV_BYTES, blob.size - IV_BYTES).toString(Charsets.UTF_8)
    }

    override fun write(secret: String) {
        file.parentFile?.mkdirs()
        val c = Cipher.getInstance(TRANSFORM)
        c.init(Cipher.ENCRYPT_MODE, keystore.getKey(alias, null) as? SecretKey ?: newKey())   // Keystore picks the IV
        DeviceStore.atomicWrite(file, c.iv + c.doFinal(secret.toByteArray(Charsets.UTF_8)))
    }

    override fun delete() {
        file.delete()
        keystore.deleteEntry(alias)
    }

    private fun newKey(): SecretKey = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
        init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build())
        generateKey()
    }

    private companion object {
        const val TRANSFORM = "AES/GCM/NoPadding"
        const val IV_BYTES = 12
    }
}
