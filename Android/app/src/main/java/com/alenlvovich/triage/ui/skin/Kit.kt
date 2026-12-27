package com.alenlvovich.triage.ui.skin

import android.content.res.AssetManager
import android.graphics.BitmapFactory
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Scheme
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull

/**
 * The shared kit (Themes/ at the top of the repo, which Gradle adds to the app's assets): every theme's tokens, icons,
 * and fonts. Nothing is read until a theme is worn. Its format is in Themes/README.md.
 */
object Kit {
    /** Where the files are read from: the app's assets, or the folder itself in tests. */
    var read: (String) -> ByteArray? = { null }
    /** For a skin that builds a face of its own from the kit's font files. */
    internal var assets: AssetManager? = null; private set

    fun init(a: AssetManager) { assets = a; read = { p -> runCatching { a.open(p).use { it.readBytes() } }.getOrNull() } }

    private val themes = HashMap<String, KitTheme?>()
    /** A theme's tokens; null until the kit has them. */
    fun theme(id: String): KitTheme? = synchronized(themes) {
        themes.getOrPut(id) { read("$id/theme.json")?.let { b -> runCatching { KitTheme(id, Json.parseToJsonElement(b.decodeToString()) as JsonObject) }.getOrNull() } }
    }

    private val pictures = HashMap<String, ImageBitmap?>()
    /** Any picture in a theme's folder: picture("rpg", "art/hero.png"). */
    fun picture(id: String, path: String): ImageBitmap? = synchronized(pictures) {
        pictures.getOrPut("$id/$path") {
            read("$id/$path")?.let { b -> runCatching { BitmapFactory.decodeByteArray(b, 0, b.size, BitmapFactory.Options().apply { inScaled = false })?.asImageBitmap() }.getOrNull() }
        }
    }

    /** fonts/fonts.json: the files of each family, by weight. Ones with a `folder` ship with the app already. */
    private val fonts: Map<String, List<Pair<Int, String>>> by lazy {
        val all = read("fonts/fonts.json")?.let { b -> runCatching { Json.parseToJsonElement(b.decodeToString()) as JsonObject }.getOrNull() } ?: return@lazy emptyMap()
        all.entries.mapNotNull { (file, v) -> (v as? JsonObject)?.takeIf { it["folder"] == null }?.let { o -> Triple(o.text("family") ?: return@let null, (o["weight"] as? JsonPrimitive)?.intOrNull ?: 400, file) } }
            .groupBy({ it.first }, { it.second.coerceIn(1, 1000) to it.third })
    }
    fun fontFiles(family: String): List<Pair<Int, String>> = fonts[family].orEmpty()

    private val families = HashMap<String, FontFamily?>()
    /** A font family by its name in theme.json; null for the phone's own. */
    fun family(name: String?): FontFamily? {
        when (name) { null, "system" -> return null; "system-mono" -> return FontFamily.Monospace; "Ubuntu" -> return Palette.Ubuntu; "VT323" -> return Palette.VT323 }
        val a = assets ?: return null
        return synchronized(families) {
            families.getOrPut(name!!) {
                fontFiles(name).mapNotNull { (weight, file) -> runCatching { Font("fonts/$file", a, FontWeight(weight)) }.getOrNull() }.takeIf { it.isNotEmpty() }?.let { FontFamily(it) }
            }
        }
    }

    /** "#RRGGBB" or "#RRGGBBAA", alpha last (Android's own parser wants it first). */
    fun color(s: String?): Color? {
        val h = s?.removePrefix("#") ?: return null
        val v = h.toLongOrNull(16) ?: return null
        return when (h.length) {
            6 -> Color((0xFF000000 or v).toInt())
            8 -> Color((((v and 0xFF) shl 24) or (v shr 8)).toInt())
            else -> null
        }
    }
}

/** One theme.json, with its `phone` overrides already laid over the rest. */
class KitTheme(val id: String, private val json: JsonObject) {
    private val phone = json["phone"] as? JsonObject
    val more = (json["more"] as? JsonObject) ?: JsonObject(emptyMap())
    val name = json.text("name") ?: id
    val era = json.text("era") ?: ""
    /** "light", "dark", or "both". */
    val scheme = json.text("scheme") ?: "light"
    val tint = (json["tint"] as? JsonPrimitive)?.booleanOrNull ?: false
    val pixel = (json["pixel"] as? JsonPrimitive)?.intOrNull ?: 0
    private val on = (more["on"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.toSet()
    /** more.darkIcons: `true` when every icon that has a dark version uses it, or a list of the ones that do. */
    private val allDark = (more["darkIcons"] as? JsonPrimitive)?.booleanOrNull ?: false
    private val darkIcons = (more["darkIcons"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.toSet()

    /** A number from a group: metric("radius"), size("h1"). */
    fun metric(k: String, or: Float) = number("metrics", k) ?: or
    fun size(k: String, or: Float) = number("sizes", k) ?: or
    fun pulse(k: String, or: Float) = number("pulse", k) ?: or
    private fun number(group: String, k: String) = (part(group, k) as? JsonPrimitive)?.doubleOrNull?.toFloat()
    private fun part(group: String, k: String) = (phone?.get(group) as? JsonObject)?.get(k) ?: (json[group] as? JsonObject)?.get(k)

    /** A color by its token: the scheme's own, then the extras only this theme has (more.light and more.dark). */
    fun color(k: String, dark: Boolean): Color? {
        val s = if (dark) "dark" else "light"; val other = if (dark) "light" else "dark"
        fun look(at: String) = (phone?.get(at) as? JsonObject)?.text(k) ?: (json[at] as? JsonObject)?.text(k) ?: (more[at] as? JsonObject)?.text(k)
        return Kit.color(look(s) ?: look(other) ?: more.text(k))
    }
    /** pulse.color and pulse.grid are a hex, or another color's name; null when the theme has none. */
    fun pulseColor(k: String, dark: Boolean): Color? {
        val v = part("pulse", k) ?: return null
        if (v is JsonNull) return null
        val s = (v as? JsonPrimitive)?.contentOrNull ?: return null
        return Kit.color(s.takeIf { it.startsWith("#") }) ?: color(s, dark)
    }

    /** The line's color when Calm, Busy, and Working hard (more.pulseStates): some eras drew it in one ink whatever the news. */
    fun pulseState(level: Level, dark: Boolean): Color? {
        val s = (more["pulseStates"] as? JsonObject)?.text(when (level) { Level.Normal -> "calm"; Level.Elevated -> "busy"; Level.Critical -> "hard" }) ?: return null
        return Kit.color(s.takeIf { it.startsWith("#") }) ?: color(s, dark)
    }

    /** "body", "bold", "title", "mono", or "number"; any other family by its name is Kit.family. */
    fun font(k: String): FontFamily? = Kit.family(fontName(k))
    fun fontName(k: String): String? = (part("fonts", k) as? JsonPrimitive)?.contentOrNull

    fun hasOn(icon: String) = icon in on
    /** The picture to look for first; an icon without that version falls back to its plain one. */
    fun iconFile(name: String, chosen: Boolean = false, dark: Boolean = false) = if (chosen && name in on) "$name-on" else if (dark && (allDark || name in darkIcons)) "$name-dark" else name
    /** An icon to draw; null when the theme doesn't have it. */
    fun icon(name: String, chosen: Boolean = false, dark: Boolean = false): Painter? {
        val file = iconFile(name, chosen, dark)
        val big = Kit.picture(id, "icons/$file.png") ?: Kit.picture(id, "icons/$name.png") ?: return null
        return if (pixel > 0) PixelPainter(big, Kit.picture(id, "icons/$file-s.png") ?: Kit.picture(id, "icons/$name-s.png")) else SmoothPainter(big)
    }

    /** The app-wide palette these tokens make. */
    fun palette(dark: Boolean): Palette {
        fun c(k: String, or: Color) = color(k, dark) ?: or
        val ink = c("ink", Color.Black); val dim = c("dim", ink); val surface = c("surface", Color.White).compositeOver(c("bg", Color.White)); val accent = c("accent", ink)
        return Palette(
            id, name, era, if (scheme == "both") Scheme.System else if (scheme == "dark") Scheme.Dark else Scheme.Light,
            bg = c("bg", Color.White), card = surface, stroke = c("lineOnSurface", c("line", dim)), accent = accent, good = c("good", accent), warn = c("warn", accent), heat = c("busy", accent),
            text = ink, secondary = dim, radius = metric("radius", 8f), font = font("body"),
            onAccent = c("accentInk", surface), onWarn = c("warnInk", c("accentInk", surface)), hint = c("ink3", dim), edge = c("edge", c("line", dim)), line = c("line", dim), track = c("trackOnSurface", c("track", c("line", dim))),
            pick = c("selection", accent), onPick = c("selectionInk", ink), side = c("sidebar", surface),
        ).let { if (dark) it.copy(scheme = Scheme.Dark) else it }
    }
}

internal fun JsonObject.text(k: String): String? = (this[k] as? JsonPrimitive)?.contentOrNull

/** A kit picture scaled to the space it's given (its own size in pixels means nothing on a phone). */
private class SmoothPainter(private val image: ImageBitmap) : Painter() {
    private var filter: ColorFilter? = null; private var a = 1f
    override val intrinsicSize get() = Size.Unspecified
    override fun applyColorFilter(colorFilter: ColorFilter?): Boolean { filter = colorFilter; return true }
    override fun applyAlpha(alpha: Float): Boolean { a = alpha; return true }
    override fun DrawScope.onDraw() {
        val s = minOf(size.width / image.width, size.height / image.height)
        val w = Math.round(image.width * s); val h = Math.round(image.height * s)
        if (w > 0 && h > 0) drawImage(image, dstOffset = IntOffset(((size.width - w) / 2).toInt(), ((size.height - h) / 2).toInt()), dstSize = IntSize(w, h), alpha = a, colorFilter = filter, filterQuality = FilterQuality.High)
    }
}

/** A true-pixel picture: whole-number scales only, never smoothed. Whichever of the two drawings fills the space better. */
private class PixelPainter(private val big: ImageBitmap, private val small: ImageBitmap?) : Painter() {
    private var filter: ColorFilter? = null; private var a = 1f
    override val intrinsicSize get() = Size.Unspecified
    override fun applyColorFilter(colorFilter: ColorFilter?): Boolean { filter = colorFilter; return true }
    override fun applyAlpha(alpha: Float): Boolean { a = alpha; return true }
    override fun DrawScope.onDraw() {
        val room = minOf(size.width, size.height).toInt()
        fun times(i: ImageBitmap) = room / maxOf(i.width, i.height, 1)
        val pick = if (small != null && times(small) * small.width > times(big) * big.width) small else big
        val n = times(pick)
        val w = if (n > 0) pick.width * n else room; val h = if (n > 0) pick.height * n else room
        if (w > 0) drawImage(pick, dstOffset = IntOffset(((size.width - w) / 2).toInt(), ((size.height - h) / 2).toInt()), dstSize = IntSize(w, h), alpha = a, colorFilter = filter, filterQuality = FilterQuality.None)
    }
}

/** A picture from a theme's art folder, for a skin's own drawing: `Art("rpg", "art/hero.png", Modifier.size(64.dp))`. */
@Composable
fun Art(id: String, path: String, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier, pixels: Boolean = false, said: String? = null) {
    val p = remember(id, path) { Kit.picture(id, path)?.let { if (pixels) PixelPainter(it, null) else SmoothPainter(it) } }
    if (p != null) androidx.compose.foundation.Image(p, said, modifier) else Box(modifier)
}
