package jade.core

import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * Flow 12, receipt and bank row: one purchase, counted once. The receipt is the truth; the bank row is kept (its external_id stops the
 * next sync re-importing it) but marked `settled_by` and `excluded`. Port of Reconcile.swift.
 */
object Reconcile {
    const val WINDOW_DAYS = 10
    const val BANKING_DAYS = 3
    const val MAX_CALENDAR_DAYS = 7
    const val FX_TOLERANCE = 0.03
    const val TWIN_DAYS = 3

    data class Receipt(val id: String, val date: String, val total: Double, val merchant: String, val currency: String, val scanned: String? = null)
    /** `linked`: all rules hold; false: ask. For a twin, `receiptId` is the surviving bank row and `bankId` the import copy. */
    data class Match(val receiptId: String, val bankId: String, val linked: Boolean, val twin: Boolean = false)
    enum class Fit { strong, weak }

    /** One receipt per purchase: a plain ocr row, or rows sharing a `receipt_id` as one whose id is that `receipt_id`. */
    fun receipts(db: JadeDB): List<Receipt> {
        val taken = db.transactions.mapNotNull { it.settledBy }.toMutableSet()
        for (t in db.transactions) if (t.receiptId != null && t.id in taken) taken.add(t.receiptId)
        val made = db.createdDays
        return db.receiptHeads.filter { it.amount > 0 && it.excluded != true && it.id !in taken }
            .map { Receipt(it.id, it.date, it.amount, it.merchant, it.currency ?: db.profile?.currency ?: "EUR", made[it.id]) }
    }

    fun bankRows(db: JadeDB) = db.transactions.filter { (it.source == "bank" || it.source == "import") && it.amount > 0 && it.kind == null && it.excluded != true && it.settledBy == null }

    /** The same scan twice, caught before it is saved. */
    fun isDuplicate(db: JadeDB, date: String, amount: Double, merchant: String): Boolean {
        val k = Classifier.dupKey(date, amount, merchant)
        return db.transactions.any { Classifier.dupKey(it.date, it.amount, it.merchant) == k }
    }

    internal fun cents(x: Double): Long = centsInt(x)

    private fun amountFit(r: Receipt, b: Transaction, profileCurrency: String): Pair<Boolean, Boolean> {
        val bc = b.currency ?: profileCurrency
        if (bc.uppercase() == r.currency.uppercase()) return true to (cents(b.amount) == cents(r.total))
        val conv = FX.convert(b.amount, bc, r.currency, null)
        if (conv == null || r.total <= 0) return false to false
        return false to (abs(conv - r.total) / r.total <= FX_TOLERANCE)
    }

    private fun dateFit(r: Receipt, b: Transaction, country: String?): Int? {
        val rd = CalendarDay.ofIso(r.date) ?: return null
        b.txDate?.let(CalendarDay::ofIso)?.let { t -> val d = abs(t.serial - rd.serial); return if (d <= 1) d else null }
        val bd = CalendarDay.ofIso(b.bookedDate ?: b.date) ?: return null
        val d = bd.serial - rd.serial
        return if (d in 0..MAX_CALENDAR_DAYS && bd <= addBankingDays(rd, BANKING_DAYS, country)) d else null
    }

    private val confusable = setOf("17", "71", "38", "83", "49", "94", "56", "65", "08", "80")

    /** An OCR slip: the same day in the neighbouring month, or one day-digit OCR mixes up, within 40 days. */
    internal fun misread(r: CalendarDay, b: CalendarDay): Boolean {
        if (r.serial == b.serial || abs(r.serial - b.serial) > 40) return false
        if (r.day == b.day && abs((r.year * 12 + r.month) - (b.year * 12 + b.month)) == 1) return true
        if (r.year != b.year || r.month != b.month) return false
        val x = r.day.toString().padStart(2, '0'); val y = b.day.toString().padStart(2, '0')
        return (x[0] == y[0] && "${x[1]}${y[1]}" in confusable) || (x[1] == y[1] && "${x[0]}${y[0]}" in confusable)
    }

    /** Easter Sunday, anonymous Gregorian algorithm. */
    fun easter(y: Int): CalendarDay {
        val a = y % 19; val b = y / 100; val c = y % 100; val d = b / 4; val e = b % 4; val f = (b + 8) / 25; val g = (b - f + 1) / 3
        val h = (19 * a + b - d - g + 15) % 30; val i = c / 4; val k = c % 4; val l = (32 + 2 * e + 2 * i - h - k) % 7
        val m = (a + 11 * h + 22 * l) / 451
        return CalendarDay(y, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1)
    }

    fun holidays(y: Int, country: String?): Set<Int> {
        val e = easter(y).serial
        fun f(m: Int, d: Int) = CalendarDay(y, m, d).serial
        return when (country?.uppercase()) {
            "AT" -> setOf(f(1, 1), f(1, 6), f(5, 1), f(8, 15), f(10, 26), f(11, 1), f(12, 8), f(12, 25), f(12, 26), e + 1, e + 39, e + 50, e + 60)
            "DE" -> setOf(f(1, 1), f(5, 1), f(10, 3), f(12, 25), f(12, 26), e - 2, e + 1, e + 39, e + 50)
            else -> emptySet()
        }
    }

    /** Monday = 0. 1970-01-01 was a Thursday. */
    internal fun weekday(d: CalendarDay) = Math.floorMod(d.serial + 3, 7)
    fun isBankingDay(d: CalendarDay, country: String?) = weekday(d) < 5 && d.serial !in holidays(d.year, country)
    fun addBankingDays(d: CalendarDay, n: Int, country: String?): CalendarDay {
        var cur = d; var left = n
        while (left > 0) { cur = CalendarDay.ofSerial(cur.serial + 1); if (isBankingDay(cur, country)) left -= 1 }
        return cur
    }

    private val stoplist = setOf("dankt", "danke", "sagt", "filiale", "gmbh", "markt", "kassa", "wien", "graz", "linz", "salzburg", "innsbruck",
        "klagenfurt", "villach", "berlin", "hamburg", "münchen", "muenchen", "köln", "koeln", "frankfurt", "stuttgart", "düsseldorf", "leipzig",
        "dresden", "card", "karte", "pos", "bankomat", "kartenzahlung", "zahlung", "purchase", "payment")
    private val generic = setOf("cafe", "café", "kaffee", "restaurant", "gasthaus", "gasthof", "wirtshaus", "beisl", "heuriger", "hotel", "pizzeria",
        "imbiss", "pub", "bäckerei", "baeckerei", "konditorei", "fleischerei", "metzgerei", "apotheke", "drogerie", "tankstelle", "supermarkt",
        "markt", "shop", "store", "kiosk", "trafik", "tabak", "friseur", "frisör", "salon", "praxis", "ordination", "parkhaus", "parking", "garage",
        "autohaus", "buchhandlung", "blumen", "reinigung", "zum", "zur", "der", "die", "das", "und", "the", "and", "bar")
    private val towns = setOf("amstetten", "baden", "bludenz", "braunau", "bregenz", "bruck", "deutschlandsberg", "dornbirn", "eisenstadt", "feldbach",
        "feldkirch", "feldkirchen", "freistadt", "gaenserndorf", "gänserndorf", "gmünd", "gmuend", "gmunden", "grieskirchen", "güssing", "guessing", "hallein",
        "hartberg", "hermagor", "hollabrunn", "horn", "imst", "jennersdorf", "kitzbühel", "kitzbuehel", "korneuburg", "krems", "kufstein", "landeck", "leibnitz",
        "leoben", "lienz", "liezen", "lilienfeld", "mattersburg", "melk", "mistelbach", "mödling", "moedling", "murau", "murtal", "neunkirchen", "neusiedl",
        "oberpullendorf", "oberwart", "perg", "pölten", "poelten", "reutte", "ried", "rohrbach", "scheibbs", "schärding", "schaerding", "schwaz", "spittal",
        "steyr", "stockerau", "tamsweg", "tulln", "urfahr", "vöcklabruck", "voecklabruck", "voitsberg", "waidhofen", "weiz", "wels", "wolfsberg", "zell",
        "zwettl", "neustadt", "eferding", "knittelfeld", "judenburg", "vienna", "sankt",
        "dortmund", "essen", "bremen", "hannover", "nürnberg", "nuernberg", "duisburg", "bochum", "wuppertal", "bielefeld", "bonn", "münster", "muenster",
        "karlsruhe", "mannheim", "augsburg", "wiesbaden", "gelsenkirchen", "mönchengladbach", "moenchengladbach", "braunschweig", "chemnitz", "kiel", "aachen",
        "halle", "magdeburg", "freiburg", "krefeld", "lübeck", "luebeck", "oberhausen", "erfurt", "mainz", "rostock", "kassel", "hagen", "hamm", "saarbrücken",
        "saarbruecken", "mülheim", "muelheim", "potsdam", "ludwigshafen", "oldenburg", "leverkusen", "osnabrück", "osnabrueck", "solingen", "heidelberg", "herne",
        "neuss", "darmstadt", "paderborn", "regensburg", "ingolstadt", "würzburg", "wuerzburg", "fürth", "fuerth", "wolfsburg", "offenbach", "ulm", "heilbronn",
        "pforzheim", "göttingen", "goettingen", "bottrop", "trier", "recklinghausen", "reutlingen", "bremerhaven", "koblenz", "bergisch", "jena", "remscheid",
        "erlangen", "moers", "siegen", "hildesheim", "salzgitter")
    private val processors = setOf("sumup", "zettle", "izettle", "square", "paypal", "stripe", "klarna", "adyen")

    private fun tokens(m: String) = Classifier.words(m.lowercase(), Classifier::letter)

    /** "SUMUP *CAFE": the bank names the processor, not the shop. */
    private fun hasProcessor(m: String): Boolean {
        val l = m.lowercase()
        return l.contains("sq *") || l.contains("sq*") || tokens(m).any { it in processors }
    }

    internal fun words(m: String) = tokens(m).filter { it.length >= 4 && it !in stoplist && it !in generic && it !in towns && it !in processors }.toSet()

    private fun ruleKey(m: String, rules: List<String>): String? {
        val l = m.lowercase(); val c = Classifier.cleanMerchant(m)
        return rules.filter { it.isNotEmpty() }.sortedByDescending { it.length }.firstOrNull { Classifier.keywordMatch(c, it) || Classifier.keywordMatch(l, it) }
    }

    /** DISTINCTIVE fit only: a shared word that is not generic, not a town, not common in this store. Anything weaker is "likely" at best. */
    private fun merchantFit(a: String, b: String, rules: List<String>, common: Set<String>): Boolean {
        if (hasProcessor(a) || hasProcessor(b)) return false
        if ((words(a) - common).intersect(words(b) - common).isNotEmpty()) return true
        val ka = Corrections.key(a); val kb = Corrections.key(b)
        if (ka == kb && ka != "unknown") return true
        val ra = ruleKey(a, rules)
        return ra != null && ra == ruleKey(b, rules)
    }

    class Context(val country: String? = null, val currency: String = "EUR", val rules: List<String> = emptyList(), val declined: Set<String> = emptySet(), val today: CalendarDay, val common: Set<String> = emptySet())

    internal fun pairKey(r: String, b: String) = "$r|$b"

    private fun fit(r: Receipt, b: Transaction, cx: Context): Pair<Fit, Int>? {
        if (pairKey(r.id, b.id) in cx.declined) return null
        val (exact, ok) = amountFit(r, b, cx.currency)
        if (!ok) return null
        val m = merchantFit(r.merchant, b.merchant, cx.rules, cx.common)
        val d = dateFit(r, b, cx.country)
        if (d == null) {
            // the date fails but the cent and the shop fit: an OCR slip is asked about, never linked
            val rd = CalendarDay.ofIso(r.date); val bd = CalendarDay.ofIso(b.txDate ?: b.bookedDate ?: b.date)
            return if (exact && m && rd != null && bd != null && misread(rd, bd)) Fit.weak to 99 else null
        }
        return (if (exact && m) Fit.strong else Fit.weak) to d
    }

    /** The single smallest by distance; null when two share the minimum. */
    private fun <T> closest(xs: List<Pair<T, Int>>): T? {
        val m = xs.minOfOrNull { it.second } ?: return null
        val best = xs.filter { it.second == m }
        return if (best.size == 1) best[0].first else null
    }

    fun matches(receipts: List<Receipt>, banks: List<Transaction>, cx: Context): List<Match> {
        val rs = receipts.filter { r ->
            val d = CalendarDay.ofIso(r.date) ?: return@filter false
            val anchor = max(d.serial, r.scanned?.let(CalendarDay::ofIso)?.serial ?: d.serial)   // a late scan gets its 10 days from the scan
            cx.today.serial - anchor <= WINDOW_DAYS
        }.sortedWith(compareBy({ it.date }, { it.id }))
        val out = mutableListOf<Match>()
        for (r in rs) {
            val c = banks.mapNotNull { b -> fit(r, b, cx)?.let { Triple(b, it.first, it.second) } }
            if (c.isEmpty()) continue
            val strong = c.filter { it.second == Fit.strong }
            val b = closest(strong.map { it.first to it.third })
            if (b != null) {
                // the bank row must fit exactly one receipt too
                val rival = rs.mapNotNull { r2 -> fit(r2, b, cx)?.takeIf { it.first == Fit.strong }?.let { r2.id to it.second } }
                out.add(Match(r.id, b.id, closest(rival) == r.id)); continue
            }
            val pool = strong.ifEmpty { c }
            val m = pool.minOf { it.third }
            out.add(Match(r.id, pool.filter { it.third == m }.map { it.first.id }.sorted()[0], false))
        }
        return out
    }

    private fun rowDate(t: Transaction) = CalendarDay.ofIso(t.bookedDate ?: t.date)
    private fun sameCur(a: Transaction, b: Transaction, cx: Context) = (a.currency ?: cx.currency).uppercase() == (b.currency ?: cx.currency).uppercase()

    private fun twinFit(bank: Transaction, imp: Transaction, cx: Context): Int? {
        if (cents(bank.amount) != cents(imp.amount) || !sameCur(bank, imp, cx) || pairKey(bank.id, imp.id) in cx.declined) return null
        val bd = rowDate(bank) ?: return null
        val id = rowDate(imp) ?: return null
        if (abs(bd.serial - id.serial) > TWIN_DAYS || !merchantFit(bank.merchant, imp.merchant, cx.rules, cx.common)) return null
        return abs(bd.serial - id.serial)
    }

    fun twins(survivors: List<Transaction>, imports: List<Transaction>, cx: Context): List<Match> {
        val byCents = survivors.groupBy { cents(it.amount) }
        val out = mutableListOf<Match>()
        for (i in imports.sortedWith(compareBy({ it.date }, { it.id }))) {
            val c = (byCents[cents(i.amount)] ?: emptyList()).mapNotNull { b -> twinFit(b, i, cx)?.let { b to it } }
            if (c.isEmpty()) continue
            val b = closest(c)
            if (b != null) {
                val rival = imports.mapNotNull { i2 -> twinFit(b, i2, cx)?.let { i2.id to it } }
                out.add(Match(b.id, i.id, closest(rival) == i.id, twin = true))
            } else {
                val m = c.minOf { it.second }
                out.add(Match(c.filter { it.second == m }.map { it.first.id }.sorted()[0], i.id, false, twin = true))
            }
        }
        return out
    }

    /** The statement preview's "already in" test: this row is a bank-synced payment under another wording. */
    class TwinIndex(db: JadeDB, today: CalendarDay) {
        private val byCents = db.transactions.filter { it.source == "bank" && it.amount > 0 && it.kind == null }.groupBy { cents(it.amount) }
        private val cx = db.reconcileContext(today)
        fun contains(date: String, amount: Double, merchant: String, currency: String?): Boolean {
            val probe = Transaction("", date, amount, "", merchant, source = "import", currency = currency ?: cx.currency)
            return (byCents[cents(amount)] ?: emptyList()).any { twinFit(it, probe, cx) != null }
        }
    }

    internal fun amountOk(r: Transaction, b: Transaction, cur: String) =
        amountFit(Receipt(r.id, r.date, r.amount, r.merchant, r.currency ?: cur), b, cur).second
}

/** What the Overview asks about. For a twin, `receipt` is the bank row and `bank` the import copy. */
data class ReconcileProposal(val receipt: Transaction, val bank: Transaction, val twin: Boolean = false)

private val JadeDB.reconcileDeclined: List<Pair<String, String>> get() =
    ((JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject)?.get("reconcile_declined") as? JsonArray).orEmpty()
        .mapNotNull { e -> (e as? JsonObject)?.let { o -> o.s("receipt_id")?.let { r -> o.s("bank_id")?.let { r to it } } } }

/** Every scanned receipt as one row: a split purchase as its first row with `id` = the `receipt_id` and `amount` = the total. */
val JadeDB.receiptHeads: List<Transaction> get() =
    Purchases.collapse(transactions.filter { it.source == "ocr" && it.kind == null }).map { r -> r.tx.receiptId?.let { g -> r.tx.copy(id = g) } ?: r.tx }

fun JadeDB.receiptHead(id: String) = receiptHeads.firstOrNull { it.id == id }

internal val JadeDB.createdDays: Map<String, String> get() {
    val out = hashMapOf<String, String>()
    val o = JadeDB.json.parseToJsonElement(plaintext.toString(Charsets.UTF_8)) as? JsonObject
    for (e in (o?.get("transactions") as? JsonArray).orEmpty()) {
        val r = e as? JsonObject ?: continue
        val id = r.s("id") ?: continue; val c = r.s("created_at") ?: continue
        out.putIfAbsent(id, c.take(10))
    }
    for (t in transactions) if (t.receiptId != null && t.receiptId !in out) out[t.id]?.let { out[t.receiptId] = it }
    return out
}

internal fun JadeDB.reconcileContext(today: CalendarDay): Reconcile.Context {
    // a word in >= 3 distinct merchants of this store names no shop in particular
    val seen = hashSetOf<List<String>>(); val count = hashMapOf<String, Int>()
    for (t in transactions) {
        val w = Reconcile.words(t.merchant).sorted()
        if (w.isNotEmpty() && seen.add(w)) for (x in w) count[x] = (count[x] ?: 0) + 1
    }
    return Reconcile.Context(profile?.country, profile?.currency ?: "EUR", (profile?.merchantRules ?: emptyMap()).keys.toList(),
        reconcileDeclined.map { Reconcile.pairKey(it.first, it.second) }.toSet(), today, count.filter { it.value >= 3 }.keys)
}

private fun JadeDB.twinMatches(cx: Reconcile.Context): List<Reconcile.Match> {
    // a bank row folded into a receipt is still the payment an import copy duplicates
    val taken = transactions.filter { it.source == "import" }.mapNotNull { it.settledBy }.toSet()
    val survivors = transactions.filter { it.source == "bank" && it.amount > 0 && it.kind == null && (it.excluded != true || it.settledBy != null) && it.id !in taken }
    val imports = transactions.filter { it.source == "import" && it.amount > 0 && it.kind == null && it.excluded != true && it.settledBy == null }
    return Reconcile.twins(survivors, imports, cx)
}

fun JadeDB.reconcileMatches(today: CalendarDay): List<Reconcile.Match> {
    val cx = reconcileContext(today)
    return twinMatches(cx) + Reconcile.matches(Reconcile.receipts(this), Reconcile.bankRows(this), cx)
}

/** The first "likely" pair, for the one-at-a-time Overview card. */
fun JadeDB.reconcileProposal(today: CalendarDay): ReconcileProposal? {
    val byId = hashMapOf<String, Transaction>()
    for (t in transactions + receiptHeads) byId.putIfAbsent(t.id, t)
    for (m in reconcileMatches(today)) if (!m.linked) {
        val r = byId[m.receiptId]; val b = byId[m.bankId]
        if (r != null && b != null) return ReconcileProposal(r, b, m.twin)
    }
    return null
}

/** Twins folded, then every `linked` receipt applied, until stable, plus a clean-up of links whose target was deleted. Likely pairs are NOT applied. */
fun JadeDB.applyingReconciliation(today: CalendarDay): JadeDB {
    var db = this
    val ids = (transactions.map { it.id } + transactions.mapNotNull { it.receiptId }).toSet()
    val orphans = transactions.filter { it.settledBy != null && it.settledBy !in ids }.map { it.id }.toSet()
    if (orphans.isNotEmpty()) db = db.edit { o -> o.unlinkRows(orphans, decline = false) }
    repeat(20) {
        val cx = db.reconcileContext(today)
        var linked = db.twinMatches(cx).filter { it.linked }
        if (linked.isEmpty()) linked = Reconcile.matches(Reconcile.receipts(db), Reconcile.bankRows(db), cx).filter { it.linked }
        if (linked.isEmpty()) return db
        db = db.linking(linked.map { it.receiptId to it.bankId }, today)
    }
    return db
}

/** Exclude rules, card bills, debt links, then one purchase counted once: what every insert path runs before saving. */
fun JadeDB.afterInsert(today: CalendarDay): JadeDB = applyingExcludeRules().applyingMoved().applyingCardBills().applyingDebtLinks().applyingReconciliation(today)

/** The second row is counted by the first: it leaves every total, never deleted. Re-checked now: a card can sit on Overview for days. */
fun JadeDB.linking(pairs: List<Pair<String, String>>, today: CalendarDay): JadeDB {
    val byId = hashMapOf<String, Transaction>()
    for (t in transactions + receiptHeads) byId.putIfAbsent(t.id, t)
    val cur = reconcileContext(today).currency
    val by = hashMapOf<String, String>(); val used = hashSetOf<String>()
    for ((rid, bid) in pairs) {
        val r = byId[rid] ?: continue; val b = byId[bid] ?: continue
        if (bid in by || b.settledBy != null || b.excluded == true || b.amount <= 0 || b.kind != null || r.amount <= 0 || r.kind != null || r.id == b.id) continue
        if (r.source == "ocr") {
            if (r.excluded == true || r.settledBy != null || rid in used || transactions.any { it.settledBy == rid }) continue
        } else if (r.source != "bank" || b.source != "import" || !(r.excluded != true || r.settledBy != null)) continue
        if (!Reconcile.amountOk(r, b, cur)) continue
        by[bid] = rid; used.add(rid)
    }
    if (by.isEmpty()) return this
    return edit { o -> o.editRows("transactions") { t -> t.str("id")?.let { by[it] }?.let { r -> t["excluded"] = JsonPrimitive(true); t["settled_by"] = jstr(r) } } }
}

fun JadeDB.unlinking(bankIds: Set<String>) = edit { o -> o.unlinkRows(bankIds, decline = true) }

fun JadeDB.unlinkingReceipt(receiptId: String): JadeDB {
    val mine = (transactions.filter { it.id == receiptId || it.receiptId == receiptId }.mapNotNull { it.receiptId } + receiptId).toMutableSet()
    mine.addAll(transactions.filter { (it.receiptId ?: "") in mine }.map { it.id })
    return unlinking(transactions.filter { it.settledBy in mine }.map { it.id }.toSet())
}

fun JadeDB.decliningLink(receipt: String, bank: String) = edit { o -> o.addDeclined(receipt, bank) }

internal fun Store.unlinkRows(ids: Set<String>, decline: Boolean) {
    val declined = mutableListOf<Pair<String, String>>()
    editRows("transactions") { t ->
        val id = t.str("id"); val r = t.str("settled_by")
        if (id != null && id in ids && r != null) {
            t.remove("settled_by"); t.remove("excluded")
            if (decline) declined.add(r to id)
        }
    }
    declined.forEach { addDeclined(it.first, it.second) }
    // a by-hand link's difference row goes with it
    this["transactions"]?.let { all -> if (all is JsonArray) this["transactions"] = JsonArray(all.filter { e -> (e as? JsonObject)?.s("link_diff").let { it == null || it !in ids } }) }
}

private fun Store.addDeclined(r: String, b: String) {
    val d = (this["reconcile_declined"] as? JsonArray).orEmpty().toMutableList()
    if (d.none { (it as? JsonObject)?.let { o -> o.s("receipt_id") == r && o.s("bank_id") == b } == true }) {
        d.add(JsonObject(mapOf("id" to jstr(UUID.randomUUID().toString()), "receipt_id" to jstr(r), "bank_id" to jstr(b))))
    }
    this["reconcile_declined"] = JsonArray(d)
}
