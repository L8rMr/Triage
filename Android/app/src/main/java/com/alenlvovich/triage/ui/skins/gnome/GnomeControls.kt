package com.alenlvovich.triage.ui.skins.gnome

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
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
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.width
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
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
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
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
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage

/** The platform's named colors, once for light and once for dark. */
internal class Adwaita(dark: Boolean) {
    private val kit = Kit.theme("gnome"); private val night = dark
    private fun c(k: String, or: Long) = kit?.color(k, night) ?: Color(or)
    val border = c("border", 0x1F000006); val hover = c("hover", 0x0E000006); val gray = c("chosen", 0x14000006); val pressed = c("buttonDown", 0x3D000006); val track = c("track", 0x1F000006)
    val off = c("checkOff", 0x7A000006); val warnBg = c("warnBg", 0x24E01B24); val bar = c("headerBar", 0xFFFFFFFF); val dialog = c("dialog", 0xFFFAFAFB); val menu = c("menu", 0xFFFFFFFF); val toast = c("toast", 0xFF505053)
    val orange = c("orange", 0xFFE95420); val ring = c("orangeText", 0xFFB93D10); val fill = c("accent", 0xFFD04514)
    /** Between rows, and around a card. */
    val hair = if (dark) Color(0x5C000006) else Color(0x12000006)
    /** The chosen part of a toggle group. */
    val raised = if (dark) Color(0xFF5B5B60) else Color.White
    /** Five vitals, each one color everywhere: they name the thing, not how it is. */
    fun vital(id: String): Color? = when (id) { "sensors" -> "heat"; "storage", "memory", "battery", "processor", "network" -> id; else -> null }?.let { kit?.color(it, night) }
}
private val Light by lazy { Adwaita(false) }
private val Dark by lazy { Adwaita(true) }
internal val adwaita: Adwaita @Composable get() = if (Triage.palette.dark) Dark else Light

/** Orange behind white, unless the person picked a button color of their own. */
internal val suggested: Color @Composable get() = MaterialTheme.colorScheme.primary.let { if (it == Triage.palette.accent) adwaita.fill else it }
internal val onSuggested: Color @Composable get() = if (MaterialTheme.colorScheme.primary == Triage.palette.accent) Color.White else MaterialTheme.colorScheme.onPrimary

internal val LocalAsking = compositionLocalOf { false }

/** Header Capitals, for a group's name. */
private val Little = setOf("a", "an", "the", "and", "or", "in", "of", "on", "to", "for", "by", "at", "with", "from")
internal fun headline(s: String): String {
    val w = s.split(' ')
    return w.mapIndexed { i, x -> if (i > 0 && i < w.lastIndex && x in Little || '.' in x || '/' in x) x else x.replaceFirstChar { it.uppercase() } }.joinToString(" ")
}

/** A boxed list's ground, or one row's slice of it: white, a hair of an edge, and a soft shadow under a whole one. */
@Composable
internal fun Modifier.boxed(first: Boolean, last: Boolean, r: Dp = 12.dp): Modifier {
    val p = Triage.palette; val k = adwaita; val whole = first && last
    val shape = RoundedCornerShape(if (first) r else 0.dp, if (first) r else 0.dp, if (last) r else 0.dp, if (last) r else 0.dp)
    return (if (whole && !p.dark) shadow(2.dp, shape, ambientColor = Color(0x99000006), spotColor = Color(0x99000006)) else this).clip(shape).drawBehind {
        drawRect(p.card)
        if (!p.dark) clipRect { val c = r.toPx(); val line = 1.dp.toPx(); val up = if (first) 0f else 2 * c; drawRoundRect(k.hair, Offset(line / 2, line / 2 - up), Size(size.width - line, size.height - line + up + if (last) 0f else 2 * c), CornerRadius(c), style = Stroke(line)) }
    }
}

// MARK: Buttons

@Composable
internal fun GnomeButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val k = adwaita; val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val flat = b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger
    val answer = b.place == Place.Yes || b.place == Place.No
    // the AI's question gets two gray answers of one size: an orange one would be advice
    val main = b.kind == ButtonKind.Main && !LocalAsking.current
    val pill = b.big && !answer
    val shape = RoundedCornerShape(if (pill) 25.dp else 12.dp)
    val fill = when { flat -> if (down) k.gray else Color.Transparent; b.kind == ButtonKind.Danger -> k.warnBg.let { if (down) it.copy(alpha = 0.35f) else it }; main -> suggested.let { if (down) Color.Black.copy(alpha = 0.2f).compositeOver(it) else it }; down -> k.pressed; else -> k.gray }
    val ink = when { b.kind == ButtonKind.Danger || b.kind == ButtonKind.TextDanger -> p.warn; main && !flat -> onSuggested; else -> p.text }
    val press = Modifier.clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick)
    Row((if (pill || answer) modifier else modifier.minimumInteractiveComponentSize()).ring(focus, shape).heightIn(min = if (pill) 50.dp else if (answer) 48.dp else 44.dp).alpha(if (b.enabled) 1f else 0.5f).clip(shape).background(fill).then(press)
        .padding(horizontal = if (flat) 12.dp else if (pill) 24.dp else if (answer) 8.dp else 17.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
        CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(MaterialTheme.typography.titleMedium.copy(textAlign = TextAlign.Center)) { content() } }
    }
}

@Composable
private fun Modifier.ring(on: Boolean, shape: Shape): Modifier = if (on) border(2.dp, adwaita.ring.copy(alpha = 0.7f), shape).padding(3.dp) else this

@Composable
internal fun GnomeIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val k = adwaita; val touch = remember { MutableInteractionSource() }; val shape = RoundedCornerShape(12.dp)
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).ring(focus, shape).clip(shape).background(if (down) k.pressed else if (chosen) k.gray else Color.Transparent).clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.5f), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides Triage.palette.text) { content() }
    }
}

@Composable
internal fun GnomeRound(a: ActionSpec, modifier: Modifier) {
    val p = Triage.palette; val k = adwaita; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.5f).padding(vertical = 2.dp), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Box(Modifier.size(56.dp).ring(focus, CircleShape).background(if (down) k.pressed else k.gray, CircleShape), contentAlignment = Alignment.Center) { LocalSkin.current.Icon(a.icon, null, Modifier.size(22.dp), p.text) }
        Text(a.title, color = p.text, style = MaterialTheme.typography.labelLarge, textAlign = TextAlign.Center)
    }
}

// MARK: Switches, boxes, groups

@Composable
internal fun GnomeSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val fill by animateColorAsState(if (on) suggested else adwaita.off, tween(200), label = "switch"); val x by animateDpAsState(if (on) 20.dp else 0.dp, tween(200), label = "knob")
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    Box(base.size(46.dp, 26.dp).alpha(if (enabled) 1f else 0.5f).background(fill, CircleShape).padding(3.dp)) { Box(Modifier.offset(x = x).size(20.dp).shadow(1.dp, CircleShape).background(Color.White, CircleShape)) }
}

@Composable
internal fun GnomeCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val on = state != ToggleableState.Off; val shape = RoundedCornerShape(7.dp)
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(12.dp)
    Box(base.size(24.dp).alpha(if (enabled) 1f else 0.5f).let { if (on) it.background(suggested, shape) else it.border(2.dp, adwaita.off, shape) }, contentAlignment = Alignment.Center) {
        if (state == ToggleableState.On) Glyph("check", 17.dp, onSuggested) else if (on) Box(Modifier.size(12.dp, 2.5.dp).background(onSuggested, CircleShape))
    }
}

@Composable
internal fun GnomeRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(12.dp)
    Box(base.size(24.dp).alpha(if (enabled) 1f else 0.5f).let { if (on) it.background(suggested, CircleShape) else it.border(2.dp, adwaita.off, CircleShape) }, contentAlignment = Alignment.Center) { if (on) Box(Modifier.size(9.dp).background(onSuggested, CircleShape)) }
}

@Composable
internal fun Glyph(name: String, size: Dp, tint: Color = LocalContentColor.current) {
    val pic = remember(name) { Kit.theme("gnome")?.icon(name) } ?: return
    Box(Modifier.size(size).drawBehind { with(pic) { draw(this@drawBehind.size, colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(tint)) } })
}

@Composable
internal fun GnomeChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val p = Triage.palette; val k = adwaita
    Row(modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.5f).background(k.gray, RoundedCornerShape(12.dp)).padding(3.dp).selectableGroup()) {
        options.forEachIndexed { i, t ->
            val on = i == picked; val shape = RoundedCornerShape(9.dp)
            Box(Modifier.weight(1f).heightIn(min = 42.dp).let { if (on) it.shadow(1.5.dp, shape).background(k.raised, shape) else it }.selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
                Text(t, color = p.text, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun GnomeChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val p = Triage.palette; val k = adwaita; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val press = if (on == null) Modifier.clickable(touch, null, role = Role.Button, onClick = tap) else Modifier.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)
    Row(modifier.minimumInteractiveComponentSize().heightIn(min = 42.dp).clip(CircleShape).background(if (down) k.pressed else if (on == true) k.track else if (on == false) Color.Transparent else k.gray).then(if (on == false) Modifier.border(1.dp, k.border, CircleShape) else Modifier).then(press).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
        icon?.let { LocalSkin.current.Icon(it, null, Modifier.size(18.dp), p.text) }
        Text(text, color = p.text, style = MaterialTheme.typography.bodyMedium, fontWeight = if (on == true) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun GnomeSlider(s: SliderSpec, modifier: Modifier) {
    val k = adwaita; val live = if (MaterialTheme.colorScheme.primary == Triage.palette.accent) k.orange else suggested
    Slider(s.value, s.set, modifier.alpha(if (s.enabled) 1f else 0.5f), enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(28.dp, 22.dp).shadow(2.dp, CircleShape).background(Color.White, CircleShape)) },
        track = { st -> GnomeBar(((st.value - s.range.start) / (s.range.endInclusive - s.range.start)), live, Modifier, 6.dp) })
}

@Composable
internal fun GnomeBar(fraction: Float, color: Color, modifier: Modifier, height: Dp = 6.dp) {
    val track = adwaita.track
    Box(modifier.fillMaxWidth().height(height).drawBehind {
        val r = CornerRadius(size.height / 2); drawRoundRect(track, cornerRadius = r)
        val w = size.width * fraction.coerceIn(0f, 1f); if (w > 0) drawRoundRect(color, size = Size(maxOf(w, size.height), size.height), cornerRadius = r)
    })
}

// MARK: Entries

@Composable
private fun Modifier.entry(focus: Boolean): Modifier { val k = adwaita; val shape = RoundedCornerShape(12.dp); return clip(shape).background(k.gray).then(if (focus) Modifier.border(2.dp, k.ring.copy(alpha = 0.7f), shape) else Modifier) }

@Composable
internal fun GnomeField(f: FieldSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
    @Composable fun said(c: (@Composable () -> Unit)?) = CompositionLocalProvider(LocalContentColor provides p.secondary) { ProvideTextStyle(t.bodyLarge) { c?.invoke() } }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(t.titleMedium) { l() } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = t.bodyLarge.merge(f.style).copy(color = if (f.enabled) p.text else p.secondary), keyboardOptions = f.options, keyboardActions = f.actions,
            singleLine = f.single, maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(p.text)) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).entry(focus).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                said(f.lead); Box(Modifier.weight(1f).padding(vertical = 12.dp)) { if (f.value.isEmpty()) said(f.hint); inner() }; said(f.trail)
            }
        }
    }
}

@Composable
internal fun GnomeSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val p = Triage.palette; val keys = LocalFocusManager.current
    val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
    BasicTextField(text, set, modifier.fillMaxWidth(), textStyle = MaterialTheme.typography.bodyLarge.copy(color = p.text), singleLine = true, interactionSource = touch, cursorBrush = SolidColor(p.text),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { keys.clearFocus(); go() })) { inner ->
        Row(Modifier.fillMaxWidth().heightIn(min = 46.dp).entry(focus).padding(start = 14.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Glyph("search", 18.dp, p.text)
            Box(Modifier.weight(1f)) { if (text.isEmpty()) Text(hint, color = p.secondary, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis); inner() }
            if (text.isNotEmpty()) Box(Modifier.size(40.dp).clickable(remember { MutableInteractionSource() }, null, role = Role.Button) { set("") }.semantics { contentDescription = "Clear" }, contentAlignment = Alignment.Center) { Glyph("close", 16.dp, p.text) }
        }
    }
}

// MARK: Menus, alerts, and sheets

@Composable
internal fun GnomeMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(15.dp), containerColor = adwaita.menu, tonalElevation = 0.dp, shadowElevation = 6.dp, border = BorderStroke(1.dp, adwaita.hair), content = content)

@Composable
internal fun GnomeMenuItem(m: MenuSpec, modifier: Modifier) {
    val p = Triage.palette; val k = adwaita; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(modifier.padding(horizontal = 6.dp).fillMaxWidth().widthIn(min = 190.dp).clip(RoundedCornerShape(9.dp)).background(if (down || focus) k.gray else Color.Transparent).clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 12.dp).alpha(if (m.enabled) 1f else 0.5f), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.lead?.invoke(); Box(Modifier.weight(1f, fill = m.trail != null)) { m.text() }; m.trail?.invoke() } }
    }
}

/** An alert: in the middle, everything centered, Cancel first, and two buttons of one size. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun GnomeDialog(d: DialogSpec) = Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val k = adwaita; val t = MaterialTheme.typography; val shape = RoundedCornerShape(18.dp)
    EveryEdge(if (p.dark) 0.5f else 0.24f)
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().navigationBarsPadding().imePadding().padding(24.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 424.dp).fillMaxWidth().shadow(10.dp, shape).background(k.dialog, shape).clickable(remember { MutableInteractionSource() }, null) {}.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            d.title?.let { x -> CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(t.titleLarge.copy(textAlign = TextAlign.Center)) { Box(Modifier.semantics { heading() }) { x() } } } }
            d.text?.let { x -> Spacer(Modifier.height(10.dp)); CompositionLocalProvider(LocalContentColor provides p.text) { ProvideTextStyle(t.bodyLarge.copy(textAlign = TextAlign.Center)) { Box(Modifier.weight(1f, fill = false)) { x() } } } }
            Spacer(Modifier.height(24.dp))
            FlowRow(Modifier.fillMaxWidth(), Arrangement.spacedBy(12.dp), Arrangement.spacedBy(12.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 120.dp), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun GnomeSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(close, shape = RoundedCornerShape(15.dp, 15.dp, 0.dp, 0.dp), containerColor = adwaita.dialog, contentColor = Triage.palette.text, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = if (Triage.palette.dark) 0.5f else 0.24f),
    dragHandle = { Box(Modifier.padding(vertical = 10.dp).size(40.dp, 5.dp).background(adwaita.track, CircleShape)) }) { Column(Modifier.navigationBarsPadding(), content = content) }

/** A tall sheet over the page. The AI question keeps the beat bar at its foot. */
@Composable
internal fun GnomeCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val k = adwaita; val t = MaterialTheme.typography; val shape = RoundedCornerShape(15.dp, 15.dp, 0.dp, 0.dp)
    EveryEdge(if (p.dark) 0.5f else 0.24f, light = !p.dark, low = true)
    Box(Modifier.fillMaxSize().statusBarsPadding().imePadding().padding(top = 12.dp), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 640.dp).fillMaxSize().pastEdge(if (c.pulse) k.bar else k.dialog).clip(shape).background(k.dialog)) {
            Box(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
                Text(c.title, Modifier.widthIn(max = 180.dp).semantics { heading() }, color = if (c.pulse) p.secondary else p.text, style = if (c.pulse) t.bodySmall else t.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Box(Modifier.align(Alignment.CenterStart)) { if (c.back != null) GnomeIconButton(true, false, Modifier.semantics { contentDescription = "Back" }, c.back) { Glyph("back", 18.dp) } else GnomeButton(ButtonSpec(ButtonKind.Text, true, false, Place.Page, c.close), Modifier) { Text(c.leave) } }
                c.actions?.let { a -> Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) { a() } }
            }
            CompositionLocalProvider(LocalAsking provides c.pulse) { Column((if (c.pad) Modifier.padding(horizontal = 16.dp).padding(top = 6.dp, bottom = 14.dp) else Modifier).weight(1f).fillMaxWidth(), content = content) }
            if (c.pulse) BeatBar(rememberHeart(), Modifier, null, last = true)
            else Spacer(Modifier.navigationBarsPadding())
        }
    }
}

// MARK: Rows

@Composable
internal fun GnomeLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val k = adwaita; val t = MaterialTheme.typography; val c = k.vital(l.id) ?: p.text
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val press = l.open?.let { o -> Modifier.clickable(touch, null, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Row(modifier.fillMaxWidth().background(if (down) k.gray else Color.Transparent).then(press).semantics(mergeDescendants = true) {}.heightIn(min = 60.dp).padding(start = 14.dp, end = 12.dp, top = 10.dp, bottom = 10.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Glyph(if (l.id == "sensors") "sensors" else l.id, 20.dp, c)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row { Text(l.title, color = p.text, style = t.bodyLarge, softWrap = false); Spacer(Modifier.width(8.dp)); Text(l.value, Modifier.weight(1f), color = if (l.stress >= 0.75) p.warn else if (l.stress >= 0.6) p.heat else p.secondary, style = t.bodyLarge, textAlign = TextAlign.End) }
            GnomeBar(l.fraction.toFloat(), c, Modifier)
            l.note?.let { Text(it, color = p.secondary, style = t.bodySmall) }
        }
        if (l.open != null) Glyph("chevron", 16.dp, p.secondary)
    }
}

@Composable
internal fun GnomeNeed(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Row(modifier.fillMaxWidth().boxed(true, true).padding(horizontal = 14.dp, vertical = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        LocalSkin.current.Icon(n.icon, null, Modifier.size(20.dp), if (n.tone == com.alenlvovich.triage.ui.skin.Tone.Warm) p.heat else p.text)
        Column(Modifier.weight(1f)) { Text(n.title, color = p.text, style = t.bodyLarge); if (n.line.isNotEmpty()) Text(n.line, color = p.secondary, style = t.bodySmall) }
        n.act?.let { a -> GnomeButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Soft, true, false, Place.Page, n.run), Modifier.widthIn(max = 150.dp)) { Text(a) } }
    }
}

@Composable
internal fun GnomeNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.shadow(3.dp, RoundedCornerShape(26.dp)).background(adwaita.toast, RoundedCornerShape(26.dp)).heightIn(min = 48.dp).padding(start = 18.dp, end = if (act == null) 18.dp else 6.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), color = Color.White, style = MaterialTheme.typography.bodyLarge)
    if (act != null) Box(Modifier.heightIn(min = 40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.14f)).clickable(role = Role.Button, onClick = run).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) { Text(act, color = Color.White, style = MaterialTheme.typography.titleMedium) }
}
