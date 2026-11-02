package app.finly.mobile

import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import kotlin.math.min

/** I2, as Motion.swift: every effect off with animations off, nothing plays on a figure's first paint, and nothing can be left invisible. */
private val springEase = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)
internal val setEase = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)
/** Monotone, so no frame shows a figure the user never had. Overshoot is banned on money. */
private val moneyEase = CubicBezierEasing(0.16f, 1f, 0.3f, 1f)

@Composable
internal fun motionOff(): Boolean { val ctx = LocalContext.current; return remember { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f } }

/** Cards rise 12dp and fade in, 45 ms apart, the first eight only. */
fun Modifier.riseIn(index: Int): Modifier = composed {
    val off = motionOff()
    val p = remember { Animatable(if (off) 1f else 0f) }
    LaunchedEffect(Unit) { if (!off) p.animateTo(1f, tween(500, min(index, 8) * 45, springEase)) }
    val rise = with(LocalDensity.current) { 12.dp.toPx() }
    graphicsLayer { alpha = p.value; translationY = (1 - p.value) * rise }
}

/** A left-to-right wipe, 0.42 s, on arrival: for the hero charts only. */
fun Modifier.drawOn(): Modifier = composed {
    val off = motionOff()
    val p = remember { Animatable(if (off) 1f else 0f) }
    LaunchedEffect(Unit) { if (!off) p.animateTo(1f, tween(420, easing = setEase)) }
    clipToBounds().drawWithContent { clipRect(right = size.width * p.value) { this@drawWithContent.drawContent() } }
}

/** The hero's figure: rolls old to new (the direction is the honesty signal), then pulses once, green up and red down. Silent on first paint and when unchanged. */
@Composable
fun CountingFigure(value: Double, style: TextStyle, color: Color, text: (Double) -> String) {
    val off = motionOff()
    val c = Jade.colors
    var shown by remember { mutableDoubleStateOf(value) }
    var flash by remember { mutableFloatStateOf(0f) }
    var up by remember { mutableFloatStateOf(1f) }
    LaunchedEffect(value) {
        val from = shown
        if (off || from == value || !from.isFinite() || !value.isFinite()) { shown = value; return@LaunchedEffect }
        up = if (value > from) 1f else 0f
        flash = 0.18f
        animate(0f, 1f, animationSpec = tween(1100, easing = setEase)) { v, _ ->
            shown = from + (value - from) * moneyEase.transform(min(1f, v * 1100 / 700))
            flash = 0.18f * (1 - v)
        }
        shown = value; flash = 0f
    }
    Text(text(shown), style = style, color = color, modifier = Modifier.background((if (up == 1f) c.positive else c.negative).copy(alpha = flash), RoundedCornerShape(6.dp)))
}
