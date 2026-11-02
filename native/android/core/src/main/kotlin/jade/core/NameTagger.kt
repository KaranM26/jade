package jade.core

/**
 * Finds people's names with the on-device model (Davlan's multilingual DistilBERT). Android's stand-in for Apple's name tagger; it runs on this phone and nothing here touches the network.
 * `run` is the model: 128 token ids and their mask in, one row of label scores per token out. It is passed in so this logic has no Android imports.
 * The model reads case, and people and banks do not write names in it ("UEBERWEISUNG AN MUELLER HANS", "Ich schulde sean o'brien 20"), so a mixed line is read as written and title-cased, and both answers count (scratchpad/ner_eval: lowercase names in sentences 0 to 17 of 18, clean lines changed 10 to 12 of 79); a line with no case at all only title-cased, the other reading finds nothing.
 * A statement repeats its merchants with new dates and amounts, so answers are kept per line: a 1,000-line PDF must not take minutes.
 */
class NameTagger(private val vocab: Map<String, Int>, private val run: (LongArray, LongArray) -> Array<FloatArray>) {
    private val cls = vocab.getValue("[CLS]"); private val sep = vocab.getValue("[SEP]"); private val unk = vocab.getValue("[UNK]")

    /** The ranges in `text` of words tagged as a person. */
    fun persons(text: String): List<IntRange> {
        val out = arrayListOf<IntRange>(); var at = 0
        for (line in text.split('\n')) {
            val words = WORD.findAll(line).toList()
            if (words.isNotEmpty()) {
                // dates and amounts hide the name beside them from the model, so it never sees them (statement rows: 90 to 98 of 102 name words, scratchpad/ner_eval/lines4.json)
                val kept = words.indices.filter { i -> val w = words[i].value; !w[0].isDigit() && (w[0].isLetter() || (words.getOrNull(i - 1)?.value?.get(0)?.isLetter() == true && words.getOrNull(i + 1)?.value?.get(0)?.isLetter() == true)) }
                val written = kept.map { words[it].value }
                val title = written.map { it.lowercase().replaceFirstChar { c -> c.titlecase() } }
                val letters = written.joinToString("")
                val noCase = letters == letters.uppercase() || letters == letters.lowercase()
                val hits = if (kept.isEmpty()) emptySet() else tag(title) + if (noCase) emptySet() else tag(written)
                for (i in hits) words[kept[i]].range.let { out.add(it.first + at..it.last + at) }
            }
            at += line.length + 1
        }
        return out
    }

    /** Windows of whole words, overlapping so a name on the edge of one is whole in the next. */
    private fun tag(words: List<String>): Set<Int> {
        synchronized(seen) { seen[words] }?.let { return it }
        return read(words).also { r -> synchronized(seen) { if (seen.size >= 5000) seen.clear(); seen[words] = r } }
    }
    private val seen = hashMapOf<List<String>, Set<Int>>()

    private fun read(words: List<String>): Set<Int> {
        val pieces = words.map { pieces(it).take(MAX) }; val hits = hashSetOf<Int>(); var start = 0
        while (start < words.size) {
            val ids = LongArray(WINDOW); val mask = LongArray(WINDOW); val first = arrayListOf<Pair<Int, Int>>()
            ids[0] = cls.toLong(); var n = 1; var i = start
            while (i < words.size && n + pieces[i].size <= MAX + 1) { first.add(i to n); for (p in pieces[i]) ids[n++] = p.toLong(); i++ }
            ids[n++] = sep.toLong(); for (k in 0 until n) mask[k] = 1
            val scores = run(ids, mask)
            for ((w, pos) in first) { val best = scores[pos].indices.maxByOrNull { scores[pos][it] }; if (best == B_PER || best == I_PER) hits.add(w) }
            if (i >= words.size) break
            start = maxOf(start + 1, i - OVERLAP)
        }
        return hits
    }

    /** WordPiece, longest match first; a word it cannot split is one unknown token, as in BERT. */
    private fun pieces(w: String): List<Int> {
        val out = arrayListOf<Int>(); var a = 0
        while (a < w.length) {
            var b = w.length; var hit: Int? = null
            while (b > a) { hit = vocab[(if (a > 0) "##" else "") + w.substring(a, b)]; if (hit != null) break; b-- }
            if (hit == null) return listOf(unk)
            out.add(hit); a = b
        }
        return out
    }

    companion object {
        const val WINDOW = 128
        private const val MAX = WINDOW - 2
        private const val OVERLAP = 8
        private const val B_PER = 3
        private const val I_PER = 4
        private val WORD = Regex("""\p{L}[\p{L}\p{M}]*|\p{N}+|[^\s\p{L}\p{N}]""")
    }
}
