package com.alenlvovich.triage.feature.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

// The pieces Settings is built from: a section (header, card, footer like an iOS Form section), rows, switches,
// pickers, and the theme swatch. Every setting writes straight through to the same prefs keys as the iPhone's
// @AppStorage, so the feature screens that read them (Heart, Remote) see the change at once.

/** A stored setting as Compose state: reads once, writes every change. */
private class PrefState<T>(initial: T, private val write: (T) -> Unit) : MutableState<T> {
    private val s = mutableStateOf(initial)
    override var value: T
        get() = s.value
        set(v) { s.value = v; write(v) }
    override fun component1() = value
    override fun component2(): (T) -> Unit = { value = it }
}

@Composable fun rememberBool(key: String, default: Boolean): MutableState<Boolean> =
    remember(key) { PrefState(Core.prefs.bool(key, default)) { Core.prefs.putBool(key, it) } }

@Composable fun rememberText(key: String, default: String): MutableState<String> =
    remember(key) { PrefState(Core.prefs.string(key) ?: default) { Core.prefs.put(key, it) } }

@Composable fun rememberInt(key: String, default: Int): MutableState<Int> =
    remember(key) { PrefState(Core.prefs.string(key)?.toIntOrNull() ?: default) { Core.prefs.put(key, it.toString()) } }

@Composable fun rememberDouble(key: String, default: Double): MutableState<Double> =
    remember(key) { PrefState(Core.prefs.double(key) ?: default) { Core.prefs.put(key, it.toString()) } }

/** Header, a themed card, and the small print under it. */
@Composable
fun Section(title: String, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        SectionLabel(title, Modifier.padding(start = 4.dp))
        TriageCard(padding = 14) { Column(verticalArrangement = Arrangement.spacedBy(10.dp), content = content) }
        footer?.let { Text(it, Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
    }
}

/** A row that goes somewhere (How to use Triage, Widgets, Alerts). */
@Composable
fun LinkRow(title: String, icon: ImageVector, detail: String? = null, onClick: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(onClick = onClick), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = p.accent)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = p.text)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = p.secondary)
    }
}

/** Label on the left, value on the right (LabeledContent). */
@Composable
fun ValueRow(label: String, value: String) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
        Text(value, style = MaterialTheme.typography.bodyLarge, color = p.secondary)
    }
}

@Composable
fun SwitchRow(title: String, checked: Boolean, detail: String? = null, enabled: Boolean = true, onChange: (Boolean) -> Unit) {
    val p = Triage.palette
    Row(
        Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(enabled = enabled, role = Role.Switch) { onChange(!checked) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = p.text)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked, onCheckedChange = onChange, enabled = enabled,
            colors = SwitchDefaults.colors(checkedTrackColor = p.accent, checkedThumbColor = if (p.dark) p.bg else Color.White))
    }
}

/** A Picker: the label, and the current choice that opens a menu of the others. */
@Composable
fun <T> PickRow(label: String, options: List<Pair<T, String>>, value: T, onPick: (T) -> Unit) {
    val p = Triage.palette
    var open by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
        Box {
            TextButton(onClick = { open = true }) {
                Text(options.firstOrNull { it.first == value }?.second ?: "", color = p.accent, maxLines = 1)
                Icon(Icons.Filled.ArrowDropDown, null, tint = p.accent)
            }
            DropdownMenu(open, onDismissRequest = { open = false }) {
                for ((v, name) in options) DropdownMenuItem(text = { Text(name) }, onClick = { open = false; onPick(v) })
            }
        }
    }
}

/** Two or three short choices side by side (a segmented Picker). */
@Composable
fun <T> Segments(options: List<Pair<T, String>>, value: T, onPick: (T) -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().border(1.dp, p.stroke, RoundedCornerShape(10.dp)).padding(3.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for ((v, name) in options) {
            val on = v == value
            Box(
                Modifier.weight(1f).heightIn(min = 36.dp).background(if (on) p.accent.copy(alpha = 0.18f) else Color.Transparent, RoundedCornerShape(8.dp))
                    .clickable(role = Role.RadioButton) { onPick(v) },
                contentAlignment = Alignment.Center,
            ) { Text(name, style = MaterialTheme.typography.labelLarge, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, color = if (on) p.accent else p.text) }
        }
    }
}

/** A tiny preview of a theme: its background, a card and the accent (Swatch in SettingsScreen.swift). */
@Composable
fun Swatch(p: Palette, big: Boolean = false) {
    val w = if (big) 92.dp else 40.dp
    val h = if (big) 58.dp else 28.dp
    val r = if (big) 12.dp else 7.dp
    val inner = if (big) 6.dp else 3.dp
    val pad = if (big) 8.dp else 4.dp
    Box(Modifier.size(w, h).background(p.bg, RoundedCornerShape(r)).border(1.dp, Color.Gray.copy(alpha = 0.25f), RoundedCornerShape(r))) {
        Box(Modifier.align(Alignment.BottomStart).padding(pad).size(w * 0.6f, h * 0.45f)
            .background(p.card, RoundedCornerShape(inner)).border(0.5.dp, p.stroke, RoundedCornerShape(inner)))
        Box(Modifier.align(Alignment.TopEnd).offset(x = -pad, y = pad).size(if (big) 12.dp else 7.dp).background(p.accent, CircleShape))
    }
}
