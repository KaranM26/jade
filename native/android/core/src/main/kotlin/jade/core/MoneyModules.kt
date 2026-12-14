package jade.core

import java.time.Instant
import java.time.OffsetDateTime
import java.util.UUID
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull

// The money modules. Ports of Plan, Subscriptions, Shop and Savings.swift, compared with the real Swift in DifferentialTest.

internal val JadeDB.rawObject: JsonObject get() = (JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject) ?: JsonObject(emptyMap())
internal fun JsonObject.table(k: String): List<JsonObject> = (this[k] as? JsonArray).orEmpty().filterIsInstance<JsonObject>()
private fun String.jsDouble(): Double? = trim { it == ' ' || it == '\t' }.let { t -> if (t.isEmpty()) 0.0 else t.toDoubleOrNull()?.takeIf { it.isFinite() } }
/** `+v` in JS: a number, a fully numeric string, a boolean; null and empty are 0. Null for anything else. */
internal fun jsNumber(e: JsonElement?): Double? = when (e) {
    null, is JsonNull -> 0.0
    is JsonPrimitive -> if (e.isString) e.content.jsDouble() else e.booleanOrNull?.let { if (it) 1.0 else 0.0 } ?: e.doubleOrNull?.takeIf { it.isFinite() }
    else -> null
}
internal fun num(e: JsonElement?) = jsNumber(e) ?: 0.0
private fun newId() = UUID.randomUUID().toString()
internal fun JadeDB.appendRow(table: String, row: JsonObject) = edit { o -> o[table] = JsonArray((o[table] as? JsonArray).orEmpty() + row) }
private fun JadeDB.dropRows(table: String, keep: (JsonObject) -> Boolean) = edit { o -> o[table] = JsonArray((o[table] as? JsonArray).orEmpty().filter { e -> (e as? JsonObject)?.let(keep) ?: true }) }
internal fun jnum(d: Double) = JsonPrimitive(d)

data class Upcoming(val id: String, val kind: String, val label: String, val amount: Double, val date: String, val note: String) { val isIn: Boolean get() = kind == "in" }

object Plan {
    data class Result(val budget: Double, val spent: Double, val baseRemaining: Double, val upIn: Double, val upOut: Double, val safe: Double, val daysLeft: Int,
                      val weeksLeft: Double, val perWeek: Double, val end: String, val inWindow: List<String>, val settled: List<String>, val currency: String?) {
        enum class Tone { good, warn, bad }
        val tone: Tone get() = if (perWeek > 0) { if (safe > FX.threshold(60.0, currency)) Tone.good else Tone.warn } else Tone.bad
    }

    /** Upcoming INCOME stays out of `safe`: a lump that has not landed is earmarked, never spread into the weekly figure. A planned bill that already posted is not counted twice. */
    fun calc(db: JadeDB, today: CalendarDay): Result? {
        val p = db.profile ?: return null
        val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val b = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
        val d = CycleDays.of(bounds, true, today)
        val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
        val base = b.viewBudget - t.spent
        val window = db.upcoming.filter { it.date >= today.iso && it.date <= bounds.end.iso }
        val upIn = window.filter { it.isIn }.fold(0.0) { a, u -> a + u.amount }
        val used = hashSetOf<Int>(); val settled = mutableListOf<String>()
        val cycleTx = db.transactions.withIndex().filter { it.value.excluded != true && it.value.amount > 0 && bounds.contains(it.value.date) }
        for (item in window) {
            if (item.kind != "out") continue
            val k = Subscriptions.key(item.label)
            val day = CalendarDay.ofIso(item.date)
            if (k.isEmpty() || day == null) continue
            val from = CalendarDay.ofSerial(day.serial - 10).iso
            val m = cycleTx.firstOrNull { it.index !in used && keyMatch(k, Subscriptions.key(it.value.merchant)) && abs(it.value.amount - item.amount) <= 0.1 * item.amount && it.value.date >= from && it.value.date <= today.iso }
            if (m != null) { used.add(m.index); settled.add(item.id) }
        }
        val upOut = window.filter { it.kind == "out" && it.id !in settled }.fold(0.0) { a, u -> a + u.amount }
        val weeks = max(1.0, d.left / 7.0)
        val safe = base - upOut
        return Result(b.viewBudget, t.spent, base, upIn, upOut, safe, d.left, weeks, safe / weeks, bounds.end.iso, window.map { it.id }, settled, p.currency)
    }

    private fun alnum(c: Char) = Classifier.letter(c) || c.isDigit() || Character.getType(c).toByte() in setOf(Character.LETTER_NUMBER, Character.OTHER_NUMBER)

    /** Equal keys; one a prefix of the other at a word edge (shorter ≥ 4, next character not alphanumeric); or the label a whole word of the merchant: "Netflix" ↔ "NETFLIX.COM 4412". */
    fun keyMatch(lk: String, mk: String): Boolean {
        if (lk.isEmpty() || mk.isEmpty()) return false
        if (lk == mk) return true
        if (min(lk.length, mk.length) >= 4) {
            val (s, l) = if (lk.length <= mk.length) lk to mk else mk to lk
            if (l.startsWith(s) && l.length > s.length && !alnum(l[s.length])) return true
        }
        return lk.length >= 4 && mk.split(' ', '.', '\t', '\n', '\r', ' ').any { it == lk }
    }

    /** D9: a quarter of the cycle budget, never under €50 scaled. */
    fun pauseThreshold(r: Result) = max(FX.threshold(50.0, r.currency), r.budget * 0.25)
    fun needsPause(kind: String, amount: Double, r: Result) = kind == "out" && amount >= pauseThreshold(r)
    const val PAUSE_SECONDS = 8
    data class Pause(val days: Int?, val after: Double)
    /** Native leaves "about N days" out when there is no everyday spending left to measure against. */
    fun pause(amount: Double, r: Result): Pause {
        val left = r.baseRemaining; val raw = left / max(r.daysLeft, 1); val fl = FX.threshold(1.0, r.currency)
        val days = max(1, floor(amount / max(fl, raw) + 0.5).toInt())
        return Pause(if (raw >= fl) days else null, left - amount)
    }
}

val JadeDB.upcoming: List<Upcoming> get() = rawObject.table("upcoming").mapNotNull { r ->
    val id = r.s("id") ?: return@mapNotNull null; val date = r.s("date") ?: return@mapNotNull null
    Upcoming(id, if (r.s("kind") == "out") "out" else "in", r.s("label") ?: "", num(r["amount"]), date, r.s("note") ?: "")
}

fun JadeDB.addingUpcoming(kind: String, label: String, amount: Double, date: String, now: Instant = Instant.now()) = appendRow("upcoming", JsonObject(mapOf("id" to jstr(newId()), "kind" to jstr(if (kind == "out") "out" else "in"),
    "label" to jstr(label), "amount" to jnum(max(0.0, amount)), "date" to jstr(date), "note" to jstr(""), "currency" to jstr(profile?.currency ?: "EUR"), "created_at" to jstr(isoMillis(now)))))
fun JadeDB.deletingUpcoming(id: String) = dropRows("upcoming") { it.s("id") != id }

/** G9. Derived from transactions; its only table is `subscription_overrides`. */
object Subscriptions {
    data class Sub(val key: String, val label: String, val monthly: Double, val cadenceDays: Double?, val active: Boolean, val perCharge: Double, val count: Int, val months: Int, val lastDate: String, val lastAmount: Double, val crept: Boolean, val isSubCat: Boolean)

    private val rStrip = Regex("[0-9#*]"); private val rSp = Regex("\\s+")
    /** Lower-case, digits # * dropped, spaces squeezed, 28 UTF-16 units. */
    fun key(merchant: String): String = Classifier.trimWs(rSp.replace(rStrip.replace(merchant.lowercase(), ""), " ")).take(28)

    private class Event(val date: String, val serial: Int?, var amount: Double)

    /** A merchant filed under Subscriptions (or forced in), or 2+ events across 2+ months within a 12% spread, not frequent. `monthly` is what it costs now, at its cadence. */
    fun detect(db: JadeDB, today: CalendarDay): List<Sub> {
        val ovr = db.subscriptionOverrides
        val groups = linkedMapOf<String, MutableList<Transaction>>(); val seen = hashSetOf<String>()
        // a split receipt is a shop visit, never a subscription
        val parts = hashMapOf<String, Int>()
        for (t in db.transactions) t.receiptId?.let { parts[it] = (parts[it] ?: 0) + 1 }
        for (t in db.transactions) {
            if (t.excluded == true || t.amount <= 0 || t.debtLinked != null || !(t.receiptId?.let { parts[it] == 1 } ?: true)) continue
            val k = key(t.merchant)
            if (k.isEmpty() || !seen.add("$k|${t.date}|${JSNumber.toFixed(t.amount, 2)}")) continue
            groups.getOrPut(k) { mutableListOf() }.add(t)
        }
        val subs = mutableListOf<Sub>()
        for ((k, txns) in groups) {
            if (ovr[k] == "excluded") continue
            if (txns.all { it.category == "cash" } && ovr[k] != "included") continue   // an ATM habit is not a subscription
            val isSubCat = txns.any { it.category == "subscriptions" } || ovr[k] == "included"
            val raw = txns.sortedBy { it.date }   // stable: same-day ties keep their order
            val events = mutableListOf<Event>(); var firstSer: Int? = null
            for (t in raw) {
                val sr = CalendarDay.ofIso(t.date)?.serial; val f = firstSer
                if (sr != null && f != null && sr - f <= 5 && events.isNotEmpty()) events.last().amount = max(events.last().amount, t.amount)
                else { events.add(Event(t.date, sr, t.amount)); firstSer = sr }
            }
            fun upper(g: List<Int>) = if (g.isEmpty()) null else g.sorted()[g.size / 2]
            fun lower(g: List<Int>) = if (g.isEmpty()) null else g.sorted()[(g.size - 1) / 2]
            val evDays = events.mapNotNull { it.serial }
            val gaps = evDays.zipWithNext { a, b -> b - a }.filter { it in 1..400 }
            val eventGap = lower(gaps)
            val band = when { eventGap == null -> 0; eventGap <= 10 -> 1; eventGap <= 45 -> 2; eventGap <= 135 -> 3; else -> 4 }   // single, frequent, monthly, quarterly, annual
            val months = raw.map { it.date.take(7) }.toSet().size
            if (!isSubCat) {
                if (events.size < 2 || months < 2 || band == 1) continue
                // stable, or a stable history then ONE price RISE of at most 60% that has held: a rise must not drop a subscription off the list
                fun stable(x: List<Double>): Boolean { val a = x.sorted(); return (a.last() - a[0]) / max(a[a.size / 2], 0.01) <= 0.12 }
                val amts = events.map { it.amount }
                fun rise(i: Int): Boolean { val was = amts.subList(0, i).max(); val now = amts.subList(i, amts.size).min(); return stable(amts.subList(0, i)) && stable(amts.subList(i, amts.size)) && now > was && now <= was * 1.6 }
                if (!stable(amts) && (2 until max(2, amts.size)).none(::rise)) continue
            }
            val rawDays = raw.mapNotNull { CalendarDay.ofIso(it.date)?.serial }
            val rawGap = upper(rawDays.zipWithNext { a, b -> b - a }.filter { it >= 1 }) ?: eventGap ?: 1
            val total = raw.fold(0.0) { a, t -> a + t.amount }
            val span = ((rawDays.lastOrNull() ?: 0) - (rawDays.firstOrNull() ?: 0)).toDouble()
            val cadence: Double?; val m0: Double
            val lastEv = events.last().amount
            when (band) {
                0 -> { cadence = null; m0 = total }
                1 -> { cadence = rawGap.toDouble(); m0 = total / (span + rawGap) * 30.44 }
                2 -> {
                    cadence = 30.44
                    // twice a month only when it is the pattern (≥ 3/4 of gaps ≤ 20 days), not one extra charge
                    val short = gaps.filter { it <= 20 }
                    val perMonth = if (gaps.isNotEmpty() && short.size * 4 >= gaps.size * 3) max(1.0, roundAway(30.44 / short.sorted()[(short.size - 1) / 2])) else 1.0
                    m0 = lastEv * perMonth
                }
                3 -> { cadence = 91.31; m0 = lastEv * 30.44 / 91.31 }
                else -> { cadence = 365.25; m0 = lastEv * 30.44 / 365.25 }
            }
            val amts = raw.map { it.amount }.sorted()
            val last = raw.last()
            val active = today.serial - (rawDays.lastOrNull() ?: today.serial) <= roundAway((cadence ?: 30.44) * 1.5).toInt() + 7
            val prevMax = events.dropLast(1).maxOfOrNull { it.amount }
            subs.add(Sub(k, txns[0].merchant, cents(m0), cadence, active, amts[amts.size / 2], raw.size, months, last.date, last.amount, prevMax != null && lastEv > prevMax * 1.12, isSubCat))
        }
        return subs.sortedWith(compareByDescending<Sub> { it.active }.thenByDescending { it.monthly })   // stable: ties keep first-seen order
    }

    fun pctOfBudget(total: Double, b: Budget) = if (b.ccBudget > 0) floor(total / b.ccBudget * 100 + 0.5).toInt() else 0
}

val JadeDB.subscriptionOverrides: Map<String, String> get() = rawObject.table("subscription_overrides").mapNotNull { r -> r.s("merchant_key")?.let { k -> r.s("status")?.let { k to it } } }.toMap()

/** One row per key; null removes it, the way back. */
fun JadeDB.settingSubOverride(key: String, status: String?) = edit { o ->
    val rows = (o["subscription_overrides"] as? JsonArray).orEmpty().filter { (it as? JsonObject)?.s("merchant_key") != key }
    o["subscription_overrides"] = JsonArray(if (status != null) rows + JsonObject(mapOf("id" to jstr(newId()), "merchant_key" to jstr(key), "status" to jstr(status))) else rows)
}

data class PantryItem(val id: String, val emoji: String, val name: String, val price: Double, val freqDays: Int, val lastBought: String, val log: List<String>) { val learned: Boolean get() = log.size >= 3 }

/** G2: the pantry, when each thing runs out, the list that follows, and the cadence and prices it learns. */
object Shop {
    enum class Status { overdue, soon, ok }
    fun daysUntilDue(i: PantryItem, today: CalendarDay) = CalendarDay.ofIso(i.lastBought)?.let { it.serial + i.freqDays - today.serial } ?: 0
    fun status(days: Int) = if (days < 0) Status.overdue else if (days <= 3) Status.soon else Status.ok
    data class Row(val item: PantryItem, val days: Int, val status: Status)
    data class Week(val budget: Double, val actual: Double) {
        val left: Double get() = cents(budget - actual)
        val pctUsed: Int get() = floor(actual / max(budget, 1.0) * 100 + 0.5).toInt()
    }
    data class Page(val week: Week, val cycleBudget: Double, val pantry: List<Row>, val list: List<Row>) { val listTotal: Double get() = list.fold(0.0) { a, r -> a + r.item.price } }

    /** The weekly budget is groceries' share of the discretionary budget from the user's own last three cycles (10%...80%; 30% with no history). */
    fun page(db: JadeDB, today: CalendarDay): Page? {
        val p = db.profile ?: return null
        val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val b = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
        val d = CycleDays.of(bounds, true, today)
        val avg = Insights.catAverages(db, today)
        val g = avg["groceries"] ?: 0.0; val total = avg.values.fold(0.0) { a, v -> a + v }
        val share = if (total > 0 && g > 0) min(0.8, max(0.1, g / total)) else 0.3
        val budget = cents(b.ccBudget * share / (d.total / 7.0))
        val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
        val actual = cents((t.byCategory["groceries"] ?: 0.0) / max(1.0, d.passed / 7.0))
        val rows = db.pantry.map { i -> val n = daysUntilDue(i, today); Row(i, n, status(n)) }
        return Page(Week(budget, actual), b.ccBudget, rows.sortedWith(compareBy<Row> { it.status.ordinal }.thenBy { it.days }), rows.filter { it.status != Status.ok }.sortedBy { it.days })
    }

    /** The upper median of the gaps between distinct purchase days, 1...180 only. */
    fun medianGap(dates: List<String>): Int? {
        val ds = dates.toSet().sorted().mapNotNull(CalendarDay::ofIso)
        if (ds.size < 2) return null
        val gaps = ds.zipWithNext { a, b -> b.serial - a.serial }.filter { it in 1..180 }.sorted()
        return if (gaps.isEmpty()) null else gaps[gaps.size / 2]
    }

    /** One purchase: the log (distinct days, last ten), the last-bought day if later, a new cadence once three disagree by over 20%, the price as a 60/40 moving average. */
    internal fun bought(i: PantryItem, date: String, price: Double, currency: String?): Map<String, JsonElement> {
        val log = (i.log + date).toSet().sorted().takeLast(10)
        val upd = linkedMapOf<String, JsonElement>("bought_log" to JsonArray(log.map { jstr(it) }))
        if (i.lastBought.isEmpty() || date > i.lastBought) upd["last_bought"] = jstr(date)
        if (log.size >= 3) medianGap(log)?.let { med ->
            val cur = (if (i.freqDays > 0) i.freqDays else 14).toDouble()
            if (abs(med - cur) / cur > 0.2) upd["freq_days"] = JsonPrimitive(max(1, min(120, med)))
        }
        if (price > 0 && price < FX.threshold(500.0, currency)) upd["price"] = jnum(if (i.price > 0) cents(0.6 * i.price + 0.4 * price) else cents(price))
        return upd
    }

    private val rPrice = Regex("(\\d{1,3})[.,](\\d{2})(?!\\d)")

    /** Which items a receipt's text names (the whole name, or its first word when 4+ letters), and the line price when on it. */
    fun receiptMatches(text: String, pantry: List<PantryItem>): List<Pair<String, Double>> {
        val lines = text.split("\n").map { Classifier.trimWs(it).lowercase() }.filter { it.isNotEmpty() }
        val out = mutableListOf<Pair<String, Double>>()
        for (item in pantry) {
            val name = Classifier.trimWs(item.name.lowercase())
            if (name.length < 3) continue
            val first = name.split(Regex("\\s+")).firstOrNull() ?: ""
            val line = lines.firstOrNull { it.contains(name) || (first.length >= 4 && it.contains(first)) } ?: continue
            out.add(item.id to (rPrice.find(line)?.value?.replace(",", ".")?.toDoubleOrNull() ?: 0.0))
        }
        return out
    }
}

val JadeDB.pantry: List<PantryItem> get() = rawObject.table("pantry_items").mapNotNull { r ->
    val id = r.s("id") ?: return@mapNotNull null
    val freq = num(r["freq_days"]).toInt()
    PantryItem(id, r.s("emoji")?.takeIf { it.isNotEmpty() } ?: "🛒", r.s("name") ?: "", num(r["price"]), if (freq > 0) freq else 14, r.s("last_bought") ?: "",
        (r["bought_log"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }?.takeIf { it.size == (r["bought_log"] as JsonArray).size } ?: emptyList())
}

fun JadeDB.loggingPantryBought(id: String, date: String, price: Double = 0.0): JadeDB {
    val item = pantry.firstOrNull { it.id == id } ?: throw StoreWriteError("no item $id")
    val upd = Shop.bought(item, date, price, profile?.currency)
    return edit { o -> o.editRows("pantry_items") { r -> if (r.str("id") == id) r.putAll(upd) } }
}

fun JadeDB.addingPantryItem(emoji: String, name: String, price: Double, freqDays: Int, lastBought: String, now: Instant = Instant.now()): Pair<JadeDB, String> {
    val id = newId(); val e = Classifier.trimWs(emoji)
    return appendRow("pantry_items", JsonObject(mapOf("id" to jstr(id), "emoji" to jstr(if (e.isEmpty()) "📦" else e.take(2)), "name" to jstr(name), "price" to jnum(max(0.0, price)),
        "freq_days" to JsonPrimitive(if (freqDays > 0) freqDays else 14), "last_bought" to jstr(lastBought), "created_at" to jstr(isoMillis(now))))) to id
}
fun JadeDB.deletingPantryItem(id: String) = dropRows("pantry_items") { it.s("id") != id }

/** G10: net position, the money tree, the projection, and the bank balances under them. */
object Savings {
    data class Reported(val type: String, val amount: Double, val creditLimit: Boolean)
    data class Account(val id: String, val accountUid: String?, val bankName: String, val accountName: String?, val ibanMasked: String, val isCard: Boolean, val balance: Double?, val balanceAt: String?, val balanceType: String?, val reported: List<Reported>, val adjustment: Double) {
        /** Reported minus the adjustment; a bank that never reported is 0. */
        val effective: Double get() = (balance ?: 0.0) - adjustment
    }
    data class Totals(val bank: Double, val portfolio: Double, val extra: Double) { val total: Double get() = bank + portfolio + extra }

    /** The portfolio is the holdings' value in the BASE currency; one with no rate is left out. */
    fun totals(db: JadeDB, ctx: Invest.Ctx = Invest.Ctx(db.profile?.currency)): Totals =
        Totals(accounts(db).fold(0.0) { a, x -> a + x.effective }, Invest.totals(db.holdings, ctx).value, num(db.rawObject.table("profiles").firstOrNull()?.get("savings_extra")))

    fun accounts(db: JadeDB) = db.rawObject.table("bank_connections").mapNotNull { r ->
        val id = r.s("id") ?: return@mapNotNull null
        val all = (r["balance_all"] as? JsonArray)?.takeIf { a -> a.all { it is JsonObject } }.orEmpty().map { (it as JsonObject).let { a -> Reported(a.s("type") ?: "?", num(a["amount"]), (a["cl"] as? JsonPrimitive)?.takeIf { p -> !p.isString }?.booleanOrNull ?: false) } }
        val bal = r["balance"]
        Account(id, r.s("account_uid"), r.s("bank_name") ?: "Bank", r.s("account_name"), r.s("iban_masked") ?: "", r.s("account_type") == "CARD", if (bal == null || bal is JsonNull) null else num(bal), r.s("balance_at"), r.s("balance_type"), all, num(r["balance_adj"]))
    }

    /** The CASH safety net: bank plus other savings; the portfolio is invested, and shown beside the tree, not in it. Target 3 × (income − goal), else a scaled €6000. */
    data class Health(val net: Double, val target: Double, val h: Double) { val percent: Int get() = floor(h * 100 + 0.5).toInt() }
    fun health(db: JadeDB): Health {
        val t = totals(db); val net = t.bank + t.extra
        val b = db.profile?.let(Budget::of)
        val spare = max(0.0, (b?.income ?: 0.0) - (b?.investGoal ?: 0.0))
        val target = if (spare > 0) spare * 3 else FX.threshold(6000.0, db.profile?.currency)
        return Health(net, target, max(0.0, min(1.0, if (target > 0) net / target else 0.0)))
    }

    data class Tier(val key: String, val emoji: String, val title: String, val line: String)
    /** Research §3 (2026-11-22): money words, one per band; every line true at both band edges. */
    fun tier(h: Double) = when {
        h < 0.10 -> Tier("tree.t1", "🌱", L10n.tr("Just starting"), L10n.tr("Every euro you keep counts."))
        h < 0.30 -> Tier("tree.t2", "🌿", L10n.tr("Building up"), L10n.tr("A small start. Keep going."))
        h < 0.55 -> Tier("tree.t3", "🌳", L10n.tr("Under way"), L10n.tr("A good part of your goal is saved."))
        h < 0.85 -> Tier("tree.t4", "🌳", L10n.tr("Over halfway"), L10n.tr("More than half of your goal is saved."))
        else -> Tier("tree.t5", "🌳✨", L10n.tr("Well covered"), L10n.tr("At or close to your goal."))
    }

    data class Projection(val monthly: Double, val rate: Double, val years: Int, val grow: List<Double>, val flat: List<Double>) {
        val end: Double get() = grow.lastOrNull() ?: 0.0
        val contributed: Double get() = flat.lastOrNull() ?: 0.0
        val growth: Double get() = end - contributed
    }
    /** Monthly ≥ 0, the rate clamped to −5...20%, 1...40 years, compounded monthly; every point rounded as the web does. */
    fun project(start: Double, monthly: Double, rate: Double, years: Int): Projection {
        val m = max(0.0, monthly); val r = min(20.0, max(-5.0, rate)); val y = min(40, max(1, years)); val i = r / 100 / 12
        val grow = mutableListOf<Double>(); val flat = mutableListOf<Double>()
        for (year in 0..y) {
            val n = (year * 12).toDouble()
            val fv = if (i != 0.0) start * (1 + i).pow(n) + m * (((1 + i).pow(n) - 1) / i) else start + m * n
            grow.add(floor(fv + 0.5)); flat.add(floor(start + m * n + 0.5))
        }
        return Projection(m, r, y, grow, flat)
    }
    fun defaultMonthly(db: JadeDB) = db.profile?.let { max(0.0, Budget.of(it).investGoal) }?.takeIf { it > 0 } ?: 100.0

    private fun at(s: String) = try { OffsetDateTime.parse(s).toInstant() } catch (_: Exception) { null }
    /** Overview's card: dated by the OLDEST account, so it never looks fresher than its stalest. Null until a balance has landed: a connected bank that never reported is not €0. */
    data class BankSummary(val total: Double, val banks: List<String>, val asOf: String, val accounts: Int)
    fun bankSummary(accounts: List<Account>): BankSummary? {
        val have = accounts.filter { it.balance != null && it.balanceAt != null }
        if (have.isEmpty()) return null
        return BankSummary(cents(have.fold(0.0) { a, x -> a + x.effective }), have.map { it.bankName }.distinct(), have.mapNotNull { it.balanceAt }.minBy { at(it) ?: Instant.MIN }, have.size)
    }
}

fun JadeDB.settingSavingsExtra(v: Double) = settingProfileFields(mapOf("savings_extra" to jnum(max(0.0, cents(v)))))

fun JadeDB.settingBalanceAdjustment(connectionId: String, adj: Double): JadeDB {
    if (rawObject.table("bank_connections").none { it.s("id") == connectionId }) throw StoreWriteError("no connection $connectionId")
    return edit { o -> o.editRows("bank_connections") { r -> if (r.str("id") == connectionId) r["balance_adj"] = jnum(cents(adj)) } }
}

// ── Invest: each holding in its LISTING currency, every total converted into the BASE. Ports of Invest and Portfolio.swift. ──

data class Holding(val id: String, val symbol: String, val name: String = "", val qty: Double, val buyPrice: Double, val currentPrice: Double, val buyDate: String? = null, val buyDateConfirmed: Boolean = false,
                   val createdAt: String? = null, val currency: String? = null, val currencySrc: String? = null) {
    val key: String get() = symbol.uppercase()
    val listingCurrency: String? get() = if (currencySrc == "listing") currency else null
}

object Invest {
    data class Cur(val code: String, val guessed: Boolean)
    private fun code(s: String?): String? = s?.let { Classifier.trimWs(it).uppercase() }?.takeIf { c -> c.length == 3 && c.all { it in 'A'..'Z' } }
    internal val venueCurrency: Map<String, String> = buildMap {
        for ((c, ss) in listOf("EUR" to "DE F BE DU HM HA MU SG PA AS BR LS MI MC VI HE", "GBP" to "L IL", "CHF" to "SW", "SEK" to "ST", "DKK" to "CO", "NOK" to "OL", "ISK" to "IC",
            "CAD" to "TO V NE CN", "JPY" to "T", "HKD" to "HK", "CNY" to "SS SZ", "AUD" to "AX", "NZD" to "NZ", "SGD" to "SI", "KRW" to "KS", "TWD" to "TW", "INR" to "NS BO", "BRL" to "SA", "MXN" to "MX", "ARS" to "BA")) {
            for (x in ss.split(" ")) put(x, c)
        }
    }

    /** In order: the quote's; the market record's listing currency; `stored` (only when the row is marked as the listing's); the exchange suffix; `legacy`, an unmarked row's stored currency; else USD. The last three are guesses. */
    fun currency(symbol: String, fund: Fundamentals?, quote: Quote?, stored: String?, legacy: String? = null): Cur {
        code(quote?.currency)?.let { return Cur(it, false) }
        if (fund != null) code(fund.listedCurrency ?: fund.currency)?.let { return Cur(it, false) }
        code(stored)?.let { return Cur(it, false) }
        val s = symbol.uppercase(); val dot = s.lastIndexOf('.')
        if (dot >= 0) venueCurrency[s.substring(dot + 1)]?.let { return Cur(it, true) }
        code(legacy)?.let { return Cur(it, true) }
        return Cur("USD", true)
    }
    /** A holding's: its own marker is trusted, nothing else it stores is. */
    fun currency(h: Holding, fund: Fundamentals? = null, quote: Quote? = null) = currency(h.symbol, fund, quote, h.listingCurrency, if (h.listingCurrency == null) h.currency else null)
    /** The code to write to a row: only one learned from a quote or the market record, never a guess. */
    fun learned(symbol: String, fund: Fundamentals?, quote: Quote?) = currency(symbol, fund, quote, null).takeIf { !it.guessed }?.code
    /** Rows that should now be marked as the listing's. id to code. */
    fun backfill(hs: List<Holding>, fund: Map<String, Fundamentals>, quotes: Map<String, Quote> = emptyMap()) = hs.filter { it.currencySrc != "listing" }.mapNotNull { h -> learned(h.symbol, fund[h.key], quotes[h.key])?.let { h.id to it } }.toMap()
    fun isPence(c: String?) = c == "GBp" || c == "GBX" || c == "GBx"
    fun pounds(c: String?) = if (isPence(c)) "GBP" else c

    class Ctx(profileCurrency: String?, val live: Map<String, Double>? = null, val fund: Map<String, Fundamentals> = emptyMap(), val quotes: Map<String, Quote> = emptyMap()) {
        val base: String = (profileCurrency?.takeIf { it.isNotEmpty() } ?: "EUR").uppercase()
        fun cur(h: Holding) = currency(h, fund[h.key], quotes[h.key])
        fun convert(amt: Double, h: Holding) = FX.convert(amt, cur(h).code, base, live)
    }

    /** `excluded`: holdings with no rate to the base, left out of every figure. `mixed`: the P/L then excludes currency moves. */
    data class BaseTotals(val value: Double, val cost: Double, val excluded: Int, val excludedCodes: List<String>, val mixed: Boolean) {
        val pl: Double get() = value - cost
        val plp: Double get() = if (cost > 0) pl / cost * 100 else 0.0
    }
    fun totals(hs: List<Holding>, x: Ctx): BaseTotals {
        var v = 0.0; var cost = 0.0; var ex = 0; val codes = sortedSetOf<String>(); var mixed = false
        for (h in hs) {
            val c = x.cur(h); val k = Portfolio.calc(h)
            if (c.code != x.base) mixed = true
            val a = x.convert(k.value, h); val b = x.convert(k.cost, h)
            if (a == null || b == null) { ex += 1; codes.add(c.code); continue }
            v += a; cost += b
        }
        return BaseTotals(v, cost, ex, codes.toList(), mixed)
    }

    /** "€95.00"; a guess or a shared symbol away from the base reads "95.00 USD?". */
    fun money(v: Double, c: Cur, digits: Int = 2, base: String? = null): String = if (c.guessed || ambiguous(c, base)) Money.text(v, "", digits) + " " + label(c) else Money.text(v, Money.symbol(c.code), digits)
    fun label(c: Cur) = c.code + if (c.guessed) "?" else ""
    private val shared = listOf("USD", "CAD", "AUD", "SEK", "DKK", "NOK", "ISK")
    /** "$" could be USD, CAD or AUD: away from the base it is shown as the code. */
    fun ambiguous(c: Cur, base: String?) = base != null && c.code != base.uppercase() && c.code in shared
    fun axis(v: Double, c: Cur, base: String? = null) = if (c.guessed || ambiguous(c, base)) JSNumber.string(v) else Money.symbol(c.code) + JSNumber.string(v)
}

object Portfolio {
    data class Calc(val value: Double, val cost: Double, val pl: Double, val plp: Double)
    fun calc(h: Holding): Calc { val v = h.qty * h.currentPrice; val c = h.qty * h.buyPrice; val pl = v - c; return Calc(v, c, pl, if (c > 0) pl / c * 100 else 0.0) }

    private val rDay = Regex("^\\d{4}-\\d{2}-\\d{2}$")
    fun buyDate(h: Holding): String? = (h.buyDate?.takeIf { it.isNotEmpty() } ?: h.createdAt)?.take(10)?.takeIf { rDay.matches(it) }
    fun confirmed(h: Holding) = !h.buyDate.isNullOrEmpty() && h.buyDateConfirmed
    fun daysHeld(h: Holding, today: CalendarDay): Int? = buyDate(h)?.let(CalendarDay::ofIso)?.let { today.serial - it.serial }?.takeIf { it >= 0 }
    private fun js(x: Double) = floor(x + 0.5).toInt()

    fun heldLabel(days: Int?): String {
        if (days == null) return ""
        fun pl(n: Int, w: String) = "$n $w${if (n == 1) "" else "s"}"
        if (days < 31) return pl(days, "day")
        val mo = js(days / 30.44)
        if (mo < 12) return pl(mo, "month")
        var y = floor(days / 365.25).toInt(); var m = js((days - y * 365.25) / 30.44)
        if (m >= 12) { y += 1; m = 0 }
        return if (m > 0) "${y}y ${m}m" else pl(y, "year")
    }

    /** Annualised, only past a full year and only from a confirmed date. */
    fun cagr(h: Holding, today: CalendarDay): Double? {
        val c = calc(h); val d = daysHeld(h, today) ?: return null
        if (d < 365 || !confirmed(h) || c.cost <= 0 || c.value <= 0) return null
        return ((c.value / c.cost).pow(365.25 / d) - 1).times(100).takeIf { it.isFinite() }
    }

    sealed interface DraftResult { data class Ok(val symbol: String, val name: String, val qty: Double, val buyPrice: Double, val currentPrice: Double?, val buyDate: String, val dateTouched: Boolean) : DraftResult; data object Fill : DraftResult; data object Future : DraftResult }
    private val rFloat = Regex("^\\s*[+-]?(\\d+\\.?\\d*|\\.\\d+)")
    private fun parse(s: String) = rFloat.find(s.replace(",", "."))?.value?.trim()?.toDoubleOrNull()
    fun draft(symbol: String, name: String, qty: String, buyPrice: String, currentPrice: String, buyDate: String, dateTouched: Boolean, today: CalendarDay): DraftResult {
        val sym = symbol.trim().uppercase().take(8); val q = parse(qty); val b = parse(buyPrice)
        if (sym.isEmpty() || q == null || q <= 0 || b == null || b < 0) return DraftResult.Fill
        val date = if (buyDate.isEmpty()) today.iso else buyDate.take(10)
        if (date > today.iso) return DraftResult.Future
        return DraftResult.Ok(sym, name.trim(), q, b, if (Classifier.trimWs(currentPrice).isEmpty()) null else parse(currentPrice), date, dateTouched)
    }
}

val JadeDB.holdings: List<Holding> get() = rawObject.table("holdings").mapNotNull { r ->
    val id = r.s("id") ?: return@mapNotNull null
    fun s(k: String) = r.s(k)?.takeIf { it.isNotEmpty() }
    val conf = when (val e = r["buy_date_confirmed"]) {
        null, is JsonNull -> false
        is JsonPrimitive -> if (e.isString) e.content.isNotEmpty() else e.booleanOrNull ?: (e.doubleOrNull?.let { it != 0.0 } ?: false)
        else -> true
    }
    Holding(id, r.s("symbol") ?: "", r.s("name") ?: "", num(r["qty"]), num(r["buy_price"]), num(r["current_price"]), s("buy_date"), conf, s("created_at"), s("currency"), s("currency_src"))
}

/** Only a date the user changed is a real purchase date (confirmed); an untouched one on a new row writes none, on an edit keeps the stored one. */
fun JadeDB.savingHolding(id: String?, d: Portfolio.DraftResult.Ok, currentPrice: Double, now: Instant = Instant.now()): Pair<JadeDB, String> {
    val f = linkedMapOf<String, JsonElement>("symbol" to jstr(d.symbol), "name" to jstr(d.name), "qty" to jnum(d.qty), "buy_price" to jnum(d.buyPrice), "current_price" to jnum(currentPrice))
    if (d.dateTouched) { f["buy_date"] = jstr(d.buyDate); f["buy_date_confirmed"] = JsonPrimitive(true) } else if (id == null) f["buy_date_confirmed"] = JsonPrimitive(false)
    if (id != null) {
        if (rawObject.table("holdings").none { it.s("id") == id }) throw StoreWriteError("no holding $id")
        return edit { o -> o.editRows("holdings") { r -> if (r.str("id") == id) r.putAll(f) } } to id
    }
    val nid = newId()
    return appendRow("holdings", JsonObject(f + ("id" to jstr(nid)) + ("currency" to jstr(profile?.currency ?: "EUR")) + ("created_at" to jstr(isoMillis(now))))) to nid
}

data class WatchItem(val id: String, val symbol: String, val name: String, val note: String, val createdAt: String)
val JadeDB.watchlist: List<WatchItem> get() = rawObject.table("watchlist").mapNotNull { r -> r.s("id")?.let { WatchItem(it, r.s("symbol") ?: "", r.s("name") ?: "", r.s("note") ?: "", r.s("created_at") ?: "") } }

/** An upsert by symbol: a symbol already listed takes the new name and note but keeps its id and day. Null for an empty symbol. */
fun JadeDB.savingWatch(symbol: String, name: String, note: String, now: Instant = Instant.now()): Pair<JadeDB, String>? {
    val sym = symbol.trim().uppercase().take(12)
    if (sym.isEmpty()) return null
    var id = newId()
    val fields = mapOf("symbol" to jstr(sym), "name" to jstr(name.trim().take(80)), "note" to jstr(note.trim().take(300)))
    val next = edit { o ->
        val t = (o["watchlist"] as? JsonArray).orEmpty().toMutableList()
        val i = t.indexOfFirst { (it as? JsonObject)?.s("symbol")?.uppercase() == sym }
        if (i >= 0) { val r = t[i] as JsonObject; r.s("id")?.let { id = it }; t[i] = JsonObject(r + fields) }
        else {
            val row = linkedMapOf<String, JsonElement>(); row.putAll(fields); row["id"] = jstr(id); row["created_at"] = jstr(isoMillis(now))
            // the web's upsert matches on user_id + symbol: carry the store's owner so it still does
            o.objs("profiles").firstOrNull()?.get("user_id")?.let { row["user_id"] = it }
            t.add(JsonObject(row))
        }
        o["watchlist"] = JsonArray(t)
    }
    return next to id
}

/** An unfired price target on a symbol neither held nor watched goes. */
private fun Store.droppingOrphanTargets(): Int {
    fun sym(o: JsonObject) = ((o["symbol"] as? JsonPrimitive)?.content ?: "nil").uppercase()
    val own = (objs("holdings") + objs("watchlist")).map(::sym).toSet()
    val targets = objs("price_targets")
    val left = targets.filter { x ->
        val f = x["fired_at"]
        val fired = f != null && f !is JsonNull && !((f as? JsonPrimitive)?.takeIf { it.isString }?.content?.isEmpty() ?: false)
        fired || sym(x) in own
    }
    if (left.size != targets.size) this["price_targets"] = JsonArray(left)
    return targets.size - left.size
}

fun JadeDB.removingWatch(ids: Collection<String>): Pair<JadeDB, Int> {
    var removed = 0
    return edit { o ->
        o["watchlist"] = JsonArray(o.objs("watchlist").filter { (it.s("id") ?: "") !in ids })
        removed = o.droppingOrphanTargets()
    } to removed
}

fun JadeDB.deletingHoldings(ids: Collection<String>): Pair<JadeDB, Int> {
    var removed = 0
    return edit { o ->
        o["holdings"] = JsonArray(o.objs("holdings").filter { (it.s("id") ?: "") !in ids })
        removed = o.droppingOrphanTargets()
    } to removed
}
