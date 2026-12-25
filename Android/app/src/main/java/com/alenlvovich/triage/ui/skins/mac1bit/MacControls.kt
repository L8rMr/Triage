@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.mac1bit

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.BoxWithConstraintsScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec

/** Set by a question's own button when its answer can't be taken back: the question then shows the caution sign, and no ring. */
internal val LocalCaution = staticCompositionLocalOf<MutableState<Boolean>?> { null }

@Composable
internal fun Words(ink: Color, bold: Boolean = true, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) {
    ProvideTextStyle(MaterialTheme.typography.bodyLarge.copy(fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, textAlign = TextAlign.Center)) { content() }
}

// MARK: Buttons. White, a one-dot line, corners in steps. Pressed, it turns inside out.

@Composable
internal fun MacButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val px = LocalDot.current.px
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    val answer = b.place == Place.Yes || b.place == Place.No
    val words = b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger
    val caution = LocalCaution.current
    if (b.place == Place.Yes && b.kind == ButtonKind.Danger && caution != null) SideEffect { caution.value = true }
    val ring = b.place == Place.Yes && b.kind != ButtonKind.Danger && b.enabled
    val tall = if (b.big || answer) 32.d else 26.d
    Row(modifier.heightIn(min = 32.d).drawBehind {
        if (focus) frame(px.toFloat(), 2)
    }.clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(vertical = if (b.big || answer) 0.dp else 3.d)
        .drawBehind { val o = 4f * px; if (ring) inset(-o, -o, -o, -o) { ring(px) } }
        .heightIn(min = tall).defaultMinSize(minWidth = if (words) 32.d else 59.d).drawBehind { face(px, down, b.enabled) }.padding(horizontal = if (b.big) 6.d else 10.d, vertical = 4.d), Arrangement.Center, Alignment.CenterVertically) {
        Words(if (down) Paper else Ink, b.enabled) { content() }
    }
}

@Composable
internal fun MacIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val px = LocalDot.current.px
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    // its icon says its own color, so the whole square is turned over rather than the ink
    Box(modifier.size(32.d).drawWithContent {
        drawContent()
        if (down != chosen) drawRect(Color.White, Offset(4f * px, 4f * px), Size(size.width - 8 * px, size.height - 8 * px), blendMode = BlendMode.Difference)
        if (!enabled) dotted(px)
        if (focus) drawRect(Ink, Offset(px.toFloat(), px.toFloat()), Size(size.width - 2 * px, size.height - 2 * px), style = Stroke(2f * px))
    }.clickable(touch, null, enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalContentColor provides Ink) { content() } }
}

/** A picture button: it stands one dot off the paper, and goes down onto its shadow when pressed. */
@Composable
internal fun MacPicture(a: ActionSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val px = LocalDot.current.px
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.d)) {
        Box(Modifier.padding(end = 1.d).size(54.d, 42.d).let { if (a.enabled) it.raised(down) else it.drawBehind { dotted(px) } }, contentAlignment = Alignment.Center) {
            Icon(a.icon.vector, null, Modifier.offset(if (down) 1.d else 0.dp, if (down) 1.d else 0.dp).size(32.d), tint = if (down) Paper else Ink, name = a.icon.name)
        }
        Text(a.title, style = MaterialTheme.typography.labelMedium, color = Ink, textAlign = TextAlign.Center)
    }
}

// MARK: Boxes and circles, 12 dots

private val Circle = arrayOf("0000XXXX0000", "00XX0000XX00", "0X00000000X0", "0X00000000X0", "X0000000000X", "X0000000000X", "X0000000000X", "X0000000000X", "0X00000000X0", "0X00000000X0", "00XX0000XX00", "0000XXXX0000")
private val Center = arrayOf("00XX00", "0XXXX0", "XXXXXX", "XXXXXX", "0XXXX0", "00XX00")

private fun DrawScope.dots(u: Float, rows: Array<String>, x: Float, y: Float) = rows.forEachIndexed { j, r -> r.forEachIndexed { i, c -> if (c == 'X') box(u, x + i, y + j, 1f, 1f) } }

private fun DrawScope.checkbox(px: Int, state: ToggleableState, on: Boolean, down: Boolean) {
    val u = px.toFloat()
    drawRect(Paper)
    if (on) frame(u, if (down) 2 else 1) else dotted(px)
    when (state) {
        ToggleableState.On -> for (i in 1..10) { box(u, i.toFloat(), i.toFloat(), 1f, 1f); box(u, i.toFloat(), 11f - i, 1f, 1f) }
        ToggleableState.Indeterminate -> drawRect(Fill.Medium.brush(px), Offset(2 * u, 2 * u), Size(8 * u, 8 * u))
        ToggleableState.Off -> {}
    }
}

@Composable
internal fun MacCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val px = LocalDot.current.px; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val base = if (tap == null) modifier else modifier.size(32.d).triStateToggleable(state, touch, null, enabled, Role.Checkbox, tap).padding(10.d)
    Box(base.size(12.d).drawBehind { checkbox(px, state, enabled, down) })
}

/** There are no switches here: on or off is a box with an X. */
@Composable
internal fun MacSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val px = LocalDot.current.px; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val base = if (change == null) modifier else modifier.size(32.d).toggleable(on, touch, null, enabled, Role.Switch, change).padding(10.d)
    Box(base.size(12.d).drawBehind { checkbox(px, ToggleableState(on), enabled, down) })
}

@Composable
internal fun MacRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val u = LocalDot.current.px.toFloat(); val touch = remember { MutableInteractionSource() }
    val base = if (tap == null) modifier else modifier.size(32.d).selectable(on, touch, null, enabled, Role.RadioButton, tap).padding(10.d)
    Box(base.size(12.d).drawBehind { dots(u, Circle, 0f, 0f); if (on) dots(u, Center, 3f, 3f) })
}

/** View buttons: joined, the chosen one black. */
@Composable
internal fun MacChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val px = LocalDot.current.px
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).drawBehind { if (enabled) frame(px.toFloat()) else { drawRect(Paper); dotted(px) } }.selectableGroup()) {
        options.forEachIndexed { i, t ->
            val on = i == picked
            if (i > 0) Box(Modifier.width(1.d).fillMaxHeight().let { if (enabled) it.background(Ink) else it.filled(Fill.Down) })
            Box(Modifier.weight(1f).heightIn(min = 32.d).background(if (on && enabled) Ink else Color.Transparent).selectable(on, enabled = enabled, role = Role.RadioButton) { pick(i) }.padding(horizontal = 3.d, vertical = 6.d), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.bodyLarge, fontWeight = if (enabled) FontWeight.Bold else FontWeight.Normal, color = if (on && enabled) Paper else Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun MacChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val px = LocalDot.current.px; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val black = down || on == true
    val base = modifier.heightIn(min = 32.d)
    Row((if (on == null) base.clickable(touch, null, role = Role.Button, onClick = tap) else base.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)).padding(vertical = 3.d).heightIn(min = 26.d)
        .drawBehind { face(px, black, true) }.padding(horizontal = 9.d, vertical = 4.d), horizontalArrangement = Arrangement.spacedBy(6.d), verticalAlignment = Alignment.CenterVertically) {
        icon?.let { Icon(it.vector, null, Modifier.size(16.d), tint = if (black) Paper else Ink, name = it.name) }
        Text(text, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Bold, color = if (black) Paper else Ink, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun MacSlider(s: SliderSpec, modifier: Modifier) {
    val px = LocalDot.current.px; val u = px.toFloat()
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(12.d, 20.d).drawBehind { if (s.enabled) { frame(u); box(u, 5f, 5f, 2f, 10f) } }) },
        track = { Box(Modifier.fillMaxWidth().height(6.d).drawBehind { if (s.enabled) { frame(u); drawRect(Fill.Light.brush(px), Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u)) } else dotted(px) }) })
}

// MARK: Fields

/** A one-dot box and a blinking bar. What you could write is said under it, never inside. */
@Composable
internal fun MacField(f: FieldSpec, modifier: Modifier) {
    val px = LocalDot.current.px
    val touch = remember { MutableInteractionSource() }
    val focus by touch.collectIsFocusedAsState()
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.d)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides Ink) { ProvideTextStyle(MaterialTheme.typography.titleMedium) { l() } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = MaterialTheme.typography.bodyLarge.merge(f.style).copy(color = Ink), keyboardOptions = f.options, keyboardActions = f.actions, singleLine = f.single,
            maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(Ink)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 32.d).drawBehind { if (f.enabled) frame(px.toFloat(), if (focus) 2 else 1) else { drawRect(Paper); dotted(px) } }.padding(start = 6.d, end = if (f.trail == null) 6.d else 0.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.d)) {
                CompositionLocalProvider(LocalContentColor provides Ink) { f.lead?.invoke() }
                Box(Modifier.weight(1f).padding(vertical = 6.d)) { inner() }
                CompositionLocalProvider(LocalContentColor provides Ink) { f.trail?.invoke() }
            }
        }
        f.hint?.let { h -> CompositionLocalProvider(LocalContentColor provides Ink) { ProvideTextStyle(MaterialTheme.typography.bodySmall) { h() } } }
    }
}

/** The box alone: the Tools page puts its own name before it. */
@Composable
internal fun FindBox(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val u = LocalDot.current.px.toFloat(); val focus = LocalFocusManager.current
    val touch = remember { MutableInteractionSource() }; val on by touch.collectIsFocusedAsState()
    BasicTextField(text, set, modifier.semantics { contentDescription = hint }, textStyle = MaterialTheme.typography.bodyLarge.copy(color = Ink), singleLine = true, interactionSource = touch, cursorBrush = SolidColor(Ink),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() })) { inner ->
        Row(Modifier.heightIn(min = 32.d).drawBehind { frame(u, if (on) 2 else 1) }.padding(start = 6.d), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).padding(vertical = 6.d)) { inner() }
            if (text.isNotEmpty()) MacIconButton(true, false, Modifier, { set("") }) { Icon(Icons.Filled.Close, "Clear", tint = Ink) }
        }
    }
}

@Composable
internal fun MacSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) = Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(3.d)) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.d)) {
        Text("Find:", style = MaterialTheme.typography.titleMedium, color = Ink)
        FindBox(text, hint, Modifier.weight(1f), set, go)
    }
    if (text.isEmpty()) Text(hint, style = MaterialTheme.typography.bodySmall, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

// MARK: Menus

/** Under what opened it, or above when there's no room; whole on the screen. */
private class Under(private val gap: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val w = popupContentSize.width; val h = popupContentSize.height
        val x = if (anchorBounds.left + w <= windowSize.width - gap) anchorBounds.left else anchorBounds.right - w
        val y = if (anchorBounds.bottom + h <= windowSize.height - gap) anchorBounds.bottom else anchorBounds.top - h
        return IntOffset(x.coerceIn(gap, maxOf(gap, windowSize.width - w - gap)), y.coerceIn(gap, maxOf(gap, windowSize.height - h - gap)))
    }
}

@Composable
internal fun MacMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    if (!open) return
    Popup(Under(4 * LocalDot.current.px), close, PopupProperties(focusable = true)) {
        Column(Modifier.padding(end = 1.d, bottom = 1.d).raised().padding(1.d).then(modifier).widthIn(min = 100.d, max = 230.d).width(IntrinsicSize.Max).verticalScroll(rememberScrollState()).padding(vertical = 3.d), content = content)
    }
}

@Composable
internal fun MacMenuItem(m: MenuSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(modifier.fillMaxWidth().heightIn(min = 30.d).background(if (down) Ink else Paper).clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).padding(horizontal = 9.d, vertical = 4.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.d)) {
        CompositionLocalProvider(LocalContentColor provides if (down) Paper else Ink) {
            m.lead?.let { l -> Box(Modifier.width(16.d), contentAlignment = Alignment.Center) { l() } }
            Box(Modifier.weight(1f)) { ProvideTextStyle(MaterialTheme.typography.bodyLarge.copy(fontWeight = if (m.enabled) FontWeight.Bold else FontWeight.Normal)) { m.text() } }
            m.trail?.invoke()
        }
    }
}

// MARK: Questions and slips

/** A window over the app that dims nothing: what's behind stays black and white. */
@Composable
private fun Over(close: () -> Unit, content: @Composable BoxWithConstraintsScope.() -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(0f)
    BoxWithConstraints(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = close).systemBarsPadding().imePadding(), content = content)
}
@Composable private fun Modifier.quiet() = clickable(remember { MutableInteractionSource() }, null) {}

/** The sign at the left, the question in bold, the likely answer last with a ring. A fifth of the screen stays above it. */
@Composable
internal fun MacDialog(d: DialogSpec) = Over(d.close) {
    val caution = remember { mutableStateOf(false) }
    val above = (maxHeight - 60.d) / 5
    val narrow = maxWidth < 220.d
    Column(Modifier.align(Alignment.TopCenter).padding(top = above, start = 8.d, end = 8.d, bottom = 8.d).widthIn(max = 380.d).fillMaxWidth().slip().quiet().padding(start = if (narrow) 13.d else 17.d, end = 17.d, top = 19.d, bottom = 19.d)) {
        Row(Modifier.weight(1f, fill = false), horizontalArrangement = Arrangement.spacedBy(13.d)) {
            if (!narrow) Icon(if (caution.value) Icons.Filled.Warning else Icons.Filled.Computer, null, Modifier.size(32.d), tint = Ink, name = if (caution.value) "warning" else "appmark")
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.d)) {
                d.title?.let { t -> CompositionLocalProvider(LocalContentColor provides Ink) { ProvideTextStyle(MaterialTheme.typography.titleMedium) { Box(Modifier.semantics { heading() }) { t() } } } }
                d.text?.let { t -> CompositionLocalProvider(LocalContentColor provides Ink) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { t() } } }
            }
        }
        CompositionLocalProvider(LocalCaution provides caution) {
            FlowRow(Modifier.fillMaxWidth().padding(top = 23.d), horizontalArrangement = Arrangement.spacedBy(13.d, Alignment.End), verticalArrangement = Arrangement.spacedBy(13.d)) { d.no?.invoke(); d.yes() }
        }
    }
}

/** A slip: a window from the foot of the page, closed by its box. */
@Composable
internal fun MacSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Over(close) {
    Column(Modifier.align(if (maxWidth > 400.d) Alignment.Center else Alignment.BottomCenter).padding(start = 3.d, end = 3.d, bottom = 6.d, top = 24.d).widthIn(max = 380.d).fillMaxWidth().slip().quiet().padding(4.d)) {
        TitleBar(null, "Close", close)
        Column(Modifier.weight(1f, fill = false).padding(top = 10.d, bottom = 4.d), content = content)
    }
}

/** An AI question or a picker: a tall slip, "Not Now" at its top left. */
@Composable
internal fun MacCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close) {
    val side = if (maxWidth < 220.d) 0.dp else 66.d
    Column(Modifier.align(Alignment.Center).padding(start = 3.d, end = 3.d, top = if (maxHeight > 420.d) 20.d else 2.d, bottom = 6.d).widthIn(max = 420.d).fillMaxSize().slip().quiet().padding(4.d)) {
        Row(Modifier.fillMaxWidth().ruled(top = false).padding(bottom = 1.d).heightIn(min = 32.d), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.heightIn(min = 32.d).widthIn(min = side).clickable(role = Role.Button, onClick = c.back ?: c.close).padding(horizontal = 9.d), contentAlignment = Alignment.CenterStart) { Text(if (c.back != null) "Back" else c.leave, style = MaterialTheme.typography.bodyLarge, color = Ink) }
            Text(c.title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = Ink, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(Modifier.widthIn(min = if (side == 0.dp) 9.d else side), Arrangement.End, Alignment.CenterVertically) { c.actions?.invoke() }
        }
        Column((if (c.pad) Modifier.padding(start = 9.d, end = 9.d, top = 7.d, bottom = 9.d) else Modifier).weight(1f).fillMaxWidth(), content = content)
    }
}

/** A window's title bar: six lines, a close box, and the name in the middle on white. */
@Composable
internal fun TitleBar(title: String?, way: String, close: () -> Unit, line: String? = null, right: (@Composable RowScope.() -> Unit)? = null) {
    val u = LocalDot.current.px.toFloat()
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(Modifier.fillMaxWidth().ruled(top = false).padding(bottom = 1.d).heightIn(min = 32.d).drawBehind {
        val top = ((size.height / u - 11) / 2).toInt().toFloat()
        for (i in 0..5) box(u, 1f, top + i * 2, size.width / u - 2, 1f)
    }, verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(32.d).clickable(touch, null, role = Role.Button, onClickLabel = way, onClick = close).semantics { contentDescription = way }.drawBehind {
            // the same rounding as the lines, so the box sits on them
            val top = ((size.height / u - 11) / 2).toInt().toFloat()
            box(u, 8f, top - 1, 13f, 13f, Paper); inset(9 * u, top * u, size.width - 20 * u, size.height - (top + 11) * u) { frame(u, if (down) 2 else 1) }
        })
        Box(Modifier.weight(1f).padding(end = if (right == null) 32.d else 0.dp), contentAlignment = Alignment.Center) {
            if (title != null) Column(Modifier.background(Paper).padding(horizontal = 8.d).semantics(mergeDescendants = true) { heading() }, horizontalAlignment = Alignment.CenterHorizontally) {
                Text(title, style = MaterialTheme.typography.titleMedium, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                line?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        }
        if (right != null) Row(Modifier.background(Paper), verticalAlignment = Alignment.CenterVertically) { right() }
    }
}

/** One plain fact a line, with a dot before it. */
@Composable
internal fun MacFacts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(2.d)) {
    for ((_, text) in rows) Row(horizontalArrangement = Arrangement.spacedBy(6.d)) {
        Text("•", Modifier.width(7.d).clearAndSetSemantics {}, style = MaterialTheme.typography.bodyLarge, color = Ink); Text(text, style = MaterialTheme.typography.bodyLarge, color = Ink)
    }
}

// MARK: Readings

@Composable
internal fun MacMeter(m: MeterSpec, modifier: Modifier) {
    val px = LocalDot.current.px
    // used is the medium pattern; when it's more than it should be, darker, then black. The words say it too.
    val fill = if (m.stress >= 0.75) null else if (m.stress >= 0.6) Fill.Dark else Fill.Medium
    Box(modifier.fillMaxWidth().height(if ((m.height ?: 11.dp) < 6.dp) 9.d else 11.d).drawBehind {
        val u = px.toFloat(); frame(u)
        val w = (Math.round((size.width - 2 * u) * m.fraction.coerceIn(0.0, 1.0) / u) * u).toFloat()
        if (w > 0) { if (fill == null) drawRect(Ink, Offset(u, u), Size(w, size.height - 2 * u)) else drawRect(fill.brush(px), Offset(u, u), Size(w, size.height - 2 * u)); if (u + w < size.width - u) drawRect(Ink, Offset(u + w, 0f), Size(u, size.height)) }
    })
}

@Composable
internal fun MacLevel(l: LevelSpec, modifier: Modifier) {
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.padding(start = 10.d, end = 10.d, top = 5.d, bottom = 3.d), verticalArrangement = Arrangement.spacedBy(3.d)) {
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(l.title, style = MaterialTheme.typography.titleMedium.copy(lineHeight = MaterialTheme.typography.titleMedium.fontSize), color = Ink)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(l.value, style = MaterialTheme.typography.bodyLarge.copy(lineHeight = MaterialTheme.typography.bodyLarge.fontSize), color = Ink)
                if (l.open != null) Text("▸", Modifier.width(12.d).clearAndSetSemantics {}, style = MaterialTheme.typography.bodyLarge.copy(lineHeight = MaterialTheme.typography.bodyLarge.fontSize), color = Ink, textAlign = TextAlign.End)
            }
        }
        MacMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
        l.note?.let { Text(it, Modifier.padding(bottom = 2.d), style = MaterialTheme.typography.bodySmall, color = Ink) }
    }
}

@Composable
internal fun MacProgress(fraction: Float?, modifier: Modifier) {
    val px = LocalDot.current.px
    // four steps of one dot, then around again: slanted lines that walk to the left
    val step = if (fraction == null) rememberInfiniteTransition(label = "wait").animateFloat(0f, 4f, infiniteRepeatable(tween(400, easing = LinearEasing)), label = "step") else null
    Box((if (fraction == null) modifier.progressSemantics() else modifier.progressSemantics(fraction.coerceIn(0f, 1f))).fillMaxWidth().height(12.d).drawBehind {
        val u = px.toFloat(); frame(u)
        val inside = size.width - 2 * u; val tall = size.height - 2 * u
        if (step != null) clipRect(u, u, size.width - u, size.height - u) { translate(-step.value.toInt().coerceIn(0, 3) * u) { drawRect(Fill.Slanted.brush(px), Offset(u, u), Size(inside + 4 * u, tall)) } }
        else { val w = Math.round(inside * (fraction ?: 0f).coerceIn(0f, 1f) / u) * u; if (w > 0) { drawRect(Fill.Dark.brush(px), Offset(u, u), Size(w, tall)); if (u + w < size.width - u) drawRect(Ink, Offset(u + w, 0f), Size(u, size.height)) } }
    })
}

/** Please wait: a round clock whose hand goes around in eight steps. */
@Composable
internal fun MacWatch(modifier: Modifier) {
    val u = LocalDot.current.px.toFloat()
    val step = rememberInfiniteTransition(label = "wait").animateFloat(0f, 8f, infiniteRepeatable(tween(1600, easing = LinearEasing)), label = "hand")
    Box(modifier.progressSemantics().requiredSize(12.d).drawBehind {
        dots(u, Circle, 0f, 0f)
        val (dx, dy) = listOf(0 to -1, 1 to -1, 1 to 0, 1 to 1, 0 to 1, -1 to 1, -1 to 0, -1 to -1)[step.value.toInt().coerceIn(0, 7)]
        for (i in 0..3) box(u, 5f + dx * i + (if (dx > 0) 1 else 0), 5f + dy * i + (if (dy > 0) 1 else 0), if (dx == 0) 2f else 1f, if (dy == 0) 2f else 1f)
    })
}

@Composable
internal fun MacNeed(n: NeedSpec, modifier: Modifier) = Column(modifier.fillMaxWidth().framed().padding(10.d), verticalArrangement = Arrangement.spacedBy(8.d)) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.d)) {
        Icon(n.icon.vector, null, Modifier.size(32.d), tint = Ink, name = n.icon.name)
        Column(Modifier.weight(1f)) {
            Text(n.title, style = MaterialTheme.typography.titleMedium, color = Ink)
            if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyLarge, color = Ink)
        }
    }
    n.act?.let { a -> MacButton(ButtonSpec(ButtonKind.Other, true, true, Place.Page, n.run), Modifier.align(Alignment.End).widthIn(min = 100.d)) { Text(a) } }
}

@Composable
internal fun MacEmpty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(horizontal = 12.d, vertical = 16.d), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.d)) {
    Text(title, style = if (line == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.titleMedium, color = Ink, textAlign = TextAlign.Center)
    line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = Ink, textAlign = TextAlign.Center) }
}

/** What happened, on a slip of its own, with Undo. */
@Composable
internal fun MacNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.padding(end = 1.d, bottom = 1.d).raised().heightIn(min = 40.d).padding(start = 10.d, end = 10.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.d)) {
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 8.d), style = MaterialTheme.typography.bodyLarge, color = Ink)
    if (act != null) MacButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, run), Modifier) { Text(act) }
}
