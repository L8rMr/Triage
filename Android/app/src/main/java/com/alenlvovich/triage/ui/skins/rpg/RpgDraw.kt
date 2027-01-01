package com.alenlvovich.triage.ui.skins.rpg

import androidx.compose.foundation.IndicationNodeFactory
import com.alenlvovich.triage.ui.theme.rememberGround
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontSynthesis
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.skin.Kit
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

// How a 16-bit console put a menu on a television: whole pixels, one ink outline, light from the upper left, and one sky behind every window.

/** The console's palette. `Triage.palette` has the ones shared pages use; these are for the drawing. */
internal object Sp {
    val ink = Color(0xFF100829); val night = Color(0xFF080418); val ivory = Color(0xFFFFF7D6); val gold = Color(0xFFFFCE52); val blue = Color(0xFF94D6FF); val teal = Color(0xFF73FFCE)
    val rose = Color(0xFFFFBDCE); val mist = Color(0xFFADADD6); val well = Color(0xFF0C0C34); val goldInk = Color(0xFF291042); val line = Color(0xFF6B63BD); val brass = Color(0xFFD69429)
    val rim = Color(0xFF5A52A5); val edge = Color(0xFF7B84DE); val deep = Color(0xFF104263)
    private fun three(a: Long, b: Long, c: Long) = listOf(Color(a), Color(b), Color(c))
    val storage = three(0xFF94D6FF, 0xFF4A84EF, 0xFF294AA5); val memory = three(0xFFFFA5BD, 0xFFA573F7, 0xFF6339B5); val battery = three(0xFFFFEF7B, 0xFF8CE74A, 0xFF399442)
    val processor = three(0xFFD6FFF0, 0xFF4AD6AD, 0xFF29846F); val heat = three(0xFFFFF79C, 0xFFFFB531, 0xFFB56B21); val past = three(0xFFFFA5BD, 0xFFFF5A52, 0xFFAD2139)
    /** The big number, from its top to its foot. */
    val steps = listOf(Color(0xFFFFF7D6), Color(0xFFFFF79C), Color(0xFFFFE77B), Color(0xFFFFCE52), Color(0xFFF7AD31))
}

/** One art pixel in this screen's own dots: 2 dp, rounded to a whole dot, so nothing is ever smoothed. */
internal val Density.ap: Int get() = maxOf(1, (density * 2).roundToInt())
/** [n] art pixels, exactly. */
internal fun Density.a(n: Int): Dp = (ap * n).toDp()
@Composable internal fun a(n: Int): Dp = LocalDensity.current.a(n)

// MARK: Type. Letters are only ever a whole number of dots to a pixel, and each has its shadow, one pixel right and down.

private fun Density.dots(base: Float, most: Float) = maxOf(1, (density * base * minOf(fontScale, most)).roundToInt())
private fun Density.letters(family: String, em: Int, line: Int, base: Float, most: Float): TextStyle {
    val c = dots(base, most)
    return TextStyle(fontFamily = Kit.family(family), fontSize = (em * c).toFloat().toSp(), lineHeight = (line * c).toFloat().toSp(), letterSpacing = 0.sp, fontWeight = FontWeight.Normal, fontSynthesis = FontSynthesis.None, shadow = Shadow(Sp.ink, Offset(c.toFloat(), c.toFloat()), 0f))
}
/** Sentences, lists, and times. [most]: the largest the phone's text size may make it, where words must fit side by side. [base] 1.5 is the smaller cut, for keys and badges. */
internal fun Density.small(most: Float = 9f, base: Float = 2f) = letters("Triage Small", 10, 12, base, most)
/** Names and headings, every letter 16 dp wide. */
internal fun Density.main(most: Float = 9f) = letters("Triage Main", 16, 16, 2f, most)
/** Numbers only. */
internal fun Density.big(most: Float = 1.5f) = letters("Triage Big", 24, 24, 2f, most)

@Composable internal fun small(most: Float = 9f, base: Float = 2f): TextStyle { val d = LocalDensity.current; return remember(d, most, base) { d.small(most, base) } }
@Composable internal fun main(most: Float = 9f): TextStyle { val d = LocalDensity.current; return remember(d, most) { d.main(most) } }

/** The wide letters when they fit in [lines], the small ones when they don't. */
@Composable
internal fun Fit(modifier: Modifier = Modifier, lines: Int = 1, large: @Composable () -> Unit, little: @Composable () -> Unit) {
    var low by remember { mutableStateOf(false) }
    val tall = with(LocalDensity.current) { (main().lineHeight.toPx() * (lines + 0.5f)).toInt() }
    // only the one that shows is read aloud
    Layout({ Box(if (low) Modifier.clearAndSetSemantics {} else Modifier) { large() }; Box(if (low) Modifier else Modifier.clearAndSetSemantics {}) { little() } }, modifier, remember(lines, tall) { Fitting(lines, tall) { low = it } })
}

private class Fitting(private val lines: Int, private val tall: Int, private val tell: (Boolean) -> Unit) : MeasurePolicy {
    private fun fits(m: IntrinsicMeasurable, w: Int) = w == Constraints.Infinity || (if (lines == 1) m.maxIntrinsicWidth(Constraints.Infinity) <= w else m.minIntrinsicWidth(Constraints.Infinity) <= w && m.minIntrinsicHeight(w) <= tall)
    override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val ok = fits(measurables[0], constraints.maxWidth); tell(!ok)
        val p = measurables[if (ok) 0 else 1].measure(constraints.copy(minWidth = 0, minHeight = 0))
        return layout(maxOf(p.width, constraints.minWidth), maxOf(p.height, constraints.minHeight)) { p.place(0, 0) }
    }
    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int) = measurables[1].minIntrinsicWidth(height)
    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int) = measurables[0].maxIntrinsicWidth(height)
    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int) = measurables[if (fits(measurables[0], width)) 0 else 1].minIntrinsicHeight(width)
    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int) = measurables[if (fits(measurables[0], width)) 0 else 1].maxIntrinsicHeight(width)
}

/** Words in the wide letters, or in the small ones when the room is short. */
@Composable
internal fun Name(text: String, modifier: Modifier = Modifier, color: Color = Sp.ivory, lines: Int = 1, most: Float = 9f) = Fit(modifier, lines,
    { Text(text, style = main(most), color = color, maxLines = if (lines == 1) 1 else Int.MAX_VALUE, softWrap = lines > 1) }, { Text(text, style = small(most), color = color, maxLines = if (lines == 1) 2 else Int.MAX_VALUE, overflow = TextOverflow.Ellipsis) })

/** "78" in five flat steps of gold. */
@Composable
internal fun BigNumber(text: String, modifier: Modifier = Modifier) {
    val d = LocalDensity.current; val digits = text.all { it.isDigit() }
    val style = remember(d, digits) { (if (digits) d.big() else d.main()).copy(brush = Brush.verticalGradient(0f to Sp.steps[0], 0.25f to Sp.steps[0], 0.25f to Sp.steps[1], 0.417f to Sp.steps[1], 0.417f to Sp.steps[2], 0.583f to Sp.steps[2], 0.583f to Sp.steps[3], 0.75f to Sp.steps[3], 0.75f to Sp.steps[4], 1f to Sp.steps[4])) }
    Text(text, modifier, style = style, maxLines = 1, softWrap = false)
}

// MARK: Windows

/** A window: the brass frame, over its own part of the one sky behind them all. What's inside keeps [a] 8 clear for the frame. */
@Composable
internal fun Modifier.window(): Modifier {
    var top by remember { mutableIntStateOf(0) }
    val sky = remember { Kit.picture("rpg", "art/sky.png") }; val frame = remember { Kit.picture("rpg", "art/frame.png") }
    val g = rememberGround(); var left by remember { mutableIntStateOf(0) }; val screen = androidx.compose.ui.platform.LocalView.current.rootView      // your own color or picture, seen through every window
    return onGloballyPositioned { it.positionInWindow().let { at -> top = at.y.roundToInt(); left = at.x.roundToInt() } }.drawWithContent {
        val u = ap; val e = 3f * u
        drawRect(Sp.ink)
        clipRect(e, e, size.width - e, size.height - e) {
            drawRect(Sp.deep)
            if (sky != null) drawImage(sky, dstOffset = IntOffset(0, -top), dstSize = IntSize(size.width.toInt() + 1, sky.height * u), filterQuality = FilterQuality.None)
            g?.paint(this, Size(screen.width.toFloat(), screen.height.toFloat()), -left.toFloat(), -top.toFloat())
            this@drawWithContent.drawContent()
        }
        if (frame != null) nine(frame, u)
    }
}

/** Nine pieces of eight; the middles are the same all along, so they stretch. */
private fun DrawScope.nine(i: ImageBitmap, u: Int) {
    val c = 8 * u; val w = size.width.roundToInt(); val h = size.height.roundToInt()
    val xs = listOf(Triple(0, 0, c), Triple(8, c, w - 2 * c), Triple(16, w - c, c)); val ys = listOf(Triple(0, 0, c), Triple(8, c, h - 2 * c), Triple(16, h - c, c))
    for ((sx, x, dw) in xs) for ((sy, y, dh) in ys) if (dw > 0 && dh > 0 && (sx != 8 || sy != 8)) drawImage(i, IntOffset(sx, sy), IntSize(8, 8), IntOffset(x, y), IntSize(dw, dh), filterQuality = FilterQuality.None)
}

/** A window with room for words in it: past the frame, with air. */
@Composable
internal fun Win(modifier: Modifier = Modifier, gap: Dp = 6.dp, side: Dp = 22.dp, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier.fillMaxWidth().window().padding(horizontal = side, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(gap), content = content)

/** The line between groups: a dark pixel over a light one. */
@Composable
internal fun Rule(modifier: Modifier = Modifier) = Box(modifier.fillMaxWidth().height(a(2)).drawBehind { rule(0f, size.width) })
internal fun DrawScope.rule(from: Float, to: Float) { val u = ap.toFloat(); drawRect(Sp.night, Offset(from, 0f), Size(to - from, u)); drawRect(Sp.line, Offset(from, u), Size(to - from, u)) }

/** Sunken: fields, charts, and the pulse. [lit]: its lower edges, gold while you type. */
internal fun Modifier.well(lit: Color = Sp.rim) = drawBehind { well(lit) }
internal fun DrawScope.well(lit: Color = Sp.rim) {
    val u = ap.toFloat(); val w = size.width; val h = size.height
    drawRect(Sp.well); drawRect(Sp.night, size = Size(w, u)); drawRect(Sp.night, size = Size(u, h)); drawRect(lit, Offset(0f, h - u), Size(w, u)); drawRect(lit, Offset(w - u, 0f), Size(u, h))
}

/**
 * A group on a page. The page is already a window and no window sits in another, so a group is only its line, and its words
 * stand where the page's own do: the 16 a card keeps inside is taken back here. Small enough to float, it's a dark box.
 */
internal fun Modifier.group(first: Boolean) = layout { m, c ->
    val more = if (c.hasBoundedWidth && c.maxWidth >= Narrow.roundToPx()) 16.dp.roundToPx() else 0
    val t = m.measure(c.copy(minWidth = if (c.minWidth > 0) c.minWidth + 2 * more else 0, maxWidth = if (c.hasBoundedWidth) c.maxWidth + 2 * more else c.maxWidth))
    layout((t.width - 2 * more).coerceIn(c.minWidth, c.maxWidth), t.height) { t.place(-more, 0) }
}.drawBehind {
    if (size.width < Narrow.toPx()) { drawRect(Sp.well); val u = ap.toFloat(); box(Sp.edge, u) }
    else if (first) rule(16.dp.toPx(), size.width - 16.dp.toPx())
}
private val Narrow = 280.dp
internal fun DrawScope.box(c: Color, u: Float, i: Float = 0f) { val w = size.width - 2 * i; val h = size.height - 2 * i; drawRect(c, Offset(i, i), Size(w, u)); drawRect(c, Offset(i, i + h - u), Size(w, u)); drawRect(c, Offset(i, i), Size(u, h)); drawRect(c, Offset(i + w - u, i), Size(u, h)) }

// MARK: Plates: anything you can press that isn't a line in a menu

internal class Look(val top: Color, val bottom: Color, val light: Color, val dark: Color, val crown: Color? = null, val foot: Color? = null) {
    companion object {
        val Blue = Look(Color(0xFF4252B5), Color(0xFF39429C), Color(0xFF94A5F7), Color(0xFF211C52), Color(0xFF5A6BD6), Color(0xFF29296B))
        val Gold = Look(Color(0xFFFFD663), Color(0xFFF7B542), Color(0xFFFFF7D6), Color(0xFF8C5221), Color(0xFFFFF79C), Color(0xFFB56B21))
        val Red = Look(Color(0xFFAD2139), Color(0xFF941C31), Color(0xFFFF5A52), Color(0xFF4A1021))
        val Down = Look(Color(0xFF211C52), Color(0xFF211C52), Sp.ink, Color(0xFF5A6BD6))
        val Off = Look(Color(0xFF29295A), Color(0xFF29295A), Color(0xFF42427B), Color(0xFF1C1C42))
        /** A color you picked yourself, lit the same way. */
        fun of(c: Color) = Look(c, lerp(c, Color.Black, 0.12f), lerp(c, Color.White, 0.6f), lerp(c, Color.Black, 0.5f), lerp(c, Color.White, 0.3f), lerp(c, Color.Black, 0.3f))
    }
}

internal fun DrawScope.plate(k: Look, focus: Boolean = false) {
    val u = ap.toFloat(); val w = size.width - 2 * u; val h = size.height - 2 * u; val half = (h / 2 / u).roundToInt() * u
    fun r(x: Float, y: Float, a: Float, b: Float, c: Color) = drawRect(c, Offset(x, y), Size(a, b))
    drawRect(Sp.ink); r(u, u, w, half, k.top); r(u, u + half, w, h - half, k.bottom)
    k.crown?.let { r(u, u, w, 2 * u, it) }; k.foot?.let { r(u, u + h - 2 * u, w, 2 * u, it) }
    r(u, u, w, u, k.light); r(u, u, u, h, k.light); r(u, h, w, u, k.dark); r(w, u, u, h, k.dark)
    if (focus) box(Sp.gold, u)
}

/** The band behind the line the hand is on. */
internal fun DrawScope.band() {
    val u = ap.toFloat(); var y = 0f; val rows = Color(0xFF4A4AA5) to Color(0xFF39398C); var odd = false
    while (y < size.height) { drawRect(if (odd) rows.second else rows.first, Offset(0f, y), Size(size.width, minOf(u, size.height - y))); y += u; odd = !odd }
    drawRect(Color(0xFF8C9CF7), size = Size(size.width, u)); drawRect(Color(0xFF211C52), Offset(0f, size.height - u), Size(size.width, u))
}

/** A pressed line, or the one the keyboard is on, gets the band. */
internal object Banded : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = Line(interactionSource)
    override fun equals(other: Any?) = other === this
    override fun hashCode() = 16

    private class Line(private val from: InteractionSource) : Modifier.Node(), DrawModifierNode {
        private var on = 0
        override fun onAttach() {
            on = 0
            coroutineScope.launch {
                from.interactions.collect {
                    when (it) { is PressInteraction.Press, is FocusInteraction.Focus -> on++; is PressInteraction.Release, is PressInteraction.Cancel, is FocusInteraction.Unfocus -> on-- }
                    invalidateDraw()
                }
            }
        }
        override fun ContentDrawScope.draw() { if (on > 0) band(); drawContent() }
    }
}

// MARK: Pictures

internal fun DrawScope.picture(i: ImageBitmap, k: Int, alpha: Float = 1f) =
    drawImage(i, dstOffset = IntOffset(((size.width - i.width * k) / 2).roundToInt(), ((size.height - i.height * k) / 2).roundToInt()), dstSize = IntSize(i.width * k, i.height * k), alpha = alpha, filterQuality = FilterQuality.None)

/** The little gold arrow at the end of a row stands in for "forward". */
internal fun drawn(name: String?): ImageBitmap? = name?.let { Kit.picture("rpg", "icons/${if (it == "forward") "chevron" else it}-s.png") }

/** An icon from the kit, 16 art pixels a side. */
@Composable
internal fun Pix(name: String?, modifier: Modifier = Modifier, dim: Boolean = false) { val i = remember(name) { drawn(name) }; Box(modifier.size(a(16)).drawBehind { if (i != null) picture(i, ap, if (dim) 0.5f else 1f) }) }

/** Only the arrow, without the room around it. */
@Composable
internal fun Arrow(name: String = "forward", modifier: Modifier = Modifier) { val i = remember(name) { drawn(name) }; Box(modifier.size(a(if (name == "forward") 7 else 10), a(10)).drawBehind { if (i != null) picture(i, ap) }) }

/** A picture from art/, at its own size in art pixels. */
@Composable
internal fun Art16(name: String, modifier: Modifier = Modifier) { val i = remember(name) { Kit.picture("rpg", "art/$name.png") } ?: return; Box(modifier.size(a(i.width), a(i.height)).drawBehind { picture(i, ap) }) }

/** Where you'd press next. */
@Composable internal fun Hand(modifier: Modifier = Modifier) = Art16("hand", modifier)

/** One of the party, in a brass edge. */
@Composable
internal fun Portrait(name: String, modifier: Modifier = Modifier) {
    val i = remember(name) { Kit.picture("rpg", "art/$name.png") } ?: return
    Box(modifier.size(a(i.width + 6), a(i.height + 6)).drawBehind { val u = ap.toFloat(); drawRect(Sp.ink); box(Sp.brass, u, u); picture(i, ap) })
}

/** Three flat tones, and a white mark where Triage speaks up. */
internal fun DrawScope.gauge(fraction: Double, tones: List<Color>, mark: Double?) {
    val u = ap.toFloat(); val top = if (mark == null) 0f else u; val h = 7 * u
    drawRect(Sp.ink, Offset(0f, top), Size(size.width, h)); drawRect(Sp.rim, Offset(0f, top + h), Size(size.width, u))
    val w = ((size.width - 2 * u) * fraction.coerceIn(0.0, 1.0) / u).roundToInt().let { if (it == 0 && fraction > 0.004) 1 else it } * u
    if (w > 0) { drawRect(tones[0], Offset(u, top + u), Size(w, u)); drawRect(tones[1], Offset(u, top + 2 * u), Size(w, 3 * u)); drawRect(tones[2], Offset(u, top + 5 * u), Size(w, u)) }
    mark?.let { val x = u + ((size.width - 3 * u) * it.coerceIn(0.0, 1.0) / u).roundToInt() * u; drawRect(Sp.ink, Offset(x - u, 0f), Size(3 * u, 9 * u)); drawRect(Sp.ivory, Offset(x, 0f), Size(u, 9 * u)) }
}
