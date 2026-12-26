package com.alenlvovich.triage.feature.heart

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Triage
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt
import kotlinx.coroutines.delay

/**
 * The computer's own heart trace (Mac: PulseTrace.swift, PC: Ui.cs PulseLine), on the phone: beats sit on one timeline,
 * each a full 60 ÷ bpm after the last, and a new reading moves every beat that hasn't started yet, so the count on the
 * screen is the count in the number. The line is worked out for each point of the screen, not stored in columns, so it's
 * as smooth as the screen, with every spike drawn to its tip. A sweep erases ahead of the pen like a real monitor. The
 * iPhone's ECGEngine is the same: change both together.
 */
class EcgEngine {
    class Beat(val t: Double, val rr: Double)
    val beats = ArrayList<Beat>()
    var now = 0.0; private set
    var bpm = 60.0; private set             // the computer's reading, as planned
    private var last: Long? = null
    private var breath = 0.0
    /** Called as each beat passes under the pen (the pulse in your hand). */
    var onBeat: ((Double) -> Unit)? = null
    /** How far back it remembers: a wide screen shows more than a phone's four seconds. */
    var keep = SPAN
    /** When a connected computer's line last drew from it. */
    var beating = -10_000L

    /** A line that has just appeared isn't blank behind the pen: the same rhythm, up to now. */
    fun seed(target: Double) {
        if (beats.isNotEmpty()) return
        bpm = rate(target); val rr = 60 / bpm
        var t = now - rr * 0.58; val past = ArrayList<Beat>()
        while (t > now - keep - 1) { past.add(Beat(t, rr)); t -= rr }
        beats.addAll(past.asReversed())
    }

    fun advance(nowMs: Long, target: Double, flat: Boolean) {
        if (nowMs <= 0) return                                  // a pulse that hasn't had its first frame yet
        val dt = ((nowMs - (last ?: nowMs)) / 1000.0).coerceIn(0.0, 0.25)
        last = max(nowMs, last ?: 0L)
        step(dt, target, flat)
    }

    fun step(dt: Double, target: Double, flat: Boolean) {
        val was = now
        now += dt
        if (flat) beats.removeAll { it.t > now + 0.05 }
        else {
            val b = rate(target)
            if (kotlin.math.abs(b - bpm) >= 0.5) { bpm = b; beats.removeAll { it.t > now + 0.3 } }        // what may already be drawn stays
            while ((beats.lastOrNull()?.t ?: 0.0) < now + 1.5) {
                val rr = 60 / bpm
                breath += rr
                val gap = rr * (1 + kotlin.math.sin(breath * 2 * Math.PI / 4.5) * 0.055 + wobble(breath) * 0.03)   // quicker breathing in, slower out, and no two beats quite alike
                beats.add(Beat(max((beats.lastOrNull()?.t ?: -9.0) + gap, now + 0.3), rr))
            }
            for (x in beats) if (x.t > was && x.t <= now) onBeat?.invoke(bpm)
        }
        beats.removeAll { it.t < now - keep - 1 }
    }

    /**
     * Measured against recorded hearts (lead II): a spike under a tenth of a second wide with its two small dips tucked in
     * close, and a last wave that climbs slowly and drops away faster. A faster heart pulls that wave in (Bazett), and each
     * breath makes the beats a little taller and shorter.
     */
    fun signal(t: Double): Double {
        var v = 0.012 * kotlin.math.sin(t * 2 * Math.PI / 6.5)
        for (b in beats) {
            if (b.t <= t - 0.75 || b.t >= t + 0.3) continue
            val d = t - b.t; val k = sqrt(b.rr); val pr = 0.115 + 0.0375 * min(b.rr, 1.2)
            val beat = g(d, -pr, 0.026, 0.019, 0.12) + g(d, -DIP, 0.0055, 0.0055, -0.09) + g(d, 0.0, 0.0078, 0.0072, 1.0) +
                g(d, DIP, 0.0065, 0.0065, -0.20) + g(d, 0.285 * k, 0.075 * k, 0.036 * k, 0.26)
            v += beat * (0.86 + 0.09 * kotlin.math.sin(b.t * 2 * Math.PI / 4.2) + 0.05 * wobble(b.t))          // the tallest reaches the top, never past it
        }
        return v
    }

    /** The line between two moments: a point every [every] seconds, and one exactly on each tip, up and down. */
    fun line(from: Double, to: Double, every: Double, point: (Double, Double) -> Unit) {
        if (to <= from) return
        val tips = beats.flatMap { listOf(it.t - DIP, it.t, it.t + DIP) }.filter { it > from && it < to }
        var k = 0; var t = from
        while (t < to) {
            while (k < tips.size && tips[k] <= t) { point(tips[k], signal(tips[k])); k++ }
            point(t, signal(t)); t += every
        }
        while (k < tips.size) { point(tips[k], signal(tips[k])); k++ }
        point(to, signal(to))
    }

    companion object {
        const val SPAN = 4.0                // seconds across the width

        fun rate(b: Double) = b.coerceIn(30.0, 220.0)
        /** The same small number, -1 to 1, for the same beat every time it's drawn. */
        fun wobble(x: Double): Double { val s = kotlin.math.sin(x * 12.9898) * 43758.5453; return (s - kotlin.math.floor(s)) * 2 - 1 }
        const val DIP = 0.023       // the small dips sit this close to the spike
        private fun g(x: Double, mu: Double, l: Double, r: Double, a: Double): Double { val z = (x - mu) / (if (x < mu) l else r); return a * exp(-0.5 * z * z) }

        /** A still strip of this rhythm (Reduce Motion). */
        fun still(bpm: Double, flat: Boolean, seconds: Double = SPAN) = EcgEngine().apply {
            this.bpm = rate(bpm); now = seconds
            if (!flat) { var t = 0.35; while (t < seconds + 1) { beats.add(Beat(t, 60 / this.bpm)); t += 60 / this.bpm } }
        }
    }
}

/** Android's "Remove animations" (the closest thing to Reduce Motion). */
fun reduceMotion(ctx: Context): Boolean =
    Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

/**
 * Where the pen is in its pass across the screen. A pass holds a whole number of beats, so the edges of the screen fall
 * on the flat part of the line and beats stay evenly spaced where the new line meets the old one.
 */
class Sweep(private val e: EcgEngine) {
    var start = 0.0; private set
    var span = 0.0; private set
    var lastStart = 0.0; private set
    var lastSpan = 0.0; private set

    /** [seconds]: about how long a pass should take at this width. */
    fun follow(seconds: Double) {
        val rr = 60 / e.bpm
        fun whole() = max(1.0, Math.round(seconds / rr).toDouble()) * rr
        if (span <= 0) {
            // join mid-pass, from a flat moment about half a pass ago
            val flat = e.beats.lastOrNull { it.t <= e.now - seconds * 0.45 }?.let { it.t + it.rr * 0.58 } ?: e.now
            start = min(flat, e.now); span = whole(); lastSpan = span; lastStart = start - span
        }
        var guard = 0
        while (e.now >= start + span && guard++ < 1000) { lastStart = start; lastSpan = span; start += span; span = whole() }
    }

    /** Where the old line begins again after the gap. */
    fun clear(t0: Double): Double {
        return t0       // a narrow gap just ahead of the pen, as on a monitor: it wipes a sliver, never a whole beat
    }
}

/** The app's one beat clock: every pulse on screen draws from the same engine, so going from page to page never misses a beat. */
val LocalBeat = androidx.compose.runtime.staticCompositionLocalOf<EcgEngine?> { null }

/** The trace, drawn the way the theme draws it. [haptics]: feel each beat (lub-dub). [flat]: no signal. [plain]: on the page itself, no monitor paper. */
@Composable
fun EcgView(bpm: Double, color: Color, modifier: Modifier = Modifier, flat: Boolean = false, haptics: Boolean = false, plain: Boolean = false, small: Boolean = false, said: String? = null) {
    val p = Triage.palette
    val skin = com.alenlvovich.triage.ui.skin.LocalSkin.current
    val look = skin.pulse(p, if (small) com.alenlvovich.triage.ui.skin.PulsePlace.Small else if (plain) com.alenlvovich.triage.ui.skin.PulsePlace.Page else com.alenlvovich.triage.ui.skin.PulsePlace.Monitor, color)
    PulseCanvas(bpm, look, modifier, flat, haptics, said)
}

/** The pulse itself: the engine's beats, in any [look]. */
@Composable
fun PulseCanvas(bpm: Double, look: PulseLook, modifier: Modifier = Modifier, flat: Boolean = false, haptics: Boolean = false, said: String? = null) {
    val ctx = LocalContext.current
    val view = LocalView.current
    val still = remember { reduceMotion(ctx) }
    val shared = LocalBeat.current
    val own = remember { EcgEngine() }
    val engine = shared ?: own
    val sweep = remember(engine) { Sweep(engine) }
    val quiet = remember { Sweep(own) }
    var frame by remember { mutableLongStateOf(0L) }
    if (haptics && !flat) androidx.compose.runtime.DisposableEffect(engine) {
        engine.onBeat = { b -> HeartHaptics.beat(view, b) }
        onDispose { engine.onBeat = null }
    }
    if (!still) {
        // 60 frames a second at most: smooth, and a 120 Hz screen isn't kept at full speed for it
        LaunchedEffect(Unit) {
            var lastDraw = 0L
            while (true) withFrameMillis { t -> if (t - lastDraw >= 15) { lastDraw = t; frame = t } }
        }
    } else {
        // a still trace can still beat in your hand
        LaunchedEffect(haptics, flat) {
            if (!haptics || flat) return@LaunchedEffect
            while (true) {
                val b = max(bpm, 30.0)
                HeartHaptics.beat(view, b)
                delay((60_000 / b).toLong())
            }
        }
    }
    val label = said ?: if (flat) "Flat line" else "Heart, ${Math.round(bpm)} beats per minute, ${com.alenlvovich.triage.feature.home.HomeText.pulse(bpm).lowercase()}"
    Canvas(modifier.semantics { contentDescription = label }) {
        val seconds = (size.width / density / look.speed).toDouble().coerceIn(1.0, 14.0)
        if (!flat) engine.beating = frame
        // the line of a computer that isn't connected, while another one's beats: on the same clock its flat line would hold
        // every coming beat back for good, and the live line would never beat
        val now = if (flat && frame - engine.beating < 500) own else engine
        if (look.flow) {
            val e = if (still) stillAt(bpm, flat, seconds) else now.also { it.keep = max(it.keep, seconds * 2 + 1); if (!flat) it.seed(bpm); it.advance(frame, bpm, flat) }
            drawFlow(e, look)
        }
        else if (still) drawPulse(stillAt(bpm, flat, seconds), null, look)
        else {
            val pen = if (now === engine) sweep else quiet
            now.keep = max(now.keep, seconds * 2 + 1)
            if (!flat) now.seed(bpm)
            now.advance(frame, bpm, flat)
            pen.follow(seconds)
            drawPulse(now, pen, look)
        }
    }
}

/** A still strip, redrawn only when the picture of it would really change. */
private fun stillAt(bpm: Double, flat: Boolean, seconds: Double) = EcgEngine.still(Math.round(bpm / 3) * 3.0, flat, seconds)

/** How a theme draws the pulse. Sizes in dp. The engine decides where the line is; this only says what it looks like. */
data class PulseLook(
    val color: Color,
    val width: Float = 2.25f,
    /** Strength of the oldest part of the line; 1 doesn't fade. */
    val old: Float = 0.45f,
    /** The space kept clear ahead of the pen. */
    val gap: Float = 20f,
    val grid: Color? = null,
    /** Blur radius of a glow, 0 for none. */
    val glow: Float = 0f,
    /** The dot at the pen, as a multiple of the line's width; 0 for none. */
    val dot: Float = 1.5f,
    /** Fill of a ring-shaped pen, for looks that want one. */
    val ring: Color? = null,
    /** Draw in square dots of this size instead of a smooth line (one-bit and terminal looks). */
    val pixel: Float = 0f,
    /** With [pixel]: the old line is drawn with every other dot, for screens that have no gray. */
    val dotOld: Boolean = false,
    /** With [pixel]: the pen is this many dots square, every column is inked from its lowest to its highest, and [dot] is the round head's radius in dots. 0: one dot, as above. */
    val pen: Int = 0,
    /** The old line comes back over this much (dp) after the gap: with [pen], through an ordered dither, never gray. 0: it fades with its age, by [old]. */
    val fade: Float = 0f,
    /** The baseline and the top of the spike, as parts of the height. */
    val base: Float = 0.8f,
    val top: Float = 0.06f,
    /** dp a second, before a pass is fitted to whole beats. */
    val speed: Float = 105f,
    /** The first and last bit of the line fade to nothing over this much. */
    val ends: Float = 16f,
    val round: Boolean = true,
    /** Fade by mixing into this color, not by letting what's behind show through (a grid under a thick line). */
    val on: Color? = null,
    /** The pen stands still, [penInset] from the end, and the paper slides under it at exactly [speed] (a chart recorder, a system monitor). No gap, and [ends] fades only the oldest. */
    val flow: Boolean = false,
    val penInset: Float = 0f,
    /** With [flow]: a tenth line between the [grid]'s, twenty-five to a second. */
    val fine: Color? = null,
    val gridWidth: Float = 1f,
    /** The ground under the line, from this at the top to [fillEnd] at the bottom. */
    val fill: Color? = null,
    val fillEnd: Color = Color.Transparent,
    /** The last pass, ahead of the pen, all in this color, and this pass all in [color]: nothing fades. */
    val ahead: Color? = null,
    /** A soft light around this pass, drawn as two wide faint lines: no blur, so it costs little. */
    val halo: Color? = null,
    /** A small mark along the bottom for every second. */
    val ticks: Color? = null,
)

/** The recorder: the newest moment is under the pen, and everything older has moved on. */
private fun DrawScope.drawFlow(e: EcgEngine, look: PulseLook) {
    val w = size.width; val h = size.height
    if (w < 4 || h < 4) return
    val v = look.speed.dp.toPx(); val pen = w - look.penInset.dp.toPx()
    val base = h * look.base; val amp = base - h * look.top
    fun paper(every: Double, ink: Color, wide: Float) {
        val cell = (every * v).toFloat()
        var x = pen - ((e.now % every) * v).toFloat(); while (x + cell < w) x += cell
        while (x > 0) { drawLine(ink, Offset(x, 0f), Offset(x, h), wide); x -= cell }
        var y = base - kotlin.math.floor(base / cell) * cell; while (y < h) { drawLine(ink, Offset(0f, y), Offset(w, y), wide); y += cell }
    }
    look.fine?.let { paper(0.04, it, 0.5.dp.toPx()) }
    look.grid?.let { paper(0.2, it, look.gridWidth.dp.toPx()) }

    val from = e.now - pen / v
    val path = Path(); var first = true
    e.line(from, e.now, 1.2 / v) { t, s ->
        val x = ((t - from) * v).toFloat(); val y = base - s.toFloat() * amp
        if (first) { path.moveTo(x, y); first = false } else path.lineTo(x, y)
    }
    val c = look.color; val stroke = look.width.dp.toPx(); val ends = look.ends.dp.toPx().coerceAtMost(w / 3)
    look.fill?.let { f ->
        val under = Path().apply { addPath(path); lineTo(pen, h); lineTo(0f, h); close() }
        val down = android.graphics.LinearGradient(0f, base - amp, 0f, h, f.toArgb(), look.fillEnd.toArgb(), android.graphics.Shader.TileMode.CLAMP)
        // it fades at the old end like the line does
        val shader = if (ends <= 0 || Build.VERSION.SDK_INT < 28) down else android.graphics.ComposeShader(down,
            android.graphics.LinearGradient(0f, 0f, ends, 0f, 0, android.graphics.Color.BLACK, android.graphics.Shader.TileMode.CLAMP), android.graphics.PorterDuff.Mode.DST_IN)
        drawPath(under, androidx.compose.ui.graphics.ShaderBrush(shader))
    }
    val brush = if (ends > 0) androidx.compose.ui.graphics.Brush.horizontalGradient(listOf(c.copy(alpha = 0f), c), 0f, ends) else androidx.compose.ui.graphics.SolidColor(c)
    drawPath(path, brush, style = Stroke(stroke, cap = StrokeCap.Round, join = StrokeJoin.Round))
    if (look.dot > 0) drawCircle(c, stroke * look.dot, Offset(pen, base - e.signal(e.now).toFloat() * amp))
}

private fun DrawScope.drawPulse(e: EcgEngine, s: Sweep?, look: PulseLook) {
    val w = size.width; val h = size.height
    if (w < 4 || h < 4) return
    val span = s?.span ?: (e.now)
    val start = s?.start ?: 0.0
    val base = h * look.base; val amp = base - h * look.top
    val every = span / w * 1.2
    val pen = if (s == null) w else ((e.now - start) / span * w).toFloat().coerceIn(0f, w)

    // monitor paper: one square is a fifth of a second
    look.grid?.let { g ->
        val cell = (w / span / 5).toFloat()
        if (cell > 6) {
            var x = cell; while (x < w) { drawLine(g, Offset(x, 0f), Offset(x, h), 1.dp.toPx()); x += cell }
            var y = cell; while (y < h) { drawLine(g, Offset(0f, y), Offset(w, y), 1.dp.toPx()); y += cell }
        }
    }

    fun x(t: Double, from: Double, over: Double) = ((t - from) / over * w).toFloat()
    val stroke = look.width.dp.toPx()
    fun alpha(px: Float): Float {
        if (s == null || look.old >= 1f) return 1f
        val age = (if (px <= pen) pen - px else pen - px + w) / w
        return 1f - (1f - look.old) * age.coerceIn(0f, 1f)
    }
    val oldFrom = if (s == null) w else {
        val t = s.lastStart + (pen + look.gap.dp.toPx()) / w * s.lastSpan
        x(s.clear(t), s.lastStart, s.lastSpan)
    }

    if (look.pixel > 0 && look.pen > 0) { drawInk(e, s, look); return }
    look.ticks?.let { t -> var x = 0f; while (x < w) { drawRect(t, Offset(x, h - 6.dp.toPx()), androidx.compose.ui.geometry.Size(2.dp.toPx(), 6.dp.toPx())); x += (w / span).toFloat() } }
    if (look.pixel > 0) {
        // whole dots on a grid of their own: each column runs from the last height to this one, so the line never breaks
        val d = look.pixel.dp.toPx()
        fun run(a: Float, b: Float, from: Double, over: Double, faint: Boolean) {
            var col = kotlin.math.ceil(a / d).toInt(); var last: Int? = null
            while (col * d < b) {
                val t = from + (col * d) / w * over
                // the tallest point inside the column, so a spike keeps its tip
                var y = base - e.signal(t).toFloat() * amp
                for (beat in e.beats) for (tip in doubleArrayOf(beat.t, beat.t + EcgEngine.DIP)) if (tip >= t && tip < t + d / w * over) y = base - e.signal(tip).toFloat() * amp
                val row = Math.round(y / d); val was = last ?: row
                val lo = min(row, if (row < was) was - 1 else if (row > was) was + 1 else row); val hi = max(row, if (row < was) was - 1 else if (row > was) was + 1 else row)
                for (r in lo..hi) if (!faint || !look.dotOld || (r + col) % 2 == 0)
                    drawRect(look.color.copy(alpha = look.color.alpha * (if (look.dotOld) 1f else alpha(col * d))), Offset(col * d, r * d - d / 2), androidx.compose.ui.geometry.Size(d, d))
                last = row; col++
            }
        }
        run(0f, pen, start, span, false)
        if (s != null && oldFrom < w) run(oldFrom, w, s.lastStart, s.lastSpan, true)
        if (s != null && look.dot > 0) drawRect(look.color, Offset(pen - d, base - e.signal(e.now).toFloat() * amp - d), androidx.compose.ui.geometry.Size(d * 2, d * 2))
        return
    }

    if (look.ahead != null || look.halo != null) {
        fun pass(a: Double, b: Double, from: Double, over: Double) = Path().apply {
            var first = true
            e.line(a, b, every) { t, v -> val px = x(t, from, over); val py = base - v.toFloat() * amp; if (first) { moveTo(px, py); first = false } else lineTo(px, py) }
        }
        fun line(p: Path, c: Color, wide: Float) = drawPath(p, c, style = Stroke(wide, cap = StrokeCap.Round, join = StrokeJoin.Round))
        if (s != null && oldFrom < w) line(pass(s.lastStart + oldFrom / w * s.lastSpan, s.lastStart + s.lastSpan, s.lastStart, s.lastSpan), look.ahead ?: look.color.copy(alpha = look.old), stroke)
        val now = pass(start, if (s == null) span else e.now, start, span)
        look.halo?.let { line(now, it.copy(alpha = 0.04f), stroke + 9.dp.toPx()); line(now, it.copy(alpha = 0.09f), stroke + 4.dp.toPx()) }
        line(now, look.color, stroke)
        if (s != null && look.dot > 0) drawCircle(look.color, stroke * look.dot, Offset(pen, base - e.signal(e.now).toFloat() * amp))
        return
    }

    val path = Path()
    fun add(a: Double, b: Double, from: Double, over: Double) {
        var first = true
        e.line(a, b, every) { t, v ->
            val px = x(t, from, over); val py = base - v.toFloat() * amp
            if (first) { path.moveTo(px, py); first = false } else path.lineTo(px, py)
        }
    }
    add(start, if (s == null) span else e.now, start, span)                                          // this pass, up to the pen
    if (s != null && oldFrom < w) add(s.lastStart + oldFrom / w * s.lastSpan, s.lastStart + s.lastSpan, s.lastStart, s.lastSpan)     // the last one, ahead of it

    val ends = look.ends.dp.toPx().coerceAtMost(w / 4)
    val c = look.color
    fun at(px: Float, a: Float) = (px / w).coerceIn(0f, 1f) to (look.on?.let { androidx.compose.ui.graphics.lerp(it, c, a) } ?: c.copy(alpha = c.alpha * a))
    val stops = buildList {
        add(at(0f, if (ends > 0) 0f else alpha(0f))); if (ends > 0) add(at(ends, alpha(ends)))
        if (s != null && pen > ends + 1 && pen < w - ends - 1) { 
            add(at(pen, 1f))
            if (look.fade <= 0) add(at(pen + 0.5f, look.old))
            else { val from = pen + look.gap.dp.toPx(); val to = from + look.fade.dp.toPx(); add(at(pen + 0.5f, 0f)); if (from < w - ends) add(at(from, 0f)); if (to < w - ends) add(at(to, 1f)) }
        }
        if (ends > 0) add(at(w - ends, alpha(w - ends))); add(at(w, if (ends > 0) 0f else alpha(w)))
    }
    val brush = androidx.compose.ui.graphics.Brush.horizontalGradient(*stops.toTypedArray(), startX = 0f, endX = w)
    if (look.glow > 0) {
        val paint = android.graphics.Paint().apply {
            isAntiAlias = true; style = android.graphics.Paint.Style.STROKE; strokeWidth = stroke * 2
            strokeCap = android.graphics.Paint.Cap.ROUND; strokeJoin = android.graphics.Paint.Join.ROUND
            this.color = android.graphics.Color.argb((0.7f * 255).toInt(), (c.red * 255).toInt(), (c.green * 255).toInt(), (c.blue * 255).toInt())
            maskFilter = android.graphics.BlurMaskFilter(look.glow.dp.toPx(), android.graphics.BlurMaskFilter.Blur.NORMAL)
        }
        drawContext.canvas.nativeCanvas.drawPath(path.asAndroidPath(), paint)
    }
    drawPath(path, brush, style = Stroke(stroke, cap = if (look.round) StrokeCap.Round else StrokeCap.Butt, join = if (look.round) StrokeJoin.Round else StrokeJoin.Miter))
    if (s != null && look.dot > 0) {
        val head = Offset(pen, base - e.signal(e.now).toFloat() * amp)
        val ring = look.ring
        if (ring != null) { drawCircle(ring, stroke * look.dot, head); drawCircle(c, stroke * look.dot, head, style = Stroke(stroke * 0.75f)) }
        else drawCircle(c, stroke * look.dot, head)
    }
}

/** 4 by 4 ordered dither: which dots of a square come first. */
private val Dither = intArrayOf(0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5)

/** Ink on whole dots ([PulseLook.pen]). */
private fun DrawScope.drawInk(e: EcgEngine, s: Sweep?, look: PulseLook) {
    val d = Math.round(look.pixel.dp.toPx()).coerceAtLeast(1); val u = d.toFloat()
    val cols = (size.width / u).toInt(); val rows = size.height / u
    if (cols < 8) return
    val span = s?.span ?: e.now; val start = s?.start ?: 0.0
    val base = Math.round(rows * look.base).toFloat(); val amp = base - rows * look.top
    val pen = if (s == null) cols else ((e.now - start) / span * cols).toInt().coerceIn(0, cols)
    fun row(t: Double) = Math.round(base - e.signal(t).toFloat() * amp)
    fun column(c: Int, from: Double, over: Double, ink: Float) {
        val step = over / cols; val t0 = from + c * step
        var lo = Int.MAX_VALUE; var hi = Int.MIN_VALUE
        fun see(t: Double) { val y = row(t); if (y < lo) lo = y; if (y > hi) hi = y }
        for (q in 0..3) see(t0 + step * q / 3)
        for (b in e.beats) if (b.t > t0 - 0.05 && b.t < t0 + step + 0.05) for (tip in -1..1) { val t = b.t + tip * 0.032; if (t >= t0 && t < t0 + step) see(t) }
        val wide = minOf(look.pen, cols - c)
        if (ink >= 1f) drawRect(look.color, Offset(c * u, lo * u), androidx.compose.ui.geometry.Size(wide * u, (hi - lo + look.pen) * u))
        else for (y in lo until hi + look.pen) for (x in c until c + wide) if (Dither[(y and 3) * 4 + (x and 3)] < ink * 16) drawRect(look.color, Offset(x * u, y * u), androidx.compose.ui.geometry.Size(u, u))
    }
    for (c in 0 until pen) column(c, start, span, 1f)
    if (s == null) return
    val from = pen + Math.round(look.gap.dp.toPx() / u); val fade = Math.round(look.fade.dp.toPx() / u).coerceAtLeast(1)
    for (c in from until cols) column(c, s.lastStart, s.lastSpan, (c - from + 1f) / fade)
    val r = look.dot.toInt(); val y = row(e.now)
    if (r > 0) for (j in -r..r) { var i = r; while (i * i + j * j > r * r + 1) i--; drawRect(look.color, Offset((pen - i) * u, (y + j) * u), androidx.compose.ui.geometry.Size((2 * i + 1) * u, u)) }
}

/**
 * A real heartbeat is two sounds: lub (valves closing, strong) then dub (softer), closer together as it races.
 * Strength follows "pulse.strength" (0 soft, 1 medium, 2 firm), like the iPhone. The iPhone's heavy impact takes an
 * intensity from 0 to 1; Android's vibrator takes an amplitude from 1 to 255, so each beat is one short waveform
 * (lub, a pause, dub) with the same intensity curve. Phones without amplitude control fall back to view haptics.
 */
object HeartHaptics {
    private val main by lazy { Handler(Looper.getMainLooper()) }

    /** lub intensity 0…1 for a heart rate (pure, for tests). */
    fun lub(bpm: Double, strength: Int): Double {
        val base = listOf(0.45, 0.7, 1.0)[strength.coerceIn(0, 2)]
        return min(1.0, base + max(0.0, bpm - 60) / 400)
    }

    /** Seconds between lub and dub. */
    fun gap(bpm: Double) = 0.3 * sqrt(60 / max(bpm, 40.0))

    /** Intensity 0…1 → vibrator amplitude 1…255. A heavy impact at 0.45 is still a clear knock, so the floor is felt. */
    fun amplitude(i: Double): Int = (30 + i.coerceIn(0.0, 1.0) * 225).toInt().coerceIn(1, 255)

    /** How long each knock lasts (ms): a firmer knock is a touch longer, like the heavy impact's thud. */
    fun knockMs(i: Double): Long = (12 + i.coerceIn(0.0, 1.0) * 10).toLong()

    /** One beat as a waveform: off, lub, pause, dub (pure, for tests). */
    fun waveform(bpm: Double, strength: Int): Pair<LongArray, IntArray> {
        val l = lub(bpm, strength)
        val d = l * 0.6
        val lubMs = knockMs(l)
        val pause = max(1L, (gap(bpm) * 1000).toLong() - lubMs)
        return longArrayOf(0, lubMs, pause, knockMs(d)) to intArrayOf(0, amplitude(l), 0, amplitude(d))
    }

    /** The haptic step for an intensity (phones without amplitude control). */
    fun step(i: Double): Int = when {
        i >= 0.85 -> HapticFeedbackConstants.VIRTUAL_KEY
        i >= 0.55 -> HapticFeedbackConstants.KEYBOARD_TAP
        else -> HapticFeedbackConstants.CLOCK_TICK
    }

    @Suppress("DEPRECATION")
    private fun vibrator(ctx: Context): Vibrator? =
        if (Build.VERSION.SDK_INT >= 31) (ctx.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        else ctx.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator

    fun beat(view: View, bpm: Double) = play(view, bpm, Core.prefs.string("pulse.strength")?.toIntOrNull() ?: 2)

    /** One lub-dub at a given strength (Settings' "Feel it" plays the one you're choosing). */
    fun play(view: View, bpm: Double, strength: Int) {
        val v = vibrator(view.context)
        if (v != null && v.hasVibrator() && v.hasAmplitudeControl()) {
            val (t, a) = waveform(bpm, strength)
            runCatching { v.vibrate(VibrationEffect.createWaveform(t, a, -1)) }
            return
        }
        val lub = lub(bpm, strength)
        view.performHapticFeedback(step(lub))
        main.postDelayed({ view.performHapticFeedback(step(lub * 0.6)) }, (gap(bpm) * 1000).toLong())
    }
}
