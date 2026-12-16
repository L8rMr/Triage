package com.alenlvovich.triage.feature.remote

import kotlinx.serialization.json.JsonObject

/** What a finger on the screen picture does. Trackpad (Cursor) moves the pointer; Touch (Finger) clicks right there. */
enum class InputMode { Trackpad, Touch }

/**
 * Turns recognized gestures into the iPhone's input events (InputSurface in RemoteScreen.swift). Everything it needs
 * from the screen comes in as lambdas so the screen can change them without rebuilding it. Positions arrive in px;
 * [dp] converts them to the iPhone's points for relative moves and scrolls.
 */
class InputHandler(private val dp: Double, needFrames: (Boolean) -> Unit) : GestureSink {
    var mode = InputMode.Trackpad
    var sensitivity = 1.6
    var mods: () -> List<String> = { emptyList() }
    var send: (List<JsonObject>) -> Unit = {}
    /** px in the view → 0…1 on the computer, or null off the picture. */
    var normalize: (Double, Double) -> Pt? = { _, _ -> null }
    /** Pinch on the picture zooms the view (scale step, translation px, ended). Null on the trackpad: ⌘+ / ⌘−. */
    var onPinch: ((Double, Double, Double, Boolean) -> Unit)? = null
    var onDisplaySwipe: ((Int) -> Unit)? = null
    /** 3 = like a Mac trackpad; 4 for phones whose accessibility keeps three-finger gestures. */
    var fingers: () -> Int = { 3 }
    /** Finger mode over something that scrolls, with Smart scrolling on. */
    var smartScroll: () -> Boolean = { false }
    var reduceMotion: () -> Boolean = { false }
    var tick: () -> Unit = {}
    var thunk: () -> Unit = {}

    private val scroll = ScrollEngine({ send(listOf(it)) }, needFrames)
    private var fingerScrolls = false
    private var holdDrags = false
    private var holdLast = Pt(0.0, 0.0)
    private var zoomAcc = 1.0
    private var pinchLast = Pt(0.0, 0.0)

    private fun absMove(x: Double, y: Double): JsonObject? = normalize(x, y)?.let { Ev.move(it.x, it.y) }

    /** A new touch catches a glide. */
    fun touchDown() { if (scroll.gliding) scroll.endGlide() }

    fun frame(t: Double) = scroll.frame(t)
    fun detach() = scroll.reset()

    override fun pan1(s: St, x: Double, y: Double, dx: Double, dy: Double, vx: Double, vy: Double) {
        when (mode) {
            InputMode.Trackpad -> {
                val a = Geo.accel(sensitivity, vx / dp, vy / dp)
                if (dx != 0.0 || dy != 0.0) send(listOf(Ev.moveBy(dx / dp * a, dy / dp * a)))
            }
            InputMode.Touch -> {
                // over a page that scrolls, one finger scrolls it (hold, then drag still selects)
                if (s == St.Began) fingerScrolls = smartScroll()
                if (fingerScrolls) { scrollBy(s, dx, dy, vx, vy); return }
                when (s) {
                    St.Began -> absMove(x, y)?.let { send(listOf(it, Ev.down("left", mods()))) }
                    St.Changed -> absMove(x, y)?.let { send(listOf(it)) }
                    else -> send(listOf(Ev.up("left")))
                }
            }
        }
    }

    override fun pan2(s: St, dx: Double, dy: Double, vx: Double, vy: Double) = scrollBy(s, dx, dy, vx, vy)

    private fun scrollBy(s: St, dx: Double, dy: Double, vx: Double, vy: Double) {
        when (s) {
            St.Began -> scroll.began(dx / dp, dy / dp)
            St.Changed -> scroll.changed(dx / dp, dy / dp)
            St.Ended, St.Cancelled -> scroll.ended(dx / dp, dy / dp, s == St.Ended, vx / dp, vy / dp, reduceMotion())
        }
    }

    override fun tap1(x: Double, y: Double) {
        tick()
        val ev = mutableListOf<JsonObject>()
        if (mode == InputMode.Touch) absMove(x, y)?.let { ev += it }
        ev += Ev.click("left", mods())
        send(ev)
    }

    override fun tap2(x: Double, y: Double) {
        thunk()
        val ev = mutableListOf<JsonObject>()
        if (mode == InputMode.Touch) absMove(x, y)?.let { ev += it }
        ev += Ev.click("right", mods())
        send(ev)
    }

    override fun hold(s: St, x: Double, y: Double) {
        when (s) {
            St.Began -> {
                thunk()
                holdLast = Pt(x, y)
                holdDrags = mode == InputMode.Touch && smartScroll()
                if (holdDrags) {
                    // one finger scrolls here, so hold-then-drag is how you select or drag
                    send(listOfNotNull(absMove(x, y), Ev.down("left", mods())))
                } else if (mode == InputMode.Touch) {
                    // long press in touch mode = right click where you are
                    send(listOfNotNull(absMove(x, y), Ev.click("right", mods())))
                } else {
                    send(listOf(Ev.down("left", mods())))      // hold, then drag
                }
            }
            St.Changed -> {
                if (holdDrags) { absMove(x, y)?.let { send(listOf(it)) }; return }
                if (mode != InputMode.Trackpad) return
                val dx = x - holdLast.x; val dy = y - holdLast.y
                holdLast = Pt(x, y)
                send(listOf(Ev.moveBy(dx / dp * sensitivity * 1.2, dy / dp * sensitivity * 1.2)))
            }
            else -> {
                if (mode == InputMode.Trackpad || holdDrags) send(listOf(Ev.up("left")))
                holdDrags = false
            }
        }
    }

    override fun pinch(s: St, scale: Double, x: Double, y: Double) {
        val zoom = onPinch
        if (zoom == null) {
            // on the trackpad: pinch zooms the computer's front window (⌘+ / ⌘−), one step per 25% of pinch
            zoomAcc *= scale
            if (zoomAcc > 1.25) { send(listOf(Ev.key("=", listOf("cmd")))); zoomAcc = 1.0; tick() }
            if (zoomAcc < 0.8) { send(listOf(Ev.key("-", listOf("cmd")))); zoomAcc = 1.0; tick() }
            if (s == St.Ended) zoomAcc = 1.0
            return
        }
        if (s == St.Began) pinchLast = Pt(x, y)
        val tx = x - pinchLast.x; val ty = y - pinchLast.y
        pinchLast = Pt(x, y)
        zoom(scale, tx, ty, s == St.Ended)
    }

    /** macOS trackpad gestures, sent as the shortcuts macOS maps them to. */
    override fun swipe(fingers: Int, d: Dir) {
        val want = fingers()
        val sideways = d == Dir.Left || d == Dir.Right
        // the "other" count: with 3-finger gestures, four fingers sideways switches displays / down shows desktop
        if (fingers != want) {
            if (fingers != 4 || want != 3) return
            thunk()
            if (sideways) onDisplaySwipe?.invoke(if (d == Dir.Left) 1 else -1)
            else if (d == Dir.Down) send(listOf(Ev.key("f11", emptyList())))
            return
        }
        if (mode != InputMode.Trackpad) return
        thunk()
        val key = when (d) {
            Dir.Up -> "up"          // Mission Control
            Dir.Down -> "down"      // App Exposé
            Dir.Left -> "right"     // next Space
            Dir.Right -> "left"     // previous Space
        }
        send(listOf(Ev.key(key, listOf("ctrl"))))
    }
}
