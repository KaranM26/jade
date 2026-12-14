package app.finly.mobile

import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.ui.graphics.graphicsLayer
import kotlinx.coroutines.delay
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorProducer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import jade.core.Harvest
import jade.core.Recap
import jade.core.RecapCard
import jade.core.StoryPace

/** A recap ready to show: the closed cycle's start, its cards, and any answer already given. */
data class PendingRecap(val id: String, val cards: List<RecapCard>, val mood: Int?, val prose: String?, val harvest: Harvest?, val treeH: Double = 0.85)

/**
 * Flow 06: one fact per card, full screen, the dots filling on a timer so it plays rather than waits. Tap right for next, left for back.
 * Each card gets time to be read ([StoryPace]) and the whole can be paused; a pause holds across cards.
 * Skip, Android's back or the last card's button all count as seen. NO share button: the numbers stay on the device.
 */
@Composable
fun RecapScreen(r: PendingRecap, onMood: (Int) -> Unit, onDone: () -> Unit) {
    val c = Jade.colors
    val context = LocalContext.current
    // Android's "remove animations" makes every animation end at once, so without this the timer would race through the cards.
    val reduced = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var i by rememberSaveable(r.id) { mutableIntStateOf(0) }
    val cards = r.cards
    val card = cards[i.coerceAtMost(cards.lastIndex)]
    val last = i >= cards.lastIndex
    val next = { if (i < cards.lastIndex) i += 1 }   // reads i now: the tap detector keeps the first composition's lambda
    val back = { if (i > 0) i -= 1 }
    val fill = remember(i) { mutableFloatStateOf(0f) }
    var paused by rememberSaveable(r.id) { mutableStateOf(false) }
    val spoken = remember { screenReaderOn(context) }
    // auto-advance, never past the last card; reduced motion and TalkBack get no timer at all
    val timed = !last && !reduced && !spoken
    val seconds = StoryPace.card(listOfNotNull(card.big, card.line, card.sub,
        r.prose.takeIf { card.kind == RecapCard.Kind.verdict }, r.harvest?.line.takeIf { card.kind == RecapCard.Kind.streak }))
    StoryTimer(fill, seconds, timed && !paused) { next() }
    BackHandler(onBack = onDone)
    val tint = when (card.tone) {
        RecapCard.Tone.pop -> c.positive
        RecapCard.Tone.bad -> c.negative
        RecapCard.Tone.info -> c.accent
        RecapCard.Tone.neutral -> c.ink
    }
    val nextLabel = stringResource(R.string.recap_next); val prevLabel = stringResource(R.string.recap_prev)
    val whereLabel = stringResource(R.string.recap_card_of, i + 1, cards.size)
    Box(Modifier.fillMaxSize().background(c.bg).background(tint.copy(alpha = 0.13f))
        // a third for back, the rest for next
        .pointerInput(Unit) { detectTapGestures { p -> if (p.x < size.width / 3f) back() else next() } }
        .semantics { customActions = listOf(CustomAccessibilityAction(nextLabel) { next(); true }, CustomAccessibilityAction(prevLabel) { back(); true }) }) {
        Column(Modifier.fillMaxSize().safeDrawingPadding().padding(horizontal = 24.dp, vertical = 12.dp)) {
            Row(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = whereLabel }, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                cards.indices.forEach { k ->
                    Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(c.ink.copy(alpha = 0.15f))) {
                        val w = if (k < i) 1f else if (k == i) (if (timed) fill.floatValue else 1f) else 0f
                        Box(Modifier.fillMaxWidth(w).height(3.dp).background(c.ink))
                    }
                }
            }
            Row(Modifier.fillMaxWidth().height(48.dp), verticalAlignment = Alignment.CenterVertically) {
                if (timed) StoryPauseButton(paused) { paused = !paused }
                Spacer(Modifier.weight(1f))
                TextButton(onDone) { Text(stringResource(R.string.recap_skip), style = jade(15f, FontWeight.Medium), color = c.ink2) }
            }
            Spacer(Modifier.weight(1f))
            if (card.kind == RecapCard.Kind.streak) r.harvest?.let { HarvestCoins(it, r.treeH) }
            Text(card.label.uppercase(), style = jade(13f, FontWeight.SemiBold).copy(letterSpacing = 1.sp), color = c.ink2)
            if (card.kind == RecapCard.Kind.mood) {
                Row(Modifier.padding(vertical = 18.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Recap.moods.forEach { m ->
                        val on = r.mood == m.value
                        Box(Modifier.size(56.dp).clip(CircleShape).background(if (on) c.accent.copy(alpha = 0.18f) else c.surface)
                            .border(if (on) 2.dp else 1.dp, if (on) c.accent else c.hairline, CircleShape)
                            .semantics { contentDescription = m.name; selected = on }
                            .clickable { onMood(m.value) }, contentAlignment = Alignment.Center) {
                            Text(m.face, fontSize = 30.sp)
                        }
                    }
                }
            } else {
                BasicText(card.big, Modifier.padding(vertical = 8.dp), style = jade(64f, FontWeight.Bold, tabular = true), color = ColorProducer { tint }, maxLines = 1,
                    autoSize = TextAutoSize.StepBased(minFontSize = 26.sp, maxFontSize = 64.sp))
            }
            Text(card.line, style = jade(22f, FontWeight.Medium), color = c.ink)
            if (card.sub.isNotEmpty()) Text(card.sub, Modifier.padding(top = 10.dp), style = jade(16f), color = c.ink2)
            if (card.kind == RecapCard.Kind.verdict) r.prose?.let { Text(it, Modifier.padding(top = 14.dp), style = jade(16f), color = c.ink2) }
            if (card.kind == RecapCard.Kind.streak) r.harvest?.let { Text(it.line, Modifier.padding(top = 10.dp), style = jade(16f, FontWeight.Medium), color = c.positive) }
            Spacer(Modifier.weight(1f))
            if (last) {
                PrimaryButton(stringResource(R.string.recap_start), onClick = onDone)
            } else {
                Text(stringResource(R.string.recap_tap), Modifier.fillMaxWidth().clearAndSetSemantics {}, style = jade(14f).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = c.ink3)
            }
        }
    }
}

/** D8's harvest: the tree with its coins dropping in. Visual only: no money moves. */
@Composable
private fun HarvestCoins(h: Harvest, treeH: Double) {
    val label = if (h.coins == 1) stringResource(R.string.recap_coin_one) else stringResource(R.string.recap_coins, h.coins)
    val context = LocalContext.current
    val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    Column(Modifier.padding(bottom = 12.dp).clearAndSetSemantics { contentDescription = label }) {
        SavingsTreeArt(treeH, Modifier.width(150.dp), height = 128.dp)   // their own tree, not a stock picture
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            repeat(h.coins) { k ->
                val drop = remember { Animatable(if (still) 1f else 0f) }
                LaunchedEffect(Unit) { if (!still) { delay(150L + k * 220L); drop.animateTo(1f, spring(dampingRatio = 0.6f)) } }
                Box(Modifier.size(18.dp).graphicsLayer { translationY = (1 - drop.value) * -100f; alpha = drop.value.coerceIn(0f, 1f) }.clip(CircleShape).background(Color(0xFFE2B33C)).border(1.5.dp, Color(0xFFB0852A), CircleShape), contentAlignment = Alignment.Center) {
                    Text("€", style = jade(10f, FontWeight.Bold), color = Color(0xFF8A6420))
                }
            }
        }
    }
}
