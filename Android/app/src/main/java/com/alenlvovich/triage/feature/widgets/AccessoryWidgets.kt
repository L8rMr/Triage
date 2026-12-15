package com.alenlvovich.triage.feature.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import kotlin.math.min

// The iPhone's lock-screen widgets (.accessoryCircular and .accessoryRectangular in TriageWidgets.swift). Android has
// no lock-screen widgets, so each is a small home-screen widget drawn the lock screen's way: white on a frosted plate,
// whatever the theme.

/** The lock screen's white, and its secondary (SwiftUI's .secondary on a vibrant background). */
private val LockText = Color.White
private val LockSecondary = Color.White.copy(alpha = 0.6f)
/** The frosted plate a lock-screen widget sits on, so it reads on any wallpaper. */
private val LockPlate = Color.Black.copy(alpha = 0.35f)

/**
 * CPU as a ring with the number in the middle and the chip in the gap at the bottom (Gauge, .accessoryCircular).
 * [plate]: draw the round plate under it.
 */
@Composable
internal fun Gauge(s: WidgetSnap, fg: Color, redacted: Boolean, ring: Dp, plate: Color? = null) {
    val context = LocalContext.current
    Box(GlanceModifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Image(ImageProvider(Glyphs.ring(context, if (redacted) 0.0 else Readings.gauge(s), fg, ring.value, plate)),
            contentDescription = "CPU ${Readings.gaugeValue(s)}%", modifier = GlanceModifier.size(ring))
        Box(GlanceModifier.size(ring), contentAlignment = Alignment.Center) {
            Words(Readings.gaugeValue(s), ring.value * 0.3f, fg, redacted, bold = true)
        }
        Box(GlanceModifier.size(ring).padding(bottom = ring * 0.06f), contentAlignment = Alignment.BottomCenter) {
            Icon(Glyph.Cpu, fg, ring * 0.22f, redacted)
        }
    }
}

/** 1×1: the lock-screen circle. */
class GaugeWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val snap by WidgetStore.snap.collectAsState()
            val s = snap ?: WidgetSnap.sample
            val size = LocalSize.current
            val ring = (min(size.width.value, size.height.value) - 4f).coerceIn(36f, 120f).dp
            Box(GlanceModifier.fillMaxSize().appWidgetBackground().clickable(openAction(LocalContext.current, snap?.mac)),
                contentAlignment = Alignment.Center) {
                Gauge(s, LockText, snap == null, ring, LockPlate)
            }
        }
    }
}

/** 2×1: the lock-screen rectangle: the computer, CPU and memory, free space. */
class LineWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val snap by WidgetStore.snap.collectAsState()
            val s = snap ?: WidgetSnap.sample
            val redacted = snap == null
            val width = LocalSize.current.width.value
            Column(
                GlanceModifier.fillMaxSize().appWidgetBackground().background(LockPlate).widgetCorners()
                    .padding(horizontal = 12.dp, vertical = 6.dp).clickable(openAction(LocalContext.current, snap?.mac)),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Glyph.Laptop, LockText, 13.dp, redacted)
                    Spacer(GlanceModifier.width(4.dp))
                    Words(Readings.fitName(s.mac, width - 24f - 17f), Type.CAPTION.toFloat(), LockText, redacted, semibold = true)
                }
                Spacer(GlanceModifier.height(2.dp))
                Words(Readings.lockLine(s), Type.CAPTION.toFloat(), LockText, redacted)
                Spacer(GlanceModifier.height(2.dp))
                Words(Readings.lockFree(s), Type.CAPTION2.toFloat(), LockSecondary, redacted)
            }
        }
    }
}

class GaugeWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = GaugeWidget()
    override fun onEnabled(context: Context) { super.onEnabled(context); Background.reschedule(context) }
    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { WidgetStore.forget(it) }
        Background.reschedule(context)
    }
    override fun onDisabled(context: Context) { super.onDisabled(context); Background.reschedule(context) }
}

class LineWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = LineWidget()
    override fun onEnabled(context: Context) { super.onEnabled(context); Background.reschedule(context) }
    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { WidgetStore.forget(it) }
        Background.reschedule(context)
    }
    override fun onDisabled(context: Context) { super.onDisabled(context); Background.reschedule(context) }
}
