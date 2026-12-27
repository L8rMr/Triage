package com.alenlvovich.triage.ui.skins.flip

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.files.SpaceFoot
import com.alenlvovich.triage.feature.files.SpaceGroupRow
import com.alenlvovich.triage.feature.files.SpacePull
import com.alenlvovich.triage.feature.files.SpaceState
import com.alenlvovich.triage.feature.files.SpaceTrashRow
import com.alenlvovich.triage.feature.heart.BusiestApps
import com.alenlvovich.triage.feature.heart.EcgView
import com.alenlvovich.triage.feature.heart.HeartState
import com.alenlvovich.triage.feature.heart.LocalBeat
import com.alenlvovich.triage.feature.heart.reduceMotion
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
import com.alenlvovich.triage.ui.nav.ScreenBar
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.AlertDialog
import com.alenlvovich.triage.ui.skin.FoundTools
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.HeartSwitches
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.skin.SearchField
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.skin.ownLayer
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

private val Side = 16.dp

// MARK: Home

/** The screen above the hinge, and the ring below it. On its side, or with large words, the ring becomes plain keys and the screen gets the room. */
@Composable
internal fun FlipHome(s: HomeState) {
    val large = LocalDensity.current.fontScale > 1.3f; val scope = rememberCoroutineScope()
    val far = rememberScrollState(); var more by remember { mutableIntStateOf(-1) }
    val show = { scope.launch { if (more >= 0) far.animateScrollTo(more) }; Unit }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = maxWidth; val h = maxHeight
        if (w > h && h < 480.dp) Row(Modifier.fillMaxSize().padding(start = 9.dp, end = 12.dp), Arrangement.spacedBy(12.dp)) {
            Display(s, far, { more = it }, Modifier.weight(1f).fillMaxHeight())
            Keys(s, 2, Modifier.width(272.dp).fillMaxHeight())
        } else Column(Modifier.fillMaxSize()) {
            Display(s, far, { more = it }, Modifier.weight(1f).fillMaxWidth().padding(horizontal = 9.dp))
            Hinge(Modifier.padding(top = 6.dp))
            if (!large && w < 600.dp && h >= 580.dp && s.actions.size == 4) RingDeck(s, w, if (s.glance != null) show else null)
            else Keys(s, if (w >= 600.dp) 4 else 2, (if (w >= 600.dp) Modifier.padding(bottom = 4.dp) else Modifier).fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 10.dp))
        }
    }
}

@Composable
private fun Display(s: HomeState, far: androidx.compose.foundation.ScrollState, more: (Int) -> Unit, modifier: Modifier) {
    val c = coat; val p = Triage.palette; val skin = LocalSkin.current; val t = MaterialTheme.typography
    Box(modifier.screen(c).scrollMark(far)) {
        // pages under this one paint their own screens again
        CompositionLocalProvider(LocalBare provides false) {
            Column(Modifier.fillMaxSize().verticalScroll(far).padding(horizontal = Side).padding(top = 10.dp, bottom = 12.dp)) {
                Text(s.greeting, color = p.secondary, style = t.bodySmall)
                Headline(s.sentence)
                HomeNotes(s)
                for (n in s.needs) skin.Need(n, Modifier.padding(top = 10.dp))
                if (s.shows("heart")) Well(s.heart, Modifier.padding(top = 10.dp), s.openHeart)
                if (s.levels.isNotEmpty()) Levels(s.levels, Modifier.padding(top = 4.dp).redacted(s.vitals == null))
                Column(Modifier.onGloballyPositioned { more(it.positionInParent().y.toInt()) }.padding(top = 10.dp), Arrangement.spacedBy(10.dp)) {
                    HomeMore(s) { FlipHeading("More about this computer", Modifier.padding(top = 4.dp)) }
                }
            }
        }
    }
}

@Composable
private fun Levels(l: List<LevelSpec>, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth()) {
    val skin = LocalSkin.current
    l.forEachIndexed { i, x -> if (i > 0) skin.Divider(Modifier); skin.Level(x, Modifier) }
}

/** The number, its word, and the line, in the dark. */
@Composable
private fun Well(h: HeartNow, modifier: Modifier, open: () -> Unit) {
    val c = coat; val t = MaterialTheme.typography; val p = Triage.palette
    Row(modifier.fillMaxWidth().well(c).heightIn(min = 92.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.clickable(remember { MutableInteractionSource() }, null, onClick = open).padding(start = 14.dp, end = 6.dp, top = 4.dp, bottom = 6.dp).clearAndSetSemantics {}) {
            h.number?.let { Text("$it", color = Color.White, style = LocalSkin.current.number(p, 46f), maxLines = 1) }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) { if (h.number != null) Text("bpm,", color = c.onWellDim, style = t.bodySmall, maxLines = 1); Text(h.word, color = Color.White, style = t.bodySmall, fontWeight = FontWeight.Bold, maxLines = 1) }
        }
        PulseButton(h, Modifier.weight(1f).height(84.dp).ownLayer(), PulsePlace.Page, open)
    }
}

/** A key with its picture and its word side by side, lit by the screen's own color. */
@Composable
private fun SoftKey(a: ActionSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Row(modifier.heightIn(min = 52.dp).lit(c, 15.dp, down = down, off = !a.enabled, focus = focus).clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).padding(horizontal = 10.dp, vertical = 8.dp), Arrangement.Center, Alignment.CenterVertically) {
        if (a.enabled) { Printed(a.icon.name ?: a.id, 26.dp, low = true); Spacer(Modifier.width(9.dp)) }
        Text(a.title, color = if (a.enabled) c.ink else c.print, style = MaterialTheme.typography.titleSmall, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Keys(s: HomeState, across: Int, modifier: Modifier) = Column(modifier, Arrangement.spacedBy(10.dp)) {
    val tall = across == 2 && s.actions.size == 4
    for (row in s.actions.chunked(across)) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(10.dp)) { for (a in row) SoftKey(a, Modifier.weight(1f)); if (!tall) repeat(across - row.size) { Spacer(Modifier.weight(1f)) } }
}

// MARK: The ring

/** Speed Up, Free Space, Volume, and Sleep around a heart that glows on the beat, with the strap beside it. */
@Composable
private fun RingDeck(s: HomeState, room: Dp, more: (() -> Unit)?) {
    val c = coat; val strap = rememberExtra(STRAP); val ring = 248.dp
    Box(Modifier.fillMaxWidth().height(274.dp)) {
        Box(Modifier.align(Alignment.Center).offset(y = 2.dp).requiredSize(ring).drawBehind {
            val r = size.minDimension / 2; drawCircle(c.thin.copy(alpha = 0.5f), r + 6.dp.toPx()); drawCircle(c.deep.copy(alpha = 0.34f), r + 5.dp.toPx())
        }.pearl(c, 124.dp).drawBehind {
            for (a in listOf(45.0, 135.0, 225.0, 315.0)) { val x = kotlin.math.cos(Math.toRadians(a)).toFloat(); val y = kotlin.math.sin(Math.toRadians(a)).toFloat(); drawLine(c.deep.copy(alpha = 0.34f), Offset(center.x + x * 49.dp.toPx(), center.y + y * 49.dp.toPx()), Offset(center.x + x * 119.dp.toPx(), center.y + y * 119.dp.toPx()), 1.5.dp.toPx()) }
        }.semantics { contentDescription = "Quick actions" }) {
            val spots = listOf(0.dp to (-86).dp, (-83).dp to 0.dp, 83.dp to 0.dp, 0.dp to 86.dp)
            s.actions.forEachIndexed { i, a -> RingKey(a, Modifier.align(Alignment.Center).offset(spots[i].first, spots[i].second)) }
            Glow(s.heart, Modifier.align(Alignment.Center))
            HeartKey(s, Modifier.align(Alignment.Center))
        }
        if (more != null) SideKey("More", false, Modifier.align(Alignment.TopStart).padding(start = 12.dp, top = 8.dp), tap = more)
        AwakeKey(s, Modifier.align(Alignment.TopEnd).padding(end = 12.dp, top = 8.dp))
        if (strap && room >= 340.dp) Strap(s, Modifier.align(Alignment.TopStart).padding(start = ((room - ring) / 4 - 10.dp).coerceAtLeast(6.dp), top = 70.dp))
    }
}

@Composable
private fun RingKey(a: ActionSpec, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Column(modifier.size(80.dp, 70.dp).drawBehind { if (down || focus) drawRoundRect(c.deep.copy(alpha = 0.13f), cornerRadius = CornerRadius(20.dp.toPx())) }.clickable(touch, null, a.enabled, role = Role.Button, onClick = a.run).alpha(if (a.enabled) 1f else 0.45f), Arrangement.Center, Alignment.CenterHorizontally) {
        Printed(a.icon.name ?: a.id, 30.dp); Spacer(Modifier.height(2.dp))
        com.alenlvovich.triage.ui.skin.TabWord(a.title, MaterialTheme.typography.titleSmall.let { it.copy(fontSize = it.fontSize * 0.93f) }, c.print)
    }
}

/** Once a beat, from the same clock as the line: up in 80 thousandths of a second, and down in 300. */
@Composable
private fun Glow(h: HeartNow, modifier: Modifier) {
    val c = coat; val beat = LocalBeat.current; val still = reduceMotion(LocalContext.current); var a by remember { mutableFloatStateOf(0.5f) }; val light = c.glow(pulseColor(h.bpm ?: 60.0))
    if (beat != null && h.live && !still) LaunchedEffect(beat) {
        while (true) withFrameMillis {
            val since = beat.beats.lastOrNull { it.t <= beat.now }?.let { beat.now - it.t } ?: 1.0
            val g = (if (since < 0.08) 0.35 + 0.65 * since / 0.08 else 1 - 0.65 * (since - 0.08) / 0.3).coerceIn(0.35, 1.0).toFloat()
            if (kotlin.math.abs(g - a) > 0.015f) a = g
        }
    }
    Box(modifier.size(128.dp).graphicsLayer { alpha = a }.drawBehind { drawCircle(Brush.radialGradient(0f to light, 0.66f to light, 1f to light.copy(alpha = 0f), center = center, radius = size.minDimension / 2)); drawCircle(c.deep.copy(alpha = 0.3f), 45.dp.toPx()) })
}

@Composable
private fun HeartKey(s: HomeState, modifier: Modifier) {
    val c = coat; val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Column(modifier.size(82.dp).clip(CircleShape).lit(c, 41.dp, down = down, focus = focus).clickable(touch, null, role = Role.Button, onClickLabel = "Open Heart", onClick = s.openHeart).semantics { contentDescription = s.heart.said }, Arrangement.Center, Alignment.CenterHorizontally) {
        Printed("heart", 34.dp, low = true); Box(Modifier.clearAndSetSemantics {}) { com.alenlvovich.triage.ui.skin.TabWord("Heart", MaterialTheme.typography.titleSmall.let { it.copy(fontSize = it.fontSize * 0.93f) }, c.ink) }
    }
}

/** One of the two keys at the ring's shoulders. */
@Composable
private fun SideKey(text: String, on: Boolean?, modifier: Modifier, enabled: Boolean = true, tap: () -> Unit) {
    val c = coat; val fill = lightFill(); val touch = remember { MutableInteractionSource() }; val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    Box(modifier.size(80.dp, 50.dp).lit(c, 15.dp, if (on == true) fill else null, down, focus = focus).clickable(touch, null, enabled, role = Role.Button, onClick = tap), contentAlignment = Alignment.Center) {
        val d = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides androidx.compose.ui.unit.Density(d.density, minOf(d.fontScale, 1.15f))) { Text(text, color = if (on == true) c.print else c.ink, style = MaterialTheme.typography.titleSmall.copy(fontSize = MaterialTheme.typography.bodySmall.fontSize, lineHeight = MaterialTheme.typography.bodySmall.fontSize * 1.1f), textAlign = TextAlign.Center) }
    }
}

/** Keep Awake, lit while it's on: the same as the switch on Heart. */
@Composable
private fun AwakeKey(s: HomeState, modifier: Modifier) {
    val on = s.vitals?.keepAwake ?: return; val scope = rememberCoroutineScope(); var busy by remember { mutableStateOf(false) }; var trouble by remember { mutableStateOf<String?>(null) }
    SideKey("Keep\nAwake", on, modifier.semantics { contentDescription = if (on) "Keep Awake, on" else "Keep Awake, off" }, enabled = !busy && !s.offline) {
        busy = true
        scope.launch {
            try { Core.repo.call("keepAwake", com.alenlvovich.triage.core.link.args("on" to !on)) }
            catch (e: kotlinx.coroutines.CancellationException) { throw e }
            catch (e: Exception) { val m = e.message ?: ""; if (!m.startsWith("Part of Triage Pro")) trouble = m }       // that one opens its own page
            busy = false
        }
    }
    trouble?.let { m -> AlertDialog(onDismissRequest = { trouble = null }, confirmButton = { TextButton({ trouble = null }) { Text("OK") } }, title = { Text(if (on) "Couldn't let ${s.name} sleep again" else "Couldn't keep ${s.name} awake") }, text = { Text(m) }) }
}

/** Five beads for Heart's five readings, in its order, and a tiny monitor with a face. It never says anything the words don't. */
@Composable
private fun Strap(s: HomeState, modifier: Modifier) {
    val c = coat; val v = s.vitals
    fun strain(vararg ids: String) = v?.factors.orEmpty().any { it.id in ids && it.stress >= 0.75 }
    val beads = listOf(Color(0xFF8FE3E8) to strain("cpu"), Color(0xFFCDBBFF) to strain("mem"), Color(0xFFFFC49C) to strain("thermal"), Color(0xFFFFE27A) to strain("disk"), Color(0xFFA8E39A) to strain("battery"))
    val face = if (!s.heart.live) 3 else when (s.heart.word) { "Calm" -> 0; "Busy" -> 1; else -> 2 }
    Box(modifier.size(40.dp, 176.dp).clearAndSetSemantics {}.drawBehind {
        val d = 1.dp.toPx(); val x = size.width / 2; val line = Stroke(1.5f * d)
        drawRoundRect(c.thin, Offset(x - 9 * d, 0f), Size(18 * d, 6 * d), CornerRadius(3 * d)); drawRoundRect(c.deep, Offset(x - 9 * d, 0f), Size(18 * d, 6 * d), CornerRadius(3 * d), style = line)
        drawLine(c.print, Offset(x, 6 * d), Offset(x, 50 * d), 1.6f * d); drawLine(c.thin.copy(alpha = 0.7f), Offset(x, 8 * d), Offset(x, 50 * d), 0.8f * d, pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3 * d, 2 * d)))
        beads.forEachIndexed { i, (fill, big) ->
            val at = Offset(x, (57 + i * 14.4f) * d); val r = (if (big) 9.5f else 7f) * d
            drawCircle(fill, r, at); drawCircle(Color.White.copy(alpha = 0.8f), 1.7f * d, Offset(at.x - 2.4f * d, at.y - 2.6f * d)); drawCircle(c.print, r, at, style = line)
            if (big) { drawLine(c.print, Offset(x, at.y - 5 * d), Offset(x, at.y + 1 * d), 2.4f * d, StrokeCap.Round); drawCircle(c.print, 1.4f * d, Offset(x, at.y + 5 * d)) }
        }
        drawLine(c.print, Offset(x, 122 * d), Offset(x, 131 * d), 1.6f * d)
        charm(c, Offset(x, 146 * d), face)
    })
}

private fun DrawScope.charm(c: Coat, at: Offset, face: Int) {
    val d = 1.dp.toPx(); val line = Stroke(1.6f * d); fun o(x: Float, y: Float) = Offset(at.x + x * d, at.y + y * d)
    drawRoundRect(Color.White, o(-7f, 13f), Size(14 * d, 4.5f * d), CornerRadius(2 * d)); drawRoundRect(c.print, o(-7f, 13f), Size(14 * d, 4.5f * d), CornerRadius(2 * d), style = line)
    drawRoundRect(if (c.name == "Clear") Color(0xFFC9D3E2) else c.solid, o(-17f, -14.5f), Size(34 * d, 29 * d), CornerRadius(9 * d)); drawRoundRect(c.print, o(-17f, -14.5f), Size(34 * d, 29 * d), CornerRadius(9 * d), style = line)
    drawRoundRect(Glass, o(-12.5f, -9.5f), Size(25 * d, 18.5f * d), CornerRadius(5.5f * d)); drawLine(Color.White.copy(alpha = 0.8f), o(-12.5f, -11f), o(-8f, -12f), 1.6f * d, StrokeCap.Round)
    val ink = when (face) { 1 -> c.busy; 2 -> c.hard; else -> c.calm }; val pen = Stroke(1.8f * d, cap = StrokeCap.Round, join = StrokeJoin.Round)
    fun draw(make: Path.() -> Unit) = drawPath(Path().apply(make), ink, style = pen)
    fun Path.go(x: Float, y: Float) = moveTo(at.x + x * d, at.y + y * d)
    fun Path.on(x: Float, y: Float) = lineTo(at.x + x * d, at.y + y * d)
    fun Path.bend(a: Float, b: Float, x: Float, y: Float) = quadraticTo(at.x + a * d, at.y + b * d, at.x + x * d, at.y + y * d)
    when (face) {
        0 -> { drawCircle(ink, 1.9f * d, o(-5.5f, -2.5f)); drawCircle(ink, 1.9f * d, o(5.5f, -2.5f)); draw { go(-3.5f, 2.5f); bend(0f, 6f, 3.5f, 2.5f) } }
        1 -> { drawCircle(ink, 1.9f * d, o(-5.5f, -2.5f)); drawCircle(ink, 1.9f * d, o(5.5f, -2.5f)); draw { go(-3.5f, 4f); on(3.5f, 4f) } }
        2 -> { draw { go(-7f, -4.5f); on(-4f, -2.5f); on(-7f, -0.5f); go(7f, -4.5f); on(4f, -2.5f); on(7f, -0.5f) }; draw { go(-4f, 4.5f); bend(-2.5f, 2.5f, -1f, 4.5f); bend(0.5f, 6f, 2f, 4.5f); on(4f, 4f) } }
        else -> { draw { go(-7.5f, -2.5f); bend(-5.5f, -0.5f, -3.5f, -2.5f); go(3.5f, -2.5f); bend(5.5f, -0.5f, 7.5f, -2.5f) }; drawCircle(ink, 1.6f * d, o(0f, 4f), style = Stroke(1.4f * d)) }
    }
}

// MARK: Heart

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun FlipHeart(s: HeartState) {
    val p = Triage.palette; val c = coat; val v = s.vitals; val t = MaterialTheme.typography; val far = rememberScrollState()
    BoxWithConstraints(Modifier.fillMaxSize().scrollMark(far)) {
        val wide = maxWidth >= 700.dp
        Column(Modifier.fillMaxSize().verticalScroll(far).padding(horizontal = Side).padding(top = 6.dp, bottom = 24.dp), Arrangement.spacedBy(14.dp)) {
            Headline(s.sentence)
            s.fix?.let { f -> MainButton(f.title, Modifier.widthIn(max = 420.dp), onClick = f.run) }
            Column(Modifier.fillMaxWidth().well(c).padding(bottom = 10.dp)) {
                Row(Modifier.fillMaxWidth().padding(start = 15.dp, end = 15.dp, top = 6.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
                    Text(s.heart.number?.toString() ?: "–", color = Color.White, style = LocalSkin.current.number(p, 72f), maxLines = 1)
                    // "150" leaves no room beside it for "bpm" and "Working hard": the two go one over the other
                    if (s.heart.word.length > 6) Column(Modifier.padding(start = 10.dp).weight(1f)) { Text("bpm", color = c.onWellDim, style = t.bodyLarge, maxLines = 1); Text(s.heart.word, color = Color.White, style = t.titleLarge) }
                    else {
                        Text("bpm", Modifier.padding(start = 8.dp, top = 24.dp).weight(1f), color = c.onWellDim, style = t.bodyLarge, maxLines = 1)
                        Text(s.heart.word, color = Color.White, style = t.titleLarge, textAlign = TextAlign.End)
                    }
                }
                EcgView(v.bpm, if (s.offline) c.onWellDim else pulseColor(v.bpm), Modifier.fillMaxWidth().height(if (wide) 160.dp else 124.dp).ownLayer(), flat = s.offline, haptics = s.feel && !s.offline, said = s.heart.said)
            }
            listOfNotNull(v.health?.let { "Health $it of 100." }, v.uptime?.let { "On for ${Fmt.span(it)}." }).joinToString(" ").takeIf { it.isNotEmpty() }?.let { Text(it, color = p.secondary, style = t.bodySmall) }
            Column {
                FlipHeading("What's driving it", Modifier.padding(bottom = 4.dp)); LocalSkin.current.Divider(Modifier); Levels(s.levels)
                s.battery?.let { Text("Battery: ${it.replaceFirstChar { x -> x.lowercase() }}", Modifier.padding(start = 35.dp), color = p.secondary, style = t.bodySmall) }
            }
            if (s.history.size > 4) Lately(s.history)
            if (s.busiest.isNotEmpty()) Column(verticalArrangement = Arrangement.spacedBy(10.dp)) { FlipHeading("Working hardest"); BusiestApps(s) }
            Column { LocalSkin.current.Divider(Modifier); HeartSwitches(s) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) { for (a in s.more) OutlinedButton(a.run) { Text(a.title) } }
        }
    }
}

/** The last minute or two, in a small well of its own. */
@Composable
private fun Lately(beats: List<Double>) {
    val c = coat; val lo = beats.min(); val hi = beats.max(); val ink = c.glow(pulseColor(beats.last()))
    Column(Modifier.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) { FlipHeading("Just now", Modifier.weight(1f)); Text("${Math.round(lo)} to ${Math.round(hi)} bpm", color = Triage.palette.secondary, style = MaterialTheme.typography.bodySmall) }
        Box(Modifier.fillMaxWidth().height(60.dp).well(c).padding(12.dp).drawBehind {
            val room = maxOf(hi - lo, 12.0); val mid = (hi + lo) / 2; val path = Path()
            beats.forEachIndexed { i, b -> val x = i * size.width / (beats.size - 1); val y = (size.height / 2 - (b - mid) / room * size.height).toFloat(); if (i == 0) path.moveTo(x, y) else path.lineTo(x, y) }
            drawPath(path, ink, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        })
    }
}

// MARK: Tools

@Composable
internal fun FlipTools(s: ToolsState) {
    val p = Triage.palette; val t = MaterialTheme.typography; val scale = LocalDensity.current.fontScale; val far = rememberScrollState()
    BoxWithConstraints(Modifier.fillMaxSize().scrollMark(far)) {
        val across = if (maxWidth >= 700.dp) 7 else if (scale > 1.5f) 2 else if (scale > 1.15f) 3 else 4
        Column(Modifier.fillMaxSize().verticalScroll(far).padding(horizontal = Side).padding(top = 6.dp, bottom = 20.dp)) {
            SearchField(s.query, s.search, "Search tools", Modifier.widthIn(max = 560.dp))
            val found = s.found
            if (found != null) { Spacer(Modifier.height(12.dp)); FoundTools(s, found) }
            else {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) { FlipHeading("Pinned", Modifier.weight(1f)); TextButton(s.editPins) { Text("Edit") } }
                if (s.pins.isEmpty()) Text("Touch and hold a tool to pin it here.", color = p.secondary, style = t.bodySmall) else Shelf(s, s.pins, across)
                for ((g, list) in s.groups) { FlipHeading(g, Modifier.padding(top = 14.dp, bottom = 8.dp)); Shelf(s, list, across) }
                s.note?.let { Text(it, Modifier.padding(top = 14.dp), color = p.secondary, style = t.bodySmall) }
            }
        }
    }
}

@Composable
private fun Shelf(s: ToolsState, list: List<ToolEntry>, across: Int) {
    val c = coat; val t = MaterialTheme.typography
    for (row in list.chunked(across)) Row(Modifier.fillMaxWidth().padding(bottom = 4.dp)) {
        for (x in row) ToolButton(s, x, Modifier.weight(1f), RoundedCornerShape(10.dp)) {
            Column(Modifier.fillMaxWidth().heightIn(min = 72.dp).padding(horizontal = 1.dp, vertical = 5.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                Icon(x.icon, null, Modifier.size(32.dp), tint = c.ink, name = x.kit)
                Text(s.title(x), color = c.ink, style = t.labelMedium, textAlign = TextAlign.Center)
                if (x.id == "awake") Text(s.brief(x), color = if (s.on(x)) c.ink else c.soft, style = t.labelSmall)
            }
        }
        repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
    }
}

// MARK: Free Up Space

@Composable
internal fun FlipSpace(s: SpaceState) {
    val p = Triage.palette; val skin = LocalSkin.current; val far = rememberLazyListState()
    Column(Modifier.fillMaxSize()) {
        SpacePull(s, Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize().scrollMark(far), far, contentPadding = PaddingValues(start = Side, end = Side, bottom = 20.dp)) {
                item(key = "sum") { Column(Modifier.padding(top = 6.dp, bottom = 12.dp), Arrangement.spacedBy(4.dp)) { Headline(s.headline); s.line?.let { Text(it, color = p.secondary, style = MaterialTheme.typography.bodyMedium) } } }
                itemsIndexed(s.groups, key = { _, g -> g.id }) { i, g -> Column(skin.surface(Modifier.fillMaxWidth(), i == 0, i == s.groups.lastIndex)) { skin.Divider(Modifier); SpaceGroupRow(s, g) } }
                if (s.trash != null) item(key = "trash") { Column(skin.surface(Modifier.fillMaxWidth(), first = false, last = true)) { SpaceTrashRow(s) } }
            }
        }
        val line = coat.rule
        Box(Modifier.drawBehind { if (size.height > 0) drawRect(line, size = Size(size.width, 1.5.dp.toPx())) }) { SpaceFoot(s, Modifier.padding(horizontal = Side).padding(top = 10.dp, bottom = 12.dp)) }
    }
}

// MARK: Remote

private class Cut { var foot by mutableFloatStateOf(0f) }
private val LocalCut = staticCompositionLocalOf<Cut?> { null }

/** Remote's picture in the frame, and its pad and keys on the plastic under the hinge. */
@Composable
internal fun RemoteCase(page: @Composable () -> Unit) {
    if (ScreenBar.full) { page(); return }
    val c = coat; val cut = remember { Cut() }; var top by remember { mutableFloatStateOf(0f) }
    CompositionLocalProvider(LocalBare provides true, LocalOnPlastic provides true, LocalCut provides cut) {
        Box(Modifier.fillMaxSize().onGloballyPositioned { top = it.positionInWindow().y }.drawWithContent {
            val side = 9.dp.toPx(); val g = 5.dp.toPx(); val end = cut.foot - top
            if (cut.foot <= 0f || end <= 4 * g) { drawContent(); return@drawWithContent }
            // the picture's corners are cut to the glass, and everything below it is left alone
            val pane = Rect(side + g, 0f, size.width - side - g, end - g); val r = CornerRadius(15.dp.toPx())
            frame(c, Rect(side, 0f, size.width - side, end))
            clipPath(Path().apply { fillType = PathFillType.NonZero; addRoundRect(RoundRect(Rect(pane.left, g, pane.right, pane.bottom), r)); addRect(Rect(0f, end, size.width, size.height)) }) { this@drawWithContent.drawContent() }
        }) { page() }
    }
}

/** What stands under the picture: the hinge, then the little screen. */
@Composable
internal fun RemoteStrip(h: HeartNow, modifier: Modifier, open: () -> Unit) {
    val cut = LocalCut.current
    androidx.compose.runtime.DisposableEffect(cut) { onDispose { cut?.foot = 0f } }
    Column(modifier.fillMaxWidth().onGloballyPositioned { cut?.foot = it.positionInWindow().y }.padding(bottom = 10.dp)) {
        if (cut != null) Hinge(Modifier.padding(top = 6.dp))
        Little(h, Modifier.padding(start = 16.dp, end = 16.dp, top = 9.dp).fillMaxWidth(), open)
    }
}

// MARK: Faceplates (Settings › Appearance)

@Composable
internal fun Faceplates() {
    val c = coat; val t = MaterialTheme.typography; val now = Plates.now; val across = if (LocalDensity.current.fontScale > 1.3f) 2 else 4
    Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(8.dp)) {
        Text("Faceplate", color = c.ink, style = t.bodyLarge)
        Column(Modifier.selectableGroup(), Arrangement.spacedBy(8.dp)) {
            for (row in Plates.names.chunked(across)) Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
                for (n in row) {
                    val on = n == now
                    Column(Modifier.weight(1f).selectable(on, remember { MutableInteractionSource() }, null, role = Role.RadioButton) { Plates.wear(n) }, Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally) {
                        Toy(n, on); Text(n, color = c.ink, style = t.labelMedium, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.Medium, textAlign = TextAlign.Center)
                    }
                }
            }
        }
    }
}

/** A tiny Flip in one of the plates, open. */
@Composable
private fun Toy(name: String, on: Boolean) {
    val c = coat; val q = Plates.coat(false, name)
    Box(Modifier.fillMaxWidth().height(104.dp).outlined(if (on) c.pick else c.paper, if (on) c.ink else c.mark, 12.dp, if (on) 3.dp else 1.5.dp).drawBehind {
        val k = minOf(size.width * 0.8f / 88, size.height * 0.84f / 96); val x = size.width / 2 - 44 * k; val y = size.height / 2 - 48 * k
        fun box(a: Float, b: Float, w: Float, h: Float, r: Float, fill: Color, edge: Color? = null, line: Float = 1.2f) { drawRoundRect(fill, Offset(x + a * k, y + b * k), Size(w * k, h * k), CornerRadius(r * k)); if (edge != null) drawRoundRect(edge, Offset(x + a * k, y + b * k), Size(w * k, h * k), CornerRadius(r * k), style = Stroke(line * k)) }
        box(1f, 4f, 88f, 96f, 15f, q.deep.copy(alpha = 0.27f)); box(0f, 0f, 88f, 96f, 15f, Color.White); box(0f, 0f, 88f, 96f, 15f, q.solid.copy(alpha = 0.78f), q.deep, 1.5f); box(2f, 2f, 84f, 92f, 13f, Color.Transparent, q.thin, 1.5f)
        box(8f, 8f, 72f, 42f, 8f, Glass); box(11f, 11f, 66f, 36f, 5f, q.lcd); box(14f, 14f, 60f, 21f, 3f, q.well); box(14f, 39f, 40f, 4f, 2f, q.mark)
        val pulse = floatArrayOf(15f, 29f, 27f, 29f, 29f, 27f, 31f, 29f, 33f, 17f, 35f, 32f, 37f, 29f, 42f, 26f, 45f, 29f, 53f, 29f, 55f, 17f, 57f, 32f, 59f, 29f, 64f, 26f, 67f, 29f, 73f, 29f)
        drawPath(Path().apply { for (i in pulse.indices step 2) { val a = x + pulse[i] * k; val b = y + pulse[i + 1] * k; if (i == 0) moveTo(a, b) else lineTo(a, b) } }, q.calm, style = Stroke(1.8f * k, join = StrokeJoin.Round))
        for (a in floatArrayOf(7f, 61f)) { box(a, 60f, 20f, 11f, 4f, q.lcd, q.deep, 1f); box(a, 76f, 20f, 11f, 4f, q.lcd, q.deep, 1f) }
        val at = Offset(x + 44 * k, y + 74 * k); drawCircle(Color(0xFFF4F0F6), 13 * k, at); drawCircle(q.deep, 13 * k, at, style = Stroke(k)); drawCircle(q.accent, 5 * k, at); drawCircle(q.deep, 5 * k, at, style = Stroke(k))
    })
}
