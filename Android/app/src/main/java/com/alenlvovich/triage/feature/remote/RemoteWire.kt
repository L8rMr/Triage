package com.alenlvovich.triage.feature.remote

import com.alenlvovich.triage.core.models.WireJson
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

// The remote screen's wire, ported from RemoteScreen.swift: every "input" event is the same dictionary the iPhone
// sends, so the Mac's and the PC's RemoteInput read Android exactly like an iPhone.

/** The events inside `input {"events": [...]}`. */
object Ev {
    fun move(x: Double, y: Double) = buildJsonObject { put("k", "move"); put("x", x); put("y", y) }
    fun moveBy(dx: Double, dy: Double) = buildJsonObject { put("k", "moveBy"); put("dx", dx); put("dy", dy) }
    fun click(b: String, mods: List<String>) = buildJsonObject { put("k", "click"); put("b", b); put("mods", strings(mods)) }
    fun down(b: String, mods: List<String>) = buildJsonObject { put("k", "down"); put("b", b); put("mods", strings(mods)) }
    fun up(b: String) = buildJsonObject { put("k", "up"); put("b", b) }
    /** Fingers on the glass: ph = began / changed / ended / cancelled. */
    fun scroll(dx: Double, dy: Double, ph: String) = buildJsonObject { put("k", "scroll"); put("dx", dx); put("dy", dy); put("ph", ph) }
    /** The glide after a fling: mph = begin / continue / end. */
    fun glide(dx: Double, dy: Double, mph: String) = buildJsonObject { put("k", "scroll"); put("dx", dx); put("dy", dy); put("mph", mph) }
    fun key(key: String, mods: List<String>) = buildJsonObject { put("k", "key"); put("key", key); put("mods", strings(mods)) }
    fun media(key: String) = buildJsonObject { put("k", "media"); put("key", key) }
    fun text(s: String) = buildJsonObject { put("k", "text"); put("s", s) }

    private fun strings(l: List<String>) = JsonArray(l.map { JsonPrimitive(it) })
}

/** `input`'s args. */
fun inputArgs(events: List<JsonObject>): JsonObject = buildJsonObject { put("events", JsonArray(events)) }

/** F1–F12 do what the icons say (brightness, Mission Control, volume…) unless fn is held, like a MacBook. */
fun keyEvents(k: String, m: List<String>): List<JsonObject> {
    val isF = k.length <= 3 && k.startsWith("f") && k.drop(1).toIntOrNull() != null
    return if (isF && "fn" !in m) listOf(Ev.media(k)) else listOf(Ev.key(k, m.filter { it != "fn" }))
}

// MARK: Stream settings (RemotePrefs in the Swift)

data class StreamPrefs(val fps: Int, val quality: Double, val maxWidth: Int, val bitrate: Int) {
    companion object {
        /** Hardware video bitrates: Fastest fits a so-so connection, Sharpest wants good Wi-Fi. */
        fun of(setting: String?): StreamPrefs = when (setting ?: "balanced") {
            "fast" -> StreamPrefs(60, 0.4, 1600, 4_000_000)
            "sharp" -> StreamPrefs(60, 0.72, 2940, 16_000_000)
            else -> StreamPrefs(60, 0.55, 2200, 8_000_000)
        }
    }
    /** Away from home the path is thinner and longer: a lighter stream stays smooth instead of stalling. */
    fun away(): StreamPrefs = StreamPrefs(30, min(quality, 0.45), min(maxWidth, 1600), min(bitrate, 2_500_000))
}

/** App mode: the window shown, fitted (or not) to the phone's view in dp at its density. */
data class AppView(val id: Int, val fit: Boolean, val w: Double, val h: Double, val scale: Double)

/** screenStart's args, field for field as the iPhone sends them. */
fun streamArgs(p: StreamPrefs, codec: String, pc: Boolean, display: Int?, app: AppView?): JsonObject = buildJsonObject {
    put("fps", p.fps); put("quality", p.quality); put("maxWidth", p.maxWidth); put("codec", codec); put("bitrate", p.bitrate)
    // A PC's video is slower than a Mac's: draw the pointer here, from its 60 Hz position updates, so it never lags the finger.
    if (pc) put("localCursor", true)
    if (display != null) put("display", display)
    if (app != null) {
        put("app", app.id); put("fit", app.fit)
        put("viewW", app.w); put("viewH", app.h); put("viewScale", app.scale)
    }
}

// MARK: Geometry: letterboxing, finger → screen, follow the pointer when zoomed

data class Sz(val w: Double, val h: Double)
data class Pt(val x: Double, val y: Double)
data class Rc(val x: Double, val y: Double, val w: Double, val h: Double) {
    val midX get() = x + w / 2
    val midY get() = y + h / 2
    fun contains(p: Pt) = p.x >= x && p.x <= x + w && p.y >= y && p.y <= y + h
}

object Geo {
    /** The picture, as big as fits in [box], centered (letterbox / pillarbox). */
    fun fit(img: Sz, box: Sz): Rc {
        val s = min(box.w / max(img.w, 1.0), box.h / max(img.h, 1.0))
        val w = img.w * s; val h = img.h * s
        return Rc((box.w - w) / 2, (box.h - h) / 2, w, h)
    }

    /** A finger on the view → 0…1 on the computer's screen: undo zoom and pan (zoom is about the view's center). Null off the picture. */
    fun normalize(p: Pt, box: Sz, fitted: Rc, zoom: Double, pan: Pt): Pt? {
        val cx = box.w / 2; val cy = box.h / 2
        val q = Pt((p.x - pan.x - cx) / zoom + cx, (p.y - pan.y - cy) / zoom + cy)
        if (!fitted.contains(q)) return null
        return Pt((q.x - fitted.x) / fitted.w, (q.y - fitted.y) / fitted.h)
    }

    /** A pinch step: zoom stays 1…5, pan resets at 1. */
    fun pinch(zoom: Double, pan: Pt, scale: Double, tx: Double, ty: Double): Pair<Double, Pt> {
        val z = min(max(zoom * scale, 1.0), 5.0)
        return z to (if (z <= 1.01) Pt(0.0, 0.0) else Pt(pan.x + tx, pan.y + ty))
    }

    /**
     * Zoomed in, the view follows the pointer: nudge it toward an edge and the picture scrolls to keep it in sight.
     * Returns the new pan, or null when the pointer is comfortably inside.
     */
    fun follow(c: Pt, fitted: Rc, box: Sz, zoom: Double, pan: Pt): Pt? {
        val mx = box.w / 2; val my = box.h / 2
        val p = Pt(fitted.x + c.x * fitted.w, fitted.y + c.y * fitted.h)
        val v = Pt((p.x - mx) * zoom + mx + pan.x, (p.y - my) * zoom + my + pan.y)
        val ex = box.w * 0.18; val ey = box.h * 0.18
        var dx = 0.0; var dy = 0.0
        if (v.x < ex) dx = ex - v.x else if (v.x > box.w - ex) dx = (box.w - ex) - v.x
        if (v.y < ey) dy = ey - v.y else if (v.y > box.h - ey) dy = (box.h - ey) - v.y
        if (dx == 0.0 && dy == 0.0) return null
        // never scroll past the picture's edges
        val limX = max(0.0, (fitted.w * zoom - box.w) / 2 + abs(mx - fitted.midX) * zoom)
        val limY = max(0.0, (fitted.h * zoom - box.h) / 2 + abs(my - fitted.midY) * zoom)
        return Pt(min(max(pan.x + dx, -limX), limX), min(max(pan.y + dy, -limY), limY))
    }

    /** Trackpad acceleration: slow moves are precise, fast flicks cross the screen (speed in dp/s). */
    fun accel(sensitivity: Double, vx: Double, vy: Double): Double = sensitivity * (0.6 + min(hypot(vx, vy) / 700, 2.4))
}

// MARK: Scrolling like a trackpad

/** A fling's glide after the fingers lift: the speed eases out by `decay` every 60th of a second. */
class ScrollGlide {
    companion object {
        const val DECAY = 0.95
        const val MIN_FLING = 150.0     // per second: a slower lift doesn't drift
        const val STOP_BELOW = 20.0     // per second: slower than this, the glide is over
        const val MAX_SPEED = 9000.0
    }
    var vx = 0.0; private set
    var vy = 0.0; private set
    val active get() = hypot(vx, vy) >= STOP_BELOW

    /** Starts a glide at the lift speed; false when too slow to bother. */
    fun start(vx: Double, vy: Double): Boolean {
        val s = hypot(vx, vy)
        if (s < MIN_FLING || !s.isFinite()) { stop(); return false }
        val k = min(1.0, MAX_SPEED / s)
        this.vx = vx * k; this.vy = vy * k
        return true
    }

    /** Moves on by dt seconds and returns how far it went. */
    fun step(dt: Double): Pt {
        val d = Pt(vx * dt, vy * dt)
        val f = DECAY.pow(dt * 60)
        vx *= f; vy *= f
        return d
    }

    fun stop() { vx = 0.0; vy = 0.0 }
}

/**
 * One scroll message per display frame with phases (began → changed… → ended/cancelled), then a glide with
 * momentum phases (begin → continue… → end). [needFrames] asks the owner to call [frame] every frame (true) or stop.
 * Deltas are dp, doubled, like the iPhone's points × 2.
 */
class ScrollEngine(private val send: (JsonObject) -> Unit, private val needFrames: (Boolean) -> Unit) {
    private var pending = Pt(0.0, 0.0)
    /** "began" until the first frame goes out, then "changed"; null when no fingers. */
    var phase: String? = null; private set
    private val glide = ScrollGlide()
    var gliding = false; private set
    private var glideBegun = false
    private var lastFrame = 0.0

    fun began(dx: Double, dy: Double) {
        endGlide()
        pending = Pt(dx * 2, dy * 2)
        phase = "began"
        lastFrame = 0.0
        needFrames(true)
    }

    fun changed(dx: Double, dy: Double) { pending = Pt(pending.x + dx * 2, pending.y + dy * 2) }

    /** Fingers lifted ([done]) or the gesture was cancelled. Velocity in dp/s. */
    fun ended(dx: Double, dy: Double, done: Boolean, vx: Double, vy: Double, reduceMotion: Boolean) {
        if (phase == null) return
        pending = Pt(pending.x + dx * 2, pending.y + dy * 2)
        flush()
        send(Ev.scroll(0.0, 0.0, if (done) "ended" else "cancelled"))
        phase = null
        if (done && !reduceMotion && glide.start(vx * 2, vy * 2)) {
            gliding = true; glideBegun = false
            lastFrame = 0.0
            needFrames(true)
        } else needFrames(false)
    }

    private fun flush() {
        val ph = phase ?: return
        if (ph != "began" && pending == Pt(0.0, 0.0)) return
        send(Ev.scroll(pending.x, pending.y, ph))
        pending = Pt(0.0, 0.0)
        phase = "changed"
    }

    /** A display frame at [t] seconds. */
    fun frame(t: Double) {
        val dt = if (lastFrame > 0) min(t - lastFrame, 0.05) else 1.0 / 60
        lastFrame = t
        if (phase != null) { flush(); return }
        if (!gliding) { needFrames(false); return }
        val d = glide.step(dt)
        if (!glide.active) { endGlide(); return }
        send(Ev.glide(d.x, d.y, if (glideBegun) "continue" else "begin"))
        glideBegun = true
    }

    /** Stops a glide where it is (a new touch catches it, like a trackpad). */
    fun endGlide() {
        if (gliding && glideBegun) send(Ev.glide(0.0, 0.0, "end"))
        gliding = false; glideBegun = false
        glide.stop()
        if (phase == null) needFrames(false)
    }

    /** The view went away mid-scroll. */
    fun reset() { endGlide(); phase = null; needFrames(false) }
}

// MARK: Pushes from the computer

private fun JsonElement?.str() = (this as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
private fun JsonElement?.bool() = (this as? JsonPrimitive)?.booleanOrNull
private fun JsonElement?.int() = (this as? JsonPrimitive)?.let { it.intOrNull ?: it.contentOrNull?.toDoubleOrNull()?.toInt() }

/** The computer's "ctx" push: whether the pointer is over something that scrolls (a web page, a list). */
data class ScrollCtx(val scrollable: Boolean, val app: String, val browser: Boolean) {
    companion object {
        fun parse(b: JsonObject): ScrollCtx? {
            val s = b["scrollable"].bool() ?: return null
            return ScrollCtx(s, (b["app"].str() ?: "").take(40), b["browser"].bool() ?: false)
        }
    }
}

/** One open window on the computer. */
data class AppWin(val id: Int, val pid: Int, val app: String, val title: String, val front: Boolean) {
    companion object {
        fun parse(d: JsonObject): AppWin? {
            val id = d["id"].int() ?: return null
            return AppWin(id, d["pid"].int() ?: 0, (d["app"].str() ?: "App").take(60), (d["title"].str() ?: "").take(120), d["front"].bool() ?: false)
        }

        /** A window list: the reply to appWindows or the "windows" push. Icons are base64 PNGs by pid. */
        fun list(b: JsonObject): Pair<List<AppWin>, Map<Int, String>> {
            val ws = (b["windows"] as? JsonArray)?.mapNotNull { (it as? JsonObject)?.let(::parse) } ?: emptyList()
            val icons = (b["icons"] as? JsonObject)?.mapNotNull { (k, v) -> k.toIntOrNull()?.let { pid -> v.str()?.let { pid to it } } }?.toMap() ?: emptyMap()
            return ws to icons
        }
    }
}

/** Apps in the computer's front-to-back order, windows grouped under them. */
data class AppGroup(val pid: Int, val app: String, val windows: List<AppWin>)

fun groups(ws: List<AppWin>): List<AppGroup> {
    val out = mutableListOf<AppGroup>()
    for (w in ws) {
        val i = out.indexOfFirst { it.pid == w.pid }
        if (i >= 0) out[i] = out[i].copy(windows = out[i].windows + w) else out += AppGroup(w.pid, w.app, listOf(w))
    }
    return out
}

/**
 * The bottom bar's swipe: the next (1) or previous (-1) open window. The ring keeps the person's picking order and
 * drops closed windows. Null when there's nothing else to go to.
 */
fun swapRing(ring: List<Int>, open: List<Int>, current: Int?, step: Int): Pair<List<Int>, Int>? {
    val r = ring.filter { it in open }.toMutableList()
    r += open.filter { it !in r }
    val i = current?.let { r.indexOf(it) } ?: -1
    if (current == null || r.size <= 1 || i < 0) return null
    return r to r[(i + step + r.size) % r.size]
}

/** A pick from the switcher goes to the front of the ring. */
fun pickRing(ring: List<Int>, id: Int): List<Int> = listOf(id) + ring.filter { it != id }

/** Four-finger swipe: the next or previous display id, or null with only one. */
fun nextDisplay(ids: List<Int>, current: Int?, step: Int): Int? {
    if (ids.size <= 1) return null
    val i = ids.indexOf(current ?: ids[0]).let { if (it < 0) 0 else it }
    return ids[(i + step + ids.size) % ids.size]
}

/** Displays from the "displays" reply: id and name. */
data class Display(val id: Int, val name: String)

fun displays(d: JsonObject): List<Display> = (d["displays"] as? JsonArray)?.mapNotNull { e ->
    (e as? JsonObject)?.let { Display(it["id"].int() ?: 0, it["name"].str() ?: "Display") }
} ?: emptyList()

// MARK: The system keyboard strip, mirrored live onto the computer

/**
 * What a change in the typing strip means for the computer: backspace what changed, type the new ending. With a
 * modifier armed and one new character, it's a shortcut instead (⌘ + c), and the strip keeps its old text.
 */
sealed interface Mirror {
    data class Events(val events: List<JsonObject>, val keep: String) : Mirror
    data class Shortcut(val event: JsonObject, val keep: String) : Mirror
}

fun mirror(sent: String, now: String, mods: List<String>): Mirror {
    if (mods.isNotEmpty() && now.length == sent.length + 1 && now.startsWith(sent)) {
        return Mirror.Shortcut(Ev.key(now.last().toString().lowercase(), mods), sent)
    }
    val a = sent.toList(); val b = now.toList()
    var i = 0
    while (i < a.size && i < b.size && a[i] == b[i]) i++
    val ev = MutableList(a.size - i) { Ev.key("delete", emptyList()) }
    if (i < b.size) ev += Ev.text(b.subList(i, b.size).joinToString(""))
    // keep the strip short: once a sentence is long, start fresh (the computer keeps everything)
    val keep = if (now.length > 160 && now.endsWith(" ")) "" else now
    return Mirror.Events(ev, keep)
}

/** For tests and logs: an event list as the JSON text it goes out as. */
fun wire(o: JsonObject): String = WireJson.encodeToString(JsonObject.serializer(), o)

internal fun JsonObject.s(k: String) = this[k]?.jsonPrimitive?.contentOrNull
