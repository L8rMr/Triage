package com.alenlvovich.triage

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/** The iPhone app's "Clinical dark": near-black, card grey, phosphor green. */
object Palette {
    val bg = Color(0xFF0B0D10)
    val card = Color(0xFF14191E)
    val stroke = Color(0xFF1E242C)
    val phosphor = Color(0xFF3DDC97)
    val warn = Color(0xFFFF7A6B)
    val amber = Color(0xFFF5B451)
    val text = Color(0xFFF2F4F5)
    val secondary = Color(0xFF9AA3AB)
}

@Composable
fun TriageTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Palette.phosphor, onPrimary = Color.Black,
            background = Palette.bg, onBackground = Palette.text,
            surface = Palette.card, onSurface = Palette.text,
            surfaceVariant = Palette.card, onSurfaceVariant = Palette.secondary,
            outline = Palette.stroke, error = Palette.warn,
        ),
        content = content,
    )
}
