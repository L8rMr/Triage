package com.alenlvovich.triage.ui.skins.daybook

import androidx.compose.ui.zIndex
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.background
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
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
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.BarFit
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.StatusPill
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.Triage

private fun tapeOf(t: Pane) = when (t) { Pane.Home -> "tapeHome"; Pane.Files -> "tapeFiles"; Pane.Remote -> "tapeApps"; Pane.Tools -> "tapeTools"; else -> "tapeSettings" }

/** "78 Calm" beside the line. The line itself is what TalkBack reads. */
@Composable
internal fun BeatWord(h: HeartNow, open: (() -> Unit)? = null) {
    val p = Triage.palette; val d = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1.2f))) {
        Text(listOfNotNull(h.number?.toString(), h.word).joinToString(" "), (if (open == null) Modifier else Modifier.clickable(remember { MutableInteractionSource() }, null, onClick = open)).clearAndSetSemantics {}.padding(vertical = 8.dp), style = MaterialTheme.typography.labelLarge, color = p.text, maxLines = 1, softWrap = false)
    }
}

/** The book: the page on top, five tabs sticking out of its foot over the cloth. Wider than 600, the tabs come out of its left side. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun BookShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().cloth()) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty(); val roomy = maxWidth >= 840.dp
        val bar = !side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible
        Row(Modifier.fillMaxSize()) {
            if (side) SideTabs(s, roomy)
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                Box(Modifier.weight(1f).fillMaxWidth().paper().ground()) {
                    Column(Modifier.fillMaxSize()) {
                        TopRow(s, nameHere = !side || !roomy)
                        val own = s.route == "home" || s.route == "heart" || s.route == "tools" || s.route == "space" || s.route == "remote"
                        Box(Modifier.weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }, contentAlignment = Alignment.TopCenter) {
                            // the pages everyone shares keep 16 at the side; this book's margin is 20
                            Box(Modifier.fillMaxHeight().widthIn(max = 1000.dp).fillMaxWidth().padding(horizontal = if (own) 0.dp else 4.dp)) { page() }
                            StatusPill(s.status, Modifier.padding(top = 4.dp))
                        }
                        s.banner?.let { b ->
                            Row(Modifier.padding(horizontal = 14.dp).padding(top = 4.dp, bottom = if (bar) 12.dp else 8.dp).fillMaxWidth().slip().padding(start = 14.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text(b.text, Modifier.weight(1f).padding(vertical = 8.dp), style = MaterialTheme.typography.bodySmall, color = Triage.palette.text)
                                TextButton(b.run) { Text(b.act) }
                            }
                        }
                    }
                    if (bar) PageFoot(Modifier.align(Alignment.BottomCenter))
                }
                if (bar) FootTabs(s)
            }
        }
    }
}

@Composable
private fun TopRow(s: ShellState, nameHere: Boolean) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Row(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 50.dp).padding(start = if (s.back == null) 20.dp else 6.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        if (s.back != null) IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.text) }
        Box(Modifier.weight(1f)) {
            val name = @Composable {
                if (s.back == null && s.computer != null) { if (nameHere) Whose(s.computer, p.text) else Spacer(Modifier.size(1.dp)) }
                else Column(Modifier.padding(vertical = 3.dp)) {
                    if (s.back != null || s.computer == null && s.here == null) Text(s.title, Modifier.semantics { heading() }, style = t.titleLarge.copy(fontWeight = FontWeight.Normal, lineHeight = 26.sp), color = p.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    s.about?.let { Text(it, style = t.labelMedium.copy(lineHeight = 15.sp), color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                }
            }
            if (s.pulseInPage && !(s.route == "remote" && s.computer != null)) name()
            else BarFit({ w -> PulseButton(s.heart, Modifier.width(w).height(30.dp).ownLayer(), open = s.openHeart) }, { BeatWord(s.heart, s.openHeart) }, narrow = 44.dp, gap = 6.dp) { name() }
        }
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s) { Icon(Icons.Outlined.Notifications, null, tint = p.text) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = p.text) }
    }
}

@Composable
private fun Whose(c: ComputerFace, words: Color, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Row(modifier.then(c.swipe).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 48.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background(if (c.up) ink("switchOn", p) else p.edge, CircleShape))
        Text(c.name, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleMedium, color = words, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (words == p.text) Icon(Icons.Filled.ExpandMore, null, Modifier.size(16.dp), tint = p.text)
        if (c.count > 1) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { for (i in 0 until c.count) Box(Modifier.size(6.dp).background(if (i == c.at) p.accent else p.edge, CircleShape)) }
    }
}

/** The tabs hang from the foot of the page; the one you're on is the page itself, with the ribbon over it. */
@Composable
private fun FootTabs(s: ShellState) {
    val p = Triage.palette; val shade = ink("shadow", p).copy(alpha = 0.4f); val shape = RoundedCornerShape(bottomStart = 11.dp, bottomEnd = 11.dp)
    Row(Modifier.fillMaxWidth().zIndex(1f).navigationBarsPadding().height(64.dp).padding(horizontal = 10.dp).selectableGroup(), Arrangement.spacedBy(4.dp)) {
        for (t in s.tabs) {
            val on = s.under == t; val tape = ink(tapeOf(t), p)
            Column(Modifier.weight(1f).offset(y = if (on) (-4).dp else 0.dp).height(if (on) 64.dp else 56.dp).background(if (on) p.bg else tape, shape)
                .drawBehind { if (on) ribbon(p, Offset(size.width - 20.dp.toPx(), 0f), 11.dp.toPx(), 22.dp.toPx()) else drawRect(Brush.verticalGradient(listOf(shade, Color.Transparent), 0f, 8.dp.toPx())) }
                .selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }.padding(bottom = 6.dp), Arrangement.spacedBy(2.dp, Alignment.Bottom), Alignment.CenterHorizontally) {
                Icon(t.icon, null, Modifier.size(24.dp), tint = p.text, name = t.route, chosen = on)
                TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Medium), p.text)
            }
        }
    }
}

@Composable
private fun SideTabs(s: ShellState, wide: Boolean) {
    val p = Triage.palette; val shape = RoundedCornerShape(topStart = 9.dp, bottomStart = 9.dp)
    Column(Modifier.fillMaxHeight().statusBarsPadding().navigationBarsPadding().width(if (wide) 196.dp else 92.dp).verticalScroll(rememberScrollState()).padding(vertical = 8.dp).selectableGroup(), Arrangement.spacedBy(5.dp), Alignment.End) {
        if (wide && s.computer != null) Whose(s.computer, ink("onCover", p), Modifier.fillMaxWidth().padding(start = 18.dp, end = 10.dp, bottom = 10.dp)) else Spacer(Modifier.height(44.dp))
        for (t in s.tabs) {
            val on = s.under == t
            val base = Modifier.fillMaxWidth().padding(start = if (on) 8.dp else 16.dp).background(if (on) p.bg else ink(tapeOf(t), p), shape).selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }
            if (wide) Row(base.heightIn(min = 48.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                Icon(t.icon, null, Modifier.size(24.dp), tint = p.text, name = t.route, chosen = on)
                Text(t.title, style = MaterialTheme.typography.bodyLarge, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = p.text, maxLines = 1)
            } else Column(base.heightIn(min = 60.dp).padding(vertical = 7.dp), Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Icon(t.icon, null, Modifier.size(24.dp), tint = p.text, name = t.route, chosen = on)
                TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Medium), p.text)
            }
        }
    }
}
