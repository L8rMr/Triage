package com.alenlvovich.triage.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.em
import com.alenlvovich.triage.core.Core

/** The active theme. Read it as `Triage.palette` inside any composable. */
val LocalPalette = staticCompositionLocalOf { Palette.all[0] }

object Triage {
    val palette: Palette @Composable get() = LocalPalette.current
}

/** Wraps the whole app: the theme the person picked (or the computer's), as Material colors and the theme's type. */
@Composable
fun TriageTheme(content: @Composable () -> Unit) {
    val choice by Core.theme.choice.collectAsState()
    val mac by Core.theme.macThemeID.collectAsState()
    val mode by Core.theme.mode.collectAsState()
    val colors by Core.theme.colors.collectAsState()
    val p = Core.theme.custom(Core.theme.palette(Core.theme.activeID(choice, mac), isSystemInDarkTheme(), mode))
    TriageTheme(p, content, colors)
}

@Composable
fun TriageTheme(p: Palette, content: @Composable () -> Unit, custom: Map<String, Int> = emptyMap()) {
    val onAccent = Readable.on(p.accent)
    val colors = if (p.dark) darkColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.secondary, outlineVariant = p.stroke, error = p.warn, onError = Readable.on(p.warn),
        // the picked segment and chip, and the round buttons, in the theme's color (Material's own is purple)
        secondaryContainer = p.accent.copy(alpha = 0.16f).compositeOver(p.card), onSecondaryContainer = p.text, primaryContainer = p.accent, onPrimaryContainer = onAccent,
        surfaceContainerLow = p.bg, surfaceContainerHighest = p.text.copy(alpha = 0.12f).compositeOver(p.card), surfaceContainerLowest = p.card,
    ) else lightColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.secondary, outlineVariant = p.stroke, error = p.warn, onError = Readable.on(p.warn),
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
    if (!view.isInEditMode) androidx.compose.runtime.SideEffect {
        (view.context as? android.app.Activity)?.window?.let { w ->
            androidx.core.view.WindowCompat.getInsetsController(w, view).run { val light = Readable.luminance(p.bg) > 0.4; isAppearanceLightStatusBars = light; isAppearanceLightNavigationBars = light }
        }
    }
    CompositionLocalProvider(LocalPalette provides p) {
        MaterialTheme(colorScheme = scheme, typography = typography(p), content = content)
    }
}


/** Every text style in the theme's face (monospace for mono themes), scaled like the iPhone's fontScale. */
private fun typography(p: Palette): Typography {
    val base = Typography()
    val family = p.font ?: if (p.mono) FontFamily.Monospace else null
    fun TextStyle.t(): TextStyle {
        var s = this
        if (family != null) s = s.copy(fontFamily = family)
        if (p.fontScale != 1f) s = s.copy(fontSize = s.fontSize * p.fontScale, lineHeight = s.lineHeight * p.fontScale)
        if (p.condensed) s = s.copy(letterSpacing = (-0.02).em)
        return s
    }
    return Typography(
        displayLarge = base.displayLarge.t(), displayMedium = base.displayMedium.t(), displaySmall = base.displaySmall.t(),
        headlineLarge = base.headlineLarge.t(), headlineMedium = base.headlineMedium.t(), headlineSmall = base.headlineSmall.t(),
        titleLarge = base.titleLarge.t(), titleMedium = base.titleMedium.t(), titleSmall = base.titleSmall.t(),
        bodyLarge = base.bodyLarge.t(), bodyMedium = base.bodyMedium.t(), bodySmall = base.bodySmall.t(),
        labelLarge = base.labelLarge.t(), labelMedium = base.labelMedium.t(), labelSmall = base.labelSmall.t(),
    )
}

