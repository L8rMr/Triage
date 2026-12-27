package com.alenlvovich.triage.ui.skins.ulm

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
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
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
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.Group
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.theme.Triage

private val Side = 16.dp

/** The line a group starts with. */
@Composable
private fun InkLine(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(Triage.palette.text))

@Composable
internal fun UlmHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side)) {
            if (s.shows("heart")) Box(Modifier.fillMaxWidth().padding(top = 2.dp, bottom = 12.dp).glass(case).clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open Heart", role = Role.Button, onClick = s.openHeart).padding(8.dp)) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(Modifier.padding(start = 6.dp, top = 4.dp, end = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Bpm(s.heart, 44f, Modifier.widthIn(min = 112.dp))
                        Spacer(Modifier.weight(0.1f)); Scale(s.heart, Modifier.weight(1f).widthIn(max = 560.dp))
                    }
                    Paper(s.heart, Modifier.fillMaxWidth().height(if (wide) 110.dp else 80.dp), PulsePlace.Page, s.openHeart)
                }
            }
            Text(s.greeting, color = p.secondary, style = t.bodyMedium)
            Headline(s.sentence, Modifier.padding(top = 2.dp))
            HomeNotes(s)
            for (n in s.needs) skin.Need(n, Modifier.padding(top = 14.dp))
            Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(top = 18.dp)) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
            if (s.levels.isNotEmpty()) {
                if (large) Column(Modifier.padding(top = 20.dp).redacted(s.vitals == null)) { InkLine(); for (l in s.levels) skin.Level(l, Modifier) }
                else Row(Modifier.widthIn(max = 640.dp).padding(top = 20.dp).redacted(s.vitals == null), horizontalArrangement = Arrangement.spacedBy(17.dp)) { for (l in s.levels) Square(s, l, Modifier.weight(1f)); repeat(3 - s.levels.size) { Spacer(Modifier.weight(1f)) } }
            }
            Column(Modifier.padding(top = 18.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                HomeMore(s) { Column { InkLine(); Text("more about this computer", Modifier.padding(top = 12.dp).semantics { heading(); contentDescription = "More about this computer" }, color = p.text, style = t.titleMedium) } }
            }
        }
    }
}

/** A square of holes: a hundredth each, and for memory one for every gigabyte while they can still be counted. */
@Composable
private fun Square(s: HomeState, l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val t = MaterialTheme.typography; val v = s.vitals
    val gigs = if (l.id == "memory" && v != null) Math.round(v.memTotal / 1_073_741_824.0).toInt() else 0
    val grid = when (gigs) { 8 -> 4 to 2; 16 -> 4 to 4; 18 -> 6 to 3; 24 -> 6 to 4; 32 -> 8 to 4; 36 -> 6 to 6; 48 -> 8 to 6; 64 -> 8 to 8; else -> 10 to 10 }
    val (a, b) = when {
        l.id == "storage" && v != null -> "${Fmt.bytes(v.diskFree)} free" to "of ${Fmt.bytes(v.diskTotal)}"
        gigs > 0 && v != null -> "${Math.round(v.memUsed / 1_073_741_824.0)} GB used" to "of $gigs GB"
        ", " in l.value -> "${l.value.substringBefore(", ")} left" to l.value.substringAfter(", ")
        else -> l.value to ""
    }
    Column(modifier.clickable(remember { MutableInteractionSource() }, null, l.open != null, onClickLabel = "Open ${l.title}", role = Role.Button) { l.open?.invoke() }.semantics(mergeDescendants = true) {}) {
        InkLine()
        Text(small(l.title), Modifier.padding(top = 9.dp, bottom = 7.dp), color = p.text, style = t.titleMedium)
        Holes(grid.first, grid.second, (l.fraction * grid.first * grid.second).toFloat(), Modifier.fillMaxWidth().aspectRatio(grid.first / grid.second.toFloat()))
        Text(a, Modifier.padding(top = 9.dp), color = p.text, style = t.bodySmall)
        if (b.isNotEmpty()) Text(b, color = p.secondary, style = t.bodySmall)
    }
}

@Composable
internal fun UlmHeart(s: HeartState) {
    val p = Triage.palette; val k = case; val v = s.vitals; val skin = LocalSkin.current; val t = MaterialTheme.typography
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side)) {
        Row(Modifier.fillMaxWidth().padding(top = 2.dp).glass(k).padding(start = 14.dp, end = 18.dp, top = 12.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Bpm(s.heart, 44f, Modifier.widthIn(min = 112.dp)); Spacer(Modifier.weight(0.1f)); Scale(s.heart, Modifier.weight(1f).widthIn(max = 560.dp))
        }
        Headline(s.sentence, Modifier.padding(top = 16.dp, bottom = 12.dp))
        Box(Modifier.fillMaxWidth().height(176.dp).clip(RoundedCornerShape(2.dp)).background(k.paper)) {
            EcgView(v.bpm, if (s.offline) Color(0xFF5C574E) else pulseColor(v.bpm), Modifier.fillMaxSize().graphicsLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
            androidx.compose.foundation.Canvas(Modifier.matchParentSize()) { drawRect(Color(0x6623211E), style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx())) }
        }
        Text("One wide square is a fifth of a second.", Modifier.padding(top = 8.dp), color = p.secondary, style = t.bodySmall)
        Text(listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" "), color = p.secondary, style = t.bodySmall)
        s.fix?.let { f -> MainButton(f.title, Modifier.padding(top = 6.dp), onClick = f.run) }
        Column(Modifier.padding(top = 20.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
            Column {
                InkLine(); Text("what's driving it", Modifier.padding(top = 9.dp, bottom = 2.dp).semantics { heading() }, color = p.text, style = t.titleMedium)
                for (l in s.levels) skin.Level(l, Modifier)
                s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(top = 8.dp), color = p.secondary, style = t.bodySmall) }
            }
            if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Column { InkLine(); Text("working hardest", Modifier.padding(top = 9.dp).semantics { heading() }, color = p.text, style = t.titleMedium) }; BusiestApps(s) }
            Column { InkLine(); HeartSwitches(s) }
            Column { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
        }
    }
}

@Composable
internal fun UlmTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    val scale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val across = if (maxWidth >= 700.dp) 8 else if (scale > 1.5f) 2 else if (scale > 1.2f) 3 else 4
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side)) {
            SearchField(s.query, s.search, "Find a tool", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(18.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 14.dp).drawBehind { drawRect(p.text, size = Size(size.width, 1.dp.toPx())) }, verticalAlignment = Alignment.CenterVertically) {
                    Text("pinned", Modifier.weight(1f).semantics { heading() }, color = p.text, style = t.titleMedium)
                    Text("edit", Modifier.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Choose the pinned tools", role = Role.Button, onClick = s.editPins).heightIn(min = 44.dp).padding(start = 24.dp, top = 12.dp), color = p.text, style = t.bodyMedium)
                }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", color = p.secondary, style = t.bodyMedium)
                else for (row in s.pins.chunked(across)) Row(Modifier.fillMaxWidth()) {
                    for (x in row) skin.Round(ActionSpec(x.kit, s.title(x), IconSpec(x.icon, x.kit), s.can(x)) { s.open(x) }, Modifier.weight(1f))
                    repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
                }
                for ((g, list) in s.groups) {
                    Column(Modifier.padding(top = 16.dp)) { InkLine(); Text(small(g), Modifier.padding(top = 9.dp, bottom = 8.dp).semantics { heading(); contentDescription = g }, color = p.text, style = t.titleMedium) }
                    for (row in list.chunked(across)) Row(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
                        for (x in row) ToolButton(s, x, Modifier.weight(1f)) { Tool(s, x) }
                        repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), color = p.secondary, style = t.bodySmall) }
            }
            Spacer(Modifier.height(28.dp))
        }
    }
}

/** A key with its name on two lines; the long press works on all of it. */
@Composable
private fun Tool(s: ToolsState, x: ToolEntry) = Column(Modifier.fillMaxWidth().padding(vertical = 4.dp), Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) {
    val p = Triage.palette; val t = MaterialTheme.typography.labelLarge
    if (x.kit == "volume") Knob(rememberVolume()) else DomeCap(domeOf(x.id), 56.dp) { Glyph(x.kit, 24.dp) }
    // words that say On or Off for the one tool that's a switch
    Text(s.title(x).let { n -> n.lastIndexOf(' ').let { if (it > 0) n.replaceRange(it, it + 1, "\n") else n } } + if (x.id == "awake") ", ${s.brief(x).lowercase()}" else "", color = p.text, style = t, textAlign = TextAlign.Center)
}

@Composable
internal fun UlmSpace(s: SpaceState) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Side, end = Side, bottom = 24.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(top = 4.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline)
                        s.line?.let { Text("Press in what you want to free up. $it", color = p.secondary, style = t.bodyMedium) }
                    }
                }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g ->
                    Column(Modifier.fillMaxWidth().drawBehind { drawRect(if (i == 0) p.text else p.stroke, size = Size(size.width, 1.dp.toPx())) }) { Box(Modifier.letOut(12.dp)) { SpaceGroupRow(s, g) } }
                }
                if (s.trash != null) item(key = "trash") { Column(Modifier.fillMaxWidth().padding(top = 20.dp).drawBehind { drawRect(p.text, size = Size(size.width, 1.dp.toPx())) }.letOut(12.dp)) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.drawBehind { drawRect(p.line, size = Size(size.width, 1.dp.toPx())) }.padding(horizontal = Side))
    }
}
