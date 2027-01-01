package com.alenlvovich.triage.ui.skins.apple

import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartWord
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.theme.Triage

/** Everything that floats: the computer and two buttons on top, the pulse and the tabs below. The page is all the rest. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun AppleShell(s: ShellState, page: @Composable () -> Unit) {
    val p = Triage.palette
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    BoxWithConstraints(Modifier.fillMaxSize().ground(p.bg)) {
        val side = maxWidth >= 600.dp && s.tabs.isNotEmpty()
        Row(Modifier.fillMaxSize()) {
            if (side) SideBar(s)
            Column(Modifier.weight(1f).fillMaxHeight().imePadding()) {
                TopRow(s, !side)
                Box(Modifier.weight(1f).fillMaxWidth().let { if (side) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                    Box(Modifier.align(Alignment.TopCenter).widthIn(max = 1040.dp).fillMaxSize()) { page() }
                    // what scrolls under the floating pieces fades into the page
                    if (!s.pinned && s.route != "remote") Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(36.dp).background(Brush.verticalGradient(listOf(p.bg.copy(alpha = 0f), p.bg))))
                    s.status?.let { AppleNote(it, null, Modifier.align(Alignment.TopCenter).padding(top = 4.dp)) {} }
                }
                s.banner?.let { b -> AppleNote(b.text, b.act, Modifier.padding(horizontal = 21.dp).padding(bottom = 8.dp).fillMaxWidth(), b.run) }
                if (!side && !WindowInsets.isImeVisible) {
                    if (!s.pulseInPage) Box(Modifier.padding(horizontal = 21.dp).padding(bottom = 8.dp)) { Accessory(s.heart, s.computer?.name, s.openHeart) }
                    if (s.tabs.isNotEmpty()) TabBar(s) else Spacer(Modifier.navigationBarsPadding())
                }
            }
        }
    }
}

@Composable
private fun TopRow(s: ShellState, nameHere: Boolean) {
    val p = Triage.palette
    val right: @Composable () -> Unit = { if (s.actions != null || s.computer != null || s.help != null) Row(Modifier.floating(Capsule), verticalAlignment = Alignment.CenterVertically) {
        s.actions?.invoke(this)
        if (s.computer != null && s.here != null) AlertsButton(s, badge = { Badge(it) }) { Icon(Icons.Outlined.Notifications, null, Modifier.size(24.dp), tint = p.text) }
        if (s.computer != null || s.help != null) HelpButton(s) { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, Modifier.size(24.dp), tint = p.text) }
    } }
    Row(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp).padding(top = 6.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (s.back != null) {
            Pill(s.back, Modifier.semantics { contentDescription = "Back" }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, null, Modifier.size(22.dp), tint = p.text) }
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, horizontalAlignment = Alignment.CenterHorizontally) {
                Text(s.title, style = MaterialTheme.typography.titleMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                s.about?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        } else if (s.computer != null && nameHere) Box(Modifier.weight(1f)) { Machine(s.computer) } else Text(if (s.computer == null) s.title else "", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = p.text)
        right()
    }
}

/** The computer in glass, with its light. */
@Composable
private fun Machine(c: ComputerFace, modifier: Modifier = Modifier) {
    val p = Triage.palette; val g = glass
    Row(modifier.then(c.swipe).floating(Capsule).clip(Capsule).clickable(role = Role.Button, onClick = c.open).semantics(mergeDescendants = true) { contentDescription = c.said }.heightIn(min = 44.dp).padding(horizontal = 15.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(9.dp).let { if (c.up) it.background(p.good, CircleShape) else it.border(1.75.dp, g.mark, CircleShape) })
        Text(c.name, Modifier.padding(horizontal = 9.dp).weight(1f, fill = false), style = MaterialTheme.typography.titleMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (c.count > 1) Row(Modifier.padding(end = 7.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) { for (i in 0 until c.count) Box(Modifier.size(5.dp).background(if (i == c.at) p.text else g.mark.copy(alpha = 0.5f), CircleShape)) }
        Icon(Icons.Filled.ExpandMore, null, Modifier.size(16.dp), tint = p.secondary)
    }
}

@Composable
private fun Badge(n: Int) = Box(Modifier.heightIn(min = 18.dp).widthIn(min = 18.dp).background(Color(0xFFE5142B), CircleShape).padding(horizontal = 5.dp), contentAlignment = Alignment.Center) { Text(if (n > 9) "9+" else "$n", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold, color = Color.White, maxLines = 1) }

/** The pulse as a small live player: on every page but the ones that show it large. */
@Composable
internal fun Accessory(h: HeartNow, name: String?, open: () -> Unit) {
    val p = Triage.palette; val large = LocalDensity.current.fontScale > 1.3f
    Row(Modifier.floating(Capsule).clip(Capsule).clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open).fillMaxWidth().heightIn(min = 50.dp).padding(start = 10.dp, end = 18.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        if (!large) Art("apple", "icons/appmark.png", Modifier.size(30.dp))
        Column(Modifier.widthIn(max = 130.dp)) {
            Text(h.word, style = MaterialTheme.typography.titleSmall, color = p.text, maxLines = 1)
            if (name != null && !large) Text(name, style = MaterialTheme.typography.labelSmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        PulseButton(h, Modifier.weight(1f).height(32.dp).feather(glass.fill), open = open)
        h.number?.let { Text(buildAnnotatedString { append("$it"); pushStyle(SpanStyle(fontSize = 13.sp, color = p.secondary)); append(" bpm"); pop() }, style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum"), color = p.text, maxLines = 1) }
    }
}

@Composable
private fun TabBar(s: ShellState) {
    val p = Triage.palette; val under = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    Row(Modifier.padding(start = 21.dp, end = 21.dp, bottom = maxOf(16.dp, under + 2.dp)).fillMaxWidth().floating(Capsule).padding(4.dp).selectableGroup()) {
        for (t in s.tabs) {
            val on = s.under == t
            Column(Modifier.weight(1f).height(54.dp).clip(Capsule).background(if (on) glass.picked else Color.Transparent).selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }, Arrangement.Center, Alignment.CenterHorizontally) {
                val ink = if (on) p.good else p.text
                // filled on every tab; the color says which
                Icon(t.icon, null, Modifier.size(26.dp), tint = ink, name = t.route, chosen = true)
                TabWord(t.title, MaterialTheme.typography.labelSmall.copy(fontSize = 11.sp, fontWeight = FontWeight.SemiBold), ink)
            }
        }
    }
}

/** From a small tablet up: the sidebar floats 8 off the edge, with the pulse at its foot. */
@Composable
private fun SideBar(s: ShellState) {
    val p = Triage.palette
    Column(Modifier.fillMaxHeight().statusBarsPadding().navigationBarsPadding().padding(8.dp).width(220.dp).floating(RoundedCornerShape(26.dp)).padding(10.dp).selectableGroup(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        s.computer?.let { Machine(it, Modifier.padding(bottom = 10.dp)) }
        for (t in s.tabs) {
            if (t.route == "settings") Spacer(Modifier.weight(1f))
            val on = s.under == t
            Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(if (on) glass.picked else Color.Transparent).selectable(on, remember { MutableInteractionSource() }, null, role = Role.Tab) { s.go(t) }.heightIn(min = 46.dp).padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(t.icon, null, Modifier.size(22.dp), tint = if (on) p.good else p.text, name = t.route, chosen = on)
                Text(t.title, style = MaterialTheme.typography.bodyLarge, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal, color = p.text, maxLines = 1)
            }
        }
        if (!s.pulseInPage) Column(Modifier.padding(top = 8.dp).fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(glass.search).clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(12.dp)) {
            PulseButton(s.heart, Modifier.fillMaxWidth().height(32.dp).ownLayer(), open = s.openHeart); HeartWord(s.heart)
        }
    }
}
