package com.alenlvovich.triage.ui.skins.xp

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogWindowProvider
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skins.win95.Grave
import com.alenlvovich.triage.ui.skins.win95.LocalCaption
import com.alenlvovich.triage.ui.skins.win95.LocalGrave
import com.alenlvovich.triage.ui.skins.win95.Over
import com.alenlvovich.triage.ui.skins.win95.solid

private val TopTall = 48.dp
private val PlacesTall = 53.dp

/** The title bar, the page's own toolbar when it has one, the page, and five places for the thumb. Wider than 600: the task pane instead. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun XpShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().background(Color.White)) {
        val pane = maxWidth >= 600.dp && s.tabs.isNotEmpty(); val broad = maxWidth >= 840.dp
        Column(Modifier.fillMaxSize().imePadding()) {
            TitleBar(s)
            s.actions?.let { a ->
                Row(Modifier.fillMaxWidth().drawBehind { drawRect(X.tools) }.hairBelow(hx(0xC5C1AC)).heightIn(min = 44.dp).padding(horizontal = 6.dp), Arrangement.End, Alignment.CenterVertically) { CompositionLocalProvider(LocalContentColor provides Color.Black) { a() } }
            }
            Row(Modifier.weight(1f).fillMaxWidth()) {
                if (pane) TaskPane(s, broad)
                Box(Modifier.weight(1f).fillMaxHeight().clipToBounds().let { if (pane) it.navigationBarsPadding() else if (s.tabs.isEmpty()) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    page()
                    s.status?.let { XpNote(it, null, Modifier.align(Alignment.TopCenter).padding(horizontal = 12.dp, vertical = 6.dp)) {} }
                }
            }
            s.banner?.let { b ->
                Row(Modifier.fillMaxWidth().drawBehind { drawRect(X.note); drawRect(hx(0x8C8A5E), size = Size(size.width, 1.dp.toPx())) }.let { if (pane) it.navigationBarsPadding() else it }.padding(start = 12.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Pix("info", 20.dp); Text(b.text, Modifier.weight(1f).padding(vertical = 6.dp), style = MaterialTheme.typography.bodySmall, color = Color.Black)
                    XpButton(ButtonSpec(ButtonKind.Text, true, false, Place.Page, b.run), Modifier) { Text(b.act) }
                }
            }
            if (!pane && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Places(s)
        }
    }
}

/** Words that must fit side by side grow with the phone's text size only a little. */
@Composable
private fun Held(most: Float = 1.12f, content: @Composable () -> Unit) { val d = LocalDensity.current; CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, most)), content = content) }

/** The page's name with the computer under it, the little monitor, the bell, and Help. */
@Composable
private fun TitleBar(s: ShellState) = Held {
    Row(Modifier.fillMaxWidth().drawWithCache {
        val u = 1.dp.toPx(); val top = size.height - TopTall.toPx()
        val sky = Brush.verticalGradient(*X.clock, startY = 0f, endY = maxOf(top, 1f)); val bar = Brush.verticalGradient(*X.bar, startY = top, endY = size.height)
        onDrawBehind { drawRect(sky, size = Size(size.width, maxOf(top, 0f))); drawRect(bar, Offset(0f, top), Size(size.width, size.height - top)); drawRect(hx(0x072F8C), Offset(0f, size.height - u), Size(size.width, u)) }
    }.statusBarsPadding().height(TopTall).padding(start = 6.dp, end = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        val c = s.computer; val back = s.back
        if (back != null) Box(Modifier.size(40.dp, 48.dp).clickable(role = Role.Button, onClick = back).semantics { contentDescription = "Back" }, contentAlignment = Alignment.Center) { Pix("back", 32.dp) }
        else { Spacer(Modifier.width(0.dp)); Pix("appmark", 34.dp) }
        val open = if (c != null && back == null) Modifier.then(c.swipe).clickable(role = Role.Button, onClick = c.open).semantics { contentDescription = c.said } else Modifier
        Column(Modifier.weight(1f).fillMaxHeight().then(open), Arrangement.Center) {
            Fitted(s.title.ifEmpty { if (s.here != null) "Home" else "Triage" })
            if (c != null && back == null) Row(Modifier.clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Text("${c.name}, ${if (c.up) "on" else "looking"}", Modifier.weight(1f, fill = false), style = tahoma(13), color = hx(0xEAF2FF), maxLines = 1, overflow = TextOverflow.Ellipsis)
                Canvas(Modifier.size(8.dp, 5.dp)) { drawPath(Path().apply { lineTo(size.width, 0f); lineTo(size.width / 2, size.height); close() }, Color.White) }
                if (c.count > 1) Text("${c.at + 1} of ${c.count}", style = tahoma(12), color = hx(0xEAF2FF), maxLines = 1)
            } else s.about?.let { Text(it, style = tahoma(13), color = hx(0xEAF2FF), maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
        // Heart has the big one; everywhere else the little one is always here
        if (c != null && s.route != "heart") Monitor(s.heart, s.openHeart)
        CompositionLocalProvider(LocalInBar provides true) {
            Row {
                if (s.here != null && c != null) AlertsButton(s, badge = {}) { Bell(s.alerts) }
                if (c != null || s.help != null) HelpButton(s) { Pix("help", 28.dp) }
            }
        }
    }
}

/** As large as there's room for, never cut: "Temperatures and Fans" is long. */
@Composable
private fun Fitted(text: String) = BoxWithConstraints(Modifier.fillMaxWidth()) {
    val m = rememberTextMeasurer(); val room = constraints.maxWidth; val style = titled(17); val d = LocalDensity.current
    val size = remember(text, room, d) { (17 downTo 12).firstOrNull { m.measure(text, style.copy(fontSize = it.sp), softWrap = false, maxLines = 1).size.width <= room } ?: 12 }
    Text(text, Modifier.semantics { heading() }, style = titled(size), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
}

/** The bell, with how many wait. */
@Composable
private fun Bell(n: Int) = Box(Modifier.size(36.dp, 40.dp), contentAlignment = Alignment.Center) {
    Pix("alerts", 28.dp)
    if (n > 0) Box(Modifier.align(Alignment.TopEnd).heightIn(min = 18.dp).widthIn(min = 18.dp).background(hx(0xC32A10), CircleShape).border(1.5.dp, Color.White, CircleShape).padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
        Text(if (n > 9) "9+" else "$n", Modifier.clearAndSetSemantics {}, style = tahoma(12, true), color = Color.White, maxLines = 1)
    }
}

/** The line, the number, and the word, set into the title bar. It opens Heart. */
@Composable
private fun Monitor(h: HeartNow, open: () -> Unit) = Row(Modifier.height(38.dp).clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open).semantics(mergeDescendants = true) {}.background(X.screen).sunk().padding(1.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.size(59.dp, 36.dp).paper(10.dp)) { PulseButton(h, Modifier.fillMaxSize().graphicsLayer { clip = true }, PulsePlace.Small, null) }
    Box(Modifier.size(1.dp, 36.dp).background(X.grid))
    Column(Modifier.widthIn(min = 40.dp).padding(horizontal = 4.dp).clearAndSetSemantics {}, horizontalAlignment = Alignment.End) {
        h.number?.let { Text("$it", style = tahoma(17, true).copy(lineHeight = 18.sp), color = X.ink(h), maxLines = 1) }
        Text(h.word, style = tahoma(12).copy(lineHeight = 14.sp), color = X.ink(h), maxLines = 1, softWrap = false)
    }
}

@Composable
private fun Places(s: ShellState) = Column(Modifier.fillMaxWidth().drawBehind { val u = 1.dp.toPx(); drawRect(X.tray); drawRect(hx(0x8C8A7A), size = Size(size.width, u)); drawRect(Color.White, Offset(0f, u), Size(size.width, u)) }.navigationBarsPadding()) {
    Held {
        Row(Modifier.fillMaxWidth().height(PlacesTall).padding(start = 3.dp, end = 3.dp, top = 3.dp, bottom = 1.dp).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            for (t in s.tabs) {
                val on = s.under == t
                Column(Modifier.weight(1f).fillMaxHeight().drawBehind { if (on) here() }.selectable(on, role = Role.Tab) { s.go(t) }, Arrangement.spacedBy(1.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                    Pix(t.route, 28.dp); Text(t.title, style = tahoma(12, on), color = Color.Black, maxLines = 1, softWrap = false)
                }
            }
        }
    }
}

/** What the desktop had at its left: the places, and the computer. */
@Composable
private fun TaskPane(s: ShellState, broad: Boolean) = Column(Modifier.width(if (broad) 236.dp else 204.dp).fillMaxHeight().drawBehind { drawRect(X.pane) }.verticalScroll(rememberScrollState()).padding(12.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
    PaneGroup("Go To", true) {
        for (t in s.tabs) {
            val on = s.under == t
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).drawBehind { if (on) here() }.selectable(on, role = Role.Tab) { s.go(t) }.padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pix(t.route, 24.dp); Text(t.title, style = tahoma(15, on), color = X.group, maxLines = 1)
            }
        }
    }
    s.computer?.let { c ->
        PaneGroup("Computers", false) {
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) {}.padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pix("computer", 24.dp, gray = !c.up)
                Column { Text(c.name, style = tahoma(15, true), color = X.group); Text(s.heart.number?.let { "$it bpm, ${s.heart.word}" } ?: s.heart.word, style = tahoma(13), color = X.group) }
            }
            Text("Switch or pair…", Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = c.open).heightIn(min = 44.dp).padding(horizontal = 6.dp, vertical = 11.dp), style = tahoma(14), color = X.group)
        }
    }
}

@Composable
private fun PaneGroup(title: String, first: Boolean, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth()) {
    Box(Modifier.fillMaxWidth().heightIn(min = 28.dp).background(if (first) X.first else X.section, RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp)).padding(horizontal = 11.dp, vertical = 5.dp), contentAlignment = Alignment.CenterStart) { Text(title, Modifier.semantics { heading() }, style = tahoma(13, true), color = if (first) Color.White else X.group) }
    Column(Modifier.fillMaxWidth().sheet(fill = if (first) hx(0xEFF3FF) else hx(0xD8E1F8), edge = Color.White).padding(6.dp).selectableGroup(), content = content)
}

// MARK: Windows over the page

/** The phone's clock stays white: the blue bar shows above a window. */
@Composable
private fun WhiteClock() {
    val view = LocalView.current; val w = (view.parent as? DialogWindowProvider)?.window ?: return
    SideEffect { androidx.core.view.WindowCompat.getInsetsController(w, view).isAppearanceLightStatusBars = false }
}

/** A window's red X. */
@Composable
private fun CloseX(word: String, close: () -> Unit) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Box(Modifier.size(44.dp, 40.dp).clickable(touch, null, role = Role.Button, onClick = close).semantics { contentDescription = word }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(28.dp)) {
            val u = 1.dp.toPx(); val r = CornerRadius(4 * u)
            drawRoundRect(X.red, cornerRadius = r); if (down) drawRoundRect(Color.Black.copy(alpha = 0.25f), cornerRadius = r)
            drawRoundRect(Color.White, Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u))
            val a = 9 * u; val b = size.width - a
            drawLine(Color.White, Offset(a, a), Offset(b, b), 2.6f * u, StrokeCap.Round); drawLine(Color.White, Offset(b, a), Offset(a, b), 2.6f * u, StrokeCap.Round)
        }
    }
}

/** A blue frame with its name on top. The page behind stays as it was: nothing dims. */
@Composable
private fun Frame(title: String, leave: String, close: () -> Unit, modifier: Modifier, body: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().solid().drawWithCache {
    val u = 1.dp.toPx(); val bar = 40.dp.toPx(); val r = CornerRadius(8 * u); val shape = Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, size), topLeft = r, topRight = r)) }
    val blue = Brush.verticalGradient(*X.window, startY = 0f, endY = bar)
    onDrawBehind {
        translate(3 * u, 4 * u) { drawPath(shape, Color.Black.copy(alpha = 0.3f)) }
        drawPath(shape, hx(0x0C4FD8)); clipPath(shape) { drawRect(blue, size = Size(size.width, bar)) }
        drawRect(X.face, Offset(4 * u, bar), Size(size.width - 8 * u, (size.height - bar - 4 * u).coerceAtLeast(0f)))
        drawPath(shape, hx(0x0A2AA8), style = Stroke(u))
    }
}) {
    Row(Modifier.fillMaxWidth().height(40.dp).padding(start = 11.dp), verticalAlignment = Alignment.CenterVertically) {
        Held { Text(title, Modifier.weight(1f).semantics { heading() }, style = titled(17, "Fira Sans"), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        CloseX(leave, close)
    }
    CompositionLocalProvider(LocalContentColor provides Color.Black, LocalInBar provides false) { ProvideTextStyle(MaterialTheme.typography.bodyLarge) { Column(Modifier.weight(1f, fill = false).fillMaxWidth().padding(start = 4.dp, end = 4.dp, bottom = 4.dp).clipToBounds(), content = body) } }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun XpDialog(d: DialogSpec) = Over(d.close) {
    WhiteClock()
    val grave = remember { Grave() }
    Frame("Triage", "Close", d.close, Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding().imePadding().padding(14.dp).widthIn(max = 420.dp)) {
        CompositionLocalProvider(LocalGrave provides grave) {
            Row(Modifier.weight(1f, fill = false).padding(start = 14.dp, end = 14.dp, top = 14.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Pix(if (grave.on) "warning" else "help", 32.dp)
                Column(Modifier.weight(1f).padding(top = 6.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    d.title?.let { t -> ProvideTextStyle(MaterialTheme.typography.titleMedium) { Box(Modifier.semantics { heading() }) { t() } } }
                    d.text?.invoke()
                }
            }
            FlowRow(Modifier.fillMaxWidth().padding(14.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 110.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 110.dp), propagateMinConstraints = true) { d.yes() }
            }
        }
    }
}

@Composable
internal fun XpSheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Over(close) {
    WhiteClock()
    val caption = remember { mutableStateOf<String?>(null) }
    Frame(caption.value ?: "Triage", "Close", close, Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding().imePadding().padding(horizontal = 6.dp, vertical = 12.dp).widthIn(max = 480.dp)) {
        CompositionLocalProvider(LocalCaption provides caption) { Column(Modifier.fillMaxWidth().consumeWindowInsets(WindowInsets.systemBars).padding(top = 12.dp), content = content) }
    }
}

/** Picking a file: a window that fills the screen. */
@Composable
internal fun XpCover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close) {
    WhiteClock()
    Frame(c.title, c.leave, c.close, Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding().imePadding().padding(6.dp).widthIn(max = 640.dp).fillMaxHeight()) {
        CompositionLocalProvider(LocalCaption provides null) {
            if (c.back != null || c.actions != null) Row(Modifier.fillMaxWidth().padding(6.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                if (c.back != null) XpButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, c.back), Modifier) { Text("Back") }
                Spacer(Modifier.weight(1f)); c.actions?.invoke()
            }
            Column((if (c.pad) Modifier.padding(12.dp) else Modifier.padding(6.dp).sheet().padding(1.dp)).weight(1f).fillMaxWidth(), content = content)
        }
    }
}

/** An AI's question: a balloon from the bell. The title bar and its pulse stay in sight above it. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun XpBalloon(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close) {
    WhiteClock()
    val typing = WindowInsets.isImeVisible
    BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().imePadding().let { if (typing) it else it.navigationBarsPadding() }) {
        val wide = maxWidth >= 600.dp
        Column(Modifier.align(if (wide) Alignment.TopEnd else Alignment.TopCenter).padding(start = 8.dp, end = 8.dp, top = TopTall + 11.dp, bottom = if (wide || typing) 8.dp else PlacesTall + 8.dp).widthIn(max = 480.dp).fillMaxSize().solid().drawWithCache {
            val u = 1.dp.toPx(); val w = size.width; val h = size.height; val r = 7 * u; val tip = w - 58 * u
            val shape = Path().apply {
                moveTo(r, 0f); lineTo(tip - 17 * u, 0f); lineTo(tip, -15 * u); lineTo(tip, 0f); lineTo(w - r, 0f); quadraticTo(w, 0f, w, r); lineTo(w, h - r); quadraticTo(w, h, w - r, h); lineTo(r, h); quadraticTo(0f, h, 0f, h - r); lineTo(0f, r); quadraticTo(0f, 0f, r, 0f); close()
            }
            onDrawBehind { translate(3 * u, 4 * u) { drawPath(shape, Color.Black.copy(alpha = 0.3f)) }; drawPath(shape, X.note); drawPath(shape, hx(0x3B3A20), style = Stroke(1.5f * u)) }
        }.padding(start = 14.dp, end = 14.dp, top = 10.dp, bottom = 14.dp)) {
            CompositionLocalProvider(LocalContentColor provides Color.Black, LocalCaption provides null, LocalAnswers provides true) {
                Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Pix("ai", 28.dp)
                    Column(Modifier.weight(1f)) { Text("Waiting for your answer", style = MaterialTheme.typography.titleMedium, color = Color.Black); Text("on ${c.title}", style = MaterialTheme.typography.bodySmall, color = hx(0x3B3A20)) }
                    XpButton(ButtonSpec(ButtonKind.Text, true, false, Place.Page, c.close), Modifier) { Text(c.leave) }
                }
                ProvideTextStyle(MaterialTheme.typography.bodyLarge) { Column(Modifier.weight(1f).fillMaxWidth(), content = content) }
            }
        }
    }
}
