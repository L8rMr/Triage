package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow as TextShadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.feature.heart.reduceMotion
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.theme.Triage
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/** What a line is drawn on: gray etches it, white has only a pale one, right across. */
internal enum class Ground { Well, Face, Menu }
internal val LocalGround = staticCompositionLocalOf { Ground.Well }
/** Where a small button sits: raised in the bars, bare in a row. */
internal enum class Bar { None, Title, Tools }
internal val LocalBar = staticCompositionLocalOf { Bar.None }
/** Set by a question whose answer can't be taken back: it gets the yellow triangle, and Cancel becomes the default. */
internal class Grave { var on by androidx.compose.runtime.mutableStateOf(false) }
internal val LocalGrave = staticCompositionLocalOf<Grave?> { null }

/** The bitmap letters at a size of the design's: 16 for rows, 13 for second lines, 19 for a page's sentence. */
@Composable
internal fun type(ep: Int, bold: Boolean = false, most: Float = 9f): TextStyle { val d = LocalDensity.current; return remember(d, ep, bold, most) { d.letters(ep, bold, most) } }

/** A picture from the kit, [ep] era pixels wide, exactly. */
@Composable
internal fun Pix(name: String, ep: Int, modifier: Modifier = Modifier, gray: Boolean = false) { val d = LocalDensity.current; Canvas(modifier.size(d.dots(ep))) { icon(name, gray) } }

// MARK: Buttons

/** Anything raised that goes in when it's pressed. [on]: held in, over the pattern. */
@Composable
internal fun Raised(onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, on: Boolean = false, main: Boolean = false, face: Color = Face, role: Role = Role.Button, picked: Boolean? = null, content: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    val press = if (picked != null) Modifier.selectable(picked, touch, null, enabled, role, onClick) else Modifier.clickable(touch, null, enabled, role = role, onClick = onClick)
    val shift = with(LocalDensity.current) { dot.toDp() }
    Box(modifier.drawBehind {
        val u = dot.toFloat()
        if (on || down) { bevel(Bevel.Pressed, face); if (on && !down) drawRect(dither(dot), Offset(2 * u, 2 * u), Size(size.width - 4 * u, size.height - 4 * u)) }
        else if (main) { drawRect(Color.Black); bevel(Bevel.Button, face, Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u)) }
        else bevel(Bevel.Button, face)
        if (focus) dotted(Color.Black, 4)
    }.then(press), contentAlignment = Alignment.Center) { Box(if (on || down) Modifier.offset(shift, shift) else Modifier) { content() } }
}

/** Words that can't be used now: gray, with their white edge. */
@Composable
internal fun TextStyle.drained(): TextStyle { val u = with(LocalDensity.current) { dot.toFloat() }; return copy(color = Shadow, shadow = TextShadow(Color.White, Offset(u, u), 0f)) }

@Composable
internal fun W95Button(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val c = MaterialTheme.colorScheme; val grave = LocalGrave.current
    if (b.place == Place.Yes && b.kind == ButtonKind.Danger && grave != null) SideEffect { grave.on = true }
    val small = b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger
    val main = if (b.place == Place.No) grave?.on == true else b.kind == ButtonKind.Main
    // the era had one gray for every button; a color you picked yourself still shows
    val own = when (b.kind) { ButtonKind.Main -> c.primary.takeIf { it != Navy }; ButtonKind.Danger -> c.error.takeIf { it != Maroon }; else -> null }
    val ink = if (own == null) Color.Black else if (b.kind == ButtonKind.Danger) c.onError else c.onPrimary
    Raised(b.onClick, (if (small) modifier.minimumInteractiveComponentSize() else modifier).heightIn(min = if (small) 36.dp else 46.dp).widthIn(min = if (small) 48.dp else 75.dp), b.enabled, main = main && b.enabled, face = own ?: Face) {
        Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp), Arrangement.Center, Alignment.CenterVertically) {
            val t = type(16).copy(textAlign = TextAlign.Center)
            CompositionLocalProvider(LocalContentColor provides if (b.enabled) ink else Shadow) { ProvideTextStyle(if (b.enabled) t else t.drained()) { content() } }
        }
    }
}

@Composable
internal fun W95IconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    when (LocalBar.current) {
        Bar.Title -> {
            val touch = remember { MutableInteractionSource() }
            val down by touch.collectIsPressedAsState()
            Box(modifier.size(44.dp, 34.dp).clickable(touch, null, enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) { Box(Modifier.size(30.dp, 26.dp).bevel(if (down || chosen) Bevel.Pressed else Bevel.Button), contentAlignment = Alignment.Center) { content() } }
        }
        Bar.Tools -> Raised(onClick, modifier.size(44.dp), enabled, chosen, content = content)
        Bar.None -> {
            val touch = remember { MutableInteractionSource() }
            val down by touch.collectIsPressedAsState()
            val focus by touch.collectIsFocusedAsState()
            Box(modifier.minimumInteractiveComponentSize().size(44.dp).drawBehind { if (down || chosen) bevel(Bevel.Pressed, Face); if (focus) dotted(Color.Black, 2) }.clickable(touch, null, enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) { content() }
        }
    }
}

/** The big buttons of a handheld: a picture, and its name under it. */
@Composable
internal fun W95Round(a: ActionSpec, modifier: Modifier) = Raised(a.run, modifier.heightIn(min = 72.dp), a.enabled) {
    Column(Modifier.padding(horizontal = 4.dp, vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Pix(a.icon.name ?: "tools", 32, gray = !a.enabled)
        val t = type(13, most = 1.3f).copy(textAlign = TextAlign.Center)
        Text(a.title, style = if (a.enabled) t else t.drained(), color = if (a.enabled) Color.Black else Shadow, maxLines = 2)
    }
}

// MARK: Boxes and choices. There were no switches: a check box says what's on.

/** The box alone, 13 dots of its own size. */
@Composable
internal fun W95Box(state: ToggleableState, enabled: Boolean, modifier: Modifier = Modifier) {
    val d = LocalDensity.current; val n = with(d) { maxOf(1, (24.dp.toPx() / 13).roundToInt()) }
    Canvas(modifier.size(with(d) { (13 * n).toDp() })) {
        val mixed = state == ToggleableState.Indeterminate
        bevel(Bevel.Field, if (enabled) Color.White else Face)
        if (mixed && enabled) { val e = 2f * dot; drawRect(dither(dot), Offset(e, e), Size(size.width - 2 * e, size.height - 2 * e)) }
        if (state != ToggleableState.Off) art(Pic.tick, n.toFloat(), Offset(3f * n, 3f * n)) { if (it == 'B') (if (enabled && !mixed) Color.Black else Shadow) else null }
    }
}

@Composable
internal fun W95Check(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?, role: Role = Role.Checkbox) {
    if (tap == null) { W95Box(state, enabled, modifier); return }
    Box(modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, Turned, enabled, role, tap).padding(8.dp), contentAlignment = Alignment.Center) { W95Box(state, enabled) }
}

@Composable
internal fun W95Radio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val d = LocalDensity.current; val n = with(d) { maxOf(1, (22.dp.toPx() / 12).roundToInt()) }
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, Turned, enabled, Role.RadioButton, tap).padding(8.dp)
    Canvas(base.size(with(d) { (12 * n).toDp() })) {
        art(Pic.radio, n.toFloat(), Offset.Zero) { if (it == 'w' && !enabled) Face else Pic.ink(it) }
        if (on) art(Pic.radioDot, n.toFloat(), Offset(4f * n, 4f * n)) { if (it == 'B') (if (enabled) Color.Black else Shadow) else null }
    }
}

/** Buttons that hold each other out, like a toolbar's Large Icons, List, and Details. */
@Composable
internal fun W95Choice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).selectableGroup()) {
    options.forEachIndexed { i, t ->
        val on = i == picked; val s = type(16, on, 1.3f)
        Raised({ pick(i) }, Modifier.weight(1f).fillMaxHeight().heightIn(min = 44.dp), enabled, on, role = Role.RadioButton, picked = on) {
            Text(t, Modifier.padding(horizontal = 4.dp, vertical = 6.dp), style = if (enabled) s else s.drained(), color = if (enabled) Color.Black else Shadow, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
internal fun W95Chip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) =
    Raised(tap, modifier.heightIn(min = 44.dp), on = on == true, role = if (on == null) Role.Button else Role.RadioButton, picked = on) {
        Row(Modifier.padding(horizontal = 10.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            icon?.name?.let { Pix(it, 16) }
            Text(text, style = type(16, on == true), color = Color.Black, maxLines = 1)
        }
    }

/** A groove, ticks under it, and a pointed thumb. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun W95Slider(s: SliderSpec, modifier: Modifier) = Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
    thumb = {
        val d = LocalDensity.current; val u = with(d) { dot }
        Canvas(Modifier.size(d.dots(11 * 2), d.dots(21 * 2) .coerceAtMost(46.dp))) {
            val w = size.width; val tip = (w / 2 / u).toInt() * u
            var y = 0f
            // down to the point a dot narrower on each side at a time
            while (y < size.height) {
                val into = maxOf(0f, y - (size.height - tip)); val l = into; val r = w - into
                if (r - l >= u) {
                    drawRect(Face, Offset(l, y), Size(r - l, u.toFloat()))
                    drawRect(if (y == 0f) Color.White else Lit, Offset(l + u, y), Size((r - l - 3 * u).coerceAtLeast(0f), if (y <= u) u.toFloat() else 0f))
                    drawRect(Color.White, Offset(l, y), Size(u.toFloat(), u.toFloat()))
                    drawRect(Shadow, Offset((r - 2 * u).coerceAtLeast(l), y), Size(u.toFloat(), u.toFloat()))
                    drawRect(Color.Black, Offset(r - u, y), Size(u.toFloat(), u.toFloat()))
                }
                y += u
            }
        }
    },
    track = {
        Canvas(Modifier.fillMaxWidth().height(46.dp)) {
            val u = dot.toFloat(); val h = 4 * u; val y = ((size.height - h) / 2 / u).toInt() * u
            bevel(Bevel.Field, Color.Black, Offset(0f, y), Size(size.width, h))
            val n = 10; for (i in 0..n) drawRect(Color.Black, Offset(((size.width - u) * i / n / u).toInt() * u, size.height - 3 * u), Size(u, 3 * u))
        }
    })

// MARK: Fields

@Composable
internal fun W95Field(f: FieldSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides Color.Black) { ProvideTextStyle(type(16)) { l() } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = type(16).merge(f.style).copy(color = if (f.enabled) Color.Black else Shadow), keyboardOptions = f.options, keyboardActions = f.actions,
            singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(Color.Black)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).bevel(Bevel.Field, if (f.enabled) Color.White else Face).padding(start = 10.dp, end = if (f.trail == null) 10.dp else 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                f.lead?.invoke()
                Box(Modifier.weight(1f).padding(vertical = 10.dp)) {
                    // with a label over it the field says nothing itself, as then
                    if (f.value.isEmpty() && f.label == null) CompositionLocalProvider(LocalContentColor provides Shadow) { ProvideTextStyle(type(16)) { f.hint?.invoke() } }
                    inner()
                }
                f.trail?.invoke()
            }
        }
    }
}

/** "Find:", the field, and the magnifier. */
@Composable
internal fun W95Search(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val focus = LocalFocusManager.current
    val long = hint.startsWith("Ask")
    val run = { focus.clearFocus(); go() }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (long) Text("Find a file, or say what you want done:", style = type(16), color = Color.Black)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (!long) Text("Find:", style = type(16), color = Color.Black)
            BasicTextField(text, set, Modifier.weight(1f).semantics { contentDescription = hint }, textStyle = type(16).copy(color = Color.Black), singleLine = true, cursorBrush = SolidColor(Color.Black),
                keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { run() })) { inner ->
                Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).bevel(Bevel.Field, Color.White).padding(start = 10.dp, end = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f).padding(vertical = 10.dp)) { inner() }
                    if (text.isNotEmpty()) CompositionLocalProvider(LocalBar provides Bar.None) { W95IconButton(true, false, Modifier.semantics { contentDescription = "Clear" }, { set("") }) { Glyph(Pic.cross, n = 1) } }
                }
            }
            Raised({ run() }, Modifier.size(48.dp, 44.dp).semantics { contentDescription = "Find" }) { Pix("search", 32) }
        }
    }
}

// MARK: Menus

@Composable
internal fun W95Menu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Hanging(open, close) {
    CompositionLocalProvider(LocalGround provides Ground.Menu, LocalContentColor provides Color.Black, LocalBar provides Bar.None) {
        ProvideTextStyle(type(16)) { Column(modifier.widthIn(min = 180.dp, max = 320.dp).width(IntrinsicSize.Max).bevel(Bevel.Window).padding(4.dp).verticalScroll(rememberScrollState()), content = content) }
    }
}

/** No pictures, as then: only a tick, in the gutter at the left. */
@Composable
internal fun W95MenuItem(m: MenuSpec, modifier: Modifier) = Row(modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(remember { MutableInteractionSource() }, Turned, m.enabled, role = Role.Button, onClick = m.onClick).padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.width(30.dp), contentAlignment = Alignment.Center) { m.lead?.invoke(); m.trail?.invoke() }
    val t = type(16)
    CompositionLocalProvider(LocalContentColor provides if (m.enabled) Color.Black else Shadow) { ProvideTextStyle(if (m.enabled) t else t.drained()) { m.text() } }
}

// MARK: Readings

/** Whole blocks in a sunken line: as many lit as the reading fills, and at least one unless it's nothing. */
@Composable
internal fun W95Meter(m: MeterSpec, modifier: Modifier, tall: Dp = 16.dp) {
    val fill = if (m.stress >= 0.6) Triage.palette.warn else Triage.palette.accent
    Canvas(modifier.fillMaxWidth().height(maxOf(tall, m.height ?: 0.dp) + if (m.mark != null) 4.dp else 0.dp)) {
        val u = dot.toFloat(); val high = size.height - if (m.mark != null) 4.dp.toPx() else 0f
        val s = Size(size.width, high); bevel(Bevel.Status, Face, Offset.Zero, s); blocks(m.fraction, fill, high)
        m.mark?.let { drawRect(Color.Black, Offset(((size.width * it) / u).toInt() * u, high), Size(u, size.height - high)) }
    }
}

private fun androidx.compose.ui.graphics.drawscope.DrawScope.blocks(fraction: Double, c: Color, high: Float) {
    val u = dot.toFloat(); val each = (8.dp.toPx()).roundToInt().toFloat(); val step = each + maxOf(u, 2.dp.toPx().roundToInt().toFloat())
    val n = ((size.width - 4 * u + step - each) / step).toInt(); val on = if (fraction <= 0) 0 else (n * fraction.coerceIn(0.0, 1.0)).roundToInt().coerceAtLeast(1)
    for (i in 0 until on) drawRect(c, Offset(2 * u + i * step, 2 * u), Size(each, high - 4 * u))
}

/** Work whose end isn't known: three blocks walk across, a step at a time. */
@Composable
internal fun W95Progress(fraction: Float?, modifier: Modifier) {
    if (fraction != null) { W95Meter(MeterSpec(fraction.toDouble()), modifier.progressSemantics(fraction.coerceIn(0f, 1f))); return }
    val still = reduceMotion(LocalContext.current)
    var at by remember { mutableIntStateOf(0) }
    if (!still) LaunchedEffect(Unit) { while (true) { delay(160); at++ } }
    val c = Triage.palette.accent
    Canvas(modifier.progressSemantics().fillMaxWidth().height(16.dp)) {
        val u = dot.toFloat(); val each = 8.dp.toPx().roundToInt().toFloat(); val step = each + 2.dp.toPx().roundToInt(); val n = ((size.width - 4 * u) / step).toInt().coerceAtLeast(1)
        bevel(Bevel.Status, Face)
        for (i in 0..2) drawRect(c, Offset(2 * u + (at + i) % n * step, 2 * u), Size(each, size.height - 4 * u))
    }
}

/** The hourglass, turned over every second. */
@Composable
internal fun W95Spinner(modifier: Modifier) {
    val still = reduceMotion(LocalContext.current)
    var over by remember { mutableIntStateOf(0) }
    if (!still) LaunchedEffect(Unit) { while (true) { delay(1000); over++ } }
    Box(modifier.progressSemantics()) { Glyph(if (over % 2 == 0) Pic.glass else Pic.glassOver, n = 1) }
}

@Composable
internal fun W95Level(l: LevelSpec, modifier: Modifier) {
    val large = LocalDensity.current.fontScale > 1.3f
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Row(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 48.dp).padding(horizontal = 10.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            val name = @Composable { m: Modifier -> Row(m, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { if (l.stress >= 0.6) Pix("warning", 16); Text(l.title, style = type(16), color = Color.Black) } }
            if (large) { name(Modifier); Text(l.value, style = type(16), color = Color.Black) }
            else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { name(Modifier.weight(1f)); Text(l.value, style = type(16), color = Color.Black, textAlign = TextAlign.End) }
            W95Meter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
            l.note?.let { Text(it, style = type(13), color = Color.Black) }
        }
        if (l.open != null) Glyph(Pic.right) else Spacer(Modifier.width(8.dp))
    }
}

// MARK: Groups and words

/** A line around things that belong together, with their name on it. */
@Composable
internal fun GroupBox(title: String, modifier: Modifier = Modifier, side: Dp = 10.dp, low: Dp = 8.dp, content: @Composable ColumnScope.() -> Unit) = CompositionLocalProvider(LocalGround provides Ground.Face) {
    val t = type(16); val half = with(LocalDensity.current) { (t.fontSize.toPx() * 0.625f).roundToInt().toDp() }
    Box(modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(top = if (title.isEmpty()) 0.dp else half).etched().padding(start = side, end = side, top = if (title.isEmpty()) 8.dp else half + 4.dp, bottom = low), content = content)
        if (title.isNotEmpty()) Text(title, Modifier.padding(start = 8.dp, end = 8.dp).background(Triage.palette.bg).padding(horizontal = 4.dp).semantics { heading() }, style = t, color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** A sunken line of fact, as in a status bar. */
@Composable
internal fun Panel(text: String, modifier: Modifier = Modifier, bold: Boolean = false, ep: Int = 16) =
    Box(modifier.heightIn(min = 28.dp).bevel(Bevel.Status).padding(horizontal = 8.dp, vertical = 4.dp), contentAlignment = Alignment.CenterStart) { Text(text, style = type(ep, bold), color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis) }

@Composable
internal fun NeedLines(n: NeedSpec) = Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Pix(n.icon.name ?: "info", 32)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(n.title, style = type(16, true), color = Color.Black)
            if (n.line.isNotEmpty()) Text(n.line, style = type(16), color = Color.Black)
        }
    }
    n.act?.let { a -> W95Button(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) } }
}

@Composable
internal fun W95Note(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.bevel(Bevel.Window).padding(4.dp).heightIn(min = 48.dp).padding(start = 8.dp, end = if (act == null) 10.dp else 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    Pix("info", 32)
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 8.dp), style = type(16), color = Color.Black)
    if (act != null) W95Button(ButtonSpec(ButtonKind.Main, true, false, Place.Page, run), Modifier.defaultMinSize(minWidth = 75.dp)) { Text(act) }
}
