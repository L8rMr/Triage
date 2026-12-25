package com.alenlvovich.triage.ui.skins.vitalos

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpaceLogic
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
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage

private val Side = 16.dp

/** Readings in one group, a hairline between them. */
@Composable
private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) {
    val skin = LocalSkin.current
    CompositionLocalProvider(LocalNotes provides levels.any { it.note != null }) { Column(modifier.fillMaxWidth().themedCard().padding(vertical = 2.dp)) {
        levels.forEachIndexed { i, l -> if (i > 0) Hairline(Modifier.padding(horizontal = 18.dp)); skin.Level(l, Modifier) }
    } }
}

/** The big number with its word, on a wide page. */
@Composable
private fun Bpm(h: HeartNow, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Row(modifier, verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(h.number?.toString() ?: "–", style = LocalSkin.current.number(p, 76f), color = p.text, maxLines = 1)
        Column(Modifier.padding(bottom = 10.dp)) {
            Text("bpm", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
            Text(h.word, style = MaterialTheme.typography.titleMedium, color = p.text)
        }
    }
}

@Composable
internal fun TriageHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current
    val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Row(Modifier.padding(horizontal = if (wide) 24.dp else Side).padding(top = 2.dp), verticalAlignment = Alignment.Bottom) {
                Column(Modifier.weight(1f)) {
                    Text(s.greeting, style = MaterialTheme.typography.bodyLarge, color = p.secondary)
                    Headline(s.sentence)
                    HomeNotes(s)
                }
                if (wide) Bpm(s.heart)
            }
            if (s.needs.isNotEmpty()) Column(Modifier.padding(horizontal = if (wide) 24.dp else Side).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { for (n in s.needs) skin.Need(n, Modifier) }
            if (s.shows("heart")) {
                PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 8.dp).height(if (wide) 138.dp else if (large) 72.dp else 104.dp), PulsePlace.Page, s.openHeart)
                if (!wide) Row(Modifier.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(horizontal = Side, vertical = 2.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(s.heart.word, style = MaterialTheme.typography.titleMedium, color = p.text)
                    s.heart.number?.let { Text("$it bpm", style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary) }
                }
            }
            Row(Modifier.widthIn(max = 640.dp).fillMaxWidth().padding(horizontal = if (wide) 12.dp else 4.dp).padding(top = 14.dp, bottom = 16.dp)) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
            Column(Modifier.padding(horizontal = if (wide) 24.dp else Side)) {
                if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.redacted(s.vitals == null))
                Column(Modifier.padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    HomeMore(s) {
                        Column {
                            GroupLabel("More about this computer")
                            s.glance?.let { Text("You used it for ${Fmt.span(it.todayTotal)} today.", style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
                        }
                    }
                }
                Spacer(Modifier.height(40.dp))
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TriageHeart(s: HeartState) {
    val p = Triage.palette; val v = s.vitals
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val large = LocalDensity.current.fontScale > 1.3f
        val wide = maxWidth >= 700.dp && !large
        val side = if (wide) 24.dp else Side
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Row(Modifier.padding(horizontal = side), verticalAlignment = Alignment.Bottom) {
                Headline(s.sentence, Modifier.weight(1f).padding(bottom = 6.dp))
                if (wide) Bpm(s.heart)
            }
            if (!wide) Bpm(s.heart, Modifier.padding(horizontal = side))
            // on monitor paper, edge to edge: one square is a fifth of a second
            Column(Modifier.padding(top = 10.dp)) {
                Hairline(page = true)
                EcgView(v.bpm, if (s.offline) p.secondary else pulseColor(v.bpm), Modifier.fillMaxWidth().height(if (wide) 160.dp else 132.dp), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
                Hairline(page = true)
            }
            Column(Modifier.padding(horizontal = side).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(22.dp)) {
                Text("One square is a fifth of a second.", style = MaterialTheme.typography.bodySmall, color = p.secondary)
                s.fix?.let { f -> MainButton(f.title, if (wide) Modifier.widthIn(max = 320.dp) else Modifier, onClick = f.run) }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(28.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    if (s.history.size > 4) Lately(s.history, Modifier.widthIn(max = if (wide) 360.dp else 1000.dp).fillMaxWidth())
                    v.health?.let { Column(Modifier.width(150.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { GroupLabel("Health $it of 100"); TriageMeter(com.alenlvovich.triage.ui.skin.MeterSpec(it / 100.0), Modifier) } }
                    v.uptime?.let { Column { GroupLabel("On for ${Fmt.span(it)}"); Text("Since it last started", style = MaterialTheme.typography.bodySmall, color = p.secondary) } }
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { GroupLabel("What's driving it"); Levels(s.levels); s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", style = MaterialTheme.typography.bodySmall, color = p.secondary) } }
                if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { GroupLabel("Working hardest"); Column(Modifier.fillMaxWidth().themedCard().padding(18.dp)) { BusiestApps(s) } }
                HeartSwitches(s, Modifier.fillMaxWidth().themedCard().padding(horizontal = 18.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}

/** The last minute or two as one line, with its low and its high. */
@Composable
private fun Lately(beats: List<Double>, modifier: Modifier) {
    val p = Triage.palette; val lo = beats.min(); val hi = beats.max(); val color = pulseColor(beats.last())
    Column(modifier.semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            GroupLabel("Lately", Modifier.weight(1f))
            Text("${Math.round(lo)} to ${Math.round(hi)} bpm", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        Canvas(Modifier.fillMaxWidth().height(44.dp)) {
            val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
            beats.forEachIndexed { i, b ->
                val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * (size.height - 6.dp.toPx())).toFloat()
                if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
            drawPath(path, color, style = Stroke(1.75.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

@Composable
internal fun TriageTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val columns = if (LocalDensity.current.fontScale > 1.2f) 1 else if (maxWidth > 760.dp) 3 else 2
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side)) {
            SearchField(s.query, s.search, "Find a tool", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(18.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    GroupLabel("Pinned", Modifier.weight(1f))
                    TextButton(s.editPins) { Text("Edit") }
                }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                else Row(Modifier.widthIn(max = 560.dp).fillMaxWidth()) {
                    for (t in s.pins) skin.Round(ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t)) { s.open(t) }, Modifier.weight(1f))
                    repeat(4 - s.pins.size) { Spacer(Modifier.weight(1f)) }
                }
                for ((g, list) in s.groups) {
                    GroupLabel(g, Modifier.padding(top = 24.dp, bottom = 8.dp))
                    Column(Modifier.fillMaxWidth().themedCard().padding(horizontal = 6.dp, vertical = 8.dp)) {
                        for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth()) {
                            for (i in 0 until columns) row.getOrNull(i)?.let { t -> ToolButton(s, t, Modifier.weight(1f), RoundedCornerShape(14.dp)) { Tile(s, t) } } ?: Spacer(Modifier.weight(1f))
                        }
                    }
                }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            }
            Spacer(Modifier.height(40.dp))
        }
    }
}

@Composable
private fun Tile(s: ToolsState, t: ToolEntry) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).padding(horizontal = 9.dp, vertical = 7.dp), horizontalArrangement = Arrangement.spacedBy(11.dp)) {
        Icon(t.icon, null, Modifier.padding(top = 5.dp).size(23.dp), tint = p.accent, name = t.kit)
        Column {
            Text(s.title(t), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Medium, color = p.text, maxLines = 2)
            if (s.brief(t).isNotEmpty()) Text(s.brief(t), style = MaterialTheme.typography.bodySmall, color = if (s.on(t)) p.accent else p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
internal fun TriageSpace(s: SpaceState) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Side, end = Side, bottom = 32.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(top = 8.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline)
                        s.line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
                        if (s.groups.isNotEmpty()) Strip(s, Modifier.padding(top = 10.dp))
                    }
                }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g ->
                    Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex)) { if (i > 0) Hairline(Modifier.padding(horizontal = 18.dp)); SpaceGroupRow(s, g) }
                }
                if (s.trash != null) item(key = "trash") { Column(Modifier.padding(top = 16.dp).themedCard()) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = Side).padding(top = 4.dp, bottom = 10.dp))
    }
}

/** One piece for each group, as wide as it is big. What's ticked is live; the rest is only an outline. */
@Composable
private fun Strip(s: SpaceState, modifier: Modifier) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().height(28.dp).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for (g in s.groups) {
            val w = (g.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.015f)
            val on = g.tick != SpaceLogic.Tick.None
            val m = Modifier.weight(w).height(28.dp).clip(RoundedCornerShape(6.dp))
            BoxWithConstraints((if (on) m.background(p.accent) else m.background(p.edge).padding(1.dp).clip(RoundedCornerShape(5.dp)).background(p.bg)), contentAlignment = Alignment.CenterStart) {
                if (maxWidth > 84.dp) Text(g.title, Modifier.padding(horizontal = 8.dp), style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Medium, color = if (on) p.onAccent else p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}
