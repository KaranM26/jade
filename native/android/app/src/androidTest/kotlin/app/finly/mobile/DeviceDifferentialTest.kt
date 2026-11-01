package app.finly.mobile

import android.util.Log
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.Classifier
import jade.core.Corrections
import jade.core.JSNumber
import jade.core.StatementImport
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith

// The Mac's JVM and Android differ in regex engine, Unicode tables and case folding, so a Mac pass proves little here. This compares
// redaction, parsing and the classifier against the REAL Swift's answers on the Android runtime itself.
@RunWith(AndroidJUnit4::class)
class DeviceDifferentialTest {
    private val assets get() = InstrumentationRegistry.getInstrumentation().context.assets
    private fun read(n: String): String? = try { assets.open(n).bufferedReader(Charsets.UTF_8).readText() } catch (_: Exception) { null }

    @Test fun redactionAndParsingAnswerAsSwiftDoes() {
        val t = read("import.json"); assumeTrue("run scratchpad/verify_android_classifier.sh", t != null)
        val o = JSONObject(t!!); val bad = mutableListOf<String>()
        val ds = o.getJSONArray("dates"); val wd = o.getJSONArray("wantDates")
        for (i in 0 until ds.length()) { val g = StatementImport.date(ds.getString(i)) ?: "-"; if (g != wd.getString(i)) bad.add("date [${ds.getString(i)}] swift=${wd.getString(i)} android=$g") }
        val am = o.getJSONArray("amounts"); val wa = o.getJSONArray("wantAmounts")
        for (i in 0 until am.length()) { val g = StatementImport.amount(am.getString(i))?.let { JSNumber.toFixed(it, 6) } ?: "-"; if (g != wa.getString(i)) bad.add("amount [${am.getString(i)}] swift=${wa.getString(i)} android=$g") }
        val rd = o.getJSONArray("redact"); val wr = o.getJSONArray("wantRedact")
        for (i in 0 until rd.length()) {
            val r = rd.getJSONObject(i); val g = StatementImport.redact(r.getString("t"), r.getString("h")).text
            if (g != wr.getString(i)) bad.add("redact [${r.getString("t")}]\n  swift=${wr.getString(i)}\n android=$g")
        }
        val cs = o.getJSONArray("csv"); val wc = o.getJSONArray("wantCsv")
        fun norm(a: JSONArray) = a.toString()
        for (i in 0 until cs.length()) {
            val g = JSONArray(StatementImport.csv(cs.getString(i)).map { JSONArray(it) })
            if (norm(g) != norm(wc.getJSONArray(i))) bad.add("csv#$i swift=${wc.getJSONArray(i).toString().take(200)} android=${g.toString().take(200)}")
        }
        Log.i("JadeDiff", "import on device: ${rd.length()} redactions, ${cs.length()} files, ${bad.size} differences")
        assertEquals("${bad.size} differences:\n" + bad.take(25).joinToString("\n") { it.take(400) }, 0, bad.size)
    }

    @Test fun theClassifierAnswersAsSwiftDoes() {
        val t = read("classifier.json"); assumeTrue("run scratchpad/verify_android_classifier.sh", t != null)
        val a = JSONArray(t!!); val c = Classifier(); val bad = mutableListOf<String>()
        val start = System.currentTimeMillis()
        for (i in 0 until a.length()) {
            val o = a.getJSONObject(i); val m = o.getString("m")
            fun chk(w: String, want: String, got: String) { if (want != got) bad.add("$w [$m] swift=$want android=$got") }
            chk("classify", o.getString("c"), c.classify(m)); chk("clean", o.getString("clean"), Classifier.cleanMerchant(m))
            chk("key", o.getString("key"), Corrections.key(m)); chk("bill", o.getString("bill"), if (Corrections.isCardBill(m)) "1" else "0")
        }
        Log.i("JadeDiff", "classifier on device: ${a.length()} lines in ${System.currentTimeMillis() - start} ms, ${bad.size} differences")
        assertEquals("${bad.size} differences:\n" + bad.take(25).joinToString("\n"), 0, bad.size)
    }
}
