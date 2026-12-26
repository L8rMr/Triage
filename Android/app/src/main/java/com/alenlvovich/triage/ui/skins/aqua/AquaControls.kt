@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.aqua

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
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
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
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.glance.appwidget.cornerRadius
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.EveryEdge
import com.alenlvovich.triage.ui.skin.pastEdge
import com.alenlvovich.triage.ui.skin.FieldSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MenuSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SliderSpec
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage

/** On the dark glass of an alert, words and fields are light. */
internal val LocalOnNight = staticCompositionLocalOf { false }

// MARK: Buttons

@Composable
internal fun AquaButton(b: ButtonSpec, modifier: Modifier, content: @Composable RowScope.() -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val c = MaterialTheme.colorScheme; val p = Triage.palette
    if (LocalOnBar.current) { BarButton(b.onClick, modifier) { content() }; return }
    val answer = b.place == Place.Yes || b.place == Place.No; val call = LocalCall.current && b.big
    val tall = b.big || answer
    val danger = b.kind == ButtonKind.Danger
    val dark = b.kind == ButtonKind.Main || danger || call || answer
    // someone's own color for buttons wins over the blue
    val own = c.primary != p.accent
    val fill = when {
        !b.enabled -> Aq.off
        call -> if (b.kind == ButtonKind.Main) Aq.green else Aq.red
        danger -> Aq.red
        b.place == Place.No -> Aq.gray
        b.kind == ButtonKind.Main -> if (own) arrayOf(0f to lerp(c.primary, Color.White, 0.35f), .49f to lerp(c.primary, Color.White, 0.1f), .5f to c.primary, 1f to lerp(c.primary, Color.Black, 0.1f)) else Aq.blue
        else -> Aq.white
    }
    val ink = if (!b.enabled) hex(0x6B6B6B) else if (dark) Color.White else if (b.kind == ButtonKind.TextDanger) Triage.palette.warn else hex(0x1C2430)
    val style = (if (call) MaterialTheme.typography.headlineLarge else if (tall) MaterialTheme.typography.titleLarge else MaterialTheme.typography.titleSmall).copy(textAlign = TextAlign.Center)
    Row((if (tall) modifier else modifier.heightIn(min = 44.dp)).clickable(touch, null, b.enabled, role = Role.Button, onClick = b.onClick).padding(vertical = if (tall) 0.dp else 5.dp)
        .let { if (focus) it.border(3.dp, Color(0xB83A7AD9), RoundedCornerShape(12.dp)) else it }
        .gel(fill, if (!b.enabled) hex(0x9A9A9A) else if (dark) Color.Black.copy(alpha = 0.75f) else hex(0x8E96A0), if (tall) 10.dp else 7.dp, if (tall && dark) 2.dp else 1.dp, if (b.enabled) 0.45f else 0f, if (dark) 0.28f else 0.8f)
        .drawWithContent { drawContent(); if (down) drawRoundRect(Color.Black.copy(alpha = 0.28f), cornerRadius = CornerRadius((if (tall) 10 else 7).dp.toPx())) }
        .heightIn(min = if (call) 57.dp else if (tall) 47.dp else 34.dp).padding(horizontal = if (tall) 14.dp else 12.dp, vertical = 6.dp), Arrangement.Center, Alignment.CenterVertically) {
        CompositionLocalProvider(LocalContentColor provides ink) { ProvideTextStyle(if (dark && b.enabled) style.raised() else if (b.enabled) style.pressed() else style) { content() } }
    }
}

@Composable
internal fun AquaIconButton(enabled: Boolean, chosen: Boolean, modifier: Modifier, onClick: () -> Unit, content: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Box(modifier.size(44.dp).clip(RoundedCornerShape(8.dp)).background(if (down) Color.Black.copy(alpha = 0.25f) else if (chosen) Triage.palette.pick.copy(alpha = 0.25f) else Color.Transparent).clickable(touch, null, enabled, role = Role.Button, onClick = onClick).alpha(if (enabled) 1f else 0.4f), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalContentColor provides if (LocalOnBar.current) Color.White else Aq.head) { content() }
    }
}

@Composable
internal fun AquaRound(a: ActionSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Column(modifier.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.45f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Tile(a.icon.vector, a.icon.name, 57.dp, down = down)
        Text(a.title, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold).pressed(), color = hex(0x1E2733), textAlign = TextAlign.Center)
    }
}

// MARK: Switches and choices

/** The sliding switch with its words. */
@Composable
internal fun AquaSwitch(on: Boolean, enabled: Boolean, modifier: Modifier, change: ((Boolean) -> Unit)?) {
    val at by animateFloatAsState(if (on) 1f else 0f, tween(180), label = "slide")
    val touch = remember { MutableInteractionSource() }
    val base = if (change == null) modifier else modifier.toggleable(on, touch, null, enabled, Role.Switch, change).padding(vertical = 8.dp)
    val shape = RoundedCornerShape(5.dp); val word = TextStyle(fontFamily = MaterialTheme.typography.bodyLarge.fontFamily, fontWeight = FontWeight.Bold, fontSize = with(LocalDensity.current) { 16.dp.toSp() })
    Box(base.size(94.dp, 27.dp).alpha(if (enabled) 1f else 0.45f).clip(shape).background(Brush.verticalGradient(listOf(hex(0xDCDCDC), Color.White)))) {
        Box(Modifier.fillMaxHeight().width((40 + 54 * at).dp).background(Brush.verticalGradient(*Aq.blue)))
        Text("ON", Modifier.align(Alignment.CenterStart).offset(x = (13 - 54 * (1 - at)).dp).clearAndSetSemantics {}, style = word.raised(), color = Color.White)
        Text("OFF", Modifier.align(Alignment.CenterStart).offset(x = (51 + 54 * at).dp).clearAndSetSemantics {}, style = word, color = hex(0x6B6B6B), maxLines = 1, softWrap = false)
        Box(Modifier.offset(x = (53 * at).dp).size(41.dp, 27.dp).gel(Aq.white, hex(0x868E98), 5.dp, light = 0.9f))
        Box(Modifier.matchParentSize().border(1.dp, hex(0x7D8792), shape))
    }
}

@Composable
internal fun AquaCheck(state: ToggleableState, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.size(44.dp).triStateToggleable(state, remember { MutableInteractionSource() }, null, enabled, Role.Checkbox, tap).padding(12.dp)
    val on = state != ToggleableState.Off
    Box(base.size(20.dp).alpha(if (enabled) 1f else 0.5f).gel(if (on) Aq.gelBlue else Aq.gelWhite, if (on) hex(0x24528F) else hex(0x7E7E7E), 4.dp, below = 0.8f).drawBehind {
        val s = size.width; val w = 2.8.dp.toPx(); val ink = hex(0x10243F)
        if (state == ToggleableState.On) drawPath(Path().apply { moveTo(s * 0.22f, s * 0.48f); lineTo(s * 0.44f, s * 0.74f); lineTo(s * 0.92f, s * -0.02f) }, ink, style = Stroke(w, cap = StrokeCap.Round, join = StrokeJoin.Round))
        else if (state == ToggleableState.Indeterminate) drawLine(ink, Offset(s * 0.26f, s / 2), Offset(s * 0.74f, s / 2), w, StrokeCap.Round)
    })
}

@Composable
internal fun AquaRadio(on: Boolean, enabled: Boolean, modifier: Modifier, tap: (() -> Unit)?) {
    val base = if (tap == null) modifier else modifier.size(44.dp).selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton, tap).padding(12.dp)
    Box(base.size(20.dp).alpha(if (enabled) 1f else 0.5f).gel(if (on) Aq.gelBlue else Aq.gelWhite, if (on) hex(0x24528F) else hex(0x7E7E7E), 10.dp, light = 0f, below = 0.8f).drawBehind { if (on) drawCircle(hex(0x10243F), 3.5.dp.toPx()) })
}

/** Joined buttons; the chosen one is pressed in and blue. */
@Composable
internal fun AquaChoice(options: List<String>, picked: Int, enabled: Boolean, modifier: Modifier, pick: (Int) -> Unit) {
    val shape = RoundedCornerShape(7.dp)
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min).alpha(if (enabled) 1f else 0.5f).clip(shape).border(1.dp, hex(0x5F6B79), shape).selectableGroup()) {
        options.forEachIndexed { i, t ->
            val on = i == picked && enabled
            if (i > 0) Box(Modifier.width(1.dp).fillMaxHeight().background(hex(0x7D8792)))
            Box(Modifier.weight(1f).fillMaxHeight().heightIn(min = 44.dp).background(Brush.verticalGradient(*(if (on) Aq.key else Aq.white))).drawBehind { if (on) drawRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.4f), Color.Transparent), endY = 5.dp.toPx())) }
                .selectable(on, remember { MutableInteractionSource() }, null, enabled, Role.RadioButton) { pick(i) }.padding(horizontal = 6.dp, vertical = 6.dp), contentAlignment = Alignment.Center) {
                Text(t, style = MaterialTheme.typography.titleSmall.let { if (on) it.raised() else it.pressed() }, color = if (on) Color.White else Aq.head, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
internal fun AquaChip(text: String, icon: IconSpec?, on: Boolean?, modifier: Modifier, tap: () -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val lit = down || on == true
    val base = modifier.heightIn(min = 44.dp)
    Row((if (on == null) base.clickable(touch, null, role = Role.Button, onClick = tap) else base.selectable(on, touch, null, role = Role.RadioButton, onClick = tap)).padding(vertical = 6.dp).gel(if (lit) Aq.key else Aq.white, if (lit) hex(0x263B57) else hex(0x8E96A0), 16.dp, light = if (lit) 0.2f else 0f, below = 0.7f).heightIn(min = 32.dp).padding(horizontal = 13.dp),
        horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.CenterVertically) {
        icon?.let { Icon(it.vector, null, Modifier.size(20.dp), tint = if (lit) Color.White else Aq.head, name = it.name) }
        Text(text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Bold).let { if (lit) it.raised() else it.pressed() }, color = if (lit) Color.White else Aq.head, maxLines = 1)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AquaSlider(s: SliderSpec, modifier: Modifier) = Slider(s.value, s.set, modifier, enabled = s.enabled, valueRange = s.range, onValueChangeFinished = s.done,
    thumb = { Box(Modifier.size(24.dp).gel(Aq.gelWhite, hex(0x7E868F), 12.dp, light = 0f, below = 0.6f)) },
    track = { st ->
        val f = ((st.value - s.range.start) / (s.range.endInclusive - s.range.start)).coerceIn(0f, 1f); val live = s.enabled
        Box(Modifier.fillMaxWidth().height(9.dp).gel(shine(0f to 0x8C8C8C, 1f to 0xF1F1F1), hex(0x808080), 4.5.dp, light = 0f, below = 0.8f).drawWithContent {
            drawContent(); if (live && f > 0.02f) clipRect(right = size.width * f) { drawRoundRect(Brush.verticalGradient(*Aq.fillBlue), cornerRadius = CornerRadius(size.height / 2)); drawRoundRect(hex(0x2B5C9A), cornerRadius = CornerRadius(size.height / 2), style = Stroke(1.dp.toPx())) }
        })
    })

// MARK: Fields

@Composable
internal fun AquaField(f: FieldSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState(); val night = LocalOnNight.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(7.dp)) {
        f.label?.let { l -> CompositionLocalProvider(LocalContentColor provides if (night) Color.White else Aq.head) { ProvideTextStyle(MaterialTheme.typography.titleMedium.let { if (night) it.raised() else it.pressed() }) { Box(Modifier.padding(start = if (night) 0.dp else 10.dp)) { l() } } } }
        BasicTextField(f.value, f.set, Modifier.fillMaxWidth(), enabled = f.enabled, textStyle = MaterialTheme.typography.bodyLarge.merge(f.style).copy(color = if (f.enabled) Color.Black else hex(0x6B6B6B)), keyboardOptions = f.options, keyboardActions = f.actions, singleLine = f.single,
            maxLines = f.maxLines, minLines = f.minLines, visualTransformation = f.look, interactionSource = touch, cursorBrush = SolidColor(hex(0x3568C4))) { inner ->
            Row(Modifier.fillMaxWidth().heightIn(min = 45.dp).table().let { if (focus) it.border(2.dp, Color(0xB83A7AD9), RoundedCornerShape(9.dp)) else it }.padding(start = 11.dp, end = if (f.trail == null) 11.dp else 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CompositionLocalProvider(LocalContentColor provides Aq.detail) { f.lead?.invoke() }
                Box(Modifier.weight(1f).padding(vertical = 10.dp)) {
                    if (f.value.isEmpty()) CompositionLocalProvider(LocalContentColor provides hex(0x6B7280)) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { f.hint?.invoke() } }
                    inner()
                }
                CompositionLocalProvider(LocalContentColor provides Aq.detail) { f.trail?.invoke() }
            }
        }
    }
}

@Composable
internal fun AquaSearch(text: String, hint: String, modifier: Modifier, set: (String) -> Unit, go: () -> Unit) {
    val focus = LocalFocusManager.current
    BasicTextField(text, set, modifier.fillMaxWidth(), textStyle = MaterialTheme.typography.bodyLarge.copy(color = Color.Black), singleLine = true, cursorBrush = SolidColor(hex(0x3568C4)),
        keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus(); go() })) { inner ->
        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(vertical = 5.dp).drawBehind {
            val r = CornerRadius(size.height / 2); val u = 1.dp.toPx(); val s = Size(size.width - 2 * u, size.height - 2 * u)
            drawRoundRect(Color.White.copy(alpha = 0.8f), Offset(0f, u), size, r); drawRoundRect(Brush.verticalGradient(listOf(hex(0x6F6F6F), hex(0xB0B0B0))), cornerRadius = r); drawRoundRect(Color.White, Offset(u, u), s, r)
            drawRoundRect(Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.26f), Color.Transparent), endY = 5 * u), Offset(u, u), s, r)
        }.heightIn(min = 34.dp).padding(start = 11.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Outlined.Search, null, Modifier.size(20.dp), tint = hex(0x5A5A5A))
            Box(Modifier.weight(1f)) { if (text.isEmpty()) Text(hint, style = MaterialTheme.typography.bodyLarge, color = hex(0x5B5B5B), maxLines = 1, overflow = TextOverflow.Ellipsis); inner() }
            if (text.isNotEmpty()) Box(Modifier.clickable(role = Role.Button) { set("") }.padding(6.dp).size(20.dp).background(hex(0x8A929C), CircleShape), contentAlignment = Alignment.Center) { Icon(Icons.Filled.Close, "Clear", Modifier.size(12.dp), tint = Color.White) }
        }
    }
}

// MARK: Menus, alerts, and sheets

@Composable
internal fun AquaMenu(open: Boolean, modifier: Modifier, close: () -> Unit, content: @Composable ColumnScope.() -> Unit) =
    DropdownMenu(open, close, modifier, shape = RoundedCornerShape(4.dp), containerColor = hex(0xFBFBFB), tonalElevation = 0.dp, shadowElevation = 12.dp, border = BorderStroke(1.dp, hex(0xA8A8A8))) { CompositionLocalProvider(LocalOnBar provides false) { content() } }

@Composable
internal fun AquaMenuItem(m: MenuSpec, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    val hot = down && m.enabled
    Row(modifier.fillMaxWidth().background(if (hot) Brush.verticalGradient(listOf(hex(0x3E70C9), hex(0x2A5AB4))) else SolidColor(Color.Transparent)).clickable(touch, null, m.enabled, role = Role.Button, onClick = m.onClick).heightIn(min = 44.dp).padding(horizontal = 16.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        CompositionLocalProvider(LocalContentColor provides if (hot) Color.White else if (m.enabled) Color.Black else hex(0x767676)) {
            m.lead?.invoke()
            Box(Modifier.weight(1f, fill = false)) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { m.text() } }
            if (m.trail != null) { Spacer(Modifier.weight(0.01f)); m.trail.invoke() }
        }
    }
}

/** An alert: deep blue glass in the middle of the screen, the likely answer on the right. */
@Composable
internal fun AquaAlert(d: DialogSpec) = Dialog(d.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(0.4f)
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = d.close).systemBarsPadding().imePadding().padding(24.dp), contentAlignment = Alignment.Center) {
        CompositionLocalProvider(LocalOnNight provides true, LocalContentColor provides Color.White) {
            Column(Modifier.widthIn(max = 340.dp).fillMaxWidth().shadow(16.dp, RoundedCornerShape(16.dp)).drawBehind {
                val r = CornerRadius(16.dp.toPx()); val w = 2.dp.toPx()
                drawRoundRect(hex(0xC9D2E2), cornerRadius = r)
                val clip = Path().apply { addRoundRect(RoundRect(Rect(w, w, size.width - w, size.height - w), CornerRadius(14.dp.toPx()))) }
                clipPath(clip) {
                    drawRect(Brush.verticalGradient(listOf(hex(0x33466F), hex(0x1D2C52))))
                    drawOval(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.42f), Color.White.copy(alpha = 0.12f)), startY = 0f, endY = 34.dp.toPx()), Offset(-size.width * 0.15f, -46.dp.toPx()), Size(size.width * 1.3f, 80.dp.toPx()))
                }
            }.clickable(remember { MutableInteractionSource() }, null) {}.padding(horizontal = 14.dp).padding(top = 18.dp, bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                d.title?.let { t -> ProvideTextStyle(MaterialTheme.typography.titleLarge.copy(textAlign = TextAlign.Center).raised()) { Box(Modifier.semantics { heading() }) { t() } } }
                d.text?.let { t -> ProvideTextStyle(MaterialTheme.typography.bodyLarge.copy(textAlign = TextAlign.Center).raised()) { Box(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState())) { t() } } }
                FlowRow(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), maxItemsInEachRow = 2) {
                    val least = (112 * LocalDensity.current.fontScale).dp
                    d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = least), propagateMinConstraints = true) { n() } }
                    Box(Modifier.weight(1.5f).widthIn(min = least), propagateMinConstraints = true) { d.yes() }
                }
            }
        }
    }
}

/** A page that slides up over this one, with its own bar. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun AquaSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = ModalBottomSheet(close, shape = RectangleShape, containerColor = hex(0xCBD2DA), contentColor = Color.Black, tonalElevation = 0.dp, scrimColor = Color.Black.copy(alpha = 0.5f), dragHandle = null) {
    CompositionLocalProvider(LocalOnBar provides false) { Column(Modifier.fillMaxWidth().striped()) {
        Box(Modifier.fillMaxWidth().blueBar().padding(horizontal = 6.dp)) { BarButton(close) { Text("Close") } }
        Column(Modifier.padding(top = 14.dp).navigationBarsPadding(), content = content)
    } }
}

/** A whole page over the app. An AI's question is a call: someone is waiting. */
@Composable
internal fun AquaCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Dialog(c.close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge()
    val call = c.pulse && c.pad
    Column(Modifier.fillMaxSize().pastEdge(if (call) hex(0x171B20) else Triage.palette.bg).striped().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        AquaBar(if (call) "Permission" else c.title, left = { if (c.back != null) BarButton(c.back, back = true) { Text("Back") } else BarButton(c.close) { Text(c.leave) } }, right = c.actions?.let { a -> { a() } })
        if (c.pulse) AquaStrip(rememberHeart(), Modifier, null)
        val under = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
        CompositionLocalProvider(LocalCall provides call) {
            Column((if (call) Modifier.drawBehind {
                // the dock its two answers stand on
                val h = (57 + 18 + 20).dp.toPx() + under.toPx(); val top = size.height - h
                drawRect(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.4f)), startY = top - 8.dp.toPx(), endY = top), Offset(0f, top - 8.dp.toPx()), Size(size.width, 8.dp.toPx()))
                drawRect(Brush.verticalGradient(*Aq.dock, startY = top, endY = size.height), Offset(0f, top), Size(size.width, h)); drawRect(hex(0xA9B0B8), Offset(0f, top), Size(size.width, 1.dp.toPx()))
            } else Modifier).weight(1f).widthIn(max = if (call) 2000.dp else 640.dp).fillMaxWidth().padding(horizontal = if (c.pad) 14.dp else 0.dp).padding(top = if (c.pad) 12.dp else 0.dp, bottom = if (call) under + 20.dp else if (c.pad) under + 12.dp else 0.dp), content = content)
        }
    }
}

// MARK: Readings

@Composable
internal fun AquaLevel(l: LevelSpec, modifier: Modifier) {
    val art = when (l.id) { "storage", "disk" -> "storage"; "memory" -> "memory"; "battery" -> "battery"; "processor" -> "processor"; else -> "sensors" }
    val fill = if (l.stress >= 0.6) Aq.fillAmber else if (l.id == "storage" || l.id == "processor") Aq.fillBlue else Aq.fillGreen
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(modifier.fillMaxWidth().let { m -> l.open?.let { m.clickable(touch, null, onClickLabel = "Open ${l.title}", role = Role.Button, onClick = it) } ?: m }.background(if (down) hex(0x3568C4).copy(alpha = 0.18f) else Color.Transparent).semantics(mergeDescendants = true) {}.heightIn(min = 53.dp).padding(horizontal = 10.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Art("aqua", "icons/$art.png", Modifier.size(36.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) { Text(l.title, Modifier.padding(end = 10.dp), style = MaterialTheme.typography.titleMedium, color = Color.Black); Text(l.value, style = MaterialTheme.typography.bodyLarge, color = Aq.value) }
            GelBar(l.fraction, fill)
            l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (l.stress >= 0.6) Triage.palette.heat else Aq.detail) }
        }
        if (l.open != null) Chev()
    }
}

/** 14 tall. When we can't know how long, blue stripes walk along it. */
@Composable
internal fun AquaProgress(fraction: Float?, modifier: Modifier) {
    if (fraction != null) { GelBar(fraction.toDouble(), Aq.fillBlue, modifier.progressSemantics(fraction.coerceIn(0f, 1f)), 14.dp); return }
    val step = rememberInfiniteTransition(label = "wait").animateFloat(0f, 1f, infiniteRepeatable(tween(700, easing = LinearEasing)), label = "walk")
    Box(modifier.progressSemantics().fillMaxWidth().height(14.dp).border(1.dp, hex(0x7E8FA6)).clipToBounds().drawBehind {
        drawRect(hex(0xD8EAFC)); val s = 20.dp.toPx(); var x = -2 * s + step.value * s
        while (x < size.width + s) { drawPath(Path().apply { moveTo(x + s * 0.45f, 0f); lineTo(x + s * 0.95f, 0f); lineTo(x + s * 0.5f, size.height); lineTo(x, size.height); close() }, hex(0x5C9FE8)); x += s }
        drawRect(Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.55f), Color.White.copy(alpha = 0.05f), Color.White.copy(alpha = 0.3f))))
    })
}

/** Twelve spokes, one darker than the next. */
@Composable
internal fun AquaSpinner(modifier: Modifier) {
    val step = rememberInfiniteTransition(label = "wait").animateFloat(0f, 12f, infiniteRepeatable(tween(1000, easing = LinearEasing)), label = "spoke")
    val ink = if (LocalOnNight.current || LocalOnBar.current) Color.White else hex(0x4A525C)
    Canvas(modifier.progressSemantics().size(20.dp)) {
        val now = step.value.toInt(); val r = size.minDimension / 2
        for (i in 0 until 12) rotate(i * 30f) { drawLine(ink.copy(alpha = 0.2f + 0.8f * (((i - now) % 12 + 12) % 12) / 11f), Offset(size.width / 2, size.height / 2 - r * 0.92f), Offset(size.width / 2, size.height / 2 - r * 0.5f), r * 0.17f, StrokeCap.Round) }
    }
}

@Composable
internal fun AquaFacts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) = Column(modifier.fillMaxWidth().table()) {
    rows.forEachIndexed { i, (icon, text) ->
        if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(Aq.rule))
        Row(Modifier.heightIn(min = 44.dp).padding(horizontal = 10.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Tile(icon.vector, when (icon.name) { "send" -> "browsers"; "history" -> "history"; "trash" -> "emptytrash"; else -> icon.name }, 29.dp)
            Text(text, style = MaterialTheme.typography.bodyLarge, color = Color.Black)
        }
    }
}

@Composable
internal fun AquaNeed(n: NeedSpec, modifier: Modifier) = Column(modifier.fillMaxWidth().table().padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(n.icon.vector, null, Modifier.size(44.dp), tint = Triage.palette.accent, name = n.icon.name)
        Column(Modifier.weight(1f)) {
            Text(n.title, style = MaterialTheme.typography.titleMedium, color = Color.Black)
            if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = Aq.detail)
        }
    }
    n.act?.let { a -> AquaButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.fillMaxWidth()) { Text(a) } }
}

@Composable
internal fun AquaEmpty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 14.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
    Text(title, style = if (line == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.titleMedium, color = if (line == null) Aq.detail else Color.Black, textAlign = TextAlign.Center)
    line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = Aq.detail, textAlign = TextAlign.Center) }
}

/** A black bar with what just happened, and Undo. */
@Composable
internal fun AquaNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) = Row(modifier.background(Color(0xE6101215), RoundedCornerShape(9.dp)).border(1.dp, Color.White.copy(alpha = 0.25f), RoundedCornerShape(9.dp)).heightIn(min = 48.dp).padding(start = 14.dp, end = if (act == null) 14.dp else 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    Text(text, Modifier.weight(1f, fill = false).padding(vertical = 11.dp), style = MaterialTheme.typography.bodyMedium, color = Color.White)
    if (act != null) BarButton(run) { Text(act) }
}
