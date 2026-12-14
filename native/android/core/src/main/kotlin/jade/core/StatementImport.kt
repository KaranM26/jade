package jade.core

import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import java.nio.charset.CodingErrorAction
import java.time.LocalDate
import java.time.format.DateTimeFormatterBuilder
import java.time.format.ResolverStyle
import java.util.Locale
import java.util.regex.Pattern
import kotlin.math.abs

/**
 * B4, statement import. Port of StatementImport.swift, compared result for result against the real Swift (DifferentialTest).
 * Departures from the web, all bugs there: CSV is read as CSV; "2.600" is 2,600; a phone number may not run into a following date or decimal.
 */
object StatementImport {
    data class Redacted(val text: String, val counts: Map<String, Int>) { val total: Int get() = counts.values.sum() }

    // NSRegularExpression is ICU, where \b, \d and case folding are Unicode. Android's regex is ICU too; the JVM's needs asking.
    // Android refuses the flag outright, so it is asked for only where it exists. DeviceDifferentialTest proves the answers match on Android too.
    private val unicodeClasses = try { Pattern.compile("a", Pattern.UNICODE_CHARACTER_CLASS); Pattern.UNICODE_CHARACTER_CLASS } catch (_: IllegalArgumentException) { 0 }
    internal fun rx(p: String, ci: Boolean = false) = Pattern.compile(p, unicodeClasses or (if (ci) Pattern.CASE_INSENSITIVE or Pattern.UNICODE_CASE else 0))
    internal fun rxEsc(s: String) = buildString { for (ch in s) { if (ch in ".*+?^\${}()|[]\\") append('\\'); append(ch) } }

    /** JS `String.replace(/re/g, fn)`. `fn` gets the match and its groups ("" for one that took no part), and returns the replacement or null to keep the match. */
    internal fun replace(s: String, p: Pattern, fn: (List<String>) -> String?): String {
        val m = p.matcher(s); val out = StringBuilder(); var last = 0
        while (m.find()) {
            val g = (0..m.groupCount()).map { m.group(it) ?: "" }
            out.append(s, last, m.start()).append(fn(g) ?: g[0])
            last = m.end()
        }
        return out.append(s, last, s.length).toString()
    }

    internal val rEmail = rx("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
    internal val rIban = rx("\\b[A-Z]{2}\\d{2}(?:[ \\t]?[A-Z0-9]{3,4}){2,8}(?:[ \\t]?[A-Z0-9]{1,2})?\\b")
    internal val rCard = rx("\\b[\\dXx*]{4}[ -]?[\\dXx*]{4}[ -]?[\\dXx*]{4}[ -]?[\\dXx*]{4}\\b")
    private val rLabelled = rx("\\b($REDACT_LABELS)\\s*[:.#]?\\s*$REDACT_VALUE", ci = true)
    private val rBic = rx("\\b(BIC|SWIFT(?:[ -]?code)?)\\s*[:.#]?\\s*([A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?)\\b")
    internal val rPhone = rx("(^|[^\\d])(?:\\+|00)\\d{1,3}[ \\-/().]{0,2}(?:\\d[ \\-/().]{0,2}){7,13}\\d(?!\\d)(?![.,]\\d)")
    private val rId = rx("(^|[^\\d.,])(\\d{9,})(?![\\d.,])")

    /** The only thing between a statement and the server. */
    fun redact(text: String, holder: String): Redacted {
        var s = text
        val c = linkedMapOf("holder" to 0, "email" to 0, "iban" to 0, "card" to 0, "labelled" to 0, "phone" to 0, "id" to 0)
        fun hit(k: String) { c[k] = c.getValue(k) + 1 }
        // 1) the account holder, FULL name only, in either order
        val nm = holder.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")
        val sp = nm.indexOf(' ')
        if (nm.length >= 5 && sp > 0) {
            val parts = nm.split(" ").filter { it.length > 1 }.map(::rxEsc)
            if (parts.size >= 2) for (pat in listOf(parts.joinToString("[\\s,]+"), parts.reversed().joinToString("[\\s,]+"))) {
                s = replace(s, rx("(^|[^A-Za-z0-9])$pat(?![A-Za-z0-9])", ci = true)) { m -> hit("holder"); m[1] + "[ACCOUNT HOLDER]" }
            }
        }
        s = replace(s, rEmail) { hit("email"); "[EMAIL]" }
        // spaced or not, with the short tail for lengths that do not divide by four
        s = replace(s, rIban) { hit("iban"); "[IBAN]" }
        // plain or masked; a run with no digit at all is left alone
        s = replace(s, rCard) { m -> if (m[0].none { it.isDigit() }) null else { hit("card"); "[CARD]" } }
        s = replace(s, rLabelled) { m -> hit("labelled"); m[1] + ": [REDACTED]" }
        // BIC / SWIFT: all letters, so only its label finds it
        s = replace(s, rBic) { m -> hit("labelled"); m[1] + ": [REDACTED]" }
        s = replace(s, rPhone) { m -> hit("phone"); m[1] + "[PHONE]" }
        // any remaining run of nine or more digits; dates and decimals come through whole
        s = replace(s, rId) { m -> hit("id"); m[1] + "[ID]" }
        return Redacted(s, c)
    }

    private fun isWsNl(c: Char) = c.isWhitespace() || Character.getType(c) == Character.SPACE_SEPARATOR.toInt() || c == '\u0085'
    private fun trimAll(s: String) = s.trim(::isWsNl)
    private val rIsoDate = rx("^(\\d{4})-(\\d{1,2})-(\\d{1,2})")
    private const val TIME = "(?:[ T,]+\\d{1,2}:\\d{2}(?::\\d{2}(?:\\.\\d+)?)?(?:\\s?[AaPp][Mm])?)?$"
    private val rDmy = rx("^(\\d{1,2})[./](\\d{1,2})[./](\\d{2,4})$TIME")
    private val rDmyDash = rx("^(\\d{1,2})-(\\d{1,2})-(\\d{4})$TIME")
    private val englishDates = listOf("MMM d, uuuu", "MMMM d, uuuu", "d MMM uuuu", "d MMMM uuuu", "uuuu/MM/dd").map {
        DateTimeFormatterBuilder().parseCaseInsensitive().appendPattern(it).toFormatter(Locale.US).withResolverStyle(ResolverStyle.STRICT)
    }

    /** Strict YYYY-MM-DD, day-first for European formats; null when unsure (the row is skipped). */
    fun date(raw: String): String? {
        val s = trimAll(raw)
        if (s.isEmpty()) return null
        fun ok(ys: String, ms: String, ds: String): String? {
            // ASCII only, as Swift's Int(String) reads: Kotlin's toIntOrNull would take "٠٥" as 5
            if (!(ys + ms + ds).all(::asciiDigit)) return null
            var y = ys.toIntOrNull() ?: return null
            val m = ms.toIntOrNull() ?: return null
            val d = ds.toIntOrNull() ?: return null
            if (y < 100) y += 2000
            if (y !in 1990..2100 || m !in 1..12 || d !in 1..31) return null
            return try { LocalDate.of(y, m, d); CalendarDay(y, m, d).iso } catch (_: Exception) { null }
        }
        rIsoDate.matcher(s).let { if (it.find()) return ok(it.group(1)!!, it.group(2)!!, it.group(3)!!) }
        rDmy.matcher(s).let { if (it.find()) return ok(it.group(3)!!, it.group(2)!!, it.group(1)!!) }
        rDmyDash.matcher(s).let { if (it.find()) return ok(it.group(3)!!, it.group(2)!!, it.group(1)!!) }
        val single = s.replace(Regex("\\s+"), " ")   // DateFormatter does not mind "Jan  5, 2026"
        for (f in englishDates) try {
            val d = LocalDate.parse(single, f)
            return ok(d.year.toString(), d.monthValue.toString(), d.dayOfMonth.toString())
        } catch (_: Exception) {}
        return null
    }

    private fun asciiDigit(c: Char) = c in '0'..'9'
    private val rEuTail = Regex(",\\d{1,2}$")
    private val rThousands = Regex("^-?\\d{1,3}(\\.\\d{3})+$")
    private val rFloat = Regex("^[+-]?(\\d+\\.?\\d*|\\.\\d+)")

    /** 1.234,56 (EU) or 1,234.56 (US); also "(12,40)", "12,40-" and U+2212. Null when there is no number. */
    fun amount(raw: String): Double? {
        val t = raw.replace('\u2212', '-')
        val core = t.filter { asciiDigit(it) || it in ".,-()" }
        val neg = (core.length > 2 && core.startsWith("(") && core.endsWith(")")) || (core.endsWith("-") && !core.startsWith("-"))
        var x = t.filter { asciiDigit(it) || it == '.' || it == ',' || it == '-' }
        if (neg) x = "-" + x.replace("-", "")
        if (x.isEmpty()) return null
        val lc = x.lastIndexOf(','); val ld = x.lastIndexOf('.')
        x = if (lc >= 0 && ld >= 0) { if (lc > ld) x.replace(".", "").replace(",", ".") else x.replace(",", "") }
        else if (lc >= 0) { if (rEuTail.containsMatchIn(x)) x.replace(".", "").replace(",", ".") else x.replace(",", "") }
        else if (rThousands.containsMatchIn(x)) x.replace(".", "")   // "2.600": thousands, not 2.6
        else x
        return rFloat.find(x)?.value?.toDoubleOrNull()
    }

    private fun isNl(c: Char) = c == '\n' || c == '\r' || c == '\u000B' || c == '\u000C' || c == '\u0085' || c == '\u2028' || c == '\u2029'

    /** RFC 4180-ish. Quoted cells may hold delimiters, newlines and "" escapes. Excel's ="05.10.2026" loses its =. */
    fun csv(text: String): List<List<String>> {
        val delim = delimiter(text)
        val rows = mutableListOf<List<String>>(); var row = mutableListOf<String>(); val cell = StringBuilder(); var quoted = false; var formula = false
        fun endCell() { if (formula) { cell.deleteCharAt(0); formula = false }; row.add(Classifier.trimWs(cell.toString())); cell.clear() }
        var i = 0
        while (i < text.length) {
            val ch = text[i]; i += 1
            if (quoted) {
                if (ch == '"') {
                    if (i < text.length && text[i] == '"') { cell.append('"'); i += 1 } else quoted = false
                } else cell.append(ch)
            } else if (ch == '"' && (cell.isEmpty() || cell.toString() == "=")) { formula = cell.toString() == "="; quoted = true }   // a quote mid-cell is just a character
            else if (ch == delim) endCell()
            else if (isNl(ch)) {
                if (ch == '\r' && i < text.length && text[i] == '\n') i += 1   // one line end, as Swift's "\r\n" is one Character
                endCell(); rows.add(row); row = mutableListOf()
            } else cell.append(ch)
        }
        if (cell.isNotEmpty() || row.isNotEmpty()) { endCell(); rows.add(row) }
        return rows.filter { r -> r.any { it.isNotEmpty() } }
    }

    /** The one that splits a line among the first 30 into a header row, so a bank's preamble cannot throw it; else whichever the first line uses most outside quotes. */
    private fun delimiter(text: String): Char {
        val lines = text.split(Regex("\r\n|[\n\r\u000B\u000C\u0085\u2028\u2029]")).filter { it.isNotEmpty() }.take(30)
        fun split(line: String, d: Char): List<String> {
            var q = false; val cells = mutableListOf(StringBuilder())
            for (ch in line) { if (ch == '"') q = !q else if (ch == d && !q) cells.add(StringBuilder()) else cells.last().append(ch) }
            return cells.map { it.toString() }
        }
        var bestHits = 1; var best: Char? = null
        for (line in lines) for (d in listOf(';', '\t', ',')) { val h = headerHits(split(line, d)); if (h > bestHits) { bestHits = h; best = d } }
        best?.let { return it }
        val first = lines.firstOrNull() ?: ""
        fun count(d: Char): Int { var q = false; var n = 0; for (ch in first) { if (ch == '"') q = !q else if (ch == d && !q) n += 1 }; return n }
        return listOf(';', '\t', ',').maxByOrNull(::count)!!
    }

    /** Bank CSVs are often Windows-1252 (Austrian exports especially); UTF-8 first. A byte-order mark is dropped. */
    fun decode(data: ByteArray): String {
        val s = try { Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(data)).toString() }
        catch (_: CharacterCodingException) { String(data, Charset.forName("windows-1252")) }
        return s.removePrefix("\uFEFF")
    }

    data class Columns(val date: Int, val merchant: Int, val amount: Int?, val moneyOut: Int? = null, val moneyIn: Int? = null, val sign: Int? = null,
                       val category: Int? = null, val currency: Int? = null, val state: Int? = null, val header: Int = 0, val detected: Boolean = false, val amountCurrency: String? = null)

    private val rLetters3 = Regex("[A-Za-z]{3,}")

    fun guessColumns(rows: List<List<String>>) = guess(rows.drop(1).take(50), rows.maxOfOrNull { it.size } ?: 0)

    private fun guess(body: List<List<String>>, width: Int, taken: Set<Int> = emptySet(), never: Set<Int> = emptySet(), need: Set<String> = setOf("date", "amount", "merchant")): Columns {
        fun cell(r: List<String>, i: Int) = r.getOrElse(i) { "" }
        fun score(i: Int, f: (String) -> Boolean) = body.count { f(cell(it, i)) }
        val cols = (0 until width).toList()
        val used = taken.toMutableSet()
        var d: Int? = null; var a: Int? = null; var m = 0
        if ("date" in need) { val x = cols.filter { it !in used }.maxByOrNull { i -> score(i) { date(it) != null } } ?: 0; d = x; used.add(x) }
        val isAmount: (String) -> Boolean = { date(it) == null && amount(it) != null && !rLetters3.containsMatchIn(it) }
        if ("amount" in need) { val x = cols.filter { it != d && it !in used && it !in never }.maxByOrNull { score(it, isAmount) } ?: 0; a = x; used.add(x) }
        fun letters(i: Int) = body.sumOf { r -> cell(r, i).count { it.isLetter() } }
        if ("merchant" in need) m = cols.filter { it != d && it != a && it !in used }.maxByOrNull(::letters) ?: 0
        return Columns(d ?: 0, m, a)
    }

    private val rTrailEur = Regex("\\s*(\\(\\s*eur\\s*\\)|\\bin eur|\\beur)$")

    /** Lowercase, quotes and BOM off, ä→ae ö→oe ü→ue ß→ss, spaces collapsed, a trailing "(eur)" / "in eur" / "eur" dropped. */
    internal fun headerName(raw: String): String {
        val s0 = raw.replace("\uFEFF", "").lowercase().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")
        val s = s0.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ").trim('"', '\'', '`', ' ')
        return rTrailEur.replace(s, "").ifEmpty { s }
    }

    private val dateNames = listOf("buchungsdatum", "buchungstag", "buchung", "datum", "date", "transaction date", "started date", "completed date", "booking date")
    private val dateLast = listOf("valutadatum", "valuta", "wertstellung", "value date")
    private val amountNames = listOf("betrag", "amount", "umsatz", "amount (eur)", "betrag (eur)")
    private val outNames = listOf("soll", "ausgang", "belastung", "abbuchung", "outflow", "debit", "withdrawal", "money out", "ausgaben")
    private val inNames = listOf("haben", "eingang", "gutschrift", "inflow", "credit", "deposit", "money in", "einnahmen")
    private val signNames = listOf("soll/haben", "s/h", "sh", "debit/credit", "dr/cr", "cr/dr", "cdtdbtind", "credit/debit indicator", "soll/haben-kennzeichen", "kennzeichen")
    private val merchantNames = listOf("auftraggeber/empfaenger", "empfaenger/auftraggeber", "beguenstigter/zahlungspflichtiger", "zahlungsempfaenger", "empfaenger",
        "auftraggeber", "partnername", "partner name", "name", "payee", "merchant", "counterparty", "gegenkonto name", "buchungstext", "beschreibung", "description", "text", "verwendungszweck", "memo", "reference", "payment reference")
    private val categoryNames = listOf("kategorie", "category", "category group/category", "category group")
    private val currencyNames = listOf("waehrung", "currency")
    private val stateNames = listOf("state", "status")
    private val neverAmount = setOf("saldo", "kontostand", "balance", "fee", "gebuehr", "exchange rate", "kurs", "amount (foreign currency)", "betrag fremdwaehrung")
    private val vocabulary = (dateNames + dateLast + amountNames + outNames + inNames + signNames + merchantNames + categoryNames + currencyNames + stateNames).toSet()
    private val skippedStates = setOf("reverted", "declined", "failed", "cancelled", "canceled", "rejected", "reversed", "refused", "storniert", "abgelehnt")
    private val rLetterRun = Regex("\\p{L}{3,}")

    /** 0 for a row with a date or a bare non-zero amount, which is data, never a header. */
    private fun headerHits(cells: List<String>): Int {
        if (cells.any { c -> date(c) != null || ((amount(c)?.let { it != 0.0 } ?: false) && !rLetterRun.containsMatchIn(c)) }) return 0
        return cells.count { headerName(it) in vocabulary }
    }

    /** Of the first 30 rows, the one with the most header words (at least two); a tie goes to the first. */
    fun headerRow(rows: List<List<String>>): Int? {
        var bestHits = 1; var best: Int? = null
        rows.take(30).forEachIndexed { i, r -> val h = headerHits(r); if (h > bestHits) { bestHits = h; best = i } }
        return best
    }

    private val rHeaderCur = rx("(?:[(\\[]\\s*([A-Za-z]{3})\\s*[)\\]]|\\bin\\s+([A-Za-z]{3}))\\s*$")

    /** From the header row when it has one, value guessing only for what the header did not settle; with no header row, row 0 is the header and the values decide. */
    fun detect(rows: List<List<String>>): Columns {
        val h = headerRow(rows) ?: return guessColumns(rows)
        val names = rows[h].map(::headerName)
        val taken = mutableSetOf<Int>()
        fun find(list: List<String>): Int? {
            for (n in list) { val i = names.indices.firstOrNull { names[it] == n && it !in taken }; if (i != null) { taken.add(i); return i } }
            return null
        }
        val date = find(dateNames) ?: find(dateLast)
        val amount = find(amountNames); var out = find(outNames); var inn = find(inNames)
        val sign = find(signNames)
        if (amount != null) { out = null; inn = null }   // a signed amount wins over a Soll/Haben pair
        val merchant = find(merchantNames); val category = find(categoryNames); val currency = find(currencyNames); val state = find(stateNames)
        val body = rows.drop(h + 1).take(50)
        val width = maxOf(rows[h].size, body.maxOfOrNull { it.size } ?: 0)
        val never = names.indices.filter { names[it] in neverAmount }.toSet()
        val need = buildSet { if (date == null) add("date"); if (amount == null && out == null && inn == null) add("amount"); if (merchant == null) add("merchant") }
        var c = Columns(date ?: 0, merchant ?: 0, amount, out, inn, null, category, currency, state, h, true)
        if (need.isNotEmpty()) {
            val g = guess(body, width, taken, never, need)
            if (date == null) c = c.copy(date = g.date)
            if ("amount" in need) c = c.copy(amount = g.amount)
            if (merchant == null) c = c.copy(merchant = g.merchant)
        }
        val a = c.amount
        if (a != null && a < rows[h].size) rHeaderCur.matcher(rows[h][a]).let { m ->
            if (m.find()) {
                val code = (m.group(1) ?: m.group(2) ?: "").uppercase()
                if (code != "FOR") c = c.copy(amountCurrency = code, currency = null)
            }
        }
        if (c.amount != null) c = c.copy(sign = sign)   // a sign column only means something next to an amount
        return c
    }

    /** `credit`: money IN and what it is. A statement is imported whole: a credit is filed, never dropped, never turned into an expense. */
    data class Row(val id: Int, val date: String, val merchant: String, val amount: Double, val category: String, val duplicate: Boolean, val credit: CreditKind? = null,
                   val creditSure: Boolean = false, val creditByUser: Boolean = false, val included: Boolean, val currency: String? = null, val repeatInFile: Boolean = false) {
        val isCredit: Boolean get() = credit != null
    }

    data class Preview(val rows: List<Row>, val unreadable: Int, val skipped: Int = 0) {
        val newCount: Int get() = rows.count { !it.duplicate }
        val duplicateCount: Int get() = rows.count { it.duplicate }
        val repeatCount: Int get() = rows.count { it.repeatInFile }
        val creditCount: Int get() = rows.count { it.isCredit && !it.duplicate }
    }

    class Source(val rows: List<List<String>>, val columns: Columns, val signsKnown: Boolean = false)

    private val rMarker = rx("\\s*\\((-?[0-9.,]+)\\s([A-Z]{3})\\)\\s*$")
    private val rCode = Regex("^[A-Z]{3}$")

    /** `signsKnown`: the amounts carry direction. A CSV's signs are only trusted when the file has both: an all-positive export is a card statement, not a list of income. */
    fun preview(rows: List<List<String>>, columns: Columns, hasHeader: Boolean = true, signsKnown: Boolean = false, db: JadeDB, today: CalendarDay) =
        preview(listOf(Source(rows, if (hasHeader) columns else columns.copy(header = -1), signsKnown)), db, today)

    /** Several files, one preview: each with its own mapping, repeats caught across them and against the store. */
    fun preview(sources: List<Source>, db: JadeDB, today: CalendarDay): Preview {
        // B14: matched one for one, never by "seen before": two identical rows are two payments.
        // Expenses and credits share one matcher with an "in|" prefix on credits.
        val known = RepeatMatcher(db.transactions.filter { it.amount > 0 }.map { Classifier.dupKey(it.date, it.amount, it.merchant) }
            // a credit already in: an income row, or money back filed as a negative transaction
            + db.incomes.map { "in|" + Classifier.dupKey(it.date, it.amount, it.label ?: "") }
            + db.transactions.filter { it.amount < 0 }.map { "in|" + Classifier.dupKey(it.date, it.amount, it.merchant) })
        val twins = Reconcile.TwinIndex(db, today)   // a payment bank sync already brought in under its own wording
        val holder = db.holderName
        val classifier = Classifier.of(db)
        val base = (db.profile?.currency?.takeIf { it.isNotEmpty() } ?: "EUR").uppercase()
        val cats = categoryLookup(db)
        // rows already converted from a foreign currency: the name carries "(12.40 GBP)"; incomes carry nothing
        val convertedTx = hashSetOf<String>(); val convertedInc = hashMapOf<String, MutableList<Double>>()
        for (t in db.transactions) {
            val g = rMarker.matcher(t.merchant)
            if (g.find()) amount(g.group(1)!!)?.let { v ->
                convertedTx.add((if (t.amount < 0) "in|" else "") + Classifier.dupKey(t.date, 0.0, t.merchant.substring(0, g.start())) + "|" + JSNumber.toFixed(abs(v), 2) + " " + g.group(2))
            }
        }
        for (i in db.incomes) convertedInc.getOrPut(Classifier.dupKey(i.date, 0.0, i.label ?: "")) { mutableListOf() }.add(abs(i.amount))
        val out = mutableListOf<Row>(); var bad = 0; var skipped = 0; var accepted = mutableListOf<String>()
        fun cell(r: List<String>, i: Int?) = i?.let { r.getOrElse(it) { "" } } ?: ""
        val earlier = RepeatMatcher(emptyList())   // rows accepted from earlier FILES of this import
        for ((n, src) in sources.withIndex()) {
            if (n > 0) { earlier.nextBatch(accepted); accepted = mutableListOf() }   // a later file is matched against the earlier files too
            val c = src.columns
            val body = src.rows.drop(c.header + 1)
            val hasIO = c.moneyOut != null || c.moneyIn != null
            /** The row's signed value: minus out, plus in. */
            fun value(r: List<String>): Double? {
                if (hasIO) {
                    val o = c.moneyOut?.let { amount(cell(r, it)) }; val i = c.moneyIn?.let { amount(cell(r, it)) }
                    return if (o == null && i == null) null else abs(i ?: 0.0) - abs(o ?: 0.0)
                }
                val v = c.amount?.let { amount(cell(r, it)) } ?: return null
                val sc = c.sign ?: return v
                return when (headerName(cell(r, sc))) {
                    "s", "soll", "d", "dr", "debit", "dbit" -> -abs(v)
                    "h", "haben", "c", "cr", "credit", "crdt" -> abs(v)
                    else -> if (v < 0) v else null   // a sign we do not know: only a signed amount can still be read
                }
            }
            val signed = body.mapNotNull(::value)
            val mixed = src.signsKnown || hasIO || c.sign != null || (signed.any { it < 0 } && signed.any { it > 0 })
            for (r in body) {
                if (c.state != null && headerName(cell(r, c.state)) in skippedStates) { skipped += 1; continue }
                val merchant = Classifier.trimWs(cell(r, c.merchant))
                val d = date(cell(r, c.date)); val v = value(r)
                if (merchant.isEmpty() || d == null || v == null || v == 0.0) { bad += 1; continue }
                val income = mixed && v > 0
                // B12: key on the same 80-character name `commit` stores, or a long name never matches its stored copy
                val plain = Classifier.dupKey(d, abs(v), merchant.take(80))
                val key = (if (income) "in|" else "") + plain
                var inStore = known.known(key)
                // "Already in this import": an earlier file of this import has it. A repeat inside ONE file is always new.
                val rep = !inStore && earlier.known(key)
                val cc = c.amountCurrency ?: Classifier.trimWs(cell(r, c.currency)).uppercase()
                val cur = cc.takeIf { rCode.matches(it) && it != base }
                if (!income && !inStore && twins.contains(d, abs(v), merchant, cur ?: base)) inStore = true
                if (cur != null && !inStore) {
                    // a foreign row imported before is stored converted: by its original amount, or for income by the converted amount within 3%
                    val nk = Classifier.dupKey(d, 0.0, merchant)
                    inStore = ((if (income) "in|" else "") + nk + "|" + JSNumber.toFixed(abs(v), 2) + " " + cur) in convertedTx
                    if (!inStore && income) {
                        val fx = FX.staticToEUR; val re = fx[cur]; val rb = fx[base]
                        val want = if (re != null && rb != null && re != 0.0 && rb != 0.0) abs(v) * re / rb else abs(v)
                        inStore = convertedInc[nk]?.any { abs(it - want) <= want * 0.03 } ?: false
                    }
                }
                if (!inStore && !rep) accepted.add(key)
                val own = c.category?.let { cats[headerName(cell(r, it))] }
                if (income) {
                    val g = Credits.guess(merchant, abs(v), d, db, holder)
                    out.add(Row(out.size, d, merchant, abs(v), own ?: g.category ?: "", inStore || rep, g.kind, g.sure, included = !(inStore || rep), currency = cur, repeatInFile = rep && !inStore))
                } else {
                    out.add(Row(out.size, d, merchant, abs(v), own ?: classifier.classify(merchant), inStore || rep, included = !(inStore || rep), currency = cur, repeatInFile = rep && !inStore))
                }
            }
        }
        return Preview(out, bad, skipped)
    }

    private val categoryNamesEnDe = listOf(
        Triple("eating_out", "Eating out", "Essen gehen"), Triple("groceries", "Groceries", "Lebensmittel"), Triple("subscriptions", "Subscriptions", "Abos"), Triple("shopping", "Shopping", "Shopping"),
        Triple("travel", "Travel", "Reisen"), Triple("fitness", "Fitness", "Fitness"), Triple("gambling", "Gambling", "Glücksspiel"), Triple("gaming", "Gaming", "Gaming"), Triple("gifting", "Gifting", "Geschenke"), Triple("other", "Other", "Sonstiges"),
    )

    /** A category column's cell → one of the user's categories, by key or by name in English or German. Nothing is ever created from a file. */
    private fun categoryLookup(db: JadeDB): Map<String, String> {
        val m = hashMapOf<String, String>()
        fun add(name: String, key: String) { val n = headerName(name); if (n.isNotEmpty()) m.putIfAbsent(n, key) }
        for (k in db.categoryKeys) { add(k, k); add(k.replace("_", " "), k) }
        for ((k, en, de) in categoryNamesEnDe) if (k in Categories.builtIn) { add(en, k); add(de, k) }   // as Swift: only the standard set's web names
        add("Bargeld", "cash")
        for (c in db.customCategories) add(c.label, c.key)
        return m
    }

    /** The ticked rows. Money back as a negative row in its category, the rest as income (transfers and debts not counted; unsure ones left undecided). */
    fun commit(p: Preview, db: JadeDB, today: CalendarDay): Pair<JadeDB, Int> {
        val picked = p.rows.filter { it.included }
        val cur = db.profile?.currency
        val tx = mutableListOf<NewTransaction>(); val inc = mutableListOf<NewIncome>()
        for (r in picked) {
            val name = r.merchant.take(80); val k = r.credit
            when {
                k == null -> tx.add(NewTransaction(r.date, name, r.amount, r.category, source = "import", currency = r.currency ?: cur))
                k.isMoneyBack -> tx.add(NewTransaction(r.date, name, -r.amount, r.category.ifEmpty { "other" }, source = "import", currency = r.currency ?: cur, kind = k.name))
                else -> inc.add(NewIncome(r.date, name, r.amount, r.currency ?: cur, excluded = if (k.isExcluded) true else null, kind = if (r.creditSure) k.name else null))
            }
        }
        var next = db.inserting(tx, inc, null)
        val chosen = picked.filter { it.creditByUser }.mapNotNull { r -> r.credit?.let { Corrections.key(r.merchant) to it } }.toMap()
        if (chosen.isNotEmpty()) next = next.rememberingCredits(chosen)
        return next.afterInsert(today) to picked.size
    }
}
