package com.alenlvovich.triage.ui.skins.slumber

import androidx.compose.animation.AnimatedVisibility
import com.alenlvovich.triage.ui.theme.ground
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroup
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.heart.BusiestApps
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.home.HomeMore
import com.alenlvovich.triage.feature.home.HomeNotes
import com.alenlvovich.triage.feature.home.HomeState
import com.alenlvovich.triage.feature.home.HomeText
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.redacted
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.pulseColor
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.TriCheckbox
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.skin.rowTitle
import com.alenlvovich.triage.ui.theme.Triage

@Composable
private fun Label(text: String, modifier: Modifier = Modifier) = LocalSkin.current.Label(text, modifier)

/** "bpm, Calm", with the word strong. */
@Composable
private fun BpmWord(h: HeartNow, modifier: Modifier = Modifier) {
    val c = coat; val t = MaterialTheme.typography
    FlowWords(modifier) { if (h.number != null) Text("bpm, ", color = c.ink, style = t.bodyLarge, maxLines = 1); Text(h.word, color = c.ink, style = t.bodyLarge, fontWeight = FontWeight.ExtraBold, maxLines = 1) }
}
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FlowWords(modifier: Modifier, content: @Composable () -> Unit) = FlowRow(modifier) { content() }

/** The big mirror: the number and its word on the glass, and the line. [wide]: side by side. */
@Composable
private fun Glass(h: HeartNow, wide: Boolean, tall: Dp, number: Float, line: Dp, modifier: Modifier, pulse: @Composable (Modifier) -> Unit) {
    val c = coat; val p = Triage.palette; val digits = LocalSkin.current.number(p, number)
    Mirror(modifier.fillMaxWidth(), bulbs = if (wide) 7 else 5, level = level(h)) {
        if (wide) Row(Modifier.fillMaxWidth().heightIn(min = tall), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.padding(start = 24.dp, end = 18.dp).widthIn(min = 116.dp).clearAndSetSemantics {}) { h.number?.let { Text("$it", color = c.rasp, style = digits, maxLines = 1) }; BpmWord(h, Modifier.padding(start = 3.dp)) }
            pulse(Modifier.weight(1f).height(line).padding(end = 14.dp))
        }
        else Column(Modifier.fillMaxWidth().heightIn(min = tall), Arrangement.SpaceBetween) {
            Row(Modifier.padding(start = 18.dp, end = 14.dp, top = 11.dp).clearAndSetSemantics {}, Arrangement.spacedBy(9.dp)) {
                h.number?.let { Text("$it", Modifier.alignByBaseline(), color = c.rasp, style = digits, maxLines = 1) }
                BpmWord(h, Modifier.alignByBaseline())
            }
            pulse(Modifier.fillMaxWidth().height(line).padding(horizontal = 6.dp))
        }
    }
}

// MARK: Home

/** On a phone, a compact: the lid with its mirror, a silver hinge, and the base with four pans and three tubes. The rest of the page goes on below it. */
@Composable
internal fun SlumberHome(s: HomeState) {
    if (LocalWide.current) Vanity(s) else Compact(s)
}

@Composable
private fun Compact(s: HomeState) {
    val c = coat; val t = MaterialTheme.typography; val skin = LocalSkin.current; val far = rememberScrollState(); val clips = rememberExtra(CLIPS); val glitter = rememberExtra(GLITTER)
    Column(Modifier.fillMaxSize().verticalScroll(far).padding(horizontal = 10.dp).padding(top = 2.dp, bottom = 10.dp)) {
        Box {
            Column(Modifier.fillMaxWidth().sunk(34.dp, 34.dp, 14.dp, 14.dp).ground().padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 22.dp)) {
                Column(Modifier.padding(horizontal = 6.dp)) { Text(s.greeting, color = c.dim, style = t.bodyLarge); Headline(s.sentence, Modifier.padding(top = 2.dp)); HomeNotes(s) }
                for (n in s.needs) skin.Need(n, Modifier.padding(top = 11.dp))
                if (s.shows("heart")) Glass(s.heart, false, 172.dp, 52f, 112.dp, Modifier.padding(top = 24.dp)) { PulseButton(s.heart, it.ownLayer(), PulsePlace.Page, s.openHeart) }
            }
            if (glitter && !c.dark) Glint(9.dp, Modifier.align(Alignment.TopEnd).offset((-20).dp, 6.dp))
        }
        Box(Modifier.fillMaxWidth().height(16.dp).zIndex(1f)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 50.dp), Arrangement.SpaceBetween) { repeat(2) { Box(Modifier.size(78.dp, 16.dp).hinge(c)) } }
            if (glitter) Glint(9.dp, Modifier.align(Alignment.CenterStart).offset(7.dp, 7.dp))
            // taller than the hinge it holds: it hangs over both halves
            if (clips) Butterfly(56.dp, 14f, Modifier.align(Alignment.CenterEnd).offset(x = 6.dp, y = (-3).dp).wrapContentHeight(unbounded = true))
        }
        Column(Modifier.fillMaxWidth().sunk(14.dp, 14.dp, 30.dp, 30.dp).ground().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 13.dp)) {
            Row(Modifier.fillMaxWidth().padding(bottom = 8.dp)) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) }
            Column(Modifier.padding(horizontal = 2.dp).redacted(s.vitals == null)) { for (l in s.levels) skin.Level(l, Modifier) }
        }
        More(s)
    }
}

@Composable
private fun More(s: HomeState) {
    val c = coat
    if (s.glance == null) { Column(Modifier.padding(top = 12.dp)) { HomeMore(s) {} }; return }
    Column(Modifier.padding(top = 14.dp).fillMaxWidth().palette(c).padding(10.dp), Arrangement.spacedBy(10.dp)) { HomeMore(s) { Label("More about this computer", Modifier.padding(start = 8.dp, top = 4.dp)) } }
}

/** A tablet has the desktop's page: the sentence, the mirror from side to side, the tubes next to each other, and the tray of cards. */
@Composable
private fun Vanity(s: HomeState) {
    val c = coat; val t = MaterialTheme.typography; val skin = LocalSkin.current; val large = LocalDensity.current.fontScale > 1.3f
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val roomy = maxWidth >= 720.dp && !large
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, top = 14.dp, bottom = 22.dp)) {
            val words = @Composable { m: Modifier -> Column(m) { Text(s.greeting, color = c.dim, style = t.bodyLarge); Headline(s.sentence); HomeNotes(s) } }
            val rounds = @Composable { m: Modifier -> Row(m) { for (a in s.actions) skin.Round(a, Modifier.weight(1f)) } }
            if (roomy) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(20.dp)) { words(Modifier.weight(1f)); rounds(Modifier.width(384.dp)) } else words(Modifier)
            for (n in s.needs) SlumberNeed(n, Modifier.padding(top = 12.dp), across = roomy)
            if (s.shows("heart")) Glass(s.heart, true, if (roomy) 194.dp else 150.dp, if (roomy) 84f else 64f, if (roomy) 182.dp else 140.dp, Modifier.padding(top = 26.dp)) { PulseButton(s.heart, it.ownLayer(), PulsePlace.Page, s.openHeart) }
            if (!roomy) rounds(Modifier.padding(top = 18.dp).widthIn(max = 520.dp).fillMaxWidth())
            Column(Modifier.padding(top = 14.dp).redacted(s.vitals == null)) {
                if (roomy) Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) { for (l in s.levels) skin.Level(l, Modifier.weight(1f)) } else for (l in s.levels) skin.Level(l, Modifier)
            }
            More(s)
        }
    }
}

// MARK: Heart

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun SlumberHeart(s: HeartState) {
    val p = Triage.palette; val c = coat; val v = s.vitals; val t = MaterialTheme.typography
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 640.dp; val side = if (wide) 24.dp else 16.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = side, end = side, top = 14.dp, bottom = 24.dp)) {
            Headline(s.sentence)
            listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" ").takeIf { it.isNotEmpty() }?.let { Text(it, Modifier.padding(top = 2.dp), color = c.dim, style = t.bodyMedium) }
            Glass(s.heart, wide, if (wide) 216.dp else 212.dp, if (wide) 112f else 72f, if (wide) 202.dp else 132.dp, Modifier.padding(top = 26.dp)) {
                EcgView(v.bpm, if (s.offline) c.dim else pulseColor(v.bpm), it.ownLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
            }
            s.fix?.let { f -> MainButton(f.title, Modifier.padding(top = 16.dp).widthIn(max = 420.dp), onClick = f.run) }
            Label("What's driving it", Modifier.padding(start = 2.dp, top = 18.dp, bottom = 7.dp))
            Column(Modifier.fillMaxWidth().card(c).padding(horizontal = 14.dp, vertical = 6.dp)) {
                s.levels.forEachIndexed { i, l -> if (i > 0) LocalSkin.current.Divider(Modifier); SlumberLevel(l, Modifier, across = maxWide(wide), arrow = true) }
                s.battery?.let { Text("Battery: ${it.replaceFirstChar { x -> x.lowercase() }}", Modifier.padding(bottom = 7.dp), color = c.dim, style = t.bodySmall) }
            }
            if (s.history.size > 4) Lately(s.history)
            if (s.busiest.isNotEmpty()) { Label("Working hardest", Modifier.padding(start = 2.dp, top = 18.dp, bottom = 7.dp)); Column(Modifier.fillMaxWidth().card(c).padding(14.dp)) { BusiestApps(s) } }
            Column(Modifier.padding(top = 16.dp).fillMaxWidth().card(c).padding(horizontal = 14.dp)) { HeartSwitches(s) }
            FlowRow(Modifier.padding(top = 14.dp), Arrangement.spacedBy(10.dp), Arrangement.spacedBy(6.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
        }
    }
}
@Composable
private fun maxWide(wide: Boolean) = wide && LocalDensity.current.fontScale <= 1.3f

/** The last minute or two, on a small piece of the mirror's glass. */
@Composable
private fun Lately(beats: List<Double>) {
    val c = coat; val lo = beats.min(); val hi = beats.max(); val ink = pulseColor(beats.last())
    Column(Modifier.padding(top = 18.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
        Row(Modifier.padding(horizontal = 2.dp), verticalAlignment = Alignment.CenterVertically) { Label("Just now", Modifier.weight(1f)); Text("${Math.round(lo)} to ${Math.round(hi)} bpm", color = c.dim, style = MaterialTheme.typography.bodyMedium) }
        Mirror(Modifier.fillMaxWidth().height(72.dp), 18.dp, 4.dp) {
            Box(Modifier.fillMaxSize().padding(horizontal = 10.dp, vertical = 12.dp).drawWithCache {
                val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
                beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * size.height).toFloat(); if (i == 0) path.moveTo(x, y) else path.lineTo(x, y) }
                onDrawBehind { drawPath(path, ink, style = Stroke(2.4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)) }
            })
        }
    }
}

// MARK: Tools

private fun Coat.panOf(group: String) = when (group) { "Make room" -> pan("makeRoom"); "Speed up" -> pan("speedUp"); "Files and PDFs" -> pan("filesAndPDFs"); "This computer" -> pan("thisComputer"); else -> pan("pinned") }

@Composable
internal fun SlumberTools(s: ToolsState) {
    val c = coat; val t = MaterialTheme.typography; val scale = LocalDensity.current.fontScale
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 640.dp; val across = if (wide) (if (scale > 1.3f) 2 else if (maxWidth >= 860.dp) 4 else 3) else if (scale > 1.5f) 2 else if (scale > 1.15f) 3 else 4; val side = if (wide) 24.dp else 16.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(start = side, end = side, top = 4.dp, bottom = 20.dp)) {
            SearchField(s.query, s.search, "Find a tool", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(12.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(start = 2.dp), verticalAlignment = Alignment.CenterVertically) { Label("Pinned", Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit") } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", Modifier.padding(start = 2.dp), color = c.dim, style = t.bodyMedium) else Shelf(s, s.pins, across, wide)
                for ((g, list) in s.groups) { Label(g, Modifier.padding(start = 2.dp, top = 12.dp, bottom = 8.dp)); Shelf(s, list, across, wide) }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), color = c.dim, style = t.bodyMedium) }
            }
        }
    }
}

/** Pans in fours; on a tablet each lies on a card of its own with its name beside it. A pinned tool keeps its own group's color. */
@Composable
private fun Shelf(s: ToolsState, list: List<ToolEntry>, across: Int, wide: Boolean) {
    val c = coat; val t = MaterialTheme.typography
    Column(verticalArrangement = Arrangement.spacedBy(if (wide) 9.dp else 6.dp)) {
        for (row in list.chunked(across)) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(if (wide) 9.dp else 2.dp)) {
            for (x in row) ToolButton(s, x, Modifier.weight(1f), RoundedCornerShape(18.dp)) {
                val state = @Composable { if (x.id == "awake") Text(s.brief(x), color = if (s.on(x)) c.rasp else c.dim, style = t.labelSmall) }
                if (wide) Row(Modifier.fillMaxWidth().card(c, 18.dp).heightIn(min = 58.dp).padding(horizontal = 12.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Pan(IconSpec(x.icon, x.kit), c.panOf(x.group), 36.dp); Column(Modifier.weight(1f)) { Text(s.title(x), color = c.ink, style = t.titleSmall); state() }
                }
                else Column(Modifier.fillMaxWidth().padding(top = 1.dp, bottom = 3.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                    Pan(IconSpec(x.icon, x.kit), c.panOf(x.group), 50.dp); Text(s.title(x), Modifier.heightIn(min = 30.dp), color = c.ink, style = t.labelSmall, textAlign = TextAlign.Center); state()
                }
            }
            repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
}

// MARK: Free Up Space

/** How full the drive is, in gloss, then what can go. */
@Composable
internal fun SlumberSpace(s: SpaceState) {
    val c = coat; val t = MaterialTheme.typography; val link by Core.repo.link.collectAsState(); val v by link.vitals.collectAsState()
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val side = if (maxWidth >= 640.dp) 24.dp else 16.dp
        Column(Modifier.fillMaxSize()) {
            SpacePull(s, Modifier.weight(1f)) {
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = side, end = side, top = 4.dp, bottom = 20.dp)) {
                    item(key = "sum") {
                        Column(Modifier.padding(bottom = 14.dp), Arrangement.spacedBy(3.dp)) {
                            LocalSkin.current.Title(s.headline, com.alenlvovich.triage.ui.skin.TitleKind.Sheet, Modifier)
                            s.line?.let { Text(it, color = c.dim, style = t.bodyMedium) }
                            v?.takeIf { it.diskTotal > 0 }?.let { x ->
                                Tube((1 - x.diskFreeFraction).toFloat(), c.gloss("storage"), Modifier.padding(top = 9.dp), HomeText.DISK_MARK.toFloat())
                                Row(Modifier.fillMaxWidth().padding(top = 4.dp), Arrangement.spacedBy(12.dp)) { Text("${Fmt.bytes(x.diskTotal - x.diskFree)} used", Modifier.weight(1f), color = c.dim, style = t.bodyMedium); Text("${Fmt.bytes(x.diskFree)} free of ${Fmt.bytes(x.diskTotal)}", color = c.dim, style = t.bodyMedium, textAlign = TextAlign.End) }
                            }
                        }
                    }
                    itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex && s.trash == null).padding(start = 8.dp, end = 12.dp)) { if (i > 0) LocalSkin.current.Divider(Modifier.padding(start = 4.dp)); Pile(s, g) } }
                    if (s.trash != null) item(key = "trash") { Column(LocalSkin.current.surface(Modifier.fillMaxWidth(), s.groups.isEmpty(), true).padding(start = 8.dp, end = 12.dp)) { if (s.groups.isNotEmpty()) LocalSkin.current.Divider(Modifier.padding(start = 4.dp)); Bin(s) } }
                }
            }
            SpaceFoot(s, Modifier.padding(start = side, end = side, top = 8.dp, bottom = 16.dp))
        }
    }
}

private fun pileIcon(id: String, title: String): String { val w = "$id $title".lowercase(); return when { "backup" in w -> "phone"; "download" in w || "dl" in w -> "download"; "npm" in w || "package" in w || "installer" in w -> "installer"; "log" in w -> "document"; else -> "storage" } }

/** One suggestion with its box, its pan (bright when it's ticked), and its size; unfolded, the files behind it. */
@Composable
private fun Pile(s: SpaceState, g: SpaceGroup) {
    val c = coat; val t = MaterialTheme.typography; val touch = remember { MutableInteractionSource() }
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().heightIn(min = 62.dp).clickable(touch, null, onClickLabel = if (g.open) "Hide its files" else "See its files") { s.unfold(g) }.padding(end = 2.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            // a finger gets 48 here, and the row keeps only what the box needs
            Box(Modifier.width(34.dp), contentAlignment = Alignment.Center) { TriCheckbox(g.state, { s.tick(g) }, Modifier.wrapContentWidth(unbounded = true).semantics { contentDescription = g.title }) }
            if (LocalDensity.current.fontScale <= 1.5f) Pan(kitIcon(pileIcon(g.id, g.title)), if (g.state == ToggleableState.Off) c.pan("pinned") else c.pan("makeRoom"), 34.dp, Modifier.padding(start = 6.dp))
            Column(Modifier.weight(1f).padding(start = 11.dp, end = 8.dp)) { Text(g.title, color = c.ink, style = rowTitle()); Text(g.detail, color = c.dim, style = t.bodySmall) }
            Text(Fmt.bytes(g.size), color = c.ink, style = t.titleMedium)
            Icon(kitIcon(if (g.open) "up" else "down").vector, null, Modifier.padding(start = 8.dp).size(16.dp), tint = c.softInk, name = if (g.open) "up" else "down")
        }
        AnimatedVisibility(g.open) {
            Column(Modifier.padding(bottom = 10.dp).fillMaxWidth().card(c, 18.dp).padding(horizontal = 12.dp, vertical = 4.dp)) {
                for (part in g.target.parts) Row(Modifier.fillMaxWidth().toggleable(part.path in s.picks, role = Role.Checkbox) { s.tickPart(part.path) }.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    TriCheckbox(ToggleableState(part.path in s.picks), null)
                    Text(part.name, Modifier.weight(1f).padding(vertical = 6.dp), color = c.ink, style = t.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis); Text(Fmt.bytes(part.size), color = c.dim, style = t.bodyMedium)
                }
                if (g.target.count > g.target.parts.size) Text("And ${g.target.count - g.target.parts.size} smaller items", Modifier.padding(vertical = 10.dp), color = c.dim, style = t.bodySmall)
            }
        }
    }
}

/** What's in the Trash already. Never ticked for you: it can't be undone. */
@Composable
private fun Bin(s: SpaceState) {
    val c = coat; val t = MaterialTheme.typography; val size = s.trash ?: return
    Row(Modifier.fillMaxWidth().heightIn(min = 62.dp).padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Pan(kitIcon("trash"), c.pan("pinned"), 38.dp, Modifier.padding(start = 4.dp))
        Column(Modifier.weight(1f).padding(start = 11.dp, end = 6.dp)) { Text("In the ${s.words.trash}: ${Fmt.bytes(size)}", color = c.ink, style = rowTitle()); Text("Emptying it can't be undone.", color = c.dim, style = t.bodySmall) }
        if (s.canEdit) TextButton(onClick = s.emptyTrash, danger = true) { Text("Empty…") }
    }
}

// MARK: The case's color (Settings › Appearance)

@Composable
internal fun CaseColors() {
    val c = coat; val t = MaterialTheme.typography; val now = Cases.now; val across = if (LocalDensity.current.fontScale > 1.3f) 2 else 4
    Column(Modifier.padding(top = 10.dp, bottom = 4.dp), Arrangement.spacedBy(8.dp)) {
        Text("Case color", color = c.ink, style = t.bodyLarge)
        Column(Modifier.selectableGroup(), Arrangement.spacedBy(8.dp)) {
            for (row in Cases.names.chunked(across)) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(6.dp)) {
                for (n in row) {
                    val on = n == now; val touch = remember { MutableInteractionSource() }; val focus by touch.collectIsFocusedAsState()
                    Column(Modifier.weight(1f).card(c, 18.dp, if (on) c.pick else c.white, if (on || focus) c.rasp else c.line, if (on) 2.5.dp else 1.5.dp).selectable(on, touch, null, role = Role.RadioButton) { Cases.wear(n) }.padding(horizontal = 4.dp, vertical = 11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) {
                        Gem(Cases.coat(false, n).case); Text(n, color = c.ink, style = t.labelSmall, textAlign = TextAlign.Center)
                    }
                }
            }
        }
    }
}

/** A cut stone in one of the cases' colors. */
@Composable
private fun Gem(colors: List<Color>) = Box(Modifier.size(30.dp).padding(4.dp).rotate(45f).drawWithCache {
    val r = CornerRadius(5.dp.toPx()); val light = Brush.linearGradient(0f to Color.White.copy(alpha = 0.8f), 0.45f to Color.White.copy(alpha = 0f), start = Offset.Zero, end = Offset(size.width, size.height)); val edge = lerp(colors[2], Color.Black, 0.25f)
    onDrawBehind { drawRoundRect(colors[2], cornerRadius = r); drawRoundRect(light, cornerRadius = r); drawRoundRect(edge, Offset.Zero, Size(size.width, size.height), r, style = Stroke(1.dp.toPx())) }
})
