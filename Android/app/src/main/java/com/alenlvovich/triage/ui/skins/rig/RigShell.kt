package com.alenlvovich.triage.ui.skins.rig

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.spread
import com.alenlvovich.triage.ui.theme.Triage

/** Opens Heart, for a page of Rig's own that places the pulse itself. */
internal val LocalOpenHeart = staticCompositionLocalOf<(() -> Unit)?> { null }

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RigShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(Rig.seam)) {
        val across = maxWidth >= 600.dp && s.tabs.isNotEmpty()      // the desktop's tabs, over the page
        val low = maxHeight < 480.dp
        Column(Modifier.fillMaxSize().imePadding()) {
            if (across) WideTop(s, low) else if (s.computer != null) Row(Modifier.fillMaxWidth().statusBarsPadding().heightIn(min = 48.dp).padding(start = 8.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Who(s.computer); Spacer(Modifier.weight(1f)); Bell(s); HelpButton(s) { HelpIcon() }
            } else Spacer(Modifier.statusBarsPadding())
            Heading(s, across)
            // Tools keeps its search over the pulse
            if (!s.pulseInPage && !(across && !low) && !(s.route == "tools" && s.here != null)) RigStrip(s.heart, Modifier.padding(start = 12.dp, end = 12.dp, bottom = 4.dp), s.openHeart)
            Box(Modifier.weight(1f).fillMaxWidth().let { if (across) it else it.consumeWindowInsets(WindowInsets.navigationBars) }, contentAlignment = Alignment.TopCenter) {
                // a page keeps 16 at the sides; Rig's plates keep 12
                val own = s.route == "remote" || s.route == "pdf"
                Box(Modifier.fillMaxHeight().widthIn(max = 1400.dp).fillMaxWidth().let { if (own) it else it.spread(4.dp) }) { CompositionLocalProvider(LocalOpenHeart provides s.openHeart) { page() } }
                s.status?.let { t -> Text(t, Modifier.padding(top = 6.dp).background(Rig.ink, R4).padding(horizontal = 12.dp, vertical = 7.dp), style = MaterialTheme.typography.labelMedium, color = Rig.dark) }
            }
            s.banner?.let { b ->
                Row(Modifier.padding(horizontal = 12.dp, vertical = 8.dp).fillMaxWidth().clip(R7).background(Rig.raise).padding(start = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(b.text, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = Rig.ink)
                    TextButton(b.run) { Text(b.act) }
                }
            }
            if (!across && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) Row(Modifier.fillMaxWidth().background(Rig.plate).navigationBarsPadding().padding(horizontal = 8.dp, vertical = 6.dp).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                for (t in s.tabs) {
                    val on = s.under == t; val ink = if (on) Rig.dark else Rig.ink
                    Column(Modifier.weight(1f).height(58.dp).clip(RoundedCornerShape(5.dp)).background(if (on) Triage.palette.good else Color.Transparent).selectable(on, role = Role.Tab) { s.go(t) }, Arrangement.spacedBy(3.dp, Alignment.CenterVertically), Alignment.CenterHorizontally) {
                        Icon(t.icon, null, Modifier.size(25.dp), tint = ink, name = t.route, chosen = on)
                        TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold), ink)
                    }
                }
            }
        }
    }
}

@Composable
private fun HelpIcon() = Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, Modifier.size(24.dp), tint = Rig.ink)

@Composable
private fun Who(c: ComputerFace) = Row(Modifier.then(c.swipe).clip(R4).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 44.dp).padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Text(c.name, Modifier.widthIn(max = 210.dp), style = MaterialTheme.typography.titleMedium, color = Rig.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
    Icon(Icons.Filled.ExpandMore, null, Modifier.size(18.dp), tint = Rig.ink, name = "down")
    if (!c.up) Text("Not connected", style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
    // which of the connected computers is on screen: whole blocks, like everything counted here
    if (c.count > 1) for (i in 0 until c.count) Box(Modifier.size(7.dp).background(if (i == c.at) Rig.ink else Rig.off))
}

@Composable
private fun Bell(s: ShellState) {
    val icon = @Composable { Icon(Icons.Outlined.Notifications, null, Modifier.size(24.dp), tint = Rig.ink) }
    val badge = @Composable { n: Int ->
        Box(Modifier.background(Rig.seam, CircleShape).padding(2.dp).background(Rig.ink, CircleShape).size(18.dp), contentAlignment = Alignment.Center) { Text(if (n > 9) "9+" else "$n", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Bold, color = Rig.dark) }
    }
    if (s.route != "alerts") AlertsButton(s, badge = badge, icon = icon) else Box(Modifier.size(48.dp), contentAlignment = Alignment.Center) { icon() }
}

/** The page's own line: its name, the way back, and its buttons. Home and Heart open with a sentence instead. */
@Composable
private fun Heading(s: ShellState, across: Boolean) {
    val p = Triage.palette
    if (s.back != null) Row(Modifier.fillMaxWidth().padding(start = 6.dp, end = 4.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(s.back) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", Modifier.size(24.dp), tint = Rig.ink) }
        Column(Modifier.weight(1f)) {
            Text(s.title, Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = Rig.ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
            // the computer's name is right over it, so only say when it isn't about the computer
            if (s.about != null && s.about != s.computer?.name) Text(s.about, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1)
        }
        s.actions?.invoke(this)
        if (s.computer == null && s.help != null) HelpButton(s) { HelpIcon() }
    } else if (s.route != "home" && s.route != "remote") Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = if (across) 8.dp else 4.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(s.title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = Rig.ink)
        s.actions?.invoke(this)
    }
}

/** The desktop's top: who, the pulse, Alerts, and Help, then the tabs. On its side a phone has room for one line of it. */
@Composable
private fun WideTop(s: ShellState, low: Boolean) = Column(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 6.dp)) {
    val tabs: @Composable RowScope.() -> Unit = {
        for (t in s.tabs) {
            val on = s.under == t
            if (t == Pane.Settings && !low) Spacer(Modifier.weight(1f))
            Box(Modifier.padding(vertical = 4.dp).height(42.dp).clip(R4).background(if (on) Triage.palette.good else Color.Transparent).selectable(on, role = Role.Tab) { s.go(t) }.padding(horizontal = if (low) 10.dp else 16.dp), contentAlignment = Alignment.Center) {
                TabWord(t.title, MaterialTheme.typography.titleSmall.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.SemiBold), if (on) Rig.dark else Rig.ink)
            }
        }
    }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        s.computer?.let { Who(it) }
        if (low) Row(Modifier.selectableGroup(), content = tabs)
        Spacer(Modifier.weight(1f))
        if (!low && !s.pulseInPage) { PulseButton(s.heart, Modifier.width(170.dp).height(36.dp).ownLayer(), open = s.openHeart); Spacer(Modifier.width(12.dp)); BpmWords(s.heart); Spacer(Modifier.width(8.dp)) }
        if (s.computer != null) Bell(s)
        if (s.computer != null || s.help != null) HelpButton(s) { HelpIcon() }
    }
    if (!low) Row(Modifier.fillMaxWidth().selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically, content = tabs)
}

/** "78 bpm" and "Calm", the word bold once it's Busy. */
@Composable
internal fun BpmWords(h: HeartNow) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    val p = Triage.palette
    h.number?.let { Text("$it bpm", style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum"), color = p.text, maxLines = 1) }
    Text(h.word, style = MaterialTheme.typography.bodyMedium, fontWeight = if ((h.number ?: 0) >= 100) FontWeight.Bold else FontWeight.Medium, color = if ((h.number ?: 0) >= 100) p.text else p.secondary, maxLines = 1)
}

/** The heart on one plate, on every page that hasn't got its own. Working hard flips it. */
@Composable
internal fun RigStrip(h: HeartNow, modifier: Modifier, open: () -> Unit) = Flip((h.number ?: 0) >= 140) {
    Row(modifier.fillMaxWidth().clip(R7).background(Triage.palette.card).clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open).heightIn(min = 48.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        PulseButton(h, Modifier.weight(1f).height(40.dp).ownLayer(), open = open)
        BpmWords(h)
    }
}
