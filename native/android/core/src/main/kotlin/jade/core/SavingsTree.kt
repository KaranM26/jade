package jade.core

/**
 * The Savings tree (journey `watch-my-safety-net-grow`, 2026-11-07): the login tree, grown as far as
 * the safety net is full. Health sets how much tree there is; the season only dresses it.
 * Port of SavingsTree.swift — the same numbers; change both together.
 */
object SavingsTree {
    /** Login growth clock (before PACE) of a sapling: trunk and main limbs mostly grown, the first leaves open. Never bare. */
    const val CLOCK_FLOOR = 1.2
    /** Every limb grown and every leaf fully open (the last leaf opens at 1.94 + 0.28). */
    const val CLOCK_FULL = 2.25
    /** The whole tree is drawn this much smaller at h = 0, about its foot. */
    const val SCALE_FLOOR = 0.62
    /** Cash moves under €10 (currency-scaled) are noise, not growth. */
    const val THRESHOLD = 10.0

    data class Growth(val clock: Double, val scale: Double)

    fun growth(h: Double): Growth {
        val x = if (h.isFinite()) h.coerceIn(0.0, 1.0) else 0.0
        return Growth(CLOCK_FLOOR + x * (CLOCK_FULL - CLOCK_FLOOR), SCALE_FLOOR + x * (1 - SCALE_FLOOR))
    }

    enum class Change { first, same, grew, shrank }

    /** Since the last visit, in cash (bank + other savings), never health or the total: a raise that lifts the goal is not shrinking, a stock rally alone is not growth (X17). */
    fun change(lastCash: Double?, nowCash: Double, currency: String?): Change {
        if (lastCash == null || !lastCash.isFinite() || !nowCash.isFinite()) return Change.first
        val t = FX.threshold(THRESHOLD, currency)
        return when { nowCash > lastCash + t -> Change.grew; nowCash < lastCash - t -> Change.shrank; else -> Change.same }
    }
}
