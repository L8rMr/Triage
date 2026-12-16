package com.alenlvovich.triage.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import com.alenlvovich.triage.R
import com.alenlvovich.triage.core.store.Prefs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Same names as ThemeKit.swift on the Mac and Theme.swift on the iPhone. */
enum class CardStyle { Glass, Flat, Bevel, OneBit, Aqua, Xp, Dashed }
enum class Backdrop { Plain, Pinstripe, Scanlines }
enum class Scheme { Dark, Light, System }

/** The Mac's ten themes, translated for the phone. Same ids as the Mac so they can sync ("Match Mac"). */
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
) {
    /** One bit: black and white only, so levels are drawn as dither patterns instead of colors. */
    val oneBit get() = cardStyle == CardStyle.OneBit
    val dark get() = scheme == Scheme.Dark

    companion object {
        fun hex(v: Long) = Color(0xFF000000 or v)
        private val darkText = hex(0xF2F4F5); private val darkSecondary = hex(0x9AA3AB)
        private val lightText = hex(0x1C1C1E); private val lightSecondary = hex(0x6C6C70)

        val Ubuntu = FontFamily(Font(R.font.ubuntu_regular), Font(R.font.ubuntu_medium, FontWeight.Medium), Font(R.font.ubuntu_bold, FontWeight.Bold))
        val SpaceGrotesk = FontFamily(Font(R.font.space_grotesk))
        val VT323 = FontFamily(Font(R.font.vt323_regular))

        val all: List<Palette> = listOf(
            Palette("vitalos", "Triage", "Clinical dark", Scheme.Dark,
                hex(0x0B0D10), hex(0x14191E), hex(0x1E242C), hex(0x3DDC97), hex(0x3DDC97), hex(0xFF7A6B), hex(0xF5B451),
                darkText, darkSecondary, glow = true),
            // "Apple Pro" follows the phone's light or dark setting: these are its light colors (appleDark below)
            Palette("apple", "Apple Pro", "First-party, today", Scheme.System,
                hex(0xF2F2F7), Color.White, hex(0xC6C6C8), hex(0x007AFF), hex(0x34C759), hex(0xFF3B30), hex(0xFF9500),
                lightText, lightSecondary, radius = 14f, cardStyle = CardStyle.Glass),
            Palette("aqua", "Aqua", "Mac OS X · 2001–2007", Scheme.Light,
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
            Palette("mac1bit", "Macintosh", "1984–1991 · System 7", Scheme.Light,
                Color.White, Color.White, Color.Black, Color.Black, Color.Black, Color.Black, Color.Black,
                Color.Black, Color.Black, radius = 0f, cardStyle = CardStyle.OneBit),
            Palette("gnome", "Linux", "Ubuntu · GNOME", Scheme.Light,
                hex(0xFAFAFA), Color.White, hex(0xD5D5D5), hex(0xE95420), hex(0x26A269), hex(0xC01C28), hex(0xE5A50A),
                lightText, lightSecondary, radius = 12f, font = Ubuntu),
            Palette("braun", "Braun", "Dieter Rams", Scheme.Light,
                hex(0xEDEAE3), hex(0xF6F4EF), hex(0xCFC9BC), hex(0xF25C05), hex(0x3B7D3A), hex(0xC8401A), hex(0xC98A1A),
                lightText, lightSecondary, radius = 6f, font = SpaceGrotesk),
            Palette("phosphor", "Phosphor", "CRT terminal", Scheme.Dark,
                hex(0x030703), hex(0x061206), hex(0x1E9A3E), hex(0x33FF66), hex(0x33FF66), hex(0xFF6B4A), hex(0xFFD166),
                hex(0x33FF66), hex(0x1E9A3E), radius = 0f, mono = true, glow = true, cardStyle = CardStyle.Dashed,
                font = VT323, fontScale = 1.3f, backdrop = Backdrop.Scanlines),
        )

        // Light and Dark in Settings › Theme: Triage gets a light version on Light (Auto keeps its dark, which is its
        // look); Windows 11 gets Fluent's dark on Dark, or on Auto with the phone dark. Same as the Windows app.
        val triageLight = all[0].copy(
            scheme = Scheme.Light, bg = hex(0xF4F6F8), card = Color.White, stroke = hex(0xD9DEE5), accent = hex(0x0E9F6E), good = hex(0x0E9F6E),
            warn = hex(0xE5484D), heat = hex(0xB98200), text = lightText, secondary = lightSecondary, glow = false,
        )
        val win11Dark = all[5].copy(
            scheme = Scheme.Dark, bg = hex(0x202020), card = hex(0x2B2B2B), stroke = hex(0x3A3A3A), accent = hex(0x4CC2FF), good = hex(0x6CCB5F),
            warn = hex(0xFF99A4), heat = hex(0xFCE100), text = darkText, secondary = darkSecondary,
        )
        /** Themes that come in light and dark; the rest have one look of their own. */
        fun hasModes(id: String) = id == "vitalos" || id == "apple" || id == "win11"

        val appleDark = all[1].copy(
            bg = Color.Black, card = hex(0x1C1C1E), stroke = hex(0x38383A), accent = hex(0x0A84FF), good = hex(0x30D158),
            warn = hex(0xFF453A), heat = hex(0xFF9F0A), text = darkText, secondary = hex(0x98989F),
        )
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

    // Appearance › Show and hide: ids of Home tiles and Tools that are hidden
    private val _hidden = MutableStateFlow(prefs.string("custom.hidden").orEmpty().split(',').filter { it.isNotEmpty() }.toSet())
    val hidden: StateFlow<Set<String>> = _hidden
    fun setShown(id: String, shown: Boolean) {
        _hidden.value = if (shown) _hidden.value - id else _hidden.value + id
        prefs.put("custom.hidden", _hidden.value.joinToString(","))
    }

    /** The theme with your colors laid over it. */
    fun custom(p: Palette): Palette {
        val c = _colors.value
        var q = p
        (c["highlights"] ?: c["all"])?.let { q = q.copy(accent = Color(it)) }
        c["danger"]?.let { q = q.copy(warn = Color(it)) }      // warnings stay red unless you pick their own color
        return q
    }

    val followsMac get() = _choice.value == "mac"
    fun activeID(choice: String = _choice.value, mac: String = _mac.value) = if (choice == "mac") mac else choice
    fun palette(id: String, systemDark: Boolean, mode: String = _mode.value): Palette {
        val p = Palette.all.firstOrNull { it.id == id } ?: Palette.all[0]
        val dark = when (mode) { "dark" -> true; "light" -> false; else -> systemDark }
        return when (p.id) {
            "apple" -> if (dark) Palette.appleDark else p
            "vitalos" -> if (mode == "light") Palette.triageLight else p
            "win11" -> if (dark) Palette.win11Dark else p
            else -> p
        }
    }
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
