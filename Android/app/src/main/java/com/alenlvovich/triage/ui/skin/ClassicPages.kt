package com.alenlvovich.triage.ui.skin

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.BusiestApps
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.home.HomeMore
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.tools.RowPad
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage

// How the four big pages were arranged before each era had its own. A skin that arranges one itself can still borrow parts.

@Composable
fun ClassicHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current
    val large = LocalDensity.current.fontScale > 1.3f
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(s.greeting, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                Headline(s.sentence)
                HomeNotes(s)
            }
            // each with the button that deals with it; nothing here when all is well
            for (n in s.needs) skin.Need(n, Modifier)
        }
        if (s.shows("heart")) {
            PulseButton(s.heart, Modifier.fillMaxWidth().padding(top = 10.dp).height(if (large) 56.dp else 84.dp), PulsePlace.Page, s.openHeart)
            Row(Modifier.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).padding(horizontal = 16.dp, vertical = 4.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(s.heart.word, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                s.heart.number?.let { Text("$it bpm", style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
            }
        }
        // the four things people come for
        Row(Modifier.widthIn(max = 560.dp).fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 24.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (a in s.actions) skin.Round(a, Modifier.weight(1f))
        }
        Column(Modifier.padding(16.dp).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (s.levels.isNotEmpty()) TriageCard(padding = 0) { Column(Modifier.padding(vertical = 4.dp).redacted(s.vitals == null)) { for (l in s.levels) skin.Level(l, Modifier) } }
            HomeMore(s) { GroupLabel("More about this computer", Modifier.padding(top = 16.dp)) }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
fun ClassicHeart(s: HeartState) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth > 720.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            // open foldable or tablet: the monitor and what drives it side by side
            if (wide) Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) { Monitor(s) }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) { Driving(s) }
            } else { Monitor(s); Driving(s) }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun Monitor(s: HeartState) {
    val p = Triage.palette; val v = s.vitals
    val big = LocalDensity.current.fontScale > 1.3f
    TriageCard(padding = 0) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Text(s.heart.word, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text)
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(s.heart.number?.toString() ?: "---", style = LocalSkin.current.number(p, 64f), color = if (s.offline) p.heat else pulseColor(v.bpm), maxLines = 1)
                    Text("bpm", style = MaterialTheme.typography.bodyMedium, color = p.secondary, modifier = Modifier.padding(bottom = 12.dp))
                }
            }
            if (!s.offline) Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                v.health?.let { Text("Health $it of 100", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                v.uptime?.let { Text("On for ${Fmt.span(it)}", style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            }
        }
        com.alenlvovich.triage.feature.heart.EcgView(v.bpm, if (s.offline) p.secondary else pulseColor(v.bpm), Modifier.fillMaxWidth().height(if (big) 110.dp else 150.dp).padding(bottom = 12.dp), flat = s.offline, haptics = s.feel && !s.offline)
        Text(s.sentence, Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, bottom = 14.dp), style = MaterialTheme.typography.bodyLarge, color = if (s.offline) p.heat else p.text)
        s.fix?.let { MainButton(it.title, Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp), onClick = it.run) }
        HorizontalDivider()
        HeartSwitches(s, Modifier.padding(horizontal = 16.dp))
    }
}

/** A label and its switch; the whole row is the switch. */
@Composable
fun SwitchLine(title: String, on: Boolean, enabled: Boolean = true, change: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().toggleable(on, enabled = enabled, role = Role.Switch, onValueChange = change).heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(title, Modifier.weight(1f), color = Triage.palette.text, style = com.alenlvovich.triage.ui.skin.rowTitle())
        Switch(on, null, enabled = enabled)
    }
}

/** Keep Awake, and the pulse in your hand. */
@Composable
fun HeartSwitches(s: HeartState, modifier: Modifier = Modifier) {
    Column(modifier) {
        SwitchLine("Keep Awake", s.awake, !s.awakeBusy, s.setAwake)
        HorizontalDivider()
        SwitchLine("Feel each beat", s.feel, true, s.setFeel)
    }
}

@Composable
private fun Driving(s: HeartState) {
    val p = Triage.palette; val skin = LocalSkin.current
    TriageCard(padding = 0) {
        SectionLabel("What's driving it", Modifier.padding(start = 16.dp, top = 14.dp))
        for (l in s.levels) skin.Level(l, Modifier)
        s.battery?.let { Text(it, Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
    }
    if (s.busiest.isNotEmpty()) TriageCard { SectionLabel("Working hardest", Modifier.padding(bottom = 10.dp)); BusiestApps(s) }
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
}

@Composable
fun ClassicTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val columns = if (LocalDensity.current.fontScale > 1.3f) 1 else if (maxWidth > 640.dp) 3 else 2
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            PageTitle("Tools", Modifier.padding(top = 4.dp, bottom = 14.dp))
            SearchField(s.query, s.search, "Find a tool")
            val found = s.found
            if (found == null) {
                Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                    GroupLabel("Pinned", Modifier.weight(1f))
                    TextButton(s.editPins) { Text("Edit") }
                }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                else Row(Modifier.widthIn(max = 560.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    for (t in s.pins) skin.Round(ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t), square = true) { s.open(t) }, Modifier.weight(1f))
                    repeat(4 - s.pins.size) { Spacer(Modifier.weight(1f)) }
                }
                for ((g, list) in s.groups) {
                    GroupLabel(g, Modifier.padding(top = 28.dp, bottom = 10.dp))
                    TriageCard(padding = 6) {
                        for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth()) {
                            for (i in 0 until columns) row.getOrNull(i)?.let { t -> ToolButton(s, t, Modifier.weight(1f), RoundedCornerShape(12.dp)) { ToolCell(s, t) } } ?: Spacer(Modifier.weight(1f))
                        }
                    }
                }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            } else { Spacer(Modifier.height(18.dp)); FoundTools(s, found) }
            Spacer(Modifier.height(28.dp))
        }
    }
}

/** A tool's picture, name, and a few words, for the inside of a [ToolButton]. */
@Composable
fun ToolCell(s: ToolsState, t: ToolEntry) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 54.dp).padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(t.icon, null, Modifier.size(24.dp), tint = p.accent, name = t.kit)
        Column {
            Text(s.title(t), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.text)
            Text(s.brief(t), style = MaterialTheme.typography.bodySmall, color = if (s.on(t)) p.accent else p.secondary)
        }
    }
}

/** The search's answers, with a whole sentence each. */
@Composable
fun FoundTools(s: ToolsState, found: List<ToolEntry>) {
    val p = Triage.palette
    if (found.isEmpty()) { Text("No tool called that. Try what you want to do, like “sign” or “slow”.", style = MaterialTheme.typography.bodyLarge, color = p.secondary); return }
    TriageCard(padding = 0) {
        found.forEachIndexed { i, t ->
            if (i > 0) HorizontalDivider(Modifier.padding(horizontal = 16.dp))
            Row(Modifier.clickable(enabled = s.can(t), role = Role.Button) { s.open(t) }.alpha(if (s.can(t)) 1f else 0.4f).then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Icon(t.icon, null, Modifier.size(24.dp), tint = p.accent, name = t.kit)
                Column(Modifier.weight(1f)) {
                    Text(s.title(t), style = MaterialTheme.typography.bodyLarge, color = p.text)
                    Text(t.what, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                }
            }
        }
    }
}

@Composable
fun ClassicSpace(s: SpaceState) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(start = 4.dp, bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        SheetTitle(s.headline)
                        s.line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
                    }
                }
                items(s.groups, key = { it.id }) { g -> Column(Modifier.themedCard()) { SpaceGroupRow(s, g) } }
                if (s.trash != null) item(key = "trash") { Column(Modifier.themedCard()) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
    }
}
