package com.alenlvovich.triage.ui.skins.daybook

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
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
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PageTitle
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.theme.Triage

private val Side = 20.dp

@Composable
internal fun BookHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 720.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Column(Modifier.padding(horizontal = Side).padding(top = 2.dp)) {
                Text(s.greeting, style = t.labelLarge, color = p.secondary)
                Headline(s.sentence)
                HomeNotes(s)
            }
            if (s.needs.isNotEmpty()) Column(Modifier.padding(horizontal = Side).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) { Taped("Needs you"); for (n in s.needs) skin.Need(n, Modifier) }
            if (s.shows("heart")) {
                PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 8.dp).height(if (wide) 124.dp else if (large) 72.dp else 92.dp).ownLayer(), PulsePlace.Page, s.openHeart)
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(horizontal = Side, vertical = 6.dp), Arrangement.spacedBy(8.dp)) {
                    Text(s.heart.word, Modifier.alignByBaseline(), style = t.titleLarge, color = p.text)
                    s.heart.number?.let { Text("$it bpm", Modifier.alignByBaseline(), style = t.labelLarge, color = p.secondary) }
                }
            }
            Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(horizontal = 14.dp).padding(top = 10.dp)) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
            if (s.levels.isNotEmpty()) Column(Modifier.padding(horizontal = Side).padding(top = 18.dp)) {
                Taped("At a glance", Modifier.padding(bottom = 2.dp))
                Column(Modifier.redacted(s.vitals == null)) { for (l in s.levels) skin.Level(l, Modifier) }
            }
            Column(Modifier.padding(horizontal = Side).padding(top = 20.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { HomeMore(s) { Taped("Last 24 hours") } }
            Pressed(Modifier.padding(top = 26.dp, bottom = 4.dp))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun BookHeart(s: HeartState) {
    val p = Triage.palette; val v = s.vitals; val skin = LocalSkin.current; val t = MaterialTheme.typography
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Column(Modifier.padding(horizontal = Side)) {
            Headline(s.sentence)
            Row(Modifier.padding(top = 4.dp), Arrangement.spacedBy(10.dp), Alignment.Bottom) {
                Text(s.heart.number?.toString() ?: "–", style = skin.number(p, 80f), color = p.text, maxLines = 1)
                Column(Modifier.padding(bottom = 14.dp)) { Text("bpm", style = t.bodyLarge, color = p.secondary); Text(s.heart.word, style = t.titleLarge, color = p.text) }
            }
        }
        EcgView(v.bpm, if (s.offline) p.secondary else pulseColor(v.bpm), Modifier.fillMaxWidth().height(140.dp).ownLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
        Column(Modifier.padding(horizontal = Side).padding(top = 8.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Text(listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" "), style = t.bodyMedium, color = p.secondary)
            s.fix?.let { f -> MainButton(f.title, Modifier.widthIn(max = 420.dp), onClick = f.run) }
            Column {
                Taped("What's driving it", Modifier.padding(bottom = 2.dp)); for (l in s.levels) skin.Level(l, Modifier)
                s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(top = 8.dp), style = t.bodySmall, color = p.secondary) }
            }
            if (s.history.size > 4) Lately(s.history)
            if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { Taped("Working hardest"); BusiestApps(s) }
            Column { HeartSwitches(s); Rule() }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
        }
    }
}

/** The last minute or two, as one pen line. */
@Composable
private fun Lately(beats: List<Double>) {
    val p = Triage.palette; val lo = beats.min(); val hi = beats.max(); val color = pulseColor(beats.last())
    Column(Modifier.semantics(mergeDescendants = true) { contentDescription = "Just now, ${lo.toInt()} to ${hi.toInt()} beats per minute" }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { Taped("Just now"); Spacer(Modifier.weight(1f)); Text("${Math.round(lo)} to ${Math.round(hi)} bpm", style = MaterialTheme.typography.labelLarge, color = p.secondary) }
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
internal fun BookTools(s: ToolsState) {
    val p = Triage.palette; val t = MaterialTheme.typography
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val columns = if (LocalDensity.current.fontScale > 1.2f) 1 else if (maxWidth >= 720.dp) 3 else 2
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side).padding(bottom = 32.dp)) {
            PageTitle("Tools")
            SearchField(s.query, s.search, "Find a tool", Modifier.padding(top = 4.dp).widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(10.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) { Taped("Pinned"); Spacer(Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit") } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = t.bodyMedium, color = p.secondary) else Lines(s, s.pins, columns)
                for ((g, list) in s.groups) { Taped(g, Modifier.padding(top = 18.dp, bottom = 2.dp)); Lines(s, list, columns) }
                s.note?.let { Text(it, Modifier.padding(top = 16.dp), style = t.bodySmall, color = p.secondary) }
            }
        }
    }
}
@Composable
private fun Lines(s: ToolsState, list: List<ToolEntry>, columns: Int) {
    val p = Triage.palette
    for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(14.dp)) {
        for (x in row) Column(Modifier.weight(1f).fillMaxHeight()) {
            ToolButton(s, x, Modifier.weight(1f).fillMaxWidth()) {
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(vertical = 6.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                    Icon(x.icon, null, Modifier.size(24.dp), tint = p.text, name = x.kit)
                    Column(Modifier.weight(1f)) {
                        Text(s.title(x), style = MaterialTheme.typography.bodyMedium, color = p.text)
                        if (x.id == "awake") Text(s.brief(x), style = MaterialTheme.typography.bodySmall, color = if (s.on(x)) p.accent else p.secondary)
                    }
                }
            }
            Rule()
        }
        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
    }
}

/** Tick what can go. The longer the tape, the more room you get. */
@Composable
internal fun BookSpace(s: SpaceState) {
    val p = Triage.palette; val rolls = listOf("tapeSpace" to Washi.Dots, "tapeApps" to Washi.Grid, "tapeFiles" to Washi.Stripe, "tapeHome" to Washi.Plain, "tapeTools" to Washi.Grid, "tapeHeart" to Washi.Stripe)
    val most = s.groups.maxOfOrNull { it.size }?.coerceAtLeast(1.0) ?: 1.0
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Side, end = Side, bottom = 24.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(top = 2.dp, bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline)
                        s.line?.let { Text("$it The longer the tape, the more room you get.", style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
                    }
                }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g ->
                    Column(Modifier.fillMaxWidth()) {
                        Column(Modifier.letOut()) { SpaceGroupRow(s, g) }
                        val (color, pattern) = rolls[i % rolls.size]
                        Box(Modifier.padding(start = 42.dp, bottom = 11.dp).fillMaxWidth((g.size / most).toFloat().coerceIn(0.06f, 1f)).height(12.dp).tape(color, pattern, if (i % 2 == 0) -0.2f else 0.2f))
                        Rule()
                    }
                }
                if (s.trash != null) item(key = "trash") { Column(Modifier.padding(top = 10.dp)) { Column(Modifier.letOut()) { SpaceTrashRow(s) }; Rule() } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = Side).padding(top = 6.dp, bottom = 16.dp))
    }
}
