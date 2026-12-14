package jade.core

import java.net.URI
import java.net.URLDecoder
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** Flow 02, the live bank rail. Port of BankAPI.swift, BankRail.swift and the merge half of BankSync.swift. */
data class BankListing(val name: String, val country: String, val logo: String?)

/** One row of `fetch_tx`. `mcc` arrives as a string or a number, depending on the bank. */
data class FetchedTransaction(val externalId: String?, val date: String, val merchant: String, val amount: Double, val currency: String?, val side: String, val mcc: String?, val txDate: String? = null, val bookingDate: String? = null, val valueDate: String? = null)

data class FetchedBalance(val accountUid: String, val amount: Double?, val currency: String?, val type: String?, val all: List<Reported>) {
    data class Reported(val type: String?, val amount: Double, val cl: Boolean?, val name: String?)
}

private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun JsonObject.need(k: String) = str(k) ?: throw IllegalArgumentException("missing $k")
private fun JsonObject.number(k: String) = (this[k] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull

class BankApi(private val client: CloudClient) : BankSync.TransactionSource {
    fun listBanks(country: String) = call(buildJsonObject { put("op", "list_banks"); put("country", country) }) { o ->
        o["banks"]!!.jsonArray.map { it.jsonObject.let { b -> BankListing(b.need("name"), b.need("country"), b.str("logo")) } }
    }

    /** The bank's consent page. Only ever https: this address goes straight to the browser. */
    fun connect(bankName: String, country: String, redirectUrl: String) = call(buildJsonObject { put("op", "connect"); put("bank_name", bankName); put("country", country); put("redirect_url", redirectUrl) }) { o ->
        o.need("url").also { if (URI(it).scheme?.lowercase() != "https") throw IllegalArgumentException("not https") }
    }

    fun finalize(code: String) = call(buildJsonObject { put("op", "finalize"); put("code", code) }) { o ->
        o["accounts"]!!.jsonArray.map { JadeDB.json.decodeFromJsonElement(BankConnection.serializer(), it) }
    }

    override fun fetchTransactions(accountUid: String, dateFrom: String) = call(buildJsonObject { put("op", "fetch_tx"); put("account_uid", accountUid); put("date_from", dateFrom) }) { o ->
        o["transactions"]!!.jsonArray.map { it.jsonObject.let { t ->
            val mcc = (t["mcc"] as? JsonPrimitive)?.let { m -> if (m.isString) m.content else m.intOrNull?.toString() }
            FetchedTransaction(t.str("external_id"), t.need("date"), t.need("merchant"), t.number("amount") ?: throw IllegalArgumentException("amount"), t.str("currency"), t.need("side"), mcc, t.str("tx_date"), t.str("booking_date"), t.str("value_date"))
        } }
    }

    /** G10: only the account ids go out, as for a sync. */
    fun balances(accountUids: List<String>) = call(buildJsonObject { put("op", "balances"); putJsonArray("account_uids") { accountUids.take(20).forEach { add(JsonPrimitive(it)) } } }) { o ->
        o["balances"]!!.jsonArray.map { it.jsonObject.let { b ->
            FetchedBalance(b.need("account_uid"), b.number("amount"), b.str("currency"), b.str("type"), (b["all"] as? JsonArray).orEmpty().map { r -> r.jsonObject.let { a ->
                FetchedBalance.Reported(a.str("type"), a.number("amount") ?: throw IllegalArgumentException("amount"), (a["cl"] as? JsonPrimitive)?.contentOrNull?.toBooleanStrictOrNull(), a.str("name"))
            } })
        } }
    }

    fun forgetSession(id: String) { call(buildJsonObject { put("op", "forget_session"); put("session_id", id) }) { } }

    /** The envelope every op shares: a gate, an error, or the answer. */
    private fun <T> call(body: JsonElement, read: (JsonObject) -> T): T {
        val data = client.invoke("bank", body)
        val o = try { JadeDB.json.parseToJsonElement(data) as JsonObject } catch (e: Exception) { throw CloudError.Decoding("bank: not an object") }
        val error = o.str("error")
        if (error == "gate") (o["gate"] as? JsonObject)?.let { g -> g.str("reason")?.let { r -> throw CloudError.Gate(GateDenial(r, g.str("tier"), g.number("remaining")?.toInt(), g.str("feature"), g.str("resets"))) } }
        if (error != null) throw CloudError.Server(error)
        return try { read(o) } catch (e: Exception) { throw CloudError.Decoding("bank: ${e.message}") }
    }
}

object BankRail {
    const val CALLBACK_SCHEME = "com.karan.finly"

    sealed interface Callback {
        data class Code(val code: String) : Callback
        data class Denied(val why: String?) : Callback
        data object Invalid : Callback
    }

    /** `com.karan.finly://bank-callback?code=…` or `?error=…`. The bridge forwards only code, state, error, error_description. An error wins over a code: never finalize a refused consent. The bridge encodes with URLSearchParams: a space is +, a real plus is %2B. */
    fun parse(callback: String): Callback {
        val u = try { URI(callback) } catch (_: Exception) { return Callback.Invalid }
        if (u.scheme?.lowercase() != CALLBACK_SCHEME || u.host?.lowercase() != "bank-callback") return Callback.Invalid
        val items = u.rawQuery.orEmpty().split("&").filter { it.isNotEmpty() }.map { it.substringBefore("=") to it.substringAfter("=", "") }
        fun value(n: String) = items.firstOrNull { it.first == n }?.second?.takeIf { it.isNotEmpty() }?.let { v -> try { URLDecoder.decode(v, "UTF-8") } catch (_: Exception) { v } }
        value("error")?.let { return Callback.Denied(value("error_description") ?: it) }
        return value("code")?.let { Callback.Code(it) } ?: Callback.Invalid
    }

    /** A connect that left for the bank. Saved, so a return that relaunches the app can still finalize, and so a URL nobody asked for never reaches `finalize`. */
    /** `renewing`: the consent session a Reconnect replaces; null for a new bank. */
    data class PendingConnect(val bankName: String, val startedAtMs: Long, val renewing: String? = null)
    const val PENDING_WINDOW_MS = 30 * 60 * 1000L

    fun accepts(url: String, pending: PendingConnect?, nowMs: Long): Boolean {
        if (pending == null || parse(url) == Callback.Invalid) return false
        return nowMs - pending.startedAtMs in 0..PENDING_WINDOW_MS
    }

    /** `COUNTRIES` in web/app.html minus `OTHER`. */
    val countries = listOf("AT" to "Austria", "BE" to "Belgium", "BG" to "Bulgaria", "HR" to "Croatia", "CY" to "Cyprus", "CZ" to "Czechia", "DK" to "Denmark", "EE" to "Estonia", "FI" to "Finland", "FR" to "France",
        "DE" to "Germany", "GR" to "Greece", "HU" to "Hungary", "IS" to "Iceland", "IE" to "Ireland", "IT" to "Italy", "LV" to "Latvia", "LI" to "Liechtenstein", "LT" to "Lithuania", "LU" to "Luxembourg",
        "MT" to "Malta", "NL" to "Netherlands", "NO" to "Norway", "PL" to "Poland", "PT" to "Portugal", "RO" to "Romania", "SK" to "Slovakia", "SI" to "Slovenia", "ES" to "Spain", "SE" to "Sweden",
        "GB" to "United Kingdom", "CH" to "Switzerland", "US" to "United States", "CA" to "Canada", "AU" to "Australia", "IN" to "India").map { it.first to L10n.tr(it.second) }

    /** Trust gates the FIRST connect only: re-asking someone adding a second bank reads as forgetting. */
    fun needsTrustScreen(existing: List<BankConnection>) = existing.isEmpty()

    /** `filterBanks()`: case-insensitive substring on the name, first 30. */
    fun filter(banks: List<BankListing>, query: String): List<BankListing> {
        val q = query.trim().lowercase()
        return (if (q.isEmpty()) banks else banks.filter { q in it.name.lowercase() }).take(30)
    }

    /** `autoSyncIfStale()`: the NEWEST connection's data is 6h old or more. Never-synced counts as infinitely old. */
    fun isStale(connections: List<BankConnection>, now: Instant, afterSeconds: Long = 6 * 3600): Boolean {
        if (connections.isEmpty()) return false
        val newest = connections.mapNotNull { it.lastSynced?.let(BankSync::parseISO) }.maxOrNull() ?: return true
        return ChronoUnit.SECONDS.between(newest, now) >= afterSeconds
    }

    /** Free the server-side cap slot only when the LAST account of a consent goes. */
    fun sessionToForget(removing: String, from: List<BankConnection>): String? {
        val s = from.firstOrNull { it.id == removing }?.sessionId ?: return null
        return if (from.any { it.id != removing && it.sessionId == s }) null else s
    }

    /** The server refused `connect` because the plan's bank cap is full. */
    fun isCapDenial(e: Throwable): Boolean = e is CloudError.Gate && (e.denial.reason == "limit" || e.denial.feature == "bank_cap")

    /** One sentence for a failure. A gate is never an error, and never a price: the paywall is not built natively. */
    fun message(e: Throwable, app: String): String = when (e) {
        is CloudError.Gate -> if (e.denial.reason == "limit" || e.denial.feature == "bank_cap") L10n.tr("You're at your plan's bank limit. Disconnect one to make room for another.")
            else L10n.tr("Bank auto-sync is part of a paid plan. Statement import stays free, and nothing you have is touched.")
        is CloudError.NotSignedIn -> L10n.tr("Sign in first — the bank connection runs through your {0} account.", app)
        is CloudError.Auth, is CloudError.Server -> e.message.orEmpty()
        is CloudError.Network -> L10n.tr("No connection. Nothing was changed — try again when you're online.")
        is CloudError.Http -> L10n.tr("The bank service answered with an error ({0}). Nothing was changed.", e.status)
        is CloudError.Decoding -> L10n.tr("The bank service sent something unexpected. Nothing was changed.")
        else -> e.message.orEmpty()
    }
}

object BankSync {
    /** Banks book days after the transaction date: re-fetch this much overlap and dedupe. */
    const val OVERLAP_DAYS = 7L
    const val DEFAULT_HISTORY_DAYS = 365
    val historyDays = listOf(90, 365, 730, 1825)

    fun parseISO(s: String): Instant? = try { OffsetDateTime.parse(s).toInstant() } catch (_: Exception) { null }

    /** Always UTC, matching `.toISOString().slice(0,10)`. */
    fun dateFrom(lastSynced: String?, historyDays: Int, now: Instant): String {
        val base = lastSynced?.let(::parseISO)?.minus(OVERLAP_DAYS, ChronoUnit.DAYS) ?: now.minus(historyDays.toLong(), ChronoUnit.DAYS)
        return DateTimeFormatter.ISO_LOCAL_DATE.withZone(ZoneOffset.UTC).format(base)
    }

    data class Plan(val transactions: List<NewTransaction> = emptyList(), val incomes: List<NewIncome> = emptyList())

    /**
     * The merge, pure. Two dedupe layers: by `external_id` when the row has one, against existing BANK transactions or incomes; by dup key when it has none, against ALL transactions or incomes.
     * Native departs from the web here (B14, Karan 2026-12-14): a row without an id is a repeat only while a STORED copy is left to cover it,
     * so two identical fetched rows insert twice on a first sync and not at all on a re-sync. Order is as fetched.
     */
    fun plan(fetched: List<FetchedTransaction>, connection: BankConnection, db: JadeDB, classifier: Classifier): Plan {
        val seenTx = db.transactions.filter { it.source == "bank" }.mapNotNull { it.externalId }.toHashSet()
        val seenInc = db.incomes.mapNotNull { it.externalId }.toHashSet()
        // B14: rows without a bank id are matched one for one, not by "seen before": two identical payments in one fetch are two coffees.
        val dupTx = RepeatMatcher(db.transactions.map { Classifier.dupKey(it.date, it.amount, it.merchant) })
        val dupInc = RepeatMatcher(db.incomes.map { Classifier.dupKey(it.date, it.amount, it.label ?: "") })
        val isCard = connection.accountType == "CARD"
        val tx = arrayListOf<NewTransaction>(); val inc = arrayListOf<NewIncome>()
        for (t in fetched) {
            val dup = Classifier.dupKey(t.date, t.amount, t.merchant)
            if (t.side == "DBIT" || isCard) {
                if (if (t.externalId != null) t.externalId in seenTx else dupTx.known(dup)) continue
                t.externalId?.let { seenTx.add(it) }
                // Credits on a CARD are bill payments or refunds, never income: the payment already left the current account. Visible, excluded from totals.
                tx.add(if (t.side == "DBIT") NewTransaction(t.date, t.merchant, t.amount, Classifier.mccCategory(t.mcc) ?: classifier.classify(t.merchant), "bank", t.currency, t.externalId, txDate = t.txDate, bookedDate = t.bookingDate ?: t.valueDate)
                    else NewTransaction(t.date, t.merchant, t.amount, "other", "bank", t.currency, t.externalId, excluded = true, txDate = t.txDate, bookedDate = t.bookingDate ?: t.valueDate))
            } else {
                if (if (t.externalId != null) t.externalId in seenInc else dupInc.known(dup)) continue
                t.externalId?.let { seenInc.add(it) }
                inc.add(NewIncome(t.date, t.merchant, t.amount, t.currency, t.externalId))
            }
        }
        return Plan(tx, inc)
    }

    fun interface TransactionSource { fun fetchTransactions(accountUid: String, dateFrom: String): List<FetchedTransaction> }

    data class Outcome(val connectionsSynced: Int = 0, val addedTransactions: Int = 0, val addedIncomes: Int = 0, val failures: List<String> = emptyList())

    /**
     * Blocking; callers are on a background dispatcher. Each connection: fetch, then `update` merges into the LATEST store in one step, so a row the user adds during a slow fetch is never overwritten
     * (iOS reads the disk once and saves over it; a known difference). A failure keeps earlier connections' rows. A gate stops the run: one denial covers every connection.
     */
    fun run(db: JadeDB, source: TransactionSource, userId: String?, historyDays: Int, connectionIds: List<String>? = null, now: () -> Instant = Instant::now,
            fx: (() -> Map<String, Double>?)? = null, update: ((JadeDB) -> JadeDB) -> JadeDB): Pair<JadeDB, Outcome> {
        var latest = db
        var o = Outcome()
        val targets = if (connectionIds != null) db.bankConnections.filter { it.id in connectionIds } else db.bankConnections
        for (c in targets) {
            val id = c.id; val uid = c.accountUid
            if (id == null || uid == null) { o = o.copy(failures = o.failures + L10n.tr("{0}: missing id or account_uid", c.bankName ?: "bank")); continue }
            try {
                val rows = source.fetchTransactions(uid, dateFrom(c.lastSynced, historyDays, now()))
                val base = latest.profile?.currency?.uppercase()
                // rates off the main thread, before the merge; only when a row or the store needs them
                val convert = fx != null && rows.isNotEmpty() && (FXConvert.hasForeign(latest) || rows.any { r -> r.currency != null && r.currency.uppercase() != base })
                val live = if (convert) fx!!() else null
                var added = Plan()
                latest = update { cur ->
                    val p = plan(rows, c, cur, Classifier.of(cur)); added = p
                    val at = now()
                    var next = cur.inserting(p.transactions, p.incomes, userId, at)
                    if (fx != null && (p.transactions.isNotEmpty() || p.incomes.isNotEmpty()) && FXConvert.hasForeign(next)) next = FXConvert.normalizing(next, live).first
                    next.afterInsert(CalendarDay.today()).sortingCredits().settingLastSynced(id, isoMillis(at))
                }
                o = o.copy(connectionsSynced = o.connectionsSynced + 1, addedTransactions = o.addedTransactions + added.transactions.size, addedIncomes = o.addedIncomes + added.incomes.size)
            } catch (e: CloudError.Gate) {
                o = o.copy(failures = o.failures + "gate: ${e.denial.reason}"); break
            } catch (e: Exception) {
                o = o.copy(failures = o.failures + "${c.bankName ?: "bank"}: ${describe(e)}")
            }
        }
        return latest to o
    }

    private fun describe(e: Exception) = when (e) {
        is CloudError.NotSignedIn -> L10n.tr("not signed in")
        is CloudError.Http -> "http ${e.status}: ${e.body}"
        else -> e.message.orEmpty()
    }
}

/** `refreshBalances`: each answer with an amount lands on its account; a null amount (the bank failed for that account) keeps the cached value. */
fun JadeDB.settingBalances(fetched: List<FetchedBalance>, now: Instant = Instant.now()): JadeDB = JadeDB.of(StoreWrite.apply(plaintext) { o ->
    val table = (o["bank_connections"] as? JsonArray)?.toMutableList() ?: return@apply
    val at = isoMillis(now)
    for (b in fetched) {
        val amount = b.amount ?: continue
        val i = table.indexOfFirst { ((it as? JsonObject)?.get("account_uid") as? JsonPrimitive)?.contentOrNull == b.accountUid }
        if (i < 0) continue
        table[i] = JsonObject(table[i].jsonObject + mapOf("balance" to JsonPrimitive(amount), "balance_at" to JsonPrimitive(at), "balance_type" to (b.type?.let { JsonPrimitive(it) } ?: JsonNull),
            "balance_all" to JsonArray(b.all.take(8).map { r -> buildJsonObject { put("type", r.type ?: "?"); put("amount", r.amount); put("cl", r.cl ?: false); r.name?.let { put("name", it) } } })))
    }
    o["bank_connections"] = JsonArray(table)
})
