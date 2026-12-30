package com.gerfautwallet.gerfaut

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

// Whether the price widget shows the time of its price, at the sizes
// the Pixel launcher grants on a Pixel 7 (Android 16, read from
// appwidgets.xml on the emulator, 17 October 2026): the 2x1 the widget
// is placed at is 172 x 104 dp upright and 306 x 62 dp on its side, and
// the widget sizes itself against the smallest height, 62.
class PriceWidgetFitTest {
    @Test
    fun anUnknownHeightKeepsTheTime() {
        assertTrue(PriceWidgetFit.footer(0))
    }

    @Test
    fun oneRowGivesTheTimeUpAndTwoBringItBack() {
        assertFalse(PriceWidgetFit.footer(62))
        assertTrue(PriceWidgetFit.footer(135))
    }
}
