package jade.core

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** As BankRailTests.swift and BankSyncTests.swift, plus the envelope and the store guard Android adds. */
class BankTest {
    private fun db(json: String) = JadeDB.of(json.toByteArray())
    private val empty = db("""{"profiles":[],"custom_categories":[],"transactions":[],"incomes":[]}""")
    private val cacc = BankConnection(bankName = "Test Bank", accountType = "CACC")
    private fun row(merchant: String, amount: Double = -10.0, side: String = "DBIT", ext: String? = null, mcc: String? = null, date: String = "2026-09-01") = FetchedTransaction(ext, date, merchant, amount, "EUR", side, mcc)
    private fun plain(vararg r: FetchedTransaction, c: BankConnection = cacc, d: JadeDB = empty) = BankSync.plan(r.toList(), c, d, Classifier.of(d))

    @Test fun callbackParsing() {
        assertEquals(BankRail.Callback.Code("abc-123"), BankRail.parse("com.karan.finly://bank-callback?code=abc-123&state=xyz"))
        assertEquals(BankRail.Callback.Denied("User cancelled"), BankRail.parse("com.karan.finly://bank-callback?error=access_denied&error_description=User%20cancelled"))
        assertEquals(BankRail.Callback.Denied("server_error"), BankRail.parse("com.karan.finly://bank-callback?code=abc&error=server_error"))
        assertEquals(BankRail.Callback.Code("a+b"), BankRail.parse("com.karan.finly://bank-callback?code=a%2Bb"))
        assertEquals(BankRail.Callback.Denied("User cancelled"), BankRail.parse("com.karan.finly://bank-callback?error=x&error_description=User+cancelled"))
        for (u in listOf("https://evil.example/bank-callback?code=a", "com.karan.finly://other?code=a", "com.karan.finly://bank-callback", "com.karan.finly://bank-callback?code=", "not a url %%"))
            assertEquals(u, BankRail.Callback.Invalid, BankRail.parse(u))
    }

    @Test fun onlyAFreshPendingConnectAccepts() {
        val t0 = 1_800_000_000_000L; val p = BankRail.PendingConnect("Bank", t0); val ok = "com.karan.finly://bank-callback?code=c"
        assertTrue(BankRail.accepts(ok, p, t0)); assertTrue(BankRail.accepts(ok, p, t0 + BankRail.PENDING_WINDOW_MS))
        assertFalse(BankRail.accepts(ok, null, t0)); assertFalse(BankRail.accepts(ok, p, t0 + BankRail.PENDING_WINDOW_MS + 1)); assertFalse(BankRail.accepts(ok, p, t0 - 5000))
        assertFalse(BankRail.accepts("com.karan.finly://other?code=c", p, t0)); assertFalse(BankRail.accepts("com.karan.finly://bank-callback", p, t0))
    }

    @Test fun trustFilterStaleForget() {
        assertTrue(BankRail.needsTrustScreen(emptyList())); assertFalse(BankRail.needsTrustScreen(listOf(cacc)))
        val banks = (0 until 40).map { BankListing("Bank $it", "AT", null) } + BankListing("Erste Bank", "AT", null)
        assertEquals(30, BankRail.filter(banks, "").size); assertEquals(listOf("Erste Bank"), BankRail.filter(banks, "  ERSTE ").map { it.name })
        val now = Instant.parse("2026-09-28T12:00:00Z")
        val fresh = BankConnection(bankName = "A", lastSynced = "2026-09-28T07:00:00.000Z"); val old = BankConnection(bankName = "B", lastSynced = "2026-09-27T00:00:00Z")
        assertFalse(BankRail.isStale(emptyList(), now)); assertTrue(BankRail.isStale(listOf(BankConnection(bankName = "A")), now)); assertFalse(BankRail.isStale(listOf(fresh, old), now)); assertTrue(BankRail.isStale(listOf(old), now))
        val a = BankConnection(id = "1", sessionId = "s1"); val b = BankConnection(id = "2", sessionId = "s1"); val c = BankConnection(id = "3", sessionId = "s2")
        assertNull(BankRail.sessionToForget("1", listOf(a, b, c))); assertEquals("s1", BankRail.sessionToForget("1", listOf(a, c))); assertNull(BankRail.sessionToForget("9", listOf(a)))
    }

    @Test fun gatesReadAsPlanFactsWithNoPrice() {
        val up = BankRail.message(CloudError.Gate(GateDenial("upgrade", "free", 0, "bank")), "Jade"); val lim = BankRail.message(CloudError.Gate(GateDenial("limit", "max", 0, "bank")), "Jade")
        assertTrue("paid plan" in up); assertTrue("limit" in lim)
        for (s in listOf(up, lim)) { assertFalse('€' in s); assertFalse("error" in s.lowercase()) }
    }

    @Test fun dateFromInUtc() {
        assertEquals("2026-08-28", BankSync.dateFrom("2026-09-04T10:00:00.000Z", 365, Instant.parse("2026-09-11T00:00:00Z")))
        assertEquals("2025-09-11", BankSync.dateFrom(null, 365, Instant.parse("2026-09-11T12:00:00Z")))
    }

    @Test fun classification() {
        assertEquals("groceries", plain(row("Zzz Unknown", mcc = "5411")).transactions[0].category)
        assertEquals("groceries", plain(row("Billa Dankt 123")).transactions[0].category)
        assertEquals("other", plain(row("Zzz Totally Unknown Co")).transactions[0].category)
        val taught = db("""{"profiles":[{"income":3000,"invest_goal":0,"cycle_day":1,"merchant_rules":{"billa":"gifting"}}],"custom_categories":[],"transactions":[],"incomes":[]}""")
        assertEquals("gifting", plain(row("Billa Dankt 123"), d = taught).transactions[0].category)
    }

    @Test fun creditsCardVersusOrdinaryAccount() {
        val card = plain(row("Bill Payment", 100.0, "CRDT"), c = BankConnection(bankName = "T", accountType = "CARD"))
        assertTrue(card.incomes.isEmpty()); card.transactions[0].let { assertEquals("other", it.category); assertEquals(true, it.excluded); assertEquals("bank", it.source) }
        val inc = plain(row("Employer GmbH", 3000.0, "CRDT"))
        assertTrue(inc.transactions.isEmpty()); assertEquals("Employer GmbH", inc.incomes[0].label); assertEquals(3000.0, inc.incomes[0].amount, 0.0)
    }

    @Test fun dedupe() {
        val ex = db("""{"profiles":[],"custom_categories":[],"transactions":[{"id":"t1","date":"2026-08-01","amount":-5,"category":"other","merchant":"A","source":"bank","external_id":"ext-1"},{"id":"t2","date":"2026-08-01","amount":-5,"category":"other","merchant":"B","external_id":"ext-2"}],"incomes":[]}""")
        assertEquals(listOf("ext-2"), plain(row("A again", -5.0, ext = "ext-1"), row("B again", -5.0, ext = "ext-2"), d = ex).transactions.map { it.externalId })
        val manual = db("""{"profiles":[],"custom_categories":[],"transactions":[{"id":"t1","date":"2026-09-01","amount":-12.5,"category":"groceries","merchant":"Spar"}],"incomes":[]}""")
        assertTrue(plain(row("  spar  ", -12.50), d = manual).transactions.isEmpty())
        val income = db("""{"profiles":[],"custom_categories":[],"transactions":[],"incomes":[{"id":"i1","date":"2026-09-02","amount":50,"label":"Employer"}]}""")
        assertTrue(plain(row("Employer", 50.0, "CRDT", date = "2026-09-02"), d = income).incomes.isEmpty())
        // B14 (Karan 2026-12-14): two identical fetched rows without an id are two payments; a re-sync adds none
        val same = row("Same Merchant", -20.0)
        val two = plain(same, same); assertEquals(2, two.transactions.size)
        val stored = JadeDB.empty().inserting(two.transactions, emptyList(), null)
        assertTrue(plain(same, same, d = stored).transactions.isEmpty())
        assertEquals(1, plain(same, same, same, d = stored).transactions.size)
    }

    private val two = """{"profiles":[],"custom_categories":[],"transactions":[],"incomes":[],"bank_connections":[{"id":"conn-1","account_uid":"acct-1","bank_name":"Bank One","account_type":"CACC"},{"id":"conn-2","account_uid":"acct-2","bank_name":"Bank Two","account_type":"CACC"}]}"""
    private val at = Instant.parse("2026-09-11T00:00:00Z")

    @Test fun aLaterFailureKeepsTheEarlierConnection() {
        val calls = arrayListOf<String>(); var saved = 0; var cur = db(two)
        val (out, o) = BankSync.run(cur, { uid, _ -> calls.add(uid); if (uid == "acct-2") throw CloudError.Server("boom"); listOf(row("Coffee", -5.0)) }, "u1", 365, now = { at }) { f -> f(cur).also { cur = it; saved++ } }
        assertEquals(1, o.connectionsSynced); assertEquals(1, o.addedTransactions); assertEquals(listOf("Bank Two: boom"), o.failures); assertEquals(1, out.transactions.size)
        assertTrue(out.bankConnections.first { it.id == "conn-1" }.lastSynced != null); assertNull(out.bankConnections.first { it.id == "conn-2" }.lastSynced)
        assertEquals(1, saved); assertEquals(listOf("acct-1", "acct-2"), calls)
    }

    @Test fun aGateStopsTheRunBeforeTheNextFetch() {
        val calls = arrayListOf<String>(); var saved = 0; var cur = db(two)
        val (out, o) = BankSync.run(cur, { uid, _ -> calls.add(uid); throw CloudError.Gate(GateDenial("upgrade", "free", 0, "bank")) }, "u1", 365, now = { at }) { f -> f(cur).also { cur = it; saved++ } }
        assertEquals(0, o.connectionsSynced); assertEquals(listOf("gate: upgrade"), o.failures); assertTrue(out.transactions.isEmpty()); assertEquals(0, saved); assertEquals(listOf("acct-1"), calls)
    }

    /** Not in Swift: a row added while the bank answers survives, and dedupes against what is there NOW. */
    @Test fun aRowAddedDuringTheFetchIsNotOverwritten() {
        val one = """{"profiles":[],"custom_categories":[],"transactions":[],"incomes":[],"bank_connections":[{"id":"c","account_uid":"a","bank_name":"B","account_type":"CACC"}]}"""
        var cur = db(one)
        val (out, _) = BankSync.run(cur, { _, _ ->
            cur = cur.inserting(listOf(NewTransaction("2026-09-01", "By Hand", -3.0, "other", "manual")), emptyList(), null)
            listOf(row("Bank Row", -9.0), row("By Hand", -3.0))
        }, "u", 365, now = { at }) { f -> f(cur).also { cur = it } }
        assertEquals(setOf("By Hand", "Bank Row"), out.transactions.map { it.merchant }.toSet()); assertEquals(2, out.transactions.size)
    }

    private fun api(reply: String) = BankApi(CloudClient(SupabaseConfig("https://x.supabase.co", "k"), InMemorySessionStore(CloudSession("a", "r", Long.MAX_VALUE, "u")), { HttpReply(200, reply) }))

    @Test fun theEnvelope() {
        try { api("""{"error":"gate","gate":{"reason":"upgrade","tier":"free","remaining":0,"feature":"bank"}}""").listBanks("AT"); fail() } catch (e: CloudError.Gate) { assertEquals("upgrade", e.denial.reason); assertEquals("free", e.denial.tier) }
        try { api("""{"error":"nope"}""").listBanks("AT"); fail() } catch (e: CloudError.Server) { assertEquals("nope", e.message) }
        try { api("""{"banks":[{"country":"AT"}]}""").listBanks("AT"); fail() } catch (_: CloudError.Decoding) {}
        try { api("""{"url":"com.evil://x"}""").connect("B", "AT", "https://r"); fail() } catch (_: CloudError.Decoding) {}
        assertEquals(listOf(BankListing("Erste", "AT", null)), api("""{"banks":[{"name":"Erste","country":"AT","logo":null}]}""").listBanks("AT"))
    }

    @Test fun mccArrivesAsStringOrNumber() {
        val rows = api("""{"from":"x","transactions":[{"external_id":null,"date":"2026-09-01","merchant":"M","amount":-1.5,"currency":"EUR","side":"DBIT","mcc":5411},{"date":"2026-09-01","merchant":"N","amount":2,"side":"CRDT","mcc":"5812","booking_date":"2026-09-03"},{"date":"2026-09-01","merchant":"O","amount":2,"side":"CRDT","mcc":null}]}""").fetchTransactions("a", "2026-01-01")
        assertEquals(listOf("5411", "5812", null), rows.map { it.mcc }); assertEquals("2026-09-03", rows[1].bookingDate)
        try { api("""{"transactions":[{"date":"d","merchant":"M","amount":"1","side":"DBIT"}]}""").fetchTransactions("a", "x"); fail() } catch (_: CloudError.Decoding) {}
    }

    @Test fun balancesLandOnTheirAccountAndANullKeepsTheCache() {
        val b = api("""{"balances":[{"account_uid":"acct-1","amount":12.5,"type":"CLBD","all":[{"type":"CLBD","amount":12.5,"cl":false}]},{"account_uid":"acct-2","amount":null}]}""").balances(listOf("acct-1", "acct-2"))
        val out = db(two).settingBalances(b, at)
        val a = Savings.accounts(out); assertEquals(12.5, a.first { it.accountUid == "acct-1" }.balance!!, 0.0); assertNull(a.first { it.accountUid == "acct-2" }.balance)
        assertEquals(12.5, Savings.accounts(out.settingBalances(listOf(FetchedBalance("acct-1", null, null, null, emptyList())), at)).first { it.accountUid == "acct-1" }.balance!!, 0.0)
    }
}
