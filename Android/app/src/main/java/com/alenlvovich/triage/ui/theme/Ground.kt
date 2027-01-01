package com.alenlvovich.triage.ui.theme

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.view.View
import androidx.compose.foundation.background
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.GroundMath
import com.alenlvovich.triage.core.Rgb
import com.alenlvovich.triage.ui.skin.Kit
import com.alenlvovich.triage.ui.skin.Skin
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Settings › Appearance, this phone only: your own color under everything ("" is the theme's), a wallpaper ("" for none, one of ours, or
 * "own") and how strong it is, and colors turned over: "", "smart" (light and dark swap), or "full".
 */
data class GroundSet(val back: String = "", val paper: String = "", val strength: Float = 0.7f, val invert: String = "", val stamp: Long = 0)

/** What's under everything. The rules are GroundMath's. The Mac and iPhone: Ground.swift. */
object Ground {
    data class Paper(val id: String, val title: String, val what: String)
    val papers = listOf(
        Paper("longline", "Long Line", "One line that's a pulse, then the city, then a pulse again"), Paper("waiting", "Waiting Room", "Everybody here is a little unwell"),
        Paper("platter", "Platter", "A hard disk with its lid off"), Paper("night", "Night Shift", "The servers are on, and somebody's keeping them company"), Paper("hot", "Hot Spots", "A circuit board, mapped like mountains"),
    )

    // colors

    private fun Color.rgb() = Rgb.of(toArgb())
    private fun words(p: Palette) = GroundMath.Words(p.text.compositeOver(p.bg).rgb(), p.secondary.compositeOver(p.bg).rgb(), p.bg.rgb())
    /** In a theme with both, your color says whether it's light or dark. null: nothing to say. */
    fun dark(pick: Rgb?, skin: Skin): Boolean? = if (pick == null || !skin.modes) null else GroundMath.darker(pick, words(skin.palette(false)), words(skin.palette(true)))
    /** A theme's colors, moved to suit your background. Its words stay as they are, and the background is the nearest shade they can be read on. */
    fun dress(p: Palette, pick: Rgb?): Palette {
        if (pick == null) return p
        val w = words(p); val g = GroundMath.readable(pick, w.ink, w.dim, w.bg)
        fun near(c: Color) = Color(GroundMath.shift(c.rgb(), w, g).argb).copy(alpha = c.alpha)
        fun seen(c: Color) = Color(GroundMath.legible(c.rgb(), w.bg, g).argb).copy(alpha = c.alpha)
        val accent = seen(p.accent); val warn = seen(p.warn)
        return p.copy(bg = Color(g.argb), card = near(p.card), stroke = near(p.stroke), line = near(p.line), edge = near(p.edge), track = near(p.track), pick = near(p.pick), side = near(p.side),
            accent = accent, good = seen(p.good), warn = warn, heat = seen(p.heat),
            onAccent = if (accent == p.accent) p.onAccent else Readable.on(accent), onWarn = if (warn == p.warn) p.onWarn else Readable.on(warn))
    }

    // wallpaper

    fun own(c: Context) = File(c.filesDir, "wallpaper.jpg")
    private var made: Pair<String, ImageBitmap>? = null
    fun ready(key: String): ImageBitmap? = made?.takeIf { it.first == key }?.second

    /** The wallpaper as this theme wears it, for a page that's wide or tall. [small]: for the little pictures in Settings. */
    fun image(c: Context, key: String, p: Palette, set: GroundSet, wide: Boolean, small: Boolean = false): ImageBitmap? = runCatching {
        val w = words(p); val g = w.bg; val out: Bitmap
        if (set.paper == "own") {
            val f = own(c); if (!f.exists()) return null
            val smart = set.invert == "smart"
            // with light and dark swapped, the picture is for the page as it ends up, and is turned over once more on the way
            val dim = if (smart) GroundMath.swap(w.dim) else w.dim; val page = if (smart) GroundMath.swap(g) else g; val light = (GroundMath.lum(w.ink) < GroundMath.lum(g)) != smart
            val lut = GroundMath.photo(dim, light, GroundMath.target(dim, page, set.strength.toDouble()))
            out = redraw(BitmapFactory.decodeFile(f.path, BitmapFactory.Options().apply { if (small) inSampleSize = 8 }) ?: return null) { v ->
                val n = Rgb(lut[v shr 16 and 0xFF], lut[v shr 8 and 0xFF], lut[v and 0xFF]); (if (smart) GroundMath.swap(n) else n).argb
            }
        } else {
            val b = Kit.read("wallpapers/${set.paper}-${if (wide) "wide" else "tall"}.png") ?: return null
            val ac = p.accent.rgb(); val go = GroundMath.target(w.dim, g, set.strength.toDouble()); val a = GroundMath.reach(w.ink, g, w.dim, go); val k = GroundMath.reach(ac, g, w.dim, go)
            fun mix(x: Int, y: Int) = FloatArray(256) { (x + (y - x) * a * it / 255).toFloat() }
            val r = mix(g.r, w.ink.r); val gr = mix(g.g, w.ink.g); val bl = mix(g.b, w.ink.b)
            out = redraw(BitmapFactory.decodeByteArray(b, 0, b.size, BitmapFactory.Options().apply { inScaled = false; if (small) inSampleSize = 4 }) ?: return null) { v ->
                val i = v shr 16 and 0xFF; val m = ((v shr 8 and 0xFF) / 255f * k).toFloat()
                (0xFF shl 24) or ((r[i] + (ac.r - r[i]) * m).toInt() shl 16) or ((gr[i] + (ac.g - gr[i]) * m).toInt() shl 8) or (bl[i] + (ac.b - bl[i]) * m).toInt()
            }
        }
        out.asImageBitmap().also { if (!small) made = key to it }
    }.getOrNull()
    private inline fun redraw(b: Bitmap, each: (Int) -> Int): Bitmap {
        val px = IntArray(b.width * b.height); b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
        for (i in px.indices) px[i] = each(px[i])
        return Bitmap.createBitmap(px, b.width, b.height, Bitmap.Config.ARGB_8888)
    }

    /** Your own picture: a copy is kept with Triage, no bigger than it needs to be and without where it was taken. Returns what went wrong. */
    fun keep(c: Context, from: Uri): String? = try {
        val b = ImageDecoder.decodeBitmap(ImageDecoder.createSource(c.contentResolver, from)) { d, info, _ ->
            d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            val k = 2400f / maxOf(info.size.width, info.size.height); if (k < 1) d.setTargetSize((info.size.width * k).toInt().coerceAtLeast(1), (info.size.height * k).toInt().coerceAtLeast(1))
        }
        val flat = Bitmap.createBitmap(b.width, b.height, Bitmap.Config.ARGB_8888); android.graphics.Canvas(flat).run { drawColor(android.graphics.Color.WHITE); drawBitmap(b, 0f, 0f, null) }      // a see-through picture sits on white
        val n = File(c.filesDir, "wallpaper.new"); n.outputStream().use { flat.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        if (n.renameTo(own(c))) null else "That picture couldn't be kept on this phone."
    } catch (e: Exception) { "That isn't a picture Triage can open." } catch (e: OutOfMemoryError) { "That picture is too big to open here." }

    // turned over

    private val full = ColorMatrix(floatArrayOf(-1f, 0f, 0f, 0f, 255f, 0f, -1f, 0f, 0f, 255f, 0f, 0f, -1f, 0f, 255f, 0f, 0f, 0f, 1f, 0f))
    private val smart = ColorMatrix(floatArrayOf(0.574f, -1.430f, -0.144f, 0f, 255f, -0.426f, -0.430f, -0.144f, 0f, 255f, -0.426f, -1.430f, 0.856f, 0f, 255f, 0f, 0f, 0f, 1f, 0f))
    internal val swapped = Paint().apply { colorFilter = ColorFilter.colorMatrix(smart) }
    internal val whole = android.graphics.Paint().apply { colorFilter = android.graphics.ColorMatrixColorFilter(full.values) }
    internal val half = android.graphics.Paint().apply { colorFilter = android.graphics.ColorMatrixColorFilter(smart.values) }
}

/** What to draw under a page: your color, your wallpaper, or both. */
class GroundPaint(val color: Color?, val image: ImageBitmap?) {
    /** Over [full], which starts at [left], [top] from here: pages made of windows look through onto one picture. */
    fun paint(s: DrawScope, full: Size = s.size, left: Float = 0f, top: Float = 0f) = with(s) {
        color?.let { drawRect(it) }
        val i = image ?: return
        val k = maxOf(full.width / i.width, full.height / i.height); val w = (i.width * k).toInt() + 1; val h = (i.height * k).toInt() + 1
        drawImage(i, dstOffset = IntOffset((left + (full.width - w) / 2).toInt(), (top + (full.height - h) / 2).toInt()), dstSize = IntSize(w, h), filterQuality = FilterQuality.Medium)
    }
}
/** null: nothing of your own, so the theme's page is as it was. */
@Composable
fun rememberGround(): GroundPaint? {
    val set by Core.theme.ground.collectAsState()
    if (set.back.isEmpty() && set.paper.isEmpty()) return null
    val p = Triage.palette; val c = LocalView.current.context.applicationContext; val screen = LocalConfiguration.current
    val wide = screen.screenWidthDp > screen.screenHeightDp * 0.85f
    val key = if (set.paper.isEmpty()) "" else "${p.id}|${p.dark}|${p.bg}|${p.accent}|$set|$wide"
    var image by remember { mutableStateOf(Ground.ready(key)) }
    LaunchedEffect(key) { image = if (key.isEmpty()) null else Ground.ready(key) ?: withContext(Dispatchers.Default) { Ground.image(c, key, p, set, wide) } }
    val color = p.bg.takeIf { set.back.isNotEmpty() }
    return remember(color, image) { GroundPaint(color, image) }
}
/** A page's own color, and yours over it. */
@Composable
fun Modifier.ground(under: Color? = null): Modifier {
    val g = rememberGround()
    val m = if (under != null && g?.color == null) background(under) else this
    return if (g == null) m else m.clipToBounds().drawBehind { g.paint(this) }
}

/** Call it inside a window (the app's own, a dialog, a menu): turns its colors over, if that's what you picked. Not while the computer's own screen is up. */
@Composable
fun TurnedWindow() {
    val set by Core.theme.ground.collectAsState(); val up by Core.theme.upright.collectAsState(); val view = LocalView.current
    if (view.isInEditMode) return
    val how = if (up) "" else set.invert
    SideEffect {
        val r = view.rootView; val paint = when (how) { "smart" -> Ground.half; "full" -> Ground.whole; else -> null }
        if (paint != null) r.setLayerType(View.LAYER_TYPE_HARDWARE, paint) else if (r.layerType == View.LAYER_TYPE_HARDWARE) r.setLayerType(View.LAYER_TYPE_NONE, null)
    }
}
/** The phone's own clock and bars aren't turned over, so their marks have to be for what's under them now. */
@Composable
fun turned(): Boolean { val set by Core.theme.ground.collectAsState(); val up by Core.theme.upright.collectAsState(); return set.invert.isNotEmpty() && !up }
/** A picture stays as it is when light and dark are swapped: turned over twice. */
@Composable
fun Modifier.natural(on: Boolean = true): Modifier {
    val set by Core.theme.ground.collectAsState(); val up by Core.theme.upright.collectAsState()
    return if (!on || up || set.invert != "smart") this else drawWithContent { drawIntoCanvas { c -> c.saveLayer(Rect(0f, 0f, size.width, size.height), Ground.swapped); drawContent(); c.restore() } }
}
