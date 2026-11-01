package jade.core

import java.time.Instant
import kotlin.math.floor
import kotlin.math.max
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonPrimitive

/** A10: the module registry. Turning a module off only hides its tab; its data is never touched. Port of Modules.swift. */
object Modules {
    class Info(val id: String, label: String, description: String) { val label: String = L10n.tr(label); val description: String = L10n.tr(description) }
    val all: List<Info> by lazy { listOf(
        Info("plan", "Plan", "A forward look at the rest of your cycle: safe-to-spend per week, plus upcoming income and planned expenses."),
        Info("shop", "Smart Shop", "Pantry tracker that learns what you buy regularly and auto-builds your shopping list before you run out."),
        Info("portfolio", "Portfolio", "Track investments you own: value and profit/loss. Tracking only, never advice."),
        Info("subscriptions", "Subscriptions", "Finds recurring payments in your transactions and shows what they really cost per month and year."),
        Info("savings", "Savings", "All your balances in one place, plus a projection of where steady saving takes you."),
        Info("debt", "Debt", "Track money you owe - to family, friends, or anyone - as a real balance you pay down over time."),
        Info("watchlist", "Watchlist", "Stocks and ETFs you are keeping an eye on, with notes from your own research chats."),
    ) }
    /** TEMPORARY, as on iOS since 2026-10-23: every phone reads as Max until the real entitlement is read. Must change before release. */
    const val PHONE_TIER = "max"
    fun locked(id: String, tier: String = PHONE_TIER) = id == "portfolio" && tier == "free"
    fun enabled(stored: JsonElement?): List<String> = (stored as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }.filter { id -> all.any { it.id == id } }.distinct()
    fun toggled(enabled: List<String>, key: String, on: Boolean) = if (on) { if (key in enabled) enabled else enabled + key } else enabled.filter { it != key }
}

val JadeDB.enabledModules: List<String> get() = Modules.enabled(rawProfile?.get("enabled_modules"))

fun JadeDB.settingProfileFields(fields: Map<String, JsonElement>) = edit { o -> o.editProfile { p -> p.putAll(fields) } }

fun JadeDB.settingModule(key: String, on: Boolean) = settingProfileFields(mapOf("enabled_modules" to JsonArray(Modules.toggled(enabledModules, key, on).map { jstr(it) })))

/** Flow 01. Port of Onboarding.swift, whose reason step and module preset are native-owned. */
object Onboarding {
    val reasons = listOf("budgeting", "bills", "saving", "debt", "investing")

    data class Preset(val mods: List<String>, val invest: Double)

    /** Everything the steps collect. Committed to the store once, at the data step. */
    data class Draft(
        val name: String = "", val country: String = "AT", val goalsRaw: List<String> = emptyList(), val income: Double = 0.0, val cycleDay: Int = 1,
        val stability: String? = null, val fixed: List<FixedExpense> = emptyList(), val gap: String = "no", val modules: List<String>? = null, val tier: String = Modules.PHONE_TIER,
    ) {
        /** Always in canonical order, not tap order. */
        val goals: List<String> get() = reasons.filter { it in goalsRaw }
        val goal: String? get() = goals.firstOrNull()
        val fixedTotal: Double get() = fixed.fold(0.0) { a, f -> a + f.amount }
        val preset: Preset get() = preset(income, stability ?: "steady", goals, gap, tier)
    }

    /** The union of every reason picked, so a second reason never loses the first one's tabs. A shortfall only zeroes or halves the set-aside. Smart Shop is never picked for the user. */
    fun preset(income: Double, stability: String, goals: List<String>, gap: String, tier: String): Preset {
        val ids = mutableSetOf("plan")
        for (g in goals) when (g) {
            "budgeting", "bills" -> ids.add("subscriptions")
            "saving" -> ids.add("savings")
            "debt" -> ids.add("debt")
            "investing" -> ids.addAll(listOf("savings", "portfolio", "watchlist"))
        }
        if (gap == "family") ids.add("debt") else if (gap == "savings") ids.add("savings")
        val mods = Modules.all.map { it.id }.filter { it in ids && it != "shop" && !Modules.locked(it, tier) }
        var rate = if ("investing" in goals) 0.10 else if ("saving" in goals) 0.05 else 0.0
        if (gap != "no") rate = 0.0 else if (stability == "irregular") rate /= 2
        return Preset(mods, floor(income * rate / 10 + 0.5) * 10)
    }

    /** The income step's live line: null until income > 0, because a flickering €0 anchors nothing. */
    fun perDay(d: Draft): Double? = if (d.income > 0) max(0.0, d.income - d.fixedTotal - d.preset.invest) / 30 else null
    fun cycleBudget(d: Draft) = d.income - d.fixedTotal - d.preset.invest

    /** What gets stored from a list of fixed costs. The preview counts every amount, so an amount with no name keeps it under a default name. Only a row with neither goes. Native-only: the web still drops it. */
    fun keptFixed(rows: List<FixedExpense>) = rows.mapNotNull { e ->
        val label = Classifier.trimWs(e.label)
        if (label.isNotEmpty()) FixedExpense(label, e.amount) else if (e.amount > 0) FixedExpense(L10n.tr("Fixed cost"), e.amount) else null
    }

    /** The user's picks when there are any, else the preset. Switching every module off writes the preset back, as on the web. */
    fun writtenModules(d: Draft) = d.modules?.takeIf { it.isNotEmpty() } ?: d.preset.mods

    fun toggling(id: String, d: Draft): List<String> {
        val on = d.modules ?: d.preset.mods
        if (Modules.locked(id, d.tier)) return on
        return if (id in on) on - id else on + id
    }

    /** The profile row in the web's field names, so a backup made here opens on the web and back. */
    fun finish(d: Draft, db: JadeDB, today: CalendarDay, now: Instant = Instant.now()): JadeDB {
        val def = countryDefaults[d.country] ?: countryDefaults.getValue("OTHER")
        val p = d.preset
        val fixed = keptFixed(d.fixed)
        val profile = (db.profile ?: Profile(0.0, 0.0, 1)).copy(income = d.income, investGoal = p.invest, cycleDay = d.cycleDay, fixedExpenses = fixed, country = d.country, currency = def.first, goal = d.goal)
        val raw = linkedMapOf<String, JsonElement>(
            "locale" to jstr(def.second), "enabled_modules" to JsonArray(writtenModules(d).map { jstr(it) }), "onboarded" to JsonPrimitive(true),
            "goals" to JsonArray(d.goals.map { jstr(it) }),
            // the cycle this falls in starts today, its budget cut to the days left
            "first_cycle_from" to jstr(today.iso),
        )
        Classifier.trimWs(d.name).takeIf { it.isNotEmpty() }?.let { raw["display_name"] = jstr(it) }
        return db.settingProfile(profile, now).settingProfileFields(raw)
    }

    val countryDefaults = mapOf(
        "AT" to ("EUR" to "de-AT"), "BE" to ("EUR" to "nl-BE"), "BG" to ("EUR" to "bg-BG"), "HR" to ("EUR" to "hr-HR"), "CY" to ("EUR" to "el-CY"), "CZ" to ("CZK" to "cs-CZ"),
        "DK" to ("DKK" to "da-DK"), "EE" to ("EUR" to "et-EE"), "FI" to ("EUR" to "fi-FI"), "FR" to ("EUR" to "fr-FR"), "DE" to ("EUR" to "de-DE"), "GR" to ("EUR" to "el-GR"),
        "HU" to ("HUF" to "hu-HU"), "IS" to ("ISK" to "is-IS"), "IE" to ("EUR" to "en-IE"), "IT" to ("EUR" to "it-IT"), "LV" to ("EUR" to "lv-LV"), "LI" to ("CHF" to "de-LI"),
        "LT" to ("EUR" to "lt-LT"), "LU" to ("EUR" to "fr-LU"), "MT" to ("EUR" to "en-MT"), "NL" to ("EUR" to "nl-NL"), "NO" to ("NOK" to "nb-NO"), "PL" to ("PLN" to "pl-PL"),
        "PT" to ("EUR" to "pt-PT"), "RO" to ("RON" to "ro-RO"), "SK" to ("EUR" to "sk-SK"), "SI" to ("EUR" to "sl-SI"), "ES" to ("EUR" to "es-ES"), "SE" to ("SEK" to "sv-SE"),
        "GB" to ("GBP" to "en-GB"), "CH" to ("CHF" to "de-CH"), "US" to ("USD" to "en-US"), "CA" to ("CAD" to "en-CA"), "AU" to ("AUD" to "en-AU"), "IN" to ("INR" to "en-IN"), "OTHER" to ("EUR" to "en-GB"),
    )
    val countries = listOf("AT" to "Austria", "BE" to "Belgium", "BG" to "Bulgaria", "HR" to "Croatia", "CY" to "Cyprus", "CZ" to "Czechia", "DK" to "Denmark", "EE" to "Estonia", "FI" to "Finland", "FR" to "France",
        "DE" to "Germany", "GR" to "Greece", "HU" to "Hungary", "IS" to "Iceland", "IE" to "Ireland", "IT" to "Italy", "LV" to "Latvia", "LI" to "Liechtenstein", "LT" to "Lithuania", "LU" to "Luxembourg",
        "MT" to "Malta", "NL" to "Netherlands", "NO" to "Norway", "PL" to "Poland", "PT" to "Portugal", "RO" to "Romania", "SK" to "Slovakia", "SI" to "Slovenia", "ES" to "Spain", "SE" to "Sweden",
        "GB" to "United Kingdom", "CH" to "Switzerland", "US" to "United States", "CA" to "Canada", "AU" to "Australia", "IN" to "India", "OTHER" to "Other")
}

/** A2. The gate is the APP, as on iOS, not the key: the secret stays readable so a background refresh can open the store with no prompt. Plain values so tests can pin the policy. */
object LockPolicy {
    const val RELOCK_AFTER_MS = 5 * 60 * 1000L
    /** No passcode and no biometrics means nothing to check against: open. A lock nobody can open is worse than none. */
    fun lockedAtLaunch(enabled: Boolean, canAuthenticate: Boolean) = enabled && canAuthenticate
    /** A glance at a message and back is not "away"; five minutes is long enough for the phone to change hands. */
    fun relock(enabled: Boolean, canAuthenticate: Boolean, backgroundedAt: Long?, now: Long) = enabled && canAuthenticate && backgroundedAt != null && now - backgroundedAt >= RELOCK_AFTER_MS
}

/** Flow 01 §4, the leak's fix: leaving onboarding with no data leaves a trace. `deferred` is written once; a dismissal hides the card for the rest of that cycle only. */
data class SetupState(val deferred: String? = null, val dismissedCycle: String? = null) {
    /** On a fact (deferred, nothing has ever landed), not a timer. */
    fun cardNeeded(hasProfile: Boolean, transactionCount: Int, cycleStart: String) = hasProfile && transactionCount == 0 && deferred != null && dismissedCycle != cycleStart
}
