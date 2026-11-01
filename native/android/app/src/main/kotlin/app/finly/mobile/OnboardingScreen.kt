package app.finly.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import jade.core.CalendarDay
import jade.core.CycleBounds
import jade.core.FixedExpense
import jade.core.Modules
import jade.core.Money
import jade.core.Onboarding
import kotlin.math.max
import kotlinx.coroutines.launch

private enum class Step { welcome, namePlace, goal, income, stability, fixed, gap, modules, firstLook }

/**
 * Flow 01. shortcut: the questions and the write are all here; the story-mode beats, the tree and the bank door arrive with the look pass and the bank rail.
 * Spending comes in afterwards through Overview's add menu.
 */
@Composable
fun OnboardingScreen(app: JadeApp, onImport: () -> Unit, onDemo: () -> Unit) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    val today = remember { CalendarDay.today() }
    var step by remember { mutableStateOf(Step.welcome) }
    var d by remember { mutableStateOf(Onboarding.Draft()) }
    var incomeText by remember { mutableStateOf("") }
    var dayText by remember { mutableStateOf("1") }
    val fixedRows = remember { mutableStateListOf<Pair<String, String>>() }
    var picking by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val cur = Money.symbol(Onboarding.countryDefaults[d.country]?.first)
    fun sync() {
        d = d.copy(income = jade.core.StatementImport.amount(incomeText)?.takeIf { it > 0 } ?: 0.0, cycleDay = (dayText.toIntOrNull() ?: 1).coerceIn(1, 31),
            fixed = fixedRows.map { FixedExpense(it.first, jade.core.StatementImport.amount(it.second)?.takeIf { a -> a > 0 } ?: 0.0) })
    }
    Column(Modifier.fillMaxSize().padding(20.dp)) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when (step) {
                Step.welcome -> { Spacer(Modifier.height(80.dp)); Title(stringResource(R.string.ob_hi, stringResource(R.string.app_name))); Lede(stringResource(R.string.ob_hi_body)) }
                Step.namePlace -> {
                    Title(stringResource(R.string.ob_name_title)); Lede(stringResource(R.string.ob_name_body))
                    OutlinedTextField(d.name, { d = d.copy(name = it) }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ob_name)) })
                    OutlinedButton({ picking = true }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_country) + ": " + Onboarding.countries.first { it.first == d.country }.second) }
                }
                Step.goal -> {
                    Title(stringResource(R.string.ob_goal_title)); Lede(stringResource(R.string.ob_goal_body))
                    for ((k, l) in listOf("budgeting" to R.string.goal_budgeting, "bills" to R.string.goal_bills, "saving" to R.string.goal_saving, "debt" to R.string.goal_debt, "investing" to R.string.goal_investing)) {
                        Choice(stringResource(l), k in d.goalsRaw) { d = d.copy(goalsRaw = if (k in d.goalsRaw) d.goalsRaw - k else d.goalsRaw + k, modules = null) }
                    }
                }
                Step.income -> {
                    Title(stringResource(R.string.ob_income_title)); Lede(stringResource(R.string.ob_income_body))
                    OutlinedTextField(incomeText, { incomeText = it; sync() }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ob_income, cur.trim())) },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                    Onboarding.perDay(d)?.let { Lede(stringResource(R.string.ob_perday, cur + Money.num(it))) }
                    OutlinedTextField(dayText, { dayText = it.filter(Char::isDigit).take(2); sync() }, Modifier.fillMaxWidth(), singleLine = true, label = { Text(stringResource(R.string.ob_cycle_day)) },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                }
                Step.stability -> {
                    Title(stringResource(R.string.ob_stab_title)); Lede(stringResource(R.string.ob_stab_body))
                    for ((k, l) in listOf("steady" to R.string.stab_steady, "varies" to R.string.stab_varies, "irregular" to R.string.stab_irregular)) Choice(stringResource(l), d.stability == k) { d = d.copy(stability = k, modules = null) }
                }
                Step.fixed -> {
                    Title(stringResource(R.string.ob_fixed_title)); Lede(stringResource(R.string.ob_fixed_body))
                    if (fixedRows.isEmpty()) Text(stringResource(R.string.ob_fixed_none), style = jade(13f), color = c.ink3)
                    fixedRows.forEachIndexed { i, r ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(r.first, { fixedRows[i] = it to r.second; sync() }, Modifier.weight(1.4f), singleLine = true, label = { Text(stringResource(R.string.ob_fixed_label)) })
                            OutlinedTextField(r.second, { fixedRows[i] = r.first to it; sync() }, Modifier.weight(1f), singleLine = true, label = { Text(stringResource(R.string.ob_fixed_amount)) }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
                            TextButton({ fixedRows.removeAt(i); sync() }) { Text("✕", color = c.ink3) }
                        }
                    }
                    OutlinedButton({ fixedRows.add("" to "") }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_fixed_add)) }
                }
                Step.gap -> {
                    Title(stringResource(R.string.ob_gap_title)); Lede(stringResource(R.string.ob_gap_body))
                    for ((k, l) in listOf("no" to R.string.gap_no, "family" to R.string.gap_family, "savings" to R.string.gap_savings)) Choice(stringResource(l), d.gap == k) { d = d.copy(gap = k, modules = null) }
                }
                Step.modules -> {
                    Title(stringResource(R.string.ob_mod_title)); Lede(stringResource(R.string.ob_mod_body))
                    val on = d.modules ?: d.preset.mods
                    for (m in Modules.all) Choice(m.label, m.id in on, m.description) { d = d.copy(modules = Onboarding.toggling(m.id, d)) }
                }
                Step.firstLook -> {
                    Title(stringResource(R.string.ob_look_title))
                    val db = app.db
                    val p = db?.profile
                    if (p != null && d.income > 0) {
                        val b = CycleBounds.offset(0, db.cycleRule, today)
                        val budget = jade.core.Budget.of(p).sharing(b)
                        val left = max(b.end.serial - today.serial + 1, 1)
                        Text(cur + Money.num(budget.viewBudget), style = jade(44f, FontWeight.Bold, tabular = true), color = c.accent)
                        Lede(stringResource(R.string.ob_look_day, cur + Money.num(max(0.0, budget.viewBudget) / left), left))
                        if (b.share < 1) Text(stringResource(R.string.ob_look_short, cur + Money.num(jade.core.Budget.of(p).viewBudget)), style = jade(13f), color = c.ink3)
                    } else Lede(stringResource(R.string.ob_look_none))
                }
            }
            if (failed) Text(stringResource(R.string.ob_error), style = jade(14f, FontWeight.SemiBold), color = c.negative)
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            when (step) {
                Step.welcome -> {
                    Button({ step = Step.namePlace }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_start)) }
                    TextButton(onImport, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_have_backup)) }
                    TextButton(onDemo, Modifier.fillMaxWidth()) { Text(stringResource(R.string.demo_try), color = c.ink2) }
                }
                Step.firstLook -> Button({ app.finishOnboarding() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_look_go)) }
                else -> {
                    Button({
                        sync()
                        val next = Step.entries[step.ordinal + 1]
                        if (next == Step.firstLook) scope.launch {
                            failed = false
                            try { val draft = d; app.createWith { Onboarding.finish(draft, it, today) }; step = next } catch (_: Exception) { failed = true }
                        } else step = next
                    }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_next)) }
                    TextButton({ step = Step.entries[step.ordinal - 1] }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_back), color = c.ink3) }
                }
            }
        }
    }
    if (picking) AlertDialog(onDismissRequest = { picking = false }, title = { Text(stringResource(R.string.ob_country)) },
        text = { LazyColumn { items(Onboarding.countries) { (code, name) -> Text(name, style = jade(15f), color = c.ink, modifier = Modifier.fillMaxWidth().clickable { d = d.copy(country = code); picking = false }.padding(vertical = 10.dp)) } } },
        confirmButton = { TextButton({ picking = false }) { Text(stringResource(R.string.cancel)) } })
}

@Composable private fun Title(t: String) = Text(t, style = jade(28f, FontWeight.Bold), color = Jade.colors.ink)
@Composable private fun Lede(t: String) = Text(t, style = jade(15f), color = Jade.colors.ink2)

@Composable
private fun Choice(label: String, on: Boolean, sub: String? = null, onClick: () -> Unit) {
    val c = Jade.colors
    val shape = RoundedCornerShape(14.dp)
    Column(Modifier.fillMaxWidth().background(if (on) c.accent.copy(alpha = 0.12f) else c.surface, shape).border(if (on) 2.dp else 1.dp, if (on) c.accent else c.hairline, shape).clickable(onClick = onClick).padding(14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(label, style = jade(15f, FontWeight.SemiBold), color = c.ink)
        sub?.let { Text(it, style = jade(12.5f), color = c.ink3) }
    }
}
