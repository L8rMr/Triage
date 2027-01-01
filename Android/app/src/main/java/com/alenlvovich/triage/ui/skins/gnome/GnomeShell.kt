package com.alenlvovich.triage.ui.skins.gnome

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.CountBadge
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.theme.Triage

private fun Modifier.topLine(c: Color) = drawBehind { drawRect(c, size = Size(size.width, 1.dp.toPx())) }

/** One header bar with its title in the middle, "now beating" at the bottom, and the view switcher under it. From 720 wide, a sidebar. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun GnomeShell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette; val k = adwaita
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val side = maxWidth >= 720.dp && s.tabs.isNotEmpty()
        val content = maxWidth - 232.dp
        Row(Modifier.fillMaxSize().imePadding()) {
            if (side) SideBar(s)
            Column(Modifier.weight(1f).fillMaxHeight()) {
                HeaderBar(s, named = !side)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (side || s.tabs.isEmpty()) it else it.consumeWindowInsets(WindowInsets.navigationBars) }, contentAlignment = Alignment.TopCenter) {
                    Box(if (side && content > 860.dp && s.route != "remote") Modifier.widthIn(max = 860.dp).fillMaxSize() else Modifier.fillMaxSize()) { page() }
                    s.status?.let { GnomeNote(it, null, Modifier.padding(horizontal = 16.dp)) {} }
                }
                s.banner?.let { b ->
                    Row(Modifier.fillMaxWidth().background(k.gray).padding(start = 16.dp, end = 10.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.text, Modifier.weight(1f), color = p.text, style = MaterialTheme.typography.bodyLarge)
                        GnomeButton(ButtonSpec(ButtonKind.Soft, true, false, Place.Page, b.run), Modifier) { Text(b.act) }
                    }
                }
                if (!side && !WindowInsets.isImeVisible) {
                    if (!s.pulseInPage) BeatBar(s.heart, Modifier, s.openHeart, last = s.tabs.isEmpty())
                    if (s.tabs.isNotEmpty()) Switcher(s)
                }
            }
        }
    }
}

@Composable
private fun HeaderBar(s: ShellState, named: Boolean) = Box(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 56.dp).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
    val p = Triage.palette; val t = MaterialTheme.typography; val c = s.computer; val back = s.back
    // the title is the way to the other computers
    val open = c?.takeIf { back == null && named }
    Column((if (open == null) Modifier else Modifier.then(open.swipe).clip(RoundedCornerShape(12.dp)).clickable(role = Role.Button, onClick = open.open).semantics(mergeDescendants = true) { contentDescription = "${s.title}. ${open.said}" }).padding(horizontal = 10.dp, vertical = 5.dp).widthIn(max = 200.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(s.title, if (open == null) Modifier.semantics { heading() } else Modifier, color = p.text, style = t.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (open != null) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(open.name + (if (!open.up) ", reconnecting" else if (open.count > 1) ", ${open.at + 1} of ${open.count}" else ""), Modifier.weight(1f, fill = false), color = p.secondary, style = t.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Glyph("down", 12.dp, p.secondary)
        } else if (named) s.about?.let { Text(it, color = p.secondary, style = t.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis) }
    }
    if (back != null) GnomeIconButton(true, false, Modifier.align(Alignment.CenterStart).semantics { contentDescription = "Back" }, back) { Glyph("back", 18.dp) }
    else if (c != null && s.here != null) Box(Modifier.align(Alignment.CenterStart)) { AlertsButton(s, badge = { CountBadge(it, suggested, onSuggested) }) { Glyph("alerts", 20.dp, p.text) } }
    Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) {
        s.actions?.invoke(this)
        if (c != null || s.help != null) HelpButton(s) { Glyph("help", 20.dp, p.text) }
    }
}

@Composable
internal fun Beating(h: HeartNow, modifier: Modifier = Modifier) = Row(modifier, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
    val p = Triage.palette; val t = MaterialTheme.typography
    h.number?.let { Text("$it bpm", color = p.text, style = t.titleMedium.copy(fontFeatureSettings = "tnum"), maxLines = 1) }
    Text(h.word, color = if ((h.number ?: 0) >= 140) p.heat else p.secondary, style = t.bodyLarge, maxLines = 1, softWrap = false)
}

/** "Now beating": the same quiet bar on every page. [last]: nothing under it but the edge of the screen. */
@Composable
internal fun BeatBar(h: HeartNow, modifier: Modifier, open: (() -> Unit)?, last: Boolean = false) {
    val p = Triage.palette; val k = adwaita
    Row(modifier.fillMaxWidth().background(k.bar).topLine(k.border).let { if (last) it.navigationBarsPadding() else it }.height(54.dp).let { m -> if (open == null) m else m.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open Heart", role = Role.Button, onClick = open) }.padding(start = 16.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Beating(h); if (open != null) Glyph("up", 14.dp, p.secondary)
        PulseButton(h, Modifier.weight(1f).fillMaxHeight().graphicsLayer(), PulsePlace.Small, open)
    }
}

@Composable
private fun Switcher(s: ShellState) {
    val p = Triage.palette; val k = adwaita
    Row(Modifier.fillMaxWidth().background(k.bar).topLine(k.border).navigationBarsPadding().padding(start = 6.dp, end = 6.dp, top = 6.dp, bottom = 4.dp).selectableGroup(), Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally)) {
        for (t in s.tabs) {
            val on = s.under == t; val ink = if (on) p.text else p.secondary
            Column(Modifier.weight(1f, fill = true).widthIn(max = 140.dp).height(52.dp).clip(RoundedCornerShape(9.dp)).background(if (on) k.gray else Color.Transparent).selectable(on, role = Role.Tab) { s.go(t) }, Arrangement.spacedBy(3.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Glyph(t.route, 20.dp, ink); TabWord(t.title, MaterialTheme.typography.labelSmall, ink)
            }
        }
    }
}

/** The desktop's sidebar: the computer on top, the five, and the beat bar at its foot. */
@Composable
private fun SideBar(s: ShellState) {
    val p = Triage.palette; val k = adwaita; val t = MaterialTheme.typography
    Column(Modifier.width(232.dp).fillMaxHeight().background(p.side).drawBehind { drawRect(k.hair, Offset(size.width - 1.dp.toPx(), 0f), Size(1.dp.toPx(), size.height)) }.statusBarsPadding()) {
        s.computer?.let { c ->
            Column(Modifier.fillMaxWidth().then(c.swipe).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 56.dp).padding(vertical = 8.dp), Arrangement.Center, Alignment.CenterHorizontally) {
                Text("Triage", color = p.text, style = t.titleMedium)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) { Text(c.name, color = p.secondary, style = t.bodySmall, maxLines = 1); Glyph("down", 12.dp, p.secondary) }
            }
        }
        Column(Modifier.weight(1f).padding(6.dp).selectableGroup(), Arrangement.spacedBy(2.dp)) {
            for (x in s.tabs) {
                if (x == Pane.Settings) Box(Modifier.padding(6.dp).fillMaxWidth().height(1.dp).background(k.border))
                val on = s.under == x
                Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(9.dp)).background(if (on) k.gray else Color.Transparent).selectable(on, role = Role.Tab) { s.go(x) }.heightIn(min = 46.dp).padding(horizontal = 12.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) { Glyph(x.route, 18.dp, p.text); Text(x.title, color = p.text, style = t.bodyLarge, maxLines = 1) }
            }
        }
        if (!s.pulseInPage) Column(Modifier.fillMaxWidth().topLine(k.border).navigationBarsPadding().padding(top = 9.dp)) { Beating(s.heart, Modifier.padding(horizontal = 18.dp)); PulseButton(s.heart, Modifier.fillMaxWidth().height(52.dp).graphicsLayer(), PulsePlace.Small, s.openHeart) }
    }
}
