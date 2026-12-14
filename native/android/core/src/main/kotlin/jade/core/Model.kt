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
    /** Category key to "bills" or "everyday", where the user moved a category from its default (D-founder-24). */
    @SerialName("category_groups") val categoryGroups: Map<String, String>? = null,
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
    // 2026-12-14 (D-founder-24): the standard set: bills first, then everyday. Gambling and gaming left the
    // standard list (`legacy`) but still count where rows carry them. `bills` stays as "Other bills".
    val builtIn = listOf(
        "housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills",
        "groceries", "eating_out", "transport", "shopping", "health", "fun", "travel", "gifting", "household", "cash", "credit_card", "other",
    )
    const val FIXED_COSTS = "fixed_costs"
    /** Out of the standard list since 2026-12-14 but still counted wherever old rows carry them. */
    val legacy = listOf("gambling", "gaming")
    /** Every key a total must sum when it does not know the store: the standard set plus the legacy keys. */
    val counted: List<String> = builtIn + legacy
    /** Standard categories that are bills by default. Everything else, custom ones included, is everyday. */
    val billsByDefault = setOf("housing", "utilities", "phone_internet", "insurance", "subscriptions", "fitness", "debt_repayments", "bills")

    enum class Group(val raw: String) { BILLS("bills"), EVERYDAY("everyday") }

    /** A category's group: the user's choice when there is one, else the default. */
    fun group(key: String, overrides: Map<String, String>? = null): Group {
        val g = overrides?.get(key)?.let { o -> Group.values().firstOrNull { it.raw == o } }
        return g ?: if (key in billsByDefault) Group.BILLS else Group.EVERYDAY
    }

    /** The classifier still files rent, energy, phone and insurance together as `bills`; new rows are split here. */
    fun refineBills(merchant: String): String {
        val m = merchant.lowercase()
        fun has(words: List<String>) = words.any { m.contains(it) }
        if (has(listOf("miete", "mietzins", "betriebskosten", "hausverwaltung", "wiener wohnen", "wohnbau", "genossenschaft", "landlord"))) return "housing"
        if (has(listOf("versicherung", "krankenkasse", "gesundheitskasse", "uniqa", "allianz", "wiener städtische", "wiener staedtische", "generali",
                "zurich", "ergo ", "insurance", "barmer", "techniker krankenkasse", "aok"))) return "insurance"
        if (has(listOf("a1 telekom", "a1telekom", "magenta", "telekom", "t-mobile", "drei.at", "hutchison", "yesss", "spusu", "hot telekom", "hofer telekom",
                "telering", "educom", "vodafone", "congstar", "o2 ", "telefonica", "telefónica", "1&1", "liwest", "kabelplus", "swisscom", "sunrise",
                "internet", "mobilfunk"))) return "phone_internet"
        if (has(listOf("energie", "wiener netze", "evn", "verbund", "fernwärme", "fernwaerme", "gasnetz", "strom", "stadtwerke", "kommunal", "abwasser",
                "müll", "muell", "kanal", "wasser", "gis", "orf-beitrag", "beitragsservice"))) return "utilities"
        return "bills"
    }

    /** `refineBills` for a classifier answer: only `bills` is split. */
    fun refined(category: String, merchant: String): String = if (category == "bills") refineBills(merchant) else category
}
