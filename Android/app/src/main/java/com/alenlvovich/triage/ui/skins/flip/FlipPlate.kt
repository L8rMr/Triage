package com.alenlvovich.triage.ui.skins.flip

import android.graphics.Bitmap
import com.alenlvovich.triage.ui.theme.ground
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.paint
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PointMode
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.text
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.theme.Triage
import kotlin.math.roundToInt
import kotlinx.serialization.json.JsonObject

/** Which of the four faceplates is snapped on. Everything that reads it is drawn again when it changes. */
internal object Plates {
    val names = listOf("Grape", "Sea Glass", "Peach Ice", "Clear")
    private const val KEY = "flip.plate"
    private var kept by mutableStateOf(runCatching { Core.prefs.string(KEY) }.getOrNull()?.takeIf { it in names } ?: names[0])
    val now: String get() = kept
    fun wear(name: String) { kept = name; Core.prefs.put(KEY, name) }

    private val made = HashMap<Pair<String, Boolean>, Coat>()
    fun coat(dark: Boolean, name: String = now): Coat = synchronized(made) { made.getOrPut(name to dark) { Coat(name, dark) } }
}

internal const val PARTS = "flip-parts"
internal const val STRAP = "flip-strap"

/** One faceplate's colors, with its screen bright or low. Plastic and pearl stay as they are when the screen goes dark. */
internal class Coat(val name: String, val dark: Boolean) {
    private val kit = Kit.theme("flip")
    private val own = (kit?.more?.get("faceplates") as? JsonObject)?.get(name) as? JsonObject
    private fun g(k: String, or: Color) = Kit.color(own?.text(k)) ?: or
    private fun mix(a: Color, b: Color, k: Float) = b.copy(alpha = k).compositeOver(a)

    val tint = g("tint", Color(0x9E8862DE)); val solid = tint.copy(alpha = 1f)
    val thin = g("thinEdge", Color(0xFFDECDFF)); val deep = g("deepEdge", Color(0xFF462494)); val print = g("onPlastic", Color(0xFF22134A)); val board = g("board", Color(0xFF79B8B4))
    val accent = g("accent", Color(0xFFA5F3E0)); val calm = g("calm", Color(0xFF7FF5DC)); val busy = g("busy", Color(0xFFFFE27A)); val hard = g("hard", Color(0xFFFFAE78))
    private val pit = g("well", Color(0xFF1C0E40)); val specks = g("wellDots", Color(0xFF33206B))
    // Grape's low light was drawn; the other three take the same steps from their own well
    private val low = dark && name != "Grape"
    private fun of(k: String, light: Color, step: () -> Color) = if (!dark) g(k, light) else if (low) step() else kit?.color(k, true) ?: light
    val lcd = of("bg", Color(0xFFF8F6FF)) { mix(pit, solid, 0.08f) }
    val band = of("titleBar", Color(0xFFECE5FD)) { mix(pit, solid, 0.21f) }
    val pick = of("selection", Color(0xFFD9CBFA)) { mix(pit, solid, 0.42f) }
    val rule = of("line", Color(0xFFCDC0EE)) { mix(pit, solid, 0.5f) }
    val mark = of("mark", Color(0xFF8268C0)) { mix(solid, Color.White, 0.12f) }
    val ink = if (dark) kit?.color("ink", true) ?: Color(0xFFF3EEFF) else g("ink", Color(0xFF22134A))
    val soft = of("dim", Color(0xFF574782)) { mix(solid, Color.White, 0.62f) }
    val paper = if (!dark) Color.White else if (low) mix(pit, Color.Black, 0.06f) else kit?.color("surface", true) ?: Color(0xFF1A0F3C)
    val well = if (!dark) pit else if (low) mix(pit, Color.Black, 0.28f) else kit?.color("well", true) ?: pit
    val onWellDim = mix(solid, Color.White, 0.58f)
    val needs = if (dark) Color(0xFF4A3B1C) else Color(0xFFFFF3C4)
    val shade = Color(0xFF261254).copy(alpha = 0.4f)

    // each reading has its color, the same on every screen
    private fun fill(bright: Long, dim: Long) = Color(if (dark) dim else bright)
    val aqua = fill(0xFF8FE3E8, 0xFF3FA9B4); val lilac = fill(0xFFCDBBFF, 0xFF8E73DE); val peach = fill(0xFFFFC49C, 0xFFD98A58)
    val lemon = fill(0xFFFFE27A, 0xFFC9A53C); val leaf = fill(0xFFA8E39A, 0xFF5FA85A); val melon = fill(0xFFFF9A94, 0xFFD8645F)
    fun reading(id: String) = when (id) { "storage", "disk" -> lemon; "memory", "mem" -> lilac; "battery" -> leaf; "sensors", "thermal" -> peach; else -> aqua }
    fun light(l: Level) = when (l) { Level.Normal -> calm; Level.Elevated -> busy; Level.Critical -> hard }
    /** The same three for a number written on the screen: the lights are too pale to read on a bright one. */
    fun word(l: Level) = if (dark) light(l) else when (l) { Level.Normal -> mark; Level.Elevated -> Color(0xFF9A6200); Level.Critical -> Color(0xFFC2410C) }
    /** Back to the light, for a line in a dark well. */
    fun glow(word: Color): Color = Level.entries.firstOrNull { word(it) == word }?.let { light(it) } ?: if (word == soft) onWellDim else word
}

internal val Glass = Color(0xFF150C2C)
internal val Red = Color(0xFFB3261E)
internal val coat: Coat @Composable get() = Plates.coat(Triage.palette.dark)

/** What's here lies on the plastic, not on the screen: its buttons are keys. */
internal val LocalOnPlastic = compositionLocalOf { false }
/** This page draws its own screen, so nothing is painted behind it. */
internal val LocalBare = compositionLocalOf { false }
/** Inside the shell, which has already drawn the plastic and the screen. */
internal val LocalHoused = compositionLocalOf { false }

// MARK: The plastic, and the parts inside

/** One picture for the whole screen, drawn once for each size and faceplate, a little soft on purpose. */
private object Moulding {
    private data class Key(val w: Int, val h: Int, val plate: String, val parts: Boolean)
    private val kept = object : LinkedHashMap<Key, ImageBitmap>(4, 0.75f, true) { override fun removeEldestEntry(e: MutableMap.MutableEntry<Key, ImageBitmap>?) = size > 2 }

    fun of(size: Size, density: Float, c: Coat, parts: Boolean): ImageBitmap {
        val w = (size.width / density).roundToInt().coerceAtLeast(1); val h = (size.height / density).roundToInt().coerceAtLeast(1)
        return kept.getOrPut(Key(w, h, c.name, parts)) { draw(w, h, c, parts) }
    }

    private const val K = 1.5f
    private fun draw(w: Int, h: Int, c: Coat, parts: Boolean): ImageBitmap {
        val map = Bitmap.createBitmap((w * K).roundToInt(), (h * K).roundToInt(), Bitmap.Config.ARGB_8888)
        val g = android.graphics.Canvas(map); g.scale(K, K)
        val fill = Paint(Paint.ANTI_ALIAS_FLAG); val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeJoin = Paint.Join.ROUND }
        val sw = w.toFloat(); val sh = h.toFloat()
        fun fall(from: Float, to: Float, stops: FloatArray, colors: List<Color>) = g.drawRect(0f, from, sw, to, Paint().apply { shader = LinearGradient(0f, from, 0f, to, colors.map { it.toArgb() }.toIntArray(), stops, Shader.TileMode.CLAMP) })
        fun box(x: Float, y: Float, bw: Float, bh: Float, r: Float, a: Long, e: Color? = null) {
            val b = RectF(x, y, x + bw, y + bh); fill.color = a.toInt(); g.drawRoundRect(b, r, r, fill)
            if (e != null) { line.color = e.toArgb(); line.strokeWidth = 2f; g.drawRoundRect(b, r, r, line) }
        }
        fun disc(x: Float, y: Float, r: Float, a: Long, e: Long, wide: Float) { fill.color = a.toInt(); g.drawCircle(x, y, r, fill); if (wide > 0) { line.color = e.toInt(); line.strokeWidth = wide; g.drawCircle(x, y, r, line) } }

        fall(0f, sh, floatArrayOf(0f, 1f), listOf(Color(0xFFF3EEE6), Color(0xFFD9D2CA)))
        if (parts) {
            // the lower half hangs from the bottom of the phone, and the board spreads to fit
            val down = sh - 844f; val wide = sw / 390f; val board = c.board.toArgb().toLong(); val rim = Color.Black.copy(alpha = 0.28f).compositeOver(c.board)
            box(150 * wide, 46f, 230 * wide, 70f, 12f, board, rim)
            box(18f, 488 + minOf(down, 0f), sw - 36, 322 + maxOf(down, 0f), 12f, board, rim)
            for (t in traces) {
                val y = if (t[1] > 300) down else 0f
                val p = android.graphics.Path().apply { moveTo(t[0] * wide, t[1] + y); for (i in 2..6 step 2) lineTo(t[i] * wide, t[i + 1] + y) }
                line.color = Color(0xFFCFEFE8).toArgb(); line.strokeWidth = 2f; g.drawPath(p, line)
                for (i in intArrayOf(0, 6)) disc(t[i] * wide, t[i + 1] + y, 3.2f, 0xFFF0C25A, 0, 0f)
            }
            disc(104 * wide, 84f, 20f, 0xFFA9A6B3, 0xFF4E4A5A, 3f); disc(104 * wide, 84f, 14f, 0xFF5B5768, 0, 0f); disc(104 * wide, 84f, 6.4f, 0xFFC9C6D2, 0, 0f)
            disc(330 * wide, 712 + down, 30f, 0xFFE2E3E8, 0xFF8B8D98, 2.5f); disc(330 * wide, 712 + down, 24f, 0xFFE2E3E8, 0xFFB3B5BF, 1.5f)
            for (q in listOf(floatArrayOf(30f, 552f, 64f, 36f), floatArrayOf(290f, 542f, 70f, 30f), floatArrayOf(150f, 506f, 90f, 30f))) {
                val x = q[0] * wide; val y = q[1] + down
                line.color = Color(0xFFE9E4D8).toArgb(); line.strokeWidth = 3f
                for (i in 0 until (q[2] / 11).toInt()) g.drawLine(x + 6 + i * 11, y - 5, x + 6 + i * 11, y + q[3] + 5, line)
                box(x, y, q[2], q[3], 3f, 0xFF2A2636)
            }
            for ((x, y, r) in listOf(Triple(54f, 632f, 11f), Triple(82f, 650f, 8f), Triple(306f, 612f, 9f), Triple(334f, 612f, 9f))) disc(x * wide, y + down, r, 0xFFC9CED8, 0xFF6B6F7C, 2f)
            fill.color = Color(0xFFE0A24A).toArgb(); g.drawRect(sw / 2 - 32, 422 + down, sw / 2 + 32, 532 + down, fill)
            for ((x, y) in listOf(20f to 448f, 370f to 448f, 18f to 822f, 372f to 822f)) { val at = if (x > 200) sw - (390 - x) else x; disc(at, y + down, 11f, 0x8CFFFFFF, 0xFF8B8794, 1.5f); disc(at, y + down, 6f, 0xFFD5D3DA, 0xFF5E5A68, 1.5f) }
        }
        val a = c.tint.alpha
        fall(0f, sh, floatArrayOf(0f, 0.7f, 1f), listOf(c.solid.copy(alpha = a), c.solid.copy(alpha = (a + 0.1f).coerceAtMost(1f)), c.deep.copy(alpha = if (c.name == "Clear") 0.44f else 0.64f)))
        fall(0f, 60f, floatArrayOf(0f, 0.43f, 1f), listOf(Color.White.copy(alpha = 0.42f), Color.White.copy(alpha = 0.1f), Color.White.copy(alpha = 0f)))
        fall(sh - 34f, sh, floatArrayOf(0f, 1f), listOf(c.deep.copy(alpha = 0f), c.deep.copy(alpha = 0.36f)))
        return map.asImageBitmap()
    }

    private fun t(vararg v: Int) = FloatArray(8) { v[it].toFloat() }
    private val traces = listOf(
        t(265, 645, 312, 645, 335, 668, 364, 668), t(153, 593, 222, 593, 241, 612, 310, 612), t(264, 750, 321, 750, 329, 742, 361, 742), t(189, 613, 210, 613, 231, 592, 268, 592),
        t(30, 656, 77, 656, 98, 635, 147, 635), t(179, 583, 240, 583, 264, 608, 291, 608), t(110, 614, 136, 614, 162, 588, 191, 588), t(137, 776, 199, 776, 222, 799, 255, 799),
        t(32, 769, 97, 769, 110, 756, 177, 756), t(174, 627, 242, 627, 251, 636, 281, 636), t(168, 783, 219, 783, 230, 771, 294, 771), t(95, 591, 135, 591, 143, 583, 203, 583),
        t(150, 705, 211, 705, 238, 678, 295, 678), t(181, 549, 213, 549, 232, 568, 287, 568), t(176, 523, 246, 523, 257, 535, 291, 535), t(39, 601, 76, 601, 103, 629, 152, 629),
        t(113, 777, 141, 777, 155, 763, 189, 763), t(158, 745, 217, 745, 225, 753, 265, 753), t(250, 566, 300, 566, 330, 536, 354, 536), t(301, 710, 348, 710, 358, 699, 364, 699),
        t(60, 676, 127, 676, 140, 689, 182, 689), t(281, 502, 323, 502, 341, 496, 364, 496), t(292, 524, 315, 524, 333, 542, 364, 542), t(265, 692, 324, 692, 345, 671, 364, 671),
        t(175, 786, 242, 786, 265, 763, 300, 763), t(186, 752, 265, 752, 294, 781, 327, 781), t(119, 737, 197, 737, 221, 761, 259, 761), t(49, 561, 74, 561, 94, 541, 153, 541),
        t(69, 635, 95, 635, 116, 656, 139, 656), t(43, 763, 95, 763, 107, 751, 178, 751), t(161, 53, 230, 53, 247, 45, 271, 45),
        t(247, 89, 280, 89, 291, 97, 340, 97), t(262, 96, 290, 96, 315, 72, 360, 72), t(249, 104, 300, 104, 322, 107, 366, 107),
    )
}

/** See-through plastic with its parts showing, or solid. [over]: a window over the app, which Android measures short of the screen's edges: it shows the app's own plastic, in the same place. */
@Composable
internal fun Modifier.plastic(over: Boolean = false): Modifier {
    val c = coat; val parts = rememberExtra(PARTS)
    if (!over) return drawWithCache {
        val pic = Moulding.of(size, density, c, parts); val all = IntSize(size.width.roundToInt(), size.height.roundToInt())
        onDrawBehind { drawImage(pic, dstSize = all) }
    }
    val view = LocalView.current; val app = LocalContext.current.activity()?.window?.decorView; val at = remember { mutableStateOf(IntOffset.Zero) }
    return onGloballyPositioned { val w = IntArray(2); view.getLocationOnScreen(w); val q = it.positionInWindow(); val m = IntOffset(w[0] + q.x.roundToInt(), w[1] + q.y.roundToInt()); if (at.value != m) at.value = m }.drawWithCache {
        val all = if (app != null && app.width > 0) IntSize(app.width, app.height) else IntSize(size.width.roundToInt(), size.height.roundToInt())
        val pic = Moulding.of(Size(all.width.toFloat(), all.height.toFloat()), density, c, parts)
        onDrawBehind { drawImage(pic, dstOffset = IntOffset(-at.value.x, -at.value.y), dstSize = all) }
    }
}
private fun android.content.Context.activity(): android.app.Activity? { var c: android.content.Context? = this; while (c is android.content.ContextWrapper) { if (c is android.app.Activity) return c; c = c.baseContext }; return null }

// MARK: Pieces of the case

internal fun DrawScope.frame(c: Coat, at: Rect) {
    val o = 1.5.dp.toPx(); val r = 20.dp.toPx(); val d = 1.dp.toPx()
    drawRoundRect(c.deep.copy(alpha = 0.35f), Offset(at.left - o - d, at.top - o - d), Size(at.width + 2 * (o + d), at.height + 2 * (o + d) + d), CornerRadius(r + o + d))
    drawRoundRect(c.thin.copy(alpha = 0.72f), Offset(at.left - o, at.top - o), Size(at.width + 2 * o, at.height + 2 * o), CornerRadius(r + o))
    drawRoundRect(Glass, at.topLeft, at.size, CornerRadius(r))
}

/** The bright screen in its dark frame: 5 of glass, then what's on it. */
@Composable internal fun Modifier.screen(c: Coat): Modifier = drawBehind { frame(c, Rect(Offset.Zero, size)) }.padding(5.dp).clip(RoundedCornerShape(15.dp)).ground(c.lcd)

internal fun DrawScope.hinge(c: Coat, y: Float) {
    val h = 18.dp.toPx(); val o = 1.5.dp.toPx()
    drawRect(c.deep.copy(alpha = 0.35f), Offset(0f, y + 3.dp.toPx()), Size(size.width, h))
    drawRect(Brush.verticalGradient(0f to c.deep.copy(alpha = 0.75f), 0.28f to c.thin.copy(alpha = 0.95f), 0.55f to c.solid.copy(alpha = 0.88f), 1f to c.deep.copy(alpha = 0.92f), startY = y, endY = y + h), Offset(0f, y), Size(size.width, h))
    for (x in listOf(68.dp.toPx(), size.width - 81.dp.toPx())) for (n in 0..1) {
        val at = x + n * 12.dp.toPx(); drawRect(c.deep.copy(alpha = 0.75f), Offset(at, y), Size(o, h)); drawRect(c.thin.copy(alpha = 0.7f), Offset(at + o, y), Size(o, h))
    }
}
@Composable internal fun Hinge(modifier: Modifier = Modifier) { val c = coat; Box(modifier.fillMaxWidth().height(18.dp).drawBehind { hinge(c, 0f) }) }

/** Dark glass with a dot every 12, where the light is. */
internal fun Modifier.well(c: Coat, corner: Dp = 12.dp): Modifier = clip(RoundedCornerShape(corner)).drawWithCache {
    val step = 12.dp.toPx(); val wide = size.width; val tall = size.height; val dots = buildList { var y = step / 2; while (y < tall) { var x = step / 2; while (x < wide) { add(Offset(x, y)); x += step }; y += step } }
    onDrawBehind { drawRect(c.well); drawPoints(dots, PointMode.Points, c.specks, 1.8.dp.toPx(), StrokeCap.Round) }
}

private fun DrawScope.glint(color: Color, x: Float, y: Float, reach: Float) {
    val at = Offset(x * size.width, y * size.height); val r = size.width * reach
    scale(1f, size.height / size.width.coerceAtLeast(1f), at) { drawCircle(Brush.radialGradient(listOf(color, color.copy(alpha = 0f)), at, r), r, at) }
}

/** Pearl: soft tints that never change with the light. [chosen]: the key of the page you're on becomes screen. */
internal fun Modifier.pearl(c: Coat, corner: Dp, down: Boolean = false, chosen: Boolean = false, focus: Boolean = false): Modifier = drawWithCache {
    val rr = minOf(corner.toPx(), size.minDimension / 2); val r = CornerRadius(rr); val d = 1.dp.toPx()
    val all = size; val shape = Path().apply { addRoundRect(RoundRect(Rect(Offset.Zero, all), r)) }
    fun DrawScope.edge(color: Color, w: Float) = drawRoundRect(color, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius((rr - w / 2).coerceAtLeast(0f)), style = Stroke(w))
    onDrawBehind {
        drawRoundRect(c.deep.copy(alpha = 0.42f), Offset(0f, if (down) 0f else 2.5f * d), size, r)
        if (chosen) { drawRoundRect(c.lcd, cornerRadius = r); edge(c.ink, 3 * d) }
        else {
            drawRoundRect(Color(if (down) 0xFFE2DAEA else 0xFFF1ECF4), cornerRadius = r)
            if (!down) clipPath(shape) { glint(Color(0xFFC8ECF0).copy(alpha = 0.75f), 0f, 1f, 0.75f); glint(Color(0xFFFFD6E2).copy(alpha = 0.75f), 1f, 1f, 0.75f); glint(Color.White, 0.22f, 0f, 0.9f) }
            else drawRoundRect(Brush.verticalGradient(0f to c.deep.copy(alpha = 0.16f), 0.5f to Color.Transparent), cornerRadius = r)
            edge(c.deep.copy(alpha = 0.62f), d)
        }
        if (focus) edge(c.print, 3 * d)
    }
}

/** A clear cap over a light: its label glows, and the main one glows in the faceplate's own color. [off]: no job here, so no light. */
internal fun Modifier.lit(c: Coat, corner: Dp = 15.dp, fill: Color? = null, down: Boolean = false, off: Boolean = false, focus: Boolean = false): Modifier = drawBehind {
    val d = 1.dp.toPx(); val rr = minOf(corner.toPx(), size.minDimension / 2); val r = CornerRadius(rr)
    fun edge(color: Color, w: Float, inset: Float = 0f) = drawRoundRect(color, Offset(inset + w / 2, inset + w / 2), Size(size.width - 2 * inset - w, size.height - 2 * inset - w), CornerRadius((rr - inset - w / 2).coerceAtLeast(0f)), style = Stroke(w))
    if (fill != null && !off) for (i in 1..4) drawRoundRect(c.calm.copy(alpha = 0.13f), Offset(-i * 2.5f * d, -i * 2.5f * d), Size(size.width + i * 5 * d, size.height + i * 5 * d), CornerRadius(rr + i * 2.5f * d))
    if (!off) drawRoundRect(c.deep.copy(alpha = 0.42f), Offset(0f, if (down) 0f else 2.5f * d), size, r)
    drawRoundRect(if (off) c.thin.copy(alpha = 0.28f) else fill ?: c.lcd, cornerRadius = r)
    edge((if (fill != null) Color.White else c.thin).copy(alpha = if (off) 0.34f else if (fill != null) 0.62f else if (c.dark) 0.62f else 0.95f), 5 * d)
    edge(c.deep.copy(alpha = 0.26f), d, 4 * d); edge(c.deep.copy(alpha = 0.75f), d)
    if (down) drawRoundRect(c.deep.copy(alpha = 0.16f), cornerRadius = r)
    if (focus) edge(if (off) c.print else c.ink, 3 * d)
}

/** Flat, in one outline of ink. */
internal fun Modifier.outlined(fill: Color, ink: Color, corner: Dp, line: Dp = 1.5.dp): Modifier = drawBehind {
    val w = line.toPx(); val rr = minOf(corner.toPx(), size.minDimension / 2)
    drawRoundRect(fill, cornerRadius = CornerRadius(rr)); drawRoundRect(ink, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius((rr - w / 2).coerceAtLeast(0f)), style = Stroke(w))
}

/** Two-point dots, four apart, over the very bottom or top. */
internal fun DrawScope.dotted(color: Color, y: Float, from: Float = 0f, to: Float = size.width) {
    val step = 4.dp.toPx(); val dots = ArrayList<Offset>(); var x = from + step / 2; while (x < to) { dots.add(Offset(x, y)); x += step }
    drawPoints(dots, PointMode.Points, color, 2.dp.toPx(), StrokeCap.Round)
}

/** An icon in its daylight drawing, for pearl and plastic; [low] follows the screen, for a key that has become screen. */
@Composable
internal fun Printed(name: String, side: Dp, modifier: Modifier = Modifier, low: Boolean = false) {
    val dark = low && Triage.palette.dark; val p = remember(name, dark) { Kit.theme("flip")?.icon(name, false, dark) }
    Box(modifier.size(side).then(if (p != null) Modifier.paint(p) else Modifier))
}
