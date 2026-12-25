package com.alenlvovich.triage.feature.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.DeveloperBoard
import androidx.compose.material.icons.filled.Info
import com.alenlvovich.triage.core.link.Computers
import com.alenlvovich.triage.feature.alerts.AskCenter
import com.alenlvovich.triage.feature.tools.Confirm
import com.alenlvovich.triage.feature.tools.ToolChrome
import com.alenlvovich.triage.feature.tools.canEdit
import com.alenlvovich.triage.feature.tools.rememberToolState
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.LevelLine
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.RoundAction
import com.alenlvovich.triage.ui.components.TriageCard
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.Storage
import androidx.compose.material.icons.outlined.Memory
import androidx.compose.material.icons.outlined.BatteryAlert
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.tools.LevelBar
import com.alenlvovich.triage.feature.tools.openTool
import com.alenlvovich.triage.feature.tools.hero
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.components.ReachVerdict
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Before the first reading: made-up numbers in the right shapes, drawn redacted, so nothing reads "0 bpm". */
private val sample = Vitals(t = 0.0, bpm = 72.0, cpu = 12.0, memUsed = 9e9, memTotal = 16e9, swap = 1e9, diskFree = 240e9, diskTotal = 500e9)

/** Home: how the computer is doing in one sentence, what needs you, and the four things people come for. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(nav: NavHostController) {
    val w = words()
    val p = Triage.palette
    val link by Core.repo.link.collectAsState()
    val vitals by link.vitals.collectAsState()
    val phase by link.phase.collectAsState()
    val reconnecting by link.reconnecting.collectAsState()
    val info by link.info.collectAsState()
    val macName by link.macName.collectAsState()
    val nicks by Core.links.computers.nicks.collectAsState()
    val name = nicks[macName] ?: Computers.pretty(macName)
    val justPaired by link.justPaired.collectAsState()
    val worksAway by link.worksAway.collectAsState()
    val hidden by Core.theme.hidden.collectAsState()
    val waiting by AskCenter.waiting.collectAsState()
    var glance by remember { mutableStateOf<Glance?>(null) }
    var refreshing by remember { mutableStateOf(false) }
    var askSleep by remember { mutableStateOf(false) }
    var computers by remember { mutableStateOf(false) }
    val s = rememberToolState()
    val scope = rememberCoroutineScope()
    val edit = canEdit()
    // a dropped or reconnecting link means these are the last real numbers
    val offline = reconnecting || phase != Phase.Ready
    val attention = if (offline) null else vitals?.let { v ->
        HomeText.attention(if (v.diskTotal > 0) 1 - v.diskFreeFraction else 0.0, v.memFraction,
            v.top?.filter { it.system != true }?.maxByOrNull { it.memory }?.name, v.battery?.percent, v.battery?.onAC ?: true)
    }
    val asks = waiting.entries.sortedBy { it.key }.flatMap { (c, l) -> l.map { c to it } }
    val apps = { by: String -> com.alenlvovich.triage.feature.apps.AppsLaunch.sort = by; nav.navigate(Routes.APPS) }

    HelpBar(null, "How $name is doing. Tap the pulse for its heart monitor, or Storage, Memory, and Battery for what's behind them. Anything that needs you comes first.")

    suspend fun load() { runCatching { Core.repo.fetch<Glance>("glance") }.getOrNull()?.let { glance = it }; AskCenter.refresh(link) }
    LaunchedEffect(link) { glance = null; while (true) { load(); delay(60_000) } }

    ToolChrome(s) {
        PullToRefreshBox(refreshing, onRefresh = { scope.launch { refreshing = true; load(); refreshing = false } }) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val n = HomeText.columns(maxWidth.value)
                val large = LocalDensity.current.fontScale > 1.3f
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                    Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                        Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(HomeText.greeting(LocalDateTime.now().hour, info?.user), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                            Headline(HomeText.sentence(name, asks.size + (if (attention == null) 0 else 1), !offline, vitals != null, HomeText.busyWith(vitals)))
                            com.alenlvovich.triage.ui.nav.HeartbeatChips()
                            vitals?.takeIf { offline }?.let { LastReading(it.t) }
                            // just paired: say now whether it'll work away from home, not later on a street corner
                            worksAway?.takeIf { justPaired }?.let { away -> Box(Modifier.padding(top = 8.dp)) { ReachVerdict(away, w.mac) { link.justPaired.value = false } } }
                        }
                        // each with the button that deals with it; nothing here when all is well
                        for ((c, a) in asks) Need(Icons.Outlined.Notifications, p.accent, if (a.kind == "permission") "${a.from} is waiting" else a.title,
                            listOfNotNull(if (a.about.isNotEmpty()) "It wants to: ${a.about}." else if (a.kind == "permission") a.headline.replace("${a.from} wants", "It wants") + (a.place?.let { " in $it" } ?: "") + "." else null,
                                "On ${nicks[c] ?: Computers.pretty(c)}.".takeIf { Core.links.live.size > 1 }).joinToString(" ")) {
                            // never Approve here: the whole request has to be read first
                            MainButton("Review") { AskCenter.open.value = AskCenter.Open(a.id, c) }
                        }
                        val alone = if (asks.isEmpty()) ButtonKind.Main else ButtonKind.Soft       // one filled button at a time
                        when (attention) {
                            is HomeText.Attention.Disk -> Need(Icons.Outlined.Storage, p.heat, "Storage is almost full", "${Fmt.bytes(vitals?.diskFree ?: 0.0)} free on $name.") {
                                MainButton("Free Up Space", kind = alone) { nav.openTool("space") }
                            }
                            is HomeText.Attention.Memory -> Need(Icons.Outlined.Memory, p.heat, "Memory is almost full", attention.app?.let { "$it is using the most." } ?: "Quitting an app you don't need helps.") {
                                MainButton("See Running Apps", kind = alone) { apps("mem") }
                            }
                            is HomeText.Attention.Battery -> Need(Icons.Outlined.BatteryAlert, p.heat, "Battery is at ${attention.percent}%", "Plug $name in soon.", null)
                            null -> {}
                        }
                    }
                    if ("home.heart" !in hidden) PulseLine(vitals, offline, large) { nav.navigate(Routes.HEART) }
                    // the four things people come for
                    Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 24.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        RoundAction("Speed Up", Icons.Outlined.Speed, Modifier.weight(1f)) { apps("cpu") }
                        RoundAction("Free Space", Icons.Outlined.Storage, Modifier.weight(1f)) { nav.openTool("space") }
                        RoundAction("Volume", Icons.AutoMirrored.Outlined.VolumeUp, Modifier.weight(1f)) { computers = true }
                        RoundAction("Sleep", Icons.Outlined.Bedtime, Modifier.weight(1f), enabled = edit && !offline) { if (Core.pro.allow("Tools")) askSleep = true }
                    }
                    Column(Modifier.padding(16.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Levels(vitals, hidden, storage = { nav.openTool("space") }, memory = { apps("mem") }, battery = { apps("cpu") })
                        com.alenlvovich.triage.feature.alerts.NotifyCard()
                        // the day so far, and the computer itself: nice to know, so it's lower down
                        val tiles = glance?.let { g ->
                            buildList<@Composable () -> Unit> {
                                fun tile(id: String, t: @Composable () -> Unit) { if ("home.$id" !in hidden) add(t) }
                                tile("screentime") { ScreenTimeTile(g) { apps("cpu") } }
                                tile("heartday") { HeartDayTile(g) { nav.openTool("history") } }
                                tile("uptime") { UptimeTile(g) { nav.openTool("startup") } }
                                tile("computer") { MacTile(g, w.mac, w.os, link.isPC) { nav.openTool("drives") } }
                                if (g.hungry.isNotEmpty()) tile("hungry") { HungryTile(g, w.os) { apps("cpu") } }
                            }
                        }.orEmpty()
                        if (tiles.isNotEmpty()) GroupLabel("More about this computer", Modifier.padding(top = 16.dp))
                        // a real grid: every tile in a row stretches to the tallest one, so edges line up
                        for (row in tiles.chunked(n)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            for (i in 0 until n) Box(Modifier.weight(1f).fillMaxHeight()) { row.getOrNull(i)?.invoke() }
                        }
                        Spacer(Modifier.height(24.dp))
                    }
                }
            }
        }
    }
    if (askSleep) Confirm("Put $name to sleep?", "The phone loses its connection until the ${w.mac} wakes up.", "Sleep", danger = false, onDismiss = { askSleep = false }) {
        scope.launch { s.attempt { Core.repo.call("sleepMac") } }
    }
    if (computers) com.alenlvovich.triage.ui.nav.ComputerSheet(onDismiss = { computers = false }, onPairAnother = { computers = false; Core.links.addAnother() })
}

/** Not connected: what's below is the computer's last real reading, so say how old it is. */
@Composable
private fun LastReading(t: Double) {
    val p = Triage.palette
    var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(1000); tick = System.currentTimeMillis() } }
    Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.Filled.Schedule, null, Modifier.size(16.dp), tint = p.heat)
        Text("Last reading ${HomeText.ago(tick / 1000.0 - t)} ago", style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.heat)
    }
}

/** One thing that needs you, with the button that deals with it. */
@Composable
private fun Need(icon: ImageVector, tint: Color, title: String, line: String, button: (@Composable () -> Unit)?) {
    val p = Triage.palette
    TriageCard {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(icon, null, Modifier.padding(top = 2.dp).size(22.dp), tint = tint)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                Text(line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
        }
        if (button != null) { Spacer(Modifier.height(14.dp)); button() }
    }
}

/** The line on the page itself, edge to edge, with the word before the number. Tap: the heart monitor. */
@Composable
private fun PulseLine(v: Vitals?, offline: Boolean, large: Boolean, open: () -> Unit) {
    val p = Triage.palette
    val lost = offline && v != null
    val c = if (lost) p.secondary else pulseColor(v?.bpm ?: 60.0)
    val word = if (v == null) "Listening…" else if (lost) "Not connected" else HomeText.pulse(v.bpm)
    val said = if (v == null) "Waiting for the first reading" else if (lost) "Not connected. No live reading." else "$word. ${Math.round(v.bpm)} beats per minute."
    Column(Modifier.fillMaxWidth().padding(top = 10.dp).clickable(onClickLabel = "Open the heart monitor", role = androidx.compose.ui.semantics.Role.Button, onClick = open)
        .semantics(mergeDescendants = true) { contentDescription = said }) {
        EcgView(v?.bpm ?: 60.0, c, Modifier.fillMaxWidth().height(if (large) 56.dp else 84.dp), flat = v == null || lost, plain = true)
        Row(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(word, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
            if (v != null && !lost) Text("${Math.round(v.bpm)} bpm", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        }
    }
}

/** Storage, memory, and battery in one card, each opening what's behind it. */
@Composable
private fun Levels(v0: Vitals?, hidden: Set<String>, storage: () -> Unit, memory: () -> Unit, battery: () -> Unit) {
    val v = v0 ?: sample
    if (listOf("storage", "memory", "battery").all { "home.$it" in hidden }) return
    TriageCard(padding = 0) {
        Column(Modifier.padding(vertical = 4.dp).redacted(v0 == null)) {
            if ("home.storage" !in hidden) Level("Storage", "${Fmt.bytes(v.diskFree)} free", 1 - v.diskFreeFraction, HomeText.diskStress(v), storage)
            if ("home.memory" !in hidden) Level("Memory", "${HomeText.memory(v.memUsed, v.memTotal)} used", v.memFraction, HomeText.memStress(v), memory)
            if ("home.battery" !in hidden) v0?.battery?.let { b ->
                Level("Battery", "${b.percent.toInt()}%" + if (b.charging) ", charging" else if (b.onAC) ", plugged in" else "", b.percent / 100, HomeText.batteryStress(b), battery)
            }
        }
    }
}

@Composable
private fun Level(title: String, value: String, fraction: Double, stress: Double, open: () -> Unit) {
    val p = Triage.palette
    Column(Modifier.fillMaxWidth().clickable(onClickLabel = "Open $title", role = androidx.compose.ui.semantics.Role.Button, onClick = open)
        .heightIn(min = 60.dp).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text(value, style = MaterialTheme.typography.bodyLarge, color = p.secondary, textAlign = TextAlign.End)
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(20.dp), tint = p.secondary)
        }
        LevelLine(fraction, stress)
    }
}

/** A tile about the day or the computer. The whole tile is the button. */
@Composable
private fun Tile(title: String, onClick: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize().themedCard().clickable(onClickLabel = "Open $title", role = androidx.compose.ui.semantics.Role.Button, onClick = onClick).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.secondary)
        content()
    }
}

@Composable
private fun Caption(text: String, color: Color = Triage.palette.secondary, modifier: Modifier = Modifier) =
    Text(text, modifier, style = MaterialTheme.typography.bodySmall, color = color)

@Composable
private fun ScreenTimeTile(g: Glance, open: () -> Unit) {
    val p = Triage.palette
    Tile("Screen time today", onClick = open) {
        Text(Fmt.span(g.todayTotal), style = hero(30f), color = p.text)
        val top = g.today.firstOrNull()?.secs ?: 1.0
        // big text: name and time on one line, the bar under them, nothing cut off
        val stacked = LocalDensity.current.fontScale > 1.3f
        for (a in g.today.take(5)) {
            if (!stacked) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(a.name, Modifier.width(92.dp), style = MaterialTheme.typography.bodySmall, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    LevelBar(a.secs / maxOf(top, 1.0), Modifier.weight(1f), color = p.text.copy(alpha = 0.75f))
                    Text(Fmt.span(a.secs), Modifier.width(52.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.End)
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row { Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = p.text); Text(Fmt.span(a.secs), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                    LevelBar(a.secs / maxOf(top, 1.0), color = p.text.copy(alpha = 0.75f))
                }
            }
        }
        WeekBars(g.week, Modifier.fillMaxWidth().height(70.dp))
    }
}

/** The week's screen time as bars, today bright. */
@Composable
private fun WeekBars(days: List<Glance.Day>, modifier: Modifier) {
    val p = Triage.palette
    val max = days.maxOfOrNull { it.secs }?.takeIf { it > 0 } ?: 1.0
    val label = p.secondary
    Canvas(modifier) {
        if (days.isEmpty()) return@Canvas
        val labelH = 14.dp.toPx()
        val slot = size.width / days.size
        val bw = slot * 0.6f
        val paint = android.graphics.Paint().apply { isAntiAlias = true; textSize = 10.sp.toPx(); color = label.toArgb(); textAlign = android.graphics.Paint.Align.CENTER }
        days.forEachIndexed { i, d ->
            val h = ((d.secs / max) * (size.height - labelH)).toFloat()
            val x = i * slot + (slot - bw) / 2
            drawRoundRect(if (d.label == "Today") p.text.copy(alpha = 0.75f) else p.text.copy(alpha = 0.2f), Offset(x, size.height - labelH - h), Size(bw, h),
                androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()))
            drawContext.canvas.nativeCanvas.drawText(if (d.label == "Today") d.label else d.label.take(3), i * slot + slot / 2, size.height - 2.dp.toPx(), paint)
        }
    }
}

@Composable
private fun HeartDayTile(g: Glance, open: () -> Unit) {
    val p = Triage.palette
    Tile("Heart, last 24 hours", onClick = open) {
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("${g.heartAvg.toInt()}", style = hero(30f), color = p.text)
            Caption("bpm average", modifier = Modifier.padding(bottom = 6.dp))
            Spacer(Modifier.weight(1f))
            Caption("peak ${g.heartPeak.toInt()}", pulseColor(g.heartPeak), Modifier.padding(bottom = 6.dp))
        }
        HeartChart(g.heart, g.heartPeak, Modifier.fillMaxWidth().height(90.dp))
    }
}

/** bpm over the day: a soft area under a line, hours every 6 along the bottom. */
@Composable
private fun HeartChart(beats: List<Glance.Beat>, peak: Double, modifier: Modifier) {
    val p = Triage.palette
    val label = p.secondary
    Canvas(modifier) {
        if (beats.size < 2) return@Canvas
        val labelH = 14.dp.toPx()
        val h = size.height - labelH
        val t0 = beats.first().t; val t1 = beats.last().t
        val lo = 50.0; val hi = maxOf(120.0, peak + 10)
        fun x(t: Double) = ((t - t0) / maxOf(t1 - t0, 1.0) * size.width).toFloat()
        fun y(b: Double) = (h - ((b.coerceIn(lo, hi) - lo) / (hi - lo)) * h).toFloat()
        val line = Path().apply { beats.forEachIndexed { i, b -> if (i == 0) moveTo(x(b.t), y(b.bpm)) else lineTo(x(b.t), y(b.bpm)) } }
        val area = Path().apply { addPath(line); lineTo(x(t1), h); lineTo(x(t0), h); close() }
        drawPath(area, Brush.verticalGradient(listOf(p.accent.copy(alpha = 0.35f), Color.Transparent), endY = h))
        drawPath(line, p.accent, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round))
        // hour marks every 6 hours
        val paint = android.graphics.Paint().apply { isAntiAlias = true; textSize = 10.sp.toPx(); color = label.toArgb() }
        val zone = ZoneId.systemDefault()
        var mark = Instant.ofEpochSecond(t0.toLong()).atZone(zone).withMinute(0).withSecond(0).withNano(0).plusHours(1)
        while (mark.hour % 6 != 0) mark = mark.plusHours(1)
        val fmt = DateTimeFormatter.ofPattern("h a")
        while (mark.toEpochSecond() <= t1) {
            val px = x(mark.toEpochSecond().toDouble())
            drawLine(label.copy(alpha = 0.25f), Offset(px, 0f), Offset(px, h), 0.5f)
            drawContext.canvas.nativeCanvas.drawText(mark.format(fmt), px + 2.dp.toPx(), size.height - 2.dp.toPx(), paint)
            mark = mark.plusHours(6)
        }
    }
}

@Composable
private fun UptimeTile(g: Glance, open: () -> Unit) {
    val p = Triage.palette
    val now = System.currentTimeMillis() / 1000.0
    val up = now - (g.boot ?: now)
    Tile("Up and running", onClick = open) {   // what starts with it
        Text(Fmt.span(up), style = hero(30f), color = p.text)
        g.boot?.let {
            Caption("since " + Instant.ofEpochSecond(it.toLong()).atZone(ZoneId.systemDefault())
                .format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)))
        }
        g.beats?.let { Caption("≈ ${NumberFormat.getIntegerInstance().format(it.toLong())} heartbeats since then") }
        Caption(HomeText.restartAdvice(up))
    }
}

@Composable
private fun MacTile(g: Glance, mac: String, os: String, pc: Boolean, open: () -> Unit) {
    val p = Triage.palette
    Tile("Your $mac", onClick = open) {   // its drives' health
        g.setup?.let { Text(HomeText.age(it, System.currentTimeMillis() / 1000.0), style = hero(30f), color = p.text, maxLines = 1) }
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            g.chip?.let { Spec(Icons.Filled.DeveloperBoard, it) }
            g.memTotal?.let { Spec(Icons.Filled.Memory, "${Fmt.mem(it)} memory") }
            g.os?.let { Spec(Icons.Filled.Info, it) }
        }
    }
}

@Composable
private fun Spec(icon: ImageVector, text: String) {
    val p = Triage.palette
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(icon, null, Modifier.size(14.dp), tint = p.secondary)
        Caption(text)
    }
}

@Composable
private fun HungryTile(g: Glance, os: String, open: () -> Unit) {
    val p = Triage.palette
    val (apps, sys) = HomeText.hungry(g)
    Tile("Hungriest this week", onClick = open) {
        apps.firstOrNull()?.let { first ->
            Text(first.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = p.text)
            Caption("busiest app ${(first.share * 100).toInt()}% of the time")
        }
        for (a in apps.drop(1).take(3)) {
            Row { Caption(a.name, p.text, Modifier.weight(1f)); Caption("${(a.share * 100).toInt()}%") }
        }
        sys?.let { Text("$os itself (indexing, updates, backups) led ${(it.share * 100).toInt()}% of the time", style = MaterialTheme.typography.labelSmall, color = p.secondary) }
    }
}
