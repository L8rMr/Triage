package com.alenlvovich.triage.ui.skins.ulm

import androidx.compose.foundation.BorderStroke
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
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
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
import com.alenlvovich.triage.feature.heart.reduceMotion
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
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
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay

/** The AI's question: its two answers are the only green and red keys, side by side and the same size. */
internal val LocalAsking = compositionLocalOf { false }

@Composable
private fun Said(style: androidx.compose.ui.text.TextStyle, ink: Color, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink, LocalGlyph provides null) { ProvideTextStyle(style) { content() } }

// MARK: Keys

@Composable
internal fun UlmButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val ink = if (b.enabled) p.text else p.secondary
    val label = @Composable { s: androidx.compose.ui.text.TextStyle -> Said(s, ink) { Row(verticalAlignment = Alignment.CenterVertically) { content() } } }
    val asking = LocalAsking.current
    when {
        b.place == Place.No -> RoundKey(Dome.Black, "close", b.onClick, modifier.widthIn(min = 88.dp), on = b.enabled) { label(t.bodyMedium) }
        b.place == Place.Yes -> RoundKey(if (b.kind == ButtonKind.Danger) Dome.Red else Dome.Yellow, "check", b.onClick, modifier.widthIn(min = 88.dp), on = b.enabled) { label(t.bodyMedium) }
        b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger -> {
            val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
            Row(modifier.minimumInteractiveComponentSize().background(if (down) case.recess else Color.Transparent).then(if (focus) Modifier.border(2.dp, p.text, RoundedCornerShape(3.dp)) else Modifier)
                .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
                Said(t.bodyLarge, if (!b.enabled) p.hint else if (b.kind == ButtonKind.TextDanger) p.warn else p.text) { content() }
            }
        }
        asking && b.big -> RoundKey(if (b.kind == ButtonKind.Other) Dome.Red else Dome.Green, if (b.kind == ButtonKind.Other) "close" else "check", b.onClick, modifier, size = 72.dp, on = b.enabled) { label(t.bodyLarge) }
        // the answer is always at the lower right, its name beside it
        b.big -> RoundKey(dome(b.kind), glyph(b.kind), b.onClick, modifier.heightIn(min = 60.dp), size = 44.dp, on = b.enabled, beside = true, end = true) { label(t.titleMedium) }
        else -> RoundKey(dome(b.kind), glyph(b.kind), b.onClick, modifier.heightIn(min = 48.dp), size = 28.dp, on = b.enabled, beside = true) { label(t.bodyLarge) }
    }
}
private fun dome(k: ButtonKind) = when (k) { ButtonKind.Main -> Dome.Yellow; ButtonKind.Danger -> Dome.Red; ButtonKind.Soft -> Dome.Brown; else -> Dome.Black }
private fun glyph(k: ButtonKind) = when (k) { ButtonKind.Main -> "check"; ButtonKind.Danger -> "trash"; else -> "forward" }

@Composable
internal fun UlmIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).clickable(touch, null, enabled, role = Role.Button, onClick = onClick), contentAlignment = Alignment.Center) { DomeCap(if (chosen) Dome.Brown else Dome.Black, 28.dp, enabled, down, focus, content) }
}

/** What each tool's key is made of: brown changes something, black only looks, and red is for good. */
internal fun domeOf(id: String) = when (id) {
    "emptytrash" -> Dome.Red
    "speedup", "space", "sleep", "apps", "uninstall", "browsers", "startup", "tidy", "pdf", "convert", "rename", "autopilot", "awake", "displayoff" -> Dome.Brown
    else -> Dome.Black
}

@Composable
internal fun UlmRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography.labelLarge.copy(textAlign = TextAlign.Center)
    if (a.id == "volume" || a.id == "sound") {
        val v = rememberVolume()
        Column(modifier.clickable(remember { MutableInteractionSource() }, null, a.enabled, role = Role.Button, onClick = a.run).padding(vertical = 4.dp), Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) {
            Knob(v); Text(if (v == null) a.title else "${a.title} ${Math.round(v * 10)}", color = p.text, style = t)
        }
    } else RoundKey(domeOf(a.id), a.icon.name ?: a.id, a.run, modifier, on = a.enabled) { Text(a.title, color = if (a.enabled) p.text else p.secondary, style = t) }
}

// MARK: Switches, ticks, and banks

/** Both ends are named, and the true one is bold. */
@Composable
internal fun UlmSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val p = Triage.palette; val k = case; val t = MaterialTheme.typography.bodyMedium
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    Row(base, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        Text("off", Modifier.clearAndSetSemantics {}, color = if (on || !enabled) p.secondary else p.text, style = t, fontWeight = if (on) FontWeight.Normal else FontWeight.Bold)
        Box(Modifier.size(52.dp, 26.dp).drawBehind {
            val line = 1.dp.toPx(); val r = androidx.compose.ui.geometry.CornerRadius(2.dp.toPx())
            drawRoundRect(if (enabled) Color(0xFF3A3732) else k.recess, cornerRadius = r); drawRect(Color(0x800E0D0B).copy(alpha = if (enabled) 0.5f else 0f), Offset(0f, 0f), Size(size.width, 2 * line)); drawRoundRect(if (enabled) Color(0xFF15130F) else k.rim, Offset(line / 2, line / 2), Size(size.width - line, size.height - line), r, style = Stroke(line))
            val w = 24.dp.toPx(); val x = if (on) size.width - w - 2 * line else 2 * line; val h = size.height - 4 * line
            // a ribbed thumb
            drawRect(Color(0xFFF6F3EB), Offset(x, 2 * line), Size(w, h)); var i = 3.dp.toPx(); while (i < w - line) { drawRect(Color(0xFFC6BFB0), Offset(x + i, 2 * line), Size(line, h)); i += 4.dp.toPx() }
        })
        Text("on", Modifier.clearAndSetSemantics {}, color = if (on && enabled) p.text else p.secondary, style = t, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal)
    }
}

@Composable
internal fun UlmCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(12.dp)
    TickKey(state, enabled, base, "check")
}

@Composable
private fun TickKey(state: ToggleableState, enabled: Boolean, modifier: Modifier, mark: String) {
    val k = case; val down = state != ToggleableState.Off
    Box(modifier.size(24.dp).squareKey(k, down && enabled, on = enabled), contentAlignment = Alignment.Center) {
        if (state == ToggleableState.On) Glyph(mark, 18.dp, if (enabled) k.onDown else Triage.palette.secondary)
        else if (down) Box(Modifier.size(11.dp, 1.5.dp).background(if (enabled) k.onDown else Triage.palette.secondary))
    }
}

/** One of several: the same key, and only one stays down. */
@Composable
internal fun UlmRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(12.dp)
    TickKey(ToggleableState(on), enabled, base, "check")
}

@Composable
internal fun UlmChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val k = case; val p = Triage.palette
    Row(modifier.fillMaxWidth().padding(bottom = 2.dp).selectableGroup()) {
        options.forEachIndexed { i, t ->
            val down = i == picked && enabled
            Box(Modifier.weight(1f).heightIn(min = 46.dp).squareKey(k, down, i == 0, i == options.lastIndex, enabled).selectable(i == picked, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
                Text(t, color = if (!enabled) p.secondary else if (down) k.onDown else p.text, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun UlmChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val k = case; val p = Triage.palette
    if (on == null) { RoundKey(Dome.Black, "search", tap, modifier.heightIn(min = 48.dp).padding(end = 8.dp), size = 28.dp, beside = true) { Text(text, color = p.text, style = MaterialTheme.typography.bodyMedium, maxLines = 1) }; return }
    Row(modifier.heightIn(min = 46.dp).squareKey(k, on).selectable(on, remember { MutableInteractionSource() }, null, role = Role.RadioButton, onClick = tap).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        icon?.let { LocalSkin.current.Icon(it, null, Modifier.size(20.dp), if (on) k.onDown else p.text) }
        Text(text, color = if (on) k.onDown else p.text, style = MaterialTheme.typography.bodyMedium, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun UlmSlider(s: SliderSpec, modifier: Modifier) {
    val k = case; val p = Triage.palette
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(18.dp, 28.dp).squareKey(k, false, on = s.enabled), contentAlignment = Alignment.Center) { Box(Modifier.size(2.dp, 16.dp).background(p.text)) } },
        track = { Box(Modifier.fillMaxWidth().height(4.dp).background(if (s.enabled) p.text else p.secondary, RoundedCornerShape(2.dp))) })
}

// MARK: Fields

private val Corner = RoundedCornerShape(3.dp)

@Composable
private fun Modifier.field(focus: Boolean): Modifier { val p = Triage.palette; return background(p.card, Corner).border(if (focus) 2.dp else 1.dp, if (focus) p.text else case.edge, Corner) }

@Composable
internal fun UlmField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        f.label?.let { l -> Said(t.titleMedium, p.text) { l() } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = t.bodyLarge.merge(f.style).copy(color = if (f.enabled) p.text else p.hint), keyboardOptions = f.options, keyboardActions = f.actions,
            singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(p.text)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).field(focus).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Said(t.bodyLarge, p.secondary) { f.lead?.invoke() }
                Box(Modifier.weight(1f).padding(vertical = 11.dp)) { if (f.value.isEmpty()) Said(t.bodyLarge, p.secondary) { f.hint?.invoke() }; inner() }
                Said(t.bodyLarge, p.secondary) { f.trail?.invoke() }
            }
        }
    }
}

@Composable
internal fun UlmSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette; val keys = LocalFocusManager.current
    val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
    BasicTextField(text, set, modifier.fillMaxWidth(), textStyle = MaterialTheme.typography.bodyLarge.copy(color = p.text), singleLine = true, interactionSource = touch, cursorBrush = SolidColor(p.text),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { keys.clearFocus(); go() })) { inner ->
        Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).field(focus).padding(start = 13.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Glyph("search", 20.dp, p.secondary)
            Box(Modifier.weight(1f)) { if (text.isEmpty()) Text(small(hint), color = p.secondary, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis); inner() }
            if (text.isNotEmpty()) Box(Modifier.size(40.dp).clickable(remember { MutableInteractionSource() }, null, role = Role.Button) { set("") }.semantics { contentDescription = "Clear" }, contentAlignment = Alignment.Center) { Glyph("close", 18.dp, p.secondary) }
        }
    }
}

// MARK: Menus, the plate, and sheets

@Composable
internal fun UlmMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = DropdownMenu(open, close, modifier, shape = RoundedCornerShape(2.dp), containerColor = Triage.palette.card, tonalElevation = 0.dp, shadowElevation = 6.dp, border = BorderStroke(1.dp, case.edge)) {
    CompositionLocalProvider(LocalGlyph provides null) { content() }
}

@Composable
internal fun UlmMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette; val k = case; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val ink = if (down || focus) k.onDown else if (m.enabled) p.text else p.hint
    Row(modifier.fillMaxWidth().widthIn(min = 180.dp).background(if (down || focus) k.down else Color.Transparent).clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Said(MaterialTheme.typography.bodyLarge, ink) { m.lead?.invoke(); Box(Modifier.weight(1f, fill = m.trail != null)) { m.text() }; m.trail?.invoke() }
    }
}

/** The plate: it rises over the keys, so its answer is where the page's was. Its keys wait half a second, so a double press can't confirm. */
@Composable
internal fun UlmDialog(d: DialogSpec) = Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val t = MaterialTheme.typography
    EveryEdge(0.42f, low = true)
    var ready by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(500); ready = true }
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().imePadding(), contentAlignment = Alignment.BottomCenter) {
        Column(Modifier.widthIn(max = 640.dp).fillMaxWidth().pastEdge(p.bg).drawBehind { drawRect(p.bg); drawRect(p.text, size = Size(size.width, 1.dp.toPx())); drawRect(Color.White.copy(alpha = if (p.dark) 0.06f else 0.8f), Offset(0f, 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }
            .clickable(remember { MutableInteractionSource() }, null) {}.navigationBarsPadding().padding(horizontal = 16.dp).padding(top = 22.dp, bottom = 14.dp)) {
            CompositionLocalProvider(LocalGlyph provides null) {
                d.title?.let { x -> Said(t.titleLarge, p.text) { Box(Modifier.semantics { heading() }) { x() } } }
                d.text?.let { x -> Spacer(Modifier.height(10.dp)); Said(t.bodyLarge.copy(fontSize = t.titleSmall.fontSize, lineHeight = t.titleSmall.lineHeight), p.text) { Box(Modifier.weight(1f, fill = false)) { x() } } }
            }
            Spacer(Modifier.height(18.dp))
            Box {
                Row(Modifier.fillMaxWidth(), Arrangement.End, Alignment.Top) { d.no?.let { n -> Box(Modifier.weight(1f, fill = false).widthIn(max = 170.dp)) { n() }; Spacer(Modifier.size(12.dp)) }; Box(Modifier.weight(1f, fill = false).widthIn(max = 200.dp)) { d.yes() } }
                if (!ready) Box(Modifier.matchParentSize().clickable(remember { MutableInteractionSource() }, null) {}.clearAndSetSemantics {})
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun UlmSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    ModalBottomSheet(close, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), shape = RectangleShape, containerColor = p.bg, contentColor = p.text, tonalElevation = 0.dp, scrimColor = Color(0xFF23211E).copy(alpha = 0.42f), dragHandle = null) {
        CompositionLocalProvider(LocalGlyph provides null) {
            Column(Modifier.drawBehind { drawRect(p.text, size = Size(size.width, 1.dp.toPx())) }.navigationBarsPadding()) {
                Row(Modifier.fillMaxWidth().padding(end = 8.dp, top = 6.dp), Arrangement.End) { Box(Modifier.semantics { contentDescription = "Close" }) { UlmIconButton(true, false, Modifier, close) { Glyph("close", 16.dp) } } }
                content()
            }
        }
    }
}

@Composable
internal fun UlmCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val t = MaterialTheme.typography
    EveryEdge(0f, light = !p.dark)
    CompositionLocalProvider(LocalGlyph provides null, LocalHeads provides remember { Heads() }, LocalAsking provides c.pulse) {
        Box(Modifier.fillMaxSize().pastEdge(p.bg, top = true).background(p.bg).statusBarsPadding().navigationBarsPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.widthIn(max = 640.dp).fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    RoundKey(Dome.Black, if (c.back != null) "back" else "close", c.back ?: c.close, size = 28.dp, beside = true) { Text(if (c.back != null) "Back" else c.leave, color = p.text, style = t.titleSmall.copy(fontWeight = FontWeight.Normal)) }
                    Text(c.title, Modifier.weight(1f).semantics { heading() }, color = if (c.pulse) p.secondary else p.text, style = if (c.pulse) t.bodyMedium else t.titleMedium, textAlign = TextAlign.End, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    c.actions?.invoke()
                }
                if (c.pulse) MiniGlass(rememberHeart(), Modifier.padding(horizontal = 16.dp).padding(top = 2.dp, bottom = 6.dp), null)
                Column((if (c.pad) Modifier.padding(horizontal = 16.dp).padding(top = 14.dp, bottom = 10.dp) else Modifier).weight(1f).fillMaxWidth(), content = content)
            }
        }
    }
}

// MARK: Readings

@Composable
internal fun UlmLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val press = l.open?.let { o -> Modifier.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.drawBehind { drawRect(p.stroke, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }.padding(top = 11.dp, bottom = 13.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(small(l.title), Modifier.weight(1f), color = p.text, style = t.titleMedium)
            Text(l.value, color = p.text, style = t.bodyMedium, fontWeight = if (l.stress >= 0.6) FontWeight.Bold else null, textAlign = TextAlign.End)
            if (l.open != null) Box(Modifier.padding(start = 6.dp)) { Glyph("chevron", 16.dp, p.text) }
        }
        HoleRow(l.fraction, Modifier)
        l.note?.let { Text(it, color = p.secondary, style = t.bodySmall) }
    }
}

@Composable
internal fun UlmNeed(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Row(modifier.fillMaxWidth().drawBehind { drawRect(p.text, size = Size(size.width, 1.dp.toPx())) }.padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(n.title, color = p.text, style = t.titleSmall)
            if (n.line.isNotEmpty()) Text(n.line, color = p.secondary, style = t.bodyMedium)
        }
        n.act?.let { a -> RoundKey(if (n.main) Dome.Yellow else Dome.Black, "forward", n.run, Modifier.widthIn(min = 72.dp, max = 110.dp)) { Text(a, color = p.text, style = t.labelLarge, textAlign = TextAlign.Center) } }
    }
}

@Composable
internal fun UlmNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val p = Triage.palette; val k = case
    Row(modifier.drawBehind { drawRect(p.card); drawRect(k.edge, style = Stroke(1.dp.toPx())) }.heightIn(min = 48.dp).padding(start = 14.dp, end = if (act == null) 14.dp else 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 10.dp), color = p.text, style = MaterialTheme.typography.bodyMedium)
        if (act != null) RoundKey(Dome.Black, "undo", run, size = 28.dp, beside = true) { Text(act, color = p.text, style = MaterialTheme.typography.bodyMedium) }
    }
}

/** Three holes that fill in turn: something is counting. */
@Composable
internal fun UlmSpinner(modifier: Modifier) {
    var n by remember { mutableIntStateOf(1) }; val still = reduceMotion(LocalContext.current)
    LaunchedEffect(Unit) { while (!still) { delay(400); n = (n + 1) % 4 } }
    Box(modifier.progressSemantics().size(24.dp), contentAlignment = Alignment.Center) { Holes(3, 1, n.toFloat(), Modifier.size(24.dp, 6.dp)) }
}
