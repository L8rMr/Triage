package com.alenlvovich.triage.feature.home

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.NorthEast
import androidx.compose.material.icons.filled.BatteryFull
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.HourglassBottom
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.DeveloperBoard
import androidx.compose.material.icons.filled.Info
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
import androidx.compose.ui.text.font.FontFamily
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
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.vitalColor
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

/** The Mac's Home "At a Glance" dashboard, on the phone. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(nav: NavHostController) {
    val w = words()
    val link by Core.repo.link.collectAsState()
    val vitals by link.vitals.collectAsState()
    val phase by link.phase.collectAsState()
    val reconnecting by link.reconnecting.collectAsState()
    val info by link.info.collectAsState()
    val name by link.macName.collectAsState()
    val justPaired by link.justPaired.collectAsState()
    val worksAway by link.worksAway.collectAsState()
    var glance by remember { mutableStateOf<Glance?>(null) }
    var refreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    // a dropped or reconnecting link means these are the last real numbers
    val offline = reconnecting || phase != Phase.Ready

    HelpBar(null, "Your ${w.mac} at a glance: heart rate (how hard it's working), storage, memory, and battery. Tap any tile to act on it: Storage maps what's using the disk, Memory lists apps you can quit, and the rest open their tools. Amber “last reading” means you're offline and these numbers are old.")

    LaunchedEffect(link) {
        glance = null
        while (true) {
            runCatching { Core.repo.fetch<Glance>("glance") }.getOrNull()?.let { glance = it }
            delay(60_000)
        }
    }

    ThemeBackdrop {
        PullToRefreshBox(refreshing, onRefresh = {
            scope.launch { refreshing = true; runCatching { Core.repo.fetch<Glance>("glance") }.getOrNull()?.let { glance = it }; refreshing = false }
        }) {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val n = HomeText.columns(maxWidth.value)
                val pairs = HomeText.pairs(maxWidth.value, LocalDensity.current.fontScale)
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    com.alenlvovich.triage.feature.alerts.AskCard()      // an AI agent waiting for an answer
                    Header(vitals, offline, info?.user, name, justPaired, worksAway, w.mac) { link.justPaired.value = false }
                    val hidden by Core.theme.hidden.collectAsState()
                    if (!offline) vitals?.let { v ->
                        AttentionCard(HomeText.attention(if (v.diskTotal > 0) 1 - v.diskFreeFraction else 0.0, v.memFraction,
                            v.top?.filter { it.system != true }?.maxByOrNull { it.memory }?.name, v.battery?.percent, v.battery?.onAC ?: true),
                            free = { nav.openTool("space") }, apps = { com.alenlvovich.triage.feature.apps.AppsLaunch.sort = "mem"; nav.navigate(Routes.APPS) })
                    }
                    var now = 0       // how many of the tiles are the live numbers, which go two by two
                    val tiles = buildList<@Composable () -> Unit> {
                        fun tile(id: String, t: @Composable () -> Unit) { if ("home.$id" !in hidden) add(t) }
                        // every tile goes where you'd act on what it shows, like the computer's own Home
                        val apps = { by: String -> com.alenlvovich.triage.feature.apps.AppsLaunch.sort = by; nav.navigate(Routes.APPS) }
                        tile("heart") { HeartTile(vitals, offline, small = pairs) { nav.navigate(Routes.HEART) } }
                        tile("storage") { StorageTile(vitals, map = { nav.openTool("diskmap") }, free = { nav.openTool("space") }, small = pairs) }
                        tile("memory") { MemoryTile(vitals, small = pairs) { apps("mem") } }
                        vitals?.battery?.let { tile("battery") { BatteryTile(vitals!!) { apps("cpu") } } }
                        now = size
                        glance?.let { g ->
                            tile("screentime") { ScreenTimeTile(g) { apps("cpu") } }
                            tile("heartday") { HeartDayTile(g) { nav.openTool("history") } }
                            tile("uptime") { UptimeTile(g) { nav.openTool("startup") } }
                            tile("computer") { MacTile(g, w.mac, w.os, link.isPC) { nav.openTool("drives") } }
                            if (g.hungry.isNotEmpty()) tile("hungry") { HungryTile(g, w.os) { apps("cpu") } }
                        }
                    }
                    // a real grid: every tile in a row stretches to the tallest one, so edges line up
                    Column(verticalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.animateContentSize()) {
                        // an odd one out (a desktop computer has no battery) goes first, full width
                        val rows = if (pairs) tiles.take(now % 2).chunked(1) + tiles.take(now).drop(now % 2).chunked(2) + tiles.drop(now).chunked(1) else tiles.chunked(n)
                        for (row in rows) {
                            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                for (i in 0 until (if (pairs) row.size else n)) {
                                    Box(Modifier.weight(1f).fillMaxHeight()) { row.getOrNull(i)?.invoke() }
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
}

@Composable
private fun Header(v: Vitals?, offline: Boolean, user: String?, name: String, justPaired: Boolean, worksAway: Boolean?, mac: String, onDismissReach: () -> Unit) {
    val p = Triage.palette
    val now = LocalDateTime.now()
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(now.format(DateTimeFormatter.ofPattern("EEEE, MMMM d")), style = MaterialTheme.typography.labelMedium, color = p.secondary)
        Text(HomeText.greeting(now.hour, user), style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold, color = p.text)
        Text(HomeText.status(v, name), style = MaterialTheme.typography.bodyMedium, color = p.secondary, minLines = 2, maxLines = 2, overflow = TextOverflow.Ellipsis)
        com.alenlvovich.triage.ui.nav.HeartbeatChips()
        if (offline && v != null) {
            // not connected: what's below is the computer's last real reading, so say how old it is
            var tick by remember { mutableLongStateOf(System.currentTimeMillis()) }
            LaunchedEffect(Unit) { while (true) { delay(1000); tick = System.currentTimeMillis() } }
            Row(Modifier.background(p.heat.copy(alpha = 0.12f), RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Icon(Icons.Filled.Schedule, null, Modifier.size(14.dp), tint = p.heat)
                Text("Not connected · last reading ${HomeText.ago(tick / 1000.0 - v.t)} ago", style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.SemiBold, color = p.heat)
            }
        }
        // just paired: say now whether it'll work away from home, not later on a street corner
        if (justPaired && worksAway != null) {
            Box(Modifier.padding(top = 8.dp)) { ReachVerdict(worksAway, mac) { onDismissReach() } }
        }
    }
}

/** The one thing worth doing something about, with the button that does it. Nothing here when all is well. */
@Composable
private fun AttentionCard(a: HomeText.Attention?, free: () -> Unit, apps: () -> Unit) {
    val p = Triage.palette
    val (icon, text, cta) = when (a) {
        null -> return
        is HomeText.Attention.Disk -> Triple(Icons.Filled.Storage, "The disk is ${a.usedPercent}% full", "Free up space")
        is HomeText.Attention.Memory -> Triple(Icons.Filled.Memory, if (a.app != null) "Memory is nearly full. ${a.app} is using the most" else "Memory is nearly full", "See apps")
        is HomeText.Attention.Battery -> Triple(Icons.Filled.BatteryFull, "The battery is at ${a.percent}%. Plug it in soon", null)
    }
    val go = if (a is HomeText.Attention.Disk) free else apps
    Row(Modifier.fillMaxWidth().themedCard().let { if (cta != null) it.clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = go) else it }.padding(14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, null, Modifier.size(20.dp), tint = p.heat)
        Text(text, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
        if (cta != null) Text(cta, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.accent)
    }
}

/** A tile: the label in the tile's color, a ↗ when tapping it goes further, then what it shows. The whole tile is the
 *  button (a lone arrow in the corner was easy to miss, and went to the wrong place). */
@Composable
private fun Tile(title: String, icon: ImageVector, tint: Color, onClick: (() -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    val m = Modifier.fillMaxSize().themedCard()
        .let { if (onClick != null) it.clickable(onClickLabel = "Open $title", role = androidx.compose.ui.semantics.Role.Button, onClick = onClick) else it }
        .padding(16.dp)
    Column(m, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, Modifier.size(14.dp), tint = tint)
            Spacer(Modifier.width(6.dp))
            Text(title.uppercase(), style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold, color = tint, modifier = Modifier.weight(1f), maxLines = 1)
            if (onClick != null) Icon(Icons.Filled.NorthEast, null, Modifier.size(16.dp), tint = p.secondary)   // the iPhone's arrow.up.right
        }
        content()
    }
}

@Composable
private fun Caption(text: String, color: Color = Triage.palette.secondary, modifier: Modifier = Modifier) =
    Text(text, modifier, style = MaterialTheme.typography.bodySmall, color = color)

@Composable
private fun HeartTile(v: Vitals?, offline: Boolean, small: Boolean = false, open: () -> Unit) {
    val p = Triage.palette
    val lost = offline && v != null
    val c = if (lost) p.heat else pulseColor(v?.bpm ?: 60.0)
    val shown = v ?: sample
    Tile("Heart", Icons.Filled.Favorite, c, onClick = open) {
        val label = if (v == null) "Waiting for the first reading" else if (lost) "Leads off. No live reading." else "Heart rate ${shown.bpm.toInt()} beats per minute, ${v.status ?: ""}"
        Row(Modifier.semantics(mergeDescendants = true) { contentDescription = label }, verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(if (lost) "---" else "${Math.round(shown.bpm)}", style = hero(38f), color = c, maxLines = 1, modifier = Modifier.redacted(v == null))
            Text("bpm", style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace), color = p.secondary, modifier = Modifier.padding(bottom = 6.dp))
            Spacer(Modifier.weight(1f))
            if (!small || lost) Text(if (lost) "LEADS OFF" else v?.status ?: "", color = c, maxLines = 1, modifier = Modifier.padding(bottom = 6.dp),
                style = if (lost) MaterialTheme.typography.labelMedium.copy(fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold)
                        else MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold))
        }
        EcgView(v?.bpm ?: 60.0, c, Modifier.fillMaxWidth().height(54.dp), flat = v == null || lost)
    }
}

@Composable
private fun StorageTile(v0: Vitals?, map: () -> Unit, free: () -> Unit, small: Boolean = false) {
    val v = v0 ?: sample
    val stress = HomeText.diskStress(v)
    Tile("Storage", Icons.Filled.Storage, vitalColor(stress), onClick = map) {
        Column(Modifier.redacted(v0 == null), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(Fmt.bytes(v.diskFree), style = hero(30f), color = Triage.palette.text, maxLines = 1)
            Caption("free of ${Fmt.bytes(v.diskTotal)}")
            LevelBar(1 - v.diskFreeFraction, stress = stress)
        }
        // the tile opens the map of what's using it; this goes straight to cleaning up
        if (!small) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            androidx.compose.material3.AssistChip(onClick = map, label = { Text("What's using it") })
            androidx.compose.material3.AssistChip(onClick = free, label = { Text("Free up space") })
        }
    }
}

@Composable
private fun MemoryTile(v0: Vitals?, small: Boolean = false, open: () -> Unit) {
    val v = v0 ?: sample
    val stress = HomeText.memStress(v)
    Tile("Memory", Icons.Filled.Memory, vitalColor(stress), onClick = open) {
        Column(Modifier.redacted(v0 == null), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(Fmt.mem(v.memUsed), style = hero(30f), color = Triage.palette.text, maxLines = 1)
            Caption("of ${Fmt.mem(v.memTotal)}" + if ((v.swap ?: 0.0) > 0) " · swap ${Fmt.mem(v.swap ?: 0.0)}" else "")
            LevelBar(v.memFraction, stress = stress)
        }
        if (!small) Caption("Tap to see what's using it, and quit apps")
    }
}

@Composable
private fun BatteryTile(v: Vitals, open: () -> Unit) {
    val p = Triage.palette
    val b = v.battery ?: return
    val low = HomeText.batteryLow(b)
    Tile("Battery", Icons.Filled.BatteryFull, if (low) p.warn else p.accent, onClick = open) {   // what's draining it
        Text("${b.percent.toInt()}%", style = hero(30f), color = p.text)
        Caption(HomeText.batteryLine(b))
        LevelBar(b.percent / 100, stress = if (low) 1.0 else 0.0, color = if (p.oneBit) null else if (low) p.warn else p.accent)
    }
}

@Composable
private fun ScreenTimeTile(g: Glance, open: () -> Unit) {
    val p = Triage.palette
    Tile("Screen time today", Icons.Filled.HourglassBottom, p.accent, onClick = open) {
        Text(Fmt.span(g.todayTotal), style = hero(30f), color = p.text)
        val top = g.today.firstOrNull()?.secs ?: 1.0
        // big text: name and time on one line, the bar under them, nothing cut off
        val stacked = LocalDensity.current.fontScale > 1.3f
        for (a in g.today.take(5)) {
            if (!stacked) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(a.name, Modifier.width(92.dp), style = MaterialTheme.typography.bodySmall, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    LevelBar(a.secs / maxOf(top, 1.0), Modifier.weight(1f), color = p.accent)
                    Text(Fmt.span(a.secs), Modifier.width(52.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary, textAlign = TextAlign.End)
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Row { Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = p.text); Text(Fmt.span(a.secs), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                    LevelBar(a.secs / maxOf(top, 1.0), color = p.accent)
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
            drawRoundRect(if (d.label == "Today") p.accent else p.accent.copy(alpha = 0.35f), Offset(x, size.height - labelH - h), Size(bw, h),
                androidx.compose.ui.geometry.CornerRadius(3.dp.toPx()))
            drawContext.canvas.nativeCanvas.drawText(d.label.take(3), i * slot + slot / 2, size.height - 2.dp.toPx(), paint)
        }
    }
}

@Composable
private fun HeartDayTile(g: Glance, open: () -> Unit) {
    val p = Triage.palette
    Tile("Heart, last 24 hours", Icons.Filled.MonitorHeart, p.accent, onClick = open) {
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
    Tile("Up and running", Icons.Filled.PowerSettingsNew, p.accent, onClick = open) {   // what starts with it
        Text(Fmt.span(up), style = hero(30f), color = p.text)
        g.boot?.let {
            Caption("since " + Instant.ofEpochSecond(it.toLong()).atZone(ZoneId.systemDefault())
                .format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)))
        }
        g.beats?.let { Caption("≈ ${NumberFormat.getIntegerInstance().format(it.toLong())} heartbeats since then", p.accent) }
        Caption(HomeText.restartAdvice(up))
    }
}

@Composable
private fun MacTile(g: Glance, mac: String, os: String, pc: Boolean, open: () -> Unit) {
    val p = Triage.palette
    Tile("Your $mac", if (pc) Icons.Filled.Computer else Icons.Filled.LaptopMac, p.accent, onClick = open) {   // its drives' health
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
    Tile("Hungriest this week", Icons.Filled.LocalFireDepartment, p.heat, onClick = open) {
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
