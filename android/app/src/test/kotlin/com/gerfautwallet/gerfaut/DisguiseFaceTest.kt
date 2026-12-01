package com.gerfautwallet.gerfaut

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// Exactly one launcher entry enabled, whatever cut a swap short.
class DisguiseFaceTest {
    private val launches = listOf(Face.WALLET, Face.CALCULATOR, null)

    @Test
    fun oneEntryEnabledIsTheFaceAndNothingIsMended() {
        for (launched in launches) {
            for (marked in Face.values()) {
                assertEquals(Face.WALLET, DisguiseFace.inForce(true, false, null, launched, marked))
                assertNull(DisguiseFace.toDisable(true, false, null, launched, marked))
                assertEquals(Face.CALCULATOR, DisguiseFace.inForce(false, true, null, launched, marked))
                assertNull(DisguiseFace.toDisable(false, true, null, launched, marked))
            }
        }
    }

    @Test
    fun bothEnabledKeepTheEntryTheTaskCameThrough() {
        for (marked in Face.values()) {
            assertEquals(Face.WALLET, DisguiseFace.inForce(true, true, null, Face.WALLET, marked))
            assertEquals(Face.CALCULATOR, DisguiseFace.toDisable(true, true, null, Face.WALLET, marked))
            assertEquals(Face.CALCULATOR, DisguiseFace.inForce(true, true, null, Face.CALCULATOR, marked))
            assertEquals(Face.WALLET, DisguiseFace.toDisable(true, true, null, Face.CALCULATOR, marked))
        }
    }

    // Started from a widget or a notification, no entry to go by: the
    // face the cut swap was asked for, which its first half marked.
    @Test
    fun bothEnabledWithNoEntryToGoByKeepTheFaceAskedFor() {
        for (marked in Face.values()) {
            assertEquals(marked, DisguiseFace.inForce(true, true, null, null, marked))
            assertEquals(marked.other, DisguiseFace.toDisable(true, true, null, null, marked))
        }
    }

    // An activity rebuilt between the two halves of a swap, as on a
    // configuration change, must not undo the swap.
    @Test
    fun aSwapUnderWayIsLeftToFinishAndWearsItsTarget() {
        for (target in Face.values()) {
            for (launched in launches) {
                for (marked in Face.values()) {
                    assertEquals(target, DisguiseFace.inForce(true, true, target, launched, marked))
                    assertNull(DisguiseFace.toDisable(true, true, target, launched, marked))
                }
            }
        }
    }

    @Test
    fun noEntryEnabledReadsAsUndisguised() {
        assertEquals(Face.WALLET, DisguiseFace.inForce(false, false, null, Face.CALCULATOR, Face.CALCULATOR))
        assertNull(DisguiseFace.toDisable(false, false, null, Face.CALCULATOR, Face.CALCULATOR))
    }
}
