package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.skin.Kit
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

// How 1995 put things on a screen: whole dots, square corners, and light from the upper left.

internal val Face = Color(0xFFC0C0C0)
internal val Shadow = Color(0xFF808080)
internal val Lit = Color(0xFFDFDFDF)
internal val Navy = Color(0xFF000080)
internal val Maroon = Color(0xFF800000)
internal val Trace = Color(0xFF00FF00)
private val Grid = Color(0xFF008000)
/** What the selection color turns into and back: white to navy, black to pale yellow. */
private val Reverse = Color(0xFFFFFF7F)

/** One era pixel in this screen's own dots. Every line, letter, and icon is drawn in these, so they all match. */
internal val Density.dot: Int get() = maxOf(1, density.roundToInt())
/** [n] era pixels, exactly. */
internal fun Density.dots(n: Int): Dp = (dot * n).toDp()

// MARK: Bevels

/** Two lines on each side, the outer one first. Where edges meet, the bottom and right win. */
internal enum class Bevel(val tl: Color, val br: Color, val tl2: Color?, val br2: Color?) {
    Window(Lit, Color.Black, Color.White, Shadow), Button(Color.White, Color.Black, Lit, Shadow), Pressed(Color.Black, Color.White, Shadow, Lit),
    Field(Shadow, Color.White, Color.Black, Lit), Status(Shadow, Color.White, null, null),
}

internal fun DrawScope.bevel(b: Bevel, fill: Color? = null, at: Offset = Offset.Zero, s: Size = size, top: Boolean = true, bottom: Boolean = true) {
    val u = dot.toFloat()
    if (fill != null) drawRect(fill, at, s)
    ring(b.tl, b.br, at, s, u, top, bottom)
    if (b.tl2 != null && b.br2 != null) {
        val t = if (top) u else 0f; val e = if (bottom) u else 0f
        ring(b.tl2, b.br2, at + Offset(u, t), Size(s.width - 2 * u, s.height - t - e), u, top, bottom)
    }
}

private fun DrawScope.ring(tl: Color, br: Color, at: Offset, s: Size, u: Float, top: Boolean, bottom: Boolean) {
    if (top) drawRect(tl, at, Size(s.width, u))
    drawRect(tl, at, Size(u, s.height))
    if (bottom) drawRect(br, at + Offset(0f, s.height - u), Size(s.width, u))
    drawRect(br, at + Offset(s.width - u, 0f), Size(u, s.height))
}

internal fun Modifier.bevel(b: Bevel, fill: Color? = Face) = drawBehind { bevel(b, fill) }

/** A white well with its rows inside the edge. [first], [last]: only these rows close it. */
internal fun Modifier.well(first: Boolean = true, last: Boolean = true, fill: Color = Color.White) = drawWithContent {
    val e = 2f * dot
    drawRect(fill)
    clipRect(e, if (first) e else 0f, size.width - e, size.height - if (last) e else 0f) { this@drawWithContent.drawContent() }
    bevel(Bevel.Field, null, top = first, bottom = last)
}

/** A group box's line: gray, with a white one a dot right and below. */
internal fun Modifier.etched() = drawBehind {
    val u = dot.toFloat(); val s = Size(size.width - u, size.height - u)
    frame(Color.White, Offset(u, u), s, u); frame(Shadow, Offset.Zero, s, u)
}

internal fun DrawScope.frame(c: Color, at: Offset, s: Size, u: Float) {
    drawRect(c, at, Size(s.width, u)); drawRect(c, at + Offset(0f, s.height - u), Size(s.width, u))
    drawRect(c, at, Size(u, s.height)); drawRect(c, at + Offset(s.width - u, 0f), Size(u, s.height))
}

/** The dotted box around what the keyboard is on, [inset] dots in. */
internal fun DrawScope.dotted(c: Color, inset: Int) {
    val u = dot; val a = inset * u; val r = size.width.toInt() - a - u; val b = size.height.toInt() - a - u
    var x = a; while (x <= r) { drawRect(c, Offset(x.toFloat(), a.toFloat()), Size(u.toFloat(), u.toFloat())); drawRect(c, Offset(x.toFloat(), b.toFloat()), Size(u.toFloat(), u.toFloat())); x += 2 * u }
    var y = a; while (y <= b) { drawRect(c, Offset(a.toFloat(), y.toFloat()), Size(u.toFloat(), u.toFloat())); drawRect(c, Offset(r.toFloat(), y.toFloat()), Size(u.toFloat(), u.toFloat())); y += 2 * u }
}

// MARK: Patterns, made once for each size of dot

private val tiles = HashMap<String, ShaderBrush>()
private fun tile(key: String, side: Int, draw: (Canvas, Paint) -> Unit) = tiles.getOrPut(key) {
    val b = ImageBitmap(side, side); draw(Canvas(b), Paint().apply { isAntiAlias = false }); ShaderBrush(ImageShader(b, TileMode.Repeated, TileMode.Repeated))
}
private fun Canvas.dot(x: Int, y: Int, u: Int, p: Paint) = drawRect(x.toFloat() * u, y.toFloat() * u, (x + 1f) * u, (y + 1f) * u, p)

/** One dot white, one gray: what's on, and the empty part of a scroll bar. */
internal fun dither(u: Int) = tile("dither$u", 2 * u) { c, p ->
    p.color = Face; c.drawRect(0f, 0f, 2f * u, 2f * u, p); p.color = Color.White; c.dot(0, 0, u, p); c.dot(1, 1, u, p)
}

/** The scope's paper: a dotted line every [step] dots. */
private fun paper(u: Int, step: Int) = tile("paper$u.$step", step * u) { c, p ->
    p.color = Color.Black; c.drawRect(0f, 0f, step.toFloat() * u, step.toFloat() * u, p); p.color = Grid
    for (i in 0 until step step 2) { c.dot(step - 1, i, u, p); c.dot(i, step - 1, u, p) }
}

/** The black well the pulse runs in. [grid]: dots between its lines, 0 for none. */
internal fun Modifier.scope(grid: Int, sunk: Boolean = true) = drawBehind {
    if (grid > 0) drawRect(paper(dot, grid)) else drawRect(Color.Black)
    if (sunk) bevel(Bevel.Field)
}

// MARK: Little drawings, a letter for each dot

internal fun DrawScope.art(rows: List<String>, n: Float, at: Offset, ink: (Char) -> Color?) {
    rows.forEachIndexed { y, row ->
        var x = 0
        while (x < row.length) {
            var e = x + 1; while (e < row.length && row[e] == row[x]) e++
            ink(row[x])?.let { drawRect(it, at + Offset(x * n, y * n), Size((e - x) * n, n)) }
            x = e
        }
    }
}

internal object Pic {
    val right = listOf("B...", "BB..", "BBB.", "BBBB", "BBB.", "BB..", "B...")
    val down = listOf("BBBBBBB", ".BBBBB.", "..BBB..", "...B...")
    val up = down.reversed()
    val tick = listOf("......B", ".....BB", "B...BBB", "BB.BBB.", "BBBBB..", ".BBB...", "..B....")
    val cross = listOf("BB....BB", ".BB..BB.", "..BBBB..", "...BB...", "..BBBB..", ".BB..BB.", "BB....BB")
    val radio = listOf("....SSSS....", "..SSBBBBSS..", ".SBBwwwwBBH.", ".SBwwwwwwLH.", "SBwwwwwwwwLH", "SBwwwwwwwwLH", "SBwwwwwwwwLH", "SBwwwwwwwwLH", ".SBwwwwwwLH.", ".SLLwwwwLLH.", "..HHLLLLHH..", "....HHHH....")
    val radioDot = listOf(".BB.", "BBBB", "BBBB", ".BB.")
    val glass = listOf("BBBBBBBBBBB", ".BwwwwwwwB.", ".BBBBBBBBB.", ".BwwwwwwwB.", ".BwswswswB.", ".BwwswswwB.", "..BwwswwB..", "...BwswB...", "...BwwwB...", "..BwwswwB..", ".BwwwwwwwB.", ".BwwwswwwB.", ".BwswswswB.", ".BBBBBBBBB.", ".BwwwwwwwB.", "BBBBBBBBBBB")
    val glassOver = glass.reversed()
    fun ink(c: Char): Color? = when (c) { 'B' -> Color.Black; 'w' -> Color.White; 'S' -> Shadow; 'L' -> Lit; 'H' -> Color.White; 's' -> Color(0xFF008080); else -> null }
}

/** One of [Pic]'s, as big as fits in whole dots. [n]: how many era pixels one letter is. */
@Composable
internal fun Glyph(rows: List<String>, modifier: Modifier = Modifier, ink: Color = Color.Black, n: Int = 2) {
    val d = androidx.compose.ui.platform.LocalDensity.current
    val w = rows[0].length; val h = rows.size
    Box(modifier.size(d.dots(w * n), d.dots(h * n)).drawBehind {
        val k = maxOf(1, minOf(dot * n, (size.width / w).toInt(), (size.height / h).toInt())).toFloat()
        art(rows, k, Offset(((size.width - w * k) / 2).toInt().toFloat(), ((size.height - h * k) / 2).toInt().toFloat())) { if (it == 'B') ink else Pic.ink(it) }
    })
}

/** A kit icon in whole dots, never smoothed: the 32 or the 16 drawing, whichever lands nearest [size] with dots nearest the screen's own. */
internal fun DrawScope.icon(name: String, gray: Boolean = false): Boolean {
    val big = Kit.picture("win95", "icons/$name.png") ?: return false
    val small = Kit.picture("win95", "icons/$name-s.png")
    val room = size.minDimension; val u = dot
    var pick = big; var times = 0; var least = Float.MAX_VALUE
    for (b in listOfNotNull(big, small)) for (n in 1..u + 2) {
        val side = b.width * n; if (side > room * 1.16f) break
        val cost = abs(side - room) / room + 0.15f * abs(n - u)
        if (cost < least) { least = cost; pick = b; times = n }
    }
    val w = if (times > 0) pick.width * times else room.toInt(); val h = if (times > 0) pick.height * times else room.toInt()
    if (w > 0 && h > 0) drawImage(pick, dstOffset = IntOffset(((size.width - w) / 2).roundToInt(), ((size.height - h) / 2).roundToInt()), dstSize = IntSize(w, h), alpha = if (gray) 0.45f else 1f, filterQuality = FilterQuality.None)
    return true
}

// MARK: Pressing

/** A pressed row turns its colors around, the way a selection did; the keyboard's place is a dotted box. */
internal object Turned : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = Place(interactionSource)
    override fun equals(other: Any?) = other === this
    override fun hashCode() = 95

    private class Place(private val from: InteractionSource) : Modifier.Node(), DrawModifierNode {
        private var down = 0; private var focus = 0
        override fun onAttach() {
            coroutineScope.launch {
                from.interactions.collect {
                    when (it) {
                        is PressInteraction.Press -> down++; is PressInteraction.Release, is PressInteraction.Cancel -> down--
                        is FocusInteraction.Focus -> focus++; is FocusInteraction.Unfocus -> focus--
                    }
                    invalidateDraw()
                }
            }
        }
        override fun ContentDrawScope.draw() {
            drawContent()
            if (down > 0) drawRect(Reverse, blendMode = BlendMode.Difference)
            else if (focus > 0) dotted(Color.Black, 1)
        }
    }
}

// MARK: Type

/**
 * The bitmap letters, only ever at a whole number of dots: [ep] is the size the design asks for, and this finds the drawn
 * size nearest to it, following the phone's text size. [most] holds that back where words must fit side by side.
 */
internal fun Density.letters(ep: Int, bold: Boolean = false, most: Float = 9f, fixed: Boolean = false): TextStyle {
    val want = ep * density * minOf(fontScale, most); val drawn = if (fixed) FixedSizes else Sizes; val top = drawn.last()
    var size = drawn[0]; var n = dot; var least = Float.MAX_VALUE
    for (k in dot..dot + 4) {
        if (k > dot && want < top * (k - 1) * 1.1f) break
        for (s in drawn) { val off = abs(s * k - want); if (off < least) { least = off; size = s; n = k } }
    }
    val line = if (fixed) (if (size == 13) 16 else 22) else Lines[Sizes.indexOf(size)]
    return TextStyle(fontFamily = Kit.family((if (fixed) "Triage Fixed " else "Triage Dialog ") + size), fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal,
        fontSize = (size * n).toFloat().toSp(), lineHeight = (line.toFloat() / size).em, letterSpacing = 0.sp)
}
private val Sizes = listOf(11, 13, 16, 19, 24)
private val Lines = listOf(13, 16, 20, 24, 29)
private val FixedSizes = listOf(13, 16)
