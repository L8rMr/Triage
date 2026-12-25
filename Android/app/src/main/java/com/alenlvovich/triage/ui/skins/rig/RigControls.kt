package com.alenlvovich.triage.ui.skins.rig

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.BareField
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverBar
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Over
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.stopTaps
import com.alenlvovich.triage.ui.theme.LocalPalette
import com.alenlvovich.triage.ui.theme.Triage

/** The plates' own colors. The player's light is `Triage.palette.good`. */
internal object Rig {
    val seam = Color(0xFF202327); val plate = Color(0xFF30343A); val raise = Color(0xFF444A51); val press = Color(0xFF262A2E); val edge = Color(0xFFA0A8AD)
    val off = Color(0xFF5A626A); val ink = Color(0xFFF6F3EC); val dark = Color(0xFF1A1D20); val flipDim = Color(0xFF3C4145); val gone = Color(0xFFA9B0B4)
    const val SHADE = 0.72f
}

/** Where a piece is being drawn: a menu and a dialog are raised, so what's in them stands out another way. */
internal enum class Room { Page, Ask, Dialog, Menu }
internal val LocalRoom = staticCompositionLocalOf { Room.Page }

/** A pale plate with dark ink: past its mark, or waiting for you. Everything inside takes its colors from here. */
@Composable
internal fun Flip(on: Boolean = true, content: @Composable () -> Unit) {
    if (!on) { content(); return }
    val q = Triage.palette.copy(bg = Rig.ink, card = Rig.ink, text = Rig.dark, secondary = Rig.flipDim, hint = Rig.flipDim, accent = Rig.dark, onAccent = Rig.ink, good = Rig.dark, heat = Rig.dark, warn = Rig.dark, onWarn = Rig.ink,
        edge = Rig.flipDim, track = Color(0xFFA9A9A4))
    CompositionLocalProvider(LocalPalette provides q, LocalContentColor provides Rig.dark) { content() }
}
internal val flipped: Boolean @Composable get() = Triage.palette.text == Rig.dark

internal val R4 = RoundedCornerShape(4.dp)
internal val R6 = RoundedCornerShape(6.dp)
internal val R7 = RoundedCornerShape(7.dp)

/** Keyboard or controller focus: 3 of light, 3 outside. */
internal fun Modifier.ring(on: Boolean, color: Color, r: Dp = 4.dp) = if (!on) this else drawBehind {
    val o = 4.5.dp.toPx()
    drawRoundRect(color, Offset(-o, -o), Size(size.width + o * 2, size.height + o * 2), CornerRadius(r.toPx() + o), style = Stroke(3.dp.toPx()))
}

// MARK: Buttons

@Composable
internal fun RigButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme; val flip = flipped
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) {
        val ink = if (!b.enabled) Rig.gone else if (down) p.secondary else p.text
        Row(modifier.minimumInteractiveComponentSize().ring(focus, p.good).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 12.dp, vertical = 6.dp), Arrangement.Center, Alignment.CenterVertically) {
            Row(Modifier.drawBehind { drawRect(ink, Offset(0f, size.height - 1.5.dp.toPx()), Size(size.width, 1.5.dp.toPx())) }.padding(bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) { Inked(ink, false) { content() } }
        }
        return
    }
    val tall = b.big || b.place == Place.Yes || b.place == Place.No
    val main = b.kind == ButtonKind.Main || b.kind == ButtonKind.Danger
    val fill = when {
        !b.enabled -> Color.Transparent
        flip -> Rig.dark
        b.kind == ButtonKind.Danger -> c.error
        b.kind == ButtonKind.Main -> c.primary
        LocalRoom.current == Room.Dialog -> Rig.off
        else -> Rig.raise
    }.let { if (!down) it else if (main || flip) lerp(it, Rig.off, 0.35f) else Rig.press }
    val ink = when { !b.enabled -> Rig.gone; flip -> Rig.ink; b.kind == ButtonKind.Danger -> c.onError; b.kind == ButtonKind.Main -> c.onPrimary; else -> Rig.ink }
    val shape = if (tall) R6 else R4
    Row((if (tall) modifier else modifier.minimumInteractiveComponentSize()).ring(focus, p.good, if (tall) 6.dp else 4.dp).heightIn(min = if (flip) 50.dp else if (tall) 54.dp else 42.dp).clip(shape).background(fill)
        .let { if (b.enabled) it else it.border(1.5.dp, Rig.off, shape) }.clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 16.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) { Inked(ink, tall) { content() } }
}

@Composable
private fun Inked(ink: Color, tall: Boolean, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) {
    ProvideTextStyle((if (tall) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall).copy(textAlign = TextAlign.Center)) { content() }
}

@Composable
internal fun RigIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).ring(focus, p.good).clip(R4).background(if (down) Rig.press else if (chosen) Rig.raise else Color.Transparent)
        .clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalContentColor provides p.text) { content() } }
}

@Composable
internal fun RigRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.4f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Box((if (a.square) Modifier.fillMaxWidth().height(60.dp) else Modifier.size(64.dp, 50.dp)).ring(focus, p.good, 6.dp).clip(R6).background(if (down) Rig.press else Rig.raise), contentAlignment = Alignment.Center) {
            Icon(a.icon.vector, null, Modifier.size(27.dp), tint = p.text, name = a.icon.name)
        }
        Text(a.title, style = MaterialTheme.typography.labelMedium, color = p.text, textAlign = TextAlign.Center)
    }
}

// MARK: Switches, boxes, choices

@Composable
internal fun RigSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val lit = MaterialTheme.colorScheme.primary; val dark = MaterialTheme.colorScheme.onPrimary; val edge = Triage.palette.edge
    val base = if (change != null) modifier.minimumInteractiveComponentSize().toggleable(on, enabled = enabled, role = Role.Switch, onValueChange = change) else modifier
    Canvas(base.size(46.dp, 24.dp).alpha(if (enabled) 1f else 0.45f)) {
        val r = CornerRadius(4.dp.toPx()); val w = 2.dp.toPx(); val block = Size(15.dp.toPx(), 14.dp.toPx()); val br = CornerRadius(2.dp.toPx())
        if (on) { drawRoundRect(lit, cornerRadius = r); drawRoundRect(dark, Offset(26.dp.toPx(), 5.dp.toPx()), block, br) }
        else { drawRoundRect(edge, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius(3.dp.toPx()), style = Stroke(w)); drawRoundRect(edge, Offset(5.dp.toPx(), 5.dp.toPx()), block, br) }
    }
}

@Composable
internal fun RigCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val lit = MaterialTheme.colorScheme.primary; val ink = MaterialTheme.colorScheme.onPrimary; val edge = Triage.palette.edge
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().triStateToggleable(state, enabled = enabled, role = Role.Checkbox, onClick = tap) else modifier
    Canvas(base.size(24.dp).alpha(if (enabled) 1f else 0.45f)) {
        val s = size.width; val w = 2.dp.toPx()
        if (state == ToggleableState.Off) drawRoundRect(edge, Offset(w / 2, w / 2), Size(s - w, s - w), CornerRadius(3.dp.toPx()), style = Stroke(w))
        else {
            drawRoundRect(lit, cornerRadius = CornerRadius(4.dp.toPx()))
            val t = 2.6.dp.toPx()
            if (state == ToggleableState.On) { drawLine(ink, Offset(s * 0.24f, s * 0.52f), Offset(s * 0.42f, s * 0.70f), t, StrokeCap.Round); drawLine(ink, Offset(s * 0.42f, s * 0.70f), Offset(s * 0.76f, s * 0.31f), t, StrokeCap.Round) }
            else drawLine(ink, Offset(s * 0.27f, s * 0.5f), Offset(s * 0.73f, s * 0.5f), t, StrokeCap.Round)
        }
    }
}

@Composable
internal fun RigRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().selectable(on, enabled = enabled, role = Role.RadioButton, onClick = tap) else modifier
    Box(base.size(24.dp).alpha(if (enabled) 1f else 0.45f).border(if (on) 7.dp else 2.dp, if (on) MaterialTheme.colorScheme.primary else Triage.palette.edge, CircleShape))
}

@Composable
internal fun RigChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    Row(modifier.fillMaxWidth().clip(R4).background(Rig.seam).padding(2.dp).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEachIndexed { i, t ->
            val on = i == picked; val a = if (i == 0) 3.dp else 0.dp; val z = if (i == options.lastIndex) 3.dp else 0.dp
            Box(Modifier.weight(1f).heightIn(min = 44.dp).clip(RoundedCornerShape(a, z, z, a)).background(if (on) Rig.ink else Rig.raise).selectable(on, enabled = enabled, role = Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp).alpha(if (enabled) 1f else 0.5f), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.titleSmall, fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold, color = if (on) Rig.dark else Rig.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun RigChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val ink = if (on == true) Rig.dark else Rig.ink
    val base = modifier.minimumInteractiveComponentSize().heightIn(min = 42.dp).clip(R4).background(if (on == true) Rig.ink else Rig.raise)
    Row((if (on == null) base.clickable(role = Role.Button, onClick = tap) else base.selectable(on, role = Role.RadioButton, onClick = tap)).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
        icon?.let { Icon(it.vector, null, Modifier.size(20.dp), tint = ink, name = it.name, chosen = on == true) }
        Text(text, style = MaterialTheme.typography.titleSmall, fontWeight = if (on == false) FontWeight.SemiBold else FontWeight.Bold, color = ink, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RigSlider(s: SliderSpec, modifier: Modifier) {
    val live = if (s.enabled) MaterialTheme.colorScheme.primary else Rig.gone
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(12.dp, 24.dp).background(if (s.enabled) Rig.ink else Rig.gone, RoundedCornerShape(2.dp))) },
        track = { st ->
            val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f)
            Canvas(Modifier.fillMaxWidth().height(6.dp)) { drawRect(Rig.off); drawRect(live, size = Size(size.width * f, size.height)) }
        })
}

@Composable
internal fun RigField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette
    BareField(f, modifier, p.text, p.secondary, p.good, MaterialTheme.typography.titleSmall, MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium)) { on, inside ->
        Box(Modifier.fillMaxWidth().heightIn(min = 46.dp).background(Rig.seam, R4).border(if (on) 3.dp else 1.5.dp, if (on) p.good else if (f.enabled) p.edge else Rig.off, R4).padding(start = 14.dp, end = if (f.trail == null) 14.dp else 2.dp), contentAlignment = Alignment.CenterStart) { inside() }
    }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun RigMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    DropdownMenu(open, close, modifier, shape = R6, containerColor = Rig.raise, tonalElevation = 0.dp, shadowElevation = 14.dp, border = BorderStroke(1.5.dp, Rig.edge)) {
        CompositionLocalProvider(LocalRoom provides Room.Menu, LocalContentColor provides Rig.ink) { content() }
    }

@Composable
internal fun RigMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    val lit = down || focus
    val ink = if (!m.enabled) Rig.gone else if (lit) Rig.dark else p.text
    Row(modifier.fillMaxWidth().widthIn(min = 180.dp, max = 320.dp).padding(horizontal = 6.dp).clip(RoundedCornerShape(3.dp)).background(if (lit) p.good else Color.Transparent).clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick)
        .heightIn(min = 48.dp).padding(horizontal = 10.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        CompositionLocalProvider(LocalContentColor provides ink) {
            m.lead?.let { Box(Modifier.size(22.dp), contentAlignment = Alignment.Center) { it() } }
            Box(Modifier.weight(1f)) { ProvideTextStyle(MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Medium)) { m.text() } }
            m.trail?.let { Box(Modifier.size(22.dp), contentAlignment = Alignment.Center) { it() } }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RigDialog(d: DialogSpec) = Over(d.close, Rig.SHADE) { wide ->
    val p = Triage.palette; val t = MaterialTheme.typography
    val shape = if (wide) RoundedCornerShape(8.dp) else RoundedCornerShape(topStart = 8.dp, topEnd = 8.dp)
    CompositionLocalProvider(LocalRoom provides Room.Dialog, LocalContentColor provides p.text) {
        Column((if (wide) Modifier.width(520.dp).shadow(24.dp, shape) else Modifier.padding(top = 40.dp).fillMaxWidth().pastEdge(Rig.raise)).clip(shape).drawBehind {
            drawRect(Rig.raise); val w = 2.dp.toPx()
            drawRoundRect(Rig.edge, Offset(w / 2, w / 2), Size(size.width - w, if (wide) size.height - w else size.height + 60.dp.toPx()), CornerRadius(7.dp.toPx()), style = Stroke(w))
        }.stopTaps().let { if (wide) it else it.navigationBarsPadding() }.padding(horizontal = if (wide) 24.dp else 16.dp).padding(top = 22.dp, bottom = if (wide) 24.dp else 14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            d.icon?.invoke()
            d.title?.let { s -> ProvideTextStyle(t.titleLarge) { Box(Modifier.semantics { heading() }) { s() } } }
            d.text?.let { s -> ProvideTextStyle(t.bodyLarge.copy(fontWeight = FontWeight.Medium, lineHeight = t.titleMedium.lineHeight)) { Box(Modifier.weight(1f, fill = false)) { s() } } }
            Spacer(Modifier.height(2.dp))
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RigSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(close, shape = RoundedCornerShape(topStart = 8.dp, topEnd = 8.dp), containerColor = Rig.seam, contentColor = Rig.ink, tonalElevation = 0.dp, scrimColor = Color(0xFF0A0C0D).copy(alpha = Rig.SHADE),
        dragHandle = { Box(Modifier.padding(top = 10.dp, bottom = 12.dp).size(40.dp, 5.dp).background(Rig.off, RoundedCornerShape(2.dp))) }) { Column(Modifier.navigationBarsPadding(), content = content) }

/** An AI question is one tall plate, with the heart in its top line. Picking a file is a page like any other. */
@Composable
internal fun RigCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close, Rig.SHADE) { wide ->
    val p = Triage.palette; val t = MaterialTheme.typography
    val shape = if (wide) RoundedCornerShape(8.dp) else RoundedCornerShape(topStart = 12.dp, topEnd = 12.dp)
    Column(Modifier.padding(bottom = if (wide) 24.dp else 0.dp).widthIn(max = 640.dp).fillMaxSize().let { if (wide) it else it.pastEdge(if (c.pulse) Rig.plate else Rig.seam) }.clip(shape).background(if (c.pulse) Rig.plate else Rig.seam).stopTaps().let { if (wide) it else it.navigationBarsPadding() }) {
        if (c.pulse) {
            val h = rememberHeart()
            Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 4.dp, end = 16.dp, top = 4.dp).semantics { contentDescription = c.title }, verticalAlignment = Alignment.CenterVertically) {
                RigButton(ButtonSpec(ButtonKind.Text, true, false, Place.Page, c.back ?: c.close), Modifier) { Text(if (c.back != null) "Back" else c.leave) }
                Spacer(Modifier.weight(1f))
                PulseButton(h, Modifier.padding(horizontal = 12.dp).width(84.dp).height(40.dp), open = null)
                BpmWords(h)
            }
        } else CoverBar(c)
        MaterialTheme(MaterialTheme.colorScheme, MaterialTheme.shapes, if (c.pulse) t.copy(bodyLarge = t.bodyLarge.copy(fontWeight = FontWeight.Medium, lineHeight = t.titleMedium.lineHeight)) else t) {
            CompositionLocalProvider(LocalRoom provides if (c.pulse) Room.Ask else Room.Page, LocalContentColor provides p.text) {
                Column((if (c.pad) Modifier.padding(horizontal = 16.dp).padding(top = 6.dp, bottom = 16.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
            }
        }
    }
}

@Composable
internal fun RigFacts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier.fillMaxWidth().clip(R6), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    for ((i, text) in rows) Row(Modifier.fillMaxWidth().background(Rig.raise).heightIn(min = 44.dp).padding(horizontal = 15.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(15.dp)) {
        Icon(i.vector, null, Modifier.size(20.dp), tint = Rig.ink, name = i.name)
        Text(text, color = Rig.ink, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
    }
}

// MARK: Readings

/** Twenty lamps in a row, rounded to the nearest one. The mark sits in the gap between two of them. */
@Composable
internal fun RigMeter(m: MeterSpec, modifier: Modifier) {
    val p = Triage.palette
    val full = m.color?.takeIf { it != p.accent } ?: p.text; val empty = if (flipped) p.track else Rig.off; val under = p.card
    val on = Math.round(m.fraction.coerceIn(0.0, 1.0) * 20).toInt().let { if (it == 0 && m.fraction > 0.004) 1 else it }
    Canvas(modifier.fillMaxWidth().height(if (m.mark != null) 18.dp else 10.dp)) {
        val cell = size.width / 20; val gap = minOf(2.dp.toPx(), cell * 0.45f); val h = 10.dp.toPx(); val y = (size.height - h) / 2
        for (i in 0 until 20) drawRect(if (i < on) full else empty, Offset(i * cell, y), Size(cell - gap, h))
        m.mark?.let { k ->
            val x = Math.round(k * 20).toInt() * cell - gap / 2; val w = 2.dp.toPx()
            drawRect(under, Offset(x - w * 1.5f, y), Size(w * 3, h)); drawRect(full, Offset(x - w / 2, 0f), Size(w, size.height))
        }
    }
}

@Composable
internal fun RigProgress(fraction: Float?, modifier: Modifier) {
    if (fraction != null) { RigMeter(MeterSpec(fraction.toDouble()), modifier.progressSemantics(fraction.coerceIn(0f, 1f))); return }
    val at by rememberInfiniteTransition(label = "wait").animateFloat(0f, 20f, infiniteRepeatable(tween(1600, easing = LinearEasing)), label = "at")
    val ink = Triage.palette.text
    Canvas(modifier.progressSemantics().fillMaxWidth().height(10.dp)) {
        val cell = size.width / 20; val gap = minOf(2.dp.toPx(), cell * 0.45f)
        for (i in 0 until 20) drawRect(if ((i - at.toInt() + 20) % 20 < 4) ink else Rig.off, Offset(i * cell, 0f), Size(cell - gap, size.height))
    }
}

/** The four buttons of a controller, pressed one after another. */
@Composable
internal fun RigSpinner(modifier: Modifier, color: Color) {
    val at by rememberInfiniteTransition(label = "wait").animateFloat(0f, 4f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "at")
    Canvas(modifier.progressSemantics().size(22.dp)) {
        val r = size.minDimension * 0.15f; val far = size.minDimension / 2 - r - 1.dp.toPx()
        listOf(0f to -far, far to 0f, 0f to far, -far to 0f).forEachIndexed { i, (x, y) ->
            val c = Offset(center.x + x, center.y + y)
            if (i == at.toInt() % 4) drawCircle(color, r + 0.75.dp.toPx(), c) else drawCircle(color, r, c, style = Stroke(1.5.dp.toPx()))
        }
    }
}

@Composable
internal fun RigNeed(n: NeedSpec, modifier: Modifier) = Flip {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().clip(R7).background(p.card).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Icon(n.icon.vector, null, Modifier.padding(top = 1.dp).size(26.dp), tint = p.text, name = n.icon.name)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(n.title, style = MaterialTheme.typography.titleMedium, color = p.text)
                if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
        }
        n.act?.let { a -> RigButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) } }
    }
}

@Composable
internal fun RigEmpty(title: String, line: String?, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(title, style = MaterialTheme.typography.bodyLarge, color = p.text)
        line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
    }
}

@Composable
internal fun RigNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    Row(modifier.clip(R6).background(Rig.raise).border(1.5.dp, Rig.edge, R6).heightIn(min = 50.dp).padding(start = 16.dp, end = if (act == null) 16.dp else 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, color = Rig.ink)
        if (act != null) Row(Modifier.minimumInteractiveComponentSize().heightIn(min = 38.dp).clip(R4).background(Rig.plate).clickable(role = Role.Button, onClick = run).padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.AutoMirrored.Filled.Undo, null, Modifier.size(18.dp), tint = Rig.ink, name = "undo")
            Text(act, style = MaterialTheme.typography.titleSmall, color = Rig.ink)
        }
    }
}
