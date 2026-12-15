package com.alenlvovich.triage.feature.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.util.LruCache
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Battery5Bar
import androidx.compose.material.icons.filled.BatteryChargingFull
import androidx.compose.material.icons.filled.Circle
import androidx.compose.material.icons.filled.DeveloperBoard
import androidx.compose.material.icons.filled.HealthAndSafety
import androidx.compose.material.icons.filled.Laptop
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.Thermostat
import androidx.compose.material.icons.outlined.CropSquare
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.graphics.vector.VectorGroup
import androidx.compose.ui.graphics.vector.VectorPath
import kotlin.math.roundToInt

/**
 * The iPhone widget's SF Symbols, drawn for Glance. A widget can only show resources or bitmaps, so the nearest Material
 * icon (the same ones the app's screens use) is painted into a small bitmap in the reading's color.
 */
object Glyphs {
    fun vector(g: Glyph): ImageVector = when (g) {
        Glyph.Laptop -> Icons.Filled.Laptop
        Glyph.Cpu -> Icons.Filled.DeveloperBoard
        Glyph.MemoryChip -> Icons.Filled.Memory
        Glyph.Drive -> Icons.Filled.Storage
        Glyph.Battery -> Icons.Filled.Battery5Bar
        Glyph.BatteryBolt -> Icons.Filled.BatteryChargingFull
        Glyph.UpDown -> Icons.Filled.SwapVert
        Glyph.Stethoscope -> Icons.Filled.HealthAndSafety
        Glyph.Clock -> Icons.Filled.Schedule
        Glyph.Flame -> Icons.Filled.LocalFireDepartment
        Glyph.Thermometer -> Icons.Filled.Thermostat
        Glyph.Ecg -> Icons.Filled.MonitorHeart
        Glyph.App -> Icons.Outlined.CropSquare
        Glyph.Circle -> Icons.Filled.Circle
    }

    private val cache = LruCache<String, Bitmap>(96)

    private fun px(context: Context, dp: Float) = (dp * context.resources.displayMetrics.density).roundToInt().coerceAtLeast(1)

    /** [g] at [dp] in [color]. */
    fun bitmap(context: Context, g: Glyph, color: Color, dp: Float): Bitmap {
        val px = px(context, dp)
        val key = "$g/${color.toArgb()}/$px"
        cache.get(key)?.let { return it }
        val v = vector(g)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(px / v.viewportWidth, px / v.viewportHeight)
        draw(c, v.root, color)
        cache.put(key, bmp)
        return bmp
    }

    private fun draw(c: Canvas, group: VectorGroup, color: Color) {
        c.save()
        c.translate(group.translationX, group.translationY)
        for (node in group) when (node) {
            is VectorGroup -> draw(c, node, color)
            is VectorPath -> {
                val path = PathParser().addPathNodes(node.pathData).toPath().asAndroidPath()
                path.fillType = if (node.pathFillType == PathFillType.EvenOdd) android.graphics.Path.FillType.EVEN_ODD
                    else android.graphics.Path.FillType.WINDING
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.FILL
                    this.color = color.copy(alpha = color.alpha * node.fillAlpha).toArgb()
                }
                c.drawPath(path, paint)
            }
        }
        c.restore()
    }

    /**
     * The lock-screen circle's ring (Gauge, .accessoryCircular): an open ring with the gap at the bottom, the track
     * faint and the share of CPU solid. [backing]: the round plate it sits on (the lock screen's frosted circle).
     */
    fun ring(context: Context, fraction: Double, color: Color, dp: Float, backing: Color? = null): Bitmap {
        val px = px(context, dp)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        backing?.let { c.drawCircle(px / 2f, px / 2f, px / 2f, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = it.toArgb() }) }
        val w = px * 0.085f
        val inset = w / 2 + 1 + (if (backing != null) px * 0.08f else 0f)
        val r = RectF(inset, inset, px - inset, px - inset)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = w; strokeCap = Paint.Cap.ROUND }
        paint.color = color.copy(alpha = color.alpha * 0.3f).toArgb()
        c.drawArc(r, 135f, 270f, false, paint)
        val f = fraction.coerceIn(0.0, 1.0).toFloat()
        if (f > 0f) {
            paint.color = color.toArgb()
            c.drawArc(r, 135f, 270f * f, false, paint)
        }
        return bmp
    }
}
