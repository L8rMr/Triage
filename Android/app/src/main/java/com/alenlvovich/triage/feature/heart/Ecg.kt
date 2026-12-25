package com.alenlvovich.triage.feature.heart

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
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
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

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

    fun advance(nowMs: Long, target: Double, flat: Boolean) {
        val dt = ((nowMs - (last ?: nowMs)) / 1000.0).coerceIn(0.0, 0.25)
        last = nowMs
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
                val gap = rr * (1 + kotlin.math.sin(breath * 2 * Math.PI / 4.5) * 0.02)                    // breathing, and no more than that
                beats.add(Beat(max((beats.lastOrNull()?.t ?: -9.0) + gap, now + 0.3), rr))
            }
            for (x in beats) if (x.t > was && x.t <= now) onBeat?.invoke(bpm)
        }
        beats.removeAll { it.t < now - SPAN - 1 }
    }

    /** Lead II, from smooth bumps around each spike. The faster the heart, the closer the last bump tucks in (Bazett). */
    fun signal(t: Double): Double {
        var v = 0.012 * kotlin.math.sin(t * 2 * Math.PI / 6.5)
        for (b in beats) {
            if (b.t <= t - 0.75 || b.t >= t + 0.3) continue
            val d = t - b.t; val qt = 0.40 * sqrt(b.rr); val pr = 0.12 + 0.05 * min(b.rr, 1.2) / 1.2
            v += g(d, -pr, 0.024, 0.11) + g(d, -0.032, 0.009, -0.11) + g(d, 0.0, 0.011, 1.0) + g(d, 0.032, 0.011, -0.24) + g(d, qt * 0.66, qt * 0.12, 0.28)
        }
        return v
    }

    /** The line between two moments: a point every [every] seconds, and one exactly on each tip, up and down. */
    fun line(from: Double, to: Double, every: Double, point: (Double, Double) -> Unit) {
        if (to <= from) return
        val tips = beats.flatMap { listOf(it.t - 0.032, it.t, it.t + 0.032) }.filter { it > from && it < to }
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
        private fun g(x: Double, mu: Double, s: Double, a: Double): Double { val z = (x - mu) / s; return a * exp(-0.5 * z * z) }

        /** A still strip of this rhythm (Reduce Motion). */
        fun still(bpm: Double, flat: Boolean) = EcgEngine().apply {
            this.bpm = rate(bpm); now = SPAN
            if (!flat) { var t = 0.35; while (t < SPAN + 1) { beats.add(Beat(t, 60 / this.bpm)); t += 60 / this.bpm } }
        }
    }
}

/** Android's "Remove animations" (the closest thing to Reduce Motion). */
fun reduceMotion(ctx: Context): Boolean =
    Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

/** The trace. [haptics]: feel each beat (lub-dub). [flat]: no signal. */
@Composable
fun EcgView(bpm: Double, color: Color, modifier: Modifier = Modifier, flat: Boolean = false, haptics: Boolean = false, plain: Boolean = false) {
    val ctx = LocalContext.current
    val view = LocalView.current
    val p = Triage.palette
    val still = remember { reduceMotion(ctx) }
    val engine = remember { EcgEngine() }
    var frame by remember { mutableLongStateOf(0L) }
    engine.onBeat = if (haptics && !flat) { b -> HeartHaptics.beat(view, b) } else null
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
    val label = if (flat) "Flat line" else "Heart rate ${bpm.toInt()} beats per minute"
    Canvas(modifier.semantics { contentDescription = label }) {
        if (still) draw(EcgEngine.still(bpm, flat), false, color, p.glow, p.card, plain)
        else { engine.advance(frame, bpm, flat); draw(engine, true, color, p.glow, p.card, plain) }
    }
}

private fun DrawScope.draw(e: EcgEngine, moving: Boolean, color: Color, glow: Boolean, card: Color, plain: Boolean) {
    val w = size.width; val h = size.height
    if (w < 4 || h < 4) return
    val span = EcgEngine.SPAN
    val mid = h * 0.62f; val amp = h * 0.52f
    val pass = if (moving) kotlin.math.floor(e.now / span) * span else 0.0
    val pen = if (moving) (e.now - pass) / span else 1.0
    val gap = 0.055
    val every = span / w * 1.5                        // finer than two of the screen's dots

    // faint grid, like monitor paper (Home's line runs on the page itself)
    if (!plain) {
        val cell = 24.dp.toPx()
        var x = 0f; while (x <= w) { drawLine(color.copy(alpha = 0.06f), Offset(x, 0f), Offset(x, h), 0.5f); x += cell }
        var y = 0f; while (y <= h) { drawLine(color.copy(alpha = 0.06f), Offset(0f, y), Offset(w, y), 0.5f); y += cell }
    }

    val path = Path()
    fun add(from: Double, to: Double, start: Double) {
        var first = true
        e.line(from, to, every) { t, v ->
            val px = ((t - start) / span * w).toFloat(); val py = mid - v.toFloat() * amp
            if (first) { path.moveTo(px, py); first = false } else path.lineTo(px, py)
        }
    }
    add(pass, pass + pen * span, pass)                                                     // this pass, up to the pen
    if (pen + gap < 1) add(pass - span + (pen + gap) * span, pass, pass - span)            // the last one, ahead of it
    // glow only where the theme glows (Triage, Phosphor), then the bright line
    if (glow) {
        val paint = android.graphics.Paint().apply {
            isAntiAlias = true; style = android.graphics.Paint.Style.STROKE; strokeWidth = 4.dp.toPx()
            strokeCap = android.graphics.Paint.Cap.ROUND; strokeJoin = android.graphics.Paint.Join.ROUND
            this.color = android.graphics.Color.argb((0.7f * 255).toInt(), (color.red * 255).toInt(), (color.green * 255).toInt(), (color.blue * 255).toInt())
            maskFilter = android.graphics.BlurMaskFilter(6.dp.toPx(), android.graphics.BlurMaskFilter.Blur.NORMAL)
        }
        drawContext.canvas.nativeCanvas.drawPath(path.asAndroidPath(), paint)
    }
    drawPath(path, color, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    // the pen head: card-colored with a ring in the trace color, so it shows on light themes too
    if (moving && !plain) {
        val head = Offset((pen * w).toFloat(), mid - e.signal(e.now).toFloat() * amp)
        drawCircle(card, 3.dp.toPx(), head)
        drawCircle(color, 3.dp.toPx(), head, style = Stroke(1.5.dp.toPx()))
    }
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
