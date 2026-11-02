package app.finly.mobile

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import jade.core.AskApi
import jade.core.CloudClient
import jade.core.CloudSession
import jade.core.HttpReply
import jade.core.InMemorySessionStore
import jade.core.JadeDB
import jade.core.SupabaseConfig
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith

/** The real downloaded model through the real Mask: what would leave the phone, with a fake server. Skips until the model is downloaded. Run with `am instrument`: connectedAndroidTest uninstalls the app. */
@RunWith(AndroidJUnit4::class)
class AskOnDeviceTest {
    @Test fun theRealModelKeepsNamesOffTheWire() {
        val model = NameModel(InstrumentationRegistry.getInstrumentation().targetContext, CoroutineScope(Dispatchers.IO))
        assumeTrue(model.state == NameModel.State.ready)
        val tagger = runBlocking { model.tagger() }
        val sent = arrayListOf<String>()
        val client = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.body!!); HttpReply(200, """{"text":"[Person 1] bekommt 700."}""") })
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR","fixed_expenses":[{"label":"Miete Anna Huber","amount":700}]}],"transactions":[{"id":"1","date":"2026-10-03","amount":12,"category":"groceries","merchant":"BILLA DANKT 1234"}],"incomes":[]}""".toByteArray())
        val out = AskApi(client).ask("Warum ist die Miete an Zoran Petrovic so hoch? Ich schulde auch GRUBER PETER und sean o'brien etwas.", listOf(AskApi.Turn("user", "Was bezahlt Priya Sharma für Essen?")), "User profile: fixed costs: Miete Anna Huber €700\nRecent grocery purchases: BILLA DANKT 1234 €12 (2026-10-03).", db, tagger::persons)
        val body = sent.single()
        for (n in listOf("Zoran", "Petrovic", "GRUBER", "PETER", "Priya", "Sharma", "Anna", "Huber", "brien")) assertFalse("$n in $body", n in body)
        for (w in listOf("Miete", "Essen", "BILLA", "2026-10-03", "€700")) assertTrue("$w missing from $body", w in body)
        assertTrue(out, out.endsWith("bekommt 700."))
        assertFalse(out, "[Person" in out)
        val start = System.nanoTime(); repeat(20) { tagger.persons("Überweisung an Marie-Luise Berger") }
        println("ner_ms_per_line " + (System.nanoTime() - start) / 20_000_000)
        assertEquals(0, tagger.persons("").size)
    }

    /** A synthetic PDF through PDFBox, redaction, the real model and the mask: what parse-statement would receive. Pushed by hand; skips without it. */
    @Test fun aPdfLeavesWithoutIdentifiersOrNames() {
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext; val dir = ctx.getExternalFilesDir("ner")!!
        val model = NameModel(ctx, CoroutineScope(Dispatchers.IO)); val f = java.io.File(dir, "statement.pdf")
        assumeTrue(model.state == NameModel.State.ready && f.exists())
        val tagger = runBlocking { model.tagger() }
        val text = (PdfText.read(ctx, f.readBytes()) as PdfText.Result.Text).text
        assertTrue(text, "BILLA DANKT" in text && "Miete Anna Huber" in text)
        val redacted = jade.core.StatementImport.redact(text, "Karl Beispiel").text
        val sent = arrayListOf<String>()
        val client = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.body!!); HttpReply(200, """{"transactions":[{"date":"2026-10-03","merchant":"[Person 1]","amount":700,"direction":"out"}]}""") })
        val t0 = System.nanoTime()
        val rows = jade.core.StatementReader.parse(listOf(redacted), "AT", client, null, tagger::persons)
        println("pdf_ms ${(System.nanoTime() - t0) / 1_000_000} chars ${redacted.length}")
        val body = sent.single()
        for (n in listOf("Anna", "Huber", "Zoran", "Petrovic", "Yilmaz", "AT61", "3457", "GIBAATWW", "Karl")) assertFalse("$n in $body", n in body)
        for (w in listOf("BILLA", "Zalando", "GEHALT", "2.600,00")) assertTrue("$w missing from $body", w in body)
        assertFalse(rows.toString(), "[Person" in rows.toString())
    }

    /** A text PDF forced through OCR, so the answer is known: how many rows come out with date and amount exact. */
    @Test fun ocrReadsAStatementPage() {
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext; val f = java.io.File(ctx.getExternalFilesDir("ner")!!, "statement.pdf"); assumeTrue(f.exists())
        val bytes = f.readBytes(); val t0 = System.nanoTime()
        val ocr = (PdfText.scan(ctx, bytes) as PdfText.Result.Text).text
        val ms = (System.nanoTime() - t0) / 1_000_000
        val truth = (PdfText.read(ctx, bytes) as PdfText.Result.Text).text.lines().filter { Regex("""^\d\d\.10\.2026""").containsMatchIn(it) }
        val rx = Regex("""(\d\d\.10\.2026).*?([-+][\d.,]+)\s*$""")
        val got = ocr.lines().mapNotNull { rx.find(it)?.let { m -> m.groupValues[1] + m.groupValues[2] } }.groupingBy { it }.eachCount().toMutableMap()
        var exact = 0; val miss = arrayListOf<String>()
        for (l in truth) { val k = rx.find(l)!!.let { it.groupValues[1] + it.groupValues[2] }; val n = got[k] ?: 0; if (n > 0) { got[k] = n - 1; exact++ } else miss.add(l) }
        java.io.File(ctx.getExternalFilesDir("ner")!!, "ocr.txt").writeText(photoLine(ctx, f) + "exact $exact of ${truth.size} in $ms ms\nmissed ${miss.take(12)}\nsample\n" + ocr.lines().take(14).joinToString("\n"))
    }

    /** One page as a JPEG, through the photo path: is the first row's text there? */
    private fun photoLine(ctx: android.content.Context, f: java.io.File): String {
        val r = android.graphics.pdf.PdfRenderer(android.os.ParcelFileDescriptor.open(f, android.os.ParcelFileDescriptor.MODE_READ_ONLY)); val p = r.openPage(0)
        val b = android.graphics.Bitmap.createBitmap(p.width * 2, p.height * 2, android.graphics.Bitmap.Config.ARGB_8888).apply { eraseColor(android.graphics.Color.WHITE) }
        p.render(b, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY); p.close(); r.close()
        val o = java.io.ByteArrayOutputStream(); b.compress(android.graphics.Bitmap.CompressFormat.JPEG, 80, o)
        val t = (PdfText.image(o.toByteArray()) as PdfText.Result.Text).text
        return "photo path rows with a date: " + t.lines().count { "10.2026" in it } + "\n"
    }
}
