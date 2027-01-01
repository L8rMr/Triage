package com.alenlvovich.triage.ui.skins.classic

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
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
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.StatusPill
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Triage

/** A phone: the computer in a pill on top, five tabs along the bottom. Wider than 600: the desktop's narrow rail, and the heart pill in the top bar. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TcShell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val rail = maxWidth >= 600.dp && s.tabs.isNotEmpty()
        val low = maxHeight < 480.dp                       // a phone on its side
        Row(Modifier.fillMaxSize()) {
            if (rail) Rail(s, low)
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                TopRow(s, rail)
                if (rail) Hair(color = p.line)
                else if (!s.pulseInPage) Under(s)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (rail || s.tabs.isEmpty()) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    Box(Modifier.fillMaxHeight().widthIn(max = 1120.dp).fillMaxWidth().padding(top = if (rail && !s.pulseInPage) 8.dp else 0.dp)) { page() }
                    StatusPill(s.status, Modifier.align(Alignment.TopCenter).padding(top = 4.dp))
                }
                s.banner?.let { b ->
                    Row(Modifier.padding(horizontal = 16.dp).padding(top = 6.dp, bottom = 8.dp).let { if (rail || s.tabs.isEmpty()) it.navigationBarsPadding() else it }.fillMaxWidth().themedCard().padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.text, Modifier.weight(1f).padding(vertical = 8.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                        TextButton(b.run) { Text(b.act) }
                    }
                }
                if (!rail && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) TabBar(s)          // a keyboard needs the room
            }
        }
    }
}

@Composable
private fun TopRow(s: ShellState, rail: Boolean) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val roomy = LocalDensity.current.fontScale <= 1.15f
    Row(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 56.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (s.back != null) {
            IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.accent) }
            Column(Modifier.weight(1f).padding(vertical = 4.dp)) {
                Text(s.title, Modifier.semantics { heading() }, style = t.titleLarge.copy(fontSize = 20.sp, lineHeight = 25.sp), fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
                s.about?.let { Text(it, style = t.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        } else Row(Modifier.weight(1f).padding(start = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            s.computer?.let { ComputerPill(it, if (s.pulseInPage) s.heart else null, Modifier.weight(1f, fill = false)) }
            // a tab's name is beside the pill when it isn't under it
            if (rail || s.computer == null || s.pulseInPage && roomy) Text(s.title, Modifier.semantics { heading() }, style = t.titleLarge.copy(fontSize = 20.sp), fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1)
        }
        if (rail && !s.pulseInPage) HeartPill(s.heart, Modifier.padding(end = 6.dp), open = s.openHeart)
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s) { Icon(Icons.Outlined.Notifications, null, tint = p.secondary) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = p.secondary) }
    }
}

/** On a tab, its name with the heart pill at the right; on a page from one, the pill alone, as long as the page. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Under(s: ShellState) {
    if (s.here == null) { HeartPill(s.heart, Modifier.padding(horizontal = 16.dp).padding(bottom = 10.dp), long = true, open = s.openHeart); return }
    FlowRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(top = 2.dp, bottom = 12.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        LocalSkin.current.Title(s.title, TitleKind.Page, Modifier.align(Alignment.CenterVertically))
        HeartPill(s.heart, Modifier.align(Alignment.CenterVertically), open = s.openHeart)
    }
}

/** The computer: live or not, its picture and name, its pulse where nothing else on the page's top shows it, and a dot for each of the others. */
@Composable
private fun ComputerPill(c: ComputerFace, heart: HeartNow?, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Row(modifier.then(c.swipe).minimumInteractiveComponentSize().heightIn(min = 40.dp).clip(Pill).background(p.card).border(1.dp, p.quietEdge, Pill).clickable(role = Role.Button, onClick = c.open)
        .semantics(mergeDescendants = true) { contentDescription = c.said }.padding(horizontal = 13.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        Box(Modifier.size(8.dp).background(if (c.up) p.good else p.heat, Pill))
        Icon(Icons.Filled.LaptopMac, null, Modifier.size(19.dp), tint = p.accent)
        Text(c.name, Modifier.weight(1f, fill = false), style = t.labelLarge, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
        heart?.number?.let { Text("$it", style = t.labelLarge, fontWeight = FontWeight.SemiBold, color = pulseColor(it.toDouble()), maxLines = 1) }
        Icon(Icons.Filled.ExpandMore, null, Modifier.size(16.dp), tint = p.secondary)
        if (c.count > 1) Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (i in 0 until c.count) Box(Modifier.size(5.dp).background(if (i == c.at) p.accent else p.secondary.copy(alpha = 0.35f), Pill)) }
    }
}

/** A filled picture with a small word under it; the chosen one sits in a soft teal tile. */
@Composable
private fun Tile(word: String, icon: ImageVector, name: String, on: Boolean, modifier: Modifier, low: Boolean = false, go: () -> Unit) {
    val p = Triage.palette; val ink = if (on) p.onPick else p.secondary
    Column(modifier.heightIn(min = if (low) 50.dp else 56.dp).clip(RoundedCornerShape(14.dp)).background(if (on) p.pick else Color.Transparent).selectable(on, role = Role.Tab, onClick = go).padding(vertical = 5.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterVertically)) {
        Icon(icon, null, Modifier.size(24.dp), tint = ink, name = name, chosen = on)
        TabWord(word, MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.SemiBold, letterSpacing = 0.sp), if (on) p.onPick else p.secondary)
    }
}

@Composable
private fun TabBar(s: ShellState) {
    val p = Triage.palette
    Column(Modifier.fillMaxWidth().background(p.card)) {
        Hair()
        Row(Modifier.navigationBarsPadding().padding(horizontal = 6.dp, vertical = 6.dp).widthIn(max = 560.dp).align(Alignment.CenterHorizontally).fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (t in s.tabs) Tile(t.title, t.icon, t.route, s.under == t, Modifier.weight(1f)) { s.go(t) }
        }
    }
}

@Composable
private fun Rail(s: ShellState, low: Boolean) {
    val p = Triage.palette; val heart = s.route == "heart"
    Row {
        Column(Modifier.fillMaxHeight().background(p.side).statusBarsPadding().navigationBarsPadding().width(92.dp).padding(horizontal = 8.dp, vertical = if (low) 4.dp else 10.dp).selectableGroup(), verticalArrangement = Arrangement.spacedBy(if (low) 2.dp else 8.dp)) {
            for (t in s.tabs) {
                if (t == Pane.Settings) Spacer(Modifier.weight(1f))
                Tile(t.title, t.icon, t.route, s.under == t && !(heart && t == Pane.Home), Modifier.fillMaxWidth(), low) { s.go(t) }
                if (t == Pane.Home && s.computer != null) Tile("Heart", Icons.Filled.MonitorHeart, "heart", heart, Modifier.fillMaxWidth(), low) { if (!heart) s.openHeart() }
            }
        }
        Box(Modifier.width(1.dp).fillMaxHeight().background(p.line))
    }
}
