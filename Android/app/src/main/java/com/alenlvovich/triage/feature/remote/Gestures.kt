package com.alenlvovich.triage.feature.remote

import kotlin.math.abs
import kotlin.math.hypot

/** Where a continuous gesture is. */
enum class St { Began, Changed, Ended, Cancelled }

enum class Dir { Up, Down, Left, Right }

/** What the recognizer saw. Positions and deltas are in the view's pixels, velocities in px/s. */
interface GestureSink {
    /** One finger dragging (after the hold window failed). */
    fun pan1(s: St, x: Double, y: Double, dx: Double, dy: Double, vx: Double, vy: Double)
    /** Two fingers dragging. */
    fun pan2(s: St, dx: Double, dy: Double, vx: Double, vy: Double)
    fun tap1(x: Double, y: Double)
    fun tap2(x: Double, y: Double)
    /** One finger held still for a beat, then maybe dragged. */
    fun hold(s: St, x: Double, y: Double)
    /** Two fingers pinching: [scale] since the last call, centre point. */
    fun pinch(s: St, scale: Double, x: Double, y: Double)
    fun swipe(fingers: Int, d: Dir)
}

/**
 * The iPhone's InputSurface recognizers, as one state machine fed raw touches: a one-finger pan that waits for the
 * hold to fail, tap and two-finger tap, a 0.28 s hold (12 pt of wiggle), two-finger pan with pinch alongside, and
 * three- and four-finger swipes. Pure, so it's tested on the JVM; the Compose layer feeds it pointer events.
 * [dp] is pixels per dp: thresholds are the iPhone's points.
 */
class Gestures(private val sink: GestureSink, private val dp: Double) {
    companion object {
        const val HOLD_MS = 280L
        const val HOLD_SLOP = 12.0      // dp a held finger may wander
        const val TAP_MS = 350L         // a two-finger tap is quick
        const val PAN_SLOP = 10.0       // dp before two fingers count as a drag
        const val PINCH_START = 0.08    // how far the spread must change before it's a pinch
        const val SWIPE_DIST = 50.0     // dp for a three/four-finger swipe
        const val SWIPE_MS = 700L
    }

    private enum class One { Idle, Pending, Pan, Hold, Off }

    private val pts = LinkedHashMap<Long, Pt>()
    private var maxCount = 0
    private var t0 = 0L
    private var one = One.Idle
    private var start = Pt(0.0, 0.0)
    private var last = Pt(0.0, 0.0)
    private val vel = Velocity()
    // two fingers
    private var twoStart: Pt? = null
    private var twoLast = Pt(0.0, 0.0)
    private var spread0 = 0.0
    private var spreadLast = 0.0
    private var panning2 = false
    private var pinching = false
    private var twoTapOK = true
    // three or more
    private var manyStart: Pt? = null
    private var manyAt = 0L
    private var swiped = false

    val idle get() = pts.isEmpty()

    private fun centroid(): Pt {
        var x = 0.0; var y = 0.0
        for (p in pts.values) { x += p.x; y += p.y }
        val n = pts.size.coerceAtLeast(1)
        return Pt(x / n, y / n)
    }

    private fun spread(): Double {
        val v = pts.values.take(2)
        return if (v.size < 2) 0.0 else hypot(v[0].x - v[1].x, v[0].y - v[1].y)
    }

    fun down(id: Long, x: Double, y: Double, t: Long) {
        if (pts.isEmpty()) {
            maxCount = 0; t0 = t; one = One.Pending; start = Pt(x, y); last = start
            vel.reset(); vel.add(t, x, y)
            twoStart = null; panning2 = false; pinching = false; twoTapOK = true
            manyStart = null; swiped = false
        }
        pts[id] = Pt(x, y)
        maxCount = maxOf(maxCount, pts.size)
        if (pts.size >= 2) leaveOne(t)
        if (pts.size == 2) startTwo(t)
        if (pts.size > 2) {
            endTwo(t, cancelled = true)
            twoTapOK = false
            manyStart = centroid(); manyAt = t
        }
    }

    /** A second finger landed: whatever one finger was doing ends. */
    private fun leaveOne(t: Long) {
        when (one) {
            One.Pan -> sink.pan1(St.Cancelled, last.x, last.y, 0.0, 0.0, 0.0, 0.0)
            One.Hold -> sink.hold(St.Ended, last.x, last.y)
            else -> {}
        }
        one = One.Off
    }

    private fun startTwo(t: Long) {
        val c = centroid()
        twoStart = c; twoLast = c
        spread0 = spread(); spreadLast = spread0
        vel.reset(); vel.add(t, c.x, c.y)
    }

    private fun endTwo(t: Long, cancelled: Boolean) {
        if (twoStart == null) return
        if (panning2) {
            val v = vel.get(t)
            sink.pan2(if (cancelled) St.Cancelled else St.Ended, 0.0, 0.0, v.x, v.y)
        }
        if (pinching) sink.pinch(St.Ended, 1.0, twoLast.x, twoLast.y)
        panning2 = false; pinching = false; twoStart = null
    }

    fun move(id: Long, x: Double, y: Double, t: Long) = moveAll(listOf(Triple(id, x, y)), t)

    /** Every finger that moved in one input frame, applied together (so a two-finger scroll never looks like a pinch). */
    fun moveAll(moves: List<Triple<Long, Double, Double>>, t: Long) {
        var any = false
        for ((id, x, y) in moves) if (id in pts) { pts[id] = Pt(x, y); any = true }
        if (!any) return
        when {
            pts.size == 1 && maxCount == 1 -> pts.values.first().let { moveOne(it.x, it.y, t) }
            pts.size == 2 && twoStart != null -> moveTwo(t)
            pts.size >= 3 -> moveMany(t)
        }
    }

    private fun moveOne(x: Double, y: Double, t: Long) {
        vel.add(t, x, y)
        when (one) {
            One.Pending -> {
                if (hypot(x - start.x, y - start.y) > HOLD_SLOP * dp) {
                    // the hold failed: now it's a drag, with everything since the finger landed
                    one = One.Pan
                    val v = vel.get(t)
                    sink.pan1(St.Began, x, y, x - start.x, y - start.y, v.x, v.y)
                    last = Pt(x, y)
                }
            }
            One.Pan -> {
                val v = vel.get(t)
                sink.pan1(St.Changed, x, y, x - last.x, y - last.y, v.x, v.y)
                last = Pt(x, y)
            }
            One.Hold -> { sink.hold(St.Changed, x, y); last = Pt(x, y) }
            else -> {}
        }
    }

    /** Cursor mode: two fingers either scroll or zoom, never both (a scroll whose fingers drift apart isn't a zoom). */
    var exclusiveTwo: () -> Boolean = { false }

    private fun moveTwo(t: Long) {
        val s = twoStart ?: return
        val c = centroid()
        vel.add(t, c.x, c.y)
        val sp = spread()
        if (exclusiveTwo()) {
            // decide once, by which the fingers did more of: moved together (scroll) or apart (zoom)
            val moved = hypot(c.x - s.x, c.y - s.y); val spreadBy = abs(sp - spread0)
            if (!panning2 && !pinching) {
                if (spread0 > 0 && abs(sp / spread0 - 1) > PINCH_START && spreadBy > moved) {
                    pinching = true; twoTapOK = false
                    sink.pinch(St.Began, sp / spread0, c.x, c.y); spreadLast = sp
                } else if (moved > PAN_SLOP * dp && moved >= spreadBy) {
                    panning2 = true; twoTapOK = false
                    sink.pan2(St.Began, c.x - s.x, c.y - s.y, 0.0, 0.0)
                }
            } else if (panning2) {
                val v = vel.get(t)
                sink.pan2(St.Changed, c.x - twoLast.x, c.y - twoLast.y, v.x, v.y)
            } else if (spreadLast > 0) {
                sink.pinch(St.Changed, sp / spreadLast, c.x, c.y); spreadLast = sp
            }
            twoLast = c
            return
        }
        if (!panning2 && hypot(c.x - s.x, c.y - s.y) > PAN_SLOP * dp) {
            panning2 = true; twoTapOK = false
            sink.pan2(St.Began, c.x - s.x, c.y - s.y, 0.0, 0.0)
        } else if (panning2) {
            val v = vel.get(t)
            sink.pan2(St.Changed, c.x - twoLast.x, c.y - twoLast.y, v.x, v.y)
        }
        if (!pinching && spread0 > 0 && abs(sp / spread0 - 1) > PINCH_START) {
            pinching = true; twoTapOK = false
            sink.pinch(St.Began, sp / spread0, c.x, c.y)
            spreadLast = sp
        } else if (pinching && spreadLast > 0) {
            sink.pinch(St.Changed, sp / spreadLast, c.x, c.y)
            spreadLast = sp
        }
        twoLast = c
    }

    private fun moveMany(t: Long) {
        val s = manyStart ?: return
        if (swiped || t - manyAt > SWIPE_MS) return
        val c = centroid()
        val dx = c.x - s.x; val dy = c.y - s.y
        if (hypot(dx, dy) < SWIPE_DIST * dp) return
        swiped = true
        val n = pts.size
        if (n != 3 && n != 4) return
        val d = if (abs(dx) > abs(dy)) (if (dx > 0) Dir.Right else Dir.Left) else (if (dy > 0) Dir.Down else Dir.Up)
        sink.swipe(n, d)
    }

    fun up(id: Long, x: Double, y: Double, t: Long) {
        if (id !in pts) return
        pts[id] = Pt(x, y)
        if (pts.size == 2) {
            val quick = t - t0 <= TAP_MS
            val tapAt = twoStart
            endTwo(t, cancelled = false)
            pts.remove(id)
            if (maxCount == 2 && twoTapOK && quick && tapAt != null) { twoTapOK = false; sink.tap2(tapAt.x, tapAt.y) }
            twoTapOK = false
            return
        }
        pts.remove(id)
        if (pts.isEmpty() && maxCount == 1) {
            when (one) {
                One.Pending -> sink.tap1(start.x, start.y)
                One.Pan -> { val v = vel.get(t); sink.pan1(St.Ended, x, y, x - last.x, y - last.y, v.x, v.y) }
                One.Hold -> sink.hold(St.Ended, x, y)
                else -> {}
            }
            one = One.Idle
        }
    }

    /** The system took the touches (a system gesture, the view went away). */
    fun cancel(t: Long) {
        if (pts.isEmpty()) return
        when (one) {
            One.Pan -> sink.pan1(St.Cancelled, last.x, last.y, 0.0, 0.0, 0.0, 0.0)
            One.Hold -> sink.hold(St.Cancelled, last.x, last.y)
            else -> {}
        }
        endTwo(t, cancelled = true)
        pts.clear(); one = One.Idle
    }

    /** Time passing with no movement: the hold begins once a lone finger has stayed put long enough. */
    fun tick(t: Long) {
        if (one == One.Pending && pts.size == 1 && maxCount == 1 && t - t0 >= HOLD_MS) {
            one = One.Hold
            val p = pts.values.first()
            last = p
            sink.hold(St.Began, p.x, p.y)
        }
    }

    /** How long until [tick] could matter, or null. */
    fun holdDeadline(): Long? = if (one == One.Pending && pts.size == 1 && maxCount == 1) t0 + HOLD_MS else null
}

/** Lift speed from the last tenth of a second of samples (px/s). */
class Velocity {
    private val t = LongArray(16); private val x = DoubleArray(16); private val y = DoubleArray(16)
    private var n = 0; private var head = 0

    fun reset() { n = 0; head = 0 }

    fun add(time: Long, px: Double, py: Double) {
        t[head] = time; x[head] = px; y[head] = py
        head = (head + 1) % 16; if (n < 16) n++
    }

    fun get(now: Long): Pt {
        if (n < 2) return Pt(0.0, 0.0)
        val newest = (head - 1 + 16) % 16
        if (now - t[newest] > 80) return Pt(0.0, 0.0)          // the finger stopped before lifting
        var oldest = newest
        for (i in 1 until n) {
            val j = (newest - i + 16) % 16
            if (t[newest] - t[j] > 100) break
            oldest = j
        }
        val dt = (t[newest] - t[oldest]) / 1000.0
        if (dt <= 0) return Pt(0.0, 0.0)
        return Pt((x[newest] - x[oldest]) / dt, (y[newest] - y[oldest]) / dt)
    }
}
