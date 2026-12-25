package com.alenlvovich.triage.ui.skins.phosphor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.feature.heart.reduceMotion
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.skin.rememberHeart
import kotlinx.coroutines.delay

// MARK: Words

/** The value in a reading is bold, the rest isn't: "268 GB" free, "82%", not plugged in. */
private val Figure = Regex("""^[\d.,]+(?:\s?(?:%|[KMGT]B|°C|°F))?""")
internal fun reading(s: String, rest: Color = Normal, hot: Boolean = false): AnnotatedString = buildAnnotatedString {
    if (hot) withStyle(SpanStyle(color = Bold)) { append("! ") }
    val n = Figure.find(s)?.value ?: s.takeIf { hot } ?: ""
    withStyle(SpanStyle(color = Bold)) { append(n) }
    withStyle(SpanStyle(color = rest)) { append(s.drop(n.length)) }
}

@Composable
internal fun PhosphorTitle(text: String, kind: TitleKind, modifier: Modifier) =
    Text(text, modifier.semantics { heading() }, color = Bold, style = if (kind == TitleKind.Sheet) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.headlineLarge)

/** Capitals on a box's line. A file's name keeps its own. */
internal fun boxed(s: String) = if ('/' in s || Regex("""\w\.\w""").containsMatchIn(s)) s else s.uppercase()

@Composable
internal fun PhosphorLabel(text: String, modifier: Modifier) {
    val n = rememberName(); val all = LocalLabels.current
    Box(modifier) {
        Text(boxed(text), Modifier.nameAt(n, all).semantics { heading(); contentDescription = text }, color = Half, style = MaterialTheme.typography.bodyLarge)
    }
}

/** A few letters, or whole words, for the machine to draw instead of an icon. */
@Composable
internal fun Tri(down: Boolean, color: Color = LocalContentColor.current, modifier: Modifier = Modifier) = Box(modifier.size(10.dp, 22.dp).drawBehind {
    val d = size.width / 5; val rows = if (down) listOf(4 to (0..4), 5 to (0..4), 6 to (1..3), 7 to (1..3), 8 to (2..2)) else listOf(2 to (1..1), 3 to (1..2), 4 to (1..3), 5 to (1..4), 6 to (1..3), 7 to (1..2), 8 to (1..1))
    for ((y, xs) in rows) drawRect(color, Offset(xs.first * d, y * d), Size((xs.last - xs.first + 1) * d, d))
})

// MARK: Keys and buttons

/** A key: a line two thick, words in the middle. [lit]: the one you're on. Pressed, it's brighter still. */
@Composable
internal fun KeyCap(tap: () -> Unit, modifier: Modifier = Modifier, lit: Boolean = false, enabled: Boolean = true, edge: Color = Normal, ink: Color = Normal, role: Role = Role.Button, chosen: Boolean? = null, side: Dp = 6.dp, content: @Composable RowScope.() -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val fill = when { !enabled -> Glass; down -> Bold; lit || focus -> MaterialTheme.colorScheme.primary; else -> Glass }
    val on = fill != Glass
    val press = if (chosen == null) Modifier.clickable(touch, null, enabled, role = role, onClick = tap) else Modifier.selectable(chosen, touch, null, enabled, role, tap)
    Row(modifier.box(if (!enabled) Quarter else if (on) fill else edge, fill).then(press).padding(horizontal = side, vertical = 2.dp), Arrangement.Center, Alignment.CenterVertically) {
        Inked(if (!enabled) Half else if (on) MaterialTheme.colorScheme.onPrimary else ink) { content() }
    }
}

@Composable
internal fun Inked(ink: Color, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) {
    val t = MaterialTheme.typography.bodyLarge.copy(textAlign = TextAlign.Center)
    ProvideTextStyle(if (ink == Glass) t.copy(shadow = null) else t) { content() }
}

/** `[Quit]`: the brackets are half-bright, and all of it lights when pressed. */
@Composable
internal fun Bracket(tap: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, ink: Color = Normal, content: @Composable RowScope.() -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val fill = if (down) Bold else if (focus) Normal else Color.Transparent
    val half = if (down || focus) Glass else Half
    Row(modifier.minimumInteractiveComponentSize().clickable(touch, null, enabled, role = Role.Button, onClick = tap), Arrangement.Center, Alignment.CenterVertically) {
        Row(Modifier.background(fill), verticalAlignment = Alignment.CenterVertically) {
            Text("[", Modifier.clearAndSetSemantics {}, color = half, style = MaterialTheme.typography.bodyLarge)
            Box(Modifier.weight(1f, fill = false)) { Inked(if (down || focus) Glass else if (enabled) ink else Half) { Row(verticalAlignment = Alignment.CenterVertically) { content() } } }
            Text("]", Modifier.clearAndSetSemantics {}, color = half, style = MaterialTheme.typography.bodyLarge)
        }
    }
}

@Composable
internal fun PhosphorButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    when {
        // a question: the safe answer is the lit one
        b.place == Place.Yes || b.place == Place.No -> KeyCap(b.onClick, modifier.heightIn(min = 60.dp), lit = b.place == Place.No, enabled = b.enabled, ink = Bold, content = content)
        b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger -> Bracket(b.onClick, modifier, b.enabled, content = content)
        b.big -> KeyCap(b.onClick, modifier.heightIn(min = 60.dp), enabled = b.enabled, ink = Bold, content = content)
        else -> KeyCap(b.onClick, modifier.heightIn(min = 48.dp), enabled = b.enabled, edge = if (b.kind == ButtonKind.Other || b.kind == ButtonKind.Soft) Half else Normal,
            ink = if (b.kind == ButtonKind.Main || b.kind == ButtonKind.Danger) Bold else Normal, side = 12.dp, content = content)
    }
}

@Composable
internal fun PhosphorIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val keys = LocalKeys.current
    if (keys != Keys.None) { KeyCap(onClick, modifier.heightIn(min = 44.dp).defaultMinSize(minWidth = 42.dp), lit = chosen || keys == Keys.Lit, enabled = enabled, edge = Half, side = 4.dp) { content() }; return }
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val lit = down || focus || chosen
    Box(modifier.minimumInteractiveComponentSize().size(40.dp).background(if (down) Bold else if (lit) Normal else Color.Transparent).clickable(touch, null, enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides if (lit) Glass else if (enabled) Normal else Half) { content() }
    }
}

/** "Speed Up" on two lines, so four keys fit side by side. */
internal fun twoLines(s: String) = if (s.count { it == ' ' } == 1) s.replace(' ', '\n') else s

/** The row of keys over the page keys: what this page does, or which part of it you see. */
@Composable
internal fun KeyRow(names: List<String>, modifier: Modifier = Modifier, on: Int? = null, enabled: (Int) -> Boolean = { true }, height: Dp = 60.dp, tap: (Int) -> Unit) {
    Row(modifier.fillMaxWidth().heightIn(min = height).let { if (on != null) it.selectableGroup() else it }.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        names.forEachIndexed { i, n ->
            val two = twoLines(n); val wide = if ('\n' in two) two.split('\n').maxOf { it.length } else if (n.length > 11) (n.length + 1) / 2 + 2 else n.length
            KeyCap({ tap(i) }, Modifier.weight(maxOf(wide, 5) + 3f).fillMaxHeight(), lit = on == i, enabled = enabled(i), role = if (on == null) Role.Button else Role.Tab, chosen = if (on == null) null else on == i, side = 2.dp) {
                Text(two, Modifier.semantics { contentDescription = n }, style = LocalTextStyle.current.copy(lineHeight = MaterialTheme.typography.labelLarge.lineHeight), maxLines = 3)
            }
        }
    }
}

// MARK: Switches, boxes, choices

/** Both words always show, and the true one is lit. */
@Composable
internal fun PhosphorSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, Reverse, enabled, Role.Switch, change)
    val lit = if (enabled) MaterialTheme.colorScheme.primary else Half
    Row(base) {
        @Composable fun word(w: String, now: Boolean) = Text(w, Modifier.background(if (now) lit else Color.Transparent).clearAndSetSemantics {}, color = if (now) Glass else Half, style = MaterialTheme.typography.bodyLarge, maxLines = 1, softWrap = false)
        word(" On ", on); word(" Off ", !on)
    }
}

@Composable
internal fun PhosphorCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, Reverse, enabled, Role.Checkbox, tap)
    Mark("[", when (state) { ToggleableState.On -> "X"; ToggleableState.Off -> " "; else -> "-" }, "]", enabled, base)
}

@Composable
internal fun PhosphorRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, Reverse, enabled, Role.RadioButton, tap)
    Mark("(", if (on) "X" else " ", ")", enabled, base)
}

@Composable
private fun Mark(a: String, x: String, b: String, enabled: Boolean, modifier: Modifier) = Box(modifier, contentAlignment = Alignment.Center) {
    Text(buildAnnotatedString { append(a); withStyle(SpanStyle(color = if (enabled) Bold else Half)) { append(x) }; append(b) }, Modifier.clearAndSetSemantics {}, color = Half, style = MaterialTheme.typography.bodyLarge, maxLines = 1, softWrap = false)
}

@Composable
internal fun PhosphorChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) =
    Row(modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEachIndexed { i, t ->
            KeyCap({ pick(i) }, Modifier.weight(t.length + 3f).heightIn(min = 48.dp), lit = i == picked && enabled, enabled = enabled, role = Role.RadioButton, chosen = i == picked, side = 2.dp) { Text(t, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
    }

@Composable
internal fun PhosphorChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) =
    KeyCap(tap, modifier.heightIn(min = 48.dp), lit = on == true, edge = if (on == null) Half else Normal, role = if (on == null) Role.Button else Role.RadioButton, chosen = on, side = 11.dp) {
        icon?.let { LocalSkin.current.Icon(it, null, Modifier.padding(end = 8.dp).size(24.dp), LocalContentColor.current) }
        Text(text, maxLines = 1, softWrap = false)
    }

/** Steps of five in a hundred with the ends, or anywhere along the bar with a finger. */
@Composable
internal fun PhosphorSlider(s: SliderSpec, modifier: Modifier) {
    val span = s.range.endInclusive - s.range.start
    val now = ((s.value - s.range.start) / span).coerceIn(0f, 1f)
    val spec by rememberUpdatedState(s)
    fun put(f: Float) = spec.set(spec.range.start + (Math.round(f.coerceIn(0f, 1f) * 20) / 20f) * span)
    Row(modifier.semantics {
        progressBarRangeInfo = ProgressBarRangeInfo(s.value, s.range, 19)
        if (s.enabled) setProgress { v -> s.set(v.coerceIn(s.range.start, s.range.endInclusive)); s.done?.invoke(); true }
    }, verticalAlignment = Alignment.CenterVertically) {
        Bracket({ put(now - 0.05f); s.done?.invoke() }, Modifier.clearAndSetSemantics {}, s.enabled, Bold) { Text("-") }
        Box(Modifier.weight(1f).height(48.dp).padding(horizontal = 4.dp).pointerInput(s.enabled) {
            if (s.enabled) detectTapGestures { put(it.x / size.width); spec.done?.invoke() }
        }.pointerInput(s.enabled) {
            if (s.enabled) detectHorizontalDragGestures(onDragEnd = { spec.done?.invoke() }) { c, _ -> c.consume(); put(c.position.x / size.width) }
        }, contentAlignment = Alignment.Center) { Box(Modifier.fillMaxWidth().height(14.dp).bar(now, if (s.enabled) MaterialTheme.colorScheme.primary else Half)) }
        Bracket({ put(now + 0.05f); s.done?.invoke() }, Modifier.clearAndSetSemantics {}, s.enabled, Bold) { Text("+") }
    }
}

// MARK: Fields

/** Text on a line two thick, with the block that says where you are. */
@Composable
private fun Typed(value: String, set: (String) -> Unit, modifier: Modifier, enabled: Boolean = true, single: Boolean = true, min: Int = 1, max: Int = 1, look: VisualTransformation = VisualTransformation.None,
                  options: KeyboardOptions = KeyboardOptions.Default, actions: KeyboardActions = KeyboardActions.Default, inner: @Composable (Boolean, @Composable () -> Unit) -> Unit) {
    var own by remember { mutableStateOf(TextFieldValue(value, TextRange(value.length))) }
    val tv = if (own.text == value) own else TextFieldValue(value, TextRange(value.length))
    var laid by remember { mutableStateOf<TextLayoutResult?>(null) }
    val touch = remember { MutableInteractionSource() }
    val focus by touch.collectIsFocusedAsState()
    var on by remember { mutableStateOf(true) }
    val still = reduceMotion(LocalContext.current)
    LaunchedEffect(focus, tv) { on = true; while (focus && !still) { delay(530); on = !on } }
    BasicTextField(tv, { own = it; if (it.text != value) set(it.text) }, modifier, enabled = enabled, textStyle = MaterialTheme.typography.bodyLarge.copy(color = if (enabled) Normal else Half), keyboardOptions = options, keyboardActions = actions,
        singleLine = single, minLines = min, maxLines = max, visualTransformation = look, interactionSource = touch, cursorBrush = SolidColor(Color.Transparent), onTextLayout = { laid = it }) { field ->
        inner(focus) {
            Box(Modifier.drawWithContent {
                drawContent()
                val l = laid
                if (focus && on && l != null && tv.selection.collapsed) {
                    val r = l.getCursorRect(tv.selection.end.coerceIn(0, l.layoutInput.text.length))
                    drawRect(Normal, Offset(r.left, r.top + 2.dp.toPx()), Size(10.dp.toPx() * fontScale, r.height - 5.dp.toPx()), blendMode = BlendMode.Difference)
                }
            }) { field() }
        }
    }
}

private fun Modifier.underline(c: Color) = drawBehind { val w = 2.dp.toPx(); drawRect(c, Offset(0f, size.height - w), Size(size.width, w)) }

@Composable
internal fun PhosphorField(f: FieldSpec, modifier: Modifier) = Column(modifier) {
    f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides Half) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { l() } } }
    Typed(f.value, f.set, Modifier.fillMaxWidth(), f.enabled, f.single, f.minLines, f.maxLines, f.look, f.options, f.actions) { focus, field ->
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).underline(if (focus) Normal else Half), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            CompositionLocalProvider(LocalContentColor provides Half) { f.lead?.invoke() }
            Box(Modifier.weight(1f).padding(vertical = 8.dp)) {
                if (f.value.isEmpty()) CompositionLocalProvider(LocalContentColor provides Half) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { f.hint?.invoke() } }
                field()
            }
            CompositionLocalProvider(LocalContentColor provides Half) { f.trail?.invoke() }
        }
    }
}

@Composable
internal fun PhosphorSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val focus = LocalFocusManager.current
    Typed(text, set, modifier.fillMaxWidth(), options = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), actions = KeyboardActions(onSearch = { focus.clearFocus(); go() })) { on, field ->
        Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).underline(if (on) Normal else Half).padding(start = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (text.isEmpty()) Text(hint, color = Half, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                field()
            }
            if (text.isNotEmpty()) Bracket({ set("") }, Modifier.semantics { contentDescription = "Clear" }) { Text("X", Modifier.clearAndSetSemantics {}) }
        }
    }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun PhosphorMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val scan = rememberExtra(SCAN)
    DropdownMenu(open, close, modifier, shape = RectangleShape, containerColor = Glass, tonalElevation = 0.dp, shadowElevation = 0.dp, border = BorderStroke(2.dp, Normal)) {
        CompositionLocalProvider(LocalKeys provides Keys.None) { Cells { Column(Modifier.scanLines(scan)) { content() } } }
    }
}

@Composable
internal fun PhosphorMenuItem(m: MenuSpec, modifier: Modifier) {
    Row(modifier.fillMaxWidth().widthIn(min = 200.dp).clickable(remember { MutableInteractionSource() }, Reverse, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        val ink = if (m.enabled) Normal else Half
        CompositionLocalProvider(LocalContentColor provides Half) { m.lead?.invoke() }
        Box(Modifier.weight(1f, fill = m.trail != null)) { CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } } }
        CompositionLocalProvider(LocalContentColor provides Bold) { m.trail?.invoke() }
    }
}

/** A window of the skin's own over the app, to every edge: the page behind goes half dark. */
@Composable
private fun Over(dim: Float, close: () -> Unit, content: @Composable () -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(dim)
    CompositionLocalProvider(LocalScanned provides true, LocalKeys provides Keys.None, LocalBoxed provides false) { Cells(content) }
}

/** Two lines, with the question's name on the outer one. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PhosphorDialog(d: DialogSpec) = Over(0.6f, d.close) {
    val scan = rememberExtra(SCAN)
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().navigationBarsPadding().imePadding().padding(horizontal = 8.dp, vertical = 16.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().clickable(remember { MutableInteractionSource() }, null) {}.scanLines(scan).drawBehind {
            drawRect(Glass)
            val top = 12.dp.toPx() * fontScale; val g = 4.dp.toPx(); val m = 8.dp.toPx()
            fun frame(o: Float) { val w = 2.dp.toPx(); val x = m + o; val y = top + o; val r = size.width - m - o; val b = size.height - m - o
                drawRect(Normal, Offset(x, y), Size(r - x, w)); drawRect(Normal, Offset(x, b - w), Size(r - x, w)); drawRect(Normal, Offset(x, y), Size(w, b - y)); drawRect(Normal, Offset(r - w, y), Size(w, b - y)) }
            frame(0f); frame(g)
        }.padding(horizontal = 28.dp).padding(bottom = 24.dp)) {
            d.title?.let { t -> Box(Modifier.background(Glass).padding(horizontal = 10.dp).semantics { heading() }) {
                CompositionLocalProvider(LocalContentColor provides Bold) { ProvideTextStyle(MaterialTheme.typography.titleLarge) { t() } } } }
            Spacer(Modifier.height(if (d.title == null) 30.dp else 14.dp))
            d.text?.let { t -> Box(Modifier.weight(1f, fill = false)) { CompositionLocalProvider(LocalContentColor provides Normal) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { t() } } } }
            Spacer(Modifier.height(20.dp))
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun PhosphorSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val scan = rememberExtra(SCAN)
    ModalBottomSheet(close, shape = RectangleShape, containerColor = Glass, contentColor = Normal, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = 0.6f), dragHandle = null) {
        CompositionLocalProvider(LocalScanned provides true, LocalKeys provides Keys.None, LocalBoxed provides false) {
            Cells {
                Column(Modifier.scanLines(scan).drawBehind { drawRect(Normal, size = Size(size.width, 2.dp.toPx())) }.navigationBarsPadding()) {
                    Row(Modifier.fillMaxWidth().padding(end = 8.dp), Arrangement.End) { Bracket(close) { Text("Close") } }
                    content()
                }
            }
        }
    }
}

/** An AI's question takes the whole screen: Not Now, the pulse, and nothing else to press but the two answers. */
@Composable
internal fun PhosphorCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(1f, c.close) {
    // behind the clock and the gesture bar too, where Android keeps a dialog's own drawing out
    val window = (androidx.compose.ui.platform.LocalView.current.parent as? androidx.compose.ui.window.DialogWindowProvider)?.window
    androidx.compose.runtime.SideEffect { window?.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(Glass.toArgb())) }
    val scan = rememberExtra(SCAN)
    Box(Modifier.fillMaxSize().background(Glass).scanLines(scan).statusBarsPadding().navigationBarsPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 640.dp).fillMaxSize()) {
            Row(Modifier.fillMaxWidth().padding(start = 8.dp, end = 15.dp, top = 2.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                KeyCap(c.back ?: c.close, Modifier.heightIn(min = 44.dp), edge = Half, side = 13.dp) { if (c.back != null) Text("Back") else Text(c.leave) }
                if (c.pulse) {
                    val h = rememberHeart()
                    PulseButton(h, Modifier.weight(1f).height(44.dp), open = null)
                    BeatWords(h, stacked = h.word.length > 5)
                } else Text(c.title, Modifier.weight(1f).semantics { heading() }, color = Bold, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
                c.actions?.invoke()
            }
            Box(Modifier.padding(horizontal = 8.dp).fillMaxWidth().height(2.dp).background(Half))
            if (c.pulse) Text("On ${c.title}, waiting for you.", Modifier.padding(horizontal = 15.dp).padding(top = 8.dp), color = Half, style = MaterialTheme.typography.bodyLarge)
            Column((if (c.pad) Modifier.padding(horizontal = 15.dp).padding(top = 4.dp, bottom = 10.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
        }
    }
}

// MARK: Readings

@Composable
internal fun PhosphorLevel(l: LevelSpec, modifier: Modifier) {
    val press = l.open?.let { o -> Modifier.clickable(remember { MutableInteractionSource() }, Reverse, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    val hot = l.stress >= 0.6
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 56.dp).padding(horizontal = 7.dp, vertical = 5.dp)) {
        FlowEnds(l.title, reading(l.value, hot = hot), l.open != null)
        Box(Modifier.padding(top = 1.dp).fillMaxWidth().height(14.dp).bar(l.fraction.toFloat(), if (hot) Bold else Normal))
        l.note?.let { Text(it, color = Half, style = MaterialTheme.typography.bodyLarge) }
    }
}

/** A name at the left, a value at the right, and the arrow; on two lines when large letters need them. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun FlowEnds(title: String, value: AnnotatedString, arrow: Boolean) = Row(verticalAlignment = Alignment.CenterVertically) {
    FlowRow(Modifier.weight(1f), Arrangement.SpaceBetween) {
        Text(title, Modifier.padding(end = 10.dp), color = Normal, style = MaterialTheme.typography.bodyLarge)
        Text(value, color = Normal, style = MaterialTheme.typography.bodyLarge)
    }
    if (arrow) Tri(false, Half, Modifier.padding(start = 6.dp))
}

/** Something that needs you is the lit row. */
@Composable
internal fun PhosphorNeed(n: NeedSpec, modifier: Modifier) {
    val lit = n.main
    val ink = if (lit) Glass else Normal
    Row(modifier.fillMaxWidth().box(if (lit) Normal else Half, if (lit) Normal else Glass).let { m -> if (n.act == null) m else m.clickable(remember { MutableInteractionSource() }, Reverse, role = Role.Button, onClickLabel = n.act, onClick = n.run) }
        .padding(horizontal = 10.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val style = MaterialTheme.typography.bodyLarge.let { if (lit) it.copy(shadow = null) else it }
        Column(Modifier.weight(1f)) {
            Text(n.title, color = if (lit) Glass else Bold, style = style)
            if (n.line.isNotEmpty()) Text(n.line, color = if (lit) Glass else Half, style = style)
        }
        n.act?.let { Text("[$it]", color = ink, style = style) }
    }
}

@Composable
internal fun PhosphorEmpty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp)) {
    Text(title, color = Bold, style = MaterialTheme.typography.bodyLarge)
    line?.let { Text(it, color = Half, style = MaterialTheme.typography.bodyLarge) }
}

/** The message line. */
@Composable
internal fun PhosphorNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.box(Normal, Glass).heightIn(min = 48.dp).padding(start = 14.dp, end = if (act == null) 14.dp else 4.dp), verticalAlignment = Alignment.CenterVertically) {
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 10.dp), color = Bold, style = MaterialTheme.typography.bodyLarge)
    if (act != null) Bracket(run) { Text(act) }
}

/** The text cursor, waiting: the only thing here that blinks. */
@Composable
internal fun PhosphorSpinner(modifier: Modifier) {
    var on by remember { mutableStateOf(true) }
    val still = reduceMotion(LocalContext.current)
    LaunchedEffect(Unit) { while (!still) { delay(530); on = !on } }
    Box(modifier.progressSemantics().size(10.dp, 18.dp).drawBehind { if (on) drawRect(Normal, size = Size(10.dp.toPx(), 18.dp.toPx())) })
}
