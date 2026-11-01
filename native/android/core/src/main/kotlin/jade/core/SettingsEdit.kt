package jade.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlin.math.max
import kotlin.math.min

/** H1: Settings → Profile and Budget. Port of SettingsEdit.swift. Writes the raw fields, so a field can also be CLEARED. */
object SettingsEdit {
    val ageBands = listOf("18-24", "25-34", "35-44", "45-54", "55+")
    val goals: List<Pair<String, String>> get() = listOf("budgeting" to "Get spending under control", "bills" to "Bills & subscriptions", "saving" to "Build savings", "debt" to "Pay off debt", "investing" to "Start investing").map { it.first to L10n.tr(it.second) }

    /** `goals` if the profile has it, else the old single `goal`, else none; canonical order, no unknowns. */
    fun reasons(p: Profile): List<String> { val raw = p.goals ?: listOfNotNull(p.goal); return Onboarding.reasons.filter { it in raw } }

    /** `saveProfileFields`: an empty name keeps the old one; the locale follows the country. */
    fun profileFields(name: String, currentName: String?, country: String, currency: String, ageBand: String?, goals: List<String>): Map<String, JsonElement> {
        val n = name.trim(); val picked = Onboarding.reasons.filter { it in goals }
        return buildMap {
            put("display_name", if (n.isEmpty()) currentName?.let(::JsonPrimitive) ?: JsonNull else JsonPrimitive(n))
            put("country", JsonPrimitive(country)); put("currency", JsonPrimitive(currency))
            put("locale", JsonPrimitive(Onboarding.countryDefaults[country]?.second ?: "en-GB"))
            put("age_band", ageBand?.let(::JsonPrimitive) ?: JsonNull)
            // both keys, together. Nothing picked leaves both as they were.
            picked.firstOrNull()?.let { put("goals", JsonArray(picked.map(::JsonPrimitive))); put("goal", JsonPrimitive(it)) }
        }
    }

    data class BudgetDraft(val income: Double, val fixed: List<FixedExpense>, val invest: Double, val cycleDay: Int, val salaryMonthEnd: Boolean, val chartsIncludeFixed: Boolean, val paydayLearn: Boolean = true) {
        val fixedTotal: Double get() = fixed.fold(0.0) { a, e -> a + e.amount }
        val cycleBudget: Double get() = income - fixedTotal - invest
        companion object {
            fun of(p: Profile) = BudgetDraft(p.income, Budget.of(p).fixedExpenses, p.investGoal, p.cycleDay, p.salaryTiming == "month_end", p.chartsIncludeFixed == true, p.paydayLearn != false)
        }
    }

    /** `saveBudgetFields`: rows without a label are dropped, the cycle day is 1…28. */
    fun budgetFields(d: BudgetDraft): Map<String, JsonElement> = mapOf(
        "onboarded" to JsonPrimitive(true), "income" to JsonPrimitive(d.income),
        "fixed_expenses" to JsonArray(d.fixed.mapNotNull { e -> e.label.trim().takeIf { it.isNotEmpty() }?.let { JsonObject(mapOf("label" to JsonPrimitive(it), "amount" to JsonPrimitive(e.amount))) } }),
        "invest_goal" to JsonPrimitive(d.invest), "cycle_day" to JsonPrimitive(min(28, max(1, d.cycleDay))),
        "salary_timing" to if (d.salaryMonthEnd) JsonPrimitive("month_end") else JsonNull,
        "charts_include_fixed" to JsonPrimitive(d.chartsIncludeFixed), "payday_learn" to JsonPrimitive(d.paydayLearn),
    )
    private val resetTables = listOf("transactions", "incomes", "pantry_items", "holdings", "watchlist", "subscription_overrides", "custom_categories", "bank_connections",
        "chats", "cycle_summary", "receipt_lines", "reconcile_declined")
    internal fun reset(o: Store) { for (t in resetTables) o[t] = JsonArray(emptyList()); o.editProfile { it["savings_extra"] = JsonPrimitive(0) } }
}

/** H5, "Data only, keep my setup" (`doReset(false)`): the budget, country and modules stay. Bank consents are not revoked by this; the rows just go. */
fun JadeDB.resettingData() = edit { SettingsEdit.reset(it) }

/** "Start fresh, keep my banks": also the past cycles and the shop rules; the connections stay, `last_synced` cleared so the next sync fetches their whole history again. */
fun JadeDB.resettingDataKeepingBanks() = edit { o ->
    val banks = (o["bank_connections"] as? JsonArray).orEmpty().map { b -> (b as? JsonObject)?.let { JsonObject(it - "last_synced") } ?: b }
    SettingsEdit.reset(o)
    o["bank_connections"] = JsonArray(banks); o["cycle_history"] = JsonArray(emptyList())
    o.editProfile { it["merchant_rules"] = JsonObject(emptyMap()) }
}
