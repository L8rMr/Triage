package com.alenlvovich.triage.ui.skins.classic

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.AppInfo
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpaceLogic
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.PulseCanvas
import com.alenlvovich.triage.feature.heart.PulseLook
import com.alenlvovich.triage.feature.tools.Confirm
import com.alenlvovich.triage.feature.tools.ToolButton
import com.alenlvovich.triage.feature.tools.ToolChrome
import com.alenlvovich.triage.feature.tools.ToolEntry
import com.alenlvovich.triage.feature.tools.ToolsState
import com.alenlvovich.triage.feature.tools.canEdit
import com.alenlvovich.triage.feature.tools.rememberToolState
import com.alenlvovich.triage.feature.tools.words
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.Monogram
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

// MARK: Heart: a bedside monitor for the whole computer

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun TcHeart(s: HeartState) {
    val tool = rememberToolState(); val view = LocalView.current; val scope = rememberCoroutineScope()
    var ask by remember { mutableStateOf<AppInfo?>(null) }
    ToolChrome(tool) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val wide = maxWidth >= 700.dp && !large(); val side = if (wide) 24.dp else 16.dp
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = side).padding(top = if (wide) 18.dp else 6.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                Monitor(s, wide)
                val first = @Composable { Said(s); Raising(s) { ask = it } }
                val second = @Composable { Readings(s); HeartSwitches(s, Modifier.fillMaxWidth().themedCard().padding(horizontal = 16.dp)) }
                if (wide) Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(18.dp)) { first() }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(18.dp)) { second() }
                } else { first(); second() }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
            }
        }
    }
    ask?.let { a ->
        Confirm("Quit ${a.name} on ${s.name}?", null, "Quit", onDismiss = { ask = null }) {
            scope.launch { tool.attempt { Core.repo.call("quitApp", args("id" to a.id, "force" to false)); tool.flash(view, "Asked ${a.name} to quit") } }
        }
    }
}

/** Gray words on the monitor's glass, which is black in light and dark. */
private val Lit = Palette.hex(0x9AA3AB)
private fun glow(bpm: Double) = Palette.hex(when (Level.ofBpm(bpm)) { Level.Normal -> 0x00B49B; Level.Elevated -> 0xF3A257; Level.Critical -> 0xF15A30 })

@Composable
private fun Mono(text: String, size: Int, color: Color = Lit, weight: FontWeight = FontWeight.Normal, modifier: Modifier = Modifier) =
    Text(text, modifier, style = MaterialTheme.typography.bodySmall.copy(fontFamily = FontFamily.Monospace, fontSize = size.sp, lineHeight = (size * 1.35f).sp, letterSpacing = 0.sp), fontWeight = weight, color = color)

/** Lead II at 25 mm a second, the number at the right, the last 90 seconds, and its health. */
@Composable
private fun Monitor(s: HeartState, wide: Boolean) {
    val p = Triage.palette; val v = s.vitals; val c = if (s.offline) Lit else glow(v.bpm); val shape = RoundedCornerShape(16.dp); val big = large()
    val number = @Composable { size: Int -> Text(s.heart.number?.toString() ?: "---", style = LocalSkin.current.number(p, size.toFloat()), color = c, maxLines = 1, softWrap = false) }
    val state = @Composable {
        Mono(s.heart.status.uppercase(), 14, c, FontWeight.Bold)
        if (!s.offline) { v.health?.let { Mono("HEALTH $it/100", 12) }; v.uptime?.let { Mono("UP ${Fmt.span(it)}", 12) } }
    }
    val said = Modifier.clearAndSetSemantics { contentDescription = listOfNotNull(s.heart.spoken, v.health?.takeIf { !s.offline }?.let { "Health $it of 100" }, v.uptime?.takeIf { !s.offline }?.let { "On for ${Fmt.span(it)}" }).joinToString(". ") }
    val line = @Composable { tall: Int -> PulseCanvas(v.bpm, PulseLook(c, width = 2f, old = 1f, ring = Color.Black, grid = c.copy(alpha = 0.09f), base = 0.74f, top = 0.08f, ends = 0f), Modifier.fillMaxWidth().height(tall.dp), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.spoken) }
    val shell = Modifier.fillMaxWidth().clip(shape).background(Color.Black).border(1.dp, if (p.dark) p.stroke else Color.Black, shape)
    if (wide) Row(shell.height(IntrinsicSize.Max)) {
        Column(Modifier.weight(1f).padding(vertical = 15.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 18.dp)) { Mono("ECG  II", 13, c, FontWeight.Medium, Modifier.weight(1f)); Mono("×1  25 mm/s", 13) }
            line(170)
            Lately(s, c)
        }
        Box(Modifier.width(1.dp).fillMaxHeight().background(Color.White.copy(alpha = 0.09f)))
        Column(Modifier.width(210.dp).fillMaxHeight().padding(horizontal = 24.dp, vertical = 15.dp).then(said), horizontalAlignment = Alignment.End) { Mono("HR", 14, c, FontWeight.Bold); number(76); Mono("bpm", 13); Spacer(Modifier.weight(1f)); state() }
    } else Column(shell.padding(top = 14.dp, bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(IntrinsicSize.Max)) {
            Column(Modifier.weight(1f).fillMaxHeight()) {
                Mono("ECG  II", 13, c, FontWeight.Medium); Mono("×1  25 mm/s", 12)
                Spacer(Modifier.weight(1f).heightIn(min = 8.dp))
                Column(said) { state() }
            }
            Column(Modifier.clearAndSetSemantics {}, horizontalAlignment = Alignment.End) { Mono("HR", 14, c, FontWeight.Bold); number(if (big) 48 else 68); Mono("bpm", 13) }
        }
        line(if (big) 110 else 148)
        Lately(s, c)
    }
}

/** The last minute and a half, with its low and its high. */
@Composable
private fun Lately(s: HeartState, c: Color) {
    val beats = s.history; if (beats.size < 5) return
    val lo = Math.round(beats.min()); val hi = Math.round(beats.max())
    Column(Modifier.padding(horizontal = 16.dp).semantics(mergeDescendants = true) { contentDescription = "The last 90 seconds, $lo to $hi beats per minute" }, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Row(Modifier.clearAndSetSemantics {}) { Mono("HR, last 90 s", 12, modifier = Modifier.weight(1f)); Mono("$lo to $hi", 12) }
        Canvas(Modifier.fillMaxWidth().height(36.dp)) {
            val top = maxOf(beats.max() * 1.15, 100.0)
            fun y(b: Double) = (size.height - (b / top).coerceIn(0.0, 1.0) * (size.height - 2.dp.toPx())).toFloat()
            val path = Path(); beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); if (i == 0) path.moveTo(x, y(b)) else path.lineTo(x, y(b)) }
            drawPath(Path().apply { addPath(path); lineTo(size.width, size.height); lineTo(0f, size.height); close() }, Brush.verticalGradient(listOf(c.copy(alpha = 0.32f), c.copy(alpha = 0f))))
            drawPath(path, c, style = Stroke(1.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}

/** What's going on in one sentence, and the button that deals with it. */
@Composable
private fun Said(s: HeartState) {
    val p = Triage.palette; val fine = s.fix == null && !s.offline
    Column(Modifier.fillMaxWidth().themedCard().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Icon(if (fine) Icons.Filled.CheckCircle else Icons.Filled.Warning, null, Modifier.size(24.dp), tint = if (fine) p.good else p.heat)
            Text(s.sentence, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, color = p.text)
        }
        s.fix?.let { MainButton(it.title, kind = ButtonKind.Soft, onClick = it.run) }
    }
}

/** The three apps working it hardest, each with Quit. They change places every 10 seconds at most, so a row doesn't move away as you reach for it. */
@Composable
private fun Raising(s: HeartState, quit: (AppInfo) -> Unit) {
    val p = Triage.palette; val edit = canEdit() && !s.offline; val t = MaterialTheme.typography
    val all = s.vitals.top.orEmpty().filter { it.system != true && it.name != "Triage" }
    val order = remember((s.vitals.t / 10).toLong(), all.size) { all.take(3).map { it.id } }
    val rows = order.mapNotNull { id -> all.firstOrNull { it.id == id } }
    if (rows.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
        GroupLabel("What's raising it")
        for (a in rows) Row(Modifier.fillMaxWidth().themedCard().padding(start = 14.dp, end = 12.dp, top = 9.dp, bottom = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Monogram(a.name)
            Column(Modifier.weight(1f)) {
                Text(a.name, style = t.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text)
                Text("${Fmt.pct(a.cpu)} processor, ${Fmt.mem(a.memory)} memory", style = t.bodySmall, color = p.secondary)
            }
            if (edit) TcButton(ButtonSpec(ButtonKind.Soft, true, false, Place.Page) { quit(a) }, Modifier.semantics { contentDescription = "Quit ${a.name}" }) { Text("Quit") }
        }
    }
}

/** The hardware, one line each in its own color. Tap one for what's behind it. */
@Composable
private fun Readings(s: HeartState) {
    val p = Triage.palette; val skin = LocalSkin.current
    Column(verticalArrangement = Arrangement.spacedBy(9.dp)) {
        GroupLabel("Your ${words().mac}")
        Column(Modifier.fillMaxWidth().themedCard().padding(vertical = 4.dp)) {
            s.levels.forEachIndexed { i, l -> if (i > 0) Hair(Modifier.padding(horizontal = 16.dp)); skin.Level(l, Modifier) }
            s.battery?.let { Text("Battery: ${it.replaceFirstChar { c -> c.lowercase() }}", Modifier.padding(start = 16.dp, end = 16.dp, bottom = 12.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
        }
    }
}

// MARK: Tools: groups of rows, each with a line about it

@Composable
internal fun TcTools(s: ToolsState) {
    val p = Triage.palette; val skin = LocalSkin.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val across = if (maxWidth > 700.dp && !large()) 2 else 1; val side = if (maxWidth > 700.dp) 24.dp else 16.dp
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = side).padding(top = if (across == 2) 16.dp else 0.dp, bottom = 32.dp)) {
            SearchField(s.query, s.search, "Find a tool", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(18.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) { GroupLabel("Pinned", Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit") } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                else for (row in s.pins.chunked(if (large()) 2 else 4)) Row(Modifier.widthIn(max = 640.dp).fillMaxWidth().padding(bottom = 10.dp).height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (t in row) skin.Round(ActionSpec(t.id, s.title(t), IconSpec(t.icon, t.kit), s.can(t)) { s.open(t) }, Modifier.weight(1f).fillMaxHeight())
                    repeat((if (large()) 2 else 4) - row.size) { Spacer(Modifier.weight(1f)) }
                }
                for ((g, list) in s.groups) {
                    GroupLabel(g, Modifier.padding(top = 16.dp, bottom = 9.dp))
                    Column(Modifier.fillMaxWidth().themedCard()) {
                        list.chunked(across).forEachIndexed { i, row ->
                            if (i > 0) Hair(Modifier.padding(start = 54.dp, end = 16.dp))
                            Row(Modifier.fillMaxWidth()) { for (t in row) ToolButton(s, t, Modifier.weight(1f)) { ToolRow(s, t) }; if (row.size < across) Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary) }
            }
        }
    }
}

@Composable
private fun ToolRow(s: ToolsState, t: ToolEntry) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(start = 16.dp, end = 14.dp, top = 9.dp, bottom = 9.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(t.icon, null, Modifier.size(24.dp), tint = p.accent, name = t.kit)
        Column(Modifier.weight(1f)) {
            Text(s.title(t), style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text(t.what, style = MaterialTheme.typography.bodySmall, color = p.secondary)
        }
        // a switch (Keep Awake) says whether it's on; the rest go somewhere
        if (t.brief.isEmpty() && s.brief(t).isNotEmpty()) Text(s.brief(t), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = if (s.on(t)) p.say(p.accent) else p.secondary)
        else Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(18.dp), tint = p.hint)
    }
}

// MARK: Free Up Space: a card for each suggestion

@Composable
internal fun TcSpace(s: SpaceState) {
    val p = Triage.palette
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item(key = "sum") {
                    Column(Modifier.padding(bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Headline(s.headline)
                        s.line?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = p.secondary) }
                        if (s.groups.isNotEmpty()) Share(s, Modifier.padding(top = 10.dp))
                    }
                }
                items(s.groups, key = { it.id }) { g -> Column(Modifier.fillMaxWidth().themedCard()) { SpaceGroupRow(s, g) } }
                if (s.trash != null) item(key = "trash") { Column(Modifier.fillMaxWidth().themedCard()) { SpaceTrashRow(s) } }
            }
        }
        SpaceFoot(s, Modifier.padding(horizontal = 16.dp).padding(top = 4.dp, bottom = 10.dp))
    }
}

/** A piece for each suggestion, as wide as it is big: what's ticked in teal, the rest quiet. */
@Composable
private fun Share(s: SpaceState, modifier: Modifier) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().height(14.dp).semantics { contentDescription = "${Fmt.bytes(s.picked)} of ${Fmt.bytes(s.total)} ticked" }, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for (g in s.groups) Box(Modifier.weight((g.size / s.total.coerceAtLeast(1.0)).toFloat().coerceAtLeast(0.02f)).fillMaxHeight().background(if (g.tick != SpaceLogic.Tick.None) p.accent else p.track, RoundedCornerShape(5.dp)))
    }
}
