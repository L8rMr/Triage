package com.alenlvovich.triage.ui.skin

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.heart.HeartHaptics
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.nav.Pane
import com.alenlvovich.triage.ui.theme.Triage

/** The heart right now, for wherever a skin shows it. */
class HeartNow(val bpm: Double?, val live: Boolean) {
    /** "Calm", "Busy", "Working hard"; what's missing when there's no live reading. */
    val word get() = if (bpm == null) "Listening…" else if (!live) "Not connected" else HomeText.pulse(bpm)
    val number get() = if (bpm == null || !live) null else Math.round(bpm).toInt()
    val said get() = number?.let { "Heart, $it beats per minute, ${word.lowercase()}" } ?: if (bpm == null) "Waiting for the first reading" else "Not connected. No live reading."
}

@Composable
fun rememberHeart(): HeartNow {
    val link by Core.repo.link.collectAsState()
    val v by link.vitals.collectAsState()
    val phase by link.phase.collectAsState()
    val again by link.reconnecting.collectAsState()
    return HeartNow(v?.bpm, v != null && !again && phase == Phase.Ready)
}

/**
 * The pulse as a button, any size: tap for Heart. With "Feel the Pulse" on, hold it to feel each beat. A skin places it
 * and sizes it; its line is the skin's [Skin.pulse]. [open] null: only a picture (Heart itself).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PulseButton(h: HeartNow, modifier: Modifier, place: PulsePlace = PulsePlace.Small, open: (() -> Unit)?) {
    val p = Triage.palette
    val view = LocalView.current
    val feel = rememberExtra("feel")
    val touch = remember { MutableInteractionSource() }
    var held by remember { mutableStateOf(false) }
    LaunchedEffect(touch) { touch.interactions.collect { if (it is PressInteraction.Release || it is PressInteraction.Cancel) held = false } }
    val m = if (open == null) Modifier else Modifier.combinedClickable(touch, null, role = Role.Button, onClickLabel = "Open Heart",
        onLongClickLabel = if (feel) "Feel the pulse" else null, onLongClick = if (feel && h.live) ({ held = true; h.bpm?.let { HeartHaptics.beat(view, it) } }) else null, onClick = open)
    EcgView(h.bpm ?: 60.0, if (h.live) pulseColor(h.bpm ?: 60.0) else p.secondary, modifier.then(m), flat = !h.live, haptics = held, plain = place == PulsePlace.Page, small = place == PulsePlace.Small, said = h.said)
}

/** Is an extra switched on? Only ever true for the skin that has it. */
@Composable
fun rememberExtra(id: String): Boolean {
    val e = LocalSkin.current.extras.firstOrNull { it.id == id } ?: return false
    val off by Core.theme.extras.collectAsState()
    return off[e.key] ?: e.first
}

/** The computer in the top bar: its name, whether it's live, and [open] for its volume, sleep, and the others. */
class ComputerFace(val name: String, val up: Boolean, /** How many computers are connected, and which this is. */ val count: Int, val at: Int, /** Put on whatever shows the name: a sideways swipe flips computers. */ val swipe: Modifier, val open: () -> Unit) {
    val said get() = "$name, ${if (up) "connected" else "reconnecting"}. Volume, sleep, and your other computers"
}

/** A strip the whole app shows, with one button (the sample computer). */
class ShellBanner(val text: String, val act: String, val run: () -> Unit)

/** Everything a shell needs. Navigation, Back, and TalkBack are the app's own; the skin only decides what they look like. */
class ShellState(
    /** Home, Files, Remote, Tools, and Settings, in this order; empty when this is only the phone's own files. */
    val tabs: List<Pane>,
    /** The tab page on screen, or null on a page opened from one. */
    val here: Pane?,
    /** The tab [here] belongs to: keep it lit on the pages under it. */
    val under: Pane?,
    val route: String,
    /** The page's name: "Tools", "Disk Map". */
    val title: String,
    /** Whose page it is ("MacBook Pro", "This phone"), under the title; null where it would only repeat. */
    val about: String?,
    val go: (Pane) -> Unit,
    /** Null on a tab. The system's own Back works everywhere. */
    val back: (() -> Unit)?,
    val computer: ComputerFace?,
    val alerts: Int,
    val openAlerts: () -> Unit,
    /** This page in a sentence or two. */
    val help: String?,
    val openHelp: () -> Unit,
    /** Buttons this page wants in the bar (sort, scan again). */
    val actions: (@Composable RowScope.() -> Unit)?,
    val heart: HeartNow,
    val openHeart: () -> Unit,
    /** Edge to edge, nothing around it: Remote in full screen. Show only the page. */
    val full: Boolean,
    /** The page has its own button at the bottom: don't fade or cover it. */
    val pinned: Boolean,
    val banner: ShellBanner?,
    /** "Reconnecting to MacBook Pro…" */
    val status: String?,
) {
    /** Pages that show the pulse themselves. */
    val pulseInPage get() = route == "home" || route == "heart" || route == "remote" || computer == null
}

/** Alerts, with how many are waiting: the same button in every shell. [icon]: size it, tint it. */
@Composable
fun AlertsButton(s: ShellState, modifier: Modifier = Modifier, badge: @Composable (Int) -> Unit = { CountBadge(it) }, icon: @Composable () -> Unit = { Icon(Icons.Outlined.Notifications, null, tint = Triage.palette.text) }) {
    IconButton(s.openAlerts, modifier.semantics { contentDescription = if (s.alerts > 0) "Alerts, ${s.alerts} waiting" else "Alerts" }) {
        Box { icon(); if (s.alerts > 0) Box(Modifier.align(Alignment.TopEnd).offset(7.dp, (-5).dp)) { badge(s.alerts) } }
    }
}

/** Help: this page in a sentence, and the way to all of it. */
@Composable
fun HelpButton(s: ShellState, modifier: Modifier = Modifier, icon: @Composable () -> Unit = { Icon(Icons.AutoMirrored.Outlined.HelpOutline, null, tint = Triage.palette.text) }) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton({ if (s.help == null) s.openHelp() else open = true }, modifier.semantics { contentDescription = "Help" }) { icon() }
        DropdownMenu(open, { open = false }) {
            Text(s.help ?: "", Modifier.widthIn(max = 300.dp).padding(horizontal = 16.dp, vertical = 8.dp), style = MaterialTheme.typography.bodyMedium, color = Triage.palette.text)
            if (s.computer != null) HorizontalDivider()
            if (s.computer != null) DropdownMenuItem(text = { Text("How to use Triage") }, onClick = { open = false; s.openHelp() })
        }
    }
}
