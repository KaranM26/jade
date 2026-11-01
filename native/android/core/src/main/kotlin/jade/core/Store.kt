package jade.core

import java.security.SecureRandom
import java.util.Base64
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Port of JadeStore.swift: the envelope `web/app.html` writes, byte-compatible in both directions. */
object JadeStore {
    @Serializable
    data class Envelope(val v: Int = 1, val it: Int? = null, val salt: String, val iv: String, val ct: String) {
        /** v1 is always the constant it was written with. v2 outside a sane band is corrupt, not clamped. */
        val rounds: Int? get() = if (v == 1) DEVICE_ROUNDS else it?.takeIf { n -> n in 50_000..5_000_000 }
    }

    sealed class StoreError(message: String) : Exception(message) {
        class Malformed(m: String) : StoreError(m)
        class UnsupportedVersion(val version: Int) : StoreError("unsupported version $version")
        /** Wrong secret or tampered bytes. GCM fails closed, so the caller never sees a partial decrypt. */
        class DecryptionFailed : StoreError("decryption failed")
    }

    const val DEVICE_ROUNDS = 150_000
    const val PASSPHRASE_ROUNDS = 600_000
    private const val KEY_BYTES = 32
    private const val SALT_BYTES = 16
    private const val NONCE_BYTES = 12
    private const val TAG_BYTES = 16
    // encodeDefaults or `v` drops out of a v1 file; explicitNulls off or v1 writes `"it":null`, which the web does not write.
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }

    fun encode(e: Envelope): ByteArray = json.encodeToString(Envelope.serializer(), e).toByteArray(Charsets.UTF_8)

    /**
     * PBKDF2-HMAC-SHA256 over the UTF-8 bytes of the secret string (for the device secret, the bytes of
     * its BASE64 TEXT, as `TextEncoder` does). Written out over raw bytes because SecretKeyFactory takes a
     * char[] and leaves the char encoding to the provider, which differs across JVMs and Android versions.
     */
    internal fun deriveKey(secret: String, salt: ByteArray, rounds: Int): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        // SecretKeySpec refuses an empty key; HMAC pads keys with zeros, so one zero byte is the same key.
        val bytes = secret.toByteArray(Charsets.UTF_8).let { if (it.isEmpty()) ByteArray(1) else it }
        mac.init(SecretKeySpec(bytes, "HmacSHA256"))
        mac.update(salt)
        mac.update(byteArrayOf(0, 0, 0, 1))   // one 32-byte block is all a 256-bit key needs
        var u = mac.doFinal()
        val out = u.copyOf()
        repeat(rounds - 1) {
            u = mac.doFinal(u)
            for (i in out.indices) out[i] = (out[i].toInt() xor u[i].toInt()).toByte()
        }
        return out.copyOf(KEY_BYTES)
    }

    /** The raw plaintext bytes. Bytes, not a String: keeps non-ASCII merchant names exact. */
    fun open(envelope: Envelope, secret: String): ByteArray {
        if (envelope.v != 1 && envelope.v != 2) throw StoreError.UnsupportedVersion(envelope.v)
        val rounds = envelope.rounds ?: throw StoreError.Malformed("iteration count is missing or out of range")
        val salt = b64(envelope.salt)?.takeIf { it.size == SALT_BYTES } ?: throw StoreError.Malformed("salt must be $SALT_BYTES bytes")
        val iv = b64(envelope.iv)?.takeIf { it.size == NONCE_BYTES } ?: throw StoreError.Malformed("iv must be $NONCE_BYTES bytes")
        val ct = b64(envelope.ct)?.takeIf { it.size > TAG_BYTES } ?: throw StoreError.Malformed("ct missing or shorter than its GCM tag")
        val key = deriveKey(secret, salt, rounds)
        try {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(TAG_BYTES * 8, iv))
            return c.doFinal(ct)   // the tag is appended, as WebCrypto does and javax.crypto expects
        } catch (_: AEADBadTagException) {
            throw StoreError.DecryptionFailed()
        }
    }

    /** A `.finlybackup` file or a raw localStorage string: the same JSON envelope. */
    fun open(rawEnvelopeJson: ByteArray, secret: String): ByteArray {
        val e = try { json.decodeFromString<Envelope>(rawEnvelopeJson.toString(Charsets.UTF_8)) }
        catch (x: Exception) { throw StoreError.Malformed("not a Jade envelope: ${x.message}") }
        return open(e, secret)
    }

    /** Fresh salt and nonce per save. Never reuse a nonce under one key. */
    fun seal(plaintext: ByteArray, secret: String, version: Int = 1): Envelope {
        val rounds = if (version == 2) PASSPHRASE_ROUNDS else DEVICE_ROUNDS
        val r = SecureRandom()
        val salt = ByteArray(SALT_BYTES).also(r::nextBytes)
        val iv = ByteArray(NONCE_BYTES).also(r::nextBytes)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, SecretKeySpec(deriveKey(secret, salt, rounds), "AES"), GCMParameterSpec(TAG_BYTES * 8, iv))
        val e = Base64.getEncoder()
        return Envelope(version, if (version == 2) rounds else null, e.encodeToString(salt), e.encodeToString(iv), e.encodeToString(c.doFinal(plaintext)))
    }

    private fun b64(s: String): ByteArray? = try { Base64.getDecoder().decode(s) } catch (_: IllegalArgumentException) { null }
}
