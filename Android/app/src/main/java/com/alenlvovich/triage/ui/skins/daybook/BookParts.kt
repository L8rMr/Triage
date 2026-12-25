package com.alenlvovich.triage.ui.skins.daybook

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.Paint
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.progressSemantics
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import com.alenlvovich.triage.ui.components.ButtonKind
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LevelSpec
import com.alenlvovich.triage.ui.skin.NeedSpec
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/** A color only this theme has. */
internal fun ink(name: String, p: Palette) = Kit.theme("daybook")?.color(name, p.dark) ?: p.text
/** The one persimmon button's fill and words, or the color picked in Settings › Appearance. */
@Composable
internal fun mainInk(): Pair<Color, Color> { val p = Triage.palette; val c = MaterialTheme.colorScheme; return if (c.primary == p.accent) p.warn to p.onWarn else c.primary to c.onPrimary }

/** Inside an AI question, where a card is a slip of paper. */
internal val LocalAsked = staticCompositionLocalOf { false }

private fun CacheDrawScope.tile(side: Dp, draw: (androidx.compose.ui.graphics.Canvas, Paint, Float) -> Unit): Brush {
    val n = side.roundToPx().coerceAtLeast(1); val b = ImageBitmap(n, n)
    draw(androidx.compose.ui.graphics.Canvas(b), Paint(), n / side.value)
    return ShaderBrush(ImageShader(b, TileMode.Repeated, TileMode.Repeated))
}
/** The page: dots every 20, drawn once and repeated. */
@Composable
internal fun Modifier.paper(): Modifier {
    val p = Triage.palette; val dot = ink("dot", p)
    return background(p.bg).drawWithCache { val dots = tile(20.dp) { c, q, d -> q.color = dot; q.isAntiAlias = true; c.drawCircle(Offset(15 * d, 10 * d), 0.95f * d, q) }; onDrawBehind { drawRect(dots) } }
}
/** Cover cloth: light threads across, dark ones down. */
@Composable
internal fun Modifier.cloth(): Modifier = background(ink("cover", Triage.palette)).drawWithCache {
    val weave = tile(6.dp) { c, q, d ->
        q.color = Color.White.copy(alpha = 0.05f); for (y in listOf(0, 2, 4)) c.drawRect(0f, y * d, 6 * d, (y + 1) * d, q)
        q.color = Color.Black.copy(alpha = 0.09f); for (x in listOf(0, 3)) c.drawRect(x * d, 0f, (x + 1) * d, 6 * d, q)
    }
    onDrawBehind { drawRect(weave) }
}
/** A slip of paper with its hair of shadow. */
@Composable
internal fun Modifier.slip(r: Float = 6f, edge: Color = Triage.palette.line): Modifier {
    val p = Triage.palette; val shade = ink("shadow", p).copy(alpha = 0.2f); val shape = RoundedCornerShape(r.dp)
    return drawBehind { drawRoundRect(shade, Offset(0f, 1.dp.toPx()), size, CornerRadius(r.dp.toPx())) }.clip(shape).background(p.card).border(1.2.dp, edge, shape)
}
/** Wider than its place by 16 on both sides, which is what's inside a page's card already. */
internal fun Modifier.letOut(by: Dp = 16.dp): Modifier = layout { m, c -> val x = by.roundToPx(); val q = m.measure(if (c.hasBoundedWidth) c.offset(horizontal = x * 2) else c); layout((q.width - 2 * x).coerceAtLeast(0), q.height) { q.place(-x, 0) } }

@Composable
internal fun Rule(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(Triage.palette.line))

/** The foot of the page: round corners and the edges of the pages underneath, over the cloth. */
@Composable
internal fun PageFoot(modifier: Modifier = Modifier) {
    val p = Triage.palette; val cover = ink("cover", p); val under = ink("under", p); val edge = p.edge
    Box(modifier.fillMaxWidth().height(28.dp).drawWithCache {
        val w = size.width; val r = 16.dp.toPx(); val foot = size.height - 4.dp.toPx()
        // up the right corner, along the bottom, and up the left: the inner edge of a strip, walked backwards
        fun Path.back(y: Float) { lineTo(w, y - r); arcTo(Rect(w - 2 * r, y - 2 * r, w, y), 0f, 90f, false); lineTo(r, y); arcTo(Rect(0f, y - 2 * r, 2 * r, y), 90f, 90f, false); close() }
        fun strip(outer: Float, inner: Float) = Path().apply {
            val y = foot + outer.dp.toPx()
            moveTo(0f, y - r); arcTo(Rect(0f, y - 2 * r, 2 * r, y), 180f, -90f, false); lineTo(w - r, y); arcTo(Rect(w - 2 * r, y - 2 * r, w, y), 90f, -90f, false); back(foot + inner.dp.toPx())
        }
        val cloth = Path().apply { moveTo(0f, size.height); lineTo(w, size.height); back(foot + 4.dp.toPx()) }
        val pages = listOf(strip(4f, 3f) to under, strip(3f, 2f) to edge, strip(2f, 0f) to under)
        onDrawBehind { drawPath(cloth, cover); for ((path, c) in pages) drawPath(path, c) }
    })
}

// MARK: Tape

internal enum class Washi { Plain, Dots, Grid, Stripe }

/** A strip of tape with its cut ends, behind whatever it's on. Only the tape tilts. */
@Composable
internal fun Modifier.tape(color: String, pattern: Washi, tilt: Float): Modifier {
    val p = Triage.palette; val ground = ink(color, p).copy(alpha = 0.93f)
    val light = Color.White.copy(alpha = if (p.dark) 0.07f else when (pattern) { Washi.Dots -> 0.55f; Washi.Grid -> 0.42f; Washi.Stripe -> 0.34f; Washi.Plain -> 0.2f })
    return drawWithCache {
        val w = size.width; val h = size.height; val d = 1.dp.toPx()
        val n = maxOf(4, (h / d / 3).toInt() / 2 * 2); val step = h / n; val tooth = minOf(3 * d, w / 4)
        val cut = Path().apply {
            moveTo(0f, 0f); for (i in 1..n) lineTo(if (i % 2 == 1) tooth else 0f, step * i)
            lineTo(w, h); for (i in 1..n) lineTo(w - if (i % 2 == 1) tooth else 0f, h - step * i); close()
        }
        val print = Path().apply {
            when (pattern) {
                Washi.Plain -> {}
                Washi.Dots -> { var y = 5 * d; while (y < h + 2 * d) { var x = 5 * d; while (x < w) { addOval(Rect(Offset(x, y), 1.6f * d)); x += 10 * d }; y += 10 * d } }
                Washi.Grid -> { var x = 0f; while (x < w) { addRect(Rect(x, 0f, x + d, h)); x += 8 * d }; var y = 0f; while (y < h) { addRect(Rect(0f, y, w, y + d)); y += 8 * d } }
                Washi.Stripe -> { var x = -h; while (x < w + 10 * d) { val s = h * 0.47f; moveTo(x, h); lineTo(x + s, 0f); lineTo(x + s + 3.5f * d, 0f); lineTo(x + 3.5f * d, h); close(); x += 10 * d } }
            }
        }
        // the print is trimmed to the tape once, here, so drawing it needs no clip
        val ink = if (pattern == Washi.Plain) null else Path.combine(PathOperation.Intersect, cut, print)
        val sheen = Brush.verticalGradient(listOf(light, Color.Transparent))
        onDrawBehind { rotate(tilt) { drawPath(cut, ground); if (ink == null) drawPath(cut, sheen) else drawPath(ink, light) } }
    }
}
private val known = mapOf("Pinned" to ("tapeHome" to Washi.Plain), "Make room" to ("tapeSpace" to Washi.Dots), "Speed up" to ("tapeApps" to Washi.Grid), "Files and PDFs" to ("tapeFiles" to Washi.Stripe), "This computer" to ("tapeTools" to Washi.Stripe),
    "At a glance" to ("tapeSpace" to Washi.Dots), "Last 24 hours" to ("tapeTools" to Washi.Grid), "What Triage can see in it" to ("tapeHome" to Washi.Stripe), "The exact command" to ("tapeSettings" to Washi.Grid), "The exact commands" to ("tapeSettings" to Washi.Grid),
    "What's driving it" to ("tapeHeart" to Washi.Stripe), "Needs you" to ("tapeHome" to Washi.Stripe))
private val rolls = listOf("tapeHome", "tapeApps", "tapeFiles", "tapeSpace", "tapeTools", "tapePinned")

/** A name on a strip of washi. The same name always gets the same tape. */
@Composable
internal fun Taped(text: String, modifier: Modifier = Modifier) {
    val n = text.sumOf { it.code }
    val (color, pattern) = known[text] ?: (rolls[n % rolls.size] to Washi.entries[n / 7 % 4])
    Box(modifier) {
        Text(text, Modifier.tape(color, pattern, if (n % 2 == 0) -0.6f else 0.5f).semantics { heading() }.heightIn(min = 24.dp).padding(start = 14.dp, end = 16.dp, top = 2.dp, bottom = 2.dp), style = MaterialTheme.typography.titleSmall, color = Triage.palette.text)
    }
}

/** A paper sticker with its white edge. */
@Composable
internal fun Sticker(name: String, size: Dp, tilt: Float, modifier: Modifier = Modifier) = Art("daybook", "art/sticker-$name.png", modifier.size(size).rotate(tilt))

/** Pressed flowers standing at the foot of a page. */
@Composable
internal fun Pressed(modifier: Modifier = Modifier) = Row(modifier.fillMaxWidth(), Arrangement.spacedBy(2.dp, Alignment.CenterHorizontally), Alignment.Bottom) {
    Art("daybook", "art/cosmos.png", Modifier.size(55.8.dp, 146.8.dp)); Art("daybook", "art/olive.png", Modifier.size(33.5.dp, 128.2.dp)); Art("daybook", "art/primrose.png", Modifier.size(48.8.dp, 56.5.dp))
}

/** Where you are in the book. Flat color, darker at its edges: a gradient of four colors here stopped the test phone's drawing for good. */
internal fun DrawScope.ribbon(p: Palette, at: Offset, w: Float, h: Float) {
    val tail = Path().apply { moveTo(at.x, at.y); lineTo(at.x + w, at.y); lineTo(at.x + w, at.y + h); lineTo(at.x + w / 2, at.y + h - w * 0.55f); lineTo(at.x, at.y + h); close() }
    val edge = ink("ribbonEdge", p); val side = w / 6; val long = h - side * 1.1f
    drawPath(tail, ink("ribbon", p))
    drawRect(edge, at, Size(side, long)); drawRect(edge, Offset(at.x + w - side, at.y), Size(side, long))
}

// MARK: Levels

/** A row of circles colored in, the last one part filled, with a pen mark where Triage speaks up. */
@Composable
internal fun Circles(fraction: Double, modifier: Modifier = Modifier, stress: Double = 0.0, mark: Double? = null, from: Double = 0.0) {
    val p = Triage.palette; val on = if (stress >= 0.6) p.warn else ink("pulse", p); val edge = p.edge; val pen = p.secondary
    Canvas(modifier.fillMaxWidth().height(14.dp)) {
        val d = 1.dp.toPx(); val n = maxOf(5, (size.width / d / 12).toInt()); val step = size.width / n; val r = minOf(4.4f * d, step * 0.4f); val y = size.height / 2
        val full = fraction.coerceIn(0.0, 1.0) * n; val start = from.coerceIn(0.0, 1.0) * n
        for (i in 0 until n) {
            val c = Offset(step * (i + 0.5f), y); val part = (full - i).coerceIn(0.0, 1.0).toFloat(); val lit = part > 0 && i + 1 > start
            if (lit) clipRect(c.x - r, c.y - r, c.x - r + 2 * r * part, c.y + r) { drawCircle(on, r, c) }
            drawCircle(if (lit && part >= 1f) on else edge, r, c, style = Stroke(d))
        }
        mark?.let { k -> val x = (size.width * k).toFloat(); drawLine(pen, Offset(x, -d), Offset(x, size.height + d), 1.2f * d) }
    }
}
/** No telling how long: a few circles walk along the row. */
@Composable
internal fun BusyCircles(modifier: Modifier) {
    val at by rememberInfiniteTransition(label = "wait").animateFloat(0f, 1.25f, infiniteRepeatable(tween(1600, easing = LinearEasing)), label = "walk")
    Circles(at.toDouble(), modifier.progressSemantics(), from = (at - 0.25).coerceAtLeast(0.0))
}

/** Name, value, the arrow, a row of circles, and a rule under it all. */
@Composable
internal fun BookLevel(l: LevelSpec, modifier: Modifier) {
    val p = Triage.palette; val rule = p.line
    val press = l.open?.let { o -> Modifier.clickable(onClickLabel = "Open ${l.title}", role = Role.Button, onClick = o) } ?: Modifier
    Column(modifier.fillMaxWidth().then(press).semantics(mergeDescendants = true) {}.drawBehind { drawRect(rule, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }.padding(top = 9.dp, bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(l.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text(l.value, Modifier.weight(1f), style = MaterialTheme.typography.labelLarge, color = p.secondary, textAlign = TextAlign.End)
            if (l.open != null) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(16.dp), tint = p.text)
        }
        Circles(l.fraction, Modifier, l.stress, l.mark)
        l.note?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = if (l.stress >= 0.6) p.warn else p.secondary) }
    }
}

@Composable
internal fun BookNeed(n: NeedSpec, modifier: Modifier) {
    val p = Triage.palette; val rule = p.line
    Row(modifier.fillMaxWidth().drawBehind { drawRect(rule, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }.padding(bottom = 14.dp), Arrangement.spacedBy(14.dp)) {
        Icon(n.icon.vector, null, Modifier.size(26.dp), tint = n.tone.of(p), name = n.icon.name)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(n.title, style = MaterialTheme.typography.titleMedium, color = p.text)
            if (n.line.isNotEmpty()) Text(n.line, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            n.act?.let { a -> BookButton(ButtonSpec(if (n.main) ButtonKind.Main else ButtonKind.Other, true, true, Place.Page, n.run), Modifier.padding(top = 8.dp).widthIn(min = 180.dp)) { Text(a) } }
        }
    }
}

/** What Triage can see in a request, with an envelope stuck beside it. */
@Composable
internal fun BookFacts(rows: List<Pair<IconSpec, String>>, modifier: Modifier) {
    val p = Triage.palette; val room = LocalDensity.current.fontScale <= 1.15f
    Box(modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            rows.forEachIndexed { i, (icon, text) -> Row(Modifier.padding(end = if (room && i == 0) 72.dp else 0.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Icon(icon.vector, null, Modifier.size(22.dp), tint = p.text, name = icon.name); Text(text, style = MaterialTheme.typography.bodyMedium, color = p.text)
            } }
        }
        if (room) Sticker("env", 68.dp, 5f, Modifier.align(Alignment.TopEnd).offset(y = (-34).dp))
    }
}

/** One sticker, one line, one sentence. */
@Composable
internal fun BookEmpty(title: String, line: String?, modifier: Modifier) {
    val p = Triage.palette
    if (line == null) { Text(title, modifier.padding(horizontal = 16.dp, vertical = 14.dp), style = MaterialTheme.typography.bodyLarge, color = p.secondary); return }
    Row(modifier.fillMaxWidth().padding(16.dp), Arrangement.spacedBy(16.dp)) {
        Sticker("cup", 58.dp, -4f)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) { Text(title, style = MaterialTheme.typography.titleLarge, color = p.text); Text(line, style = MaterialTheme.typography.bodyMedium, color = p.secondary) }
    }
}

@Composable
internal fun BookNote(text: String, act: String?, modifier: Modifier, run: () -> Unit) {
    val p = Triage.palette
    Row(modifier.shadow(10.dp, RoundedCornerShape(6.dp)).slip().heightIn(min = 48.dp).padding(start = 16.dp, end = if (act == null) 16.dp else 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f, fill = false).padding(vertical = 12.dp), style = MaterialTheme.typography.titleSmall, color = p.text)
        if (act != null) TextButton(run) { Text(act) }
    }
}
