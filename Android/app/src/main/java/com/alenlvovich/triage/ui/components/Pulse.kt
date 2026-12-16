package com.alenlvovich.triage.ui.components

import androidx.compose.animation.core.withInfiniteAnimationFrameMillis
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import kotlin.math.exp

/**
 * The bedside-monitor sweep from the Mac and iPhone apps: a write head draws the new beat over the old one,
 * with a small gap erased ahead of it. [bpm] 0 draws a flat line (no computer yet).
 */
@Composable
fun Pulse(bpm: Float, color: Color, modifier: Modifier = Modifier) {
    var t by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) {
        val start = withInfiniteAnimationFrameMillis { it }
        while (true) withInfiniteAnimationFrameMillis { t = (it - start) / 1000f }
    }
    val span = 3f                                  // seconds across the screen
    Canvas(modifier) {
        val w = size.width; val h = size.height; val mid = h * 0.55f
        val rr = if (bpm > 0) 60f / bpm else 0f
        fun g(x: Float, mu: Float, s: Float) = exp(-((x - mu) * (x - mu)) / (2 * s * s))
        // P, Q, R, S, T as Gaussians on a heartbeat's phase (0…1)
        fun signal(sec: Float): Float {
            if (rr <= 0f) return 0f
            val ph = (sec % rr) / rr
            return 0.10f * g(ph, 0.18f, 0.025f) - 0.12f * g(ph, 0.36f, 0.010f) + 1.0f * g(ph, 0.39f, 0.012f) -
                0.25f * g(ph, 0.42f, 0.012f) + 0.28f * g(ph, 0.62f, 0.045f)
        }
        val pass = (t / span).toInt()
        val head = (t % span) / span * w
        fun trace(passIndex: Int): Path = Path().apply {
            var x = 0f
            while (x <= w) {
                val sec = passIndex * span + x / w * span
                val y = mid - signal(sec) * h * 0.42f
                if (x == 0f) moveTo(x, y) else lineTo(x, y)
                x += 2f
            }
        }
        val stroke = Stroke(width = 3.5f, cap = StrokeCap.Round, join = StrokeJoin.Round)
        val gap = w * 0.06f
        clipRect(left = head + gap, right = w) { drawPath(trace(pass - 1), color.copy(alpha = 0.55f), style = stroke) }
        clipRect(left = 0f, right = head) { drawPath(trace(pass), color, style = stroke) }
        val sec = pass * span + head / w * span
        val y = mid - signal(sec) * h * 0.42f
        drawCircle(color.copy(alpha = 0.25f), radius = 14f, center = Offset(head, y))
        drawCircle(Color.White, radius = 6f, center = Offset(head, y))
    }
}
