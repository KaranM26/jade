package jade.core

import java.text.BreakIterator
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** B5: a till receipt's OCR text into date, merchant and total. Port of Receipt.swift, checked against the web's vectors and the pinned native fixes. */
object Receipt {
    data class Read(val date: String, val merchant: String, val amount: Double?)
    private val totalWords = listOf("summe", "gesamt", "total", "zu zahlen", "betrag", "gesamtbetrag", "sum", "amount due", "zwischensumme")
    private val money = StatementImport.rx("(?<![\\d.,])(\\d{1,3}(?:[.,]\\d{3})+|\\d+)[.,](\\d{2})(?!\\d)")
    private val iso = StatementImport.rx("(\\d{4})-(\\d{2})-(\\d{2})")
    private val dayFirst = StatementImport.rx("(\\d{1,2})[./-] ?(\\d{1,2})[./-] ?(\\d{2,4})")   // ML Kit can read "12.10. 2026"
    private val skip = StatementImport.rx("rechnung|kassabon|beleg|quittung|receipt|invoice|^tel|^www|^http|uid|atu\\d|steuer|mwst|ust", ci = true)
    private val wordStart = StatementImport.rx("\\b\\w")

    fun read(text: String, today: CalendarDay = CalendarDay.today(), currency: String? = null): Read {
        val lines = text.split("\n").map(Classifier::trimWs).filter { it.isNotEmpty() }
        fun figures(line: String): List<Double> {
            val m = money.matcher(line); val out = mutableListOf<Double>()
            while (m.find()) (m.group(1)!!.filter { it.isDigit() } + "." + m.group(2)).toDoubleOrNull()?.let(out::add)
            return out
        }
        var amount: Double? = null; var best = 0.0
        for (line in lines) if (totalWords.any { line.lowercase().contains(it) }) for (v in figures(line)) if (v > best && v < FX.threshold(100_000.0, currency)) { best = v; amount = v }
        if (amount == null) for (line in lines) for (v in figures(line)) if (v > best && v < FX.threshold(10_000.0, currency)) { best = v; amount = v }

        var date = today.iso
        val a = iso.matcher(text); val b = dayFirst.matcher(text)
        if (a.find()) date = "${a.group(1)}-${a.group(2)}-${a.group(3)}"
        else if (b.find()) {
            val dd = b.group(1)!!.toInt(); val mm = b.group(2)!!.toInt()
            if (mm in 1..12 && dd in 1..31) date = (if (b.group(3)!!.length == 2) "20" + b.group(3) else b.group(3)!!) + "-" + mm.toString().padStart(2, '0') + "-" + dd.toString().padStart(2, '0')
        }

        var merchant = ""
        for (line in lines.take(6)) {
            val letters = line.count { if (it.code < 128) it.isLetter() else it in "ÄÖÜäöüß" }
            if (letters >= 3 && !skip.matcher(line).find()) { merchant = line.replace(Regex("\\s{2,}"), " ").take(40); break }
        }
        val lt = text.lowercase()
        for ((_, words) in Classifier.tables.keywordMap) {
            for (kw in words) if (kw.length > 3 && Classifier.keywordMatch(lt, kw)) { merchant = StatementImport.replace(kw, wordStart) { it[0].uppercase() }; break }
            if (merchant.isNotEmpty() && lt.contains(merchant.lowercase())) break
        }
        merchant = merchant.trim()
        return Read(date, merchant.ifEmpty { "Receipt" }, amount)
    }
}

/** B5 to G2: a receipt's items through `parse-receipt`. Port of ReceiptItems.swift, except that `fetch` REQUIRES the name tagger, as AskApi does. */
object ReceiptItems {
    data class Item(val name: String, val emoji: String, val price: Double, val freqDays: Int, val category: String)
    private val maskedCard = StatementImport.rx("(?:[*•]{2,}[ -]?){1,3}\\d{4}(?!\\d)")
    private val placeholder = Regex("\\[[A-Z ]+\\]")

    fun sendable(raw: String, holder: String): String = maskedCard.matcher(StatementImport.redact(raw, holder).text).replaceAll("[CARD]")

    fun body(raw: String, holder: String, currency: String?, categories: List<String>) = buildJsonObject {
        put("text", sendable(raw, holder))
        putJsonArray("categories") { categories.forEach { add(JsonPrimitive(it)) } }
        currency?.let { put("currency", it) }
    }

    /** JS `parseFloat` on a JSON value. */
    private fun parseFloat(e: JsonElement?): Double? {
        val p = e as? JsonPrimitive ?: return null
        if (!p.isString) return p.doubleOrNull
        return Regex("^[+-]?(\\d+\\.?\\d*|\\.\\d+)([eE][+-]?\\d+)?").find(Classifier.trimWs(p.content))?.value?.toDoubleOrNull()
    }

    private fun parseInt(e: JsonElement?): Int? {
        val p = e as? JsonPrimitive ?: return null
        if (!p.isString) return p.doubleOrNull?.takeIf { it.isFinite() && Math.abs(it) < 1e15 }?.toLong()?.coerceIn(-1_000_000L, 1_000_000L)?.toInt()
        return Regex("^[+-]?\\d+").find(Classifier.trimWs(p.content))?.value?.take(16)?.toLongOrNull()?.coerceIn(-1_000_000L, 1_000_000L)?.toInt()
    }

    private fun firstGrapheme(s: String): String {
        val it = BreakIterator.getCharacterInstance(); it.setText(s)
        val end = it.next()
        return if (end == BreakIterator.DONE) s else s.substring(0, end)
    }

    /** Never trust the model's shapes or ranges. */
    fun sanitize(v: JsonElement?, allowed: Set<String>): List<Item> {
        val arr = v as? JsonArray ?: return emptyList()
        val seen = hashSetOf<String>(); val out = mutableListOf<Item>()
        for (it in arr) {
            val o = it as? JsonObject ?: continue
            val n = o["name"] as? JsonPrimitive
            val rawName = when {
                n == null -> ""
                n.isString -> n.content
                n.booleanOrNull == true -> "true"
                (n.doubleOrNull ?: 0.0) != 0.0 -> n.doubleOrNull!!.let { d -> if (d == Math.rint(d) && Math.abs(d) < 1e15) d.toLong().toString() else d.toString() }
                else -> ""
            }
            val name = Classifier.trimWs(rawName.replace(Regex("\\s+"), " ")).take(40)
            if (name.length < 2 || placeholder.containsMatchIn(name) || !seen.add(name.lowercase())) continue
            val em = Classifier.trimWs(o.s("emoji") ?: "")
            var price = parseFloat(o["price"]) ?: 0.0
            if (price !in 0.0..1000.0) price = 0.0
            price = roundEven100(price)
            val cat = o.s("category")?.takeIf { c -> c in allowed } ?: "groceries"
            out.add(Item(name, if (em.isEmpty()) "🛒" else firstGrapheme(em), price, (parseInt(o["freq_days"]) ?: 14).coerceIn(1, 120), cat))
            if (out.size >= 25) break
        }
        return out
    }
    private fun roundEven100(p: Double) = roundAway(p * 100) / 100

    fun items(data: String, allowed: Set<String>): List<Item> {
        val o = try { JadeDB.json.parseToJsonElement(data) as? JsonObject } catch (_: Exception) { null } ?: throw CloudError.Decoding(L10n.tr("The receipt reader sent back something unreadable"))
        (o["gate"] as? JsonObject)?.let { g -> g.s("reason")?.let { r -> throw CloudError.Gate(GateDenial(r, g.s("tier"), (g["remaining"] as? JsonPrimitive)?.doubleOrNull?.toInt(), g.s("feature"), g.s("resets"))) } }
        o.s("error")?.let { throw CloudError.Server(it) }
        return sanitize(o["items"], allowed)
    }

    fun fetch(raw: String, holder: String, currency: String?, categories: List<String>, client: CloudClient, db: JadeDB?, tagger: (String) -> List<IntRange>): List<Item> {
        val b = body(raw, holder, currency, categories)
        val text = (b["text"] as JsonPrimitive).content
        return items(client.invoke("parse-receipt", b, Mask(db, listOf(text), tagger = tagger)), categories.toSet())
    }
}

/** Flow 12: a receipt read line by line, on the phone, and split by category. Port of ReceiptLines.swift. Android has no on-device model, so `filing` takes whatever answers the phone has. */
object ReceiptLines {
    data class Line(val name: String, val amount: Double, val qty: Double? = null, val category: String? = null)
    data class Group(val category: String, val amount: Double, val lineCount: Int)
    data class Plan(val lines: List<Line>, val groups: List<Group>) { val isSplit get() = groups.size > 1 }
    const val TOLERANCE = 0.05

    private val stopStart = StatementImport.rx("^(?:zwischensumme|zw\\.?\\s*summe|summe|gesamtbetrag|gesamt|zu\\s+zahlen|zahlbetrag|total|sum|amount\\s+due|betrag)\\b", ci = true)
    private val ignored = StatementImport.rx("\\b(?:mwst|ust|netto|brutto|steuer|umsatzsteuer|uid|atu\\s?\\d+|vat|tax)\\b|^(?:bar|barzahlung|karte|kartenzahlung|bankomat|maestro|visa|mastercard|girocard|ec[- ]?karte|debit|zahlung|gegeben|r[uü]ckgeld|retourgeld|wechselgeld|terminal|trace|beleg|bon|kassa|kasse|autorisierung)\\b|kreditkarte|kartenzahlung|bankomat|mastercard|r[uü]ckgeld", ci = true)
    private val dateOrTime = StatementImport.rx("\\b\\d{1,2}[./]\\d{1,2}[./]\\d{2,4}\\b|\\b\\d{1,2}:\\d{2}\\b")
    private val itemLine = StatementImport.rx("^(.*?)(?:^|\\s)(-?)(\\d{1,3}(?:[.,]\\d{3})+|\\d+)[.,](\\d{2})(-?)\\s*(?:€|eur)?\\s*(?:[A-Za-z]|\\d{1,2}|\\*)?\\s*$", ci = true)
    private val multi = StatementImport.rx("(\\d+(?:[.,]\\d+)?)\\s*(?:kg|g|st\\.?|stk\\.?|l)?\\s*[xX*]\\s*-?\\d+[.,]\\d{2}(?:\\s*(?:€|eur)?\\s*/\\s*\\w+)?", ci = true)
    private val discountWord = StatementImport.rx("rabatt|ersparnis|aktion|coupon|nachlass|gutschein|-\\s?\\d+\\s?%|\\d+\\s?%\\s*(?:rabatt|nachlass)", ci = true)
    private val pfandWord = StatementImport.rx("pfand|leergut", ci = true)
    private const val EDGE = " -*.:,;\t"

    internal fun cents(x: Double) = centsInt(x)
    private fun letters(s: String) = s.count { it.isLetter() }

    fun parse(text: String): Pair<List<Line>, Double> {
        val out = mutableListOf<Line>(); var pending: String? = null
        for (raw in text.split("\n")) {
            val line = Classifier.trimWs(raw.replace(' ', ' '))
            if (line.isEmpty()) continue
            val st = stopStart.matcher(line)
            if (st.find() && letters(line.substring(st.end()).replace(Regex("(?i)eur|chf|€"), "")) == 0) break
            if (ignored.matcher(line).find()) { pending = null; continue }
            val m = itemLine.matcher(line)
            if (!m.find()) { pending = if (letters(line) >= 2 && !dateOrTime.matcher(line).find()) line else null; continue }
            var name = m.group(1) ?: ""
            val v = ((m.group(3) ?: "").replace(Regex("[.,]"), "") + "." + m.group(4)).toDoubleOrNull() ?: continue
            if (dateOrTime.matcher(name).find() && letters(name) < 3) continue
            var qty: Double? = null
            val q = multi.matcher(name)
            if (q.find()) { qty = q.group(1)!!.replace(",", ".").toDoubleOrNull(); name = name.removeRange(q.start(), q.end()) }
            name = name.replace(Regex("\\s+"), " ").trim { it in EDGE }
            if (letters(name) < 2) pending?.let { name = it }
            pending = null
            if (letters(name) < 2) continue
            val neg = m.group(2) == "-" || m.group(5) == "-"
            out.add(Line(name.take(60), if (neg) -v else v, qty, if (pfandWord.matcher(name).find()) "groceries" else null))
        }
        return out to out.sumOf { cents(it.amount) } / 100.0
    }

    fun reconcile(lines: List<Line>, total: Double, main: String, name: String = L10n.tr("Not matched")): List<Line> {
        val diff = (cents(total) - lines.sumOf { cents(it.amount) }) / 100.0
        return if (Math.abs(diff) > TOLERANCE) lines + Line(name, diff, category = main) else lines
    }

    fun split(lines: List<Line>, main: String = "other"): List<Group> {
        val sum = linkedMapOf<String, Long>(); val n = hashMapOf<String, Int>()
        for (l in lines) { val c = l.category ?: main; sum[c] = (sum[c] ?: 0L) + cents(l.amount); n[c] = (n[c] ?: 0) + 1 }
        return sum.entries.sortedByDescending { it.value }.map { Group(it.key, it.value / 100.0, n.getValue(it.key)) }
    }

    /** In cents: the groups always sum to `total` exactly. A category netting to nothing folds in, since a negative row would read as money back. */
    fun plan(lines: List<Line>, total: Double, main: String, notMatched: String = L10n.tr("Not matched")): Plan {
        var ls = reconcile(lines.map { it.copy(category = it.category ?: main) }, total, main, notMatched)
        var g = split(ls, main)
        val target = g.firstOrNull { it.category == main && it.amount > 0 }?.category ?: g.firstOrNull { it.amount > 0 }?.category
        if (target != null && g.any { it.amount <= 0 }) {
            val drop = g.filter { it.amount <= 0 }.map { it.category }.toSet()
            ls = ls.map { if (it.category in drop) it.copy(category = target) else it }
            g = split(ls, main)
        }
        val sums = g.map { cents(it.amount) }.toMutableList()
        val resid = cents(total) - sums.sum()
        if (resid != 0L && g.isNotEmpty()) { val k = g.indexOfFirst { it.category == main }.coerceAtLeast(0); sums[k] += resid }
        return Plan(ls, g.mapIndexed { i, x -> Group(x.category, sums[i] / 100.0, x.lineCount) })
    }

    fun pantryItems(lines: List<Line>, notMatched: String = L10n.tr("Not matched")) = lines.mapNotNull { l ->
        val c = l.category
        if ((c == "groceries" || c == "household") && l.amount > 0 && l.name != notMatched && letters(l.name) >= 2 && !pfandWord.matcher(l.name).find()) ReceiptItems.Item(l.name.take(40), "", l.amount, 14, c) else null
    }

    /** Fills unfiled lines. An answer outside `keys` is dropped; a discount follows the item above it. */
    fun filing(lines: List<Line>, keys: List<String>, categorise: (List<String>) -> List<String?>): List<Line> {
        val idx = lines.indices.filter { lines[it].category == null }
        if (idx.isEmpty()) return lines
        val answers = categorise(idx.map { lines[it].name })
        val out = lines.toMutableList()
        idx.forEachIndexed { k, i -> answers.getOrNull(k)?.takeIf { it in keys }?.let { out[i] = out[i].copy(category = it) } }
        for (i in out.indices) if (out[i].amount < 0 && i > 0 && discountWord.matcher(out[i].name).find() && lines[i].category == null) out[i - 1].category?.let { out[i] = out[i].copy(category = it) }
        return out
    }

    /** Android's filer: the keyword classifier on a line's name. "other" is no answer, so the line follows the receipt's main category. */
    fun keywordFiler(db: JadeDB): (List<String>) -> List<String?> { val c = Classifier.of(db); return { names -> names.map { n -> c.classify(n).takeIf { it != "other" } } } }
}

data class ReceiptLine(val id: String, val receiptId: String, val name: String, val amount: Double, val category: String, val qty: Double? = null)

data class Purchase(val receiptId: String, val rows: List<Transaction>, val lines: List<ReceiptLine>) {
    val total get() = rows.sumOf { centsInt(it.amount) } / 100.0
    val date get() = rows.firstOrNull()?.date ?: ""
    val merchant get() = rows.firstOrNull()?.merchant ?: ""
    val excluded get() = rows.all { it.excluded == true }
    val shares get() = rows.map { it.category to it.amount }.sortedByDescending { it.second }
}

class PurchaseSnapshot internal constructor(val receiptId: String, internal val rows: List<JsonObject>, internal val lines: List<JsonObject>)
class PantrySnapshot internal constructor(internal val rows: List<JsonElement>)

val JadeDB.receiptLines: List<ReceiptLine> get() = rawObject.table("receipt_lines").mapNotNull { r ->
    val id = r.s("id") ?: return@mapNotNull null; val rid = r.s("receipt_id") ?: return@mapNotNull null
    val a = (r["amount"] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull ?: return@mapNotNull null
    ReceiptLine(id, rid, r.s("name") ?: return@mapNotNull null, a, r.s("category") ?: return@mapNotNull null, (r["qty"] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull)
}

fun JadeDB.purchase(id: String): Purchase? = transactions.filter { it.receiptId == id }.takeIf { it.isNotEmpty() }?.let { Purchase(id, it, receiptLines.filter { l -> l.receiptId == id }) }

fun JadeDB.isDuplicateReceipt(date: String, total: Double, merchant: String): Boolean {
    if (Reconcile.isDuplicate(this, date, total, merchant)) return true
    val k = Classifier.dupKey(date, total, merchant)
    return Purchases.collapse(transactions).any { it.parts > 1 && Classifier.dupKey(it.tx.date, it.tx.amount, it.tx.merchant) == k }
}

private fun rid() = UUID.randomUUID().toString().lowercase()

/** One write: a row per category group sharing `receipt_id`, plus every line. A one-group receipt still keeps its id and lines. */
fun JadeDB.savingPurchase(date: String, merchant: String, currency: String?, plan: ReceiptLines.Plan, receiptId: String = rid(), now: Instant = Instant.now()): JadeDB {
    val createdAt = jstr(isoMillis(now))
    val rows = plan.groups.map { g -> JsonObject(JadeDB.json.encodeToJsonElement(NewTransaction.serializer(), NewTransaction(date, merchant, g.amount, g.category, "ocr", currency, receiptId = receiptId)).jsonObject + ("id" to jstr(rid())) + ("created_at" to createdAt)) }
    val lines = plan.lines.map { l -> JsonObject(buildMap {
        put("id", jstr(rid())); put("receipt_id", jstr(receiptId)); put("name", jstr(l.name)); put("amount", jnum(l.amount)); put("category", jstr(l.category ?: plan.groups[0].category))
        l.qty?.let { put("qty", jnum(it)) }; put("created_at", createdAt)
    }) }
    return edit { o ->
        o["transactions"] = JsonArray((o["transactions"] as? JsonArray).orEmpty() + rows)
        o["receipt_lines"] = JsonArray((o["receipt_lines"] as? JsonArray).orEmpty() + lines)
    }
}

/** `learnPantryFromReceipt`: every pantry item the text names gets the purchase. On the phone's own text; nothing leaves. */
fun JadeDB.learningPantry(text: String, date: String, only: Set<String>? = null): Pair<JadeDB, List<String>> {
    var next = this; val names = mutableListOf<String>()
    val items = pantry.filter { only?.contains(it.id) ?: true }
    for ((id, price) in Shop.receiptMatches(text, items)) { next = next.loggingPantryBought(id, date, price); names.add(items.first { it.id == id }.name) }
    return next to names
}

/** Each item not already in the pantry becomes one bought on `date`; then the text teaches only those new ones, since known ones learned at the save. */
fun JadeDB.addingReceiptItems(items: List<ReceiptItems.Item>, receiptText: String, date: String, now: Instant = Instant.now()): Pair<JadeDB, List<String>> {
    val known = pantry.map { it.name.lowercase().trim() }.toMutableSet()
    val rows = mutableListOf<JsonObject>(); val added = mutableListOf<String>(); val ids = hashSetOf<String>()
    for (it in items) if (known.add(it.name.lowercase())) {
        val id = rid()
        rows.add(JsonObject(mapOf("id" to jstr(id), "emoji" to jstr(it.emoji), "name" to jstr(it.name), "price" to jnum(it.price), "freq_days" to JsonPrimitive(it.freqDays), "last_bought" to jstr(date), "bought_log" to JsonArray(listOf(jstr(date))), "created_at" to jstr(isoMillis(now)))))
        added.add(it.name); ids.add(id)
    }
    if (rows.isEmpty()) return this to emptyList()
    val next = edit { o -> o["pantry_items"] = JsonArray((o["pantry_items"] as? JsonArray).orEmpty() + rows) }
    return next.learningPantry(receiptText, date, ids).first to added
}

/** Smart Shop on: food and household lines join the pantry. Off: nothing is written. */
fun JadeDB.addingPantry(lines: List<ReceiptLines.Line>, receiptText: String, date: String): Pair<JadeDB, List<String>> {
    if ("shop" !in enabledModules) return this to emptyList()
    val items = ReceiptLines.pantryItems(lines)
    return if (items.isEmpty()) this to emptyList() else addingReceiptItems(items, receiptText, date)
}

fun JadeDB.pantryHas(name: String): Boolean { val n = name.lowercase().trim(); return pantry.any { it.name.lowercase().trim() == n } }

/** One line, any category: a new item, or a logged purchase on a name already there. Null: no such line, or money back. Second value: whether it is new. */
fun JadeDB.addingToPantry(lineId: String): Pair<JadeDB, Boolean>? {
    val l = receiptLines.firstOrNull { it.id == lineId }?.takeIf { it.amount > 0 } ?: return null
    val p = purchase(l.receiptId) ?: return null
    val name = l.name.trim().take(40)
    pantry.firstOrNull { it.name.lowercase().trim() == name.lowercase() }?.let { return loggingPantryBought(it.id, p.date, l.amount) to false }
    return addingPantryItem("", name, l.amount, 14, p.date).first to true
}

val JadeDB.pantrySnapshot get() = PantrySnapshot((rawObject["pantry_items"] as? JsonArray).orEmpty().toList())
fun JadeDB.restoringPantry(s: PantrySnapshot) = edit { o -> o["pantry_items"] = JsonArray(s.rows) }

fun JadeDB.snapshotOfPurchase(id: String) = PurchaseSnapshot(id, rawObject.table("transactions").filter { it.s("receipt_id") == id }, rawObject.table("receipt_lines").filter { it.s("receipt_id") == id })

private fun Store.withoutReceipt(t: String, id: String) = (this[t] as? JsonArray).orEmpty().filter { (it as? JsonObject)?.s("receipt_id") != id }

fun JadeDB.restoringPurchase(s: PurchaseSnapshot) = edit { o ->
    o["transactions"] = JsonArray(o.withoutReceipt("transactions", s.receiptId) + s.rows)
    o["receipt_lines"] = JsonArray(o.withoutReceipt("receipt_lines", s.receiptId) + s.lines)
}

/** Every row and line of the receipt. A bank row it had absorbed is released by the orphan clean-up. */
fun JadeDB.deletingPurchase(id: String, today: CalendarDay = CalendarDay.today()) = edit { o ->
    o["transactions"] = JsonArray(o.withoutReceipt("transactions", id))
    o["receipt_lines"] = JsonArray(o.withoutReceipt("receipt_lines", id))
}.applyingReconciliation(today)

/** One line to another category; the receipt's rows are planned again against the current total, in one write. */
fun JadeDB.movingLine(lineId: String, category: String): JadeDB {
    val line = receiptLines.firstOrNull { it.id == lineId }?.takeIf { it.category != category } ?: return this
    val p = purchase(line.receiptId) ?: return this
    val main = p.shares.firstOrNull()?.first ?: category
    val plan = ReceiptLines.plan(p.lines.map { ReceiptLines.Line(it.name, it.amount, it.qty, if (it.id == lineId) category else it.category) }, p.total, main)
    return edit { o ->
        val tx = (o["transactions"] as? JsonArray).orEmpty().toMutableList()
        val mine = tx.indices.filter { (tx[it] as? JsonObject)?.s("receipt_id") == p.receiptId }
        val keep = mutableListOf<Int>()
        for (g in plan.groups) {
            val i = mine.firstOrNull { (tx[it] as JsonObject).s("category") == g.category && it !in keep }
            if (i != null) { tx[i] = JsonObject((tx[i] as JsonObject) + ("amount" to jnum(g.amount))); keep.add(i) }
            else mine.firstOrNull()?.let { first ->
                val d = (tx[first] as JsonObject).toMutableMap()
                d["id"] = jstr(rid()); d["category"] = jstr(g.category); d["amount"] = jnum(g.amount); d.remove("settled_by"); d.remove("external_id")
                tx.add(JsonObject(d)); keep.add(tx.size - 1)
            }
        }
        val drop = mine.toSet() - keep.toSet()
        o["transactions"] = JsonArray(tx.filterIndexed { i, _ -> i !in drop })
        val cats = p.lines.map { it.id }.zip(plan.lines.map { it.category ?: category }).toMap()
        o.editRows("receipt_lines") { r -> r.str("id")?.let { cats[it] }?.let { c -> r["category"] = jstr(c) } }
    }
}

sealed interface Settlement {
    data class Receipt(val bookedDate: String) : Settlement
    data class Bank(val receiptMerchant: String) : Settlement
    data object CopyOfBank : Settlement
    data object AlsoImported : Settlement
}

fun JadeDB.settlement(id: String): Settlement? {
    val t = transactions.firstOrNull { it.id == id } ?: receiptHead(id) ?: return null
    t.settledBy?.let { r -> (transactions.firstOrNull { it.id == r } ?: receiptHead(r))?.let { target -> return if (target.source == "ocr") Settlement.Bank(target.merchant) else Settlement.CopyOfBank } }
    val mine = listOfNotNull(id, t.receiptId).toSet()
    val by = transactions.firstOrNull { it.settledBy in mine } ?: return null
    return if (by.source == "import") Settlement.AlsoImported else Settlement.Receipt(by.bookedDate ?: by.date)
}

/** Rows not yet counted by anything, within the reconcile window, nearest amount then nearest date. Any amount: this is the by-hand path. */
fun JadeDB.bankCandidates(receiptId: String, limit: Int = 5): List<Transaction> {
    val r = receiptHead(receiptId) ?: return emptyList()
    val rd = CalendarDay.ofIso(r.date) ?: return emptyList()
    fun gap(b: Transaction) = CalendarDay.ofIso(b.txDate ?: b.date)?.let { Math.abs(it.serial - rd.serial) } ?: 99
    return Reconcile.bankRows(this).filter { gap(it) <= Reconcile.MAX_CALENDAR_DAYS }
        .sortedWith(compareBy({ Math.abs(it.amount - r.amount) }, { gap(it) }, { it.id })).take(limit)
}

/** Whatever the amounts. A bank that took more leaves the difference counted as a `cash` row tied to the bank row, so Unlink removes it. */
fun JadeDB.linkingByHand(receiptId: String, bankId: String): JadeDB {
    val r = receiptHead(receiptId) ?: return this
    val b = Reconcile.bankRows(this).firstOrNull { it.id == bankId } ?: return this
    if (transactions.any { it.settledBy == receiptId }) return this
    val cur = profile?.currency ?: "EUR"
    if ((b.currency ?: cur).uppercase() != (r.currency ?: cur).uppercase()) return this
    val diff = Reconcile.cents(b.amount) - Reconcile.cents(r.amount)
    return edit { o ->
        o.editRows("transactions") { t -> if (t.str("id") == bankId) { t["excluded"] = JsonPrimitive(true); t["settled_by"] = jstr(receiptId) } }
        if (diff > 0) o["transactions"] = JsonArray((o["transactions"] as? JsonArray).orEmpty() + JsonObject(buildMap {
            put("id", jstr(rid())); put("date", jstr(r.date)); put("amount", jnum(diff / 100.0)); put("category", jstr("cash")); put("merchant", jstr(r.merchant)); put("source", jstr("manual")); put("link_diff", jstr(bankId))
            r.currency?.let { put("currency", jstr(it)) }
        }))
    }
}
