package com.alenlvovich.triage.ui.skins.vitalos

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerName
import com.alenlvovich.triage.ui.skin.HeartWord
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.StatusPill
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage

/** A phone: the computer, Alerts, and Help on top, a floating bar of five below. Wider than 600: the five go down the side. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TriageShell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty()
        val roomy = maxWidth >= 840.dp
        val low = maxHeight < 480.dp                       // a phone on its side: no room for a title of its own
        Row(Modifier.fillMaxSize()) {
            if (side) SideBar(s, roomy)
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                TopRow(s, nameHere = !side || !roomy, low)
                // a tablet's margin is 24: Home and Heart keep it themselves, the rest have 16 of their own
                val more = if (side && roomy && !s.pulseInPage && s.route != "remote") 8.dp else 0.dp
                if (!s.pulseInPage) LivingRule(s, low, 16.dp + more)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    Box(Modifier.fillMaxHeight().widthIn(max = 1120.dp).fillMaxWidth().padding(horizontal = more)) { page() }
                    // what scrolls under the bar fades into the page
                    if (!s.pinned && s.route != "remote") Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(28.dp).background(Brush.verticalGradient(listOf(p.bg.copy(alpha = 0f), p.bg))))
                    StatusPill(s.status, Modifier.align(Alignment.TopCenter).padding(top = 4.dp))
                }
                s.banner?.let { b ->
                    Row(Modifier.padding(horizontal = 16.dp).padding(bottom = if (side) 16.dp else 8.dp).fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(p.card).padding(start = 18.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.text, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                        TextButton(b.run) { Text(b.act) }
                    }
                }
                if (!side && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) TabBar(s)          // a keyboard needs the room
            }
        }
    }
}

@Composable
private fun TopRow(s: ShellState, nameHere: Boolean, low: Boolean) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 48.dp).padding(start = 4.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (s.back != null) {
            IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.text) }
            Column(Modifier.weight(1f).padding(vertical = 4.dp)) {
                Text(s.title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                s.about?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        } else if (s.computer != null && nameHere) { ComputerName(s.computer); Spacer(Modifier.weight(1f)) }
        else Text(if (low || s.computer == null) s.title else "", Modifier.weight(1f).padding(start = 12.dp), style = MaterialTheme.typography.titleMedium, color = p.text)
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s) { Icon(Icons.Outlined.Notifications, null, tint = p.text) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = p.text) }
    }
}

/** The line the app hangs from. On a tab the page's name sits over it; on a page from a tab, the bpm sits beside it. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun LivingRule(s: ShellState, low: Boolean, margin: androidx.compose.ui.unit.Dp) {
    val p = Triage.palette
    if (s.here != null && !low) {
        FlowRow(Modifier.fillMaxWidth().padding(horizontal = margin), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(s.title, Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = p.text)
            HeartWord(s.heart, Modifier.align(Alignment.Bottom).padding(bottom = 5.dp), MaterialTheme.typography.bodyLarge)
        }
        PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 8.dp).height(40.dp), open = s.openHeart)
        Spacer(Modifier.height(8.dp))
    } else Row(Modifier.fillMaxWidth().padding(end = margin, bottom = 6.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        PulseButton(s.heart, Modifier.weight(1f).height(34.dp), open = s.openHeart)
        HeartWord(s.heart, style = MaterialTheme.typography.bodySmall)
    }
}

@Composable
private fun TabBar(s: ShellState) {
    val p = Triage.palette
    val under = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    val shape = RoundedCornerShape(50)
    Row(Modifier.padding(start = 16.dp, end = 16.dp, bottom = maxOf(16.dp, under + 4.dp)).widthIn(max = 560.dp).fillMaxWidth()
        .shadow(10.dp, shape, ambientColor = Color.Black.copy(alpha = 0.3f), spotColor = Color.Black.copy(alpha = 0.3f)).background(p.card, shape).border(1.dp, if (p.dark) p.stroke else p.line, shape).padding(4.dp).selectableGroup()) {
        for (t in s.tabs) {
            val on = s.under == t
            Column(Modifier.weight(1f).height(56.dp).clip(shape).background(if (on) p.pick else Color.Transparent).selectable(on, role = Role.Tab) { s.go(t) },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                Icon(t.icon, null, Modifier.size(25.dp), tint = if (on) p.accent else p.secondary, name = t.route, chosen = on)
                TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium), if (on) p.text else p.secondary)
            }
        }
    }
}

/** Under 840 wide, pictures with their words below. From 840, the desktop's sidebar: the computer on top, Settings at the foot. */
@Composable
private fun SideBar(s: ShellState, wide: Boolean) {
    val p = Triage.palette
    Row {
        Column(Modifier.fillMaxHeight().background(p.side).statusBarsPadding().navigationBarsPadding().width(if (wide) 212.dp else 92.dp).padding(horizontal = 8.dp, vertical = 8.dp).selectableGroup(),
            verticalArrangement = Arrangement.spacedBy(if (wide) 2.dp else 6.dp)) {
            if (wide && s.computer != null) { ComputerName(s.computer, Modifier.fillMaxWidth()); Spacer(Modifier.height(8.dp)) }
            else Spacer(Modifier.height(48.dp))
            for (t in s.tabs) {
                if (t == Pane.Settings) { Spacer(Modifier.weight(1f)); Hairline(Modifier.padding(horizontal = 8.dp), page = true); Spacer(Modifier.height(4.dp)) }
                val on = s.under == t
                val base = Modifier.fillMaxWidth().clip(RoundedCornerShape(if (wide) 10.dp else 18.dp)).background(if (on) p.pick else Color.Transparent).selectable(on, role = Role.Tab) { s.go(t) }
                if (wide) Row(base.heightIn(min = 48.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(t.icon, null, Modifier.size(22.dp), tint = if (on) p.accent else p.secondary, name = t.route, chosen = on)
                    Text(t.title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, color = p.text, maxLines = 1)
                } else Column(base.heightIn(min = 60.dp).padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Icon(t.icon, null, Modifier.size(25.dp), tint = if (on) p.accent else p.secondary, name = t.route, chosen = on)
                    TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium), if (on) p.text else p.secondary)
                }
            }
        }
        Box(Modifier.width(1.dp).fillMaxHeight().background(p.line))
    }
}
