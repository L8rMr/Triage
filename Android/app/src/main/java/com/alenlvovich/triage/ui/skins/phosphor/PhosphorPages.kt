package com.alenlvovich.triage.ui.skins.phosphor

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.BusiestApps
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.home.HomeMore
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.skin.Group
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField

/** Words begin 15 in; lines and keys reach 8 from the edge. */
private val Words = 15.dp
private val Lines = 8.dp

@Composable
private fun Rule(modifier: Modifier = Modifier, strong: Boolean = false) = Box(modifier.fillMaxWidth().height(2.dp).background(if (strong) Half else Quarter))

@Composable
internal fun PhosphorHome(s: HomeState) {
    // the rest is the next page, as a terminal would do it
    var more by rememberSaveable { mutableStateOf(false) }
    BackHandler(more) { more = false }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp; val tall = maxHeight > 640.dp && LocalDensity.current.fontScale < 1.1f
        Column(Modifier.fillMaxSize()) {
            androidx.compose.runtime.key(more) { Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                if (more) {
                    Row(Modifier.fillMaxWidth().clickable(remember { MutableInteractionSource() }, Reverse, role = Role.Button, onClickLabel = "Back to Home") { more = false }.heightIn(min = 48.dp).padding(horizontal = Words), verticalAlignment = Alignment.CenterVertically) {
                        Text("< ", color = Half, style = MaterialTheme.typography.bodyLarge)
                        Text("More about this computer", Modifier.semantics { heading() }, color = Bold, style = MaterialTheme.typography.bodyLarge)
                    }
                    Column(Modifier.padding(horizontal = Lines), verticalArrangement = Arrangement.spacedBy(12.dp)) { HomeMore(s) {} }
                    Spacer(Modifier.height(16.dp))
                } else {
                    First(s, if (wide || tall) 150.dp else 112.dp)
                    if (wide) Column(Modifier.padding(horizontal = Lines).padding(top = 14.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { HomeMore(s) { Text("More about this computer", Modifier.padding(start = 7.dp).semantics { heading() }, color = Bold, style = MaterialTheme.typography.bodyLarge) } }
                    else if (s.glance != null) {
                        Rule(Modifier.padding(horizontal = Lines).padding(top = 6.dp))
                        Row(Modifier.fillMaxWidth().clickable(remember { MutableInteractionSource() }, Reverse, role = Role.Button) { more = true }.heightIn(min = 52.dp).padding(start = Words, end = Words - 3.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("More about this computer", Modifier.weight(1f), color = Normal, style = MaterialTheme.typography.bodyLarge)
                            Tri(false, Normal)
                        }
                        Rule(Modifier.padding(horizontal = Lines))
                    }
                }
            } }
            KeyRow(s.actions.map { it.title }, Modifier.padding(horizontal = Lines).padding(top = 8.dp), enabled = { s.actions[it].enabled }) { s.actions[it].run() }
        }
    }
}

@Composable
private fun First(s: HomeState, trace: Dp) {
    val skin = LocalSkin.current
    Column(Modifier.padding(horizontal = Words)) {
        Text(s.greeting, color = Half, style = MaterialTheme.typography.bodyLarge)
        Headline(s.sentence)
        HomeNotes(s)
    }
    if (s.needs.isNotEmpty()) Column(Modifier.padding(horizontal = Lines).padding(top = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) { for (n in s.needs) skin.Need(n, Modifier) }
    if (s.shows("heart")) {
        PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 8.dp).height(trace).graphicsLayer(), PulsePlace.Page, s.openHeart)
        Row(Modifier.fillMaxWidth().clickable(remember { MutableInteractionSource() }, Reverse, role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(start = Words, end = Words - 3.dp), verticalAlignment = Alignment.Bottom) {
            Text(heartLine(s.heart), Modifier.weight(1f), color = Bold, style = MaterialTheme.typography.bodyLarge)
            Text("Open Heart", Modifier.padding(bottom = 1.dp), color = Normal, style = MaterialTheme.typography.bodyLarge)
            Tri(false, Normal, Modifier.padding(start = 6.dp))
        }
    }
    Column(Modifier.padding(horizontal = Lines).padding(top = 4.dp).redacted(s.vitals == null)) { for (l in s.levels) skin.Level(l, Modifier) }
}

/** "78" twice the size, "bpm" dim, and the word bright. */
@Composable
private fun heartLine(h: HeartNow): AnnotatedString {
    val big = MaterialTheme.typography.headlineLarge.fontSize
    return buildAnnotatedString {
        h.number?.let { withStyle(SpanStyle(fontSize = big)) { append("$it") }; withStyle(SpanStyle(color = Half)) { append(" bpm ") } }
        append(h.word)
    }
}

@Composable
internal fun PhosphorHeart(s: HeartState) {
    val v = s.vitals; val skin = LocalSkin.current; val body = MaterialTheme.typography.bodyLarge
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            // the strip: the trace, a line, and the number three times the size, as on the ward
            Row(Modifier.padding(horizontal = Lines).height(if (wide) 140.dp else 124.dp), verticalAlignment = Alignment.CenterVertically) {
                EcgView(v.bpm, if (s.offline) Half else pulseColor(v.bpm), Modifier.weight(1f).fillMaxHeight().graphicsLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
                Box(Modifier.width(2.dp).fillMaxHeight().background(Half))
                Column(Modifier.padding(horizontal = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(s.heart.number?.toString() ?: "--", color = Bold, style = MaterialTheme.typography.displayLarge, maxLines = 1)
                    Text("bpm", color = Half, style = body)
                }
            }
            Rule(Modifier.padding(horizontal = Lines), strong = true)
            Column(Modifier.padding(horizontal = Words).padding(top = 8.dp)) {
                Headline(s.heart.word)
                Text(s.sentence, color = Normal, style = body)
                Text(listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" "), color = Half, style = body)
            }
            Column(Modifier.padding(horizontal = Lines).padding(top = 10.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                s.fix?.let { f -> MainButton(f.title, onClick = f.run) }
                Group("What's driving it") {
                    Column(Modifier.padding(horizontal = 7.dp, vertical = 4.dp)) { for (l in s.levels) skin.Level(l, Modifier); s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(horizontal = 7.dp), color = Half, style = body) } }
                }
                if (s.busiest.isNotEmpty()) Group("Busiest apps") { Box(Modifier.padding(horizontal = 14.dp).padding(bottom = 12.dp)) { BusiestApps(s) } }
                if (s.history.size > 4) Group("The last few minutes") { Lately(s.history, Modifier.padding(horizontal = 14.dp).padding(bottom = 12.dp)) }
                Group("") { HeartSwitches(s, Modifier.padding(horizontal = 14.dp)) }
                KeyRow(s.more.map { it.title }) { s.more[it].run() }
            }
        }
    }
}

/** Columns eight wide on the cell. The highest and the latest are bright. */
@Composable
private fun Lately(beats: List<Double>, modifier: Modifier) {
    val lo = beats.min(); val hi = beats.max()
    Column(modifier.semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }) {
        Box(Modifier.fillMaxWidth().height(72.dp).drawBehind {
            val n = (size.width / 10.dp.toPx()).toInt().coerceAtLeast(1); val floor = 40.0; val top = maxOf(120.0, hi)
            val v = List(n) { i -> val a = i * beats.size / n; val b = maxOf(a + 1, (i + 1) * beats.size / n); beats.subList(a.coerceAtMost(beats.size - 1), b.coerceAtMost(beats.size)).max() }
            val peak = v.indexOf(v.max()); val step = size.width / n; val dot = 2.dp.toPx()
            v.forEachIndexed { i, x ->
                val h = maxOf(dot, Math.round(size.height * ((x - floor) / (top - floor)).toFloat() / dot) * dot)
                drawRect(if (i == peak || i == n - 1) Bold else Normal, Offset(i * step + 1.dp.toPx(), size.height - h), Size(step - 2.dp.toPx(), h))
            }
        })
        Rule()
        Text(buildAnnotatedString {
            append("Between "); withStyle(SpanStyle(color = Bold)) { append("${Math.round(lo)}") }; append(" and "); withStyle(SpanStyle(color = Bold)) { append("${Math.round(hi)}") }; append(" bpm")
        }, color = Normal, style = MaterialTheme.typography.bodyLarge)
    }
}

@Composable
internal fun PhosphorTools(s: ToolsState) {
    val body = MaterialTheme.typography.bodyLarge
    var at by rememberSaveable { mutableStateOf(0) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp
        val large = LocalDensity.current.fontScale > 1.3f
        Column(Modifier.fillMaxSize()) {
            Row(Modifier.padding(start = Words, end = Lines), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Tools", Modifier.semantics { heading() }, color = Bold, style = MaterialTheme.typography.headlineLarge)
                SearchField(s.query, s.search, "Find a tool", Modifier.weight(1f))
            }
            val found = s.found; val group = s.groups.getOrNull(at) ?: s.groups.firstOrNull()
            androidx.compose.runtime.key(found == null, if (found == null) at else 0) { Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                if (found != null) {
                    if (found.isEmpty()) LocalSkin.current.Empty("No tool is called that.", "Try what you want to do, like \"sign\" or \"slow\".", Modifier)
                    else Rows(s, found, Modifier.padding(horizontal = Lines), whole = true)
                } else {
                    Row(Modifier.fillMaxWidth().clickable(remember { MutableInteractionSource() }, Reverse, role = Role.Button, onClickLabel = "Choose the pinned tools", onClick = s.editPins).heightIn(min = 36.dp).padding(horizontal = Words), verticalAlignment = Alignment.CenterVertically) {
                        Text("PINNED", Modifier.weight(1f).semantics { heading(); contentDescription = "Pinned" }, color = Half, style = body)
                        if (!large) Text(if (s.pins.isEmpty()) "Hold a tool to pin it " else "Hold a tool, or ", color = Half, style = body)
                        Text("[Edit]", color = Normal, style = body)
                    }
                    if (s.pins.isNotEmpty()) KeyRow(s.pins.map { s.title(it) }, Modifier.padding(horizontal = Lines), enabled = { s.can(s.pins[it]) }, height = 56.dp) { s.open(s.pins[it]) }
                    if (wide) Row(Modifier.padding(horizontal = Lines).padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (side in 0..1) Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                            s.groups.filterIndexed { i, _ -> i % 2 == side }.forEach { (g, list) -> Group(g) { Rows(s, list, Modifier.padding(horizontal = 4.dp)) } }
                        }
                    } else if (group != null) {
                        Row(Modifier.fillMaxWidth().padding(horizontal = Words).padding(top = 12.dp)) {
                            Text(group.first.uppercase(), Modifier.weight(1f).semantics { heading(); contentDescription = group.first }, color = Half, style = body)
                            Text("${group.second.size} tools", color = Half, style = body)
                        }
                        Rule(Modifier.padding(horizontal = Lines).padding(top = 2.dp), strong = true)
                        Rows(s, group.second, Modifier.padding(horizontal = Lines))
                    }
                    s.note?.let { Text(it, Modifier.padding(Words), color = Half, style = body) }
                }
            } }
            if (!wide && found == null && s.groups.isNotEmpty()) KeyRow(s.groups.map { it.first }, Modifier.padding(horizontal = Lines).padding(top = 8.dp), on = s.groups.indexOf(group)) { at = it }
        }
    }
}

/** Numbered rows, a rule between them that begins where the names do. */
@Composable
private fun Rows(s: ToolsState, tools: List<ToolEntry>, modifier: Modifier, whole: Boolean = false) = Column(modifier) {
    val body = MaterialTheme.typography.bodyLarge
    tools.forEachIndexed { i, t ->
        if (i > 0) Rule(Modifier.padding(start = 37.dp))
        ToolButton(s, t, Modifier.fillMaxWidth()) {
            Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(start = 7.dp, end = 4.dp, top = 2.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${i + 1}", Modifier.align(Alignment.Top).width(30.dp), color = Bold, style = body)
                Column(Modifier.weight(1f)) {
                    Text(s.title(t), color = Normal, style = body)
                    val line = if (whole) t.what else s.brief(t)
                    if (line.isNotEmpty()) Text(line, color = if (s.on(t)) Bold else Half, style = body)
                }
                Tri(false, Half, Modifier.padding(start = 6.dp))
            }
        }
    }
}

@Composable
internal fun PhosphorSpace(s: SpaceState) {
    val body = MaterialTheme.typography.bodyLarge
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Lines, end = Lines, bottom = 24.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(start = 7.dp, bottom = 10.dp)) {
                        Text(if (s.groups.isEmpty()) s.headline else "${Fmt.bytes(s.picked)} ready to free up, of ${Fmt.bytes(s.total)}.", color = Bold, style = body)
                        s.line?.let { Text(it, color = Half, style = body) }
                    }
                }
                if (s.groups.isNotEmpty()) item(key = "name") { LocalSkin.current.Label("What can go", Modifier) }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g ->
                    Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex).padding(top = if (i == 0) 12.dp else 0.dp)) { if (i > 0) Rule(Modifier.padding(horizontal = 2.dp)); SpaceGroupRow(s, g) }
                }
                if (s.trash != null) item(key = "trash") { Group(s.words.trash, Modifier.padding(top = 8.dp)) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = Lines).padding(top = 8.dp))
    }
}
