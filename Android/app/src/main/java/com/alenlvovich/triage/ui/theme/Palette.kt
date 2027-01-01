package com.alenlvovich.triage.ui.theme

import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.R
import com.alenlvovich.triage.core.store.Prefs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Same names as ThemeKit.swift on the Mac and Theme.swift on the iPhone. */
enum class CardStyle { Quiet, Glass, Flat, Bevel, OneBit, Aqua, Xp, Dashed }
enum class Backdrop { Plain, Pinstripe, Scanlines }
enum class Scheme { Dark, Light, System }

/** The Mac's themes, translated for the phone. Same ids as the Mac so they can sync ("Match Mac"). */
data class Palette(
    val id: String,
    val name: String,
    val era: String,
    val scheme: Scheme,
    val bg: Color, val card: Color, val stroke: Color,
    val accent: Color, val good: Color, val warn: Color, val heat: Color,
    val text: Color, val secondary: Color,
    val radius: Float = 16f,
    val mono: Boolean = false,
    val glow: Boolean = false,
    val cardStyle: CardStyle = CardStyle.Flat,
    /** A bundled typeface (VT323, Ubuntu, Space Grotesk); null keeps the system face. */
    val font: FontFamily? = null,
    val fontScale: Float = 1f,
    /** Win95 and XP: Tahoma isn't on the phone, so the system face set tighter to feel like it. */
    val condensed: Boolean = false,
    val backdrop: Backdrop = Backdrop.Plain,
    // the finer tokens a skin draws with; a theme that doesn't set them gets them from the ones above
    val onAccent: Color = Readable.on(accent),
    val onWarn: Color = Readable.on(warn),
    /** Third text: hints and arrows. */
    val hint: Color = secondary,
    /** The edge of a control, and a hairline on the page itself ([stroke] is the hairline on a card). */
    val edge: Color = secondary,
    val line: Color = stroke,
    /** The empty part of a bar. */
    val track: Color = text.copy(alpha = 0.1f),
    /** What's chosen: a tab, a segment, a row. */
    val pick: Color = accent.copy(alpha = 0.16f).compositeOver(card),
    val onPick: Color = text,
    /** The rail on a wide screen. */
    val side: Color = card,
) {
    /** One bit: black and white only, so levels are drawn as dither patterns instead of colors. */
    val oneBit get() = cardStyle == CardStyle.OneBit
    val dark get() = scheme == Scheme.Dark
    /** Small round things (a dot, an app's letter), square in a theme with no round corners. */
    val round: Shape get() = if (radius == 0f) RectangleShape else CircleShape
    /** [r] dp corners, or none in a theme that has none. */
    fun soft(r: Float): Shape = if (radius == 0f) RectangleShape else RoundedCornerShape(r.dp)
    /** The finer tokens worked out again, after a copy() that changed the main ones. */
    fun fresh() = copy(onAccent = Readable.on(accent), onWarn = Readable.on(warn), hint = secondary, edge = secondary, line = stroke,
        track = text.copy(alpha = 0.1f), pick = accent.copy(alpha = 0.16f).compositeOver(card), onPick = text, side = card)

    companion object {
        fun hex(v: Long) = Color(0xFF000000 or v)
        private val darkText = hex(0xF2F4F5); private val darkSecondary = hex(0x9AA3AB)
        private val lightText = hex(0x1C1C1E); private val lightSecondary = hex(0x6C6C70)

        val Ubuntu = FontFamily(Font(R.font.ubuntu_regular), Font(R.font.ubuntu_medium, FontWeight.Medium), Font(R.font.ubuntu_bold, FontWeight.Bold))
        val SpaceGrotesk = FontFamily(Font(R.font.space_grotesk))
        val VT323 = FontFamily(Font(R.font.vt323_regular))

        val all: List<Palette> = listOf(
            // deep indigo and sea green: these are its light colors (triageDark below), the same as Themes/vitalos
            Palette("vitalos", "Triage", "Clinical, today", Scheme.System,
                hex(0xF4F6F5), Color.White, hex(0xD9DFDC), hex(0x0B7A5C), hex(0x0B7A5C), hex(0xB83A14), hex(0x9A4F0C),
                hex(0x0A1411), hex(0x4A5954), radius = 22f, cardStyle = CardStyle.Quiet, onAccent = Color.White, onWarn = Color.White, hint = hex(0x5E6C67), edge = hex(0x75837E),
                line = hex(0xD9DFDC), track = hex(0xD5DBD8), pick = hex(0xD8E2DE), side = hex(0xE9EDEB)),
            // Triage as it was before the redesign (1.1.14): the light colors here, classicDark below, and the drawing in ui/skins/classic
            Palette("classic", "Triage Classic", "Triage, December 2026", Scheme.System,
                hex(0xF4F6F8), Color.White, hex(0xD9DEE5), hex(0x0A7A54), hex(0x0A7A54), hex(0xC5353B), hex(0x9A4F0C),
                hex(0x101820), hex(0x55606C), radius = 16f, onAccent = Color.White, onWarn = Color.White, hint = hex(0x5E6C67), edge = hex(0x75837E),
                track = hex(0xE3E7EC), pick = hex(0xD3F1E4), onPick = hex(0x0B3D2A), side = hex(0xEBEEF2)),
            // "Apple Pro" follows the phone's light or dark setting: these are its light colors (appleDark below)
            Palette("apple", "Apple Pro", "First-party, today", Scheme.System,
                hex(0xF2F2F7), Color.White, hex(0xC6C6C8), hex(0x007AFF), hex(0x34C759), hex(0xFF3B30), hex(0xFF9500),
                lightText, lightSecondary, radius = 14f, cardStyle = CardStyle.Glass),
            Palette("aqua", "Aqua", "Mac OS X · 2001 to 2007", Scheme.Light,
                hex(0xECECEC), Color.White, hex(0xA5A5A5), hex(0x2F7FE0), hex(0x2E9E3A), hex(0xD8382E), hex(0xD9A400),
                lightText, lightSecondary, radius = 8f, cardStyle = CardStyle.Aqua, backdrop = Backdrop.Pinstripe),
            Palette("win95", "Windows 95", "1995 · beveled gray", Scheme.Light,
                hex(0xC0C0C0), hex(0xD4D0C8), hex(0x808080), hex(0x000080), hex(0x008000), hex(0x800000), hex(0x808000),
                Color.Black, hex(0x404040), radius = 0f, cardStyle = CardStyle.Bevel, fontScale = 0.95f, condensed = true),
            Palette("xp", "Windows XP", "2001 · Luna", Scheme.Light,
                hex(0xECE9D8), Color.White, hex(0xACA899), hex(0x316AC5), hex(0x3C9A3C), hex(0xC83C14), hex(0xD9A400),
                lightText, lightSecondary, radius = 3f, cardStyle = CardStyle.Xp, condensed = true),
            Palette("win11", "Windows 11", "2021 · Fluent", Scheme.Light,
                hex(0xF3F3F3), hex(0xFBFBFB), hex(0xE0E0E0), hex(0x0067C0), hex(0x0F7B0F), hex(0xC42B1C), hex(0xC19C00),
                lightText, lightSecondary, radius = 8f),
            Palette("mac1bit", "Macintosh", "1984 to 1991 · one bit", Scheme.Light,
                Color.White, Color.White, Color.Black, Color.Black, Color.Black, Color.Black, Color.Black,
                Color.Black, Color.Black, radius = 0f, cardStyle = CardStyle.OneBit),
            Palette("gnome", "Linux", "Ubuntu · GNOME", Scheme.Light,
                hex(0xFAFAFA), Color.White, hex(0xD5D5D5), hex(0xE95420), hex(0x26A269), hex(0xC01C28), hex(0xE5A50A),
                lightText, lightSecondary, radius = 12f, font = Ubuntu),
            Palette("braun", "Ulm", "After the Ulm school · about 1970", Scheme.Light,
                hex(0xEDEAE3), hex(0xF6F4EF), hex(0xCFC9BC), hex(0xF25C05), hex(0x3B7D3A), hex(0xC8401A), hex(0xC98A1A),
                lightText, lightSecondary, radius = 6f, font = SpaceGrotesk),
            Palette("phosphor", "Phosphor", "Green screen · 1987", Scheme.Dark,
                hex(0x030703), hex(0x061206), hex(0x1E9A3E), hex(0x33FF66), hex(0x33FF66), hex(0xFF6B4A), hex(0xFFD166),
                hex(0x33FF66), hex(0x1E9A3E), radius = 0f, mono = true, glow = true, cardStyle = CardStyle.Dashed,
                font = VT323, fontScale = 1.3f, backdrop = Backdrop.Scanlines),
            // the four new ones: from their designs, until the kit has their own (Skins)
            Palette("rpg", "Save Point", "16-bit · 1994", Scheme.Dark,
                hex(0x0C0C34), hex(0x20206A), hex(0x4A4A9C), hex(0xFFCE52), hex(0x73FFCE), hex(0xFFBDCE), hex(0xFFBDCE),
                hex(0xFFF7D6), hex(0x94D6FF), radius = 6f, onAccent = hex(0x291042)),
            Palette("rig", "Rig", "Now · made for players", Scheme.Dark,
                hex(0x202327), hex(0x30343A), hex(0x5A626A), hex(0xFFC04A), hex(0xFFC04A), hex(0xF6F3EC), hex(0xF6F3EC),
                hex(0xF6F3EC), hex(0xCDD1D1), radius = 6f, onAccent = hex(0x1A1D20), edge = hex(0xA0A8AD)),
            Palette("daybook", "Daybook", "A paper planner", Scheme.Light,
                hex(0xFBF6EA), hex(0xFFFDF6), hex(0xE3D8C2), hex(0x2B4C7E), hex(0x7A3B5E), hex(0xB1451B), hex(0xB1451B),
                hex(0x34302B), hex(0x6A6052), radius = 10f, edge = hex(0x8A7E6B)),
            Palette("flip", "Flip", "Clear plastic · about 2000", Scheme.Light,
                hex(0xECE5FD), hex(0xF8F6FF), hex(0xCDC0EE), hex(0x462494), hex(0x462494), hex(0x9C2740), hex(0x7A4300),
                hex(0x22134A), hex(0x574782), radius = 14f, pick = hex(0xD9CBFA)),
            Palette("slumber", "Slumber Party", "Vanity case · 1998", Scheme.System,
                hex(0xFFF7FB), Color.White, hex(0xF3BCD8), hex(0xC80F72), hex(0xC80F72), hex(0x6B2FC4), hex(0xA84A00),
                hex(0x3D0A2B), hex(0x7B3A61), radius = 20f, onAccent = Color.White, onWarn = Color.White, edge = hex(0xD977AC), pick = hex(0xFFD3E8), onPick = hex(0x3D0A2B), side = hex(0xFFE1EF)),
        )

        // Light and Dark in Settings › Theme: Triage, Apple Pro, Windows 11, and Slumber Party follow the phone on Auto; Triage Classic is dark on Auto.
        private fun of(id: String) = all.first { it.id == id }
        val triageDark = all[0].copy(
            scheme = Scheme.Dark, bg = hex(0x051230), card = hex(0x0F2048), stroke = hex(0x2A3B6B), accent = hex(0x00B49B), good = hex(0x00B49B),
            warn = hex(0xF15A30), heat = hex(0xF68C50), text = hex(0xF2F5FA), secondary = hex(0xA9B4CC), onAccent = hex(0x051230), onWarn = hex(0x051230), hint = hex(0x8A97B5),
            edge = hex(0x6B7AA0), line = hex(0x1B2950), track = hex(0x33457A), pick = hex(0x1A2B58), onPick = hex(0xF2F5FA), side = hex(0x030C22),
        )
        val classicDark = of("classic").copy(
            scheme = Scheme.Dark, bg = hex(0x051230), card = hex(0x0C1D3E), stroke = hex(0x1A2D52), accent = hex(0x00B49B), good = hex(0x00B49B),
            warn = hex(0xF15A30), heat = hex(0xF3A257), text = hex(0xF2F5FA), secondary = hex(0xA9B4CC), onAccent = hex(0x051230), onWarn = hex(0x051230), hint = hex(0x8A97B5),
            edge = hex(0x6B7AA0), line = hex(0x1A2D52), track = hex(0x233557), pick = hex(0x12354E), onPick = hex(0x78CDD0), side = hex(0x040E28),
        )
        val win11Dark = of("win11").copy(
            scheme = Scheme.Dark, bg = hex(0x202020), card = hex(0x2B2B2B), stroke = hex(0x3A3A3A), accent = hex(0x4CC2FF), good = hex(0x6CCB5F),
            warn = hex(0xFF99A4), heat = hex(0xFCE100), text = darkText, secondary = darkSecondary,
        ).fresh()
        /** The built-in colors of a theme, for a skin that doesn't bring its own (Skin.palette). */
        fun builtIn(id: String, dark: Boolean): Palette {
            val p = all.firstOrNull { it.id == id } ?: all[0]
            return when (p.id) {
                "apple" -> if (dark) appleDark else p
                "vitalos" -> if (dark) triageDark else p
                "classic" -> if (dark) classicDark else p
                "win11" -> if (dark) win11Dark else p
                else -> p
            }
        }
        /** Themes that come in light and dark; the rest have one look of their own. */
        fun hasModes(id: String) = com.alenlvovich.triage.ui.skin.Skins.of(id).modes

        val appleDark = of("apple").copy(
            bg = Color.Black, card = hex(0x1C1C1E), stroke = hex(0x38383A), accent = hex(0x0A84FF), good = hex(0x30D158),
            warn = hex(0xFF453A), heat = hex(0xFF9F0A), text = darkText, secondary = hex(0x98989F),
        ).fresh()
    }
}

/** "Match Mac" follows whatever the computer is wearing; picking a theme here keeps the phone on its own. */
class ThemeModel(private val prefs: Prefs) {
    private val _mac = MutableStateFlow(prefs.string("theme.mac") ?: "vitalos"); val macThemeID: StateFlow<String> = _mac
    private val _choice = MutableStateFlow(prefs.string("theme.choice") ?: "mac"); val choice: StateFlow<String> = _choice

    fun setMacTheme(id: String) { _mac.value = id; prefs.put("theme.mac", id) }
    fun choose(id: String) { _choice.value = id; prefs.put("theme.choice", id) }
    /** "auto" (follow the phone), "light", or "dark". */
    private val _mode = MutableStateFlow(prefs.string("theme.mode") ?: "auto"); val mode: StateFlow<String> = _mode
    fun setMode(m: String) { _mode.value = m; prefs.put("theme.mode", m) }

    // Appearance › Colors: "all" colors every kind; a kind's own color wins over "all". ARGB ints; missing = the theme's.
    private val _colors = MutableStateFlow(readColors()); val colors: StateFlow<Map<String, Int>> = _colors
    private fun readColors(): Map<String, Int> = prefs.string("custom.colors").orEmpty().split(';').mapNotNull { e ->
        val (k, v) = e.split('=').takeIf { it.size == 2 } ?: return@mapNotNull null
        v.toLongOrNull(16)?.let { k to it.toInt() }
    }.toMap()
    fun setColor(kind: String, argb: Int?) {
        val m = _colors.value.toMutableMap()
        if (argb == null) m.remove(kind) else m[kind] = argb
        if (kind == "all" && argb != null) ColorKind.entries.forEach { if (it.id != "all") m.remove(it.id) }   // "all" means all, again
        _colors.value = m
        prefs.put("custom.colors", m.entries.joinToString(";") { "${it.key}=${Integer.toHexString(it.value)}" })
    }

    // Appearance › Background and Wallpaper (Ground.kt), this phone only
    private val _ground = MutableStateFlow(GroundSet(prefs.string("theme.background").orEmpty(), prefs.string("theme.wallpaper").orEmpty(), prefs.string("theme.wallpaperStrength")?.toFloatOrNull() ?: 0.7f, prefs.string("theme.invert").orEmpty()))
    val ground: StateFlow<GroundSet> = _ground
    fun setGround(g: GroundSet) {
        _ground.value = g
        prefs.put("theme.background", g.back); prefs.put("theme.wallpaper", g.paper); prefs.put("theme.wallpaperStrength", g.strength.toString()); prefs.put("theme.invert", g.invert)
    }
    /** The computer's own screen is up: nothing is turned over. */
    val upright = MutableStateFlow(false)

    // Tools: up to four pinned at the top, in order
    private val _pinned = MutableStateFlow((prefs.string("tools.pinned") ?: "space,apps,sound,pdf").split(',').filter { it.isNotEmpty() }); val pinned: StateFlow<List<String>> = _pinned
    fun setPinned(id: String, on: Boolean) {
        _pinned.value = if (!on) _pinned.value - id else if (id in _pinned.value) _pinned.value else (_pinned.value + id).takeLast(4)
        prefs.put("tools.pinned", _pinned.value.joinToString(","))
    }

    // Appearance › Show and hide: ids of Home tiles and Tools that are hidden
    private val _hidden = MutableStateFlow(prefs.string("custom.hidden").orEmpty().split(',').filter { it.isNotEmpty() }.toSet())
    val hidden: StateFlow<Set<String>> = _hidden
    fun setShown(id: String, shown: Boolean) {
        _hidden.value = if (shown) _hidden.value - id else _hidden.value + id
        prefs.put("custom.hidden", _hidden.value.joinToString(","))
    }

    // Appearance › Extras: only the ones changed from how they start, "extra.feel" to off
    private val _extras = MutableStateFlow(prefs.string("custom.extras").orEmpty().split(';').mapNotNull { e -> e.split('=').takeIf { it.size == 2 }?.let { (k, v) -> k to (v == "on") } }.toMap())
    val extras: StateFlow<Map<String, Boolean>> = _extras
    fun setExtra(key: String, on: Boolean) {
        _extras.value = _extras.value + (key to on)
        prefs.put("custom.extras", _extras.value.entries.joinToString(";") { "${it.key}=${if (it.value) "on" else "off"}" })
    }

    /** The theme with your colors laid over it. */
    fun custom(p: Palette): Palette {
        val c = _colors.value
        var q = p
        (c["highlights"] ?: c["all"])?.let { q = q.copy(accent = Color(it), onAccent = Readable.on(Color(it))) }
        c["danger"]?.let { q = q.copy(warn = Color(it), onWarn = Readable.on(Color(it))) }      // warnings stay red unless you pick their own color
        return q
    }

    val followsMac get() = _choice.value == "mac"
    fun activeID(choice: String = _choice.value, mac: String = _mac.value) = if (choice == "mac") mac else choice
    fun palette(id: String, systemDark: Boolean, mode: String = _mode.value, back: String = _ground.value.back): Palette {
        val skin = com.alenlvovich.triage.ui.skin.Skins.of(id)
        val pick = com.alenlvovich.triage.core.Rgb.of(back)
        val dark = Ground.dark(pick, skin) ?: when (mode) { "dark" -> true; "light" -> false; else -> systemDark || skin.darkOnAuto }
        return Ground.dress(skin.palette(dark), pick)
    }
}


/** Words that can be read on a colored button, whatever the color (Readable in Look.swift). */
object Readable {
    /** WCAG relative luminance, 0 black to 1 white. */
    fun luminance(c: Color): Double {
        fun f(v: Float): Double = if (v <= 0.03928f) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
        return 0.2126 * f(c.red) + 0.7152 * f(c.green) + 0.0722 * f(c.blue)
    }
    /** WCAG contrast between two colors, 1 to 21. */
    fun contrast(a: Color, b: Color): Double { val x = luminance(a); val y = luminance(b); return (maxOf(x, y) + 0.05) / (minOf(x, y) + 0.05) }
    fun whiteReads(l: Double) = 1.05 / (l + 0.05) >= 4.5 || 1.05 / (l + 0.05) >= (l + 0.05) / 0.05
    fun on(c: Color): Color = if (whiteReads(luminance(c))) Color.White else Color(0xFF06231B)
}

/** What Appearance › Colors can recolor, in the order it lists them. */
enum class ColorKind(val id: String, val title: String, val blurb: String) {
    All("all", "All buttons", "Every kind below at once (Delete keeps its warning red unless you set it)"),
    Buttons("buttons", "Buttons and switches", "Filled buttons, text buttons, switches, and sliders"),
    Choices("choices", "Selected choices", "The selected tab, segment, and chip"),
    Floating("floating", "Floating buttons", "Round action buttons"),
    Danger("danger", "Delete and warnings", "Delete, Forget, and other buttons that remove things"),
    Highlights("highlights", "Highlights", "Icons, links, checkmarks, and chart lines"),
}

/** The color choices: a theme's own, then a row Alen picked to look right on dark and light. */
val SwatchColors = listOf(
    0xFF0A84FF, 0xFF5E5CE6, 0xFFBF5AF2, 0xFFFF375F, 0xFFFF453A, 0xFFFF9F0A,
    0xFFFFD60A, 0xFF30D158, 0xFF64D2FF, 0xFF8E8E93, 0xFFF2F2F7, 0xFF1C1C1E,
).map { it.toInt() }
