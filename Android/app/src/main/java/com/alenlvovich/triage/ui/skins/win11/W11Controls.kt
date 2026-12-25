package com.alenlvovich.triage.ui.skins.win11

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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Info
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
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
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.BarFit
import com.alenlvovich.triage.ui.skin.BareField
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverBar
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Over
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.Tone
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.searchSpec
import com.alenlvovich.triage.ui.skin.stopTaps
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/** Colors only this theme has. */
internal object W11Ink {
    fun of(name: String, p: Palette) = Kit.theme("win11")?.color(name, p.dark) ?: p.text
    /** What a main button is filled with. In the dark it's deeper than the accent you read. */
    fun fill(p: Palette) = if (p.dark) of("accent", p) else p.accent
    /** A sheet over the page. */
    fun sheet(p: Palette) = if (p.dark) of("phoneSheet", p) else p.card
}
/** The fill and the words on it: the theme's own, or the color picked in Settings › Appearance. */
@Composable
internal fun w11Fill(): Pair<Color, Color> {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    return if (p.dark && c.primary == W11Ink.of("phoneLink", p)) W11Ink.fill(p) to Color.White else c.primary to c.onPrimary
}
@Composable
private fun w11Danger(): Pair<Color, Color> {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    return if (c.error == p.warn) W11Ink.of("phoneBadge", p) to Color.White else c.error to c.onError
}

/** In an AI question, where Deny and Approve weigh the same and a box is only a paler ground. */
internal val LocalAsking = staticCompositionLocalOf { false }

/** A card's ground: a hair of shadow in the light, only its fill in the dark. */
@Composable
internal fun Modifier.w11Card(first: Boolean = true, last: Boolean = true): Modifier {
    val p = Triage.palette; val r = 12.dp
    if (LocalAsking.current) return clip(RoundedCornerShape(r)).background(if (p.dark) Color(0xFF1F1F1F) else Color(0xFFF0F0F0))
    val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
    val lift = if (p.dark || !first || !last) this else shadow(1.5.dp, shape, ambientColor = Color.Black.copy(alpha = 0.6f), spotColor = Color.Black.copy(alpha = 0.6f))
    return lift.clip(shape).background(p.card)
}

/** A hairline that starts where the words do and runs off the card's edge. */
@Composable
internal fun W11Rule(modifier: Modifier = Modifier) {
    val c = Triage.palette.line
    Box(modifier.fillMaxWidth().height(1.dp).drawBehind { drawRect(c, size = Size(size.width + 16.dp.toPx(), maxOf(1f, 0.5.dp.toPx()))) })
}

@Composable
internal fun Forward(modifier: Modifier = Modifier, tint: Color = Triage.palette.secondary) = Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, modifier.size(16.dp), tint = tint)

// MARK: Buttons

@Composable
internal fun W11Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val answer = b.place == Place.Yes || b.place == Place.No
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) {
        val ink = if (!b.enabled) p.secondary.copy(alpha = 0.6f) else if (b.kind == ButtonKind.TextDanger) p.warn else if (!p.dark && c.primary == p.accent) W11Ink.of("phoneLink", p) else c.primary
        Row(modifier.minimumInteractiveComponentSize().clip(RoundedCornerShape(8.dp)).background(if (down) p.pick else Color.Transparent).focusRing(focus, 8f)
            .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) { Inked(ink, MaterialTheme.typography.bodyLarge) { content() } }
        return
    }
    val filled = (b.kind == ButtonKind.Main && !LocalAsking.current) || b.kind == ButtonKind.Danger
    val tall = b.big || answer
    val shape = RoundedCornerShape(if (tall) 12.dp else 8.dp)
    val (fill, on) = if (b.kind == ButtonKind.Danger) w11Danger() else w11Fill()
    val ground = if (!filled) (if (down) p.pick else if (LocalAsking.current) Color.Transparent else p.card) else if (!b.enabled) p.track else if (down) Color.Black.copy(alpha = 0.16f).compositeOver(fill) else fill
    val ink = if (!b.enabled) p.secondary.copy(alpha = 0.7f) else if (filled) on else p.text
    Row((if (tall) modifier else modifier.minimumInteractiveComponentSize()).heightIn(min = if (tall) 52.dp else 40.dp).focusRing(focus, if (tall) 12f else 8f).clip(shape).background(ground).let { if (filled) it else it.border(1.dp, if (b.enabled) p.edge else p.track, shape) }
        .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = if (tall) 18.dp else 14.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
        Inked(ink, if (tall) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall) { content() }
    }
}
@Composable
private fun Inked(ink: Color, style: TextStyle, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(style.copy(textAlign = TextAlign.Center)) { content() } }

/** Keyboard focus: two dp of ink, then a gap. */
@Composable
private fun Modifier.focusRing(on: Boolean, r: Float): Modifier = if (on) border(2.dp, Triage.palette.text, RoundedCornerShape((r + 3).dp)).padding(3.dp) else this

@Composable
internal fun W11IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).focusRing(focus, 8f).clip(RoundedCornerShape(8.dp)).background(if (chosen || down) p.pick else Color.Transparent)
        .clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides if (chosen) p.accent else p.text) { content() }
    }
}

/** Home's four and the pinned tools: a small card each. */
@Composable
internal fun W11Round(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    Column(modifier.w11Card().background(if (down) p.pick else Color.Transparent).clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).heightIn(min = 76.dp).padding(horizontal = 4.dp, vertical = 9.dp).alpha(if (a.enabled) 1f else 0.4f),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically)) {
        Icon(a.icon.vector, null, Modifier.size(24.dp), tint = p.accent, name = a.icon.name)
        Text(a.title, style = MaterialTheme.typography.labelMedium, color = p.text, textAlign = TextAlign.Center)
    }
}

// MARK: Switches, boxes, choices

@Composable
internal fun W11Switch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val p = Triage.palette; val (fill, ink) = w11Fill()
    Switch(on, change, modifier, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = fill, checkedThumbColor = ink, checkedBorderColor = fill,
        uncheckedTrackColor = Color.Transparent, uncheckedThumbColor = p.edge, uncheckedBorderColor = p.edge,
        disabledCheckedTrackColor = p.track, disabledCheckedThumbColor = p.card, disabledUncheckedTrackColor = Color.Transparent, disabledUncheckedThumbColor = p.track, disabledUncheckedBorderColor = p.track))
}

@Composable
internal fun W11Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette; val (fill, ink) = w11Fill()
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().clip(RoundedCornerShape(8.dp)).triStateToggleable(state, enabled = enabled, role = Role.Checkbox, onClick = tap).padding(10.dp) else modifier
    val ground = if (enabled) fill else p.track; val edge = if (enabled) p.edge else p.track
    Canvas(base.size(22.dp)) {
        val r = CornerRadius(4.dp.toPx()); val w = 1.5.dp.toPx(); val s = size.width
        if (state == ToggleableState.Off) drawRoundRect(edge, Offset(w / 2, w / 2), Size(s - w, s - w), r, style = Stroke(w)) else drawRoundRect(ground, cornerRadius = r)
        val t = 1.8.dp.toPx()
        if (state == ToggleableState.On) {
            drawLine(ink, Offset(s * 0.25f, s * 0.52f), Offset(s * 0.43f, s * 0.69f), t, StrokeCap.Round); drawLine(ink, Offset(s * 0.43f, s * 0.69f), Offset(s * 0.76f, s * 0.33f), t, StrokeCap.Round)
        } else if (state == ToggleableState.Indeterminate) drawLine(ink, Offset(s * 0.28f, s * 0.5f), Offset(s * 0.72f, s * 0.5f), t, StrokeCap.Round)
    }
}

@Composable
internal fun W11Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette; val (fill, _) = w11Fill()
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().clip(CircleShape).selectable(on, enabled = enabled, role = Role.RadioButton, onClick = tap).padding(10.dp) else modifier
    Box(base.size(22.dp).border(if (on) 6.dp else 1.5.dp, if (!enabled) p.track else if (on) fill else p.edge, CircleShape))
}

/** The pill, 32 high in a 44 touch area. */
@Composable
private fun Pill(text: String, on: Boolean, enabled: Boolean, press: Modifier, modifier: Modifier = Modifier, icon: IconSpec? = null, wide: Boolean = false) {
    val p = Triage.palette; val (fill, ink) = w11Fill()
    Box(modifier.clip(RoundedCornerShape(17.dp)).then(press).heightIn(min = 44.dp), contentAlignment = Alignment.Center) {
        Row((if (wide) Modifier.fillMaxWidth() else Modifier).heightIn(min = 32.dp).background(if (!on) p.pick else if (enabled) fill else p.track, RoundedCornerShape(17.dp)).padding(horizontal = if (wide) 6.dp else 12.dp, vertical = 5.dp),
            Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            val c = if (!enabled) p.secondary.copy(alpha = 0.7f) else if (on) ink else p.text
            icon?.let { Icon(it.vector, null, Modifier.size(18.dp), tint = c, name = it.name) }
            Text(text, style = MaterialTheme.typography.labelMedium, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, color = c, textAlign = TextAlign.Center, maxLines = if (wide) 2 else 1)
        }
    }
}
@Composable
internal fun W11Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = Row(modifier.fillMaxWidth().selectableGroup(), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
    options.forEachIndexed { i, t -> Pill(t, i == picked, enabled, Modifier.selectable(i == picked, enabled = enabled, role = Role.RadioButton) { pick(i) }, Modifier.weight(1f), wide = true) }
}
@Composable
internal fun W11Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) =
    Pill(text, on == true, true, if (on == null) Modifier.clickable(role = Role.Button, onClick = tap) else Modifier.selectable(on, role = Role.RadioButton, onClick = tap), modifier, icon)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun W11Slider(s: SliderSpec, modifier: Modifier) {
    val p = Triage.palette; val live = if (s.enabled) MaterialTheme.colorScheme.primary else p.track
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(24.dp).background(if (p.dark) Color(0xFF454545) else p.card, CircleShape).border(1.dp, p.line, CircleShape).padding(5.dp).background(live, CircleShape)) },
        track = { st ->
            val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f)
            Canvas(Modifier.fillMaxWidth().height(4.dp)) {
                val r = CornerRadius(size.height / 2)
                drawRoundRect(p.edge, cornerRadius = r); drawRoundRect(live, size = Size(size.width * f, size.height), cornerRadius = r)
            }
        })
}

// MARK: Fields

@Composable
internal fun W11Field(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette; val shape = RoundedCornerShape(10.dp)
    BareField(f, modifier, p.text, p.secondary, p.accent, label = MaterialTheme.typography.titleSmall.copy(color = p.secondary)) { on, inside ->
        Box(Modifier.fillMaxWidth().heightIn(min = 44.dp).background(if (LocalAsking.current) Color.Transparent else p.card, shape).border(if (on) 2.dp else 1.dp, if (on) p.accent else p.edge, shape).padding(start = 14.dp, end = if (f.trail == null) 14.dp else 2.dp), contentAlignment = Alignment.CenterStart) { inside() }
    }
}
@Composable
internal fun W11Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(10.dp); val ground = W11Ink.of("field", p)
    BareField(searchSpec(text, hint, set, go), modifier, p.text, p.secondary, p.accent) { on, inside ->
        Box(Modifier.fillMaxWidth().heightIn(min = 44.dp).background(ground, shape).let { if (on) it.border(2.dp, p.accent, shape) else it }.padding(start = 14.dp, end = 2.dp), contentAlignment = Alignment.CenterStart) { inside() }
    }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun W11Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(8.dp), containerColor = if (p.dark) Color(0xFF2C2C2C) else p.card, tonalElevation = 0.dp, shadowElevation = 8.dp, border = BorderStroke(1.dp, p.line), content = content)
}
@Composable
internal fun W11MenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    DropdownMenuItem({ ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } }, m.onClick, modifier, m.lead, m.trail, m.enabled,
        MenuDefaults.itemColors(textColor = p.text, leadingIconColor = p.text, trailingIconColor = p.accent, disabledTextColor = p.secondary.copy(alpha = 0.6f)))
}

@Composable
private fun ColumnScope.Grab() = Box(Modifier.align(Alignment.CenterHorizontally).padding(top = 8.dp).size(36.dp, 4.dp).background(if (Triage.palette.dark) Color(0xFF757575) else Color(0xFFBDBDBD), CircleShape))

/** A sheet from the bottom; in the middle of a tablet. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W11Dialog(d: DialogSpec) = Over(d.close, 0.4f) { wide ->
    val p = Triage.palette; val ground = W11Ink.sheet(p)
    val shape = if (wide) RoundedCornerShape(16.dp) else RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp)
    Column((if (wide) Modifier.width(460.dp).shadow(24.dp, shape).background(ground, shape) else Modifier.padding(top = 40.dp).fillMaxWidth().pastEdge(ground).background(ground, shape)).stopTaps().let { if (wide) it else it.navigationBarsPadding() }) {
        if (!wide) Grab()
        Column(Modifier.padding(horizontal = 16.dp).padding(top = 18.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            d.icon?.let { CompositionLocalProvider(LocalContentColor provides p.accent) { it() } }
            d.title?.let { t -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.headlineMedium) { Box(Modifier.semantics { heading() }) { t() } } } }
            d.text?.let { t -> CompositionLocalProvider(LocalContentColor provides p.secondary) { ProvideTextStyle(MaterialTheme.typography.bodyMedium) { Box(Modifier.weight(1f, fill = false)) { t() } } } }
            FlowRow(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun W11Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    ModalBottomSheet(close, shape = RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp), containerColor = if (p.dark) Color(0xFF141414) else p.bg, contentColor = p.text, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = 0.4f),
        dragHandle = { Column(Modifier.fillMaxWidth().padding(bottom = 8.dp)) { Grab() } }) { Column(Modifier.navigationBarsPadding(), content = content) }
}

/** An AI question or a picker: a tall sheet, with the way out at the left and the pulse at the right. */
@Composable
internal fun W11Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close, 0.4f) { wide ->
    val p = Triage.palette; val ground = if (c.pulse) W11Ink.sheet(p) else p.bg
    val shape = if (wide) RoundedCornerShape(16.dp) else RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp)
    CompositionLocalProvider(LocalAsking provides c.pulse) {
        Column(Modifier.padding(top = 12.dp, bottom = if (wide) 24.dp else 0.dp).widthIn(max = 640.dp).fillMaxSize().let { if (wide) it else it.pastEdge(ground) }.clip(shape).background(ground).stopTaps().let { if (wide) it else it.navigationBarsPadding() }) {
            Grab()
            if (c.pulse) Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(start = 6.dp, end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                val h = rememberHeart()
                BarFit({ w -> PulseButton(h, Modifier.width(w).height(30.dp), open = null) }, { W11Beats(h) }) { Row { TextButton(c.back ?: c.close) { Text(if (c.back != null) "Back" else c.leave) } } }
            } else CoverBar(c)
            Column((if (c.pad) Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 16.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
        }
    }
}

/** What Triage can see in a request: short rows in one outlined card. */
@Composable
internal fun W11Facts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).border(1.dp, p.line, RoundedCornerShape(12.dp))) {
        rows.forEachIndexed { i, (icon, text) ->
            if (i > 0) W11Rule(Modifier.padding(start = 46.dp))
            Row(Modifier.heightIn(min = 44.dp).padding(horizontal = 14.dp, vertical = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Icon(icon.vector, null, Modifier.size(20.dp), tint = p.secondary, name = icon.name)
                Text(text, style = MaterialTheme.typography.bodyMedium, color = p.text)
            }
        }
    }
}

// MARK: Readings

/** 4 high: the accent when all is well, then the color of a warning, with a tick where Triage speaks up. */
@Composable
internal fun W11Meter(m: MeterSpec, modifier: Modifier) {
    val p = Triage.palette
    val fill = m.color ?: if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else p.accent
    val under = p.card
    Canvas(modifier.fillMaxWidth().height(maxOf(m.height ?: 4.dp, if (m.mark != null) 10.dp else 4.dp))) {
        val h = (m.height ?: 4.dp).toPx(); val y = (size.height - h) / 2; val r = CornerRadius(h / 2)
        drawRoundRect(p.track, Offset(0f, y), Size(size.width, h), r)
        val w = (size.width * m.fraction.coerceIn(0.0, 1.0)).toFloat()
        if (w > 0) drawRoundRect(fill, Offset(0f, y), Size(maxOf(w, h), h), r)
        m.mark?.let { k ->
            val x = (size.width * k).toFloat(); val t = 1.5.dp.toPx()
            drawRect(under, Offset(x - t * 1.7f, y), Size(t * 3.4f, h)); drawRoundRect(p.secondary, Offset(x - t / 2, 0f), Size(t, size.height), CornerRadius(t / 2))
        }
    }
}

@Composable
internal fun W11Level(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    val word = if (l.stress >= 0.75) p.warn else if (l.stress >= 0.6) p.heat else p.secondary
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.padding(start = 16.dp, end = 16.dp, top = 11.dp, bottom = 9.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(l.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text(l.value, Modifier.weight(2f, fill = false), style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary, textAlign = TextAlign.End)
            if (l.open != null) Forward()
        }
        W11Meter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
        l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = word) }
    }
}

/** An InfoBar: its picture and its ground say how serious it is. */
@Composable
internal fun W11Need(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette; val shape = RoundedCornerShape(12.dp)
    val ground = when (n.tone) { Tone.Warm -> W11Ink.of("busyBg", p); Tone.Strain -> W11Ink.of("warnBg", p); else -> null }
    Column((if (ground == null) modifier.w11Card() else modifier.clip(shape).background(ground).border(1.dp, p.line, shape)).fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(n.icon.vector, null, Modifier.size(24.dp), tint = n.tone.of(p), name = n.icon.name)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(n.title, style = MaterialTheme.typography.titleMedium, color = p.text)
                if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = if (ground == null) p.secondary else p.text)
            }
        }
        n.act?.let { a -> W11Button(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.widthIn(max = 420.dp).fillMaxWidth()) { Text(a) } }
    }
}

@Composable
internal fun W11Empty(title: String, line: String?, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 20.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
        Text(title, style = if (line == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.titleMedium, color = if (line == null) p.secondary else p.text, textAlign = TextAlign.Center)
        line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary, textAlign = TextAlign.Center) }
    }
}

/** What just happened: green when it can be undone. */
@Composable
internal fun W11Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(12.dp)
    val ground = if (act == "Undo") W11Ink.of("goodBg", p) else if (p.dark) Color(0xFF2C2C2C) else p.card
    Row(modifier.shadow(8.dp, shape).background(ground, shape).border(1.dp, p.line, shape).heightIn(min = 48.dp).padding(start = 14.dp, end = if (act == null) 16.dp else 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Icon(if (act == "Undo") Icons.Filled.CheckCircle else Icons.Filled.Info, null, Modifier.size(20.dp), tint = if (act == "Undo") p.good else p.accent)
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.titleSmall, color = p.text)
        if (act != null) W11Button(ButtonSpec(ButtonKind.Other, true, false, Place.Page, run), Modifier) { Text(act) }
    }
}
