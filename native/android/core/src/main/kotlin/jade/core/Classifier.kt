package jade.core

import java.math.BigDecimal
import java.math.RoundingMode
import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.min
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/**
 * The transaction classifier. Port of Classifier.swift, checked against classify_vectors.json (the real JS) and against every
 * corpus line and keyword as the real Swift answers it (classifier_swift.json, scratchpad/verify_android_classifier.sh). Keep this
 * in step with the Swift: the tables are generated from it (scratchpad/gen_android_classifier_tables.py).
 */
class Classifier(
    merchantRules: List<Pair<String, String>> = emptyList(),
    customCategories: List<Pair<String, List<String>>> = emptyList(),
    private val crowd: ((String) -> String?)? = null,
) {
    // Compiled once. Longest key first, stable, so a short learned key cannot shadow a more specific one.
    private val sortedRules = merchantRules.sortedByDescending { it.first.length }.map { it.second to KW(it.first) }
    private val customC = customCategories.map { it.first to it.second.map { k -> KW(k) } }

    fun classify(merchant: String): String {
        val l = merchant.lowercase()
        val hl = Hay(l)
        // 1) what the USER taught us wins over everything
        var lc = ""
        if (sortedRules.isNotEmpty() || crowd != null) {
            lc = cleanLowered(l)
            val hc = Hay(lc)
            for ((cat, kw) in sortedRules) if (hit(hc, kw) || hit(hl, kw)) return cat
        }
        // 2) the crowd answers cached in the store
        crowd?.invoke(lc)?.let { return it }
        // 3) the user's custom categories, then the keyword maps
        for ((key, kws) in customC) if (kws.any { hit(hl, it) }) return key
        // D-founder-24 (2026-12-14): the keyword maps still say `bills` for rent, energy, phone and insurance (shared
        // with the web vectors); the standard set splits that here, and only here.
        return Categories.refined(keywords(l, hl), merchant = l)
    }

    /** The built-in keyword map: steps 4 onward of `classify`, before the bills split. */
    private fun keywords(l: String, hl: Hay): String {
        // Native compares on the folded text; the web map stays on the unfolded text.
        val lf = fold(l)
        val hf = Hay(lf)
        val (lx, hx) = stripTier(lf, hf)
        val local = bestMatch(tables.localC, lx, hx, firstEntry = false)
        val head = compoundHead(lx)
        val web = bestMatch(tables.webC, l, hl, firstEntry = true, demote = local != null || head != null)
        // Transfer wording means the money moved; it was not spent at the brand named.
        if (tables.salaryC.any { hit(hf, it) }) return "other"
        if (tables.transferC.any { hit(hf, it) } && tables.billC.none { hit(hf, it) }) return "other"
        if (tables.genericC.any { hit(hf, it) } && local == null && head == null && (web?.weak ?: true)) return "other"
        if ((web?.weak ?: true) && isCashWithdrawal(l)) return "cash"
        // A WEAK web hit (keyword only mid-word) loses to any local or compound-head match.
        if (web != null && web.weak) return local?.key ?: head ?: web.key
        if (local != null && local.len > (web?.len ?: 0)) return local.key
        return web?.key ?: head ?: "other"
    }

    /** A keyword compiled once: substring for phrases and 6+ letters, else whole word. */
    internal class KW(val raw: String, whole: Boolean = false) {
        private val t = trimWs(raw)
        private val k = trimWs(t.lowercase())
        val n: Int = t.length
        val u: IntArray = k.codePoints().toArray()
        val substr: Boolean = !whole && (k.contains(' ') || k.length >= 6)
    }

    /** A text as code points plus a bitmap of its ASCII, so a keyword whose first letter is absent is skipped without a scan. */
    internal class Hay(val u: IntArray) {
        constructor(s: String) : this(s.codePoints().toArray())
        private var lo = 0L
        private var hi = 0L
        init { for (v in u) { if (v < 64) lo = lo or (1L shl v) else if (v < 128) hi = hi or (1L shl (v - 64)) } }
        fun may(v: Int) = v >= 128 || (if (v < 64) lo and (1L shl v) != 0L else hi and (1L shl (v - 64)) != 0L)
    }

    internal class Match(val key: String, val len: Int, var weak: Boolean)

    /** A keyword map flattened in order, indexed by first two code points: a text visits only keywords whose opening pair occurs in it. */
    internal class CMap(m: List<Pair<String, List<String>>>, wholeWords: Set<String>) {
        val flat = ArrayList<KW>()
        val ent = ArrayList<Int>()
        val keys = m.map { it.first }
        val pairs = HashMap<Long, ArrayList<Int>>()
        val singles = ArrayList<Int>()
        init {
            m.forEachIndexed { ei, e ->
                for (k in e.second) {
                    val w = KW(k, whole = k in wholeWords)
                    val ix = flat.size
                    flat.add(w); ent.add(ei)
                    if (w.u.size >= 2) pairs.getOrPut(pair(w.u[0], w.u[1])) { ArrayList() }.add(ix) else if (w.u.size == 1) singles.add(ix)
                }
            }
        }
    }

    internal class Tables {
        private val raw = Json.parseToJsonElement(Classifier::class.java.getResourceAsStream("/jade/classifier_tables.json")!!.bufferedReader(Charsets.UTF_8).readText()).jsonObject
        private fun t(n: String) = raw.getValue(n).jsonArray.map { e -> e.jsonArray[0].jsonPrimitive.content to (e.jsonArray[1] as JsonArray).map { it.jsonPrimitive.content } }
        val keywordMap = t("keywordMap")
        val mccMap = t("mccMap")
        private val localMap = t("localMap")
        private val modifiers = t("compoundModifiers")
        private val heads = t("compoundHeads")
        private val wholeWordF = listOf("blumen", "praxis", "spital", "hospital", "action", "markta", "apotheke", "apotheker", "avanti", "obst", "gemüse").map(::fold).toSet()
        val personalVenuesF = personalVenues.map(::fold).toSet()
        val webC = CMap(keywordMap, wholeWordF)
        val localC = CMap(localMap.map { it.first to it.second.map(::fold) }, wholeWordF)
        val salaryC = salaryWords.map { KW(fold(it), whole = true) } + salaryMarkers.map { KW(fold(it)) }
        val transferC = transferWords.map { KW(fold(it), whole = true) } + transferMarkers.map { KW(fold(it)) }
        val genericC = genericTransfer.map { KW(fold(it)) }
        val billC = billWords.map { KW(fold(it)) }
        // A head matches inflected as a word END, a modifier as a word START. All folded. First category in compoundHeads order wins.
        val headKeys = heads.map { it.first }
        val suf = HashMap<String, Int>()
        val pre = HashMap<String, Int>()
        init {
            heads.forEachIndexed { i, e ->
                for (h in e.second.map(::fold).flatMap { h -> headEndings.map { h + it } }) suf[h] = min(suf[h] ?: i, i)
                for (m in (modifiers.firstOrNull { it.first == e.first }?.second ?: emptyList()).map(::fold)) pre[m] = min(pre[m] ?: i, i)
            }
        }
        val sufLens = suf.keys.map { it.length }.toSortedSet().toList()
        val preLens = pre.keys.map { it.length }.toSortedSet().toList()
    }

    companion object {
        internal val tables: Tables by lazy { Tables() }

        private val salaryWords = listOf("lohn", "gehalt")
        private val salaryMarkers = listOf("gehaltseingang", "lohnbuchung", "lohnzahlung", "gehaltszahlung")
        // kinship words: a line naming a family member is a transfer between people
        private val transferWords = listOf("umbuchung", "übertrag", "uebertrag", "sparbuch", "sparkonto", "mama", "papa", "mutter", "vater", "schwester", "bruder", "oma", "opa",
            "anteil", "tante", "onkel", "cousin", "cousine", "tochter", "schwiegermutter", "schwiegervater")
        private val transferMarkers = listOf("urlaubskonto", "geld zurück", "geld zurueck", "rückbuchung", "rueckbuchung", "rücküberweisung",
            "überweisung an", "ueberweisung an", "kontoübertrag", "eigenes konto", "kreditkartenabrechnung", "eigenübertrag", "kaffeekasse",
            "verauslagt", "ausgelegt", "geteilt", "schulden", "rückzahlung", "zurückgezahlt")
        private val genericTransfer = listOf("dauerauftrag", "überweisung", "ueberweisung")
        private val billWords = listOf("miete", "mietzins", "betriebskosten", "hausverwaltung", "versicherung", "wohnbau", "wiener wohnen", "kontoführung", "kontofuehrung")
        private val weakIfOther = setOf("müller")   // a surname: loses to any local keyword or head
        // one person's venues in the web map that are also surnames or brands: a hit stands only when nothing else says otherwise
        private val personalVenues = setOf("otto", "meixner", "karma", "loco", "eloa", "danube", "golden harp", "long hall", "il toro", "cocore", "zattl",
            "palmenhaus", "figlmüller", "steirereck", "zum wohl", "sky garden", "mouse cafe", "leburger", "ankerbrot")
        private val modExcl = listOf("blumenau", "blumenthal", "blumenstock", "obstru")
        private val headEndings = listOf("", "s", "e", "n", "en", "er", "es")
        private val cashWords = listOf("bargeldbehebung", "bargeldauszahlung", "bargeldbezug", "barabhebung", "geldautomat", "bankomat",
            "bankomatbehebung", "behebung", "bancomat", "atm", "cash withdrawal", "atm withdrawal", "cash point", "cashpoint").map { it.split(" ") }
        private val cashVetoPrefix = listOf("gebühr", "gebuehr", "entgelt", "jahresentgelt", "einzahlung", "bareinzahlung", "bankomatkarte", "kartenzahlung", "versicherung", "bezahlung")
        private val cashVetoWord = setOf("fee", "fees", "zahlung", "kasse", "kassa")

        private fun pair(a: Int, b: Int) = (a.toLong() shl 32) or b.toLong()
        // Foundation's `.whitespaces`: Zs, tab and the byte-order mark, no newlines.
        private fun isWs(c: Char) = c == '\t' || c == '\uFEFF' || Character.getType(c) == Character.SPACE_SEPARATOR.toInt()
        internal fun trimWs(s: String) = s.trim { isWs(it) }
        private fun isWord(v: Int) = v in 97..122 || v in 48..57 || v in 0xE0..0x17F
        internal fun letter(c: Char) = Character.isLetter(c) || Character.getType(c) == Character.NON_SPACING_MARK.toInt()
        private fun number(c: Char) = when (Character.getType(c).toByte()) { Character.DECIMAL_DIGIT_NUMBER, Character.LETTER_NUMBER, Character.OTHER_NUMBER -> true; else -> false }

        internal fun hit(hay: Hay, k: KW): Boolean {
            val m = k.u.size; val h = hay.u; val n = h.size
            if (m == 0 || m > n) return false
            val f = k.u[0]
            if (!hay.may(f)) return false
            var i = 0
            while (i <= n - m) {
                if (h[i] == f) {
                    var j = 1
                    while (j < m && h[i + j] == k.u[j]) j += 1
                    if (j == m && (k.substr || ((i == 0 || !isWord(h[i - 1])) && (i + m == n || !isWord(h[i + m]))))) return true
                }
                i += 1
            }
            return false
        }

        /** Blank out words starting "tier" plus more letters or digits: vets are not health spending. */
        private fun stripTier(lf: String, hay: Hay): Pair<String, Hay> {
            val h = hay.u; val n = h.size
            fun w(v: Int) = v in 97..122 || v in 48..57
            val out = ArrayList<Int>(n); var i = 0; var changed = false
            while (i < n) {
                if (i + 4 < n && h[i] == 't'.code && h[i + 1] == 'i'.code && h[i + 2] == 'e'.code && h[i + 3] == 'r'.code && w(h[i + 4]) && (i == 0 || !w(h[i - 1]))) {
                    var j = i + 5
                    while (j < n && w(h[j])) j += 1
                    out.add(' '.code); i = j; changed = true
                } else { out.add(h[i]); i += 1 }
            }
            if (!changed) return lf to hay
            val arr = out.toIntArray()
            return String(arr, 0, arr.size) to Hay(arr)
        }

        /** Lowercase, ä/ö/ü/ß to ae/oe/ue/ss, any other diacritic stripped. */
        internal fun fold(s: String): String {
            if (s.all { it.code < 128 }) return s.lowercase()
            var t = Normalizer.normalize(s, Normalizer.Form.NFC).lowercase()
            for ((a, b) in listOf("ä" to "ae", "ö" to "oe", "ü" to "ue", "ß" to "ss")) t = t.replace(a, b)
            return Normalizer.normalize(t, Normalizer.Form.NFD).filter { Character.getType(it) != Character.NON_SPACING_MARK.toInt() }
        }

        private fun bestMatch(map: CMap, l: String, h: Hay, firstEntry: Boolean, demote: Boolean = false): Match? {
            val cand = ArrayList(map.singles)
            val u = h.u
            for (i in 0 until u.size - 1) map.pairs[pair(u[i], u[i + 1])]?.let { cand.addAll(it) }
            cand.sort()
            var best: Match? = null
            var cur = -1; var strong = false; var last = -1
            for (ci in cand) {
                if (ci == last) continue
                last = ci
                val e = map.ent[ci]
                if (e != cur) {
                    if (firstEntry && best != null) break
                    cur = e; strong = false
                }
                val k = map.flat[ci]
                if (!hit(h, k)) continue
                if (!isWeak(l, k.raw) && !(demote && k.raw in weakIfOther) && k.raw !in personalVenues && k.raw !in tables.personalVenuesF) strong = true
                if (k.n > (best?.len ?: 0)) best = Match(map.keys[e], k.n, false)
            }
            if (firstEntry && best != null) best.weak = !strong
            return best
        }

        /** Weak: a phrase or long keyword that only occurs inside a word, never starting at a word start. */
        private fun isWeak(l: String, keyword: String): Boolean {
            val kw = trimWs(keyword.lowercase())
            if (kw.isEmpty() || (!kw.contains(' ') && kw.length < 6)) return false
            var from = 0
            while (true) {
                val r = l.indexOf(kw, from)
                if (r < 0) return true
                if (r == 0) return false
                val p = l[r - 1]
                if (!(letter(p) || number(p))) return false
                from = r + 1
            }
        }

        internal fun words(s: String, keep: (Char) -> Boolean): List<String> {
            val out = ArrayList<String>(); val b = StringBuilder()
            for (c in s) { if (keep(c)) b.append(c) else if (b.isNotEmpty()) { out.add(b.toString()); b.clear() } }
            if (b.isNotEmpty()) out.add(b.toString())
            return out
        }

        /** German names a business by its kind at the END of one compound word (Kinderarzt, Straßenbahn). */
        private fun compoundHead(l: String): String? {
            val t = tables
            var best = Int.MAX_VALUE
            for (x in words(l, ::letter).filter { !it.startsWith("tier") }) {
                val c = x.length
                for (n in t.sufLens) if (c >= n) t.suf[x.takeLast(n)]?.let { if (it < best) best = it }
                if (modExcl.any { x.startsWith(it) }) continue
                for (n in t.preLens) if (c > n) t.pre[x.take(n)]?.let { if (it < best) best = it }
            }
            return if (best == Int.MAX_VALUE) null else t.headKeys[best]
        }

        /** Whole WORDS only ("Fehlerbehebung" is no withdrawal), vetoed by fee, deposit and card words. */
        internal fun isCashWithdrawal(lowercased: String): Boolean {
            val w = words(lowercased) { letter(it) || number(it) }
            if (w.any { t -> t in cashVetoWord || cashVetoPrefix.any { t.startsWith(it) } }) return false
            return cashWords.any { p -> w.size >= p.size && (0..(w.size - p.size)).any { w.subList(it, it + p.size) == p } }
        }

        /** `cleanMerchant`: digits, punctuation and runs of spaces collapse; letters (a-z, U+00C0...U+017F) and & stay. */
        fun cleanMerchant(s: String) = cleanLowered(s.lowercase())

        private fun cleanLowered(t: String): String {
            val out = StringBuilder(); var gap = false
            var i = 0
            while (i < t.length) {
                val v = t.codePointAt(i); i += Character.charCount(v)
                if (v in 97..122 || v in 0xC0..0x17F || v == 38) {
                    if (gap && out.isNotEmpty()) out.append(' ')
                    gap = false; out.appendCodePoint(v)
                } else gap = true
            }
            return out.toString()
        }

        /** `kwMatch`. `text` is already lowercased by the caller. */
        fun keywordMatch(text: String, keyword: String) = hit(Hay(text), KW(keyword))

        fun mccCategory(mcc: String?): String? {
            if (mcc == null) return null
            val padded = mcc.padStart(4, '0')
            return tables.mccMap.firstOrNull { padded in it.second }?.first
        }

        /** `txDupKey`. printf's %.2f on the exact binary value: Java's formatter rounds 1.005 up where C and Swift print 1.00. */
        fun dupKey(date: String, amount: Double, merchant: String): String {
            val a = if (amount.isNaN()) 0.0 else abs(amount)
            val norm = trimWs(merchant).lowercase().replace(Regex("\\s+"), " ")
            return "$date|${BigDecimal(a).setScale(2, RoundingMode.HALF_EVEN).toPlainString()}|$norm"
        }

        fun of(db: JadeDB): Classifier {
            val rules = (db.profile?.merchantRules ?: emptyMap()).toSortedMap().map { it.key to it.value }
            val customs = db.customCategories.mapNotNull { c -> c.keywords?.takeIf { it.isNotEmpty() }?.let { c.key to it } }
            val known = db.crowdEntries.keys.mapNotNull { k -> db.crowdCategory(k)?.let { k to it } }.toMap()
            return Classifier(rules, customs, if (known.isEmpty()) null else { k -> known[k] })
        }
    }
}

/**
 * One-for-one repeat matching (B14, Karan 2026-12-14). Two identical rows (same day, amount and name) are two real
 * payments, so a repeat is never dropped because it repeats. A row is "already known" only while an existing copy is
 * left to cover it. Keyed by `Classifier.dupKey`. Port of RepeatMatcher in Classifier.swift.
 */
class RepeatMatcher(keys: List<String>) {
    private val covered = HashMap<String, Int>().also { m -> for (k in keys) m[k] = (m[k] ?: 0) + 1 }
    private var used = HashMap<String, Int>()
    /** True (and uses up one copy) when an existing copy still covers `key`. */
    fun known(key: String): Boolean {
        if ((used[key] ?: 0) >= (covered[key] ?: 0)) return false
        used[key] = (used[key] ?: 0) + 1; return true
    }
    /** Starts a new batch (the next file of the same import): `accepted` keys are now covered too and the used copies are free again. */
    fun nextBatch(adding: List<String>) {
        for (k in adding) covered[k] = (covered[k] ?: 0) + 1
        used = HashMap()
    }
}
