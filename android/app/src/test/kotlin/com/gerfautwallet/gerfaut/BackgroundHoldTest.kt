package com.gerfautwallet.gerfaut

import org.junit.Assert.assertEquals
import org.junit.Test

// What the settings say of Android's hold, from the buckets it moved the
// app to: never the active bucket the app is in while on screen.
class BackgroundHoldTest {
    private val active = 10
    private val workingSet = 20
    private val rare = 40
    private val restricted = 45

    @Test
    fun anAppPutInRareThenOpenedIsStillRare() {
        assertEquals("rare", BackgroundHold.of(false, listOf(workingSet, rare, active), active, true))
    }

    @Test
    fun anAppUsedSinceItWasRareIsHeldNoMore() {
        assertEquals("none", BackgroundHold.of(false, listOf(rare, active, workingSet, active), active, true))
    }

    @Test
    fun theRestrictedBucketOnlyCountsWhereItExists() {
        assertEquals("restricted", BackgroundHold.of(false, listOf(restricted, active), active, true))
        assertEquals("rare", BackgroundHold.of(false, listOf(restricted, active), active, false))
    }

    @Test
    fun theUsersRestrictionWinsWhateverTheBucket() {
        assertEquals("restricted", BackgroundHold.of(true, listOf(active), active, true))
    }

    @Test
    fun withNoChangeKeptTheBucketNowSays() {
        assertEquals("rare", BackgroundHold.of(false, emptyList(), rare, true))
        assertEquals("none", BackgroundHold.of(false, emptyList(), active, true))
    }
}
