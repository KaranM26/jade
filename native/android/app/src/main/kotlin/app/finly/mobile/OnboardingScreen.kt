package app.finly.mobile

import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close

import androidx.compose.material3.OutlinedTextField
import jade.core.AskApi
import jade.core.AskReply
import jade.core.Concierge
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

import android.Manifest
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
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
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import java.util.Locale
import jade.core.CalendarDay
import jade.core.CycleBounds
import jade.core.FixedExpense
import jade.core.Modules
import jade.core.Money
import jade.core.Onboarding
import jade.core.StoryPace
import kotlin.math.max
import kotlinx.coroutines.launch

private enum class Step { welcome, namePlace, meet, goal, income, stability, fixed, gap, mapped, connect, concierge, modules, building, firstLook, nudges }
private val stationBlue = Color(0xFF2E6E8E)

/**
 * Flow 01, story mode, as OnboardingFlow.swift: segmented bars, a chapter label over a big question, a page tint per chapter, two timed beats.
 * shortcut: the building beat grows the money tree, not the login scenery.
 */
@Composable
fun OnboardingScreen(app: JadeApp, onImport: () -> Unit, onDemo: () -> Unit) {
    val c = Jade.colors
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val today = remember { CalendarDay.today() }
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var step by remember { mutableStateOf(Step.welcome) }
    var forward by remember { mutableStateOf(true) }
    var d by remember { mutableStateOf(Onboarding.Draft()) }
    var incomeText by remember { mutableStateOf("") }
    val fixedRows = remember { mutableStateListOf<Pair<String, String>>() }
    var picking by remember { mutableStateOf(false) }
    var pickingDay by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var said by remember { mutableStateOf("") }; var aiNote by remember { mutableStateOf<String?>(null) }; var thinking by remember { mutableStateOf(false) }
    var byHand by remember { mutableStateOf(false) }
    var byBank by remember { mutableStateOf(false) }   // a door is remembered; the rail opens once onboarding ends, since it needs the profile
    // a timed step's clock and its pause, both fresh for each step: a question sits between any two timed steps
    val fill = remember(step) { mutableFloatStateOf(0f) }
    var paused by remember(step) { mutableStateOf(false) }
    val spoken = remember { screenReaderOn(context) }
    // with TalkBack or animations off the building beat does not hold Continue: it starts done
    var beatDone by remember(step) { mutableStateOf(still || spoken) }
    val cur = Money.symbol(Onboarding.countryDefaults[d.country]?.first)
    val firstName = d.name.trim().split(" ").first()
    val isBeat = step == Step.meet || step == Step.mapped
    val canBack = step != Step.welcome && step !in listOf(Step.building, Step.firstLook, Step.nudges)
    val tint = when (step) {
        Step.income, Step.stability, Step.fixed, Step.gap, Step.mapped -> c.warn
        Step.connect, Step.concierge, Step.modules -> stationBlue
        Step.building, Step.firstLook, Step.nudges -> c.positive
        else -> c.accent
    }
    val kicker = when (step) {
        Step.namePlace, Step.meet, Step.goal -> R.string.ob_k_about
        Step.income, Step.stability, Step.fixed, Step.gap, Step.mapped -> R.string.ob_k_money
        Step.connect -> R.string.ob_k_spending
        Step.concierge, Step.modules -> R.string.ob_k_app
        Step.firstLook -> R.string.ob_k_cycle
        else -> null
    }
    fun sync() {
        d = d.copy(income = jade.core.StatementImport.amount(incomeText)?.takeIf { it > 0 } ?: 0.0,
            fixed = fixedRows.map { FixedExpense(it.first, jade.core.StatementImport.amount(it.second)?.takeIf { a -> a > 0 } ?: 0.0) })
    }
    /** The concierge shows only with an account and the name model: nothing is asked for mid-onboarding, and nothing leaves without the mask. */
    val conciergeOn = app.signedIn && app.ask?.names?.state == NameModel.State.ready
    fun advance() { forward = true; val n = Step.entries[step.ordinal + 1]; step = if (n == Step.concierge && !conciergeOn) Step.modules else n }
    /** Back skips the beats: landing on one would only play it forward again. */
    fun back() { forward = false; step = Step.entries.take(step.ordinal).last { it != Step.meet && it != Step.mapped && (it != Step.concierge || conciergeOn) } }
    /** The master follows the choice either way. The setup trace is written before scheduling, so its 48-hour nudge is in the first batch. */
    fun finish(notify: Boolean) {
        val prefs = NudgePrefs(context); prefs.master = notify
        val db = app.db
        if (db?.transactions.isNullOrEmpty()) SetupStore(context).deferIfFirst()
        if (notify) NudgeScheduler.reschedule(context, db)
        app.addOnArrival = byHand
        app.finishOnboarding()
        if (byBank) app.bank?.begin()
    }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { finish(true) }
    BackHandler(step != Step.welcome) { if (canBack) back() }   // past the profile write there is no way back, and leaving here would lose the setup trace
    // A beat plays like a recap card: the bar fills, then the next card. Animations off: no timer, the tap moves on.
    LaunchedEffect(step) {
        failed = false
    }
    // the beats wait for a tap with animations off or TalkBack on; building's lines always play
    val timed = (isBeat && !still && !spoken) || (step == Step.building && !beatDone)
    StoryTimer(fill, if (step == Step.building) StoryPace.BUILD else StoryPace.BEAT, timed && !paused) { if (isBeat) advance() else beatDone = true }
    Box(Modifier.fillMaxSize().background(tint.copy(alpha = 0.13f))) {
        Column(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 12.dp)) {
            if (step != Step.welcome) {
                val shown = Step.entries.size - 1
                val stepLabel = stringResource(R.string.ob_step, step.ordinal, shown)
                Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (canBack) Text("‹", style = jade(26f, FontWeight.SemiBold), color = c.ink, modifier = Modifier.clickable { back() }.padding(horizontal = 6.dp))
                    Row(Modifier.weight(1f).semantics { contentDescription = stepLabel }, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        for (k in 1..shown) {
                            val part = if (k < step.ordinal) 1f else if (k == step.ordinal) (if (timed) fill.floatValue else 1f) else 0f
                            Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(c.ink.copy(alpha = 0.15f))) {
                                Box(Modifier.fillMaxWidth(part).height(3.dp).background(c.ink))
                            }
                        }
                    }
                    if (timed) StoryPauseButton(paused) { paused = !paused }
                }
            }
            AnimatedContent(step, Modifier.weight(1f).fillMaxWidth(), transitionSpec = {
                if (still) fadeIn() togetherWith fadeOut()
                else if (forward) (slideInHorizontally { it } + fadeIn()) togetherWith (slideOutHorizontally { -it } + fadeOut())
                else (slideInHorizontally { -it } + fadeIn()) togetherWith (slideOutHorizontally { it } + fadeOut())
            }, label = "onboarding") { s ->
                Column(Modifier.fillMaxSize().then(if (s == Step.meet || s == Step.mapped) Modifier.clickable { if (step == s) advance() } else Modifier).verticalScroll(rememberScrollState()).padding(top = 20.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp, if (s in listOf(Step.welcome, Step.meet, Step.mapped, Step.building, Step.nudges)) Alignment.CenterVertically else Alignment.Top)) {
                    if (kicker != null && s == step) Text(stringResource(kicker).uppercase(), style = jade(13f, FontWeight.SemiBold), color = tint)
                    when (s) {
                        Step.welcome -> { Coin(92); Title(stringResource(R.string.ob_hi, stringResource(R.string.app_name))); Lede(stringResource(R.string.ob_hi_body)) }
                        Step.namePlace -> {
                            Title(stringResource(R.string.ob_name_title)); Lede(stringResource(R.string.ob_name_body))
                            JadeField(d.name, { d = d.copy(name = it) }, placeholder = stringResource(R.string.ob_name))
                            PickerRow(stringResource(R.string.ob_country), Onboarding.countries.first { it.first == d.country }.second) { picking = true }
                        }
                        Step.meet -> {
                            StoryBig(if (firstName.isEmpty()) stringResource(R.string.ob_meet) else stringResource(R.string.ob_meet_name, firstName), tint)
                            StoryLine(stringResource(R.string.ob_meet_line))
                            Lede("🔒 " + stringResource(R.string.ob_meet_safe))
                        }
                        Step.goal -> {
                            Title(stringResource(R.string.ob_goal_title)); Lede(stringResource(R.string.ob_goal_body))
                            for ((k, l, sub) in listOf(Triple("budgeting", R.string.ob_g_budgeting, R.string.ob_g_budgeting_c), Triple("bills", R.string.ob_g_bills, R.string.ob_g_bills_c), Triple("saving", R.string.ob_g_saving, R.string.ob_g_saving_c), Triple("debt", R.string.ob_g_debt, R.string.ob_g_debt_c), Triple("investing", R.string.ob_g_investing, R.string.ob_g_investing_c))) {
                                Choice(stringResource(l), k in d.goalsRaw, stringResource(sub)) { d = d.copy(goalsRaw = if (k in d.goalsRaw) d.goalsRaw - k else d.goalsRaw + k, modules = null) }
                            }
                        }
                        Step.income -> {
                            Title(stringResource(R.string.ob_income_title)); Lede(stringResource(R.string.ob_income_body))
                            JadeField(incomeText, { incomeText = it; sync() }, label = stringResource(R.string.ob_income, cur.trim()), placeholder = "0", number = true)
                            // no number asked cold: hidden until income > 0
                            Onboarding.perDay(d)?.let { Column { Big("≈ $cur${Money.num(it)}", 44); Lede(stringResource(R.string.ob_perday_line)) } }
                            PickerRow(stringResource(R.string.ob_cycle_day), dayOfMonth(d.cycleDay)) { pickingDay = true }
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
                                    JadeField(r.first, { fixedRows[i] = it to r.second; sync() }, Modifier.weight(1.4f), placeholder = stringResource(R.string.ob_fixed_label))
                                    JadeField(r.second, { fixedRows[i] = r.first to it; sync() }, Modifier.weight(1f), placeholder = stringResource(R.string.ob_fixed_amount), number = true)
                                    ToolIcon(androidx.compose.material.icons.Icons.Filled.Close, stringResource(R.string.mh_remove)) { fixedRows.removeAt(i); sync() }
                                }
                            }
                            RingButton(stringResource(R.string.ob_fixed_add), icon = androidx.compose.material.icons.Icons.Filled.Add) { fixedRows.add("" to "") }
                            if (d.income > 0) Column(Modifier.padding(top = 8.dp)) {
                                val cc = Onboarding.cycleBudget(d)
                                Text(stringResource(R.string.ob_full_cycle), style = jade(13f, FontWeight.SemiBold), color = c.ink3)
                                Big(cur + Money.num(cc), 44, if (cc > 0) c.positive else c.negative)
                                Text(if (d.preset.invest > 0) stringResource(R.string.ob_after_save, cur, Money.num(d.preset.invest)) else stringResource(R.string.ob_after_fixed), style = jade(14f), color = c.ink2)
                            }
                        }
                        Step.gap -> {
                            Title(stringResource(R.string.ob_gap_title)); Lede(stringResource(R.string.ob_gap_body))
                            for ((k, l) in listOf("no" to R.string.gap_no, "family" to R.string.gap_family, "savings" to R.string.gap_savings)) Choice(stringResource(l), d.gap == k) { d = d.copy(gap = k, modules = null) }
                        }
                        Step.mapped -> {
                            val perDay = Onboarding.perDay(d)
                            if (perDay != null) { Big("≈ $cur${Money.num(perDay)}", 64); StoryLine(stringResource(R.string.ob_mapped_line)) }
                            else { StoryBig(stringResource(R.string.ob_mapped_none), tint); StoryLine(stringResource(R.string.ob_mapped_none_line)) }
                            Lede(stringResource(R.string.ob_mapped_next))
                        }
                        Step.connect -> {
                            Title(stringResource(R.string.ob_connect_title)); Lede(stringResource(R.string.ob_connect_body))
                            Choice(stringResource(R.string.ob_door_bank), byBank, stringResource(R.string.ob_door_bank_d)) { byBank = true; byHand = false; advance() }
                            Choice(stringResource(R.string.ob_door_hand), byHand, stringResource(R.string.ob_door_hand_d, stringResource(R.string.app_name))) { byHand = true; byBank = false; advance() }
                        }
                        Step.concierge -> {
                            Title(stringResource(R.string.ob_con_title)); Lede(stringResource(R.string.ob_con_body))
                            OutlinedTextField(said, { said = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.ob_con_field)) })
                            Text(if (thinking) stringResource(R.string.ob_con_thinking, stringResource(R.string.app_name)) else aiNote ?: stringResource(R.string.ob_con_note, stringResource(R.string.app_name)), style = jade(14f), color = c.ink2)
                            TextButton({
                                thinking = true; val draft = d; val text = said; val appN = context.getString(R.string.app_name); val cur = Money.symbol((Onboarding.countryDefaults[draft.country] ?: Onboarding.countryDefaults.getValue("OTHER")).first)
                                scope.launch {
                                    val reply = withTimeoutOrNull(Concierge.TIMEOUT_MS) { try { val t = app.ask!!.names.tagger(); withContext(Dispatchers.IO) { AskApi(app.cloud).ask(Concierge.question, emptyList(), Concierge.context(draft, text, cur), null, t::persons, extra = listOf(text)) } } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (_: Exception) { null } }
                                    aiNote = reply?.let(AskReply::prose)?.ifEmpty { null } ?: Concierge.fallback(draft, appN); thinking = false
                                }
                            }, enabled = !thinking) { Text(stringResource(R.string.ob_con_go, stringResource(R.string.app_name))) }
                        }
                        Step.modules -> {
                            Title(stringResource(R.string.ob_mod_title)); Lede(stringResource(R.string.ob_mod_body))
                            val on = d.modules ?: d.preset.mods
                            for (m in Modules.all) Choice(m.label, m.id in on, m.description) { d = d.copy(modules = Onboarding.toggling(m.id, d)) }
                        }
                        Step.building -> {
                            // three true lines, then the button; sliding out, it stays finished rather than following the next step's clock
                            val played = if (step == s && timed) fill.floatValue else 1f
                            val beat = (played * 3).toInt().coerceAtMost(2)
                            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { MoneyTree(if (still) 1.0 else played.toDouble(), 190.dp) }
                            Text(stringResource(listOf(R.string.ob_build_1, R.string.ob_build_2, R.string.ob_build_3)[beat]), style = jade(24f, FontWeight.SemiBold), color = c.ink, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                            Text(stringResource(R.string.ob_build_note), style = jade(15f), color = c.ink3, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
                        }
                        Step.firstLook -> {
                            Title(stringResource(R.string.ob_allset, if (firstName.isEmpty()) "" else ", $firstName"))
                            val db = app.db
                            val p = db?.profile
                            if (p != null && d.income > 0) {
                                val b = CycleBounds.offset(0, db.cycleRule, today)
                                val budget = jade.core.Budget.of(p).sharing(b)
                                val left = max(b.end.serial - today.serial + 1, 1)
                                Big(cur + Money.num(max(0.0, budget.viewBudget)), 72)
                                Text(stringResource(if (b.share < 1) R.string.ob_look_first else R.string.ob_look_title), style = jade(22f, FontWeight.Medium), color = c.ink)
                                Lede(stringResource(R.string.ob_look_day, cur + Money.num(max(0.0, budget.viewBudget) / left), left))
                                // D-engineering-5 #10: which figure is the short first cycle, which a full one
                                if (b.share < 1) Lede(stringResource(R.string.ob_look_short, left, cur + Money.num(max(0.0, budget.viewBudget)), cur + Money.num(jade.core.Budget.of(p).viewBudget)))
                                if (d.preset.invest > 0) Text(stringResource(R.string.ob_look_year, cur, Money.num(d.preset.invest), cur, Money.num(d.preset.invest * 12)), style = jade(15f, FontWeight.Medium), color = c.positive)
                            } else Lede(stringResource(R.string.ob_look_none))
                            Lede(stringResource(R.string.ob_look_honest))
                        }
                        Step.nudges -> {
                            Coin(72)
                            Title(stringResource(R.string.ob_nudge_title)); Lede(stringResource(R.string.ob_nudge_body))
                            for (l in listOf(R.string.ob_nudge_1, R.string.ob_nudge_2, R.string.ob_nudge_3)) Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Text("✓", style = jade(15f, FontWeight.Bold), color = c.positive)
                                Text(stringResource(l), style = jade(16f), color = c.ink, modifier = Modifier.weight(1f))
                            }
                        }
                    }
                    if (failed && s == step) Text(stringResource(R.string.ob_error), style = jade(14f, FontWeight.SemiBold), color = c.negative)
                }
            }
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                val filled = when (step) { Step.goal -> d.goals.isNotEmpty(); Step.stability -> d.stability != null; Step.building -> beatDone || paused; else -> true }
                if (isBeat) TextButton({ advance() }, Modifier.fillMaxWidth().height(54.dp)) { Text(stringResource(R.string.ob_tap_on), style = jade(14f), color = c.ink3) }
                else PrimaryButton(stringResource(when (step) { Step.welcome -> R.string.ob_start; Step.connect -> R.string.ob_later; Step.building -> R.string.ob_see; Step.nudges -> R.string.ob_nudge_on; else -> R.string.ob_next }), enabled = filled, onClick = {
                    sync()
                    when (step) {
                        Step.connect -> { byHand = false; byBank = false; advance() }
                        // the profile is written on leaving the modules, so First look shows the real budget; a failed write keeps the draft
                        Step.modules -> scope.launch {
                            failed = false
                            try { val draft = d; app.createWith { Onboarding.finish(draft, it, today) }; advance() } catch (_: Exception) { failed = true }
                        }
                        Step.nudges -> if (Build.VERSION.SDK_INT >= 33 && !NudgeScheduler.permitted(context)) ask.launch(Manifest.permission.POST_NOTIFICATIONS) else finish(true)
                        else -> advance()
                    }
                })
                if (step == Step.welcome) {
                    TextButton(onImport, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_have_backup, stringResource(R.string.app_name)), style = jade(14.5f, FontWeight.Medium), color = c.accent) }
                    TextButton(onDemo, Modifier.fillMaxWidth()) { Text(stringResource(R.string.demo_try), color = c.ink2) }
                }
                if (step == Step.nudges) TextButton({ finish(false) }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.ob_nudge_off), style = jade(14.5f, FontWeight.Medium), color = c.accent) }
            }
        }
    }
    if (picking) AlertDialog(onDismissRequest = { picking = false }, title = { Text(stringResource(R.string.ob_country)) },
        text = { LazyColumn { items(Onboarding.countries) { (code, name) -> Text(name, style = jade(15f), color = c.ink, modifier = Modifier.fillMaxWidth().clickable { d = d.copy(country = code); picking = false }.padding(vertical = 10.dp)) } } },
        confirmButton = { TextButton({ picking = false }) { Text(stringResource(R.string.cancel)) } })
    if (pickingDay) AlertDialog(onDismissRequest = { pickingDay = false }, title = { Text(stringResource(R.string.ob_cycle_day)) },
        text = { LazyColumn { items((1..28).toList()) { n -> Text(dayOfMonth(n), style = jade(15f), color = c.ink, modifier = Modifier.fillMaxWidth().clickable { d = d.copy(cycleDay = n); pickingDay = false }.padding(vertical = 10.dp)) } } },
        confirmButton = { TextButton({ pickingDay = false }) { Text(stringResource(R.string.cancel)) } })
}

/** German writes the ordinal with a dot, not a suffix. */
private fun dayOfMonth(n: Int): String {
    if (Locale.getDefault().language == "de") return "$n. des Monats"
    val suffix = when (n) { 1, 21 -> "st"; 2, 22 -> "nd"; 3, 23 -> "rd"; else -> "th" }
    return "$n$suffix of the month"
}

@Composable private fun Title(t: String) = Text(t, style = jade(31f, FontWeight.Bold), color = Jade.colors.ink)
@Composable private fun Lede(t: String) = Text(t, style = jade(16f), color = Jade.colors.ink2)
@Composable private fun StoryBig(t: String, tint: Color) = Text(t, style = jade(40f, FontWeight.Bold), color = tint)
@Composable private fun StoryLine(t: String) = Text(t, style = jade(22f, FontWeight.Medium), color = Jade.colors.ink)
@Composable private fun Big(t: String, size: Int, color: Color = Jade.colors.positive) = Text(t, style = jade(size.toFloat(), FontWeight.Bold, tabular = true), color = color, maxLines = 1)

@Composable
private fun Coin(size: Int) = JadeCoin(size)

/** Plain until picked, then filled moss with cream type. */
@Composable
private fun Choice(label: String, on: Boolean, sub: String? = null, onClick: () -> Unit) {
    val c = Jade.colors
    val shape = RoundedCornerShape(18.dp)
    val onFill = MaterialTheme.colorScheme.onPrimary
    Column(Modifier.fillMaxWidth().background(if (on) c.accent else c.surface, shape).border(1.dp, if (on) c.accent else c.hairline, shape).clip(shape).bounceClick(to = 0.98f, onClick = onClick).padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(label, style = jade(16f, FontWeight.SemiBold), color = if (on) onFill else c.ink)
        sub?.let { Text(it, style = jade(13.5f), color = if (on) onFill.copy(alpha = 0.82f) else c.ink2) }
    }
}
