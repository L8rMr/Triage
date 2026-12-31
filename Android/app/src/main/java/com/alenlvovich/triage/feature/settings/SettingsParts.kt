package com.alenlvovich.triage.feature.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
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
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import com.alenlvovich.triage.ui.skin.Group
import com.alenlvovich.triage.ui.skin.HorizontalDivider
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.Switch
import com.alenlvovich.triage.ui.skin.TextButton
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

/** A group: its name, and a card. */
@Composable
fun Section(title: String, footer: String? = null, content: @Composable ColumnScope.() -> Unit) {
    // (no footnote under the card: Settings reads cleaner with just the controls)
    Group(title) { Column(Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content) }
}

/** Rows that go somewhere, a hairline between them. */
@Composable
fun Links(vararg rows: (@Composable () -> Unit)?) {
    Column(Modifier.fillMaxWidth().themedCard().padding(vertical = 2.dp)) {
        rows.filterNotNull().forEachIndexed { i, r -> if (i > 0) HorizontalDivider(Modifier.padding(start = 56.dp, end = 18.dp)); r() }
    }
}

/** A row that goes somewhere. [name]: the kit's name for its icon. */
@Composable
fun LinkRow(title: String, icon: ImageVector, detail: String? = null, name: String? = null, inset: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).heightIn(min = 54.dp).padding(horizontal = if (inset) 18.dp else 0.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        if (name == null) Icon(icon, null, tint = p.accent) else Icon(icon, null, tint = p.accent, name = name)
        Column(Modifier.weight(1f)) {
            Text(title, style = com.alenlvovich.triage.ui.skin.rowTitle(), color = p.text)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(16.dp), tint = p.hint)
    }
}

/** Label on the left, value on the right (LabeledContent). */
@Composable
fun ValueRow(label: String, value: String) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        // a long value wraps on its own side, so it can't squeeze the label
        Text(label, style = com.alenlvovich.triage.ui.skin.rowTitle(), color = p.text)
        Text(value, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.secondary, textAlign = androidx.compose.ui.text.style.TextAlign.End)
    }
}

@Composable
fun SwitchRow(title: String, checked: Boolean, detail: String? = null, enabled: Boolean = true, onChange: (Boolean) -> Unit) {
    val p = Triage.palette
    Row(
        Modifier.fillMaxWidth().toggleable(checked, enabled = enabled, role = Role.Switch, onValueChange = onChange).heightIn(min = 48.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = com.alenlvovich.triage.ui.skin.rowTitle(), color = p.text)
            // (no line of small print under the title: Settings shows just the controls)
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked, onCheckedChange = null, enabled = enabled)
    }
}

/** A Picker: the label, and the current choice that opens a menu of the others; under the label where both don't fit. */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
fun <T> PickRow(label: String, options: List<Pair<T, String>>, value: T, onPick: (T) -> Unit) {
    val p = Triage.palette
    var open by remember { mutableStateOf(false) }
    FlowRow(Modifier.fillMaxWidth().heightIn(min = 44.dp), Arrangement.SpaceBetween, Arrangement.Center) {
        Text(label, Modifier.align(Alignment.CenterVertically).padding(end = 8.dp), style = com.alenlvovich.triage.ui.skin.rowTitle(), color = p.text)
        Box(Modifier.align(Alignment.CenterVertically)) {
            // its arrow ends where the switches do
            TextButton(onClick = { open = true }, Modifier.offset(x = 12.dp)) {
                Text(options.firstOrNull { it.first == value }?.second ?: "", maxLines = 1)
                Icon(Icons.Filled.ArrowDropDown, null, Modifier.padding(start = 4.dp).size(18.dp))
            }
            DropdownMenu(open, onDismissRequest = { open = false }) {
                for ((v, name) in options) DropdownMenuItem(text = { Text(name) }, onClick = { open = false; onPick(v) })
            }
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
