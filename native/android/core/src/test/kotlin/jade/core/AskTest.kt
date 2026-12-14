package jade.core

import java.io.File
import java.time.Instant
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** As AskActionsTests, AskContextTests, AskBarTests, ChatsTests. Context vectors come from the real JS. */
class AskTest {
    private fun db(p: String = """{"id":"p1","income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","fixed_expenses":[{"label":"Rent","amount":780}],"merchant_rules":{"billa":"groceries"}}""") = JadeDB.of("""{"profiles":[$p],"transactions":[],"pantry_items":[{"id":"x","name":"Rice"}]}""".toByteArray())
    private fun reply(j: String) = "Done.\n```json\n$j\n```"
    private fun parse(j: String) = AIAction.parse(reply(j), "€")
    private fun n(x: Number) = JsonPrimitive(x)

    @Test fun contextMatchesTheWebLineForLine() {
        val f = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "native/ios/JadeApp/Tests/JadeCoreTests/context_vectors.json") }.first { it.exists() || it.parentFile?.parentFile == null }
        val all = Json.parseToJsonElement(f.readText()).jsonArray
        assertTrue(all.size >= 9)
        for (s in all) { val o = s.jsonObject
            val store = buildJsonObject { put("profiles", JsonArray(listOf(o.getValue("profile")))); put("transactions", o.getValue("tx")); o["income"]?.let { put("incomes", it) }; o["custom"]?.let { put("custom_categories", it) } }
            val got = AskContext.build(JadeDB.of(store.toString().toByteArray()), CalendarDay.ofIso(o.getValue("today").jsonPrimitive.content)!!)!!.split("\n")
            val want = o.getValue("lines").jsonArray.map { it.jsonPrimitive.content }.filter { l -> AskContext.omittedLinePrefixes.none { l.startsWith(it) } }
            // Native diverges from the frozen web since 2026-12-14 (D-founder-24): no synthetic fixed-costs block, its own
            // standard category set (new labels, bills first, gambling/gaming legacy), so tie order and labels differ here.
            // and the plan, money-model and cycle lines are native's own ledger wording (checked in ledgerLines below)
            val name = o.getValue("name").jsonPrimitive.content
            val ledgerLine = { l: String -> listOf("User profile:", "User plan", "Chart setting:", "Money model:", "Cycle (", "CURRENT cycle (").any { l.startsWith(it) } }
            if (name in listOf("blended", "customAndTies")) { assertEquals(name, want.size, got.size); continue }
            assertEquals(name, want.filter { !ledgerLine(it) }, got.filter { !ledgerLine(it) })
            assertEquals(name, want.size, got.size)
        }
        assertNull(AskContext.build(JadeDB.of("{}".toByteArray()), CalendarDay.ofIso("2026-09-18")!!))
    }

    @Test fun guardrails() {
        val a = parse("""{"action":"update_profile","income":"2750.456","invest_goal":-5,"fixed_expenses":[{"label":"  Rent  ","amount":"812.5x"},{"label":"","amount":10},{"label":"Gym","amount":99999}]}""") as AIAction.UpdateProfile
        assertEquals(2750.46, a.fields.getValue("income").jsonPrimitive.content.toDouble(), 0.0); assertNull(a.fields["invest_goal"])
        val fx = a.fields.getValue("fixed_expenses").jsonArray.map { it.jsonObject }
        assertEquals(listOf("Rent", "Gym"), fx.map { it.getValue("label").jsonPrimitive.content }); assertEquals(listOf(812.5, 50000.0), fx.map { it.getValue("amount").jsonPrimitive.content.toDouble() })
        assertEquals(listOf("income €2750.46", "fixed costs: Rent €812.5, Gym €50000"), a.noted)
        assertNull(parse("""{"action":"update_profile","income":100000}""")); assertNull(parse("""{"action":"update_profile"}"""))
    }

    @Test fun holdingBounds() {   // D-security-11, the same cases as iOS AskActionsTests.holdingBounds
        assertNull(parse("""{"action":"add_holdings","items":[{"symbol":"VWCE","qty":1e30,"buy_price":98.5},{"symbol":"AAPL","qty":"1e999","buy_price":1}]}"""))
        val items = (parse("""{"action":"add_holdings","items":[{"symbol":"VWCE","qty":10,"buy_price":1e30,"current_price":"1e999"},{"symbol":"AAPL","qty":3,"buy_price":150}]}""") as AIAction.AddHoldings).items
        assertEquals(2, items.size); assertEquals(10_000_000.0, items[0].buyPrice, 0.0); assertEquals(10_000_000.0, items[0].currentPrice, 0.0)
        assertEquals(3.0, items[1].qty, 0.0); assertEquals(150.0, items[1].buyPrice, 0.0); assertEquals(150.0, items[1].currentPrice, 0.0)
    }

    @Test fun emptyFixedNeverWipes() {   // D-security-11: fixed_expenses REPLACES the list, so empty or unusable is never applied
        assertNull(parse("""{"action":"update_profile","fixed_expenses":[]}""")); assertNull(parse("""{"action":"update_profile","fixed_expenses":[{"label":"","amount":5}]}"""))
        val a = parse("""{"action":"update_profile","income":2900,"fixed_expenses":[]}""") as AIAction.UpdateProfile
        assertNull(a.fields["fixed_expenses"]); assertEquals(2900.0, a.fields.getValue("income").jsonPrimitive.content.toDouble(), 0.0); assertEquals(listOf("income €2900"), a.noted)
    }

    @Test fun nothingToDo() {
        assertNull(AIAction.parse("Just prose.", "€")); assertNull(AIAction.parse("```json\n{not json\n```", "€"))
        for (j in listOf("""{"action":"launch_rocket"}""", """{"action":"add_watchlist","items":[]}""", """{"action":"add_holdings","items":[]}""", """{"action":"add_pantry_items","items":[]}""")) assertNull(j, parse(j))
    }

    @Test fun toggles() {
        assertEquals(AIAction.ChartsIncludeFixed(true), parse("""{"action":"set_charts_include_fixed","enabled":"true"}"""))
        assertEquals(AIAction.ChartsIncludeFixed(false), parse("""{"action":"set_charts_include_fixed","enabled":1}"""))
        assertEquals(AIAction.SalaryTiming(null), parse("""{"action":"set_salary_timing","timing":"weekly"}"""))
        assertEquals("You’re fine, mostly.", AskReply.prose("You’re fine — mostly.\n```json\n{\"action\":\"x\"}\n```\n"))
    }

    @Test fun anAppliedChangeWritesTheFieldAndItsLog() {
        val out = AskActions.apply(parse("""{"action":"update_profile","income":2900}""")!!, "I got a raise to 2900", db())
        assertEquals(2900.0, out.db.profile!!.income, 0.0)
        val c = out.entry!!.changes.single(); assertEquals("income", c.field)
        assertEquals(out.entry!!.id, out.db.aiLog.first().id); assertEquals(mapOf("billa" to "groceries"), out.db.profile!!.merchantRules)
        assertTrue("Rice" in out.db.plaintext.toString(Charsets.UTF_8))
        assertEquals("✓ Updated your profile: income €2900. New discretionary budget: €1820.00/cycle.", out.note)
        assertEquals("Monthly income (€): €2600 → €2900", AskActions.diffLine(c, "€"))
    }

    @Test fun aNoOpOffersNoUndo() {
        val out = AskActions.apply(parse("""{"action":"update_profile","income":2600}""")!!, "q", db())
        assertNull(out.entry); assertTrue(out.db.aiLog.isEmpty())
    }

    @Test fun undoRestoresEveryValue() {
        val start = db()
        val out = AskActions.apply(parse("""{"action":"update_profile","income":3000,"fixed_expenses":[{"label":"Rent","amount":800},{"label":"Gym","amount":40}]}""")!!, "q", start)
        assertEquals(2, out.entry!!.changes.size)
        val (back, note) = AskActions.revert(out.entry!!.id, out.db)
        assertEquals(start.profile, back.profile); assertEquals("reverted", back.aiLog.first().status); assertEquals("Reverted. Monthly income (€) is back to €2600.", note)
        assertThrows(StoreWriteError::class.java) { AskActions.revert(out.entry!!.id, back) }
        val salary = AskActions.apply(AIAction.SalaryTiming("month_end"), "q", start)
        assertEquals("month_end", salary.db.profile!!.salaryTiming)
        val undone = AskActions.revert(salary.entry!!.id, salary.db).first
        assertNull(undone.profile!!.salaryTiming); assertEquals(JsonNull, undone.profileValues(listOf("salary_timing")).getValue("salary_timing"))
    }

    @Test fun formats() {
        val v = JsonArray(listOf(JsonObject(mapOf("label" to JsonPrimitive("Rent"), "amount" to n(780)))))
        assertEquals("Rent €780", AskActions.format(v, "fixed_expenses", "€"))
        assertEquals("any time in the cycle", AskActions.format(JsonNull, "salary_timing", "€")); assertEquals("off", AskActions.format(JsonNull, "charts_include_fixed", "€"))
        assertEquals("—", AskActions.format(JsonNull, "income", "€")); assertEquals("on", AskActions.format(JsonPrimitive(true), "charts_include_fixed", "€"))
    }

    @Test fun ledgerLines() {
        val f = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "native/ios/JadeApp/Tests/JadeCoreTests/context_vectors.json") }.first { it.exists() || it.parentFile?.parentFile == null }
        val o = Json.parseToJsonElement(f.readText()).jsonArray.first().jsonObject
        val store = buildJsonObject { put("profiles", JsonArray(listOf(o.getValue("profile")))); put("transactions", o.getValue("tx")); o["income"]?.let { put("incomes", it) }; o["custom"]?.let { put("custom_categories", it) } }
        val got = AskContext.build(JadeDB.of(store.toString().toByteArray()), CalendarDay.ofIso(o.getValue("today").jsonPrimitive.content)!!)!!
        assertTrue(got.contains("NEVER subtracted from what happened")); assertTrue(got.contains("Left over = money in − bills − everyday"))
        assertTrue(!got.contains("budget,") && !got.contains("Discretionary cycle budget"))
        assertTrue(got.split("\n").filter { it.startsWith("Cycle (") || it.startsWith("CURRENT cycle (") }.all { it.contains("left over") })
    }

    @Test fun emptyState() {
        val d = JadeDB.of("""{"profiles":[{"income":2600,"invest_goal":300,"cycle_day":1,"currency":"EUR","fixed_expenses":[{"label":"Rent","amount":780}]}],"transactions":[{"id":"1","date":"2026-09-03","amount":400,"category":"eating_out","merchant":"X"},{"id":"2","date":"2026-09-04","amount":120,"category":"groceries","merchant":"Y"}]}""".toByteArray())
        val e = AskEmptyState.make(d, CalendarDay.ofIso("2026-09-10")!!)
        assertEquals("You’re €13 behind pace with 21 days left.", e.opener); assertEquals("Why is Eating out so high this cycle?", e.questions.first())
        assertEquals(listOf("My salary arrives at the end of the month", "Update my income or fixed costs"), e.tasks)   // D-founder-24: no fixed-costs switch
        assertFalse(AskEmptyState.make(JadeDB.of("{}".toByteArray()), CalendarDay.ofIso("2026-09-10")!!).hasData)
    }

    private val merchants = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":300,"cycle_day":1,"merchant_rules":{"playpadel":"other"}}],"transactions":[{"id":"a","date":"2026-10-02","amount":20,"category":"other","merchant":"PlayPadel Wien"},{"id":"b","date":"2026-10-09","amount":20,"category":"shopping","merchant":"PLAYPADEL WIEN"},{"id":"c","date":"2026-10-09","amount":9,"category":"groceries","merchant":"BILLA"}],"custom_categories":[{"key":"padel","label":"Padel"}]}""".toByteArray())

    @Test fun recategorizeAndUndo() {
        val a = AIAction.parse("Done.\n```json\n{\"action\":\"recategorize_merchant\",\"merchant\":\"PlayPadel Wien\",\"category\":\"fitness\"}\n```", "€")!!
        assertEquals(AIAction.Recategorize("PlayPadel Wien", "fitness"), a)
        val out = AskActions.apply(a, "padel is fitness", merchants)
        assertEquals("✓ Moved 2 transactions from PlayPadel Wien to Gym & memberships. Future imports from it land there too.", out.note)
        assertEquals(listOf("fitness", "fitness", "groceries"), out.db.transactions.map { it.category })
        assertEquals("PlayPadel Wien: Other, Shopping → Gym & memberships", AskActions.diffLine(out.entry!!.changes[0], "€"))
        val (back, note) = AskActions.revert(out.entry!!.id, out.db)
        assertEquals(listOf("other", "shopping", "groceries"), back.transactions.map { it.category })
        val k = Corrections.key("PlayPadel Wien")
        assertEquals("fitness", out.db.profile!!.merchantRules!![k]); assertNull(back.profile!!.merchantRules!![k]); assertEquals("other", back.profile!!.merchantRules!!["playpadel"])
        assertEquals("Reverted. PlayPadel Wien is back where it was.", note); assertEquals("reverted", back.aiLog.first().status)
    }

    @Test fun recategorizeEdges() {
        val bad = AskActions.apply(AIAction.Recategorize("PlayPadel", "sports"), "q", merchants)
        assertEquals("I tried to recategorize but \"sports\" is not a category.", bad.note); assertNull(bad.entry); assertTrue(bad.db.plaintext.contentEquals(merchants.plaintext))
        assertEquals("No transactions found for Hofer.", AskActions.apply(AIAction.Recategorize("Hofer", "groceries"), "q", merchants).note)
        assertEquals(2, AskActions.apply(AIAction.Recategorize("PlayPadel Wien", "padel"), "q", merchants).db.transactions.count { it.category == "padel" })
    }

    @Test fun modulePantryHoldingsWatchUndo() {
        val start = db()
        val m = AskActions.apply(parse("""{"action":"enable_module","module":"shop"}""")!!, "q", start)
        assertTrue("shop" in m.db.enabledModules); assertEquals("✓ Smart Shop tab enabled. Find it under Money.", m.note)
        assertFalse("shop" in AskActions.revert(m.entry!!.id, m.db).first.enabledModules)
        assertNull(parse("""{"action":"enable_module","module":"nope"}"""))
        val p = AskActions.apply(parse("""{"action":"add_pantry_items","items":[{"name":"Milk","price":900,"freq_days":0},{"name":""}]}""")!!, "q", start, today = CalendarDay.ofIso("2026-10-20")!!)
        assertEquals(listOf("Rice", "Milk"), p.db.pantry.map { it.name }); assertEquals(500.0, p.db.pantry.last().price, 0.0); assertEquals(14, p.db.pantry.last().freqDays); assertEquals("🛒", p.db.pantry.last().emoji)
        assertTrue("shop" in p.db.enabledModules)
        val pb = AskActions.revert(p.entry!!.id, p.db).first; assertEquals(listOf("Rice"), pb.pantry.map { it.name }); assertFalse("shop" in pb.enabledModules)
        val h = AskActions.apply(parse("""{"action":"add_holdings","items":[{"symbol":"vwce.de.long","qty":2,"buy_price":100},{"symbol":"X"}]}""")!!, "q", start)
        assertEquals(listOf("VWCE.DE."), h.db.holdings.map { it.symbol }); assertEquals(100.0, h.db.holdings[0].currentPrice, 0.0)
        assertTrue(AskActions.revert(h.entry!!.id, h.db).first.holdings.isEmpty())
        val w = AskActions.apply(parse("""{"action":"add_watchlist","items":[{"symbol":"aapl","name":"Apple","note":"n"}]}""")!!, "q", start)
        val w2 = AskActions.apply(parse("""{"action":"add_watchlist","items":[{"symbol":"AAPL","name":"New","note":"m"},{"symbol":"nvda"}]}""")!!, "q", w.db)
        assertEquals(setOf("AAPL", "NVDA"), w2.db.watchlist.map { it.symbol }.toSet())
        val wb = AskActions.revert(w2.entry!!.id, w2.db).first.watchlist; assertEquals(listOf("Apple"), wb.map { it.name }); assertEquals("n", wb[0].note)
    }

    private val index = AskBar.SearchIndex(listOf("BILLA DANKT 1234", "Cafe Central Wien", "Spotify AB", "Betriebskosten Hausverwaltung"), listOf("groceries", "eating_out", "subscriptions", "Residence permit"))
    private fun route(s: String) = AskBar.route(s, index)

    @Test fun routing() {
        assertEquals(AskBar.Route.noMatch, route("Thanks")); for (s in listOf("Thanks", "yes do it", "billa")) assertEquals(AskBar.Route.ask, AskBar.route(s, index, true)); assertEquals(AskBar.Route.empty, AskBar.route("   ", index, true))
        for (s in listOf("billa", "Cafe Central", "SPOTIFY", "groceries", "eating out", "subscr", "residence permit", "12.50", "12,50", "€12", "12 €", "1.234,56", "2026-09-03", "03.09.", "3.9.2026", "September", "sept 2026", "März")) assertEquals(s, AskBar.Route.search, route(s))
        for (s in listOf("Why is groceries so high", "billa?", "how much did I spend", "Set a weekly limit for eating out", "move what's left to savings", "Warum ist Billa so teuer", "wie viel habe ich ausgegeben", "setze ein Limit für Lebensmittel", "why billa", "I think I spent too much on takeaway lately")) assertEquals(s, AskBar.Route.ask, route(s))
        for (s in listOf("bet", "coffee", "hofer", "show me hofer")) assertEquals(s, AskBar.Route.noMatch, route(s))
        assertEquals(1234.56, AskBar.amount("1.234,56")!!, 0.0); assertEquals(12.5, AskBar.amount("12,5")!!, 0.0); assertEquals(1234.0, AskBar.amount("1,234")!!, 0.0); assertNull(AskBar.amount("12 coffees"))
    }

    @Test fun searchResults() {
        val d = JadeDB.of("""{"transactions":[{"id":"1","date":"2026-09-03","amount":12.5,"category":"groceries","merchant":"BILLA DANKT 1234"},{"id":"2","date":"2026-08-20","amount":30,"category":"eating_out","merchant":"Cafe Central"},{"id":"3","date":"2026-09-10","amount":9.99,"category":"subscriptions","merchant":"Spotify"},{"id":"4","date":"2025-09-03","amount":12.5,"category":"other","merchant":"Trafik"}]}""".toByteArray())
        fun ids(q: String) = AskBar.results(q, d).map { it.id }
        assertEquals(listOf("1"), ids("billa")); assertEquals(listOf("2"), ids("eating out")); assertEquals(listOf("3"), ids("subscr")); assertEquals(listOf("1", "4"), ids("12,50"))
        assertEquals(listOf("3", "1"), ids("2026-09")); assertEquals(listOf("1", "4"), ids("03.09.")); assertEquals(listOf("1"), ids("3.9.2026")); assertEquals(listOf("2"), ids("august")); assertEquals(listOf("4"), ids("sept 2025")); assertEquals(emptyList<String>(), ids(""))
    }

    private val chatDb = JadeDB.of("""{"profiles":[{"id":"p1","income":2600}],"transactions":[],"ai_log":[{"id":"a1"}]}""".toByteArray())
    private fun thread(id: String, updated: String = "2026-10-21T10:00:00Z", m: Int = 2) = ChatThread(id, "t", "2026-10-21T09:00:00Z", updated, (0 until m).map { ChatMessage(if (it % 2 == 0) "user" else "ai", "m$it") })

    @Test fun chats() {
        val t = thread("c1").let { it.copy(messages = it.messages + ChatMessage("ai", "Income set.", entryId = "a1") + ChatMessage("ai", "Offline.", isError = true)) }
        val after = chatDb.savingChat(t); assertEquals(listOf(t), after.chats)
        assertEquals(chatDb.rawObject["ai_log"], after.rawObject["ai_log"])
        var d = chatDb.savingChat(thread("old", "2026-10-20T08:00:00Z")).savingChat(thread("new", "2026-10-21T08:00:00Z")).savingChat(thread("old", "2026-10-22T08:00:00Z", 4))
        assertEquals(listOf("old", "new"), d.chats.map { it.id }); assertEquals(4, d.chats[0].messages.size)
        d = chatDb; for (i in 0 until 31) d = d.savingChat(thread("c$i", "2026-10-21T10:%02d:00Z".format(i)))
        assertEquals(30, d.chats.size); assertTrue(d.chats.none { it.id == "c0" })
        val long = d.savingChat(thread("long", "2026-10-22T00:00:00Z", 250)).chats.first { it.id == "long" }
        assertEquals(200, long.messages.size); assertEquals("m50", long.messages.first().text)
        assertEquals(listOf("b"), chatDb.savingChat(thread("a")).savingChat(thread("b")).deletingChat("a").chats.map { it.id })
        assertNull(chatDb.savingChat(null, null, listOf(ChatMessage("ai", "error"))))
        val t0 = Instant.ofEpochSecond(1_800_000_000); val q = listOf(ChatMessage("user", "Set my income to 2800"))
        val (d1, first) = chatDb.savingChat(null, null, q, t0)!!; assertEquals("Set my income to 2800", first.title)
        val (d2, second) = d1.savingChat(first.id, first.created, q + ChatMessage("ai", "Done.", entryId = "a1"), t0.plusSeconds(60))!!
        assertEquals(first.id, second.id); assertEquals(first.created, second.created); assertTrue(second.updated > first.updated); assertEquals(2, d2.chats.single().messages.size)
        assertEquals("why is billa so high", Chats.title("  why is\n billa   so high ")); assertEquals("a".repeat(42) + "…", Chats.title("a".repeat(50))); assertEquals("New chat", Chats.title("   "))
    }

    /** A fake model: flags the words it is told to, tokenising on what the vocabulary knows. */
    private fun tagger(vararg names: String): NameTagger {
        val words = listOf("[PAD]", "[UNK]", "[CLS]", "[SEP]") + "Miete an Rent to Hans Anna Huber Trapp Zahlung TRAPP HUBER trapp huber Hubert".split(" ")
        val vocab = words.withIndex().associate { it.value to it.index }; val want = names.mapNotNull { vocab[it] }.toSet()
        return NameTagger(vocab) { ids, mask -> Array(ids.size) { i -> FloatArray(9).also { it[if (mask[i] == 1L && ids[i].toInt() in want) 3 else 0] = 1f } } }
    }

    @Test fun theTaggerOnlyMarksThePersonWordsAtTheRightPlace() {
        val t = tagger("Trapp", "Huber")
        val text = "Miete an Trapp\nRent to Huber"
        assertEquals(listOf("Trapp", "Huber"), t.persons(text).map { text.substring(it) })
        assertEquals(listOf("TRAPP"), tagger("Trapp").persons("MIETE AN TRAPP").map { "MIETE AN TRAPP".substring(it) })   // no case signal: read title-cased too
        assertEquals(listOf("trapp"), tagger("Trapp").persons("miete an trapp").map { "miete an trapp".substring(it) })
        assertEquals(listOf("trapp"), tagger("Trapp").persons("Miete an trapp").map { "Miete an trapp".substring(it) })   // lowercase inside a sentence: the leak the device test caught
        assertTrue(tagger().persons("").isEmpty())
    }

    @Test fun aNameLongerThanOneWindowStillGetsRead() {
        val long = (List(200) { "Miete" } + "Trapp" + List(200) { "Miete" }).joinToString(" ")
        assertEquals(listOf("Trapp"), tagger("Trapp").persons(long).map { long.substring(it) })
    }

    @Test fun whatTheTaggerFindsIsMaskedAndAMerchantWordIsNot() {
        val t = tagger("Trapp", "Miete"); val m = Mask(null, listOf("Miete an Trapp"), tagger = t::persons)
        assertEquals("Miete an [Person 1]", m.mask("Miete an Trapp"))   // Miete is a banking word, whatever the model says
        assertEquals("Trapp", m.unmask("[Person 1]"))
        val listOnly = Mask(null, listOf("Miete an Trapp"))
        assertEquals("Miete an Trapp", listOnly.mask("Miete an Trapp"))
        val shop = JadeDB.of("""{"transactions":[{"id":"1","date":"2026-09-03","amount":5,"category":"other","merchant":"Trapp"}]}""".toByteArray())
        assertEquals("Trapp 5", Mask(shop, listOf("Trapp 5"), tagger = t::persons).mask("Trapp 5"))   // the user's own merchant stays readable
    }

    @Test fun askSendsOnlyMaskedTextAndBringsNamesBack() {
        val sent = arrayListOf<String>()
        val client = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.body!!); HttpReply(200, """{"text":"[Person 1] gets 700."}""") })
        val out = AskApi(client).ask("Rent to Trapp at AT61 1904 3002 3457 3201?", listOf(AskApi.Turn("user", "Trapp again")), "User profile: Miete an Trapp", null, tagger("Trapp")::persons)
        assertFalse(sent.single(), "Trapp" in sent.single()); assertFalse(sent.single(), "AT61" in sent.single()); assertTrue("[Person 1]" in sent.single()); assertEquals("Trapp gets 700.", out)
    }

    @Test fun aTaggerThatFailsSendsNothing() {
        val sent = arrayListOf<String>()
        val client = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.body!!); HttpReply(200, "{}") })
        assertThrows(IllegalStateException::class.java) { AskApi(client).ask("q?", emptyList(), "c", null, { throw IllegalStateException("model gone") }) }
        assertTrue(sent.isEmpty()); assertNotNull(client)
    }

    @Test fun aStatementLeavesMaskedAndComesBackSigned() {
        val sent = arrayListOf<String>()
        val c = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.url + r.body); HttpReply(200, """{"transactions":[{"date":"2026-03-14","merchant":"[Person 1]","amount":700,"direction":"out"},{"date":"2026-03-18","merchant":"GEHALT","amount":2600,"direction":"in"},{"date":"2026-03-19","merchant":"zero","amount":0,"direction":"out"}]}""") })
        val rows = StatementReader.parse(listOf("14.03. Miete an Trapp 700,00"), "AT", c, null, tagger("Trapp")::persons, CalendarDay.ofIso("2026-03-31")!!)
        assertTrue("parse-statement" in sent.single()); assertFalse(sent.single(), "Trapp" in sent.single()); assertTrue("Austria" in sent.single())
        assertEquals(listOf(listOf("Date", "Merchant", "Amount"), listOf("2026-03-14", "Trapp", "-700"), listOf("2026-03-18", "GEHALT", "2600")), rows)
        val p = StatementImport.preview(rows, StatementImport.Columns(0, 1, 2), signsKnown = true, db = JadeDB.of("{}".toByteArray()), today = CalendarDay.ofIso("2026-03-31")!!)
        assertEquals(listOf(false, true), p.rows.map { it.isCredit })
    }

    @Test fun statementEdges() {
        val t = CalendarDay.ofIso("2026-03-31")!!
        assertThrows(CloudError.Gate::class.java) { StatementReader.rows("""{"error":"gate","gate":{"reason":"upgrade","feature":"parse"}}""", t) }
        assertThrows(CloudError.Server::class.java) { StatementReader.rows("""{"transactions":[]}""", t) }
        assertThrows(CloudError.Decoding::class.java) { StatementReader.rows("nope", t) }
        assertEquals(3, StatementReader.batches(List(3) { "x".repeat(30_000) })?.size); assertNull(StatementReader.batches(List(5) { "x".repeat(30_000) }))
        assertEquals(listOf("2026-03-31"), StatementReader.rows("""{"transactions":[{"amount":5}]}""", t).drop(1).map { it[0] })
    }

    @Test fun aRepeatedLineShapeIsReadOnce() {
        var runs = 0; val vocab = listOf("[PAD]", "[UNK]", "[CLS]", "[SEP]", "Billa", "Dankt", "0").withIndex().associate { it.value to it.index }
        val t = NameTagger(vocab) { ids, _ -> runs++; Array(ids.size) { FloatArray(9).also { s -> s[0] = 1f } } }
        t.persons("BILLA DANKT 1\nBILLA DANKT 22\nBILLA DANKT 333")
        assertEquals(1, runs)
    }

    @Test fun askEnvelope() {
        fun call(reply: String) = AskApi(CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { HttpReply(200, reply) })).ask("q?", emptyList(), "c", null, { emptyList() })
        assertThrows(CloudError.Gate::class.java) { call("""{"error":"gate","gate":{"reason":"upgrade"}}""") }
        assertThrows(CloudError.Server::class.java) { call("""{"error":"no"}""") }
        assertThrows(CloudError.Decoding::class.java) { call("""{"text":"  "}""") }
        assertEquals(listOf("user", "ai"), AskApi.history(listOf(AskApi.Turn("user", "a"), AskApi.Turn("ai", "b"), AskApi.Turn("ai", " "))).map { it.role })
        assertEquals(1500, AskApi.history(listOf(AskApi.Turn("user", "x".repeat(2000)))).single().text.length)
    }

    @Test fun ocrBoxesBecomeRows() {
        val b = listOf(OcrLines.Box("-12,40", 400, 102, 120), OcrLines.Box("BILLA", 100, 100, 118), OcrLines.Box("01.10.", 10, 101, 119), OcrLines.Box("OMV", 100, 140, 158))
        assertEquals("01.10.  BILLA  -12,40\nOMV", OcrLines.join(b))
    }

    private fun row(id: String, m: String, a: Number, c: String = "other") = """{"id":"$id","date":"2026-10-03","merchant":"$m","amount":$a,"category":"$c"}"""
    private fun store(tx: String, p: String = "\"merchant_rules\":{}", inc: String = "") = JadeDB.of("""{"profiles":[{"id":"p","income":2600,"invest_goal":0,"cycle_day":1,$p}],"transactions":[$tx],"incomes":[$inc]}""".toByteArray())
    private val T = CalendarDay.ofIso("2026-10-20")!!

    @Test fun theAIFillsGapsAndKeepsTheUsersChoices() {
        val d = store(row("hand", "HOFER DANKT", 30, "household") + "," + row("new", "HOFER DANKT", 12), "\"merchant_rules\":{\"hofer dankt\":\"household\"}")
        val item = Categorize.pending(d).first { it.key == "hofer dankt" }
        val (out, sum) = Categorize.apply(listOf(Categorize.Result(item.i, "groceries", "expense")), listOf(item), d, T)
        assertEquals("household", out.transactions.first { it.id == "hand" }.category); assertEquals("groceries", out.transactions.first { it.id == "new" }.category)
        assertEquals("household", out.profile!!.merchantRules!!["hofer dankt"]); assertEquals(1, sum.categorised)
        val z = store(row("a", "ZORRO KEBAP", 9)); val zi = Categorize.pending(z).first()
        assertEquals("eating_out", Categorize.apply(listOf(Categorize.Result(zi.i, "eating_out", "expense")), listOf(zi), z, T).first.profile!!.merchantRules!!["zorro kebap"])
        val q = store(row("kept", "PAYPAL EUROPE", 20, "shopping") + "," + row("open", "PAYPAL EUROPE", 15)); val qi = Categorize.pending(q).first { it.key == "paypal europe" }
        val qo = Categorize.apply(listOf(Categorize.Result(qi.i, "other", "transfer")), listOf(qi), q, T).first
        assertTrue(qo.transactions.first { it.id == "kept" }.excluded != true); assertEquals(true, qo.transactions.first { it.id == "open" }.excluded)
    }

    @Test fun theClassifierFilesOldRowsFirstAndWritesNoRule() {
        val d = store(row("old", "WIEN ENERGIE GMBH", 80) + "," + row("mine", "WIEN ENERGIE GMBH", 70, "household") + "," + row("odd", "ZQX 7781", 5))
        val (o, n) = d.applyingClassifier(); assertEquals(1, n)
        assertEquals(listOf("utilities", "household", "other"), o.transactions.map { it.category }); assertTrue(o.profile!!.merchantRules.orEmpty().isEmpty())
    }

    @Test fun aBudgetedFixedCostIsAskedOnce() {
        val rent = "\"merchant_rules\":{},\"fixed_expenses\":[{\"label\":\"Rent\",\"amount\":780}]"
        val d = store(row("r", "Hausverwaltung Mueller", 780, "bills"), rent); val item = Categorize.pending(d).first { it.key == "hausverwaltung mueller" }
        assertTrue(Categorize.pending(d, billChecks = false).isEmpty())
        assertEquals(true, Categorize.apply(listOf(Categorize.Result(item.i, "other", "fixed")), listOf(item), d, T).first.transactions[0].excluded)
        val kept = Categorize.apply(listOf(Categorize.Result(item.i, "bills", "expense")), listOf(item), d, T).first
        assertEquals("bills", kept.transactions[0].category); assertTrue(Categorize.pending(kept).isEmpty())
        assertTrue(Categorize.pending(store(row("r", "WIEN ENERGIE GMBH", 80, "bills"))).isEmpty())
    }

    @Test fun badAnswersChangeNothing() {
        val d = store(row("a", "ZQX 7781", 9)); val items = Categorize.pending(d)
        val (o, s) = Categorize.apply(listOf(Categorize.Result(99, "groceries", "expense"), Categorize.Result(0, "made_up", "expense"), Categorize.Result(0, "groceries", "launch")), items, d, T)
        assertEquals("other", o.transactions[0].category); assertTrue(s.isEmpty)
        assertThrows(CloudError.Gate::class.java) { Categorize.parse("""{"error":"gate","gate":{"reason":"upgrade"}}""") }
        assertThrows(CloudError.Decoding::class.java) { Categorize.parse("""{"results":[{"i":"x"}]}""") }
    }

    @Test fun categorisingSendsNoPersonAndNeverWithoutTheTagger() {
        val sent = arrayListOf<String>()
        val c = CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { r -> sent.add(r.body!!); HttpReply(200, """{"results":[{"i":0,"category":"other","type":"reimbursement"}]}""") })
        val d = store("", inc = """{"id":"i1","date":"2026-10-03","label":"Trapp Hubert","amount":50}""")
        assertNull(Categorize.run(d, c, null, T)); assertTrue(sent.isEmpty())   // no tagger: nothing leaves
        val out = Categorize.run(d, c, tagger("Trapp", "Hubert")::persons, T)!!
        assertFalse(sent.single(), "Trapp" in sent.single()); assertFalse(sent.single(), "Hubert" in sent.single())
        assertEquals("repaid", out.first.transactions.single().kind); assertTrue(out.first.incomes.isEmpty()); assertEquals(1, out.second.credits[CreditKind.repaid])
        assertEquals("Jade sorted 1 paid back.", out.second.sentence("Jade"))
    }
}
