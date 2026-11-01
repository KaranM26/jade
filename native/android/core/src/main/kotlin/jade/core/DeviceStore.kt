package jade.core

import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.SecureRandom
import java.util.Base64
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject

/** Where the device secret lives. Android Keystore in the app, an in-memory one in tests. */
interface SecretStore {
    /** Null when there is none yet. Throws when one exists but cannot be read: that is not the same thing. */
    fun read(): String?
    fun write(secret: String)
    fun delete()
}

/**
 * The data after an import. Port of DeviceStore.swift: a backup's passphrase is used once, to open the file,
 * and the plaintext is re-sealed under a random 32-byte device secret. The passphrase is never stored.
 */
class DeviceStore(private val dir: File, private val secrets: SecretStore) {
    class NoSecret : Exception("a store exists but its device secret does not")

    internal val file = File(dir, "jade-store.json")
    val hasStore: Boolean get() = file.exists()

    /** Reads the secret, creating one on first use. An unreadable one throws: replacing it would orphan the store. */
    @Synchronized
    fun secret(): String = secrets.read() ?: freshSecret()

    private fun freshSecret(): String {
        val s = Base64.getEncoder().encodeToString(ByteArray(32).also(SecureRandom()::nextBytes))
        secrets.write(s)
        return s
    }

    /**
     * Opens a portable backup and adopts it as this device's store, decoding BEFORE writing: a bad passphrase
     * or a file that is not a Jade store leaves the device as it was. An import replaces the store on purpose,
     * so a secret that can no longer be read is replaced too, or the app could never recover from it.
     */
    @Synchronized
    fun adopt(portableFile: ByteArray, passphrase: String): JadeDB {
        val db = decode(portableFile, passphrase)
        val s = try { secrets.read() } catch (_: Exception) { null } ?: freshSecret()
        persist(db.plaintext, s)
        return db
    }

    /** Null when there is no store. An unreadable one throws, because it must not look like "not imported yet". */
    fun load(): JadeDB? {
        if (!hasStore) return null
        return read(secrets.read() ?: throw NoSecret())
    }

    fun read(secret: String): JadeDB? = if (hasStore) JadeDB.of(JadeStore.open(file.readBytes(), secret)) else null

    fun persist(plaintext: ByteArray, secret: String) {
        dir.mkdirs()
        atomicWrite(file, JadeStore.encode(JadeStore.seal(plaintext, secret)))
    }

    fun save(db: JadeDB) = persist(db.plaintext, secrets.read() ?: throw NoSecret())

    @Synchronized
    fun createEmpty(): JadeDB = JadeDB.empty().also { persist(it.plaintext, secret()) }

    /** The store AND the key, always: leaving the key is how "remove my data" becomes "orphaned". */
    @Synchronized
    fun clear() {
        file.delete()
        secrets.delete()
    }

    companion object {
        /** Touches no disk and no key. */
        fun decode(portableFile: ByteArray, passphrase: String): JadeDB = JadeDB.of(JadeStore.open(portableFile, passphrase))

        /** Temp file in the same directory, synced, then renamed: a crash leaves the old file or the new one, never half of one. */
        fun atomicWrite(target: File, bytes: ByteArray) {
            val tmp = File(target.parentFile, target.name + ".tmp")
            FileOutputStream(tmp).use { it.write(bytes); it.fd.sync() }
            Files.move(tmp.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        }
    }
}

/** Getting your data off the phone: there is no server copy. Port of Backup.swift. The review CSV arrives with onboarding's country list. */
object Backup {
    enum class PassphraseProblem { tooShort, mismatch }

    /** v2, 600,000 rounds, the count written into the envelope. Opens anywhere that knows the passphrase. */
    fun portable(db: JadeDB, passphrase: String): ByteArray = JadeStore.encode(JadeStore.seal(db.plaintext, passphrase, version = 2))

    /** Confirmed twice because a typo here is unrecoverable. Null means good to seal. */
    fun passphraseProblem(a: String, confirm: String): PassphraseProblem? = when {
        a.codePointCount(0, a.length) < 8 -> PassphraseProblem.tooShort
        a != confirm -> PassphraseProblem.mismatch
        else -> null
    }

    fun fileName(day: CalendarDay) = "jade-portable-${day.iso}.finlybackup"
}

/** A8: which language the app speaks. The phone decides; the app sets this at launch. German comes from the web's own strings and the iOS catalog (de.json, generated). */
object L10n {
    @Volatile var language: String = "en"
    val isGerman: Boolean get() = language == "de"
    private val de: JsonObject by lazy { Json.parseToJsonElement(L10n::class.java.getResourceAsStream("/jade/de.json")!!.bufferedReader(Charsets.UTF_8).readText()).jsonObject }
    private fun look(group: String, k: String) = ((de[group] as JsonObject)[k] as? JsonPrimitive)?.content
    /** A template ported from the web: the web's German, else the English. */
    fun web(key: String, english: String) = if (isGerman) look("web", key) ?: english else english
    /** A sentence iOS localizes: the catalog's German, else the English. */
    fun tr(english: String) = if (isGerman) look("tr", english) ?: english else english
    /** The same with slots: `{0}`, `{1}` for the catalog's `%@`. */
    fun tr(english: String, vararg args: Any) = args.foldIndexed(tr(english)) { i, t, a -> t.replace("{$i}", a.toString()) }
}

/** I3: the one way a day is written for people: "31 Oct" / "31. Okt.", with the year when it is not this one. Fixed month names, "Sept" as the web's en-AT has it. */
object DayText {
    private val en = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec")
    private val de = listOf("Jän.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez.")
    private val months get() = if (L10n.isGerman) de else en
    fun monthShort(m: Int) = months[m - 1]
    private val enLong = listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")
    private val deLong = listOf("Jänner", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember")
    /** Spoken: "31 October" / "31. Oktober". */
    fun long(d: CalendarDay) = if (L10n.isGerman) "${d.day}. ${deLong[d.month - 1]}" else "${d.day} ${enLong[d.month - 1]}"
    fun dm(d: CalendarDay) = if (L10n.isGerman) "${d.day}. ${months[d.month - 1]}" else "${d.day} ${months[d.month - 1]}"
    /** A cycle: "1 – 31 Oct" inside one month, "15 Oct – 14 Nov" across two, years only when they differ. */
    fun range(a: CalendarDay, b: CalendarDay) = when {
        a.year != b.year -> "${dm(a)} ${a.year} – ${dm(b)} ${b.year}"
        a.month == b.month -> if (L10n.isGerman) "${a.day}. – ${dm(b)}" else "${a.day} – ${dm(b)}"
        else -> "${dm(a)} – ${dm(b)}"
    }
    fun short(iso: String, today: CalendarDay): String {
        val d = CalendarDay.ofIso(iso) ?: return "–"
        return if (d.year == today.year) dm(d) else "${dm(d)} ${d.year}"
    }
}
