package com.gerfautwallet.gerfaut

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

// What a release build keeps of the intent that starts it: a wallet id,
// from a tap on a notice, and nothing else.
class NotificationTapTest {
    private val wallet = "3f2b8c1e-9a4d-4e6f-8b7a-1c2d3e4f5a6b"

    @Test
    fun aTapOnANoticeKeepsItsWallet() {
        assertEquals(wallet, NotificationTap.kept(NotificationTap.ACTION) { wallet })
    }

    @Test
    fun anyOtherActionKeepsNothingAndReadsNothing() {
        for (action in listOf(null, "android.intent.action.MAIN", "SELECT_FOREGROUND_NOTIFICATION")) {
            assertNull(NotificationTap.kept(action) { error("read under $action") })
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
            assertNull(payload, NotificationTap.kept(NotificationTap.ACTION) { payload })
        }
    }

    @Test
    fun extrasThatCannotBeReadAreNoTap() {
        assertNull(NotificationTap.kept(NotificationTap.ACTION) { throw RuntimeException("BadParcelable") })
    }
}
