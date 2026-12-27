package com.alenlvovich.triage.ui.skins.flip

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBarsPadding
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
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
import com.alenlvovich.triage.ui.skin.KitNames
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.skin.stopTaps
import com.alenlvovich.triage.ui.theme.Readable
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay

/** Where a question's two big keys begin, so the screen can end above them. */
internal class Answers { var top by mutableFloatStateOf(-1f) }
internal val LocalAnswers = compositionLocalOf<Answers?> { null }

@Composable
internal fun Said(style: TextStyle, ink: Color, content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(style) { content() } }

/** Another window: nothing here lies on the plastic. */
@Composable
private fun OnScreen(answers: Answers? = null, content: @Composable () -> Unit) = CompositionLocalProvider(LocalOnPlastic provides false, LocalBare provides false, LocalHoused provides true, LocalAnswers provides answers) { content() }

/** The faceplate's light, or the color someone picked for their buttons. */
@Composable
internal fun lightFill(): Color { val pr = MaterialTheme.colorScheme.primary; return if (pr == Triage.palette.text) coat.accent else pr }
@Composable
private fun dangerFill(): Color { val e = MaterialTheme.colorScheme.error; return if (e == Triage.palette.warn) Color(0xFFFF9A94) else e }
@Composable
private fun onFill(fill: Color): Color { val c = coat; return if (Readable.contrast(c.print, fill) >= 4.5) c.print else Color.White }

// MARK: Buttons

@Composable
internal fun FlipButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val p = Triage.palette; val c = coat; val t = MaterialTheme.typography
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val main = b.kind == ButtonKind.Main; val danger = b.kind == ButtonKind.Danger || b.place == Place.Yes && b.kind == ButtonKind.TextDanger
    val go = main || b.place == Place.Yes && !danger
    val fill = if (danger) dangerFill() else if (go) lightFill() else c.paper
    val answers = LocalAnswers.current
    if (answers != null && b.big) {
        // Deny and Approve are the two big keys under the screen
        Column(modifier.onGloballyPositioned { answers.top = it.positionInWindow().y }) {
            Spacer(Modifier.height(42.dp))
            Row(Modifier.fillMaxWidth().heightIn(min = if (LocalConfiguration.current.screenHeightDp < 480) 56.dp else 72.dp).lit(c, 22.dp, if (main || danger) fill else null, down, !b.enabled, focus).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 14.dp, vertical = 12.dp), Arrangement.Center, Alignment.CenterVertically) {
                val low = !(main || danger)
                if (b.enabled && LocalDensity.current.fontScale < 1.5f) { Printed(if (main) "check" else "close", 18.dp, low = low); Spacer(Modifier.width(9.dp)) }
                Said(t.titleLarge, if (!b.enabled) c.print else if (low) c.ink else onFill(fill)) { content() }
            }
        }
        return
    }
    val plain = (b.kind == ButtonKind.Text || b.kind == ButtonKind.TextDanger) && b.place != Place.Yes && b.place != Place.No
    if (plain) {
        Row(modifier.minimumInteractiveComponentSize().clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).drawBehind { if (focus || down) drawRoundRect(c.pick, cornerRadius = CornerRadius(8.dp.toPx())) }.padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            Said(t.titleSmall.copy(textDecoration = TextDecoration.Underline), if (!b.enabled) p.secondary else if (b.kind == ButtonKind.TextDanger) p.warn else p.text) { content() }
        }
        return
    }
    if (LocalOnPlastic.current) {
        Row(modifier.heightIn(min = 48.dp).lit(c, 15.dp, if (go || danger) fill else null, down, !b.enabled, focus).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
            Said(t.titleSmall, if (!b.enabled) c.print else if (go || danger) onFill(fill) else c.ink) { content() }
        }
        return
    }
    val ink = if (!b.enabled) p.secondary else if (down) c.lcd else if (go || danger) onFill(fill) else p.text
    Row(modifier.heightIn(min = 48.dp).widthIn(min = 72.dp).outlined(if (!b.enabled) c.lcd else if (down) c.ink else fill, if (b.enabled) c.ink else c.rule, 13.dp, if (focus) 3.dp else 1.5.dp).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(horizontal = 16.dp, vertical = 9.dp), Arrangement.Center, Alignment.CenterVertically) {
        Said(if (b.big) t.bodyLarge.copy(fontWeight = FontWeight.Bold) else t.titleSmall, ink) { content() }
    }
}

@Composable
internal fun FlipIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val look = if (LocalOnPlastic.current) Modifier.pearl(c, 23.dp, down, focus = focus) else Modifier.drawBehind { if (chosen || down || focus) drawRoundRect(c.pick, cornerRadius = CornerRadius(12.dp.toPx())); if (focus) drawRoundRect(c.ink, cornerRadius = CornerRadius(12.dp.toPx()), style = Stroke(3.dp.toPx())) }
    Box(modifier.minimumInteractiveComponentSize().size(46.dp).then(look).clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) { content() }
}

/** A lit key with its picture, and the word under it. */
@Composable
internal fun FlipRound(a: ActionSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).padding(vertical = 4.dp).alpha(if (a.enabled) 1f else 0.45f), Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Box(Modifier.size(60.dp, 56.dp).lit(c, 15.dp, down = down, focus = focus), contentAlignment = Alignment.Center) { LocalSkin.current.Icon(a.icon, null, Modifier.size(30.dp), coat.ink) }
        Text(a.title, color = c.ink, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center)
    }
}

// MARK: On, off, and one of these

@Composable
internal fun FlipSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val c = coat; val fill = lightFill()
    val base = if (change == null) modifier else modifier.minimumInteractiveComponentSize().toggleable(on, remember { MutableInteractionSource() }, null, enabled, Role.Switch, change)
    Box(base.size(48.dp, 28.dp).alpha(if (enabled) 1f else 0.45f).outlined(if (on) fill else c.paper, c.ink, 14.dp).drawBehind {
        val r = 9.5.dp.toPx(); val at = Offset(if (on) size.width - r - 4.5.dp.toPx() else r + 4.5.dp.toPx(), size.height / 2); val line = 1.5.dp.toPx()
        drawCircle(if (on) Color.White else c.band, r, at); drawCircle(if (on) c.print else c.ink, r - line / 2, at, style = Stroke(line))
    })
}

@Composable
internal fun FlipCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val c = coat; val fill = lightFill(); val mark = onFill(fill); val off = state == ToggleableState.Off
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(12.dp)
    Box(base.size(24.dp).outlined(if (!enabled) c.lcd else if (off) c.paper else fill, if (enabled) c.ink else c.rule, 7.dp).drawBehind {
        val d = 1.dp.toPx(); val ink = if (enabled) mark else c.soft
        if (state == ToggleableState.On) drawPath(Path().apply { moveTo(6.8f * d, 12.4f * d); lineTo(10.4f * d, 16f * d); lineTo(17.2f * d, 8.4f * d) }, ink, style = Stroke(3.2f * d, cap = StrokeCap.Round, join = StrokeJoin.Round))
        else if (!off) drawLine(ink, Offset(7.6f * d, 12f * d), Offset(16.4f * d, 12f * d), 3.2f * d, StrokeCap.Round)
    })
}

@Composable
internal fun FlipRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val c = coat; val ink = if (enabled) c.ink else c.rule
    val base = if (tap == null) modifier else modifier.minimumInteractiveComponentSize().selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(12.dp)
    Box(base.size(24.dp).outlined(if (enabled) c.paper else c.lcd, ink, 12.dp).drawBehind { if (on) drawCircle(ink, 5.5.dp.toPx()) })
}

@Composable
internal fun FlipChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val c = coat; val t = MaterialTheme.typography.titleSmall
    if (LocalOnPlastic.current) {
        val fill = lightFill()
        Row(modifier.fillMaxWidth().selectableGroup(), Arrangement.spacedBy(8.dp)) {
            options.forEachIndexed { i, w ->
                val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val on = i == picked
                Box(Modifier.weight(1f).heightIn(min = 48.dp).lit(c, 15.dp, if (on) fill else null, down).selectable(on, touch, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 8.dp, vertical = 8.dp), contentAlignment = Alignment.Center) { Text(w, color = if (on) onFill(fill) else c.ink, style = t, textAlign = TextAlign.Center) }
            }
        }
        return
    }
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).outlined(if (enabled) c.paper else c.lcd, if (enabled) c.ink else c.rule, 13.dp).selectableGroup()) {
        val wear = MaterialTheme.colorScheme.secondaryContainer.takeIf { it.alpha < 1f } ?: c.pick        // a color someone picked for choices comes thinned
        options.forEachIndexed { i, w ->
            val on = i == picked; val last = i == options.lastIndex
            Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 48.dp).selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton) { pick(i) }.drawBehind {
                val e = 1.5.dp.toPx(); val r = CornerRadius(11.5.dp.toPx()); val none = CornerRadius.Zero; val a = if (i == 0) r else none; val b = if (last) r else none
                if (on) drawPath(Path().apply { addRoundRect(RoundRect(Rect(if (i == 0) e else 0f, e, size.width - if (last) e else 0f, size.height - e), a, b, b, a)) }, wear)
                if (i > 0) drawRect(if (enabled) c.ink else c.rule, Offset.Zero, Size(e, size.height))
            }.padding(horizontal = 6.dp, vertical = 6.dp), contentAlignment = Alignment.Center) { Text(w, color = if (enabled) c.ink else c.soft, style = t, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.Bold, textAlign = TextAlign.Center) }
        }
    }
}

@Composable
internal fun FlipChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val press = if (on == null) Modifier.clickable(touch, null, role = Role.Button, onClick = tap) else Modifier.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)
    Row(modifier.heightIn(min = 44.dp).outlined(if (down || on == true) c.pick else c.paper, c.ink, 11.dp).then(press).padding(horizontal = 13.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        icon?.let { LocalSkin.current.Icon(it, null, Modifier.size(21.dp), c.ink) }
        Text(text, color = c.ink, style = MaterialTheme.typography.titleSmall, fontWeight = if (on == true) FontWeight.ExtraBold else FontWeight.Bold, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FlipSlider(s: SliderSpec, modifier: Modifier) {
    val c = coat; val part = ((s.value - s.range.start) / (s.range.endInclusive - s.range.start).coerceAtLeast(0.0001f)).coerceIn(0f, 1f)
    val left = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Ltr
    Slider(s.value, s.set, modifier.alpha(if (s.enabled) 1f else 0.45f), enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
        thumb = { Box(Modifier.size(22.dp, 26.dp).outlined(c.paper, c.ink, 8.dp)) },
        track = { Box(Modifier.fillMaxWidth().height(10.dp).drawBehind {
            val r = CornerRadius(size.height / 2); val w = 1.5.dp.toPx()
            drawRoundRect(c.paper, cornerRadius = r); drawRoundRect(c.aqua, Offset(if (left) 0f else size.width * (1 - part), 0f), Size(size.width * part, size.height), r)
            drawRoundRect(c.ink, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), r, style = Stroke(w))
        }) })
}

@Composable
internal fun FlipField(f: FieldSpec, modifier: Modifier) {
    val c = coat
    BareField(f, modifier, c.ink, c.soft, c.ink) { on, inside -> Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).outlined(c.paper, c.ink, 13.dp, if (on) 3.dp else 1.5.dp).padding(horizontal = 13.dp), contentAlignment = Alignment.CenterStart) { inside() } }
}

// MARK: Menus and questions

@Composable
internal fun FlipMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = DropdownMenu(open, close, modifier, shape = RoundedCornerShape(12.dp), containerColor = coat.lcd, tonalElevation = 0.dp, shadowElevation = 5.dp, border = BorderStroke(1.5.dp, coat.ink)) {
    OnScreen { content() }
}

@Composable
internal fun FlipMenuItem(m: MenuSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(modifier.fillMaxWidth().widthIn(min = 180.dp).padding(horizontal = 5.dp).drawBehind { if (down || focus) drawRoundRect(c.pick, cornerRadius = CornerRadius(8.dp.toPx())) }.clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 48.dp).padding(horizontal = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Said(MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.Bold), if (m.enabled) c.ink else c.soft) { m.lead?.invoke(); Box(Modifier.weight(1f, fill = m.trail != null)) { m.text() }; m.trail?.invoke() }
    }
}

/** A card on the screen with a hard shadow: the question on its band, then the words, then Cancel and the answer. */
@Composable
internal fun FlipDialog(d: DialogSpec) = Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val p = Triage.palette; val c = coat; val t = MaterialTheme.typography; val shape = RoundedCornerShape(16.dp)
    EveryEdge(0.42f)
    OnScreen {
        Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).statusBarsPadding().navigationBarsPadding().imePadding().padding(22.dp), contentAlignment = Alignment.Center) {
            Column(Modifier.widthIn(max = 460.dp).fillMaxWidth().drawBehind { drawRoundRect(Color(0xFF140830).copy(alpha = 0.35f), Offset(5.dp.toPx(), 5.dp.toPx()), size, CornerRadius(16.dp.toPx())) }.outlined(c.lcd, c.ink, 16.dp).clip(shape).stopTaps()) {
                Row(Modifier.fillMaxWidth().drawBehind {
                    val e = 1.5.dp.toPx(); clipPath(Path().apply { addRoundRect(RoundRect(Rect(e, e, size.width - e, size.height + 20.dp.toPx()), CornerRadius(14.5.dp.toPx()))) }) { drawRect(c.band) }; drawRect(c.rule, Offset(e, size.height - e), Size(size.width - 2 * e, e))
                }.padding(horizontal = 18.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    d.icon?.let { Said(t.titleLarge, p.text) { it() } }
                    Said(t.titleLarge, p.text) { Box(Modifier.semantics { heading() }) { d.title?.invoke() } }
                }
                d.text?.let { x -> Box(Modifier.weight(1f, fill = false).padding(start = 18.dp, end = 18.dp, top = 14.dp)) { Said(t.bodyLarge, p.secondary) { x() } } }
                Row(Modifier.fillMaxWidth().padding(18.dp), Arrangement.spacedBy(10.dp, Alignment.End), Alignment.CenterVertically) { d.no?.let { n -> Box(Modifier.weight(1f, fill = false)) { n() } }; Box(Modifier.weight(1f, fill = false)) { d.yes() } }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun FlipSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val c = coat; val shape = RoundedCornerShape(topStart = 20.dp, topEnd = 20.dp)
    ModalBottomSheet(close, shape = shape, containerColor = c.lcd, contentColor = c.ink, tonalElevation = 0.dp, scrimColor = c.shade, dragHandle = null) {
        OnScreen {
            Column(Modifier.drawBehind {
                // the outline runs over the top and off the bottom
                val w = 1.5.dp.toPx(); drawRoundRect(c.ink, Offset(w / 2, w / 2), Size(size.width - w, size.height + 200.dp.toPx()), CornerRadius(19.dp.toPx()), style = Stroke(w))
            }.navigationBarsPadding()) {
                Box(Modifier.fillMaxWidth().height(26.dp).drawBehind { drawRoundRect(c.mark, Offset(size.width / 2 - 22.dp.toPx(), 11.dp.toPx()), Size(44.dp.toPx(), 5.dp.toPx()), CornerRadius(3.dp.toPx())) })
                content()
            }
        }
    }
}

/** A page over the app is the same gadget with a taller screen. For the AI's question, the answers are keys under the hinge. */
@Composable
internal fun FlipCover(k: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Dialog(k.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val c = coat; val answers = remember { Answers() }
    EveryEdge(0f, light = true)
    // up beside the camera too: the plastic goes on under it
    val window = (LocalView.current.parent as? DialogWindowProvider)?.window
    SideEffect { window?.let { w -> w.attributes = w.attributes.apply { layoutInDisplayCutoutMode = android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES } } }
    val low = LocalConfiguration.current.screenHeightDp < 480; val typing = WindowInsets.ime.getBottom(LocalDensity.current) > with(LocalDensity.current) { 120.dp.toPx() }
    OnScreen(if (k.pulse) answers else null) {
        Box(Modifier.fillMaxSize().plastic(over = true).statusBarsPadding().navigationBarsPadding().imePadding(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.widthIn(max = 640.dp).fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(start = 13.dp, end = 13.dp, top = 3.dp, bottom = 6.dp).heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
                    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
                    Row(Modifier.heightIn(min = 46.dp).pearl(c, 23.dp, down, focus = focus).clickable(touch, null, role = Role.Button, onClick = k.back ?: k.close).padding(horizontal = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (k.back != null) Printed("back", 15.dp)
                        Text(if (k.back != null) "Back" else k.leave, color = c.print, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Bold)
                    }
                    Spacer(Modifier.weight(1f))
                    if (k.pulse && low) Little(rememberHeart(), Modifier.width(190.dp), null)
                    CompositionLocalProvider(LocalOnPlastic provides true) { k.actions?.invoke() }
                }
                var start by remember { mutableFloatStateOf(0f) }
                Box(Modifier.weight(1f).fillMaxWidth().onGloballyPositioned { start = it.positionInWindow().y }.drawBehind {
                    val side = 9.dp.toPx(); val g = 5.dp.toPx(); val keys = answers.top - start; val end = if (answers.top > 0) keys + 7.dp.toPx() else size.height - side
                    frame(c, Rect(side, 0f, size.width - side, end)); drawRoundRect(c.lcd, Offset(side + g, g), Size(size.width - 2 * (side + g), end - 2 * g), CornerRadius(15.dp.toPx()))
                    if (answers.top > 0) hinge(c, keys + 14.dp.toPx())
                }) {
                    Column(Modifier.fillMaxSize()) {
                        Box(Modifier.padding(start = 14.dp, end = 14.dp, top = 5.dp).clip(RoundedCornerShape(topStart = 15.dp, topEnd = 15.dp))) { BandRow(k.title, if (k.pulse) "ai" else null, null, true) }
                        Column(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 14.dp).padding(horizontal = if (k.pad) 16.dp else 0.dp).padding(top = if (k.pad) 12.dp else 0.dp, bottom = if (k.pulse) 0.dp else 14.dp), content = content)
                    }
                }
                if (k.pulse && !typing && !low) Little(rememberHeart(), Modifier.padding(top = 14.dp, bottom = 12.dp).width(190.dp).align(Alignment.CenterHorizontally), null)
            }
        }
    }
}

@Composable
internal fun FlipNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val c = coat
    Row(modifier.background(c.ink, RoundedCornerShape(12.dp)).heightIn(min = 48.dp).padding(start = 16.dp, end = if (act == null) 16.dp else 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 11.dp), color = c.lcd, style = MaterialTheme.typography.titleSmall)
        if (act != null) Box(Modifier.clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = run).heightIn(min = 48.dp).padding(vertical = 6.dp), contentAlignment = Alignment.Center) {
            Text(act, Modifier.background(c.accent, RoundedCornerShape(10.dp)).padding(horizontal = 14.dp, vertical = 8.dp), color = c.print, style = MaterialTheme.typography.titleSmall)
        }
    }
}

// MARK: Readings

/** One outline, a flat fill in the reading's own color, and a tick where Triage speaks up. */
@Composable
internal fun FlipBar(fraction: Double, fill: Color, modifier: Modifier, mark: Double? = null) {
    val c = coat
    Box(modifier.fillMaxWidth().height(20.dp).drawBehind {
        val e = 1.5.dp.toPx(); val h = 14.dp.toPx(); val y = (size.height - h) / 2; val r = CornerRadius(h / 2); val w = size.width * fraction.coerceIn(0.0, 1.0).toFloat()
        drawRoundRect(c.paper, Offset(0f, y), Size(size.width, h), r)
        clipPath(Path().apply { addRoundRect(RoundRect(Rect(0f, y, size.width, y + h), r)) }) { drawRect(fill, Offset(0f, y), Size(w, h)); if (w > 2 * e && w < size.width - 2 * e) drawRect(c.ink, Offset(w - e, y), Size(e, h)) }
        drawRoundRect(c.ink, Offset(e / 2, y + e / 2), Size(size.width - e, h - e), r, style = Stroke(e))
        if (mark != null && mark > 0.02 && mark < 0.98) drawRect(c.ink, Offset(size.width * mark.toFloat() - e / 2, 0f), Size(e, size.height))
    })
}

/** Picture, name, bar, value, arrow; on two lines when they don't fit on one. */
@Composable
internal fun FlipLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val c = coat; val t = MaterialTheme.typography; val skin = LocalSkin.current
    val bold = t.bodyLarge.copy(fontWeight = FontWeight.Bold); val hot = l.stress >= 0.6
    // plugged in or not is on Heart
    val value = if (l.id == "battery") l.value.substringBefore(", ") else l.value
    val press = l.open?.let { o -> Modifier.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.heightIn(min = 48.dp).padding(vertical = 7.dp), Arrangement.Center) {
        val m = rememberTextMeasurer(); val d = LocalDensity.current
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val room = maxWidth
            val name = with(d) { m.measure(l.title, bold).size.width.toDp() }.coerceAtLeast(70.dp); val amount = with(d) { m.measure(value, bold).size.width.toDp() }
            val used = 25.dp + 10.dp + 10.dp + amount + (if (hot) 22.dp else 0.dp) + if (l.open != null) 20.dp else 0.dp
            val one = room - used - name - 10.dp >= 44.dp; val apart = !one && room < used + name
            val bar = @Composable { q: Modifier -> FlipBar(l.fraction, if (l.stress >= 0.75) c.melon else if (hot) c.peach else c.reading(l.id), q, l.mark) }
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    skin.Icon(IconSpec(com.alenlvovich.triage.ui.nav.Pane.Home.icon, if (l.id == "disk") "storage" else if (l.id == "sensors" || KitNames.all.contains(l.id)) l.id else "processor"), null, Modifier.size(25.dp), coat.ink)
                    Spacer(Modifier.width(10.dp))
                    Text(l.title, if (one) Modifier.width(name) else Modifier.weight(1f), color = p.text, style = bold)
                    if (one) { Spacer(Modifier.width(10.dp)); bar(Modifier.weight(1f)) }
                    Spacer(Modifier.width(10.dp))
                    if (hot) { skin.Icon(IconSpec(com.alenlvovich.triage.ui.nav.Pane.Home.icon, "warning"), "Needs a look", Modifier.size(17.dp), coat.ink); Spacer(Modifier.width(5.dp)) }
                    if (!apart) Text(value, color = p.text, style = if (hot) bold else t.bodyLarge, textAlign = TextAlign.End)
                    if (l.open != null) { Spacer(Modifier.width(8.dp)); Printed("forward", 12.dp, low = true) }
                }
                if (apart) Text(value, Modifier.padding(start = 35.dp), color = p.text, style = if (hot) bold else t.bodyLarge)
                if (!one) bar(Modifier.padding(start = 35.dp))
            }
        }
        l.note?.let { Text(it, Modifier.padding(start = 35.dp), color = p.secondary, style = t.bodySmall) }
    }
}

@Composable
internal fun FlipNeed(n: NeedSpec, modifier: Modifier) {
    val c = coat; val t = MaterialTheme.typography
    Column(modifier.fillMaxWidth().outlined(c.needs, c.ink, 14.dp).padding(horizontal = 13.dp, vertical = 12.dp), Arrangement.spacedBy(10.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            LocalSkin.current.Icon(n.icon, null, Modifier.size(28.dp), coat.ink)
            Column { Text(n.title, color = c.ink, style = t.bodyLarge, fontWeight = FontWeight.Bold); if (n.line.isNotEmpty()) Text(n.line, color = c.ink, style = t.bodySmall) }
        }
        n.act?.let { a -> FlipButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, false, Place.Page, n.run), Modifier.widthIn(max = 480.dp).fillMaxWidth()) { Text(a) } }
    }
}

/** Working, and no telling how long: three beads that fill in turn. */
@Composable
internal fun BusyDots(modifier: Modifier) {
    val c = coat; var n by remember { mutableIntStateOf(1) }; val still = reduceMotion(LocalContext.current)
    LaunchedEffect(Unit) { while (!still) { delay(350); n = (n + 1) % 4 } }
    Box(modifier.progressSemantics().heightIn(min = 22.dp).widthIn(min = 40.dp).drawBehind {
        val r = 4.5.dp.toPx(); val e = 1.5.dp.toPx()
        for (i in 0..2) { val at = Offset(size.width / 2 + (i - 1) * 13.dp.toPx(), size.height / 2); drawCircle(if (i < n) listOf(c.aqua, c.lilac, c.lemon)[i] else c.paper, r, at); drawCircle(c.ink, r - e / 2, at, style = Stroke(e)) }
    })
}

/** A group's name with its little colored cap. */
@Composable
internal fun FlipHeading(text: String, modifier: Modifier = Modifier) {
    val c = coat
    val cap = when (text) { "Pinned" -> c.leaf; "Make room" -> c.peach; "Speed up" -> c.lemon; "Files and PDFs" -> c.lilac; "This computer" -> c.aqua; else -> listOf(c.leaf, c.peach, c.lemon, c.lilac, c.aqua)[text.sumOf { it.code } % 5] }
    Row(modifier.semantics(mergeDescendants = true) { heading() }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(13.dp).outlined(cap, c.ink, 4.dp)); Text(text, color = c.ink, style = MaterialTheme.typography.titleMedium)
    }
}

/**
 * A group lies flat on the screen, from side to side, and ends in a line of ink. Where there's little room for it (a tile
 * beside another, a note over the page) or it holds a command, it's a box of paper.
 */
@Composable
internal fun Modifier.onScreen(first: Boolean, last: Boolean): Modifier {
    val c = coat; val asking = LocalAnswers.current != null; val box = remember { mutableStateOf(asking) }
    return layout { m, k ->
        val small = asking || first && last && k.hasBoundedWidth && k.maxWidth < 300.dp.roundToPx()
        if (box.value != small) box.value = small
        val more = if (small || !k.hasBoundedWidth) 0 else 16.dp.roundToPx()
        val q = m.measure(k.copy(minWidth = if (k.minWidth > 0 && k.hasBoundedWidth) (k.minWidth + 2 * more) else k.minWidth, maxWidth = if (k.hasBoundedWidth) k.maxWidth + 2 * more else k.maxWidth))
        layout((q.width - 2 * more).coerceAtLeast(0), q.height) { q.place(-more, 0) }
    }.drawBehind {
        val e = 1.5.dp.toPx()
        if (box.value) { val r = CornerRadius(12.dp.toPx()); drawRoundRect(c.paper, cornerRadius = r); drawRoundRect(c.ink, Offset(e / 2, e / 2), Size(size.width - e, size.height - e), r, style = Stroke(e)) }
        else if (last) drawRect(c.ink, Offset(0f, size.height - e), Size(size.width, e))
    }
}
