package com.alenlvovich.triage.ui.skins.xp

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.feature.alerts.NotifyCard
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.TabWord
import com.alenlvovich.triage.ui.theme.Triage
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** The big screen, with the word and the number under it. */
@Composable
private fun Screen(h: HeartNow, tall: Dp, place: PulsePlace, open: (() -> Unit)?, tail: @Composable () -> Unit) = Column(Modifier.fillMaxWidth().background(X.screen).drawWithContent {
    drawContent(); val u = 1.dp.toPx(); drawRect(hx(0x5B7391), size = Size(size.width, u)); drawRect(hx(0xC3D2E2), Offset(0f, size.height - u), Size(size.width, u))
}) {
    Box(Modifier.fillMaxWidth().height(tall).paper(12.dp)) { PulseButton(h, Modifier.fillMaxSize().graphicsLayer { clip = true }, place, open) }
    Hair(X.grid)
    Row(Modifier.fillMaxWidth().let { m -> if (open == null) m else m.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open) }.heightIn(min = 36.dp).padding(horizontal = 14.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(h.word, Modifier.alignByBaseline(), style = tahoma(19, true), color = X.ink(h), maxLines = 1)
        h.number?.let { Text("$it bpm", Modifier.alignByBaseline(), style = tahoma(16), color = X.ink(h), maxLines = 1) }
        Spacer(Modifier.weight(1f))
        tail()
    }
}

/** Two columns on a wide page, one after the other on a phone. */
@Composable
private fun Halves(wide: Boolean, left: @Composable () -> Unit, right: @Composable () -> Unit) {
    if (wide) Row { Column(Modifier.weight(1f)) { left() }; Box(Modifier.width(1.dp)); Column(Modifier.weight(1f)) { right() } } else Column { left(); right() }
}

/** A chart with its name on a strip, and an edge around both. */
@Composable
private fun Framed(title: String, content: @Composable ColumnScope.() -> Unit) = Column(Modifier.fillMaxWidth().sheet(edge = X.head)) { XpHead(title); Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = content) }

// MARK: Home

@Composable
internal fun XpHome(s: HomeState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val wide = maxWidth >= 640.dp && LocalDensity.current.fontScale < 1.3f
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Column(Modifier.fillMaxWidth().background(X.greeting).padding(horizontal = 14.dp, vertical = 10.dp)) {
            Text(s.greeting, style = MaterialTheme.typography.bodyMedium, color = Color.White)
            Text(s.sentence, Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = Color.White)
        }
        Column(Modifier.padding(horizontal = 12.dp)) { HomeNotes(s) }
        if (s.needs.isNotEmpty()) Column(Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { for (n in s.needs) XpNeed(n, Modifier) }
        Halves(wide, {
            if (s.shows("heart")) Screen(s.heart, 94.dp, PulsePlace.Page, s.openHeart) { if (LocalDensity.current.fontScale < 1.5f) { Text("Open Heart", style = MaterialTheme.typography.bodySmall, color = X.words); XpArrow(color = X.words) } }
            Four(s.actions, 7.dp, Modifier.fillMaxWidth().background(hx(0xEEF3FF)).hairBelow().padding(10.dp)) { a, m -> XpRound(a, m) }
        }) { Column(Modifier.redacted(s.vitals == null)) { for (l in s.levels) XpLevel(l, Modifier) } }
        Column(Modifier.padding(horizontal = 12.dp)) { NotifyCard() }
        More(s, wide)
    }
}

private class Fact(val icon: String, val title: String, val line: String, val go: () -> Unit)

/** The day so far, and the computer itself. The strip folds it away. */
@Composable
private fun More(s: HomeState, wide: Boolean) {
    val g = s.glance ?: return
    var shut by rememberSaveable { mutableStateOf(false) }
    val now = System.currentTimeMillis() / 1000.0; val zone = ZoneId.systemDefault()
    val time = s.shows("screentime"); val day = s.shows("heartday") && g.heart.size > 1; val (apps, itself) = HomeText.hungry(g)
    fun say(vararg parts: String?) = parts.filterNotNull().filter { it.isNotBlank() }.joinToString(". ") { it.trimEnd('.') } + "."
    val rows = listOfNotNull(
        if (time) Fact("forgotten", "Screen time today", say(Fmt.span(g.todayTotal), g.today.firstOrNull()?.let { "Mostly ${it.name}" })) { s.openApps("cpu") } else null,
        if (day) Fact("history", "Heart, last 24 hours", say("${g.heartAvg.toInt()} bpm", "Highest ${g.heartPeak.toInt()} bpm")) { s.openTool("history") } else null,
        if (s.shows("uptime")) Fact("startup", "Up and running", say(Fmt.span(now - (g.boot ?: now)), g.boot?.let { HomeText.restartAdvice(now - it) }, g.beats?.let { "About ${NumberFormat.getIntegerInstance().format(it.toLong())} heartbeats" })) { s.openTool("startup") } else null,
        if (s.shows("computer")) Fact("computer", "Your ${s.words.mac}", say(g.setup?.let { HomeText.age(it, now) } ?: g.model.orEmpty(), listOfNotNull(g.chip, g.memTotal?.let { "${Fmt.mem(it)} memory" }, g.os).joinToString(", "))) { s.openTool("drives") } else null,
        if (apps.isNotEmpty() && s.shows("hungry")) Fact("apps", "Busiest this week", say(apps.take(4).joinToString(", ") { "${it.name} ${(it.share * 100).toInt()}%" }, itself?.let { "${s.words.os} itself ${(it.share * 100).toInt()}%" })) { s.openApps("cpu") } else null,
    )
    if (rows.isEmpty()) return
    XpHead("More about this computer", Modifier.clickable(onClickLabel = if (shut) "Open" else "Close", role = Role.Button) { shut = !shut }.semantics { stateDescription = if (shut) "Closed" else "Open" }) {
        Canvas(Modifier.size(20.dp)) {
            val u = 1.dp.toPx(); drawCircle(Color.White); drawCircle(X.head, size.width / 2 - u / 2, style = Stroke(u))
            rotate(if (shut) 180f else 0f) { for (y in listOf(9.5f, 14f)) drawPath(Path().apply { moveTo(6 * u, y * u); lineTo(10 * u, (y - 4) * u); lineTo(14 * u, y * u) }, X.group, style = Stroke(1.6f * u)) }
        }
    }
    if (shut) return
    for (r in rows) XpLine(r.icon, r.title, r.line, Modifier.clickable(onClickLabel = "Open ${r.title}", role = Role.Button, onClick = r.go).semantics(mergeDescendants = true) {})
    val charts = listOfNotNull<@Composable () -> Unit>(if (time && g.today.isNotEmpty()) ({ ScreenTime(g) }) else null, if (day) ({ DayOfHeart(g, zone) }) else null)
    if (charts.isEmpty()) return
    if (wide) Row(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) { for (c in charts) Box(Modifier.weight(1f)) { c() } }
    else Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { for (c in charts) c() }
}

@Composable
private fun ScreenTime(g: Glance) = Framed("Screen time today") {
    val most = g.today.first().secs.coerceAtLeast(1.0)
    for (a in g.today.take(5)) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Color.Black, maxLines = 2, overflow = TextOverflow.Ellipsis)
        XpMeter(MeterSpec(a.secs / most), Modifier.weight(1f))
        Text(Fmt.span(a.secs), Modifier.widthIn(min = 56.dp), style = MaterialTheme.typography.bodySmall, color = Color.Black, textAlign = TextAlign.End, maxLines = 1)
    }
    if (g.week.isNotEmpty()) {
        val top = g.week.maxOf { it.secs }.coerceAtLeast(1.0)
        Canvas(Modifier.fillMaxWidth().height(76.dp).sheet().semantics { contentDescription = "The week: " + g.week.joinToString { "${it.label} ${Fmt.span(it.secs)}" } }) {
            val u = 1.dp.toPx(); val n = g.week.size; val slot = size.width / n
            for (i in 1..3) drawRect(hx(0xE3E9F5), Offset(0f, size.height * i / 4), Size(size.width, u))
            g.week.forEachIndexed { i, d ->
                val w = slot * 0.5f; val h = (size.height - 8 * u) * (d.secs / top).toFloat(); val at = Offset(i * slot + (slot - w) / 2, size.height - h - u)
                val blue = if (i == n - 1) listOf(hx(0xFFC765), hx(0xE8961C), hx(0xD07F0C)) else listOf(hx(0x9CC0F8), hx(0x4C86E8), hx(0x2B62C9))
                drawRect(Brush.horizontalGradient(blue, at.x, at.x + w), at, Size(w, h)); drawRect(hx(if (i == n - 1) 0x94520A else 0x163C94), at, Size(w, h), style = Stroke(u))
            }
        }
        Row { for (d in g.week) TabWordCell(if (d.label == "Today") d.label else d.label.take(3), d.label == "Today", Modifier.weight(1f)) }
    }
}
@Composable private fun TabWordCell(t: String, on: Boolean, modifier: Modifier) = Box(modifier, contentAlignment = Alignment.Center) { TabWord(t, tahoma(12, on), Color.Black) }

@Composable
private fun DayOfHeart(g: Glance, zone: ZoneId) = Framed("Heart, last 24 hours") {
    val v = g.heart.map { it.bpm }; fun at(t: Double, how: String) = Instant.ofEpochSecond(t.toLong()).atZone(zone).format(DateTimeFormatter.ofPattern(how))
    XpTrace(v, minOf(40.0, v.min()), maxOf(120.0, v.max()), Modifier.fillMaxWidth().height(84.dp).semantics { contentDescription = "Heart over the last 24 hours, ${v.min().roundToInt()} to ${v.max().roundToInt()}" })
    Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) { for (t in listOf(at(g.heart.first().t, "h a"), at((g.heart.first().t + g.heart.last().t) / 2, "h a"), "Now")) Text(t, style = MaterialTheme.typography.labelSmall, color = X.second) }
    Text("Average ${g.heartAvg.toInt()}. Highest ${g.heartPeak.toInt()} at ${at(g.heart.maxBy { it.bpm }.t, "h:mm a")}.", style = MaterialTheme.typography.bodySmall, color = Color.Black)
}

// MARK: Heart

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun XpHeart(s: HeartState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val wide = maxWidth >= 640.dp && LocalDensity.current.fontScale < 1.3f; val v = s.vitals
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 16.dp)) {
        Text(s.sentence, Modifier.padding(horizontal = 14.dp, vertical = 10.dp).semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = X.title)
        Screen(s.heart, 200.dp, PulsePlace.Monitor, null) { v.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodySmall, color = X.words) } }
        s.fix?.let { f -> XpButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.padding(12.dp).fillMaxWidth()) { Text(f.title) } }
        Halves(wide, {
            XpHead("What is driving it")
            for (l in s.levels) XpLevel(l, Modifier)
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}.", Modifier.padding(horizontal = 12.dp, vertical = 8.dp), style = MaterialTheme.typography.bodySmall, color = X.second) }
        }) {
            if (s.busiest.isNotEmpty()) { XpHead("Working hardest"); Busiest(s) }
            val h = s.history.filter { it > 0 }
            if (h.size > 5 || v.uptime != null) {
                XpHead("The last few minutes")
                Column(Modifier.fillMaxWidth().hairBelow().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (h.size > 5) { XpTrace(h, h.min() - 4, h.max() + 4, Modifier.fillMaxWidth().height(64.dp)); Text("${h.min().roundToInt()} to ${h.max().roundToInt()} bpm", style = MaterialTheme.typography.bodyMedium, color = Color.Black) }
                    v.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodyMedium, color = Color.Black) }
                }
            }
            HeartSwitches(s, Modifier.padding(horizontal = 12.dp))
            Hair()
            FlowRow(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { for (a in s.more) XpButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, a.run), Modifier) { Text(a.title) } }
        }
    }
}

/** Details view: columns with their names on top. */
@Composable
private fun Busiest(s: HeartState) {
    val d = LocalDensity.current; val col = with(d) { 74.sp.toDp() }
    CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1.5f))) {
        Row(Modifier.fillMaxWidth().background(Brush.verticalGradient(0f to hx(0xF4F3EA), 0.8f to hx(0xEBEADB), 1f to hx(0xDEDBC8))).hairBelow(hx(0xC7C3AC)).padding(horizontal = 12.dp, vertical = 6.dp)) {
            Text("App", Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Color.Black)
            for (t in listOf("Processor", "Memory")) Text(t, Modifier.width(col), style = MaterialTheme.typography.bodySmall, color = Color.Black, textAlign = TextAlign.End, maxLines = 1)
        }
        for (a in s.busiest) Row(Modifier.fillMaxWidth().hairBelow().heightIn(min = 38.dp).padding(horizontal = 12.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
            Pix("apps", 20.dp); Text(a.name, Modifier.weight(1f).padding(horizontal = 7.dp), style = MaterialTheme.typography.bodyLarge, color = Color.Black, maxLines = 2, overflow = TextOverflow.Ellipsis)
            for (t in listOf(Fmt.pct(a.cpu), Fmt.mem(a.memory))) Text(t, Modifier.width(col), style = MaterialTheme.typography.bodyMedium, color = Color.Black, textAlign = TextAlign.End, maxLines = 1)
        }
    }
}

// MARK: Tools

/** Search, what's pinned, one group at a time, and four tabs hanging over the bottom bar. Swipe sideways to change tabs. */
@Composable
internal fun XpTools(s: ToolsState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val long = LocalDensity.current.fontScale > 1.15f || maxHeight < 480.dp; val found = s.found
    if (long || found != null) {
        Column(Modifier.fillMaxSize()) {
            Finder(s)
            LazyColumn(Modifier.weight(1f).fillMaxWidth()) {
                if (found != null) {
                    if (found.isEmpty()) item { Nothing() }
                    items(found, key = { it.id }) { ToolLine(s, it, it.what) }
                } else {
                    item { Pins(s) }
                    for ((g, tools) in s.groups) { item(key = "g:$g") { XpHead(g) }; items(tools, key = { it.id }) { ToolLine(s, it, s.brief(it)) } }
                    s.note?.let { n -> item { FootNote(n) } }
                }
            }
        }
        return@BoxWithConstraints
    }
    val pager = rememberPagerState { s.groups.size }; val scope = rememberCoroutineScope()
    Column(Modifier.fillMaxSize()) {
        Finder(s); Pins(s)
        HorizontalPager(pager, Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.Top) { i ->
            val (g, tools) = s.groups.getOrNull(i) ?: return@HorizontalPager
            Column(Modifier.fillMaxSize()) {
                XpHead(g)
                Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) { for (t in tools) ToolLine(s, t, s.brief(t)); s.note?.let { FootNote(it) } }
            }
        }
        HangingTabs(s.groups.map { it.first }, pager.targetPage) { i -> scope.launch { pager.animateScrollToPage(i) } }
    }
}

@Composable private fun Nothing() = LocalSkin.current.Empty("No tool called that", "Try what you want to do, like “sign” or “slow”.", Modifier.padding(top = 12.dp))
@Composable private fun FootNote(t: String) = Text(t, Modifier.padding(12.dp), style = MaterialTheme.typography.bodySmall, color = X.second)
@Composable private fun Finder(s: ToolsState) = Box(Modifier.fillMaxWidth().background(X.face).hairBelow(hx(0xACA899)).padding(horizontal = 10.dp, vertical = 8.dp)) { LocalSkin.current.Search(s.query, "Find a tool", Modifier, s.search) {} }

@Composable
private fun Pins(s: ToolsState) = Column {
    XpHead("Pinned") { Box(Modifier.clickable(role = Role.Button, onClickLabel = "Choose the pinned tools", onClick = s.editPins).heightIn(min = 32.dp).padding(horizontal = 12.dp), contentAlignment = Alignment.Center) { Text("Edit…", style = MaterialTheme.typography.bodyMedium, color = X.link) } }
    if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(12.dp), style = MaterialTheme.typography.bodyLarge, color = X.second)
    else Four(s.pins, 0.dp, Modifier.padding(start = 4.dp, end = 4.dp, top = 4.dp, bottom = 2.dp)) { t, m -> ToolButton(s, t, m) { Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) { Named(t.kit, s.title(t), 40.dp) } } }
}

@Composable private fun ToolLine(s: ToolsState, t: ToolEntry, line: String) = ToolButton(s, t, Modifier.fillMaxWidth()) { XpLine(t.kit, s.title(t), line, on = s.on(t)) }

/** Joined to the page above; the one you're on is white, with an orange line under it. */
@Composable
private fun HangingTabs(names: List<String>, here: Int, pick: (Int) -> Unit) = Row(Modifier.fillMaxWidth().height(48.dp).background(Color.White).drawBehind { drawRect(hx(0x6E7FA8), size = Size(size.width, 1.dp.toPx())) }.padding(horizontal = 2.dp).selectableGroup()) {
    names.forEachIndexed { i, t ->
        val on = i == here
        Box(Modifier.weight(t.length + 3f).height(if (on) 46.dp else 42.dp).drawWithCache {
            val u = 1.dp.toPx(); val w = size.width; val h = size.height; val r = 4 * u; val x = u / 2
            val edge = Path().apply { moveTo(x, 0f); lineTo(x, h - r); quadraticTo(x, h - x, r, h - x); lineTo(w - r, h - x); quadraticTo(w - x, h - x, w - x, h - r); lineTo(w - x, 0f) }
            val body = Path().apply { addPath(edge); close() }; val dull = Brush.verticalGradient(listOf(hx(0xDAD6C3), hx(0xECE9D8)))
            onDrawBehind {
                if (on) { drawPath(body, Color.White); clipPath(body) { drawRect(hx(0xF7A21B), Offset(0f, h - 4 * u), Size(w, 4 * u)) } } else { drawPath(body, dull); drawRect(hx(0x6E7FA8), size = Size(w, u)) }
                drawPath(edge, hx(0x6E7FA8), style = Stroke(u))
            }
        }.selectable(on, role = Role.Tab) { pick(i) }, contentAlignment = Alignment.Center) { TabWord(t, tahoma(13, on), Color.Black) }
    }
}

// MARK: Free Up Space

@Composable
internal fun XpSpace(s: SpaceState) = Column(Modifier.fillMaxSize()) {
    SpacePull(s, Modifier.weight(1f)) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Column(Modifier.padding(horizontal = 12.dp).padding(top = 10.dp, bottom = 12.dp)) {
                Text(s.headline, Modifier.semantics { heading() }, style = MaterialTheme.typography.headlineLarge, color = X.title)
                s.line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = Triage.palette.secondary) }
                Disk(s, Modifier.padding(top = 10.dp))
            }
            if (s.groups.isNotEmpty()) { XpHead("Choose what to remove"); for (g in s.groups) { SpaceGroupRow(s, g); Hair() } }
            if (s.trash != null) { XpHead("Already in the ${s.words.trash}"); SpaceTrashRow(s); Hair() }
            Spacer(Modifier.height(12.dp))
        }
    }
    if (s.ready) SpaceFoot(s, Modifier.background(X.face).drawBehind { drawRect(hx(0xACA899), size = Size(size.width, 1.dp.toPx())) }.padding(10.dp))
}

/** What stays, what's ticked, what could go, and what's free. */
@Composable
private fun Disk(s: SpaceState, modifier: Modifier) {
    val v = Core.repo.vitals.collectAsState(null).value ?: return
    if (v.diskTotal <= 0) return
    val used = v.diskTotal - v.diskFree; val ticked = minOf(s.picked, used); val could = (minOf(s.total, used) - ticked).coerceAtLeast(0.0); val stays = (used - ticked - could).coerceAtLeast(0.0)
    val all = listOf(Triple("Staying", stays, hx(0x5C8FEA)), Triple("Ticked", ticked, hx(0xF6A21E)), Triple("Could go", could, hx(0xFBE09A)), Triple("Free", v.diskFree, hx(0xF4F7FC)))
    BoxWithConstraints(modifier.fillMaxWidth().sheet().padding(12.dp).semantics(mergeDescendants = true) {}) {
        val pie = @Composable { XpPie(all.map { it.second / v.diskTotal to it.third }, Modifier.size(156.dp, 104.dp)) }
        val key = @Composable { m: Modifier ->
            Column(m, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for ((name, size, color) in all) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                    Box(Modifier.size(13.dp).background(color).border(1.dp, hx(0x2A4F9A)))
                    Text(name, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Color.Black)
                    Text(Fmt.bytes(size), style = MaterialTheme.typography.bodySmall.copy(fontWeight = if (name == "Ticked") FontWeight.Bold else FontWeight.Normal), color = Color.Black, maxLines = 1)
                }
            }
        }
        if (maxWidth >= 310.dp && LocalDensity.current.fontScale < 1.3f) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) { pie(); key(Modifier.weight(1f).widthIn(max = 320.dp)) }
        else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { pie(); key(Modifier.fillMaxWidth()) }
    }
}
