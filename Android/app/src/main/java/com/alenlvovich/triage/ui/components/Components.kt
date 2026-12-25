package com.alenlvovich.triage.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Verified
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.models.Level
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/** The level colors: normal, elevated, critical (Color.vital / Color.pulse on the iPhone). */
@Composable fun levelColor(l: Level): Color = Triage.palette.let { when (l) { Level.Normal -> it.good; Level.Elevated -> it.heat; Level.Critical -> it.warn } }
@Composable fun vitalColor(stress: Double) = levelColor(Level.of(stress))
@Composable fun pulseColor(bpm: Double) = levelColor(Level.ofBpm(bpm))

/** A card's surface, as the skin draws one. */
@Composable
fun Modifier.themedCard(): Modifier = LocalSkin.current.surface(this, first = true, last = true)

/** A card in the theme's look (Card in Models.swift). */
@Composable
fun TriageCard(modifier: Modifier = Modifier, padding: Int = 16, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().themedCard().padding(padding.dp), content = content)
}

/** Behind every screen. */
@Composable
fun ThemeBackdrop(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) = LocalSkin.current.Backdrop(modifier, content)

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) = LocalSkin.current.Label(text, modifier)

/**
 * A level bar's fill. Colors on every theme but System 7, which has only black and white: there a 50% checker means
 * normal, a denser dither elevated and solid black critical (and colorblind-safe).
 */
@Composable
fun VitalFill(stress: Double, modifier: Modifier = Modifier, color: Color? = null) {
    val p = Triage.palette
    if (!p.oneBit) { Box(modifier.background(color ?: vitalColor(stress))); return }
    if (stress >= 0.75) { Box(modifier.background(Color.Black)); return }
    val dense = stress >= 0.45
    Canvas(modifier.border(0.5.dp, Color.Black)) {
        drawRect(Color.White)
        var y = 0f; var row = 0
        while (y < size.height) {
            var x = if (row % 2 == 0) 0f else 1f
            while (x < size.width) {
                drawRect(Color.Black, Offset(x, y), Size(1f, 1f))
                x += if (dense) (if (row % 2 == 0) 1f else 2f) else 2f
            }
            y += 1f; row += 1
        }
    }
}

/** After pairing: will this work away from home? Straight from what the computer reported on this connection. */
@Composable
fun ReachVerdict(away: Boolean, mac: String, onClose: (() -> Unit)? = null) {
    val p = Triage.palette
    TriageCard(padding = 14) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
            Icon(if (away) Icons.Filled.Verified else Icons.Filled.Home, null, tint = if (away) p.good else p.heat)
            Column(Modifier.weight(1f)) {
                Text(if (away) "Works away from home" else "Only works on home Wi-Fi for now", fontWeight = FontWeight.SemiBold,
                    style = MaterialTheme.typography.bodyMedium, color = p.text)
                Text(
                    if (away) "Your phone can reach it from anywhere: cellular, a café, the office."
                    else "Fix it on your $mac: Settings › Phone. Turn on Reach from anywhere there and update Triage; if it still says home only, turn on UPnP or NAT-PMP in your router's settings.",
                    style = MaterialTheme.typography.bodySmall, color = p.secondary,
                )
            }
            if (onClose != null) IconButton(onClick = onClose, Modifier.size(44.dp)) { Icon(Icons.Filled.Close, "Dismiss", tint = p.secondary) }
        }
    }
}

/** A round icon badge, the accent at 12% behind it (the connect screen's computer rows). */
@Composable
fun Badge(content: @Composable BoxScope.() -> Unit) {
    Box(Modifier.size(44.dp).background(Triage.palette.accent.copy(alpha = 0.12f), RoundedCornerShape(22.dp)), contentAlignment = Alignment.Center, content = content)
}

/** Centered, readable width on big screens (an open foldable, a tablet). */
fun Modifier.readable() = this.widthIn(max = 560.dp)
