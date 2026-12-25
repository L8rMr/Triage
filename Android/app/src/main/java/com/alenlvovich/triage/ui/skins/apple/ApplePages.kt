@file:OptIn(ExperimentalLayoutApi::class)

package com.alenlvovich.triage.ui.skins.apple

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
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
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.PageTitle
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage

@Composable private fun Group(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = Column(modifier.fillMaxWidth().clip(RoundedCornerShape(26.dp)).background(Triage.palette.card), content = content)
@Composable private fun Head(t: String) = GroupLabel(t, Modifier.padding(top = 22.dp, bottom = 9.dp))
@Composable private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) = Group(modifier) { levels.forEachIndexed { i, l -> if (i > 0) Sep(Modifier.padding(horizontal = 16.dp)); AppleLevel(l, Modifier) } }
@Composable private fun Arrow() = Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(14.dp), tint = glass.mark)

/** Four tiles side by side, two by two with large text. */
@Composable
private fun Tiles(list: List<ActionSpec>, tall: Boolean, modifier: Modifier = Modifier) {
    val n = if (LocalDensity.current.fontScale > 1.3f) 2 else 4
    Column(modifier.widthIn(max = 640.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) { for (row in list.chunked(n)) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (a in row) AppleTile(a, Modifier.weight(1f), tall); repeat(n - row.size) { Spacer(Modifier.weight(1f)) } } }
}

@Composable
internal fun AppleHome(s: HomeState) = Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
    val p = Triage.palette
    Column(Modifier.padding(horizontal = 16.dp).padding(top = 2.dp)) {
        Text(s.greeting, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        Headline(s.sentence, Modifier.padding(top = 1.dp)); HomeNotes(s)
        for (n in s.needs) AppleNeed(n, Modifier.padding(top = 12.dp))
    }
    if (s.shows("heart")) {
        PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 10.dp).height(if (LocalDensity.current.fontScale > 1.3f) 64.dp else 84.dp).graphicsLayer(), PulsePlace.Page, s.openHeart)
        Row(Modifier.clickable(remember { MutableInteractionSource() }, null, role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 14.dp), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            Text(s.heart.word, style = MaterialTheme.typography.titleMedium, color = p.text)
            s.heart.number?.let { Text("$it bpm", style = MaterialTheme.typography.bodyLarge.copy(fontFeatureSettings = "tnum"), color = p.secondary) }
        }
    }
    Column(Modifier.padding(horizontal = 16.dp)) {
        Tiles(s.actions, false, Modifier.padding(bottom = 16.dp))
        if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.redacted(s.vitals == null))
        Spacer(Modifier.height(20.dp))
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { HomeMore(s) { GroupLabel("More about this computer") } }
        Spacer(Modifier.height(44.dp))
    }
}

@Composable
internal fun AppleHeart(s: HeartState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val p = Triage.palette; val ink = if (s.offline) glass.mark else pulseColor(s.vitals.bpm); val tall = if (maxWidth > 700.dp) 160.dp else 132.dp
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Headline(s.sentence, Modifier.padding(horizontal = 16.dp))
        Row(Modifier.padding(horizontal = 16.dp).padding(top = 10.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(s.heart.number?.toString() ?: "–", style = LocalSkin.current.number(p, 56f), color = p.text, maxLines = 1)
            Column(Modifier.padding(bottom = 7.dp).weight(1f)) { Text("bpm", style = MaterialTheme.typography.bodyMedium, color = p.secondary); Text(s.heart.word, style = MaterialTheme.typography.titleMedium, color = p.text) }
            if (!s.offline) Column(Modifier.padding(bottom = 7.dp), horizontalAlignment = Alignment.End) {
                s.vitals.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
                s.vitals.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
            }
        }
        EcgView(s.vitals.bpm, ink, Modifier.fillMaxWidth().padding(vertical = 10.dp).height(tall).graphicsLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
        Column(Modifier.padding(horizontal = 16.dp)) {
            s.fix?.let { f -> AppleButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.fillMaxWidth().padding(bottom = 12.dp)) { Text(f.title) } }
            if (s.history.size > 4) Lately(s.history)
            Head("What's driving it"); Levels(s.levels)
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(horizontal = 16.dp, vertical = 6.dp), style = MaterialTheme.typography.labelMedium, color = p.secondary) }
            if (s.busiest.isNotEmpty()) { Head("Working hardest"); Group { Column(Modifier.padding(16.dp)) { BusiestApps(s) } } }
            Group(Modifier.padding(top = 22.dp)) { HeartSwitches(s, Modifier.padding(horizontal = 16.dp)) }
            if (s.more.isNotEmpty()) Group(Modifier.padding(top = 16.dp)) { s.more.forEachIndexed { i, a ->
                if (i > 0) Sep(Modifier.padding(horizontal = 16.dp))
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = a.run).heightIn(min = 52.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) { Text(a.title, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text); Arrow() }
            } }
            Spacer(Modifier.height(44.dp))
        }
    }
}

@Composable
private fun Lately(beats: List<Double>) {
    val p = Triage.palette; val lo = beats.min(); val hi = beats.max(); val ink = glass.meter
    Group(Modifier.semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }) { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row { Text("Lately", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = p.text); Text("${Math.round(lo)} to ${Math.round(hi)} bpm", style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
        Canvas(Modifier.fillMaxWidth().height(44.dp)) {
            val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
            beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * (size.height - 6.dp.toPx())).toFloat(); if (i == 0) path.moveTo(x, y) else path.lineTo(x, y) }
            drawPath(path, ink, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    } }
}

@Composable
internal fun AppleTools(s: ToolsState) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val p = Triage.palette; val wide = maxWidth >= 760.dp && LocalDensity.current.fontScale < 1.3f
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
        PageTitle("Tools", Modifier.padding(bottom = 8.dp)); SearchField(s.query, s.search, "Search tools")
        val found = s.found
        if (found != null) { Spacer(Modifier.height(18.dp)); if (found.isEmpty()) Group { AppleEmpty("No tool called that", "Try what you want to do, like “sign” or “slow”.", Modifier) } else Rows(s, found, true) }
        else {
            Row(Modifier.fillMaxWidth().padding(top = 8.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) { GroupLabel("Pinned", Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit") } }
            if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(horizontal = 16.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            else Tiles(s.pins.map { t -> ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t)) { s.open(t) } }, true)
            if (wide) for (pair in s.groups.chunked(2)) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) { for ((g, l) in pair) Column(Modifier.weight(1f)) { Head(g); Rows(s, l, false) } }
            else for ((g, l) in s.groups) { Head(g); Rows(s, l, false) }
            s.note?.let { Text(it, Modifier.padding(horizontal = 16.dp, vertical = 12.dp), style = MaterialTheme.typography.labelMedium, color = p.secondary) }
        }
        Spacer(Modifier.height(44.dp))
    }
}

@Composable
private fun Rows(s: ToolsState, list: List<ToolEntry>, whole: Boolean) { val p = Triage.palette
    Group { list.forEachIndexed { i, t ->
        if (i > 0) Sep(Modifier.padding(start = 54.dp, end = 16.dp))
        ToolButton(s, t) { Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(13.dp)) {
            Icon(t.icon, null, Modifier.size(25.dp), tint = p.text, name = t.kit)
            Column(Modifier.weight(1f)) { Text(s.title(t), style = MaterialTheme.typography.bodyLarge, color = p.text); (if (whole) t.what else s.brief(t)).takeIf { it.isNotEmpty() }?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (s.on(t)) p.accent else p.secondary) } }
            Arrow()
        } }
    } } }

@Composable
internal fun AppleSpace(s: SpaceState) = Column(Modifier.fillMaxSize()) {
    val p = Triage.palette; val g = glass
    SpacePull(s, Modifier.weight(1f)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 44.dp)) {
            item(key = "sum") { Column(Modifier.padding(bottom = 18.dp)) {
                Headline(s.headline); s.line?.let { Text(it, Modifier.padding(top = 4.dp), style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
                if (s.groups.isNotEmpty()) Row(Modifier.fillMaxWidth().padding(top = 14.dp).height(16.dp).clip(RoundedCornerShape(6.dp)).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (x in s.groups) Box(Modifier.weight((x.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.02f)).fillMaxHeight().background(if (x.tick != SpaceLogic.Tick.None) Fill else g.track))
                }
            } }
            itemsIndexed(s.groups, key = { _, x -> x.id }) { i, x -> Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex)) { if (i > 0) Sep(Modifier.padding(start = 54.dp, end = 16.dp)); SpaceGroupRow(s, x) } }
            if (s.trash != null) item(key = "trash") { Group(Modifier.padding(top = 16.dp)) { SpaceTrashRow(s) } }
        }
    }
    SpaceFoot(s, Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 10.dp))
}
