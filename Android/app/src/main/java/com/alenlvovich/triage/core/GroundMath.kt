package com.alenlvovich.triage.core

import kotlin.math.abs
import kotlin.math.cbrt
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.double

/** A plain color, 0 to 255 each. */
data class Rgb(val r: Int, val g: Int, val b: Int) {
    val hex get() = "%02X%02X%02X".format(r, g, b)
    val argb get() = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    companion object {
        fun of(argb: Int) = Rgb(argb shr 16 and 0xFF, argb shr 8 and 0xFF, argb and 0xFF)
        fun of(hex: String?): Rgb? = hex?.trim('#', ' ')?.takeIf { it.length == 6 || it.length == 8 }?.take(6)?.toIntOrNull(16)?.let { of(it) }
    }
}

/**
 * The color rules behind "your own background". Tools/wallpapers/ground.py is the original, and Themes/ground.json holds the cases
 * every app's copy is tested with (SkinTest).
 */
object GroundMath {
    private fun lin(x: Double): Double { val v = x / 255; return if (v <= 0.04045) v / 12.92 else ((v + 0.055) / 1.055).pow(2.4) }
    private val table = DoubleArray(256) { lin(it.toDouble()) }
    private fun enc(x: Double): Int { val v = min(1.0, max(0.0, x)); return floor((if (v <= 0.0031308) v * 12.92 else 1.055 * v.pow(1 / 2.4) - 0.055) * 255 + 0.5).toInt() }
    fun lum(c: Rgb) = 0.2126 * table[c.r] + 0.7152 * table[c.g] + 0.0722 * table[c.b]
    private fun contrast(a: Double, b: Double) = (max(a, b) + 0.05) / (min(a, b) + 0.05)
    fun contrast(a: Rgb, b: Rgb) = contrast(lum(a), lum(b))

    private fun lab(c: Rgb): DoubleArray {
        val r = table[c.r]; val g = table[c.g]; val b = table[c.b]
        val l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b); val m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b); val s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return doubleArrayOf(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }
    private fun back(L: Double, a: Double, b: Double): Rgb {
        fun cube(v: Double) = v * v * v
        val l = cube(L + 0.3963377774 * a + 0.2158037573 * b); val m = cube(L - 0.1055613458 * a - 0.0638541728 * b); val s = cube(L - 0.0894841775 * a - 1.2914855480 * b)
        return Rgb(enc(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), enc(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s), enc(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }

    /** [c], made lighter (or darker) a hundredth at a time until it's ok. */
    private fun walk(c: Rgb, up: Boolean, ok: (Rgb) -> Boolean): Rgb {
        if (ok(c)) return c
        val (L, a, b) = lab(c)
        for (i in 1..100) {
            val n = L + (if (up) 0.01 else -0.01) * i
            if (n >= 1 || n <= 0) break
            val k = min(1.0, if (up && L < 1) (1 - n) / (1 - L) else if (L > 0) n / L else 1.0)
            val d = back(n, a * k, b * k)
            if (ok(d)) return d
        }
        return if (up) Rgb(255, 255, 255) else Rgb(0, 0, 0)
    }
    /** The nearest shade of [c] that this theme's words can be read on. */
    fun readable(c: Rgb, ink: Rgb, dim: Rgb, bg: Rgb): Rgb {
        val i = min(7.0, contrast(ink, bg)); val d = min(4.5, contrast(dim, bg)); val li = lum(ink); val ld = lum(dim)
        return walk(c, li < lum(bg)) { val l = lum(it); contrast(l, li) >= i - 0.005 && contrast(l, ld) >= d - 0.005 }
    }
    data class Words(val ink: Rgb, val dim: Rgb, val bg: Rgb)
    /** In a theme that comes in both: does this color suit the dark one better? The one that changes it least wins. */
    fun darker(c: Rgb, light: Words, dark: Words): Boolean {
        fun moved(w: Words) = abs(lab(c)[0] - lab(readable(c, w.ink, w.dim, w.bg))[0])
        return moved(dark) < moved(light)
    }
    /** A surface near the page's own color keeps its distance from it, as far as words on it can still be read. Anything further away is left alone. */
    fun shift(role: Rgb, w: Words, ground: Rgb): Rgb {
        val r = lab(role); val b = lab(w.bg); val g = lab(ground)
        if (abs(r[0] - b[0]) > 0.24 || sqrt((r[1] - b[1]) * (r[1] - b[1]) + (r[2] - b[2]) * (r[2] - b[2])) > 0.06) return role
        val i = min(6.0, contrast(w.ink, role)); val d = min(3.8, contrast(w.dim, role)); val li = lum(w.ink); val ld = lum(w.dim)
        return walk(back(g[0] + r[0] - b[0], g[1] + r[1] - b[1], g[2] + r[2] - b[2]), li < lum(w.bg)) { val l = lum(it); contrast(l, li) >= i - 0.005 && contrast(l, ld) >= d - 0.005 }
    }
    /** An accent that could be told from the theme's page can still be told from yours. */
    fun legible(c: Rgb, bg: Rgb, ground: Rgb): Rgb {
        val t = min(3.0, contrast(c, bg)); val g = lum(ground)
        return walk(c, g < 0.18) { contrast(lum(it), g) >= t - 0.005 }
    }
    /** How well the faintest words must still read over a wallpaper this strong (0 to 1). */
    fun target(dim: Rgb, ground: Rgb, strength: Double): Double { val o = contrast(dim, ground); return if (o <= 3) o else o + (3 - o) * strength }
    /** How much of [mix] can go over the page before the faintest words are hard to read. */
    fun reach(mix: Rgb, ground: Rgb, dim: Rgb, target: Double, most: Double = 0.9): Double {
        fun ok(a: Double) = contrast(0.2126 * lin(ground.r + (mix.r - ground.r) * a) + 0.7152 * lin(ground.g + (mix.g - ground.g) * a) + 0.0722 * lin(ground.b + (mix.b - ground.b) * a), lum(dim)) >= target
        if (ok(most)) return most
        var lo = 0.0; var hi = most
        repeat(20) { val m = (lo + hi) / 2; if (ok(m)) lo = m else hi = m }
        return lo
    }
    /** Your own picture, squeezed into the range words can be read on: where each channel's 256 values go. */
    fun photo(dim: Rgb, light: Boolean, target: Double): IntArray {
        if (light) { val lo = min(0.95, max(0.0, target * (lum(dim) + 0.05) - 0.05)); return IntArray(256) { enc(lo + (1 - lo) * table[it]) } }
        val hi = min(1.0, max(0.004, (lum(dim) + 0.05) / target - 0.05)); return IntArray(256) { enc(hi * table[it].pow(0.6)) }
    }
    /** Light and dark change places and hues stay. Twice is where you started, or near it. */
    fun swap(c: Rgb): Rgb {
        val r = 255.0 - c.r; val g = 255.0 - c.g; val b = 255.0 - c.b
        fun q(v: Double) = floor(min(255.0, max(0.0, v)) + 0.5).toInt()
        return Rgb(q(-0.574 * r + 1.430 * g + 0.144 * b), q(0.426 * r + 0.430 * g + 0.144 * b), q(0.426 * r + 1.430 * g - 0.856 * b))
    }

    /** Runs Themes/ground.json: how many cases, and the ones that came out differently here. One step in 255 is rounding. */
    fun check(all: JsonArray): Pair<Int, List<String>> {
        val wrong = ArrayList<String>()
        fun near(a: Rgb, s: String?) = Rgb.of(s)?.let { abs(a.r - it.r) <= 1 && abs(a.g - it.g) <= 1 && abs(a.b - it.b) <= 1 } ?: false
        for (e in all) {
            val c = e as JsonObject
            fun s(k: String) = (c[k] as JsonPrimitive).content
            fun h(k: String) = Rgb.of(s(k))!!
            fun two(k: String) = (c[k] as JsonArray).let { Rgb.of((it[0] as JsonPrimitive).content)!! to (it[1] as JsonPrimitive).content }
            val name = s("theme") + " " + s("pick"); val bg = h("bg"); val ink = h("ink"); val dim = h("dim"); val g = h("ground"); val t = target(dim, g, 0.7)
            val mine = readable(h("pick"), ink, dim, bg); if (!near(mine, s("ground"))) wrong += "$name ground ${mine.hex}"
            two("surface").let { (a, b) -> if (!near(shift(a, Words(ink, dim, bg), g), b)) wrong += "$name surface" }
            two("line").let { (a, b) -> if (!near(shift(a, Words(ink, dim, bg), g), b)) wrong += "$name line" }
            two("accent").let { (a, b) -> if (!near(legible(a, bg, g), b)) wrong += "$name accent" }
            if (abs(reach(ink, g, dim, t) - (c["inkReach"] as JsonPrimitive).double) > 0.01) wrong += "$name reach"
            val lut = photo(dim, lum(ink) < lum(bg), t)
            listOf("000000", "3060C0", "FFFFFF").forEachIndexed { i, p -> val q = Rgb.of(p)!!; if (!near(Rgb(lut[q.r], lut[q.g], lut[q.b]), ((c["photo"] as JsonArray)[i] as JsonPrimitive).content)) wrong += "$name photo $p" }
            if (!near(swap(h("pick")), s("swap"))) wrong += "$name swap"
        }
        return all.size to wrong
    }
}
