package com.alenlvovich.triage.feature.remote

import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The recognizers and what they send, with the iPhone's thresholds (dp = 2 px here). */
class InputTest {
    private class Rec : GestureSink {
        val log = mutableListOf<String>()
        override fun pan1(s: St, x: Double, y: Double, dx: Double, dy: Double, vx: Double, vy: Double) { log += "pan1 $s ${dx.toInt()},${dy.toInt()}" }
        override fun pan2(s: St, dx: Double, dy: Double, vx: Double, vy: Double) { log += "pan2 $s" }
        override fun tap1(x: Double, y: Double) { log += "tap1" }
        override fun tap2(x: Double, y: Double) { log += "tap2" }
        override fun hold(s: St, x: Double, y: Double) { log += "hold $s" }
        override fun pinch(s: St, scale: Double, x: Double, y: Double) { log += "pinch $s" }
        override fun swipe(fingers: Int, d: Dir) { log += "swipe $fingers $d" }
    }

    @Test fun tapIsQuickAndStill() {
        val r = Rec(); val g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0); g.move(1, 104.0, 102.0, 50); g.tick(60); g.up(1, 104.0, 102.0, 120)
        assertEquals(listOf("tap1"), r.log)
    }

    @Test fun dragBeginsOnceTheHoldFails() {
        val r = Rec(); val g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0)
        g.move(1, 110.0, 100.0, 30)              // 5 dp: still could be a hold
        assertTrue(r.log.isEmpty())
        g.move(1, 130.0, 100.0, 60)              // 15 dp: a drag, with everything since the finger landed
        g.move(1, 140.0, 105.0, 80)
        g.up(1, 140.0, 105.0, 100)
        assertEquals(listOf("pan1 Began 30,0", "pan1 Changed 10,5", "pan1 Ended 0,0"), r.log)
    }

    @Test fun holdThenDrag() {
        val r = Rec(); val g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0)
        assertEquals(280L, g.holdDeadline())
        g.tick(279); assertTrue(r.log.isEmpty())
        g.tick(280)
        g.move(1, 160.0, 100.0, 400)
        g.up(1, 160.0, 100.0, 500)
        assertEquals(listOf("hold Began", "hold Changed", "hold Ended"), r.log)
    }

    @Test fun twoFingerTapAndScroll() {
        var r = Rec(); var g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0); g.down(2, 160.0, 100.0, 10)
        g.up(1, 100.0, 100.0, 120); g.up(2, 160.0, 100.0, 130)
        assertEquals(listOf("tap2"), r.log)

        r = Rec(); g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0); g.down(2, 160.0, 100.0, 10)
        g.moveAll(listOf(Triple(1L, 100.0, 140.0), Triple(2L, 160.0, 140.0)), 40)
        g.moveAll(listOf(Triple(1L, 100.0, 180.0), Triple(2L, 160.0, 180.0)), 60)
        g.up(1, 100.0, 180.0, 80); g.up(2, 160.0, 180.0, 90)
        assertEquals("pan2 Began", r.log.first())
        assertTrue(r.log.none { it.startsWith("pinch") })      // fingers moving together never pinch
        assertTrue("pan2 Ended" in r.log)
        assertTrue("tap2" !in r.log)
    }

    @Test fun pinchRunsAlongsideScroll() {
        val r = Rec(); val g = Gestures(r, 2.0)
        g.down(1, 100.0, 100.0, 0); g.down(2, 200.0, 100.0, 0)
        g.move(2, 260.0, 100.0, 40)
        assertTrue("pinch Began" in r.log)
        g.up(2, 260.0, 100.0, 60)
        assertTrue("pinch Ended" in r.log)
    }

    @Test fun threeAndFourFingerSwipes() {
        var r = Rec(); var g = Gestures(r, 2.0)
        for (i in 1..3) g.down(i.toLong(), 100.0 * i, 400.0, 0)
        g.moveAll((1..3).map { Triple(it.toLong(), 100.0 * it, 250.0) }, 100)
        assertEquals(listOf("swipe 3 Up"), r.log)
        r = Rec(); g = Gestures(r, 2.0)
        for (i in 1..4) g.down(i.toLong(), 100.0 * i, 400.0, 0)
        g.moveAll((1..4).map { Triple(it.toLong(), 100.0 * it - 200, 400.0) }, 100)
        assertEquals(listOf("swipe 4 Left"), r.log)
    }

    // MARK: what goes out

    private fun handler(out: MutableList<List<JsonObject>>, mode: InputMode): InputHandler = InputHandler(2.0) {}.apply {
        this.mode = mode
        send = { out += it }
        normalize = { x, y -> Pt(x / 1000, y / 1000) }
        mods = { listOf("shift") }
    }

    @Test fun cursorModeMovesAndClicksWherePointerIs() {
        val out = mutableListOf<List<JsonObject>>()
        val h = handler(out, InputMode.Trackpad)
        h.tap1(500.0, 500.0)
        assertEquals(listOf(Ev.click("left", listOf("shift"))), out.last())
        h.pan1(St.Changed, 0.0, 0.0, 20.0, -10.0, 0.0, 0.0)
        // 10 dp × 1.6 × 0.6 (slow move)
        val a = Geo.accel(1.6, 0.0, 0.0)
        assertEquals(listOf(Ev.moveBy(10.0 * a, -5.0 * a)), out.last())
        h.hold(St.Began, 1.0, 1.0)
        assertEquals(listOf(Ev.down("left", listOf("shift"))), out.last())
        h.hold(St.Ended, 1.0, 1.0)
        assertEquals(listOf(Ev.up("left")), out.last())
        h.tap2(0.0, 0.0)
        assertEquals(listOf(Ev.click("right", listOf("shift"))), out.last())
    }

    @Test fun fingerModeClicksRightThere() {
        val out = mutableListOf<List<JsonObject>>()
        val h = handler(out, InputMode.Touch)
        h.tap1(500.0, 250.0)
        assertEquals(listOf(Ev.move(0.5, 0.25), Ev.click("left", listOf("shift"))), out.last())
        h.pan1(St.Began, 100.0, 100.0, 0.0, 0.0, 0.0, 0.0)
        assertEquals(listOf(Ev.move(0.1, 0.1), Ev.down("left", listOf("shift"))), out.last())
        h.pan1(St.Ended, 100.0, 100.0, 0.0, 0.0, 0.0, 0.0)
        assertEquals(listOf(Ev.up("left")), out.last())
        // long press = right click where you are
        h.hold(St.Began, 200.0, 200.0)
        assertEquals(listOf(Ev.move(0.2, 0.2), Ev.click("right", listOf("shift"))), out.last())
    }

    @Test fun smartScrollingOverPages() {
        val out = mutableListOf<List<JsonObject>>()
        val h = handler(out, InputMode.Touch)
        h.smartScroll = { true }
        h.pan1(St.Began, 0.0, 0.0, 0.0, 20.0, 0.0, 0.0)
        h.frame(1.0)
        assertEquals(listOf(Ev.scroll(0.0, 20.0, "began")), out.last())       // 10 dp, doubled
        h.pan1(St.Ended, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        assertEquals("ended", out.last()[0].s("ph"))
        // hold, then drag selects
        h.hold(St.Began, 300.0, 300.0)
        assertEquals(listOf(Ev.move(0.3, 0.3), Ev.down("left", listOf("shift"))), out.last())
        h.hold(St.Changed, 400.0, 300.0)
        assertEquals(listOf(Ev.move(0.4, 0.3)), out.last())
        h.hold(St.Ended, 400.0, 300.0)
        assertEquals(listOf(Ev.up("left")), out.last())
    }

    @Test fun swipesBecomeShortcuts() {
        val out = mutableListOf<List<JsonObject>>()
        val h = handler(out, InputMode.Trackpad)
        var display = 0
        h.onDisplaySwipe = { display = it }
        h.swipe(3, Dir.Up); assertEquals(listOf(Ev.key("up", listOf("ctrl"))), out.last())
        h.swipe(3, Dir.Left); assertEquals(listOf(Ev.key("right", listOf("ctrl"))), out.last())
        h.swipe(4, Dir.Down); assertEquals(listOf(Ev.key("f11", emptyList())), out.last())
        h.swipe(4, Dir.Left); assertEquals(1, display)
        h.fingers = { 4 }
        h.swipe(4, Dir.Down); assertEquals(listOf(Ev.key("down", listOf("ctrl"))), out.last())
    }

    @Test fun trackpadPinchZoomsTheWindow() {
        val out = mutableListOf<List<JsonObject>>()
        val h = handler(out, InputMode.Trackpad)
        h.pinch(St.Began, 1.1, 0.0, 0.0); h.pinch(St.Changed, 1.2, 0.0, 0.0)
        assertEquals(listOf(Ev.key("=", listOf("cmd"))), out.last())
        h.pinch(St.Changed, 0.7, 0.0, 0.0)
        assertEquals(listOf(Ev.key("-", listOf("cmd"))), out.last())
    }
}
