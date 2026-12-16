package com.alenlvovich.triage.feature.remote

import com.alenlvovich.triage.core.models.WireJson
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/** The dictionaries RemoteScreen.swift builds, written out as JSON: Android must send the same fields and values. */
class RemoteWireTest {
    private fun j(s: String): JsonObject = WireJson.parseToJsonElement(s).jsonObject
    private fun near(a: Double, b: Double, eps: Double = 1e-9) = assertTrue("$a vs $b", abs(a - b) < eps)

    @Test fun eventsMatchTheIPhone() {
        assertEquals(j("""{"k":"move","x":0.25,"y":0.5}"""), Ev.move(0.25, 0.5))
        assertEquals(j("""{"k":"moveBy","dx":3.5,"dy":-2.0}"""), Ev.moveBy(3.5, -2.0))
        assertEquals(j("""{"k":"click","b":"left","mods":["cmd","shift"]}"""), Ev.click("left", listOf("cmd", "shift")))
        assertEquals(j("""{"k":"down","b":"left","mods":[]}"""), Ev.down("left", emptyList()))
        assertEquals(j("""{"k":"up","b":"left"}"""), Ev.up("left"))
        assertEquals(j("""{"k":"scroll","dx":0.0,"dy":12.0,"ph":"began"}"""), Ev.scroll(0.0, 12.0, "began"))
        assertEquals(j("""{"k":"scroll","dx":1.0,"dy":2.0,"mph":"continue"}"""), Ev.glide(1.0, 2.0, "continue"))
        assertEquals(j("""{"k":"key","key":"tab","mods":["cmd"]}"""), Ev.key("tab", listOf("cmd")))
        assertEquals(j("""{"k":"media","key":"f5"}"""), Ev.media("f5"))
        assertEquals(j("""{"k":"text","s":"héllo"}"""), Ev.text("héllo"))
        assertEquals(j("""{"events":[{"k":"up","b":"right"}]}"""), inputArgs(listOf(Ev.up("right"))))
    }

    @Test fun fKeysAreMediaUnlessFn() {
        assertEquals(listOf(Ev.media("f1")), keyEvents("f1", emptyList()))
        assertEquals(listOf(Ev.media("f12")), keyEvents("f12", listOf("cmd")))
        assertEquals(listOf(Ev.key("f12", listOf("cmd"))), keyEvents("f12", listOf("fn", "cmd")))
        assertEquals(listOf(Ev.key("f", listOf("cmd"))), keyEvents("f", listOf("cmd")))
        assertEquals(listOf(Ev.key("forwarddelete", emptyList())), keyEvents("forwarddelete", listOf("fn")))
    }

    @Test fun streamArgsLikeTheIPhone() {
        assertEquals(StreamPrefs(60, 0.55, 2200, 8_000_000), StreamPrefs.of(null))
        assertEquals(StreamPrefs(60, 0.4, 1600, 4_000_000), StreamPrefs.of("fast"))
        assertEquals(StreamPrefs(60, 0.72, 2940, 16_000_000), StreamPrefs.of("sharp"))
        assertEquals(StreamPrefs(30, 0.45, 1600, 2_500_000), StreamPrefs.of("sharp").away())
        assertEquals(StreamPrefs(30, 0.4, 1600, 2_500_000), StreamPrefs.of("fast").away())
        assertEquals(j("""{"fps":60,"quality":0.55,"maxWidth":2200,"codec":"hevc","bitrate":8000000}"""),
            streamArgs(StreamPrefs.of("balanced"), "hevc", pc = false, display = null, app = null))
        assertEquals(j("""{"fps":60,"quality":0.55,"maxWidth":2200,"codec":"h264","bitrate":8000000,"localCursor":true,"display":2,
            "app":77,"fit":true,"viewW":411.0,"viewH":891.0,"viewScale":2.625}"""),
            streamArgs(StreamPrefs.of(null), "h264", pc = true, display = 2, app = AppView(77, true, 411.0, 891.0, 2.625)))
    }

    @Test fun letterboxAndMapping() {
        val box = Sz(400.0, 300.0)
        val f = Geo.fit(Sz(1600.0, 900.0), box)
        near(f.w, 400.0); near(f.h, 225.0); near(f.x, 0.0); near(f.y, 37.5)
        val pill = Geo.fit(Sz(1000.0, 2000.0), box)
        near(pill.w, 150.0); near(pill.x, 125.0)
        // unzoomed: the picture's corners and centre
        assertEquals(Pt(0.0, 0.0), Geo.normalize(Pt(0.0, 37.5), box, f, 1.0, Pt(0.0, 0.0)))
        assertEquals(Pt(0.5, 0.5), Geo.normalize(Pt(200.0, 150.0), box, f, 1.0, Pt(0.0, 0.0)))
        assertNull(Geo.normalize(Pt(200.0, 10.0), box, f, 1.0, Pt(0.0, 0.0)))       // the black band
        // zoomed 2× about the centre and panned 50 px right: the view's centre is a quarter left of the middle
        val p = Geo.normalize(Pt(200.0, 150.0), box, f, 2.0, Pt(50.0, 0.0))!!
        near(p.x, (200 - 25.0) / 400); near(p.y, 0.5)
    }

    @Test fun pinchClampsAndResets() {
        val (z, p) = Geo.pinch(1.0, Pt(10.0, 10.0), 0.5, 3.0, 3.0)
        assertEquals(1.0, z, 0.0); assertEquals(Pt(0.0, 0.0), p)
        val (z2, p2) = Geo.pinch(4.0, Pt(10.0, 0.0), 2.0, 5.0, -5.0)
        assertEquals(5.0, z2, 0.0); assertEquals(Pt(15.0, -5.0), p2)
    }

    @Test fun followNudgesTowardTheEdge() {
        val box = Sz(400.0, 300.0); val f = Geo.fit(Sz(1600.0, 1200.0), box)
        assertNull(Geo.follow(Pt(0.5, 0.5), f, box, 2.0, Pt(0.0, 0.0)))
        val np = Geo.follow(Pt(0.95, 0.5), f, box, 2.0, Pt(0.0, 0.0))!!
        assertTrue(np.x < 0)                     // the picture moves left to bring the pointer in
        assertTrue(abs(np.x) <= (f.w * 2 - box.w) / 2 + 1e-9)   // and never past its edge
    }

    @Test fun accelMatchesTheCurve() {
        near(Geo.accel(1.6, 0.0, 0.0), 1.6 * 0.6)
        near(Geo.accel(1.6, 700.0, 0.0), 1.6 * 1.6)
        near(Geo.accel(1.6, 100000.0, 0.0), 1.6 * 3.0)
    }

    @Test fun glideEasesOut() {
        val g = ScrollGlide()
        assertFalse(g.start(100.0, 0.0))                 // under 150/s: no drift
        assertTrue(g.start(20000.0, 0.0))
        near(g.vx, 9000.0)                               // capped
        val d = g.step(1.0 / 60)
        near(d.x, 150.0)
        near(g.vx, 9000.0 * 0.95)
        var n = 0
        while (g.active && n < 1000) { g.step(1.0 / 60); n++ }
        assertTrue(n in 50..200)
    }

    @Test fun scrollCoalescesPerFrameWithPhases() {
        val out = mutableListOf<JsonObject>()
        var frames = false
        val e = ScrollEngine({ out += it }, { frames = it })
        e.began(1.0, 2.0)
        assertTrue(frames)
        e.changed(1.0, 1.0); e.changed(0.5, 0.0)
        e.frame(1.0)
        assertEquals(Ev.scroll(5.0, 6.0, "began"), out.last())        // everything so far, doubled, in one message
        e.frame(1.016)
        assertEquals(1, out.size)                                     // nothing new: nothing sent
        e.changed(0.0, -3.0)
        e.frame(1.033)
        assertEquals(Ev.scroll(0.0, -6.0, "changed"), out.last())
        e.ended(0.0, 0.0, done = true, vx = 0.0, vy = 1000.0, reduceMotion = false)
        assertEquals(Ev.scroll(0.0, 0.0, "ended"), out.last())
        assertTrue(e.gliding)
        e.frame(2.0); e.frame(2.016)
        assertEquals("begin", out[out.size - 2].s("mph")); assertEquals("continue", out.last().s("mph"))
        e.endGlide()                                                   // a finger lands: the glide stops
        assertEquals(Ev.glide(0.0, 0.0, "end"), out.last())
        assertFalse(frames)
    }

    @Test fun reduceMotionMeansNoGlide() {
        val out = mutableListOf<JsonObject>()
        val e = ScrollEngine({ out += it }, {})
        e.began(0.0, 1.0)
        e.ended(0.0, 0.0, done = true, vx = 0.0, vy = 3000.0, reduceMotion = true)
        assertFalse(e.gliding)
        assertEquals(listOf("began", "ended"), out.map { it.s("ph") })
    }

    @Test fun cancelledScroll() {
        val out = mutableListOf<JsonObject>()
        val e = ScrollEngine({ out += it }, {})
        e.began(0.0, 1.0)
        e.ended(0.0, 0.0, done = false, vx = 0.0, vy = 3000.0, reduceMotion = false)
        assertFalse(e.gliding)
        assertEquals("cancelled", out.last().s("ph"))
    }

    @Test fun pushesParse() {
        assertEquals(ScrollCtx(true, "Safari", true), ScrollCtx.parse(j("""{"scrollable":true,"app":"Safari","browser":true}""")))
        assertNull(ScrollCtx.parse(j("""{"app":"Finder"}""")))
        val (ws, icons) = AppWin.list(j("""{"windows":[{"id":5,"pid":100,"app":"Notes","title":"Groceries","front":true},
            {"id":6,"pid":100,"app":"Notes","title":""},{"pid":3},{"id":9,"pid":200,"app":"Safari","title":"News"}],"icons":{"100":"AAAA","x":"B"}}"""))
        assertEquals(listOf(5, 6, 9), ws.map { it.id })
        assertTrue(ws[0].front); assertFalse(ws[1].front)
        assertEquals(mapOf(100 to "AAAA"), icons)
        val g = groups(ws)
        assertEquals(listOf("Notes", "Safari"), g.map { it.app })
        assertEquals(2, g[0].windows.size)
        assertEquals(listOf(Display(1, "Built-in"), Display(4, "Display")), displays(j("""{"displays":[{"id":1,"name":"Built-in"},{"id":4}]}""")))
    }

    @Test fun appRingAndDisplays() {
        assertEquals(listOf(3, 1, 2), pickRing(listOf(1, 2, 3), 3))
        // ring keeps picking order, closed windows drop out, new ones join the end
        assertEquals(listOf(1, 4, 7) to 4, swapRing(listOf(1, 2, 4), listOf(7, 4, 1), 1, 1))
        assertEquals(listOf(1, 4, 7) to 7, swapRing(listOf(1, 2, 4), listOf(7, 4, 1), 1, -1))
        assertNull(swapRing(listOf(1), listOf(1), 1, 1))
        assertNull(swapRing(listOf(1, 2), listOf(1, 2), null, 1))
        assertEquals(5, nextDisplay(listOf(1, 5, 9), 1, 1))
        assertEquals(9, nextDisplay(listOf(1, 5, 9), null, -1))
        assertNull(nextDisplay(listOf(1), 1, 1))
    }

    @Test fun mirrorSendsTheDifference() {
        var r = mirror("", "hello", emptyList()) as Mirror.Events
        assertEquals(listOf(Ev.text("hello")), r.events)
        // autocorrect swapped the word: back to where they agree, then the new ending
        r = mirror("teh ", "the ", emptyList()) as Mirror.Events
        assertEquals(listOf(Ev.key("delete", emptyList()), Ev.key("delete", emptyList()), Ev.key("delete", emptyList()), Ev.text("he ")), r.events)
        r = mirror("abc", "ab", emptyList()) as Mirror.Events
        assertEquals(listOf(Ev.key("delete", emptyList())), r.events)
        // a modifier is armed: one new character is a shortcut, and the strip keeps its text
        val s = mirror("ab", "abc", listOf("cmd")) as Mirror.Shortcut
        assertEquals(Ev.key("c", listOf("cmd")), s.event); assertEquals("ab", s.keep)
        // long sentence ending in a space starts fresh
        val long = "x".repeat(170) + " "
        assertEquals("", (mirror(long.dropLast(1), long, emptyList()) as Mirror.Events).keep)
    }
}
