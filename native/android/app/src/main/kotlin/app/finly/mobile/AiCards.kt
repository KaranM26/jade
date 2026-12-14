package app.finly.mobile

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import jade.core.AskApi
import jade.core.AskContext
import jade.core.CalendarDay
import jade.core.ChatMessage
import jade.core.CloudError
import jade.core.Cycle
import jade.core.CycleBounds
import jade.core.CycleSummary
import jade.core.JadeDB
import jade.core.budgetFor
import jade.core.cycleSummary
import jade.core.extraBudget
import jade.core.savingChat
import jade.core.settingCycleSummary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** D7: one `ask-finly` call with `kind: cycle_check`, its own gate, asked for on a tap. Read-only: an action in the reply is dropped. */
@Composable
fun SummaryCard(app: JadeApp, db: JadeDB, today: CalendarDay) {
    val c = Jade.colors; val ctx = LocalContext.current; val scope = rememberCoroutineScope(); val appName = stringResource(R.string.app_name); val names = app.ask?.names
    val bounds = CycleBounds.offset(0, db.cycleRule, today); val b = db.budgetFor(bounds)
    val spent = b?.let { Cycle.totals(db.transactions, db.incomes, bounds, it, db.categoryKeys).spent } ?: 0.0
    val extra = db.extraBudget(bounds)
    var text by remember { mutableStateOf(CycleSummary.valid(db.cycleSummary, today, bounds.start.iso, spent, extra)?.text) }
    var busy by remember { mutableStateOf(false) }; var note by remember { mutableStateOf<String?>(null) }; var needs by remember { mutableStateOf(false) }
    /** The same two lines as iOS: a free week's check used (with the day it comes back), or a paid day's. True to `entitlements.ts` (free 1 a week, Plus 1 a day). */
    fun gateText(g: jade.core.GateDenial): String =
        if (g.tier == "free" || g.reason == "upgrade") ctx.getString(R.string.cs_gate, g.resets?.take(10)?.let { jade.core.Insights.fmtDate(it) } ?: ctx.getString(R.string.cs_gate_monday))
        else ctx.getString(R.string.cs_gate_day)
    fun run() {
        if (!app.isDemo && (!app.signedIn || names?.state != NameModel.State.ready)) { needs = true; return }
        needs = false; val context = AskContext.build(db, today) ?: return
        busy = true; note = null
        scope.launch {
            try {
                val tagger = if (app.isDemo) null else names!!.tagger()
                val out = CycleSummary.clean(withContext(Dispatchers.IO) { AskApi(app.cloud).ask(CycleSummary.question, emptyList(), context, db, { s -> tagger?.persons(s) ?: emptyList() }, CycleSummary.KIND) })
                if (out.isEmpty()) note = ctx.getString(R.string.cs_none) else {
                    text = out
                    app.db?.let { app.commit(it.settingCycleSummary(CycleSummary.Cached(today.iso, bounds.start.iso, Math.round(spent * 100) / 100.0, out, extra))) }
                }
            } catch (e: CloudError.Gate) { note = gateText(e.denial)
            } catch (_: CloudError.NotSignedIn) { needs = true
            } catch (e: kotlinx.coroutines.CancellationException) { throw e
            } catch (e: CloudError) { note = ctx.getString(R.string.cs_failed, appName, jade.core.BankRail.message(e, appName))
            } catch (_: Exception) { note = ctx.getString(R.string.as_names_failed) }
            busy = false
        }
    }
    CardBox {
        val t = text
        when {
            busy -> { Text(stringResource(R.string.cs_loading), style = jade(14f), color = c.ink2); LinearProgressIndicator(Modifier.fillMaxWidth(), color = c.accent) }
            t != null -> {
                Text(stringResource(R.string.cs_title, appName), style = jade(13f, FontWeight.SemiBold), color = c.ink3)
                Text(t, style = jade(14f), color = c.ink)
                Row(horizontalArrangement = Arrangement.spacedBy(androidx.compose.ui.unit.Dp(8f))) {
                    TextButton({ app.db?.savingChat(null, null, listOf(ChatMessage("user", CycleSummary.question), ChatMessage("ai", t)))?.let { (next, thread) -> app.commit(next); app.ask?.let { a -> a.open(thread.id); a.open = true } } }) { Text(stringResource(R.string.cs_chat)) }
                    TextButton(::run) { Text(stringResource(R.string.cs_refresh)) }
                }
            }
            else -> OutlinedButton(::run, Modifier.fillMaxWidth()) { Text(stringResource(R.string.cs_go)) }
        }
        note?.let { Text(it, style = jade(12.5f), color = c.warn) }
        if (needs) {
            if (!app.signedIn) { Text(stringResource(R.string.cs_sign), style = jade(12.5f), color = c.ink2); AccountSection(app) }
            else if (names?.state == NameModel.State.downloading) LinearProgressIndicator({ names.progress }, Modifier.fillMaxWidth(), color = c.accent)
            else { Text(stringResource(R.string.nm_body, appName), style = jade(12.5f), color = c.ink2); OutlinedButton({ names?.download() }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.nm_download)) } }
        }
    }
}

/** Debug builds run screens in the demo, which saves nothing, so they can be driven without real data. */
internal fun debugBuild(c: android.content.Context) = c.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0
