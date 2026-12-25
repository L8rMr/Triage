package com.alenlvovich.triage.ui.skins.win11

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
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
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.FoundTools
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
import kotlinx.coroutines.launch

private val Side = 16.dp

/** Readings in one card, a hairline between them. */
@Composable
private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth().w11Card()) {
    levels.forEachIndexed { i, l -> if (i > 0) W11Rule(Modifier.padding(start = 16.dp)); W11Level(l, Modifier) }
}

/** Four small cards across, all as tall as the tallest; two across when the words are large. */
@Composable
private fun Four(list: List<ActionSpec>, modifier: Modifier = Modifier) {
    val across = if (LocalDensity.current.fontScale > 1.45f) 2 else 4
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (row in list.chunked(across)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (a in row) W11Round(a, Modifier.weight(1f).fillMaxHeight())
            repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

@Composable
internal fun W11Home(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 720.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = if (wide) 24.dp else Side).padding(top = 4.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.fillMaxWidth().w11Card()) {
                Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(s.greeting, style = t.bodySmall, color = p.secondary)
                    Headline(s.sentence)
                    HomeNotes(s)
                }
                if (s.shows("heart")) {
                    PulseButton(s.heart, Modifier.fillMaxWidth().height(if (wide) 132.dp else if (large) 72.dp else 92.dp), PulsePlace.Page, s.openHeart)
                    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).heightIn(min = 50.dp).padding(horizontal = 16.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                        Text(s.heart.word, style = t.titleMedium, color = p.text)
                        Text(s.heart.number?.let { "$it bpm" } ?: "", Modifier.weight(1f), style = t.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary)
                        Text("Heart", style = t.bodyMedium, color = W11Ink.of("phoneLink", p)); Forward(tint = W11Ink.of("phoneLink", p))
                    }
                }
            }
            for (n in s.needs) skin.Need(n, Modifier)
            if (wide) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.weight(1f).redacted(s.vitals == null))
                Four(s.actions, Modifier.weight(1f))
            } else { Four(s.actions); if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.redacted(s.vitals == null)) }
            HomeMore(s) { GroupLabel("More about this computer", Modifier.padding(top = 6.dp)) }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun W11Heart(s: HeartState) {
    val p = Triage.palette; val v = s.vitals; val t = MaterialTheme.typography
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 840.dp && LocalDensity.current.fontScale <= 1.3f
        val monitor = @Composable {
            Column(Modifier.fillMaxWidth().w11Card()) {
                Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 10.dp)) {
                    Headline(s.sentence)
                    Row(Modifier.padding(top = 6.dp), Arrangement.spacedBy(8.dp), Alignment.Bottom) {
                        Text(s.heart.number?.toString() ?: "–", style = LocalSkin.current.number(p, 56f), color = p.text, maxLines = 1)
                        Column(Modifier.padding(bottom = 7.dp)) { Text("bpm", style = t.bodyMedium, color = p.secondary); Text(s.heart.word, style = t.titleMedium, color = p.text) }
                    }
                }
                EcgView(v.bpm, if (s.offline) p.secondary else pulseColor(v.bpm), Modifier.fillMaxWidth().height(if (wide) 160.dp else 140.dp), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
                Text(listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }, "One square is a fifth of a second.").joinToString(" "), Modifier.padding(horizontal = 16.dp, vertical = 12.dp), style = t.bodySmall, color = p.secondary)
                s.fix?.let { f -> MainButton(f.title, Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp), onClick = f.run) }
            }
            if (s.history.size > 4) Lately(s.history)
            Column(Modifier.fillMaxWidth().w11Card()) { HeartSwitches(s, Modifier.padding(horizontal = 16.dp)) }
        }
        val driving = @Composable {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                GroupLabel("What's driving it"); Levels(s.levels)
                s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", style = t.bodySmall, color = p.secondary) }
            }
            if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { GroupLabel("Working hardest"); Column(Modifier.fillMaxWidth().w11Card().padding(16.dp)) { BusiestApps(s) } }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
        }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = if (wide) 24.dp else Side).padding(top = 4.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (wide) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Column(Modifier.weight(1.2f), verticalArrangement = Arrangement.spacedBy(16.dp)) { monitor() }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) { driving() }
            } else { monitor(); driving() }
        }
    }
}

/** The last minute or two as a trend line, with its low and its high. */
@Composable
private fun Lately(beats: List<Double>) {
    val p = Triage.palette; val lo = beats.min(); val hi = beats.max(); val color = pulseColor(beats.last())
    Column(Modifier.fillMaxWidth().w11Card().padding(16.dp).semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text("Lately", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = p.text)
            Text("${Math.round(lo)} to ${Math.round(hi)} bpm", style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        Canvas(Modifier.fillMaxWidth().height(44.dp)) {
            val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
            beats.forEachIndexed { i, b ->
                val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * (size.height - 6.dp.toPx())).toFloat()
                if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
            drawPath(path, color, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

/** Search and four pills stay up; the pinned tools and the groups scroll under them. */
@Composable
internal fun W11Tools(s: ToolsState) {
    val p = Triage.palette; val t = MaterialTheme.typography
    val scope = rememberCoroutineScope()
    val scroll = rememberScrollState(); val pills = rememberLazyListState()
    val tops = remember { mutableStateMapOf<String, Int>() }
    val near = with(LocalDensity.current) { 48.dp.roundToPx() }
    val here by remember(s.groups) { derivedStateOf { s.groups.lastOrNull { (g, _) -> (tops[g] ?: Int.MAX_VALUE) <= scroll.value + near }?.first ?: s.groups.firstOrNull()?.first } }
    LaunchedEffect(here) { val i = s.groups.indexOfFirst { it.first == here }; if (i >= 0) pills.animateScrollToItem(i) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val columns = if (maxWidth >= 760.dp) 2 else 1
        val stays = LocalDensity.current.fontScale <= 1.3f && maxHeight >= 520.dp
        val top = @Composable {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Tools", Modifier.padding(horizontal = Side).semantics { heading() }, style = t.headlineLarge, color = p.text)
                SearchField(s.query, s.search, "Search tools", Modifier.padding(horizontal = Side).widthIn(max = 560.dp))
                if (s.found == null && stays) LazyRow(state = pills, contentPadding = PaddingValues(horizontal = Side), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    itemsIndexed(s.groups, key = { _, g -> g.first }) { _, g -> W11Chip(g.first, null, g.first == here, Modifier) { scope.launch { scroll.animateScrollTo(((tops[g.first] ?: 0) - 4).coerceAtLeast(0)) } } }
                }
            }
        }
        Column(Modifier.fillMaxSize()) {
            if (stays) top()
            Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(scroll).padding(bottom = 32.dp)) {
                if (!stays) { top(); Spacer(Modifier.height(8.dp)) }
                val found = s.found
                if (found != null) Box(Modifier.padding(horizontal = Side).padding(top = 12.dp)) { FoundTools(s, found) }
                else {
                    Row(Modifier.fillMaxWidth().padding(start = Side, end = 6.dp), verticalAlignment = Alignment.CenterVertically) { GroupLabel("Pinned", Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit", style = t.bodyMedium) } }
                    if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(horizontal = Side), style = t.bodyMedium, color = p.secondary)
                    else Four(s.pins.map { x -> ActionSpec(x.id, s.title(x), IconSpec(x.icon, x.kit), s.can(x)) { s.open(x) } }, Modifier.padding(horizontal = Side).widthIn(max = 640.dp))
                    for ((g, list) in s.groups) {
                        GroupLabel(g, Modifier.onGloballyPositioned { tops[g] = it.positionInParent().y.toInt() }.padding(start = Side, end = Side, top = 16.dp, bottom = 8.dp))
                        Column(Modifier.padding(horizontal = Side).fillMaxWidth().w11Card()) {
                            list.chunked(columns).forEachIndexed { i, row ->
                                if (i > 0) W11Rule(Modifier.padding(start = 54.dp))
                                Row(Modifier.fillMaxWidth()) { for (x in row) ToolButton(s, x, Modifier.weight(1f)) { Line(s, x) }; repeat(columns - row.size) { Spacer(Modifier.weight(1f)) } }
                            }
                        }
                    }
                    s.note?.let { Text(it, Modifier.padding(horizontal = Side).padding(top = 14.dp), style = t.bodySmall, color = p.secondary) }
                }
            }
        }
    }
}

@Composable
private fun Line(s: ToolsState, x: ToolEntry) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(start = 16.dp, end = 14.dp, top = 7.dp, bottom = 7.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Icon(x.icon, null, Modifier.size(24.dp), tint = p.accent, name = x.kit)
        Column(Modifier.weight(1f)) {
            Text(s.title(x), style = MaterialTheme.typography.bodyLarge, color = p.text)
            if (s.brief(x).isNotEmpty()) Text(s.brief(x), style = MaterialTheme.typography.bodySmall, color = if (s.on(x)) p.accent else p.secondary)
        }
        Forward()
    }
}

@Composable
internal fun W11Space(s: SpaceState) {
    val p = Triage.palette; val skin = LocalSkin.current
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Side, end = Side, bottom = 24.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(top = 4.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline)
                        s.line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
                        if (s.groups.isNotEmpty()) StorageBar(s, Modifier.padding(top = 10.dp))
                    }
                }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column(skin.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex)) { if (i > 0) W11Rule(Modifier.padding(start = 16.dp)); SpaceGroupRow(s, g) } }
                if (s.trash != null) item(key = "trash") { Column(Modifier.padding(top = 16.dp).w11Card()) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = Side).padding(top = 6.dp, bottom = 10.dp))
    }
}

/** 8 high with 1 dp gaps, a piece for each group: what's ticked wears the accent. */
@Composable
private fun StorageBar(s: SpaceState, modifier: Modifier) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }, Arrangement.spacedBy(1.dp)) {
        for (g in s.groups) Box(Modifier.weight((g.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.015f)).fillMaxHeight().background(if (g.tick != SpaceLogic.Tick.None) p.accent else p.edge))
    }
}
