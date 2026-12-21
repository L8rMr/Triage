package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.crash.CrashReports
import com.alenlvovich.triage.core.store.MemoryPrefs
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

class CrashReportsTest {
    private val dsn = "https://abc123@o42.ingest.us.sentry.io/99"
    private fun make(dir: File, dsn: String = this.dsn) = CrashReports(MemoryPrefs(), dir, dsn, "triage-android@1.1+5", "16")
    private fun tmp() = Files.createTempDirectory("crash").toFile()
    private val oops = IllegalStateException("couldn't open /home/sam/Taxes.pdf", RuntimeException("sam@example.com"))

    @Test fun address() {
        assertEquals(CrashReports.Address("https://o42.ingest.us.sentry.io/api/99/envelope/", "abc123"), CrashReports.Address.from(dsn))
        assertNull(CrashReports.Address.from("")); assertNull(CrashReports.Address.from("http://k@h/1"))
    }

    @Test fun reportHoldsOnlyWhatsPromised() {
        val e = make(tmp()).event(oops)
        val s = e.toString()
        assertFalse("messages can hold file names and addresses", s.contains("sam") || s.contains("Taxes"))
        assertTrue(s.contains("java.lang.IllegalStateException") && s.contains("CrashReportsTest"))
        assertEquals(setOf("event_id", "timestamp", "platform", "level", "release", "sdk", "contexts", "exception"), e.keys)
        val body = Buffer().also { CrashReports.request(CrashReports.Address.from(dsn)!!, s)!!.body!!.writeTo(it) }.readUtf8()
        assertEquals(s, body.lines()[2])
    }

    @Test fun nothingKeptWithoutAnAddressOrAfterNever() {
        val off = tmp(); make(off, "").record(oops)
        assertEquals(0, off.list()!!.size)
        val d = tmp(); val c = make(d)
        assertEquals("ask", c.choice)
        c.record(oops); assertNotNull(d.list()!!.firstOrNull())
        c.choice = "never"; assertEquals("Never deletes the waiting report", 0, d.list()!!.size)
        c.record(oops); assertEquals(0, d.list()!!.size)
    }
}
