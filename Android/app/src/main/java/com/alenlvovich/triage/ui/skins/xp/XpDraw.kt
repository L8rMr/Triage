package com.alenlvovich.triage.ui.skins.xp

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.skin.Art
import com.alenlvovich.triage.ui.skin.HeartNow
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skins.win95.dotted
import kotlinx.coroutines.launch

// The gradients, edges, and small drawings of 2001. Light comes from the upper left, and nothing is ever plain gray.

internal fun hx(v: Long) = Color(0xFF000000L or v)
private fun stops(vararg s: Pair<Float, Long>) = s.map { it.first to hx(it.second) }.toTypedArray()
private fun down(vararg s: Pair<Float, Long>) = Brush.verticalGradient(*stops(*s))

internal object X {
    val face = hx(0xECE9D8); val line = hx(0xC9D6EF); val arrow = hx(0x3C5A99); val link = hx(0x0B3FB3); val title = hx(0x0A2F86); val group = hx(0x1549A5); val note = hx(0xFFFFE1); val field = hx(0x7F9DB9)
    val accent = hx(0x316AC5); val soft = hx(0xC1D2EE); val head = hx(0xA9BEEB); val second = hx(0x444444); val dead = hx(0x6A6858)
    val screen = hx(0x04110A); val grid = hx(0x0E5A35); val beam = hx(0x3DFF55); val busy = hx(0xFFC23D); val hard = hx(0xFF7A5C); val words = hx(0x7DFF8A)
    val button = down(0f to 0xFFFFFF, 0.45f to 0xF6F5EF, 0.86f to 0xECEAE0, 1f to 0xD9D3C5)
    val pressed = down(0f to 0xD5D0C1, 0.2f to 0xE3DFD2, 1f to 0xEDEBE2)
    val tray = down(0f to 0xF7F6EE, 0.45f to 0xECE9D8, 1f to 0xECE9D8)
    val tools = down(0f to 0xF7F6EE, 0.6f to 0xECE9D8, 1f to 0xE6E2CF)
    val held = down(0f to 0xFFFFFF, 1f to 0xECE9D8)
    val pane = down(0f to 0x7DA3E8, 1f to 0x5F74D3)
    val section = Brush.horizontalGradient(listOf(Color.White, hx(0xC4D2F7)))
    val first = Brush.horizontalGradient(listOf(hx(0x0F43AE), hx(0x2D62D0)))
    val greeting = Brush.linearGradient(listOf(hx(0x1F55C6), hx(0x3A70DC)))
    val red = down(0f to 0xF2A58E, 0.4f to 0xE0593B, 1f to 0xB93517)
    val trough = down(0f to 0xD9D9D9, 0.4f to 0xFFFFFF, 0.7f to 0xFFFFFF, 1f to 0xEDEDED)
    val green = down(0f to 0xB9F2B6, 0.45f to 0x46D24A, 0.6f to 0x23B02B, 1f to 0x8BE58A)
    val hot = down(0f to 0xFFC5B5, 0.45f to 0xEE5A3C, 0.6f to 0xC93318, 1f to 0xF79C86)
    val clock = stops(0f to 0x0C46B8, 1f to 0x0E56D2)
    val bar = stops(0f to 0x0E56D2, 0.12f to 0x2A78F0, 0.5f to 0x1160E2, 1f to 0x0B4AC2)
    val window = stops(0f to 0x0B49C4, 0.05f to 0x5AA6FF, 0.10f to 0x3A8BF8, 0.22f to 0x0F62E6, 0.42f to 0x0957DD, 0.74f to 0x0A5FEB, 0.88f to 0x0C68F5, 0.95f to 0x0A52D8, 1f to 0x0938AC)

    /** Words on the dark screen, by how hard the computer is working. */
    fun ink(h: HeartNow): Color { val b = h.bpm; return if (b == null || !h.live || b < 99.5) words else if (b < 139.5) busy else hard }
}

/** Tahoma's stand-in, the one the design was drawn in. */
internal fun tahoma(size: Int, bold: Boolean = false) = TextStyle(fontFamily = Kit.family("DejaVu Sans Condensed"), fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, fontSize = size.sp, lineHeight = (size + if (size > 13) 5 else 4).sp, letterSpacing = 0.sp)
/** The title bars' letters, with their one-dot shadow. */
@Composable
internal fun titled(size: Int, family: String = "DejaVu Sans Condensed"): TextStyle { val u = with(LocalDensity.current) { 1.dp.toPx() }; return tahoma(size, true).copy(fontFamily = Kit.family(family), shadow = Shadow(hx(0x0A1F83), Offset(u, u), 0f)) }

/** A picture from the kit. */
@Composable
internal fun Pix(name: String, side: Dp, modifier: Modifier = Modifier, gray: Boolean = false) = Art("xp", "icons/$name.png", modifier.size(side).let { if (gray) it.alpha(0.45f) else it })

// MARK: Edges and faces

/** A button's body: [main] has the blue band inside, [fill] is a color you picked yourself. */
internal fun DrawScope.face(main: Boolean = false, down: Boolean = false, enabled: Boolean = true, fill: Color? = null) {
    val u = 1.dp.toPx(); val r = CornerRadius(4.dp.toPx())
    if (!enabled) drawRoundRect(hx(0xF5F4EA), cornerRadius = r)
    else if (fill != null) { drawRoundRect(fill, cornerRadius = r); if (down) drawRoundRect(Color.Black.copy(alpha = 0.15f), cornerRadius = r) }
    else if (down) drawRoundRect(X.pressed, cornerRadius = r)
    else if (main) {
        val band = 4 * u
        drawRoundRect(hx(0xA9C3F5), cornerRadius = r)
        clipRect(bottom = band) { drawRoundRect(hx(0xCFE1FD), cornerRadius = r) }
        clipRect(top = size.height - band) { drawRoundRect(hx(0x6D8FE6), cornerRadius = r) }
        drawRoundRect(X.button, Offset(band, band), Size(size.width - 2 * band, size.height - 2 * band), CornerRadius(u))
    } else drawRoundRect(X.button, cornerRadius = r)
    drawRoundRect(if (enabled) hx(0x003C74) else hx(0xC6C2AE), Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u))
}

/** Where you are: pale blue with a blue edge. */
internal fun DrawScope.here(edge: Color = X.accent, round: Float = 0f) {
    val u = 1.dp.toPx(); val r = CornerRadius(round.dp.toPx())
    drawRoundRect(X.soft, cornerRadius = r); drawRoundRect(edge, Offset(u / 2, u / 2), Size(size.width - u, size.height - u), r, style = Stroke(u))
}

internal fun DrawScope.edged(c: Color, top: Boolean = true, bottom: Boolean = true) {
    val u = 1.dp.toPx()
    if (top) drawRect(c, size = Size(size.width, u)); if (bottom) drawRect(c, Offset(0f, size.height - u), Size(size.width, u))
    drawRect(c, size = Size(u, size.height)); drawRect(c, Offset(size.width - u, 0f), Size(u, size.height))
}
/** White, with the blue edge every list and field had; a rule inside it stops at the edge. [first], [last]: only these rows close it. */
internal fun Modifier.sheet(first: Boolean = true, last: Boolean = true, fill: Color = Color.White, edge: Color = X.field) = drawWithContent { drawRect(fill); clipRect { this@drawWithContent.drawContent() }; edged(edge, first, last) }
internal fun Modifier.hairBelow(c: Color = X.line) = drawWithContent { drawContent(); val u = 1.dp.toPx(); drawRect(c, Offset(0f, size.height - u), Size(size.width, u)) }
@Composable internal fun Hair(c: Color = X.line) = Box(Modifier.fillMaxWidth().height(1.dp).background(c))

/** The dark screen's squares. Kept as one path, and in a layer of its own, so the line can move without them being worked out again. */
internal fun Modifier.paper(cell: Dp) = drawWithCache {
    val step = cell.toPx(); val u = 1.dp.toPx()
    val lines = Path().apply {
        var x = step; while (x < size.width) { addRect(Rect(Offset(x - u, 0f), Size(u, size.height))); x += step }
        var y = step * 0.5f; while (y < size.height) { addRect(Rect(Offset(0f, y - u), Size(size.width, u))); y += step }
    }
    onDrawBehind { drawRect(X.screen); drawPath(lines, X.grid) }
}
/** Set into the page: dark above and left, light below and right. */
internal fun Modifier.sunk() = drawWithContent {
    drawContent(); val u = 1.dp.toPx(); val dark = hx(0x5B7391); val lit = hx(0xC3D2E2)
    drawRect(lit, Offset(0f, size.height - u), Size(size.width, u)); drawRect(lit, Offset(size.width - u, 0f), Size(u, size.height)); drawRect(dark, size = Size(size.width, u)); drawRect(dark, size = Size(u, size.height))
}

/** The open arrow at the end of a row; [turn] it for down or up. */
@Composable
internal fun XpArrow(modifier: Modifier = Modifier, color: Color = X.arrow, turn: Float = 0f) = Canvas(modifier.size(12.dp)) {
    val u = 1.dp.toPx()
    rotate(turn) { drawPath(Path().apply { moveTo(3.5f * u, 1 * u); lineTo(8.5f * u, 6 * u); lineTo(3.5f * u, 11 * u) }, color, style = Stroke(2 * u, join = StrokeJoin.Miter)) }
}

// MARK: Pressing

/** What's under a finger goes pale blue, edge to edge; the keyboard's place is a dotted box. */
internal object Soft : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode = Under(interactionSource)
    override fun equals(other: Any?) = other === this
    override fun hashCode() = 2001

    private class Under(private val from: InteractionSource) : Modifier.Node(), DrawModifierNode {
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
            if (down > 0) drawRect(X.soft, blendMode = BlendMode.Multiply) else if (focus > 0) dotted(Color.Black, 1)
        }
    }
}

// MARK: Pictures

/** A round disk seen from the side: parts of the whole, in order, with their colors. */
@Composable
internal fun XpPie(parts: List<Pair<Double, Color>>, modifier: Modifier) = Canvas(modifier) {
    val u = 1.dp.toPx(); val deep = 16 * u; val top = Rect(u, u, size.width - u, size.height - deep - u); val ink = hx(0x2A4F9A)
    fun at(a: Double, y: Float) = Offset(top.center.x + top.width / 2 * kotlin.math.cos(a).toFloat(), top.center.y + top.height / 2 * kotlin.math.sin(a).toFloat() + y)
    fun arc(a: Double, b: Double, y: Float) = (0..48).map { at(a + (b - a) * it / 48, y) }
    fun shape(p: List<Offset>) = Path().apply { p.forEachIndexed { i, o -> if (i == 0) moveTo(o.x, o.y) else lineTo(o.x, o.y) }; close() }
    val from = -Math.PI / 2 - 0.6
    var a = from
    for ((part, color) in parts) if (part > 0) {
        val b = a + part * 2 * Math.PI
        // the side shows only along the front: 0 to 180 degrees
        for (turn in listOf(-2 * Math.PI, 0.0, 2 * Math.PI)) {
            val s = maxOf(a, turn); val e = minOf(b, turn + Math.PI)
            if (e > s) { val side = shape(arc(s, e, 0f) + arc(s, e, deep).asReversed()); drawPath(side, color); drawPath(side, Color.Black.copy(alpha = 0.28f)); drawPath(side, ink, style = Stroke(u)) }
        }
        a = b
    }
    a = from
    for ((part, color) in parts) if (part > 0) { val b = a + part * 2 * Math.PI; val slice = shape(listOf(top.center) + arc(a, b, 0f)); drawPath(slice, color); drawPath(slice, ink, style = Stroke(u)); a = b }
}

/** Readings over time, the way the system drew its own: a green line on the dark screen. */
@Composable
internal fun XpTrace(values: List<Double>, low: Double, high: Double, modifier: Modifier) = Canvas(modifier.paper(12.dp).sunk()) {
    if (values.size < 2) return@Canvas
    val u = 1.dp.toPx(); val pad = 6 * u; val h = size.height - 2 * pad
    val line = Path().apply { values.forEachIndexed { i, v -> val x = size.width * i / (values.size - 1); val y = pad + h * (1 - ((v - low) / (high - low)).coerceIn(0.0, 1.0)).toFloat(); if (i == 0) moveTo(x, y) else lineTo(x, y) } }
    drawPath(line, X.beam, style = Stroke(1.6f * u, join = StrokeJoin.Round))
}
