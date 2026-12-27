package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.pro.Buy
import org.junit.Assert.assertEquals
import org.junit.Test

/** The APK opens the same checkout pages as the website's pricing buttons. */
class BuyTest {
    @Test fun checkoutPages() {
        assertEquals("https://triage.fyi/buy/", Buy.url(Buy.Plan.Pro))
        assertEquals("Buy the Full Version \$5", Buy.Plan.Pro.label)
    }
}
