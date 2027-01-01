package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.rememberScrollState
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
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
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.selectable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CoverSpec
import com.alenlvovich.triage.ui.skin.DialogSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.Triage

private val TitleTall = 34.dp
private val SectionTall = 64.dp

/** The era's handheld: a title bar with the pulse in it, the computer and Alerts, the page, and five buttons for the thumb. Wider than 600: the desktop's tree instead. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W95Shell(s: ShellState, page: @Composable () -> Unit) {
    SideEffect { Desk.page = s.title.ifEmpty { "Triage" } }
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(Face)) {
        val tree = maxWidth >= 600.dp && s.tabs.isNotEmpty(); val broad = maxWidth >= 840.dp; val low = maxHeight < 480.dp
        Column(Modifier.fillMaxSize().statusBarsPadding().imePadding()) {
            TitleBar(if (s.here != null) "${s.title.ifEmpty { "Home" }} - Triage" else s.title, off = Desk.over > 0, heart = s.heart.takeIf { !s.pulseInPage && Desk.over == 0 }, open = s.openHeart) {
                if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, Modifier.size(LocalDensity.current.dots(16))) }
            }
            CommandBar(s, tree)
            Row(Modifier.weight(1f).fillMaxWidth()) {
                if (tree) Tree(s, broad, low)
                Box(Modifier.weight(1f).fillMaxHeight().clipToBounds().let { if (tree) it.navigationBarsPadding() else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    page()
                    s.status?.let { Tip(it, Modifier.align(Alignment.TopCenter).padding(top = 6.dp)) }
                }
            }
            s.banner?.let { b ->
                Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 4.dp).let { if (tree) it.navigationBarsPadding() else it }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Panel(b.text, Modifier.weight(1f).heightIn(min = 44.dp), ep = 13)
                    Raised(b.run, Modifier.heightIn(min = 44.dp)) { Text(b.act, Modifier.padding(horizontal = 10.dp), style = type(13), color = Color.Black) }
                }
            }
            if (!tree && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Sections(s)
        }
    }
}

/** Navy, with the program's picture and name; gray while a question is open over it. */
@Composable
private fun TitleBar(title: String, off: Boolean, heart: HeartNow?, open: (() -> Unit)?, picture: Boolean = true, buttons: @Composable RowScope.() -> Unit) {
    val ink = if (off) Color.Black else Triage.palette.onAccent
    Row(Modifier.fillMaxWidth().height(TitleTall).background(if (off) Shadow else Triage.palette.accent).padding(start = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        if (picture) { Pix("appmark", 16); Spacer(Modifier.width(6.dp)) }
        // a long name takes the smaller letters before it would be cut
        BoxWithConstraints(Modifier.weight(1f)) {
            val m = rememberTextMeasurer(); val room = constraints.maxWidth; val big = type(16, true, 1.3f); val middle = type(16, true, 1f); val small = type(13, true, 1f); val short = title.removeSuffix(" - Triage")
            val (words, look) = remember(title, room, big) { listOf(title to big, short to big, short to middle).firstOrNull { (t, s) -> m.measure(t, s, softWrap = false, maxLines = 1).size.width <= room } ?: (short to small) }
            Text(words, Modifier.semantics { heading() }, style = look, color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(6.dp))
        if (heart != null) Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxHeight().let { m -> if (open == null) m else m.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open) }.semantics(mergeDescendants = true) {}) {
            Box(Modifier.size(76.dp, 24.dp).graphicsLayer { clip = true }.background(Color.Black)) { PulseButton(heart, Modifier.fillMaxSize(), PulsePlace.Small, null) }
            Text(heart.number?.let { "$it bpm, ${heart.word}" } ?: heart.word, Modifier.padding(horizontal = 6.dp).clearAndSetSemantics {}, style = type(13, most = 1f), color = ink, maxLines = 1)
        }
        CompositionLocalProvider(LocalBar provides Bar.Title) { buttons() }
    }
}

/** On a tab: which computer, and Alerts. On a page from one: the way back, whose page it is, and its own buttons. */
@Composable
private fun CommandBar(s: ShellState, tree: Boolean) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 4.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        val c = s.computer
        if (s.back != null) {
            Raised(s.back, Modifier.height(44.dp)) { Row(Modifier.padding(start = 6.dp, end = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) { Pix("back", 16); Text("Back", style = type(16, most = 1.3f), color = Color.Black) } }
            s.about?.let { Panel(it, Modifier.weight(1f).height(44.dp)) } ?: Spacer(Modifier.weight(1f))
        } else if (c != null) Row(Modifier.weight(1f).height(44.dp).bevel(Bevel.Field, Color.White).padding(2.dp).then(c.swipe).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }, verticalAlignment = Alignment.CenterVertically) {
            Spacer(Modifier.width(8.dp)); Pix("computer", 16, gray = !c.up); Spacer(Modifier.width(8.dp))
            Text(c.name, Modifier.weight(1f).clearAndSetSemantics {}, style = type(16, most = 1.3f), color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Box(Modifier.size(36.dp, 40.dp).bevel(Bevel.Button), contentAlignment = Alignment.Center) { Glyph(Pic.down) }
        } else Spacer(Modifier.weight(1f))
        CompositionLocalProvider(LocalBar provides Bar.Tools, LocalContentColor provides Color.Black) { s.actions?.invoke(this) }
        if (c != null && s.here != null) Raised(s.openAlerts, Modifier.height(44.dp).semantics { contentDescription = if (s.alerts > 0) "Alerts, ${s.alerts} waiting" else "Alerts" }) {
            Row(Modifier.padding(horizontal = 10.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { Pix("alerts", 16); Text(if (s.alerts > 0) "Alerts (${s.alerts})" else "Alerts", style = type(16, most = 1.15f), color = Color.Black, maxLines = 1) }
        }
    }
    Etch()
}

/** A line cut into the gray. */
@Composable
internal fun Etch(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(LocalDensity.current.dots(2)).drawBehind { drawRect(Shadow, Offset.Zero, Size(size.width, size.height / 2)); drawRect(Color.White, Offset(0f, size.height / 2), Size(size.width, size.height / 2)) })

@Composable
private fun Sections(s: ShellState) = Column(Modifier.fillMaxWidth().drawBehind { val u = dot.toFloat(); drawRect(Lit, Offset.Zero, Size(size.width, u)); drawRect(Color.White, Offset(0f, u), Size(size.width, u)) }.navigationBarsPadding()) {
    Row(Modifier.fillMaxWidth().height(SectionTall).padding(start = 4.dp, end = 4.dp, top = 5.dp, bottom = 3.dp).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for (t in s.tabs) {
            val on = s.under == t
            Raised({ s.go(t) }, Modifier.weight(1f).fillMaxHeight(), on = on, role = Role.Tab, picked = on) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) { Pix(t.route, 32); Text(t.title, style = type(13, on, 1f), color = Color.Black, maxLines = 1, softWrap = false) }
            }
        }
    }
}

/** The desktop's tree: the computer, and everything under it on dotted lines. [low]: a phone on its side has no room for the computer and Alerts, which the bar above it has too. */
@Composable
private fun Tree(s: ShellState, broad: Boolean, low: Boolean) = Column(Modifier.width(if (broad) 224.dp else 168.dp).fillMaxHeight().padding(start = 4.dp, top = 4.dp, bottom = 4.dp).navigationBarsPadding()) {
    Panel("All of Triage", Modifier.fillMaxWidth())
    Spacer(Modifier.height(2.dp))
    Column(Modifier.weight(1f).fillMaxWidth().well().verticalScroll(rememberScrollState()).padding(horizontal = 6.dp, vertical = 6.dp).selectableGroup()) {
        if (!low) s.computer?.let { c -> Leaf("computer", c.name, null, false, c.open) }
        for (t in s.tabs) Leaf(t.route, t.title, low && t == s.tabs.last(), s.under == t) { s.go(t) }
        if (!low) Leaf("alerts", if (s.alerts > 0) "Alerts (${s.alerts})" else "Alerts", true, s.route == "alerts", s.openAlerts)
    }
}

/** [last]: null for the trunk itself. */
@Composable
private fun Leaf(icon: String, title: String, last: Boolean?, on: Boolean, open: () -> Unit) =
    Row(Modifier.fillMaxWidth().heightIn(min = 40.dp).selectable(on, role = Role.Tab, onClick = open).drawBehind {
        if (last == null) return@drawBehind
        val u = dot; val x = (8.dp.toPx() / u).toInt() * u; val mid = (size.height / 2 / u).toInt() * u; val end = if (last) mid else size.height.toInt(); val far = (26.dp.toPx() / u).toInt() * u
        var y = 0; while (y < end) { drawRect(Shadow, Offset(x.toFloat(), y.toFloat()), Size(u.toFloat(), u.toFloat())); y += 2 * u }
        var h = x; while (h < far) { drawRect(Shadow, Offset(h.toFloat(), mid.toFloat()), Size(u.toFloat(), u.toFloat())); h += 2 * u }
    }.padding(start = if (last == null) 0.dp else 28.dp), verticalAlignment = Alignment.CenterVertically) {
        Pix(icon, 16); Spacer(Modifier.width(4.dp))
        Text(title, Modifier.let { m -> if (on) m.drawBehind { drawRect(Navy); dotted(Color(0xFFFFFF7F), 0) } else m }.padding(horizontal = 4.dp, vertical = 2.dp), style = type(16, most = 1.3f), color = if (on) Color.White else Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }

/** The yellow note of the era. */
@Composable
internal fun Tip(text: String, modifier: Modifier = Modifier) = Text(text, modifier.drawBehind { drawRect(Color(0xFFFFFFE1)); frame(Color.Black, Offset.Zero, size, dot.toFloat()) }.padding(horizontal = 10.dp, vertical = 6.dp), style = type(13), color = Color.Black)

/** The pulse in its black well (a layer of its own: only it is drawn again with each frame), with its number and word in two panels. [side]: the panels beside it, not under it. */
@Composable
internal fun Scope(h: HeartNow, tall: androidx.compose.ui.unit.Dp, place: PulsePlace, modifier: Modifier = Modifier, side: Boolean = false, open: (() -> Unit)?) {
    val inner = LocalDensity.current.dots(2)
    val well = @Composable { m: Modifier -> Box(m.height(tall).graphicsLayer { clip = true }.scope(if (place == PulsePlace.Monitor) 16 else if (tall < 40.dp) 0 else 12).padding(inner)) { PulseButton(h, Modifier.fillMaxSize(), place, open) } }
    val words = @Composable { m: Modifier, wide: Boolean ->
        Row(m.let { x -> if (open == null) x else x.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open) }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Panel(h.number?.let { "$it bpm" } ?: "-- bpm", if (wide) Modifier.widthIn(min = 96.dp) else Modifier, bold = true); Panel(h.word, if (wide) Modifier.weight(1f) else Modifier, bold = true)
        }
    }
    if (side) Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) { well(Modifier.weight(1f)); words(Modifier, false) }
    else Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(3.dp)) { well(Modifier.fillMaxWidth()); words(Modifier.fillMaxWidth(), true) }
}

/** The bar at the right, once a page is longer than its window. It shows the place; the page itself is what you drag. */
@Composable
internal fun W95Scrolled(at: ScrollableState, modifier: Modifier, content: @Composable () -> Unit) {
    val long = rememberLong(at)
    Row(modifier) {
        Box(Modifier.weight(1f)) { content() }
        if (long) Column(Modifier.width(16.dp).fillMaxHeight().clearAndSetSemantics {}) {
            Box(Modifier.size(16.dp).bevel(Bevel.Window), contentAlignment = Alignment.Center) { Glyph(Pic.up, n = 1) }
            Box(Modifier.weight(1f).fillMaxWidth().drawBehind {
                drawRect(dither(dot)); val (from, part) = at.place() ?: return@drawBehind
                val u = dot; val h = maxOf(16.dp.toPx(), size.height * part); val y = ((size.height - h) * (if (part >= 1f) 0f else from / (1 - part)) / u).toInt() * u
                bevel(Bevel.Window, Face, Offset(0f, y.toFloat()), Size(size.width, (h / u).toInt() * u.toFloat()))
            })
            Box(Modifier.size(16.dp).bevel(Bevel.Window), contentAlignment = Alignment.Center) { Glyph(Pic.down, n = 1) }
        }
    }
}

// MARK: Windows over the page

@Composable
private fun CloseButton(word: String, close: () -> Unit) = Box(Modifier.size(44.dp, TitleTall).clickable(onClickLabel = word, role = Role.Button, onClick = close).semantics { contentDescription = word }, contentAlignment = Alignment.Center) {
    Box(Modifier.size(30.dp, 26.dp).bevel(Bevel.Button), contentAlignment = Alignment.Center) { Glyph(Pic.cross, n = 1) }
}

@Composable
private fun Inside(content: @Composable () -> Unit) = CompositionLocalProvider(LocalContentColor provides Color.Black, LocalGround provides Ground.Face, LocalBar provides Bar.None) { ProvideTextStyle(type(16), content) }

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W95Dialog(d: DialogSpec) = Over(d.close) {
    val grave = remember { Grave() }
    Column(Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding().imePadding().padding(horizontal = 14.dp, vertical = 12.dp).widthIn(max = 400.dp).fillMaxWidth().solid().bevel(Bevel.Window).padding(4.dp)) {
        TitleBar(Desk.page, off = false, heart = null, open = null, picture = false) { CloseButton("Close", d.close) }
        Inside { CompositionLocalProvider(LocalGrave provides grave) {
            Row(Modifier.weight(1f, fill = false).padding(start = 12.dp, end = 12.dp, top = 16.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Pix(if (grave.on) "warning" else "info", 32)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    d.title?.let { t -> ProvideTextStyle(type(16, true)) { Box(Modifier.semantics { heading() }) { t() } } }
                    d.text?.invoke()
                }
            }
            FlowRow(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 18.dp, bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp), maxItemsInEachRow = 2) {
                d.no?.let { n -> Box(Modifier.weight(1f).widthIn(min = 110.dp), propagateMinConstraints = true) { n() } }
                Box(Modifier.weight(1f).widthIn(min = 110.dp), propagateMinConstraints = true) { d.yes() }
            }
        } }
    }
}

@Composable
internal fun W95Sheet(close: () -> Unit, content: @Composable ColumnScope.() -> Unit) = Over(close) {
    val caption = remember { mutableStateOf<String?>(null) }
    Column(Modifier.align(Alignment.Center).statusBarsPadding().navigationBarsPadding().imePadding().padding(horizontal = 6.dp, vertical = 12.dp).widthIn(max = 480.dp).fillMaxWidth().solid().bevel(Bevel.Window).padding(4.dp)) {
        TitleBar(caption.value ?: Desk.page, off = false, heart = null, open = null, picture = false) { CloseButton("Close", close) }
        Inside { CompositionLocalProvider(LocalCaption provides caption) { Column(Modifier.weight(1f, fill = false).fillMaxWidth().consumeWindowInsets(WindowInsets.systemBars).padding(top = 12.dp), content = content) } }
    }
}

/** A question from an AI, or a place to pick: its window sits between the bars, which stay in sight. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W95Cover(c: CoverSpec, content: @Composable ColumnScope.() -> Unit) = Over(c.close) {
    val typing = WindowInsets.isImeVisible
    BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().imePadding().let { if (typing) it else it.navigationBarsPadding() }) {
        val wide = maxWidth >= 600.dp
        Column(Modifier.align(if (wide) Alignment.Center else Alignment.TopCenter).padding(start = 5.dp, end = 5.dp, top = if (typing) 4.dp else TitleTall + 60.dp, bottom = if (wide || typing) 8.dp else SectionTall + 6.dp).widthIn(max = 560.dp).fillMaxSize().solid().bevel(Bevel.Window).padding(4.dp)) {
            TitleBar(c.title, off = false, heart = if (c.pulse) rememberHeart() else null, open = null, picture = false) { CloseButton(c.leave, c.close) }
            Inside { CompositionLocalProvider(LocalCaption provides null) {
                if (c.back != null || c.actions != null) Row(Modifier.fillMaxWidth().padding(6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (c.back != null) W95Button(ButtonSpec(ButtonKind.Other, true, false, Place.Page, c.back), Modifier) { Text("Back") }
                    Spacer(Modifier.weight(1f)); c.actions?.invoke()
                }
                Column((if (c.pad) Modifier.padding(start = 10.dp, end = 10.dp, top = 12.dp) else Modifier.padding(horizontal = 6.dp).well()).weight(1f).fillMaxWidth(), content = content)
                W95Button(ButtonSpec(ButtonKind.Other, true, true, Place.Page, c.close), Modifier.padding(horizontal = if (c.pad) 10.dp else 6.dp).padding(top = 8.dp, bottom = 9.dp).fillMaxWidth()) { Text(c.leave) }
            } }
        }
    }
}
