package com.alenlvovich.triage.ui.skins.xp

import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.triStateToggleable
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
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.feature.heart.reduceMotion
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.BareField
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.Tone
import com.alenlvovich.triage.ui.skins.win95.Hanging
import com.alenlvovich.triage.ui.skins.win95.LocalGrave
import com.alenlvovich.triage.ui.skins.win95.dotted
import com.alenlvovich.triage.ui.theme.Triage
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/** Buttons in the title bar are only their picture. */
internal val LocalInBar = staticCompositionLocalOf { false }
/** Inside an AI's question: Deny and Approve are the same size, neither the default, with a red and a green sign. */
internal val LocalAnswers = staticCompositionLocalOf { false }

// MARK: Buttons

/** Anything you press, with [face] drawn under it for whether a finger is on it. */
@Composable
internal fun Push(onClick: () -> Unit, modifier: Modifier, enabled: Boolean = true, role: Role = Role.Button, picked: Boolean? = null, look: DrawScope.(down: Boolean) -> Unit, content: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState()
    val focus by touch.collectIsFocusedAsState()
    val press = if (picked != null) Modifier.selectable(picked, touch, null, enabled, role, onClick) else Modifier.clickable(touch, null, enabled, role = role, onClick = onClick)
    Box(modifier.drawBehind { look(down); if (focus) dotted(Color.Black, 3) }.then(press), contentAlignment = Alignment.Center) { content() }
}

@Composable
internal fun XpButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val c = MaterialTheme.colorScheme; val grave = LocalGrave.current; val red = b.kind == ButtonKind.Danger || b.kind == ButtonKind.TextDanger
    if (b.place == Place.Yes && red && grave != null) SideEffect { grave.on = true }
    if ((b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) && b.place != Place.Yes && b.place != Place.No) {
        Box(modifier.minimumInteractiveComponentSize().clickable(enabled = b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 8.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
            CompositionLocalProvider(LocalContentColor provides if (!b.enabled) X.dead else if (red) Triage.palette.warn else X.link) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { Row(verticalAlignment = Alignment.CenterVertically, content = content) } }
        }
        return
    }
    val answers = LocalAnswers.current && b.big
    // Enter's button has the blue band; when the answer can't be taken back that's Cancel
    val main = !answers && if (b.place == Place.No) grave?.on == true else b.kind == ButtonKind.Main || b.place == Place.Yes && !red
    // a color you picked yourself still shows
    val own = when (b.kind) { ButtonKind.Main -> c.primary.takeIf { it != Triage.palette.accent }; ButtonKind.Danger -> c.error.takeIf { it != Triage.palette.warn }; else -> null }
    val ink = if (!b.enabled) X.dead else if (own != null) (if (red) c.onError else c.onPrimary) else if (red) Triage.palette.warn else Color.Black
    Push(b.onClick, modifier.heightIn(min = if (b.big || b.place != Place.Page) 48.dp else 44.dp).widthIn(min = 75.dp), b.enabled, look = { down -> face(main && b.enabled, down, b.enabled, own) }) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            if (answers) { Pix(if (b.kind == ButtonKind.Main) "ok" else "close", 20.dp, gray = !b.enabled); Spacer(Modifier.width(9.dp)) }
            CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(MaterialTheme.typography.bodyLarge.copy(textAlign = TextAlign.Center)) { content() } }
        }
    }
}

@Composable
internal fun XpIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    if (LocalInBar.current) { Box(modifier.size(42.dp, 48.dp).clickable(enabled = enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) { content() }; return }
    Push(onClick, modifier.minimumInteractiveComponentSize().size(44.dp), enabled, look = { down ->
        if (chosen) here(round = 3f)
        else if (down) { val u = 1.dp.toPx(); val r = CornerRadius(3 * u); drawRoundRect(X.pressed, cornerRadius = r); drawRoundRect(hx(0xACA899), Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u)) }
    }) { Box(if (enabled) Modifier else Modifier.alpha(0.45f)) { content() } }
}

/** A big button: a picture, and its name under it. */
@Composable
internal fun XpRound(a: ActionSpec, modifier: Modifier) = Push(a.run, modifier.heightIn(min = 76.dp), a.enabled, look = { down -> face(down = down, enabled = a.enabled) }) { Named(a.icon.name ?: "tools", a.title, 36.dp, a.enabled) }

@Composable
internal fun Named(icon: String, title: String, side: Dp, enabled: Boolean = true) = Column(Modifier.padding(horizontal = 2.dp, vertical = 5.dp), Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
    Pix(icon, side, gray = !enabled)
    Text(title, style = MaterialTheme.typography.bodySmall, color = if (enabled) Color.Black else X.dead, textAlign = TextAlign.Center, maxLines = 2)
}

/** Four side by side, two by two with large text. */
@Composable
internal fun <T> Four(list: List<T>, gap: Dp, modifier: Modifier = Modifier, one: @Composable (T, Modifier) -> Unit) = Column(modifier, verticalArrangement = Arrangement.spacedBy(gap)) {
    val n = if (LocalDensity.current.fontScale > 1.25f) 2 else 4
    for (row in list.chunked(n)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(gap)) { for (a in row) one(a, Modifier.weight(1f).fillMaxHeight()); repeat(n - row.size) { Spacer(Modifier.weight(1f)) } }
}

// MARK: Boxes and choices. There were no switches: a tick says what's on.

@Composable
private fun Tick(state: ToggleableState, enabled: Boolean, modifier: Modifier) = Canvas(modifier.size(22.dp)) {
    val u = 1.dp.toPx(); val green = if (enabled) hx(0x1C9A1C) else hx(0xB9B6A4)
    if (enabled) drawRect(Brush.linearGradient(0f to hx(0xDADAD0), 0.8f to Color.White)) else drawRect(hx(0xF5F4EA))
    drawRect(if (enabled) hx(0x1C5180) else hx(0xB9B6A4), Offset(u / 2, u / 2), Size(size.width - u, size.height - u), style = Stroke(u))
    if (state == ToggleableState.Indeterminate) drawRect(if (enabled) hx(0x33B033) else hx(0xB9B6A4), Offset(5 * u, 5 * u), Size(12 * u, 12 * u))
    if (state == ToggleableState.On) drawPath(Path().apply { moveTo(5 * u, 11 * u); lineTo(9.5f * u, 16 * u); lineTo(17 * u, 6 * u) }, green, style = Stroke(3.4f * u, join = StrokeJoin.Miter))
}

@Composable
internal fun XpCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?, role: Role = Role.Checkbox) {
    if (tap == null) { Tick(state, enabled, modifier); return }
    Box(modifier.minimumInteractiveComponentSize().triStateToggleable(state, enabled = enabled, role = role, onClick = tap).padding(8.dp), contentAlignment = Alignment.Center) { Tick(state, enabled, Modifier) }
}

@Composable
internal fun XpRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, enabled = enabled, role = Role.RadioButton, onClick = tap).padding(8.dp)
    Canvas(base.size(22.dp)) {
        val u = 1.dp.toPx(); val r = size.width / 2
        if (enabled) drawCircle(Brush.linearGradient(0f to hx(0xDADAD0), 0.8f to Color.White)) else drawCircle(hx(0xF5F4EA))
        drawCircle(if (enabled) hx(0x1C5180) else hx(0xB9B6A4), r - u / 2, style = Stroke(u))
        if (on) drawCircle(if (enabled) Brush.linearGradient(listOf(hx(0x6FDD5F), hx(0x1C9A1C))) else SolidColor(hx(0xB9B6A4)), 5.5f * u)
    }
}

private fun DrawScope.held(on: Boolean, down: Boolean) { if (on) here() else { drawRect(if (down) X.pressed else X.held); edged(hx(0xACA899)) } }

/** Toolbar buttons side by side, with the one you're on in blue. */
@Composable
internal fun XpChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).selectableGroup()) {
    options.forEachIndexed { i, t ->
        val on = i == picked
        Push({ pick(i) }, Modifier.weight(1f).fillMaxHeight().heightIn(min = 44.dp), enabled, Role.RadioButton, on, { down -> held(on, down) }) {
            Text(t, Modifier.padding(horizontal = 4.dp, vertical = 6.dp), style = if (on) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium, color = if (enabled) Color.Black else X.dead, textAlign = TextAlign.Center, maxLines = 2)
        }
    }
}

@Composable
internal fun XpChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) =
    Push(tap, modifier.heightIn(min = 44.dp), role = if (on == null) Role.Button else Role.RadioButton, picked = on, look = { down -> if (on == null) face(down = down) else held(on, down) }) {
        Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            icon?.let { com.alenlvovich.triage.ui.skin.Icon(it.vector, null, Modifier.size(20.dp), name = it.name) }
            Text(text, style = if (on == true) MaterialTheme.typography.titleSmall else MaterialTheme.typography.bodyMedium, color = Color.Black, maxLines = 1)
        }
    }

/** A thin groove, and a thumb that points down with a green edge. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun XpSlider(s: SliderSpec, modifier: Modifier) = Slider(s.value, s.set, if (s.enabled) modifier else modifier.alpha(0.5f), enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
    thumb = {
        Canvas(Modifier.size(20.dp, 32.dp)) {
            val u = 1.dp.toPx(); val w = size.width; val h = size.height; val green = hx(0x21A121); val neck = h - w / 2
            val shape = Path().apply { moveTo(0f, 0f); lineTo(w, 0f); lineTo(w, neck); lineTo(w / 2, h); lineTo(0f, neck); close() }
            drawPath(shape, X.button)
            clipPath(shape) { drawRect(green, size = Size(w, 4 * u)); drawPath(Path().apply { moveTo(u, neck); lineTo(w / 2, h - u); lineTo(w - u, neck) }, green, style = Stroke(3 * u)) }
            drawPath(shape, hx(0x778892), style = Stroke(u))
        }
    },
    track = {
        Canvas(Modifier.fillMaxWidth().height(5.dp)) { val u = 1.dp.toPx(); val r = CornerRadius(2 * u); drawRoundRect(hx(0xF0F0EA), cornerRadius = r); drawRoundRect(hx(0x9D9C99), Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u)) }
    })

@Composable
internal fun XpField(f: FieldSpec, modifier: Modifier) = BareField(f, modifier, Color.Black, hx(0x5F5F5F), Color.Black) { on, inside ->
    Box(Modifier.fillMaxWidth().heightIn(min = 44.dp).sheet(fill = if (f.enabled) Color.White else hx(0xF5F4EA), edge = if (on) X.accent else X.field).padding(horizontal = 10.dp), contentAlignment = Alignment.CenterStart) { inside() }
}

// MARK: Menus

@Composable
internal fun XpMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Hanging(open, close) {
    CompositionLocalProvider(LocalContentColor provides Color.Black, LocalInBar provides false) {
        ProvideTextStyle(MaterialTheme.typography.bodyLarge) {
            Box(Modifier.padding(end = 3.dp, bottom = 3.dp).drawBehind { val o = 3.dp.toPx(); drawRect(Color.Black.copy(alpha = 0.28f), Offset(o, o), size) }) {
                Column(modifier.widthIn(min = 180.dp, max = 320.dp).width(IntrinsicSize.Max).sheet(edge = hx(0x808080)).padding(2.dp).verticalScroll(rememberScrollState()), content = content)
            }
        }
    }
}

/** The icon in its own column at the left. */
@Composable
internal fun XpMenuItem(m: MenuSpec, modifier: Modifier) = Row(modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(enabled = m.enabled, role = Role.Button, onClick = m.onClick).padding(end = 12.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.padding(horizontal = 8.dp).size(22.dp).alpha(if (m.enabled) 1f else 0.45f), contentAlignment = Alignment.Center) { m.lead?.invoke() }
    CompositionLocalProvider(LocalContentColor provides if (m.enabled) Color.Black else X.dead) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { Box(Modifier.weight(1f)) { m.text() } } }
    m.trail?.let { Box(Modifier.padding(start = 10.dp), contentAlignment = Alignment.Center) { it() } }
}

// MARK: Readings

/** Whole green blocks, or red ones when something's nearly full. [lit]: which of them. */
private fun DrawScope.blocks(tall: Float, fill: Brush, lit: (n: Int) -> IntRange?, wrap: Boolean = false) {
    val u = 1.dp.toPx(); val r = CornerRadius(3 * u); val box = Size(size.width, tall)
    drawRoundRect(X.trough, size = box, cornerRadius = r)
    val n = maxOf(1, ((size.width - 6 * u + 2 * u) / (8 * u)).toInt())
    lit(n)?.forEach { i -> val at = if (wrap) i % n else i; if (at < n) drawRect(fill, Offset(3 * u + at * 8 * u, 3 * u), Size(6 * u, tall - 6 * u)) }
    drawRoundRect(hx(0x6E6E6E), Offset(u / 2, u / 2), Size(box.width - u, box.height - u), r, style = Stroke(u))
}

@Composable
internal fun XpMeter(m: MeterSpec, modifier: Modifier) {
    val hot = m.stress >= 0.6
    Canvas(modifier.fillMaxWidth().height(if (m.mark != null) 18.dp else 14.dp)) {
        val u = 1.dp.toPx(); val tall = 14 * u
        blocks(tall, if (hot) X.hot else X.green, { n -> if (m.fraction <= 0) null else 0 until (n * m.fraction.coerceIn(0.0, 1.0)).roundToInt().coerceAtLeast(1) })
        m.mark?.let { drawRect(hx(0x6E6E6E), Offset(size.width * it.toFloat().coerceIn(0f, 1f), tall + u), Size(u, 3 * u)) }
    }
}

/** Blocks running across, when nobody knows how long it'll take. */
@Composable
internal fun XpProgress(fraction: Float?, modifier: Modifier) {
    if (fraction != null) { XpMeter(MeterSpec(fraction.toDouble()), modifier.progressSemantics(fraction.coerceIn(0f, 1f))); return }
    val at = running(90)
    Canvas(modifier.progressSemantics().fillMaxWidth().height(14.dp)) { val from = at(); blocks(size.height, X.green, { from..from + 3 }, wrap = true) }
}
/** The same in a small space: three blocks, each lit in turn. */
@Composable
internal fun XpSpinner(modifier: Modifier) {
    val at = running(260)
    Canvas(modifier.progressSemantics().size(28.dp, 14.dp)) { val from = at(); blocks(size.height, X.green, { n -> (from % n)..(from % n) }) }
}
/** A count that goes up every [every] ms, read only while drawing; it stands still with the phone's animations off. */
@Composable
private fun running(every: Long): () -> Int {
    val still = reduceMotion(LocalContext.current); val at = remember { mutableIntStateOf(0) }
    if (!still) LaunchedEffect(Unit) { while (true) { delay(every); at.intValue = (at.intValue + 1) % 1_000_000 } }
    return { at.intValue }
}

/** The part's picture, its name, value, blocks, and the arrow. */
@Composable
internal fun XpLevel(l: LevelSpec, modifier: Modifier) {
    val large = LocalDensity.current.fontScale > 1.3f; val hot = l.stress >= 0.6
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Row(modifier.fillMaxWidth().hairBelow().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 58.dp).padding(start = 12.dp, end = 12.dp, top = 7.dp, bottom = 7.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Pix(if (hot) "warning" else levelIcon(l.id), 34.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            val value = @Composable { Text(l.value, style = MaterialTheme.typography.bodyMedium, color = Color.Black) }
            if (large) { Text(l.title, style = MaterialTheme.typography.titleMedium, color = Color.Black); value() }
            else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { Text(l.title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = Color.Black); value() }
            XpMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
            l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = X.second) }
        }
        if (l.open != null) XpArrow() else Spacer(Modifier.width(12.dp))
    }
}
private fun levelIcon(id: String) = when (id) { "processor", "memory", "storage", "battery", "sensors" -> id; "cpu" -> "processor"; "mem" -> "memory"; "disk", "space" -> "storage"; "heat", "thermal" -> "sensors"; "net", "network" -> "network"; else -> "hardware" }

// MARK: Strips, rows, and notes

/** A group's name on its strip, across the page. */
@Composable
internal fun XpHead(title: String, modifier: Modifier = Modifier, more: (@Composable () -> Unit)? = null) = Row(modifier.fillMaxWidth().drawBehind {
    val u = 1.dp.toPx(); drawRect(X.section); drawRect(X.head, size = Size(size.width, u)); drawRect(X.head, Offset(0f, size.height - u), Size(size.width, u))
}.heightIn(min = 28.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
    Text(title, Modifier.weight(1f).padding(vertical = 5.dp).semantics { heading() }, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Bold), color = X.group)
    more?.invoke()
}

/** A row of a list: a picture, a name, and a line about it. */
@Composable
internal fun XpLine(icon: String, title: String, line: String, modifier: Modifier = Modifier, on: Boolean = false) = Row(modifier.fillMaxWidth().hairBelow().heightIn(min = 52.dp).padding(horizontal = 12.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    Pix(icon, 34.dp)
    Column(Modifier.weight(1f)) {
        Text(title, style = MaterialTheme.typography.bodyLarge.copy(fontSize = 16.sp), color = Color.Black)
        if (line.isNotEmpty()) Text(line, style = MaterialTheme.typography.bodySmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Normal), color = X.second)
    }
    XpArrow()
}

/** The yellow bar that says something wants you. */
@Composable
internal fun XpNeed(n: NeedSpec, modifier: Modifier) = Column(modifier.fillMaxWidth().sheet(fill = X.note, edge = hx(0x8C8A5E)).padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Pix(if (n.tone == Tone.Warm || n.tone == Tone.Strain) "warning" else n.icon.name ?: "info", 32.dp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(n.title, style = MaterialTheme.typography.titleMedium, color = Color.Black)
            if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = Color.Black)
        }
    }
    n.act?.let { a -> XpButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) } }
}

/** A balloon: what just happened. */
@Composable
internal fun XpNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.drawBehind {
    val u = 1.dp.toPx(); val r = CornerRadius(7 * u)
    drawRoundRect(Color.Black.copy(alpha = 0.28f), Offset(2 * u, 3 * u), size, r); drawRoundRect(X.note, cornerRadius = r); drawRoundRect(hx(0x3B3A20), Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u))
}.heightIn(min = 48.dp).padding(start = 12.dp, end = if (act == null) 14.dp else 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    Pix("info", 24.dp)
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 9.dp), style = MaterialTheme.typography.bodyLarge, color = Color.Black)
    if (act != null) XpButton(ButtonSpec(ButtonKind.Main, true, false, Place.Page, run), Modifier.padding(vertical = 4.dp)) { Text(act) }
}
