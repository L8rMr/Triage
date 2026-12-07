package com.alenlvovich.triage.feature.widgets

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Palette
import kotlin.math.min

/**
 * "Computer vitals" on the home screen (TriageWidgets.swift), drawn the iPhone's way at each size: small (two tiles),
 * medium (four, two by two), large (status line, six tiles, busiest apps). Each widget has its own choice of what
 * each spot shows (long-press › Widget settings, the iPhone's Edit Widget). The lock-screen circle and rectangle are
 * their own widgets (GaugeWidget, LineWidget).
 */
class VitalsWidget : GlanceAppWidget() {
    companion object {
        // the sizes a launcher squeezes it into, then the iPhone's three
        val MINI = DpSize(48.dp, 48.dp)
        val STRIP = DpSize(110.dp, 40.dp)
        val SMALL = DpSize(140.dp, 150.dp)
        val MEDIUM = DpSize(250.dp, 150.dp)
        val LARGE = DpSize(250.dp, 300.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(MINI, STRIP, SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val widget = runCatching { GlanceAppWidgetManager(context).getAppWidgetId(id) }.getOrDefault(AppWidgetManager.INVALID_APPWIDGET_ID)
        provideContent {
            val snap by WidgetStore.snap.collectAsState()
            val own by WidgetStore.configs.collectAsState()
            val shared by WidgetStore.config.collectAsState()
            val config = own[widget] ?: if (widget == AppWidgetManager.INVALID_APPWIDGET_ID) shared else WidgetStore.config(widget)
            Vitals(snap, config)
        }
    }
}

class VitalsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = VitalsWidget()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        Background.reschedule(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { WidgetStore.forget(it) }
        Background.reschedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        Background.reschedule(context)
    }
}

// MARK: shared pieces (the lock-screen widgets use them too)

/**
 * The theme's colors for a widget. Every theme but "Apple Pro" has its own light or dark look; Apple Pro follows the
 * phone, like its system colors do on the iPhone. Android's dynamic (wallpaper) color is never used.
 */
internal fun widgetPalette(context: Context, id: String): Palette {
    val night = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    return Core.theme.palette(id, night)
}

internal fun Palette.tone(t: Tone): Color = when (t) { Tone.Accent -> accent; Tone.Good -> good; Tone.Heat -> heat; Tone.Warn -> warn }

/** A tap opens Triage on Home, on the computer the widget shows (the iPhone's widgetURL triage://home). */
internal fun openAction(context: Context, computer: String?): Action =
    actionStartActivity(Intent(context, WidgetOpenActivity::class.java).apply { computer?.let { putExtra(WidgetOpenActivity.EXTRA_COMPUTER, it) } })

/** The system's widget corner (Android 12+), the iPhone's continuous corner elsewhere. */
internal fun GlanceModifier.widgetCorners(): GlanceModifier =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) cornerRadius(android.R.dimen.system_app_widget_background_radius) else cornerRadius(22.dp)

/** SwiftUI's .caption2 (11), .caption (12) and the tile number (18). */
internal object Type { const val CAPTION2 = 11; const val CAPTION = 12; const val VALUE = 18 }

/**
 * One line of text. [redacted] is SwiftUI's .redacted(reason: .placeholder): before the first reading the widget shows
 * the sample's shape with the words hidden under soft bars.
 */
@Composable
internal fun Words(
    text: String, size: Float, color: Color, redacted: Boolean, modifier: GlanceModifier = GlanceModifier,
    bold: Boolean = false, semibold: Boolean = false, mono: Boolean = false, maxLines: Int = 1,
) {
    val style = TextStyle(
        color = ColorProvider(if (redacted) Color.Transparent else color), fontSize = size.sp,
        fontWeight = if (bold) FontWeight.Bold else if (semibold) FontWeight.Medium else FontWeight.Normal,
        fontFamily = if (mono) FontFamily.Monospace else null,
    )
    val m = if (redacted) modifier.background(color.copy(alpha = color.alpha * 0.22f)).cornerRadius(4.dp) else modifier
    Text(text, style = style, maxLines = maxLines, modifier = m)
}

@Composable
internal fun Icon(g: Glyph, color: Color, size: Dp, redacted: Boolean) {
    val context = LocalContext.current
    val c = if (redacted) color.copy(alpha = color.alpha * 0.22f) else color
    Image(ImageProvider(Glyphs.bitmap(context, if (redacted) Glyph.Circle else g, c, size.value)), contentDescription = null,
        modifier = GlanceModifier.size(size))
}

// MARK: the widget

@Composable
private fun Vitals(snap: WidgetSnap?, config: WidgetConfig) {
    val context = LocalContext.current
    val s = snap ?: WidgetSnap.sample
    val redacted = snap == null
    val p = widgetPalette(context, s.themeID)
    val size = LocalSize.current
    val tiny = size.height < 80.dp
    Box(
        GlanceModifier.fillMaxSize().appWidgetBackground().background(p.bg).widgetCorners()
            .padding(if (size.width < 100.dp) 4.dp else if (tiny) 10.dp else 14.dp)
            .clickable(openAction(context, snap?.mac)),
    ) {
        when {
            tiny && size.width < 100.dp -> Mini(s, p, redacted)
            tiny -> Strip(s, p, redacted, size.width)
            size.width < 200.dp -> Grid(s, p, Readings.spots(config, 2, s), cols = 1, size.width, redacted)
            size.height < 250.dp -> Grid(s, p, Readings.spots(config, 4, s), cols = 2, size.width, redacted)
            else -> Large(s, p, config, size.width, redacted)
        }
    }
}

/** Laptop, name, the dot (green: connected and fresh; amber: not), then how long ago. */
@Composable
private fun Header(s: WidgetSnap, p: Palette, compact: Boolean, width: Dp, redacted: Boolean) {
    val now = System.currentTimeMillis() / 1000.0
    val age = Readings.relative(if (redacted) 0.0 else s.t, now, compact)
    // room for the name: the width less the padding, icon, dot, gaps and the time (48 or 90 points at most on the iPhone)
    val timeRoom = min(if (compact) 48f else 90f, age.length * 6.2f)
    val room = width.value - 28f - 12f - 5f - 15f - timeRoom
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Icon(Glyph.Laptop, p.accent, 12.dp, redacted)
        Spacer(GlanceModifier.width(5.dp))
        Words(Readings.fitName(s.mac, room), Type.CAPTION2.toFloat(), p.text, redacted, bold = true)
        Spacer(GlanceModifier.width(5.dp))
        Box(GlanceModifier.size(5.dp).background(if (s.fresh(now) || redacted) p.good else p.heat).cornerRadius(2.5.dp)) {}
        Spacer(GlanceModifier.defaultWeight())
        if (age.isNotEmpty()) Words(age, Type.CAPTION2.toFloat(), p.secondary, redacted)
    }
}

/** A launcher's 1×1: the lock-screen circle in the theme's colors. */
@Composable
private fun Mini(s: WidgetSnap, p: Palette, redacted: Boolean) {
    Gauge(s, p.text, redacted, 40.dp)
}

/** A launcher's one-row strip: the header and one line. */
@Composable
private fun Strip(s: WidgetSnap, p: Palette, redacted: Boolean, width: Dp) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
        Header(s, p, compact = true, width, redacted)
        Spacer(GlanceModifier.height(2.dp))
        Words(Readings.strip(s), Type.CAPTION2.toFloat(), p.secondary, redacted)
    }
}

/** Small: two tiles stacked. Medium: four, two by two. */
@Composable
private fun Grid(s: WidgetSnap, p: Palette, spots: List<Metric>, cols: Int, width: Dp, redacted: Boolean) {
    Column(GlanceModifier.fillMaxSize()) {
        Header(s, p, compact = cols == 1, width, redacted)
        Spacer(GlanceModifier.height(6.dp))
        Tiles(s, p, spots, cols, width, redacted)
    }
}

/** Large: the status line, six tiles, the busiest apps. */
@Composable
private fun Large(s: WidgetSnap, p: Palette, c: WidgetConfig, width: Dp, redacted: Boolean) {
    Column(GlanceModifier.fillMaxSize()) {
        Header(s, p, compact = false, width, redacted)
        val st = s.status
        if (c.status && st != null) {
            Spacer(GlanceModifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Glyph.Stethoscope, p.accent, 13.dp, redacted)
                Spacer(GlanceModifier.width(5.dp))
                Words(st, Type.CAPTION.toFloat(), p.accent, redacted, semibold = true)
            }
        }
        Spacer(GlanceModifier.height(8.dp))
        Tiles(s, p, Readings.spots(c, 6, s), 2, width, redacted)
        if (c.apps && s.top.isNotEmpty()) {
            Spacer(GlanceModifier.height(8.dp))
            Column(GlanceModifier.fillMaxWidth().background(p.card).cornerRadius(min(p.radius, 12f).dp).padding(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Glyph.Flame, p.accent, 11.dp, redacted)
                    Spacer(GlanceModifier.width(4.dp))
                    Words("BUSIEST APPS", Type.CAPTION2.toFloat(), p.accent, redacted, bold = true)
                }
                for (a in s.top.take(3)) {
                    Spacer(GlanceModifier.height(4.dp))
                    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Icon(Glyph.App, p.secondary, 11.dp, redacted)
                        Spacer(GlanceModifier.width(6.dp))
                        Words(a.name, Type.CAPTION.toFloat(), p.text, redacted, modifier = GlanceModifier.defaultWeight())
                        Words(Readings.appCpu(a), Type.CAPTION.toFloat(), p.secondary, redacted, mono = true)
                    }
                }
            }
        }
    }
}

@Composable
private fun Tiles(s: WidgetSnap, p: Palette, spots: List<Metric>, cols: Int, width: Dp, redacted: Boolean) = Column(GlanceModifier.fillMaxWidth()) {
    val tileWidth = (width.value - 28f - 6f * (cols - 1)) / cols
    // its own column: Glance draws at most 10 children per row or column
    for ((i, row) in spots.chunked(cols).withIndex()) {
        if (i > 0) Spacer(GlanceModifier.height(6.dp))
        Row(GlanceModifier.fillMaxWidth()) {
            for ((j, m) in row.withIndex()) {
                if (j > 0) Spacer(GlanceModifier.width(6.dp))
                Tile(s, p, m, tileWidth, redacted, GlanceModifier.defaultWeight())
            }
            // an odd last tile keeps its column's width
            if (row.size < cols) { Spacer(GlanceModifier.width(6.dp)); Spacer(GlanceModifier.defaultWeight()) }
        }
    }
}

/**
 * One reading, drawn like the app's cards: icon and label, value and unit, a thin bar when it's a share of something,
 * on the theme's card with its hairline edge.
 */
@Composable
private fun Tile(s: WidgetSnap, p: Palette, m: Metric, tileWidth: Float, redacted: Boolean, modifier: GlanceModifier) {
    val tint = p.tone(Readings.tone(m, s))
    val r = min(p.radius, 12f)
    val value = Readings.value(m, s)
    val unit = Readings.unit(m, s)
    // the hairline: the stroke color showing half a point around the card
    Box(modifier.background(p.stroke).cornerRadius(r.dp).padding(0.5.dp)) {
        Column(GlanceModifier.fillMaxWidth().background(p.card).cornerRadius(r.dp).padding(horizontal = 8.dp, vertical = 6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Readings.glyph(m, s), tint, 11.dp, redacted)
                Spacer(GlanceModifier.width(4.dp))
                Words(Readings.title(m), Type.CAPTION2.toFloat(), p.secondary, redacted, bold = true)
            }
            Spacer(GlanceModifier.height(3.dp))
            Row(verticalAlignment = Alignment.Bottom) {
                Words(value, Readings.valueSize(value, unit, tileWidth, p.mono), p.text, redacted, bold = true, mono = p.mono)
                if (unit.isNotEmpty()) Words(unit, Type.CAPTION2.toFloat(), p.secondary, redacted, semibold = true,
                    modifier = GlanceModifier.padding(start = 2.dp, bottom = 2.dp))
            }
            Readings.fraction(m, s)?.let { f ->
                Spacer(GlanceModifier.height(3.dp))
                LinearProgressIndicator(
                    progress = f.toFloat().coerceAtLeast(0.02f), modifier = GlanceModifier.fillMaxWidth().height(3.dp),
                    color = ColorProvider(tint), backgroundColor = ColorProvider(tint.copy(alpha = 0.2f)),
                )
            }
        }
    }
}
