package com.alenlvovich.triage.ui.skins.classic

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
import androidx.compose.material.icons.filled.BatteryFull
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.DeveloperBoard
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.HourglassBottom
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.NorthEast
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.models.Battery
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.Monogram
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Triage
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Before the first reading: made-up numbers in the right shapes, drawn covered. */
private val sample = Vitals(t = 0.0, bpm = 72.0, cpu = 12.0, memUsed = 9e9, memTotal = 16e9, swap = 1e9, diskFree = 240e9, diskTotal = 500e9)

/** The date, a greeting, one plain line, then cards: the heart, storage, and memory in big numbers, and the day at a glance. */
@Composable
internal fun TcHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val scale = LocalDensity.current.fontScale; val t = MaterialTheme.typography
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val page = maxWidth; val wide = page > 640.dp; val side = if (wide) 24.dp else 16.dp
        val pairs = !wide && page >= 350.dp && scale <= 1.15f
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = side).padding(top = if (wide) 18.dp else 4.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(LocalDate.now().format(DateTimeFormatter.ofPattern("EEEE, MMMM d")), style = t.labelLarge, color = p.secondary)
                skin.Title(s.greeting, TitleKind.Page, Modifier)
                Text(s.sentence, style = t.bodyLarge, color = p.secondary)
                HomeNotes(s)
            }
            if (s.needs.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { for (n in s.needs) skin.Need(n, Modifier) }
            else if (!s.offline && s.vitals != null) Row(Modifier.fillMaxWidth().themedCard().padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Filled.CheckCircle, null, Modifier.size(20.dp), tint = p.good)
                Text("Nothing to fix right now", style = t.bodyMedium, color = p.secondary)
            }

            val room = if (pairs) (page - side * 2 - 14.dp) / 2 - 32.dp else if (wide) (page - side * 2 - 28.dp) / 3 - 32.dp else page - side * 2 - 32.dp
            val big = buildList<@Composable () -> Unit> {
                if (s.shows("heart")) add { HeartCard(s) }
                if (s.shows("storage")) add { StorageCard(s, room) }
                if (s.shows("memory")) add { MemoryCard(s, room) }
            }
            // two by two on a phone, and an odd one out goes first, full width; three in a row with room
            if (big.isNotEmpty()) Rows(if (wide) big.chunked(3) else if (pairs) big.take(big.size % 2).chunked(1) + big.drop(big.size % 2).chunked(2) else big.chunked(1))

            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Caps("Quick actions", Modifier.padding(start = 2.dp))
                for (row in s.actions.chunked(if (scale > 1.3f && !wide) 2 else 4)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (a in row) skin.Round(a, Modifier.weight(1f).fillMaxHeight()) }
            }
            com.alenlvovich.triage.feature.alerts.NotifyCard()
            val g = s.glance; val v = s.vitals
            val tiles = buildList<@Composable () -> Unit> {
                if (g != null) {
                    if (s.shows("screentime")) add { ScreenTime(g) { s.openApps("cpu") } }
                    if (s.shows("heartday")) add { HeartDay(g) { s.openTool("history") } }
                    if (s.shows("uptime")) add { UpTime(g) { s.openTool("startup") } }
                    if (s.shows("computer")) add { YourComputer(g, s.words.mac, s.pc) { s.openTool("drives") } }
                    if (g.hungry.isNotEmpty() && s.shows("hungry")) add { Hungriest(g, s.words.os) { s.openApps("cpu") } }
                }
                v?.battery?.let { b -> if (s.shows("battery")) add { BatteryCard(b, s.levels.firstOrNull { it.id == "battery" }?.open ?: s.openHeart) } }
            }
            if (tiles.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Caps("At a glance", Modifier.padding(start = 2.dp)); Rows(tiles.chunked(HomeText.columns(page.value))) }
        }
    }
}

/** A real grid: every card in a row is as tall as the tallest, and a row that isn't full shares the width. */
@Composable
private fun Rows(rows: List<List<@Composable () -> Unit>>) = Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
    for (row in rows) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(14.dp)) { for (c in row) Box(Modifier.weight(1f).fillMaxHeight()) { c() } }
}

// MARK: The three big cards

@Composable
private fun BigCard(title: String, icon: ImageVector, tint: Color, open: () -> Unit, link: String, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize().themedCard().clickable(onClickLabel = link, role = Role.Button, onClick = open).padding(16.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) { Icon(icon, null, Modifier.size(15.dp), tint = p.say(tint, true)); Caps(title) }
        content()
        Spacer(Modifier.weight(1f))
        Go(link)
    }
}

/** As big as fits on one line: these letters are all one width. */
@Composable
private fun Figure(text: String, color: Color, room: Dp, modifier: Modifier = Modifier) {
    val fits = room.value / LocalDensity.current.fontScale / (0.61f * text.length.coerceAtLeast(1))
    Text(text, modifier, style = LocalSkin.current.number(Triage.palette, minOf(30f, fits)), color = color, maxLines = 1, softWrap = false)
}

@Composable
private fun HeartCard(s: HomeState) {
    val p = Triage.palette; val h = s.heart; val t = MaterialTheme.typography; val waiting = s.vitals == null
    val c = if (h.live) pulseColor(h.bpm ?: 60.0) else if (waiting) p.good else p.heat
    BigCard("Heart", Icons.Filled.Favorite, c, s.openHeart, "Open") {
        Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = h.spoken }, verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(h.number?.toString() ?: if (waiting) "72" else "---", Modifier.redacted(waiting), style = LocalSkin.current.number(p, 38f), color = c, maxLines = 1)
            Text("bpm", Modifier.padding(bottom = 6.dp), style = t.bodyMedium.copy(fontFamily = FontFamily.Monospace), color = p.secondary)
            Text(h.status, Modifier.weight(1f).padding(bottom = 6.dp), style = t.titleSmall, fontWeight = FontWeight.SemiBold, color = p.say(c), textAlign = TextAlign.End)
        }
        EcgView(h.bpm ?: 60.0, if (h.live) c else p.secondary, Modifier.fillMaxWidth().height(54.dp), flat = !h.live, plain = true, said = "")
    }
}

@Composable
private fun StorageCard(s: HomeState, room: Dp) {
    val p = Triage.palette; val v = s.vitals ?: sample; val stress = HomeText.diskStress(v); val c = p.reading("storage", stress)
    BigCard("Storage", Icons.Filled.Storage, c, { s.openTool("space") }, "Free up space") {
        Column(Modifier.redacted(s.vitals == null), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Figure(Fmt.bytes(v.diskFree), p.say(c, true), room)
            TcMeter(MeterSpec(1 - v.diskFreeFraction, stress, HomeText.DISK_MARK, c), Modifier)
            Text("free of ${Fmt.bytes(v.diskTotal)}", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
    }
}

@Composable
private fun MemoryCard(s: HomeState, room: Dp) {
    val p = Triage.palette; val v = s.vitals ?: sample; val stress = HomeText.memStress(v); val c = p.reading("memory", stress); val swap = v.swap ?: 0.0
    BigCard("Memory", Icons.Filled.Memory, c, { s.openApps("mem") }, "See apps") {
        Column(Modifier.redacted(s.vitals == null), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Figure(Fmt.mem(v.memUsed), p.say(c, true), room)
            TcMeter(MeterSpec(v.memFraction, stress, HomeText.MEMORY_MARK, c), Modifier)
            Text("of ${Fmt.mem(v.memTotal)}" + if (swap > 0) ", and ${Fmt.mem(swap)} on disk" else "", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
    }
}

// MARK: At a glance

/** A card with a big soft circle in its corner. The whole card is the button. */
@Composable
private fun GlanceCard(title: String, icon: ImageVector, tint: Color, open: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    val p = Triage.palette; val soft = tint.copy(alpha = if (p.dark) 0.18f else 0.10f)
    Column(Modifier.fillMaxSize().themedCard().clickable(onClickLabel = "Open $title", role = Role.Button, onClick = open)
        .drawBehind { drawCircle(soft, 92.dp.toPx(), Offset(size.width - 40.dp.toPx(), 30.dp.toPx())) }.padding(16.dp), verticalArrangement = Arrangement.spacedBy(9.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            Box(Modifier.size(26.dp).background(tint.copy(alpha = 0.2f), RoundedCornerShape(7.dp)), contentAlignment = Alignment.Center) { Icon(icon, null, Modifier.size(16.dp), tint = p.say(tint, true), name = null) }
            Caps(title, Modifier.weight(1f))
            Icon(Icons.Filled.NorthEast, null, Modifier.size(15.dp), tint = p.secondary)
        }
        content()
    }
}

/** "71 bpm average": the figure, and quiet words on its line. */
@Composable
private fun Said(figure: String, words: String = "", modifier: Modifier = Modifier) {
    val small = MaterialTheme.typography.bodyMedium
    Text(buildAnnotatedString {
        append(figure)
        if (words.isNotEmpty()) { pushStyle(SpanStyle(fontSize = small.fontSize, fontWeight = FontWeight.Normal, color = Triage.palette.secondary)); append("  $words"); pop() }
    }, modifier, style = MaterialTheme.typography.headlineMedium.copy(letterSpacing = (-0.3).sp), fontWeight = FontWeight.Bold, color = Triage.palette.text)
}

@Composable
private fun Small(text: String, modifier: Modifier = Modifier, color: Color = Triage.palette.secondary) = Text(text, modifier, style = MaterialTheme.typography.bodySmall, color = color)

@Composable
private fun ScreenTime(g: Glance, open: () -> Unit) {
    val p = Triage.palette; val tint = p.of(Hue.Time); val most = maxOf(g.today.maxOfOrNull { it.secs } ?: 1.0, 1.0)
    GlanceCard("Screen time today", Icons.Filled.HourglassBottom, tint, open) {
        Said(if (g.todayTotal < 60) "Just started" else Fmt.span(g.todayTotal))
        for (a in g.today.take(5)) {
            val part = (a.secs / most).toFloat().coerceIn(0.05f, 1f)
            val bar = @Composable { m: Modifier -> Box(m.height(8.dp)) { Box(Modifier.fillMaxWidth(part).fillMaxHeight().background(Brush.horizontalGradient(listOf(tint, tint.copy(alpha = 0.45f))), Pill)) } }
            if (large()) Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { Row { Small(a.name, Modifier.weight(1f), p.text); Small(Fmt.span(a.secs)) }; bar(Modifier.fillMaxWidth()) }
            else Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(a.name, Modifier.width(104.dp), style = MaterialTheme.typography.bodySmall, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                bar(Modifier.weight(1f))
                Text(Fmt.span(a.secs), Modifier.width(58.dp), style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace), color = p.secondary, textAlign = TextAlign.End, maxLines = 1)
            }
        }
        if (g.week.any { it.secs > 0 }) Week(g.week, tint, Modifier.fillMaxWidth().padding(top = 4.dp).height(76.dp))
    }
}

/** Words under a chart, drawn: they grow with the phone's text a little, and never into each other. */
@Composable
private fun chartWords(): android.graphics.Paint {
    val p = Triage.palette; val d = LocalDensity.current; val face = Triage.face
    return android.graphics.Paint().apply { isAntiAlias = true; typeface = face; color = p.secondary.toArgb(); textSize = with(d) { 11.dp.toPx() } * minOf(d.fontScale, 1.3f) }
}

/** The week as bars that fade toward the bottom, today's bright. */
@Composable
private fun Week(days: List<Glance.Day>, tint: Color, modifier: Modifier) {
    val words = chartWords().apply { textAlign = android.graphics.Paint.Align.CENTER }
    Canvas(modifier) {
        val most = days.maxOf { it.secs }.coerceAtLeast(1.0); val foot = words.textSize * 1.4f; val h = size.height - foot; val slot = size.width / days.size; val w = minOf(slot * 0.62f, 40.dp.toPx())
        days.forEachIndexed { i, d ->
            val today = d.label == "Today"; val tall = maxOf((d.secs / most * h).toFloat(), if (d.secs > 0) 3.dp.toPx() else 0f); val x = i * slot + (slot - w) / 2
            if (tall > 0) drawRoundRect(Brush.verticalGradient(listOf(tint.copy(alpha = if (today) 1f else 0.75f), tint.copy(alpha = 0.3f)), h - tall, h), Offset(x, h - tall), Size(w, tall), CornerRadius(4.dp.toPx()))
            drawContext.canvas.nativeCanvas.drawText(if (today) d.label else d.label.take(3), i * slot + slot / 2, size.height - 2.dp.toPx(), words)
        }
    }
}

@Composable
private fun HeartDay(g: Glance, open: () -> Unit) {
    val p = Triage.palette; val c = p.good; val zone = ZoneId.systemDefault()
    GlanceCard("Heart, last 24 hours", Icons.Filled.MonitorHeart, c, open) {
        Said("${g.heartAvg.toInt()}", "bpm average")
        if (g.heart.size > 1) {
            Area(g.heart, c, Modifier.fillMaxWidth().height(92.dp))
            val calm = 100 * g.heart.count { Level.ofBpm(it.bpm) == Level.Normal } / g.heart.size; val peak = g.heart.maxBy { it.bpm }
            Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
                // the points are averages, so a short peak can be missing from them: don't say it was calm all day beside it
                if (calm < 100 || g.heartPeak < 100) Fact("Calm", "$calm%")
                Fact("Peak", "${g.heartPeak.toInt()} at ${Instant.ofEpochSecond(peak.t.toLong()).atZone(zone).format(DateTimeFormatter.ofPattern("h:mm a"))}")
            }
        }
    }
}

@Composable
private fun Fact(name: String, value: String) = Column(Modifier.semantics(mergeDescendants = true) {}) { Caps(name); Text(value, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = Triage.palette.text) }

/** bpm over the day: its color fading out under a line, an hour named every six. */
@Composable
private fun Area(beats: List<Glance.Beat>, c: Color, modifier: Modifier) {
    val words = chartWords(); val faint = Triage.palette.secondary.copy(alpha = 0.22f)
    Canvas(modifier) {
        val foot = words.textSize * 1.4f; val h = size.height - foot; val t0 = beats.first().t; val t1 = maxOf(beats.last().t, t0 + 1); val lo = minOf(55.0, beats.minOf { it.bpm } - 4); val hi = maxOf(110.0, beats.maxOf { it.bpm } + 6)
        fun x(t: Double) = ((t - t0) / (t1 - t0) * size.width).toFloat()
        fun y(b: Double) = (h - (b.coerceIn(lo, hi) - lo) / (hi - lo) * h).toFloat()
        val line = Path(); beats.forEachIndexed { i, b -> if (i == 0) line.moveTo(x(b.t), y(b.bpm)) else line.lineTo(x(b.t), y(b.bpm)) }
        val under = Path().apply { addPath(line); lineTo(size.width, h); lineTo(0f, h); close() }
        drawPath(under, Brush.verticalGradient(listOf(c.copy(alpha = 0.45f), c.copy(alpha = 0f)), 0f, h))
        drawPath(line, c, style = Stroke(1.75.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        val hour = DateTimeFormatter.ofPattern("h a")
        var mark = Instant.ofEpochSecond(t0.toLong()).atZone(ZoneId.systemDefault()).withMinute(0).withSecond(0).withNano(0).plusHours(1)
        while (mark.hour % 6 != 0) mark = mark.plusHours(1)
        while (mark.toEpochSecond() <= t1) {
            val at = x(mark.toEpochSecond().toDouble()); val word = mark.format(hour)
            drawLine(faint, Offset(at, 0f), Offset(at, h), 1f)
            if (at + words.measureText(word) + 4 <= size.width) drawContext.canvas.nativeCanvas.drawText(word, at + 2.dp.toPx(), size.height - 2.dp.toPx(), words)
            mark = mark.plusHours(6)
        }
    }
}

@Composable
private fun UpTime(g: Glance, open: () -> Unit) {
    val p = Triage.palette; val now = System.currentTimeMillis() / 1000.0; val up = now - (g.boot ?: now); val long = up > 14 * 86_400
    val c = if (long) p.of(Hue.Heat) else p.good
    GlanceCard("Up and running", Icons.Filled.PowerSettingsNew, c, open) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            // full at two weeks, when a restart starts to help
            Box(contentAlignment = Alignment.Center) {
                val part = (up / (14 * 86_400)).toFloat().coerceIn(0.01f, 1f)
                Canvas(Modifier.size(62.dp)) {
                    val w = 8.dp.toPx(); val at = Offset(w / 2, w / 2); val s = Size(size.width - w, size.height - w)
                    drawArc(c.copy(alpha = 0.16f), 0f, 360f, false, at, s, style = Stroke(w)); drawArc(c, -90f, 360f * part, false, at, s, style = Stroke(w, cap = StrokeCap.Round))
                }
                Icon(Icons.Filled.PowerSettingsNew, null, Modifier.size(22.dp), tint = p.say(c, true))
            }
            Column {
                Said(Fmt.span(up))
                g.boot?.let { Small("since " + Instant.ofEpochSecond(it.toLong()).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("MMM d 'at' h:mm a"))) }
            }
        }
        g.beats?.let { Small("≈ ${NumberFormat.getIntegerInstance().format(it.toLong())} heartbeats since then", color = p.say(c)) }
        Small(HomeText.restartAdvice(up))
    }
}

@Composable
private fun YourComputer(g: Glance, mac: String, pc: Boolean, open: () -> Unit) {
    val p = Triage.palette
    GlanceCard("Your $mac", if (pc) Icons.Filled.Computer else Icons.Filled.LaptopMac, p.of(Hue.Computer), open) {
        g.setup?.let { Said(HomeText.age(it, System.currentTimeMillis() / 1000.0).removeSuffix(" old"), "old") }
        for ((icon, text) in listOfNotNull(g.chip?.let { Icons.Filled.DeveloperBoard to it }, g.memTotal?.let { Icons.Filled.Memory to "${Fmt.mem(it)} memory" }, g.os?.let { Icons.Filled.Info to it }))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) { Icon(icon, null, Modifier.size(16.dp), tint = p.secondary); Small(text) }
    }
}

@Composable
private fun Hungriest(g: Glance, os: String, open: () -> Unit) {
    val p = Triage.palette; val (apps, sys) = HomeText.hungry(g)
    GlanceCard("Hungriest this week", Icons.Filled.LocalFireDepartment, p.of(Hue.Heat), open) {
        apps.firstOrNull()?.let { first ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Monogram(first.name)
                Column { Text(first.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = p.text); Small("busiest app ${(first.share * 100).toInt()}% of the time") }
            }
        }
        for (a in apps.drop(1).take(3)) Row { Small(a.name, Modifier.weight(1f), p.text); Small("${(a.share * 100).toInt()}%") }
        sys?.let { Small("$os itself (indexing, updates, and backups) led ${(it.share * 100).toInt()}% of the time.") }
    }
}

@Composable
private fun BatteryCard(b: Battery, open: () -> Unit) {
    val p = Triage.palette; val stress = HomeText.batteryStress(b); val health = b.health?.takeIf { it > 0 }
    val c = if (stress >= 0.6) p.reading("battery", stress) else if (health != null && health < 75) p.of(Hue.Heat) else p.good
    val how = if (b.charging) "charging" else if (b.onAC) "plugged in" else "not plugged in"
    GlanceCard("Battery", Icons.Filled.BatteryFull, c, open) {
        if (health != null) Said("${health.toInt()}%", "of its original capacity") else Said("${b.percent.toInt()}%", how)
        TcMeter(MeterSpec(b.percent / 100, stress, HomeText.BATTERY_MARK, c), Modifier)
        if (health != null) Small("${b.percent.toInt()}% now, $how", color = if (stress >= 0.6) p.say(c) else p.secondary)
        b.cycles?.takeIf { it > 0 }?.let { Small("$it of about 1,000 charge cycles") }
    }
}
