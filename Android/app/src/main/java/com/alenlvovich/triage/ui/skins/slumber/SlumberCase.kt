package com.alenlvovich.triage.ui.skins.slumber

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.graphics.Bitmap
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.view.View
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.rememberExtra
import com.alenlvovich.triage.ui.theme.Triage
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.random.Random
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

internal const val GLITTER = "slumber-glitter"
internal const val BEADS = "slumber-beads"
internal const val CLIPS = "slumber-clips"

/** Which of the four colors the case is. Everything that reads it is drawn again when it changes. */
internal object Cases {
    val names = listOf("Bubblegum", "Grape Soda", "Tangerine", "Pool Party")
    private const val KEY = "slumber.case"
    private var kept by mutableStateOf(runCatching { Core.prefs.string(KEY) }.getOrNull()?.takeIf { it in names } ?: names[0])
    val now: String get() = kept
    fun wear(name: String) { kept = name; Core.prefs.put(KEY, name) }

    private val made = HashMap<Pair<String, Boolean>, Coat>()
    fun coat(dark: Boolean, name: String = now): Coat = synchronized(made) { made.getOrPut(name to dark) { Coat(name, dark) } }
}

/** One case, with the lights on or down. Only the case changes with its name: the page, the raspberry, and the gloss stay. */
internal class Coat(val name: String, val dark: Boolean) {
    private val kit = Kit.theme("slumber")
    private fun t(k: String, or: Long) = kit?.color(k, dark) ?: Color(or)
    private fun list(o: JsonObject?, k: String): List<Color> = (o?.get(k) as? JsonArray).orEmpty().mapNotNull { Kit.color((it as? JsonPrimitive)?.contentOrNull) }
    private val more = kit?.more

    val page = t("bg", 0xFFFFF7FB); val white = t("surface", 0xFFFFFFFF); val ink = t("ink", 0xFF3D0A2B); val dim = t("dim", 0xFF7B3A61); val line = t("line", 0xFFF3BCD8)
    val rasp = t("accent", 0xFFC80F72); val onRasp = t("accentInk", 0xFFFFFFFF); val pick = t("selection", 0xFFFFD3E8); val field = t("field", 0xFFFFFFFF)
    val heading = t("heading", 0xFF7A0F4C); val deep = t("deep", 0xFF7A0F4C); val hem = t("edge", 0xFFD977AC); val tray = t("tray", 0xFFFFE1EF)
    val needs = t("needs", 0xFFFFF0B8); val needsEdge = t("needsEdge", 0xFFE8B417); val shade = t("shade", 0x667A0F4C); val tabs = t("tabs", 0xFFFFFFFF)
    val mirror = listOf(t("mirror1", 0xFFFFF9FC), t("mirror2", 0xFFFBE4F2), t("mirror3", 0xFFE9E1FA)); val glass = listOf(t("glass1", 0xFFFFFFFF), t("glass2", 0xFFFFEAF4), t("glass3", 0xFFF8CFE3))
    val candy = listOf(t("button1", 0xFFE23C95), t("button2", 0xFFC80F72), t("button3", 0xFFB00A62))
    val softLow = t("button", 0xFFFFE4F1); val softTop = if (dark) lerp(softLow, Color.White, 0.1f) else Color.White; val softInk = t("buttonInk", 0xFFC80F72)
    val softEdge = if (dark) hem else Color(0xFFE88ABB)

    // the case: three steps of its color from the kit, and the same steps with the lights down
    private val own = list(more?.get("cases") as? JsonObject, name).takeIf { it.size == 4 } ?: listOf(Color(0xFFFFB3D8), Color(0xFFFF7DBC), Color(0xFFF2559F), Color(0xFFB51468))
    private val plain = name == Cases.names[0]
    private fun low(k: Float) = lerp(own[3], Color.Black, k)
    val case: List<Color> = if (!dark) own.take(3) else if (plain) listOf(t("case1", 0xFF8E2A66), t("case2", 0xFF6E1A4D), t("case3", 0xFF4C0D34)) else listOf(lerp(low(0.25f), Color.White, 0.08f), low(0.42f), low(0.6f))
    val edge = if (!dark) own[3] else if (plain) t("caseEdge", 0xFF22051A) else low(0.8f)
    /** Around a page sunk in the case. */
    val rim = if (!dark) lerp(lerp(own[2], own[3], 0.4f), Color.White, 0.12f) else lerp(case[0], Color.White, 0.12f)
    val well = if (dark) Color.Black else Color(0xFFB00A62)
    /** The dark lower edge of something raised. */
    val under = if (dark) lerp(candy[2], Color.Black, 0.55f) else Color(0xFF7A0F4C)
    val palette = if (dark) listOf(lerp(case[1], page, 0.35f), lerp(case[2], page, 0.35f)) else listOf(Color(0xFFFFC2DF), Color(0xFFFF9CCB))
    /** Words that lie on the case itself. */
    val onCase = if (dark) Color.White else Color(0xFF5C0838)

    // metal, light, and gloss: the same in every case
    private fun dimmed(l: List<Color>) = if (dark) l.map { Color(it.red * 0.6f, it.green * 0.53f, it.blue * 0.61f) } else l
    val metal = dimmed(list(more, "metal").takeIf { it.size == 6 } ?: listOf(Color.White, Color(0xFFC9CFDA), Color(0xFFF7F9FB), Color(0xFFA8B0BE), Color(0xFFEEF1F5), Color(0xFFB7BFCC)))
    val metalEdge = if (dark) Color(0xFF3D3144) else Kit.color("#8892A2") ?: Color.Gray
    val ring = if (dark) Color(0xFF7D7387) else Color(0xFFA8B0BE)
    val flecks = list(more, "glitter").ifEmpty { listOf(Color.White) }
    val beads = list(more, "beads").ifEmpty { listOf(Color(0xFFFF5FAE)) }

    private val pots = more?.get("gloss") as? JsonObject
    /** Each reading has its color, the same on every page. */
    fun gloss(id: String): List<Color> = list(pots, when (id) { "disk", "storage" -> "storage"; "mem", "memory" -> "memory"; "thermal", "sensors", "heat" -> "heat"; "cpu", "processor" -> "processor"; "network", "wifi" -> "network"; "battery" -> "battery"; else -> "storage" })
        .takeIf { it.size == 2 } ?: listOf(Color(0xFFFF86C1), Color(0xFFD3127B))
    private val pans = more?.get("pans") as? JsonObject
    fun pan(k: String): Color = Kit.color((pans?.get(k) as? JsonPrimitive)?.contentOrNull) ?: Color(0xFFD3127B)

    fun bulb(l: Level?): List<Color> = when (l) {
        null -> if (dark) listOf(Color(0xFF6A5A66), Color(0xFF54434F), Color(0xFF3E2E39)) else listOf(Color(0xFFF4F1F4), Color(0xFFDDD7DD), Color(0xFFC4BCC5))
        Level.Normal -> list(more, "bulb").takeIf { it.size == 3 } ?: listOf(Color.White, Color(0xFFFFF1B8), Color(0xFFFFD36B))
        Level.Elevated -> listOf(Color.White, Color(0xFFFFC46B), Color(0xFFF58A16))
        Level.Critical -> listOf(Color.White, Color(0xFFCDB0FF), Color(0xFF8453D1))
    }
    fun bulbLight(l: Level?): Color? = when (l) { null -> null; Level.Normal -> kit?.color("bulbLight", false) ?: Color(0xFFFFE48F); Level.Elevated -> Color(0xFFFFA63D); Level.Critical -> Color(0xFFA97BFF) }
}

internal val coat: Coat @Composable get() = Cases.coat(Triage.palette.dark)

/** What's here lies on the case itself: its buttons are the round ones with a dark edge. */
internal val LocalOnCase = compositionLocalOf { false }
/** Inside the shell, which has already drawn the case and the page. */
internal val LocalHoused = compositionLocalOf { false }
/** The tray stands at the left: a tablet, or a phone on its side. */
internal val LocalWide = compositionLocalOf { false }
/** This page draws its own sheets on the case. */
internal val LocalBare = compositionLocalOf { false }
/** The AI's question. */
internal val LocalAsk = compositionLocalOf { false }
/** The page on screen, for the pan in a question that comes from it. */
internal val LocalRoute = compositionLocalOf { "" }

// MARK: Drawing helpers

/** Where a CSS gradient at this angle begins and ends in a box. */
private fun ends(degrees: Float, size: Size): Pair<Offset, Offset> {
    val a = Math.toRadians(degrees.toDouble()); val x = sin(a).toFloat(); val y = -cos(a).toFloat()
    val half = (abs(size.width * x) + abs(size.height * y)) / 2; val mid = Offset(size.width / 2, size.height / 2)
    return Offset(mid.x - x * half, mid.y - y * half) to Offset(mid.x + x * half, mid.y + y * half)
}
internal fun slant(degrees: Float, size: Size, vararg stops: Pair<Float, Color>): Brush { val (a, b) = ends(degrees, size); return Brush.linearGradient(*stops, start = a, end = b) }

internal fun round(at: Rect, tl: Float, tr: Float = tl, br: Float = tl, bl: Float = tl) = RoundRect(at, CornerRadius(tl), CornerRadius(tr), CornerRadius(br), CornerRadius(bl))
internal fun RoundRect.path() = Path().also { it.addRoundRect(this) }
/** The same shape, larger by [by] on every side. */
internal fun RoundRect.out(by: Float) = RoundRect(Rect(left - by, top - by, right + by, bottom + by), grow(topLeftCornerRadius, by), grow(topRightCornerRadius, by), grow(bottomRightCornerRadius, by), grow(bottomLeftCornerRadius, by))
private fun grow(r: CornerRadius, by: Float) = CornerRadius((r.x + by).coerceAtLeast(0f))

/**
 * A soft light or shade along the edge of a rounded shape: a strip for each side and a quarter ring for each corner, each one
 * gradient, so it's smooth, cheap to draw, and nothing is blurred. [outside]: around the shape instead of just inside it.
 */
internal class Rim(private val at: RoundRect, private val color: Color, reach: Float, private val outside: Boolean = false) {
    private class Part(val brush: Brush, val at: Offset, val size: Size, val from: Float)
    private val parts = ArrayList<Part>()

    init {
        val r = minOf(reach, at.width / 2, at.height / 2).coerceAtLeast(0.5f); val clear = color.copy(alpha = 0f); val soft = color.copy(alpha = color.alpha * 0.36f)
        val tl = at.topLeftCornerRadius.x; val tr = at.topRightCornerRadius.x; val br = at.bottomRightCornerRadius.x; val bl = at.bottomLeftCornerRadius.x
        fun strip(x: Float, y: Float, w: Float, h: Float, a: Offset, b: Offset) { if (w > 0 && h > 0) parts.add(Part(Brush.linearGradient(0f to color, 0.45f to soft, 1f to clear, start = a, end = b), Offset(x, y), Size(w, h), -1f)) }
        val o = if (outside) -r else r
        strip(at.left + tl, minOf(at.top, at.top + o), at.width - tl - tr, r, Offset(0f, at.top), Offset(0f, at.top + o)); strip(at.left + bl, minOf(at.bottom, at.bottom - o), at.width - bl - br, r, Offset(0f, at.bottom), Offset(0f, at.bottom - o))
        strip(minOf(at.left, at.left + o), at.top + tl, r, at.height - tl - bl, Offset(at.left, 0f), Offset(at.left + o, 0f)); strip(minOf(at.right, at.right - o), at.top + tr, r, at.height - tr - br, Offset(at.right, 0f), Offset(at.right - o, 0f))
        fun corner(x: Float, y: Float, k: Float, from: Float) {
            if (k < 1f) return
            val all = if (outside) k + r else k; val e = if (outside) k / all else ((k - r) / k).coerceAtLeast(0f); val m = Offset(x, y)
            // outside, the gradient's own end lies past what's drawn: some phones speckle the ring where it ends
            val far = 1.5f; val brush = if (outside) Brush.radialGradient(0f to color, e / far to color, (e + (1 - e) * 0.45f) / far to soft, 1f / far to clear, 1f to clear, center = m, radius = all * far) else Brush.radialGradient(0f to clear, e to clear, e + (1 - e) * 0.55f to soft, 1f to color, center = m, radius = all)
            // outside it fades to nothing by itself, so a plain square does: an arc's own edge showed as a dotted line
            if (outside) parts.add(Part(brush, Offset(if (from == 180f || from == 90f) x - all else x, if (from >= 180f) y - all else y), Size(all, all), -1f))
            else parts.add(Part(brush, Offset(x - all, y - all), Size(all * 2, all * 2), from))
        }
        corner(at.left + tl, at.top + tl, tl, 180f); corner(at.right - tr, at.top + tr, tr, 270f); corner(at.right - br, at.bottom - br, br, 0f); corner(at.left + bl, at.bottom - bl, bl, 90f)
    }
    // what lies under the shape itself, less the four corners: those already fill theirs from the middle out, so no edge shows twice
    private val ground = if (!outside) null else Path().apply {
        val tl = at.topLeftCornerRadius.x; val tr = at.topRightCornerRadius.x; val br = at.bottomRightCornerRadius.x; val bl = at.bottomLeftCornerRadius.x
        moveTo(at.left + tl, at.top); lineTo(at.right - tr, at.top); lineTo(at.right - tr, at.top + tr); lineTo(at.right, at.top + tr)
        lineTo(at.right, at.bottom - br); lineTo(at.right - br, at.bottom - br); lineTo(at.right - br, at.bottom); lineTo(at.left + bl, at.bottom)
        lineTo(at.left + bl, at.bottom - bl); lineTo(at.left, at.bottom - bl); lineTo(at.left, at.top + tl); lineTo(at.left + tl, at.top + tl); close()
    }
    fun draw(s: DrawScope) { ground?.let { s.drawPath(it, color) }; for (p in parts) if (p.from < 0) s.drawRect(p.brush, p.at, p.size) else s.drawArc(p.brush, p.from, 90f, true, p.at, p.size) }
}

/** The shade inside something sunk: even all round, and a little deeper under its top edge. */
private class Shade(at: RoundRect, color: Color, private val reach: Float) {
    private val ring = Rim(at, color.copy(alpha = color.alpha * 0.62f), reach); private val body = at.path(); private val top = at.top; private val deep = reach * 1.5f
    private val under = Brush.verticalGradient(0f to color.copy(alpha = color.alpha * 0.55f), 0.45f to color.copy(alpha = color.alpha * 0.2f), 1f to color.copy(alpha = 0f), startY = top, endY = top + deep)
    fun draw(s: DrawScope) { ring.draw(s); s.clipRect(top = top, bottom = top + deep) { drawPath(body, under) } }
}

private fun parse(d: String) = PathParser().parsePathString(d).toPath()

// MARK: The case

/** The case and its glitter are one picture, drawn once for each size, color, and light. */
private object Moulding {
    private data class Key(val w: Int, val h: Int, val name: String, val dark: Boolean, val glitter: Boolean)
    private val kept = object : LinkedHashMap<Key, ImageBitmap>(4, 0.75f, true) { override fun removeEldestEntry(e: MutableMap.MutableEntry<Key, ImageBitmap>?) = size > 2 }

    fun of(size: Size, density: Float, c: Coat, glitter: Boolean): ImageBitmap {
        val w = (size.width / density).roundToInt().coerceAtLeast(1); val h = (size.height / density).roundToInt().coerceAtLeast(1)
        return kept.getOrPut(Key(w, h, c.name, c.dark, glitter)) { draw(w, h, minOf(density, if (w >= 700) 1.6f else 2.4f), c, glitter) }
    }

    private fun draw(w: Int, h: Int, k: Float, c: Coat, glitter: Boolean): ImageBitmap {
        val map = Bitmap.createBitmap((w * k).roundToInt().coerceAtLeast(1), (h * k).roundToInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val g = android.graphics.Canvas(map); g.scale(k, k)
        val (a, b) = ends(170f, Size(w.toFloat(), h.toFloat()))
        g.drawRect(0f, 0f, w.toFloat(), h.toFloat(), Paint().apply { isDither = true; shader = LinearGradient(a.x, a.y, b.x, b.y, c.case.map { it.toArgb() }.toIntArray(), floatArrayOf(0f, 0.43f, 1f), Shader.TileMode.CLAMP) })
        if (glitter) {
            // the same flecks every time: tiny diamonds, 460 on a phone and about 900 on a tablet
            val r = Random(5); val pen = Paint(Paint.ANTI_ALIAS_FLAG); val p = android.graphics.Path(); val sizes = floatArrayOf(0.7f, 0.9f, 1.1f, 1.5f)
            repeat((w * h * 0.0014f).roundToInt().coerceIn(120, 960)) {
                val x = r.nextFloat() * w; val y = r.nextFloat() * h; val s = sizes[r.nextInt(4)]; val f = c.flecks[r.nextInt(c.flecks.size)]
                pen.color = f.copy(alpha = (0.35f + 0.6f * r.nextFloat()) * if (c.dark) 0.6f else 1f).toArgb()
                p.rewind(); p.moveTo(x, y - s); p.lineTo(x + s, y); p.lineTo(x, y + s); p.lineTo(x - s, y); p.close(); g.drawPath(p, pen)
            }
        }
        return map.asImageBitmap()
    }
}

/**
 * The glittery case, from edge to edge. [over]: a window over the app, which Android measures short of the screen's edges: it
 * shows the app's own case, in the same place, so nothing changes where the window ends.
 */
@Composable
internal fun Modifier.vanity(over: Boolean = false): Modifier {
    val c = coat; val glitter = rememberExtra(GLITTER)
    if (!over) return drawWithCache {
        val pic = Moulding.of(size, density, c, glitter); val all = IntSize(size.width.roundToInt(), size.height.roundToInt())
        onDrawBehind { drawImage(pic, dstSize = all) }
    }
    val view = LocalView.current; val app = LocalContext.current.activity()?.window?.decorView; val at = remember { mutableStateOf(IntOffset.Zero) }
    return onGloballyPositioned { val w = IntArray(2); view.getLocationOnScreen(w); val q = it.positionInWindow(); val m = IntOffset(w[0] + q.x.roundToInt(), w[1] + q.y.roundToInt()); if (at.value != m) at.value = m }.drawWithCache {
        val all = if (app != null && app.width > 0) IntSize(app.width, app.height) else IntSize(size.width.roundToInt(), size.height.roundToInt())
        val pic = Moulding.of(Size(all.width.toFloat(), all.height.toFloat()), density, c, glitter)
        onDrawBehind { drawImage(pic, dstOffset = IntOffset(-at.value.x, -at.value.y), dstSize = all) }
    }
}
private fun Context.activity(): Activity? { var c: Context? = this; while (c is ContextWrapper) { if (c is Activity) return c; c = c.baseContext }; return null }

/** Something laid over the window that a question or a cover came from. Android measures their own windows a little short; this reaches every edge, and goes when they do. */
@Composable
private fun Over(vararg keys: Any?, make: (View) -> Drawable) {
    val view = LocalView.current
    DisposableEffect(view, *keys) {
        val root = view.rootView; val sheet = make(root).apply { setBounds(0, 0, root.width, root.height) }
        root.overlay.add(sheet)
        onDispose { root.overlay.remove(sheet) }
    }
}
/** The plum shade under a question. */
@Composable internal fun Veil() { val shade = coat.shade; Over(shade) { ColorDrawable(shade.toArgb()) } }
/** The case itself, behind a page that covers the app. */
@Composable
internal fun Curtain() {
    val c = coat; val glitter = rememberExtra(GLITTER); val d = LocalDensity.current.density
    Over(c, glitter) { root -> BitmapDrawable(root.resources, Moulding.of(Size(root.width.toFloat(), root.height.toFloat()), d, c, glitter).asAndroidBitmap()) }
}

/** A page sunk into the case, and everything in it cut to its corners. */
@Composable
internal fun Modifier.sunk(tl: Dp, tr: Dp = tl, br: Dp = tl, bl: Dp = tl, fill: Color = coat.page): Modifier {
    val c = coat
    return drawWithCache {
        val at = round(Rect(Offset.Zero, size), tl.toPx(), tr.toPx(), br.toPx(), bl.toPx()); val line = 2.dp.toPx(); val rim = at.out(line / 2).path(); val body = at.path(); val shade = Shade(at, c.well.copy(alpha = if (c.dark) 0.6f else 0.42f), 6.dp.toPx())
        // the shade lies over what's in it, so a page that paints its own ground doesn't cut it off
        onDrawWithContent { drawPath(body, fill); drawPath(rim, c.rim, style = Stroke(line + 0.5f)); drawContent(); shade.draw(this) }
    }.clip(RoundedCornerShape(tl, tr, br, bl))
}

/** A white card with a thin pink edge. */
internal fun Modifier.card(c: Coat, corner: Dp = 20.dp, fill: Color = c.white, edge: Color = c.line, line: Dp = 1.5.dp): Modifier = drawWithCache {
    val w = line.toPx(); val at = round(Rect(Offset.Zero, size), minOf(corner.toPx(), size.minDimension / 2)); val body = at.path(); val pen = at.out(-w / 2).path(); val shade = Shade(at, c.well.copy(alpha = if (c.dark) 0.45f else 0.24f), 4.dp.toPx())
    onDrawBehind { drawPath(body, fill); shade.draw(this); drawPath(pen, edge, style = Stroke(w)) }
}

/** The pink tray Home's cards lie in. */
internal fun Modifier.palette(c: Coat, corner: Dp = 28.dp): Modifier = drawWithCache {
    val at = round(Rect(Offset.Zero, size), corner.toPx()); val body = at.path(); val rim = at.out(1.5.dp.toPx()).path(); val fill = slant(135f, size, 0f to c.palette[0], 1f to c.palette[1])
    val lip = at.out(-1.dp.toPx()).path(); val light = Brush.verticalGradient(0f to Color.White.copy(alpha = if (c.dark) 0.2f else 0.9f), 1f to Color.Transparent, startY = 0f, endY = 12.dp.toPx())
    onDrawBehind { drawPath(rim, c.rim); drawPath(body, fill); drawPath(lip, light, style = Stroke(2.dp.toPx())) }
}

// MARK: Metal, the mirror, and its bulbs

private fun Coat.bar() = Brush.verticalGradient(0f to metal[0], 0.35f to lerp(metal[1], metal[4], 0.4f), 0.72f to metal[3], 1f to metal[4])

/** Half of the hinge. */
internal fun Modifier.hinge(c: Coat): Modifier = drawWithCache {
    val at = round(Rect(Offset.Zero, size), size.height / 2); val body = at.path(); val rim = at.out(1.dp.toPx()).path(); val fill = c.bar()
    onDrawBehind { drawPath(rim, c.metalEdge); drawPath(body, fill) }
}

/** A mirror in a silver frame. The bulbs along its top are the state: warm when Calm, amber when Busy, violet when Working hard, and out with no reading. */
@Composable
internal fun Mirror(modifier: Modifier, corner: Dp = 30.dp, frame: Dp = 7.dp, bulbs: Int = 0, level: Level? = Level.Normal, content: @Composable BoxScope.() -> Unit) {
    val c = coat
    Box(modifier.drawWithCache {
        val f = frame.toPx(); val d = 1.dp.toPx(); val at = round(Rect(Offset.Zero, size), corner.toPx()); val body = at.path(); val rim = at.out(1.5f * d).path(); val metal = c.metal
        val silver = slant(135f, size, 0f to metal[0], 0.22f to metal[1], 0.4f to metal[2], 0.62f to metal[3], 0.8f to metal[4], 1f to metal[5])
        val pane = round(Rect(f, f, size.width - f, size.height - f), (corner - frame).toPx()); val glass = pane.path(); val room = Size(size.width - 2 * f, size.height - 2 * f)
        val tint = slant(160f, room, 0f to c.mirror[0], 0.55f to c.mirror[1], 1f to c.mirror[2]); val shine = Color.White.copy(alpha = if (c.dark) 0.07f else 0.69f); val none = shine.copy(alpha = 0f)
        val gleam = slant(118f, room, 0f to none, 0.558f to none, 0.562f to shine, 0.628f to shine, 0.632f to none, 0.658f to none, 0.662f to shine, 0.678f to shine, 0.682f to none, 1f to none)
        val hole = Path().also { it.addPath(glass, Offset(-f, -f)) }; val shade = Shade(pane, c.deepShade(), 6 * d); val drop = Rim(at, c.drop.copy(alpha = if (c.dark) 0.5f else 0.27f), 9 * d, outside = true)
        val lamp = c.bulb(level); val light = c.bulbLight(level); val r = 10 * d; val first = size.width * if (bulbs > 5) 0.068f else 0.132f
        val spots = List(bulbs) { i -> Offset(first + (size.width - 2 * first) * i / (bulbs - 1).coerceAtLeast(1), -d) }
        val halos = spots.map { s -> light?.let { Brush.radialGradient(0f to it.copy(alpha = 0.85f), 0.5f to it.copy(alpha = 0.6f), 1f to it.copy(alpha = 0f), center = s, radius = 24 * d) } }
        val globes = spots.map { s -> Brush.radialGradient(0f to lamp[0], 0.3f to lamp[0], 0.55f to lamp[1], 1f to lamp[2], center = Offset(s.x - 2 * d, s.y - 3 * d), radius = 13 * d) }
        onDrawBehind {
            translate(0f, 4 * d) { drop.draw(this) }
            drawPath(rim, c.metalEdge); drawPath(body, silver)
            spots.forEachIndexed { i, s -> halos[i]?.let { drawCircle(it, 24 * d, s) }; drawCircle(c.metal[1], r + 2 * d, s); drawCircle(globes[i], r, s) }
            translate(f, f) { drawPath(hole, tint); drawPath(hole, gleam) }
            shade.draw(this)
        }
    }.padding(frame).clip(RoundedCornerShape(corner - frame)), content = content)
}
private val Coat.drop get() = (if (dark) Color.Black else Color(0xFF7A0F4C)).copy(alpha = 0.07f)
private fun Coat.deepShade() = (if (dark) Color.Black else Color(0xFF7A0F4C)).copy(alpha = if (dark) 0.5f else 0.3f)

// MARK: Lip gloss

/** Flecks in a tube, as parts of its width and height. */
private val specks: List<FloatArray> = Random(73).let { r -> List(46) { floatArrayOf(r.nextFloat(), r.nextFloat(), listOf(0.7f, 0.9f, 1.1f, 1.5f)[r.nextInt(4)], 0.35f + 0.6f * r.nextFloat(), r.nextInt(4).toFloat()) } }

/**
 * Every bar is a clear tube of lip gloss lying down, with its silver cap at the right. Under 140 wide the cap is left off.
 * [mark]: where Triage speaks up. [from]: the gloss starts here instead of at the end (it's on its way). [drift]: how far the flecks have moved, 0 to 1.
 */
@Composable
internal fun Tube(fraction: Float, gloss: List<Color>, modifier: Modifier = Modifier, mark: Float? = null, tall: Dp = 28.dp, cap: Boolean = true, drift: State<Float>? = null, from: State<Float>? = null) {
    val c = coat; val glitter = rememberExtra(GLITTER)
    Box(modifier.fillMaxWidth().height(tall).drawWithCache {
        val d = 1.dp.toPx(); val lid = if (cap && size.width >= 140 * d) 58 * d else 0f; val w = size.width - lid; val h = size.height; val far = if (lid > 0) 5 * d else h / 2
        val at = round(Rect(0f, 0f, w, h), h / 2, far, far, h / 2); val tube = at.path(); val pen = at.out(-0.75f * d).path(); val g = c.glass
        val clear = Brush.verticalGradient(0f to g[0].copy(alpha = 0.85f), 0.45f to g[1], 1f to g[2])
        val inset = 4 * d; val long = if (fraction <= 0f && from == null) 0f else (w * fraction.coerceIn(0f, 1f) - inset).coerceIn(minOf(10 * d, w - 2 * inset), (w - 2 * inset).coerceAtLeast(1f))
        val color = Brush.verticalGradient(gloss, inset, h - inset); val fill = round(Rect(inset, inset, inset + long, h - inset), (h / 2 - inset), if (lid > 0) 4 * d else h / 2 - inset, if (lid > 0) 4 * d else h / 2 - inset, h / 2 - inset).path()
        val shine = Color.White.copy(alpha = if (c.dark) 0.34f else 0.72f); val top = h * 0.18f; val gleam = (h * 0.18f).coerceAtLeast(2 * d)
        val capAt = round(Rect(w, 2 * d, size.width, h - 2 * d), 2 * d, 7 * d, 7 * d, 2 * d); val capBody = capAt.path(); val capPen = capAt.out(-0.5f * d).path(); val silver = c.bar()
        val fleck = if (!glitter) emptyList() else specks.map { s -> val r = s[2] * d; Triple(Offset(s[0], s[1] * (h - 2 * inset) + inset), Path().apply { moveTo(0f, -r); lineTo(r, 0f); lineTo(0f, r); lineTo(-r, 0f); close() }, c.flecks[s[4].toInt() % c.flecks.size].copy(alpha = s[3])) }
        val spread = maxOf(w, 200 * d) * 1.1f
        onDrawBehind {
            translate(0f, 2 * d) { drawPath(tube, c.drop.copy(alpha = 0.12f)); if (lid > 0) drawPath(capBody, c.drop.copy(alpha = 0.12f)) }
            drawPath(tube, clear)
            if (long > 0f) clipPath(tube) {
                translate((from?.value ?: 0f) * (w - inset), 0f) {
                    drawPath(fill, color)
                    if (fleck.isNotEmpty()) clipPath(fill) { val go = (drift?.value ?: 0f) * spread; for ((p, shape, ink) in fleck) translate((p.x * spread + go) % spread, p.y) { drawPath(shape, ink) } }
                }
            }
            if (w > 24 * d) drawRoundRect(shine, Offset(h * 0.43f, top), Size((w - h * 0.43f - 8 * d).coerceAtLeast(0f), gleam), CornerRadius(gleam / 2))
            if (mark != null && mark > 0.02f && mark < 0.98f) drawRect(c.deep, Offset(w * mark - d, 0f), Size(2 * d, h))
            drawPath(pen, c.hem, style = Stroke(1.5f * d))
            if (lid > 0) {
                drawPath(capBody, silver)
                clipPath(capBody) { var x = w + 5 * d; while (x < size.width) { drawRect(c.metalEdge.copy(alpha = 0.22f), Offset(x, 0f), Size(d, h)); x += 6 * d } }
                drawPath(capPen, c.metalEdge, style = Stroke(d))
            }
        }
    })
}

// MARK: Pans of color

/** A pan of pressed color in a silver ring, with a white picture. [side] is the color's own size: the ring is around it. */
@Composable
internal fun Pan(icon: IconSpec?, color: Color, side: Dp, modifier: Modifier = Modifier, down: Boolean = false, content: @Composable () -> Unit = {}) {
    val c = coat; val gap = if (side >= 48.dp) 3.dp else 2.dp; val ring = if (side >= 48.dp) 2.dp else 1.5.dp
    Box(modifier.size(side + (gap + ring) * 2).drawWithCache {
        val r = side.toPx() / 2; val o = Offset(size.width / 2, size.height / 2); val light = Offset(o.x - r * 0.28f, o.y - r * 0.5f)
        val glow = Brush.radialGradient(0f to Color.White.copy(alpha = 0.66f), 0.16f to Color.White.copy(alpha = 0.6f), 1f to Color.White.copy(alpha = 0f), center = light, radius = r * 0.92f)
        val low = Brush.verticalGradient(0f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.18f), startY = o.y + r * 0.35f, endY = o.y + r); val disc = Path().apply { addOval(Rect(o, r)) }
        onDrawBehind {
            drawCircle(c.ring, r + gap.toPx() + ring.toPx(), o); drawCircle(if (c.dark) c.page else Color.White, r + gap.toPx(), o); drawCircle(color, r, o); drawPath(disc, low)
            if (!down) drawPath(disc, glow) else drawCircle(Color.Black.copy(alpha = 0.16f), r, o)
        }
    }, contentAlignment = Alignment.Center) {
        if (icon != null) LocalSkin.current.Icon(icon, null, Modifier.size(side * if (side >= 58.dp) 0.5f else 0.56f), Color.White) else content()
    }
}

// MARK: Candy: things you press

/** A raspberry pill with a shine and a dark lower edge, or the white one with a pink edge. Pressed, it goes down onto its edge. */
internal fun Modifier.candy(c: Coat, main: Boolean, fill: List<Color> = c.candy, down: Boolean = false, corner: Dp = 27.dp, focus: Boolean = false): Modifier = drawWithCache {
    val d = 1.dp.toPx(); val at = round(Rect(Offset.Zero, size), minOf(corner.toPx(), size.height / 2, size.width / 2)); val body = at.path(); val h = size.height
    val drop = (1..3).map { at.out(it * d).path() }
    if (main) {
        val face = Brush.verticalGradient(0f to fill[0], 0.55f to fill[1], 1f to fill[2]); val lip = at.out(-d).path()
        val light = Brush.verticalGradient(0f to lerp(fill[0], Color.White, 0.66f), 1f to fill[0].copy(alpha = 0f), startY = 0f, endY = minOf(h * 0.4f, 16 * d)); val low = Brush.verticalGradient(0f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.2f), startY = h - 7 * d, endY = h)
        val under = if (fill === c.candy) c.under else lerp(fill[2], Color.Black, 0.5f)
        onDrawBehind {
            if (!down) { translate(0f, 4 * d) { for (p in drop) drawPath(p, c.drop) }; translate(0f, 2 * d) { drawPath(body, under) } }
            translate(0f, if (down) 2 * d else 0f) { drawPath(body, face); drawPath(body, low); drawPath(lip, light, style = Stroke(2 * d)); if (down) drawPath(body, Color.Black.copy(alpha = 0.1f)) }
            if (focus) drawPath(at.out(3 * d).path(), c.deep, style = Stroke(2.5f * d))
        }
    } else {
        val face = Brush.verticalGradient(listOf(c.softTop, c.softLow)); val pen = at.out(-0.75f * d).path(); val low = Brush.verticalGradient(0f to Color.Transparent, 1f to c.softEdge.copy(alpha = 0.4f), startY = h - 6 * d, endY = h)
        onDrawBehind {
            if (!down) translate(0f, 2 * d) { for (p in drop) drawPath(p, c.drop.copy(alpha = 0.035f)) }
            translate(0f, if (down) 2 * d else 0f) { drawPath(body, face); drawPath(body, low); if (down) drawPath(body, c.pick); drawPath(pen, c.softEdge, style = Stroke(1.5f * d)) }
            if (focus) drawPath(at.out(3 * d).path(), c.deep, style = Stroke(2.5f * d))
        }
    }
}

/** The chosen tab: a block of raspberry with a light along its top. */
internal fun Modifier.block(fill: List<Color>, corner: Dp = 18.dp): Modifier = drawWithCache {
    val d = 1.dp.toPx(); val at = round(Rect(Offset.Zero, size), corner.toPx()); val body = at.path(); val lip = at.out(-d).path(); val face = Brush.verticalGradient(0f to fill[0], 0.6f to fill[1], 1f to fill[2])
    val light = Brush.verticalGradient(0f to lerp(fill[0], Color.White, 0.66f), 1f to fill[0].copy(alpha = 0f), startY = 0f, endY = 16 * d)
    onDrawBehind { drawPath(body, face); drawPath(lip, light, style = Stroke(2 * d)) }
}

/** A round button on the case: Alerts, Back, and Help. */
internal fun Modifier.puff(c: Coat, down: Boolean, focus: Boolean): Modifier = drawWithCache {
    val d = 1.dp.toPx(); val r = size.minDimension / 2; val o = Offset(size.width / 2, size.height / 2); val face = Brush.verticalGradient(listOf(c.softTop, c.softLow)); val low = Brush.verticalGradient(0f to Color.Transparent, 1f to c.softEdge.copy(alpha = 0.35f), startY = size.height - 9 * d, endY = size.height)
    onDrawBehind { drawCircle(c.edge, r, o); drawCircle(face, r - 1.5f * d, o); drawCircle(low, r - 1.5f * d, o); if (down) drawCircle(c.pick, r - 1.5f * d, o); if (focus) drawCircle(c.deep, r + 2 * d, o, style = Stroke(2.5f * d)) }
}

// MARK: Small things on the case

private const val WINGS = "M29 24C24 6 6 1 3 9s4 18 25 17C10 27 7 38 14 43s14-6 15-17zM31 24C36 6 54 1 57 9s-4 18-25 17c18 1 21 12 14 17s-14-6-15-17z"
private const val GLINTS = "M27 21C22 11 13 8 11 12s5 9 16 9zM33 21c5-10 14-13 16-9s-5 9-16 9z"

/** A butterfly hair clip, our own drawing, [wide] across. It's only a picture: a touch goes through it. */
@Composable
internal fun Butterfly(wide: Dp, turn: Float, modifier: Modifier = Modifier, lime: Boolean = false) {
    val c = coat
    val wing = (if (lime) Color(0xFFC6E85A) else Color(0xFF7FE0E6)).let { if (c.dark) lerp(it, Color.Black, 0.25f) else it }; val glint = (if (lime) Color(0xFFF1FBC9) else Color(0xFFD9FBFC)).let { if (c.dark) lerp(it, Color.Black, 0.2f) else it }
    Box(modifier.size(wide, wide * 0.8f).drawWithCache {
        val k = size.width / 60f; val wings = parse(WINGS); val glints = parse(GLINTS); val ink = Color(0xFF7A0F4C); val pen = Stroke(2f, join = StrokeJoin.Round)
        onDrawBehind {
            rotate(turn) { scale(k, k, Offset.Zero) {
                drawPath(wings, wing); drawPath(glints, glint); drawPath(wings, ink, style = pen)
                drawRoundRect(Color.White, Offset(27.5f, 13f), Size(5f, 27f), CornerRadius(2.5f)); drawRoundRect(ink, Offset(27.5f, 13f), Size(5f, 27f), CornerRadius(2.5f), style = pen)
            } }
        }
    })
}

/** A four-pointed glint, [reach] from its middle to a tip. */
@Composable
internal fun Glint(reach: Dp, modifier: Modifier = Modifier, dark: Boolean = coat.dark) = Box(modifier.size(reach * 2).drawWithCache {
    val star = parse("M10 0C10.9 7.8 12.2 9.1 20 10 12.2 10.9 10.9 12.2 10 20 9.1 12.2 7.8 10.9 0 10 7.8 9.1 9.1 7.8 10 0z"); val k = size.width / 20f
    onDrawBehind { scale(k, k, Offset.Zero) { drawPath(star, Color.White.copy(alpha = if (dark) 0.5f else 1f)) } }
})

/** Our mark on a tablet's bar: a little pink screen with the pulse on it. */
@Composable
internal fun Mark(modifier: Modifier = Modifier) = Box(modifier.size(34.dp).drawWithCache {
    val beat = parse("M8.5 16h4l1.500-2 2 5.500 2.500-9 2 6 1-.5h4"); val k = size.width / 34f; val ink = Color(0xFF7A0F4C)
    onDrawBehind { scale(k, k, Offset.Zero) {
        drawRoundRect(Color(0xFFFF5FAE), Offset(3f, 4f), Size(28f, 22f), CornerRadius(7f)); drawRoundRect(ink, Offset(3f, 4f), Size(28f, 22f), CornerRadius(7f), style = Stroke(2f)); drawRoundRect(Color(0xFF4A0B33), Offset(7f, 8f), Size(20f, 14f), CornerRadius(4f))
        drawPath(beat, Color(0xFFFFC2E0), style = Stroke(1.8f, join = StrokeJoin.Round, cap = androidx.compose.ui.graphics.StrokeCap.Round)); drawRoundRect(ink, Offset(10.5f, 28f), Size(13f, 3f), CornerRadius(1.5f))
    } }
})
