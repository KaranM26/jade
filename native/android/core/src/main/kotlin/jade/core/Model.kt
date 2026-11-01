package jade.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

// The stored shapes. Field names match the JSON web/app.html and JadeCore/Model.swift read and write.

@Serializable
data class Profile(
    val income: Double,
    @SerialName("invest_goal") val investGoal: Double,
    @SerialName("cycle_day") val cycleDay: Int,
    @SerialName("fixed_expenses") val fixedExpenses: List<FixedExpense>? = null,
    @SerialName("charts_include_fixed") val chartsIncludeFixed: Boolean? = null,
    // Pre-2026 profiles carry three loose fields instead of fixed_expenses.
    val rent: Double? = null, val gym: Double? = null, val phone: Double? = null,
    val country: String? = null,
    @SerialName("merchant_rules") val merchantRules: Map<String, String>? = null,
    val currency: String? = null,
    @SerialName("age_band") val ageBand: String? = null,
    val goal: String? = null, val goals: List<String>? = null,
    @SerialName("salary_timing") val salaryTiming: String? = null,
    @SerialName("payday_learn") val paydayLearn: Boolean? = null,
    @SerialName("first_cycle_from") val firstCycleFrom: String? = null,
)

@Serializable
data class FixedExpense(val label: String, val amount: Double)

/** Dates are ISO strings compared lexically, never parsed into an instant for comparison. */
@Serializable
data class Transaction(
    val id: String, val date: String, val amount: Double, val category: String, val merchant: String,
    val excluded: Boolean? = null, val source: String? = null,
    @SerialName("external_id") val externalId: String? = null,
    val currency: String? = null, val kind: String? = null,
    @SerialName("debt_linked") val debtLinked: String? = null,
    @SerialName("treat_ok") val treatOk: Boolean? = null,
    @SerialName("tx_date") val txDate: String? = null,
    @SerialName("booked_date") val bookedDate: String? = null,
    @SerialName("settled_by") val settledBy: String? = null,
    @SerialName("receipt_id") val receiptId: String? = null,
)

@Serializable
data class IncomeEntry(
    val id: String, val date: String, val amount: Double,
    val excluded: Boolean? = null, val label: String? = null,
    @SerialName("external_id") val externalId: String? = null,
    val currency: String? = null, val kind: String? = null,
    @SerialName("debt_linked") val debtLinked: String? = null,
)

@Serializable
data class BankConnection(
    val id: String? = null,
    @SerialName("session_id") val sessionId: String? = null,
    @SerialName("account_uid") val accountUid: String? = null,
    @SerialName("bank_country") val bankCountry: String? = null,
    @SerialName("account_name") val accountName: String? = null,
    @SerialName("iban_masked") val ibanMasked: String? = null,
    val currency: String? = null,
    @SerialName("account_type") val accountType: String? = null,
    @SerialName("account_usage") val accountUsage: String? = null,
    @SerialName("created_at") val createdAt: String? = null,
    @SerialName("bank_name") val bankName: String? = null,
    @SerialName("last_synced") val lastSynced: String? = null,
    @SerialName("valid_until") val validUntil: String? = null,
)

@Serializable
data class CustomCategory(
    val id: String? = null, val key: String, val label: String,
    val keywords: List<String>? = null, val emoji: String? = null, val color: String? = null,
)

/** A row about to be inserted: `id`, `user_id` and `created_at` are assigned at insert time, as the web's shim does. */
@Serializable
data class NewTransaction(
    val date: String, val merchant: String, val amount: Double, val category: String, val source: String = "bank",
    val currency: String? = null,
    @SerialName("external_id") val externalId: String? = null,
    val excluded: Boolean? = null, val kind: String? = null,
    @SerialName("tx_date") val txDate: String? = null,
    @SerialName("booked_date") val bookedDate: String? = null,
    @SerialName("receipt_id") val receiptId: String? = null,
)

@Serializable
data class NewIncome(
    val date: String, val label: String, val amount: Double, val currency: String? = null,
    @SerialName("external_id") val externalId: String? = null,
    val excluded: Boolean? = null, val kind: String? = null,
)

object Categories {
    // Native-only beyond the web's ten: bills, health, transport, household, cash (see Model.swift).
    val builtIn = listOf(
        "eating_out", "groceries", "subscriptions", "shopping", "travel", "fitness", "gambling",
        "gaming", "gifting", "bills", "health", "transport", "household", "cash", "other",
    )
    const val FIXED_COSTS = "fixed_costs"
}
