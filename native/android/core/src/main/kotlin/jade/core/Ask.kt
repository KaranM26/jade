package jade.core

import java.text.BreakIterator
import java.time.Instant
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** Flow 05, Ask Jade. Port of AskAPI, AskContext, AskBar, AskActions and Chats. */
private fun graphemes(s: String, n: Int): String {
    val b = BreakIterator.getCharacterInstance(Locale.ROOT); b.setText(s); var end = 0
    repeat(n) { val e = b.next(); if (e == BreakIterator.DONE) return s; end = e }
    return s.substring(0, end)
}
private fun utf16(s: String, n: Int): String = if (s.length <= n) s else s.substring(0, if (s[n - 1].isHighSurrogate()) n - 1 else n)
private fun JsonElement?.string() = (this as? JsonPrimitive)?.takeIf { it.isString }?.content
private fun newUuid() = UUID.randomUUID().toString().lowercase(Locale.ROOT)
private fun Double.cents() = floor(this * 100 + 0.5) / 100
private fun obj(vararg p: Pair<String, JsonElement>) = JsonObject(mapOf(*p))

/** The body IS the privacy boundary: the question, the last eight turns, the context line and nothing more. It leaves through a Mask that REQUIRES the tagger, so Ask cannot run on the weaker list alone. The chat saved on the phone is never masked. */
class AskApi(private val client: CloudClient) {
    data class Turn(val role: String, val text: String)

    fun ask(question: String, history: List<Turn>, context: String, db: JadeDB?, tagger: (String) -> List<IntRange>, kind: String? = null, extra: List<String> = emptyList()): String {
        val mask = Mask(db, listOf(question) + history.map { it.text } + context + extra, tagger = tagger)
        val data = client.invoke("ask-finly", body(question, history, context, kind), mask)
        val o = try { JadeDB.json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null }
        val error = o?.get("error").string()
        if (error == "gate") (o?.get("gate") as? JsonObject)?.let { g -> g["reason"].string()?.let { r -> throw CloudError.Gate(GateDenial(r, g["tier"].string(), (g["remaining"] as? JsonPrimitive)?.doubleOrNull?.toInt(), g["feature"].string(), g["resets"].string())) } }
        if (error != null) throw CloudError.Server(error)
        return o?.get("text").string()?.trim()?.takeIf { it.isNotEmpty() } ?: throw CloudError.Decoding(L10n.tr("{0} returned an empty response", "Jade"))
    }

    companion object {
        /** The last eight turns before the question, blanks dropped, each capped at 1,500 characters. */
        fun history(turns: List<Turn>) = turns.takeLast(8).filter { it.text.isNotBlank() }.map { Turn(it.role, graphemes(it.text, 1500)) }
        fun body(question: String, history: List<Turn>, context: String, kind: String? = null): JsonObject = buildJsonObject {
            put("question", question)
            putJsonArray("history") { history.forEach { t -> add(obj("role" to JsonPrimitive(t.role), "text" to JsonPrimitive(t.text))) } }
            put("context", context); put("lang", L10n.language); kind?.let { put("kind", it) }
        }
    }
}

/** `buildAIContext()`: a computed SUMMARY, never the ledger. Checked against the real JS. Any widening of this is a privacy-policy change: Karan's call. */
object AskContext {
    val omittedLinePrefixes = listOf("Available app modules the assistant can enable:")
    private val goals = mapOf("budgeting" to "Get spending under control", "bills" to "Bills & subscriptions", "saving" to "Build savings", "debt" to "Pay off debt", "investing" to "Start investing")
    private val shortMonths = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec")
    private fun period(b: CycleBounds) = "${shortMonths[b.start.month - 1]} ${b.start.day} – ${shortMonths[b.end.month - 1]} ${b.end.day}"
    fun loadOrder(tx: List<Transaction>) = tx.sortedByDescending { it.date }

    fun build(db: JadeDB, today: CalendarDay): String? {
        val p = db.profile ?: return null
        val b = Budget.of(p); val cur = Money.symbol(p.currency); val n = JSNumber::string; val f = JSNumber::toFixed
        val lines = arrayListOf<String>()
        val code = p.currency?.takeIf { it.isNotEmpty() } ?: "EUR"; val country = p.country?.takeIf { it.isNotEmpty() }
        val parts = buildList {
            country?.let { c -> add("country " + ((BankRail.countries + ("OTHER" to "Other")).firstOrNull { it.first == c }?.second ?: c)) }
            add("currency $code"); p.ageBand?.takeIf { it.isNotEmpty() }?.let { add("age $it") }; p.goal?.takeIf { it.isNotEmpty() }?.let { add("primary goal: ${goals[it] ?: it}") }
        }
        lines.add("User demographics: ${parts.joinToString(", ")}. Use the $code currency${if (country != null) " and norms of their country" else ""} in answers.")
        val fx = b.fixedExpenses.joinToString(", ") { "${it.label} $cur${n(it.amount)}" }
        // D-founder-24 (2026-12-14): plain bookkeeping. The setup answers are the PLAN; the ledger is what happened.
        lines.add("User plan (setup answers; a plan only, NEVER subtracted from what happened): expected income $cur${n(b.income)}/mo, usual bills: ${fx.ifEmpty { "none set" }} (total $cur${n(b.fixed)}), savings goal $cur${n(b.investGoal)} (cycle starts day ${b.cycleDay}).")
        lines.add("Money model: every payment is money in, money out, or moved between the user's own accounts (moved counts nowhere). Money out is Bills (regular commitments, amounts may vary) or Everyday, by category. Left over = money in − bills − everyday. Never describe spending as 'of a budget'; if the user set a savings goal, free to spend = left over − bills still to come − savings goal.")
        if (p.salaryTiming == "month_end") lines.add("Salary timing: the user is paid on the LAST WORKING DAY of the month (this month: ${Insights.lastWorkingDay(today.year, today.month).iso}). Low income figures before that date are normal and expected, never a concern.")
        val cats = chartCategories(db, b); val rule = db.cycleRule
        for (offset in 3 downTo 0) {
            val bounds = CycleBounds.offset(offset, rule, today)
            val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys)
            val top = cats.withIndex().filter { (t.byCategory[it.value.first] ?: 0.0) > 0 }.sortedByDescending { t.byCategory[it.value.first] ?: 0.0 }.joinToString(", ") { "${it.value.second} $cur${f(t.byCategory[it.value.first] ?: 0.0, 0)}" }
            var bills = 0.0
            for ((k, v) in t.byCategory) if (Categories.group(k, p.categoryGroups) == Categories.Group.BILLS) bills += v
            lines.add("${if (offset == 0) "CURRENT cycle" else "Cycle"} (${period(bounds)}): money in $cur${f(t.income, 0)}, bills $cur${f(bills, 0)}, everyday $cur${f(t.spent - bills, 0)}, left over $cur${f(t.income - t.spent, 0)}. Breakdown: ${top.ifEmpty { "none" }}.")
        }
        val d = CycleDays.of(CycleBounds.offset(0, rule, today), true, today)
        lines.add("Today is day ${d.passed} of ${d.total} in the current cycle (${d.left} days left).")
        val groceries = loadOrder(db.transactions).filter { it.category == "groceries" && it.excluded != true }.take(10).joinToString(", ") { "${it.merchant} $cur${f(it.amount, 0)} (${it.date})" }
        if (groceries.isNotEmpty()) lines.add("Recent grocery purchases: $groceries.")
        return lines.joinToString("\n")
    }
}

/** Flow 05 §3: the bar is search AND ask. A lookup is answered on the phone; a question goes to the model. Nothing reaches the model unless the user has SEEN "Ask Jade" on the button. */
object AskBar {
    enum class Route { empty, search, ask, noMatch }
    private const val MAX_LOOKUP_WORDS = 4
    private val openers = ("why how what whats what's when where which who should can could will would is are am do does did set move change add make create increase decrease reduce raise lower cut help explain plan budget " +
        "warum wieso weshalb wie was wann wo welche welcher welches wer soll sollte kann könnte ist sind habe hab setze setz verschiebe ändere erhöhe senke reduziere hilf erkläre plane leg").split(" ").toSet()

    fun route(input: String, index: SearchIndex, inThread: Boolean = false): Route {
        val t = input.trim()
        return when {
            t.isEmpty() -> Route.empty
            inThread || isQuestion(t) -> Route.ask
            index.matches(t) -> Route.search
            words(t).size > MAX_LOOKUP_WORDS -> Route.ask
            else -> Route.noMatch
        }
    }
    private fun isQuestion(t: String) = t.endsWith("?") || words(t).firstOrNull() in openers
    private fun words(t: String) = t.lowercase().split(Regex("""[\s,!]+""")).filter { it.isNotEmpty() }

    class SearchIndex(merchants: List<String>, categoryNames: List<String>) {
        private val merchants = merchants.map(Classifier::cleanMerchant).toSet().filter { it.isNotEmpty() }
        private val categoryNames = categoryNames.map { it.lowercase().replace("_", " ") }
        constructor(db: JadeDB) : this(db.transactions.map { it.merchant }, db.categoryKeys + db.customCategories.map { it.label })
        fun matches(t: String) = amount(t) != null || isDate(t) || name(t)
        private fun name(t: String): Boolean {
            val q = Classifier.cleanMerchant(t)
            if (q.codePointCount(0, q.length) < 2) return false
            return categoryNames.any { it == q || it.startsWith(q) } || merchants.any { Classifier.keywordMatch(it, q) }
        }
    }

    /** "12.50", "12,50", "€12", "1.234,56". Only when the WHOLE input is an amount. */
    fun amount(text: String): Double? {
        val t = text.replace("€", "").replace(Regex("eur", RegexOption.IGNORE_CASE), "").trim()
        if (!Regex("""^\d{1,3}([.,]\d{3})*([.,]\d{1,2})?$|^\d+([.,]\d{1,2})?$""").containsMatchIn(t)) return null
        val dec = Regex("""[.,]\d{1,2}$""").find(t)
        return (if (dec != null) t.substring(0, dec.range.first).replace(".", "").replace(",", "") + "." + dec.value.drop(1) else t.replace(".", "").replace(",", "")).toDoubleOrNull()
    }

    private val months = mapOf("january" to 1, "jan" to 1, "januar" to 1, "jänner" to 1, "jän" to 1, "february" to 2, "feb" to 2, "februar" to 2, "march" to 3, "mar" to 3, "märz" to 3, "mär" to 3, "april" to 4, "apr" to 4, "may" to 5, "mai" to 5,
        "june" to 6, "jun" to 6, "juni" to 6, "july" to 7, "jul" to 7, "juli" to 7, "august" to 8, "aug" to 8, "september" to 9, "sep" to 9, "sept" to 9, "october" to 10, "oct" to 10, "oktober" to 10, "okt" to 10, "november" to 11, "nov" to 11, "december" to 12, "dec" to 12, "dezember" to 12, "dez" to 12)

    fun isDate(text: String): Boolean {
        val t = text.trim().lowercase()
        if (Regex("""^\d{4}-\d{2}(-\d{2})?$""").containsMatchIn(t) || Regex("""^\d{1,2}\.\d{1,2}\.(\d{2}|\d{4})?$""").containsMatchIn(t)) return true
        val w = words(t); val first = w.firstOrNull() ?: return false
        return first in months && (w.size == 1 || (w.size == 2 && Regex("""^\d{4}$""").containsMatchIn(w[1])))
    }

    private fun dateMatcher(text: String): ((String) -> Boolean)? {
        if (!isDate(text)) return null
        val t = text.trim().lowercase()
        if (t[0].isDigit() && '-' in t) return { it.startsWith(t) }
        if (t[0].isDigit()) {
            val p = t.split(".").mapNotNull { it.toIntOrNull() }; if (p.size < 2) return null
            val md = "-%02d-%02d".format(Locale.ROOT, p[1], p[0])
            if (p.size == 3) { val y = if (p[2] < 100) 2000 + p[2] else p[2]; val want = "%04d".format(Locale.ROOT, y) + md; return { it == want } }
            return { it.endsWith(md) }
        }
        val w = words(t); val m = months[w[0]] ?: return null; val mm = "-%02d-".format(Locale.ROOT, m)
        return if (w.size == 2) { d -> d.startsWith(w[1] + mm) } else { d -> d.drop(4).startsWith(mm) }
    }

    /** Same matching as `route`, so a query the button calls "Search" has something to show. Newest first. */
    fun results(input: String, db: JadeDB): List<Transaction> {
        val t = input.trim(); if (t.isEmpty()) return emptyList()
        val a = amount(t); val day = dateMatcher(t)
        val match: (Transaction) -> Boolean = when {
            a != null -> { x -> abs(abs(x.amount) - a) < 0.005 }
            day != null -> { x -> day(x.date) }
            else -> {
                val q = Classifier.cleanMerchant(t)
                val keys = (db.categoryKeys.map { it to it.replace("_", " ") } + db.customCategories.map { it.key to it.label.lowercase() } + Categories.builtIn.map { it to CategoryLabels.label(it).lowercase() }).filter { it.second == q || it.second.startsWith(q) }.map { it.first }.toSet()
                val f = { x: Transaction -> x.category in keys || Classifier.keywordMatch(Classifier.cleanMerchant(x.merchant), q) }; f
            }
        }
        return AskContext.loadOrder(db.transactions).filter(match)
    }
}

data class ChatMessage(val role: String, val text: String, val isError: Boolean = false, val entryId: String? = null)
data class ChatThread(val id: String, val title: String, val created: String, val updated: String, val messages: List<ChatMessage>)

/** Saved conversations, in the encrypted store: a chat holds the user's numbers. The web's caps: 30 conversations, 200 messages each, oldest go first. */
object Chats {
    const val MAX_THREADS = 30
    const val MAX_MESSAGES = 200
    fun title(text: String): String {
        val t = text.trim().split(Regex("""\s+""")).filter { it.isNotEmpty() }.joinToString(" ")
        if (t.isEmpty()) return L10n.tr("New chat")
        return if (t.codePointCount(0, t.length) > 42) graphemes(t, 42) + "…" else t
    }
}
private val JadeDB.storedChats: List<ChatThread> get() = rawObject.table("chats").mapNotNull { r ->
    val msgs = (r["messages"] as? JsonArray ?: return@mapNotNull null).map { m -> (m as? JsonObject)?.let { o -> ChatMessage(o["role"].string() ?: return@mapNotNull null, o["text"].string() ?: return@mapNotNull null, (o["is_error"] as? JsonPrimitive)?.booleanOrNull ?: false, o["entry_id"].string()) } ?: return@mapNotNull null }
    ChatThread(r["id"].string() ?: return@mapNotNull null, r["title"].string() ?: return@mapNotNull null, r["created"].string() ?: return@mapNotNull null, r["updated"].string() ?: return@mapNotNull null, msgs)
}
val JadeDB.chats: List<ChatThread> get() = storedChats.sortedByDescending { it.updated }
private fun JadeDB.writingChats(threads: List<ChatThread>) = edit { o ->
    o["chats"] = JsonArray(threads.map { t -> buildJsonObject {
        put("id", t.id); put("title", t.title); put("created", t.created); put("updated", t.updated)
        putJsonArray("messages") { t.messages.forEach { m -> add(buildJsonObject { put("role", m.role); put("text", m.text); put("is_error", m.isError); m.entryId?.let { put("entry_id", it) } }) } }
    } })
}
fun JadeDB.savingChat(thread: ChatThread): JadeDB {
    val all = storedChats.toMutableList(); val i = all.indexOfFirst { it.id == thread.id }
    if (i >= 0) all[i] = thread else all.add(thread)
    return writingChats(all.takeLast(Chats.MAX_THREADS).map { it.copy(messages = it.messages.takeLast(Chats.MAX_MESSAGES)) })
}
/** A thread exists from its first question, keeps its id and `created`, and is titled from that question. Null with no question yet. */
fun JadeDB.savingChat(id: String?, created: String?, messages: List<ChatMessage>, now: Instant = Instant.now()): Pair<JadeDB, ChatThread>? {
    val first = messages.firstOrNull { it.role == "user" } ?: return null
    val stamp = isoMillis(now)
    val t = ChatThread(id ?: newUuid(), Chats.title(first.text), created ?: stamp, stamp, messages)
    return savingChat(t) to t
}
fun JadeDB.deletingChat(id: String) = writingChats(storedChats.filter { it.id != id })

data class PantryDraft(val emoji: String, val name: String, val price: Double, val freqDays: Int)
data class HoldingDraft(val symbol: String, val name: String, val qty: Double, val buyPrice: Double, val currentPrice: Double)
data class WatchDraft(val symbol: String, val name: String, val note: String)
data class FieldChange(val field: String, val before: JsonElement, val after: JsonElement)
data class AILogEntry(val id: String, val createdAt: String, val question: String, val changes: List<FieldChange>, val status: String)

sealed interface AIAction {
    data class UpdateProfile(val fields: Map<String, JsonElement>, val noted: List<String>) : AIAction
    data class ChartsIncludeFixed(val on: Boolean) : AIAction
    data class SalaryTiming(val timing: String?) : AIAction
    data class Recategorize(val merchant: String, val category: String) : AIAction
    data class EnableModule(val module: String) : AIAction
    data class CleanSubscriptions(val names: List<String>) : AIAction
    data class AddPantry(val items: List<PantryDraft>) : AIAction
    data class AddHoldings(val items: List<HoldingDraft>) : AIAction
    data class AddWatchlist(val items: List<WatchDraft>) : AIAction

    companion object {
        private val block = Regex("""```json\s*([\s\S]*?)```""")
        private val leadingFloat = Regex("""^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?""")
        private val plainNumber = Regex("""^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$""")

        /** `+v` in JS: a number, or a fully numeric string. */
        private fun jsNumber(v: JsonElement?): Double? = when {
            v is JsonNull -> 0.0
            v is JsonPrimitive && !v.isString -> v.booleanOrNull?.let { if (it) 1.0 else 0.0 } ?: v.doubleOrNull?.takeIf { it.isFinite() }
            v is JsonPrimitive -> v.content.trim().let { t -> if (t.isEmpty()) 0.0 else if (plainNumber.matches(t)) t.toDoubleOrNull()?.takeIf { it.isFinite() } else null }
            else -> null
        }
        /** `parseFloat(v)`: the leading numeric prefix, or null. */
        private fun parseFloat(v: JsonElement?): Double? = when {
            v is JsonPrimitive && !v.isString -> if (v.booleanOrNull != null) null else v.doubleOrNull?.takeIf { it.isFinite() }
            v is JsonPrimitive -> leadingFloat.find(v.content.trim())?.value?.toDoubleOrNull()
            else -> null
        }
        /** `String(e.label||'')`. */
        private fun jsString(v: JsonElement?): String = when {
            v is JsonPrimitive && v.isString -> v.content
            v is JsonPrimitive -> v.booleanOrNull?.let { if (it) "true" else "" } ?: v.doubleOrNull?.let { if (it == 0.0) "" else JSNumber.string(it) } ?: ""
            else -> ""
        }

        /** The first ```json block, parsed and clamped. Null means nothing to do: no block, bad JSON, an unknown action, or an update with no valid field. */
        fun parse(raw: String, currency: String, code: String? = null): AIAction? {
            val m = block.find(raw) ?: return null
            val a = try { JadeDB.json.parseToJsonElement(m.groupValues[1]) as? JsonObject } catch (_: Exception) { null } ?: return null
            return when (a["action"].string() ?: return null) {
                "set_salary_timing" -> SalaryTiming(if (a["timing"].string() == "month_end") "month_end" else null)
                "recategorize_merchant" -> { val mm = jsString(a["merchant"]).trim(); val c = jsString(a["category"]).trim(); if (mm.isEmpty() || c.isEmpty()) null else Recategorize(graphemes(mm, 80), graphemes(c, 40)) }
                "add_pantry_items" -> (a["items"] as? JsonArray)?.take(15)?.mapNotNull { e ->
                    val o = e as? JsonObject ?: return@mapNotNull null
                    val name = utf16(jsString(o["name"]), 60); if (name.isEmpty()) return@mapNotNull null
                    val em = o["emoji"].string()?.trim().orEmpty(); val fr = parseFloat(o["freq_days"])?.toInt() ?: 0
                    PantryDraft(if (em.isEmpty()) "🛒" else graphemes(em, 1), name, max(0.0, min(FX.threshold(500.0, code), parseFloat(o["price"]) ?: 0.0)), max(1, min(120, if (fr == 0) 14 else fr)))
                }?.takeIf { it.isNotEmpty() }?.let { AddPantry(it) }
                "add_holdings" -> (a["items"] as? JsonArray)?.take(15)?.mapNotNull { e ->
                    val o = e as? JsonObject ?: return@mapNotNull null
                    val sym = utf16(jsString(o["symbol"]).uppercase(), 8); val qty = parseFloat(o["qty"]) ?: 0.0
                    if (sym.isEmpty() || qty <= 0 || qty > MAX_HOLDING_QTY) return@mapNotNull null   // the web lands a sliver of a share; dropped here, as on iOS. D-security-11: so is a hallucinated 1e30
                    val buy = min(MAX_HOLDING_PRICE, parseFloat(o["buy_price"]) ?: 0.0); val c = min(MAX_HOLDING_PRICE, parseFloat(o["current_price"]) ?: 0.0)
                    HoldingDraft(sym, utf16(jsString(o["name"]), 60), qty, max(0.0, buy), max(0.0, if (c != 0.0) c else buy))
                }?.takeIf { it.isNotEmpty() }?.let { AddHoldings(it) }
                "add_watchlist" -> (a["items"] as? JsonArray)?.take(10)?.mapNotNull { e ->
                    val o = e as? JsonObject ?: return@mapNotNull null
                    val sym = jsString(o["symbol"]).trim().uppercase(); if (sym.isEmpty()) null else WatchDraft(sym, jsString(o["name"]), jsString(o["note"]))
                }?.takeIf { it.isNotEmpty() }?.let { AddWatchlist(it) }
                "clean_subscriptions" -> (a["exclude"] as? JsonArray)?.take(20)?.map { jsString(it) }?.filter { Subscriptions.key(it).isNotEmpty() }?.takeIf { it.isNotEmpty() }?.let { CleanSubscriptions(it) }
                "enable_module" -> a["module"].string()?.takeIf { x -> Modules.all.any { it.id == x } }?.let { EnableModule(it) }
                "set_charts_include_fixed" -> ChartsIncludeFixed((a["enabled"] as? JsonPrimitive)?.let { (!it.isString && it.booleanOrNull == true) || (it.isString && it.content == "true") } ?: false)
                "update_profile" -> {
                    val fields = linkedMapOf<String, JsonElement>(); val noted = arrayListOf<String>()
                    fun money(key: String, label: String) {
                        val v = a[key]; if (v == null || v is JsonNull) return
                        val n = jsNumber(v) ?: return
                        if (n < 0 || n >= FX.threshold(100000.0, code)) return
                        val c = n.cents(); fields[key] = jnum(c); noted.add("$label $currency${JSNumber.string(c)}")
                    }
                    money("income", "income"); money("invest_goal", L10n.tr("invest goal"))
                    (a["fixed_expenses"] as? JsonArray)?.let { list ->
                        val fx = list.take(20).mapNotNull { e ->
                            val o = e as? JsonObject ?: return@mapNotNull null
                            val l = graphemes(jsString(o["label"]), 40).trim()
                            if (l.isEmpty()) null else l to max(0.0, min(FX.threshold(50000.0, code), parseFloat(o["amount"]) ?: 0.0))
                        }
                        // D-security-11: fixed_expenses REPLACES the whole list, so an empty or unusable one is never applied (it would wipe every fixed cost); as on iOS
                        if (fx.isNotEmpty()) {
                            fields["fixed_expenses"] = JsonArray(fx.map { obj("label" to JsonPrimitive(it.first), "amount" to jnum(it.second)) })
                            val shown = fx.joinToString(", ") { "${it.first} $currency${JSNumber.string(it.second)}" }
                            noted.add(L10n.tr("fixed costs: {0}", shown))
                        }
                    }
                    if (fields.isEmpty()) null else UpdateProfile(fields, noted)
                }
                else -> null
            }
        }
    }
}

/** Upper bounds for a model-written holding (D-security-11); the same numbers as iOS AskActions. */
private const val MAX_HOLDING_QTY = 1_000_000_000.0
private const val MAX_HOLDING_PRICE = 10_000_000.0

object AskReply {
    fun prose(text: String) = deDash(text.trim()).replace(Regex("""```json[\s\S]*?```"""), "").trim()
    fun deDash(s: String) = s.replace(Regex("""\s*—\s*"""), ", ")
}

/** Two JSON values alike, a number being a number however it was written. */
private fun same(a: JsonElement?, b: JsonElement?): Boolean = when {
    a is JsonPrimitive && b is JsonPrimitive && !a.isString && !b.isString && a !is JsonNull && b !is JsonNull && a.doubleOrNull != null && b.doubleOrNull != null -> a.doubleOrNull == b.doubleOrNull
    a is JsonArray && b is JsonArray -> a.size == b.size && a.indices.all { same(a[it], b[it]) }
    a is JsonObject && b is JsonObject -> a.keys == b.keys && a.keys.all { same(a[it], b[it]) }
    else -> (a ?: JsonNull) == (b ?: JsonNull)
}

val JadeDB.aiLog: List<AILogEntry> get() = rawObject.table("ai_log").mapNotNull { r ->
    val changes = (r["changes"] as? JsonArray ?: return@mapNotNull null).map { c -> (c as? JsonObject)?.let { o -> FieldChange(o["field"].string() ?: return@mapNotNull null, o["before"] ?: return@mapNotNull null, o["after"] ?: return@mapNotNull null) } ?: return@mapNotNull null }
    AILogEntry(r["id"].string() ?: return@mapNotNull null, r["created_at"].string() ?: return@mapNotNull null, r["question"].string() ?: return@mapNotNull null, changes, r["status"].string() ?: return@mapNotNull null)
}.reversed()
fun JadeDB.profileValues(keys: List<String>): Map<String, JsonElement> = keys.associateWith { rawProfile?.get(it) ?: JsonNull }
private fun JadeDB.appendingAILog(e: AILogEntry) = appendRow("ai_log", buildJsonObject {
    put("id", e.id); put("created_at", e.createdAt); put("question", e.question); put("status", e.status)
    put("changes", JsonArray(e.changes.map { c -> obj("field" to JsonPrimitive(c.field), "before" to c.before, "after" to c.after) }))
})
private fun JadeDB.settingAILogStatus(id: String, status: String): JadeDB {
    if (aiLog.none { it.id == id }) throw StoreWriteError(id)
    return edit { o -> o.editRows("ai_log") { r -> if (r.str("id") == id) r["status"] = JsonPrimitive(status) } }
}

object AskActions {
    data class Outcome(val db: JadeDB, val entry: AILogEntry?, val note: String)
    private const val MERCHANT = "merchant_category:"
    private const val PANTRY = "pantry_items:added"
    private const val HOLDINGS = "holdings:added"
    private const val WATCH = "watchlist:added"
    private const val SUBS = "subscriptions:excluded"
    private val money = setOf("plan", "subscriptions", "debt", "savings", "shop")
    private val invest = setOf("portfolio", "watchlist")
    /** Android's tabs always group these, so there is always a group to name. */
    private fun place(m: String) = if (m in money) L10n.tr("Find it under {0}.", L10n.tr("Money")) else if (m in invest) L10n.tr("Find it under {0}.", L10n.tr("Invest")) else L10n.tr("Find it in the tab bar.")
    private fun moduleLabel(m: String) = Modules.all.firstOrNull { it.id == m }?.label ?: m
    private val noBudget get() = L10n.tr("There is no budget on this phone yet, so nothing was changed.")
    private fun modules(db: JadeDB) = db.profileValues(listOf("enabled_modules")).getValue("enabled_modules")
    private fun log(now: Instant, question: String, changes: List<FieldChange>) = AILogEntry(newUuid(), isoMillis(now), graphemes(question, 300), changes, "applied")

    /** One write holding the change AND its log row, so a change can never exist without its undo. */
    fun apply(action: AIAction, question: String, db: JadeDB, now: Instant = Instant.now(), today: CalendarDay = CalendarDay.today(), tier: String = Modules.PHONE_TIER): Outcome {
        val fields: Map<String, JsonElement> = when (action) {
            is AIAction.SalaryTiming -> mapOf("salary_timing" to (action.timing?.let { JsonPrimitive(it) } ?: JsonNull))
            // D-founder-24 (2026-12-14): every payment always counts, bills included; there is no switch any more
            is AIAction.ChartsIncludeFixed -> return Outcome(db, null, L10n.tr("Nothing to change: {0} now always counts every payment, rent and bills included, and never subtracts your plan from what happened.", "Jade"))
            is AIAction.UpdateProfile -> action.fields
            is AIAction.Recategorize -> return recategorize(action.merchant, action.category, question, db, now)
            is AIAction.CleanSubscriptions -> return cleanSubscriptions(action.names, question, db, now, today)
            is AIAction.AddPantry -> return addPantry(action.items, question, db, now, today)
            is AIAction.AddHoldings -> return addHoldings(action.items, question, db, now, tier)
            is AIAction.AddWatchlist -> return addWatchlist(action.items, question, db, now)
            is AIAction.EnableModule -> {
                val l = moduleLabel(action.module)
                if (db.profile != null && action.module in db.enabledModules) return Outcome(db, null, L10n.tr("The {0} tab is already on.", l))
                if (Modules.locked(action.module, tier)) return Outcome(db, null, L10n.tr("{0} is part of Plus, which this phone does not have yet. Nothing was changed.", l))
                mapOf("enabled_modules" to JsonArray(Modules.toggled(db.enabledModules, action.module, true).map { JsonPrimitive(it) }))
            }
        }
        if (db.profile == null) return Outcome(db, null, noBudget)
        val order = listOf("income", "invest_goal", "fixed_expenses")
        val keys = order.filter { it in fields } + fields.keys.filter { it !in order }.sorted()
        val before = db.profileValues(keys); val written = db.settingProfileFields(fields); val after = written.profileValues(keys)
        val moved = keys.filter { !same(before[it], after[it]) }.map { FieldChange(it, before.getValue(it), after.getValue(it)) }
        var entry: AILogEntry? = null; var next = written
        if (moved.isNotEmpty()) { entry = log(now, question, moved); next = written.appendingAILog(entry) }
        return Outcome(next, entry, note(action, next, today))
    }

    private fun recategorize(merchant: String, category: String, question: String, db: JadeDB, now: Instant): Outcome {
        if (category !in db.categoryKeys) return Outcome(db, null, L10n.tr("I tried to recategorize but \"{0}\" is not a category.", category))
        val key = Corrections.key(merchant); val snap = db.merchantSnapshot(key, merchant); val moving = snap.categories.filter { it.value != category }
        if (snap.categories.isEmpty()) return Outcome(db, null, L10n.tr("No transactions found for {0}.", merchant))
        val written = db.settingMerchantCategory(key, category); val label = CategoryLabels.label(category, db.customCategories)
        if (moving.isEmpty() && snap.prevRule == category) return Outcome(written, null, L10n.tr("{0} is already in {1}.", merchant, label))
        val before = obj("rule" to (snap.prevRule?.let { JsonPrimitive(it) } ?: JsonNull), "label" to JsonPrimitive(merchant), "categories" to JsonObject(snap.categories.mapValues { JsonPrimitive(it.value) }))
        val row = log(now, question, listOf(FieldChange(MERCHANT + key, before, JsonPrimitive(category))))
        return Outcome(written.appendingAILog(row), row, if (moving.size == 1) L10n.tr("✓ Moved 1 transaction from {0} to {1}. Future imports from it land there too.", merchant, label) else L10n.tr("✓ Moved {0} transactions from {1} to {2}. Future imports from it land there too.", moving.size, merchant, label))
    }

    private fun addPantry(items: List<PantryDraft>, question: String, db: JadeDB, now: Instant, today: CalendarDay): Outcome {
        if (db.profile == null) return Outcome(db, null, noBudget)
        var next = db; val ids = arrayListOf<String>()
        for (i in items) { val (d, id) = next.addingPantryItem(i.emoji, i.name, i.price, i.freqDays, CalendarDay.ofSerial(today.serial - i.freqDays).iso, now); next = d; ids.add(id) }
        val changes = arrayListOf(FieldChange(PANTRY, JsonNull, JsonArray(ids.map { JsonPrimitive(it) }))); var switched = ""
        if ("shop" !in db.enabledModules) { val b = modules(db); next = next.settingModule("shop", true); changes.add(FieldChange("enabled_modules", b, modules(next))); switched = L10n.tr(" I also switched on the Smart Shop tab for you.") }
        val row = log(now, question, changes); val names = items.joinToString(", ") { it.name }
        return Outcome(next.appendingAILog(row), row, (if (items.size == 1) L10n.tr("✓ Added 1 item to your Smart Shop list: {0}.", names) else L10n.tr("✓ Added {0} items to your Smart Shop list: {1}.", items.size, names)) + switched + " " + place("shop"))
    }

    private fun addHoldings(items: List<HoldingDraft>, question: String, db: JadeDB, now: Instant, tier: String): Outcome {
        if (db.profile == null) return Outcome(db, null, noBudget)
        if (Modules.locked("portfolio", tier)) return Outcome(db, null, L10n.tr("Portfolio is part of Plus, which this phone does not have yet. Nothing was changed."))
        val cur = db.profile?.currency ?: "EUR"; val at = isoMillis(now); var next = db; val ids = arrayListOf<String>()
        for (i in items) { val id = newUuid(); ids.add(id); next = next.appendRow("holdings", buildJsonObject { put("id", id); put("symbol", i.symbol); put("name", i.name); put("qty", jnum(i.qty)); put("buy_price", jnum(i.buyPrice)); put("current_price", jnum(i.currentPrice)); put("currency", cur); put("created_at", at) }) }
        val changes = arrayListOf(FieldChange(HOLDINGS, JsonNull, JsonArray(ids.map { JsonPrimitive(it) }))); var switched = ""
        if ("portfolio" !in db.enabledModules) { val b = modules(db); next = next.settingModule("portfolio", true); changes.add(FieldChange("enabled_modules", b, modules(next))); switched = L10n.tr(" I also switched on the Portfolio tab for you.") }
        val row = log(now, question, changes); val syms = items.joinToString(", ") { it.symbol }
        return Outcome(next.appendingAILog(row), row, (if (items.size == 1) L10n.tr("✓ Added 1 holding to your Portfolio tab: {0}.", syms) else L10n.tr("✓ Added {0} holdings to your Portfolio tab: {1}.", items.size, syms)) + switched + " " + place("portfolio"))
    }

    private fun addWatchlist(items: List<WatchDraft>, question: String, db: JadeDB, now: Instant): Outcome {
        if (db.profile == null) return Outcome(db, null, noBudget)
        var next = db; val ids = arrayListOf<String>(); val added = arrayListOf<String>(); val before = linkedMapOf<String, JsonElement>()
        for (i in items) {
            next.watchlist.firstOrNull { it.symbol.uppercase().take(12) == i.symbol.uppercase().take(12) }?.let { old -> if (old.id !in before) before[old.id] = obj("name" to JsonPrimitive(old.name), "note" to JsonPrimitive(old.note)) }
            val (d, id) = next.savingWatch(i.symbol, i.name, i.note, now) ?: continue
            next = d; if (id !in ids) { ids.add(id); added.add(i.symbol.take(12)) }
        }
        if (ids.isEmpty()) return Outcome(db, null, L10n.tr("Nothing was added."))
        val changes = arrayListOf(FieldChange(WATCH, JsonObject(before), JsonArray(ids.map { JsonPrimitive(it) })))
        if ("watchlist" !in db.enabledModules) { val b = modules(db); next = next.settingModule("watchlist", true); changes.add(FieldChange("enabled_modules", b, modules(next))) }
        val row = log(now, question, changes)
        return Outcome(next.appendingAILog(row), row, L10n.tr("✓ Added to your Watchlist tab: {0}.", added.joinToString(", ")))
    }

    private fun cleanSubscriptions(names: List<String>, question: String, db: JadeDB, now: Instant, today: CalendarDay): Outcome {
        val listed = linkedMapOf<String, String>(); Subscriptions.detect(db, today).forEach { listed.putIfAbsent(it.key, it.label) }
        val keys = names.map(Subscriptions::key).filter { it in listed }.distinct()
        if (keys.isEmpty()) return Outcome(db, null, L10n.tr("None of those are on your Subscriptions list, so nothing was changed."))
        val prior = db.subscriptionOverrides; var next = db
        for (k in keys) next = next.settingSubOverride(k, "excluded")
        val before = JsonObject(keys.associateWith { k -> obj("status" to (prior[k]?.let { JsonPrimitive(it) } ?: JsonNull), "label" to JsonPrimitive(listed.getValue(k))) })
        val row = log(now, question, listOf(FieldChange(SUBS, before, JsonArray(keys.map { JsonPrimitive(it) }))))
        return Outcome(next.appendingAILog(row), row, L10n.tr("✓ Removed from subscriptions: {0}. Undo puts them back.", keys.joinToString(", ") { listed.getValue(it) }))
    }

    /** Restores every `before` and marks the entry reverted, in one write. */
    fun revert(entryId: String, db: JadeDB): Pair<JadeDB, String> {
        val entry = db.aiLog.firstOrNull { it.id == entryId && it.status == "applied" } ?: throw StoreWriteError(entryId)
        val c = entry.changes.first()
        fun rest(d: JadeDB): JadeDB { val f = entry.changes.drop(1).associate { it.field to it.before }; return if (f.isEmpty()) d else d.settingProfileFields(f) }
        fun ids(e: JsonElement) = (e as? JsonArray).orEmpty().mapNotNull { it.string() }
        when {
            c.field == PANTRY && c.after is JsonArray -> {
                var next = db; for (id in ids(c.after)) next = next.deletingPantryItem(id)
                return rest(next).settingAILogStatus(entryId, "reverted") to L10n.tr("Reverted. Those items are off your Smart Shop list.")
            }
            c.field == WATCH && c.after is JsonArray && c.before is JsonObject -> {
                val b = c.before
                var next = db.removingWatch(ids(c.after).filter { it !in b }).first
                for ((id, v) in b) { val o = v as? JsonObject ?: continue; next = next.edit { s -> s.editRows("watchlist") { r -> if (r.str("id") == id) { r["name"] = JsonPrimitive(o["name"].string().orEmpty()); r["note"] = JsonPrimitive(o["note"].string().orEmpty()) } } } }
                return rest(next).settingAILogStatus(entryId, "reverted") to L10n.tr("Reverted. Your Watchlist is as it was.")
            }
            c.field == HOLDINGS && c.after is JsonArray -> return rest(db.deletingHoldings(ids(c.after)).first).settingAILogStatus(entryId, "reverted") to L10n.tr("Reverted. Those holdings are off your Portfolio tab.")
            c.field == SUBS && c.before is JsonObject -> {
                var next = db
                for ((k, v) in c.before.entries.sortedBy { it.key }) { val o = v as? JsonObject ?: continue; next = next.settingSubOverride(k, o["status"].string()) }
                return next.settingAILogStatus(entryId, "reverted") to L10n.tr("Reverted. They are back on your Subscriptions list.")
            }
            c.field.startsWith(MERCHANT) && c.before is JsonObject -> {
                val key = c.field.removePrefix(MERCHANT); val b = c.before
                val cats = (b["categories"] as? JsonObject).orEmpty().mapNotNull { (id, v) -> v.string()?.let { id to it } }.toMap()
                val label = b["label"].string() ?: key
                return db.restoring(Corrections.Snapshot(key, label, b["rule"].string(), cats)).settingAILogStatus(entryId, "reverted") to L10n.tr("Reverted. {0} is back where it was.", label)
            }
        }
        val cur = Money.symbol(db.profile?.currency)
        val restored = db.settingProfileFields(entry.changes.associate { it.field to it.before }).settingAILogStatus(entryId, "reverted")
        return restored to L10n.tr("Reverted. {0} is back to {1}.", fieldLabel(c.field, cur), format(c.before, c.field, cur))
    }

    private fun note(action: AIAction, db: JadeDB, today: CalendarDay): String {
        val p = db.profile!!; val b = Budget.of(p); val cur = Money.symbol(p.currency)
        return when (action) {
            is AIAction.SalaryTiming -> if (action.timing == null) L10n.tr("✓ Salary timing reset: income is expected any time in the cycle.")
                else L10n.tr("✓ Noted: your salary lands on the last working day of the month. The overview won’t flag low income before it’s due (this month: {0}).", DayText.dm(Insights.lastWorkingDay(today.year, today.month)))
            is AIAction.ChartsIncludeFixed -> if (action.on) L10n.tr("✓ Charts now include your fixed costs ({0}{1}/mo) in cycle totals. The budget bar compares against income minus invest goal ({2}{3}). You can flip this back by asking me.", cur, Money.num(b.fixed, 0), cur, Money.num(b.viewBudget, 0))
                else L10n.tr("✓ Charts are back to discretionary spending only; fixed costs are tracked separately again.")
            is AIAction.UpdateProfile -> L10n.tr("✓ Updated your profile: {0}. New discretionary budget: {1}{2}/cycle.", action.noted.joinToString("; "), cur, Money.num(b.ccBudget, 2))
            is AIAction.EnableModule -> L10n.tr("✓ {0} tab enabled.", moduleLabel(action.module)) + " " + place(action.module)
            else -> ""
        }
    }

    /** One line per changed field, before → after. */
    fun diffLine(c: FieldChange, cur: String, custom: List<CustomCategory> = emptyList()): String {
        val n = (c.after as? JsonArray)?.size ?: 0
        return when {
            c.field == PANTRY && c.after is JsonArray -> if (n == 1) L10n.tr("Smart Shop: 1 item added") else L10n.tr("Smart Shop: {0} items added", n)
            c.field == WATCH && c.after is JsonArray -> L10n.tr("Watchlist: {0} added or updated", n)
            c.field == HOLDINGS && c.after is JsonArray -> "Portfolio: $n holding${if (n == 1) "" else "s"} added"
            c.field == SUBS && c.before is JsonObject -> "Subscriptions: removed " + c.before.values.mapNotNull { (it as? JsonObject)?.get("label").string() }.sorted().joinToString(", ")
            c.field.startsWith(MERCHANT) && c.before is JsonObject -> {
                val label = c.before["label"].string() ?: c.field.removePrefix(MERCHANT)
                val from = (c.before["categories"] as? JsonObject).orEmpty().values.mapNotNull { it.string() }.toSet().sorted().joinToString(", ") { CategoryLabels.label(it, custom) }
                "$label: $from → ${CategoryLabels.label(c.after.string().orEmpty(), custom)}"
            }
            else -> "${fieldLabel(c.field, cur)}: ${format(c.before, c.field, cur)} → ${format(c.after, c.field, cur)}"
        }
    }

    fun fieldLabel(key: String, cur: String): String {
        val c = cur.trim()
        return when (key) {
            "income" -> L10n.tr("Monthly income ({0})", c); "invest_goal" -> L10n.tr("Investment goal ({0}/month)", c); "cycle_day" -> L10n.tr("Cycle starts on")
            "fixed_expenses" -> L10n.tr("Fixed costs"); "charts_include_fixed" -> L10n.tr("Fixed costs in totals"); "salary_timing" -> L10n.tr("Salary timing"); "enabled_modules" -> L10n.tr("Modules")
            else -> key.replace("_", " ")
        }
    }

    fun format(v: JsonElement, field: String, cur: String): String = when {
        v is JsonNull -> when (field) { "charts_include_fixed" -> "off"; "salary_timing" -> L10n.tr("any time in the cycle"); else -> "—" }
        v is JsonPrimitive && v.isString -> when { v.content.isEmpty() -> "—"; v.content == "month_end" && field == "salary_timing" -> L10n.tr("end of month"); else -> v.content }
        v is JsonPrimitive -> v.booleanOrNull?.let { if (it) "on" else "off" } ?: (cur + Money.num(v.doubleOrNull ?: 0.0, 0))
        v is JsonArray && field == "enabled_modules" -> v.mapNotNull { it.string()?.let(::moduleLabel) }.joinToString(", ").ifEmpty { "none" }
        v is JsonArray -> v.mapNotNull { i -> (i as? JsonObject)?.let { o -> o["label"].string()?.let { l -> "$l $cur${JSNumber.string((o["amount"] as? JsonPrimitive)?.doubleOrNull ?: 0.0)}" } } }.joinToString(", ").ifEmpty { "none" }
        else -> "—"
    }
}

/** All local, never a call. Tasks each lead to an action this build can run. */
data class AskEmptyState(val opener: String, val questions: List<String>, val tasks: List<String>, val hasData: Boolean) {
    companion object {
        fun make(db: JadeDB, today: CalendarDay): AskEmptyState {
            val quiet = L10n.tr("Nothing has landed yet this cycle, so there’s nothing to read into.")
            val p = db.profile ?: return AskEmptyState(quiet, emptyList(), emptyList(), false)
            val cur = Money.symbol(p.currency); val bounds = CycleBounds.offset(0, db.cycleRule, today)
            val b = Budget.of(p).withExtra(db.extraBudget(bounds)).sharing(bounds)
            val t = Cycle.totals(db.transactions, db.incomes, bounds, b, db.categoryKeys); val hasData = db.transactions.isNotEmpty()
            var opener = quiet
            if (hasData) {
                val d = CycleDays.of(bounds, true, today); val fix = if (b.chartsIncludeFixed) b.fixed else 0.0
                val pacer = floor((t.spent - fix) - (b.viewBudget - fix) * d.passed.toDouble() / d.total.toDouble() + 0.5)
                val amt = cur + Money.num(abs(pacer), 0)
                opener = if (pacer > 0) L10n.tr("You’re {0} behind pace with {1} days left.", amt, d.left) else L10n.tr("You’re {0} ahead of pace with {1} days left.", amt, d.left)
            }
            val top = chartCategories(db, b).filter { (t.byCategory[it.first] ?: 0.0) > 0 }.maxByOrNull { t.byCategory[it.first] ?: 0.0 }
            val qs = buildList { top?.let { add(L10n.tr("Why is {0} so high this cycle?", it.second)) }; add(L10n.tr("What’s still to leave my account this cycle?")); add(L10n.tr("Am I on track for the rest of this cycle?")) }
            val tasks = buildList {
                if (p.salaryTiming != "month_end") add(L10n.tr("My salary arrives at the end of the month"))
                add(L10n.tr("Update my income or fixed costs"))
            }
            return AskEmptyState(opener, qs.take(3), tasks.take(2), hasData)
        }
    }
}
