package jade.core

import java.io.File
import java.time.Instant
import java.time.ZoneId
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

// Port of NudgesTests.swift (the real notifications block, Europe/Vienna) and SettingsEditTests' store writes.
class NudgesTest {
    private val json = Json.parseToJsonElement(File(System.getProperty("jade.vectors"), "notif_vectors.json").readText()).jsonObject
    private val vienna = ZoneId.of("Europe/Vienna")
    private fun quiet(q: JsonObject) = Nudges.Quiet(q["on"]!!.jsonPrimitive.boolean, q["start"]!!.jsonPrimitive.int, q["end"]!!.jsonPrimitive.int)

    private fun run(s: JsonObject): List<Nudges.Item> {
        if ((s["master"] as? JsonPrimitive)?.boolean == false) return emptyList()
        val rules = (s["rules"] as? JsonObject).orEmpty().mapValues { it.value.jsonPrimitive.boolean }
        val d = s["days"]!!.jsonObject; val t = CalendarDay(2026, 1, 1)
        val days = CycleDays(d["total"]!!.jsonPrimitive.int, d["passed"]!!.jsonPrimitive.int, d["left"]!!.jsonPrimitive.int, d["isCurrent"]!!.jsonPrimitive.boolean, t, t)
        val banks = s["banks"]?.jsonArray.orEmpty().map { b -> BankConnection(bankName = (b.jsonObject["bank_name"] as? JsonPrimitive)?.contentOrNull, validUntil = (b.jsonObject["valid_until"] as? JsonPrimitive)?.contentOrNull) }
        val up = s["upcoming"]?.jsonArray.orEmpty().map { u -> val o = u.jsonObject; Upcoming(o["id"]!!.jsonPrimitive.content, o["kind"]!!.jsonPrimitive.content, o["label"]!!.jsonPrimitive.content, o["amount"]!!.jsonPrimitive.double, o["date"]!!.jsonPrimitive.content, "") }
        val i = Nudges.Input(Instant.ofEpochMilli(s["now"]!!.jsonPrimitive.double.toLong()), vienna, (s["demo"] as? JsonPrimitive)?.boolean ?: false, CycleRule(s["cycleDay"]!!.jsonPrimitive.int),
            s["viewBudget"]!!.jsonPrimitive.double, (s["perWeek"] as? JsonPrimitive)?.doubleOrNull, days, s["spent"]!!.jsonPrimitive.double, s["txCount"]!!.jsonPrimitive.int, (s["deferred"] as? JsonPrimitive)?.contentOrNull, banks, up, "€", "Jade")
        return Nudges.schedule(i, { rules[it] ?: true }, (s["quiet"] as? JsonObject)?.let(::quiet) ?: Nudges.Quiet())
    }

    @Test fun everyScenarioSchedulesWhatTheRealJsDoes() {
        for (sc in json["scenarios"]!!.jsonArray) {
            val o = sc.jsonObject; val s = o["input"]!!.jsonObject; val name = o["name"]!!.jsonPrimitive.content
            var want = o["scheduled"]!!.jsonArray.map { val w = it.jsonObject; Triple(w["at"]!!.jsonPrimitive.double.toLong(), w["title"]!!.jsonPrimitive.content, w["body"]!!.jsonPrimitive.content) }
            // the web's fixed 7×24h step lands at 10:00 after the spring change; native keeps 09:00
            if ((s["nativeFix"] as? JsonPrimitive)?.contentOrNull == "weekly-dst") want = want.map { w ->
                if (w.second != "This week’s spending") w else w.copy(first = Instant.ofEpochMilli(w.first).atZone(vienna).withHour(9).toInstant().toEpochMilli()) }.sortedBy { it.first }
            assertEquals(name, want, run(s).map { Triple(it.at, it.title, it.body) })
        }
    }

    @Test fun quietHoursMatchTheWebHourByHour() {
        for (v in json["quiet"]!!.jsonArray) { val o = v.jsonObject; val q = quiet(o["q"]!!.jsonObject)
            assertEquals(o["hours"]!!.jsonArray.map { it.jsonPrimitive.boolean }, (0 until 24).map(q::contains))
            for (a in o["applied"]!!.jsonArray) assertEquals(a.jsonObject["out"]!!.jsonPrimitive.double.toLong(), q.apply(a.jsonObject["ms"]!!.jsonPrimitive.double.toLong(), vienna))
        }
    }

    @Test fun theRuleListIsTheWebs() {
        assertEquals(json["rules"]!!.jsonArray.map { val o = it.jsonObject; listOf(o["id"]!!.jsonPrimitive.content, o["label"]!!.jsonPrimitive.content, o["desc"]!!.jsonPrimitive.content) }, Nudges.rules.map { listOf(it.id, it.label, it.desc) })
    }

    @Test fun budgetFieldsClearSalaryTimingAndKeepUnlabelledAmounts() {
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":1000,"invest_goal":0,"cycle_day":1,"salary_timing":"month_end"}],"transactions":[]}""".toByteArray())
        val d = SettingsEdit.BudgetDraft(2000.0, listOf(FixedExpense(" Rent ", 700.0), FixedExpense("  ", 9.0), FixedExpense(" ", 0.0)), 100.0, 40, false, true, false)
        assertEquals(1200.0 - 9.0, d.cycleBudget, 1e-9)
        val p = db.settingProfileFields(SettingsEdit.budgetFields(d)).profile!!
        assertEquals(listOf(FixedExpense("Rent", 700.0), FixedExpense("Fixed cost", 9.0)), p.fixedExpenses); assertEquals(28, p.cycleDay); assertEquals(null, p.salaryTiming); assertEquals(false, p.paydayLearn)
    }

    @Test fun profileFieldsKeepTheOldNameWhenEmptyAndGoalsWhenNonePicked() {
        val f = SettingsEdit.profileFields(" ", "Ana", "DE", "EUR", null, emptyList())
        assertEquals("Ana", (f["display_name"] as JsonPrimitive).content); assertTrue(f["age_band"] is JsonNull); assertTrue("goals" !in f)
        assertEquals(listOf("bills", "debt"), SettingsEdit.profileFields("", null, "AT", "EUR", "25-34", listOf("debt", "bills", "nope"))["goals"]!!.jsonArray.map { it.jsonPrimitive.content })
    }

    @Test fun resetKeepsTheBudgetAndKeepingBanksClearsLastSynced() {
        val db = JadeDB.of("""{"profiles":[{"id":"p","income":1000,"invest_goal":0,"cycle_day":1,"merchant_rules":{"a":"b"}}],"transactions":[{"id":"t","date":"2026-01-01","amount":1,"category":"x","merchant":"m"}],"bank_connections":[{"id":"b","last_synced":"2026-01-01"}],"cycle_history":[{"x":1}]}""".toByteArray())
        val a = db.resettingData(); assertTrue(a.transactions.isEmpty() && a.bankConnections.isEmpty()); assertEquals(1000.0, a.profile!!.income, 0.0); assertEquals(mapOf("a" to "b"), a.profile!!.merchantRules)
        val b = db.resettingDataKeepingBanks(); assertEquals(null, b.bankConnections.single().lastSynced); assertEquals("b", b.bankConnections.single().id); assertEquals(emptyMap<String, String>(), b.profile!!.merchantRules)
    }
}
