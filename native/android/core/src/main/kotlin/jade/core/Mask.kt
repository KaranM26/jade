package jade.core

import java.text.Normalizer
import java.util.regex.Pattern
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * Names never reach a model (Flow 05). Every AI call passes through one Mask made for THAT request: each person becomes `[You]` or `[Person n]`, identifiers become
 * `[IBAN]` `[CARD]` `[EMAIL]` `[PHONE]` `[ADDRESS]`, and the reply is mapped back before anything is shown or executed. The map lives here, in memory, for one request. Port of Pseudonymise.swift.
 *
 * iOS runs Apple's on-device name tagger here; `tagger` is Android's, the downloaded model (NameTagger). Without it a name in none of the user's data and not on the built-in list passes, so anything sending free text must require one: AskApi does. MaskDifferentialTest counts the gap.
 */
class Mask(db: JadeDB?, extra: List<String> = emptyList(), senders: List<String> = emptyList(), tagger: ((String) -> List<IntRange>)? = null) {
    private class Entity(val canonical: String, val isYou: Boolean, var number: Int = 0)
    private val entities = arrayListOf<Entity>(); private val byAlias = hashMapOf<String, Int>(); private val explicit = hashSetOf<String>()
    private var regex: Pattern? = null; private var protect: Pattern? = null
    private var next = 0; private val byNumber = hashMapOf<Int, Int>()

    init {
        val k = hashSetOf<String>(); val multi = hashSetOf<String>()
        fun protect(key: String) {
            val f = fold(key); if (f.isEmpty()) return
            k.add(f)
            val w = ws(key.lowercase())
            if (w.size >= 2) multi.add(w.joinToString(" "))
        }
        for ((key, words) in Classifier.tables.keywordMap) { protect(key); words.forEach(::protect) }
        for (key in Categories.builtIn + Categories.FIXED_COSTS) { protect(key); protect(CategoryLabels.label(key)) }
        val txKeys = hashSetOf<String>()
        val transferLead = listOf("uberweisung", "überweisung", "zahlung", "sepa", "dauerauftrag", "transfer", "payment", "rent", "miete", "gutschrift", "lastschrift")
        if (db != null) {
            for (c in db.customCategories) { protect(c.key); protect(c.label) }
            db.profile?.merchantRules?.keys?.forEach(::protect)
            db.crowdEntries.keys.forEach(::protect)
            for (t in db.transactions) {
                if (t.debtLinked != null || t.kind in listOf("repaid", "debt", "transfer")) continue
                val key = Corrections.key(t.merchant)
                if (transferLead.any { key.startsWith("$it ") || key == it }) continue   // a payment TO someone
                txKeys.add(key); protect(key)
            }
        }
        val known: Set<String> = k
        val free = extra.toMutableList(); val you = arrayListOf<String>(); val others = arrayListOf<Pair<String, Boolean>>()
        if (db != null) {
            db.holderName?.let { you.add(it) }
            for (d in db.debts) { others.add(d.label to nameShaped(d.label)); for (key in d.linkedKeys.orEmpty()) others.add(key to nameShaped(key)) }
            for (e in db.incomes) { val l = e.label ?: continue
                if (e.kind == "debt") others.add(l to nameShaped(l)) else if (e.kind == "transfer" && nameShaped(l)) others.add(l to true) }
            for (t in db.transactions) if (t.kind == "repaid") others.add(t.merchant to nameShaped(t.merchant))
            db.profile?.let { free += Budget.of(it).fixedExpenses.map { f -> f.label } }
        }
        for (s in senders) if (!isCompanyOrBrand(s)) others.add(s to nameShaped(s))
        free += senders

        fun add(spelling: String, e: Int, full: Boolean = false) {
            val s = norm(spelling); val f = fold(s)
            if (chars(f) < 2 || f.any { it.isDigit() } || f in known || s.lowercase() in byAlias) return
            byAlias[s.lowercase()] = e
            if (full) explicit.add(s.lowercase())
        }
        fun entity(canonical: String, isYou: Boolean): Int? {
            val c = norm(canonical)
            if (chars(fold(c)) < 2 || fold(c) in known) return null
            byAlias[c.lowercase()]?.let { return it }
            entities.add(Entity(c, isYou)); return entities.size - 1
        }
        if (you.isNotEmpty()) entities.add(Entity(you[0], true))
        for (n in you) {
            val parts = n.split(Regex("[\\s,]+")).filter { it.isNotEmpty() }
            add(n, 0, true)
            if (parts.size > 1) add(parts.reversed().joinToString(" "), 0, true)
            for (p in parts) if (chars(p) >= 3) add(p, 0)
        }
        for ((label, tokens) in others) {
            val i = entity(label, false) ?: continue
            add(label, i, true)
            if (tokens) for (p in ws(label)) if (chars(p) >= 3) add(p, i)
        }
        val fromStore = explicit.toSet()   // names the user's own data gave us (detected spans are added after this)
        // detected names: longest spans first, so "Hans Müller" claims "Hans" before a lone "Hans" does
        val seen = hashSetOf<String>()
        val freeText = free.joinToString("\n")
        val spans = detect(freeText, known, tagger?.invoke(freeText).orEmpty()) { it.lowercase() in byAlias }.filter { seen.add(it.lowercase()) }.sortedByDescending { it.split(" ").count { p -> p.isNotEmpty() } }
        for (hit in spans) {
            if (hit.lowercase() in byAlias) continue
            val i = entity(hit, false) ?: continue
            add(hit, i, true)
            if (nameShaped(hit.replace("-", " "))) for (p in hit.split(Regex("[\\s-]+")).filter { it.isNotEmpty() }) if (chars(p) >= 3) add(p, i)
        }
        val keys = byAlias.keys.sortedWith(compareBy<String> { -chars(it) }.thenBy { it })
        if (keys.isNotEmpty()) {
            fun alt(xs: List<String>) = xs.joinToString("|") { x -> ws(x).joinToString("\\s+") { StatementImport.rxEsc(it) } }
            regex = StatementImport.rx("(?<![\\p{L}\\p{N}_])(?:" + alt(keys) + ")(?![\\p{L}\\p{N}_])", ci = true)
            // protected phrases that share a word with a person: "hans im glück", "eva maria kiosk"
            val aliasWords = keys.flatMap { ws(it) }.toSet()
            val fulls = fromStore.filter { ' ' in it }
            val prot = multi.filter { key ->
                if (ws(key).none { it in aliasWords }) return@filter false
                !(key in txKeys && fulls.any { key == it || key.contains(" $it ") || key.startsWith("$it ") || key.endsWith(" $it") })   // a row that names a person
            }.sortedByDescending { chars(it) }
            if (prot.isNotEmpty()) protect = StatementImport.rx("(?<![\\p{L}\\p{N}_])(?:" + alt(prot) + ")(?![\\p{L}\\p{N}_])", ci = true)
        }
        for (s in extra) mask(s)   // numbers follow the order the model reads the text
    }

    /** What may leave the phone: identifiers gone, every known person a placeholder. */
    @Synchronized fun mask(s: String): String {
        val t = scrub(s)
        val re = regex ?: return t
        fun spans(p: Pattern?): List<IntRange> { p ?: return emptyList(); val m = p.matcher(t); return buildList { while (m.find()) add(m.start() until m.end()) } }
        fun meets(a: IntRange, b: IntRange) = a.first <= b.last && b.first <= a.last
        val brackets = if ('[' in t) spans(bracketRe) else emptyList()
        val prot = spans(protect)
        val out = StringBuilder(); var last = 0
        val m = re.matcher(t)
        while (m.find()) {
            out.append(t, last, m.start()); last = m.end()
            val raw = m.group(); val spelling = norm(raw).lowercase(); val r = m.start() until m.end()
            val e = byAlias[spelling]
            val shielded = e == null || brackets.any { meets(it, r) } ||
                if (spelling in explicit) prot.any { it.first == r.first && it.last > r.last }   // a phrase that STARTS here and goes on
                else prot.any { meets(it, r) }                                                    // a word inside a known phrase
            if (shielded) { out.append(raw); continue }
            val en = entities[e!!]
            if (en.isYou) out.append("[You]") else {
                if (en.number == 0) { next++; en.number = next; byNumber[next] = e }
                out.append("[Person ${en.number}]")
            }
        }
        return out.append(t, last, t.length).toString()
    }

    /** Placeholder to the name as the phone stores it (JSON-escaped inside a fenced json block, so an action naming `Anna "Annie" Huber` still parses). An unknown placeholder is left as written. */
    @Synchronized fun unmask(s: String): String {
        if ('[' !in s) return s
        val fences = if ("```" in s) fenceRe.matcher(s).let { m -> buildList { while (m.find()) add(m.start() until m.end()) } } else emptyList()
        val out = StringBuilder(); var last = 0
        val m = placeholderRe.matcher(s)
        while (m.find()) {
            val name = if (m.group(1) != null) entities.firstOrNull { it.isYou }?.canonical
                else m.group(2).toIntOrNull()?.let { byNumber[it] }?.let { entities[it].canonical }
            var n = name ?: continue
            if (fences.any { m.start() in it }) n = JsonPrimitive(n).toString().let { it.substring(1, it.length - 1) }
            out.append(s, last, m.start()).append(n); last = m.end()
        }
        return out.append(s, last, s.length).toString()
    }

    /** Only string values change; keys and numbers never. */
    fun mask(v: JsonElement): JsonElement = walk(v, ::mask)
    fun unmask(v: JsonElement): JsonElement = walk(v, ::unmask)
    private fun walk(v: JsonElement, f: (String) -> String): JsonElement = when (v) {
        is JsonPrimitive -> if (v.isString) JsonPrimitive(f(v.content)) else v
        is JsonObject -> JsonObject(v.mapValues { walk(it.value, f) })
        is JsonArray -> JsonArray(v.map { walk(it, f) })
    }

    /** A reply body with every string mapped back; anything that is not JSON, or has no placeholder, is untouched. */
    fun unmaskBody(data: String): String {
        val l = data.lowercase()
        if ("[you]" !in l && "[person" !in l) return data
        return try { unmask(Json.parseToJsonElement(data)).toString() } catch (_: Exception) { data }
    }

    companion object {
        private fun chars(s: String) = s.codePointCount(0, s.length)
        private fun ws(s: String) = s.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
        private val marks = Regex("\\p{Mn}+")
        internal fun fold(s: String) = marks.replace(Normalizer.normalize(s, Normalizer.Form.NFD), "").let { Normalizer.normalize(it, Normalizer.Form.NFC) }.lowercase().trim()
        internal fun norm(s: String) = ws(s).joinToString(" ")

        /** Words that are never a person's name in a statement, a receipt or a bank line (folded). */
        private val generic = "miete zahlung uberweisung gehalt lohn rechnung konto karte kassier kassa bon summe iban bic lastschrift gutschrift dauerauftrag einzahlung behebung filiale bank sparkasse versicherung finanzamt rent payment transfer salary invoice account card total cash refund fee gebuhr entgelt kunde kundin bonus danke vielen herr frau mr mrs ms dr firma verwendungszweck ref nr datum uhrzeit mwst ust steuer tax euro eur sepa debit credit atm pos visa mastercard maestro zinsen erstattung pension beihilfe familienbeihilfe an von bei fur und der die das the and for from to pay paid owe owed did what how much with kontoinhaber ruckzahlung rate kredit darlehen strom gas internet handy telefon versand bestellung abo spende dankt markt".split(" ").toSet()
        private val brands = "paypal klarna revolut n26 wise stripe amazon apple google visa mastercard maestro bunq satispay twint sumup zettle shopify ebay airbnb booking uber bolt netflix spotify samsung microsoft lieferando wolt tesla".split(" ").toSet()
        private val companyMarkers = "gmbh ag kg og eu se ltd inc llc gbr ev mbh bank versicherung finanzamt magistrat republik stadt gemeinde co sparkasse gesmbh plc sa bv nv".split(" ").toSet()
        private val firstNames = "Aditya Adrian Agnes Ahmed Aisha Alexander Alexej Alfred Ali Alois Amanda Amit Ana Ananya Anastasia Andre Andrea Andreas Andrew Angela Angelika Anil Anita Anja Anna Anne Annemarie Annika Anthony Anton Antonia Antonio Arjun Armin Arno Arthur Astrid August Axel Ayse Barbara Beate Benedikt Benjamin Bernd Bernhard Bettina Birgit Brigitte Bruno Camille Carina Carla Carlos Carmen Caroline Charles Charlotte Chiara Chloe Christa Christian Christiane Christina Christine Christoph Christopher Claire Claudia Claus Clemens Cornelia Daniel Daniela David Deepak Denise Dennis Diana Dieter Dmitri Dominik Doris Dorothea Dragan Edith Eduard Elena Elias Elisabeth Elizabeth Elke Ella Emil Emilia Emily Emma Emre Erich Erik Erika Eszter Eva Evelyn Fabian Fatima Felix Ferdinand Florian Francesca Francesco Francois Franz Franziska Friedrich Fritz Gabor Gabriel Gabriele Georg Gerald Gerd Gerda Gerhard Gernot Gertrud Giovanni Gisela Giulia Giuseppe Goran Gottfried Gregor Gunther Gustav Hanna Hannah Hannes Hans Harald Hasan Heidi Heike Heinrich Heinz Helene Helga Helmut Henning Henrike Herbert Hermann Hildegard Horst Hubert Hugo Hussein Ibrahim Ilse Ines Ingo Ingrid Irene Iris Isabel Isabella Istvan Ivan Ivana Jakob Jakub James Jan Jana Jannik Jasmin Jasmina Javier Jean Jennifer Jens Jessica Joachim Jochen Johann Johanna Johannes John Jonas Jose Josef Joseph Joshua Juan Judith Julia Julian Juliane Jurgen Jutta Jürgen Karin Karina Karl Katarina Katharina Katherine Kathrin Katja Katrin Kerstin Kevin Klara Klaus Konrad Kornelia Kristina Kurt Larissa Lars Laszlo Laura Lauren Lea Lena Leo Leon Leonie Leopold Lisa Lorenz Lothar Lotte Louisa Luca Lucas Lucia Ludwig Luisa Luka Lukas Lydia Magdalena Manfred Manuel Manuela Marc Marcel Marco Marcus Margarete Margit Margot Maria Marianne Marie Marina Marko Markus Marlene Marlies Martin Martina Mathias Mathilde Matthew Matthias Max Maximilian Megan Mehmet Melanie Michael Michaela Michel Miguel Mike Milan Miriam Mirko Mohammed Monika Moritz Muhammad Mustafa Nadine Natalie Natasha Nathalie Neha Nico Nicolas Nicole Niklas Nikola Nikolaus Nina Noah Nora Norbert Olaf Oleksandr Olena Olga Oliver Olivia Omar Oskar Otto Pablo Pamela Pascal Patricia Patrick Paul Paula Petar Peter Petra Philipp Pia Pierre Pooja Priya Rachel Rahul Rainer Raj Ralf Ramesh Ramona Raphael Ravi Rebecca Regina Reinhard Reinhold Renate Richard Rita Robert Rohit Roland Rolf Roman Romy Rudi Rudolf Ruth Sabine Sabrina Samantha Sandra Sanjay Sara Sarah Sebastian Sergej Siegfried Silke Silvia Simon Simone Sofia Sonja Sophia Sophie Stefan Stefanie Stephan Stephanie Sunita Suresh Susanne Sven Sylvia Tamara Tanja Tatjana Teresa Theodor Theresa Thomas Tim Tina Tobias Tom Tomas Udo Uli Ulrich Ulrike Ursula Ute Uwe Valentin Valentina Vanessa Vera Veronika Vikram Viktor Viktoria Vincent Walter Waltraud Werner Wilhelm Willi William Wolfgang Xaver Yusuf Yvonne Zoe Zoltan Zoran Zuzana".split(" ").map(::fold).toSet()
        private val wordSplit = Regex("[^\\p{L}\\p{N}&]+")
        private fun words(s: String) = s.split(wordSplit).filter { it.isNotEmpty() }.map(::fold)
        internal fun isCompanyOrBrand(s: String): Boolean { val w = words(s); return w.any { it in companyMarkers || it in brands } || (w.isNotEmpty() && w.all { it in generic }) }

        /** Two or three alphabetic words: a person's name rather than a shop or a note. */
        internal fun nameShaped(s: String): Boolean {
            val w = ws(s)
            return w.size in 2..3 && w.all { p -> chars(p) >= 2 && p.all { it.isLetter() || it.isSurrogate() || it == '-' || it == '\'' || it == '.' } }
        }

        private val wordRe = StatementImport.rx("\\p{L}[\\p{L}'’]*")

        /** The first-name list, plus what the tagger found (a known merchant word never counts, whatever the tagger says). Adjacent name words join only across one space or hyphen; a lone name absorbs one following capitalised word that is not a known merchant or a banking word. */
        internal fun detect(text: String, known: Set<String>, tagged: List<IntRange> = emptyList(), have: (String) -> Boolean): List<String> {
            class Tok(val a: Int, val b: Int, val s: String)
            val toks = wordRe.matcher(text).let { m -> buildList { while (m.find()) add(Tok(m.start(), m.end(), m.group())) } }
            if (toks.isEmpty()) return emptyList()
            fun cap(s: String) = s[0].isUpperCase()
            val isName = toks.map { t -> val f = fold(t.s); chars(t.s) >= 2 && f !in generic && ((cap(t.s) && f in firstNames) || (f !in known && tagged.any { it.first < t.b && t.a <= it.last })) }
            fun gap(a: Int, b: Int) = text.substring(toks[a].b, toks[b].a)
            val out = arrayListOf<String>(); var i = 0
            while (i < toks.size) {
                if (!isName[i] || have(toks[i].s)) { i++; continue }
                var j = i
                while (j + 1 < toks.size && isName[j + 1] && !have(toks[j + 1].s) && gap(j, j + 1) in listOf(" ", "-")) j++
                if (j == i && i + 1 < toks.size && gap(i, i + 1) == " ") { val n = toks[i + 1].s
                    if (cap(n) && chars(n) >= 3 && '\'' !in n && n != n.uppercase() && fold(n) !in known && fold(n) !in generic && !isCompanyOrBrand(n) && !have(n)) j = i + 1 }
                val span = text.substring(toks[i].a, toks[j].b)
                if (fold(span) !in known) out.add(span)
                i = j + 1
            }
            return out
        }
        fun listedNames(text: String) = detect(text, emptySet()) { false }

        private val rMaskedCard = StatementImport.rx("(?:[*•]{2,}[ -]?){1,3}\\d{4}(?!\\d)")
        private val rAddressDe = StatementImport.rx("\\b[\\p{L}][\\p{L}.\\-]*(?:straße|strasse|str\\.|gasse|weg|platz|allee|ufer)\\s*\\d{1,4}[a-z]?(?:[/-]\\d{1,4})?(?![\\p{L}\\p{N}])", ci = true)
        private val rAddressEn = StatementImport.rx("\\b\\d{1,5}[a-z]?\\s+(?:\\p{L}+\\s+){1,3}(?:street|st|road|rd|avenue|ave|lane|ln|drive|dr|boulevard|blvd)\\b\\.?", ci = true)
        internal fun scrub(text: String): String {
            val S = StatementImport
            var s = S.replace(text, S.rEmail) { "[EMAIL]" }
            s = S.replace(s, S.rIban) { "[IBAN]" }
            s = S.replace(s, S.rCard) { m -> if (m[0].any { it.isDigit() }) "[CARD]" else null }
            s = S.replace(s, rMaskedCard) { "[CARD]" }
            s = S.replace(s, S.rPhone) { m -> m[1] + "[PHONE]" }
            s = S.replace(s, rAddressDe) { "[ADDRESS]" }
            s = S.replace(s, rAddressEn) { "[ADDRESS]" }
            return s
        }
        private val bracketRe = StatementImport.rx("\\[[^\\]\\n]{1,40}\\]")
        private val fenceRe = StatementImport.rx("```json[\\s\\S]*?```")
        private val placeholderRe = StatementImport.rx("\\[(?:(You)|Person (\\d+))\\]", ci = true)
    }
}
