package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Fmt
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
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulsePlace
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** A page that scrolls, with the bar beside it. */
@Composable
private fun Sheet95(content: @Composable (wide: Boolean, large: Boolean) -> Unit) {
    val at = rememberScrollState(); val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 640.dp && !large
        W95Scrolled(at, Modifier.fillMaxSize()) { Column(Modifier.fillMaxSize().verticalScroll(at).padding(start = 8.dp, end = 8.dp, top = 9.dp, bottom = 16.dp)) { content(wide, large) } }
    }
}

/** Two columns on a wide page, one after the other on a phone. */
@Composable
private fun Halves(wide: Boolean, gap: Dp, left: @Composable () -> Unit, right: @Composable () -> Unit) {
    if (wide) Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { Column(Modifier.weight(1f), Arrangement.spacedBy(gap)) { left() }; Column(Modifier.weight(1f), Arrangement.spacedBy(gap)) { right() } }
    else Column(verticalArrangement = Arrangement.spacedBy(gap)) { left(); right() }
}

@Composable
private fun Four(list: List<ActionSpec>, large: Boolean, modifier: Modifier = Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
    val n = if (large) 2 else 4
    for (row in list.chunked(n)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        for (a in row) W95Round(a, Modifier.weight(1f).fillMaxHeight()); repeat(n - row.size) { Spacer(Modifier.weight(1f)) }
    }
}

// MARK: Home

@Composable
internal fun W95Home(s: HomeState) = Sheet95 { wide, large ->
    Text("${s.greeting}.", style = type(16), color = Color.Black)
    Text(s.sentence, Modifier.padding(top = 1.dp, bottom = 8.dp).semantics { heading() }, style = type(19, true), color = Color.Black)
    HomeNotes(s)
    if (s.needs.isNotEmpty()) GroupBox("What needs you now", Modifier.padding(bottom = 10.dp)) { Column(verticalArrangement = Arrangement.spacedBy(12.dp)) { s.needs.forEachIndexed { i, n -> if (i > 0) Etch(); NeedLines(n) } } }
    Halves(wide, 12.dp, {
        if (s.shows("heart")) Scope(s.heart, 110.dp, PulsePlace.Page, open = s.openHeart)
        Four(s.actions, large)
    }) { if (s.levels.isNotEmpty()) GroupBox("This computer", side = 0.dp, low = 4.dp) { Column(Modifier.redacted(s.vitals == null)) { for (l in s.levels) W95Level(l, Modifier) } } }
    Spacer(Modifier.height(12.dp))
    More(s, wide)
}

/** A line that opens something: what it is, its number, and an arrow. */
@Composable
private fun Fact(title: String, value: String, open: () -> Unit) = Row(Modifier.fillMaxWidth().clickable(onClickLabel = "Open $title", role = Role.Button, onClick = open).heightIn(min = 46.dp).padding(horizontal = 10.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    // the title keeps its words whole; a long value takes a second line on its own side instead
    Text(title, style = type(16), color = Color.Black)
    Text(value, Modifier.weight(1f), style = type(16), color = Color.Black, textAlign = TextAlign.End, maxLines = 2, overflow = TextOverflow.Ellipsis)
    Glyph(Pic.right)
}

/** The day so far and the computer itself: the short of it first, then the charts. */
@Composable
private fun More(s: HomeState, wide: Boolean) {
    NotifyCard()
    val g = s.glance ?: return
    val now = System.currentTimeMillis() / 1000.0; val zone = ZoneId.systemDefault()
    val time = s.shows("screentime"); val day = s.shows("heartday") && g.heart.size > 1
    val (apps, itself) = HomeText.hungry(g)
    val rows = listOfNotNull<@Composable () -> Unit>(
        if (time) ({ Fact("Screen time today", Fmt.span(g.todayTotal)) { s.openApps("cpu") } }) else null,
        if (day) ({ Fact("Heart, last 24 hours", "${g.heartAvg.toInt()} bpm") { s.openTool("history") } }) else null,
        if (s.shows("uptime")) ({ Fact("On for", Fmt.span(now - (g.boot ?: now))) { s.openTool("startup") } }) else null,
        if (s.shows("computer")) ({ Fact("Your ${s.words.mac}", g.setup?.let { HomeText.age(it, now) } ?: g.model.orEmpty()) { s.openTool("drives") } }) else null,
        if (apps.isNotEmpty() && s.shows("hungry")) ({ Fact("Busiest this week", apps[0].name) { s.openApps("cpu") } }) else null,
    )
    if (rows.isEmpty()) return
    Halves(wide, 12.dp, {
        GroupBox("More about this computer", side = 0.dp, low = 6.dp) {
            for (r in rows) r()
            Column(Modifier.padding(horizontal = 10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                if (s.shows("uptime")) {
                    g.boot?.let { Small("On since ${Instant.ofEpochSecond(it.toLong()).atZone(zone).format(DateTimeFormatter.ofPattern("MMMM d, h:mm a"))}. ${HomeText.restartAdvice(now - it)}") }
                    g.beats?.let { Small("About ${NumberFormat.getIntegerInstance().format(it.toLong())} heartbeats since then.") }
                }
                if (s.shows("computer")) listOfNotNull(g.chip, g.memTotal?.let { "${Fmt.mem(it)} memory" }, g.os).takeIf { it.isNotEmpty() }?.let { Small(it.joinToString(", ") + ".") }
                if (apps.isNotEmpty() && s.shows("hungry")) Small("Busiest: " + apps.take(4).joinToString(", ") { "${it.name} ${(it.share * 100).toInt()}%" } + "." + (itself?.let { " ${s.words.os} itself ${(it.share * 100).toInt()}%." } ?: ""))
            }
        }
    }) {
        if (time && g.today.isNotEmpty()) GroupBox("Screen time today") {
            val most = g.today.first().secs.coerceAtLeast(1.0)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (a in g.today.take(5)) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(a.name, Modifier.weight(1f), style = type(13), color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    W95Meter(MeterSpec(a.secs / most), Modifier.weight(1f))
                    Text(Fmt.span(a.secs), Modifier.width(66.dp), style = type(13, most = 1.3f), color = Color.Black, textAlign = TextAlign.End, maxLines = 1)
                }
                if (g.week.isNotEmpty()) {
                    val top = g.week.maxOf { it.secs }.coerceAtLeast(1.0)
                    Canvas(Modifier.fillMaxWidth().height(76.dp).well().semantics { contentDescription = "The week: " + g.week.joinToString { "${it.label} ${Fmt.span(it.secs)}" } }) {
                        val u = dot; val n = g.week.size; val slot = size.width / n
                        for (i in 1..3) drawRect(Face, Offset(0f, size.height * i / 4), Size(size.width, u.toFloat()))
                        g.week.forEachIndexed { i, d ->
                            val w = (slot * 0.56f / u).toInt() * u; val h = ((size.height - 6 * u) * (d.secs / top) / u).toInt() * u; val x = ((i * slot + (slot - w) / 2) / u).toInt() * u
                            drawRect(if (i == n - 1) Navy else Color(0xFF0000FF), Offset(x.toFloat(), size.height - h - 2 * u), Size(w.toFloat(), h.toFloat())); frame(Color.Black, Offset(x.toFloat(), size.height - h - 2 * u), Size(w.toFloat(), h.toFloat()), u.toFloat())
                        }
                    }
                    Row { for (d in g.week) Text(if (d.label == "Today") d.label else d.label.take(3), Modifier.weight(1f), style = type(11, d.label == "Today", 1f), color = Color.Black, textAlign = TextAlign.Center, maxLines = 1) }
                }
            }
        }
        if (day) GroupBox("Heart, last 24 hours") {
            val hour = DateTimeFormatter.ofPattern("h a"); fun at(t: Double) = Instant.ofEpochSecond(t.toLong()).atZone(zone)
            val highest = g.heart.maxBy { it.bpm }
            Chart(g.heart.map { it.bpm }, 40, maxOf(120, (g.heartPeak / 40).toInt() * 40 + 40), listOf(at(g.heart.first().t).format(hour), at((g.heart.first().t + g.heart.last().t) / 2).format(hour), "Now"), "Heart over the last 24 hours")
            Etch(Modifier.padding(vertical = 6.dp))
            Row { Text("Average ${g.heartAvg.toInt()}", Modifier.weight(1f), style = type(13), color = Color.Black); Text("Highest ${g.heartPeak.toInt()} at ${at(highest.t).format(DateTimeFormatter.ofPattern("h:mm a"))}", style = type(13), color = Color.Black) }
        }
    }
}

@Composable private fun Small(text: String) = Text(text, style = type(13), color = Color.Black)

/** A filled chart in a white well: a value for each column of dots, a gray grid over it, and the edge on top. */
@Composable
private fun Chart(values: List<Double>, low: Int, high: Int, below: List<String>, said: String, tall: Dp = 104.dp) {
    Column(Modifier.semantics(mergeDescendants = true) { contentDescription = "$said, ${values.min().roundToInt()} to ${values.max().roundToInt()}" }) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Column(Modifier.height(tall), Arrangement.SpaceBetween, Alignment.End) { for (v in listOf(high, (high + low) / 2, low)) Text("$v", style = type(11, most = 1.15f), color = Color.Black) }
            Canvas(Modifier.weight(1f).height(tall).well()) { fill(values, low.toDouble(), high.toDouble()) }
        }
        Row(Modifier.padding(start = 30.dp, top = 2.dp)) { below.forEachIndexed { i, t -> Text(t, Modifier.weight(1f), style = type(11, most = 1.15f), color = Color.Black, textAlign = if (i == 0) TextAlign.Start else if (i == below.lastIndex) TextAlign.End else TextAlign.Center, maxLines = 1) } }
    }
}

private fun DrawScope.fill(v: List<Double>, low: Double, high: Double) {
    val u = dot; val w = size.width.toInt(); val h = size.height.toInt()
    fun y(x: Int): Int {
        val at = x.toDouble() / maxOf(1, w - u) * (v.size - 1); val i = at.toInt().coerceIn(0, v.lastIndex); val a = v[i]; val b = v[minOf(i + 1, v.lastIndex)]
        return (h * (1 - ((a + (b - a) * (at - i) - low) / (high - low)).coerceIn(0.0, 1.0)) / u).toInt() * u
    }
    var x = 0; while (x < w) { val t = y(x); drawRect(Color(0xFF008000), Offset(x.toFloat(), t.toFloat()), Size(u.toFloat(), (h - t).toFloat())); x += u }
    for (i in 1..3) drawRect(Face, Offset(0f, (h * i / 4 / u * u).toFloat()), Size(w.toFloat(), u.toFloat()))
    for (i in 1..5) drawRect(Face, Offset((w * i / 6 / u * u).toFloat(), 0f), Size(u.toFloat(), h.toFloat()))
    x = 0; var last = y(0)
    while (x < w) { val t = y(x); val a = minOf(t, last); drawRect(Color(0xFF004000), Offset(x.toFloat(), a.toFloat()), Size(u.toFloat(), (maxOf(t, last) - a + u).toFloat())); last = t; x += u }
}

// MARK: Heart

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W95Heart(s: HeartState) = Sheet95 { wide, _ ->
    val v = s.vitals
    Row(Modifier.padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { Pix("heart", 32); Text(s.sentence, Modifier.weight(1f).semantics { heading() }, style = type(19, true), color = Color.Black) }
    GroupBox("Right now", Modifier.padding(bottom = 12.dp)) {
        Scope(s.heart, 150.dp, PulsePlace.Monitor, open = null)
        Row(Modifier.padding(top = 3.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            v.health?.let { Panel("Health $it of 100", Modifier.weight(1f), ep = 13) }
            v.uptime?.let { Panel("On for ${Fmt.span(it)}", Modifier.weight(1f), ep = 13) }
        }
        s.fix?.let { f -> W95Button(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.padding(top = 10.dp).fillMaxWidth()) { Text(f.title) } }
    }
    Halves(wide, 12.dp, {
        GroupBox("What is driving it", side = 0.dp, low = 6.dp) {
            for (l in s.levels) W95Level(l, Modifier)
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}.", Modifier.padding(horizontal = 10.dp, vertical = 4.dp), style = type(13), color = Color.Black) }
        }
    }) {
        if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
            Text("Working hardest:", Modifier.semantics { heading() }, style = type(16), color = Color.Black)
            Column(Modifier.fillMaxWidth().well().padding(2.dp)) {
                Heads("App", "Processor", "Memory")
                for (a in s.busiest) Row(Modifier.fillMaxWidth().heightIn(min = 34.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Pix("apps", 16); Text(a.name, Modifier.weight(1f).padding(horizontal = 6.dp), style = type(16), color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(Fmt.pct(a.cpu), Modifier.width(ColumnWide), style = type(16, most = 1.15f), color = Color.Black, textAlign = TextAlign.End, maxLines = 1); Text(Fmt.mem(a.memory), Modifier.width(ColumnWide), style = type(16, most = 1.15f), color = Color.Black, textAlign = TextAlign.End, maxLines = 1)
                }
            }
        }
        if (s.history.size > 4) GroupBox("The last few minutes") { Chart(s.history, 40, maxOf(120, (s.history.max() / 40).toInt() * 40 + 40), listOf("Earlier", "Now"), "Heart lately", 84.dp) }
        Column { HeartSwitches(s, Modifier.padding(horizontal = 4.dp)) }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { for (a in s.more) W95Button(ButtonSpec(ButtonKind.Other, true, false, Place.Page, a.run), Modifier) { Text(a.title) } }
    }
}

private val ColumnWide = 84.dp

/** A list's column headers. */
@Composable
private fun Heads(first: String, vararg rest: String) = Row(Modifier.fillMaxWidth().height(28.dp)) {
    Box(Modifier.weight(1f).fillMaxHeight().bevel(Bevel.Button).padding(horizontal = 8.dp), contentAlignment = Alignment.CenterStart) { Text(first, style = type(13, most = 1f), color = Color.Black, maxLines = 1) }
    for (t in rest) Box(Modifier.width(ColumnWide).fillMaxHeight().bevel(Bevel.Button).padding(horizontal = 8.dp), contentAlignment = Alignment.CenterEnd) { Text(t, style = type(13, most = 1f), color = Color.Black, maxLines = 1) }
}

// MARK: Tools

/** One long list, a gray heading for each group; the tabs are places in it, and the pressed one follows you down. */
@Composable
internal fun W95Tools(s: ToolsState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val large = LocalDensity.current.fontScale > 1.15f; val tall = maxHeight
    val list = rememberLazyListState(); val scope = rememberCoroutineScope()
    val top: @Composable () -> Unit = {
        W95Search(s.query, "Find a tool", Modifier, s.search) {}
        if (s.found == null && s.pins.isNotEmpty()) Four(s.pins.map { t -> ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t)) { s.open(t) } }, large, Modifier.padding(top = 8.dp))
    }
    val found = s.found
    if (tall < 520.dp || large) W95Scrolled(list, Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize().padding(8.dp), list) { item(key = "top") { Column(Modifier.padding(bottom = 10.dp)) { top() } }; if (found == null) groups(s) else results(s, found) }
    } else Column(Modifier.fillMaxSize().padding(start = 8.dp, end = 8.dp, top = 8.dp, bottom = 6.dp)) {
        top()
        Spacer(Modifier.height(10.dp))
        val well: @Composable (Modifier) -> Unit = { m -> Box(m.well()) { val e = LocalDensity.current.dots(2); W95Scrolled(list, Modifier.fillMaxSize().padding(e)) { LazyColumn(Modifier.fillMaxSize(), list) { if (found == null) groups(s) else results(s, found) } } } }
        if (found != null) { well(Modifier.weight(1f).fillMaxWidth()); return@Column }
        // where each group starts in the list
        val starts = remember(s.groups) { var n = 0; s.groups.map { g -> n.also { n += g.second.size + 1 } } }
        val here by remember(starts) { derivedStateOf { if (!list.canScrollForward && list.canScrollBackward) starts.lastIndex else starts.indexOfLast { it <= list.firstVisibleItemIndex }.coerceAtLeast(0) } }
        Tabs(s.groups.map { it.first }, here) { i -> scope.launch { list.scrollToItem(starts[i]) } }
        Box(Modifier.weight(1f).fillMaxWidth().offset(y = -LocalDensity.current.dots(2)).bevel(Bevel.Button).padding(8.dp)) { well(Modifier.fillMaxSize()) }
    }
}

@Composable
private fun Tabs(names: List<String>, here: Int, pick: (Int) -> Unit) = Row(Modifier.zIndex(1f).fillMaxWidth().height(47.dp).padding(start = 2.dp, end = 2.dp).selectableGroup(), verticalAlignment = Alignment.Bottom) {
    names.forEachIndexed { i, t ->
        val on = i == here
        // each as wide as its words, and the row filled
        Box(Modifier.weight(t.length + 3f).height(if (on) 47.dp else 42.dp).drawBehind {
            val u = dot.toFloat(); val w = size.width; val h = size.height
            drawRect(Face, Offset(u, u), Size(w - 2 * u, h)); drawRect(Color.White, Offset(2 * u, 0f), Size(w - 4 * u, u)); drawRect(Color.White, Offset(u, u), Size(u, u)); drawRect(Color.White, Offset(0f, 2 * u), Size(u, h - 2 * u)); drawRect(Lit, Offset(u, 2 * u), Size(u, h - 2 * u))
            drawRect(Color.Black, Offset(w - 2 * u, u), Size(u, u)); drawRect(Color.Black, Offset(w - u, 2 * u), Size(u, h - 2 * u)); drawRect(Shadow, Offset(w - 2 * u, 2 * u), Size(u, h - 2 * u))
        }.selectable(on, role = Role.Tab) { pick(i) }, contentAlignment = Alignment.Center) { Text(t, style = type(13, on, 1f), color = Color.Black, maxLines = 1, softWrap = false) }
    }
}

private fun LazyListScope.groups(s: ToolsState) {
    for ((g, tools) in s.groups) {
        item(key = "g:$g") { Box(Modifier.fillMaxWidth().heightIn(min = 27.dp).bevel(Bevel.Button).padding(horizontal = 8.dp, vertical = 3.dp), contentAlignment = Alignment.CenterStart) { Text(g, Modifier.semantics { heading() }, style = type(16, true), color = Color.Black) } }
        items(tools.size, key = { tools[it].id }) { ToolLine(s, tools[it], s.brief(tools[it])) }
    }
    item(key = "foot") {
        Column(Modifier.fillMaxWidth().drawBehind { drawRect(Face) }.padding(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            s.note?.let { Text(it, style = type(13), color = Color.Black) }
            W95Button(ButtonSpec(ButtonKind.Other, true, true, Place.Page, s.editPins), Modifier.fillMaxWidth()) { Text("Choose the Four Buttons...") }
        }
    }
}

private fun LazyListScope.results(s: ToolsState, found: List<ToolEntry>) {
    if (found.isEmpty()) item { Text("No tool called that. Try what you want to do, like “sign” or “slow”.", Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 28.dp), style = type(16), color = Color.Black, textAlign = TextAlign.Center) }
    items(found.size, key = { found[it].id }) { ToolLine(s, found[it], found[it].what) }
}

@Composable
private fun ToolLine(s: ToolsState, t: ToolEntry, line: String) = ToolButton(s, t, Modifier.fillMaxWidth().drawBehind { drawRect(Color.White) }) {
    Column {
        Row(Modifier.fillMaxWidth().heightIn(min = 49.dp).padding(horizontal = 8.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Pix(t.kit, 32)
            Column(Modifier.weight(1f)) { Text(s.title(t), style = type(16), color = Color.Black); if (line.isNotEmpty()) Text(line, style = type(13, s.on(t)), color = Color.Black) }
            Glyph(Pic.right)
        }
        Box(Modifier.fillMaxWidth().height(LocalDensity.current.dots(1)).drawBehind { drawRect(Face) })
    }
}

// MARK: Free Up Space

@Composable
internal fun W95Space(s: SpaceState) {
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            Sheet95 { _, _ ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Pix("space", 32)
                    Column(Modifier.weight(1f)) { Text(s.headline, Modifier.semantics { heading() }, style = type(19, true), color = Color.Black); s.line?.let { Text(it, style = type(13), color = Color.Black) } }
                }
                DriveMap(s, Modifier.padding(top = 10.dp))
                if (s.groups.isNotEmpty()) {
                    Text("Choose what to remove:", Modifier.padding(top = 12.dp, bottom = 5.dp).semantics { heading() }, style = type(16), color = Color.Black)
                    Column(Modifier.fillMaxWidth().well()) { s.groups.forEachIndexed { i, g -> if (i > 0) Box(Modifier.fillMaxWidth().height(LocalDensity.current.dots(1)).drawBehind { drawRect(Face) }); SpaceGroupRow(s, g) } }
                }
                if (s.trash != null) Column(Modifier.padding(top = 12.dp).fillMaxWidth().well()) { SpaceTrashRow(s) }
            }
        }
        if (s.ready) Etch()
        SpaceFoot(s, Modifier.padding(horizontal = 8.dp, vertical = 8.dp))
    }
}

/** The whole drive in squares: in use, ticked, and free. It shows how much, not where. */
@Composable
private fun DriveMap(s: SpaceState, modifier: Modifier) {
    val v = Core.repo.vitals.collectAsState(null).value ?: return
    if (v.diskTotal <= 0) return
    val gb = v.diskTotal / 1e9; val used = v.diskTotal - v.diskFree; val ticked = minOf(s.picked, used)
    // as many gigabytes a square as keeps the map in about ten rows
    var each = 1; while (gb / each > 300) each *= 2
    GroupBox("Storage, ${Fmt.bytes(v.diskTotal)}", modifier) {
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val d = LocalDensity.current
            val cell = with(d) { 14.dp.toPx().roundToInt() / dot * dot }; val edge = with(d) { 5 * dot }
            val across = ((constraints.maxWidth - 2 * edge) / cell).coerceAtLeast(1); val all = Math.ceil(gb / each).toInt(); val down = (all + across - 1) / across
            val full = (used / 1e9 / each).roundToInt().coerceAtMost(all); val red = if (ticked <= 0) 0 else (ticked / 1e9 / each).roundToInt().coerceIn(1, maxOf(1, full))
            // short runs spread over what's in use, always in the same places
            val marks = remember(full, red) { HashSet<Int>().apply { var k = 0; while (size < red && k < 5000) { val at = (((k / 3) * 0.61803 + 0.17) % 1.0 * full).toInt() + k % 3; if (at < full) add(at); k++ } } }
            Canvas(Modifier.fillMaxWidth().height(with(d) { (down * cell + 2 * edge).toDp() }).bevel(Bevel.Field, Color.White).semantics { contentDescription = "Storage: ${Fmt.bytes(used - ticked)} in use, ${Fmt.bytes(ticked)} ticked, ${Fmt.bytes(v.diskFree)} free" }) {
                for (i in 0 until all) square(if (i in marks) 't' else if (i < full) 'u' else 'f', Offset((edge + i % across * cell).toFloat(), (edge + i / across * cell).toFloat()), (cell - dot).toFloat())
            }
        }
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Key('u', "In use, ${Fmt.bytes(used - ticked)}", Modifier.weight(1f)); Key('t', "Ticked, ${Fmt.bytes(ticked)}", Modifier.weight(1f)) }
        Row(Modifier.padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) { Key('f', "Free, ${Fmt.bytes(v.diskFree)}", Modifier.weight(1f)); Text("Each square is $each GB.", Modifier.weight(1f), style = type(13), color = Color.Black) }
    }
}

@Composable
private fun Key(kind: Char, text: String, modifier: Modifier) = Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    Canvas(Modifier.size(LocalDensity.current.dots(11))) { square(kind, Offset.Zero, size.width) }
    Text(text, style = type(13), color = Color.Black)
}

private fun DrawScope.square(kind: Char, at: Offset, side: Float) {
    val u = dot.toFloat(); val s = Size(side, side)
    when (kind) {
        'u' -> drawRect(Color(0xFF008080), at, s)
        'f' -> { drawRect(Color.White, at, s); frame(Shadow, at, s, u) }
        else -> { drawRect(Maroon, at, s); val n = (side / u).toInt(); for (i in 2 until n - 2) drawRect(Color(0xFFFFFF00), at + Offset(i * u, i * u), Size(minOf(2, n - 2 - i) * u, u)) }
    }
}
