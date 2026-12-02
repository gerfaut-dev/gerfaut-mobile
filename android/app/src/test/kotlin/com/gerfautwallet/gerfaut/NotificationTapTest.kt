package com.gerfautwallet.gerfaut

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// What a release build keeps of the intent that starts it: a wallet id,
// from a tap on a notice, and nothing else.
class NotificationTapTest {
    private val wallet = "3f2b8c1e-9a4d-4e6f-8b7a-1c2d3e4f5a6b"

    private fun kept(
        action: String? = NotificationTap.ACTION,
        replayed: Boolean = false,
        bytes: Int = 200,
        payload: () -> String?,
    ) = NotificationTap.kept(action, replayed, { bytes }, payload)

    @Test
    fun aTapOnANoticeKeepsItsWallet() {
        assertEquals(wallet, kept { wallet })
    }

    @Test
    fun anyOtherActionKeepsNothingAndReadsNothing() {
        for (action in listOf(null, "android.intent.action.MAIN", "SELECT_FOREGROUND_NOTIFICATION")) {
            assertNull(kept(action = action) { error("read under $action") })
        }
    }

    @Test
    fun aPayloadNotShapedLikeAWalletIdIsDropped() {
        val shapes = listOf(
            null,
            "",
            "../../etc",
            "w1 w2",
            "id\n",
            "x".repeat(65),
            "--dart-flags=--observe",
        )
        for (payload in shapes) {
            assertNull(payload, kept { payload })
        }
    }

    @Test
    fun extrasThatCannotBeReadAreNoTap() {
        assertNull(kept { throw RuntimeException("BadParcelable") })
        assertNull(kept { throw StackOverflowError() })
    }

    @Test
    fun extrasHeavierThanATapAreNotRead() {
        assertNull(kept(bytes = NotificationTap.MOST_BYTES + 1) { error("read") })
        assertEquals(wallet, kept(bytes = NotificationTap.MOST_BYTES) { wallet })
    }

    // Back from the recent apps, or remade by the system, the activity
    // gets the intent of the tap it served already.
    @Test
    fun aTapHandedAgainOpensNothing() {
        assertNull(kept(replayed = true) { error("read") })
    }
}
