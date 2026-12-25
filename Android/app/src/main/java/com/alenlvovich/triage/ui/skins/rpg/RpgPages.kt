package com.alenlvovich.triage.ui.skins.rpg

import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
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
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import kotlin.math.roundToInt

/** Windows one under another. */
@Composable
private fun Stack(content: @Composable ColumnScope.(wide: Boolean) -> Unit) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val at = rememberScrollState(); val wide = maxWidth >= 700.dp && LocalDensity.current.fontScale < 1.3f
    More(at) { Column(Modifier.fillMaxSize().verticalScroll(at).padding(horizontal = 3.dp)) { content(wide) } }
}

/** The page that has more below; the shell puts a gold arrow in its lower edge, where it covers no words. */
internal val LocalMore = staticCompositionLocalOf<MutableState<ScrollableState?>?> { null }

@Composable
internal fun More(at: ScrollableState, modifier: Modifier = Modifier, content: @Composable () -> Unit) = Box(modifier) {
    content()
    val shown = LocalMore.current ?: return@Box
    val below by remember(at) { derivedStateOf { at.canScrollForward } }
    LaunchedEffect(below) { if (below) shown.value = at else if (shown.value === at) shown.value = null }
    DisposableEffect(at) { onDispose { if (shown.value === at) shown.value = null } }
}

/** Two columns of windows on a wide page, one after the other on a phone. */
@Composable
private fun Halves(wide: Boolean, left: @Composable () -> Unit, right: @Composable () -> Unit) {
    if (wide) Row { Column(Modifier.weight(1f)) { left() }; Column(Modifier.weight(1f)) { right() } } else { left(); right() }
}

@Composable
internal fun Heading(text: String, modifier: Modifier = Modifier) = Text(text, modifier.semantics(mergeDescendants = true) { heading() }, style = small(), color = Sp.gold)

// MARK: Home

@Composable
internal fun RpgHome(s: HomeState) = Stack { wide ->
    val roomy = LocalDensity.current.fontScale < 1.3f
    Halves(wide, {
        Win {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (roomy) Portrait("cast-leader")
                Column(Modifier.weight(1f)) {
                    Text("${s.greeting}.", style = small(), color = Sp.gold)
                    Name(s.sentence, Modifier.semantics(mergeDescendants = true) { heading() }, lines = 4)
                }
            }
            HomeNotes(s)
        }
        for (n in s.needs) Win { NeedLines(n) }
        if (s.shows("heart")) Win(gap = 4.dp) {
            Trace(s.heart, a(44), PulsePlace.Page, s.openHeart)
            Reading(s.heart, listOfNotNull(s.vitals?.health?.let { "Health $it of 100" }, s.vitals?.factors?.firstOrNull { it.id == "thermal" }?.let { "Heat ${it.reading.lowercase()}" } ?: s.vitals?.uptime?.let { "On for ${Fmt.span(it)}" }), s.openHeart)
        }
    }) {
        Win { Paired(s.actions, if (roomy) 2 else 1, 4.dp) { act, m -> Key16(act, m) } }
        if (s.levels.isNotEmpty()) Win(Modifier.redacted(s.vitals == null)) { for (l in s.levels) RpgLevel(l, Modifier) }
    }
    if (s.glance != null) Win(gap = 8.dp) { HomeMore(s) { Heading("More about this computer") } }
}

/** Side by side, [columns] to a row, each row one height. */
@Composable
private fun <T> Paired(list: List<T>, columns: Int, gap: Dp, cell: @Composable (T, Modifier) -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(gap)) {
    for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(gap)) {
        for (x in row) cell(x, Modifier.weight(1f).fillMaxHeight()); repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
    }
}

/** The living line in its well. */
@Composable
private fun Trace(h: HeartNow, tall: Dp, place: PulsePlace, open: (() -> Unit)?) = Box(Modifier.fillMaxWidth().height(tall).well().padding(a(1))) { PulseButton(h, Modifier.fillMaxSize().ownLayer(), place, open) }

/** The number in gold, its word, and a fact or two beside them. */
@Composable
private fun Reading(h: HeartNow, facts: List<String>, open: (() -> Unit)?) {
    val number = @Composable {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            BigNumber(h.number?.toString() ?: "–")
            val short = h.word.length < 7; val t = if (short) main(1.3f) else small(1.5f)
            Column { Text("bpm", style = if (short) t.copy(lineHeight = t.lineHeight * 0.75f) else t, color = Sp.blue, maxLines = 1); Text(h.word, style = if (short) t.copy(lineHeight = t.lineHeight * 0.75f) else t, color = tone(h), maxLines = 1, softWrap = false) }
        }
    }
    val side = @Composable { Column { for (f in facts) Text(f, style = small(), color = Sp.blue, maxLines = 1, softWrap = false) } }
    val press = if (open == null) Modifier else Modifier.clickable(role = Role.Button, onClickLabel = "Open Heart", onClick = open)
    Fit(Modifier.fillMaxWidth().then(press).clearAndSetSemantics { contentDescription = (listOf(h.said) + facts).joinToString(". ") }, large = { Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) { number(); Spacer(Modifier.weight(1f)); side() } },
        little = { Column { number(); side() } })
}

// MARK: Heart

@Composable
internal fun RpgHeart(s: HeartState) = Stack { wide ->
    val v = s.vitals
    Win(gap = 10.dp) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) { if (LocalDensity.current.fontScale < 1.3f) Portrait("cast-leader"); Name(s.sentence, Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, lines = 4) }
        s.fix?.let { f -> Row(verticalAlignment = Alignment.CenterVertically) { Hand(Modifier.padding(end = 2.dp)); RpgButton(ButtonSpec(ButtonKind.Main, true, true, Place.Page, f.run), Modifier.weight(1f)) { Text(f.title) } } }
    }
    Halves(wide, {
        Win(gap = 4.dp) {
            Trace(s.heart, a(68), PulsePlace.Monitor, null)
            Reading(s.heart, listOfNotNull(v.health?.let { "Health $it of 100" }, v.uptime?.let { "On for ${Fmt.span(it)}" }), null)
            if (s.history.size > 4) Lately(s.history)
        }
        Win {
            HeartSwitches(s)
            Column(Modifier.padding(top = 6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { for (act in s.more) RpgButton(ButtonSpec(ButtonKind.Soft, true, true, Place.Page, act.run), Modifier.fillMaxWidth()) { Text(act.title) } }
        }
    }) {
        Win {
            Heading("What's driving it")
            for (l in s.levels) RpgLevel(l, Modifier)
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}.", style = small(), color = Sp.blue) }
        }
        if (s.busiest.isNotEmpty()) Win { Heading("Working hardest"); BusiestApps(s) }
    }
    // the hand's own beats, when they're wanted
    if (s.feel && !s.offline) EcgView(v.bpm, Color.Transparent, Modifier.size(1.dp), haptics = true)
}

/** The last minute or two, two art pixels a bar. */
@Composable
private fun Lately(beats: List<Double>) = Column(Modifier.padding(top = 6.dp).clearAndSetSemantics { contentDescription = "Lately, ${beats.min().roundToInt()} to ${beats.max().roundToInt()} beats per minute" }) {
    Row { Text("Just now", Modifier.weight(1f), style = small(), color = Sp.blue); Text("${beats.min().roundToInt()} to ${beats.max().roundToInt()} bpm", style = small(), color = Sp.blue) }
    Box(Modifier.fillMaxWidth().height(a(24)).well().drawBehind {
        val u = ap.toFloat(); val n = ((size.width - 5 * u) / (3 * u)).toInt().coerceAtLeast(1); val low = beats.min(); val span = maxOf(beats.max() - low, 8.0)
        for (i in 0 until n) { val h = (((beats[minOf(beats.lastIndex, i * beats.size / n)] - low) / span * (size.height - 8 * u)) / u).roundToInt() * u + 2 * u; drawRect(Sp.teal, Offset(3 * u + i * 3 * u, size.height - 3 * u - h), Size(2 * u, h)) }
    })
}

// MARK: Tools

@Composable
internal fun RpgTools(s: ToolsState) = Stack { wide ->
    val scale = LocalDensity.current.fontScale; val n = if (scale > 1.15f) 1 else if (wide) 3 else 2
    Win {
        SearchField(s.query, s.search, "Find a tool")
        val found = s.found
        if (found != null) {
            if (found.isEmpty()) RpgEmpty("No tool called that", "Try what you want to do, like “sign” or “slow”.", Modifier.padding(top = 8.dp))
            found.forEachIndexed { i, t -> if (i > 0) Rule(); ToolButton(s, t, Modifier.fillMaxWidth()) { Tile(s, t, t.what) } }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) { Heading("Pinned", Modifier.weight(1f)); TextButton(s.editPins, Modifier.offset(x = 12.dp)) { Text("Change") } }
            if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = small(), color = Sp.blue) else Paired(s.pins, n, 4.dp) { t, m -> ToolButton(s, t, m) { Tile(s, t) } }
        }
    }
    if (s.found == null) {
        for ((g, list) in s.groups) Win(gap = 2.dp) { Heading(g); Paired(list, n, 4.dp) { t, m -> ToolButton(s, t, m) { Tile(s, t) } } }
        s.note?.let { Win { Text(it, style = small(), color = Sp.blue) } }
    }
}

@Composable
private fun Tile(s: ToolsState, t: ToolEntry, line: String? = null) = Row(Modifier.fillMaxWidth().heightIn(min = 54.dp).padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
    Pix(t.kit)
    Column(Modifier.weight(1f)) {
        Text(s.title(t), style = small(), color = Sp.ivory)
        // the names say it all here, but a switch says which way it is
        (line ?: s.brief(t).takeIf { s.on(t) })?.let { Text(it, style = small(), color = if (line == null) Sp.teal else Sp.blue) }
    }
}

// MARK: Free Up Space

@Composable
internal fun RpgSpace(s: SpaceState) = Column(Modifier.fillMaxSize()) {
    SpacePull(s, Modifier.weight(1f)) {
        Stack {
            Win {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Pix("space")
                    Column(Modifier.weight(1f)) { Name(s.headline, Modifier.semantics(mergeDescendants = true) { heading() }, lines = 3); s.line?.let { Text(it, style = small(), color = Sp.blue) } }
                }
            }
            if (s.groups.isNotEmpty()) Win(side = 14.dp) { s.groups.forEachIndexed { i, g -> if (i > 0) Rule(Modifier.padding(horizontal = 8.dp)); SpaceGroupRow(s, g) } }
            if (s.trash != null) Win(side = 10.dp) { SpaceTrashRow(s) }
        }
    }
    if (s.ready) Row(Modifier.padding(horizontal = 3.dp).fillMaxWidth().window().padding(horizontal = 18.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) { Hand(Modifier.padding(end = 2.dp)); SpaceFoot(s, Modifier.weight(1f)) }
}

@Composable
internal fun RpgEmpty(title: String, line: String?, modifier: Modifier) = Column(modifier.fillMaxWidth().padding(vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
    Text(title, style = small(), color = Sp.ivory)
    line?.let { Text(it, style = small(), color = Sp.blue) }
}
