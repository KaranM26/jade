package app.finly.mobile

import android.Manifest
import android.os.Build
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import jade.core.FixedExpense
import jade.core.JadeDB
import jade.core.JSNumber
import jade.core.Money
import jade.core.Nudges
import jade.core.Onboarding
import jade.core.SettingsEdit
import jade.core.StatementImport
import jade.core.holderName
import jade.core.settingProfileFields
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

@Composable
internal fun Pick(label: String, value: String, options: List<Pair<String, () -> Unit>>) {
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = jade(15f), color = Jade.colors.ink)
        Box {
            TextButton({ open = true }) { Text(value, style = jade(14f, FontWeight.SemiBold)) }
            DropdownMenu(open, { open = false }) { for ((t, f) in options) DropdownMenuItem({ Text(t) }, { open = false; f() }) }
        }
    }
}

@Composable
internal fun SwitchRow(title: String, note: String?, on: Boolean, enabled: Boolean = true, set: (Boolean) -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Text(title, style = jade(15f), color = if (enabled) c.ink else c.ink3)
            note?.let { Text(it, style = jade(12f), color = c.ink3) }
        }
        Switch(on, set, enabled = enabled)
    }
}

/** H4: the master switch, one switch per rule, quiet hours and a test. Everything under the master is dimmed while it is off. shortcut: price alerts arrive with live quotes. */
@Composable
fun NotificationsPage(app: JadeApp, db: JadeDB, onBack: () -> Unit) {
    val c = Jade.colors; val ctx = LocalContext.current
    val prefs = remember { NudgePrefs(ctx) }
    var master by remember { mutableStateOf(prefs.master) }; var quiet by remember { mutableStateOf(prefs.quiet) }
    var tick by remember { mutableStateOf(0) }; var test by remember { mutableStateOf<Boolean?>(null) }
    var denied by remember { mutableStateOf(false) }
    val name = stringResource(R.string.app_name)
    fun apply() = NudgeScheduler.reschedule(ctx, db, app.isDemo)
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> denied = !ok; apply() }
    BackHandler(onBack = onBack)
    SettingsHead(stringResource(R.string.nt_title), onBack)
    SwitchRow(stringResource(R.string.nt_title), stringResource(R.string.nt_note, name), master) { on ->
        master = on; prefs.master = on
        if (on) { if (!NudgeScheduler.permitted(ctx) && Build.VERSION.SDK_INT >= 33) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else apply() } else NudgeScheduler.removePending(ctx)
    }
    if (master && denied) Text(stringResource(R.string.nt_denied), style = jade(12.5f), color = c.warn)
    for (r in Nudges.rules) key(tick) { SwitchRow(r.label, r.desc, prefs.ruleOn(r.id), master) { prefs.setRule(r.id, it); tick++; apply() } }
    SwitchRow(stringResource(R.string.nt_quiet), stringResource(R.string.nt_quiet_note), quiet.on, master) { quiet = quiet.copy(on = it); prefs.quiet = quiet; apply() }
    if (quiet.on && master) {
        fun hh(h: Int) = "%02d:00".format(java.util.Locale.ROOT, h)
        Pick(stringResource(R.string.nt_from), hh(quiet.start), (0..23).map { h -> hh(h) to { quiet = quiet.copy(start = h); prefs.quiet = quiet; apply() } })
        Pick(stringResource(R.string.nt_until), hh(quiet.end), (0..23).map { h -> hh(h) to { quiet = quiet.copy(end = h); prefs.quiet = quiet; apply() } })
    }
    OutlinedButton({ test = NudgeScheduler.show(ctx, 1, name, ctx.getString(R.string.nt_test_body, name)) }, Modifier.fillMaxWidth(), enabled = master) { Text(stringResource(R.string.nt_test)) }
    test?.let { Text(stringResource(if (it) R.string.nt_sent else R.string.nt_failed), style = jade(12.5f), color = if (it) c.positive else c.negative) }
}

@Composable private fun key(k: Int, f: @Composable () -> Unit) = androidx.compose.runtime.key(k) { f() }

/** H1: Settings → Profile. */
@Composable
fun ProfilePage(app: JadeApp, db: JadeDB, onBack: () -> Unit) {
    val p = db.profile ?: return
    val current = remember { db.holderName }
    var name by remember { mutableStateOf(current ?: "") }; var country by remember { mutableStateOf(p.country ?: "AT") }; var currency by remember { mutableStateOf(p.currency ?: "EUR") }
    var age by remember { mutableStateOf(p.ageBand) }; var goals by remember { mutableStateOf(SettingsEdit.reasons(p)) }; var saved by remember { mutableStateOf(false) }
    BackHandler(onBack = onBack)
    SettingsHead(stringResource(R.string.pr_title), onBack)
    OutlinedTextField(name, { name = it; saved = false }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.pr_name)) })
    Pick(stringResource(R.string.ob_country), Onboarding.countries.firstOrNull { it.first == country }?.second ?: country, Onboarding.countries.map { (k, n) -> n to { country = k; Onboarding.countryDefaults[k]?.let { currency = it.first }; saved = false } })
    Pick(stringResource(R.string.pr_currency), "$currency (${Money.symbol(currency).trim()})", Onboarding.countryDefaults.values.map { it.first }.distinct().sorted().map { k -> "$k (${Money.symbol(k).trim()})" to { currency = k; saved = false } })
    val none = stringResource(R.string.pr_age_none)
    Pick(stringResource(R.string.pr_age), age ?: none, listOf<Pair<String, () -> Unit>>(none to { age = null; saved = false }) + SettingsEdit.ageBands.map { b -> b to { age = b; saved = false } })
    Text(stringResource(R.string.pr_reasons), style = jade(15f, FontWeight.SemiBold), color = Jade.colors.ink)
    for ((k, l) in SettingsEdit.goals) SwitchRow(l, null, k in goals) { on -> goals = Onboarding.reasons.filter { if (it == k) on else it in goals }; saved = false }
    Button({ app.commit(db.settingProfileFields(SettingsEdit.profileFields(name, current, country, currency, age, goals))); saved = true }, Modifier.fillMaxWidth(), enabled = !saved) { Text(stringResource(if (saved) R.string.saved else R.string.save)) }
}

/** H1: Settings → Budget, with the live cycle budget. */
@Composable
fun BudgetPage(app: JadeApp, db: JadeDB, onBack: () -> Unit) {
    val c = Jade.colors
    val p = db.profile ?: return
    val start = remember { SettingsEdit.BudgetDraft.of(p) }
    var income by remember { mutableStateOf(JSNumber.string(start.income)) }; var invest by remember { mutableStateOf(JSNumber.string(start.invest)) }
    val labels = remember { mutableStateListOf(*start.fixed.map { it.label }.toTypedArray()) }; val amounts = remember { mutableStateListOf(*start.fixed.map { JSNumber.string(it.amount) }.toTypedArray()) }
    var day by remember { mutableStateOf(start.cycleDay) }; var monthEnd by remember { mutableStateOf(start.salaryMonthEnd) }; var charts by remember { mutableStateOf(start.chartsIncludeFixed) }; var learn by remember { mutableStateOf(start.paydayLearn) }
    var saved by remember { mutableStateOf(true) }
    val cur = Money.symbol(p.currency).trim()
    fun n(s: String) = StatementImport.amount(s) ?: 0.0
    val d = SettingsEdit.BudgetDraft(n(income), labels.indices.map { FixedExpense(labels[it], n(amounts[it])) }, n(invest), day, monthEnd, charts, learn)
    BackHandler(onBack = onBack)
    SettingsHead(stringResource(R.string.bd_title), onBack)
    OutlinedTextField(income, { income = it; saved = false }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.bd_income, cur)) })
    Text(stringResource(R.string.bd_fixed), style = jade(15f, FontWeight.SemiBold), color = c.ink)
    if (labels.isEmpty()) Text(stringResource(R.string.bd_fixed_none), style = jade(13f), color = c.ink3)
    for (i in labels.indices) Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(labels[i], { labels[i] = it; saved = false }, Modifier.weight(0.55f), singleLine = true)
        OutlinedTextField(amounts[i], { amounts[i] = it; saved = false }, Modifier.weight(0.35f), singleLine = true)
        TextButton({ labels.removeAt(i); amounts.removeAt(i); saved = false }) { Text("×", style = jade(18f), color = c.ink3) }
    }
    OutlinedButton({ labels.add(""); amounts.add("") }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.bd_add)) }
    OutlinedTextField(invest, { invest = it; saved = false }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.bd_invest, cur)) })
    Text(stringResource(R.string.bd_preview, cur + Money.num(d.income, 2), cur + Money.num(d.fixedTotal, 2), cur + Money.num(d.invest, 2), cur + Money.num(d.cycleBudget, 2)), style = jade(13f), color = if (d.cycleBudget > 0) c.ink2 else c.negative)
    Pick(stringResource(R.string.bd_day), "$day", (1..28).map { k -> "$k" to { day = k; saved = false } })
    SwitchRow(stringResource(R.string.bd_learn), stringResource(R.string.bd_learn_note), learn) { learn = it; saved = false }
    SwitchRow(stringResource(R.string.bd_month_end), stringResource(R.string.bd_month_end_note), monthEnd) { monthEnd = it; saved = false }
    SwitchRow(stringResource(R.string.bd_charts), stringResource(R.string.bd_charts_note), charts) { charts = it; saved = false }
    Button({ app.commit(db.settingProfileFields(SettingsEdit.budgetFields(d))); saved = true }, Modifier.fillMaxWidth(), enabled = !saved) { Text(stringResource(if (saved) R.string.saved else R.string.save)) }
}

/** H1: privacy and terms, drawn natively from assets/legal.json, never in a web view: reading a privacy policy must not tell a third party who read it. */
@Composable
fun LegalPage(kind: String, onBack: () -> Unit) {
    val c = Jade.colors; val ctx = LocalContext.current
    val page = remember(kind) { Json.parseToJsonElement(ctx.assets.open("legal.json").bufferedReader().readText()).jsonObject[kind]!!.jsonObject }
    fun JsonObject.t(k: String) = (this[k] as? kotlinx.serialization.json.JsonPrimitive)?.contentOrNull
    BackHandler(onBack = onBack)
    SettingsHead(page.t("title") ?: "", onBack)
    page.t("sub")?.let { Text(it, style = jade(13f), color = c.ink3) }
    for (b in page["blocks"]!!.jsonArray) { val o = b.jsonObject
        o.t("h")?.let { Text(it, Modifier.padding(top = 6.dp), style = jade(16f, FontWeight.SemiBold), color = c.ink) }
        o.t("p")?.let { Text(it, style = jade(14f), color = c.ink2) }
        o.t("li")?.let { Text("• $it", style = jade(14f), color = c.ink2) }
    }
}

internal fun loadCards(ctx: android.content.Context, name: String, all: List<String>) = jade.core.CardLayout.of(all, ctx.getSharedPreferences("jade.cards", 0).getString(name, null))
internal fun saveCards(ctx: android.content.Context, name: String, c: jade.core.CardLayout) = ctx.getSharedPreferences("jade.cards", 0).edit().putString(name, c.json()).apply()

/** D4: show, hide and order. The verdict and the budget always stay at the top. */
@Composable
internal fun CardsEditor(cards: jade.core.CardLayout, hidden: Set<String>, title: String, foot: String, onChange: (jade.core.CardLayout) -> Unit, onDone: () -> Unit) {
    val c = Jade.colors
    androidx.compose.material3.AlertDialog(onDismissRequest = onDone, title = { Text(title) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            cards.order.forEachIndexed { i, k -> if (k !in hidden) Row(verticalAlignment = Alignment.CenterVertically) {
                Text(jade.core.CardLayout.label(k), Modifier.weight(1f), style = jade(14f), color = if (cards.isOn(k)) c.ink else c.ink3)
                TextButton({ onChange(cards.moved(i, -1)) }, enabled = i > 0) { Text("↑") }
                TextButton({ onChange(cards.moved(i, 1)) }, enabled = i < cards.order.lastIndex) { Text("↓") }
                Switch(cards.isOn(k), { onChange(cards.toggled(k)) })
            } }
            Text(foot, Modifier.padding(top = 8.dp), style = jade(12f), color = c.ink3)
        }
    }, confirmButton = { TextButton(onDone) { Text(stringResource(R.string.done)) } },
        dismissButton = { TextButton({ onChange(jade.core.CardLayout.of(cards.all)) }) { Text(stringResource(R.string.cards_reset)) } })
}
