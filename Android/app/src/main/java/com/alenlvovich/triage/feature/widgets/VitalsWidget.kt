package com.alenlvovich.triage.feature.widgets

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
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
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.alenlvovich.triage.MainActivity
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Palette
import kotlin.math.min

/**
 * "Computer vitals" on the home screen (TriageWidgets.swift). One widget that reads like the iPhone's at every size:
 * 1×1 a CPU dial, a one-row strip, small (two tiles), medium (four), large (status, six tiles, busiest apps).
 * Long-press › Settings in Triage picks what each spot shows (Settings › Home screen widgets).
 */
class VitalsWidget : GlanceAppWidget() {
    companion object {
        val MINI = DpSize(48.dp, 48.dp)
        val STRIP = DpSize(110.dp, 40.dp)
        val SMALL = DpSize(110.dp, 110.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)
        val LARGE = DpSize(250.dp, 250.dp)
    }

    override val sizeMode = SizeMode.Responsive(setOf(MINI, STRIP, SMALL, MEDIUM, LARGE))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val snap by WidgetStore.snap.collectAsState()
            val config by WidgetStore.config.collectAsState()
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

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        Background.reschedule(context)
    }
}

/** The theme's colors for a widget ("Apple Pro" follows the phone's light or dark setting). */
private fun widgetPalette(context: Context, id: String): Palette {
    val night = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    return Core.theme.palette(id, night)
}

private fun Palette.tone(t: Tone): Color = when (t) { Tone.Accent -> accent; Tone.Good -> good; Tone.Heat -> heat; Tone.Warn -> warn }

@Composable
private fun Vitals(snap: WidgetSnap?, config: WidgetConfig) {
    val context = LocalContext.current
    val s = snap ?: WidgetSnap.sample
    val p = widgetPalette(context, s.themeID)
    val size = LocalSize.current
    val radius = min(p.radius, 16f).dp
    Box(
        GlanceModifier.fillMaxSize().background(p.bg).cornerRadius(radius).padding(if (size.width < 100.dp) 4.dp else 10.dp)
            .clickable(actionStartActivity<MainActivity>()),
    ) {
        when {
            snap == null -> Empty(p)
            size.height < 80.dp && size.width < 100.dp -> Mini(s, p)
            size.height < 80.dp -> Strip(s, p)
            size.width < 200.dp -> Grid(s, p, Readings.spots(config, 2, s), cols = 1)
            size.height < 200.dp -> Grid(s, p, Readings.spots(config, 4, s), cols = 2)
            else -> Large(s, p, config)
        }
    }
}

private fun style(p: Palette, size: Int, color: Color = p.text, bold: Boolean = false) = TextStyle(
    color = ColorProvider(color), fontSize = size.sp,
    fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal,
    fontFamily = if (p.mono) FontFamily.Monospace else null,
)

@Composable
private fun Empty(p: Palette) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically, horizontalAlignment = Alignment.CenterHorizontally) {
        Text("Triage", style = style(p, 13, p.accent, bold = true))
        Text("Connect to your computer in Triage to see it here.", style = style(p, 11, p.secondary), maxLines = 3)
    }
}

@Composable
private fun Header(s: WidgetSnap, p: Palette, compact: Boolean) {
    val now = System.currentTimeMillis() / 1000.0
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text("●", style = style(p, 8, if (s.fresh(now)) p.good else p.heat))
        Spacer(GlanceModifier.width(4.dp))
        Text(s.mac, style = style(p, 11, bold = true), maxLines = 1, modifier = GlanceModifier.defaultWeight())
        if (!compact || s.mac.length < 14) Text(Readings.age(s.t, now), style = style(p, 10, p.secondary), maxLines = 1)
    }
}

/** 1×1: the iPhone's round CPU gauge, as a number. */
@Composable
private fun Mini(s: WidgetSnap, p: Palette) {
    Column(GlanceModifier.fillMaxSize().background(p.card).cornerRadius(min(p.radius, 12f).dp),
        verticalAlignment = Alignment.CenterVertically, horizontalAlignment = Alignment.CenterHorizontally) {
        Text("CPU", style = style(p, 9, p.secondary, bold = true))
        Text("${s.cpu.toInt()}", style = style(p, 18, p.tone(Readings.tone(Metric.Cpu, s)), bold = true))
    }
}

/** One row: the iPhone's lock-screen rectangle. */
@Composable
private fun Strip(s: WidgetSnap, p: Palette) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
        Header(s, p, compact = true)
        Text(Readings.strip(s), style = style(p, 11, p.secondary), maxLines = 1)
    }
}

/** Small: two tiles stacked. Medium: four, two by two. */
@Composable
private fun Grid(s: WidgetSnap, p: Palette, spots: List<Metric>, cols: Int) {
    Column(GlanceModifier.fillMaxSize()) {
        Header(s, p, compact = cols == 1)
        Spacer(GlanceModifier.height(6.dp))
        Tiles(s, p, spots, cols)
    }
}

@Composable
private fun Large(s: WidgetSnap, p: Palette, c: WidgetConfig) {
    Column(GlanceModifier.fillMaxSize()) {
        Header(s, p, compact = false)
        val st = s.status
        if (c.status && st != null) {
            Spacer(GlanceModifier.height(4.dp))
            Text(st, style = style(p, 11, p.accent, bold = true), maxLines = 1)
        }
        Spacer(GlanceModifier.height(6.dp))
        Tiles(s, p, Readings.spots(c, 6, s), 2)
        if (c.apps && s.top.isNotEmpty()) {
            Spacer(GlanceModifier.height(6.dp))
            Column(GlanceModifier.fillMaxWidth().background(p.card).cornerRadius(min(p.radius, 12f).dp).padding(8.dp)) {
                Text("BUSIEST APPS", style = style(p, 9, p.accent, bold = true))
                for (a in s.top.take(3)) Row(GlanceModifier.fillMaxWidth()) {
                    Text(a.name, style = style(p, 11), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                    Text("${a.cpu.toInt()}%", style = style(p, 11, p.secondary))
                }
            }
        }
    }
}

@Composable
private fun Tiles(s: WidgetSnap, p: Palette, spots: List<Metric>, cols: Int) = Column(GlanceModifier.fillMaxWidth()) {
    // its own column: Glance draws at most 10 children per row or column
    for ((i, row) in spots.chunked(cols).withIndex()) {
        if (i > 0) Spacer(GlanceModifier.height(6.dp))
        Row(GlanceModifier.fillMaxWidth()) {
            for ((j, m) in row.withIndex()) {
                if (j > 0) Spacer(GlanceModifier.width(6.dp))
                Tile(s, p, m, GlanceModifier.defaultWeight())
            }
            // an odd last tile keeps its column's width
            if (row.size < cols) { Spacer(GlanceModifier.width(6.dp)); Spacer(GlanceModifier.defaultWeight()) }
        }
    }
}

/** One reading, drawn like the app's cards: label, value and unit, a thin bar when it's a share of something. */
@Composable
private fun Tile(s: WidgetSnap, p: Palette, m: Metric, modifier: GlanceModifier) {
    val tint = p.tone(Readings.tone(m, s))
    Column(modifier.background(p.card).cornerRadius(min(p.radius, 12f).dp).padding(horizontal = 8.dp, vertical = 6.dp)) {
        Text(Readings.title(m), style = style(p, 9, tint, bold = true), maxLines = 1)
        Row(verticalAlignment = Alignment.Bottom) {
            Text(Readings.value(m, s), style = style(p, 17, bold = true), maxLines = 1)
            Text(Readings.unit(m, s), style = style(p, 10, p.secondary, bold = true), maxLines = 1)
        }
        Readings.fraction(m, s)?.let { f ->
            Spacer(GlanceModifier.height(3.dp))
            LinearProgressIndicator(
                progress = f.toFloat(), modifier = GlanceModifier.fillMaxWidth().height(3.dp),
                color = ColorProvider(tint), backgroundColor = ColorProvider(tint.copy(alpha = 0.2f)),
            )
        }
    }
}
