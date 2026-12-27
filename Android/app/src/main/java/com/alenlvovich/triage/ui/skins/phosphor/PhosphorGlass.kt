package com.alenlvovich.triage.ui.skins.phosphor

import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.rememberExtra
import kotlin.math.floor
import kotlinx.coroutines.launch

// The tube: one green in four strengths, cells ten wide, lines two thick, and what the glass itself does (glow, scan
// lines, reverse video). The theme has one scheme, so these don't change while it's worn.

private fun kit(k: String, or: Long) = Kit.theme("phosphor")?.color(k, true) ?: Color(or)
internal val Glass by lazy { kit("glass", 0xFF051009) }
/** Only for decoration: bar tracks and rules inside a box. */
internal val Quarter by lazy { kit("quarter", 0xFF1F6B40) }
/** Labels, notes, and box lines. */
internal val Half by lazy { kit("half", 0xFF36A864) }
internal val Normal by lazy { kit("normal", 0xFF5CE592) }
/** Answers: values, headings, keys, and the pulse. */
internal val Bold by lazy { kit("bold", 0xFFD2FFE1) }
private val Scan by lazy { kit("scanLine", 0x33030A06) }
private val Glow by lazy { kit("glowText", 0x4D5CE592) }

internal const val GLOW = "phosphor.glow"
internal const val SCAN = "phosphor.scan"

/** Something outside already draws the scan lines (the shell, or a dialog's own window). */
internal val LocalScanned = compositionLocalOf { false }
/** Inside a box that has its line already. */
internal val LocalBoxed = compositionLocalOf { false }
/** In the row of keys on top: an icon there is a key with an edge, [Lit] when something waits. */
internal enum class Keys { None, Plain, Lit }
internal val LocalKeys = compositionLocalOf { Keys.None }

/**
 * Everything is set on the cell. Letters are exactly ten dots wide on this screen's own pixels, and grow in the
 * terminal's three steps (10, 12, and 15) instead of by any amount. A window of its own (a dialog, a menu) starts again
 * from the phone's density, so it needs this around it too.
 */
@Composable
internal fun Cells(content: @Composable () -> Unit) {
    val d = LocalDensity.current
    val step = if (d.fontScale < 1.1f) 1f else if (d.fontScale < 1.35f) 1.2f else 1.5f
    val cell = 10 * step * d.density
    val glow = rememberExtra(GLOW)
    val plain = MaterialTheme.typography
    val type = remember(plain, glow, d.density, step) { plain.lit(if (glow) Shadow(Glow, blurRadius = 5 * d.density) else null, step < 1.5f) }
    CompositionLocalProvider(LocalDensity provides Density(d.density, step * floor(cell) / cell), LocalLabels provides remember { Labels() }) {
        MaterialTheme(typography = type) { CompositionLocalProvider(LocalIndication provides Reverse, content = content) }      // inside, or it brings its ripple back
    }
}

private fun Typography.lit(s: Shadow?, double: Boolean): Typography {
    // with the largest letters a headline stays the size it was: twice as big again, it would be a word a line
    fun TextStyle.g() = if (double || fontSize < 40.sp) copy(shadow = s) else copy(shadow = s, fontSize = (100 / 3f).sp, lineHeight = 32.sp)
    return copy(displayLarge.g(), displayMedium.g(), displaySmall.g(), headlineLarge.g(), headlineMedium.g(), headlineSmall.g(), titleLarge.g(), titleMedium.g(), titleSmall.g(),
        bodyLarge.g(), bodyMedium.g(), bodySmall.g(), labelLarge.g(), labelMedium.g(), labelSmall.g())
}

/** One row clear, one row dimmer, over everything the theme draws. A small tile, repeated by the GPU. */
internal fun Modifier.scanLines(on: Boolean): Modifier = if (!on) this else drawWithCache {
    val every = Math.round(2 * density).coerceAtLeast(2); val dark = (every / 2).coerceAtLeast(1)
    val tile = tile(1, every) { _, y -> if (y >= every - dark) Scan else null }
    onDrawWithContent { drawContent(); drawRect(tile) }
}

private fun tile(w: Int, h: Int, dot: (Int, Int) -> Color?): ShaderBrush {
    val b = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
    for (y in 0 until h) for (x in 0 until w) dot(x, y)?.let { b.setPixel(x, y, it.toArgb()) }
    return ShaderBrush(ImageShader(b.asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
}

/** A bar: filled in steps of half a cell, a checkerboard where it's empty. */
internal fun Modifier.bar(fraction: Float, fill: Color): Modifier = drawWithCache {
    val dot = Math.round(2 * density).coerceAtLeast(1)
    val empty = tile(dot * 2, dot * 2) { x, y -> if ((x < dot) == (y < dot)) Quarter else null }
    val half = 5.dp.toPx(); val on = (Math.round(size.width * fraction.coerceIn(0f, 1f) / half) * half).coerceAtMost(size.width)
    onDrawBehind { drawRect(empty, Offset(on, 0f), Size(size.width - on, size.height)); drawRect(fill, size = Size(on, size.height)) }
}

/** A line two thick, just inside the edges asked for. */
internal fun DrawScope.edges(c: Color, top: Boolean = true, bottom: Boolean = true, sides: Boolean = true, from: Float = 0f, cut: Pair<Float, Float>? = null) {
    val w = 2.dp.toPx(); val h = size.height
    if (top) {
        if (cut == null) drawRect(c, Offset(0f, from), Size(size.width, w))
        else { drawRect(c, Offset(0f, from), Size(cut.first.coerceAtLeast(0f), w)); if (cut.second < size.width) drawRect(c, Offset(cut.second, from), Size(size.width - cut.second, w)) }
    }
    if (bottom) drawRect(c, Offset(0f, h - w), Size(size.width, w))
    if (sides) { drawRect(c, Offset(0f, from), Size(w, h - from)); drawRect(c, Offset(size.width - w, from), Size(w, h - from)) }
}

internal fun Modifier.box(c: Color, fill: Color? = null): Modifier = drawBehind { fill?.let { drawRect(it) }; edges(c) }

// MARK: Reverse video

/** What you press or reach with a keyboard goes to reverse video, whatever is in it. */
internal object Reverse : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = Node(interactionSource)
    override fun hashCode() = 1987
    override fun equals(other: Any?) = other === this

    private class Node(val from: InteractionSource) : Modifier.Node(), DrawModifierNode {
        private var down = 0; private var focus = false
        override fun onAttach() {
            coroutineScope.launch {
                from.interactions.collect {
                    when (it) {
                        is PressInteraction.Press -> down++
                        is PressInteraction.Release, is PressInteraction.Cancel -> down = (down - 1).coerceAtLeast(0)
                        is FocusInteraction.Focus -> focus = true
                        is FocusInteraction.Unfocus -> focus = false
                    }
                    invalidateDraw()
                }
            }
        }
        override fun ContentDrawScope.draw() { drawContent(); if (down > 0 || focus) drawRect(Normal, blendMode = BlendMode.Difference) }
    }
}

// MARK: Titles on the line

/**
 * A group's name sits on the top line of the box under it. Pages place the two one after the other, so once both are
 * laid out the name moves down onto the line, and the line leaves room for it. A name with no box under it stays put.
 */
internal class Labels {
    class Name { var at: LayoutCoordinates? = null; var drop by mutableStateOf(0f); var slide by mutableStateOf(0f) }
    /** Counts names as they appear: a box that's on screen already looks again. */
    private var seen by mutableIntStateOf(0)
    fun placed(n: Name, c: LayoutCoordinates) { val new = n.at == null; n.at = c; if (new) seen++ }
    private val names = ArrayList<Name>()
    fun add(n: Name) { names.add(n) }
    fun remove(n: Name) { names.remove(n) }

    /** The name just over [box], brought down to its line; where the line should break, in the box's own pixels. */
    fun over(box: LayoutCoordinates, d: Density): Pair<Float, Float>? {
        if (seen == 0 || !box.isAttached) return null
        val b = box.positionInWindow(); val right = b.x + box.size.width
        for (n in names) {
            val c = n.at?.takeIf { it.isAttached } ?: continue
            val p = c.positionInWindow(); val gap = b.y - (p.y + c.size.height)
            if (gap < with(d) { -30.dp.toPx() * maxOf(1f, fontScale) } || gap > with(d) { 26.dp.toPx() } || p.x < b.x - with(d) { 12.dp.toPx() } || p.x > right || c.size.height > with(d) { 40.dp.toPx() * maxOf(1f, fontScale) }) continue
            n.drop = gap + c.size.height / 2f + with(d) { 1.dp.toPx() }
            // it starts two cells in, with a little glass on both sides
            val x = maxOf(p.x - b.x, with(d) { 22.dp.toPx() }); n.slide = x - (p.x - b.x); val air = with(d) { 8.dp.toPx() }
            return x - air to x + c.size.width + air
        }
        return null
    }
}
internal val LocalLabels = staticCompositionLocalOf { Labels() }

/** A name that can move onto a line. */
@Composable
internal fun rememberName(): Labels.Name {
    val all = LocalLabels.current; val n = remember { Labels.Name() }
    DisposableEffect(all, n) { all.add(n); onDispose { all.remove(n) } }
    return n
}

/** A box, or one row of a long one. Filled with glass, so what's behind it doesn't show, except where a name sits on its line. */
@Composable
internal fun Modifier.titledBox(first: Boolean, last: Boolean, line: Color, gap: Boolean = true): Modifier {
    if (!first) return drawBehind { drawRect(Glass); edges(line, top = false, bottom = last) }
    val all = LocalLabels.current; val d = LocalDensity.current
    val me = remember { arrayOfNulls<LayoutCoordinates>(1) }
    var named by remember { mutableStateOf(false) }
    return onGloballyPositioned { me[0] = it }.drawBehind {
        val c = me[0]?.let { all.over(it, d) }          // here, once everything on the page has its place
        named = c != null
        if (c == null) drawRect(Glass)
        else {
            val under = 13.dp.toPx() * maxOf(1f, d.fontScale)
            drawRect(Glass, Offset(0f, under), Size(size.width, (size.height - under).coerceAtLeast(0f)))
            drawRect(Glass, size = Size(c.first.coerceAtLeast(0f), under)); drawRect(Glass, Offset(c.second, 0f), Size((size.width - c.second).coerceAtLeast(0f), under))
        }
        edges(line, bottom = last, cut = c)
    }.padding(top = if (named && gap) 8.dp else 0.dp)                 // the first row clears its name
}

/** Where a name is, and how far it has come down onto its line. */
internal fun Modifier.nameAt(n: Labels.Name, all: Labels): Modifier = onGloballyPositioned { all.placed(n, it) }.graphicsLayer { translationY = n.drop; translationX = n.slide }
