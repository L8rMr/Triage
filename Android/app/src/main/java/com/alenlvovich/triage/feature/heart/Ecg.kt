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
import kotlin.random.Random

/**
 * A bedside-monitor trace (ECGEngine in HeartScreen.swift): the beat timeline integrates bpm over time (so speeding up
 * never jumps), each beat is a Gaussian PQRST complex with Bazett-scaled QT, and a sweep erases ahead of the pen like
 * a real phosphor screen.
 */
class EcgEngine(columns: Int = 600, private val random: Random = Random.Default) {
    var phase = 0.0                     // position inside the current beat, 0..1
    var shownBpm = 60.0                 // eased toward the computer's reading
    var samples = DoubleArray(columns)  // one per column, written by the sweep
    var cursor = 0.0                    // sweep position in columns
    private var last: Long? = null
    /** Called once per beat (the pulse in your hand). */
    var onBeat: ((Double) -> Unit)? = null

    /** Move the sweep on to [nowMs]. */
    fun advance(nowMs: Long, bpm: Double, columns: Int, flat: Boolean) {
        if (samples.size != columns) { samples = DoubleArray(max(columns, 2)); cursor = 0.0 }
        val dt = min(max((nowMs - (last ?: nowMs)) / 1000.0, 0.0), 0.1)
        last = nowMs
        // ~4 s for 60→160 bpm: the heart climbs gradually
        shownBpm += (max(bpm, 30.0) - shownBpm) * min(1.0, dt * 0.9)
        val colsPerSec = samples.size / SECONDS_ACROSS
        var steps = dt * colsPerSec
        val perStep = 1 / colsPerSec
        while (steps > 0) {
            val s = min(steps, 1.0)
            val beatLen = 60 / shownBpm
            val from = phase; val width = perStep / beatLen
            phase += s * perStep / beatLen
            val i = cursor.toInt() % samples.size
            samples[i] = if (flat) jitter() else column(from - (cursor - kotlin.math.floor(cursor)) * width, width, shownBpm) + jitter()
            if (phase >= 1) {
                phase -= 1
                if (!flat) onBeat?.invoke(shownBpm)
            }
            cursor += s
            if (cursor >= samples.size) cursor -= samples.size
            steps -= s
        }
    }

    private fun jitter() = random.nextDouble(-0.012, 0.012)

    companion object {
        const val SECONDS_ACROSS = 4.0

        fun g(x: Double, mu: Double, sigma: Double, a: Double) = a * exp(-((x - mu) * (x - mu)) / (2 * sigma * sigma))

        /** One heartbeat. Faster hearts shorten the QT interval (Bazett), so T creeps toward QRS. */
        fun pqrst(p: Double, bpm: Double): Double {
            val rr = 60 / bpm
            val qtScale = sqrt(rr)          // QT ∝ √RR
            val tPos = 0.30 + 0.24 * qtScale
            return g(p, 0.14, 0.022, 0.10) +
                g(p, 0.265, 0.007, -0.12) +
                g(p, 0.29, 0.008, 1.0) +
                g(p, 0.315, 0.009, -0.24) +
                g(p, tPos, 0.045 * qtScale, 0.28)
        }

        /** One column of the trace, from the moment it starts and how much of a beat it covers. The spike is thinner than a
         *  column, so columns are counted from its tip: every beat is drawn the same, with one sharp point. */
        fun column(start: Double, width: Double, bpm: Double): Double {
            val tip = 0.29
            val p = tip + kotlin.math.floor((start + width - tip) / width + 1e-6) * width
            return pqrst(p - kotlin.math.floor(p), bpm)
        }

        /** A still strip of the current rhythm (Reduce Motion). */
        fun still(columns: Int, bpm: Double, flat: Boolean): DoubleArray {
            val beat = 60 / max(if (flat) 60.0 else bpm, 30.0)
            return DoubleArray(columns) { i ->
                if (flat) 0.0 else {
                    val t = i.toDouble() / columns * SECONDS_ACROSS
                    val a = (t % beat) / beat; column(a, SECONDS_ACROSS / columns / beat, bpm)
                }
            }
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
        // 30 frames a second is plenty for a 4-second sweep, and spares the battery on 120 Hz screens
        LaunchedEffect(Unit) {
            var lastDraw = 0L
            while (true) withFrameMillis { t -> if (t - lastDraw >= 33) { lastDraw = t; frame = t } }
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
        val cols = max((size.width / 2.dp.toPx()).toInt(), 60)
        if (still) {
            draw(EcgEngine.still(cols, bpm, flat), null, color, p.glow, p.card, plain)
        } else {
            engine.advance(frame, if (flat) 60.0 else bpm, cols, flat)
            draw(engine.samples, engine.cursor.toInt(), color, p.glow, p.card, plain)
        }
    }
}

private fun DrawScope.draw(samples: DoubleArray, cursor: Int?, color: Color, glow: Boolean, card: Color, plain: Boolean = false) {
    val cols = samples.size
    if (cols < 2) return
    val step = size.width / (cols - 1)
    val mid = size.height * 0.62f
    val amp = size.height * 0.5f
    val gap = 10                         // erased columns ahead of the pen

    // faint grid, like monitor paper
    val cell = 24.dp.toPx()
    var x = if (plain) size.width + 1 else 0f          // Home's line runs on the page itself
    while (x <= size.width) { drawLine(color.copy(alpha = 0.06f), Offset(x, 0f), Offset(x, size.height), 0.5f); x += cell }
    var y = if (plain) size.height + 1 else 0f
    while (y <= size.height) { drawLine(color.copy(alpha = 0.06f), Offset(0f, y), Offset(size.width, y), 0.5f); y += cell }

    val path = Path()
    var pen = false
    for (i in 0 until cols) {
        if (cursor != null) {
            val ahead = (i - cursor + cols) % cols
            if (ahead in 1..gap) { pen = false; continue }
        }
        val px = i * step
        val py = mid - samples[i].toFloat() * amp
        if (pen) path.lineTo(px, py) else { path.moveTo(px, py); pen = true }
    }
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
    if (cursor != null) {
        val head = Offset((cursor % cols) * step, mid - samples[max(cursor - 1, 0) % cols].toFloat() * amp)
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
