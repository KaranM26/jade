package app.finly.mobile

import androidx.compose.foundation.layout.fillMaxSize

import android.view.HapticFeedbackConstants
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.material.icons.filled.Add
import androidx.compose.ui.layout.onSizeChanged
import kotlinx.coroutines.launch
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Forum
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.MonetizationOn
import androidx.compose.material.icons.filled.PieChart
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material.icons.filled.TrackChanges
import androidx.compose.material3.ButtonColors
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/** How much of a tab's page the floating bar covers: pages scroll to here, and the bar floats over them. */
val LocalTabInset = compositionLocalOf { 0.dp }

private val floatShadow = Color(0xFF1E2C22)

@Composable
private fun tick(): () -> Unit { val v = LocalView.current; return { v.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) } }

/** Pressed things give a little, on a spring, and tick. Everything tappable in the app goes through this. */
@Composable
private fun pressable(src: MutableInteractionSource, to: Float = 0.97f): Modifier {
    val pressed by src.collectIsPressedAsState()
    val s by animateFloatAsState(if (pressed) to else 1f, spring(Spring.DampingRatioMediumBouncy, Spring.StiffnessMedium), label = "press")
    return Modifier.graphicsLayer { scaleX = s; scaleY = s }
}

@Composable
fun Modifier.bounceClick(enabled: Boolean = true, to: Float = 0.97f, onClick: () -> Unit): Modifier {
    val src = remember { MutableInteractionSource() }; val t = tick()
    return this.then(pressable(src, to)).clickable(src, null, enabled) { t(); onClick() }
}

private val buttonShape = RoundedCornerShape(15.dp)

/** Same parameters as Material's, so a call site needs no change: iOS's height, corners, press and tick. */
/** Set by a sheet around its toolbar: the sheet slides away first, then the button's own action runs. */
private val LocalSheetHide = compositionLocalOf<((() -> Unit) -> Unit)?> { null }

@Composable
private fun sheetAware(onClick: () -> Unit): () -> Unit { val hide = LocalSheetHide.current; return if (hide == null) onClick else ({ hide(onClick) }) }

@Composable
fun Button(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, shape: Shape = buttonShape, colors: ButtonColors = ButtonDefaults.buttonColors(), content: @Composable RowScope.() -> Unit) {
    val src = remember { MutableInteractionSource() }; val t = tick(); val go = sheetAware(onClick)
    androidx.compose.material3.Button({ t(); go() }, modifier.then(pressable(src)).heightIn(min = 52.dp), enabled, shape, colors, interactionSource = src, content = content)
}

@Composable
fun OutlinedButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, content: @Composable RowScope.() -> Unit) {
    val src = remember { MutableInteractionSource() }; val t = tick(); val c = Jade.colors
    androidx.compose.material3.OutlinedButton({ t(); onClick() }, modifier.then(pressable(src)).heightIn(min = 50.dp), enabled, buttonShape, ButtonDefaults.outlinedButtonColors(contentColor = c.accent), border = BorderStroke(1.dp, if (enabled) c.ink3.copy(alpha = 0.55f) else c.hairline), interactionSource = src) {
        ProvideTextStyle(jade(15.5f, FontWeight.SemiBold)) { content() }
    }
}

@Composable
fun TextButton(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, content: @Composable RowScope.() -> Unit) {
    val src = remember { MutableInteractionSource() }; val t = tick(); val go = sheetAware(onClick)
    androidx.compose.material3.TextButton({ t(); go() }, modifier.then(pressable(src, 0.95f)), enabled, interactionSource = src, content = content)
}

/** Every dialog in the app rises as a sheet, with the iOS toolbar: the way out on the left, the title between, the action on the right. Same parameters as Material's AlertDialog. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AlertDialog(onDismissRequest: () -> Unit, confirmButton: @Composable () -> Unit, modifier: Modifier = Modifier, dismissButton: (@Composable () -> Unit)? = null, title: (@Composable () -> Unit)? = null, text: (@Composable () -> Unit)? = null) {
    val c = Jade.colors; val state = rememberModalBottomSheetState(skipPartiallyExpanded = true); val scope = androidx.compose.runtime.rememberCoroutineScope()
    // a toolbar button slides the sheet down before its action; if the action kept the sheet (a validation message), it comes back up
    val hide: (() -> Unit) -> Unit = { act -> scope.launch { state.hide(); act(); kotlinx.coroutines.delay(80); state.show() } }
    ModalBottomSheet(onDismissRequest, modifier, state, containerColor = c.bg, contentColor = c.ink, shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp), scrimColor = Color.Black.copy(alpha = 0.32f),
        dragHandle = { Box(Modifier.padding(top = 8.dp, bottom = 2.dp).size(36.dp, 5.dp).background(c.ink3.copy(alpha = 0.35f), CircleShape)) }) {
        Column(Modifier.navigationBarsPadding().imePadding().padding(bottom = 10.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) { androidx.compose.runtime.CompositionLocalProvider(LocalSheetHide provides hide) { dismissButton?.invoke() } }
                Box(Modifier.weight(2.2f), contentAlignment = Alignment.Center) { ProvideTextStyle(jade(16.5f, FontWeight.SemiBold).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center)) { title?.invoke() } }
                Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) { ProvideTextStyle(jade(15f, FontWeight.SemiBold)) { androidx.compose.runtime.CompositionLocalProvider(LocalSheetHide provides hide) { confirmButton() } } }
            }
            text?.let { body -> Column(Modifier.weight(1f, fill = false).padding(horizontal = 20.dp, vertical = 8.dp)) { ProvideTextStyle(jade(15f)) { body() } } }
        }
    }
}

/** An inset group of rows on one card, as iOS's grouped lists. */
@Composable
fun GroupCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Jade.colors.surface).padding(vertical = 3.dp), content = content)
}

@Composable
fun SectionLabel(t: String) = Text(t, Modifier.padding(start = 18.dp, top = 8.dp, bottom = 2.dp), style = jade(15f), color = Jade.colors.ink3)

/** A row that goes somewhere: its name and a chevron. `divider` draws the hairline under it. */
@Composable
fun NavRow(title: String, enabled: Boolean = true, divider: Boolean = true, onClick: () -> Unit) {
    val c = Jade.colors
    Column(Modifier.fillMaxWidth().bounceClick(enabled, 0.99f, onClick)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f), style = jade(16.5f), color = if (enabled) c.ink else c.ink3)
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = c.ink3)
        }
        if (divider) Box(Modifier.padding(start = 18.dp, end = 18.dp).fillMaxWidth().height(1.dp).background(c.hairline))
    }
}

/** The round glass button at the top of a page. A solid surface and a soft shadow: real backdrop blur is not available below Android 12. */
@Composable
fun GlassCircle(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(modifier.size(48.dp).shadow(8.dp, CircleShape, ambientColor = floatShadow, spotColor = floatShadow).background(Jade.colors.surface, CircleShape), contentAlignment = Alignment.Center) { content() }
}

data class TabItem(val key: String, val label: String, val icon: ImageVector)

/** The floating pill. The selection is a lens that slides between tabs on a spring. */
@Composable
fun FloatingTabBar(items: List<TabItem>, selected: String, modifier: Modifier = Modifier, onPick: (String) -> Unit) {
    val c = Jade.colors; val shape = RoundedCornerShape(36.dp)
    BoxWithConstraints(modifier.fillMaxWidth().height(72.dp).shadow(14.dp, shape, ambientColor = floatShadow, spotColor = floatShadow).background(c.surface, shape).padding(4.dp)) {
        val w = maxWidth / items.size.coerceAtLeast(1); val i = items.indexOfFirst { it.key == selected }.coerceAtLeast(0)
        val x by animateDpAsState(w * i, spring(0.72f, 420f), label = "lens")
        Box(Modifier.offset(x = x).width(w).fillMaxHeight().background(c.ink.copy(alpha = 0.08f), RoundedCornerShape(32.dp)))
        Row(Modifier.fillMaxWidth().fillMaxHeight()) {
            for (t in items) Column(Modifier.weight(1f).fillMaxHeight().bounceClick(to = 0.9f) { onPick(t.key) }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                val on = t.key == selected
                Icon(t.icon, null, Modifier.size(26.dp), tint = if (on) c.accent else c.ink)
                Spacer(Modifier.height(2.dp))
                Text(t.label, style = jade(11f, FontWeight.Medium), color = if (on) c.accent else c.ink, maxLines = 1)
            }
        }
    }
}

/** The search pill floating over Overview. */
@Composable
fun FloatingSearch(label: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val c = Jade.colors; val shape = RoundedCornerShape(30.dp)
    Row(modifier.fillMaxWidth().height(54.dp).shadow(10.dp, shape, ambientColor = floatShadow, spotColor = floatShadow).background(c.surface, shape).bounceClick(to = 0.98f, onClick = onClick).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(Icons.Filled.Search, null, Modifier.size(22.dp), tint = c.ink2)
        Text(label, style = jade(17f), color = c.ink3)
    }
}

fun moduleIcon(id: String): ImageVector = when (id) {
    "history" -> Icons.Filled.History; "plan" -> Icons.Filled.TrackChanges; "shop" -> Icons.Filled.ShoppingCart; "subscriptions" -> Icons.Filled.Repeat; "savings" -> Icons.Filled.MonetizationOn
    "debt" -> Icons.Filled.CreditCard; "portfolio" -> Icons.AutoMirrored.Filled.ShowChart; "watchlist" -> Icons.Filled.AutoAwesome; else -> Icons.Filled.PieChart
}
val tabOverview get() = Icons.Filled.PieChart; val tabMoney get() = Icons.Filled.AccountBalanceWallet; val tabInvest get() = Icons.AutoMirrored.Filled.ShowChart; val tabChats get() = Icons.Filled.Forum; val tabSettings get() = Icons.Filled.Settings

/** The chips at the top of a group: an icon and a name, filled when picked. */
@Composable
fun GroupChips(ids: List<String>, picked: String, label: (String) -> String, onPick: (String) -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (id in ids) {
            val on = id == picked; val s = RoundedCornerShape(22.dp)
            Row(Modifier.height(40.dp).background(if (on) c.accent else c.surface, s).border(1.dp, if (on) c.accent else c.hairline, s).bounceClick(to = 0.94f) { onPick(id) }.padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(moduleIcon(id), null, Modifier.size(19.dp), tint = if (on) c.onAccent else c.ink2)
                Text(label(id), style = jade(14.5f, FontWeight.Medium), color = if (on) c.onAccent else c.ink, maxLines = 1)
            }
        }
    }
}

/** What sits under every tab page's title: the demo banner, then a group's chips. Provided by the tabs, so it scrolls with the page as on iOS. */
val LocalPageTop = compositionLocalOf<@Composable () -> Unit> { {} }

/** A tab page's large title, with an optional control at its right, then the page top. */
@Composable
fun PageTitle(t: String, trailing: (@Composable () -> Unit)? = null, top: Boolean = true) {
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(t, Modifier.weight(1f), style = jade(34f, FontWeight.Bold), color = Jade.colors.ink, maxLines = 1)
            trailing?.invoke()
        }
        if (top) LocalPageTop.current()
    }
}

/** The bottom of a scrolling page, so its last row clears the floating bar. */
@Composable fun tabBottom(): PaddingValues = PaddingValues(bottom = LocalTabInset.current)

data class Stat(val label: String, val value: String, val tint: Color? = null)

/** A hairline, then label-over-value cells across the card: iOS's StatStrip. */
@Composable
fun StatStrip(cells: List<Stat>, modifier: Modifier = Modifier) {
    val c = Jade.colors
    Column(modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.hairline))
        Row(Modifier.fillMaxWidth().padding(top = 12.dp)) {
            for (s in cells) Column(Modifier.weight(1f)) {
                Text(s.label, style = jade(11.5f), color = c.ink3, maxLines = 1)
                Text(s.value, style = jade(14.5f, FontWeight.SemiBold, tabular = true), color = s.tint ?: c.ink, maxLines = 1)
            }
        }
    }
}

/** A module's hero, as iOS: a spaced caps label with a pill or an action at the right, the figure at 44, a line under it, the stat strip, then anything else. */
@Composable
fun HeroCard(label: String, figure: String, modifier: Modifier = Modifier, figureColor: Color = Jade.colors.ink, unit: String? = null, sub: String? = null,
             pill: String? = null, pillColor: Color = Jade.colors.positive, corner: (@Composable () -> Unit)? = null, stats: List<Stat> = emptyList(), more: @Composable ColumnScope.() -> Unit = {}) {
    val c = Jade.colors
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.surface).padding(horizontal = 20.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(label.uppercase(), Modifier.weight(1f), style = jade(12f, FontWeight.SemiBold).copy(letterSpacing = androidx.compose.ui.unit.TextUnit(0.07f, androidx.compose.ui.unit.TextUnitType.Em)), color = c.ink3, maxLines = 1)
            pill?.let { Text(it, Modifier.background(pillColor, CircleShape).padding(horizontal = 9.dp, vertical = 3.dp), style = jade(12f, FontWeight.SemiBold), color = c.onAccent, maxLines = 1) }
            corner?.invoke()
        }
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Text(figure, style = jade(44f, FontWeight.Bold, tabular = true), color = figureColor, maxLines = 1)
            unit?.let { Text(it, Modifier.padding(bottom = 9.dp), style = jade(16f, FontWeight.SemiBold), color = c.ink2) }
        }
        sub?.let { Text(it, style = jade(13.5f), color = c.ink2) }
        if (stats.isNotEmpty()) StatStrip(stats, Modifier.padding(top = 8.dp))
        more()
    }
}

/** iOS's inset grouped section: a header above the card, a footer under it, rows on one surface. */
@Composable
fun Section(header: String? = null, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        header?.let { SectionLabel(it); Spacer(Modifier.height(4.dp)) }
        GroupCard(content = content)
        footer?.let { SectionFooter(it) }
    }
}

@Composable
fun SectionFooter(t: String) = Text(t, Modifier.padding(start = 18.dp, end = 18.dp, top = 8.dp), style = jade(13f), color = Jade.colors.ink3)

/** Plain words inside a card: an empty state or a note. */
@Composable
fun CardNote(t: String, color: Color = Jade.colors.ink2) = Text(t, Modifier.padding(horizontal = 18.dp, vertical = 14.dp), style = jade(14f), color = color)

/** A list row as iOS draws them: a tinted icon, a title over a quiet line, the figure at the right. */
@Composable
fun ItemRow(title: String, modifier: Modifier = Modifier, icon: ImageVector? = null, iconTint: Color = Jade.colors.accent, lead: (@Composable () -> Unit)? = null, sub: String? = null, badge: String? = null,
            value: String? = null, valueColor: Color = Jade.colors.ink, valueSub: String? = null, dim: Boolean = false, divider: Boolean = true, onClick: (() -> Unit)? = null, trailing: (@Composable () -> Unit)? = null, below: (@Composable ColumnScope.() -> Unit)? = null) {
    val c = Jade.colors
    Column(modifier.fillMaxWidth().background(c.surface).then(if (onClick != null) Modifier.bounceClick(to = 0.99f, onClick = onClick) else Modifier)) {
        Row(Modifier.fillMaxWidth().graphicsLayer { alpha = if (dim) 0.6f else 1f }.padding(horizontal = 18.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (lead != null) Box(Modifier.width(28.dp), contentAlignment = Alignment.Center) { lead() }
            else if (icon != null) Icon(icon, null, Modifier.size(20.dp).width(28.dp), tint = iconTint)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(title, Modifier.weight(1f, fill = false), style = jade(15.5f), color = c.ink, maxLines = 1)
                    badge?.let { Text(it, Modifier.background(c.warn.copy(alpha = 0.14f), CircleShape).padding(horizontal = 7.dp, vertical = 2.dp), style = jade(11f, FontWeight.SemiBold), color = c.warn) }
                }
                sub?.let { Text(it, style = jade(12.5f), color = c.ink3, maxLines = 2) }
            }
            if (value != null) Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(value, style = jade(15f, FontWeight.SemiBold, tabular = true), color = valueColor, maxLines = 1)
                valueSub?.let { Text(it, style = jade(11.5f), color = c.ink3, maxLines = 1) }
            }
            trailing?.invoke()
        }
        below?.let { Column(Modifier.padding(start = 18.dp, end = 18.dp, bottom = 12.dp), content = it) }
        if (divider) Box(Modifier.padding(start = if (icon != null || lead != null) 58.dp else 18.dp).fillMaxWidth().height(1.dp).background(c.hairline))
    }
}

/** An action inside a group: accent words after an icon, as iOS's Label buttons in a List. */
@Composable
fun ActionRow(label: String, icon: ImageVector = Icons.Filled.Add, enabled: Boolean = true, divider: Boolean = false, onClick: () -> Unit) {
    val c = Jade.colors; val tint = if (enabled) c.accent else c.ink3
    Column(Modifier.fillMaxWidth().bounceClick(enabled, 0.99f, onClick)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(icon, null, Modifier.size(20.dp).width(28.dp), tint = tint)
            Text(label, style = jade(16f), color = tint)
        }
        if (divider) Box(Modifier.padding(start = 58.dp).fillMaxWidth().height(1.dp).background(c.hairline))
    }
}

/** iOS's trailing swipe: drag a row left to show the red action, or all the way to take it. A row that moved swallows its own tap. */
@Composable
fun SwipeAction(label: String, onAction: () -> Unit, content: @Composable () -> Unit) {
    val c = Jade.colors; val scope = androidx.compose.runtime.rememberCoroutineScope(); val t = tick()
    val x = remember { androidx.compose.animation.core.Animatable(0f) }
    val density = androidx.compose.ui.platform.LocalDensity.current; val open = with(density) { -112.dp.toPx() }
    var width by androidx.compose.runtime.remember { androidx.compose.runtime.mutableFloatStateOf(1f) }
    val snap = spring<Float>(0.8f, 500f)
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(0.dp)).onSizeChanged { width = it.width.toFloat().coerceAtLeast(1f) }) {
        Box(Modifier.matchParentSize().background(c.negative).bounceClick(x.value < -4f, 1f) { t(); onAction(); scope.launch { x.snapTo(0f) } }, contentAlignment = Alignment.CenterEnd) {
            Text(label, Modifier.width(with(density) { (-x.value).toDp() }.coerceAtLeast(0.dp)).padding(horizontal = 10.dp), style = jade(14f, FontWeight.SemiBold), color = Color.White, maxLines = 2, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        }
        Box(Modifier.offset { androidx.compose.ui.unit.IntOffset(x.value.toInt(), 0) }.draggable(rememberDraggableState { d -> scope.launch { x.snapTo((x.value + d).coerceIn(-width, 0f)) } }, Orientation.Horizontal,
            onDragStopped = { v ->
                when {
                    x.value < -width * 0.55f -> { x.animateTo(-width, snap); t(); onAction(); x.snapTo(0f) }
                    x.value < open / 2 || v < -1200f -> x.animateTo(open, snap)
                    else -> x.animateTo(0f, snap)
                }
            })) {
            content()
            // an open row closes on a tap rather than opening what it shows
            if (x.value < -4f) Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, null) { scope.launch { x.animateTo(0f, snap) } })
        }
    }
}

/** iOS's segmented picker: a tinted track, the picked segment raised on it. */
@Composable
fun <T> Segmented(options: List<T>, picked: T, label: (T) -> String, onPick: (T) -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().height(36.dp).background(c.ink.copy(alpha = 0.07f), RoundedCornerShape(10.dp)).padding(2.dp)) {
        for (o in options) {
            val on = o == picked
            Box(Modifier.weight(1f).fillMaxHeight().then(if (on) Modifier.shadow(2.dp, RoundedCornerShape(8.dp)).background(c.surface, RoundedCornerShape(8.dp)) else Modifier).bounceClick(to = 0.96f) { onPick(o) }, contentAlignment = Alignment.Center) {
                Text(label(o), style = jade(13.5f, if (on) FontWeight.SemiBold else FontWeight.Medium), color = c.ink)
            }
        }
    }
}

/** A full-screen page that rises like an iOS sheet and sinks again, whichever way it is closed. The content gets the close that animates. */
@Composable
fun SheetPage(onClose: () -> Unit, content: @Composable (close: () -> Unit) -> Unit) {
    val off = motionOff(); val scope = androidx.compose.runtime.rememberCoroutineScope()
    val y = remember { androidx.compose.animation.core.Animatable(if (off) 0f else 1f) }
    androidx.compose.runtime.LaunchedEffect(Unit) { y.animateTo(0f, androidx.compose.animation.core.tween(420, easing = setEase)) }
    var closing by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(false) }
    val close: () -> Unit = { if (!closing) { closing = true; scope.launch { if (!off) y.animateTo(1f, androidx.compose.animation.core.tween(260, easing = androidx.compose.animation.core.FastOutLinearInEasing)); onClose() } } }
    androidx.compose.ui.window.Dialog(onDismissRequest = close, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(Modifier.fillMaxSize().graphicsLayer { translationY = size.height * y.value; shape = RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp); clip = y.value > 0.001f }) { content(close) }
    }
}

/** iOS's sheet toolbar: the way out at the left, the title centred, actions at the right. */
@Composable
fun SheetToolbar(title: String, left: (@Composable () -> Unit)? = null, right: @Composable RowScope.() -> Unit = {}) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp).heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) { ProvideTextStyle(jade(16f)) { left?.invoke() } }
        Text(title, Modifier.weight(1.8f), style = jade(16.5f, FontWeight.SemiBold).copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), color = Jade.colors.ink, maxLines = 1)
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.End, verticalAlignment = Alignment.CenterVertically) { ProvideTextStyle(jade(16f, FontWeight.SemiBold)) { right() } }
    }
}

/** A round icon in a toolbar. */
@Composable
fun ToolIcon(icon: ImageVector, label: String, onClick: () -> Unit) {
    Box(Modifier.size(44.dp).bounceClick(to = 0.9f, onClick = onClick).semantics { contentDescription = label }, contentAlignment = Alignment.Center) { Icon(icon, null, Modifier.size(23.dp), tint = Jade.colors.accent) }
}

/** The capsule that moves a flow on, as iOS: moss when it can, a faint track when it cannot. */
@Composable
fun PrimaryButton(text: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val c = Jade.colors
    Box(modifier.fillMaxWidth().height(54.dp).background(if (enabled) c.accent else c.ink.copy(alpha = 0.08f), CircleShape).bounceClick(enabled, 0.97f, onClick), contentAlignment = Alignment.Center) {
        Text(text, style = jade(17f, FontWeight.SemiBold), color = if (enabled) c.onAccent else c.ink3)
    }
}

/** A secondary capsule: accent words in a thin accent ring. */
@Composable
fun RingButton(text: String, modifier: Modifier = Modifier, icon: ImageVector? = null, onClick: () -> Unit) {
    val c = Jade.colors
    Row(modifier.fillMaxWidth().height(50.dp).border(1.2.dp, c.accent.copy(alpha = 0.45f), CircleShape).clip(CircleShape).bounceClick(to = 0.97f, onClick = onClick), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center) {
        icon?.let { Icon(it, null, Modifier.size(19.dp).padding(end = 2.dp), tint = c.accent); Spacer(Modifier.width(6.dp)) }
        Text(text, style = jade(15.5f, FontWeight.SemiBold), color = c.accent)
    }
}

/** A filled field on the surface, as iOS's: with a label, the label sits at the left and the value at the right. */
@Composable
fun JadeField(value: String, onChange: (String) -> Unit, modifier: Modifier = Modifier, label: String? = null, placeholder: String = "", number: Boolean = false, singleLine: Boolean = true,
              ime: androidx.compose.ui.text.input.ImeAction = androidx.compose.ui.text.input.ImeAction.Default, onIme: (() -> Unit)? = null, fill: Color? = null) {
    val c = Jade.colors
    androidx.compose.foundation.text.BasicTextField(value, onChange, modifier.fillMaxWidth(), singleLine = singleLine, maxLines = if (singleLine) 1 else 4,
        textStyle = jade(16f, tabular = number).copy(color = c.ink, textAlign = if (label != null) androidx.compose.ui.text.style.TextAlign.End else androidx.compose.ui.text.style.TextAlign.Start),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(c.accent),
        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = if (number) androidx.compose.ui.text.input.KeyboardType.Decimal else androidx.compose.ui.text.input.KeyboardType.Text, imeAction = ime),
        keyboardActions = androidx.compose.foundation.text.KeyboardActions { onIme?.invoke() },
        decorationBox = { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).background(fill ?: c.surface, RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                label?.let { Text(it, style = jade(16f), color = c.ink, maxLines = 1) }
                Box(Modifier.weight(1f), contentAlignment = if (label != null) Alignment.CenterEnd else Alignment.CenterStart) {
                    if (value.isEmpty()) Text(placeholder, style = jade(16f), color = c.ink3, maxLines = 1)
                    inner()
                }
            }
        })
}

/** A row that opens a picker: its name, the current value in accent, a chevron. */
@Composable
fun PickerRow(label: String, value: String, onClick: () -> Unit) {
    val c = Jade.colors
    Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).background(c.surface, RoundedCornerShape(14.dp)).clip(RoundedCornerShape(14.dp)).bounceClick(to = 0.98f, onClick = onClick).padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, Modifier.weight(1f), style = jade(16f), color = c.ink, maxLines = 1)
        Text(value, style = jade(16f), color = c.accent, maxLines = 1)
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(20.dp), tint = c.ink3)
    }
}
