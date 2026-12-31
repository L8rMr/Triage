package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.link.Words
import com.alenlvovich.triage.feature.tools.allTools
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.nav.Routes
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Every place in the guide is a real page here. The computers and the iPhone have the same cases. */
class GuideTest {
    private val guide = Guide(generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "Themes/guide.json") }.first { it.exists() }.readText())

    @Test fun places() {
        assertTrue(guide.all.size > 40)
        val tools = allTools.map { it.id }.toSet()
        val settings = setOf("general", "computer", "appearance", "remote", "computers", "pro", "help", "updates")
        for (e in guide.all.filter { it.opens }) {
            val p = e.place
            val real = when {
                p.startsWith("tool:") -> p.drop(5) in tools
                p.startsWith("settings:") -> p.drop(9) in settings
                else -> Pane.tabs.any { it.route == p } || p == "log" || p in setOf(Routes.ALERTS, Routes.WIDGETS, Routes.HEART)
            }
            assertTrue("${e.id}: $p", real)
        }
        for (s in guide.tour) assertTrue(s.id, guide.named(s.id) != null)
        val told = guide.all.map { if (it.place == "alerts" || it.place == "heart") "tool:${it.place}" else it.place }.toSet()
        for (t in tools - setOf("emptytrash", "sleep", "displayoff", "awake")) assertTrue("$t isn't in the guide", "tool:$t" in told)
        assertFalse(guide.all.any { "{" in Guide.words(it.title + it.what + it.how.joinToString(), Words(true)) })
        assertTrue("PC's screen" in Guide.words(guide.named("remote")!!.what, Words(true)))
    }

    @Test fun links() {
        assertEquals("exposure", Guide.asked("triage://go/exposure"))
        assertEquals("rewind", Guide.asked("TRIAGE://GO/Rewind/"))
        assertEquals("", Guide.asked("triage://go"))
        for (u in listOf("triage://license?key=x", "https://triage.fyi/go/x", "triage://home", "triage://gone/x", null)) assertNull(Guide.asked(u))
    }

    @Test fun news() {
        assertEquals(listOf("exposure"), guide.newSince("1.1.24", "1.1.25").map { it.id })
        assertTrue(guide.newSince("1.1.9", "1.1.10").isEmpty())
        assertTrue(Guide.after("1.1.10", "1.1.9"))
        assertEquals("1.1.27", Guide.plain("1.1.27 · 1a2b3c4"))
        assertEquals("1.1.27", Guide.plain("1.1.27"))
        assertFalse(guide.newSince("1.1.13", "1.1.26").any { it.new == "1.1.27" })
        assertTrue(Guide("not json").all.isEmpty())
    }
}
