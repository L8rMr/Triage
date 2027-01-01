package com.alenlvovich.triage.ui.skins.phosphor

import androidx.compose.foundation.background
import com.alenlvovich.triage.ui.theme.ground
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
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.skin.AlertsButton
import com.alenlvovich.triage.ui.skin.ComputerFace
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HelpButton
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.ShellState
import com.alenlvovich.triage.ui.skin.rememberExtra

/** The computer, the pulse, Alerts, and Help are keys on top; the five pages are keys at the bottom, on any screen. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PhosphorShell(s: ShellState, page: @Composable () -> Unit) {
    if (s.full) { Box(Modifier.fillMaxSize()) { page() }; return }
    val scan = rememberExtra(SCAN)
    val clear = s.route == "remote" || s.route == "pdf"         // your real screen, and a real page, have no scan lines over them
    BoxWithConstraints(Modifier.fillMaxSize().ground(Glass)) {
        val low = maxHeight < 480.dp && s.tabs.isNotEmpty()     // a phone on its side: the keys go down the side
        CompositionLocalProvider(LocalScanned provides true) {
            Row(Modifier.fillMaxSize().imePadding().scanLines(scan && !clear)) {
                if (low) Column(Modifier.fillMaxHeight().scanLines(scan && clear).statusBarsPadding().navigationBarsPadding().width(100.dp).padding(start = 8.dp, top = 2.dp, bottom = 6.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (t in s.tabs) PageKey(s, t, Modifier.weight(1f).fillMaxWidth(), icon = false)
                }
                Column(Modifier.weight(1f).fillMaxHeight()) {
                    Column(Modifier.scanLines(scan && clear)) { Top(s); if (!low || s.here == null) Name(s) }
                    Box(Modifier.weight(1f).fillMaxWidth().let { if (low || s.tabs.isEmpty()) it else it.consumeWindowInsets(WindowInsets.navigationBars) }) {
                        page()
                        s.status?.let { Text(" $it ", Modifier.align(Alignment.TopCenter).background(Normal), color = Glass, style = MaterialTheme.typography.bodyLarge.copy(shadow = null)) }
                    }
                    s.banner?.let { b ->
                        Box(Modifier.padding(horizontal = 8.dp).fillMaxWidth().height(2.dp).background(Quarter))
                        Row(Modifier.fillMaxWidth().padding(start = 15.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(b.text, Modifier.weight(1f), color = Half, style = MaterialTheme.typography.bodyLarge)
                            Bracket(b.run) { Text(b.act) }
                        }
                    }
                    if (!low && s.tabs.isNotEmpty() && !WindowInsets.isImeVisible) PageKeys(s, Modifier.scanLines(scan && clear))
                }
            }
        }
    }
}

@Composable
private fun Top(s: ShellState) = Row(Modifier.fillMaxWidth().statusBarsPadding().padding(start = 8.dp, end = 8.dp, top = 2.dp, bottom = 6.dp).heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    val back = s.back; val c = s.computer
    if (back != null) KeyCap(back, Modifier.size(50.dp, 44.dp).semantics { contentDescription = "Back" }, edge = Half) { Text("<", Modifier.clearAndSetSemantics {}) }
    else if (c != null) ComputerKey(c, Modifier.widthIn(max = 172.dp))
    if (s.pulseInPage) Spacer(Modifier.weight(1f)) else BeatStrip(s.heart, Modifier.weight(1f), s.openHeart, stacked = true)
    CompositionLocalProvider(LocalKeys provides Keys.Plain, LocalContentColor provides Normal) { s.actions?.invoke(this) }
    if (c != null && s.here != null) CompositionLocalProvider(LocalKeys provides if (s.alerts > 0) Keys.Lit else Keys.Plain) {
        AlertsButton(s, Modifier.size(50.dp, 44.dp), badge = {}) {
            // with something waiting the key is lit, and says how many
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.Notifications, null, Modifier.size(24.dp), tint = LocalContentColor.current)
                if (s.alerts > 0) Text(if (s.alerts > 9) "9" else "${s.alerts}", Modifier.clearAndSetSemantics {}, color = LocalContentColor.current)
            }
        }
    }
    if (c != null || s.help != null) CompositionLocalProvider(LocalKeys provides Keys.Plain) { HelpButton(s, Modifier.size(42.dp, 44.dp)) { Text("?", Modifier.clearAndSetSemantics {}, color = LocalContentColor.current) } }
}

@Composable
private fun ComputerKey(c: ComputerFace, modifier: Modifier) = KeyCap(c.open, modifier.then(c.swipe).height(44.dp).semantics { contentDescription = c.said }, edge = Half) {
    Text(buildAnnotatedString {
        if (!c.up) withStyle(SpanStyle(color = Bold)) { append("! ") }
        append(c.name)
        if (c.count > 1) withStyle(SpanStyle(color = Half)) { append(" ${c.at + 1}/${c.count}") }
    }, Modifier.weight(1f, fill = false).clearAndSetSemantics {}, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
    Tri(true, modifier = Modifier.padding(start = 10.dp))
}

/** The page's own name: twice the size where it fits, and whose page it is beside it. Tools has a field in that place, and Home a sentence. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Name(s: ShellState) {
    if (s.route == "home" || s.route == "tools" || s.title.isEmpty()) return
    BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = 15.dp)) {
        val cell = with(LocalDensity.current) { MaterialTheme.typography.headlineLarge.fontSize.toDp() * 0.4f }
        val fits = s.title.length * cell.value <= maxWidth.value
        FlowRow(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
            Text(s.title, Modifier.semantics { heading() }, color = Bold, style = if (fits) MaterialTheme.typography.headlineLarge else MaterialTheme.typography.bodyLarge, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (s.here == null) s.about?.let { Text(it, Modifier.align(Alignment.Bottom).padding(bottom = if (fits) 5.dp else 0.dp), color = Half, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
    }
}

/** The number, bright, and its word. [stacked]: one over the other. */
@Composable
internal fun BeatWords(h: HeartNow, modifier: Modifier = Modifier, stacked: Boolean = false) {
    val number = h.number?.toString()
    val style = MaterialTheme.typography.bodyLarge
    if (stacked && number != null) Column(modifier) {
        val tight = style.copy(lineHeight = style.lineHeight * 0.84f)
        Text(number, color = Bold, style = tight, maxLines = 1); Text(h.word, color = Half, style = tight, maxLines = 1, softWrap = false)
    } else Text(buildAnnotatedString { number?.let { withStyle(SpanStyle(color = Bold)) { append("$it ") } }; append(h.word) }, modifier, color = Half, style = style, maxLines = 1, softWrap = false)
}

/** The pulse in a line of its own height, with what it says beside it, or under it when the word is long. */
@Composable
internal fun BeatStrip(h: HeartNow, modifier: Modifier, open: () -> Unit, stacked: Boolean = false) {
    if (stacked && h.word.length > 5) Column(modifier.height(44.dp)) {
        Row(Modifier.weight(1f)) {
            PulseButton(h, Modifier.weight(1f).fillMaxHeight().graphicsLayer(), open = open)
            h.number?.let { Text("$it", Modifier.padding(start = 6.dp), color = Bold, style = MaterialTheme.typography.bodyLarge.let { t -> t.copy(lineHeight = t.lineHeight * 0.84f) }, maxLines = 1) }
        }
        Text(h.word, color = Half, style = MaterialTheme.typography.bodyLarge.let { t -> t.copy(lineHeight = t.lineHeight * 0.84f) }, maxLines = 1, softWrap = false)
    } else Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        PulseButton(h, Modifier.weight(1f).height(44.dp).graphicsLayer(), PulsePlace.Small, open)
        BeatWords(h, stacked = stacked)
    }
}

private val Pane.wide get() = when (this) { Pane.Home -> 66f; Pane.Files, Pane.Tools -> 70f; Pane.Remote -> 78f; else -> 90f }

@Composable
private fun PageKeys(s: ShellState, modifier: Modifier) = Row(modifier.fillMaxWidth().navigationBarsPadding().padding(start = 8.dp, end = 8.dp, top = 8.dp, bottom = 4.dp).selectableGroup(), Arrangement.Center) {
    Row(Modifier.widthIn(max = 640.dp).fillMaxWidth(), Arrangement.spacedBy(2.dp)) { for (t in s.tabs) PageKey(s, t, Modifier.weight(t.wide).height(56.dp)) }
}

/** Five words have to fit side by side, so these stay the regular size: the picture over each one helps. */
@Composable
private fun PageKey(s: ShellState, t: Pane, modifier: Modifier, icon: Boolean = true) {
    val on = s.under == t; val d = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1f))) {
        KeyCap({ s.go(t) }, modifier, lit = on, edge = Half, role = Role.Tab, chosen = on, side = 0.dp) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                if (icon) Icon(t.icon, null, Modifier.size(24.dp), tint = LocalContentColor.current, name = t.route)
                Text(t.title, maxLines = 1, softWrap = false)
            }
        }
    }
}
