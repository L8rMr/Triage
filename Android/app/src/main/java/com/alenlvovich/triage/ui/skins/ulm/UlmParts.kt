package com.alenlvovich.triage.ui.skins.ulm

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.PulseButton
import com.alenlvovich.triage.ui.skin.PulsePlace
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

// The instrument's own parts: round keys that spring back, square keys that stay down, the glass, the scale, the paper,
// and the holes that count.

/** The colors only this theme has, once for light and once for the black edition. */
internal class Case(dark: Boolean) {
    private val kit = Kit.theme("braun")
    private val night = dark
    private fun c(k: String, or: Long) = kit?.color(k, night) ?: Color(or)
    val recess = c("recess", 0xFFDFDACE); val edge = c("edge", 0xFF857E6F); val glass = c("glass", 0xFF262421); val lit = c("lit", 0xFFEFEBE1); val litDim = c("litDim", 0xFFB3AC9E)
    val down = c("keyDown", 0xFF2E2B27); val paper = c("paper", 0xFFF7F4EC); val pen = c("pen", 0xFF23211E); val grid1 = c("grid1", 0xFFEDE6D9); val grid5 = c("grid5", 0xFFDCD1BE)
    val hole = c("hole", 0xFFD6D0C2); val holeLine = c("holeLine", 0xFFA29A8A); val full = c("holeFull", 0xFF23211E); val keyTop = c("keyTop", 0xFFF6F3EB); val keyBottom = c("keyBottom", 0xFFE9E4D9)
    val thick = c("keyThick", 0xFFA79F8F); val needle = c("needle", 0xFFF0641E); val glassEdge = c("glassEdge", 0xFF15130F); val light = c("lightLine", 0xFFFAF7F0); val veil = c("veil", 0x9EBDB7A9)
    val onDown = if (dark) Color(0xFF23211E) else lit
    val rim = if (dark) Color(0xFF6B6558) else Color(0xFFB4AC9C)
}
private val Day by lazy { Case(false) }
private val Night by lazy { Case(true) }
internal val case: Case @Composable get() = if (Triage.palette.dark) Night else Day

/** What a round key does, told by its color: look, change, answer, approve, or for good. */
internal enum class Dome(val a: Long, val b: Long, val c: Long) {
    Black(0xFF4A4640, 0xFF2B2925, 0xFF1C1A17), Brown(0xFF7A5D4B, 0xFF5E4536, 0xFF463226), Yellow(0xFFFBCB35, 0xFFF2B705, 0xFFD79F00), Green(0xFF3F8C5A, 0xFF2E7548, 0xFF205735), Red(0xFFC93E31, 0xFFB4291D, 0xFF8C1D13);
    val ink get() = if (this == Yellow) Color(0xFF23211E) else Color.White
}

/** The glyph color inside a round key; what a page asks for would vanish on it. */
internal val LocalGlyph = compositionLocalOf<Color?> { null }

/** Light falls from above. A person's own button color (Settings, Appearance) replaces the yellow. */
@Composable
internal fun DomeCap(d: Dome, size: Dp, on: Boolean = true, down: Boolean = false, focus: Boolean = false, glyph: @Composable () -> Unit) {
    val k = case; val p = Triage.palette; val own = MaterialTheme.colorScheme.primary.takeIf { d == Dome.Yellow && it != p.accent }
    val ink = if (!on) p.secondary else if (own != null) MaterialTheme.colorScheme.onPrimary else d.ink
    val thin = size < 40.dp
    Box(Modifier.size(size).drawWithCache {
        val r = this.size.minDimension / 2; val c = Offset(r, r); val ring = if (thin) 1.5.dp.toPx() else 2.dp.toPx(); val rim = 1.dp.toPx()
        val at = Offset(r, r * 0.56f)
        fun shade(x: Color) = if (down) Color.Black.copy(alpha = 0.2f).compositeOver(x) else x
        val brush = if (own != null) Brush.radialGradient(listOf(Color.White.copy(alpha = 0.18f).compositeOver(own), shade(own)), at, r * 1.75f)
            else Brush.radialGradient(0f to shade(Color(d.a)), 0.58f to shade(Color(d.b)), 1f to shade(Color(d.c)), center = at, radius = r * 1.75f)
        val drop = (if (thin) 2.dp else 3.dp).toPx(); val far = r + ring + drop * 1.6f
        val shadow = Brush.radialGradient(0f to Color(0x5923211E), (r + ring) / far * 0.96f to Color(0x5923211E), 1f to Color.Transparent, center = c + Offset(0f, drop), radius = far)
        onDrawBehind {
            if (on && !down) drawCircle(shadow, far, c + Offset(0f, drop))
            if (focus) drawCircle(p.text, r + 5.dp.toPx(), c); if (focus) drawCircle(p.bg, r + 3.dp.toPx(), c)
            drawCircle(k.rim, r + ring + rim, c); drawCircle(k.recess, r + ring, c)
            if (on) drawCircle(brush, r, c)
        }
    }, contentAlignment = Alignment.Center) { androidx.compose.runtime.CompositionLocalProvider(LocalGlyph provides ink, androidx.compose.material3.LocalContentColor provides ink) { glyph() } }
}

/** A whole key: the dome, and its label under it or beside it. All of it presses. */
@Composable
internal fun RoundKey(d: Dome, icon: String, tap: () -> Unit, modifier: Modifier = Modifier, size: Dp = 56.dp, on: Boolean = true, beside: Boolean = false, end: Boolean = false, label: @Composable () -> Unit) {
    val touch = remember { MutableInteractionSource() }
    val down by touch.collectIsPressedAsState(); val focus by touch.collectIsFocusedAsState()
    val press = modifier.clickable(touch, null, on, role = Role.Button, onClick = tap)
    val cap = @Composable { Box(Modifier.graphicsLayer { translationY = if (down) 1.dp.toPx() else 0f }) { DomeCap(d, size, on, down, focus) { Glyph(icon, if (size >= 70.dp) 28.dp else if (size >= 40.dp) 24.dp else 16.dp) } } }
    if (beside) Row(press.padding(vertical = 8.dp, horizontal = 4.dp), Arrangement.spacedBy(11.dp, if (end) Alignment.End else Alignment.CenterHorizontally), Alignment.CenterVertically) { if (end) { label(); cap() } else { cap(); label() } }
    else Column(press.padding(top = 4.dp, bottom = 4.dp), Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) { cap(); label() }
}

/** One of the kit's drawings by its name. */
@Composable
internal fun Glyph(name: String, size: Dp, tint: Color = androidx.compose.material3.LocalContentColor.current) {
    val pic = remember(name) { Kit.theme("braun")?.icon(name) } ?: return
    Box(Modifier.size(size).drawBehind { with(pic) { draw(this@drawBehind.size, colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(tint)) } })
}

/** The volume is a knob wherever it appears: ten marks, from lower left to lower right. */
@Composable
internal fun Knob(value: Float?, size: Dp = 56.dp) {
    val k = case
    Box(Modifier.size(size).drawWithCache {
        val r = this.size.minDimension / 2; val c = Offset(r, r); val far = r + 8.dp.toPx(); val drop = 3.dp.toPx()
        val face = Brush.radialGradient(0f to Color(0xFF3C3934), 0.7f to Color(0xFF262421), center = Offset(r, r * 0.6f), radius = r * 1.75f)
        val shadow = Brush.radialGradient(0f to Color(0x5923211E), (r + 2.dp.toPx()) / far * 0.96f to Color(0x5923211E), 1f to Color.Transparent, center = c + Offset(0f, drop), radius = far)
        onDrawBehind {
            drawCircle(shadow, far, c + Offset(0f, drop)); drawCircle(k.rim, r + 3.dp.toPx(), c); drawCircle(k.recess, r + 2.dp.toPx(), c)
            drawCircle(Color(0xFF23211E), r, c); drawCircle(face, r - 5.dp.toPx(), c); drawCircle(Color(0xFF57524A), r - 5.5.dp.toPx(), c, style = Stroke(1.dp.toPx()))
            value?.let { v -> rotate(-140f + 280f * v.coerceIn(0f, 1f), c) { drawRect(Color(0xFFF6F3EB), Offset(r - 1.25.dp.toPx(), 3.dp.toPx()), Size(2.5.dp.toPx(), r * 0.72f)) } }
        }
    })
}

/** The computer's volume, asked for once when the knob appears; null until it answers. */
@Composable
internal fun rememberVolume(): Float? {
    val link by Core.repo.link.collectAsState()
    var v by remember(link) { mutableStateOf<Float?>(null) }
    val ops by link.ops.collectAsState()
    LaunchedEffect(link, ops) { if ("toolSound" in ops && link.open) v = runCatching { (link.call("toolSound")["master"] as? kotlinx.serialization.json.JsonPrimitive)?.content?.toFloatOrNull() }.getOrNull() }
    return v
}

// MARK: Square keys

/** A square key's face. [first] and [last] in its bank get the round corners; neighbors share a line. */
internal fun Modifier.squareKey(k: Case, down: Boolean, first: Boolean = true, last: Boolean = true, on: Boolean = true): Modifier = drawWithCache {
    val r = 3.dp.toPx(); val line = 1.dp.toPx(); val a = if (first) r else 0f; val b = if (last) r else 0f
    fun shape(x: Rect) = androidx.compose.ui.graphics.Path().apply { addRoundRect(androidx.compose.ui.geometry.RoundRect(x, CornerRadius(a), CornerRadius(b), CornerRadius(b), CornerRadius(a))) }
    val all = Rect(Offset(if (first) 0f else -line, 0f), Offset(size.width, size.height)); val face = shape(all); val rim = shape(all.deflate(line / 2)); val thick = shape(all.translate(0f, 2.dp.toPx()))
    val fill = Brush.verticalGradient(listOf(k.keyTop, k.keyBottom)); val well = Brush.verticalGradient(0f to Color(0xB30E0D0B), 1f to Color.Transparent, endY = 5.dp.toPx())
    onDrawBehind {
        if (!on) { drawPath(face, k.recess); drawPath(rim, k.rim, style = Stroke(line)) }
        else if (down) { drawPath(face, k.down); drawPath(face, well); drawPath(rim, k.glassEdge, style = Stroke(line)) }
        else { drawPath(thick, k.thick); drawPath(face, fill); drawRect(Color.White.copy(alpha = if (k.lit == k.down) 0.08f else 0.9f), Offset(line, line), Size(size.width - 2 * line, line)); drawPath(rim, k.edge, style = Stroke(line)) }
    }
}

// MARK: The glass

/** Charcoal behind a thin lip, with a shadow inside its top edge. */
internal fun Modifier.glass(k: Case): Modifier = drawWithCache {
    val r = CornerRadius(6.dp.toPx()); val line = 1.dp.toPx(); val lip = Brush.verticalGradient(listOf(Color(0xCC000000), Color.Transparent), endY = 6.dp.toPx())
    onDrawBehind {
        drawRoundRect(k.light, Offset(0f, line), size, r); drawRoundRect(k.glass, cornerRadius = r); drawRoundRect(lip, cornerRadius = r)
        drawRoundRect(k.glassEdge, Offset(line / 2, line / 2), Size(size.width - line, size.height - line), r, style = Stroke(line))
    }
}

/** The recorder's paper, with the pulse on it. */
@Composable
internal fun Paper(h: HeartNow, modifier: Modifier, place: PulsePlace, open: (() -> Unit)?) {
    val k = case
    Box(modifier.clip(RoundedCornerShape(2.dp)).background(k.paper)) {
        PulseButton(h, Modifier.fillMaxWidth().fillMaxHeight().graphicsLayer(), place, open)
        Canvas(Modifier.matchParentSize()) { drawRect(Color(0x6623211E), style = Stroke(1.dp.toPx())) }
    }
}

/** "78", and beside it "bpm" over the word. */
@Composable
internal fun Bpm(h: HeartNow, size: Float, modifier: Modifier = Modifier) {
    val k = case; val small = MaterialTheme.typography.labelMedium.let { if (size > 40) it.copy(fontSize = 15.sp, lineHeight = 17.sp) else it.copy(lineHeight = 15.sp) }
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        Text(h.number?.toString() ?: "–", color = k.lit, style = TextStyle(fontFamily = Triage.palette.font, fontSize = size.sp, lineHeight = size.sp, letterSpacing = (-size * 0.026f).sp, fontFeatureSettings = "tnum"), maxLines = 1)
        Column {
            Text("bpm", color = k.litDim, style = small, maxLines = 1)
            Text(h.word.lowercase(), color = k.lit, style = small, fontWeight = FontWeight.Bold, maxLines = 1, softWrap = false)
        }
    }
}

/** The glass on every page but Home and Heart: the reading, and a short length of paper. */
@Composable
internal fun MiniGlass(h: HeartNow, modifier: Modifier, open: (() -> Unit)?) = Row(modifier.fillMaxWidth().height(60.dp).glass(case).let { m -> if (open == null) m else m.clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Open Heart", role = Role.Button, onClick = open) }.padding(start = 14.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
    Bpm(h, 34f)
    Paper(h, Modifier.weight(1f).height(44.dp), PulsePlace.Small, open)
}

/** 40 to 180 beats a minute, and the one orange thing in the whole theme. */
@Composable
internal fun Scale(h: HeartNow, modifier: Modifier) {
    val k = case; val m = rememberTextMeasurer(); val style = TextStyle(fontFamily = Triage.palette.font, fontSize = 11.sp, lineHeight = 13.sp, color = k.lit)
    val at by animateFloatAsState(((h.number ?: 40).toFloat()).coerceIn(40f, 180f), tween(600), label = "needle")
    Canvas(modifier.height(40.dp).clearAndSetSemantics {}) {
        val each = size.width / 140f; val top = 20.dp.toPx(); val line = 1.dp.toPx()
        // the words keep their size: at large text, or beside "150 working hard", only every other number has room
        val roomy = m.measure("180", style).size.width + 5.dp.toPx() <= 20 * each
        for (v in 40..180 step 5) {
            val big = v % 20 == 0; val x = (v - 40) * each
            drawRect(if (big) k.lit else k.litDim, Offset(x - line / 2, top), Size(line, (if (big) 14 else if (v % 10 == 0) 10 else 6).dp.toPx()))
            if (big && (roomy || v % 40 == 20)) { val t = m.measure("$v", style); drawText(t, topLeft = Offset((x - t.size.width / 2f).coerceAtMost(size.width + 10.dp.toPx() - t.size.width), top - t.size.height - 3.dp.toPx())) }
        }
        drawRect(k.needle, Offset((at - 40) * each - line, top - 6.dp.toPx()), Size(2 * line, 25.dp.toPx()))
    }
}

// MARK: Holes that count

/** [across] by [rows] holes, filled from the lower left; a part of a hole fills from its left. The first and the last touch the edges. */
@Composable
internal fun Holes(across: Int, rows: Int, filled: Float, modifier: Modifier, up: Boolean = true) {
    val k = case
    Canvas(modifier) {
        val twice = if (rows == 1 && size.width >= WIDE.toPx()) 2 else 1; val wide = across * twice; val all = filled * twice
        val pitch = size.width / (wide - 0.34f); val r = pitch * 0.33f
        for (i in 0 until wide * rows) {
            val col = i % wide; val row = if (up) rows - 1 - i / wide else i / wide
            val c = Offset(col * pitch + r, row * pitch + r); val f = (all - i).coerceIn(0f, 1f)
            if (f < 0.999f) { drawCircle(k.hole, r - 0.4.dp.toPx(), c); drawCircle(k.holeLine, r - 0.4.dp.toPx(), c, style = Stroke(0.8.dp.toPx())) }
            if (f >= 0.999f) drawCircle(k.full, r, c) else if (f > 0.02f) clipRect(c.x - r, c.y - r, c.x - r + 2 * r * f, c.y + r) { drawCircle(k.full, r, c) }
        }
    }
}

/** From here on a row has twice the holes, or they'd be as big as keys. */
private val WIDE = 560.dp

/** A row of twenty, a twentieth each; forty on a tablet. */
@Composable
internal fun HoleRow(fraction: Double, modifier: Modifier) = Box(modifier.fillMaxWidth().layout { m, c -> val w = c.maxWidth; val h = Math.round(w / (if (w >= WIDE.toPx()) 39.66f else 19.66f) * 0.66f); val p = m.measure(androidx.compose.ui.unit.Constraints.fixed(w, h)); layout(w, h) { p.place(0, 0) } }) {
    Holes(20, 1, (fraction * 20).toFloat(), Modifier.matchParentSize())
}

// MARK: Lines and names

/**
 * A group has a name with an ink line over it, and its rows under that. There are no cards. Where a page puts a name and
 * its rows separately, the rows find the name just above them and the line goes over both; rows with no name have the
 * line to themselves.
 */
internal class Heads {
    class Head { var at: LayoutCoordinates? = null; var from by mutableFloatStateOf(0f); var wide by mutableFloatStateOf(0f) }
    private val all = ArrayList<Head>()
    private var seen by mutableIntStateOf(0)
    fun add(h: Head) { all.add(h) }
    fun remove(h: Head) { all.remove(h) }
    fun placed(h: Head, c: LayoutCoordinates) { val new = h.at == null; h.at = c; if (new) seen++ }
    fun over(rows: LayoutCoordinates, d: Density): Boolean {
        if (seen == 0 || !rows.isAttached) return false
        val b = rows.positionInWindow()
        for (h in all) {
            val c = h.at?.takeIf { it.isAttached } ?: continue; val p = c.positionInWindow(); val gap = b.y - (p.y + c.size.height)
            if (gap < -2 || gap > with(d) { 26.dp.toPx() } || p.x > b.x + rows.size.width || p.x + c.size.width < b.x) continue
            h.from = b.x - p.x; h.wide = rows.size.width.toFloat(); return true
        }
        return false
    }
}
internal val LocalHeads = staticCompositionLocalOf { Heads() }
/** Inside the AI question's groups a card is a piece of paper. */
internal val LocalRoll = compositionLocalOf { false }

/** "What's driving it" as "what's driving it"; a name that belongs to someone keeps its capital. */
internal fun small(s: String): String {
    val w = s.split(' ')
    if (w.first() in setOf("What", "What's", "Get", "Why", "How", "The", "More", "Ask", "On", "In", "About", "Other", "Places", "Find")) return s.replaceFirstChar { it.lowercase() }
    val name = w.first().drop(1).any { it.isUpperCase() } || w.first() in setOf("Triage", "Windows", "Android", "Docker", "Wi-Fi") || w.getOrNull(1)?.firstOrNull()?.isUpperCase() == true && w.getOrNull(1) != "Trash" || '.' in s || '/' in s
    return if (name) s else s.replaceFirstChar { it.lowercase() }
}

@Composable
internal fun UlmLabel(text: String, modifier: Modifier) {
    val all = LocalHeads.current; val h = remember { Heads.Head() }; val p = Triage.palette
    DisposableEffect(all, h) { all.add(h); onDispose { all.remove(h) } }
    Text(small(text), modifier.onGloballyPositioned { all.placed(h, it) }.drawBehind { if (h.wide > 0) drawRect(p.text, Offset(h.from, 0f), Size(h.wide, 1.dp.toPx())) }.padding(top = 9.dp).semantics { heading(); contentDescription = text },
        color = p.text, style = MaterialTheme.typography.titleMedium)
}

/** Rows on the case itself: words begin at the same left line as everything else, so the inside of a page's card is let out by its padding. */
@Composable
internal fun Modifier.onCase(first: Boolean): Modifier {
    val all = LocalHeads.current; val p = Triage.palette; val d = androidx.compose.ui.platform.LocalDensity.current
    val me = remember { arrayOfNulls<LayoutCoordinates>(1) }
    return onGloballyPositioned { me[0] = it }.drawBehind { drawRect(p.bg); if (first && me[0]?.let { all.over(it, d) } != true) drawRect(p.text, size = Size(size.width, 1.dp.toPx())) }.letOut()
}
internal fun Modifier.letOut(by: Dp = 16.dp): Modifier = layout { m, c -> val x = by.roundToPx(); val q = m.measure(if (c.hasBoundedWidth) c.offset(horizontal = x * 2) else c); layout((q.width - 2 * x).coerceAtLeast(0), q.height) { q.place(-x, 0) } }

/** Paper lying on the case, for what a machine would have printed. */
internal fun Modifier.roll(k: Case, line: Color): Modifier = drawBehind {
    for (i in 1..3) drawRect(Color(0x0F23211E), Offset(-i.dp.toPx() / 2, i.dp.toPx()), Size(size.width + i.dp.toPx(), size.height))
    drawRect(k.paper); drawRect(line, style = Stroke(1.dp.toPx()))
}
/** Between rows. Where a row is let out to the screen's edge, its line still stops where the words do. */
@Composable
internal fun UlmHair(modifier: Modifier) {
    val c = Triage.palette.stroke; val me = remember { arrayOfNulls<LayoutCoordinates>(1) }
    Box(modifier.fillMaxWidth().height(1.dp).onGloballyPositioned { me[0] = it }.drawBehind {
        val at = me[0]?.takeIf { it.isAttached }; val margin = 16.dp.toPx()
        val x = at?.positionInRoot()?.x ?: 0f; val room = at?.findRootCoordinates()?.size?.width?.toFloat() ?: size.width
        val from = (margin - x).coerceIn(0f, margin); val to = size.width - (x + size.width - (room - margin)).coerceIn(0f, margin)
        drawRect(c, Offset(from, 0f), Size((to - from).coerceAtLeast(0f), size.height))
    })
}
internal fun DrawScope.hair(c: Color, y: Float, from: Float = 0f) = drawRect(c, Offset(from, y), Size(size.width - from, 1.dp.toPx()))
