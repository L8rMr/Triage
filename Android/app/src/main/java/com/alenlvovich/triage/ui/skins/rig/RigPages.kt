package com.alenlvovich.triage.ui.skins.rig

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroup
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.BusiestApps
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
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.MeterSpec
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.TriCheckbox
import com.alenlvovich.triage.ui.skin.asPicture
import com.alenlvovich.triage.ui.skin.capHeight
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.reading
import com.alenlvovich.triage.ui.skin.rememberHeart
import com.alenlvovich.triage.ui.theme.LocalPalette
import com.alenlvovich.triage.ui.theme.Triage

@Composable
private fun digitStyle(cap: Int): androidx.compose.ui.text.TextStyle {
    val size = with(LocalDensity.current) { (cap / 0.67f).dp.toSp() }
    return LocalSkin.current.number(Triage.palette, 10f).copy(fontSize = size, lineHeight = size, letterSpacing = size * -0.012f)
}

/** Digits [cap] tall, and only that tall: they're read from across the room, so they don't grow with the phone's text. */
@Composable
private fun Digits(text: String, cap: Int, modifier: Modifier = Modifier) {
    // a glyph this large is drawn from its outline: once is enough
    Text(text, modifier.capHeight(cap.dp).let { if (cap > 60) it.asPicture() else it }, style = digitStyle(cap), color = Triage.palette.text, maxLines = 1, softWrap = false)
}

/** "268 GB free": the number large, the rest beside its foot. */
@Composable
private fun Reading(value: String, cap: Int, modifier: Modifier = Modifier, bold: Boolean = false, end: Boolean = false) {
    val p = Triage.palette; val (n, rest) = reading(value)
    if (n.isEmpty()) { Text(value, modifier, style = MaterialTheme.typography.titleMedium, color = p.text, textAlign = if (end) TextAlign.End else TextAlign.Start, maxLines = 1); return }
    val word = rest.removePrefix("%").trimStart(',', ' ').let { if (rest.startsWith("%")) it else rest }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(5.dp, if (end) Alignment.End else Alignment.Start)) {
        Digits(if (rest.startsWith("%")) "$n%" else n, cap, Modifier.alignByBaseline())
        if (word.isNotEmpty()) Text(word, Modifier.alignByBaseline(), style = MaterialTheme.typography.bodyMedium, fontWeight = if (bold) FontWeight.Bold else FontWeight.Medium, color = if (bold) p.text else p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** One plate of a deck. */
@Composable
private fun Plate(modifier: Modifier = Modifier, open: (() -> Unit)? = null, label: String? = null, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.background(Triage.palette.card).let { if (open == null) it else it.clickable(role = Role.Button, onClickLabel = label, onClick = open) }, content = content)

private fun iconOf(l: LevelSpec) = when (l.id) { "storage", "disk" -> "storage"; "battery" -> "battery"; "memory" -> "memory"; "sensors" -> "sensors"; "processor" -> "processor"; else -> "info" }

/** A reading in a row: picture, name, twenty blocks, number. Past its mark the whole plate flips. */
@Composable
internal fun RigLevel(l: LevelSpec, modifier: Modifier) = Flip(l.stress >= 0.75) {
    val p = Triage.palette
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    BoxWithConstraints(modifier.fillMaxWidth().background(p.card).then(press).semantics(mergeDescendants = true) {}) {
        val large = LocalDensity.current.fontScale > 1.15f; val wide = maxWidth > 620.dp && !large; val long = reading(l.value).second.length > 16
        val icon = @Composable { Icon(Icons.Outlined.Delete, null, Modifier.size(20.dp), tint = p.text, name = iconOf(l)) }
        val name = @Composable { m: Modifier -> Text(l.title, m, style = MaterialTheme.typography.bodyLarge, color = p.text, maxLines = 1) }
        if (wide) Row(Modifier.heightIn(min = 56.dp).padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            icon(); name(Modifier.width(92.dp)); Reading(l.value, 26, Modifier.width(220.dp), l.stress >= 0.6); RigMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier.width(238.dp))
            Text(l.note ?: "", Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        else if (large || (long && l.note == null)) Column(Modifier.padding(horizontal = 14.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { icon(); name(Modifier.weight(1f)); Reading(l.value, 20, bold = l.stress >= 0.6) }
            RigMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier)
            l.note?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
        else Column(Modifier.heightIn(min = 46.dp).padding(horizontal = 14.dp, vertical = 5.dp), verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically)) {
            Row(Modifier.heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                val grown = maxOf(1f, LocalDensity.current.fontScale)      // "Processor" is the longest
                icon(); name(Modifier.width(78.dp * grown)); RigMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier.width(80.dp / grown)); Reading(l.value, 20, Modifier.weight(1f), l.stress >= 0.6, end = true)
            }
            l.note?.let { Text(it, Modifier.padding(start = 34.dp, bottom = 4.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
        }
    }
}

@Composable
private fun Levels(l: List<LevelSpec>, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth().clip(R7), verticalArrangement = Arrangement.spacedBy(2.dp)) { for (x in l) RigLevel(x, Modifier) }

/** A gauge: name, number, and on a wide page its blocks and who's behind it. */
@Composable
private fun Gauge(l: LevelSpec, modifier: Modifier, wide: Boolean) = Flip(l.stress >= 0.75) {
    val p = Triage.palette
    Plate(modifier.semantics(mergeDescendants = true) {}, l.open, "Open ${l.title}") {
        Column(Modifier.padding(horizontal = if (wide) 16.dp else 14.dp, vertical = if (wide) 12.dp else 9.dp), verticalArrangement = Arrangement.spacedBy(if (wide) 10.dp else 9.dp)) {
            if (wide) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { Icon(Icons.Outlined.Delete, null, Modifier.size(20.dp), tint = p.text, name = iconOf(l)); Text(l.title, style = MaterialTheme.typography.bodyLarge, color = p.text) }
            else LocalDensity.current.let { d -> CompositionLocalProvider(LocalDensity provides Density(d.density, minOf(d.fontScale, 1.3f))) { Text(l.title, style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1, softWrap = false) } }     // three side by side
            Reading(l.value, if (wide) 35 else 28, bold = l.stress >= 0.6)
            if (wide) { RigMeter(MeterSpec(l.fraction, l.stress, l.mark), Modifier); Text(l.note ?: "", style = MaterialTheme.typography.bodyMedium, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
    }
}

/** The deck you read from across the room: how fast the heart goes, and the heart itself. */
@Composable
private fun Giant(h: HeartNow, side: String?, foot: String?, wide: Boolean, large: Boolean, open: (() -> Unit)?, pulse: Boolean) = Flip((h.number ?: 0) >= 140) {
    val p = Triage.palette
    val top = @Composable {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Heart", Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, color = p.text)
            side?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary, maxLines = 1) }
        }
    }
    val number = @Composable { cap: Int ->
        Row(Modifier.semantics(mergeDescendants = true) { contentDescription = h.said }, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Digits(h.number?.toString() ?: "–", cap, Modifier.alignByBaseline())
            Text("bpm", Modifier.alignByBaseline(), style = MaterialTheme.typography.titleSmall, color = p.secondary)
        }
    }
    if (wide) Row(Modifier.fillMaxWidth().clip(R7).height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        Plate(Modifier.fillMaxHeight(), open, "Open Heart") { Column(Modifier.widthIn(min = 270.dp).width(IntrinsicSize.Max).padding(horizontal = 16.dp, vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) { top(); number(138); Text(listOfNotNull(h.word, foot).joinToString(". "), style = MaterialTheme.typography.bodyLarge, color = p.text) } }
        Plate(Modifier.weight(1f).fillMaxHeight(), open, "Open Heart") { PulseButton(h, Modifier.fillMaxWidth().weight(1f).ownLayer().padding(horizontal = if (pulse) 16.dp else 0.dp, vertical = 14.dp), if (pulse) PulsePlace.Page else PulsePlace.Monitor, open) }
    }
    else Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Plate(Modifier.fillMaxWidth(), open, "Open Heart") {
            Column(Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 9.dp, bottom = 17.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
                top()
                // "72 bpm, Calm" fits on one line; "150 bpm, Working hard" doesn't, so then the words go under it. A digit is never cut
                BoxWithConstraints(Modifier.fillMaxWidth()) {
                    val ruler = androidx.compose.ui.text.rememberTextMeasurer(); val d = LocalDensity.current; val room = constraints.maxWidth
                    val full = if (large) 110 else 134; val word = MaterialTheme.typography.headlineLarge
                    val bpm = ruler.measure("bpm", MaterialTheme.typography.titleSmall, maxLines = 1).size.width + with(d) { 12.dp.roundToPx() }
                    val digits = ruler.measure(h.number?.toString() ?: "–", digitStyle(full), maxLines = 1, softWrap = false).size.width
                    if (digits + bpm + with(d) { 12.dp.roundToPx() } + ruler.measure(h.word, word, maxLines = 1).size.width <= room)
                        Row(verticalAlignment = Alignment.Bottom) { Box(Modifier.weight(1f)) { number(full) }; Text(h.word, style = word, color = p.text) }
                    else Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        number(if (digits + bpm <= room) full else (full.toFloat() * (room - bpm) / digits).toInt().coerceAtLeast(24)); Text(h.word, style = word, color = p.text)
                    }
                }
            }
        }
        if (pulse) Plate(Modifier.fillMaxWidth(), open, "Open Heart") { PulseButton(h, Modifier.fillMaxWidth().height(80.dp).ownLayer().padding(horizontal = 14.dp, vertical = 8.dp), PulsePlace.Page, open) }
    }
}

@Composable
internal fun RigHome(s: HomeState) {
    val p = Triage.palette; val skin = LocalSkin.current; val v = s.vitals
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val large = LocalDensity.current.fontScale > 1.3f
        val wide = maxWidth >= 700.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(Modifier.padding(start = 4.dp, top = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f)) { Headline(s.sentence); HomeNotes(s) }
                if (wide) for (a in s.actions) OutlinedButton(a.run, enabled = a.enabled) { Icon(a.icon.vector, null, Modifier.size(20.dp), name = a.icon.name); Spacer(Modifier.width(9.dp)); Text(a.title) }
            }
            for (n in s.needs) skin.Need(n, Modifier)
            if (s.shows("heart")) Column(Modifier.fillMaxWidth().clip(R7), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                val high = s.glance?.takeIf { it.heartPeak > 0 }?.let { "${it.heartPeak.toInt()} highest in 24 hours" }
                if (wide) Giant(s.heart, null, v?.health?.let { "Health $it of 100" }, true, false, s.openHeart, true)
                else {
                    Giant(s.heart, high, null, false, large, s.openHeart, false)
                    Gauges(s, Modifier.redacted(v == null))
                    Flip((s.heart.number ?: 0) >= 140) { Plate(Modifier.fillMaxWidth(), s.openHeart, "Open Heart") { PulseButton(s.heart, Modifier.fillMaxWidth().height(80.dp).ownLayer().padding(horizontal = 14.dp, vertical = 8.dp), PulsePlace.Page, s.openHeart) } }
                }
            }
            if (!wide) Row(Modifier.fillMaxWidth()) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
            if (s.levels.isNotEmpty()) {
                if (wide) Row(Modifier.fillMaxWidth().clip(R7).height(IntrinsicSize.Min).redacted(v == null), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (l in listOfNotNull(processor(s)) + s.levels) Gauge(l, Modifier.weight(1f).fillMaxHeight(), true)
                } else Levels(s.levels, Modifier.padding(top = 2.dp).redacted(v == null))
            }
            // only the heart's own line wears the light here
            CompositionLocalProvider(LocalPalette provides p.copy(accent = p.good)) { HomeMore(s) { GroupLabel("More about this computer", Modifier.padding(top = 12.dp)) } }
            Spacer(Modifier.height(24.dp))
        }
    }
}

private fun processor(s: HomeState): LevelSpec? = s.vitals?.let { v ->
    LevelSpec("processor", "Processor", "${Math.round(v.cpu)}% busy", v.cpu / 100, 0.0, null, v.top?.filter { it.system != true }?.maxByOrNull { it.cpu }?.let { "${it.name}, ${Fmt.pct(it.cpu)}" }) { s.openApps("cpu") }
}

/** Under the giant: up to three things that fit a square, and only what this computer really reports. */
@Composable
private fun Gauges(s: HomeState, modifier: Modifier) {
    val v = s.vitals ?: return
    val heat = v.factors?.firstOrNull { it.id == "thermal" && it.reading.firstOrNull()?.isDigit() == true }
    val all = listOfNotNull(
        LevelSpec("processor", "Processor", "${Math.round(v.cpu)}%", v.cpu / 100, 0.0, null) { s.openApps("cpu") },
        heat?.let { LevelSpec("sensors", "Heat", it.reading, it.stress, if (it.stress >= 0.75) it.stress else 0.0, null) { s.openTool("sensors") } },
        v.health?.let { LevelSpec("health", "Health", "$it of 100", it / 100.0, 0.0, null) { s.openTool("history") } },
        v.uptime?.let { u -> LevelSpec("uptime", "On for", if (u >= 86_400) "${(u / 86_400).toInt()} days".let { d -> if (d.startsWith("1 ")) "1 day" else d } else if (u >= 3600) "${(u / 3600).toInt()} hours" else "${(u / 60).toInt()} min", 0.0, 0.0, null) { s.openTool("startup") } },
    ).take(3)
    Row(modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(2.dp)) { for (g in all) Gauge(g, Modifier.weight(if (g.id == "health") 1.15f else 1f).fillMaxHeight(), false) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun RigHeart(s: HeartState) {
    val p = Triage.palette; val v = s.vitals
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val large = LocalDensity.current.fontScale > 1.3f
        val wide = maxWidth >= 700.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(Modifier.padding(start = 4.dp, top = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Headline(s.sentence, Modifier.weight(1f))
                if (wide) for (a in s.more) OutlinedButton(a.run) { Icon(a.icon.vector, null, Modifier.size(20.dp), name = a.icon.name); Spacer(Modifier.width(9.dp)); Text(a.title) }
            }
            s.fix?.let { f -> MainButton(f.title, if (wide) Modifier.widthIn(max = 320.dp) else Modifier, onClick = f.run) }
            val facts = listOfNotNull(v.health?.let { "Health $it of 100" }, v.uptime?.let { "On for ${Fmt.span(it)}" })
            Column(Modifier.fillMaxWidth().clip(R7), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Giant(s.heart, if (wide) null else facts.firstOrNull(), if (wide) facts.firstOrNull() else null, wide, large, null, false)
                if (!wide) Flip((s.heart.number ?: 0) >= 140) { Plate(Modifier.fillMaxWidth()) { PulseButton(s.heart, Modifier.fillMaxWidth().height(170.dp).ownLayer().padding(vertical = 10.dp), PulsePlace.Monitor, null) } }
                if (s.history.size > 4) Lately(s.history)
            }
            Text(listOfNotNull("One square is a fifth of a second.", facts.getOrNull(1)?.let { "$it." }).joinToString(" "), Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary)
            GroupLabel("What the heart is made of", Modifier.padding(top = 8.dp))
            Levels(s.levels)
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            if (s.busiest.isNotEmpty()) { GroupLabel("Working hardest", Modifier.padding(top = 8.dp)); Column(Modifier.fillMaxWidth().themedCard().padding(horizontal = 14.dp, vertical = 14.dp)) { BusiestApps(s) } }
            HeartSwitches(s, Modifier.padding(top = 4.dp).fillMaxWidth().themedCard().padding(horizontal = 14.dp))
            if (!wide) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
            Spacer(Modifier.height(24.dp))
        }
    }
    // the hand's own beats, when they're wanted
    if (s.feel && !s.offline) com.alenlvovich.triage.feature.heart.EcgView(v.bpm, Color.Transparent, Modifier.size(1.dp), haptics = true)
}

/** The last minute or two: the lowest, the highest, and the line between. */
@Composable
private fun Lately(beats: List<Double>) {
    val p = Triage.palette; val lo = beats.min(); val hi = beats.max(); val light = p.good
    Plate(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = "Lately, ${lo.toInt()} to ${hi.toInt()} beats per minute" }) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Text("Lately", style = MaterialTheme.typography.bodyLarge, color = p.text)
            Canvas(Modifier.weight(1f).height(36.dp)) {
                val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
                beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * (size.height - 6.dp.toPx())).toFloat(); if (i == 0) path.moveTo(x, y) else path.lineTo(x, y) }
                drawPath(path, light, style = Stroke(3.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            Text("${Math.round(lo)} to ${Math.round(hi)}", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
        }
    }
}

@Composable
internal fun RigTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current; val open = LocalOpenHeart.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val scale = LocalDensity.current.fontScale
        val columns = if (scale > 1.2f) 1 else if (maxWidth > 1000.dp) 4 else if (maxWidth > 700.dp) 3 else 2
        val wide = maxWidth >= 600.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
            SearchField(s.query, s.search, "Find a tool", if (wide) Modifier.widthIn(max = 520.dp) else Modifier)
            if (!wide && open != null) RigStrip(rememberHeart(), Modifier.padding(top = 12.dp), open)
            val found = s.found
            if (found != null) { Spacer(Modifier.height(14.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    GroupLabel("Pinned", Modifier.weight(1f))
                    TextButton(s.editPins, Modifier.offset(x = 8.dp)) { Text("Edit") }
                }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                else Row(Modifier.widthIn(max = 620.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (t in s.pins) skin.Round(ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t), square = true) { s.open(t) }, Modifier.weight(1f))
                    repeat(4 - s.pins.size) { Spacer(Modifier.weight(1f)) }
                }
                for ((g, list) in s.groups) {
                    GroupLabel(g, Modifier.padding(top = 14.dp, bottom = 6.dp))
                    Column(Modifier.fillMaxWidth().clip(R7), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            // a last one alone takes the whole line, so a deck never has a hole
                            for (t in row) ToolButton(s, t, Modifier.weight(1f).fillMaxHeight().background(p.card)) { Tile(s, t) }
                        }
                    }
                }
                s.note?.let { Text(it, Modifier.padding(horizontal = 4.dp, vertical = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun Tile(s: ToolsState, t: ToolEntry) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 58.dp).padding(start = 12.dp, end = 6.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(t.icon, null, Modifier.size(24.dp), tint = p.text, name = t.kit)
        Column {
            Text(s.title(t), style = MaterialTheme.typography.bodyLarge.copy(lineHeight = MaterialTheme.typography.bodySmall.lineHeight), color = p.text, maxLines = 2)
            if (s.brief(t).isNotEmpty()) Text(s.brief(t), style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Medium, color = if (s.on(t)) p.text else p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
internal fun RigSpace(s: SpaceState) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(bottom = 8.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Headline(s.headline, Modifier.padding(start = 4.dp))
                        if (s.groups.isNotEmpty()) Column(Modifier.fillMaxWidth().themedCard().padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Text("Ticked", style = MaterialTheme.typography.titleMedium, color = p.text)
                            Reading(Fmt.bytes(s.picked), 100)
                            s.line?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
                        }
                    }
                }
                val most = s.groups.maxOfOrNull { it.size } ?: 1.0
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Group(s, g, most, LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex && s.trash == null)) }
                s.trash?.let { t -> item(key = "trash") { Row(LocalSkin.current.surface(Modifier.fillMaxWidth(), s.groups.isEmpty(), true).heightIn(min = 76.dp).padding(start = 14.dp, end = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Icon(Icons.Outlined.Delete, null, Modifier.size(24.dp), tint = p.text)
                    Column(Modifier.weight(1f)) {
                        Text("${Fmt.bytes(t)} in the ${s.words.trash}", style = MaterialTheme.typography.bodyLarge, color = p.text)
                        Text("Emptying it is for good. There's no Undo.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                    }
                    if (s.canEdit) OutlinedButton(s.emptyTrash) { Text("Empty…") }
                } } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = 16.dp).padding(top = 8.dp, bottom = 10.dp))
    }
}

/** One group: its box, what it is, a bar as long as it is big (solid when it's ticked), and its size. */
@Composable
private fun Group(s: SpaceState, g: SpaceGroup, most: Double, modifier: Modifier) {
    val p = Triage.palette; val on = g.state != ToggleableState.Off
    Column(modifier.background(if (on) Rig.raise else Rig.plate)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 86.dp).clickable(onClickLabel = if (g.open) "Hide its files" else "See its files") { s.unfold(g) }.padding(start = 2.dp, end = 12.dp, top = 10.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            TriCheckbox(g.state, { s.tick(g) }, Modifier.semantics { contentDescription = g.title })
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(g.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
                Text(g.detail, style = MaterialTheme.typography.bodyMedium, color = p.secondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Canvas(Modifier.padding(top = 6.dp).fillMaxWidth(((g.size / most).toFloat()).coerceIn(0.03f, 1f)).height(8.dp)) {
                    val w = 1.5.dp.toPx()
                    if (on) drawRect(Rig.ink) else drawRect(Rig.edge, androidx.compose.ui.geometry.Offset(w / 2, w / 2), Size(size.width - w, size.height - w), style = Stroke(w))
                }
            }
            Spacer(Modifier.width(8.dp))
            Reading(Fmt.bytes(g.size), 24)
            Icon(if (g.open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, Modifier.padding(start = 4.dp).size(18.dp), tint = p.text, name = if (g.open) "up" else "down")
        }
        AnimatedVisibility(g.open) {
            Column {
                for (part in g.target.parts) {
                    Box(Modifier.fillMaxWidth().height(2.dp).background(Rig.seam))
                    Row(Modifier.fillMaxWidth().toggleable(part.path in s.picks, role = Role.Checkbox) { s.tickPart(part.path) }.heightIn(min = 48.dp).padding(start = 14.dp, end = 14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                        TriCheckbox(ToggleableState(part.path in s.picks), null)
                        Text(part.name, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(Fmt.bytes(part.size), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                    }
                }
                if (g.target.count > g.target.parts.size) Text("And ${g.target.count - g.target.parts.size} smaller items", Modifier.padding(horizontal = 14.dp, vertical = 10.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            }
        }
    }
}
