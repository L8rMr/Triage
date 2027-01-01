package com.alenlvovich.triage.ui.skins.mac1bit

import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState

/** The top strip, the heart strip, the page, and five index tabs at the foot. On a wide screen the tabs stand at the left. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun MacShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(Paper)) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty()
        val room = constraints.maxWidth
        Row(Modifier.fillMaxSize()) {
            if (side) PlainDots { SideTabs(s) }
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                TopStrip(s)
                if (!s.pulseInPage) MacStrip(s.heart, Modifier, s.openHeart, top = s.back == null)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    page()
                    s.status?.let { Row(Modifier.align(Alignment.TopCenter).padding(top = 4.d).raised().padding(horizontal = 9.d, vertical = 5.d)) { Text(it, style = MaterialTheme.typography.titleMedium, color = Ink) } }
                }
                s.banner?.let { b ->
                    Row(Modifier.fillMaxWidth().ruled(bottom = side).padding(horizontal = 10.d, vertical = 3.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.d)) {
                        Text(b.text, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Ink)
                        MacButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, b.run), Modifier) { Text(b.act) }
                    }
                }
                if (!side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) PlainDots { Tabs(s, room / LocalDot.current.px) }
            }
        }
    }
}

@Composable
private fun TopStrip(s: ShellState) {
    val right: @Composable RowScope.() -> Unit = {
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s, badge = { Count(it) }) { Icon(Icons.Outlined.Notifications, null, tint = Ink) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = Ink) }
    }
    if (s.back != null) Box(Modifier.statusBarsPadding()) { TitleBar(s.title, "Back", s.back, s.about, right) }
    else Row(Modifier.fillMaxWidth().statusBarsPadding().padding(start = 10.d, end = 6.d).heightIn(min = 32.d), verticalAlignment = Alignment.CenterVertically) {
        if (s.computer != null) Box(Modifier.weight(1f)) { Machine(s.computer, Modifier) } else Text(s.title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = Ink)
        right()
    }
}

/** A pop-up menu with the computer's name. */
@Composable
private fun Machine(c: ComputerFace, modifier: Modifier) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(modifier.then(c.swipe).heightIn(min = 32.d).clickable(touch, null, role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.padding(top = 3.d, bottom = 3.d, end = 1.d)
        .raised(down).heightIn(min = 26.d).padding(start = 9.d, end = 7.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.d)) {
        val ink = if (down) Paper else Ink
        // large text: the whole name, on two lines if it has to, instead of the picture
        val large = LocalConfiguration.current.fontScale > 1.3f
        if (!large) Icon(Icons.Filled.Computer, null, Modifier.size(16.d), tint = ink, name = "appmark")
        Text(c.name, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleMedium, color = ink, maxLines = if (large) 2 else 1, overflow = TextOverflow.Ellipsis)
        if (!c.up) Text("…", style = MaterialTheme.typography.titleMedium, color = ink)
        if (c.count > 1) Text("${c.at + 1} of ${c.count}", style = MaterialTheme.typography.labelSmall, color = ink)
        Text("▾", style = MaterialTheme.typography.titleMedium, color = ink)
    }
}

/** A number in a black box. */
@Composable
internal fun Count(n: Int) = Box(Modifier.background(Paper).padding(1.d).background(Ink).heightIn(min = 12.d).padding(start = 4.d, end = 3.d)) {
    Text(if (n > 9) "9+" else "$n", style = MaterialTheme.typography.labelSmall.copy(lineHeight = MaterialTheme.typography.labelSmall.fontSize), fontWeight = FontWeight.Bold, color = Paper, maxLines = 1)
}

/** Under the top strip on every page but Home: the pulse, its word, and the number. */
@Composable
internal fun MacStrip(h: HeartNow, modifier: Modifier, open: () -> Unit, top: Boolean = true) = Row(modifier.fillMaxWidth().ruled(top = top).clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open).padding(horizontal = 10.d, vertical = 1.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.d)) {
    PulseButton(h, Modifier.weight(1f).height(29.d).ownLayer(), open = open)
    HeartWords(h)
}

/** "Calm  78 bpm" */
@Composable
internal fun HeartWords(h: HeartNow) = Row(horizontalArrangement = Arrangement.spacedBy(7.d)) {
    Text(h.word, style = MaterialTheme.typography.titleMedium, color = Ink, maxLines = 1)
    h.number?.let { Text("$it bpm", style = MaterialTheme.typography.titleMedium, color = Ink, maxLines = 1) }
}

/** An index tab: open at the top, its foot's corners cut by a dot or two. */
private fun DrawScope.tab(u: Float) {
    val w = size.width / u; val h = size.height / u
    box(u, 0f, 0f, w, h - 2, Ink); box(u, 1f, h - 2, w - 2, 1f, Ink); box(u, 2f, h - 1, w - 4, 1f, Ink)
    box(u, 1f, 0f, w - 2, h - 2, Paper); box(u, 2f, h - 2, w - 4, 1f, Paper)
}

@Composable
private fun Tabs(s: ShellState, across: Int) {
    val px = LocalDot.current.px; val u = px.toFloat()
    val step = across / s.tabs.size
    Box(Modifier.fillMaxWidth().drawBehind { drawRect(Fill.Medium.brush(px)); drawRect(Ink, size = Size(size.width, u)) }.navigationBarsPadding()) {
        Row(Modifier.fillMaxWidth().height(43.d).selectableGroup()) {
            s.tabs.forEachIndexed { i, t ->
                val on = s.under == t
                val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
                Box((if (i == s.tabs.lastIndex) Modifier.weight(1f) else Modifier.width(step.d)).fillMaxHeight().selectable(on, touch, null, role = Role.Tab) { s.go(t) }) {
                    Column(Modifier.padding(top = if (on) 0.dp else 1.d, end = if (i == s.tabs.lastIndex) 0.dp else 1.d).fillMaxWidth().height(if (on) 41.d else 36.d).drawBehind { tab(u) }.padding(top = if (on) 5.d else 4.d), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.d)) {
                        Icon(t.icon, null, Modifier.size(16.d), tint = Ink, name = t.route)
                        TabName(t.title, on || down)
                    }
                }
            }
        }
    }
}

/** Five names have to fit side by side, so here the dot stays its plain size whatever the phone's text size. */
@Composable
private fun PlainDots(content: @Composable () -> Unit) {
    val d = LocalDensity.current; val now = LocalDot.current; val plain = Dot.of(d.density, 1f, LocalConfiguration.current.screenWidthDp * d.density)
    if (plain.px == now.px) { content(); return }
    val t = MaterialTheme.typography; val size = with(d) { (12f * plain.px).toSp() }
    MaterialTheme(typography = t.copy(labelSmall = t.labelSmall.copy(fontSize = size, lineHeight = with(d) { (14f * plain.px).toSp() }))) { CompositionLocalProvider(LocalDot provides plain, content = content) }
}

@Composable
private fun TabName(t: String, bold: Boolean) = Text(t, style = MaterialTheme.typography.labelSmall, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, color = Ink, maxLines = 1, softWrap = false, overflow = TextOverflow.Visible)

@Composable
private fun SideTabs(s: ShellState) {
    val px = LocalDot.current.px; val u = px.toFloat()
    Column(Modifier.fillMaxHeight().width(66.d).drawBehind { drawRect(Fill.Medium.brush(px)); drawRect(Ink, Offset(size.width - u, 0f), Size(u, size.height)) }.statusBarsPadding().navigationBarsPadding().padding(top = 12.d).selectableGroup(), verticalArrangement = Arrangement.spacedBy(2.d)) {
        for (t in s.tabs) {
            val on = s.under == t
            Column(Modifier.padding(start = if (on) 4.d else 8.d, end = if (on) 0.dp else 1.d).fillMaxWidth().height(44.d).drawBehind {
                val w = size.width / u; val h = size.height / u
                box(u, 0f, 0f, w, h); box(u, 1f, 1f, w - 1, h - 2, Paper)
            }.selectable(on, role = Role.Tab) { s.go(t) }.padding(top = 7.d), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.d)) {
                Icon(t.icon, null, Modifier.size(16.d), tint = Ink, name = t.route)
                TabName(t.title, on)
            }
        }
    }
}
