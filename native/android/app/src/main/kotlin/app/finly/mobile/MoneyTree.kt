package app.finly.mobile

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import jade.core.TreeLayout
import jade.core.SavingsTree
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

private data class Sway(val a: Double, val d: Double, val dl: Double)
private val sway = listOf(Sway(2.9, 5.2, -1.1), Sway(3.3, 6.1, -0.3), Sway(3.1, 5.6, -2.0), Sway(3.6, 4.8, -0.8), Sway(4.0, 5.9, -1.6))
private val shades = listOf(listOf(0xFF529A76, 0xFF2C6E52, 0xFF154533), listOf(0xFF6FBF93, 0xFF3E9370, 0xFF1E5943), listOf(0xFF93D2AE, 0xFF5FB588, 0xFF2F7357)).map { l -> l.map { Color(it) } }
private val wood = listOf(Color(0xFF5E4230), Color(0xFF8A6448), Color(0xFF5E4230))

/** The jade plant in its pot, from the web's SVG geometry (a 140 × 152 box). Leaves fill the branch tips as the safety net fills. `grew` sprouts the newest leaf once. Still when animations are off. */
@Composable
fun MoneyTree(h: Double, size: Dp = 148.dp, grew: Boolean = false, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current
    val still = remember { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    var t by remember { mutableFloatStateOf(0f) }
    if (!still) LaunchedEffect(Unit) { val born = withFrameMillis { it }; while (true) withFrameMillis { t = (it - born) / 1000f } }
    val label = stringResource(R.string.tree_label)
    Canvas(modifier.width(size).aspectRatio(140f / 152f).semantics { contentDescription = label }) {
        val k = this.size.width / 140f
        scale(k, k, Offset.Zero) { tree(h, grew, t.toDouble()) }
    }
}

private fun path(f: Path.() -> Unit) = Path().apply(f)

private fun DrawScope.tree(h: Double, grew: Boolean, t: Double) {
    drawOval(Color(20 / 255f, 30 / 255f, 20 / 255f, 0.14f), Offset(39f, 143f), Size(62f, 8f))
    drawPath(path { moveTo(50f, 118f); lineTo(54f, 143f); quadraticTo(54.5f, 146f, 58f, 146f); lineTo(82f, 146f); quadraticTo(85.5f, 146f, 86f, 143f); lineTo(90f, 118f); close() },
        Brush.horizontalGradient(0f to Color(0xFF8A5230), 0.35f to Color(0xFFC08658), 0.62f to Color(0xFFC08658), 1f to Color(0xFF8A5230), startX = 50f, endX = 90f))
    drawRoundRect(Color.White.copy(alpha = 0.2f), Offset(56f, 119f), Size(4.5f, 23f), CornerRadius(2.2f))
    drawRoundRect(Brush.verticalGradient(listOf(Color(0xFFD6A176), Color(0xFFB07445)), 113f, 120.5f), Offset(47f, 113f), Size(46f, 7.5f), CornerRadius(3.6f))
    drawOval(Color(0xFF4A3527), Offset(51f, 113.9f), Size(38f, 5.2f))
    drawPath(path { moveTo(67f, 116f); quadraticTo(68.5f, 108f, 70f, 102f); quadraticTo(71.5f, 108f, 73f, 116f); close() }, Brush.horizontalGradient(wood, 67f, 73f))

    // the canopy sways from its foot: -2° … +2.1° over 7 s
    rotate((0.05 - 2.05 * cos(2 * PI * t / 7)).toFloat(), Offset(70f, 102f)) {
        for (c in TreeLayout.clusters) {
            val bx = c.bx.toFloat(); val by = c.by.toFloat()
            drawPath(path { moveTo(70f, 102f); quadraticTo(Math.round((70 + c.bx) / 2).toFloat(), Math.round(c.by + 14).toFloat(), bx, by) },
                Brush.horizontalGradient(wood, min(70f, bx), max(70f, bx) + 0.1f), style = Stroke(2.8f, cap = StrokeCap.Round))
        }
        var left = TreeLayout.leavesShown(h)
        TreeLayout.clusters.forEachIndexed { i, c ->
            if (left <= 0) return@forEachIndexed
            val take = min(c.leaves.size, left); val isLast = left - take <= 0
            left -= take
            val s = sway[i]
            translate(c.bx.toFloat(), c.by.toFloat()) {
                rotate((-s.a * cos(2 * PI * (t - s.dl) / s.d)).toFloat(), Offset.Zero) {
                    c.leaves.take(take).forEachIndexed { k, l ->
                        // the newest leaf pops in (0 → 1.16 → 1) after a growth
                        var sc = 1.0
                        if (grew && isLast && k == take - 1) {
                            val p = max(0.0, min(1.0, (t - 0.1) / 0.8))
                            sc = if (p < 0.62) 1.16 * p / 0.62 else 1.16 - 0.16 * (p - 0.62) / 0.38
                        }
                        if (sc > 0) leaf(l, sc.toFloat())
                    }
                }
            }
        }
    }
}

/** `jadeLeaf(l)`: a fleshy ellipse with a radial sheen, a shaded underside and a soft highlight. */
private fun DrawScope.leaf(l: TreeLayout.Leaf, sc: Float) = translate(l.dx.toFloat(), l.dy.toFloat()) {
    rotate(l.rot.toFloat(), Offset.Zero) {
        scale(sc, sc, Offset.Zero) {
            val rx = (5.4 + l.sc * 1.4).toFloat(); val ry = (8.2 + l.sc * 2.2).toFloat()
            val c = shades[l.shade]
            drawOval(Brush.radialGradient(0f to c[0], 0.52f to c[1], 1f to c[2], center = Offset(-rx + rx * 2 * 0.34f, -ry + ry * 2 * 0.26f), radius = 0.82f * hypot(rx * 2, ry * 2) / sqrt(2f)), Offset(-rx, -ry), Size(rx * 2, ry * 2))
            drawPath(path { moveTo(-rx * 0.7f, ry * 0.2f); quadraticTo(0f, ry, rx * 0.7f, ry * 0.2f); close() }, Color(8 / 255f, 40 / 255f, 26 / 255f, 0.18f))
            drawOval(Color.White.copy(alpha = 0.24f), Offset(-rx * 0.58f, -ry * 0.7f), Size(rx * 0.6f, ry * 0.6f))
        }
    }
}

/**
 * The Savings tree (journey `watch-my-safety-net-grow`, 2026-11-07): the login tree grown as far as the safety net is
 * full (`SavingsTree.growth`), dressed for the season, on the season's warm paper in both themes. [from] grows it from
 * last visit's health to today's, once — wrap in `key()` to replay. Still when animations are off. Port of SavingsTreeView.
 * The potted [MoneyTree] above stays for onboarding only.
 */
@Composable
fun SavingsTreeArt(h: Double, modifier: Modifier = Modifier, from: Double? = null, height: Dp = 200.dp) {
    val ctx = LocalContext.current
    val still = remember { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
    val scene = remember { LoginScenery.now }
    var t by remember { mutableFloatStateOf(0f) }
    if (!still) LaunchedEffect(Unit) { val born = withFrameMillis { it }; while (true) withFrameMillis { t = (it - born) / 1000f } }
    val shown = if (from == null || still) h else from + (h - from) * Ease.inOut(((t - 0.4) / 2.4).coerceIn(0.0, 1.0))
    Canvas(modifier.fillMaxWidth().height(height).background(Brush.verticalGradient(scene.paper), RoundedCornerShape(16.dp)).padding(top = height * 0.06f)) {
        with(TreeArt) { draw(t.toDouble(), false, still, scene, SavingsTree.growth(shown)) }
    }
}
