package jade.core

import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject

/**
 * Edits the plaintext as raw JSON, as the web's shim does, so a table JadeDB does not model round-trips
 * unchanged. Port of StoreWrite.swift. JsonElement keeps each number's literal and each object's key order,
 * so untouched rows stay byte-identical in value.
 */
class StoreWriteError(message: String) : Exception(message)

object StoreWrite {
    fun apply(plaintext: ByteArray, edit: (MutableMap<String, JsonElement>) -> Unit): ByteArray {
        val root = JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject
            ?: throw StoreWriteError("the store is not a JSON object")
        val o = root.toMutableMap()
        edit(o)
        return JadeDB.json.encodeToString(JsonObject.serializer(), JsonObject(o)).toByteArray(Charsets.UTF_8)
    }
}

private val isoFmt = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.ROOT).withZone(ZoneOffset.UTC)
internal fun isoMillis(i: Instant): String = isoFmt.format(i)
private fun newId() = UUID.randomUUID().toString().lowercase(Locale.ROOT)
private fun JsonElement.field(k: String): String? = ((this as? JsonObject)?.get(k) as? JsonPrimitive)?.contentOrNull
// A row that is not an object stays where it is, unread: dropping it on a write would be quiet data loss.
private fun MutableMap<String, JsonElement>.rows(k: String): List<JsonElement> = (this[k] as? JsonArray)?.toList() ?: emptyList()
private fun <T> dict(s: KSerializer<T>, v: T): Map<String, JsonElement> = JadeDB.json.encodeToJsonElement(s, v).jsonObject

fun JadeDB.inserting(transactions: List<NewTransaction>, incomes: List<NewIncome>, userId: String?, now: Instant = Instant.now()): JadeDB {
    val createdAt = jstr(isoMillis(now))
    fun stamped(d: Map<String, JsonElement>) = JsonObject(buildMap {
        putAll(d); put("id", jstr(newId())); put("created_at", createdAt); userId?.let { put("user_id", jstr(it)) }
    })
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        o["transactions"] = JsonArray(o.rows("transactions") + transactions.map { stamped(dict(NewTransaction.serializer(), it)) })
        o["incomes"] = JsonArray(o.rows("incomes") + incomes.map { stamped(dict(NewIncome.serializer(), it)) })
    })
}

/** A matching `account_uid` replaces that row's fields but keeps its `id` and `created_at`. No match appends. */
/** `renewing`: the old consent session a Reconnect replaces. A returned account that matches no `account_uid` then takes
 *  over that session's row for the same bank and masked IBAN, so the id (and its transactions) stays (Security, 2026-11-24). */
fun JadeDB.upserting(bankConnections: List<BankConnection>, userId: String?, now: Instant = Instant.now(), renewing: String? = null): JadeDB {
    val createdAt = jstr(isoMillis(now))
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        val table = o.rows("bank_connections").toMutableList()
        for (row in bankConnections) {
            val d = dict(BankConnection.serializer(), row).toMutableMap()
            userId?.let { d["user_id"] = jstr(it) }
            val uid = row.accountUid
            var i = if (uid == null) -1 else table.indexOfFirst { it.field("account_uid") == uid }
            if (i < 0 && renewing != null) {
                val mine = table.indices.filter { table[it].field("session_id") == renewing && table[it].field("bank_name").orEmpty() == row.bankName.orEmpty() }
                i = if (!row.ibanMasked.isNullOrEmpty()) mine.firstOrNull { table[it].field("iban_masked") == row.ibanMasked } ?: -1
                else {
                    // a card or other IBAN-less account: name, currency and type, and only when exactly one row fits (Security, 2026-11-24)
                    val fit = mine.filter { table[it].field("iban_masked").isNullOrEmpty() && table[it].field("account_name").orEmpty() == row.accountName.orEmpty()
                        && table[it].field("currency").orEmpty() == row.currency.orEmpty() && table[it].field("account_type").orEmpty() == row.accountType.orEmpty() }
                    if (fit.size == 1) fit[0] else -1
                }
            }
            if (i >= 0) {
                val old = table[i].jsonObject
                val merged = old + d
                table[i] = JsonObject(merged + listOfNotNull(old["id"]?.let { "id" to it }, old["created_at"]?.let { "created_at" to it }))
            } else {
                d.getOrPut("id") { jstr(newId()) }
                d.getOrPut("created_at") { createdAt }
                table.add(JsonObject(d))
            }
        }
        o["bank_connections"] = JsonArray(table)
    })
}

/** Throws on an unknown id rather than silently doing nothing to a sync timestamp. */
fun JadeDB.settingLastSynced(connectionId: String, iso: String): JadeDB = JadeDB.of(StoreWrite.apply(plaintext) { o ->
    val table = o.rows("bank_connections").toMutableList()
    val i = table.indexOfFirst { it.field("id") == connectionId }
    if (i < 0) throw StoreWriteError("no connection $connectionId")
    table[i] = JsonObject(table[i].jsonObject + ("last_synced" to jstr(iso)))
    o["bank_connections"] = JsonArray(table)
})

/** Disconnecting a connection that is not there is a bug, not a no-op. */
fun JadeDB.removingBankConnection(id: String): JadeDB = JadeDB.of(StoreWrite.apply(plaintext) { o ->
    val table = o.rows("bank_connections")
    if (table.none { it.field("id") == id }) throw StoreWriteError("no connection $id")
    o["bank_connections"] = JsonArray(table.filter { it.field("id") != id })
})

/** Ids that do not exist are ignored, matching the shim's filtered update. */
fun JadeDB.settingCategory(transactionIds: List<String>, category: String): JadeDB {
    val ids = transactionIds.toSet()
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        o["transactions"] = JsonArray(o.rows("transactions").map { r ->
            if (r.field("id") in ids) JsonObject(r.jsonObject + ("category" to jstr(category))) else r
        })
    })
}

/** Merges into the first row, keeping keys the model does not know. Creates the row when there is none. */
fun JadeDB.settingProfile(profile: Profile, now: Instant = Instant.now()): JadeDB {
    val d = dict(Profile.serializer(), profile)
    return JadeDB.of(StoreWrite.apply(plaintext) { o ->
        val table = o.rows("profiles").toMutableList()
        if (table.isEmpty()) table.add(JsonObject(d + ("id" to jstr(newId())) + ("created_at" to jstr(isoMillis(now)))))
        else table[0] = JsonObject(table[0].jsonObject + d)
        o["profiles"] = JsonArray(table)
    })
}
