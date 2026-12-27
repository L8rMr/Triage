package com.alenlvovich.triage.ui.skins.slumber

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Search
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
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.feature.heart.reduceMotion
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
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.stopTaps
import com.alenlvovich.triage.ui.theme.Triage

/** A kit picture by its name. */
internal fun kitIcon(name: String) = IconSpec(Icons.Filled.Info, name)

@Composable
private fun Said(style: TextStyle, ink: Color, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(style) { content() } }

/** Another window: what's in it doesn't lie on the case. */
@Composable
private fun OnPage(ask: Boolean = false, content: @Composable () -> Unit) = CompositionLocalProvider(LocalOnCase provides false, LocalBare provides false, LocalHoused provides true, LocalAsk provides ask) { content() }

private fun steps(c: Color) = listOf(lerp(c, Color.White, 0.16f), c, lerp(c, Color.Black, 0.16f))
/** Raspberry, or the color someone picked for their buttons. */
@Composable
internal fun candyFill(): List<Color> { val pr = MaterialTheme.colorScheme.primary; val c = coat; return if (pr == c.rasp) c.candy else remember(pr) { steps(pr) } }
/** Removing something is the same raspberry, and the words say what happens; a color someone picked for it still shows. */
@Composable
private fun dangerFill(): List<Color> { val e = MaterialTheme.colorScheme.error; return if (e == Triage.palette.warn) candyFill() else remember(e) { steps(e) } }

// MARK: Buttons

private val LocalTrimmed = compositionLocalOf { false }

@Composable
internal fun SlumberButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val c = coat; val t = MaterialTheme.typography; val scheme = MaterialTheme.colorScheme
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val danger = b.kind == ButtonKind.Danger || b.place == Place.Yes && b.kind == ButtonKind.TextDanger; val main = b.kind == ButtonKind.Main || danger || b.place == Place.Yes
    if ((b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) && b.place != Place.Yes && b.place != Place.No) {
        Row(modifier.minimumInteractiveComponentSize().clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).drawBehind { if (focus || down) drawRoundRect(c.pick, cornerRadius = CornerRadius(size.height / 2)) }.padding(horizontal = 12.dp, vertical = 8.dp).alpha(if (b.enabled) 1f else 0.5f), Arrangement.Center, Alignment.CenterVertically) {
            Said(t.labelLarge, if (b.kind == ButtonKind.TextDanger && scheme.error != Triage.palette.warn) scheme.error else if (scheme.primary == c.rasp) c.softInk else scheme.primary) { content() }
        }
        return
    }
    val fill = if (danger) dangerFill() else candyFill(); val custom = danger && scheme.error != Triage.palette.warn
    val ink = if (!main) c.softInk else if (custom) scheme.onError else scheme.onPrimary
    // the page's main button runs from side to side on a phone; on a tablet it stops at a size a hand would make it
    if (b.big && LocalConfiguration.current.screenWidthDp >= 600 && !LocalTrimmed.current) {
        Box(modifier, contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalTrimmed provides true) { SlumberButton(b, Modifier.widthIn(max = 440.dp).fillMaxWidth(), content) } }
        return
    }
    Row(modifier.let { if (b.big) it else it.minimumInteractiveComponentSize() }.heightIn(min = if (b.big) 54.dp else 44.dp).widthIn(min = 64.dp).alpha(if (b.enabled) 1f else 0.45f).candy(c, main, fill, down, 27.dp, focus)
        .clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = if (b.big) 18.dp else 17.dp, vertical = 9.dp).offset(y = if (down) 2.dp else 0.dp), Arrangement.Center, Alignment.CenterVertically) {
        Said(if (b.big) t.labelLarge.copy(fontSize = 18.sp, lineHeight = 22.sp) else t.labelLarge, ink) { content() }
    }
}

@Composable
internal fun SlumberIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState(); val round = LocalOnCase.current
    val look = if (round) Modifier.puff(c, down, focus) else Modifier.drawBehind { if (chosen || down || focus) drawCircle(c.pick); if (focus) drawCircle(c.rasp, size.minDimension / 2 - 1.dp.toPx(), style = Stroke(2.dp.toPx())) }
    // on the page, a picture is raspberry unless the page says otherwise
    Box(modifier.minimumInteractiveComponentSize().size(44.dp).then(look).clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) { CompositionLocalProvider(LocalContentColor provides c.softInk) { content() } }
}

private fun Coat.panFor(id: String) = when (id) { "speedup" -> pan("speedUp"); "space" -> pan("space"); "volume", "sound" -> pan("hardware"); "sleep" -> pan("tools"); else -> pan("pinned") }

/** A pan of color with its word under it. */
@Composable
internal fun SlumberRound(a: ActionSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Column(modifier.let { if (focus) it.background(c.pick, RoundedCornerShape(18.dp)) else it }.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.45f), Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
        Pan(a.icon, c.panFor(a.id), if (a.square) 50.dp else 60.dp, down = down)
        Text(a.title, color = c.ink, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center)
    }
}

@Composable
internal fun SlumberMonogram(name: String, modifier: Modifier) {
    val c = coat; val colors = listOf("hardware", "files", "apps", "tools", "makeRoom", "settings")
    Pan(null, c.pan(colors[name.sumOf { it.code } % colors.size]), 33.dp, modifier) { Text(name.take(1).uppercase(), color = Color.White, style = MaterialTheme.typography.titleLarge.copy(fontSize = 16.sp, lineHeight = 18.sp), maxLines = 1) }
}

// MARK: On, off, and one of these

@Composable
internal fun SlumberSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val c = coat; val fill = candyFill()
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    Box(base.size(52.dp, 30.dp).alpha(if (enabled) 1f else 0.45f).drawWithCache {
        val d = 1.dp.toPx(); val r = CornerRadius(size.height / 2); val o = Offset(if (on) 37 * d else 15 * d, 15 * d)
        val face = if (on) Brush.verticalGradient(fill.take(2)) else Brush.verticalGradient(listOf(lerp(if (c.dark) c.field else Color(0xFFF1D6E4), Color.Black, 0.08f), if (c.dark) c.field else Color(0xFFF1D6E4)), 0f, 9 * d)
        val knob = Brush.verticalGradient(listOf(Color.White, Color(0xFFD9DEE6)), 3 * d, 27 * d)
        onDrawBehind {
            drawRoundRect(face, cornerRadius = r); drawRoundRect(if (on) fill[2] else if (c.dark) c.hem else Color(0xFFC98AAC), Offset(0.75f * d, 0.75f * d), Size(size.width - 1.5f * d, size.height - 1.5f * d), r, style = Stroke(1.5f * d))
            drawCircle(Color(0xFF7A0F4C).copy(alpha = 0.3f), 12.6f * d, o.copy(y = o.y + d)); drawCircle(knob, 12 * d, o)
        }
    })
}

@Composable
internal fun SlumberCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val c = coat; val fill = candyFill(); val mark = MaterialTheme.colorScheme.onPrimary; val off = state == ToggleableState.Off
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(12.dp)
    Box(base.size(24.dp).alpha(if (enabled) 1f else 0.45f).drawWithCache {
        val d = 1.dp.toPx(); val r = CornerRadius(8 * d); val face = Brush.verticalGradient(fill.take(2)); val tick = Path().apply { moveTo(6.8f * d, 12.4f * d); lineTo(10.4f * d, 16f * d); lineTo(17.2f * d, 8.6f * d) }
        onDrawBehind {
            if (off) { drawRoundRect(c.field, cornerRadius = r); drawRoundRect(c.hem, Offset(d, d), Size(size.width - 2 * d, size.height - 2 * d), CornerRadius(7 * d), style = Stroke(2 * d)) } else drawRoundRect(face, cornerRadius = r)
            if (state == ToggleableState.On) drawPath(tick, mark, style = Stroke(3.2f * d, cap = StrokeCap.Round, join = StrokeJoin.Round)) else if (!off) drawLine(mark, Offset(7.6f * d, 12f * d), Offset(16.4f * d, 12f * d), 3.2f * d, StrokeCap.Round)
        }
    })
}

@Composable
internal fun SlumberRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val c = coat; val fill = candyFill(); val dot = MaterialTheme.colorScheme.onPrimary
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(12.dp)
    Box(base.size(24.dp).alpha(if (enabled) 1f else 0.45f).drawBehind {
        val d = 1.dp.toPx(); if (on) { drawCircle(Brush.verticalGradient(fill.take(2))); drawCircle(dot, 4.6f * d) } else { drawCircle(c.field); drawCircle(c.hem, 11 * d, style = Stroke(2 * d)) }
    })
}

/** A pink trough with the chosen one as a white pill. */
@Composable
internal fun SlumberChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val c = coat; val pr = MaterialTheme.colorScheme.primary; val trough = if (c.dark) c.field else Color(0xFFFFD6EA)
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).alpha(if (enabled) 1f else 0.5f).card(c, 24.dp, trough, Color.Transparent).padding(4.dp).selectableGroup()) {
        options.forEachIndexed { i, w ->
            val on = i == picked; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
            Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 40.dp).drawWithCache {
                val at = round(Rect(Offset.Zero, size), minOf(20.dp.toPx(), size.height / 2)); val body = at.path(); val pen = at.out(-1.dp.toPx()).path()
                onDrawBehind { if (on) { drawPath(body, if (c.dark) c.pick else Color.White); drawPath(pen, pr, style = Stroke(2.dp.toPx())) } else if (down) drawPath(body, c.pick) }
            }.selectable(on, touch, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
                Text(w, color = if (!on) c.ink else if (c.dark) c.ink else pr, style = MaterialTheme.typography.titleSmall, textAlign = TextAlign.Center)
            }
        }
    }
}

@Composable
internal fun SlumberChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val press = if (on == null) Modifier.clickable(touch, null, role = Role.Button, onClick = tap) else Modifier.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)
    val look = if (on == true) Modifier.card(c, 22.dp, c.pick, if (c.dark) c.rasp else Color(0xFFE36AA8), 2.dp) else Modifier.candy(c, false, down = down, corner = 22.dp)
    Row(modifier.heightIn(min = 44.dp).then(look).then(press).padding(horizontal = 15.dp, vertical = 6.dp).offset(y = if (down && on != true) 2.dp else 0.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        icon?.let { LocalSkin.current.Icon(it, null, Modifier.size(20.dp), c.softInk) }
        Text(text, color = if (on == true) c.ink else c.softInk, style = MaterialTheme.typography.titleSmall, maxLines = 1)
    }
}

/** The tube of gloss with a silver knob. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SlumberSlider(s: SliderSpec, modifier: Modifier) {
    val c = coat; val part = ((s.value - s.range.start) / (s.range.endInclusive - s.range.start).coerceAtLeast(0.0001f)).coerceIn(0f, 1f)
    Slider(s.value, s.set, modifier.alpha(if (s.enabled) 1f else 0.45f), enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(28.dp).drawWithCache {
            val d = 1.dp.toPx(); val r = size.minDimension / 2; val face = Brush.verticalGradient(0f to Color.White, 0.35f to Color(0xFFE3E7ED), 0.75f to Color(0xFFB4BBC8), 1f to Color(0xFFEEF1F5))
            onDrawBehind { drawCircle(Color(0xFF7A0F4C).copy(alpha = 0.22f), r, Offset(r, r + 2 * d)); drawCircle(c.metalEdge, r); drawCircle(face, r - 1.2f * d); drawCircle(Color.White.copy(alpha = 0.9f), 3.4f * d, Offset(r * 0.72f, r * 0.6f)) }
        }) },
        track = { Tube(part, c.gloss("storage"), tall = 20.dp, cap = false) })
}

@Composable
internal fun SlumberField(f: FieldSpec, modifier: Modifier) {
    val c = coat
    BareField(f, modifier, c.ink, c.dim, c.rasp, label = MaterialTheme.typography.titleLarge.copy(fontSize = 17.sp, lineHeight = 22.sp, color = c.heading), inset = 11.dp) { on, inside ->
        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).card(c, 20.dp, c.field, if (on) c.rasp else c.hem, if (on) 2.5.dp else 1.5.dp).padding(horizontal = 15.dp), contentAlignment = Alignment.CenterStart) { inside() }
    }
}

// MARK: Menus and questions

@Composable
internal fun SlumberMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = DropdownMenu(open, close, modifier, shape = RoundedCornerShape(16.dp), containerColor = coat.white, tonalElevation = 0.dp, shadowElevation = 6.dp, border = BorderStroke(1.5.dp, coat.hem)) { OnPage { content() } }

@Composable
internal fun SlumberMenuItem(m: MenuSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(modifier.fillMaxWidth().widthIn(min = 190.dp).padding(horizontal = 6.dp).drawBehind { if (down || focus) drawRoundRect(c.pick, cornerRadius = CornerRadius(12.dp.toPx())) }.clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 12.dp).alpha(if (m.enabled) 1f else 0.5f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        CompositionLocalProvider(LocalContentColor provides c.softInk) { m.lead?.invoke() }
        Said(MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Bold), c.heading) { Box(Modifier.weight(1f, fill = m.trail != null)) { m.text() } }
        CompositionLocalProvider(LocalContentColor provides c.softInk) { m.trail?.invoke() }
    }
}

/** What a question is about, from the page it's asked on. */
private fun about(route: String): String { val id = route.substringAfter("tool/").substringBefore("?").substringBefore("/"); return when { id in setOf("settings", "help", "alerts", "remote", "apps", "space", "clips", "pdf", "files") -> id; id == "folder" -> "files"; route.startsWith("tool/") -> if (id == "sound") "volume" else id; else -> "help" } }
private fun Coat.panOn(route: String) = when (about(route)) { "help", "space", "files" -> pan("makeRoom"); "settings" -> pan("settings"); "remote" -> pan("hardware"); "alerts" -> pan("ai"); "apps" -> pan("apps"); else -> pan("makeRoom") }

/** A small pink case over a plum shade: a pan, the question, plain words, and the main answer last. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SlumberDialog(d: DialogSpec) {
    Veil()
    Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) { Question(d) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Question(d: DialogSpec) {
    val c = coat; val t = MaterialTheme.typography; val route = LocalRoute.current; val stack = LocalDensity.current.fontScale > 1.3f
    EveryEdge(0f, light = !c.dark)
    OnPage {
        Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().navigationBarsPadding().imePadding().padding(18.dp), contentAlignment = Alignment.Center) {
            Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().smallCase(c, 28.dp).stopTaps().padding(7.dp).clip(RoundedCornerShape(22.dp)).background(c.page).padding(start = 18.dp, end = 18.dp, top = 18.dp, bottom = 16.dp)) {
                val pan = @Composable { Pan(null, c.panOn(route), 50.dp) { CompositionLocalProvider(LocalContentColor provides Color.White) { val own = d.icon; if (own != null) own() else LocalSkin.current.Icon(kitIcon(about(route)), null, Modifier.size(28.dp), Color.White) } } }
                val words = @Composable { m: Modifier ->
                    Column(m, Arrangement.spacedBy(6.dp)) {
                        Said(t.titleLarge, c.heading) { Box(Modifier.semantics { heading() }) { d.title?.invoke() } }
                        d.text?.let { x -> Said(t.bodyLarge, c.ink) { x() } }
                    }
                }
                if (stack) { pan(); Spacer(Modifier.height(10.dp)); words(Modifier.weight(1f, fill = false)) }
                else Row(Modifier.weight(1f, fill = false), Arrangement.spacedBy(13.dp)) { pan(); words(Modifier.weight(1f).padding(top = 3.dp)) }
                FlowRow(Modifier.fillMaxWidth().padding(top = 16.dp), Arrangement.spacedBy(11.dp, Alignment.End), Arrangement.spacedBy(4.dp)) { d.no?.invoke(); d.yes() }
            }
        }
    }
}

/** The frame of a question or a sheet, in the case's color. It has no glitter: that's only on the case itself. */
private fun Modifier.smallCase(c: Coat, corner: androidx.compose.ui.unit.Dp, open: Boolean = false): Modifier = drawWithCache {
    val d = 1.dp.toPx(); val tail = if (open) 200 * d else 0f; val at = round(Rect(0f, 0f, size.width, size.height + tail), corner.toPx()); val body = at.path(); val rim = at.out(2 * d).path(); val fill = slant(170f, size, 0f to c.case[0], 1f to c.case[2]); val lip = at.out(-d).path()
    val light = Brush.verticalGradient(0f to Color.White.copy(alpha = if (c.dark) 0.25f else 0.95f), 1f to Color.Transparent, startY = 0f, endY = 16 * d); val drop = Rim(at.out(2 * d), Color(0xFF3D0A2B).copy(alpha = 0.4f), 16 * d, outside = true)
    onDrawBehind { translate(0f, 6 * d) { drop.draw(this) }; drawPath(rim, c.edge); drawPath(body, fill); drawPath(lip, light, style = Stroke(2 * d)) }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SlumberSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val c = coat
    ModalBottomSheet(close, Modifier.statusBarsPadding(), shape = RoundedCornerShape(topStart = 34.dp, topEnd = 34.dp), containerColor = c.edge, contentColor = c.ink, tonalElevation = 0.dp, scrimColor = c.shade, dragHandle = null, contentWindowInsets = { WindowInsets(0, 0, 0, 0) }) {
        OnPage {
            Column(Modifier.padding(start = 2.dp, end = 2.dp, top = 2.dp).smallCase(c, 32.dp, open = true).padding(start = 7.dp, end = 7.dp)) {
                Box(Modifier.fillMaxWidth().height(22.dp), contentAlignment = Alignment.Center) { Box(Modifier.size(56.dp, 8.dp).hinge(c)) }
                Column(Modifier.sunk(26.dp, 26.dp, 0.dp, 0.dp).padding(top = 14.dp).navigationBarsPadding(), content = content)
            }
        }
    }
}

/** A page over the app is the same case with one sheet in it. */
@Composable
internal fun SlumberCover(k: CoverSpec, content: @Composable ColumnScope.() -> Unit) {
    Curtain()
    Dialog(k.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) { CoverPage(k, content) }
}

@Composable
private fun CoverPage(k: CoverSpec, content: @Composable ColumnScope.() -> Unit) {
    val c = coat; val t = MaterialTheme.typography; val beads = com.alenlvovich.triage.ui.skin.rememberExtra(BEADS)
    EveryEdge(0f, light = !c.dark)
    OnPage(ask = k.pulse) {
        Box(Modifier.fillMaxSize().vanity(over = true).statusBarsPadding().navigationBarsPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.widthIn(max = 700.dp).fillMaxSize()) {
                CompositionLocalProvider(LocalOnCase provides true) {
                    Row(Modifier.fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 2.dp, bottom = 7.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.semantics { contentDescription = if (k.back != null) "Back" else k.leave }) { SlumberIconButton(true, false, Modifier, k.back ?: k.close) { CaseIcon("back") } }
                        Box(Modifier.weight(1f).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) { if (k.pulse) Beads(k.title, beads) { Edged(k.title) } }
                        val own = k.actions; if (own != null) own() else Spacer(Modifier.width(48.dp))
                    }
                }
                Column(Modifier.weight(1f).fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 2.dp, bottom = 10.dp).sunk(34.dp, 34.dp, 30.dp, 30.dp)) {
                    if (k.pulse) PulseBar(rememberHeart(), Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 10.dp), null)
                    else Text(k.title, Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 8.dp).semantics { heading() }, color = c.rasp, style = t.headlineLarge)
                    Column(Modifier.weight(1f).fillMaxWidth().padding(horizontal = if (k.pad) 16.dp else 0.dp).padding(bottom = if (k.pad) 16.dp else 0.dp), content = content)
                }
            }
        }
    }
}

/** A white pill with a pan, and Undo when it can be undone. */
@Composable
internal fun SlumberNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val c = coat
    Row(modifier.card(c, 28.dp, c.white, c.hem, 2.dp).heightIn(min = 54.dp).padding(start = 9.dp, end = if (act == null) 20.dp else 8.dp, top = 4.dp, bottom = 5.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.dp)) {
        Pan(IconSpec(Icons.Filled.Check, "check"), c.pan("makeRoom"), 30.dp)
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 7.dp), color = c.ink, style = MaterialTheme.typography.titleSmall)
        if (act != null) SlumberButton(ButtonSpec(ButtonKind.Soft, true, false, Place.Page, run), Modifier) { Text(act) }
    }
}

@Composable
internal fun SlumberEmpty(title: String, line: String?, modifier: Modifier) {
    val c = coat
    Row(modifier.fillMaxWidth().padding(vertical = 16.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Pan(IconSpec(Icons.Filled.Search, "search"), c.pan("pinned"), 38.dp)
        Column(Modifier.weight(1f)) { Text(title, color = c.ink, style = MaterialTheme.typography.titleMedium); line?.let { Text(it, color = c.dim, style = MaterialTheme.typography.bodyMedium) } }
    }
}

// MARK: Readings

/** Work under way: the same tube, its flecks on the move. With no telling how long, a short run of gloss goes from end to end. */
@Composable
internal fun SlumberProgress(fraction: Float?, modifier: Modifier) {
    val c = coat; val still = reduceMotion(LocalContext.current)
    val m = modifier.let { if (fraction == null) it.progressSemantics() else it.progressSemantics(fraction.coerceIn(0f, 1f)) }
    if (still) { Tube(fraction ?: 0.35f, c.gloss("storage"), m, tall = 20.dp, cap = false); return }
    val go = rememberInfiniteTransition(label = "gloss"); val drift: State<Float> = go.animateFloat(0f, 1f, infiniteRepeatable(tween(7000, easing = LinearEasing)), label = "flecks")
    if (fraction == null) { val from: State<Float> = go.animateFloat(0f, 0.68f, infiniteRepeatable(tween(1300), RepeatMode.Reverse), label = "on its way"); Tube(0.32f, c.gloss("storage"), m, tall = 20.dp, cap = false, drift = drift, from = from) }
    else Tube(fraction, c.gloss("storage"), m, tall = 20.dp, cap = false, drift = drift)
}

/** A thin flat bar, for a row that's one of many. */
@Composable
internal fun ThinBar(fraction: Float, color: Color, modifier: Modifier) {
    val c = coat
    Box(modifier.fillMaxWidth().height(9.dp).drawBehind { val r = CornerRadius(size.height / 2); drawRoundRect(if (c.dark) c.line else Color(0xFFF7DCEA), cornerRadius = r); if (fraction > 0f) drawRoundRect(color, size = Size((size.width * fraction.coerceIn(0f, 1f)).coerceAtLeast(size.height), size.height), cornerRadius = r) })
}

/** One reading: its name and value, then the gloss, then who's behind it. [across]: on one line, as a tablet has room for. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SlumberLevel(l: LevelSpec, modifier: Modifier, across: Boolean = false, arrow: Boolean = false) {
    val c = coat; val t = MaterialTheme.typography; val skin = LocalSkin.current; val hot = l.stress >= 0.6; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val press = l.open?.let { o -> Modifier.clickable(touch, null, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    val tube = @Composable { m: Modifier -> Tube(l.fraction.toFloat(), c.gloss(l.id), m, l.mark?.toFloat()) }
    val warn = @Composable { if (hot) { skin.Icon(kitIcon("warning"), "Needs a look", Modifier.padding(end = 5.dp).size(18.dp), Triage.palette.let { if (l.stress >= 0.75) it.warn else it.heat }) } }
    val bold = t.titleMedium; val value = if (hot || across) bold else t.bodyLarge
    val base = modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.drawBehind { if (down || focus) drawRoundRect(c.pick.copy(alpha = 0.6f), Offset(-6.dp.toPx(), 0f), Size(size.width + 12.dp.toPx(), size.height), CornerRadius(14.dp.toPx())) }
    if (across) Row(base.heightIn(min = 54.dp).padding(vertical = 6.dp), Arrangement.spacedBy(16.dp), Alignment.CenterVertically) {
        Text(l.title, Modifier.width(96.dp), color = c.ink, style = bold); tube(Modifier.weight(1.1f))
        Row(Modifier.width(176.dp), verticalAlignment = Alignment.CenterVertically) { warn(); Text(l.value, color = c.ink, style = value) }
        Text(l.note ?: "", Modifier.weight(1f), color = c.dim, style = t.bodyMedium)
        if (arrow && l.open != null) skin.Icon(kitIcon("forward"), null, Modifier.size(17.dp), c.softInk)
    }
    else Column(base.padding(vertical = 5.dp), Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            FlowRow(Modifier.weight(1f), Arrangement.SpaceBetween) {
                Text(l.title, Modifier.padding(end = 10.dp), color = c.ink, style = bold)
                Row(verticalAlignment = Alignment.CenterVertically) { warn(); Text(l.value, color = c.ink, style = value) }
            }
            if (arrow && l.open != null) skin.Icon(kitIcon("forward"), null, Modifier.padding(start = 8.dp).size(17.dp), c.softInk)
        }
        tube(Modifier)
        l.note?.let { Text(it, color = c.dim, style = t.bodyMedium) }
    }
}

/** Something that needs you, on yellow with a gold edge. */
@Composable
internal fun SlumberNeed(n: NeedSpec, modifier: Modifier, across: Boolean = false) {
    val c = coat; val t = MaterialTheme.typography; val name = n.icon.name ?: "ai"
    val act = @Composable { m: Modifier -> n.act?.let { a -> SlumberButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, false, Place.Page, n.run), m) { Text(a, textAlign = TextAlign.Center) } }; Unit }
    val words = @Composable { m: Modifier -> Column(m) { Text(n.title, color = c.ink, style = t.titleMedium); if (n.line.isNotEmpty()) Text(n.line, color = c.dim, style = t.bodyMedium) } }
    val pan = @Composable { Pan(n.icon, c.pan(when (name) { "storage", "space" -> "space"; "memory" -> "speedUp"; "battery" -> "apps"; else -> "ai" }), 36.dp) }
    val box = modifier.fillMaxWidth().card(c, 18.dp, c.needs, c.needsEdge, 2.dp).padding(horizontal = 14.dp, vertical = 11.dp)
    if (across) Row(box, Arrangement.spacedBy(13.dp), Alignment.CenterVertically) { pan(); words(Modifier.weight(1f)); act(Modifier) }
    else Column(box, Arrangement.spacedBy(6.dp)) { Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) { pan(); words(Modifier.weight(1f)) }; act(Modifier.fillMaxWidth()) }
}

