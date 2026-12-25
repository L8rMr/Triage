package com.alenlvovich.triage.ui.skins.vitalos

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
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Search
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
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverBar
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage

private val Pill = RoundedCornerShape(50)

/** One hairline: [page] on the page itself, else on a card. */
@Composable
internal fun Hairline(modifier: Modifier = Modifier, page: Boolean = false) = Box(modifier.fillMaxWidth().height(1.dp).background(if (page) Triage.palette.line else Triage.palette.stroke))

// MARK: Buttons

@Composable
internal fun TriageButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    val answer = b.place == Place.Yes || b.place == Place.No
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) {
        Row(modifier.minimumInteractiveComponentSize().clip(Pill).background(if (down) p.pick else Color.Transparent).focusRing(focus)
            .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            Inked(if (!b.enabled) p.hint else if (b.kind == ButtonKind.TextDanger) p.warn else c.primary, false) { content() }
        }
        return
    }
    val filled = b.kind == ButtonKind.Main || b.kind == ButtonKind.Danger
    val fill = when { !filled -> if (down) p.pick else Color.Transparent; !b.enabled -> p.track; b.kind == ButtonKind.Danger -> c.error; else -> c.primary }
        .let { if (down && filled) Color.Black.copy(alpha = 0.2f).compositeOver(it) else it }
    val ink = when { !b.enabled -> p.hint; b.kind == ButtonKind.Danger -> c.onError; b.kind == ButtonKind.Main -> c.onPrimary; else -> p.text }
    val tall = b.big || answer
    val edge = if (filled) Modifier else Modifier.border(1.5.dp, if (b.enabled) p.edge else p.track, Pill)
    Row((if (tall) modifier else modifier.minimumInteractiveComponentSize()).heightIn(min = if (tall) 54.dp else 44.dp).focusRing(focus).clip(Pill).background(fill).then(edge)
        .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = if (tall) 20.dp else 18.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
        Inked(ink, tall) { content() }
    }
}

@Composable
private fun Inked(ink: Color, tall: Boolean, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) {
    ProvideTextStyle((if (tall) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyLarge).copy(fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)) { content() }
}

/** Keyboard focus: a line outside the shape. */
@Composable
private fun Modifier.focusRing(on: Boolean): Modifier = if (on) this.border(2.dp, Triage.palette.text, Pill).padding(3.dp) else this

@Composable
internal fun TriageIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).clip(CircleShape).background(if (chosen || down) p.pick else Color.Transparent)
        .clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides if (chosen) p.accent else p.text) { content() }
    }
}

@Composable
internal fun TriageRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    Column(modifier.clip(RoundedCornerShape(16.dp)).clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.4f).padding(vertical = 2.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(60.dp).background(if (down) p.pick else p.card, CircleShape), contentAlignment = Alignment.Center) { Icon(a.icon.vector, null, Modifier.size(26.dp), tint = p.accent, name = a.icon.name) }
        Text(a.title, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Medium, color = p.text, textAlign = TextAlign.Center)
    }
}

// MARK: Switches, boxes, choices

@Composable
internal fun TriageSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    Switch(on, change, modifier, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = c.primary, checkedThumbColor = c.onPrimary, checkedBorderColor = c.primary,
        uncheckedTrackColor = Color.Transparent, uncheckedThumbColor = p.edge, uncheckedBorderColor = p.edge,
        disabledCheckedTrackColor = p.track, disabledCheckedThumbColor = p.hint, disabledUncheckedTrackColor = Color.Transparent, disabledUncheckedThumbColor = p.track, disabledUncheckedBorderColor = p.track))
}

@Composable
internal fun TriageCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme
    val on = state != ToggleableState.Off
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().clip(CircleShape).triStateToggleable(state, enabled = enabled, role = Role.Checkbox, onClick = tap).padding(10.dp) else modifier
    val fill = if (!enabled) p.track else c.primary; val ink = c.onPrimary; val edge = if (enabled) p.edge else p.track
    Canvas(base.size(20.dp)) {
        val r = CornerRadius(5.5.dp.toPx()); val w = 1.5.dp.toPx()
        if (on) drawRoundRect(fill, cornerRadius = r)
        else drawRoundRect(edge, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), r, style = androidx.compose.ui.graphics.drawscope.Stroke(w))
        val t = 2.dp.toPx(); val s = size.width
        if (state == ToggleableState.On) {
            drawLine(ink, Offset(s * 0.27f, s * 0.52f), Offset(s * 0.43f, s * 0.68f), t, StrokeCap.Round); drawLine(ink, Offset(s * 0.43f, s * 0.68f), Offset(s * 0.74f, s * 0.33f), t, StrokeCap.Round)
        } else if (state == ToggleableState.Indeterminate) drawLine(ink, Offset(s * 0.28f, s * 0.5f), Offset(s * 0.72f, s * 0.5f), t, StrokeCap.Round)
    }
}

@Composable
internal fun TriageRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val p = Triage.palette
    val base = if (tap != null) modifier.minimumInteractiveComponentSize().clip(CircleShape).selectable(on, enabled = enabled, role = Role.RadioButton, onClick = tap).padding(10.dp) else modifier
    Box(base.size(20.dp).border(if (on) 6.dp else 1.5.dp, if (!enabled) p.track else if (on) MaterialTheme.colorScheme.primary else p.edge, CircleShape))
}

@Composable
internal fun TriageChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().heightIn(min = 46.dp).border(1.dp, if (enabled) p.edge else p.track, Pill).padding(3.dp).selectableGroup(), verticalAlignment = Alignment.CenterVertically) {
        options.forEachIndexed { i, t ->
            val on = i == picked
            Box(Modifier.weight(1f).heightIn(min = 40.dp).clip(Pill).background(if (on && enabled) p.pick else Color.Transparent).selectable(on, enabled = enabled, role = Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.titleSmall, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium, color = if (!enabled) p.hint else if (on) p.text else p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun TriageChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val p = Triage.palette
    val base = modifier.minimumInteractiveComponentSize().heightIn(min = 40.dp).clip(Pill).background(if (on == true) p.pick else Color.Transparent).border(1.dp, if (on == true) p.pick else p.edge, Pill)
    Row((if (on == null) base.clickable(role = Role.Button, onClick = tap) else base.selectable(on, role = Role.RadioButton, onClick = tap)).padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        icon?.let { Icon(it.vector, null, Modifier.size(20.dp), tint = if (on == true) p.accent else p.secondary, name = it.name, chosen = on == true) }
        Text(text, style = MaterialTheme.typography.labelLarge, fontWeight = if (on == true) FontWeight.SemiBold else FontWeight.Medium, color = p.text, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TriageSlider(s: SliderSpec, modifier: Modifier) {
    val p = Triage.palette; val live = if (s.enabled) MaterialTheme.colorScheme.primary else p.hint
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(24.dp).background(p.card, CircleShape).padding(2.dp).background(if (s.enabled) p.text else p.hint, CircleShape)) },
        track = { st ->
            val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f)
            Canvas(Modifier.fillMaxWidth().height(4.dp)) {
                val r = CornerRadius(size.height / 2)
                drawRoundRect(p.track, cornerRadius = r); drawRoundRect(live, size = Size(size.width * f, size.height), cornerRadius = r)
            }
        })
}

// MARK: Fields

@Composable
internal fun TriageField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette
    val touch = remember { MutableInteractionSource() }
    val focus by touch.collectIsFocusedAsState()
    val shape = RoundedCornerShape(16.dp)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.titleMedium) { l() } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = MaterialTheme.typography.bodyLarge.merge(f.style).copy(color = if (f.enabled) p.text else p.hint), keyboardOptions = f.options, keyboardActions = f.actions,
            singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(p.accent)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).background(p.card, shape).border(if (focus) 2.dp else 1.dp, if (focus) p.accent else p.edge, shape).padding(start = if (f.lead == null) 16.dp else 12.dp, end = if (f.trail == null) 16.dp else 4.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                CompositionLocalProvider(LocalContentColor provides p.secondary) { f.lead?.invoke() }
                Box(Modifier.weight(1f).padding(vertical = 12.dp)) {
                    if (f.value.isEmpty()) CompositionLocalProvider(LocalContentColor provides p.secondary) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { f.hint?.invoke() } }
                    inner()
                }
                CompositionLocalProvider(LocalContentColor provides p.secondary) { f.trail?.invoke() }
            }
        }
    }
}

@Composable
internal fun TriageSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette
    val focus = LocalFocusManager.current
    val touch = remember { MutableInteractionSource() }
    val on by touch.collectIsFocusedAsState()
    BasicTextField(text, set, modifier.fillMaxWidth(), textStyle = MaterialTheme.typography.bodyLarge.copy(color = p.text), singleLine = true, interactionSource = touch, cursorBrush = SolidColor(p.accent),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() })) { inner ->
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).background(p.card, Pill).border(if (on) 2.dp else 1.dp, if (on) p.accent else p.edge, Pill).padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Outlined.Search, null, Modifier.size(20.dp), tint = p.secondary)
            Box(Modifier.weight(1f).padding(vertical = 10.dp)) {
                if (text.isEmpty()) Text(hint, style = MaterialTheme.typography.bodyLarge, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                inner()
            }
            if (text.isNotEmpty()) IconButton({ set("") }) { Icon(Icons.Filled.Close, "Clear", Modifier.size(18.dp), tint = p.secondary) }
        }
    }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun TriageMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(16.dp), containerColor = p.card, tonalElevation = 0.dp, shadowElevation = 12.dp, border = BorderStroke(1.dp, p.stroke), content = content)
}

@Composable
internal fun TriageMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    DropdownMenuItem({ ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } }, m.onClick, modifier, m.lead, m.trail, m.enabled, MenuDefaults.itemColors(textColor = p.text, leadingIconColor = p.secondary, trailingIconColor = p.accent, disabledTextColor = p.hint))
}

/** A window over the app that reaches every edge: the scrim, and [content] at the bottom of a phone or the middle of a tablet. */
@Composable
private fun Over(close: () -> Unit, content: @Composable (Boolean) -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette
    val window = (LocalView.current.parent as? DialogWindowProvider)?.window
    SideEffect { window?.setLayout(android.view.WindowManager.LayoutParams.MATCH_PARENT, android.view.WindowManager.LayoutParams.MATCH_PARENT); window?.setDimAmount(if (p.dark) 0.62f else 0.32f) }
    BoxWithConstraints(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = close)) {
        val wide = maxWidth >= 600.dp
        Box(Modifier.fillMaxSize().statusBarsPadding().imePadding().let { if (wide) it.navigationBarsPadding() else it }, contentAlignment = if (wide) Alignment.Center else Alignment.BottomCenter) { content(wide) }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TriageDialog(d: DialogSpec) = Over(d.close) { wide ->
    val p = Triage.palette
    val shape = if (wide) RoundedCornerShape(16.dp) else RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
    val quiet = remember { MutableInteractionSource() }
    Column((if (wide) Modifier.width(460.dp).shadow(24.dp, shape).background(p.card, shape).border(1.dp, p.stroke, shape) else Modifier.padding(top = 40.dp).fillMaxWidth().background(p.bg, shape)).clickable(quiet, null) {}
        .let { if (wide) it else it.navigationBarsPadding() }.padding(horizontal = if (wide) 24.dp else 16.dp).padding(top = 24.dp, bottom = if (wide) 24.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        d.icon?.let { CompositionLocalProvider(LocalContentColor provides p.accent) { it() } }
        d.title?.let { t -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.titleLarge) { Box(Modifier.semantics { heading() }) { t() } } } }
        d.text?.let { t -> CompositionLocalProvider(LocalContentColor provides p.secondary) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { Box(Modifier.weight(1f, fill = false)) { t() } } } }
        Spacer(Modifier.height(6.dp))
        // Cancel first, the answer last, both the same size
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp), maxItemsInEachRow = 2) {
            d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { n() } }
            Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { d.yes() }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun TriageSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    ModalBottomSheet(close, shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp), containerColor = p.bg, contentColor = p.text, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = if (p.dark) 0.62f else 0.32f),
        dragHandle = { Box(Modifier.padding(vertical = 10.dp).size(36.dp, 4.dp).background(p.edge.copy(alpha = 0.6f), Pill)) }) { Column(Modifier.navigationBarsPadding(), content = content) }
}

/** An AI question: a tall sheet, its name in the middle, the pulse under it. */
@Composable
internal fun TriageCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close) { wide ->
    val p = Triage.palette
    val shape = if (wide) RoundedCornerShape(28.dp) else RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)
    Column(Modifier.padding(top = 12.dp, bottom = if (wide) 24.dp else 0.dp).widthIn(max = 640.dp).fillMaxSize().clip(shape).background(p.bg).clickable(remember { MutableInteractionSource() }, null) {}.let { if (wide) it else it.navigationBarsPadding() }) {
        CoverBar(c)
        if (c.pulse) PulseButton(rememberHeart(), Modifier.fillMaxWidth().height(40.dp), open = null)
        Column((if (c.pad) Modifier.padding(horizontal = 16.dp).padding(top = 12.dp, bottom = 16.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
    }
}

// MARK: Readings

/** 4 high, with a tick where Triage speaks up; the tick stands clear of the bar so it shows on full and empty alike. */
@Composable
internal fun TriageMeter(m: MeterSpec, modifier: Modifier) {
    val p = Triage.palette
    val fill = m.color ?: if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else p.text
    val under = p.card
    Canvas(modifier.fillMaxWidth().height(maxOf(m.height ?: 4.dp, if (m.mark != null) 12.dp else 4.dp))) {
        val h = (m.height ?: 4.dp).toPx(); val y = (size.height - h) / 2; val r = CornerRadius(h / 2)
        drawRoundRect(p.track, Offset(0f, y), Size(size.width, h), r)
        val w = (size.width * m.fraction.coerceIn(0.0, 1.0)).toFloat()
        if (w > 0) drawRoundRect(fill, Offset(0f, y), Size(maxOf(w, h), h), r)
        m.mark?.let { k ->
            val x = (size.width * k).toFloat(); val t = 2.dp.toPx()
            drawRect(under, Offset(x - t * 1.5f, y), Size(t * 3, h))
            drawRoundRect(p.secondary, Offset(x - t / 2, 0f), Size(t, size.height), CornerRadius(t / 2))
        }
    }
}

@Composable
internal fun TriageLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    val spoken = Modifier.semantics(mergeDescendants = true) {}
    val word = if (l.stress >= 0.75) p.warn else if (l.stress >= 0.6) p.heat else p.secondary
    BoxWithConstraints(modifier.fillMaxWidth().then(press).then(spoken)) {
        val large = androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.3f
        if (maxWidth >= 620.dp && !large) Row(Modifier.heightIn(min = 48.dp).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(20.dp)) {
            Text(l.title, Modifier.width(92.dp), style = MaterialTheme.typography.bodyLarge, color = p.text)
            TriageMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier.weight(1f))
            Text(l.value, Modifier.width(170.dp), style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.text)
            if (l.note != null) Text(l.note, Modifier.width(210.dp), style = MaterialTheme.typography.bodySmall, color = word, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (l.open != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(16.dp), tint = p.hint)
        }
        else Column(Modifier.heightIn(min = 60.dp).padding(horizontal = 18.dp).padding(top = 12.dp, bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(l.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(l.value, style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary, textAlign = TextAlign.End)
                if (l.open != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(16.dp), tint = p.hint)
            }
            TriageMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
            l.note?.let { Text(it, Modifier.padding(bottom = 4.dp), style = MaterialTheme.typography.bodySmall, color = word) }
        }
    }
}

@Composable
internal fun TriageNeed(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette
    val words = @Composable { m: Modifier ->
        Row(m, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Icon(n.icon.vector, null, Modifier.padding(top = 1.dp).size(24.dp), tint = n.tone.of(p), name = n.icon.name)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(n.title, style = MaterialTheme.typography.titleMedium, color = p.text)
                if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
        }
    }
    val button = @Composable { m: Modifier -> n.act?.let { a -> TriageButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, false, Place.Page, n.run), m) { Text(a) } } }
    BoxWithConstraints(modifier.fillMaxWidth().background(p.card, RoundedCornerShape(22.dp)).padding(18.dp)) {
        if (maxWidth >= 520.dp) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) { words(Modifier.weight(1f)); button(Modifier.defaultMinSize(minWidth = 110.dp)) }
        else Column(verticalArrangement = Arrangement.spacedBy(14.dp)) { words(Modifier); button(Modifier.fillMaxWidth()) }
    }
}

@Composable
internal fun TriageEmpty(title: String, line: String?, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = if (line == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.titleMedium, color = if (line == null) p.secondary else p.text)
        line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
    }
}

@Composable
internal fun TriageNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val p = Triage.palette; val shape = RoundedCornerShape(24.dp)
    Row(modifier.shadow(10.dp, shape).background(p.card, shape).border(1.dp, if (p.dark) p.edge.copy(alpha = 0.6f) else p.edge.copy(alpha = 0.5f), shape).heightIn(min = 48.dp).padding(start = 18.dp, end = if (act == null) 18.dp else 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.text)
        if (act != null) TextButton(run) { Text(act) }
    }
}
