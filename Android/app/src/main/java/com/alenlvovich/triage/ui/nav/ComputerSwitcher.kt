package com.alenlvovich.triage.ui.nav

import com.alenlvovich.triage.core.link.Computers
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.alenlvovich.triage.MainActivity
import com.alenlvovich.triage.R
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Card
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.WolTarget
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress

/** Where a computer stands right now, for its card and its dot. */
private enum class Reach(val label: String) {
    Connected("Connected"), Connecting("Connecting…"), Here("On this Wi-Fi"), Away("Reachable from anywhere"), Home("Reachable at home only"), Unknown("Not seen yet")
}

/**
 * The title-bar computer switcher. Tap: a sheet of cards, one per computer, with its pulse and how it'll connect.
 * Swipe left or right on the name: flip between the computers that are connected, like switching apps.
 * Long-press a card: rename it on this phone, open it first, move it, wake it, or forget it.
 */
@Composable
fun ComputerMenu(link: MacLink, onPairAnother: () -> Unit) {
    val p = Triage.palette
    val haptic = LocalHapticFeedback.current
    var open by remember { mutableStateOf(false) }
    val name by link.macName.collectAsState()
    val nicks by Core.links.computers.nicks.collectAsState()
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    val vt by link.vitals.collectAsState()
    val phase by link.phase.collectAsState()
    val again by link.reconnecting.collectAsState()
    val route by link.route.collectAsState()
    val live = Core.links.live
    val up = phase == com.alenlvovich.triage.core.link.Phase.Ready && !again
    var drag by remember { mutableFloatStateOf(0f) }
    val shift by animateFloatAsState(drag, label = "swipe")
    Row(
        Modifier
            .graphicsLayer { translationX = shift; alpha = 1f - (kotlin.math.abs(shift) / 400f).coerceIn(0f, 0.5f) }
            .pointerInput(live.size) {
                if (live.size < 2) return@pointerInput
                detectHorizontalDragGestures(
                    onDragEnd = {
                        val l = Core.links.live
                        val i = l.indexOf(Core.links.active.value)
                        if (kotlin.math.abs(drag) > 80 && i >= 0) {
                            val next = l[(i + (if (drag < 0) 1 else -1) + l.size) % l.size]
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            Core.links.select(next)
                        }
                        drag = 0f
                    },
                    onDragCancel = { drag = 0f },
                ) { _, dx -> drag = (drag + dx).coerceIn(-160f, 160f) }
            },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TextButton(onClick = { open = true }, Modifier.semantics { contentDescription = "Connected to $name. Switch computer" }) {
            // live or not, at a glance
            Box(Modifier.size(8.dp).background(if (up) p.good else p.heat, CircleShape))
            Spacer(Modifier.width(6.dp))
            Icon(if (link.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, tint = p.accent)
            Spacer(Modifier.width(6.dp))
            Text(nicks[name] ?: Computers.pretty(name), color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
            vt?.let { Spacer(Modifier.width(6.dp)); Text("${it.bpm.toInt()}", color = pulseColor(it.bpm), fontWeight = FontWeight.SemiBold) }
            // how it's connected
            val via = if (!up) "Reconnecting" else if (route.isEmpty()) "" else if (route.startsWith("Internet")) "Internet" else "Wi-Fi"
            if (via.isNotEmpty()) { Spacer(Modifier.width(6.dp)); Text(via, style = MaterialTheme.typography.labelMedium, color = p.secondary, maxLines = 1) }
            Spacer(Modifier.width(4.dp)); Icon(Icons.Filled.UnfoldMore, null, Modifier.size(16.dp), tint = p.secondary)
        }
        // little dots: which of the connected computers is on screen (swipe to change)
        if (live.size > 1) Row(horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            for (l in live) Box(Modifier.size(5.dp).background(if (l === link) p.accent else p.secondary.copy(alpha = 0.35f), CircleShape))
        }
    }
    if (open) ComputerSheet(onDismiss = { open = false }, onPairAnother = { open = false; onPairAnother() })
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ComputerSheet(onDismiss: () -> Unit, onPairAnother: () -> Unit) {
    val p = Triage.palette
    val used by Core.links.computers.all.collectAsState()
    val cards by Core.links.cards.all.collectAsState()
    val found by Core.discovery.found.collectAsState()
    @Suppress("UNUSED_VARIABLE") val order by Core.links.computers.order.collectAsState()
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    val names = (used.map { it.name } + Core.links.live.map { it.macName.value } + found.map { it.name } + cards.map { it.name }).filter { it.isNotEmpty() }.distinct()
    val sorted = Core.links.computers.sorted(names)
    ModalBottomSheet(onDismissRequest = onDismiss, containerColor = p.bg) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Your computers", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = p.text)
            Text("Tap to switch. Long-press for more. Swipe the name at the top to flip between connected ones.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
            Spacer(Modifier.height(4.dp))
            for (n in sorted) ComputerCard(n, cards.firstOrNull { it.name == n }, here = found.any { it.name == n }, all = sorted, onPicked = onDismiss)
            TextButton(onClick = onPairAnother) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(6.dp)); Text("Pair another computer") }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ComputerCard(name: String, card: Card?, here: Boolean, all: List<String>, onPicked: () -> Unit) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val nicks by Core.links.computers.nicks.collectAsState()
    val def by Core.links.computers.default.collectAsState()
    val found by Core.discovery.found.collectAsState()
    val l = Core.links.link(name)
    val active by Core.links.active.collectAsState()
    val phase = l?.phase?.collectAsState()?.value
    val vt = l?.vitals?.collectAsState()?.value
    val isPC = (card?.os ?: Core.links.computers.os(name) ?: found.firstOrNull { it.name == name }?.let { if (it.isPC) "windows" else "mac" }) == "windows"
    val reach = when {
        phase == Phase.Ready -> Reach.Connected
        phase != null && phase != Phase.Idle && phase !is Phase.Failed -> Reach.Connecting
        here -> Reach.Here
        card?.reachableAway == true -> Reach.Away
        card != null -> Reach.Home
        else -> Reach.Unknown
    }
    val dot = when (reach) { Reach.Connected, Reach.Here -> p.good; Reach.Away, Reach.Connecting -> p.accent; else -> p.secondary }
    var menu by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf(false) }
    var forgetting by remember { mutableStateOf(false) }
    val on = l != null && l === active
    Box {
        Column(
            Modifier.fillMaxWidth()
                .background(if (on) p.accent.copy(alpha = 0.10f) else p.card, RoundedCornerShape(16.dp))
                .border(1.dp, if (on) p.accent.copy(alpha = 0.5f) else p.stroke, RoundedCornerShape(16.dp))
                .combinedClickable(
                    onClick = { onPicked(); Core.links.switchTo(name, found) },
                    onLongClick = { haptic.performHapticFeedback(HapticFeedbackType.LongPress); menu = true },
                )
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(if (isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, tint = if (on) p.accent else p.text)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(nicks[name] ?: Computers.pretty(name), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (def == name) { Spacer(Modifier.width(6.dp)); Icon(Icons.Filled.Star, "Opens first", Modifier.size(14.dp), tint = p.accent) }
                    }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(7.dp).background(dot, CircleShape))
                        Spacer(Modifier.width(6.dp))
                        Text(reach.label + (if (nicks[name] != null) " · $name" else "") + " · " + (if (isPC) "PC" else "Mac"),
                            style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
                vt?.let { Text("${it.bpm.toInt()} bpm", color = pulseColor(it.bpm), fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.titleSmall) }
            }
            // its vital signs, small: processor and memory
            vt?.let { v ->
                Meter("Processor", (v.cpu / 100.0).toFloat(), p.accent)
                if (v.memTotal > 0) Meter("Memory", (v.memUsed / v.memTotal).toFloat(), p.heat)
            }
        }
        DropdownMenu(menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text("Rename on this phone") }, onClick = { menu = false; renaming = true })
            DropdownMenuItem(text = { Text(if (def == name) "Don't open first" else "Open this one first") },
                onClick = { menu = false; Core.links.computers.setDefault(if (def == name) null else name) })
            if (all.indexOf(name) > 0) DropdownMenuItem(text = { Text("Move up") }, onClick = { menu = false; Core.links.computers.move(name, all, -1) })
            if (all.indexOf(name) in 0 until all.size - 1) DropdownMenuItem(text = { Text("Move down") }, onClick = { menu = false; Core.links.computers.move(name, all, 1) })
            if (card?.wol?.isNotEmpty() == true && reach != Reach.Connected)
                DropdownMenuItem(text = { Text("Wake it up") }, leadingIcon = { Icon(Icons.Filled.PowerSettingsNew, null) },
                    onClick = { menu = false; scope.launch { Toast.makeText(ctx, wake(name, card.wol), Toast.LENGTH_LONG).show() } })
            DropdownMenuItem(text = { Text("Forget…", color = p.heat) }, onClick = { menu = false; forgetting = true })
        }
    }
    if (renaming) {
        var t by remember { mutableStateOf(nicks[name] ?: Computers.pretty(name)) }
        AlertDialog(onDismissRequest = { renaming = false },
            title = { Text("Rename on this phone") },
            text = { Column { Text("Only this phone sees it. The computer keeps its own name.", style = MaterialTheme.typography.bodySmall, color = p.secondary); Spacer(Modifier.height(8.dp)); OutlinedTextField(t, { t = it }, singleLine = true) } },
            confirmButton = { TextButton(onClick = { Core.links.computers.setNick(name, t); renaming = false; Shortcuts.update(ctx) }) { Text("Save") } },
            dismissButton = { TextButton(onClick = { Core.links.computers.setNick(name, null); renaming = false; Shortcuts.update(ctx) }) { Text("Use its own name") } })
    }
    if (forgetting) {
        AlertDialog(onDismissRequest = { forgetting = false },
            title = { Text("Forget ${nicks[name] ?: Computers.pretty(name)}?") },
            text = { Text("This phone forgets how to reach it and its pairing. To use it again, pair it again from the computer.") },
            confirmButton = {
                TextButton(onClick = {
                    forgetting = false
                    Core.links.link(name)?.forget() ?: Core.links.forgetEverything(name, null)
                    Shortcuts.update(ctx)
                }) { Text("Forget", color = p.heat) }
            },
            dismissButton = { TextButton(onClick = { forgetting = false }) { Text("Cancel") } })
    }
}

@Composable
private fun Meter(label: String, f: Float, c: Color) {
    val p = Triage.palette
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.labelSmall, color = p.secondary, modifier = Modifier.width(72.dp))
        LinearProgressIndicator(progress = { f.coerceIn(0f, 1f) }, Modifier.weight(1f).height(4.dp), color = c, trackColor = c.copy(alpha = 0.15f))
        Text("${(f * 100).toInt().coerceIn(0, 100)}%", style = MaterialTheme.typography.labelSmall, color = p.secondary, modifier = Modifier.padding(start = 8.dp).width(36.dp))
    }
}

/**
 * Wake a sleeping computer: the "magic packet" from this phone when it's on the home Wi-Fi, and through any other
 * connected computer (which can be home while the phone isn't). Windows wakes most reliably on a wired card with
 * "Wake on Magic Packet" on; a Mac needs "Wake for network access".
 */
private suspend fun wake(name: String, targets: List<WolTarget>): String {
    var direct = false
    if (Core.net.onWiFi) withContext(Dispatchers.IO) {
        for (t in targets) if (WakeOnLan.send(t.mac, t.bcast)) direct = true
    }
    val helper = Core.links.live.firstOrNull { it.macName.value != name && it.phase.value == Phase.Ready }
    var relayed = false
    if (helper != null) for (t in targets) runCatching {
        helper.call("wake", buildJsonObject { put("mac", t.mac); t.bcast?.let { put("bcast", it) }; put("name", name) })
        relayed = true
    }
    return when {
        direct || relayed -> "Sent the wake-up to $name${if (relayed) " (through ${helper!!.macName.value})" else ""}. Give it 20 seconds, then tap it."
        else -> "Wake works from $name's Wi-Fi, or through another computer that's on there."
    }
}

object WakeOnLan {
    /** Six 0xFF, then the address sixteen times, to the network broadcast and 255.255.255.255, ports 9 and 7. */
    fun send(mac: String, bcast: String?): Boolean {
        val hex = mac.replace(":", "").replace("-", "")
        if (hex.length != 12) return false
        val m = ByteArray(6) { hex.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
        val pkt = ByteArray(102) { if (it < 6) 0xFF.toByte() else m[(it - 6) % 6] }
        return runCatching {
            DatagramSocket().use { s ->
                s.broadcast = true
                for (to in listOfNotNull(bcast, "255.255.255.255")) for (port in listOf(9, 7)) repeat(3) {
                    s.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName(to), port))
                }
            }
            true
        }.getOrDefault(false)
    }
}

/** Long-press Triage's icon: "Open Lich", "Open MacBook"… straight to that computer. */
object Shortcuts {
    const val ACTION = "com.alenlvovich.triage.OPEN_COMPUTER"
    const val EXTRA = "computer"
    const val TOKEN = "token"

    /** A random value only this install knows, carried by its own shortcuts: another app can send the same action
     *  (the activity is open to the launcher), but not this, so it can't switch your computer for you. */
    fun token(ctx: Context): String {
        val p = ctx.getSharedPreferences("shortcuts", Context.MODE_PRIVATE)
        return p.getString("token", null) ?: java.util.UUID.randomUUID().toString().also { p.edit().putString("token", it).apply() }
    }

    fun update(ctx: Context) {
        val c = Core.links.computers
        val names = c.sorted(c.all.value.map { it.name }).take(4)
        val list = names.mapIndexed { i, n ->
            val pc = c.os(n) == "windows"
            ShortcutInfoCompat.Builder(ctx, "computer-$n")
                .setShortLabel(c.display(n).take(24))
                .setLongLabel("Open ${c.display(n)}".take(40))
                .setIcon(IconCompat.createWithResource(ctx, if (pc) R.drawable.ic_shortcut_pc else R.drawable.ic_shortcut_mac))
                .setIntent(Intent(ctx, MainActivity::class.java).setAction(ACTION).putExtra(EXTRA, n).putExtra(TOKEN, token(ctx)).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))
                .setRank(i)
                .build()
        }
        runCatching { ShortcutManagerCompat.setDynamicShortcuts(ctx, list) }
    }
}

/** Home: with more than one computer connected, a chip each with its live pulse. Tap one to put it on screen. */
@Composable
fun HeartbeatChips() {
    val p = Triage.palette
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    val active by Core.links.active.collectAsState()
    val nicks by Core.links.computers.nicks.collectAsState()
    val live = Core.links.live
    if (live.size < 2) return
    Row(Modifier.padding(top = 8.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (l in live) {
            val n by l.macName.collectAsState()
            val vt by l.vitals.collectAsState()
            val on = l === active
            Row(
                Modifier.background(if (on) p.accent.copy(alpha = 0.14f) else p.card, RoundedCornerShape(50))
                    .border(1.dp, if (on) p.accent.copy(alpha = 0.6f) else p.stroke, RoundedCornerShape(50))
                    .clickable { Core.links.select(l) }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Icon(if (l.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, Modifier.size(14.dp), tint = if (on) p.accent else p.secondary)
                Text(nicks[n] ?: Computers.pretty(n), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1)
                vt?.let { Text("${it.bpm.toInt()}", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold, color = pulseColor(it.bpm)) }
            }
        }
    }
}
