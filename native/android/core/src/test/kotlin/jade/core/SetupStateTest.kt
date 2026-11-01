package jade.core

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SetupStateTest {
    private val later = SetupState(deferred = "2026-11-01T10:00:00Z")

    @Test fun onlyADeferralWithNothingLandedShowsTheCard() {
        assertTrue(later.cardNeeded(true, 0, "2026-11-01"))
        assertFalse("an imported or never-deferred store", SetupState().cardNeeded(true, 0, "2026-11-01"))
        assertFalse("one row ends it", later.cardNeeded(true, 1, "2026-11-01"))
        assertFalse("no profile", later.cardNeeded(false, 0, "2026-11-01"))
    }

    @Test fun aDismissalLastsOneCycle() {
        val hidden = later.copy(dismissedCycle = "2026-11-01")
        assertFalse(hidden.cardNeeded(true, 0, "2026-11-01"))
        assertTrue(hidden.cardNeeded(true, 0, "2026-12-01"))
    }
}
