package com.alenlvovich.triage.ui.skins.win11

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
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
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
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.BarFit
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.CountBadge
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

/** "78 bpm" over "Calm", beside the line. The line itself is what TalkBack reads. */
@Composable
internal fun W11Beats(h: HeartNow, open: (() -> Unit)? = null) {
    val p = Triage.palette; val d = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1.2f))) {
        Column((if (open == null) Modifier else Modifier.clickable(remember { MutableInteractionSource() }, null, onClick = open)).clearAndSetSemantics {}.padding(vertical = 4.dp)) {
            h.number?.let { Text("$it bpm", style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = "tnum", lineHeight = 16.sp), fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1, softWrap = false) }
            Text(h.word, style = MaterialTheme.typography.labelMedium.copy(lineHeight = 16.sp), color = p.secondary, maxLines = 1, softWrap = false)
        }
    }
}

/** A phone: whose computer, the pulse, Alerts, and Help on top; five tabs along the bottom. Wider than 600: the five go down the side. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W11Shell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty(); val roomy = maxWidth >= 840.dp
        Row(Modifier.fillMaxSize()) {
            if (side) SidePane(s, roomy)
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                TopRow(s, nameHere = !side || !roomy)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }, contentAlignment = Alignment.TopCenter) {
                    Box(Modifier.fillMaxHeight().widthIn(max = 1120.dp).fillMaxWidth()) { page() }
                    StatusPill(s.status, Modifier.padding(top = 4.dp))
                }
                s.banner?.let { b ->
                    Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp).fillMaxWidth().w11Card().padding(start = 14.dp, end = 4.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Icon(Icons.Filled.Info, null, Modifier.size(20.dp), tint = p.accent)
                        Text(b.text, Modifier.weight(1f).padding(vertical = 8.dp), style = MaterialTheme.typography.bodySmall, color = p.text)
                        TextButton(b.run) { Text(b.act, style = MaterialTheme.typography.titleSmall) }
                    }
                }
                if (!side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) TabBar(s)
            }
        }
    }
}

@Composable
private fun TopRow(s: ShellState, nameHere: Boolean) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 52.dp).padding(start = if (s.back == null) 16.dp else 4.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (s.back != null) IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.text) }
        Box(Modifier.weight(1f)) {
            val name = @Composable {
                if (s.back == null && s.computer != null) { if (nameHere) Whose(s.computer) else Spacer(Modifier.size(1.dp)) }
                else Column(Modifier.padding(vertical = 4.dp)) {
                    if (s.back != null || s.computer == null && s.here == null) Text(s.title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = p.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    s.about?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                }
            }
            // Remote leaves the pulse to this bar
            if (s.pulseInPage && !(s.route == "remote" && s.computer != null)) name()
            else BarFit({ w -> PulseButton(s.heart, Modifier.width(w).height(30.dp).ownLayer(), open = s.openHeart) }, { W11Beats(s.heart, s.openHeart) }) { name() }
        }
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s, badge = { CountBadge(it, W11Ink.of("phoneBadge", p), Color.White) }) { Icon(Icons.Outlined.Notifications, null, tint = p.text) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = p.text) }
    }
}

/** The computer's name, with "On" under it. */
@Composable
private fun Whose(c: ComputerFace, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Column(modifier.then(c.swipe).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 48.dp), verticalArrangement = Arrangement.Center) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(c.name, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Icon(Icons.Filled.ExpandMore, null, Modifier.size(14.dp), tint = p.text)
            if (c.count > 1) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { for (i in 0 until c.count) Box(Modifier.size(5.dp).background(if (i == c.at) p.accent else p.edge, CircleShape)) }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Box(Modifier.size(8.dp).background(if (c.up) W11Ink.of("heart", p) else p.heat, CircleShape))
            Text(if (c.up) "On" else "Reconnecting", style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1)
        }
    }
}

@Composable
private fun TabBar(s: ShellState) {
    val p = Triage.palette
    Column(Modifier.fillMaxWidth().background(p.card)) {
        Box(Modifier.fillMaxWidth().height(1.dp).background(p.line))
        Row(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 4.dp).selectableGroup()) {
            for (t in s.tabs) {
                val on = s.under == t; val ink = if (on) p.accent else p.secondary
                Column(Modifier.weight(1f).height(56.dp).selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }, Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                    Icon(t.icon, null, Modifier.size(26.dp), tint = ink, name = t.route, chosen = on)
                    TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal), ink)
                }
            }
        }
    }
}

/** The desktop's pane: pictures alone, or with their words and the computer on top. The accent bar marks where you are. */
@Composable
private fun SidePane(s: ShellState, wide: Boolean) {
    val p = Triage.palette; val mark = p.accent
    Column(Modifier.fillMaxHeight().background(W11Ink.of("sidebar", p)).statusBarsPadding().navigationBarsPadding().width(if (wide) 240.dp else 88.dp).verticalScroll(rememberScrollState()).padding(horizontal = 6.dp, vertical = 6.dp).selectableGroup(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        if (wide && s.computer != null) Whose(s.computer, Modifier.padding(horizontal = 12.dp).padding(bottom = 8.dp)) else Spacer(Modifier.height(46.dp))
        for (t in s.tabs) {
            val on = s.under == t
            val base = Modifier.fillMaxWidth().clip(RoundedCornerShape(4.dp)).background(if (on) p.pick else Color.Transparent)
                .drawBehind { if (on) drawRoundRect(mark, Offset(0f, (size.height - 18.dp.toPx()) / 2), Size(3.dp.toPx(), 18.dp.toPx()), CornerRadius(1.5.dp.toPx())) }.selectable(on, role = Role.Tab) { s.go(t) }
            if (wide) Row(base.heightIn(min = 48.dp).padding(horizontal = 14.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Icon(t.icon, null, Modifier.size(22.dp), tint = p.text, name = t.route, chosen = on)
                Text(t.title, style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1)
            } else Column(base.heightIn(min = 60.dp).padding(vertical = 8.dp), Arrangement.spacedBy(2.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                Icon(t.icon, null, Modifier.size(24.dp), tint = if (on) p.accent else p.text, name = t.route, chosen = on)
                TabWord(t.title, MaterialTheme.typography.labelSmall, p.text)
            }
        }
    }
}
