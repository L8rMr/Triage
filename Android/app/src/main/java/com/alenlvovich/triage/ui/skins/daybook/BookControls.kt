package com.alenlvovich.triage.ui.skins.daybook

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
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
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
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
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
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.Over
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.stopTaps
import com.alenlvovich.triage.ui.theme.Triage

@Composable
internal fun BookButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme; val t = MaterialTheme.typography
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) {
        Row(modifier.minimumInteractiveComponentSize().stitched(focus).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            Written(if (!b.enabled) p.secondary else if (b.kind == ButtonKind.TextDanger) p.warn else c.primary, t.bodyMedium.copy(fontWeight = FontWeight.Bold)) { content() }
        }
        return
    }
    val filled = b.kind == ButtonKind.Main || b.kind == ButtonKind.Danger; val tall = b.big || b.place == Place.Yes || b.place == Place.No
    val (fill, on) = if (b.kind == ButtonKind.Danger) c.error to c.onError else mainInk()
    val r = if (tall) 10.dp else 8.dp; val shape = RoundedCornerShape(r); val shade = ink("shadow", p).copy(alpha = 0.22f); val edge = p.edge
    val ground = if (!filled) (if (down) ink("highlightHover", p) else p.card) else if (down) Color.Black.copy(alpha = 0.12f).compositeOver(fill) else fill
    val paper = if (b.enabled) Modifier.drawBehind { if (!down) drawRoundRect(shade, Offset(0f, 1.5.dp.toPx()), size, CornerRadius(r.toPx())) }.clip(shape).background(ground).let { if (filled) it else it.border(1.2.dp, edge, shape) }
        else Modifier.drawBehind { drawRoundRect(edge, cornerRadius = CornerRadius(r.toPx()), style = Stroke(1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx())))) }
    Row((if (tall) modifier else modifier.minimumInteractiveComponentSize()).heightIn(min = if (tall) 50.dp else 38.dp).stitched(focus).offset(y = if (down) 1.dp else 0.dp).then(paper)
        .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = if (tall) 18.dp else 14.dp, vertical = 7.dp), Arrangement.Center, Alignment.CenterVertically) {
        Written(if (!b.enabled) p.secondary else if (filled) on else p.text, if (tall) t.titleMedium else t.titleSmall) { content() }
    }
}
@Composable
private fun Written(ink: Color, style: TextStyle, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(style.copy(textAlign = TextAlign.Center)) { content() } }

/** Keyboard focus: a dashed line in your ink, like a row of stitches. */
@Composable
private fun Modifier.stitched(on: Boolean): Modifier { val c = Triage.palette.accent; return if (!on) this else drawBehind {
    val o = 3.dp.toPx(); drawRoundRect(c, Offset(-o, -o), Size(size.width + 2 * o, size.height + 2 * o), CornerRadius(12.dp.toPx()), style = Stroke(2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))))
} }

@Composable
internal fun BookIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).stitched(focus).clip(RoundedCornerShape(10.dp)).background(if (chosen) p.pick else if (down) ink("highlightHover", p) else Color.Transparent)
        .clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalContentColor provides p.text) { content() } }
}

@Composable
internal fun BookRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette; val shade = ink("shadow", p).copy(alpha = 0.18f)
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.45f).padding(vertical = 2.dp), Arrangement.spacedBy(7.dp), Alignment.CenterHorizontally) {
        Box(Modifier.size(58.dp).drawBehind { drawCircle(shade, center = center + Offset(0f, 1.5.dp.toPx())) }.background(if (down) p.pick else p.card, CircleShape).border(1.2.dp, p.edge, CircleShape), contentAlignment = Alignment.Center) { Icon(a.icon.vector, null, Modifier.size(24.dp), tint = p.text, name = a.icon.name) }
        Text(a.title, style = MaterialTheme.typography.labelLarge, color = p.text, textAlign = TextAlign.Center)
    }
}

// MARK: Switches, boxes, choices

/** Off is an open ring at the left, on is moss with a filled dot at the right. */
@Composable
internal fun BookSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val p = Triage.palette; val moss = ink("tapeSpace", p)
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    Canvas(base.size(48.dp, 26.dp).alpha(if (enabled) 1f else 0.45f)) {
        val w = 1.5.dp.toPx(); val r = CornerRadius(size.height / 2); val dot = 8.dp.toPx(); val x = if (on) size.width - 13.dp.toPx() else 13.dp.toPx()
        drawRoundRect(if (on) moss else p.card, cornerRadius = r); drawRoundRect(p.text, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), r, style = Stroke(w))
        if (on) drawCircle(p.text, dot, Offset(x, size.height / 2)) else drawCircle(p.text, dot - w / 2, Offset(x, size.height / 2), style = Stroke(w))
    }
}

/** The tick is one pen stroke that runs past the corner. */
@Composable
internal fun BookCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette; val pen = MaterialTheme.colorScheme.primary
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(10.dp) else modifier
    Canvas(base.size(22.dp).alpha(if (enabled) 1f else 0.45f)) {
        val w = 1.5.dp.toPx(); val s = size.width; val r = CornerRadius(5.dp.toPx())
        drawRoundRect(p.card, cornerRadius = r); drawRoundRect(p.text, Offset(w / 2, w / 2), Size(s - w, s - w), r, style = Stroke(w))
        val stroke = Stroke(2.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        if (state == ToggleableState.On) drawPath(Path().apply { moveTo(s * 0.2f, s * 0.48f); quadraticTo(s * 0.34f, s * 0.6f, s * 0.42f, s * 0.76f); quadraticTo(s * 0.66f, s * 0.2f, s * 1.12f, -s * 0.14f) }, pen, style = stroke)
        else if (state == ToggleableState.Indeterminate) drawLine(pen, Offset(s * 0.27f, s / 2), Offset(s * 0.73f, s / 2), 2.8.dp.toPx(), StrokeCap.Round)
    }
}

@Composable
internal fun BookRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette; val pen = MaterialTheme.colorScheme.primary
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(10.dp) else modifier
    Canvas(base.size(22.dp).alpha(if (enabled) 1f else 0.45f)) {
        val w = 1.5.dp.toPx(); drawCircle(p.card); drawCircle(p.text, size.width / 2 - w / 2, style = Stroke(w)); if (on) drawCircle(pen, 5.5.dp.toPx())
    }
}

/** One of a few, side by side: the chosen one is highlighted and bold. */
@Composable
internal fun BookChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(9.dp); val rule = p.edge
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(shape).background(p.card).border(1.2.dp, p.edge, shape).selectableGroup().alpha(if (enabled) 1f else 0.5f)) {
        options.forEachIndexed { i, t ->
            val on = i == picked
            Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 46.dp).background(if (on) p.pick else Color.Transparent).drawBehind { if (i > 0) drawRect(rule, size = Size(1.2.dp.toPx(), size.height)) }.selectable(on, enabled = enabled, role = Role.RadioButton) { pick(i) }.padding(horizontal = 5.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.labelLarge, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = p.text, textAlign = TextAlign.Center)
            }
        }
    }
}

@Composable
internal fun BookChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(8.dp)
    val press = if (on == null) Modifier.clickable(role = Role.Button, onClick = tap) else Modifier.selectable(on, role = Role.RadioButton, onClick = tap)
    Row(modifier.minimumInteractiveComponentSize().heightIn(min = 38.dp).slip(8f, p.edge).background(if (on == true) p.pick else Color.Transparent, shape).then(press).padding(horizontal = 13.dp, vertical = 7.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        icon?.let { Icon(it.vector, null, Modifier.size(20.dp), tint = p.text, name = it.name) }
        Text(text, style = MaterialTheme.typography.labelLarge, fontWeight = if (on == true) FontWeight.Bold else FontWeight.Medium, color = p.text, maxLines = 1)
    }
}

/** A pen line: thin where it could go, thick where it has been. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun BookSlider(s: SliderSpec, modifier: Modifier) {
    val p = Triage.palette; val live = if (s.enabled) MaterialTheme.colorScheme.primary else p.edge
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(22.dp).background(p.card, CircleShape).border(2.5.dp, live, CircleShape)) },
        track = { st ->
            val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f)
            Canvas(Modifier.fillMaxWidth().height(4.dp)) { drawLine(p.edge, Offset(0f, center.y), Offset(size.width, center.y), 1.5.dp.toPx(), StrokeCap.Round); if (f > 0) drawLine(live, Offset(0f, center.y), Offset(size.width * f, center.y), 3.5.dp.toPx(), StrokeCap.Round) }
        })
}

/** A line to write on. */
@Composable
internal fun BookField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette
    BareField(f, modifier, p.text, p.secondary, p.accent) { on, inside ->
        Box(Modifier.fillMaxWidth().heightIn(min = 46.dp).drawBehind { val h = (if (on) 2.5f else 1.5f).dp.toPx(); drawRect(if (on) p.accent else p.edge, Offset(0f, size.height - h), Size(size.width, h)) }.padding(start = 6.dp), contentAlignment = Alignment.CenterStart) { inside() }
    }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun BookMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(6.dp), containerColor = p.card, tonalElevation = 0.dp, shadowElevation = 10.dp, border = BorderStroke(1.dp, p.line), content = content)
}
@Composable
internal fun BookMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    DropdownMenuItem({ ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } }, m.onClick, modifier, m.lead, m.trail, m.enabled, MenuDefaults.itemColors(textColor = p.text, leadingIconColor = p.text, trailingIconColor = p.accent, disabledTextColor = p.secondary))
}

/** A slip, taped over the page. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun BookDialog(d: DialogSpec) = Over(d.close, 0.35f) { _ ->
    val p = Triage.palette; val t = MaterialTheme.typography
    Box(Modifier.fillMaxSize().navigationBarsPadding().padding(20.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.widthIn(max = 420.dp).stopTaps(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = 12.dp).fillMaxWidth().shadow(18.dp, RoundedCornerShape(6.dp)).slip().padding(start = 22.dp, end = 22.dp, top = 26.dp, bottom = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                d.icon?.let { CompositionLocalProvider(LocalContentColor provides p.text) { it() } }
                d.title?.let { x -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(t.headlineSmall) { Box(Modifier.semantics { heading() }) { x() } } } }
                d.text?.let { x -> CompositionLocalProvider(LocalContentColor provides p.secondary) { ProvideTextStyle(t.bodyMedium) { Box(Modifier.weight(1f, fill = false)) { x() } } } }
                FlowRow(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp), maxItemsInEachRow = 2) {
                    d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 116.dp), propagateMinConstraints = true) { n() } }
                    Box(Modifier.weight(1f).widthIn(min = 116.dp), propagateMinConstraints = true) { d.yes() }
                }
            }
            Box(Modifier.size(96.dp, 24.dp).tape("tapeApps", Washi.Stripe, -1.5f))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun BookSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    ModalBottomSheet(close, shape = RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp), containerColor = p.bg, contentColor = p.text, tonalElevation = 0.dp, scrimColor = ink("shadow", p).copy(alpha = 0.5f),
        dragHandle = { Box(Modifier.padding(vertical = 10.dp).size(40.dp, 3.dp).background(p.edge, CircleShape)) }) { Column(Modifier.navigationBarsPadding(), content = content) }
}

/** A loose page over the book: the way out in your ink, whose question it is, and the pulse. */
@Composable
internal fun BookCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close, 0.45f) { wide ->
    val p = Triage.palette; val shape = if (wide) RoundedCornerShape(16.dp) else RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp)
    CompositionLocalProvider(LocalAsked provides c.pulse) {
        Column(Modifier.padding(top = 12.dp, bottom = if (wide) 24.dp else 0.dp).widthIn(max = 640.dp).fillMaxSize().let { if (wide) it else it.pastEdge(p.bg) }.clip(shape).paper().stopTaps().let { if (wide) it else it.navigationBarsPadding() }) {
            if (c.pulse) Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(start = 10.dp, end = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                val h = rememberHeart()
                BarFit({ w -> PulseButton(h, Modifier.width(w).height(28.dp).ownLayer(), open = null) }, { BeatWord(h) }, wide = 50.dp) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton(c.back ?: c.close) { Text(if (c.back != null) "Back" else c.leave) }
                        Text(c.title, Modifier.padding(start = 8.dp).semantics { heading() }, style = MaterialTheme.typography.titleSmall, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            } else CoverBar(c)
            Column((if (c.pad) Modifier.padding(horizontal = 20.dp).padding(top = 2.dp, bottom = 16.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
        }
    }
}
