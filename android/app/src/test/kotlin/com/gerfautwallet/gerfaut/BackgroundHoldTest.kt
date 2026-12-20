package com.gerfautwallet.gerfaut

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// What the settings say of Android's hold, from the buckets it moved the
// app to: never the active bucket the app is in while on screen.
class BackgroundHoldTest {
    private val active = 10
    private val workingSet = 20
    private val rare = 40
    private val restricted = 45

    private fun hold(changes: List<Int>, remembered: Int? = null, current: Int = active, restrictedBucket: Boolean = true) =
        BackgroundHold.of(false, changes, remembered, current, restrictedBucket)

    @Test
    fun anAppPutInRareThenOpenedIsStillRare() {
        assertEquals("rare", hold(listOf(workingSet, rare, active)))
    }

    @Test
    fun anAppUsedSinceItWasRareIsHeldNoMore() {
        assertEquals("none", hold(listOf(rare, active, workingSet, active)))
    }

    @Test
    fun theRestrictedBucketOnlyCountsWhereItExists() {
        assertEquals("restricted", hold(listOf(restricted, active)))
        assertEquals("rare", hold(listOf(restricted, active), restrictedBucket = false))
    }

    @Test
    fun theUsersRestrictionWinsWhateverTheBucket() {
        assertEquals("restricted", BackgroundHold.of(true, listOf(active), null, active, true))
    }

    // Rare for longer than Android keeps its events: only the opening
    // is left to read, and the bucket kept at an earlier reading says.
    @Test
    fun aBucketOlderThanTheEventsIsTheOneKept() {
        assertEquals("rare", hold(listOf(active), remembered = rare))
        assertEquals("none", hold(listOf(workingSet, active), remembered = rare))
    }

    @Test
    fun withNothingReadOrKeptTheBucketNowSays() {
        assertEquals("rare", hold(emptyList(), current = rare))
        assertEquals("none", hold(emptyList()))
    }

    @Test
    fun onlyAnAwayBucketIsKept() {
        assertEquals(rare, BackgroundHold.lastAway(listOf(workingSet, rare, active)))
        assertNull(BackgroundHold.lastAway(listOf(active)))
    }
}
