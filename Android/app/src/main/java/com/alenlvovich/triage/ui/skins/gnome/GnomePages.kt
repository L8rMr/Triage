package com.alenlvovich.triage.ui.skins.gnome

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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.graphicsLayer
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
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Triage

private val Side = 16.dp

@Composable
private fun Hair() { val c = adwaita.hair; Box(Modifier.fillMaxWidth().height(1.dp).background(c)) }

@Composable
private fun Levels(levels: List<LevelSpec>, modifier: Modifier = Modifier) { val skin = LocalSkin.current; Column(modifier.fillMaxWidth().boxed(true, true)) { levels.forEachIndexed { i, l -> if (i > 0) Hair(); skin.Level(l, Modifier) } } }

@Composable
internal fun GnomeHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Column(Modifier.padding(horizontal = Side)) {
            Text(s.greeting, color = p.secondary, style = t.bodyLarge)
            Headline(s.sentence); HomeNotes(s)
            if (s.needs.isNotEmpty()) Column(Modifier.padding(top = 14.dp), Arrangement.spacedBy(12.dp)) { for (n in s.needs) skin.Need(n, Modifier) }
        }
        if (s.shows("heart")) {
            PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 10.dp).height(112.dp).graphicsLayer(), PulsePlace.Page, s.openHeart)
            Beating(s.heart, Modifier.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open Heart", role = Role.Button, onClick = s.openHeart).heightIn(min = 40.dp).padding(horizontal = Side))
        }
        Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(horizontal = Side).padding(top = 6.dp, bottom = 18.dp)) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
        Column(Modifier.padding(horizontal = Side)) {
            if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.redacted(s.vitals == null))
            Column(Modifier.padding(top = 22.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) { HomeMore(s) { GroupLabel("More about this computer") } }
        }
    }
}

@Composable
internal fun GnomeHeart(s: HeartState) {
    val p = Triage.palette; val t = MaterialTheme.typography; val v = s.vitals
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Headline(s.sentence)
        Column(Modifier.fillMaxWidth().boxed(true, true)) {
            Row(Modifier.padding(horizontal = 16.dp).padding(top = 12.dp), Arrangement.spacedBy(8.dp), Alignment.Bottom) {
                Text(s.heart.number?.let { "$it bpm" } ?: "–", color = p.text, style = t.headlineLarge); Text(s.heart.word, Modifier.padding(bottom = 4.dp), color = p.secondary, style = t.bodyLarge)
            }
            EcgView(v.bpm, if (s.offline) p.secondary else pulseColor(v.bpm), Modifier.fillMaxWidth().height(128.dp).graphicsLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
        }
        Text(listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" "), color = p.secondary, style = t.bodySmall)
        s.fix?.let { f -> MainButton(f.title, onClick = f.run) }
        GroupLabel("What's driving it", Modifier.padding(top = 10.dp)); Levels(s.levels)
        s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", color = p.secondary, style = t.bodySmall) }
        if (s.busiest.isNotEmpty()) { GroupLabel("Working hardest", Modifier.padding(top = 10.dp)); Column(Modifier.fillMaxWidth().boxed(true, true).padding(16.dp)) { BusiestApps(s) } }
        HeartSwitches(s, Modifier.padding(top = 10.dp).fillMaxWidth().boxed(true, true).padding(horizontal = 14.dp))
        Column(Modifier.fillMaxWidth().boxed(true, true)) { s.more.forEachIndexed { i, a -> if (i > 0) Hair(); Arrow(a.icon.name ?: a.id, a.title, "", a.run) } }
        Spacer(Modifier.height(28.dp))
    }
}

/** A row that opens a page: a plain icon, its name, a line, and the arrow. */
@Composable
private fun Arrow(icon: String, title: String, line: String, tap: (() -> Unit)?) {
    val p = Triage.palette; val t = MaterialTheme.typography
    Row(Modifier.fillMaxWidth().let { m -> tap?.let { m.clickable(role = Role.Button, onClick = it) } ?: m }.heightIn(min = 58.dp).padding(horizontal = 14.dp, vertical = 7.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Glyph(icon, 20.dp, p.text)
        Column(Modifier.weight(1f)) { Text(title, color = p.text, style = t.bodyLarge); if (line.isNotEmpty()) Text(line, color = p.secondary, style = t.bodySmall) }
        Glyph("chevron", 16.dp, p.secondary)
    }
}

@Composable
internal fun GnomeTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 700.dp && LocalDensity.current.fontScale < 1.3f
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = Side)) {
            SearchField(s.query, s.search, "Search tools", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(18.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) { GroupLabel("Pinned", Modifier.weight(1f)); Box(Modifier.offsetEnd()) { TextButton(s.editPins) { Text("Edit") } } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here", color = p.secondary, style = t.bodyLarge)
                else Row(Modifier.widthIn(max = 560.dp).fillMaxWidth()) { for (x in s.pins) skin.Round(ActionSpec(x.id, s.title(x), IconSpec(x.icon, x.kit), s.can(x)) { s.open(x) }, Modifier.weight(1f)); repeat(4 - s.pins.size) { Spacer(Modifier.weight(1f)) } }
                @Composable fun group(g: String, list: List<com.alenlvovich.triage.feature.tools.ToolEntry>) {
                    GroupLabel(g, Modifier.padding(top = 22.dp, bottom = 10.dp))
                    Column(Modifier.fillMaxWidth().boxed(true, true)) { list.forEachIndexed { i, x -> if (i > 0) Hair(); ToolButton(s, x, Modifier.fillMaxWidth()) { Arrow(x.kit, s.title(x), s.brief(x), null) } } }
                }
                if (wide) Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) { for (side in 0..1) Column(Modifier.weight(1f)) { s.groups.filterIndexed { i, _ -> i % 2 == side }.forEach { (g, l) -> group(g, l) } } }
                else for ((g, l) in s.groups) group(g, l)
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), color = p.secondary, style = t.bodySmall) }
            }
            Spacer(Modifier.height(28.dp))
        }
    }
}
private fun Modifier.offsetEnd() = graphicsLayer { translationX = 12.dp.toPx() }

@Composable
internal fun GnomeSpace(s: SpaceState) {
    val p = Triage.palette; val k = adwaita; val t = MaterialTheme.typography
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = Side, end = Side, bottom = 24.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline); s.line?.let { Text(it, color = p.secondary, style = t.bodyLarge) }
                        // the orange part grows as you tick
                        if (s.groups.isNotEmpty()) Row(Modifier.padding(top = 10.dp).fillMaxWidth().height(12.dp).clip(CircleShape).background(k.track).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }) { Box(Modifier.fillMaxHeight().fillMaxWidth((s.picked / s.total.coerceAtLeast(1.0)).toFloat().coerceIn(0f, 1f)).background(k.orange)) }
                    }
                }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column(Modifier.fillMaxWidth().boxed(i == 0, i == s.groups.lastIndex)) { if (i > 0) Hair(); SpaceGroupRow(s, g) } }
                if (s.trash != null) item(key = "trash") { Box(Modifier.padding(top = 12.dp)) { Column(Modifier.fillMaxWidth().boxed(true, true)) { SpaceTrashRow(s) } } }
            }
        }
        if (s.ready) Box(Modifier.fillMaxWidth().background(k.bar).drawBehind { drawRect(k.border, size = Size(size.width, 1.dp.toPx())) }.padding(horizontal = Side, vertical = 9.dp)) { SpaceFoot(s) }
    }
}
