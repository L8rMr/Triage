package com.alenlvovich.triage.ui.skins.rpg

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer

/** True inside a window: a page there has nothing of its own behind it. */
internal val LocalClear = staticCompositionLocalOf { false }

/** Pages that stack windows of their own; any other page gets one window around it. */
private val Stacked = setOf("home", "heart", "tools", "space")

/** The computer, Alerts, and Help in the window at the top with the pulse, the page, and the five in the window at the bottom. On a wide screen they're a menu down the left. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RpgShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().background(Sp.ink)) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty(); val broad = maxWidth >= 840.dp && maxHeight >= 480.dp
        val more = remember { mutableStateOf<ScrollableState?>(null) }
        CompositionLocalProvider(LocalClear provides true, LocalMore provides more) {
            Row(Modifier.fillMaxSize().statusBarsPadding().imePadding().let { if (side) it.navigationBarsPadding().padding(bottom = 3.dp) else it }) {
                if (side) Side(s, broad)
                Column(Modifier.weight(1f).fillMaxHeight()) {
                    Top(s, side && broad)
                    Box(Modifier.zIndex(1f).weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }, contentAlignment = Alignment.TopCenter) {
                        if (s.route in Stacked) page()
                        else Box(Modifier.fillMaxSize().padding(horizontal = 3.dp).window()) { Box(Modifier.fillMaxSize().padding(horizontal = a(3), vertical = a(6)).clipToBounds()) { page() } }
                        // over the frame below: the page's own, or the tabs' when the page is a stack of windows
                        if (more.value != null) Art16("more-down", Modifier.align(Alignment.BottomCenter).offset(y = if (s.route !in Stacked) a(2) else if (side) 0.dp else a(8)))
                        s.status?.let { t -> RpgNote(t, null, Modifier.padding(top = 8.dp)) {} }
                    }
                    s.banner?.let { b ->
                        Row(Modifier.padding(horizontal = 3.dp).fillMaxWidth().drawBehind { drawRect(Sp.ink); box(Sp.brass, ap.toFloat(), ap.toFloat()) }.padding(start = 16.dp, end = 4.dp, top = 2.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(b.text, Modifier.weight(1f), style = small(), color = Sp.ivory)
                            TextButton(b.run) { Text(b.act) }
                        }
                    }
                    if (!side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Tabs(s)
                }
            }
        }
    }
}

/** [named]: the menu at the side already says which computer, so this says which page. */
@Composable
private fun Top(s: ShellState, named: Boolean) = Column(Modifier.padding(horizontal = 3.dp).fillMaxWidth().window().padding(start = 18.dp, end = 12.dp, top = if (s.back == null) 11.dp else 16.dp, bottom = if (!s.pulseInPage) 17.dp else if (s.back == null) 11.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(if (s.back == null) 2.dp else 6.dp)) {
    val c = s.computer
    Row(Modifier.fillMaxWidth().heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically) {
        if (s.back != null) { BackPlate(s.back); Spacer(Modifier.width(10.dp)) }
        if (s.back == null && c != null && !named) Box(Modifier.weight(1f)) { Who(c, Modifier) }
        else Column(Modifier.weight(1f)) {
            Name(s.title, Modifier.semantics(mergeDescendants = true) { heading() }, most = 1.3f)
            if (!named || s.about != c?.name) s.about?.let { Text(it, style = small(1.3f), color = Sp.blue, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
        CompositionLocalProvider(LocalPlates provides true) { Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) { s.actions?.invoke(this) } }
        if (c != null && s.here != null) AlertsButton(s, badge = { Badge(it) }) { Pix("alerts") }
        if (c != null || s.help != null) HelpButton(s) { Pix("help") }
    }
    if (!s.pulseInPage) PulseLine(s.heart, s.openHeart, Modifier.padding(end = 8.dp))
}

@Composable
private fun Badge(n: Int) = Box(Modifier.drawBehind { val u = ap.toFloat(); drawRect(Sp.ink); drawRect(Look.Red.top, Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u)); drawRect(Look.Red.light, Offset(u, u), Size(size.width - 2 * u, u)); drawRect(Look.Red.light, Offset(u, u), Size(u, size.height - 2 * u)) }.padding(horizontal = 6.dp, vertical = 1.dp)) {
    Text(if (n > 9) "9+" else "$n", Modifier.clearAndSetSemantics {}, style = small(1f, 1.5f), color = Sp.ivory, maxLines = 1)
}

@Composable
private fun Who(c: ComputerFace, modifier: Modifier) = Row(modifier.then(c.swipe).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 46.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
    Pix("computer", dim = !c.up)
    Name(c.name, Modifier.weight(1f, fill = false).clearAndSetSemantics {}, if (c.up) Sp.ivory else Sp.mist, most = 1.3f)
    Arrow("down")
    Dots(c)
}

/** Which of the connected computers is on screen. */
@Composable
private fun Dots(c: ComputerFace) { if (c.count > 1) for (i in 0 until c.count) Box(Modifier.size(a(3)).background(if (i == c.at) Sp.gold else Sp.line)) }

/** The pulse in its well, the number, and its word. */
@Composable
internal fun PulseLine(h: HeartNow, open: (() -> Unit)?, modifier: Modifier = Modifier) = Row(modifier.fillMaxWidth().let { if (open == null) it else it.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open Heart", role = Role.Button, onClick = open) }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    Box(Modifier.weight(1f).height(a(18)).well().padding(a(1))) { PulseButton(h, Modifier.fillMaxSize().ownLayer(), open = open) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        h.number?.let { Text("$it", style = main(1.2f), color = Sp.ivory, maxLines = 1); if (h.word.length < 8) Text("bpm", style = small(1.2f), color = Sp.blue, maxLines = 1) }
        Text(h.word, style = small(1.2f), color = tone(h), maxLines = 1, softWrap = false)
    }
}
internal fun tone(h: HeartNow) = h.number.let { if (it == null) Sp.blue else if (it < 100) Sp.teal else if (it < 140) Sp.gold else Sp.rose }

private val Pane.wide get() = when (this) { Pane.Home -> 58f; Pane.Files, Pane.Tools -> 60f; Pane.Remote -> 72f; else -> 78f }

@Composable
private fun Tabs(s: ShellState) = Row(Modifier.navigationBarsPadding().padding(horizontal = 3.dp).fillMaxWidth().window().padding(horizontal = a(6), vertical = a(6)).selectableGroup()) {
    for (t in s.tabs) {
        val on = s.under == t
        Column(Modifier.weight(t.wide).height(58.dp).let { if (on) it.drawBehind { band() } else it }.selectable(on, remember { MutableInteractionSource() }, Banded, role = Role.Tab) { s.go(t) }, Arrangement.Center, Alignment.CenterHorizontally) {
            Pix(t.route); Text(t.title, style = small(1f), color = if (on) Sp.gold else Sp.ivory, maxLines = 1, softWrap = false)
        }
    }
}

/** The menu window. [broad]: the leader of the party stands over it, and names are in the wide letters. */
@Composable
private fun Side(s: ShellState, broad: Boolean) = Column(Modifier.width(if (broad) 304.dp else 116.dp).fillMaxHeight().padding(start = 3.dp)) {
    val c = s.computer
    if (broad && c != null) Row(Modifier.fillMaxWidth().window().then(c.swipe).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.padding(horizontal = 22.dp, vertical = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Portrait("cast-leader")
        Column(Modifier.weight(1f).clearAndSetSemantics {}) {
            Text(c.name, style = small(1.5f), color = Sp.gold, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(s.heart.number?.let { "$it bpm, ${s.heart.word}" } ?: s.heart.word, style = small(1.3f), color = Sp.blue, maxLines = 2)
            Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) { Dots(c) }
        }
        Arrow("down")
    }
    Column(Modifier.fillMaxWidth().weight(1f).window().padding(horizontal = a(6), vertical = a(7)).verticalScroll(rememberScrollState()).selectableGroup()) {
        for (t in s.tabs) {
            val on = s.under == t; val ink = if (on) Sp.gold else Sp.ivory
            val line = Modifier.fillMaxWidth().let { if (on) it.drawBehind { band() } else it }.selectable(on, remember { MutableInteractionSource() }, Banded, role = Role.Tab) { s.go(t) }
            if (broad) Row(line.heightIn(min = 52.dp).padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) { Pix(t.route); Name(t.title, color = ink, most = 1.3f) }
            else Column(line.heightIn(min = 60.dp), Arrangement.Center, Alignment.CenterHorizontally) { Pix(t.route); Text(t.title, style = small(1f), color = ink, maxLines = 1, softWrap = false) }
        }
    }
}
