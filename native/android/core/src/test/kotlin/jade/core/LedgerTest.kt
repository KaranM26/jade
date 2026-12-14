package jade.core

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * D-founder-24 (2026-12-14): the money model is plain bookkeeping. These pin the worked example in
 * product/journeys/all-flows/index.html section 1.5: In 2000, Bills 860, Everyday 350, Left over 790;
 * internet (40) still to come; with a savings goal of 300, free to spend 450. As LedgerTests.swift.
 */
class LedgerTest {
    private val today = CalendarDay(2026, 11, 20)
    private fun tx(id: String, date: String, m: String, a: Double, c: String) = Transaction(id, date, a, c, m)
    private fun inc(date: String, a: Double) = IncomeEntry("i$date", date, a, label = "Salary")
    private val profile = Profile(2000.0, 0.0, 1, listOf(FixedExpense("Rent", 800.0), FixedExpense("Gym", 60.0)))
    private val october = listOf(tx("o1", "2026-10-02", "Miete", 800.0, "housing"), tx("o2", "2026-10-03", "Fitinn", 60.0, "fitness"), tx("o3", "2026-10-18", "Magenta", 40.0, "phone_internet"))
    private val november = listOf(tx("n1", "2026-11-02", "Miete", 800.0, "housing"), tx("n2", "2026-11-03", "Fitinn", 60.0, "fitness"),
        tx("n3", "2026-11-05", "Billa", 150.0, "groceries"), tx("n4", "2026-11-09", "Figlmüller", 200.0, "eating_out"))
    private fun model(p: Profile = profile, tx: List<Transaction> = october + november, income: List<IncomeEntry> = listOf(inc("2026-11-01", 2000.0))) =
        OverviewModel(p, tx, income, emptyList(), today, Instant.now(), 12)

    @Test fun theWorkedExample() {
        val l = model().ledger
        assertTrue(l.moneyIn == 2000.0 && !l.inIsExpected)
        assertTrue(l.bills == 860.0 && l.everyday == 350.0 && l.out == 1210.0)
        assertEquals(790.0, l.leftOver, 0.0)
        assertEquals(listOf(Ledger.Due("Magenta", 40.0)), l.stillToCome)
        assertNull(l.freeToSpend)
    }

    @Test fun theSetupPlanIsNeverSubtracted() { assertEquals(790.0, model().remaining, 0.0) }

    @Test fun aSavingsGoalAddsTheFreeToSpendLine() {
        val p = profile.copy(investGoal = 300.0)
        assertEquals(450.0, model(p).ledger.freeToSpend!!, 0.0)
        assertEquals(790.0, model(p).remaining, 0.0)
    }

    @Test fun aCategoryCanBeMovedBetweenBillsAndEveryday() {
        val l = model(profile.copy(categoryGroups = mapOf("eating_out" to "bills", "fitness" to "everyday"))).ledger
        assertTrue(l.bills == 1000.0 && l.everyday == 210.0 && l.leftOver == 790.0)
    }

    @Test fun beforePaydayTheExpectedPayStandsIn() {
        val l = model(tx = october, income = emptyList()).ledger
        assertTrue(l.inIsExpected && l.moneyIn == 2000.0 && l.leftOver == 2000.0)
    }

    @Test fun tiesInStillToComeAreDeterministic() {
        val a = listOf(tx("a", "2026-10-02", "Zeta", 10.0, "bills"), tx("b", "2026-10-03", "Alpha", 10.0, "bills"))
        assertEquals(listOf("Alpha", "Zeta"), model(tx = a, income = emptyList()).ledger.stillToCome.map { it.name })
    }

    @Test fun legacyCategoriesStillCount() {
        val l = model(tx = listOf(tx("g", "2026-11-04", "Steam", 25.0, "gaming"))).ledger
        assertTrue(l.everyday == 25.0 && l.leftOver == 1975.0)
        assertTrue("gaming" !in Categories.builtIn && "gaming" in Categories.counted)
    }

    @Test fun defaultGroups() {
        for (k in listOf("housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills")) assertEquals(k, Categories.Group.BILLS, Categories.group(k))
        for (k in listOf("groceries", "eating_out", "transport", "shopping", "health", "fun", "travel", "gifting", "household", "cash", "other", "credit_card", "kids_custom")) assertEquals(k, Categories.Group.EVERYDAY, Categories.group(k))
    }

    @Test fun billsAreSplitIntoTheStandardSet() {
        val c = Classifier()
        assertEquals("housing", c.classify("Miete Oktober")); assertEquals("utilities", c.classify("WIEN ENERGIE GMBH"))
        assertEquals("phone_internet", c.classify("A1 Telekom Austria")); assertEquals("insurance", c.classify("UNIQA Versicherung"))
        assertEquals("bills", c.classify("Entgelt Gehaltskonto Raiffeisen"))   // a bank fee stays Other bills
    }

    @Test fun onlyAChangeFromTheDefaultIsStored() {
        val db = JadeDB.of("""{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}]}""".toByteArray())
        val a = db.settingCategoryGroup("utilities", Categories.Group.EVERYDAY)
        assertEquals(mapOf("utilities" to "everyday"), a.profile?.categoryGroups)
        val b = a.settingCategoryGroup("utilities", Categories.Group.BILLS)
        assertNull(b.profile?.categoryGroups)
        val c = b.settingCategoryGroup("debt_repayments", Categories.Group.EVERYDAY).settingCategoryGroup("eating_out", Categories.Group.BILLS)
        assertEquals(mapOf("debt_repayments" to "everyday", "eating_out" to "bills"), c.profile?.categoryGroups)
    }
}

/** M4 (Karan, 2026-12-14): a card bill counts until the card statement is in; own-account transfers never count. */
class MovedMoneyTest {
    private fun db(rows: List<String>) = JadeDB.of("""{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}],"transactions":[${rows.joinToString(",")}]}""".toByteArray())
    private fun row(id: String, d: String, m: String, a: Double, c: String = "other", batch: String, extra: String = "") =
        """{"id":"$id","date":"$d","merchant":"$m","amount":$a,"category":"$c","source":"import","created_at":"$batch"$extra}"""
    private val bill = row("bill", "2026-11-05", "Kreditkartenabrechnung Bank Austria", 300.0, batch = "b1")
    private fun JadeDB.t(id: String) = transactions.first { it.id == id }

    @Test fun aCardBillCountsUntilItsStatementIsIn() {
        val b = db(listOf(bill)).afterInsert(CalendarDay.today()).t("bill")
        assertTrue(b.excluded == null && b.category == "credit_card")
        val withCard = db(listOf(bill, row("c1", "2026-10-10", "Zara", 120.0, "shopping", "b2"), row("c2", "2026-10-20", "Ryanair", 180.0, "travel", "b2"))).afterInsert(CalendarDay.today())
        assertEquals(true, withCard.t("bill").excluded)
    }

    @Test fun purchasesThatDoNotAddUpLeaveTheBillCounted() {
        assertNull(db(listOf(bill, row("c1", "2026-10-10", "Zara", 120.0, "shopping", "b2"))).afterInsert(CalendarDay.today()).t("bill").excluded)
    }

    @Test fun feesAndInterestOnTheStatementStillMatch() {
        val purchases = listOf(row("c1", "2026-10-10", "Zara", 120.0, "shopping", "b2"), row("c2", "2026-10-20", "Ryanair", 180.0, "travel", "b2"))
        assertEquals(true, db(listOf(row("bill", "2026-11-05", "Kreditkartenabrechnung Bank Austria", 306.5, batch = "b1")) + purchases).afterInsert(CalendarDay.today()).t("bill").excluded)
        assertNull(db(listOf(row("bill", "2026-11-05", "Kreditkartenabrechnung Bank Austria", 340.0, batch = "b1")) + purchases).afterInsert(CalendarDay.today()).t("bill").excluded)
    }

    @Test fun aRefundOnTheCardIsNetted() {
        val d = db(listOf(bill, row("c1", "2026-10-10", "Zara", 170.0, "shopping", "b2"), row("c2", "2026-10-20", "Ryanair", 180.0, "travel", "b2"),
            row("r", "2026-10-22", "Zara", -50.0, "shopping", "b2", ",\"kind\":\"refund\""))).afterInsert(CalendarDay.today())
        assertEquals(true, d.t("bill").excluded)   // 170 + 180 - 50 = 300
    }

    @Test fun twoStatementsImportedTogetherEachMatchTheirBill() {
        val oct = row("bill0", "2026-10-05", "Kreditkartenabrechnung Bank Austria", 200.0, batch = "b1")
        val d = db(listOf(oct, bill, row("s1", "2026-09-08", "Spar", 80.0, "groceries", "b2"), row("s2", "2026-09-25", "OMV", 120.0, "transport", "b2"),
            row("c1", "2026-10-10", "Zara", 120.0, "shopping", "b2"), row("c2", "2026-10-20", "Ryanair", 180.0, "travel", "b2"))).afterInsert(CalendarDay.today())
        assertEquals(true, d.t("bill0").excluded); assertEquals(true, d.t("bill").excluded)
    }

    @Test fun theBankStatementItselfNeverCoversTheBill() {
        // payments in the bill's own import that happen to add up to it are bank spending, not the card statement
        val d = db(listOf(bill, row("k1", "2026-10-10", "Billa", 120.0, "groceries", "b1"), row("k2", "2026-10-20", "OMV", 180.0, "transport", "b1"))).afterInsert(CalendarDay.today())
        assertNull(d.t("bill").excluded)
    }

    @Test fun aBatchWithMoneyInIsABankStatementToo() {
        // oracle V4a: any income row in the same import marks it as the bank statement
        val d = JadeDB.of("""{"profiles":[{"income":2000,"invest_goal":0,"cycle_day":1}],"transactions":[$bill,${row("c1", "2026-10-10", "Zara", 120.0, "shopping", "b2")},${row("c2", "2026-10-20", "Ryanair", 180.0, "travel", "b2")}],"incomes":[{"id":"i","date":"2026-10-28","amount":100,"label":"Gehalt","created_at":"b2"}]}""".toByteArray()).afterInsert(CalendarDay.today())
        assertNull(d.t("bill").excluded)
    }

    @Test fun theUsersCountChoiceWins() {
        val d = db(listOf(row("bill", "2026-11-05", "Kreditkartenabrechnung Bank Austria", 300.0, batch = "b1", extra = ",\"excluded\":false"), row("c1", "2026-10-10", "Zara", 300.0, "shopping", "b2"))).afterInsert(CalendarDay.today())
        assertEquals(false, d.t("bill").excluded)
    }

    @Test fun ownTransfersAreMovedButPhoneTopUpsAreSpending() {
        val d = db(listOf(row("s", "2026-11-02", "Umbuchung auf Sparkonto", 300.0, batch = "b1"), row("t", "2026-11-03", "A1 Aufladung", 20.0, batch = "b1"))).afterInsert(CalendarDay.today())
        assertEquals(true, d.t("s").excluded); assertNull(d.t("t").excluded)
    }
}

/** B14 (Karan, 2026-12-14): two identical rows in one statement are two real payments. B12: a long name is matched on the 80 characters `commit` stores. */
class RepeatPaymentsTest {
    private val empty = JadeDB.of("""{"profiles":[{"id":"p","income":2000,"invest_goal":0,"cycle_day":1,"currency":"EUR"}]}""".toByteArray())
    private val today = CalendarDay(2026, 12, 14)
    private val twoCoffees = "Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n03.09.2026;Cafe Central;-3,50\n04.09.2026;BILLA DANKT 1234;-20,00\n"
    private fun preview(text: String, db: JadeDB): StatementImport.Preview { val rows = StatementImport.csv(text); return StatementImport.preview(rows, StatementImport.detect(rows), db = db, today = today) }
    private fun StatementImport.Preview.inc() = rows.map { it.included }

    @Test fun repeatInsideOneFile() {
        val p = preview(twoCoffees, empty)
        assertEquals(listOf(true, true, true), p.inc()); assertTrue(p.duplicateCount == 0 && p.repeatCount == 0)
        val (db, n) = StatementImport.commit(p, empty, today)
        assertTrue(n == 3 && db.transactions.count { it.merchant == "Cafe Central" } == 2)
    }

    @Test fun reimportAddsNothing() {
        val (db, _) = StatementImport.commit(preview(twoCoffees, empty), empty, today)
        val again = preview(twoCoffees, db)
        assertEquals(listOf(false, false, false), again.inc()); assertEquals(0, again.newCount)
    }

    @Test fun storedOneFileTwo() {
        val (db, _) = StatementImport.commit(preview("Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n", empty), empty, today)
        val p = preview(twoCoffees, db)
        assertEquals(listOf(false, true, true), p.inc())
        assertEquals(2, StatementImport.commit(p, db, today).first.transactions.count { it.merchant == "Cafe Central" })
    }

    @Test fun overlappingFiles() {
        val a = StatementImport.csv(twoCoffees)
        val b = StatementImport.csv("Buchungsdatum;Buchungstext;Betrag\n03.09.2026;Cafe Central;-3,50\n03.09.2026;Cafe Central;-3,50\n05.09.2026;Hofer;-8,10\n")
        val p = StatementImport.preview(listOf(StatementImport.Source(a, StatementImport.detect(a)), StatementImport.Source(b, StatementImport.detect(b))), empty, today)
        assertEquals(listOf(true, true, true, false, false, true), p.inc())
        assertEquals(listOf(false, false, false, true, true, false), p.rows.map { it.repeatInFile })
        val (db, n) = StatementImport.commit(p, empty, today)
        assertTrue(n == 4 && db.transactions.count { it.merchant == "Cafe Central" } == 2)
    }

    @Test fun repeatCredits() {
        val text = "Buchungsdatum;Buchungstext;Betrag\n28.09.2026;Lohn/Gehalt ALPENTECH GMBH;1.000,00\n28.09.2026;Lohn/Gehalt ALPENTECH GMBH;1.000,00\n29.09.2026;BILLA;-5,00\n"
        val p = preview(text, empty)
        assertTrue(p.rows.take(2).all { it.included })
        val (db, _) = StatementImport.commit(p, empty, today)
        assertEquals(0, preview(text, db).newCount)
    }

    @Test fun longNameReimport() {
        val long = "AMAZON EU S.A R.L., NIEDERLASSUNG DEUTSCHLAND MARCEL-BREUER-STR. 12 80807 MUENCHEN REF 3829110"
        assertTrue(long.length > 80)
        val text = "Buchungsdatum;Buchungstext;Betrag\n03.12.2026;$long;-9,99\n"
        val (db, _) = StatementImport.commit(preview(text, empty), empty, today)
        assertEquals(0, preview(text, db).newCount)
    }

    @Test fun matcher() {
        val m = RepeatMatcher(listOf("a", "a", "b"))
        assertTrue(m.known("a") && m.known("a") && !m.known("a"))
        assertTrue(m.known("b") && !m.known("b") && !m.known("c"))
        m.nextBatch(listOf("c"))
        assertTrue(m.known("a") && m.known("c") && !m.known("c"))
    }
}
