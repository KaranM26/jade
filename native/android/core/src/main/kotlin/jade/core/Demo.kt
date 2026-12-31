package jade.core

import kotlin.math.max
import kotlin.math.min
import java.util.UUID
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * A4, demo mode: a sample budget held in memory, never on disk. Every date derives from today, so it always sits about
 * 20 days into its cycle with three complete cycles behind it. Port of Demo.swift's data, checked against demo_vectors.json.
 * Native differences kept from iOS: the current cycle counts whole days (the web rounds and shows a tomorrow-dated row after
 * midday), one ATM withdrawal, one split BILLA receipt, and holdings in their listing currency.
 */
object Demo {
    const val USER_ID = "demo-user"

    internal fun cycleDay(today: CalendarDay): Int {
        val d = today.day
        if (d >= 21) return d - 19
        val prev = CalendarDay.rolled(today.year, today.month, 0).day
        return max(1, min(28, prev + d - 19))
    }

    private fun cycleStart(off: Int, cd: Int, today: CalendarDay): CalendarDay {
        var m = today.month
        if (today.day < cd) m -= 1
        return CalendarDay.rolled(today.year, m - off, cd)
    }

    private fun iso(day: String) = day + "T00:00:00.000Z"

    private data class S(val d: Int, val m: String, val a: Double, val c: String)
    /** One ordinary cycle of Viennese life. */
    private val spine = listOf(
        S(0, "Spotify", 9.99, "subscriptions"), S(0, "Billa", 46.80, "groceries"), S(1, "iCloud+", 2.99, "subscriptions"), S(7, "Disney+", 8.99, "subscriptions"),
        S(1, "Cafe Central", 4.80, "eating_out"), S(2, "ÖBB", 29.90, "travel"), S(3, "Hofer", 33.25, "groceries"), S(3, "Netflix", 13.99, "subscriptions"),
        S(4, "Würstelstand", 9.20, "eating_out"), S(5, "Billa", 41.10, "groceries"), S(6, "Cafe Central", 4.80, "eating_out"), S(6, "dm", 22.40, "groceries"),
        S(7, "Amazon", 27.50, "shopping"), S(8, "Leuwa Restaurant", 38.50, "eating_out"), S(9, "Spar", 27.80, "groceries"), S(10, "Wien Energie", 62.00, "other"),
        S(10, "Billa", 44.75, "groceries"), S(11, "ÖBB", 14.50, "travel"), S(12, "McDonald's", 12.40, "eating_out"), S(13, "Hofer", 29.35, "groceries"),
        S(14, "Cafe Central", 4.80, "eating_out"), S(14, "Steam", 19.99, "gaming"), S(15, "Billa", 38.20, "groceries"), S(16, "Bipa", 16.90, "shopping"),
        S(17, "Spar", 31.15, "groceries"), S(18, "Cafe Central", 4.80, "eating_out"), S(19, "Billa", 40.30, "groceries"), S(20, "H&M", 44.95, "shopping"),
        S(21, "Hofer", 28.60, "groceries"), S(22, "Cafe Central", 4.80, "eating_out"), S(23, "ÖBB", 29.90, "travel"), S(24, "Billa", 43.15, "groceries"),
        S(25, "Leuwa Restaurant", 34.00, "eating_out"), S(26, "Spar", 26.40, "groceries"), S(27, "Cafe Central", 4.80, "eating_out"), S(28, "Amazon", 22.75, "shopping"),
        S(29, "Billa", 39.60, "groceries"),
    )

    private fun j(v: Any?): JsonElement = when (v) {
        null -> JsonNull
        is JsonElement -> v
        is String -> JsonPrimitive(v)
        is Number -> JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        is List<*> -> JsonArray(v.map(::j))
        is Map<*, *> -> JsonObject(v.entries.associate { it.key as String to j(it.value) })
        else -> error("not JSON: $v")
    }

    /** The demo store's tables, in the web's order and with its keys. `uid` is called in the web's order, so a counter reproduces its ids. */
    fun tables(today: CalendarDay, uid: () -> String = { UUID.randomUUID().toString() }): Map<String, JsonElement> {
        val cd = cycleDay(today)
        fun plusDays(n: Int) = CalendarDay.ofSerial(today.serial + n).iso
        fun dayIn(off: Int, n: Int) = CalendarDay.ofSerial(cycleStart(off, cd, today).serial + n).iso
        val daysIn = today.serial - cycleStart(0, cd, today).serial + 1
        val u = USER_ID

        val rows = mutableListOf<List<Any>>()
        fun push(off: Int, d: Int, m: String, a: Double, c: String) { rows.add(listOf(dayIn(off, d), m, cents(a), c)) }
        // a subscription costs what it costs; scaling it would also hide it from the recurring detector
        fun scale(a: Double, c: String, f: Double) = if (c == "subscriptions") a else a * f
        for ((off, f) in listOf(1 to 1.18, 2 to 1.34, 3 to 1.06)) for (s in spine) push(off, s.d, s.m, scale(s.a, s.c, f), s.c)
        for (s in spine) if (s.d < daysIn) push(0, s.d, s.m, scale(s.a, s.c, 1.15), s.c)
        // one deliberate splurge, so "more than usual on Shopping" has something to say
        push(0, 4, "H&M", 59.95, "shopping"); push(0, 16, "Amazon", 34.99, "shopping")
        // repayments to a linked sender, left unmarked so the debt links absorb them at start
        push(2, 20, "Milo Anselm Varnholt", 250.0, "other"); push(1, 20, "Milo Anselm Varnholt", 250.0, "other")
        val tx = rows.map { r ->
            mapOf("id" to uid(), "user_id" to u, "date" to r[0], "merchant" to r[1], "amount" to r[2], "category" to r[3], "oneoff" to false,
                "source" to "manual", "currency" to "EUR", "external_id" to null, "created_at" to iso(r[0] as String))
        }
        val sisterId = uid()
        val profile = mapOf(
            "id" to u, "display_name" to "Alex (Demo)", "income" to 2600, "rent" to 780, "gym" to 35, "phone" to 25, "invest_goal" to 300,
            "cycle_day" to cd, "created_at" to iso(plusDays(-210)), "country" to "AT", "currency" to "EUR", "locale" to "de-AT",
            "age_band" to "25-34", "goal" to "saving", "onboarded" to true,
            "enabled_modules" to listOf("plan", "shop", "subscriptions", "savings", "debt", "portfolio", "watchlist"), "savings_extra" to 1500,
        )
        val incomes = listOf(0, 1, 2, 3).flatMap { off ->
            val sal = mapOf("id" to uid(), "user_id" to u, "date" to dayIn(off, 0), "label" to "Salary - Acme GmbH", "amount" to 2600,
                "currency" to "EUR", "external_id" to null, "created_at" to iso(dayIn(off, 0)))
            // the sister's repayment: excluded from income, credited against the debt
            val rep = mapOf("id" to uid(), "user_id" to u, "date" to dayIn(off, 18), "label" to "Milo Anselm Varnholt", "amount" to 400,
                "currency" to "EUR", "external_id" to null, "excluded" to true, "debt_linked" to sisterId, "created_at" to iso(dayIn(off, 18)))
            listOf(sal, rep)
        }
        fun pantry(emoji: String, name: String, freq: Int, last: Int, price: Double, made: Int) = mapOf("id" to uid(), "user_id" to u, "emoji" to emoji,
            "name" to name, "freq_days" to freq, "last_bought" to plusDays(last), "price" to price, "created_at" to iso(dayIn(3, made)))
        val pantryItems = listOf(pantry("🥛", "Milk", 5, -3, 1.39, 0), pantry("🍞", "Bread", 4, -2, 2.20, 1),
            pantry("🥚", "Eggs", 10, -9, 3.49, 2), pantry("☕", "Coffee beans", 21, -19, 8.99, 3))
        // VWCE carries a confirmed buy date over a year back; AAPL is unconfirmed
        val holdings = listOf(
            mapOf("id" to uid(), "user_id" to u, "symbol" to "VWCE", "name" to "Vanguard FTSE All-World", "qty" to 12, "buy_price" to 105.2, "current_price" to 118.4,
                "currency" to "EUR", "currency_src" to "listing", "buy_date" to plusDays(-575), "buy_date_confirmed" to true, "created_at" to iso(plusDays(-190))),
            mapOf("id" to uid(), "user_id" to u, "symbol" to "AAPL", "name" to "Apple Inc.", "qty" to 5, "buy_price" to 180, "current_price" to 212.5,
                "currency" to "USD", "currency_src" to "listing", "buy_date" to null, "buy_date_confirmed" to false, "created_at" to iso(plusDays(-160))),
        )
        val banks = listOf(
            mapOf("id" to uid(), "user_id" to u, "session_id" to "demo", "account_uid" to "demo-acc-1", "bank_name" to "Erste Bank", "bank_country" to "AT",
                "account_name" to "Girokonto", "iban_masked" to "····4821", "currency" to "EUR", "valid_until" to iso(plusDays(60)), "last_synced" to iso(plusDays(0)),
                "balance" to 3920.55, "balance_at" to iso(plusDays(0)), "balance_type" to "CLBD",
                "balance_all" to listOf(mapOf("type" to "CLBD", "amount" to 3920.55), mapOf("type" to "ITAV", "amount" to 5920.55)),
                "account_type" to "CACC", "account_usage" to "PRIV", "created_at" to iso(plusDays(-120))),
            mapOf("id" to uid(), "user_id" to u, "session_id" to "demo", "account_uid" to "demo-acc-2", "bank_name" to "Erste Bank", "bank_country" to "AT",
                "account_name" to "Kreditkarte", "iban_masked" to "····7733", "currency" to "EUR", "valid_until" to iso(plusDays(60)), "last_synced" to iso(plusDays(0)),
                "balance" to -240.10, "balance_at" to iso(plusDays(0)), "balance_type" to "CLBD", "balance_all" to listOf(mapOf("type" to "CLBD", "amount" to -240.10)),
                "account_type" to "CARD", "account_usage" to "PRIV", "created_at" to iso(plusDays(-119))),
        )
        val watchlist = listOf(
            mapOf("id" to uid(), "user_id" to u, "symbol" to "VUSA", "name" to "Vanguard S&P 500", "note" to "Tracks the S&P 500, TER 0.07%. Broad US large-cap.", "created_at" to iso(plusDays(-55))),
            mapOf("id" to uid(), "user_id" to u, "symbol" to "NVDA", "name" to "NVIDIA", "note" to "Watching after the latest earnings.", "created_at" to iso(plusDays(-50))),
        )
        fun target(s: String, p: Number, dir: String, note: String, made: Int, expires: Int) = mapOf("id" to uid(), "user_id" to u, "symbol" to s, "target_price" to p,
            "direction" to dir, "note" to note, "created_at" to iso(plusDays(made)), "expires_at" to iso(plusDays(expires)), "fired_at" to null, "fired_price" to null, "ack_at" to null)
        // one already crossed, two still watching, one expired unreached (the stale prompt)
        val targets = listOf(target("AAPL", 210, "above", "Trim if it gets here.", -12, 78), target("NVDA", 118, "below", "Would start a position here.", -9, 81),
            target("VUSA", 105, "above", "", -4, 86), target("VWCE", 132, "above", "Only adding more above this.", -96, -6))
        val debts = listOf(mapOf("id" to sisterId, "user_id" to u, "label" to "Sister", "principal" to 5800, "balance" to 5800, "currency" to "EUR",
            "note" to "Covering monthly shortfall", "linked_keys" to listOf("milo anselm varnholt"), "link_repay" to true, "created_at" to iso(plusDays(-185))))
        val upcoming = listOf(
            mapOf("id" to uid(), "user_id" to u, "kind" to "in", "label" to "13th salary", "amount" to 1200, "date" to plusDays(9), "note" to "", "created_at" to iso(plusDays(-25))),
            mapOf("id" to uid(), "user_id" to u, "kind" to "out", "label" to "Zadar weekend trip", "amount" to 250, "date" to plusDays(5), "note" to "", "created_at" to iso(plusDays(-22))),
        )
        val atm = mapOf("id" to uid(), "user_id" to u, "date" to dayIn(0, 0), "merchant" to "Bankomat Behebung", "amount" to 100, "category" to "cash", "oneoff" to false,
            "source" to "manual", "currency" to "EUR", "external_id" to null, "created_at" to iso(dayIn(0, 0)))
        val rid = uid(); val rday = dayIn(0, max(0, daysIn - 3))
        val receiptTx = listOf("groceries" to 6.73, "household" to 6.88, "other" to 6.99).map { (c, a) ->
            mapOf("id" to uid(), "user_id" to u, "date" to rday, "merchant" to "BILLA", "amount" to a, "category" to c, "oneoff" to false, "source" to "ocr",
                "currency" to "EUR", "external_id" to null, "receipt_id" to rid, "created_at" to iso(rday))
        }
        val receiptRows = listOf(Triple("Milch 3,5% 1L", 1.29, "groceries"), Triple("Eier 10 Stk", 3.49, "groceries"), Triple("Brot", 2.20, "groceries"), Triple("Klopapier", 4.99, "household"),
            Triple("Spülmittel", 1.89, "household"), Triple("Wein", 6.99, "other"), Triple("Pfand", -0.25, "groceries")).map { (n, a, c) ->
            mapOf("id" to uid(), "user_id" to u, "receipt_id" to rid, "name" to n, "amount" to a, "category" to c, "created_at" to iso(rday))
        }
        return linkedMapOf(
            "profiles" to j(listOf(profile)), "transactions" to j(tx + atm + receiptTx), "receipt_lines" to j(receiptRows), "incomes" to j(incomes),
            "pantry_items" to j(pantryItems), "custom_categories" to j(emptyList<Any>()), "holdings" to j(holdings), "bank_connections" to j(banks),
            "subscription_overrides" to j(emptyList<Any>()), "watchlist" to j(watchlist), "price_targets" to j(targets), "debts" to j(debts), "upcoming" to j(upcoming), "pf_reviews" to j(emptyList<Any>()),
        )
    }

    /** `cycle_history` starts empty, as on the web: the first open closes the three past cycles, which plays the recap. */
    fun database(today: CalendarDay, uid: () -> String = { UUID.randomUUID().toString() }): JadeDB = JadeDB.of(
        JadeDB.json.encodeToString(JsonObject.serializer(), JsonObject(tables(today, uid) + ("cycle_history" to JsonArray(emptyList())))).toByteArray(Charsets.UTF_8),
    )

    /** What the demo opens on: the debt links absorb the unmarked repayments, as the web's boot does. */
    fun started(today: CalendarDay, uid: () -> String = { UUID.randomUUID().toString() }): JadeDB = database(today, uid).afterInsert(today)
}
