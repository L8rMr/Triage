package com.alenlvovich.triage.feature.tools

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.ui.components.SwipeAction
import com.alenlvovich.triage.ui.components.SwipeRow
import com.alenlvovich.triage.ui.components.SwipeTint
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.Switch
import com.alenlvovich.triage.ui.theme.Triage
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/** A small status dot: running (green) or not. */
@Composable
fun Dot(on: Boolean, size: Int = 7) {
    Box(Modifier.size(size.dp).background(if (on) Triage.palette.good else Triage.palette.secondary.copy(alpha = 0.4f), Triage.palette.round))
}

/**
 * A row with a long-press menu. With [swipes] it's the iPhone's swipe row (the buttons slide in from the right, and
 * long-press is the extra); without, a ⋮ shows the same actions (the iPhone's ⋯ menu).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MenuRow(enabled: Boolean, menu: @Composable (close: () -> Unit) -> Unit, swipes: List<SwipeAction> = emptyList(), content: @Composable () -> Unit) {
    val haptic = LocalHapticFeedback.current
    var open by remember { mutableStateOf(false) }
    val swiping = swipes.isNotEmpty()
    SwipeRow(trailing = if (enabled) swipes else emptyList()) { Box {
        Row(Modifier.fillMaxWidth().combinedClickable(enabled = enabled, onClick = { if (!swiping) open = true }, onLongClick = { haptic.performHapticFeedback(HapticFeedbackType.LongPress); open = true })
            .padding(start = 16.dp, end = if (enabled && !swiping) 4.dp else 16.dp, top = 10.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) { content() }
            if (enabled && !swiping) IconButton(onClick = { open = true }) { Icon(Icons.Filled.MoreVert, "Actions", tint = Triage.palette.secondary) }
        }
        DropdownMenu(open, onDismissRequest = { open = false }) { menu { open = false } }
    } }
}

// MARK: Startup Items

@Serializable data class StartupItem(
    val id: String, val label: String = "", val program: String = "", val scope: String = "", val kind: String = "",
    val enabled: Boolean = false, val running: Boolean = false, val canToggle: Boolean = false, val vendor: String = "",
)

@Composable
fun StartupScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val edit = canEdit()
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<StartupItem>>(emptyList()) }
    var login by remember { mutableStateOf<List<String>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var removing by remember { mutableStateOf<String?>(null) }
    val w = words()

    suspend fun load() {
        s.attempt {
            val d = Core.repo.call("toolStartup")
            items = d.list<StartupItem>("items").sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.vendor })
            login = d.strings("login")
            loaded = true
        }
    }
    LaunchedEffect(Unit) { load() }

    removing?.let { n ->
        Confirm("Stop $n opening at login?", "To bring it back, add it again on the ${w.mac}, in ${if (w.pc) "Settings › Apps › Startup" else "System Settings › General › Login Items"}.", "Remove", onDismiss = { removing = null }) {
            scope.launch { s.attempt { Core.repo.call("loginItemRemove", args("name" to n)); login = login - n; s.flash(view, "Removed") } }
        }
    }
    HelpBar("Startup Items", "What opens at login and what runs in the background. Your own items can be switched off; system ones are shown so you know.")
    ToolChrome(s) {
        ToolList(onRefresh = { load() }) {
            section("Opens at login", footer = "Removing one only stops it opening by itself. The app stays.", key = "login") {
                if (login.isEmpty()) Quiet(if (loaded) "None" else "Loading…")
                login.forEachIndexed { i, n ->
                    fun remove() { removing = n }
                    MenuRow(edit, menu = { close ->
                        DropdownMenuItem(text = { Text("Remove", color = Triage.palette.warn) }, onClick = { close(); remove() })
                    }, swipes = listOf(SwipeAction("Remove", SwipeTint.destructive) { remove() })) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Icon(Icons.Filled.PowerSettingsNew, null, tint = Triage.palette.accent); Text(n, Modifier.weight(1f), color = Triage.palette.text)
                            if (edit) OutlinedButton(onClick = { remove() }) { Text("Remove") }
                        }
                    }
                    if (i != login.lastIndex) RowDivider()
                }
            }
            for (sc in listOf("You", "All users", "System")) {
                val list = items.filter { it.scope == sc }
                if (list.isEmpty()) continue
                section(if (sc == "You") "Your background items" else if (sc == "All users") "For everyone" else "System services",
                    footer = if (sc != "You") "These need an admin to change. Shown so you know what's running." else null, key = "sc:$sc") {
                    list.forEachIndexed { i, si ->
                        Row(RowPad, verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Dot(si.running)
                                    Text(si.vendor, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.text)
                                }
                                Text(si.label, style = com.alenlvovich.triage.ui.skin.LocalSkin.current.code(MaterialTheme.typography.bodySmall), color = Triage.palette.secondary,
                                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            if (si.canToggle && edit) Switch(si.enabled, onCheckedChange = { on ->
                                scope.launch {
                                    s.attempt {
                                        Core.repo.call("startupSet", args("id" to si.id, "on" to on))
                                        delay(600); load()
                                        s.flash(view, if (on) "Turned on" else "Turned off")
                                    }
                                }
                            })
                            else Text(if (si.enabled) "On" else "Off", style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                        }
                        if (i != list.lastIndex) RowDivider()
                    }
                }
            }
        }
    }
}

// MARK: Network by App

@Serializable data class NetApp(val name: String, val down: Double = 0.0, val up: Double = 0.0, val received: Double = 0.0, val sent: Double = 0.0)

/** "0", or "1.2 MB/s". */
fun rate(bps: Double) = if (bps < 1) "0" else Fmt.bytes(bps) + "/s"

@Composable
fun NetworkScreen() {
    val s = rememberToolState()
    val w = words()
    val p = Triage.palette
    var apps by remember { mutableStateOf<List<NetApp>>(emptyList()) }
    var available by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        while (true) {
            runCatching { Core.repo.call("toolNetwork") }.getOrNull()?.let { d -> available = d.bool("available") ?: true; apps = d.list("apps") }
            delay(2000)
        }
    }
    HelpBar("Network by App", "Which apps are uploading (amber) and downloading (green) right now, updated every 2 seconds.")
    ToolChrome(s) {
        ToolList {
            if (!available) item(key = "na") { Quiet("This ${w.mac} doesn't have nettop, so per-app traffic isn't available.") }
            val peak = maxOf(apps.maxOfOrNull { it.down + it.up } ?: 1.0, 1.0)
            rows(apps, key = { it.name }, headerKey = "apps") { a ->
                Column(RowPad, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1)
                        Icon(Icons.Filled.ArrowDownward, "down", Modifier.size(12.dp), tint = p.accent)
                        Text(rate(a.down), style = MaterialTheme.typography.bodySmall, color = p.accent)
                        Icon(Icons.Filled.ArrowUpward, "up", Modifier.size(12.dp), tint = p.heat)
                        Text(rate(a.up), style = MaterialTheme.typography.bodySmall, color = p.heat)
                    }
                    SizeBar((a.down + a.up) / peak)
                    Text("${Fmt.bytes(a.received)} in · ${Fmt.bytes(a.sent)} out since it started", style = MaterialTheme.typography.labelSmall, color = p.secondary)
                }
            }
        }
    }
}

// MARK: Dev Servers & Ports

@Serializable data class Listener(val pid: Int, val command: String = "", val app: String = "", val host: String = "", val port: Int = 0, val local: Boolean = true) {
    val id get() = "$pid:$host:$port"
}
@Serializable data class Container(val id: String, val name: String = "", val image: String = "", val status: String = "", val ports: String = "", val running: Boolean = false)

@Composable
fun PortsScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val edit = canEdit()
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    var listeners by remember { mutableStateOf<List<Listener>>(emptyList()) }
    var containers by remember { mutableStateOf<List<Container>>(emptyList()) }
    var docker by remember { mutableStateOf(false) }
    var stopping by remember { mutableStateOf<Listener?>(null) }
    LaunchedEffect(Unit) {
        while (true) {
            runCatching { Core.repo.call("toolPorts") }.getOrNull()?.let { d -> listeners = d.list("listeners"); containers = d.list("containers"); docker = d.bool("docker") ?: false }
            delay(3000)
        }
    }
    fun dock(c: Container, verb: String) = scope.launch {
        s.attempt { Core.repo.call("docker", args("id" to c.id, "verb" to verb)); s.flash(view, "${verb.replaceFirstChar { it.uppercase() }}: ${c.name}") }
    }

    HelpBar("Servers and Ports", "Things listening for connections on the ${w.mac} (dev servers, databases), and Docker containers.")
    ToolChrome(s) {
        ToolList {
            val sorted = listeners.sortedBy { it.port }
            if (sorted.isEmpty()) section("Listening", footer = "Stopping a server ends the app that runs it.", key = "empty") { Quiet("Nothing is listening.") }
            else rows(sorted, key = { it.id }, header = "Listening", footer = "Stopping a server ends the app that runs it.", headerKey = "listening") { l ->
                MenuRow(edit, menu = { close -> DropdownMenuItem(text = { Text("Stop", color = p.warn) }, onClick = { close(); stopping = l }) },
                    swipes = listOf(SwipeAction("Stop", SwipeTint.destructive) { stopping = l })) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(":${l.port}", Modifier.widthIn(min = 64.dp), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                        Column(Modifier.weight(1f)) {
                            Text(l.app, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                            Text(if (l.local) "This ${w.mac} only" else "Open to the network (${l.host})", style = MaterialTheme.typography.bodySmall,
                                color = if (l.local) p.secondary else p.heat)
                        }
                        if (edit) OutlinedButton(onClick = { stopping = l }) { Text("Stop") }
                    }
                }
            }
            if (docker) section("Docker", key = "docker") {
                if (containers.isEmpty()) Quiet("No containers.")
                containers.forEachIndexed { i, c ->
                    MenuRow(edit, menu = { close ->
                        if (c.running) {
                            DropdownMenuItem(text = { Text("Restart") }, onClick = { close(); dock(c, "restart") })
                            DropdownMenuItem(text = { Text("Stop", color = p.warn) }, onClick = { close(); dock(c, "stop") })
                        } else DropdownMenuItem(text = { Text("Start") }, onClick = { close(); dock(c, "start") })
                    }) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Dot(c.running, 8)
                            Column {
                                Text(c.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                                Text(c.image + if (c.ports.isEmpty()) "" else " · " + c.ports, style = MaterialTheme.typography.bodySmall, color = p.secondary,
                                    maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                    if (i != containers.lastIndex) RowDivider()
                }
            }
        }
    }
    stopping?.let { l ->
        Confirm("Stop ${l.app} on port ${l.port}?", "Unsaved work in that app may be lost.", "Stop", onDismiss = { stopping = null }) {
            scope.launch { s.attempt { Core.repo.call("portKill", args("pid" to l.pid)); s.flash(view, "Stopped ${l.app}") } }
        }
    }
}

// MARK: Health History

@Serializable data class Sample(val t: Double, val bpm: Double = 0.0, val cpu: Double = 0.0, val mem: Double = 0.0, val health: Double = 0.0, val top: String? = null)

object History {
    fun peak(s: List<Sample>) = s.maxByOrNull { it.bpm }
    fun avg(s: List<Sample>) = if (s.isEmpty()) 0.0 else s.sumOf { it.bpm } / s.size
    /** Share of samples under 100 bpm. */
    fun calm(s: List<Sample>) = if (s.isEmpty()) 0.0 else s.count { it.bpm < 100 }.toDouble() / s.size
}

/**
 * Times along the bottom of a history chart, with faint lines up the chart: every 4 hours for a day ("4 AM"), and
 * the date with the time below it for 3 days and longer ("Dec 15" over "12 PM"). Returns the height left for the chart.
 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.timeAxis(t0: Double, t1: Double, hours: Double, color: Int, face: android.graphics.Typeface, big: Float): Float {
    val day = hours <= 24
    val axis = (if (day) 16 else 28).dp.toPx() * maxOf(1f, big)
    val h = size.height - axis
    val step = when { hours <= 24 -> 4L; hours <= 72 -> 12L; hours <= 168 -> 24L; else -> 48L } * 3600
    val zone = ZoneId.systemDefault()
    val timeF = DateTimeFormatter.ofPattern("h a"); val dateF = DateTimeFormatter.ofPattern("MMM d")
    val paint = android.graphics.Paint().apply { isAntiAlias = true; typeface = face; textSize = 10.sp.toPx() * big; this.color = color; textAlign = android.graphics.Paint.Align.CENTER }
    val line = androidx.compose.ui.graphics.Color(color).copy(alpha = 0.18f)
    // the first whole step (in local time) after the start: midnight-aligned so labels land on round hours
    val start = Instant.ofEpochSecond(t0.toLong()).atZone(zone).toLocalDate().atStartOfDay(zone).toEpochSecond()
    var t = start
    while (t < t0) t += step
    var lastRight = -1f
    while (t <= t1) {
        val x = ((t - t0) / maxOf(t1 - t0, 1.0) * size.width).toFloat()
        val z = Instant.ofEpochSecond(t).atZone(zone)
        val top = if (day) z.format(timeF) else z.format(dateF)
        val half = paint.measureText(top) / 2
        if (x - half > lastRight + 4f && x + half <= size.width + 2f && x - half >= -2f) {
            drawLine(line, Offset(x, 0f), Offset(x, h), 1.dp.toPx())
            drawContext.canvas.nativeCanvas.drawText(top, x, h + 12.sp.toPx(), paint)
            if (!day) drawContext.canvas.nativeCanvas.drawText(z.format(timeF), x, h + 24.sp.toPx(), paint)
            lastRight = x + half
        }
        t += step
    }
    return h
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HistoryScreen() {
    val s = rememberToolState()
    val w = words()
    val p = Triage.palette
    var hours by remember { mutableStateOf(24.0) }
    var samples by remember { mutableStateOf<List<Sample>>(emptyList()) }
    LaunchedEffect(hours) { s.attempt { samples = Core.repo.call("toolHistory", args("hours" to hours)).list("samples") } }
    val peak = History.peak(samples)
    val fmt = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)

    HelpBar("Health History", "Your ${w.mac}'s heart rate (how hard it's working) over days, with the busiest moment and what caused it.")
    ToolChrome(s) {
        ToolList {
            item(key = "range") {
                val opts = listOf(24.0 to "Day", 72.0 to "3 days", 168.0 to "Week", 336.0 to "2 weeks")
                com.alenlvovich.triage.ui.skin.Choice(opts, hours, Modifier.padding(bottom = 14.dp)) { hours = it }
            }
            section("Heart rate", key = "hr") {
                val good = p.good; val heat = p.heat; val warn = p.warn; val label = p.secondary; val text = p.text; val face = Triage.face
                Canvas(Modifier.fillMaxWidth().height(230.dp).padding(12.dp)) {
                    if (samples.size < 2) return@Canvas
                    val t0 = samples.first().t; val t1 = samples.last().t
                    val hi = maxOf(120.0, (peak?.bpm ?: 0.0) + 10); val lo = 40.0
                    val h = timeAxis(t0, t1, hours, label.toArgb(), face, p.fontScale)
                    fun x(t: Double) = ((t - t0) / maxOf(t1 - t0, 1.0) * size.width).toFloat()
                    fun y(b: Double) = (h - (b.coerceIn(lo, hi) - lo) / (hi - lo) * h).toFloat()
                    // each stretch colored by its level, like the iPhone's per-point color
                    for (i in 1 until samples.size) {
                        val a = samples[i - 1]; val b = samples[i]
                        val c = when (Level.ofBpm(b.bpm)) { Level.Normal -> good; Level.Elevated -> heat; Level.Critical -> warn }
                        drawLine(c, Offset(x(a.t), y(a.bpm)), Offset(x(b.t), y(b.bpm)), 2.dp.toPx(), StrokeCap.Round)
                    }
                    peak?.let { pk ->
                        drawCircle(text, 3.5.dp.toPx(), Offset(x(pk.t), y(pk.bpm)))
                        val paint = android.graphics.Paint().apply { isAntiAlias = true; typeface = face; textSize = 11.sp.toPx() * p.fontScale; color = text.toArgb(); isFakeBoldText = true; textAlign = android.graphics.Paint.Align.CENTER }
                        drawContext.canvas.nativeCanvas.drawText("${pk.bpm.toInt()}", x(pk.t).coerceIn(12f, size.width - 12f), (y(pk.bpm) - 8.dp.toPx()).coerceAtLeast(10f), paint)
                    }
                    val lp = android.graphics.Paint().apply { isAntiAlias = true; typeface = face; textSize = 10.sp.toPx() * p.fontScale; color = label.toArgb() }
                    drawContext.canvas.nativeCanvas.drawText("bpm", 0f, 10.sp.toPx() * p.fontScale, lp)
                }
            }
            section("Report card", key = "report") {
                Row(RowPad) { Text("Average", Modifier.weight(1f), color = p.text); Text("${History.avg(samples).toInt()} bpm", color = p.secondary) }
                Labeled("Calm (under 100 bpm)", Fmt.pct(History.calm(samples) * 100))
                peak?.let { pk ->
                    Labeled("Busiest moment", "${pk.bpm.toInt()} bpm, " + Instant.ofEpochSecond(pk.t.toLong()).atZone(ZoneId.systemDefault()).format(fmt))
                    pk.top?.takeIf { it.isNotEmpty() }?.let { Labeled("Working hardest then", it) }
                }
            }
            section("CPU and memory", footer = "The solid line is the processor, and the dashed one is memory, as a percentage.", key = "cpu") {
                val cpuC = p.accent; val memC = p.heat; val axisC = p.secondary; val face = Triage.face
                Canvas(Modifier.fillMaxWidth().height(190.dp).padding(12.dp)) {
                    if (samples.size < 2) return@Canvas
                    val t0 = samples.first().t; val t1 = samples.last().t
                    val h = timeAxis(t0, t1, hours, axisC.toArgb(), face, p.fontScale)
                    fun x(t: Double) = ((t - t0) / maxOf(t1 - t0, 1.0) * size.width).toFloat()
                    fun y(v: Double) = (h - v.coerceIn(0.0, 100.0) / 100 * h).toFloat()
                    for ((c, f, dash) in listOf(Triple(cpuC, { q: Sample -> q.cpu }, false), Triple(memC, { q: Sample -> q.mem }, true))) {
                        val path = Path().apply { samples.forEachIndexed { i, q -> if (i == 0) moveTo(x(q.t), y(f(q))) else lineTo(x(q.t), y(f(q))) } }
                        drawPath(path, c, style = Stroke(2.dp.toPx(), cap = if (dash) StrokeCap.Butt else StrokeCap.Round, pathEffect = if (dash) androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx())) else null))
                    }
                }
            }
        }
    }
}
