package jade.core

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** `TREE_CLUSTERS` + `TREE_LAYOUT`: five branch tips, eight leaves each, from a seeded LCG. Port of Savings.layout, so every leaf lands where the web draws it. */
object TreeLayout {
    data class Leaf(val dx: Double, val dy: Double, val rot: Double, val shade: Int, val sc: Double)
    data class Cluster(val bx: Double, val by: Double, val leaves: List<Leaf>)
    const val LEAF_TOTAL = 40

    val clusters: List<Cluster> = listOf(70.0 to 92.0, 50.0 to 80.0, 91.0 to 77.0, 60.0 to 58.0, 80.0 to 46.0).mapIndexed { i, tip ->
        var s = (i * 97 + 13).toDouble()
        fun rnd(): Double {
            val d = s * 1103515245.0 + 12345.0                                  // a JS double, rounded
            s = ((d % 4294967296.0).toLong() and 0x7fffffffL).toDouble()         // ToInt32, then & 0x7fffffff
            return s / 0x7fffffff
        }
        val leaves = (0 until 8).map { k ->
            val ang = (-140 + k * (280.0 / 7)) + (rnd() - 0.5) * 16; val dist = 6 + rnd() * 9; val rad = ang * PI / 180
            val dy = -abs(sin(rad)) * dist - rnd() * 3
            Leaf(cos(rad) * dist, dy, ang * 0.35 + (rnd() - 0.5) * 10, k % 3, rnd())
        }
        // higher / back leaves first, so lower ones overlap on top
        Cluster(tip.first, tip.second, leaves.sortedBy { it.dy })
    }

    /** `moneyTree`'s leaf count: never fewer than three, filling the clusters in order. */
    fun leavesShown(h: Double) = max(3, floor(max(0.0, min(1.0, h)) * LEAF_TOTAL + 0.5).toInt())
}
