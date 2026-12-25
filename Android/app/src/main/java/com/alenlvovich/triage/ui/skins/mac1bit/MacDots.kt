package com.alenlvovich.triage.ui.skins.mac1bit

import android.graphics.Bitmap
import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch

// One bit. Everything is black or white, in whole dots of [Dot.px] device pixels. Gray is always one of the patterns.

/** One dot of the paper. [px] is whole, so nothing is ever drawn between dots; [dp] is the same for layout. */
internal class Dot(val px: Int, val dp: Float) {
    companion object {
        /** About a dot and a half to a dp, so 240 to 320 fit across a phone. Larger text makes the dot itself larger. */
        fun of(density: Float, fontScale: Float, widthPx: Float): Dot {
            val plain = minOf(Math.round(density * 1.45f), (widthPx / 240).toInt()).coerceAtLeast(1)
            val px = minOf(Math.round(plain * fontScale), maxOf(plain, (widthPx / 150).toInt())).coerceAtLeast(1)
            return Dot(px, px / density)
        }
    }
}
internal val LocalDot = staticCompositionLocalOf { Dot(3, 1.5f) }

/** This many dots. */
internal val Int.d: Dp @Composable @ReadOnlyComposable get() = (this * LocalDot.current.dp).dp

internal val Ink = Color.Black
internal val Paper = Color.White

/** The patterns, rows top to bottom, 1 is ink. */
internal enum class Fill(vararg val rows: String) {
    Medium("10", "01"), Light("1000", "0010"), Dark("0111", "1101"), Slanted("0001", "0010", "0100", "1000"), Across("10"), Down("1", "0"),
}

private val brushes = HashMap<Pair<Any, Int>, ShaderBrush>()
private fun tile(key: Any, px: Int, w: Int, h: Int, at: (Int, Int) -> Int): ShaderBrush = synchronized(brushes) {
    brushes.getOrPut(key to px) {
        val b = Bitmap.createBitmap(w * px, h * px, Bitmap.Config.ARGB_8888)
        b.setPixels(IntArray(w * px * h * px) { i -> at(i % (w * px) / px, i / (w * px) / px) }, 0, w * px, 0, 0, w * px, h * px)
        ShaderBrush(ImageShader(b.asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
    }
}
private const val BLACK = 0xFF000000.toInt(); private const val WHITE = 0xFFFFFFFF.toInt()
internal fun Fill.brush(px: Int): ShaderBrush = tile(this, px, rows[0].length, rows.size) { x, y -> if (rows[y][x] == '1') BLACK else WHITE }

/** The pulse's paper: a dot every 6, and a dotted line every fifth step both ways. */
internal fun paper(px: Int): ShaderBrush = tile("paper", px, 30, 30) { x, y ->
    val ink = if (y == 0) x % 2 == 0 else if (x == 0) y % 2 == 0 else x % 6 == 0 && y % 6 == 0
    if (ink) BLACK else WHITE
}

internal fun DrawScope.box(u: Float, x: Float, y: Float, w: Float, h: Float, c: Color = Ink) = drawRect(c, Offset(x * u, y * u), Size(w * u, h * u))

/** A frame of [n] dots just inside the edge, over white. */
internal fun DrawScope.frame(u: Float, n: Int = 1, fill: Color? = Paper, at: Offset = Offset.Zero, s: Size = size) {
    val t = n * u
    drawRect(Ink, at, s)
    drawRect(fill ?: Paper, at + Offset(t, t), Size(s.width - 2 * t, s.height - 2 * t))
}

/** A block whose corners step in by whole dots, row by row: 3, 1, 1 for a button. */
internal fun DrawScope.stepped(u: Float, steps: IntArray, c: Color, inset: Int = 0) {
    val w = size.width - 2 * inset * u; val h = size.height - 2 * inset * u; val o = inset * u
    steps.forEachIndexed { i, s ->
        drawRect(c, Offset(o + s * u, o + i * u), Size(w - 2 * s * u, u)); drawRect(c, Offset(o + s * u, o + h - (i + 1) * u), Size(w - 2 * s * u, u))
    }
    drawRect(c, Offset(o, o + steps.size * u), Size(w, h - 2 * steps.size * u))
}
private val Corner = intArrayOf(3, 1, 1)
private val RingOut = intArrayOf(5, 3, 2, 1, 1)

/** A button's face: a one-dot line with stepped corners, all black when pressed, dotted when it's not available. */
internal fun DrawScope.face(px: Int, down: Boolean, on: Boolean) {
    val u = px.toFloat()
    if (!on) { stepped(u, Corner, Paper); dotted(px, 3f); return }
    stepped(u, Corner, Ink)
    if (!down) {
        // the inside, one dot in, keeping the corner's own dots
        val w = size.width / u; val h = size.height / u
        box(u, 3f, 1f, w - 6, 1f, Paper); box(u, 3f, h - 2, w - 6, 1f, Paper)
        box(u, 2f, 2f, w - 4, 1f, Paper); box(u, 2f, h - 3, w - 4, 1f, Paper)
        box(u, 1f, 3f, w - 2, h - 6, Paper)
    }
}
/** The three-dot ring around a question's likely answer. Draw it four dots outside the button. */
internal fun DrawScope.ring(px: Int) { stepped(px.toFloat(), RingOut, Ink); stepped(px.toFloat(), Corner, Paper, 3) }

/** A dotted frame: not available. */
internal fun DrawScope.dotted(px: Int, corner: Float = 0f) {
    val u = px.toFloat(); val c = corner * u
    drawRect(Fill.Across.brush(px), Offset(c, 0f), Size(size.width - 2 * c, u)); drawRect(Fill.Across.brush(px), Offset(c, size.height - u), Size(size.width - 2 * c, u))
    drawRect(Fill.Down.brush(px), Offset(0f, c), Size(u, size.height - 2 * c)); drawRect(Fill.Down.brush(px), Offset(size.width - u, c), Size(u, size.height - 2 * c))
}

/** White, with a line of [n] dots around it. */
@Composable
internal fun Modifier.framed(n: Int = 1): Modifier { val u = LocalDot.current.px.toFloat(); return drawBehind { frame(u, n) } }

/** The same with its hard shadow, one dot right and down. It's drawn outside, so leave it a dot of room. */
@Composable
internal fun Modifier.raised(down: Boolean = false): Modifier {
    val u = LocalDot.current.px.toFloat()
    return drawBehind { if (down) drawRect(Ink, Offset(u, u), size) else { drawRect(Ink, Offset(u, u), size); frame(u) } }
}

/** A question's frame: one black, one white, two black. */
@Composable
internal fun Modifier.slip(): Modifier {
    val u = LocalDot.current.px.toFloat()
    return drawBehind { frame(u); frame(u, 2, at = Offset(2 * u, 2 * u), s = Size(size.width - 4 * u, size.height - 4 * u)) }
}

@Composable
internal fun Modifier.filled(f: Fill): Modifier { val px = LocalDot.current.px; return drawBehind { drawRect(f.brush(px)) } }

/** Black lines along the top and the bottom. */
@Composable
internal fun Modifier.ruled(top: Boolean = true, bottom: Boolean = true): Modifier {
    val u = LocalDot.current.px.toFloat()
    return drawWithContent { drawContent(); if (top) drawRect(Ink, size = Size(size.width, u)); if (bottom) drawRect(Ink, Offset(0f, size.height - u), Size(size.width, u)) }
}

/** Nine dots by five, in the middle of its room. */
internal fun DrawScope.arrow(u: Float, way: String, c: Color) {
    val flat = way == "down" || way == "up"
    val x = Math.round((size.width / u - (if (flat) 9 else 5)) / 2).toFloat(); val y = Math.round((size.height / u - (if (flat) 5 else 9)) / 2).toFloat()
    for (i in 0..4) { val k = if (way == "up") 4 - i else i; if (flat) box(u, x + i, y + (if (way == "up") 4 - i else i), 9f - 2 * i, 1f, c) else box(u, x + k, y + k, 1f, 9f - 2 * k, c) }
}

/** White to black and back, for an icon on a black ground. */
internal val Flip = ColorFilter.colorMatrix(ColorMatrix(floatArrayOf(-1f, 0f, 0f, 0f, 255f, 0f, -1f, 0f, 0f, 255f, 0f, 0f, -1f, 0f, 255f, 0f, 0f, 0f, 1f, 0f)))

/** Anything pressed turns inside out; the keyboard's place is a frame of two dots. */
internal class Invert(private val px: Int) : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = Node(interactionSource, px)
    override fun equals(other: Any?) = other is Invert && other.px == px
    override fun hashCode() = px

    private class Node(private val from: InteractionSource, private val px: Int) : Modifier.Node(), DrawModifierNode {
        private var down = false; private var focus = false
        override fun onAttach() {
            coroutineScope.launch {
                from.interactions.collect {
                    when (it) {
                        is PressInteraction.Press -> down = true
                        is PressInteraction.Release, is PressInteraction.Cancel -> down = false
                        is FocusInteraction.Focus -> focus = true
                        is FocusInteraction.Unfocus -> focus = false
                        else -> return@collect
                    }
                    invalidateDraw()
                }
            }
        }
        override fun ContentDrawScope.draw() {
            drawContent()
            if (down) drawRect(Color.White, blendMode = BlendMode.Difference)
            if (focus) drawRect(Ink, Offset(px.toFloat(), px.toFloat()), Size(size.width - 2 * px, size.height - 2 * px), style = androidx.compose.ui.graphics.drawscope.Stroke(2f * px))
        }
    }
}

// Pages every theme shares have grays, colors, and soft edges in them. On this screen they come out the way a one-bit
// Mac showed a photo: an ordered dither. The page is drawn once, a 4 by 4 threshold is added, and what isn't white is black.
private val Order = intArrayOf(0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5)
private fun threshold(px: Int) = tile("order", px, 4, 4) { x, y -> val v = ((Order[y * 4 + x] + 0.5f) / 16 * 247).toInt(); BLACK or (v shl 16) or (v shl 8) or v }
private val Hard = Paint().apply {
    val k = 40f; val o = -k * 0.975f * 255
    colorFilter = ColorFilter.colorMatrix(ColorMatrix(FloatArray(20).also { m -> for (r in 0..2) { m[r * 5] = k * 0.299f; m[r * 5 + 1] = k * 0.587f; m[r * 5 + 2] = k * 0.114f; m[r * 5 + 4] = o }; m[18] = 1f }))
}

@Composable
internal fun Modifier.oneBit(): Modifier {
    val px = LocalDot.current.px
    return drawWithContent {
        drawIntoCanvas { c ->
            c.saveLayer(Rect(Offset.Zero, size), Hard)
            drawRect(Paper)
            drawContent()
            drawRect(threshold(px), blendMode = BlendMode.Plus)
            c.restore()
        }
    }
}
