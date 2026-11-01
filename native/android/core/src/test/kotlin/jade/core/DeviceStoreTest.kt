package jade.core

import java.io.File
import java.nio.file.Files
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

// Ports of DeviceStoreTests, StoreWriteTests and BackupTests, on the bytes the JS wrote (migration_vectors.json).

@Serializable private data class P(val passphrase: String, val store: JadeStore.Envelope)
@Serializable private data class F(val portable: P)

private val fixture: F by lazy {
    Json { ignoreUnknownKeys = true }.decodeFromString(File(System.getProperty("jade.store.vectors"), "migration_vectors.json").readText())
}
private val portableBytes by lazy { JadeStore.encode(fixture.portable.store) }
private val plaintext: ByteArray by lazy { JadeStore.open(fixture.portable.store, fixture.portable.passphrase) }
private fun db() = JadeDB.of(plaintext)
private fun obj(b: ByteArray) = Json.parseToJsonElement(b.toString(Charsets.UTF_8)).jsonObject

private class MemorySecrets(var s: String? = null) : SecretStore {
    var broken = false
    override fun read(): String? { if (broken) throw IllegalStateException("keystore lost its key"); return s }
    override fun write(secret: String) { broken = false; s = secret }
    override fun delete() { s = null }
}

class DeviceStoreTest {
    private val dir: File = Files.createTempDirectory("jade").toFile().also { it.deleteOnExit() }
    private val secrets = MemorySecrets()
    private val store = DeviceStore(dir, secrets)

    @Test fun aWrongPassphraseLeavesTheDeviceUntouched() {
        assertThrows(JadeStore.StoreError.DecryptionFailed::class.java) { store.adopt(portableBytes, "not it") }
        assertFalse(store.hasStore)
        assertNull(secrets.s)
    }

    @Test fun aFailedImportKeepsTheExistingStore() {
        store.adopt(portableBytes, fixture.portable.passphrase)
        val before = store.file.readBytes()
        assertThrows(Exception::class.java) { store.adopt("hello".toByteArray(), "x") }
        // opens with the right passphrase, but it is not a Jade store
        val notJade = JadeStore.encode(JadeStore.seal("""{"transactions":{"a":1}}""".toByteArray(), "pass phrase", version = 2))
        assertThrows(Exception::class.java) { store.adopt(notJade, "pass phrase") }
        assertArrayEquals(before, store.file.readBytes())
    }

    @Test fun adoptReSealsUnderTheDeviceSecretAndReadsBack() {
        store.adopt(portableBytes, fixture.portable.passphrase)
        val back = DeviceStore(dir, secrets).load()!!   // a new instance is what a relaunch sees
        assertArrayEquals(plaintext, back.plaintext)
        // v1 on disk, never the passphrase's v2, and the passphrase does not open it
        val env = Json.decodeFromString<JadeStore.Envelope>(store.file.readText())
        assertEquals(1, env.v)
        assertEquals(JadeStore.DEVICE_ROUNDS, env.rounds)
        assertThrows(JadeStore.StoreError.DecryptionFailed::class.java) { store.read(fixture.portable.passphrase) }
    }

    @Test fun nothingPersonalIsReadableOnDisk() {
        store.adopt(portableBytes, fixture.portable.passphrase)
        val raw = store.file.readText()
        assertFalse(raw.contains("Karan"))
        assertFalse(raw.contains("Erste"))
    }

    @Test fun noStoreIsNullButAnUnreadableStoreThrows() {
        assertNull(store.load())
        store.adopt(portableBytes, fixture.portable.passphrase)
        secrets.s = null
        assertThrows(DeviceStore.NoSecret::class.java) { store.load() }
        secrets.broken = true
        assertThrows(IllegalStateException::class.java) { store.load() }
    }

    @Test fun aSecretThatCannotBeReadIsNeverQuietlyReplaced() {
        secrets.s = "existing"; secrets.broken = true
        assertThrows(IllegalStateException::class.java) { store.secret() }
        assertEquals("existing", secrets.s)
    }

    @Test fun anImportRecoversFromALostKey() {
        store.adopt(portableBytes, fixture.portable.passphrase)
        secrets.broken = true
        store.adopt(portableBytes, fixture.portable.passphrase)
        assertArrayEquals(plaintext, store.load()!!.plaintext)
    }

    @Test fun aCrashedWriteLeavesTheStoreReadable() {
        store.adopt(portableBytes, fixture.portable.passphrase)
        File(dir, store.file.name + ".tmp").writeText("half a fi")   // what a crash mid-write leaves
        assertArrayEquals(plaintext, store.load()!!.plaintext)
        store.save(db())
        assertFalse(File(dir, store.file.name + ".tmp").exists())
    }

    @Test fun saveNeedsASecretAndClearRemovesBoth() {
        assertThrows(DeviceStore.NoSecret::class.java) { store.save(db()) }
        store.createEmpty()
        assertNull(store.load()!!.profile)
        store.clear()
        assertFalse(store.hasStore)
        assertNull(secrets.s)
    }

    @Test fun eachSaveUsesAFreshNonce() {
        store.createEmpty(); val a = store.file.readText()
        store.save(store.load()!!); assertNotEquals(a, store.file.readText())
    }
}

class StoreWriteTest {
    private val allTables = listOf("profiles", "transactions", "incomes", "pantry_items", "custom_categories", "holdings", "bank_connections",
        "subscription_overrides", "watchlist", "debts", "upcoming", "pf_reviews", "cycle_history", "price_targets")

    @Test fun everyOtherTableSurvivesAnInsert() {
        val before = obj(plaintext)
        val after = obj(db().inserting(listOf(NewTransaction("2026-09-01", "Test", -5.0, "other")), emptyList(), "u1").plaintext)
        for (k in before.keys - "transactions") assertEquals("table $k changed", before[k], after[k])
    }

    @Test fun insertShape() {
        val n = db().transactions.size
        val after = db().inserting(listOf(NewTransaction("2026-09-01", "Test Merchant", -42.5, "other", externalId = "ext-1")), emptyList(), "u1")
        assertEquals(n + 1, after.transactions.size)
        val r = obj(after.plaintext)["transactions"]!!.jsonArray.last().jsonObject
        val id = r["id"]!!.jsonPrimitive.content
        assertEquals(36, id.length); assertEquals(id, id.lowercase())
        assertTrue(r["created_at"]!!.jsonPrimitive.content.matches(Regex("""\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z""")))
        assertEquals("u1", r["user_id"]!!.jsonPrimitive.content)
        assertEquals("bank", r["source"]!!.jsonPrimitive.content)   // a default value must still be written
        assertEquals("ext-1", r["external_id"]!!.jsonPrimitive.content)
        assertEquals(-42.5, r["amount"]!!.jsonPrimitive.content.toDouble(), 0.0)
        assertFalse("an absent field is left out, not written as null", r.containsKey("kind"))
    }

    @Test fun upsertMatchKeepsIdAndUnmodelledFields() {
        val existing = db().bankConnections.first { it.accountUid == "acct-1" }
        val up = db().upserting(listOf(BankConnection(bankName = "New Bank Name", accountUid = "acct-1")), null)
        assertEquals(db().bankConnections.size, up.bankConnections.size)
        val row = up.bankConnections.first { it.accountUid == "acct-1" }
        assertEquals("New Bank Name", row.bankName); assertEquals(existing.id, row.id)
        val raw = obj(up.plaintext)["bank_connections"]!!.jsonArray[0].jsonObject
        assertEquals("2410.55", raw["balance"]!!.jsonPrimitive.content)
        assertEquals(existing.createdAt, raw["created_at"]!!.jsonPrimitive.content)
    }

    @Test fun upsertNoMatchAppends() {
        val up = db().upserting(listOf(BankConnection(bankName = "Brand New", accountUid = "acct-new")), "u1")
        assertEquals(db().bankConnections.size + 1, up.bankConnections.size)
        assertTrue(up.bankConnections.first { it.accountUid == "acct-new" }.id != null)
    }

    @Test fun settingLastSyncedTouchesOnlyThatField() {
        val e = db().bankConnections.first()
        val r = db().settingLastSynced(e.id!!, "2026-09-11T00:00:00.000Z").bankConnections.first { it.id == e.id }
        assertEquals(e.copy(lastSynced = "2026-09-11T00:00:00.000Z"), r)
        assertThrows(StoreWriteError::class.java) { db().settingLastSynced("does-not-exist", "x") }
    }

    @Test fun removingAConnection() {
        val e = db().bankConnections.first()
        assertTrue(db().removingBankConnection(e.id!!).bankConnections.none { it.id == e.id })
        assertThrows(StoreWriteError::class.java) { db().removingBankConnection("does-not-exist") }
    }

    @Test fun settingCategoryChangesOnlyListedIds() {
        val u = db().transactions.first { it.id == "t2" }
        assertNotEquals("groceries", db().transactions.first { it.id == "t1" }.category)
        val up = db().settingCategory(listOf("t1", "nope"), "groceries")
        assertEquals("groceries", up.transactions.first { it.id == "t1" }.category)
        assertEquals(u, up.transactions.first { it.id == "t2" })
    }

    @Test fun emptyHasEveryTableAndNoProfile() {
        val o = obj(JadeDB.empty().plaintext)
        assertNull(JadeDB.empty().profile)
        for (k in allTables) assertEquals(k, 0, o[k]!!.jsonArray.size)
    }

    @Test fun settingProfileCreatesTheFirstRow() {
        val up = JadeDB.empty().settingProfile(Profile(3000.0, 200.0, 1))
        assertEquals(3000.0, up.profile!!.income, 0.0)
        val r = obj(up.plaintext)["profiles"]!!.jsonArray.single().jsonObject
        assertTrue(r.containsKey("id") && r.containsKey("created_at"))
    }

    @Test fun settingProfileMergesAndKeepsUnknownKeys() {
        val up = db().settingProfile(Profile(5000.0, 999.0, 15))
        assertEquals(5000.0, up.profile!!.income, 0.0)
        val r = obj(up.plaintext)["profiles"]!!.jsonArray.single().jsonObject
        assertEquals("Karan", r["display_name"]!!.jsonPrimitive.content)
        assertEquals("AT", r["country"]!!.jsonPrimitive.content)
    }

    @Test fun anIdentityEditIsLossless() = assertEquals(obj(plaintext), obj(StoreWrite.apply(plaintext) { }))

    @Test fun aNonObjectRowSurvivesAWrite() {
        val odd = """{"transactions":[{"id":"a","date":"2026-10-01","amount":1,"category":"other","merchant":"M"},"junk"]}""".toByteArray()
        val up = JadeDB.of(odd).settingCategory(listOf("a"), "groceries")
        assertEquals(2, (obj(up.plaintext)["transactions"] as JsonArray).size)
        assertEquals(mapOf("transactions" to 1), up.skipped)
    }
}

class DecodingTest {
    private fun rows(row: String) = JadeDB.of("""{"transactions":[$row]}""".toByteArray())
    private val base = """"id":"a","date":"2026-10-01","category":"other","merchant":"M""""

    @Test fun aMalformedRowIsCountedNotFatal() {
        val d = JadeDB.of("""{"transactions":[{$base,"amount":1},{"id":"b"}]}""".toByteArray())
        assertEquals(1, d.transactions.size); assertEquals(mapOf("transactions" to 1), d.skipped)
    }

    @Test fun aQuotedAmountIsARejectedRowAsInSwift() {
        // Swift's JSONDecoder refuses "12" for a Double. A row silently counted here and skipped on iOS would split the totals.
        assertEquals(0, rows("""{$base,"amount":"12"}""").transactions.size)
        assertEquals(0, rows("""{$base,"amount":12,"excluded":"true"}""").transactions.size)
        assertEquals(1, rows("""{$base,"amount":12,"excluded":null}""").transactions.size)
        val quotedNested = """{"profiles":[{"income":1,"invest_goal":0,"cycle_day":1,"fixed_expenses":[{"label":"Rent","amount":"780"}]}]}"""
        assertNull(JadeDB.of(quotedNested.toByteArray()).profile)
    }

    @Test fun nullTableIsEmptyButAWrongTypeIsNotAStore() {
        assertEquals(0, JadeDB.of("""{"transactions":null}""".toByteArray()).transactions.size)
        assertThrows(IllegalArgumentException::class.java) { JadeDB.of("""{"transactions":{}}""".toByteArray()) }
    }

    @Test fun nonAsciiMerchantsSurviveEditing() {
        val d = JadeDB.of("""{"transactions":[{"id":"a","date":"2026-10-01","amount":1,"category":"other","merchant":"Figlmüller ☕"}]}""".toByteArray())
        assertEquals("Figlmüller ☕", d.settingCategory(listOf("a"), "groceries").transactions[0].merchant)
    }
}

class BackupTest {
    private val json = """{"profiles":[{"id":"p","income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","country":"AT",
        "fixed_expenses":[{"label":"Rent","amount":780},{"label":"Gym","amount":35.5}]}],
        "transactions":[{"id":"a","date":"2026-10-02","amount":64.2,"category":"eating_out","merchant":"BILLA, Wien"},
        {"id":"b","date":"2026-10-09","amount":26,"category":"eating_out","merchant":"Pizza \"Mari\"","source":"bank","currency":"EUR"},
        {"id":"c","date":"2026-10-09","amount":500,"category":"other","merchant":"To savings","excluded":true}],
        "incomes":[{"id":"i","date":"2026-10-01","amount":2600,"label":"Salary"}],"holdings":[{"id":"h","ticker":"VWCE"}]}"""

    @Test fun thePortableFileRoundTrips() {
        val d = JadeDB.of(json.toByteArray())
        val f = Backup.portable(d, "correct horse")
        val env = obj(f)
        assertEquals("2", env["v"]!!.jsonPrimitive.content); assertEquals("600000", env["it"]!!.jsonPrimitive.content)
        assertArrayEquals(d.plaintext, DeviceStore.decode(f, "correct horse").plaintext)
        assertThrows(JadeStore.StoreError.DecryptionFailed::class.java) { DeviceStore.decode(f, "wrong horse") }
    }

    @Test fun v1EnvelopeWritesVAndOmitsIt() {
        val o = obj(JadeStore.encode(JadeStore.seal("{}".toByteArray(), "s")))
        assertEquals("1", o["v"]!!.jsonPrimitive.content); assertFalse(o.containsKey("it"))
    }

    @Test fun passphraseRules() {
        assertEquals(Backup.PassphraseProblem.tooShort, Backup.passphraseProblem("short", "short"))
        assertEquals(Backup.PassphraseProblem.mismatch, Backup.passphraseProblem("long enough", "long enougH"))
        assertNull(Backup.passphraseProblem("long enough", "long enough"))
        assertEquals("jade-portable-2026-10-22.finlybackup", Backup.fileName(CalendarDay(2026, 10, 22)))
    }

    /** Both directions with the other builds, driven by scratchpad/verify_android_interop.sh. Skipped without it. */
    @Test fun interop() {
        System.getProperty("jade.interop.in")?.let { p ->
            val d = DeviceStore.decode(File(p).readBytes(), "correct horse")
            assertEquals(3, d.transactions.size); assertEquals(1, d.incomes.size)
            assertEquals("VWCE", obj(d.plaintext)["holdings"]!!.jsonArray[0].jsonObject["ticker"]!!.jsonPrimitive.content)
            assertTrue(d.transactions.any { it.merchant == "Pizza \"Mari\"" })
        }
        System.getProperty("jade.interop.out")?.let { p ->
            // edited first, so the other side also reads JSON that Kotlin wrote, not only bytes it was handed
            val edited = JadeDB.of(json.toByteArray()).settingCategory(listOf("a"), "groceries")
            File(p).writeBytes(Backup.portable(edited, "correct horse"))
        }
    }
}

class MoneyLocaleTest {
    @org.junit.After fun reset() { Money.locale = null }
    @Test fun numbersFollowThePhoneButRoundTheWebsWay() {
        assertEquals("1560.50", Money.num(1560.5, 2))
        Money.locale = java.util.Locale.GERMANY; assertEquals("1.560,50", Money.num(1560.5, 2)); assertEquals("13", Money.num(12.5))
        Money.locale = java.util.Locale.US; assertEquals("1,560", Money.num(1560.4)); assertEquals("−€1,560", Money.text(-1560.4, "€"))
    }
}

class GermanTest {
    @org.junit.After fun reset() { L10n.language = "en" }
    @Test fun datesSayWhatIosSays() {
        assertEquals("30 Sept", DayText.dm(CalendarDay(2026, 9, 30)))
        assertEquals("15 Oct – 14 Nov", DayText.range(CalendarDay(2026, 10, 15), CalendarDay(2026, 11, 14)))
        L10n.language = "de"
        assertEquals("31. Okt.", DayText.dm(CalendarDay(2026, 10, 31)))
        assertEquals("1. – 31. Okt.", DayText.range(CalendarDay(2026, 10, 1), CalendarDay(2026, 10, 31)))
    }
    @Test fun everyCoreSentenceHasItsGerman() {
        L10n.language = "de"
        for ((k, en) in Insights.templates + PaceCopy.templates) assertNotEquals("no German for $k", en, L10n.web(k, en))
        assertEquals("Lebensmittel", CategoryLabels.label("groceries"))
        for (k in listOf("cash", "household", "bills", "health", "transport")) assertNotEquals("no German for $k", k, CategoryLabels.label(k).lowercase())
        for (m in Modules.all) assertTrue(m.id, m.label.isNotEmpty())
    }
}

class LockPolicyTest {
    @Test fun theGate() {
        assertTrue(LockPolicy.lockedAtLaunch(true, true))
        assertFalse("nothing to check against: open", LockPolicy.lockedAtLaunch(true, false))
        assertFalse(LockPolicy.lockedAtLaunch(false, true))
        val five = LockPolicy.RELOCK_AFTER_MS
        assertFalse(LockPolicy.relock(true, true, 1000, 1000 + five - 1))
        assertTrue(LockPolicy.relock(true, true, 1000, 1000 + five))
        assertFalse("never left", LockPolicy.relock(true, true, null, five * 2))
    }
}
