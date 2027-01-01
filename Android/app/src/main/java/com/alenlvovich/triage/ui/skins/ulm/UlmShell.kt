package com.alenlvovich.triage.ui.skins.ulm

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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.theme.Triage

/** One instrument with a fixed face: the name and the glass on top, the keys at the bottom, and only the middle changes. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun UlmShell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val low = maxHeight < 480.dp && s.tabs.isNotEmpty()     // a phone on its side: the keys stand up
        Row(Modifier.fillMaxSize().imePadding()) {
            if (low) Column(Modifier.fillMaxHeight().statusBarsPadding().navigationBarsPadding().width(64.dp).padding(start = 12.dp, top = 6.dp, bottom = 8.dp).selectableGroup(), Arrangement.spacedBy(4.dp)) {
                for (t in s.tabs) PageKey(s, t, Modifier.weight(1f).fillMaxWidth(), true, true, label = false)
            }
            Column(Modifier.weight(1f).fillMaxHeight()) {
                Rail(s)
                if (!s.pulseInPage) MiniGlass(s.heart, Modifier.padding(horizontal = 16.dp).padding(top = 2.dp, bottom = 10.dp), s.openHeart)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (low || s.tabs.isEmpty()) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    page()
                    s.status?.let { UlmNote(it, null, Modifier.align(Alignment.TopCenter).padding(horizontal = 16.dp)) {} }
                }
                s.banner?.let { b ->
                    Row(Modifier.fillMaxWidth().drawBehind { drawRect(p.line, size = Size(size.width, 1.dp.toPx())) }.padding(start = 16.dp, end = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.text, Modifier.weight(1f), color = p.secondary, style = MaterialTheme.typography.bodyMedium)
                        RoundKey(Dome.Black, "forward", b.run, size = 28.dp, beside = true) { Text(b.act, color = p.text, style = MaterialTheme.typography.bodyMedium) }
                    }
                }
                if (!low && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Deck(s)
            }
        }
    }
}

@Composable
private fun Rail(s: ShellState) = Row(Modifier.fillMaxWidth().statusBarsPadding().padding(start = 16.dp, end = 7.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
    val p = Triage.palette; val back = s.back; val c = s.computer
    if (back != null) {
        Box(Modifier.offset(x = (-9).dp).semantics { contentDescription = "Back" }) { UlmIconButton(true, false, Modifier, back) { Glyph("back", 16.dp) } }
        Column(Modifier.weight(1f)) {
            Text(s.title, Modifier.semantics { heading() }, color = p.text, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
            s.about?.let { Text(it, color = p.secondary, style = MaterialTheme.typography.labelMedium, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
    } else if (c != null) { Box(Modifier.weight(1f)) { Named(c, Modifier) } }
    else Text(s.title, Modifier.weight(1f).semantics { heading() }, color = p.text, style = MaterialTheme.typography.titleSmall)
    s.actions?.invoke(this)
    if (c != null && s.here != null) AlertsButton(s, badge = {}) { Badged(s.alerts) }
    if (c != null || s.help != null) HelpButton(s) {
        // a mark on a key, not a word: it keeps its size
        val d = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1f))) { Text("?", Modifier.clearAndSetSemantics {}, color = LocalGlyph.current ?: p.text, style = MaterialTheme.typography.bodyMedium) }
    }
}

/** An ink disc, half outside the key and never over its glyph. */
@Composable
private fun Badged(n: Int) = Box(contentAlignment = Alignment.Center) {
    val p = Triage.palette
    Glyph("alerts", 17.dp)
    if (n > 0) Box(Modifier.offset(14.dp, (-13).dp).size(20.dp).background(p.bg, CircleShape).padding(2.dp).background(p.text, CircleShape), contentAlignment = Alignment.Center) {
        Text(if (n > 9) "9+" else "$n", Modifier.clearAndSetSemantics {}, color = p.bg, style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, maxLines = 1)
    }
}

@Composable
private fun Named(c: ComputerFace, modifier: Modifier) {
    val p = Triage.palette
    Row(modifier.then(c.swipe).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(c.name, Modifier.weight(1f, fill = false).clearAndSetSemantics {}, color = if (c.up) p.text else p.secondary, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (c.count > 1) Text("${c.at + 1} of ${c.count}", Modifier.clearAndSetSemantics {}, color = p.secondary, style = MaterialTheme.typography.labelMedium, maxLines = 1)
        Glyph("down", 16.dp, p.text)
    }
}

/** Five square keys in one bank, their names under them. The one you're on stays down. */
@Composable
private fun Deck(s: ShellState) {
    val p = Triage.palette
    Box(Modifier.fillMaxWidth().background(p.bg).drawBehind { drawRect(p.line, Offset.Zero, Size(size.width, 1.dp.toPx())) }.navigationBarsPadding().padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 4.dp), contentAlignment = Alignment.Center) {
        Row(Modifier.widthIn(max = 640.dp).fillMaxWidth().selectableGroup()) { s.tabs.forEachIndexed { i, t -> PageKey(s, t, Modifier.weight(1f), i == 0, i == s.tabs.lastIndex) } }
    }
}

@Composable
private fun PageKey(s: ShellState, t: Pane, modifier: Modifier, first: Boolean, last: Boolean, label: Boolean = true) {
    val p = Triage.palette; val k = case; val on = s.under == t
    Column(modifier.selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }.semantics { contentDescription = t.title }, Arrangement.spacedBy(7.dp), Alignment.CenterHorizontally) {
        Box((if (label) Modifier.height(44.dp) else Modifier.weight(1f)).fillMaxWidth().squareKey(k, on, first, last), contentAlignment = Alignment.Center) { Box(Modifier.offset(y = if (on) 1.dp else 0.dp)) { Glyph(t.route, 24.dp, if (on) k.onDown else p.text) } }
        if (label) Box(Modifier.clearAndSetSemantics {}) { TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Normal), p.text) }
    }
}
