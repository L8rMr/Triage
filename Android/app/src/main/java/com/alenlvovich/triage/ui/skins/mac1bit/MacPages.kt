@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.mac1bit

import com.alenlvovich.triage.ui.skin.ownLayer
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.BoxWithConstraintsScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.feature.alerts.NotifyCard
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpaceLogic
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.settings.rememberBool
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Triage

/** How many dots across. */
@Composable private fun BoxWithConstraintsScope.across() = constraints.maxWidth / LocalDot.current.px
/** Lines set solid, for a single line that has its own place. */
@Composable private fun TextStyle.solid() = copy(lineHeight = fontSize)

@Composable private fun Line() = Box(Modifier.fillMaxWidth().height(1.d).background(Ink))
@Composable private fun Dots(modifier: Modifier = Modifier) = Box(modifier.padding(horizontal = 10.d).fillMaxWidth().height(1.d).filled(Fill.Across))

/** A drawer: a patterned front with its name on a card and a pull. Open to begin with; how you leave it is remembered. */
@Composable
internal fun Drawer(title: String, id: String?, right: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    var shut by if (id == null) remember { mutableStateOf(false) } else rememberBool("mac1bit.shut.$id", false)
    val px = LocalDot.current.px; val u = px.toFloat()
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).filled(Fill.Light).ruled()
        .let { m -> if (id == null) m else m.clickable(touch, null, role = Role.Button, onClickLabel = if (shut) "Open" else "Shut") { shut = !shut }.semantics { stateDescription = if (shut) "Shut" else "Open" } }, verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.padding(start = 10.d, top = 5.d, bottom = 5.d).heightIn(min = 20.d).drawBehind { frame(u) }.padding(horizontal = 9.d, vertical = 2.d)) {
            Text(title, Modifier.semantics { heading() }, style = MaterialTheme.typography.titleMedium.solid(), color = Ink)
        }
        Spacer(Modifier.weight(1f))
        if (right != null) right()
        else Box(Modifier.padding(end = 12.d).size(34.d, 10.d).drawBehind {
            if (down) drawRect(Ink) else { frame(u); if (!shut) box(u, 1f, 3f, 32f, 1f) }
        })
    }
    if (!shut) Column(Modifier.fillMaxWidth(), content = content)
}

/** A bold name and what it says, on one line when they fit. */
@Composable
private fun Fact(name: String, value: String, open: (() -> Unit)? = null, arrow: Boolean = false) {
    Row((if (open == null) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = "Open $name", onClick = open)).fillMaxWidth().semantics(mergeDescendants = true) {}.heightIn(min = if (open == null) 24.d else 32.d).padding(horizontal = 10.d, vertical = 3.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.d)) {
        Text(name, style = MaterialTheme.typography.titleMedium, color = Ink)
        Text(value, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = Ink, textAlign = TextAlign.End)
        if (arrow) Text("▸", Modifier.clearAndSetSemantics {}, style = MaterialTheme.typography.bodyLarge, color = Ink)
    }
}

private fun span(s: Double): String {
    val d = (s / 86_400).toInt(); val h = (s % 86_400 / 3600).toInt(); val m = (s % 3600 / 60).toInt()
    fun n(k: Int, w: String) = "$k $w${if (k == 1) "" else "s"}"
    return if (d > 0) n(d, "day") + (if (h > 0) ", ${n(h, "hour")}" else "") else if (h > 0) n(h, "hour") + (if (m > 0) ", ${n(m, "minute")}" else "") else n(m, "minute")
}

/** The pulse as ink on ruled paper. */
@Composable
private fun Pulse(h: HeartNow, modifier: Modifier, place: PulsePlace, open: () -> Unit) {
    val px = LocalDot.current.px
    Box(modifier.framed().padding(1.d).clipToBounds()) {
        Ruled(px); PulseButton(h, Modifier.fillMaxSize().ownLayer(), place, open)
    }
}
/** Its own layer, so the paper isn't drawn again for every beat. */
@Composable
private fun Ruled(px: Int) = Box(Modifier.fillMaxSize().ownLayer().drawBehind {
    val u = px.toFloat()
    // the paper's own lines begin five steps in
    drawRect(paper(px)); drawRect(Paper, size = Size(size.width, u)); drawRect(Paper, size = Size(u, size.height))
    var y = 6; while (y * u < size.height) { if (y % 30 != 0) box(u, 0f, y.toFloat(), 1f, 1f); y += 6 }
})

@Composable
private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth()) { levels.forEachIndexed { i, l -> if (i > 0) Dots(); MacLevel(l, Modifier) } }

// MARK: Home

@Composable
internal fun MacHome(s: HomeState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val dots = across(); val wide = dots >= 480
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Column(Modifier.padding(start = 10.d, end = 4.d, top = 5.d)) {
            Text(s.greeting, style = MaterialTheme.typography.bodyLarge.solid(), color = Ink)
            Headline(s.sentence, Modifier.padding(top = 2.d))
            HomeNotes(s)
        }
        // each with the button that deals with it, between the sentence and the pulse
        for (n in s.needs) MacNeed(n, Modifier.padding(horizontal = 10.d).padding(top = 6.d))
        if (s.shows("heart")) Column(Modifier.padding(horizontal = 10.d).padding(top = if (s.needs.isEmpty()) 2.d else 8.d)) {
            Pulse(s.heart, Modifier.fillMaxWidth().height(if (wide) 90.d else 66.d), PulsePlace.Page, s.openHeart)
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(top = 6.d, bottom = 5.d)) {
                Text(s.heart.word, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium.solid(), color = Ink)
                s.heart.number?.let { Text("$it bpm", style = MaterialTheme.typography.titleMedium.solid(), color = Ink) }
            }
        }
        for (row in s.actions.chunked(if (dots >= 236) 4 else 2)) Row(Modifier.padding(start = 10.d, end = 9.d, bottom = 7.d).widthIn(max = 380.d).fillMaxWidth(), Arrangement.SpaceBetween) {
            for (a in row) MacPicture(a, if (dots >= 236) Modifier else Modifier.weight(1f))
        }
        Line()
        if (wide) Row {
            Column(Modifier.weight(1f)) { Levels(s.levels, Modifier.padding(bottom = 8.d).redacted(s.vitals == null)) }
            Box(Modifier.width(1.d).background(Ink))
        } else Levels(s.levels, Modifier.padding(bottom = 5.d).redacted(s.vitals == null))
        More(s, dots)
        Spacer(Modifier.height(24.d))
    }
}

/** The day, and the computer itself. */
@Composable
private fun ColumnScope.More(s: HomeState, dots: Int) {
    Box(Modifier.padding(horizontal = 10.d)) { NotifyCard() }
    val g = s.glance ?: return
    val parts = buildList<@Composable () -> Unit> {
        fun part(id: String, p: @Composable () -> Unit) { if (s.shows(id)) add(p) }
        part("uptime") { g.boot?.let { Fact("On for", span(System.currentTimeMillis() / 1000.0 - it), { s.openTool("startup") }) } }
        part("screentime") { ScreenTime(g) { s.openApps("cpu") } }
        part("heartday") { Day(g, dots) { s.openTool("history") } }
        part("computer") {
            Column(Modifier.clickable(role = Role.Button, onClickLabel = "Open Drive Health") { s.openTool("drives") }.padding(vertical = 3.d)) {
                g.chip?.let { Fact("Processor", it) }
                g.memTotal?.let { Fact("Memory", Fmt.mem(it)) }
                g.os?.let { Fact("System", it) }
                g.setup?.let { Fact("Set up", HomeText.age(it, System.currentTimeMillis() / 1000.0)) }
            }
        }
        val (apps, _) = HomeText.hungry(g)
        if (apps.isNotEmpty()) part("hungry") {
            Column(Modifier.clickable(role = Role.Button, onClickLabel = "Open Apps") { s.openApps("cpu") }.padding(vertical = 3.d)) {
                Fact("Busiest this week", "")
                for (a in apps.take(3)) Row(Modifier.padding(horizontal = 10.d, vertical = 1.d)) {
                    Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("${(a.share * 100).toInt()}%", style = MaterialTheme.typography.bodyLarge, color = Ink)
                }
            }
        }
    }
    if (parts.isEmpty()) return
    Drawer("More about this computer", "more") { parts.forEachIndexed { i, p -> if (i > 0) Dots(); p() } }
}

@Composable
private fun ScreenTime(g: Glance, open: () -> Unit) = Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Open Apps", onClick = open).padding(vertical = 4.d)) {
    Fact("Screen time today", span(g.todayTotal))
    val most = g.today.maxOfOrNull { it.secs }?.coerceAtLeast(1.0) ?: 1.0
    for (a in g.today.take(4)) Row(Modifier.padding(horizontal = 10.d, vertical = 2.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.d)) {
        Text(a.name, Modifier.weight(1.1f), style = MaterialTheme.typography.bodySmall, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Box(Modifier.weight(1f)) { TimeBar(a.secs / most) }
        Text(Fmt.span(a.secs), Modifier.width(48.d), style = MaterialTheme.typography.bodySmall, color = Ink, textAlign = TextAlign.End)
    }
}
@Composable
private fun TimeBar(f: Double) { val px = LocalDot.current.px; Box(Modifier.fillMaxWidth().height(8.d).drawBehind { val u = px.toFloat(); val w = maxOf(2 * u, Math.round(size.width * f / u) * u); drawRect(Ink, size = Size(w, size.height)); drawRect(Fill.Dark.brush(px), Offset(u, u), Size(w - 2 * u, size.height - 2 * u)) }) }

/** 24 bars, from the last full hour yesterday to now. Medium is Calm, black is Busy, slanted is Working hard; only what appears is in the key. */
@Composable
private fun Day(g: Glance, dots: Int, open: () -> Unit) = Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Open Health History", onClick = open).padding(vertical = 4.d)) {
    Fact("Heart, last 24 hours", "")
    if (g.heart.size > 1) {
        val px = LocalDot.current.px; val measure = rememberTextMeasurer(); val small = MaterialTheme.typography.labelSmall.copy(color = Ink)
        val end = g.heart.last().t; val first = end - 24 * 3600
        val hours = (0 until 24).map { h -> g.heart.filter { it.t >= first + h * 3600 && it.t <= first + (h + 1) * 3600 }.maxOfOrNull { it.bpm } }
        val fmt = remember { java.time.format.DateTimeFormatter.ofPattern("h a") }
        fun fill(b: Double) = if (b >= 140) Fill.Slanted else if (b >= 100) null else Fill.Medium
        val step = ((dots - 20 - 26) / 24).coerceIn(4, 12)
        Box(Modifier.padding(horizontal = 10.d).fillMaxWidth().height(88.d).semantics { contentDescription = "Average ${g.heartAvg.toInt()}, highest ${g.heartPeak.toInt()} beats per minute" }.drawBehind {
            val u = px.toFloat(); val tall = 60f; val left = 26f; val base = 70f
            for (v in listOf(120, 60)) {
                val y = base - v / 120f * tall
                drawRect(Fill.Across.brush(px), Offset(left * u, y * u), Size(step * 24 * u, u))
                val t = measure.measure("$v", small); drawText(t, topLeft = Offset((left - 5) * u - t.size.width, y * u - Math.round(t.size.height / 2 / u) * u))
            }
            hours.forEachIndexed { i, b -> if (b != null) {
                val h = Math.round(b / 120 * tall).toFloat().coerceIn(2f, 70f); val x = left + i * step; val w = step - 2f
                box(u, x, base - h, w, h); fill(b)?.let { f -> drawRect(f.brush(px), Offset((x + 1) * u, (base - h + 1) * u), Size((w - 2) * u, (h - 1) * u)) }
            } }
            box(u, left, base, step * 24f - 2, 1f)
            val zone = java.time.ZoneId.systemDefault()
            for (i in listOf(0, 6, 12, 18)) drawText(measure.measure(fmt.format(java.time.Instant.ofEpochSecond((first + i * 3600).toLong()).atZone(zone)), small), topLeft = Offset((left + i * step) * u, (base + 4) * u))
            val now = measure.measure("Now", small); drawText(now, topLeft = Offset((left + 24 * step - 2) * u - now.size.width, (base + 4) * u))
        })
        FlowRow(Modifier.padding(start = 36.d, end = 10.d, bottom = 4.d), horizontalArrangement = Arrangement.spacedBy(12.d)) {
            for ((word, f, yes) in listOf(Triple("Calm", Fill.Medium, hours.any { it != null && it < 100 }), Triple("Busy", null, hours.any { it != null && it >= 100 && it < 140 }), Triple("Working hard", Fill.Slanted, hours.any { it != null && it >= 140 }))) if (yes)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.d)) {
                    Box(Modifier.size(12.d).drawBehind { val u = px.toFloat(); frame(u); if (f == null) drawRect(Ink) else drawRect(f.brush(px), Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u)) })
                    Text(word, style = small)
                }
        }
        Text("Average ${g.heartAvg.toInt()}, highest ${g.heartPeak.toInt()}.", Modifier.padding(horizontal = 10.d), style = MaterialTheme.typography.bodyLarge, color = Ink)
    }
}

// MARK: Heart

@Composable
internal fun MacHeart(s: HeartState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val dots = across(); val wide = dots >= 480
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Headline(s.sentence, Modifier.padding(start = 10.d, end = 4.d, top = 6.d))
        FlowRow(Modifier.fillMaxWidth().padding(horizontal = 10.d).padding(bottom = 4.d), horizontalArrangement = Arrangement.SpaceBetween) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.d)) {
                Text(s.heart.number?.toString() ?: "–", style = LocalSkin.current.number(Triage.palette, 64f), color = Ink, maxLines = 1)
                Column(Modifier.align(Alignment.Bottom).padding(bottom = 13.d)) { Text("bpm", style = MaterialTheme.typography.bodyLarge.solid(), color = Ink); Text(s.heart.word, style = MaterialTheme.typography.titleMedium.solid(), color = Ink) }
            }
            if (!s.offline) Column(Modifier.align(Alignment.Bottom).padding(bottom = 13.d), horizontalAlignment = if (!wide && s.heart.word.length > 6) Alignment.Start else Alignment.End) {      // below the number then, not beside it
                s.vitals.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodyLarge.solid(), color = Ink) }
                s.vitals.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodyLarge.solid(), color = Ink) }
            }
        }
        Box(Modifier.fillMaxWidth().height(if (wide) 140.d else 104.d).ruled().padding(vertical = 1.d).clipToBounds()) {
            Ruled(LocalDot.current.px)
            EcgView(s.vitals.bpm, Ink, Modifier.fillMaxSize().ownLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
        }
        if (s.history.size > 4) Lately(s.history)
        s.fix?.let { f -> MacButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.padding(horizontal = 10.d).padding(top = 4.d, bottom = 10.d).fillMaxWidth()) { Text(f.title) } }
        Drawer("What's driving it", "driving") {
            Levels(s.levels, Modifier.padding(bottom = 4.d))
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(horizontal = 10.d).padding(bottom = 6.d), style = MaterialTheme.typography.bodySmall, color = Ink) }
        }
        if (s.busiest.isNotEmpty()) Drawer("Working hardest", "busiest") {
            Column(Modifier.padding(horizontal = 10.d, vertical = 5.d)) {
                Row { Text("Name", Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Ink); Text("Processor", style = MaterialTheme.typography.bodySmall, color = Ink); Text("Memory", Modifier.width(66.d), style = MaterialTheme.typography.bodySmall, color = Ink, textAlign = TextAlign.End) }
                for (a in s.busiest) Row(Modifier.padding(top = 2.d).semantics(mergeDescendants = true) {}) {
                    Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = Ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(Fmt.pct(a.cpu), style = MaterialTheme.typography.bodyLarge, color = Ink)
                    Text(Fmt.mem(a.memory), Modifier.width(66.d), style = MaterialTheme.typography.bodyLarge, color = Ink, textAlign = TextAlign.End)
                }
            }
        }
        Drawer("Keep it going", "keep") {
            HeartSwitches(s, Modifier.padding(horizontal = 10.d))
            FlowRow(Modifier.padding(horizontal = 10.d, vertical = 6.d), horizontalArrangement = Arrangement.spacedBy(13.d)) { for (a in s.more) MacButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page, a.run), Modifier) { Text(a.title) } }
        }
        Spacer(Modifier.height(24.d))
    }
}

/** The last minute or two, one dot thick, with its lowest and highest at the left. */
@Composable
private fun Lately(beats: List<Double>) {
    val u = LocalDot.current.px.toFloat(); val lo = beats.min(); val hi = beats.max()
    Row(Modifier.fillMaxWidth().padding(horizontal = 10.d, vertical = 7.d).height(40.d).semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }, horizontalArrangement = Arrangement.spacedBy(6.d)) {
        Column(Modifier.fillMaxHeight(), Arrangement.SpaceBetween, Alignment.End) { for (v in listOf(hi, lo)) Text("${Math.round(v)}", style = MaterialTheme.typography.labelSmall.solid(), color = Ink) }
        Box(Modifier.weight(1f).fillMaxHeight().framed().drawBehind {
            val cols = (size.width / u).toInt() - 2; val rows = (size.height / u).toInt() - 8; val room = maxOf(hi - lo, 8.0); val low = (hi + lo) / 2 - room / 2
            var last: Int? = null
            for (c in 0 until cols) {
                val at = c.toDouble() / (cols - 1) * (beats.size - 1); val i = at.toInt().coerceAtMost(beats.size - 2); val b = beats[i] + (beats[i + 1] - beats[i]) * (at - i)
                val y = 3 + rows - Math.round((b - low) / room * rows).toInt(); val was = last ?: y
                box(u, 1f + c, minOf(y, if (was < y) was + 1 else was).toFloat(), 1f, (kotlin.math.abs(y - was)).coerceAtLeast(1).toFloat()); last = y
            }
        })
        Column(Modifier.fillMaxHeight(), Arrangement.Center) { Text("Lately", style = MaterialTheme.typography.labelSmall, color = Ink) }
    }
}

// MARK: Tools

@Composable
internal fun MacTools(s: ToolsState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val dots = across(); val columns = (dots / 64).coerceIn(2, 8)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        val find: @Composable (Modifier) -> Unit = { m -> Row(m, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.d)) {
            Text("Find:", style = MaterialTheme.typography.titleMedium, color = Ink); FindBox(s.query, "Find a tool", Modifier.weight(1f), s.search) {}
        } }
        if (dots >= 230) Row(Modifier.fillMaxWidth().padding(horizontal = 10.d, vertical = 3.d), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(11.d)) { LocalSkin.current.Title("Tools", TitleKind.Page, Modifier); find(Modifier.weight(1f)) }
        else Column(Modifier.padding(horizontal = 10.d, vertical = 4.d)) { LocalSkin.current.Title("Tools", TitleKind.Page, Modifier); find(Modifier.fillMaxWidth()) }
        val found = s.found
        if (found != null) Column(Modifier.padding(horizontal = 10.d, vertical = 4.d)) { FoundTools(s, found) }
        else {
            Drawer("Pinned", null, right = {
                val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
                Row(Modifier.fillMaxHeight()) {
                    Box(Modifier.width(1.d).fillMaxHeight().background(Ink))
                    Box(Modifier.fillMaxHeight().widthIn(min = 43.d).background(if (down) Ink else Paper).clickable(touch, null, role = Role.Button, onClickLabel = "Edit pinned tools", onClick = s.editPins), contentAlignment = Alignment.Center) { Text("Edit", style = MaterialTheme.typography.titleMedium, color = if (down) Paper else Ink) }
                }
            }) {
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(10.d), style = MaterialTheme.typography.bodyLarge, color = Ink)
                else Grid(s, s.pins, columns)
            }
            for ((g, list) in s.groups) Drawer(g, g) { Grid(s, list, columns) }
            Line()
            s.note?.let { Text(it, Modifier.padding(10.d), style = MaterialTheme.typography.bodySmall, color = Ink) }
            Spacer(Modifier.height(20.d))
        }
    }
}

@Composable
private fun Grid(s: ToolsState, tools: List<ToolEntry>, columns: Int) = Column(Modifier.fillMaxWidth().padding(start = 10.d, end = 10.d, top = 5.d, bottom = 1.d), verticalArrangement = Arrangement.spacedBy(1.d)) {
    for (row in tools.chunked(columns)) Row(Modifier.fillMaxWidth()) {
        for (i in 0 until columns) row.getOrNull(i)?.let { t -> ToolButton(s, t, Modifier.weight(1f)) {
            Column(Modifier.fillMaxWidth().heightIn(min = 59.d), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.d)) {
                Icon(t.icon, null, Modifier.size(32.d), tint = if (s.on(t)) Paper else Ink, name = t.kit)
                Text(s.title(t) + (if (s.on(t)) ": On" else ""), style = MaterialTheme.typography.labelMedium.solid(), color = Ink, textAlign = TextAlign.Center, maxLines = 3)
            }
        } } ?: Spacer(Modifier.weight(1f))
    }
}

// MARK: Free Up Space

@Composable
internal fun MacSpace(s: SpaceState) = Column(Modifier.fillMaxSize()) {
    SpacePull(s, Modifier.weight(1f)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 16.d)) {
            item(key = "sum") {
                Column(Modifier.padding(start = 10.d, end = 6.d, top = 6.d, bottom = 8.d), verticalArrangement = Arrangement.spacedBy(2.d)) {
                    Headline(s.headline)
                    s.line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = Ink) }
                    if (s.groups.isNotEmpty()) Shares(s, Modifier.padding(top = 6.d, end = 4.d))
                }
                Line()
            }
            itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column { if (i > 0) Dots(); SpaceGroupRow(s, g) } }
            if (s.groups.isNotEmpty()) item(key = "end") { Line() }
            if (s.trash != null) item(key = "trash") { SpaceTrashRow(s); Line() }
        }
    }
    if (s.ready) Column { Line(); SpaceFoot(s, Modifier.padding(horizontal = 10.d, vertical = 6.d)) }
}

/** One bar, a piece for each group as wide as it's big. Black is ready to free; the rest is only counted. */
@Composable
private fun Shares(s: SpaceState, modifier: Modifier) = Column(modifier, verticalArrangement = Arrangement.spacedBy(4.d)) {
    val px = LocalDot.current.px
    Row(Modifier.fillMaxWidth().height(20.d).framed().padding(1.d).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} is ready to free" }) {
        s.groups.forEachIndexed { i, g ->
            if (i > 0) Box(Modifier.width(1.d).fillMaxHeight().background(if (s.groups[i - 1].tick != SpaceLogic.Tick.None && g.tick != SpaceLogic.Tick.None) Paper else Ink))
            Box(Modifier.weight((g.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.02f)).fillMaxHeight().let { if (g.tick != SpaceLogic.Tick.None) it.background(Ink) else it.filled(Fill.Light) })
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.d)) {
        Box(Modifier.size(12.d).background(Ink)); Text("Ready to free", style = MaterialTheme.typography.labelSmall, color = Ink)
        Box(Modifier.padding(start = 8.d).size(12.d).drawBehind { val u = px.toFloat(); frame(u); drawRect(Fill.Light.brush(px), Offset(u, u), Size(size.width - 2 * u, size.height - 2 * u)) }); Text("Your call", style = MaterialTheme.typography.labelSmall, color = Ink)
    }
}
