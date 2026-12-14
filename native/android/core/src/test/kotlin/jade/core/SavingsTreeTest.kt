package jade.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same values as SavingsTreeTests.swift. */
class SavingsTreeTest {
    @Test fun growthEnds() {
        assertEquals(SavingsTree.Growth(1.2, 0.62), SavingsTree.growth(0.0))
        assertEquals(SavingsTree.Growth(2.25, 1.0), SavingsTree.growth(1.0))
        assertEquals(SavingsTree.growth(0.0), SavingsTree.growth(-3.0))
        assertEquals(SavingsTree.growth(1.0), SavingsTree.growth(7.0))
        assertEquals(SavingsTree.growth(0.0), SavingsTree.growth(Double.NaN))
    }

    @Test fun growthMiddle() {
        val g = SavingsTree.growth(0.5)
        assertEquals(1.725, g.clock, 1e-9); assertEquals(0.81, g.scale, 1e-9)
    }

    @Test fun saplingHasLeaves() = assertTrue(LoginTree.drawing.second.count { it.delay + 0.28 <= SavingsTree.CLOCK_FLOOR } >= 2)

    @Test fun fullClockIsFull() {
        assertTrue(LoginTree.drawing.second.all { it.delay + 0.28 <= SavingsTree.CLOCK_FULL })
        assertTrue(LoginTree.drawing.first.all { it.delay + it.duration <= SavingsTree.CLOCK_FULL })
    }

    @Test fun changeIsInCash() {
        assertEquals(SavingsTree.Change.first, SavingsTree.change(null, 3000.0, "EUR"))
        assertEquals(SavingsTree.Change.same, SavingsTree.change(3000.0, 3009.0, "EUR"))
        assertEquals(SavingsTree.Change.grew, SavingsTree.change(3000.0, 3011.0, "EUR"))
        assertEquals(SavingsTree.Change.shrank, SavingsTree.change(3000.0, 2989.0, "EUR"))
        assertEquals(SavingsTree.Change.first, SavingsTree.change(Double.NaN, 3000.0, "EUR"))
        assertEquals(SavingsTree.Change.same, SavingsTree.change(3000.0, 3000.0 + FX.threshold(10.0, "DKK") * 0.9, "DKK"))
    }
}
