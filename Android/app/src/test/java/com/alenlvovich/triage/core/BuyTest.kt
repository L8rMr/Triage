package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.pro.Buy
import org.junit.Assert.assertEquals
import org.junit.Test

/** The APK opens the same checkout pages as the website's pricing buttons. */
class BuyTest {
    @Test fun checkoutPages() {
        assertEquals("https://triage.alenlvovich.com/buy/", Buy.url(Buy.Plan.Pro))
        assertEquals("https://triage.alenlvovich.com/buy/?plan=lifetime", Buy.url(Buy.Plan.Lifetime))
        assertEquals("Buy Pro \$39", Buy.Plan.Pro.label)
        assertEquals("Founder's Lifetime \$59", Buy.Plan.Lifetime.label)
    }
}
