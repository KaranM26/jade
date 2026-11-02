package jade.core

import java.math.BigDecimal
import java.math.RoundingMode
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** What surrounds the login tree: the time of year where the phone is. The region is the phone's locale; nothing here leaves the device. Port of LoginSeason.swift. */
enum class LoginSeason {
    spring, summer, monsoon, autumn, winter, festive;
    companion object {
        private val monsoonRegions = setOf("IN", "BD", "NP", "PK", "LK", "BT", "MM")
        private val southernRegions = setOf("AU", "NZ", "ZA", "AR", "CL", "UY", "PY", "BR", "BO", "PE", "NA", "BW", "LS", "SZ", "MZ", "ZW", "MG", "MU", "FJ")
        /** 1 December to 6 January is festive everywhere; otherwise meteorological seasons. */
        fun on(month: Int, day: Int, region: String?): LoginSeason {
            if (month == 12 || (month == 1 && day <= 6)) return festive
            val r = region?.uppercase() ?: ""
            if (r in monsoonRegions) return when (month) { in 3..5 -> summer; in 6..9 -> monsoon; 10, 11 -> autumn; else -> spring }
            val n = if (r in southernRegions) (month + 5) % 12 + 1 else month
            return when (n) { in 3..5 -> spring; in 6..8 -> summer; in 9..11 -> autumn; else -> winter }
        }
        fun snows(s: LoginSeason, region: String?): Boolean { val r = region?.uppercase() ?: ""; return s == winter || (s == festive && r !in monsoonRegions && r !in southernRegions) }
    }
}

/** The login tree's geometry, from the generator in web/index.html through LoginTree.swift. Same limbs, seeds and leaves; checked against the web painted by headless Chrome. No drawing here. */
object LoginTree {
    const val PACE = 1.32
    data class Pt(val x: Double, val y: Double)
    sealed interface Cmd {
        data class Move(val p: Pt) : Cmd
        data class Line(val p: Pt) : Cmd
        data class Cubic(val a: Pt, val b: Pt, val e: Pt) : Cmd
        data class Quad(val a: Pt, val e: Pt) : Cmd
        data object Close : Cmd
    }

    /** `rng(seed)`, bit for bit: JS multiplies in doubles, losing the low bits past 2^53. */
    class RNG(seed: Int) {
        private var s: Double = (seed.toLong() and 0xFFFFFFFFL).let { if (it == 0L) 1.0 else it.toDouble() }
        fun next(): Double {
            val v = s * 1103515245 + 12345
            val m = v.rem(4294967296.0)
            s = ((if (m < 0) m + 4294967296.0 else m).toLong() and 0x7fffffffL).toDouble()
            return s / 0x7fffffff
        }
    }

    private val tok = Regex("[MLCQZ]|-?(?:\\d+\\.?\\d*|\\.\\d+)")
    fun parse(d: String): List<Cmd> {
        val t = tok.findAll(d).map { it.value }.toList(); val out = mutableListOf<Cmd>(); var i = 0; var cmd = "M"
        fun num() = t[i++].toDouble()
        fun pt(): Pt { val x = num(); return Pt(x, num()) }
        while (i < t.size) {
            if (t[i].toDoubleOrNull() == null) cmd = t[i++]
            when (cmd) {
                "M" -> { out.add(Cmd.Move(pt())); cmd = "L" }
                "L" -> out.add(Cmd.Line(pt()))
                "C" -> out.add(Cmd.Cubic(pt(), pt(), pt()))
                "Q" -> out.add(Cmd.Quad(pt(), pt()))
                else -> out.add(Cmd.Close)
            }
        }
        return out
    }

    private fun sample(d: String, n: Int, dx: Double, dy: Double): Pair<List<Pt>, Double> {
        val c = parse(d); val p0 = (c[0] as Cmd.Move).p; val k = c[1] as Cmd.Cubic
        fun at(t: Double): Pt { val u = 1 - t; return Pt(u*u*u*p0.x + 3*u*u*t*k.a.x + 3*u*t*t*k.b.x + t*t*t*k.e.x, u*u*u*p0.y + 3*u*u*t*k.a.y + 3*u*t*t*k.b.y + t*t*t*k.e.y) }
        val fine = 2000; val dense = ArrayList<Pt>(fine + 1).apply { add(p0) }; val cum = DoubleArray(fine + 1)
        for (j in 1..fine) { val q = at(j.toDouble() / fine); cum[j] = cum[j - 1] + hypot(q.x - dense[j - 1].x, q.y - dense[j - 1].y); dense.add(q) }
        val len = cum[fine]; val out = mutableListOf<Pt>(); var j = 0
        for (i in 0..n) {
            val target = len * i / n
            while (j < fine && cum[j + 1] < target) j++
            val seg = if (j < fine) cum[j + 1] - cum[j] else 0.0
            val f = if (seg > 0) (target - cum[j]) / seg else 0.0
            val a = dense[j]; val b = dense[min(fine, j + 1)]
            out.add(Pt(a.x + (b.x - a.x) * f + dx, a.y + (b.y - a.y) * f + dy))
        }
        return out to len
    }

    /** Up one side at the half-width there (concave taper, ^1.4), round the tip, back. */
    private fun ribbon(pts: List<Pt>, w0: Double, w1: Double): List<Cmd> {
        val n = pts.size - 1; val l = mutableListOf<Pt>(); val r = mutableListOf<Pt>()
        for (i in 0..n) {
            val a = pts[max(0, i - 1)]; val b = pts[min(n, i + 1)]
            var ux = b.x - a.x; var uy = b.y - a.y; val m = hypot(ux, uy).let { if (it == 0.0) 1.0 else it }; ux /= m; uy /= m
            val hw = (w1 + (w0 - w1) * (1 - i.toDouble() / n).pow(1.4)) / 2
            l.add(Pt(pts[i].x - uy * hw, pts[i].y + ux * hw)); r.add(Pt(pts[i].x + uy * hw, pts[i].y - ux * hw))
        }
        val out = mutableListOf<Cmd>(Cmd.Move(l[0])); for (i in 1..n) out.add(Cmd.Line(l[i]))
        val c = pts[n]; val a0 = atan2(l[n].y - c.y, l[n].x - c.x); val a = pts[max(0, n - 1)]; val fwd = atan2(c.y - a.y, c.x - a.x)
        var mid = a0 + Math.PI / 2; if (cos(mid - fwd) < 0) mid = a0 - Math.PI / 2
        for (k in 1..10) { val ang = a0 + 2 * (mid - a0) * k / 10; out.add(Cmd.Line(Pt(c.x + w1 / 2 * cos(ang), c.y + w1 / 2 * sin(ang)))) }
        for (i in n - 1 downTo 0) out.add(Cmd.Line(r[i]))
        out.add(Cmd.Close)
        return out
    }

    data class Limb(val ribbon: List<Cmd>, val spine: List<Pt>, val maskWidth: Double, val delay: Double, val duration: Double)
    data class Leaf(val at: Pt, val rotation: Double, val scale: Double, val variant: Int, val c1: Int, val c2: Int, val delay: Double, val swayPeriod: Double, val swayDelay: Double, val swayAngle: Double)
    private class Spec(val on: Int?, val at: Double, val d: String, val n: Int, val len: Double, val lean: Double, val w0: Double, val w1: Double, val t0: Double, val t1: Double, val dl: Double, val spread: Double, val seed: Int)
    private val specs = listOf(
        Spec(null, 0.0, "M192 436 C 160 420, 132 404, 104 372", 3, 26.0, 58.0, 11.0, 2.6, 0.62, 1.0, 0.34, 0.30, 13),
        Spec(null, 0.0, "M200 424 C 230 410, 258 396, 286 366", 3, 26.0, 58.0, 11.0, 2.6, 0.62, 1.0, 0.40, 0.30, 29),
        Spec(null, 0.0, "M193 392 C 172 366, 152 344, 130 314", 3, 26.0, 58.0, 8.0, 2.3, 0.62, 1.0, 0.46, 0.30, 43),
        Spec(null, 0.0, "M198 382 C 218 356, 238 336, 262 306", 3, 26.0, 58.0, 8.0, 2.3, 0.62, 1.0, 0.52, 0.30, 59),
        Spec(null, 0.0, "M195 386 C 193 340, 194 300, 196 268", 2, 24.0, 58.0, 8.5, 2.2, 0.74, 1.0, 0.44, 0.24, 73),
        Spec(0, 0.80, "M110 380 C 96 352, 88 330, 86 300", 6, 30.0, 64.0, 4.5, 1.2, 0.14, 1.0, 0.72, 0.46, 101),
        Spec(0, 0.50, "M132 400 C 120 378, 112 358, 110 334", 5, 28.0, 64.0, 4.5, 1.2, 0.16, 1.0, 0.78, 0.42, 107),
        Spec(1, 0.80, "M280 374 C 294 348, 302 326, 304 296", 6, 30.0, 64.0, 4.5, 1.2, 0.14, 1.0, 0.75, 0.46, 113),
        Spec(1, 0.50, "M258 398 C 270 376, 278 356, 280 332", 5, 28.0, 64.0, 4.5, 1.2, 0.16, 1.0, 0.81, 0.42, 127),
        Spec(2, 0.78, "M136 322 C 124 298, 118 276, 120 250", 6, 30.0, 64.0, 4.0, 1.2, 0.14, 1.0, 0.84, 0.46, 131),
        Spec(2, 0.48, "M152 344 C 148 320, 150 302, 158 282", 5, 28.0, 64.0, 4.0, 1.2, 0.16, 1.0, 0.90, 0.42, 139),
        Spec(3, 0.78, "M256 314 C 268 290, 274 268, 272 242", 6, 30.0, 64.0, 4.0, 1.2, 0.14, 1.0, 0.87, 0.46, 149),
        Spec(3, 0.48, "M238 336 C 244 312, 246 294, 240 274", 5, 28.0, 64.0, 4.0, 1.2, 0.16, 1.0, 0.93, 0.42, 151),
        Spec(4, 0.60, "M195 300 C 184 276, 176 254, 178 224", 5, 28.0, 66.0, 3.5, 1.1, 0.16, 1.0, 0.96, 0.42, 163),
        Spec(4, 0.66, "M195 296 C 206 272, 214 250, 212 220", 5, 28.0, 66.0, 3.5, 1.1, 0.16, 1.0, 1.00, 0.42, 173),
        Spec(4, 1.0, "M196 268 C 194 246, 194 224, 196 200", 5, 26.0, 70.0, 3.2, 1.1, 0.16, 1.0, 1.04, 0.40, 181),
    )
    val outlines = listOf(
        "M0 0 C-12-5 -26-8 -33-19 C-40-30 -37-42 -26-47 C-19-50 -13-45 -11-50 C-7-58 7-58 11-50 C13-45 19-50 26-47 C37-42 40-30 33-19 C26-8 12-5 0 0 Z",
        "M0 0 C-14-4 -30-11 -33-24 C-36-38 -25-49 -12-48 C-5-48 -6-54 1-52 C14-49 29-42 31-27 C33-13 14-5 0 0 Z",
        "M0 0 C-10-8 -25-13 -27-27 C-29-41 -18-51 -3-51 C13-51 28-41 26-26 C24-12 11-8 0 0 Z",
    ).map(::parse)
    val washes = listOf(
        "M-2-4 C-11-9 -21-13 -26-21 C-32-30 -29-39 -20-43 C-14-46 -10-41 -8-45 C-5-51 5-51 8-45 C10-41 15-46 21-43 C29-39 32-30 26-21 C21-13 8-9 -2-4 Z",
        "M-2-5 C-13-8 -25-14 -27-25 C-30-36 -21-44 -10-43 C-4-43 -5-48 1-46 C12-43 24-37 26-25 C27-14 11-9 -2-5 Z",
        "M-1-5 C-9-12 -21-16 -23-27 C-25-38 -16-45 -3-45 C10-45 23-37 21-25 C19-13 9-12 -1-5 Z",
    ).map(::parse)
    val midrib = parse("M0 -2 Q1 -26 0 -45")
    val veinPairs: List<Cmd> = buildList {
        for (k in 0 until 4) {
            val y = -11 - k * 9.5; val sp = 10 + k * 3.4; val dy = y - 8 - k * 1.6
            for (s in listOf(-1.0, 1.0)) { add(Cmd.Move(Pt(0.0, y))); add(Cmd.Quad(Pt(s * sp * 0.55, y - 3), Pt(s * sp, dy))) }
        }
    }
    val trunk = parse("M174 509 C 179 497, 181 492, 183 480 C 186 452, 188 424, 190 396 C 191.4 382, 192.6 374, 193.4 366 L 197.6 366 C 198.6 374, 200 382, 202 396 C 204 424, 206 452, 209 480 C 211 492, 213 497, 217 509 Z")
    val ridge = parse("M186 496 C 189 458, 191 420, 193 380 C 194 362, 195 352, 196 346")
    val trunkOrigin = Pt(195.5, 509.0)

    private fun jsRound(x: Double) = floor(x + 0.5)
    /** `x.toFixed(d)` read back: JS rounds the double's EXACT value, ties away from zero. */
    internal fun fixed(x: Double, d: Int) = BigDecimal(x).setScale(d, RoundingMode.HALF_UP).toDouble()

    val drawing: Pair<List<Limb>, List<Leaf>> by lazy {
        val geo = mutableListOf<List<Pt>>(); val limbs = mutableListOf<Limb>(); val leaves = mutableListOf<Leaf>()
        for (s in specs) {
            var dx = 0.0; var dy = 0.0
            if (s.on != null && s.on < geo.size) {
                val st = (parse(s.d)[0] as Cmd.Move).p; val pp = geo[s.on]; val at = pp[min(pp.size - 1, jsRound(s.at * (pp.size - 1)).toInt())]
                dx = at.x - st.x; dy = at.y - st.y
            }
            val (pts, len) = sample(s.d, 44, dx, dy)
            geo.add(pts)
            limbs.add(Limb(ribbon(pts, s.w0, s.w1), pts, s.w0 + 4, s.dl, fixed(0.7 + len / 950, 2)))
            val r = RNG(s.seed); val n = pts.size - 1
            for (k in 0 until s.n) {
                val q = if (s.n == 1) 1.0 else k.toDouble() / (s.n - 1)
                val t = s.t0 + (s.t1 - s.t0) * q
                val i = min(n, jsRound(t * n).toInt())
                val pa = pts[max(0, i - 1)]; val p2 = pts[min(n, i + 1)]
                val th = atan2(p2.y - pa.y, p2.x - pa.x) * 180 / Math.PI
                val side = if (k % 2 == 1) 1.0 else -1.0
                val l = s.len * (1 - q * 0.34) * (0.86 + r.next() * 0.3)
                val rot = th + side * s.lean + 90 + (r.next() - 0.5) * 18
                val shade = (r.next() * 6).toInt()
                val dl = fixed(s.dl + 0.5 + q * s.spread, 2)
                val sd = fixed(5.4 + r.next() * 3.4, 1)
                val sdl2 = fixed(dl - r.next() * 2, 2)
                val sa = fixed(1.6 + r.next() * 2.2, 1)
                val variant = (r.next() * 3).toInt()
                leaves.add(Leaf(pts[i], rot, fixed(l / 52, 3), variant, listOf(0, 1, 2, 1, 3, 2)[shade], listOf(2, 3, 3, 2, 3, 1)[shade], dl, sd, sdl2, sa))
            }
        }
        limbs to leaves
    }
}
