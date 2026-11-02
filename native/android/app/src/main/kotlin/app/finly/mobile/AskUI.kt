package app.finly.mobile

import androidx.compose.ui.draw.clip
import androidx.compose.material3.Icon

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AutoFixHigh
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material.icons.outlined.Forum
import androidx.compose.material.icons.outlined.QuestionAnswer
import androidx.compose.ui.unit.sp

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import jade.core.AIAction
import jade.core.AILogEntry
import jade.core.AskActions
import jade.core.AskApi
import jade.core.AskBar
import jade.core.AskContext
import jade.core.AskEmptyState
import jade.core.AskReply
import jade.core.BankRail
import jade.core.CalendarDay
import jade.core.CategoryLabels
import jade.core.ChatMessage
import jade.core.CloudError
import jade.core.DayText
import jade.core.Money
import jade.core.Purchases
import jade.core.aiLog
import jade.core.chats
import jade.core.deletingChat
import jade.core.savingChat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The Ask screen's state (Flow 05). It routes the input, searches locally or asks Jade, applies at most one action, keeps the session's undo. Every decision lives in core. */
class AskModel(private val app: JadeApp, private val context: Context, private val scope: CoroutineScope, private val appName: String) {
    val names = NameModel(context, scope)
    var open by mutableStateOf(false)
    var page by mutableStateOf("thread")
    var input by mutableStateOf("")
    var messages by mutableStateOf<List<ChatMessage>>(emptyList())
    var inflight by mutableStateOf(false)
    var searchQuery by mutableStateOf<String?>(null)
    var needsSignIn by mutableStateOf(false)
    /** Ask waits for the name model: this card is up instead of anything being sent. */
    var needsModel by mutableStateOf(false)
    var undoableId by mutableStateOf<String?>(null)
    private var threadId: String? = null
    private var threadCreated: String? = null
    private var pending: String? = null

    fun route(): AskBar.Route = AskBar.route(input, app.db?.let { AskBar.SearchIndex(it) } ?: AskBar.SearchIndex(emptyList(), emptyList()), messages.isNotEmpty())

    fun submit() {
        val q = input.trim()
        when (route()) {
            AskBar.Route.empty -> {}
            AskBar.Route.search, AskBar.Route.noMatch -> searchQuery = q
            AskBar.Route.ask -> ask(q)
        }
    }

    fun newChat() { messages = emptyList(); threadId = null; threadCreated = null; searchQuery = null; input = ""; page = "thread" }
    fun open(id: String) {
        val t = app.db?.chats?.firstOrNull { it.id == id } ?: return
        messages = t.messages; threadId = t.id; threadCreated = t.created; searchQuery = null; input = ""; page = "thread"
    }
    fun delete(id: String) { app.db?.let { app.commit(it.deletingChat(id)) }; if (threadId == id) newChat() }

    private fun persist() {
        if (app.isDemo) return
        val out = app.db?.savingChat(threadId, threadCreated, messages) ?: return
        app.commit(out.first); threadId = out.second.id; threadCreated = out.second.created
    }

    private fun say(text: String, isError: Boolean = false, entryId: String? = null) { messages = messages + ChatMessage("ai", text, isError, entryId) }

    /** Nothing leaves the phone before both gates pass: an account, and the name model on this phone. The question stays in the field; a finished download never sends it by itself. */
    fun ask(question: String) {
        val q = question.trim(); if (q.isEmpty() || inflight) return
        if (app.isDemo) {   // answered on the phone by the canned reply; nothing is sent
            messages = messages + ChatMessage("user", q); input = ""; searchQuery = null
            say(AskReply.prose(AskApi(app.cloud).ask(q, emptyList(), "", null, { emptyList() }))); return
        }
        if (!app.signedIn) { pending = q; needsSignIn = true; return }
        if (names.state != NameModel.State.ready) { input = q; searchQuery = null; needsModel = true; return }
        val db = app.db
        val ctx = db?.let { AskContext.build(it, CalendarDay.today()) }
        if (db == null || ctx == null) { say(context.getString(R.string.as_no_budget, appName), isError = true); return }
        val history = AskApi.history(messages.filter { !it.isError }.map { AskApi.Turn(it.role, it.text) })
        messages = messages + ChatMessage("user", q); input = ""; searchQuery = null; inflight = true
        scope.launch {
            try {
                val tagger = names.tagger()
                val raw = withContext(Dispatchers.IO) { AskApi(app.cloud).ask(q, history, ctx, db, tagger::persons) }
                // the answer FIRST, so an action that throws can never lose it
                val prose = AskReply.prose(raw)
                if (prose.isNotEmpty()) say(prose)
                val action = AIAction.parse(raw, Money.symbol(db.profile?.currency), db.profile?.currency)
                if (action != null) apply(action, q) else if (prose.isEmpty()) say(context.getString(R.string.as_empty, appName), isError = true)
            } catch (e: CloudError.Gate) { say(gateNote(e.denial.reason, e.denial.resets))
            } catch (_: CloudError.NotSignedIn) { pending = q; needsSignIn = true
            } catch (_: CloudError.Decoding) { say(context.getString(R.string.as_unreadable, appName), isError = true)
            } catch (e: CloudError) { say(context.getString(R.string.as_unreachable, appName, BankRail.message(e, appName)), isError = true)
            } catch (e: kotlinx.coroutines.CancellationException) { throw e
            } catch (_: Exception) { say(context.getString(R.string.as_names_failed), isError = true); if (names.state != NameModel.State.ready) needsModel = true }
            inflight = false
            persist()
        }
    }

    private fun apply(action: AIAction, question: String) {
        try {
            val fresh = app.db ?: return
            val out = AskActions.apply(action, question, fresh)
            if (!out.db.plaintext.contentEquals(fresh.plaintext)) app.commit(out.db)
            out.entry?.let { undoableId = it.id }
            say(out.note, entryId = out.entry?.id)
        } catch (_: Exception) { say(context.getString(R.string.as_not_made), isError = true) }   // the write and its log row are one store write
    }

    fun undo() {
        val id = undoableId ?: return
        try {
            val (d, note) = AskActions.revert(id, app.db ?: return)
            app.commit(d); undoableId = null; say(note)
        } catch (_: Exception) { say(context.getString(R.string.as_undo_failed), isError = true) }
        persist()
    }

    fun afterSignIn() { needsSignIn = false; pending?.let { pending = null; ask(it) } }
    fun cancelSignIn() { needsSignIn = false; pending = null }

    /** `upgrade` is the free monthly allowance, `limit` the paid soft cap. Neither carries a price, ever. */
    private fun gateNote(reason: String, resets: String?): String {
        val day = resets?.let(CalendarDay::ofIso)?.let(DayText::dm)
        return if (reason == "upgrade") (if (day != null) context.getString(R.string.as_free_on, appName, day) else context.getString(R.string.as_free_next, appName))
            else (if (day != null) context.getString(R.string.as_limit_on, appName, day) else context.getString(R.string.as_limit_next, appName))
    }
}

/** The one line above the tabs: a button, not a field, so the keyboard never covers the screen the question is about. */
@Composable
fun AskBarButton(onClick: () -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().background(c.surface).clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(stringResource(R.string.as_bar, stringResource(R.string.app_name)), style = jade(15f), color = c.ink3)
    }
}

@Composable
fun AskScreen(app: JadeApp, m: AskModel) {
    val c = Jade.colors; val name = stringResource(R.string.app_name)
    SheetPage({ m.open = false }) { close ->
        androidx.activity.compose.BackHandler(m.page != "thread") { m.page = "thread" }
        Column(Modifier.fillMaxSize().background(c.bg).safeDrawingPadding().imePadding()) {
            SheetToolbar(when (m.page) { "chats" -> stringResource(R.string.as_chats); "changes" -> stringResource(R.string.as_changes, name); else -> name },
                left = { TextButton({ if (m.page != "thread") m.page = "thread" else if (m.needsSignIn) m.cancelSignIn() else if (m.needsModel) m.needsModel = false else close() }) {
                    Text(stringResource(if (m.page != "thread") R.string.bk_back else if (m.needsSignIn || m.needsModel) R.string.cancel else R.string.close))
                } }) {
                if (m.page == "thread" && !m.needsSignIn && !m.needsModel && !app.isDemo) ToolIcon(Icons.Outlined.Forum, stringResource(R.string.as_chats)) { m.page = "chats" }
                if (m.page == "thread" && m.messages.isNotEmpty()) ToolIcon(Icons.Outlined.EditNote, stringResource(R.string.as_new), m::newChat)
            }
            when {
                m.page == "chats" -> ChatsPage(app, m)
                m.page == "changes" -> ChangesPage(app)
                m.needsSignIn -> SignInCard(app, m)
                m.needsModel -> ModelCard(m)
                else -> {
                    val scroll = rememberScrollState()
                    LaunchedEffect(m.messages.size, m.inflight) { scroll.animateScrollTo(scroll.maxValue) }
                    Column(Modifier.weight(1f).verticalScroll(scroll).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { Content(app, m) }
                    Composer(m)
                }
            }
        }
    }
}

/** Why the wait, in plain words, before anything is downloaded. */
@Composable
private fun ModelCard(m: AskModel) {
    val c = Jade.colors; val name = stringResource(R.string.app_name); val n = m.names
    LaunchedEffect(n.state) { if (n.state == NameModel.State.ready) m.needsModel = false }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(stringResource(R.string.nm_title), style = jade(20f, FontWeight.Bold), color = c.ink)
        Text(stringResource(R.string.nm_body, name), style = jade(14f), color = c.ink2)
        Text(stringResource(R.string.nm_size), style = jade(14f), color = c.ink2)
        when (n.state) {
            NameModel.State.downloading -> {
                LinearProgressIndicator({ n.progress }, Modifier.fillMaxWidth(), color = c.accent)
                Text(stringResource(R.string.nm_progress, (n.progress * 100).toInt()), style = jade(13f), color = c.ink3)
                TextButton(n::cancel) { Text(stringResource(R.string.cancel)) }
            }
            else -> {
                if (n.state == NameModel.State.failed) Text(stringResource(R.string.nm_failed), style = jade(14f), color = c.negative)
                Button(n::download, Modifier.fillMaxWidth(), shape = RoundedCornerShape(12.dp), colors = ButtonDefaults.buttonColors(containerColor = c.accent, contentColor = c.onAccent)) { Text(stringResource(R.string.nm_download), style = jade(15f, FontWeight.SemiBold), modifier = Modifier.padding(vertical = 4.dp)) }
                TextButton({ m.needsModel = false }, Modifier.fillMaxWidth()) { Text(stringResource(R.string.nm_not_now), style = jade(14f), color = c.ink3) }
            }
        }
        Text(stringResource(R.string.nm_foot, name), style = jade(12f), color = c.ink3)
    }
}

@Composable
private fun SignInCard(app: JadeApp, m: AskModel) {
    val c = Jade.colors
    LaunchedEffect(app.signedIn) { if (app.signedIn) m.afterSignIn() }
    Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        val name = stringResource(R.string.app_name)
        Text(stringResource(R.string.as_sign_in, name, name), style = jade(14f), color = c.ink2)
        AccountSection(app)
    }
}

@Composable
private fun Content(app: JadeApp, m: AskModel) {
    val c = Jade.colors; val db = app.db ?: return; val name = stringResource(R.string.app_name); val q = m.searchQuery
    val cur = Money.symbol(db.profile?.currency)
    when {
        q != null -> {
            val rows = remember(q, db) { Purchases.collapse(AskBar.results(q, db)) }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (rows.isEmpty()) stringResource(R.string.as_no_match, q) else stringResource(R.string.as_count, rows.size, q), Modifier.weight(1f), style = jade(15f, FontWeight.SemiBold), color = c.ink)
                TextButton({ m.searchQuery = null }) { Text(stringResource(R.string.as_clear)) }
            }
            if (rows.isNotEmpty()) Text(stringResource(R.string.as_total, cur + Money.num(rows.fold(0.0) { a, r -> a + r.tx.amount }, 2)), style = jade(13f), color = c.ink2)
            for (r in rows.take(200)) Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(r.tx.merchant, style = jade(14f), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(DayText.short(r.tx.date, CalendarDay.today()) + " · " + (if (r.parts > 1) stringResource(R.string.as_parts, r.parts) else CategoryLabels.label(r.tx.category, db.customCategories)), style = jade(12f), color = c.ink3)
                }
                Text(cur + Money.num(r.tx.amount, 2), style = jade(14f), color = c.ink)
            }
            // the only way from a search to a chat: a tap, never automatic
            TextButton({ m.ask(q) }) { Text(stringResource(R.string.as_instead, name), style = jade(14f, FontWeight.SemiBold), color = c.accent) }
        }
        m.messages.isEmpty() -> {
            val e = remember(db) { AskEmptyState.make(db, CalendarDay.today()) }
            Text(e.opener, style = jade(17f, FontWeight.SemiBold), color = c.ink)
            if (e.questions.isNotEmpty()) Pick(stringResource(R.string.as_ask), e.questions, Icons.Outlined.QuestionAnswer, m::ask)
            if (e.tasks.isNotEmpty()) Pick(stringResource(R.string.as_do), e.tasks, Icons.Outlined.AutoFixHigh, m::ask)
        }
        else -> {
            for (msg in m.messages) Bubble(msg, msg.entryId?.let { id -> db.aiLog.firstOrNull { it.id == id } }, msg.entryId != null && msg.entryId == m.undoableId, cur, app, m::undo)
            if (m.inflight) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(16.dp), color = c.accent, strokeWidth = 2.dp); Text(stringResource(R.string.as_reading, name), style = jade(13f), color = c.ink3)
            }
        }
    }
}

@Composable
private fun Pick(title: String, items: List<String>, icon: androidx.compose.ui.graphics.vector.ImageVector, onPick: (String) -> Unit) {
    val c = Jade.colors
    Text(title.uppercase(), Modifier.padding(top = 8.dp), style = jade(11.5f, FontWeight.SemiBold).copy(letterSpacing = 0.6.sp), color = c.ink3)
    for (i in items) Row(Modifier.fillMaxWidth().background(c.surface, RoundedCornerShape(14.dp)).clip(RoundedCornerShape(14.dp)).bounceClick(to = 0.98f) { onPick(i) }.padding(horizontal = 14.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(icon, null, Modifier.size(19.dp), tint = c.accent)
        Text(i, style = jade(15f), color = c.ink)
    }
}

@Composable
private fun Bubble(msg: ChatMessage, diff: AILogEntry?, canUndo: Boolean, cur: String, app: JadeApp, onUndo: () -> Unit) {
    val c = Jade.colors; val user = msg.role == "user"
    Row(Modifier.fillMaxWidth()) {
        if (user) Spacer(Modifier.weight(0.15f))
        Column(Modifier.weight(0.85f, fill = false).background(if (user) c.accent else c.surface, RoundedCornerShape(18.dp)).padding(horizontal = 14.dp, vertical = 11.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            SelectionContainer { Text(msg.text, style = jade(14f), color = if (user) c.onAccent else if (msg.isError) c.negative else c.ink) }
            if (diff != null) {
                for (d in diff.changes) Text(AskActions.diffLine(d, cur, app.db?.customCategories.orEmpty()), style = jade(13f, FontWeight.Medium), color = c.ink2)
                if (canUndo && diff.status == "applied") TextButton(onUndo) { Text(stringResource(R.string.as_undo), style = jade(13f, FontWeight.SemiBold), color = c.accent) }
                else Text(stringResource(if (diff.status == "reverted") R.string.as_reverted else R.string.as_undo_gone), style = jade(12f), color = c.ink3)
            }
        }
        if (!user) Spacer(Modifier.weight(0.15f))
    }
}

@Composable
private fun Composer(m: AskModel) {
    val c = Jade.colors; val name = stringResource(R.string.app_name); val route = m.route()
    Column(Modifier.background(c.bg).padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            JadeField(m.input, { v -> if ('\n' in v) { m.input = v.replace("\n", ""); m.submit() } else m.input = v }, Modifier.weight(1f), placeholder = stringResource(R.string.as_bar, name), singleLine = false,
                ime = if (route == AskBar.Route.ask) ImeAction.Send else ImeAction.Search, onIme = m::submit)
            // the button names the route BEFORE anything is spent
            TextButton(m::submit, enabled = route != AskBar.Route.empty && !m.inflight) { Text(if (route == AskBar.Route.ask) stringResource(R.string.as_ask_name, name) else stringResource(R.string.as_search), style = jade(15f, FontWeight.SemiBold), color = if (route == AskBar.Route.empty) c.ink3 else c.accent) }
        }
        Text(stringResource(R.string.as_foot, name), style = jade(11f), color = c.ink3)
    }
}

/** The saved conversations, newest first. shortcut: iOS gives these a tab; Android's five tabs are full, so they open from the Ask screen. */
@Composable
internal fun ChatsPage(app: JadeApp, m: AskModel) {
    val c = Jade.colors; val name = stringResource(R.string.app_name); val threads = app.db?.chats.orEmpty()
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (threads.isEmpty()) Text(stringResource(R.string.as_no_chats, name), style = jade(13f), color = c.ink3)
        for (t in threads) Row(Modifier.fillMaxWidth().bounceClick(to = 0.98f) { m.open(t.id); m.open = true }.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(t.title, style = jade(15f, FontWeight.SemiBold), color = c.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                t.messages.lastOrNull()?.let { Text(it.text, style = jade(13f), color = c.ink2, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                Text(t.updated.take(10), style = jade(12f), color = c.ink3)
            }
            TextButton({ m.delete(t.id) }) { Text(stringResource(R.string.as_delete), color = c.negative) }
        }
        TextButton({ m.page = "changes"; m.open = true }) { Text(stringResource(R.string.as_changes, name)) }
    }
}

/** Everything Jade has changed, from the store's `ai_log`. What was done, not what was said. */
@Composable
private fun ChangesPage(app: JadeApp) {
    val c = Jade.colors; val db = app.db ?: return; val cur = Money.symbol(db.profile?.currency); val entries = db.aiLog
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (entries.isEmpty()) Text(stringResource(R.string.as_no_changes, stringResource(R.string.app_name)), style = jade(13f), color = c.ink3)
        for (e in entries) Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(e.question, style = jade(14f, FontWeight.SemiBold), color = c.ink, maxLines = 2, overflow = TextOverflow.Ellipsis)
            for (d in e.changes) Text(AskActions.diffLine(d, cur, db.customCategories), style = jade(13f), color = c.ink2)
            Text(e.createdAt.take(10) + " · " + stringResource(if (e.status == "reverted") R.string.as_st_reverted else R.string.as_st_applied), style = jade(11f), color = c.ink3)
        }
    }
}

/** The model's line in Settings: what it is, and a way to get the space back. */
@Composable
fun NameModelSection(m: AskModel) {
    val c = Jade.colors; val n = m.names
    Text(stringResource(R.string.nm_set_title), style = jade(15f, FontWeight.SemiBold), color = c.ink)
    Text(stringResource(if (n.state == NameModel.State.ready) R.string.nm_set_ready else R.string.nm_set_missing, stringResource(R.string.app_name)), style = jade(12f), color = c.ink3)
    if (n.state == NameModel.State.ready) TextButton(n::remove) { Text(stringResource(R.string.nm_remove), color = c.negative) }
}
