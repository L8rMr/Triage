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
    val onAccent = if (p.accent.luminance() > 0.5f) Color.Black else Color.White
    val colors = if (p.dark) darkColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.stroke, outlineVariant = p.stroke, error = p.warn,
    ) else lightColorScheme(
        primary = p.accent, onPrimary = onAccent, secondary = p.accent, background = p.bg, onBackground = p.text,
        surface = p.card, onSurface = p.text, surfaceVariant = p.card, onSurfaceVariant = p.secondary,
        surfaceContainer = p.card, surfaceContainerHigh = p.card, outline = p.stroke, outlineVariant = p.stroke, error = p.warn,
    )
    // Appearance › Colors: each kind of control takes its own color, or "All buttons", or the theme's
    fun pick(kind: String) = (custom[kind] ?: custom["all"])?.let { Color(it) }
    fun on(c: Color) = if (c.luminance() > 0.5f) Color.Black else Color.White
    var scheme = colors
    pick("buttons")?.let { scheme = scheme.copy(primary = it, onPrimary = on(it)) }
    pick("choices")?.let { scheme = scheme.copy(secondaryContainer = it.copy(alpha = 0.35f), onSecondaryContainer = p.text) }
    pick("floating")?.let { scheme = scheme.copy(primaryContainer = it, onPrimaryContainer = on(it)) }
    custom["danger"]?.let { Color(it) }?.let { scheme = scheme.copy(error = it, onError = on(it)) }
    CompositionLocalProvider(LocalPalette provides p) {
        MaterialTheme(colorScheme = scheme, typography = typography(p), content = content)
    }
}

private fun Color.luminance(): Float = 0.2126f * red + 0.7152f * green + 0.0722f * blue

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

