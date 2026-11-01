package jade.core

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipInputStream
import javax.xml.parsers.SAXParserFactory
import kotlin.math.floor
import org.xml.sax.Attributes
import org.xml.sax.helpers.DefaultHandler

/**
 * The first sheet of an .xlsx as rows of strings, what SheetJS gives the web. An .xlsx is a zip of XML. Port of XLSX.swift.
 * shortcut, as there: number formats are honoured for DATES only; other numbers come through raw, which `amount` reads the same.
 */
object XLSX {
    class NotXlsx(m: String = "not an xlsx") : Exception(m)
    private const val MAX_PART = 64 * 1024 * 1024   // a zip bomb in a "statement" must not take the app down

    private fun unzip(data: ByteArray): Map<String, ByteArray> {
        val out = hashMapOf<String, ByteArray>()
        ZipInputStream(ByteArrayInputStream(data)).use { z ->
            while (true) {
                val e = z.nextEntry ?: break
                val b = ByteArrayOutputStream(); val buf = ByteArray(16 * 1024); var total = 0
                while (true) {
                    val n = z.read(buf); if (n < 0) break
                    total += n; if (total > MAX_PART) throw NotXlsx("a part is too large")
                    b.write(buf, 0, n)
                }
                out[e.name] = b.toByteArray()
            }
        }
        return out
    }

    private fun parse(xml: ByteArray, h: DefaultHandler) {
        val f = SAXParserFactory.newInstance()
        // a statement is untrusted data: no DTDs, so no entity expansion
        try { f.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true) } catch (_: Exception) {}
        f.newSAXParser().parse(ByteArrayInputStream(xml), h)
    }

    private fun scan(xml: ByteArray, tag: String, inside: String? = null): List<Map<String, String>> {
        val found = mutableListOf<Map<String, String>>(); var inParent = inside == null
        parse(xml, object : DefaultHandler() {
            override fun startElement(u: String?, l: String?, q: String, a: Attributes) {
                if (q == inside) inParent = true else if (q == tag && inParent) found.add((0 until a.length).associate { a.getQName(it) to a.getValue(it) })
            }
            override fun endElement(u: String?, l: String?, q: String) { if (q == inside) inParent = false }
        })
        return found
    }

    private val rQuoted = Regex("\"[^\"]*\"|\\[[^\\]]*\\]")

    /** Indexes into `cellXfs` whose number format is a date: built-in ids 14-22 and 45-47, or a custom format with day or year codes outside quotes. */
    private fun dateStyles(xml: ByteArray): Set<Int> {
        val custom = hashMapOf<Int, String>()
        for (f in scan(xml, "numFmt")) { val id = f["numFmtId"]?.toIntOrNull(); val code = f["formatCode"]; if (id != null && code != null) custom[id] = code }
        fun isDate(id: Int): Boolean {
            if (id in 14..22 || id in 45..47) return true
            val bare = rQuoted.replace(custom[id] ?: return false, "").lowercase()
            return bare.contains('d') || bare.contains('y')
        }
        return scan(xml, "xf", inside = "cellXfs").withIndex().filter { isDate(it.value["numFmtId"]?.toIntOrNull() ?: 0) }.map { it.index }.toSet()
    }

    /** Excel's day 0 is 1899-12-30: the 1900 leap-year bug is baked into that choice. */
    private fun dateOf(serial: Double) = CalendarDay.ofSerial(CalendarDay(1899, 12, 30).serial + floor(serial).toInt()).iso

    private fun shared(xml: ByteArray): List<String> {
        val out = mutableListOf<String>(); val cur = StringBuilder(); var inT = false
        parse(xml, object : DefaultHandler() {
            override fun startElement(u: String?, l: String?, q: String, a: Attributes) { if (q == "si") cur.clear() else if (q == "t") inT = true }
            override fun characters(c: CharArray, s: Int, n: Int) { if (inT) cur.append(c, s, n) }
            override fun endElement(u: String?, l: String?, q: String) { if (q == "t") inT = false else if (q == "si") out.add(cur.toString()) }
        })
        return out
    }

    /** "AB12" → 27 (zero-based), so a skipped cell leaves a gap, not a shift. */
    private fun column(ref: String) = ref.takeWhile { it.isLetter() }.uppercase().fold(0) { a, c -> a * 26 + (c.code - 64) } - 1

    fun rows(data: ByteArray): List<List<String>> {
        val zip = try { unzip(data) } catch (x: NotXlsx) { throw x } catch (x: Exception) { throw NotXlsx() }
        if (zip.isEmpty()) throw NotXlsx()
        // the first sheet in WORKBOOK order, via its relationship
        var path = "xl/worksheets/sheet1.xml"
        val wb = zip["xl/workbook.xml"]; val rels = zip["xl/_rels/workbook.xml.rels"]
        if (wb != null && rels != null) {
            val rid = scan(wb, "sheet").firstOrNull()?.get("r:id")
            scan(rels, "Relationship").firstOrNull { it["Id"] == rid }?.get("Target")?.let { path = if (it.startsWith("/")) it.drop(1) else "xl/$it" }
        }
        val sheet = zip[path] ?: throw NotXlsx()
        val strings = zip["xl/sharedStrings.xml"]?.let(::shared) ?: emptyList()
        val dates = zip["xl/styles.xml"]?.let(::dateStyles) ?: emptySet()
        val rows = mutableListOf<List<String>>(); var row = mutableListOf<String>()
        var col = 0; var type = ""; var style = 0; val text = StringBuilder(); var inV = false
        parse(sheet, object : DefaultHandler() {
            override fun startElement(u: String?, l: String?, q: String, a: Attributes) {
                when (q) {
                    "row" -> row = mutableListOf()
                    "c" -> { col = a.getValue("r")?.let(::column) ?: row.size; type = a.getValue("t") ?: "n"; style = a.getValue("s")?.toIntOrNull() ?: 0; text.clear() }
                    "v", "t" -> inV = true
                }
            }
            override fun characters(c: CharArray, s: Int, n: Int) { if (inV) text.append(c, s, n) }
            override fun endElement(u: String?, l: String?, q: String) {
                when (q) {
                    "v", "t" -> inV = false
                    "c" -> {
                        var v = text.toString()
                        val i = v.toIntOrNull()
                        if (type == "s" && i != null && i < strings.size) v = strings[i]
                        else if (type == "n" && style in dates) v.toDoubleOrNull()?.let { v = dateOf(it) }
                        else if (type == "b") v = if (v == "1") "TRUE" else "FALSE"
                        while (row.size < col) row.add("")
                        if (col < row.size) row[col] = v else row.add(v)
                    }
                    "row" -> rows.add(row)
                }
            }
        })
        return rows.filter { r -> r.any { Classifier.trimWs(it).isNotEmpty() } }
    }
}
