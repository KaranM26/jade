package jade.core

import java.io.File
import java.time.Instant
import kotlin.math.abs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

// Kotlin against the REAL Swift: what JadeCore answers for every corpus line and keyword, and for each store operation on adversarial
// stores (scratchpad/verify_android_classifier.sh regenerates the *_swift.json files; the web vectors cannot pin native-only behaviour).

// Generated and 30 MB, so outside the repo. Without them these tests skip: run scratchpad/verify_android_classifier.sh.
private fun fixture(name: String) = File(System.getProperty("user.home"), "Library/Caches/jade-android/fixtures/$name")
private fun res(name: String): JsonElement { assumeTrue("run scratchpad/verify_android_classifier.sh", fixture(name).exists()); return Json.parseToJsonElement(fixture(name).readText()) }
private val JsonElement.s: String get() = jsonPrimitive.content

class DifferentialTest {
    @Test fun theClassifierAnswersAsSwiftDoesOnEveryLine() {
        val rows = res("classifier_swift.json").jsonArray
        assertTrue(rows.size > 9000)
        val c = Classifier()
        val bad = mutableListOf<String>()
        for (e in rows) {
            val o = e.jsonObject; val m = o["m"]!!.s
            fun check(what: String, want: String, got: String) { if (want != got) bad.add("$what [$m]: swift=$want kotlin=$got") }
            check("classify", o["c"]!!.s, c.classify(m))
            check("clean", o["clean"]!!.s, Classifier.cleanMerchant(m))
            check("key", o["key"]!!.s, Corrections.key(m))
            check("fold", o["fold"]!!.s, Classifier.fold(m.lowercase()))
            check("bill", o["bill"]!!.s, if (Corrections.isCardBill(m)) "1" else "0")
        }
        assertEquals("${bad.size} of ${rows.size} differ:\n" + bad.take(40).joinToString("\n"), 0, bad.size)
    }

    private fun diff(a: JsonElement?, b: JsonElement?, path: String, out: MutableList<String>) {
        when {
            (a == null || a is JsonNull) && (b == null || b is JsonNull) -> {}
            // Swift walks a dictionary to build this list, so its order is random: only the set means anything
            path.endsWith("excluded_merchants") && a is JsonArray && b is JsonArray -> if (a.map { it.toString() }.toSet() != b.map { it.toString() }.toSet()) out.add("$path: swift=$a kotlin=$b")
            a is JsonArray && b is JsonArray -> if (a.size != b.size) out.add("$path: ${a.size} items vs ${b.size}") else a.indices.forEach { diff(a[it], b[it], "$path[$it]", out) }
            a is JsonObject && b is JsonObject -> for (k in a.keys + b.keys) {
                // ids of rows made during the op are random on both sides
                if (k == "id" && path.contains("reconcile_declined")) continue
                val x = a[k]; val y = b[k]
                if ((x == null) != (y == null)) out.add("$path.$k: present on one side only: swift=$x kotlin=$y") else diff(x, y, "$path.$k", out)
            }
            a is JsonPrimitive && b is JsonPrimitive -> {
                val x = a.doubleOrNull; val y = b.doubleOrNull
                val same = if (!a.isString && !b.isString && x != null && y != null) abs(x - y) < 1e-9 else a.isString == b.isString && a.contentOrNull == b.contentOrNull
                if (!same) out.add("$path: swift=$a kotlin=$b")
            }
            else -> out.add("$path: swift=$a kotlin=$b")
        }
    }

    private fun obj(d: JadeDB) = Json.parseToJsonElement(d.plaintext.toString(Charsets.UTF_8))
    private fun op(f: () -> JadeDB): JsonElement = try { obj(f()) } catch (_: Exception) { JsonPrimitive("THROW") }
    private fun strs(l: List<String>) = JsonArray(l.map { JsonPrimitive(it) })
    private fun rows(l: List<List<String>>) = JsonArray(l.map(::strs))

    @Test fun everyStoreOperationAnswersAsSwiftDoes() {
        val inputs = res("diff_inputs.json").jsonArray
        val swift = res("diff_swift.json").jsonObject
        val cases = swift["cases"]!!.jsonArray
        assertEquals(inputs.size, cases.size)
        val bad = mutableListOf<String>()
        var traps = 0
        inputs.forEachIndexed { n, raw ->
            val c = raw.jsonObject; val want = cases[n].jsonObject
            val db = JadeDB.of(c["store"].toString().toByteArray())
            val today = CalendarDay.ofIso(c["today"]!!.s)!!; val key = c["key"]!!.s; val cat = c["cat"]!!.s
            val pick = c["pick"]!!.jsonArray.map { it.s }.toSet(); val pickInc = c["pickInc"]!!.jsonArray.map { it.s }.toSet()
            val on = c["on"]!!.jsonPrimitive.content == "true"
            val kind = CreditKind.valueOf(c["kind"]!!.s)
            val got = linkedMapOf<String, JsonElement>()
            got["afterInsert"] = op { db.afterInsert(today) }
            got["sorting"] = op { db.sortingCredits() }
            got["setCat"] = op { db.settingMerchantCategory(key, cat) }
            got["fill"] = op { db.fillingMerchantCategory(key, cat) }
            got["toggle"] = op { db.togglingMerchantExcluded(key) }
            got["rows"] = op { db.settingCategory(pick, cat) }
            got["excl"] = op { db.settingExcluded(pick + pickInc, on).first }
            got["cards"] = op { db.applyingCardBills() }
            got["links"] = op { db.applyingDebtLinks() }
            got["kind"] = op { db.settingCreditKind(pick + pickInc, kind, remember = on) }
            got["linkS"] = op { db.linkingSenders(setOf(key), "d1").first }
            got["unlink"] = op { db.unlinking(pick) }
            fun f(b: Boolean) = if (b) "1" else "0"
            got["matches"] = rows(db.reconcileMatches(today).map { listOf(it.receiptId, it.bankId, f(it.linked), f(it.twin)) })
            got["proposal"] = strs(db.reconcileProposal(today)?.let { listOf(it.receipt.id, it.bank.id, f(it.twin)) } ?: emptyList())
            got["merchants"] = rows(Corrections.merchants(db.transactions).map { listOf(it.key, it.label, "${it.count}", JSNumber.toFixed(it.total, 6), it.category, f(it.excluded)) })
            val b = CycleBounds.offset(0, db.cycleRule, today)
            val u = Corrections.unplaced(db.transactions, b, 500.0)
            got["unplaced"] = strs(listOf("${u.count}", JSNumber.toFixed(u.amount, 6), JSNumber.toFixed(u.share, 6), f(u.reviewDue)) + u.byMerchant.map { it.key + "=" + JSNumber.toFixed(it.total, 6) })
            got["guess"] = rows((db.incomes.map { it.label ?: "" } + listOf("Storno Zara", "Billa", "Nobody Knows")).map { x ->
                val g = Credits.guess(x, 12.5, "2026-10-10", db, db.holderName); listOf(x, g.kind.name, g.category ?: "-", f(g.sure))
            })
            if ((want["overview"] as? JsonPrimitive)?.content == "TRAP") traps += 1
            else OverviewModel.of(db, today, Instant.ofEpochSecond(1_792_152_000), 12)?.let { m ->
                got["overview"] = strs(listOf(JSNumber.toFixed(m.remaining, 2), JSNumber.toFixed(m.perDay, 6), m.mood.name, m.freshness.state.name, "${m.recent.size}", m.pace?.mood?.name ?: "-", "${m.unplaced.count}",
                    m.reconcile?.bank?.id ?: "-", m.insights.joinToString(" || ") { it.title + " :: " + it.body },
                    m.whereItGoes?.slices?.joinToString(",") { "${it.key ?: "*"}=${JSNumber.toFixed(it.total, 2)}" } ?: "-"))
            }
            for (k in want.keys) if (!(k == "overview" && (want[k] as? JsonPrimitive)?.content == "TRAP")) diff(want[k], got[k], "#$n.$k", bad)
        }
        println("differential: ${inputs.size} stores, ${bad.size} differences, $traps stores where iOS traps")
        assertEquals("${bad.size} differences:\n" + bad.take(30).joinToString("\n") { it.take(300) }, 0, bad.size)
    }

    @Test fun theStartedDemoIsSwifts() {
        val demos = res("diff_swift.json").jsonObject["demos"]!!.jsonObject
        assertTrue(demos.size >= 4)
        val bad = mutableListOf<String>()
        for ((d, want) in demos) {
            val day = CalendarDay.ofIso(d)!!
            var n = 0
            diff(want, obj(Demo.started(day) { n += 1; "id$n" }), d, bad)
        }
        assertEquals(bad.take(20).joinToString("\n"), 0, bad.size)
    }

    @Test fun theImporterAnswersAsSwiftDoes() {
        val input = res("import_inputs.json").jsonObject; val want = res("import_swift.json").jsonObject
        val db = JadeDB.of(input["store"].toString().toByteArray())
        val today = CalendarDay(2026, 10, 31)
        val bad = mutableListOf<String>()
        fun eq(what: String, w: JsonElement?, g: JsonElement) = diff(w, g, what, bad)
        input["dates"]!!.jsonArray.forEachIndexed { i, d -> if (want["dates"]!!.jsonArray[i].s != (StatementImport.date(d.s) ?: "-")) bad.add("date [${d.s}]: swift=${want["dates"]!!.jsonArray[i].s} kotlin=${StatementImport.date(d.s)}") }
        input["amounts"]!!.jsonArray.forEachIndexed { i, a -> val g = StatementImport.amount(a.s)?.let { JSNumber.toFixed(it, 6) } ?: "-"; if (want["amounts"]!!.jsonArray[i].s != g) bad.add("amount [${a.s}]: swift=${want["amounts"]!!.jsonArray[i].s} kotlin=$g") }
        input["redact"]!!.jsonArray.forEachIndexed { i, r ->
            val g = StatementImport.redact(r.jsonObject["t"]!!.s, r.jsonObject["h"]!!.s); val w = want["redact"]!!.jsonArray[i].jsonObject
            if (w["text"]!!.s != g.text) bad.add("redact [${r.jsonObject["t"]!!.s}]\n  swift=${w["text"]!!.s}\n kotlin=${g.text}")
            eq("redact#$i.counts", w["counts"], JsonObject(g.counts.mapValues { JsonPrimitive(it.value) }))
        }
        fun f(b: Boolean) = if (b) "1" else "0"
        input["csv"]!!.jsonArray.forEachIndexed { i, t ->
            val w = want["csv"]!!.jsonArray[i].jsonObject
            val rows = StatementImport.csv(t.s)
            eq("csv#$i.rows", w["rows"], rows(rows))
            if (rows.isEmpty()) return@forEachIndexed
            val c = StatementImport.detect(rows)
            eq("csv#$i.cols", w["cols"], strs(listOf(c.date, c.merchant, c.amount ?: -1, c.moneyOut ?: -1, c.moneyIn ?: -1, c.sign ?: -1, c.category ?: -1, c.currency ?: -1, c.state ?: -1, c.header).map { "$it" } + listOf(f(c.detected), c.amountCurrency ?: "-")))
            val p = StatementImport.preview(rows, c, db = db, today = today)
            eq("csv#$i.bad", w["bad"], JsonPrimitive(p.unreadable)); eq("csv#$i.skipped", w["skipped"], JsonPrimitive(p.skipped))
            eq("csv#$i.preview", w["preview"], rows(p.rows.map { listOf(it.date, it.merchant, JSNumber.toFixed(it.amount, 6), it.category, f(it.duplicate), it.credit?.name ?: "-", f(it.creditSure), f(it.included), it.currency ?: "-", f(it.repeatInFile)) }))
            val (done, n) = StatementImport.commit(p, db, today)
            eq("csv#$i.count", w["count"], JsonPrimitive(n))
            eq("csv#$i.tx", w["tx"], rows(done.transactions.map { listOf(it.date, it.merchant, JSNumber.toFixed(it.amount, 6), it.category, it.kind ?: "-", f(it.excluded == true), it.source ?: "-", it.currency ?: "-") }))
            eq("csv#$i.inc", w["inc"], rows(done.incomes.map { listOf(it.date, it.label ?: "", JSNumber.toFixed(it.amount, 6), it.kind ?: "-", f(it.excluded == true)) }))
        }
        val sample = File(System.getProperty("jade.vectors"), "sample.xlsx").readBytes()
        eq("xlsx", want["xlsx"], rows(XLSX.rows(sample)))
        val d = Onboarding.Draft(" Max ", "CH", listOf("investing", "budgeting"), 3333.0, 28, "irregular", listOf(FixedExpense("Rent", 900.0), FixedExpense("  ", 5.0)))
        val wo = want["onboarding"]!!.jsonObject
        eq("ob.modules", wo["modules"], strs(Onboarding.writtenModules(d)))
        eq("ob.invest", wo["invest"], JsonPrimitive(JSNumber.toFixed(d.preset.invest, 2)))
        eq("ob.perDay", wo["perDay"], JsonPrimitive(JSNumber.toFixed(Onboarding.perDay(d)!!, 6)))
        eq("ob.gapMods", wo["gapMods"], strs(d.copy(gap = "family").preset.mods))
        eq("ob.gapInvest", wo["gapInvest"], JsonPrimitive(JSNumber.toFixed(d.copy(gap = "family").preset.invest, 2)))
        eq("ob.saveInvest", wo["saveInvest"], JsonPrimitive(JSNumber.toFixed(d.copy(goalsRaw = listOf("saving"), stability = "steady").preset.invest, 2)))
        val got = obj(Onboarding.finish(d, JadeDB.empty(), CalendarDay(2026, 10, 16))).jsonObject
        fun noStamp(o: JsonElement) = JsonObject(o.jsonObject.mapValues { (k, v) -> if (k == "profiles") JsonArray(v.jsonArray.map { JsonObject(it.jsonObject - "id" - "created_at") }) else v })
        eq("ob.store", noStamp(wo["store"]!!), noStamp(got))
        println("import differential: ${input["csv"]!!.jsonArray.size} files, ${input["redact"]!!.jsonArray.size} redactions, ${bad.size} differences")
        assertEquals("${bad.size} differences:\n" + bad.take(30).joinToString("\n") { it.take(420) }, 0, bad.size)
    }

    @Test fun theMoneyAndInvestModulesAnswerAsSwiftDoes() {
        val inputs = res("module_inputs.json").jsonArray; val want = res("module_swift.json").jsonArray
        assertEquals(inputs.size, want.size)
        val bad = mutableListOf<String>()
        fun f(x: Double) = JSNumber.toFixed(x, 6)
        fun b(x: Boolean) = if (x) "1" else "0"
        inputs.forEachIndexed { n, raw ->
            val c = raw.jsonObject; val w = want[n].jsonObject
            val db = JadeDB.of(c["store"].toString().toByteArray())
            val today = CalendarDay.ofIso(c["today"]!!.s)!!; val amount = c["amount"]!!.jsonPrimitive.content.toDouble()
            val g = linkedMapOf<String, JsonElement>()
            Plan.calc(db, today)?.let { p ->
                g["plan"] = strs(listOf(f(p.budget), f(p.spent), f(p.baseRemaining), f(p.upIn), f(p.upOut), f(p.safe), "${p.daysLeft}", f(p.weeksLeft), f(p.perWeek), p.end, p.tone.name) + p.inWindow + "|" + p.settled)
                val pz = Plan.pause(amount, p)
                g["pause"] = strs(listOf(f(Plan.pauseThreshold(p)), b(Plan.needsPause("out", amount, p)), pz.days?.toString() ?: "-", f(pz.after)))
            }
            g["subs"] = rows(Subscriptions.detect(db, today).map { listOf(it.key, it.label, f(it.monthly), it.cadenceDays?.let(::f) ?: "-", b(it.active), f(it.perCharge), "${it.count}", "${it.months}", it.lastDate, f(it.lastAmount), b(it.crept), b(it.isSubCat)) })
            Shop.page(db, today)?.let { s ->
                g["shop"] = strs(listOf(f(s.week.budget), f(s.week.actual), f(s.week.left), "${s.week.pctUsed}", f(s.cycleBudget), f(s.listTotal)) + s.pantry.map { "${it.item.id}:${it.days}:${it.status.name}" } + "|" + s.list.map { it.item.id })
            }
            g["pantry"] = rows(db.pantry.map { listOf(it.id, it.emoji, it.name, f(it.price), "${it.freqDays}", it.lastBought, "${it.log.size}") })
            db.pantry.firstOrNull()?.let { g["bought"] = obj(db.loggingPantryBought(it.id, today.iso, 2.5)) }
            g["receipt"] = strs(Shop.receiptMatches(c["receipt"]!!.s, db.pantry).map { "${it.first}=${f(it.second)}" })
            val t = Savings.totals(db); val h = Savings.health(db)
            g["savings"] = strs(listOf(f(t.bank), f(t.portfolio), f(t.extra), f(t.total), f(h.net), f(h.target), f(h.h), "${h.percent}", Savings.tier(h.h).key, f(Savings.defaultMonthly(db))))
            g["accounts"] = rows(Savings.accounts(db).map { listOf(it.id, it.bankName, b(it.isCard), it.balance?.let(::f) ?: "-", f(it.adjustment), f(it.effective), "${it.reported.size}") })
            Savings.bankSummary(Savings.accounts(db))?.let { x -> g["bank"] = strs(listOf(f(x.total), x.asOf, "${x.accounts}") + x.banks) }
            val pj = c["proj"]!!.jsonArray.map { it.jsonPrimitive.content.toDouble() }
            val pr = Savings.project(pj[0], pj[1], pj[2], pj[3].toInt())
            g["proj"] = strs(listOf(f(pr.monthly), f(pr.rate), "${pr.years}", f(pr.end), f(pr.contributed)) + pr.grow.map(::f))
            val hs = db.holdings; val it = Invest.totals(hs, Invest.Ctx(db.profile?.currency))
            g["invest"] = strs(listOf(f(it.value), f(it.cost), f(it.pl), f(it.plp), "${it.excluded}", b(it.mixed)) + it.excludedCodes)
            g["holdings"] = rows(hs.map { x ->
                val k = Portfolio.calc(x); val cu = Invest.currency(x); val dh = Portfolio.daysHeld(x, today)
                listOf(x.id, x.key, f(x.qty), f(k.value), f(k.cost), f(k.pl), f(k.plp), Portfolio.buyDate(x) ?: "-", b(Portfolio.confirmed(x)), dh?.toString() ?: "-", Portfolio.heldLabel(dh), Portfolio.cagr(x, today)?.let(::f) ?: "-", cu.code, b(cu.guessed), Invest.money(k.value, cu))
            })
            g["delHold"] = obj(db.deletingHoldings(hs.take(1).map { it.id }).first)
            g["rmWatch"] = obj(db.removingWatch(db.watchlist.map { it.id }).first)
            g["saveWatch"] = db.savingWatch(" nvda ", "New", "n", Instant.ofEpochSecond(0))?.let { obj(it.first) } ?: JsonPrimitive("nil")
            g["subOv"] = obj(db.settingSubOverride("billa", null))
            g["extra"] = obj(db.settingSavingsExtra(1234.567))
            g["delUp"] = obj(db.deletingUpcoming("u0"))
            for ((rg, nm) in listOf(HistoryCharts.Range.week to "week", HistoryCharts.Range.month to "month", HistoryCharts.Range.sixMonths to "6m", HistoryCharts.Range.year to "year")) {
                g["spend_$nm"] = rows(HistoryCharts.spending(rg, db.transactions, today).buckets.map { listOf(it.short, it.label, it.start, it.end, "${it.total}") })
            }
            HistoryCharts.cycles(db, today)?.let { cy ->
                g["cols"] = rows(cy.columns.map { listOf("${it.offset}", it.label, f(it.spent), "${it.income}", "${it.outflow}", f(it.saved), b(it.hasData)) })
                g["cmp"] = strs(cy.comparison.keys.map { k -> k + "=" + cy.comparison.series.getValue(k).joinToString(",") })
                g["verdict"] = JsonPrimitive(when (val v = cy.comparison.verdict) { is HistoryCharts.Verdict.Steady -> "${v.c} is holding steady."; is HistoryCharts.Verdict.Rose -> "${v.c} rose €${Money.num(v.a)} last cycle."; is HistoryCharts.Verdict.Fell -> "${v.c} fell €${Money.num(v.a)} last cycle."; null -> "-" })
                val amt = "€" + Money.num(abs(cy.keptTotal))
                g["kept"] = strs(listOf(b(cy.kept), if (cy.doneCount == 0) "-" else if (cy.keptTotal >= 0) "You kept $amt across your last ${cy.doneCount} complete cycles." else "You were $amt short across your last ${cy.doneCount} complete cycles."))
            }
            val ms = MerchantSpend.months(db.transactions, db.incomes, today)
            g["months"] = strs(ms.map { it.start })
            val gs = MerchantSpend.groups(HistoryCharts.period(ms[minOf(1, ms.size - 1)], db.transactions, db.incomes))
            val link = (db.transactions.take(2).map { Corrections.key(it.merchant) } + db.incomes.take(1).map { Corrections.key(it.label) }).toSet()
            val lp = db.debtLinkPreview(link); g["linkPreview"] = strs(listOf("${lp.first}", f(lp.second)))
            db.debts.firstOrNull()?.let { d ->
                val r0 = db.linkingSenders(link, d.id)
                g["linked"] = rows(listOf(listOf("${r0.second}"))); g["linkedStore"] = obj(r0.first); g["unlinked"] = obj(r0.first.unlinkingSender(link.minOrNull() ?: "", d.id))
            }
            g["tree"] = strs(listOf(0.0, 0.5, 1.0, 2.0, -1.0, 0.0625, h.h).map { "${TreeLayout.leavesShown(it)}" })
            g["catNext"] = strs(listOf(CustomCategories.nextColor(db)) + CustomCategories.dedupe(db).map { it.first + "=" + it.second })
            g["groups"] = rows(gs.map { listOf(it.key, it.label, f(it.spent), f(it.received), "${it.count}") })
            g["gorder"] = strs(MerchantSpend.spending(gs).map { it.key } + "|" + MerchantSpend.income(gs).map { it.key })
            g["ident"] = strs(db.transactions.map { val i = MerchantSpend.identity(it.merchant); i.key + "/" + i.label })
            for (k in w.keys + g.keys) {
                if (k == "saveWatch") { // a new row's id is random
                    fun scrub(e: JsonElement?) = (e as? JsonObject)?.let { o -> JsonObject(o + ("watchlist" to JsonArray((o["watchlist"] as? JsonArray).orEmpty().map { r -> JsonObject((r as JsonObject) - "id") }))) } ?: e
                    diff(scrub(w[k]), scrub(g[k]), "#$n.$k", bad); continue
                }
                diff(w[k], g[k], "#$n.$k", bad)
            }
        }
        println("modules differential: ${inputs.size} stores, ${bad.size} differences")
        assertEquals("${bad.size} differences:\n" + bad.take(32).joinToString("\n") { it.take(280) }, 0, bad.size)
    }

    @Test fun theRecapAnswersAsSwiftDoes() {
        val inputs = res("recap_inputs.json").jsonArray; val want = res("recap_swift.json").jsonArray
        assertEquals(inputs.size, want.size)
        val now = Instant.parse("2026-10-16T12:00:00Z")
        val bad = mutableListOf<String>()
        fun f(x: Double) = JSNumber.toFixed(x, 6)
        var closedAny = 0; var cardsTotal = 0; var surprises = 0; var harvests = 0
        for ((n, c) in inputs.withIndex()) {
            val o = c.jsonObject; val w = want[n].jsonObject
            val db = JadeDB.of(o["store"].toString().toByteArray())
            val today = CalendarDay.ofIso(o["today"]!!.jsonPrimitive.content)!!
            val seen = (o["seen"] as? JsonPrimitive)?.contentOrNull
            val closed = db.closingPastCycles(today, now)
            val g = linkedMapOf<String, JsonElement>()
            g["closed"] = JadeDB.json.parseToJsonElement(closed.plaintext.toString(Charsets.UTF_8)).jsonObject["cycle_history"] ?: JsonNull
            val h = closed.cycleHistory
            if (h.size > db.cycleHistory.size) closedAny++
            g["history"] = strs(h.map { it.start })
            val st = Recap.streak(h); g["streak"] = strs(listOf("${st.current}", "${st.best}", "${st.total}"))
            val code = closed.profile?.currency; val cur = Money.symbol(code)
            val p = Recap.pending(h, seen)
            g["pending"] = JsonPrimitive(p?.start ?: "-")
            if (p != null) {
                val cards = Recap.cards(p, h, closed.transactions, cur, "Jade")
                cardsTotal += cards.size; if (cards.any { it.kind == RecapCard.Kind.surprise }) surprises++
                g["cards"] = rows(cards.map { listOf(it.kind.name, it.label, it.big, it.tone.name, it.line, it.sub) })
                val hv = Recap.harvest(p, cur, code); if (hv != null) harvests++
                g["harvest"] = strs(hv?.let { listOf("${it.coins}", it.line) } ?: emptyList())
                val m = closed.savingMood(4, p.start, today).savingMood(2, p.start, today)
                g["mood"] = rows(m.moodLog.map { listOf(it.cycle, "${it.mood}", it.at) })
                g["checkin"] = JsonPrimitive(closed.recapCheckin(p.start) ?: "-")
            }
            diff(w, JsonObject(g), "#$n", bad)
        }
        println("recap differential: ${inputs.size} stores, closed in $closedAny, $cardsTotal cards, $surprises surprises, $harvests harvests, ${bad.size} differences")
        assertTrue("the fixture never exercised the cards: $closedAny $surprises $harvests", closedAny > 50 && surprises > 10 && harvests > 10)
        assertEquals("${bad.size} differences:\n" + bad.take(32).joinToString("\n") { it.take(280) }, 0, bad.size)
    }

    /** Refunds netting groceries and eating out to exactly zero: this store crashes the iOS build's Overview (Int(NaN) in Insights.generate). */
    @Test fun averagesThatCancelDoNotBreakTheWeeklyAllowance() {
        val json = """{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,"currency":"EUR"}],"transactions":[
            {"id":"a","date":"2026-09-05","amount":-20,"category":"groceries","merchant":"Billa"},{"id":"b","date":"2026-09-06","amount":20,"category":"eating_out","merchant":"Cafe"}]}"""
        val db = JadeDB.of(json.toByteArray())
        val avg = Insights.catAverages(db, CalendarDay(2026, 10, 16))
        assertEquals(0.0, avg["groceries"]!! + avg["eating_out"]!!, 0.0)
        val ins = Insights.generate(db, CalendarDay(2026, 10, 16))
        val weekly = ins.first { it.title == "Suggested weekly allowance" }
        assertTrue(weekly.body, !weekly.body.contains("NaN") && weekly.body.contains("€"))
    }

    @Test fun smallCategoriesMergeAtThreePercentExactly() {
        fun db(a: Double) = JadeDB.of("""{"profiles":[{"id":"p","income":9000,"invest_goal":0,"cycle_day":1}],"transactions":[
            {"id":"a","date":"2026-10-02","amount":1000,"category":"groceries","merchant":"B"},{"id":"b","date":"2026-10-02","amount":$a,"category":"gaming","merchant":"S"},
            {"id":"c","date":"2026-10-02","amount":$a,"category":"gifting","merchant":"F"}]}""".toByteArray())
        val day = CalendarDay(2026, 10, 16)
        assertEquals("3.5% each stays apart", 3, History.whereItGoes(db(39.0), 0, day)!!.slices.size)    // 39/1078 = 3.6%
        assertEquals("2.5% each merges", 2, History.whereItGoes(db(26.0), 0, day)!!.slices.size)          // 26/1052 = 2.5%
    }
}
