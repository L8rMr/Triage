@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.apple

import com.alenlvovich.triage.ui.theme.LocalPalette
import com.alenlvovich.triage.ui.skin.ownLayer
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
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
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.glance.appwidget.cornerRadius
import com.alenlvovich.triage.feature.widgets.tone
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
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.Tone
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage

// First-party, today: content first, and the few controls that float do it on glass. Color means the pulse, something
// you can press, or a warning. Android draws the glass flat, at the strength it has over a plain page.

/** The theme's extra colors, light or dark. */
internal class Glass(val dark: Boolean) {
    val fill = if (dark) Color(0xFF212124) else Color(0xFFF8F8FB)
    val rim = if (dark) Color(0x33FFFFFF) else Color(0xF2FFFFFF)
    val line = if (dark) Color(0x73000000) else Color(0x12000000)
    val sheet = if (dark) Color(0xFF1C1C1E) else Color(0xFFF0F0F5)
    val alert = if (dark) Color(0xFF2C2C2F) else Color(0xFFF9F9FB)
    val gray = if (dark) Color(0x52767680) else Color(0x33767680)
    val search = if (dark) Color(0x42767680) else Color(0x1F767680)
    val track = if (dark) Color(0x61767680) else Color(0x33767680)
    val meter = if (dark) Color(0xFFAEAEB4) else Color(0xFF6C6C72)
    val mark = if (dark) Color(0xFF7C7C82) else Color(0xFF8E8E93)
    val picked = if (dark) Color(0x24EBEBF5) else Color(0x1C3C3C43)
    val line2 = if (dark) Color(0x26EBEBF5) else Color(0x293C3C43)
    val thumb = if (dark) Color(0xFF636369) else Color.White
}
internal val glass: Glass @Composable get() { val d = Triage.palette.dark; return remember(d) { Glass(d) } }
/** The accent as a fill. As words in the dark it's lighter ([Triage.palette]), so it can be read. */
internal val Fill = Color(0xFF0C7D58)
internal val Capsule = RoundedCornerShape(50)

/** A floating piece: a soft shadow, a bright rim. */
@Composable
internal fun Modifier.floating(shape: Shape, up: Dp = 10.dp): Modifier {
    val g = glass
    return shadow(up, shape, ambientColor = Color.Black.copy(alpha = 0.18f), spotColor = Color.Black.copy(alpha = 0.18f)).background(g.fill, shape).border(0.75.dp, if (g.dark) g.rim else g.line, shape)
}

/** The small pulse comes out of the glass at one end and goes back in at the other. Its own layer, so only the line is drawn again. */
internal fun Modifier.feather(ground: Color) = drawWithContent {
    drawContent(); val w = 10.dp.toPx()
    drawRect(Brush.horizontalGradient(listOf(ground, ground.copy(alpha = 0f)), 0f, w), Offset(-1f, 0f), Size(w + 1f, size.height))
    drawRect(Brush.horizontalGradient(listOf(ground.copy(alpha = 0f), ground), size.width - w, size.width), Offset(size.width - w, 0f), Size(w + 1f, size.height))
}.ownLayer()

@Composable internal fun Sep(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(0.75.dp).background(glass.line2))

// MARK: Buttons

@Composable
internal fun AppleButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = MaterialTheme.colorScheme; val g = glass
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val answer = b.place == Place.Yes || b.place == Place.No; val tall = b.big || answer
    val words = b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger
    val main = b.kind == ButtonKind.Main
    // someone's own color for buttons, or the theme's
    val live = if (c.primary == p.accent) Fill else c.primary
    val fill = when { words -> Color.Transparent; main && b.enabled -> if (down) lerp(live, Color.Black, 0.14f) else live; down -> g.gray.copy(alpha = minOf(1f, g.gray.alpha * 2)); else -> g.gray }
    val ink = when { !b.enabled -> g.mark; main -> if (c.primary == p.accent) Color.White else c.onPrimary; b.kind == ButtonKind.Danger || b.kind == ButtonKind.TextDanger -> p.warn
        // almost the accent: a picture inside a link takes its color, one beside plain words doesn't (AppleSkin.Icon)
        words -> c.primary.copy(alpha = 0.996f); else -> p.text }
    Row((if (tall) modifier else modifier.heightIn(min = 44.dp)).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(vertical = if (tall || words) 0.dp else 4.dp)
        .let { if (focus) it.border(3.dp, live.copy(alpha = 0.55f), Capsule).padding(3.dp) else it }.scale(if (down && main) 0.97f else 1f).clip(Capsule).background(fill)
        .heightIn(min = if (tall) 50.dp else 36.dp).padding(horizontal = if (words) 8.dp else if (tall) 18.dp else 16.dp, vertical = 6.dp).alpha(if (down && words) 0.5f else 1f), Arrangement.Center, Alignment.CenterVertically) {
        CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle((if (words) MaterialTheme.typography.bodyLarge else if (tall) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleSmall).copy(textAlign = TextAlign.Center)) { content() } }
    }
}

@Composable
internal fun AppleIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Box(modifier.size(44.dp).clip(CircleShape).background(if (chosen || down) glass.picked else Color.Transparent).clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.35f), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides Triage.palette.text) { content() }
    }
}

/** A white tile with a drawing over a word. */
@Composable
internal fun AppleTile(a: ActionSpec, modifier: Modifier, tall: Boolean = false) {
    val p = Triage.palette; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Column(modifier.heightIn(min = if (tall) 80.dp else 66.dp).clip(RoundedCornerShape(22.dp)).background(if (down) lerp(p.card, p.text, 0.1f) else p.card).clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.35f).padding(horizontal = 3.dp, vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, if (tall) Alignment.Top else Alignment.CenterVertically)) {
        Icon(a.icon.vector, null, Modifier.size(25.dp), tint = p.text, name = a.icon.name)
        Text(a.title, style = MaterialTheme.typography.labelMedium, color = p.text, textAlign = TextAlign.Center)
    }
}

// MARK: Switches and choices

@Composable
internal fun AppleSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val at by animateFloatAsState(if (on) 1f else 0f, tween(200), label = "slide"); val g = glass; val c = MaterialTheme.colorScheme; val p = Triage.palette
    val live = if (c.primary == p.accent) Fill else c.primary
    val base = if (change == null) modifier else modifier.toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change).padding(vertical = 8.dp)
    Box(base.size(62.dp, 28.dp).alpha(if (enabled) 1f else 0.35f).clip(Capsule).background(g.gray).background(live.copy(alpha = at))) { Box(Modifier.offset(2.dp + (21 * at).dp, 2.dp).size(37.dp, 24.dp).shadow(2.dp, Capsule).background(Color.White, Capsule)) }
}

/** A round tick, 24 across. */
@Composable
internal fun AppleCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val g = glass; val on = state != ToggleableState.Off
    val base = if (tap == null) modifier else modifier.size(44.dp).triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(10.dp)
    Canvas(base.size(24.dp).alpha(if (enabled) 1f else 0.35f)) {
        val r = size.minDimension / 2; val w = 2.dp.toPx(); val s = size.width
        if (!on) drawCircle(g.mark, r - 1.5.dp.toPx(), style = Stroke(1.25.dp.toPx())) else drawCircle(Fill, r - 1.dp.toPx())
        if (state == ToggleableState.On) drawPath(Path().apply { moveTo(s * 0.3f, s * 0.52f); lineTo(s * 0.44f, s * 0.66f); lineTo(s * 0.7f, s * 0.36f) }, Color.White, style = Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round))
        else if (state == ToggleableState.Indeterminate) drawLine(Color.White, Offset(s * 0.32f, s / 2), Offset(s * 0.68f, s / 2), w, StrokeCap.Round)
    }
}

/** One of a few: a tick at the end of the chosen row, nothing on the others. */
@Composable
internal fun AppleRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.size(44.dp).selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(11.dp)
    val c = Triage.palette.accent
    Canvas(base.size(22.dp).alpha(if (enabled) 1f else 0.35f)) { val s = size.width; if (on) drawPath(Path().apply { moveTo(s * 0.2f, s * 0.53f); lineTo(s * 0.42f, s * 0.76f); lineTo(s * 0.82f, s * 0.26f) }, c, style = Stroke(2.4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)) }
}

@Composable
internal fun AppleChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val p = Triage.palette; val g = glass
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).alpha(if (enabled) 1f else 0.35f).clip(Capsule).background(g.search).padding(3.dp).selectableGroup()) {
        options.forEachIndexed { i, t ->
            val on = i == picked
            Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 38.dp).let { if (on) it.shadow(3.dp, Capsule).background(g.thumb, Capsule) else it }.selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp, vertical = 5.dp), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.labelLarge, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun AppleChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val p = Triage.palette; val lit = on == true; val touch = remember { MutableInteractionSource() }; val base = modifier.heightIn(min = 44.dp)
    Row((if (on == null) base.clickable(touch, null, role = Role.Button, onClick = tap) else base.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)).padding(vertical = 4.dp).clip(Capsule).background(if (lit) Fill.copy(alpha = if (p.dark) 0.36f else 0.14f) else p.card).heightIn(min = 36.dp).padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        val ink = if (lit) p.accent.copy(alpha = 0.996f) else p.text
        icon?.let { Icon(it.vector, null, Modifier.size(20.dp), tint = ink, name = it.name) }
        Text(text, style = MaterialTheme.typography.labelLarge, fontWeight = if (lit) FontWeight.SemiBold else FontWeight.Normal, color = ink, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AppleSlider(s: SliderSpec, modifier: Modifier) {
    val g = glass; val c = MaterialTheme.colorScheme; val live = if (!s.enabled) g.mark else if (c.primary == Triage.palette.accent) Fill else c.primary
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(36.dp, 24.dp).shadow(4.dp, Capsule).background(Color.White, Capsule)) },
        track = { st ->
            val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f)
            Canvas(Modifier.fillMaxWidth().height(6.dp)) { val r = CornerRadius(size.height / 2); drawRoundRect(g.track, cornerRadius = r); drawRoundRect(live, size = Size(size.width * f, size.height), cornerRadius = r) }
        })
}

// MARK: Fields

@Composable
internal fun AppleField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette; val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState(); val shape = RoundedCornerShape(26.dp)
    val ground = LocalFieldFill.current ?: p.card
    Column(modifier, verticalArrangement = Arrangement.spacedBy(7.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.titleSmall) { Box(Modifier.padding(start = 16.dp)) { l() } } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = MaterialTheme.typography.bodyLarge.merge(f.style).copy(color = if (f.enabled) p.text else glass.mark), keyboardOptions = f.options, keyboardActions = f.actions, singleLine = f.single,
            maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(p.accent)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 50.dp).background(ground, shape).border(2.dp, if (focus) Fill.copy(alpha = 0.55f) else Color.Transparent, shape).padding(start = 16.dp, end = if (f.trail == null) 16.dp else 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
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
/** What a field sits on when it isn't the page: gray inside an alert. */
internal val LocalFieldFill = staticCompositionLocalOf<Color?> { null }

@Composable
internal fun AppleSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette; val focus = LocalFocusManager.current
    BasicTextField(text, set, modifier.fillMaxWidth(), textStyle = MaterialTheme.typography.bodyLarge.copy(color = p.text), singleLine = true, cursorBrush = SolidColor(p.accent),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() })) { inner ->
        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).background(glass.search, Capsule).padding(start = 15.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            Icon(Icons.Outlined.Search, null, Modifier.size(20.dp), tint = p.secondary)
            Box(Modifier.weight(1f)) { if (text.isEmpty()) Text(hint, style = MaterialTheme.typography.bodyLarge, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis); inner() }
            if (text.isNotEmpty()) AppleIconButton(true, false, Modifier, { set("") }) { Icon(Icons.Filled.Close, "Clear", Modifier.size(18.dp), tint = p.secondary) }
        }
    }
}

// MARK: Menus, alerts, and sheets

@Composable
internal fun AppleMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) { val g = glass
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(24.dp), containerColor = g.alert, tonalElevation = 0.dp, shadowElevation = 16.dp, border = BorderStroke(0.75.dp, if (g.dark) g.rim else g.line), content = content) }

@Composable
internal fun AppleMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().clickable(enabled = m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 46.dp).padding(horizontal = 18.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        CompositionLocalProvider(LocalContentColor provides if (m.enabled) p.text else glass.mark) {
            m.lead?.let { Box(Modifier.size(24.dp), contentAlignment = Alignment.Center) { it() } }
            Box(Modifier.weight(1f)) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } }
            m.trail?.invoke()
        }
    }
}

@Composable
internal fun AppleAlert(d: DialogSpec) = Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val g = glass; val shape = RoundedCornerShape(32.dp)
    EveryEdge(if (p.dark) 0.45f else 0.22f)
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).systemBarsPadding().imePadding().padding(24.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 330.dp).fillMaxWidth().shadow(24.dp, shape).background(g.alert, shape).border(0.75.dp, if (g.dark) g.rim else g.line, shape).clickable(remember { MutableInteractionSource() }, null) {}.padding(horizontal = 16.dp).padding(top = 22.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            CompositionLocalProvider(LocalFieldFill provides g.search) {
                d.title?.let { t -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.titleMedium) { Box(Modifier.padding(horizontal = 8.dp).semantics { heading() }) { t() } } } }
                d.text?.let { t -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.bodyMedium) { Box(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()).padding(horizontal = 8.dp)) { t() } } } }
            }
            FlowRow(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), maxItemsInEachRow = 2) {
                // the answer says what it does, so it gets more of the row; with large text each has a row
                val least = (112 * LocalDensity.current.fontScale).dp
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = least), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1.4f).widthIn(min = least), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

private val SheetShape = RoundedCornerShape(38.dp)
@Composable private fun Grab(modifier: Modifier = Modifier) = Box(modifier.padding(top = 6.dp).size(36.dp, 5.dp).background(glass.mark.copy(alpha = 0.6f), Capsule))

/** In the dark a sheet is already as light as a card on the page, so what lies on it is one step lighter. */
@Composable
private fun Raised(content: @Composable () -> Unit) { val p = Triage.palette; CompositionLocalProvider(LocalPalette provides if (p.dark) p.copy(card = glass.alert) else p, content = content) }

/** A sheet floating 8 off the edges. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AppleSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(close, shape = RectangleShape, containerColor = Color.Transparent, contentColor = Triage.palette.text, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = if (Triage.palette.dark) 0.45f else 0.22f), dragHandle = null, contentWindowInsets = { WindowInsets(0, 0, 0, 0) }) {
    Column(Modifier.padding(start = 8.dp, end = 8.dp, bottom = 8.dp).fillMaxWidth().clip(SheetShape).background(glass.sheet)) {
        Grab(Modifier.align(Alignment.CenterHorizontally)); Raised { Column(Modifier.padding(top = 14.dp).navigationBarsPadding(), content = content) }
    }
}

/** An AI's question, or a picker: the way out in glass at the left, whose it is in the middle, a small pulse at the right. */
@Composable
internal fun AppleCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val h = rememberHeart()
    EveryEdge(if (p.dark) 0.45f else 0.22f)
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = c.leave, onClick = c.close).statusBarsPadding().imePadding(), contentAlignment = Alignment.BottomCenter) {
        Column(Modifier.padding(start = 8.dp, end = 8.dp, top = 20.dp, bottom = 8.dp).widthIn(max = 640.dp).fillMaxSize().clip(SheetShape).background(glass.sheet).clickable(remember { MutableInteractionSource() }, null) {}, horizontalAlignment = Alignment.CenterHorizontally) {
            Grab()
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
                Pill(c.back ?: c.close) { if (c.back != null) Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", Modifier.size(22.dp), tint = p.text) else Text(c.leave, style = MaterialTheme.typography.bodyLarge, color = p.text) }
                Text(c.title, Modifier.weight(1f).padding(horizontal = 8.dp).semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = p.text, textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (c.actions != null) c.actions.invoke()
                else if (c.pulse && LocalDensity.current.fontScale < 1.3f) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    PulseButton(h, Modifier.size(50.dp, 22.dp).feather(glass.sheet), open = null); h.number?.let { Text("$it", style = MaterialTheme.typography.titleSmall.copy(fontFeatureSettings = "tnum"), color = p.text) }
                }
            }
            val body = (if (c.pad) Modifier.padding(horizontal = 20.dp).padding(top = 12.dp, bottom = 14.dp).navigationBarsPadding() else Modifier).weight(1f).fillMaxWidth()
            Raised { Column(body, content = content) }
        }
    }
}

/** A glass capsule with one thing in it. */
@Composable
internal fun Pill(onClick: () -> Unit, modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) = Row(modifier.floating(Capsule).clip(Capsule).clickable(role = Role.Button, onClick = onClick).heightIn(min = 44.dp).widthIn(min = 44.dp).padding(horizontal = 11.dp), Arrangement.Center, Alignment.CenterVertically, content)

// MARK: Readings

@Composable
internal fun AppleMeter(m: MeterSpec, modifier: Modifier) {
    val p = Triage.palette; val g = glass; val fill = if (m.stress >= 0.75) p.warn else if (m.stress >= 0.6) p.heat else m.color?.takeIf { it != p.accent } ?: g.meter
    Canvas(modifier.fillMaxWidth().height(6.dp)) {
        val r = CornerRadius(size.height / 2); drawRoundRect(g.track, cornerRadius = r)
        clipPath(Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), r)) }) { drawRect(fill, size = Size((size.width * m.fraction.coerceIn(0.0, 1.0)).toFloat(), size.height)) }
    }
}

@Composable
internal fun AppleLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth().let { m -> l.open?.let { m.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = it) } ?: m }.semantics(mergeDescendants = true) {}.padding(start = 16.dp, end = 16.dp, top = 11.dp, bottom = 13.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceBetween) { Text(l.title, style = MaterialTheme.typography.bodyLarge, color = p.text); Text(l.value, style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary) }
            if (l.open != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(14.dp), tint = glass.mark)
        }
        AppleMeter(MeterSpec(l.fraction, l.stress), Modifier)
        l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (l.stress >= 0.75) p.warn else if (l.stress >= 0.6) p.heat else p.secondary) }
    }
}

/** Eight petals, one after another. */
@Composable
internal fun ApplePetals(modifier: Modifier, color: Color) {
    val step = rememberInfiniteTransition(label = "wait").animateFloat(0f, 8f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "petal")
    Canvas(modifier.progressSemantics().size(20.dp)) {
        val now = step.value.toInt(); val r = size.minDimension / 2; val m = Offset(size.width / 2, size.height / 2)
        for (i in 0 until 8) rotate(i * 45f) { drawLine(color.copy(alpha = 0.2f + 0.75f * (((i - now) % 8 + 8) % 8) / 7f), m - Offset(0f, r * 0.86f), m - Offset(0f, r * 0.46f), r * 0.22f, StrokeCap.Round) }
    }
}

@Composable
internal fun AppleFacts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) { val p = Triage.palette
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(p.card)) { rows.forEachIndexed { i, (icon, text) ->
        if (i > 0) Sep(Modifier.padding(start = 54.dp, end = 16.dp))
        Row(Modifier.heightIn(min = 48.dp).padding(horizontal = 16.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { Icon(icon.vector, null, Modifier.size(24.dp), tint = p.text, name = if (icon.name == "send") "browsers" else icon.name); Text(text, style = MaterialTheme.typography.bodyLarge, color = p.text) }
    } } }

@Composable
internal fun AppleNeed(n: NeedSpec, modifier: Modifier) { val p = Triage.palette
    Column(modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(p.card).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(n.icon.vector, null, Modifier.size(26.dp), tint = if (n.tone == Tone.Live) p.text else n.tone.of(p), name = n.icon.name)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) { Text(n.title, style = MaterialTheme.typography.titleMedium, color = p.text); if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
        n.act?.let { a -> AppleButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) } }
    } }

@Composable
internal fun AppleEmpty(title: String, line: String?, modifier: Modifier) { val p = Triage.palette
    Column(modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = if (line == null) MaterialTheme.typography.bodyMedium else MaterialTheme.typography.titleMedium, color = if (line == null) p.secondary else p.text, textAlign = TextAlign.Center)
        line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary, textAlign = TextAlign.Center) }
    } }

@Composable
internal fun AppleNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) { val p = Triage.palette
    Row(modifier.floating(RoundedCornerShape(25.dp)).heightIn(min = 50.dp).padding(start = 18.dp, end = if (act == null) 18.dp else 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.bodyMedium, color = p.text)
        if (act != null) AppleButton(ButtonSpec(ButtonKind.Text, true, false, Place.Page, run), Modifier) { Text(act, fontWeight = FontWeight.SemiBold) }
    } }
