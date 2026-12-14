package app.finly.mobile

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.drawscope.withTransform
import jade.core.LoginSeason
import jade.core.LoginTree
import jade.core.SavingsTree
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

private fun hex(v: Long, a: Float = 1f) = Color(0xFF000000 or v).copy(alpha = a)
private fun path(cmds: List<LoginTree.Cmd>) = Path().apply {
    for (c in cmds) when (c) {
        is LoginTree.Cmd.Move -> moveTo(c.p.x.toFloat(), c.p.y.toFloat())
        is LoginTree.Cmd.Line -> lineTo(c.p.x.toFloat(), c.p.y.toFloat())
        is LoginTree.Cmd.Cubic -> cubicTo(c.a.x.toFloat(), c.a.y.toFloat(), c.b.x.toFloat(), c.b.y.toFloat(), c.e.x.toFloat(), c.e.y.toFloat())
        is LoginTree.Cmd.Quad -> quadraticTo(c.a.x.toFloat(), c.a.y.toFloat(), c.e.x.toFloat(), c.e.y.toFloat())
        LoginTree.Cmd.Close -> close()
    }
}

/** CSS `cubic-bezier()`, solved for y at a given x. */
internal object Ease {
    private fun curve(x1: Double, y1: Double, x2: Double, y2: Double): (Double) -> Double = { x ->
        if (x <= 0) 0.0 else if (x >= 1) 1.0 else {
            fun b(t: Double, a: Double, c: Double) = 3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * c + t * t * t
            var lo = 0.0; var hi = 1.0; var t = x
            repeat(40) { t = (lo + hi) / 2; if (b(t, x1, x2) < x) lo = t else hi = t }
            b(t, y1, y2)
        }
    }
    val trunk = curve(0.3, 0.9, 0.35, 1.0); val limb = curve(0.3, 0.75, 0.35, 1.0); val unfurl = curve(0.28, 1.3, 0.45, 1.0); val rise = curve(0.22, 1.0, 0.36, 1.0); val inOut = curve(0.42, 0.0, 0.58, 1.0)
}

/** The time of year the login tree stands in, and whether snow falls on it. Debug: `--es jade_season autumn` forces one. */
data class LoginScenery(val season: LoginSeason, val snow: Boolean) {
    /** Cooler under snow, warmer in autumn and summer, grey-green under monsoon cloud. Always light, as the splash is. */
    val paper: List<Color> get() = when {
        snow -> listOf(hex(0xEEF1F2), hex(0xDFE5E7))
        season == LoginSeason.spring -> listOf(hex(0xF4F3EC), hex(0xE8EADD))
        season == LoginSeason.summer -> listOf(hex(0xF6F1E5), hex(0xEDE5D2))
        season == LoginSeason.monsoon -> listOf(hex(0xE9ECE8), hex(0xD9DFDB))
        season == LoginSeason.winter -> listOf(hex(0xF4F2ED), hex(0xEAE8E1))
        else -> listOf(hex(0xF5EFE5), hex(0xEBE1D0))
    }
    companion object {
        @Volatile var forced: String? = null
        val now: LoginScenery get() {
            val region = java.util.Locale.getDefault().country.ifEmpty { null }
            val d = java.time.LocalDate.now()
            val s = forced?.let { f -> LoginSeason.entries.firstOrNull { it.name == f } } ?: LoginSeason.on(d.monthValue, d.dayOfMonth, region)
            return LoginScenery(s, LoginSeason.snows(s, region))
        }
    }
}

/** Painted from `LoginTree` and animated as web/index.html's CSS does: the trunk pushes up out of the ground, each limb wipes in along its length, each leaf fades in and sways for ever. Then the breeze and the season's dressing. Port of TreeArt.swift. */
internal object TreeArt {
    private val leafColors = listOf(hex(0xB4C795), hex(0x93AF6E), hex(0x6E8F55), hex(0x4B6B44))
    private val stem = hex(0x2B2822); private val bark = hex(0x3B3428); private val bark2 = hex(0x5E5344)
    private val autumnColors = listOf(hex(0xD8A445), hex(0xC2703A), hex(0x9E4E30), hex(0xB59A4A)); private val autumnWash = listOf(hex(0xB9822F), hex(0x9E5229), hex(0x7C3A24), hex(0x8E7835))
    private const val FIT_X = 55f; private const val FIT_Y = 166f; private const val FIT_W = 280f; private const val FIT_H = 365f; const val FOOT = 509f
    private val outlines = LoginTree.outlines.map(::path); private val washes = LoginTree.washes.map(::path)
    private val midrib = path(LoginTree.midrib); private val veins = path(LoginTree.veinPairs)
    private val trunk = path(LoginTree.trunk); private val ridge = path(LoginTree.ridge)
    private class L(val ribbon: Path, val spine: Path, val w: Float, val delay: Double, val duration: Double)
    private val limbs = LoginTree.drawing.first.map { l -> L(path(l.ribbon), Path().apply { l.spine.forEachIndexed { i, p -> if (i == 0) moveTo(p.x.toFloat(), p.y.toFloat()) else lineTo(p.x.toFloat(), p.y.toFloat()) } }, l.maskWidth.toFloat(), l.delay, l.duration) }
    private val leaves = LoginTree.drawing.second
    private val pivots = (0 until 3).map { i -> val a = outlines[i].getBounds(); val b = washes[i].getBounds().translate(-3f, -2.5f); Offset((min(a.left, b.left) + max(a.right, b.right)) / 2, max(a.bottom, b.bottom)) }

    private class Blade(val x: Float, val y: Float, val rotation: Double, val scale: Float, val variant: Int, val c1: Int, val c2: Int, val delay: Double, val swayDelay: Double, val swayPeriod: Double, val swayAngle: Double, val index: Int)
    private fun inLeaf(l: LoginTree.Leaf, along: Double): Offset { val a = l.rotation * Math.PI / 180; val d = 45 * l.scale * along; return Offset((l.at.x + d * sin(a)).toFloat(), (l.at.y - d * cos(a)).toFloat()) }
    private val crown: List<Blade> = leaves.mapIndexed { i, l -> val p = inLeaf(l, 0.12); Blade(p.x, p.y, l.rotation + (if (i % 2 == 0) 28 else -28), (l.scale * 0.92).toFloat(), (l.variant + 1) % 3, min(3, l.c1 + 1), 3, l.delay + 0.06, l.swayDelay + 0.4, l.swayPeriod * 1.13, l.swayAngle, i + 1) } +
        leaves.mapIndexed { i, l -> Blade(l.at.x.toFloat(), l.at.y.toFloat(), l.rotation, l.scale.toFloat(), l.variant, l.c1, l.c2, l.delay, l.swayDelay, l.swayPeriod, l.swayAngle, i) }

    fun sceneryFade(t: Double, settled: Boolean, still: Boolean) = if (settled || still) 1.0 else clamp((t - 1.5 * LoginTree.PACE) / 1.4)
    private fun clamp(x: Double) = min(1.0, max(0.0, x))
    private fun wind(s: LoginSeason) = when (s) { LoginSeason.monsoon -> 2.4; LoginSeason.autumn -> 1.4; LoginSeason.winter, LoginSeason.festive -> 0.8; else -> 1.0 }
    private fun bend(t: Double, wind: Double): Float { val gust = max(0.0, sin(2 * Math.PI * t / 11.3)).pow(6); return (0.0065 * wind * (0.6 * sin(2 * Math.PI * t / 7.3) + 0.25 * sin(2 * Math.PI * t / 3.1 + 1) + 0.9 * gust)).toFloat() }
    private fun sway(t: Double, period: Double, angle: Double): Double { val ph = t.rem(period) / period; return if (ph < 0.5) -angle + 2 * angle * Ease.inOut(ph / 0.5) else angle - 2 * angle * Ease.inOut((ph - 0.5) / 0.5) }

    fun DrawScope.paintLeaf(variant: Int, fill: Color, wash: Color, alpha: Float = 1f) {
        val o = outlines[variant]
        drawPath(o, fill, alpha)
        drawPath(o, stem.copy(alpha = 0.17f * alpha), style = Stroke(0.7f))
        translate(-3f, -2.5f) { drawPath(washes[variant], wash.copy(alpha = 0.6f * alpha)) }
        clipPath(o) {
            drawPath(midrib, stem.copy(alpha = 0.34f * alpha), style = Stroke(1.6f, cap = StrokeCap.Round))
            drawPath(veins, stem.copy(alpha = 0.24f * alpha), style = Stroke(0.9f))
        }
    }
    private fun leafPaint(b: Blade, s: LoginSeason): Pair<Color, Color> { val i = b.index; if (s == LoginSeason.autumn && (i * 7) % 10 < 4) { val a = (i * 3) % 4; return autumnColors[a] to autumnWash[a] }; return leafColors[b.c1] to leafColors[b.c2] }

    private fun DrawScope.dot(c: Color, p: Offset, r: Float) = drawCircle(c, r, p)
    private fun DrawScope.flower(p: Offset, r: Float, petal: Color, alpha: Float, heart: Color = hex(0xE3B651)) {
        for (k in 0 until 5) { val a = k * 2 * Math.PI / 5 - Math.PI / 2; dot(petal.copy(alpha = alpha), Offset(p.x + r * 1.05f * cos(a).toFloat(), p.y + r * 1.05f * sin(a).toFloat()), r) }
        dot(heart.copy(alpha = alpha), p, r * 0.72f)
    }

    private val bulbs: List<Pair<Offset, Color>> = listOf(hex(0xF4C75B), hex(0xE7884F), hex(0xD6564B), hex(0xF7E3A3)).let { h -> leaves.mapIndexedNotNull { i, l -> if (i % 3 == 0) inLeaf(l, 0.55) to h[(i / 3) % 4] else null } }
    private val starAt = Offset(196f, leaves.minOf { inLeaf(it, 1.0).y } - 6)
    private val star = Path().apply { for (k in 0 until 10) { val a = k * Math.PI / 5 - Math.PI / 2; val r = if (k % 2 == 0) 9f else 3.8f; val x = starAt.x + r * cos(a).toFloat(); val y = starAt.y + r * sin(a).toFloat(); if (k == 0) moveTo(x, y) else lineTo(x, y) }; close() }
    private val blossom = leaves.mapIndexedNotNull { i, l -> if (i % 4 == 1) inLeaf(l, 0.8) to (i % 8 == 1) else null }
    private class Sc(val x: Float, val y: Float, val r: List<Double>)
    private fun scatter(seed: Int, n: Int, spread: Double): List<Sc> { val g = LoginTree.RNG(seed); return List(n) { var x = 195 + (g.next() + g.next() - 1) * spread; if (abs(x - 195) < 16) x += if (x < 195) -16 else 16; val y = 503 + g.next() * 16; Sc(x.toFloat(), y.toFloat(), List(4) { g.next() }) }.sortedBy { it.y } }
    private val fallen = scatter(907, 26, 125.0); private val blooms = scatter(911, 16, 135.0); private val tufts = scatter(919, 12, 140.0)
    private val puddles = listOf(Rect(105f, 513f, 153f, 521f), Rect(240f, 516f, 296f, 525f), Rect(182f, 524f, 222f, 530f))
    private val drift = Path().apply { moveTo(52f, 519f); cubicTo(92f, 507f, 140f, 500f, 195f, 499f); cubicTo(250f, 500f, 300f, 507f, 338f, 519f); cubicTo(300f, 525f, 90f, 525f, 52f, 519f) }
    private class Gift(val x: Float, val bottom: Float, val w: Float, val h: Float, val box: Long, val ribbon: Long, val onGround: Boolean)
    private val gifts = listOf(Gift(143f, 508f, 22f, 28f, 0x4B6B44, 0xE2BE5E, true), Gift(214f, 507f, 30f, 19f, 0xC9A24A, 0xB5523F, true), Gift(220f, 488f, 17f, 13f, 0xF2EBDD, 0xB5523F, false), Gift(247f, 510f, 23f, 23f, 0x6E86A3, 0xF2EBDD, true), Gift(115f, 513f, 28f, 21f, 0xB5523F, 0xEED9A0, true), Gift(271f, 515f, 17f, 14f, 0xB5523F, 0xF2EBDD, true))
    private class Faller(val leaf: Int, val period: Double, val phase: Double, val spin: Double, val drift: Double, val c: Int, val v: Int)
    private val fallers = LoginTree.RNG(929).let { g -> val n = leaves.size; List(6) { Faller((g.next() * n).toInt() % n, 7.5 + g.next() * 4, g.next(), (g.next() - 0.5) * 2.4, 20 + g.next() * 40, (g.next() * 4).toInt(), (g.next() * 3).toInt()) } }
    private val flakes = LoginTree.RNG(941).let { g -> List(110) { List(7) { g.next() } } }
    private val drops = LoginTree.RNG(953).let { g -> List(110) { List(5) { g.next() } } }

    /** Trimmed growth: the ribbon, kept only under its centreline stroked to the grown length. */
    private fun DrawScope.limb(l: L, p: Float) {
        val m = PathMeasure().apply { setPath(l.spine, false) }; val seg = Path(); m.getSegment(0f, m.length * p, seg, true)
        drawIntoCanvas { c ->
            c.saveLayer(Rect(0f, 0f, 400f, 560f), Paint())
            drawPath(l.ribbon, bark)
            drawPath(seg, Color.Black, style = Stroke(l.w, cap = StrokeCap.Round, join = StrokeJoin.Round), blendMode = BlendMode.DstIn)
            c.restore()
        }
    }

    /**
     * [growth] = the Savings tree (`SavingsTreeArt`): growth stops at that point of the login animation and the whole
     * tree is drawn smaller about its foot; [t] then only drives the sway. Its season dressing is lighter
     * ([savingsDressing]) and never removes a leaf. null = the login tree, unchanged.
     */
    fun DrawScope.draw(t: Double, settled: Boolean, still: Boolean, scene: LoginScenery, growth: SavingsTree.Growth? = null) {
        val k = min(size.width / FIT_W, size.height / FIT_H)
        withTransform({ translate(size.width / 2 - (FIT_X + FIT_W / 2) * k, size.height - (FIT_Y + FIT_H) * k); scale(k, k, Offset.Zero) }) {
            val sp = LoginTree.PACE; val grown = growth == null && (settled || still); val season = scene.season; val w = wind(season)
            val gt = growth?.let { it.clock * sp } ?: t   // the growth clock; the sway keeps t
            val fade = if (growth != null) 1f else sceneryFade(t, settled, still).toFloat()
            val gs = growth?.scale?.toFloat() ?: 1f
            withTransform({ scale(gs, gs, Offset(195.5f, 509f)) }) {   // younger is smaller, about the foot
            if (!scene.snow) { drawOval(stem.copy(alpha = 0.13f), Offset(119f, 498f), Size(152f, 16f)); drawOval(stem.copy(alpha = 0.14f), Offset(161f, 500.5f), Size(68f, 9f)) }
            val b = if (still) 0f else bend(t, w) * clamp((t - 2 * sp) / 2.5).toFloat()
            withTransform({ transform(Matrix().apply { values[Matrix.SkewX] = -b; values[Matrix.TranslateX] = b * FOOT }) }) {
                val e = if (grown) 1f else Ease.trunk(clamp(gt / (0.68 * sp))).toFloat()
                withTransform({ scale(0.7f + 0.3f * e, 0.02f + 0.98f * e, Offset(195.5f, 509f)) }) {
                    drawPath(trunk, bark, 0.4f + 0.6f * e)
                    drawPath(ridge, bark2.copy(alpha = 0.5f * (0.4f + 0.6f * e)), style = Stroke(3.6f, cap = StrokeCap.Round))
                }
                for (l in limbs) {
                    val p = if (grown) 1f else Ease.limb(clamp((gt - l.delay * sp) / (l.duration * sp))).toFloat()
                    if (p <= 0f) continue
                    if (p >= 1f) drawPath(l.ribbon, bark) else limb(l, p)
                }
                for (bl in crown) {
                    var op = 1f
                    if (!grown) { val u = (gt - bl.delay * sp) / (0.78 * sp); if (u <= 0) continue; if (u < 0.36) op = clamp(Ease.unfurl(u / 0.36)).toFloat() }
                    val swing = if (!still && t >= bl.swayDelay) sway(t - bl.swayDelay, bl.swayPeriod, bl.swayAngle * (0.6 + 0.4 * w)).toFloat() else 0f
                    val piv = pivots[bl.variant]
                    withTransform({
                        translate(bl.x, bl.y); rotate(bl.rotation.toFloat(), Offset.Zero)
                        if (swing != 0f) rotate(swing, Offset(piv.x * bl.scale, piv.y * bl.scale))
                        scale(bl.scale, bl.scale, Offset.Zero)
                    }) { val (f, wa) = leafPaint(bl, season); paintLeaf(bl.variant, f, wa, op) }
                }
                if (growth != null) savingsCrown(scene, t, still, growth.clock)
                else if (fade > 0) {
                    if (season == LoginSeason.festive) {
                        bulbs.forEachIndexed { i, (at, c) -> val tw = if (still) 1f else (0.62 + 0.38 * sin(t * 2.3 + i * 1.9)).toFloat(); dot(c.copy(alpha = 0.38f * tw * fade), at, 9f); dot(c.copy(alpha = (0.6f + 0.4f * tw) * fade), at, 3.2f) }
                        val gold = hex(0xE2B54E)
                        dot(gold.copy(alpha = 0.14f * fade), starAt, 13f); drawPath(star, gold.copy(alpha = fade)); drawPath(star, hex(0xB0862E, 0.6f * fade), style = Stroke(0.6f))
                    }
                    if (season == LoginSeason.spring) for ((at, white) in blossom) flower(at, 2.2f, if (white) hex(0xFBF6EE) else hex(0xEFB1BF), fade)
                }
            }
            }
            if (growth != null) {
                if (season == LoginSeason.summer) butterflies(if (still) 3.83 else t, 1f, count = 1)   // still: wings open, beside the crown
                ground(scene, t, still, 1f, savings = true); return@withTransform
            }
            if (fade <= 0) return@withTransform
            ground(scene, t, still, fade)
            if (!still) { fallers(season, t, fade); if (season == LoginSeason.summer) butterflies(t, fade) }
        }
    }

    /** The Savings tree's season in the crown: lights and blossom only on leaves that have opened; the star tops a full crown only. */
    private fun DrawScope.savingsCrown(scene: LoginScenery, t: Double, still: Boolean, clock: Double) {
        fun open(i: Int) = i < leaves.size && leaves[i].delay + 0.28 <= clock
        when (scene.season) {
            LoginSeason.spring -> blossom.forEachIndexed { k, (at, white) -> if (open(4 * k + 1)) flower(at, 2.2f, if (white) hex(0xFBF6EE) else hex(0xEFB1BF), 1f) }
            LoginSeason.festive -> {
                bulbs.forEachIndexed { i, (at, c) -> if (open(3 * i)) { val tw = if (still) 1f else (0.62 + 0.38 * sin(t * 2.3 + i * 1.9)).toFloat(); dot(c.copy(alpha = 0.38f * tw), at, 9f); dot(c.copy(alpha = 0.6f + 0.4f * tw), at, 3.2f) } }
                if (clock >= SavingsTree.CLOCK_FULL - 1e-9) { val gold = hex(0xE2B54E); dot(gold.copy(alpha = 0.14f), starAt, 13f); drawPath(star, gold); drawPath(star, hex(0xB0862E, 0.6f), style = Stroke(0.6f)) }
            }
            else -> {}
        }
    }

    /** [savings]: the Savings tree's lighter ground — no grass, flowers or presents, fewer fallen leaves. */
    private fun DrawScope.ground(scene: LoginScenery, t: Double, still: Boolean, a: Float, savings: Boolean = false) {
        val s = scene.season
        if (!savings && (s == LoginSeason.spring || s == LoginSeason.summer || s == LoginSeason.monsoon)) {
            val blade = hex(if (s == LoginSeason.summer) 0x9AA35F else 0x7E9A5A, 0.85f * a)
            for (g in tufts) { val p = Path(); for (k in 0 until 3) { val dx = (k - 1) * 2.4f; val h = (6 + g.r[k] * 6).toFloat(); val lean = (k - 1) * 2.5f + ((g.r[3] - 0.5) * 3).toFloat(); p.moveTo(g.x + dx, g.y); p.quadraticTo(g.x + dx, g.y - h * 0.6f, g.x + dx + lean, g.y - h) }; drawPath(p, blade, style = Stroke(1.3f, cap = StrokeCap.Round)) }
        }
        if (scene.snow) { drawOval(hex(0xBFC9CE, 0.3f * a), Offset(70f, 516f), Size(250f, 10f)); drawPath(drift, hex(0xFCFCFA, a)); drawPath(drift, hex(0xC4CDD2, 0.7f * a), style = Stroke(0.8f)) }
        when (s) {
            LoginSeason.autumn -> for (f in fallen.take(if (savings) 10 else fallen.size)) withTransform({ translate(f.x, f.y); scale(1f, 0.5f, Offset.Zero); rotate((f.r[0] * 360).toFloat(), Offset.Zero); val q = (0.2 + f.r[1] * 0.12).toFloat(); scale(q, q, Offset.Zero) }) { val c = (f.r[2] * 4).toInt(); paintLeaf((f.r[3] * 3).toInt(), autumnColors[c], autumnWash[c], a) }
            LoginSeason.spring -> if (!savings) { val hues = listOf(hex(0xEFB1BF), hex(0xFBF6EE), hex(0xC4AEDB)); for (b in blooms) { val h = (5 + b.r[0] * 6).toFloat(); val head = Offset(b.x, b.y - h); drawLine(hex(0x7E9A5A, a), Offset(b.x, b.y), head, 1f); flower(head, (1.9 + b.r[1] * 0.7).toFloat(), hues[(b.r[2] * 3).toInt()], a) } }
            LoginSeason.monsoon -> puddles.forEachIndexed { j, r ->
                drawOval(hex(0x95A7AC, 0.38f * a), r.topLeft, r.size)
                drawOval(Color.White.copy(alpha = 0.22f * a), Offset(r.left + r.width * 0.3f - r.width * 0.12f, r.top + r.height * 0.35f - 1), Size(r.width * 0.4f, r.height * 0.3f))
                if (!still) for (q in 0 until 2) { val clock = t * 0.8 + j * 0.37 + q * 0.5; val n = floor(clock); val p = (clock - n).toFloat(); val ox = (sin(n * 12.9898 + (j * 7 + q)) * 0.3).toFloat() * r.width; val w = 2 + 16 * p; drawOval(hex(0x6F8287, 0.55f * (1 - p) * a), Offset(r.center.x + ox - w / 2, r.center.y - w * 0.14f), Size(w, w * 0.28f), style = Stroke(0.8f)) }
            }
            LoginSeason.festive -> if (!savings) for (g in gifts) {
                val l = g.x; val top = g.bottom - g.h; val band = max(2.4f, g.w * 0.12f); val rib = hex(g.ribbon, a); val mid = l + g.w / 2
                if (g.onGround) drawOval(stem.copy(alpha = 0.1f * a), Offset(l - 3, g.bottom - 2.5f), Size(g.w + 6, 5f))
                drawRoundRect(hex(g.box, a), Offset(l, top), Size(g.w, g.h), CornerRadius(1.6f))
                drawRect(Color.Black.copy(alpha = 0.08f * a), Offset(l, top), Size(g.w, max(3f, g.h * 0.18f)))
                drawRect(rib, Offset(mid - band / 2, top), Size(band, g.h)); drawRect(rib, Offset(l, top + g.h * 0.42f - band / 2), Size(g.w, band))
                val loop = g.w * 0.26f
                for (side in listOf(-1f, 1f)) drawOval(rib, Offset(mid + side * loop * 0.55f - loop / 2, top - loop * 0.62f), Size(loop, loop * 0.7f), style = Stroke(1.6f))
            }
            else -> {}
        }
    }

    private fun DrawScope.fallers(s: LoginSeason, t: Double, fade: Float) {
        val count = when (s) { LoginSeason.autumn -> 5; LoginSeason.spring -> 6; LoginSeason.monsoon -> 4; else -> return }
        for (f in fallers.take(count)) {
            val clock = t / f.period + f.phase; val u = clock - floor(clock); val down = min(1.0, u / 0.8)
            val st = inLeaf(leaves[f.leaf], 0.6)
            val d = if (s == LoginSeason.monsoon) f.drift * 2.6 else f.drift * (if (f.spin > 0) 1 else -1)
            val x = st.x + (d * down + 9 * sin(down * Math.PI * 3 + f.phase * 6)).toFloat(); val y = st.y + (FOOT + 3 - st.y) * down.toFloat()
            val op = (minOf(1.0, u / 0.06, (1 - u) / 0.15)).toFloat() * fade
            if (s == LoginSeason.spring) withTransform({ translate(x, y); rotate((u * 360 * f.spin).toFloat(), Offset.Zero) }) { drawOval(hex(0xEFB1BF, op), Offset(-2.1f, -1.3f), Size(4.2f, 2.6f)) }
            else withTransform({ translate(x, y); rotate((u * 300 * f.spin + 40 * sin(u * 9)).toFloat(), Offset.Zero); scale(0.24f, 0.24f, Offset.Zero) }) { if (s == LoginSeason.autumn) paintLeaf(f.v, autumnColors[f.c], autumnWash[f.c], op) else paintLeaf(f.v, leafColors[1 + f.c % 2], leafColors[3], op) }
        }
    }

    private fun DrawScope.butterflies(t: Double, a: Float, count: Int = 2) {
        listOf(0xE0A64FL, 0xA9B9D6L).take(count).forEachIndexed { j, h ->
            val ph = j * 2.4; val x = (195 + 125 * sin(t * 0.21 + ph)).toFloat(); val y = (330 + 85 * sin(t * 0.34 + ph * 1.7) + 6 * sin(t * 2.1 + ph)).toFloat(); val flap = (0.25 + 0.75 * abs(sin(t * 11 + ph))).toFloat()
            withTransform({ translate(x, y); rotate((10 * sin(t * 0.8 + ph)).toFloat(), Offset.Zero); scale(1.7f, 1.7f, Offset.Zero) }) {
                for (sd in listOf(-1f, 1f)) { drawOval(hex(h, a), Offset(sd * 4.2f * flap - 4.2f * flap, -5.5f), Size(8.4f * flap, 7f)); drawOval(hex(h, 0.8f * a), Offset(sd * 3.2f * flap - 3 * flap, 0.5f), Size(6 * flap, 5f)) }
                drawRoundRect(stem.copy(alpha = a), Offset(-0.7f, -4f), Size(1.4f, 8f), CornerRadius(0.7f))
            }
        }
    }

    /** The sky, behind the tree and the copy: snow, monsoon rain under low cloud, a summer sun. */
    fun DrawScope.weather(t: Double, scene: LoginScenery, fade: Float, still: Boolean) {
        if (fade <= 0) return
        val w = size.width; val h = size.height
        when (scene.season) {
            LoginSeason.summer -> { val pulse = if (still) 1f else (0.92 + 0.08 * sin(t * 0.5)).toFloat(); drawRect(Brush.radialGradient(listOf(hex(0xF7DFA0, 0.5f * pulse * fade), hex(0xF7DFA0, 0f)), Offset(w * 0.82f, h * 0.1f), w * 0.7f)) }
            LoginSeason.monsoon -> {
                drawRect(Brush.verticalGradient(listOf(hex(0x8E9A9C, 0.28f * fade), hex(0x8E9A9C, 0f)), 0f, h * 0.45f))
                if (!still) for (d in drops) { val len = (12 + d[3] * 10).toFloat() * density; val span = h + 40; val y = ((d[1] * span + t * (600 + d[2] * 250) * density).rem(span)).toFloat() - 20; val x = (d[0] * (w + 120)).toFloat() - 60 + 0.2f * y; drawLine(hex(0x6F7E84, ((0.18 + d[4] * 0.16).toFloat()) * fade), Offset(x, y), Offset(x - 0.2f * len, y - len), density) }
            }
            else -> {}
        }
        if (!scene.snow) return
        for (f in flakes) { val span = h + 10; val r = (1.8 + f[3] * 2.4).toFloat() * density; val y = ((f[1] * span + t * (18 + f[2] * 24) * density).rem(span)).toFloat() - 5; val x = (f[0] * w).toFloat() + ((6 + f[4] * 12) * sin(t * (0.4 + f[5] * 0.7) + f[6] * 6)).toFloat() * density; drawCircle(Color.White.copy(alpha = 0.95f * fade), r, Offset(x, y)); drawCircle(hex(0xA9B4B9, 0.4f * fade), r, Offset(x, y), style = Stroke(density / 2)) }
    }

    /** The coin: the tree's own leaf on a stem, on forest green. Geometry from coin-forest.svg's 1024 square. */
    fun DrawScope.coin() {
        val r = size.minDimension / 2
        drawCircle(Brush.linearGradient(listOf(hex(0x5A7264), hex(0x3F5147)), Offset.Zero, Offset(0f, size.height)), r)
        val k = size.width / 1024
        scale(k, k, Offset.Zero) {
            drawPath(Path().apply { moveTo(512f, 812f); cubicTo(512f, 780f, 510f, 760f, 506f, 742f) }, hex(0xE9E4D6), style = Stroke(30f, cap = StrokeCap.Round))
            withTransform({ translate(506f, 742f); scale(8f, 8f, Offset.Zero) }) { paintLeaf(0, leafColors[0], leafColors[1]) }
        }
    }
}

@Composable
fun JadeCoin(size: Int = 72) { Canvas(Modifier.size(size.dp)) { with(TreeArt) { coin() } } }
