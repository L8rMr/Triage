package com.alenlvovich.triage.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.Skin
import com.alenlvovich.triage.ui.skin.Skins

/** The active theme. Read it as `Triage.palette` inside any composable. */
val LocalPalette = staticCompositionLocalOf { Palette.all[0] }

object Triage {
    val palette: Palette @Composable get() = LocalPalette.current
    /** The theme's own face for words drawn on a chart, where there's no Text. Their size follows [Palette.fontScale]. */
    val face: android.graphics.Typeface @Composable get() {
        val style = MaterialTheme.typography.labelSmall
        return androidx.compose.ui.platform.LocalFontFamilyResolver.current.resolve(style.fontFamily, style.fontWeight ?: androidx.compose.ui.text.font.FontWeight.Normal).value as? android.graphics.Typeface ?: android.graphics.Typeface.DEFAULT
    }
}

/** Wraps the whole app: the theme the person picked (or the computer's), as Material colors and the theme's type. */
@Composable
fun TriageTheme(content: @Composable () -> Unit) {
    val choice by Core.theme.choice.collectAsState()
    val mac by Core.theme.macThemeID.collectAsState()
    val mode by Core.theme.mode.collectAsState()
    val colors by Core.theme.colors.collectAsState()
    val id = Core.theme.activeID(choice, mac)
    val ground by Core.theme.ground.collectAsState()       // your own background changes the colors too
    TurnedWindow()
    val p = Core.theme.custom(Core.theme.palette(id, isSystemInDarkTheme(), mode, ground.back))
    TriageTheme(p, content, colors, Skins.of(id))
}

@Composable
fun TriageTheme(p: Palette, content: @Composable () -> Unit, custom: Map<String, Int> = emptyMap(), skin: Skin = Skins.of(p.id)) {
    val onAccent = p.onAccent
    val colors = if (p.dark) darkColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.secondary, outlineVariant = p.stroke, error = p.warn, onError = p.onWarn,
        // the picked segment and chip, and the round buttons, in the theme's color (Material's own is purple)
        secondaryContainer = p.accent.copy(alpha = 0.16f).compositeOver(p.card), onSecondaryContainer = p.text, primaryContainer = p.accent, onPrimaryContainer = onAccent,
        surfaceContainerLow = p.bg, surfaceContainerHighest = p.text.copy(alpha = 0.12f).compositeOver(p.card), surfaceContainerLowest = p.card,
    ) else lightColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.secondary, outlineVariant = p.stroke, error = p.warn, onError = p.onWarn,
        // the picked segment and chip, and the round buttons, in the theme's color (Material's own is purple)
        secondaryContainer = p.accent.copy(alpha = 0.16f).compositeOver(p.card), onSecondaryContainer = p.text, primaryContainer = p.accent, onPrimaryContainer = onAccent,
        surfaceContainerLow = p.bg, surfaceContainerHighest = p.text.copy(alpha = 0.12f).compositeOver(p.card), surfaceContainerLowest = p.card,
    )
    // Appearance › Colors: each kind of control takes its own color, or "All buttons", or the theme's
    fun pick(kind: String) = (custom[kind] ?: custom["all"])?.let { Color(it) }
    fun on(c: Color) = Readable.on(c)
    var scheme = colors
    pick("buttons")?.let { scheme = scheme.copy(primary = it, onPrimary = on(it)) }
    pick("choices")?.let { scheme = scheme.copy(secondaryContainer = it.copy(alpha = 0.35f), onSecondaryContainer = p.text) }
    pick("floating")?.let { scheme = scheme.copy(primaryContainer = it, onPrimaryContainer = on(it)) }
    custom["danger"]?.let { Color(it) }?.let { scheme = scheme.copy(error = it, onError = on(it)) }
    // the clock and signal at the top read against the page, whatever the phone's own setting
    val view = androidx.compose.ui.platform.LocalView.current
    val turned = if (view.isInEditMode) false else turned()
    if (!view.isInEditMode) androidx.compose.runtime.SideEffect {
        (view.context as? android.app.Activity)?.window?.let { w ->
            androidx.core.view.WindowCompat.getInsetsController(w, view).run { val light = (Readable.luminance(p.bg) > 0.4) != turned; isAppearanceLightStatusBars = light; isAppearanceLightNavigationBars = light }
        }
    }
    val type = remember(p, skin) { skin.type(p) }
    CompositionLocalProvider(LocalPalette provides p, LocalSkin provides skin) {
        MaterialTheme(colorScheme = scheme, typography = type) { skin.Frame(content) }
    }
}
