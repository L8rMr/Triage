package com.alenlvovich.triage.ui.skins.classic

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverBar
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Readable
import com.alenlvovich.triage.ui.theme.Triage

internal val Pill = RoundedCornerShape(50)

// MARK: A color per reading (the old theme's own, dark and light)

internal enum class Hue { Good, Cpu, Mem, Net, Heat, Time, Computer }

internal fun Palette.of(h: Hue): Color = when (h) {
    Hue.Good -> good
    Hue.Cpu -> Palette.hex(if (dark) 0x5A82B3 else 0x2F6FDB)
    Hue.Mem -> Palette.hex(if (dark) 0xB5B1D8 else 0x7C4DDB)
    Hue.Net -> Palette.hex(if (dark) 0xF3A257 else 0xD9822B)
    Hue.Heat -> Palette.hex(if (dark) 0xFFDD00 else 0xB98200)
    Hue.Time -> Palette.hex(0x7C5CFF)
    Hue.Computer -> Palette.hex(if (dark) 0x2FA8FF else 0x1F7FD0)
}
/** A color as words on a card: moved toward the ink until it reads. [big] figures and pictures need less. */
internal fun Palette.say(c: Color, big: Boolean = false): Color {
    var q = c; var i = 0
    while (i++ < 12 && Readable.contrast(q, card) < (if (big) 3.0 else 4.5)) q = lerp(q, text, 0.1f)
    return q
}
/** The edge of a field or a set of choices. */
internal val Palette.quietEdge: Color get() = Palette.hex(if (dark) 0x33477A else 0xC3CBD5)

/** A reading's color by its id: its own while all is well, apricot and then red when there's something to do about it. */
internal fun Palette.reading(id: String, stress: Double): Color = if (stress >= 0.75) warn else if (stress >= 0.6) heat else of(when (id) { "processor" -> Hue.Cpu; "memory" -> Hue.Mem; "sensors" -> Hue.Heat; "network" -> Hue.Net; else -> Hue.Good })

/** "Resting", "Active", "Working hard": what this look has always called it. */
internal val HeartNow.status: String get() = number?.let { n -> when (Level.ofBpm(n.toDouble())) { Level.Normal -> if (n < 80) "Resting" else "Active"; Level.Elevated -> "Busy"; Level.Critical -> "Working hard" } } ?: word
internal val HeartNow.spoken: String get() = number?.let { "Heart, $it beats per minute, ${status.lowercase()}" } ?: said

@Composable internal fun large() = LocalDensity.current.fontScale > 1.3f

@Composable internal fun Hair(modifier: Modifier = Modifier, color: Color = Triage.palette.stroke) = Box(modifier.fillMaxWidth().height(1.dp).background(color))

/** A small heading in spaced capitals; read aloud as it was written. */
@Composable
internal fun Caps(text: String, modifier: Modifier = Modifier, color: Color = Triage.palette.secondary) =
    Text(text.uppercase(), modifier.semantics { contentDescription = text }, style = MaterialTheme.typography.labelMedium.copy(fontSize = 12.sp, letterSpacing = 1.sp), fontWeight = FontWeight.Bold, color = color)

/** "Free up space →" */
@Composable
internal fun Go(text: String, modifier: Modifier = Modifier) = Text("$text →", modifier.semantics { contentDescription = text }, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, color = Triage.palette.say(Triage.palette.accent))

/** The heart, on every page: a tiny line, the bpm, and Resting or Active. [long]: the line takes the room there is. */
@Composable
internal fun HeartPill(h: HeartNow, modifier: Modifier = Modifier, long: Boolean = false, open: (() -> Unit)?) {
    val p = Triage.palette
    val ink = if (h.live) pulseColor(h.bpm ?: 60.0) else p.secondary
    val press = if (open == null) Modifier else Modifier.clickable(onClickLabel = "Open Heart", role = Role.Button, onClick = open)
    Row(modifier.let { if (long) it.fillMaxWidth() else it }.heightIn(min = 38.dp).clip(Pill).background(ink.copy(alpha = 0.10f)).border(1.dp, ink.copy(alpha = 0.38f), Pill).then(press)
        .clearAndSetSemantics { contentDescription = h.spoken }.padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
        EcgView(h.bpm ?: 60.0, ink, (if (long) Modifier.weight(1f) else Modifier.width(52.dp)).height(24.dp), flat = !h.live, small = true)
        h.number?.let { Text("$it bpm", style = MaterialTheme.typography.labelLarge.copy(fontFamily = FontFamily.Monospace), fontWeight = FontWeight.SemiBold, color = ink, maxLines = 1) }
        Text(h.status, style = MaterialTheme.typography.labelMedium, color = if (h.live) ink.copy(alpha = 0.85f).compositeOver(p.text) else p.secondary, maxLines = 1)
    }
}

// MARK: Buttons: the main one filled, the rest a tint of the accent with its words in the accent

@Composable
internal fun TcButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    val danger = b.kind == ButtonKind.Danger || b.kind == ButtonKind.TextDanger
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger || b.place == Place.Yes || b.place == Place.No) {
        // a question's answers are words, the way Android asks
        androidx.compose.material3.TextButton(b.onClick, modifier, b.enabled, colors = ButtonDefaults.textButtonColors(contentColor = p.say(if (danger) c.error else c.primary))) { content() }
        return
    }
    val filled = b.kind == ButtonKind.Main || b.kind == ButtonKind.Danger
    val fill = if (!filled) c.primary.copy(alpha = if (p.dark) 0.18f else 0.13f) else if (danger) c.error else c.primary
    val ink = if (!filled) p.say(c.primary) else if (danger) c.onError else c.onPrimary
    androidx.compose.material3.Button(b.onClick, modifier.heightIn(min = if (b.big) 50.dp else 40.dp), b.enabled, shape = Pill, elevation = null,
        colors = ButtonDefaults.buttonColors(containerColor = fill, contentColor = ink, disabledContainerColor = p.track, disabledContentColor = p.hint),
        contentPadding = PaddingValues(horizontal = 18.dp, vertical = if (b.big) 12.dp else 8.dp)) {
        ProvideTextStyle((if (b.big) MaterialTheme.typography.titleMedium else MaterialTheme.typography.labelLarge).copy(fontWeight = FontWeight.SemiBold)) { content() }
    }
}

/** Home's four and the pinned tools: a card each. */
@Composable
internal fun TcRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.heightIn(min = 76.dp).alpha(if (a.enabled) 1f else 0.4f).themedCard().clickable(enabled = a.enabled, role = Role.Button, onClick = a.run).padding(horizontal = 4.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically)) {
        Icon(a.icon.vector, null, Modifier.size(24.dp), tint = p.accent, name = a.icon.name)
        Text(a.title, style = MaterialTheme.typography.labelMedium.copy(letterSpacing = 0.sp), color = p.text, textAlign = TextAlign.Center)
    }
}

@Composable
internal fun TcMonogram(name: String, modifier: Modifier) {
    val p = Triage.palette
    val hue = p.of(listOf(Hue.Cpu, Hue.Mem, Hue.Net, Hue.Good, Hue.Time, Hue.Computer)[name.sumOf { it.code } % 6])
    Box(modifier.size(36.dp).background(hue.copy(alpha = 0.2f), RoundedCornerShape(9.dp)), contentAlignment = Alignment.Center) {
        Text(name.take(1).uppercase(), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.say(hue))
    }
}

@Composable
internal fun TcSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    Switch(on, change, modifier, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = c.primary, checkedThumbColor = c.onPrimary, checkedBorderColor = c.primary,
        uncheckedTrackColor = p.track, uncheckedThumbColor = p.secondary, uncheckedBorderColor = p.edge))
}

/** The old segments: a frame, and the picked one in soft teal. */
@Composable
internal fun TcChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().border(1.dp, p.quietEdge, RoundedCornerShape(12.dp)).padding(3.dp).selectableGroup(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        options.forEachIndexed { i, t ->
            val on = i == picked
            Box(Modifier.weight(1f).heightIn(min = 42.dp).clip(RoundedCornerShape(9.dp)).background(if (on && enabled) p.pick else Color.Transparent).selectable(on, enabled = enabled, role = Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.labelLarge, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium, color = if (!enabled) p.hint.copy(alpha = 0.7f) else if (on) p.onPick else p.secondary, textAlign = TextAlign.Center)
            }
        }
    }
}

@Composable
internal fun TcChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val p = Triage.palette
    val fill = when (on) { null -> p.accent.copy(alpha = if (p.dark) 0.16f else 0.12f); true -> p.pick; false -> Color.Transparent }
    val ink = when (on) { null -> p.say(p.accent); true -> p.onPick; false -> p.text }
    val base = modifier.minimumInteractiveComponentSize().heightIn(min = 38.dp).clip(Pill).background(fill).let { if (on == null) it else it.border(1.dp, if (on) p.accent.copy(alpha = 0.5f) else p.quietEdge, Pill) }
    Row((if (on == null) base.clickable(role = Role.Button, onClick = tap) else base.selectable(on, role = Role.RadioButton, onClick = tap)).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        icon?.let { Icon(it.vector, null, Modifier.size(18.dp), tint = if (on == false) p.secondary else ink, name = it.name) }
        Text(text, style = MaterialTheme.typography.labelLarge, color = ink, maxLines = 1)
    }
}

/** The old slider: a thin line and a round knob, both in the accent. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TcSlider(s: SliderSpec, modifier: Modifier) {
    val p = Triage.palette; val live = if (s.enabled) MaterialTheme.colorScheme.primary else p.hint
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done, thumb = { Box(Modifier.size(20.dp).background(live, Pill)) },
        track = { at ->
            val part = ((at.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f); val rest = p.track
            Canvas(Modifier.fillMaxWidth().height(4.dp)) { val r = CornerRadius(size.height / 2); drawRoundRect(rest, cornerRadius = r); drawRoundRect(live, size = Size(size.width * part, size.height), cornerRadius = r) }
        })
}

@Composable
internal fun TcField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette
    OutlinedTextField(f.value, f.set, modifier, enabled = f.enabled, textStyle = LocalTextStyle.current.merge(f.style), label = f.label, placeholder = f.hint, leadingIcon = f.lead, trailingIcon = f.trail,
        visualTransformation = f.look, keyboardOptions = f.options, keyboardActions = f.actions, singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, shape = RoundedCornerShape(12.dp),
        colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = p.accent, unfocusedBorderColor = p.edge, focusedLabelColor = p.say(p.accent), unfocusedLabelColor = p.secondary, focusedTextColor = p.text, unfocusedTextColor = p.text,
            focusedPlaceholderColor = p.secondary, unfocusedPlaceholderColor = p.secondary, cursorColor = p.accent))
}

/** The old search: a filled field with an edge. A long hint takes a second line at large text, so no word of it is lost. */
@Composable
internal fun TcSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette; val focus = LocalFocusManager.current; val shape = RoundedCornerShape(16.dp)
    TextField(text, set, modifier.fillMaxWidth().border(1.dp, p.quietEdge, shape), singleLine = true, shape = shape,
        placeholder = { Text(hint, color = p.secondary, maxLines = if (large()) 2 else 1, overflow = TextOverflow.Ellipsis) },
        leadingIcon = { Icon(Icons.Outlined.Search, null, tint = p.secondary) },
        trailingIcon = if (text.isEmpty()) null else ({ IconButton({ set("") }) { Icon(Icons.Filled.Close, "Clear", Modifier.size(20.dp), tint = p.secondary) } }),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() }),
        colors = TextFieldDefaults.colors(focusedContainerColor = p.card, unfocusedContainerColor = p.card, focusedTextColor = p.text, unfocusedTextColor = p.text, cursorColor = p.accent, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent))
}

// MARK: Menus, questions, sheets, and what just happened

@Composable
internal fun TcMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(12.dp), containerColor = p.card, tonalElevation = 0.dp, shadowElevation = 10.dp, border = BorderStroke(1.dp, p.quietEdge), content = content)
}

@Composable
internal fun TcMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    DropdownMenuItem(m.text, m.onClick, modifier, m.lead, m.trail, m.enabled, MenuDefaults.itemColors(textColor = p.text, leadingIconColor = p.secondary, trailingIconColor = p.accent, disabledTextColor = p.hint, disabledLeadingIconColor = p.hint))
}

@Composable
internal fun TcDialog(d: DialogSpec) {
    val p = Triage.palette; val shape = RoundedCornerShape(20.dp)
    androidx.compose.material3.AlertDialog(d.close, d.yes, Modifier.border(1.dp, p.quietEdge, shape), dismissButton = d.no, icon = d.icon, title = d.title, text = d.text, shape = shape,
        containerColor = p.card, iconContentColor = p.accent, titleContentColor = p.text, textContentColor = p.secondary, tonalElevation = 0.dp)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TcSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    androidx.compose.material3.ModalBottomSheet(close, shape = RoundedCornerShape(topStart = 24.dp, topEnd = 24.dp), containerColor = p.bg, contentColor = p.text, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = if (p.dark) 0.6f else 0.32f),
        dragHandle = { Box(Modifier.padding(vertical = 12.dp).size(36.dp, 4.dp).background(p.edge.copy(alpha = 0.7f), Pill)) }) { Column(Modifier.navigationBarsPadding(), content = content) }
}

/** A whole page over the app: an AI's question, or picking a file. */
@Composable
internal fun TcCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette; val skin = LocalSkin.current
    Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        EveryEdge(0f, light = !p.dark)      // it covers everything, so nothing to dim, and the clock reads against it
        skin.Backdrop(Modifier.pastEdge(p.bg, top = true)) {
            Column(Modifier.fillMaxSize().safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
                CoverBar(c)
                if (c.pulse) HeartPill(rememberHeart(), Modifier.widthIn(max = 640.dp).padding(horizontal = 16.dp).padding(bottom = 6.dp), long = true, open = null)
                Column(Modifier.weight(1f).widthIn(max = 640.dp).fillMaxWidth().padding(horizontal = if (c.pad) 16.dp else 0.dp).padding(top = if (c.pad) 8.dp else 0.dp, bottom = if (c.pad) 12.dp else 0.dp), content = content)
            }
        }
    }
}

@Composable
internal fun TcNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(14.dp); val ink = Palette.hex(0xF2F5FA)
    // dark on light and dark alike
    Row(modifier.shadow(8.dp, shape).background(Palette.hex(if (p.dark) 0x1B2C4F else 0x1D2430), shape).border(1.dp, if (p.dark) p.quietEdge else Color.Transparent, shape).heightIn(min = 48.dp).padding(start = 16.dp, end = if (act == null) 16.dp else 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = ink)
        if (act != null) Text(act, Modifier.clip(RoundedCornerShape(10.dp)).clickable(role = Role.Button, onClick = run).padding(horizontal = 14.dp, vertical = 14.dp), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Bold, color = Palette.hex(0x3FD0BA))
    }
}

/** What needs you, in one strip: what it is, and the button that deals with it. */
@Composable
internal fun TcNeed(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette; val big = large()
    val words = @Composable { m: Modifier ->
        Row(m, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(n.icon.vector, null, Modifier.size(22.dp), tint = n.tone.of(p), name = n.icon.name)
            Column(Modifier.weight(1f)) {
                Text(n.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
        }
    }
    val button = @Composable { m: Modifier -> n.act?.let { a -> TcButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Soft, true, false, Place.Page, n.run), m) { Text(a) } } }
    if (big) Column(modifier.fillMaxWidth().themedCard().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { words(Modifier); button(Modifier.fillMaxWidth()) }
    else Row(modifier.fillMaxWidth().themedCard().padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { words(Modifier.weight(1f)); button(Modifier) }
}

// MARK: Readings

/** A thick capsule in the reading's color. The mark is a small cut in it, where Triage speaks up. */
@Composable
internal fun TcMeter(m: MeterSpec, modifier: Modifier) {
    val p = Triage.palette
    val fill = m.color ?: if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else p.accent
    val under = p.card; val tick = p.secondary; val track = p.track
    Canvas(modifier.fillMaxWidth().height(m.height ?: 7.dp)) {
        val r = CornerRadius(size.height / 2)
        drawRoundRect(track, cornerRadius = r)
        val w = (size.width * m.fraction.coerceIn(0.0, 1.0)).toFloat()
        if (w > 0f) drawRoundRect(fill, size = Size(maxOf(w, size.height), size.height), cornerRadius = r)
        m.mark?.takeIf { it > 0.01 && it < 0.99 }?.let { k ->
            val x = (size.width * k).toFloat(); val t = 1.5.dp.toPx()
            drawRect(under, Offset(x - t * 1.5f, 0f), Size(t * 3, size.height)); drawRect(tick, Offset(x - t / 2, 0f), Size(t, size.height))
        }
    }
}

private fun pictureOf(id: String) = when (id) { "processor", "memory", "storage", "battery", "sensors", "network" -> id; else -> "info" }

@Composable
internal fun TcLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val c = p.reading(l.id, l.stress)
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    val picture = @Composable { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(18.dp), tint = p.say(c, true), name = pictureOf(l.id)) }
    val name = @Composable { m: Modifier -> Text(l.title, m, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text) }
    val value = @Composable { m: Modifier -> Text(l.value, m, style = MaterialTheme.typography.bodyMedium, color = if (l.stress >= 0.6) p.say(c) else p.secondary) }
    val arrow = @Composable { if (l.open != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(16.dp), tint = p.hint) }
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        if (large()) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) { picture(); name(Modifier.weight(1f)); arrow() }
            value(Modifier)
        } else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { picture(); name(Modifier.weight(1f)); value(Modifier); arrow() }
        TcMeter(MeterSpec(l.fraction, l.stress, l.mark, c), Modifier)
        l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
    }
}
