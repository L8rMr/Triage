package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.pro.LicenseCheckIn
import com.alenlvovich.triage.core.store.MemoryPrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LicenseCheckInTest {
    @Test fun hashMatchesTheServer() {
        // the same vector as the Worker's keyHash and the Windows smoke test: trimmed, upper-cased, SHA-256 hex
        assertEquals("2fd17c4a6504d0ec0ba7018c35497d6ab621c6387c8fcb25efea642f4bd8b303", LicenseCheckIn.hash(" triage-abcd-efgh "))
    }

    @Test fun revokedFollowsTheKey() {
        val c = LicenseCheckIn(MemoryPrefs())
        val id = c.installId
        assertTrue(id.length >= 8); assertEquals(id, c.installId)
        c.apply("TRIAGE-ABCD-EFGH", revoked = true, computers = 2)
        assertTrue(c.revoked("triage-abcd-efgh"))
        assertFalse("a different key isn't revoked", c.revoked("TRIAGE-OTHER-KEY1"))
        c.apply("TRIAGE-ABCD-EFGH", revoked = false, computers = 2)
        assertFalse(c.revoked("TRIAGE-ABCD-EFGH"))
        assertFalse("no key: nothing sent", c.run(null, "1.0.2", force = true))
    }
}
