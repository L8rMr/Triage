package com.alenlvovich.triage.feature.remote

import android.view.HapticFeedbackConstants
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.HelpOutline
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.AddBox
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.CropFree
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.FilterNone
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SelectAll
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive

// MARK: - A one-tap switch

data class SegOption(val id: String, val icon: ImageVector, val title: String, val spoken: String? = null, val hint: String? = null)

/**
 * Two or three ways of doing one thing, side by side: tap the one you want. Each part is at least 44 dp, speaks its
 * name, and says which one is on. White on the dark deck in every theme (an accent color can vanish on System 7).
 */
@Composable
fun Segments(name: String, options: List<SegOption>, selection: String, titles: Boolean = true, icons: Boolean = true, changed: (String) -> Unit) {
    val view = LocalView.current
    Row(
        Modifier.background(Color.White.copy(alpha = 0.1f), RoundedCornerShape(50)).padding(2.dp)
            .semantics { contentDescription = name },
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        for (o in options) {
            val on = selection == o.id
            Row(
                Modifier.sizeIn(minWidth = 44.dp, minHeight = 44.dp)
                    .background(if (on) Color.White else Color.Transparent, RoundedCornerShape(50))
                    .clickable { if (!on) { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK); changed(o.id) } }
                    .semantics { contentDescription = o.spoken ?: o.title; selected = on; role = Role.Tab; o.hint?.let { stateDescription = it } }
                    .padding(horizontal = if (titles) 10.dp else 0.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center,
            ) {
                if (icons) Icon(o.icon, null, Modifier.size(18.dp), tint = if (on) Color.Black else Color.White)
                if (titles) {
                    if (icons) Spacer(Modifier.width(5.dp))
                    Text(o.title, color = if (on) Color.Black else Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                }
            }
        }
    }
}

// MARK: - Every connected computer (Switcher.swift's ComputerStrip)

/** Every computer the phone is connected to, each with its live pulse. Tap one to put it on screen. Only shows with more than one. */
@Composable
fun ComputerStrip(modifier: Modifier = Modifier, tight: Boolean = false) {
    @Suppress("UNUSED_VARIABLE") val v by Core.links.version.collectAsState()
    val active by Core.links.active.collectAsState()
    val live = Core.links.live
    if (live.size <= 1) { Spacer(modifier); return }
    Row(modifier.horizontalScroll(rememberScrollState()).padding(horizontal = if (tight) 0.dp else 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (l in live) Chip(l, l === active, tight)
    }
}

@Composable
private fun Chip(l: MacLink, on: Boolean, tight: Boolean) {
    val accent = phosphor()
    val name by l.macName.collectAsState()
    val phase by l.phase.collectAsState()
    val again by l.reconnecting.collectAsState()
    val vt by l.vitals.collectAsState()
    Row(
        Modifier.background(if (on) accent.copy(alpha = 0.22f) else Color.White.copy(alpha = 0.07f), RoundedCornerShape(50))
            .border(BorderStroke(1.dp, if (on) accent.copy(alpha = 0.7f) else Color.Transparent), RoundedCornerShape(50))
            .clickable { Core.links.select(l) }
            .padding(horizontal = 10.dp, vertical = 5.dp)
            .semantics { contentDescription = "$name, ${vt?.let { "${it.bpm.toInt()} beats per minute" } ?: "connecting"}${if (on) ", on screen" else ""}" },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(if (l.isPC) Icons.Filled.Computer else Icons.Filled.LaptopMac, null, Modifier.size(14.dp), tint = Color.White)
        Spacer(Modifier.width(6.dp))
        // little room: the ones that aren't on screen are just an icon and a pulse
        if (on || !tight) {
            Text(name, if (tight) Modifier.widthIn(max = 170.dp) else Modifier, color = Color.White, fontSize = 13.sp, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.width(6.dp))
        }
        val v = vt
        when {
            phase == Phase.Ready && !again && v != null -> Text("${v.bpm.toInt()}", color = pulseColor(v.bpm), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            phase is Phase.Failed -> Icon(Icons.Filled.Warning, null, Modifier.size(12.dp), tint = Color(0xFFFF9500))
            else -> CircularProgressIndicator(Modifier.size(10.dp), color = Color.White, strokeWidth = 1.5.dp)
        }
    }
}

// MARK: - App mode's switcher: the computer's open windows

/** Big icons for the apps (tap one for its front window), each app's windows under it, and "All screen" first. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WindowSwitcher(current: Int?, computer: String, mac: String, pick: (AppWin?) -> Unit, launch: () -> Unit, dismiss: () -> Unit) {
    val p = Triage.palette
    val ws = RemoteFrames.windows
    val gs = groups(ws)
    ModalBottomSheet(onDismissRequest = dismiss, containerColor = p.card) {
        Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = dismiss) { Text("Done") }
                Text("Open on $computer", Modifier.weight(1f), color = p.text, fontWeight = FontWeight.SemiBold, maxLines = 1,
                    overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.titleSmall)
                TextButton(onClick = launch, Modifier.semantics { contentDescription = "Open an app" }) {
                    Icon(Icons.Filled.AddBox, null); Spacer(Modifier.width(4.dp)); Text("Open")
                }
            }
            LazyColumn(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                item {
                    Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Tile(null, "All screen", current == null, mac) { pick(null); dismiss() }
                        for (g in gs) {
                            val on = ws.any { it.id == current && it.pid == g.pid }
                            Tile(g.windows.first(), g.app, on, mac) { pick(g.windows.first()); dismiss() }
                        }
                    }
                }
                for (g in gs) {
                    item { Text(g.app, Modifier.padding(start = 20.dp, top = 14.dp), color = p.secondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
                    items(g.windows, key = { it.id }) { w -> WinRow(w, w.id == current) { pick(w); dismiss() } }
                }
                if (ws.isEmpty()) item {
                    Text("No app windows are open on the $mac.", Modifier.fillMaxWidth().padding(top = 20.dp), color = p.secondary,
                        fontSize = 13.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                }
            }
        }
    }
}

@Composable
private fun AppIcon(pid: Int?, size: Int) {
    val p = Triage.palette
    val img = pid?.let { RemoteFrames.appIcons[it] }
    if (img != null) Image(img, null, Modifier.size(size.dp), filterQuality = FilterQuality.High)
    else Box(Modifier.size(size.dp).background(p.secondary.copy(alpha = 0.15f), RoundedCornerShape((size * 0.22f).dp)), contentAlignment = Alignment.Center) {
        Icon(if (pid == null) Icons.Filled.FilterNone else Icons.Filled.CropFree, null, Modifier.size((size * 0.5f).dp), tint = p.text)
    }
}

@Composable
private fun Tile(w: AppWin?, label: String, on: Boolean, mac: String, tap: () -> Unit) {
    val p = Triage.palette
    Column(
        Modifier.width(72.dp).clickable(onClick = tap)
            .semantics { contentDescription = if (w == null) "All screen, the whole $mac desktop" else label; selected = on },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.border(if (on) 3.dp else 0.dp, if (on) p.accent else Color.Transparent, RoundedCornerShape(14.dp)).padding(4.dp)) { AppIcon(w?.pid, 56) }
        Spacer(Modifier.padding(top = 6.dp))
        Text(label, color = p.text, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun WinRow(w: AppWin, on: Boolean, tap: () -> Unit) {
    val p = Triage.palette
    Row(
        Modifier.padding(horizontal = 16.dp).fillMaxWidth().heightIn(min = 48.dp)
            .background(p.secondary.copy(alpha = if (on) 0.18f else 0.08f), RoundedCornerShape(12.dp))
            .clickable(onClick = tap).padding(horizontal = 14.dp).semantics { selected = on },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AppIcon(w.pid, 28)
        Spacer(Modifier.width(12.dp))
        Text(w.title.ifEmpty { w.app }, Modifier.weight(1f), color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (on) Icon(Icons.Filled.Check, null, tint = p.accent)
    }
}

// MARK: - App switcher + launcher (for computers without App mode)

private data class RunningApp(val name: String, val pid: Int, val active: Boolean)
private data class Launchable(val name: String, val path: String)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppSwitcher(computer: String, mac: String, dismiss: () -> Unit) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var running by remember { mutableStateOf<List<RunningApp>>(emptyList()) }
    var all by remember { mutableStateOf<List<Launchable>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    LaunchedEffect(Unit) {
        runCatching { Core.repo.call("runningApps") }.getOrNull()?.let { d ->
            running = (d["apps"] as? JsonArray)?.mapNotNull { e ->
                (e as? JsonObject)?.let { RunningApp(it.s("name") ?: "App", it["pid"]?.jsonPrimitive?.intOrNull ?: 0, it["active"]?.jsonPrimitive?.booleanOrNull == true) }
            } ?: emptyList()
        }
        runCatching { Core.repo.call("launchables") }.getOrNull()?.let { d ->
            all = (d["apps"] as? JsonArray)?.mapNotNull { e -> (e as? JsonObject)?.let { Launchable(it.s("name") ?: "", it.s("path") ?: "") } } ?: emptyList()
        }
    }
    ModalBottomSheet(onDismissRequest = dismiss, containerColor = p.card) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = dismiss) { Text("Done") }
                Text("Apps", Modifier.weight(1f), color = p.text, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.titleSmall)
            }
            OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth(), singleLine = true,
                placeholder = { Text("Open an app on the $mac") }, leadingIcon = { Icon(Icons.Filled.Search, null) })
            LazyColumn(Modifier.fillMaxWidth().padding(top = 8.dp)) {
                if (query.isEmpty()) {
                    item { Text("Open on $computer", Modifier.padding(vertical = 8.dp), color = p.secondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
                    items(running) { a ->
                        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable {
                            scope.launch { runCatching { Core.repo.call("activate", args("pid" to a.pid)) }; dismiss() }
                        }, verticalAlignment = Alignment.CenterVertically) {
                            Text(a.name, Modifier.weight(1f), color = p.text)
                            if (a.active) Text("In front", color = p.secondary, fontSize = 12.sp)
                        }
                    }
                }
                item { Text(if (query.isEmpty()) "All apps" else "Matches", Modifier.padding(vertical = 8.dp), color = p.secondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
                items(all.filter { query.isEmpty() || it.name.contains(query, ignoreCase = true) }) { a ->
                    Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable {
                        scope.launch { runCatching { Core.repo.call("launch", args("path" to a.path)) }; dismiss() }
                    }, verticalAlignment = Alignment.CenterVertically) { Text(a.name, color = p.text) }
                }
            }
        }
    }
}

// MARK: - Shortcuts and help

data class Shortcut(val id: String, val icon: ImageVector, val key: String, val mods: List<String>)

val shortcuts = listOf(
    Shortcut("Copy", Icons.Filled.ContentCopy, "c", listOf("cmd")),
    Shortcut("Paste", Icons.Filled.ContentPaste, "v", listOf("cmd")),
    Shortcut("Undo", Icons.AutoMirrored.Filled.Undo, "z", listOf("cmd")),
    Shortcut("Spotlight", Icons.Filled.Search, "space", listOf("cmd")),
    Shortcut("Switch", Icons.Filled.SwapHoriz, "tab", listOf("cmd")),
    Shortcut("Mission", Icons.Filled.Dashboard, "up", listOf("ctrl")),
    Shortcut("Desktop", Icons.Filled.DesktopWindows, "f11", emptyList()),
    Shortcut("Close", Icons.Filled.Close, "w", listOf("cmd")),
    Shortcut("Quit", Icons.Filled.PowerSettingsNew, "q", listOf("cmd")),
    Shortcut("Snip", Icons.Filled.CameraAlt, "4", listOf("cmd", "shift")),
    Shortcut("Select all", Icons.Filled.SelectAll, "a", listOf("cmd")),
    Shortcut("Lock", Icons.Filled.Lock, "q", listOf("ctrl", "cmd")),
)

/** A small dark card floating over the deck (the iPhone's popover). */
@Composable
fun Bubble(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    Popup(alignment = Alignment.TopCenter, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        Surface(color = Color(0xFF1A1A1A), shape = RoundedCornerShape(16.dp), shadowElevation = 8.dp, modifier = Modifier.padding(12.dp).width(340.dp)) {
            Box(Modifier.padding(12.dp)) { content() }
        }
    }
}

@Composable
fun ShortcutGrid(pick: (Shortcut) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        for (row in shortcuts.chunked(4)) Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (s in row) Column(
                Modifier.weight(1f).heightIn(min = 48.dp).background(Color.White.copy(alpha = 0.06f), RoundedCornerShape(10.dp))
                    .clickable { pick(s) }.padding(vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
            ) {
                Icon(s.icon, null, Modifier.size(17.dp), tint = Color.White)
                Text(s.id, color = Color.White, fontSize = 11.sp, maxLines = 1)
            }
        }
    }
}

@Composable
fun HelpTip(text: String) {
    var shown by remember { mutableStateOf(false) }
    Box {
        Box(Modifier.sizeIn(minWidth = 44.dp, minHeight = 44.dp).clickable { shown = true }.semantics { contentDescription = "Help" }, contentAlignment = Alignment.Center) {
            Icon(Icons.AutoMirrored.Filled.HelpOutline, null, Modifier.size(18.dp), tint = Color.White.copy(alpha = 0.6f))
        }
        if (shown) Bubble({ shown = false }) { Text(text, color = Color.White, fontSize = 15.sp) }
    }
}
