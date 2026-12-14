package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** The same cases as PackageATests.swift. */
class PackageATest {
    private fun db(profile: String, tx: String = "", banks: String = "", more: String = "") =
        JadeDB.of("""{"profiles":[{"id":"p","currency":"EUR",$profile}],"transactions":[$tx],"incomes":[],"bank_connections":[$banks]$more}""".toByteArray())
    private fun tx(id: String, date: String, amt: Double, cat: String) = """{"id":"$id","date":"$date","amount":$amt,"category":"$cat","merchant":"M"}"""

    @Test fun pantryActionWithAHugeDayCountDoesNotTrap() {
        for ((f, want) in listOf("1e30" to 120, "-1e30" to 1, "0" to 14, "7" to 7)) {
            val a = AIAction.parse("```json\n{\"action\":\"add_pantry_items\",\"items\":[{\"name\":\"Rice\",\"price\":2,\"freq_days\":$f}]}\n```", "€")
            if (a is AIAction.AddPantry) assertEquals(f, want, a.items[0].freqDays) else fail("no action for $f")
        }
    }

    @Test fun refundsThatCancelDoNotPrintGarbage() {
        for (g in listOf(-60.0, -59.99, -50.0)) {
            val rows = listOf("2026-08-10", "2026-09-10", "2026-10-10").flatMapIndexed { k, d -> listOf(tx("g$k", d, g, "groceries"), tx("e$k", d, 60.0, "eating_out")) }
            val ins = Insights.generate(db(""""income":2600,"invest_goal":300,"cycle_day":1""", rows.joinToString(",")), CalendarDay(2026, 11, 22))
            for (i in ins.filter { it.body.contains("/week") }) {
                assertFalse("$g: ${i.body}", i.body.contains("€-"))
                assertFalse("$g: ${i.body}", Regex("""\d{6,}""").containsMatchIn(i.body))
            }
        }
    }

    // X3 is gone with package B: the new-cycle reminder quotes no amount (PackageBTest)

    @Test fun shortFirstCycleWithFixedCostsIsNotOverOnDayOne() {
        val db = db(""""income":3000,"fixed_expenses":[{"label":"Rent","amount":1500}],"invest_goal":300,"cycle_day":1,"charts_include_fixed":true,"first_cycle_from":"2026-11-22"""")
        val today = CalendarDay.ofIso("2026-11-22")!!; val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val b = Budget.of(db.profile!!).sharing(bounds)
        val t = Cycle.totals(emptyList(), emptyList(), bounds, b, db.categoryKeys)
        assertTrue(bounds.share < 1)
        assertEquals(0.0, t.spent, 0.0)   // D-founder-24: planned rent is never a payment, blended or not
        assertTrue(b.viewBudget - t.spent >= 0)
    }

    @Test fun deletingACategoryMovesItsReceiptLinesToo() {
        val db = db(""""income":2000,"invest_goal":0,"cycle_day":1""", more = ""","custom_categories":[{"key":"gym_x","label":"Gym"}],"receipt_lines":[{"id":"l1","purchase_id":"p1","category":"gym_x","amount":10},{"id":"l2","purchase_id":"p1","category":"groceries","amount":5}]""")
        val o = kotlinx.serialization.json.Json.parseToJsonElement(db.deletingCategory("gym_x").plaintext.toString(Charsets.UTF_8)) as kotlinx.serialization.json.JsonObject
        val cats = (o["receipt_lines"] as kotlinx.serialization.json.JsonArray).map { ((it as kotlinx.serialization.json.JsonObject)["category"] as kotlinx.serialization.json.JsonPrimitive).content }
        assertEquals(listOf("other", "groceries"), cats)
    }

    @Test fun aNeverSyncedBankBesideASyncedOneIsStale() {
        val db = db(""""income":2000,"invest_goal":0,"cycle_day":1""", tx("t1", "2026-11-20", 10.0, "groceries"),
            """{"id":"a","bank_name":"A","last_synced":"2026-11-21T08:00:00Z"},{"id":"b","bank_name":"B"}""")
        val now = java.time.Instant.parse("2026-11-22T08:00:00Z")
        val both = Freshness.evaluate(db.transactions, db.bankConnections, now)
        assertEquals(Freshness.State.stale, both.state); assertEquals("B", both.bank)
        assertEquals(Freshness.State.fresh, Freshness.evaluate(db.transactions, listOf(db.bankConnections[0]), now).state)
    }

    @Test fun spendingExactlyTheBudgetIsNotOver() {
        val rows = listOf(tx("a", "2026-01-29", 30.0, "groceries"), tx("b", "2026-01-29", 30.0, "groceries"), tx("c", "2026-01-30", 30.0, "groceries"), tx("d", "2026-01-30", 26.13, "groceries"))
        val db = db(""""income":2000,"fixed_expenses":[{"label":"Rent","amount":800}],"invest_goal":0,"cycle_day":1,"first_cycle_from":"2026-01-29"""", rows.joinToString(","))
        val today = CalendarDay.ofIso("2026-01-30")!!; val bounds = CycleBounds.offset(0, db.cycleRule, today)
        val b = Budget.of(db.profile!!).sharing(bounds)
        assertFalse(Insights.generate(db, today).any { it.level == Insight.Level.bad && it.icon == "alert" })
        assertEquals("under", Recap.close(bounds, db.transactions, emptyList(), b, db.categoryKeys, java.time.Instant.now())?.verdict)
    }

    @Test fun reconnectKeepsTheRenewedAccountsRow() {
        val db = db(""""income":2000,"invest_goal":0,"cycle_day":1""", banks = """{"id":"c1","session_id":"old","account_uid":"u1","bank_name":"Erste","iban_masked":"AT12 •••• 3456","valid_until":"2026-11-25T00:00:00Z"},{"id":"c2","session_id":"other","account_uid":"u9","bank_name":"Bawag","iban_masked":"AT99 •••• 0001"}""")
        val fresh = kotlinx.serialization.json.Json { ignoreUnknownKeys = true }.decodeFromString(kotlinx.serialization.builtins.ListSerializer(BankConnection.serializer()),
            """[{"session_id":"new","account_uid":"u2","bank_name":"Erste","iban_masked":"AT12 •••• 3456","valid_until":"2027-02-22T00:00:00Z"}]""")
        val after = db.upserting(fresh, null, renewing = "old").bankConnections
        assertEquals(2, after.size)
        val erste = after.first { it.bankName == "Erste" }
        assertEquals("c1", erste.id); assertEquals("new", erste.sessionId); assertEquals("u2", erste.accountUid)
        assertEquals("other", after.first { it.bankName == "Bawag" }.sessionId)
        assertEquals(3, db.upserting(fresh, null).bankConnections.size)   // without `renewing`, a second account, as before
    }

    @Test fun reconnectIsOfferedOnlyInTheLastWeek() {
        assertFalse(Consent(Consent.State.warning, "Erste", "2026-12-01", 8).offersReconnect)
        assertTrue(Consent(Consent.State.warning, "Erste", "2026-12-01", 7).offersReconnect)
        assertTrue(Consent(Consent.State.expired, "Erste", "2026-11-01", -3).offersReconnect)
        assertFalse(Consent(Consent.State.expired, null, "2026-11-01", -3).offersReconnect)
    }

    @Test fun reconnectKeepsACardAccountsRowToo() {
        val db = db(""""income":2000,"invest_goal":0,"cycle_day":1""", banks = """{"id":"k1","session_id":"old","account_uid":"u1","bank_name":"Erste","account_name":"Card","currency":"EUR","account_type":"CARD"},{"id":"g1","session_id":"old","account_uid":"u3","bank_name":"Erste","iban_masked":"AT12 •••• 3456","account_name":"Giro"}""")
        val fresh = kotlinx.serialization.json.Json { ignoreUnknownKeys = true }.decodeFromString(kotlinx.serialization.builtins.ListSerializer(BankConnection.serializer()),
            """[{"session_id":"new","account_uid":"u2","bank_name":"Erste","account_name":"Card","currency":"EUR","account_type":"CARD"},{"session_id":"new","account_uid":"u4","bank_name":"Erste","iban_masked":"AT12 •••• 3456","account_name":"Giro"}]""")
        val after = db.upserting(fresh, null, renewing = "old").bankConnections
        assertEquals(2, after.size)
        assertEquals("new", after.first { it.id == "k1" }.sessionId)
        assertFalse(after.any { it.sessionId == "old" })
        val two = db(""""income":2000,"invest_goal":0,"cycle_day":1""", banks = """{"id":"k1","session_id":"old","account_uid":"u1","bank_name":"Erste","account_name":"Card","currency":"EUR","account_type":"CARD"},{"id":"k2","session_id":"old","account_uid":"u5","bank_name":"Erste","account_name":"Card","currency":"EUR","account_type":"CARD"}""")
        assertEquals(3, two.upserting(listOf(fresh[0]), null, renewing = "old").bankConnections.size)   // two fit: no guess
    }
}
