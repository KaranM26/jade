package jade.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File

/** Ports ReceiptTests, ReceiptItemsTests and ReceiptLinesTests. Vectors are the real JS; receipts are synthetic. */
class ReceiptTest {
    private fun vectors(n: String) = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), n).readText()).jsonObject
    private fun JsonObject.st(k: String) = (this[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
    private fun JsonObject.d(k: String) = (this[k] as? JsonPrimitive)?.doubleOrNull

    private val fixedRead = mapOf("noTotalWord" to Triple("2026-10-19", "Cafe", null as Double?), "bigNumbers" to Triple(null as String?, null as String?, 12345.67))

    @Test fun readMatchesTheWebBarThePinnedFixes() {
        val v = vectors("receipt_vectors.json"); val today = CalendarDay.ofIso(v.st("today")!!)!!
        val rs = v["receipts"]!!.jsonArray.map { it.jsonObject }
        assertTrue(rs.size >= 10)
        for (r in rs) {
            val got = Receipt.read(r.st("text")!!, today); val n = r.st("name")!!; val f = fixedRead[n]
            assertEquals(n, f?.first ?: r.st("date"), got.date)
            assertEquals(n, f?.second ?: r.st("merchant"), got.merchant)
            assertEquals(n, f?.third ?: r.d("amount"), got.amount)
        }
    }

    /** Seen on the emulator: real OCR of a clean receipt spaced the date, and it silently became today. */
    @Test fun aSpaceInsideTheDateStillReads() = assertEquals("2026-10-12", Receipt.read("BILLA AG\n12.10. 2026 14:32\nSUMME 14,66", CalendarDay.ofIso("2026-11-02")!!).date)

    @Test fun thousandsReadWhole() { assertEquals(1234.56, Receipt.read("Elektro Markt\nTV 1.234,56\nSumme 1.234,56\nGegeben 1.300,00", CalendarDay.ofIso("2026-10-22")!!).amount!!, 0.0) }

    @Test fun itemsMatchTheRealPath() {
        for (e in vectors("receipt_items_vectors.json")["scenarios"]!!.jsonArray) {
            val s = e.jsonObject; val x = s["expect"]!!.jsonObject; val n = s.st("name")!!
            val allowed = (Categories.builtIn + (s["customCats"] as? JsonArray).orEmpty().map { it.jsonObject.st("key")!! }).toSet()
            val items = ReceiptItems.sanitize(s["items"], allowed)
            val want = x["items"]!!.jsonArray.map { it.jsonObject }
            assertEquals(n, want.size, items.size)
            items.zip(want).forEach { (g, w) ->
                assertEquals(w.st("name"), g.name); assertEquals(n, w.st("emoji"), g.emoji); assertEquals(w.d("price")!!, g.price, 0.0)
                assertEquals(w.d("freq_days")!!.toInt(), g.freqDays); assertEquals(w.st("category"), g.category)
            }
            x.st("sent")?.let { sent ->
                val raw = s.st("text")!!; val holder = s.st("holder") ?: ""
                assertEquals(n, sent, StatementImport.redact(raw, holder).text)
                assertEquals(n, sent.replace("**** **** **** 4821", "[CARD]"), ReceiptItems.sendable(raw, holder))
            }
            val picked = (s["picked"] as? JsonArray)?.map { it.jsonPrimitive.content.toInt() } ?: continue
            val text = s.st("text")!!; val date = s.st("date")!!
            val db = JadeDB.of(JsonObject(mapOf("profiles" to Json.parseToJsonElement("""[{"income":1}]"""), "pantry_items" to s["pantry"]!!)).toString().toByteArray())
            val saved = db.learningPantry(text, date)
            val out = saved.first.addingReceiptItems(picked.map { items[it] }, text, date)
            assertEquals(n, x["added"]!!.jsonArray.map { it.jsonPrimitive.content }, out.second)
            assertEquals(n, x["touched"]!!.jsonArray.map { it.jsonPrimitive.content }.toSet(), (out.second + saved.second).toSet())
            val wp = x["pantry"]!!.jsonArray.map { it.jsonObject }
            assertEquals(n, wp.size, out.first.pantry.size)
            out.first.pantry.zip(wp).forEach { (g, w) ->
                assertEquals(w.st("name"), g.name); assertEquals(w.st("emoji"), g.emoji); assertEquals(w.st("last_bought"), g.lastBought)
                assertEquals(w.d("freq_days")!!.toInt(), g.freqDays); assertEquals(w.d("price")!!, g.price, 1e-9)
                assertEquals(g.name, w["bought_log"]!!.jsonArray.map { it.jsonPrimitive.content }, g.log)
            }
        }
    }

    @Test fun bodyIsTheWebsFieldsAndRedacted() {
        val raw = "BILLA\nMILCH 1,19\nVISA ••••••••••••4821\nmail me@x.at\nIBAN AT61 1904 3002 3457 3201"
        val b = ReceiptItems.body(raw, "", "EUR", listOf("groceries", "pets"))
        assertEquals(setOf("text", "currency", "categories"), b.keys)
        val t = b.st("text")!!
        assertFalse(t.contains("AT61") || t.contains("4821") || t.contains("me@x.at")); assertTrue(t.contains("MILCH 1,19"))
        assertFalse("currency" in ReceiptItems.body(raw, "", null, emptyList()))
        assertEquals("SUMME 1234,56\n24.10.2026", ReceiptItems.sendable("SUMME 1234,56\n24.10.2026", ""))
    }

    @Test fun responsesToldApart() {
        try { ReceiptItems.items("""{"error":"gate","gate":{"reason":"upgrade","tier":"free","remaining":0,"feature":"receipt"}}""", setOf()); fail() } catch (e: CloudError.Gate) { assertEquals("upgrade", e.denial.reason) }
        try { ReceiptItems.items("""{"error":"boom"}""", setOf()); fail() } catch (e: CloudError.Server) { }
        try { ReceiptItems.items("<html>", setOf()); fail() } catch (e: CloudError.Decoding) { }
        assertEquals(listOf(ReceiptItems.Item("Milk", "🥛", 1.2, 7, "groceries")), ReceiptItems.items("""{"items":[{"name":"Milk","emoji":"🥛","price":1.2,"freq_days":7}]}""", setOf("groceries")))
    }

    @Test fun firstWholeEmoji() = assertEquals("👨‍👩‍👧", ReceiptItems.sanitize(Json.parseToJsonElement("""[{"name":"Family pack","emoji":"👨‍👩‍👧"}]"""), setOf()).first().emoji)

    @Test fun pantryItemNeverAddedTwice() {
        val db = JadeDB.of("""{"profiles":[{"income":1}],"pantry_items":[{"id":"a","name":"Milk ","emoji":"🥛","freq_days":7,"last_bought":"2026-10-01","price":1}]}""".toByteArray())
        val it = ReceiptItems.Item("milk", "🥛", 1.0, 7, "groceries")
        val out = db.addingReceiptItems(listOf(it, it), "", "2026-10-20")
        assertTrue(out.second.isEmpty()); assertEquals(1, out.first.pantry.size)
    }

    private val billa = "BILLA AG\nFiliale 1234 Wien\nTel 01 234 5678\n12.10.2026  14:32\nMilch 3,5% 1L      1,29 B\nJoghurt Natur\n2 x 0,99           1,98 B\nEier 10 Stk        3,49 B\nKlopapier 8 Rollen 4,99 A\nSpülmittel         1,89 A\nRotwein            6,99 A\nPfand              0,25\nPfand Rückgabe    -0,25\nRabatt            -0,50\nSUMME EUR         20,13\nA 20% MwSt         2,17\nB 10% MwSt         0,41\nNetto             17,55\nBankomat          20,13\nRückgeld           0,00"
    private val spar = "SPAR Österreichische Warenhandels-AG\nFiliale 8123 Graz\nDatum: 05.10.2026\nBio Vollmilch 1L   1,39\nBananen 0,534 kg x 1,99 EUR/kg  1,06\nToastbrot          1,79\nWaschmittel Flüssig 7,99\nKaisersemmel\n2 St x 1,50        3,00\nCola 1,5L          1,69\nPfand              0,50\nZU ZAHLEN         17,42 EUR\nVisa **** **** **** 4821"
    private val hofer = "HOFER KG\nFiliale 123\nDatum 09.10.2026 18:05\nBIO Eier 6er       2,49\nButter 250g        2,19\nNutella 450g       3,49\nAktionsrabatt      0,60-\nZahnpasta          1,29\nSumme              8,86\nMwSt 10%           0,45\nMaestro            8,86"
    private val dm = "dm drogerie markt\nFiliale 0456\n06.10.2026  16:20\nDuschgel Balea     1,45\nShampoo Pro        2,95\nZahnbürste 2er     1,95\nMikrofasertuch     2,25\nSUMME              8,60\nUSt A 20%          1,43\nKarte              8,60"

    private fun names(l: List<ReceiptLines.Line>) = l.map { it.name }

    @Test fun parseTills() {
        val (b, bs) = ReceiptLines.parse(billa)
        assertEquals(listOf("Milch 3,5% 1L", "Joghurt Natur", "Eier 10 Stk", "Klopapier 8 Rollen", "Spülmittel", "Rotwein", "Pfand", "Pfand Rückgabe", "Rabatt"), names(b))
        assertEquals(listOf(1.29, 1.98, 3.49, 4.99, 1.89, 6.99, 0.25, -0.25, -0.50), b.map { it.amount })
        assertEquals(2.0, b[1].qty!!, 0.0); assertEquals(20.13, bs, 0.0)
        assertEquals("groceries", b[6].category); assertEquals("groceries", b[7].category); assertNull(b[0].category)
        val (s, ss) = ReceiptLines.parse(spar)
        assertEquals(listOf("Bio Vollmilch 1L", "Bananen", "Toastbrot", "Waschmittel Flüssig", "Kaisersemmel", "Cola 1,5L", "Pfand"), names(s))
        assertEquals(0.534, s[1].qty!!, 0.0); assertEquals(1.06, s[1].amount, 0.0); assertEquals(2.0, s[4].qty!!, 0.0); assertEquals(3.0, s[4].amount, 0.0); assertEquals(17.42, ss, 0.0)
        val (h, hs) = ReceiptLines.parse(hofer)
        assertEquals(listOf("BIO Eier 6er", "Butter 250g", "Nutella 450g", "Aktionsrabatt", "Zahnpasta"), names(h)); assertEquals(-0.60, h[3].amount, 0.0); assertEquals(8.86, hs, 0.0)
        val (d, ds) = ReceiptLines.parse(dm)
        assertEquals(listOf("Duschgel Balea", "Shampoo Pro", "Zahnbürste 2er", "Mikrofasertuch"), names(d)); assertEquals(8.60, ds, 0.0)
        assertEquals(listOf("Total Greek Yoghurt", "Brot"), names(ReceiptLines.parse("Total Greek Yoghurt 1,29\nBrot 2,10\nTOTAL: 3,39\nKarte 3,39").first))
        assertTrue(ReceiptLines.parse("Hello\nWorld\n12.10.2026").first.isEmpty())
    }

    @Test fun reconcileAndSplit() {
        val l = listOf(ReceiptLines.Line("A", 8.60, category = "household"))
        val r = ReceiptLines.reconcile(l, 10.0, "groceries", "Not matched")
        assertEquals(2, r.size); assertEquals(1.40, r[1].amount, 0.0); assertEquals("groceries", r[1].category)
        assertEquals(1, ReceiptLines.reconcile(l, 8.64, "groceries").size); assertEquals(2, ReceiptLines.reconcile(l, 8.66, "groceries").size)
        assertEquals(-2.60, ReceiptLines.reconcile(l, 6.0, "groceries")[1].amount, 0.0)
        val m = listOf(ReceiptLines.Line("a", 1.29, category = "groceries"), ReceiptLines.Line("b", 4.99, category = "household"), ReceiptLines.Line("c", 6.99), ReceiptLines.Line("d", 2.0, category = "groceries"))
        val g = ReceiptLines.split(m, "groceries")
        assertEquals(listOf("groceries", "household"), g.map { it.category }); assertEquals(listOf(10.28, 4.99), g.map { it.amount }); assertEquals(listOf(3, 1), g.map { it.lineCount })
        assertTrue(ReceiptLines.plan(m, 15.27, "groceries").isSplit)
        assertFalse(ReceiptLines.plan(listOf(ReceiptLines.Line("a", 3.0)), 3.0, "groceries").isSplit)
    }

    @Test fun planSumsExactly() {
        val l = listOf(ReceiptLines.Line("a", 1.29, category = "groceries"), ReceiptLines.Line("b", 4.99, category = "household"), ReceiptLines.Line("c", 6.99, category = "other"))
        val p = ReceiptLines.plan(l, 13.30, "groceries")
        assertEquals(3, p.lines.size); assertEquals(1330L, p.groups.sumOf { centsInt(it.amount) }); assertEquals(1.32, p.groups.first { it.category == "groceries" }.amount, 0.0)
        val q = ReceiptLines.plan(listOf(ReceiptLines.Line("x", 5.0, category = "household"), ReceiptLines.Line("Pfand", -0.25, category = "groceries")), 4.75, "household")
        assertEquals(listOf("household"), q.groups.map { it.category }); assertEquals(4.75, q.groups[0].amount, 0.0); assertTrue(q.lines.all { it.category == "household" })
    }

    @Test fun filing() {
        val l = listOf(ReceiptLines.Line("Klopapier", 4.99), ReceiptLines.Line("Rabatt", -0.50), ReceiptLines.Line("Milch", 1.29, category = "groceries"), ReceiptLines.Line("Wein", 6.99))
        val a = mapOf("Klopapier" to "household", "Rabatt" to "groceries", "Wein" to "alcohol")
        assertEquals(listOf("household", "household", "groceries", null), ReceiptLines.filing(l, listOf("groceries", "household", "other")) { n -> n.map { a[it] } }.map { it.category })
        assertFalse(ReceiptLines.plan(ReceiptLines.filing(l, listOf("groceries")) { n -> n.map { null } }, 12.77, "groceries").isSplit)
    }

    private fun db(rows: String = "", modules: String? = null) = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"${modules?.let { ",\"enabled_modules\":$it" } ?: ""}}],"transactions":[$rows],"incomes":[],"receipt_lines":[]}""".toByteArray())
    private val cats = mapOf("Klopapier 8 Rollen" to "household", "Spülmittel" to "household", "Rotwein" to "other")
    private fun filed() = ReceiptLines.parse(billa).first.map { it.copy(category = cats[it.name] ?: "groceries") }
    private fun saved(base: JadeDB = db(), id: String = "rcpt-1") = base.savingPurchase("2026-10-12", "BILLA", "EUR", ReceiptLines.plan(filed(), 20.13, "groceries"), id)

    @Test fun saveSplit() {
        val d = saved(); val rows = d.transactions.filter { it.receiptId == "rcpt-1" }
        assertEquals(setOf("groceries", "household", "other"), rows.map { it.category }.toSet()); assertEquals(3, rows.size)
        assertEquals(2013L, rows.sumOf { centsInt(it.amount) })
        assertTrue(rows.all { it.date == "2026-10-12" && it.merchant == "BILLA" && it.source == "ocr" && it.currency == "EUR" })
        assertEquals(6.26, rows.first { it.category == "groceries" }.amount, 0.0)
        assertEquals(9, d.receiptLines.size); assertEquals(20.13, d.purchase("rcpt-1")!!.total, 0.0)
    }

    @Test fun oneCategoryKeepsLines() {
        val p = ReceiptLines.plan(ReceiptLines.parse(dm).first.map { it.copy(category = "household") }, 8.60, "household")
        assertFalse(p.isSplit)
        val d = db().savingPurchase("2026-10-06", "dm", "EUR", p, "dm-1")
        assertEquals(1, d.transactions.size); assertEquals("dm-1", d.transactions[0].receiptId); assertEquals(4, d.receiptLines.size)
    }

    @Test fun duplicateComparesTotal() {
        val d = saved()
        assertTrue(d.isDuplicateReceipt("2026-10-12", 20.13, "billa")); assertFalse(d.isDuplicateReceipt("2026-10-12", 20.14, "BILLA")); assertFalse(d.isDuplicateReceipt("2026-10-13", 20.13, "BILLA"))
    }

    @Test fun moveLine() {
        val d = saved(); val wine = d.receiptLines.first { it.name == "Rotwein" }
        val m = d.movingLine(wine.id, "groceries"); val rows = m.transactions.filter { it.receiptId == "rcpt-1" }
        assertEquals(setOf("groceries", "household"), rows.map { it.category }.toSet()); assertEquals(2, rows.size)
        assertEquals(13.25, rows.first { it.category == "groceries" }.amount, 0.0); assertEquals(6.88, rows.first { it.category == "household" }.amount, 0.0)
        assertEquals(2013L, rows.sumOf { centsInt(it.amount) }); assertEquals("groceries", m.receiptLines.first { it.id == wine.id }.category)
        val sh = d.movingLine(d.receiptLines.first { it.name == "Spülmittel" }.id, "shopping").transactions.filter { it.receiptId == "rcpt-1" }
        assertEquals(1.89, sh.first { it.category == "shopping" }.amount, 0.0); assertEquals(4.99, sh.first { it.category == "household" }.amount, 0.0)
        assertEquals(2013L, sh.sumOf { centsInt(it.amount) }); assertTrue(sh.all { it.merchant == "BILLA" && it.date == "2026-10-12" && it.source == "ocr" })
    }

    @Test fun undoAndDelete() {
        val d = saved(); val snap = d.snapshotOfPurchase("rcpt-1")
        val back = d.movingLine(d.receiptLines[0].id, "shopping").restoringPurchase(snap)
        assertEquals(d.transactions.map { "${it.category}:${it.amount}" }.toSet(), back.transactions.map { "${it.category}:${it.amount}" }.toSet())
        assertEquals(d.receiptLines.sortedBy { it.id }, back.receiptLines.sortedBy { it.id })
        val two = saved(saved(db("""{"id":"plain","date":"2026-10-13","amount":3.0,"merchant":"Cafe","category":"eating_out"}"""), "rcpt-1"), "rcpt-2")
        val out = two.deletingPurchase("rcpt-1", CalendarDay.ofIso("2026-10-20")!!)
        assertTrue(out.transactions.none { it.receiptId == "rcpt-1" } && out.receiptLines.none { it.receiptId == "rcpt-1" })
        assertEquals(3, out.transactions.count { it.receiptId == "rcpt-2" }); assertEquals(9, out.receiptLines.count { it.receiptId == "rcpt-2" }); assertTrue(out.transactions.any { it.id == "plain" })
    }

    @Test fun pantry() {
        val on = db(modules = """["shop"]""").addingPantry(filed(), billa, "2026-10-12")
        assertEquals(listOf("Milch 3,5% 1L", "Joghurt Natur", "Eier 10 Stk", "Klopapier 8 Rollen", "Spülmittel"), on.second)
        assertTrue(on.first.pantry.size == 5 && on.first.pantry.all { it.freqDays == 14 && it.lastBought == "2026-10-12" })
        assertTrue(on.first.addingPantry(filed(), billa, "2026-10-19").second.isEmpty())
        val off = db(modules = """["plan"]""").addingPantry(filed(), billa, "2026-10-12")
        assertTrue(off.second.isEmpty() && off.first.pantry.isEmpty())
        val d = saved(db(modules = "[]")); val wine = d.receiptLines.first { it.name == "Rotwein" }
        val (a, n1) = d.addingToPantry(wine.id)!!
        assertTrue(n1); assertEquals("Rotwein", a.pantry[0].name); assertEquals("2026-10-12", a.pantry[0].lastBought); assertEquals(wine.amount, a.pantry[0].price, 0.0); assertTrue(a.pantryHas("rotwein"))
        val (b, n2) = a.addingToPantry(wine.id)!!
        assertFalse(n2); assertEquals(1, b.pantry.size); assertTrue(b.restoringPantry(d.pantrySnapshot).pantry.isEmpty())
        assertNull(d.addingToPantry(d.receiptLines.first { it.amount < 0 }.id)); assertNull(d.addingToPantry("nope"))
    }

    @Test fun byHandLink() {
        val bank = """{"id":"b1","date":"2026-10-13","amount":25.00,"merchant":"BILLA DANKT","category":"groceries","source":"bank","currency":"EUR"}"""
        val d = saved(db(bank))
        assertEquals(listOf("b1"), d.bankCandidates("rcpt-1").map { it.id })
        val l = d.linkingByHand("rcpt-1", "b1")
        assertEquals("rcpt-1", l.transactions.first { it.id == "b1" }.settledBy)
        assertEquals(Settlement.Receipt("2026-10-13"), l.settlement("rcpt-1"))
        val diff = l.transactions.first { it.category == "cash" }; assertEquals(4.87, diff.amount, 0.0)
        val un = l.unlinkingReceipt("rcpt-1")
        assertNull(un.transactions.first { it.id == "b1" }.settledBy); assertTrue(un.transactions.none { it.category == "cash" })
    }
}
