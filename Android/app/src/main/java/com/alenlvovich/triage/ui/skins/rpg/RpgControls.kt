package com.alenlvovich.triage.ui.skins.rpg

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
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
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
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.BareField
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.Tone
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.stopTaps
import kotlin.math.roundToInt

/** An AI's question has a face, and its command stands in a well. */
internal val LocalAsk = staticCompositionLocalOf { false }

// MARK: Buttons

/** A plate that goes in when it's pressed. [on]: held in. */
@Composable
internal fun Plate(onClick: () -> Unit, modifier: Modifier = Modifier, look: Look = Look.Blue, enabled: Boolean = true, on: Boolean = false, role: Role = Role.Button, picked: Boolean? = null, content: @Composable BoxScope.() -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val press = if (picked != null) Modifier.selectable(picked, touch, null, enabled, role, onClick) else Modifier.clickable(touch, null, enabled, role = role, onClick = onClick)
    Box(modifier.drawBehind { plate(if (!enabled) Look.Off else if (on || down) Look.Down else look, focus) }.then(press), contentAlignment = Alignment.Center, content = content)
}

@Composable
private fun Inked(ink: Color, style: TextStyle, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(style.copy(textAlign = TextAlign.Center)) { content() } }

@Composable
internal fun RpgButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val c = MaterialTheme.colorScheme
    if (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) {
        // words that do something are teal
        val touch = remember { MutableInteractionSource() }
        Row(modifier.minimumInteractiveComponentSize().clickable(touch, Banded, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 12.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            Inked(if (!b.enabled) Sp.mist else if (b.kind == ButtonKind.TextDanger) Sp.rose else Sp.teal, small()) { content() }
        }
        return
    }
    // a color you picked yourself still shows
    val look = when (b.kind) { ButtonKind.Main -> if (c.primary == Sp.gold) Look.Gold else Look.of(c.primary); ButtonKind.Danger -> if (c.error == Sp.rose) Look.Red else Look.of(c.error); else -> Look.Blue }
    val ink = when { !b.enabled -> Sp.mist; b.kind == ButtonKind.Main -> if (look === Look.Gold) Sp.goldInk else c.onPrimary; b.kind == ButtonKind.Danger -> if (look === Look.Red) Sp.ivory else c.onError; else -> Sp.ivory }
    val tall = b.big || b.place == Place.Yes || b.place == Place.No
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val said = if (down) Sp.ivory else ink
    // dark letters on gold have a light shadow, and hardly any
    @Composable fun TextStyle.on() = if (said == Sp.goldInk) copy(shadow = Shadow(Color(0x66FFF79C), shadow?.offset ?: Offset.Zero, 0f)) else if (said.luminance() < 0.3f) copy(shadow = null) else this
    Box((if (tall) modifier else modifier.minimumInteractiveComponentSize()).heightIn(min = if (tall) 54.dp else 42.dp).drawBehind { plate(if (!b.enabled) Look.Off else if (down) Look.Down else look, focus) }
        .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = if (b.place == Place.Page) 14.dp else 8.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
        val row = @Composable { Row(horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) { content() } }
        if (tall) Fit(large = { Inked(said, main(1.2f).on(), row) }, little = { Inked(said, small().on(), row) }) else Inked(said, small().on(), row)
    }
}

/** Bare in a row; a plate in the bar at the top. */
internal val LocalPlates = staticCompositionLocalOf { false }

@Composable
internal fun RpgIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    if (LocalPlates.current) { Plate(onClick, modifier.size(a(22)), enabled = enabled, on = chosen) { CompositionLocalProvider(LocalContentColor provides if (enabled) Sp.ivory else Sp.mist) { content() } }; return }
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).let { if (chosen) it.drawBehind { band() } else it }.clickable(remember { MutableInteractionSource() }, Banded, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.5f), contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalContentColor provides Sp.ivory) { content() } }
}

/** A picture and its name on a plate: Home's four, side by side. */
@Composable
internal fun Key16(act: ActionSpec, modifier: Modifier) = Plate(act.run, modifier.heightIn(min = 48.dp), enabled = act.enabled) {
    Row(Modifier.padding(horizontal = 6.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        Pix(act.icon.name, dim = !act.enabled)
        Text(act.title, Modifier.weight(1f, fill = false), style = small(), color = if (act.enabled) Sp.ivory else Sp.mist, maxLines = 2)
    }
}

@Composable
internal fun RpgRound(act: ActionSpec, modifier: Modifier) = Plate(act.run, modifier.heightIn(min = 76.dp), enabled = act.enabled) {
    Column(Modifier.padding(horizontal = 4.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        val i = remember(act.icon.name) { drawn(act.icon.name) }
        if (i != null) Pix(act.icon.name, dim = !act.enabled) else com.alenlvovich.triage.ui.skin.Icon(act.icon.vector, null, tint = Sp.ivory, name = null)
        Text(act.title, style = small(1.3f).copy(textAlign = TextAlign.Center), color = if (act.enabled) Sp.ivory else Sp.mist, maxLines = 2)
    }
}

// MARK: Switches, ticks, gems, choices

/** Two joined plates: the one that's set is pressed in. */
@Composable
internal fun RpgSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    val lit = MaterialTheme.colorScheme.primary; val t = small(1f)
    Row(base.clearAndSetSemanticsIf(change == null)) {
        @Composable fun half(word: String, set: Boolean, into: Modifier) = Box(into.size(a(21), a(17)).drawBehind { plate(if (set) Look.Down else if (enabled) Look.Blue else Look.Off) }, contentAlignment = Alignment.Center) { Text(word, Modifier.clearAndSetSemantics {}, style = t, color = if (!enabled) Sp.mist else if (set) lit else Sp.ivory, maxLines = 1, softWrap = false) }
        half("On", on, Modifier); half("Off", !on, Modifier.offset(x = -a(1)))
    }
}
private fun Modifier.clearAndSetSemanticsIf(yes: Boolean) = if (yes) clearAndSetSemantics {} else this

private val Tick = listOf(3 to 6, 4 to 7, 5 to 8, 6 to 7, 7 to 6, 8 to 5, 9 to 4, 10 to 3, 11 to 2)

/** The tick breaks out of its box. */
@Composable
internal fun RpgCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap)
    Box(base.size(a(13), a(14)).alpha(if (enabled) 1f else 0.5f).drawBehind {
        val u = ap.toFloat(); fun r(x: Int, y: Int, w: Int, h: Int, c: Color) = drawRect(c, Offset(x * u, y * u), Size(w * u, h * u))
        r(0, 1, 13, 13, Color(0xFF8C94DE)); r(1, 2, 11, 11, Sp.ink); r(2, 3, 9, 9, Sp.well)
        if (state == ToggleableState.On) { for ((x, y) in Tick) r(x + 1, y + 1, 1, 3, Sp.ink); for ((x, y) in Tick) r(x, y, 1, 3, Sp.teal) }
        if (state == ToggleableState.Indeterminate) r(4, 7, 5, 2, Sp.teal)
    })
}

/** One of many is a gem in its setting. */
@Composable
internal fun RpgRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap)
    Box(base.alpha(if (enabled) 1f else 0.5f), contentAlignment = Alignment.Center) { Art16(if (on) "gem-on" else "gem-off") }
}

/** Joined plates, each as wide as its word. */
@Composable
internal fun RpgChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) = Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).selectableGroup()) {
    options.forEachIndexed { i, t ->
        val on = i == picked
        Plate({ pick(i) }, Modifier.weight(t.length + 4f).fillMaxHeight().heightIn(min = 48.dp), enabled = enabled, on = on, role = Role.RadioButton, picked = on) {
            Text(t, Modifier.padding(horizontal = 5.dp, vertical = 6.dp), style = small(1.6f).copy(textAlign = TextAlign.Center), color = if (!enabled) Sp.mist else if (on) Sp.gold else Sp.ivory, maxLines = 2)
        }
    }
}

@Composable
internal fun RpgChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) = Plate(tap, modifier.heightIn(min = 48.dp), on = on == true, role = if (on == null) Role.Button else Role.RadioButton, picked = on) {
    Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        icon?.name?.let { Pix(it) }
        Text(text, style = small(), color = if (on == true) Sp.gold else Sp.ivory, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RpgSlider(s: SliderSpec, modifier: Modifier) {
    val c = MaterialTheme.colorScheme.primary; val look = if (!s.enabled) Look.Off else if (c == Sp.gold) Look.Gold else Look.of(c)
    Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done, thumb = { Box(Modifier.size(a(9), a(15)).drawBehind { plate(look) }) },
        track = { st -> val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f); Box(Modifier.fillMaxWidth().height(a(8)).drawBehind { gauge(f.toDouble(), Sp.storage, null) }) })
}

@Composable
internal fun RpgField(f: FieldSpec, modifier: Modifier) = BareField(f, modifier, Sp.gold, Sp.blue, Sp.gold, small(), small(), 9.dp) { on, inside ->
    Box(Modifier.fillMaxWidth().heightIn(min = 46.dp).well(if (on) Sp.gold else Sp.edge).padding(start = if (f.lead == null) 12.dp else 10.dp, end = if (f.trail == null) 12.dp else 0.dp), contentAlignment = Alignment.CenterStart) { inside() }
}

// MARK: Menus, questions, and sheets

@Composable
internal fun RpgMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    DropdownMenu(open, close, shape = RectangleShape, containerColor = Sp.ink, tonalElevation = 0.dp, shadowElevation = 0.dp) {
        CompositionLocalProvider(LocalPlates provides false, LocalContentColor provides Sp.ivory) { ProvideTextStyle(small()) { Column(modifier.padding(horizontal = a(1)).window().padding(horizontal = 12.dp, vertical = 14.dp), content = content) } }
    }

@Composable
internal fun RpgMenuItem(m: MenuSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(modifier.fillMaxWidth().widthIn(min = 180.dp, max = 320.dp).clickable(touch, Banded, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 10.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        CompositionLocalProvider(LocalContentColor provides if (!m.enabled) Sp.mist else if (down || focus) Sp.gold else Sp.ivory) {
            m.lead?.let { Box(Modifier.size(a(16)), contentAlignment = Alignment.Center) { it() } }
            Box(Modifier.weight(1f)) { ProvideTextStyle(small()) { m.text() } }
            m.trail?.let { Box(Modifier.size(a(16)), contentAlignment = Alignment.Center) { it() } }
        }
    }
}

/** A window of the game's own over the app: what's behind goes dark. */
@Composable
private fun Upon(dim: Float, close: () -> Unit, content: @Composable () -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(dim)
    CompositionLocalProvider(LocalPlates provides false, LocalClear provides true, LocalContentColor provides Sp.ivory) { ProvideTextStyle(small()) { content() } }
}

/** The question in gold, what will happen, and the hand on the safe answer. */
@Composable
internal fun RpgDialog(d: DialogSpec) = Upon(0.6f, d.close) {
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().navigationBarsPadding().imePadding().padding(horizontal = 10.dp, vertical = 16.dp), contentAlignment = Alignment.Center) {
        Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().stopTaps().drawBehind { val o = 4f * ap; drawRect(Sp.night.copy(alpha = 0.6f), Offset(o, o), size) }.background(Sp.ink).padding(a(1)).window().padding(horizontal = 22.dp, vertical = 20.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            d.icon?.invoke()
            d.title?.let { t -> CompositionLocalProvider(LocalContentColor provides Sp.gold) { Fit(Modifier.semantics(mergeDescendants = true) { heading() }, 3, { ProvideTextStyle(main()) { t() } }, { ProvideTextStyle(small()) { t() } }) } }
            d.text?.let { t -> Box(Modifier.weight(1f, fill = false)) { t() } }
            Spacer(Modifier.height(2.dp))
            val no = d.no
            if (LocalDensity.current.fontScale > 1.3f && no != null) { Box(Modifier.fillMaxWidth(), propagateMinConstraints = true) { no() }; Box(Modifier.fillMaxWidth(), propagateMinConstraints = true) { d.yes() } }
            else Row(verticalAlignment = Alignment.CenterVertically) {
                Hand(Modifier.padding(end = 2.dp))
                no?.let { n -> Box(Modifier.weight(1f), propagateMinConstraints = true) { n() }; Spacer(Modifier.width(8.dp)) }
                Box(Modifier.weight(1f), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RpgSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(close, shape = RectangleShape, containerColor = Sp.ink, contentColor = Sp.ivory, tonalElevation = 0.dp, scrimColor = Sp.ink.copy(alpha = 0.7f), dragHandle = { Box(Modifier.padding(vertical = 7.dp).size(a(24), a(4)).drawBehind { plate(Look.Blue) }) }) {
        CompositionLocalProvider(LocalPlates provides false, LocalClear provides true) { Column(Modifier.navigationBarsPadding().padding(horizontal = 3.dp).window().padding(horizontal = a(3), vertical = 18.dp), content = content) }
    }

/** A whole page over the app. An AI's question has the pulse over it, and only its own answers to press. */
@Composable
internal fun RpgCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Upon(1f, c.close) {
    Box(Modifier.fillMaxSize().pastEdge(Sp.ink, top = true).background(Sp.ink).statusBarsPadding().navigationBarsPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = 640.dp).fillMaxSize().padding(horizontal = 3.dp)) {
            Win(gap = 8.dp) {
                Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (c.back != null) BackPlate(c.back) else Plate(c.close, Modifier.heightIn(min = 44.dp)) { Text(c.leave, Modifier.padding(horizontal = 12.dp), style = small(1.5f), color = Sp.ivory, maxLines = 1) }
                    Name(c.title, Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, most = 1.3f)
                    CompositionLocalProvider(LocalPlates provides true) { c.actions?.invoke() }
                }
                if (c.pulse) PulseLine(rememberHeart(), null)
            }
            CompositionLocalProvider(LocalAsk provides c.pulse) {
                Column(Modifier.weight(1f).fillMaxWidth().window().padding(horizontal = a(3), vertical = a(6)).clipToBounds().padding(horizontal = if (c.pad) 16.dp else 0.dp, vertical = 8.dp), content = content)
            }
        }
    }
}

@Composable
internal fun BackPlate(go: () -> Unit) = Plate(go, Modifier.size(a(22)).semantics { contentDescription = "Back" }) { Pix("back") }

// MARK: Readings

private fun tones(id: String) = when (id) { "storage", "disk" -> Sp.storage; "memory" -> Sp.memory; "battery" -> Sp.battery; "sensors" -> Sp.heat; else -> Sp.processor }

@Composable
internal fun RpgMeter(m: MeterSpec, modifier: Modifier, id: String = if (m.color != null) "sensors" else "processor") =
    Box(modifier.fillMaxWidth().height(a(if (m.mark == null) 8 else 10)).drawBehind { gauge(m.fraction, if (m.stress >= 0.75) Sp.past else if (m.stress >= 0.6) Sp.heat else tones(id), m.mark) })

/** With no end known, a piece crosses the gauge. */
@Composable
internal fun RpgProgress(fraction: Float?, modifier: Modifier) {
    if (fraction != null) { RpgMeter(MeterSpec(fraction.toDouble()), modifier.progressSemantics(fraction.coerceIn(0f, 1f))); return }
    val at by rememberInfiniteTransition(label = "wait").animateFloat(0f, 1f, infiniteRepeatable(tween(1500, easing = LinearEasing)), label = "at")
    Box(modifier.progressSemantics().fillMaxWidth().height(a(8)).drawBehind {
        val u = ap.toFloat(); gauge(0.0, Sp.processor, null)
        val long = 30 * u; val x = (((size.width + long) * at - long) / u).roundToInt() * u
        clipRect(u, u, size.width - u, 6 * u) { drawRect(Sp.processor[0], Offset(x, u), Size(long, u)); drawRect(Sp.processor[1], Offset(x, 2 * u), Size(long, 3 * u)); drawRect(Sp.processor[2], Offset(x, 5 * u), Size(long, u)) }
    })
}

/** Three stones, lit one after another. */
@Composable
internal fun RpgSpinner(modifier: Modifier) {
    val at by rememberInfiniteTransition(label = "wait").animateFloat(0f, 3f, infiniteRepeatable(tween(900, easing = LinearEasing)), label = "at")
    Box(modifier.progressSemantics().size(22.dp).drawBehind {
        val u = maxOf(1f, (size.width / 11).toInt().toFloat()); val y = ((size.height - 3 * u) / 2).roundToInt().toFloat()
        for (i in 0..2) { drawRect(Sp.ink, Offset(i * 4 * u + u, y + u), Size(3 * u, 3 * u)); drawRect(if (i == at.toInt() % 3) Sp.teal else Color(0xFF29846F), Offset(i * 4 * u, y), Size(3 * u, 3 * u)) }
    })
}

/** Picture, name, value, gauge, and the arrow. Past the mark the picture is the warning sign. */
@Composable
internal fun RpgLevel(l: LevelSpec, modifier: Modifier) {
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Row(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 48.dp).padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Pix(if (l.stress >= 0.6) "warning" else when (l.id) { "disk", "storage" -> "storage"; "memory", "battery", "sensors", "processor" -> l.id; else -> "info" })
        Column(Modifier.weight(1f)) {
            val ink = if (l.stress >= 0.75) Sp.rose else if (l.stress >= 0.6) Sp.gold else Sp.ivory; val t = small()
            Fit(Modifier.fillMaxWidth(), large = { Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { Text(l.title, Modifier.weight(1f), style = t, color = Sp.ivory, maxLines = 1, softWrap = false); Text(l.value, style = t, color = ink, maxLines = 1, softWrap = false) } },
                little = { Column { Text(l.title, style = t, color = Sp.ivory); Text(l.value, style = t, color = if (ink == Sp.ivory) Sp.blue else ink) } })
            RpgMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier, l.id)
            l.note?.let { Text(it, Modifier.padding(top = 2.dp), style = t, color = Sp.blue) }
        }
        if (l.open != null) Arrow()
    }
}

@Composable
internal fun NeedLines(n: NeedSpec, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (n.icon.name == "ai") Portrait("cast-helper") else Pix(n.icon.name ?: "info")
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(n.title, style = small(), color = if (n.tone == Tone.Strain) Sp.rose else Sp.gold)
            if (n.line.isNotEmpty()) Text(n.line, style = small(), color = Sp.blue)
        }
    }
    n.act?.let { act -> Row(verticalAlignment = Alignment.CenterVertically) { if (n.main) Hand(Modifier.padding(end = 2.dp)); RpgButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Soft, true, true, Place.Page, n.run), Modifier.weight(1f)) { Text(act) } } }
}

/** Ink, with a brass line. With something to take back, it's a save point: the lantern is lit. */
@Composable
internal fun RpgNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.drawBehind { drawRect(Sp.ink); box(Sp.brass, ap.toFloat(), ap.toFloat()) }.heightIn(min = 52.dp).padding(start = 14.dp, end = if (act == null) 14.dp else 8.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    if (act != null) Art16("lantern")
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 8.dp), style = small(), color = Sp.ivory)
    if (act != null) RpgButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, run), Modifier) { Text(act) }
}
