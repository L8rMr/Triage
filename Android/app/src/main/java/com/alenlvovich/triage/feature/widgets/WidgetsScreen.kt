package com.alenlvovich.triage.feature.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.feature.settings.PickRow
import com.alenlvovich.triage.feature.settings.Section
import com.alenlvovich.triage.feature.settings.SwitchRow
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.readable
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/**
 * Home screen widgets: add one, pick what each spot shows (the iPhone's Edit Widget options), and see it as it is now.
 * Each widget keeps its own choice (WidgetConfigActivity); this one is what a new widget starts with.
 */
@Composable
fun WidgetsScreen(nav: NavHostController) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val config by WidgetStore.config.collectAsState()
    val live by WidgetStore.snap.collectAsState()
    val s = live ?: WidgetSnap.sample
    fun set(c: WidgetConfig) { WidgetStore.setConfig(c); Background.reschedule(ctx); WidgetFeed.reloadNow(ctx) }
    val wm = AppWidgetManager.getInstance(ctx)
    com.alenlvovich.triage.ui.nav.TitleBar("Widgets")
    ThemeBackdrop {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Column(Modifier.readable(), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Section("Computer vitals", "Your Mac or PC at a glance: small, medium, or large, plus the lock-screen circle (1×1) and line (2×1). Each widget has its own choice: long-press it › Widget settings. What you pick here is what a new one starts with.") {
                    Preview(s, config, if (live == null) "Sample: connect to see yours" else null)
                    if (wm.isRequestPinAppWidgetSupported) Button(onClick = {
                        wm.requestPinAppWidget(ComponentName(ctx, VitalsWidgetReceiver::class.java), null, null)
                    }, Modifier.fillMaxWidth()) {
                        Icon(Icons.Filled.Add, null); Spacer(Modifier.width(8.dp)); Text("Add to Home Screen")
                    } else Text("Long-press your home screen, tap Widgets, and find Triage.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                }
                ConfigRows(config, full = true) { set(it) }
                Background.lastCheck()?.let { (t, what) ->
                    Text("Last check: ${Readings.age(t, System.currentTimeMillis() / 1000.0)} ago${if (what.isNotEmpty()) " · $what" else ""}",
                        style = MaterialTheme.typography.labelSmall, color = p.secondary)
                }
            }
        }
    }
}

/**
 * The iPhone's Edit Widget options (VitalsConfig in TriageWidgets.swift), same order and wording. [full]: the vitals
 * widget's spots and switches; the lock-screen-style widgets only have the refresh.
 */
@Composable
internal fun ConfigRows(config: WidgetConfig, full: Boolean, set: (WidgetConfig) -> Unit) {
    if (full) Section("What each spot shows", "Small uses spots 1–2, medium 1–4, large 1–6.") {
        val names = Metric.entries.map { it to it.label }
        val where = listOf("Spot 1", "Spot 2", "Spot 3 (medium & large)", "Spot 4 (medium & large)", "Spot 5 (large)", "Spot 6 (large)")
        for ((i, m) in config.metrics.withIndex()) PickRow(where[i], names, m) { set(config.withSpot(i, it)) }
        SwitchRow("Show the status line (large)", config.status) { set(config.copy(status = it)) }
        SwitchRow("Show busiest apps (large)", config.apps) { set(config.copy(apps = it)) }
    }
    Section("Refresh when Triage is closed",
        "While Triage is open the widgets follow live. Closed, Android wakes Triage about this often to take a reading (15 minutes is the shortest it allows), and skips it while the battery is low. Battery saver pauses it unless the reading is over an hour old.") {
        val choices = WidgetConfig.refreshChoices.let { c -> if (c.any { it.first == config.refresh }) c else c + (config.refresh to "Only while Triage is open") }
        PickRow("Refresh", choices, config.refresh) { set(config.copy(refresh = it)) }
    }
}

/** The medium widget, drawn with the app's own pieces in the widget's theme. */
@Composable
internal fun Preview(s: WidgetSnap, c: WidgetConfig, caption: String?) {
    val w = widgetPalette(androidx.compose.ui.platform.LocalContext.current, s.themeID)      // the same colors the widget itself takes, light or dark
    val now = System.currentTimeMillis() / 1000.0
    Column(Modifier.fillMaxWidth().background(w.bg, RoundedCornerShape(16.dp)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Glyphs.vector(Glyph.Laptop), null, Modifier.size(12.dp), tint = w.accent)
            Spacer(Modifier.width(5.dp))
            Text(s.mac, Modifier.weight(1f, fill = false), fontSize = 11.sp, fontWeight = FontWeight.Bold, color = w.text, maxLines = 1)
            Spacer(Modifier.width(5.dp))
            Box(Modifier.size(5.dp).background(if (s.fresh(now) || s.t == 0.0) w.good else w.heat, CircleShape))
            Spacer(Modifier.weight(1f))
            Text(caption ?: Readings.relative(s.t, now), fontSize = 11.sp, color = w.secondary, maxLines = 1)
        }
        for (row in Readings.spots(c, 4, s).chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (m in row) PreviewTile(s, w, m, Modifier.weight(1f))
            if (row.size == 1) Spacer(Modifier.weight(1f))
        }
    }
}

@Composable
private fun PreviewTile(s: WidgetSnap, w: Palette, m: Metric, modifier: Modifier) {
    val tint = when (Readings.tone(m, s)) { Tone.Accent -> w.accent; Tone.Good -> w.good; Tone.Heat -> w.heat; Tone.Warn -> w.warn }
    Column(modifier.background(w.card, RoundedCornerShape(minOf(w.radius, 12f).dp)).padding(horizontal = 8.dp, vertical = 6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Glyphs.vector(Readings.glyph(m, s)), null, Modifier.size(11.dp), tint = tint)
            Spacer(Modifier.width(4.dp))
            Text(Readings.title(m), fontSize = 11.sp, fontWeight = FontWeight.Bold, color = w.secondary, maxLines = 1)
        }
        Row(verticalAlignment = Alignment.Bottom) {
            Text(Readings.value(m, s), fontSize = 18.sp, fontWeight = FontWeight.Bold, color = w.text, maxLines = 1,
                fontFamily = if (w.mono) FontFamily.Monospace else null)
            Text(Readings.unit(m, s), Modifier.padding(start = 2.dp, bottom = 2.dp), fontSize = 11.sp, fontWeight = FontWeight.Medium, color = w.secondary, maxLines = 1)
        }
        Readings.fraction(m, s)?.let { f ->
            Spacer(Modifier.height(3.dp))
            Box(Modifier.fillMaxWidth().height(3.dp).background(tint.copy(alpha = 0.2f), RoundedCornerShape(2.dp))) {
                Box(Modifier.fillMaxWidth(f.toFloat().coerceAtLeast(0.02f)).height(3.dp).background(tint, RoundedCornerShape(2.dp)))
            }
        }
    }
}
