@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.aqua

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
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
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.theme.Triage

@Composable private fun Rule() = Box(Modifier.fillMaxWidth().height(1.dp).background(Aq.rule))
@Composable private fun Head(t: String, modifier: Modifier = Modifier) = GroupLabel(t, modifier.padding(horizontal = 10.dp).padding(top = 16.dp, bottom = 7.dp))
@Composable private fun Table(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.padding(horizontal = 10.dp).fillMaxWidth().table().padding(1.dp), content = content)

/** A row of a table: its name in bold, what it says in blue, and an arrow when it goes somewhere. */
@Composable
private fun Line(name: String, value: String, open: (() -> Unit)? = null, unfolded: Boolean? = null, detail: String? = null, lead: (@Composable () -> Unit)? = null, plain: Boolean = false) {
    val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState()
    Row((if (open == null) Modifier else Modifier.clickable(touch, null, role = Role.Button, onClickLabel = if (unfolded == true) "Close $name" else "Open $name", onClick = open)).fillMaxWidth()
        .let { if (down) it.background(Brush.verticalGradient(listOf(hex(0x4576C6), hex(0x2A58AE))), RoundedCornerShape(8.dp)) else it }.semantics(mergeDescendants = true) {}.heightIn(min = 44.dp).padding(horizontal = 10.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
        lead?.invoke()
        FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceBetween, verticalArrangement = Arrangement.Center) {
            Column { Text(name, Modifier.padding(end = 8.dp), style = MaterialTheme.typography.titleMedium, color = if (down) Color.White else Color.Black); detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (down) Color.White else Aq.detail) } }
            if (value.isNotEmpty()) Text(value, Modifier.align(Alignment.CenterVertically), style = if (plain) MaterialTheme.typography.bodySmall else MaterialTheme.typography.bodyLarge, color = if (down) Color.White else if (plain) Aq.detail else Aq.value)
        }
        if (open != null) Chev(if (down) Color.White else Aq.chev, unfolded == true)
    }
}

/** The display set into the page: trace on top, its word and number below a line. */
@Composable
private fun Display(h: HeartNow, modifier: Modifier, tall: Dp, pulse: @Composable (Modifier) -> Unit) = Column(modifier.fillMaxWidth().glass(true).clip(RoundedCornerShape(8.dp))) {
    Box(Modifier.fillMaxWidth().height(tall).padding(horizontal = 1.dp).clipToBounds()) { Box(Modifier.fillMaxSize().graphicsLayer().etched()); pulse(Modifier.fillMaxSize().graphicsLayer()) }
    Box(Modifier.fillMaxWidth().height(1.dp).background(Aq.ink.copy(alpha = 0.3f)))
    Row(Modifier.heightIn(min = 35.dp).padding(horizontal = 12.dp, vertical = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(h.word, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = Aq.ink)
        h.number?.let { Text(buildAnnotatedString { pushStyle(SpanStyle(fontWeight = FontWeight.Bold)); append("$it"); pop(); append(" bpm") }, style = MaterialTheme.typography.bodyLarge, color = Aq.ink) }
    }
}

@Composable
private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) = Table(modifier) { levels.forEachIndexed { i, l -> if (i > 0) Rule(); AquaLevel(l, Modifier) } }

// MARK: Home

@Composable
internal fun AquaHome(s: HomeState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val large = LocalDensity.current.fontScale > 1.3f; val wide = maxWidth >= 700.dp && !large
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = if (wide) 14.dp else 0.dp)) {
        Column(Modifier.padding(start = 16.dp, end = 12.dp, top = 7.dp, bottom = 9.dp)) {
            Text(s.greeting, style = MaterialTheme.typography.bodySmall.pressed(), color = Aq.head)
            Headline(s.sentence)
            HomeNotes(s)
        }
        for (n in s.needs) AquaNeed(n, Modifier.padding(horizontal = 10.dp).padding(bottom = 10.dp))
        if (s.shows("heart")) Box(Modifier.padding(horizontal = 10.dp).clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart)) { Display(s.heart, Modifier, if (wide) 122.dp else 82.dp) { PulseButton(s.heart, it, PulsePlace.Page, s.openHeart) } }
        for (row in s.actions.chunked(if (large) 2 else 4)) Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(horizontal = 8.dp).padding(top = 12.dp)) { for (a in row) AquaRound(a, Modifier.weight(1f)) }
        Spacer(Modifier.height(12.dp))
        if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.redacted(s.vitals == null))
        More(s)
        Spacer(Modifier.height(20.dp))
    }
}

@Composable
private fun More(s: HomeState) {
    Box(Modifier.padding(horizontal = 10.dp).padding(top = 10.dp)) { NotifyCard() }
    val g = s.glance ?: return
    var time by rememberSaveable { mutableStateOf(false) }; var about by rememberSaveable { mutableStateOf(false) }
    val (apps, _) = HomeText.hungry(g)
    val rows = buildList<@Composable () -> Unit> {
        fun row(id: String, r: @Composable () -> Unit) { if (s.shows(id)) add(r) }
        row("screentime") { Column {
            Line("Screen Time Today", Fmt.span(g.todayTotal), { time = !time }, time)
            if (time) Column(Modifier.padding(start = 10.dp, end = 10.dp, bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val top = g.today.maxOfOrNull { it.secs }?.coerceAtLeast(1.0) ?: 1.0
                for (a in g.today.take(5)) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(a.name, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = Color.Black, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Box(Modifier.weight(1.2f)) { GelBar(a.secs / top, Aq.fillBlue) }
                    Text(Fmt.span(a.secs), Modifier.widthIn(min = 56.dp), style = MaterialTheme.typography.bodySmall, color = Aq.value, textAlign = TextAlign.End)
                }
                Week(g.week)
            }
        } }
        apps.firstOrNull()?.let { a -> row("hungry") { Line("Busiest This Week", a.name, { s.openApps("cpu") }) } }
        row("heartday") { Line("Heart, Last 24 Hours", "Average ${g.heartAvg.toInt()}", { s.openTool("history") }, detail = "Highest ${g.heartPeak.toInt()}") }
        g.boot?.let { b -> row("uptime") { Line("On For", Fmt.span(System.currentTimeMillis() / 1000.0 - b), { s.openTool("startup") }) } }
        row("computer") { Column {
            Line("About This ${s.words.mac.replaceFirstChar { it.uppercase() }}", g.chip ?: "", { about = !about }, about)
            if (about) Column(Modifier.padding(start = 10.dp, end = 10.dp, bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                for (t in listOfNotNull(g.memTotal?.let { "${Fmt.mem(it)} memory" }, g.os, g.setup?.let { "Set up ${HomeText.age(it, System.currentTimeMillis() / 1000.0)} ago" })) Text(t, style = MaterialTheme.typography.bodyMedium, color = Aq.detail)
                AquaButton(ButtonSpec(ButtonKind.Other, true, false, Place.Page) { s.openTool("drives") }, Modifier) { Text("Drive Health") }
            }
        } }
    }
    if (rows.isEmpty()) return
    Head("More about this computer")
    Table { rows.forEachIndexed { i, r -> if (i > 0) Rule(); r() } }
}

/** A week of screen time in gel, today in blue. */
@Composable
private fun Week(days: List<Glance.Day>) {
    val top = days.maxOfOrNull { it.secs }?.coerceAtLeast(1.0) ?: return
    Row(Modifier.fillMaxWidth().padding(top = 4.dp).semantics(mergeDescendants = true) { contentDescription = days.joinToString { "${it.label}, ${Fmt.span(it.secs)}" } }, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
        for (d in days) Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            Box(Modifier.fillMaxWidth().height((4 + 54 * d.secs / top).dp).border(1.dp, if (d.label == "Today") hex(0x2B5C9A) else hex(0x8E96A0)).background(Brush.horizontalGradient(*(if (d.label == "Today") Aq.fillBlue else Aq.gelWhite))))
            Text(if (d.label == "Today") d.label else d.label.take(3), Modifier.clearAndSetSemantics {}, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = Aq.detail, maxLines = 1, softWrap = false)
        }
    }
}

// MARK: Heart

@Composable
internal fun AquaHeart(s: HeartState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val wide = maxWidth >= 700.dp
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = if (wide) 14.dp else 0.dp)) {
        Headline(s.sentence, Modifier.padding(horizontal = 16.dp, vertical = 9.dp))
        Column(Modifier.padding(horizontal = 10.dp).fillMaxWidth().glass(true).clip(RoundedCornerShape(8.dp))) {
            Row(Modifier.padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(s.heart.number?.toString() ?: "–", style = LocalSkin.current.number(Triage.palette, 64f), color = LocalSkin.current.pulseInk(Triage.palette, com.alenlvovich.triage.core.models.Level.ofBpm(s.vitals.bpm)), maxLines = 1)
                Column(Modifier.padding(start = 8.dp).weight(1f)) { Text("bpm", style = MaterialTheme.typography.bodyLarge, color = Aq.ink); Text(s.heart.word, style = MaterialTheme.typography.titleMedium, color = Aq.ink) }
                if (!s.offline) Column(horizontalAlignment = Alignment.End) {
                    s.vitals.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodySmall, color = Aq.ink) }
                    s.vitals.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodySmall, color = Aq.ink) }
                }
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(Aq.ink.copy(alpha = 0.3f)))
            Box(Modifier.fillMaxWidth().height(if (wide) 180.dp else 128.dp).padding(horizontal = 1.dp).clipToBounds()) {
                Box(Modifier.fillMaxSize().graphicsLayer().etched())
                EcgView(s.vitals.bpm, if (s.offline) Aq.detail else LocalSkin.current.pulseInk(Triage.palette, com.alenlvovich.triage.core.models.Level.ofBpm(s.vitals.bpm)), Modifier.fillMaxSize().graphicsLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
            }
            if (s.history.size > 4) { Box(Modifier.fillMaxWidth().height(1.dp).background(Aq.ink.copy(alpha = 0.3f))); Lately(s.history) }
        }
        s.fix?.let { f -> AquaButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.padding(horizontal = 10.dp).padding(top = 12.dp).fillMaxWidth()) { Text(f.title) } }
        Head("What's driving it"); Levels(s.levels)
        s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(horizontal = 20.dp, vertical = 6.dp), style = MaterialTheme.typography.bodySmall.pressed(), color = Aq.detail) }
        if (s.busiest.isNotEmpty()) { Head("Working hardest"); Table { s.busiest.forEachIndexed { i, a -> if (i > 0) Rule(); Line(a.name, "${Fmt.pct(a.cpu)}, ${Fmt.mem(a.memory)}", lead = { LocalSkin.current.Monogram(a.name, Modifier.size(29.dp)) }) } } }
        Table(Modifier.padding(top = 16.dp)) { HeartSwitches(s, Modifier.padding(horizontal = 10.dp)) }
        if (s.more.isNotEmpty()) Table(Modifier.padding(top = 16.dp)) { s.more.forEachIndexed { i, a -> if (i > 0) Rule(); Line(a.title, "", a.run) } }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun Lately(beats: List<Double>) {
    val lo = beats.min(); val hi = beats.max()
    Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp).semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Lately", style = MaterialTheme.typography.bodySmall, color = Aq.ink)
        Canvas(Modifier.weight(1f).height(30.dp)) {
            val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
            beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * (size.height - 6.dp.toPx())).toFloat(); if (i == 0) path.moveTo(x, y) else path.lineTo(x, y) }
            drawPath(path, Aq.ink, style = Stroke(1.6.dp.toPx(), join = StrokeJoin.Round))
        }
        Text("${Math.round(lo)} to ${Math.round(hi)}", style = MaterialTheme.typography.bodySmall, color = Aq.ink)
    }
}

// MARK: Tools

@Composable
internal fun AquaTools(s: ToolsState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val large = LocalDensity.current.fontScale > 1.3f; val wide = maxWidth >= 700.dp && !large
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.fillMaxWidth().drawBehind { drawRect(Brush.verticalGradient(listOf(hex(0xD3DAE2), hex(0xA9B6C4)))); drawRect(hex(0x7D8A98), Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }.padding(horizontal = 8.dp)) { SearchField(s.query, s.search, "Search Tools") }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
            val found = s.found
            if (found != null) {
                Spacer(Modifier.height(12.dp))
                if (found.isEmpty()) Table { AquaEmpty("No tool called that", "Try what you want to do, like “sign” or “slow”.", Modifier) } else Rows(s, found, true)
            } else {
                Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(start = 10.dp, end = 10.dp), verticalAlignment = Alignment.CenterVertically) { GroupLabel("Pinned", Modifier.weight(1f)); BarButton(s.editPins) { Text("Edit") } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(horizontal = 20.dp), style = MaterialTheme.typography.bodyMedium.pressed(), color = Aq.detail)
                else for (row in s.pins.chunked(if (large) 2 else 4)) Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(horizontal = 8.dp).padding(bottom = 4.dp)) {
                    for (t in row) AquaRound(ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t)) { s.open(t) }, Modifier.weight(1f)); repeat((if (large) 2 else 4) - row.size) { Spacer(Modifier.weight(1f)) }
                }
                if (wide) for (pair in s.groups.chunked(2)) Row { for ((g, list) in pair) Column(Modifier.weight(1f)) { Head(g); Rows(s, list, false) } }
                else for ((g, list) in s.groups) { Head(g); Rows(s, list, false) }
                s.note?.let { Text(it, Modifier.padding(horizontal = 20.dp, vertical = 12.dp), style = MaterialTheme.typography.bodySmall.pressed(), color = Aq.detail) }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@Composable
private fun Rows(s: ToolsState, list: List<ToolEntry>, whole: Boolean) = Table { list.forEachIndexed { i, t ->
    if (i > 0) Rule()
    ToolButton(s, t) {
        Row(Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(horizontal = 10.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Tile(t.icon, t.kit, 29.dp)
            if (whole) Column(Modifier.weight(1f)) { Text(s.title(t), style = MaterialTheme.typography.titleMedium, color = Color.Black); Text(t.what, style = MaterialTheme.typography.bodySmall, color = Aq.detail) }
            else FlowRow(Modifier.weight(1f), horizontalArrangement = Arrangement.SpaceBetween) { Text(s.title(t), Modifier.padding(end = 8.dp), style = MaterialTheme.typography.titleMedium, color = Color.Black); Text(s.brief(t), Modifier.align(Alignment.CenterVertically), style = MaterialTheme.typography.bodySmall, color = if (s.on(t)) Aq.value else Aq.detail) }
            Chev()
        }
    }
} }

// MARK: Free Up Space

@Composable
internal fun AquaSpace(s: SpaceState) = Column(Modifier.fillMaxSize()) {
    SpacePull(s, Modifier.weight(1f)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 10.dp, end = 10.dp, bottom = 20.dp)) {
            item(key = "sum") {
                Row(Modifier.padding(horizontal = 6.dp, vertical = 11.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Art("aqua", "icons/storage.png", Modifier.size(57.dp))
                    Column { Headline(s.headline); s.line?.let { Text(it, style = MaterialTheme.typography.bodyMedium.pressed(), color = Aq.head) } }
                }
                if (s.groups.isNotEmpty()) Row(Modifier.fillMaxWidth().padding(bottom = 12.dp).height(22.dp).border(1.dp, hex(0x7E7E7E)).padding(1.dp).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }) {
                    for (g in s.groups) { val on = g.tick != SpaceLogic.Tick.None
                        Box(Modifier.weight((g.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.02f)).fillMaxHeight().background(Brush.verticalGradient(*(if (on) Aq.fillAmber else Aq.gelWhite))).drawBehind { drawRect(Color.Black.copy(alpha = 0.35f), Offset(size.width - 1.dp.toPx(), 0f), Size(1.dp.toPx(), size.height)) }) }
                }
            }
            itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex).padding(horizontal = 1.dp)) { if (i > 0) Rule(); SpaceGroupRow(s, g) } }
            if (s.trash != null) item(key = "trash") { Column(Modifier.padding(top = 14.dp).table()) { SpaceTrashRow(s) } }
        }
    }
    if (s.ready) Box(Modifier.fillMaxWidth().drawBehind { drawRect(Brush.verticalGradient(*Aq.dock)); drawRect(hex(0xA9B0B8), size = Size(size.width, 1.dp.toPx())) }) { SpaceFoot(s, Modifier.padding(horizontal = 14.dp, vertical = 12.dp)) }
}
