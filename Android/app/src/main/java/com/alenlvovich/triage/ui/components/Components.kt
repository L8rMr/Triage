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
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import com.alenlvovich.triage.ui.theme.Backdrop
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Palette
import com.alenlvovich.triage.ui.theme.Triage

/** The level colors: normal, elevated, critical (Color.vital / Color.pulse on the iPhone). */
@Composable fun levelColor(l: Level): Color = Triage.palette.let { when (l) { Level.Normal -> it.good; Level.Elevated -> it.heat; Level.Critical -> it.warn } }
@Composable fun vitalColor(stress: Double) = levelColor(Level.of(stress))
@Composable fun pulseColor(bpm: Double) = levelColor(Level.ofBpm(bpm))

/**
 * The Mac's card styles on the phone (ThemedCard in Models.swift): Win95's bevel, System 7's frame and hard shadow,
 * Aqua's gloss, XP's blue rim, Phosphor's dashes. Corners are exactly the theme's radius.
 */
@Composable
fun Modifier.themedCard(p: Palette = Triage.palette): Modifier {
    val r = p.radius.dp
    val shape = if (p.radius == 0f) RectangleShape else RoundedCornerShape(r)
    return when (p.cardStyle) {
        CardStyle.Quiet -> this.clip(shape).background(p.card, shape)
        CardStyle.Glass -> this.clip(shape).background(p.card, shape).border(0.5.dp, p.stroke.copy(alpha = 0.7f), shape)
        CardStyle.Flat -> this.clip(shape).background(p.card, shape).border(1.dp, p.stroke.copy(alpha = 0.6f), shape)
        CardStyle.Bevel -> this.background(p.card).drawBehind {
            // sunken, like a Windows 95 group box: dark on the top-left edge, white on the bottom-right
            val w = size.width; val h = size.height
            drawLine(Palette.hex(0x808080), Offset(0f, 0f), Offset(w, 0f), 2f)
            drawLine(Palette.hex(0x808080), Offset(0f, 0f), Offset(0f, h), 2f)
            drawLine(Color.White, Offset(0f, h - 1), Offset(w, h - 1), 2f)
            drawLine(Color.White, Offset(w - 1, 0f), Offset(w - 1, h), 2f)
        }
        CardStyle.OneBit -> this.drawBehind {
            drawRect(Color.Black, topLeft = Offset(2.dp.toPx(), 2.dp.toPx()), size = size)
            drawRect(Color.White)
            drawRect(Color.Black, style = Stroke(1.dp.toPx()))
        }
        CardStyle.Aqua -> this.shadow(2.dp, shape).background(Brush.verticalGradient(listOf(Color.White, Palette.hex(0xF2F2F2))), shape)
            .border(1.dp, Palette.hex(0xA5A5A5), shape)
        CardStyle.Xp -> this.clip(shape).background(Color.White, shape).border(1.dp, Palette.hex(0x7F9DB9), shape)
        CardStyle.Dashed -> this.background(p.card).drawBehind {
            drawRect(p.stroke, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))))
        }
    }
}

/** A card in the theme's look (Card in Models.swift). */
@Composable
fun TriageCard(modifier: Modifier = Modifier, padding: Int = 16, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().themedCard().padding(padding.dp), content = content)
}

/** Behind every screen: the theme's color, Aqua's pinstripes or Phosphor's scanlines. */
@Composable
fun ThemeBackdrop(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = {}) {
    val p = Triage.palette
    Box(modifier.fillMaxSize().drawBehind {
        drawRect(p.bg)
        when (p.backdrop) {
            Backdrop.Pinstripe -> { var y = 0f; while (y < size.height) { drawRect(Color.White.copy(alpha = 0.45f), Offset(0f, y), Size(size.width, 2f)); y += 4f } }
            Backdrop.Scanlines -> { var y = 0f; while (y < size.height) { drawRect(Color.Black.copy(alpha = 0.28f), Offset(0f, y), Size(size.width, 1f)); y += 3f } }
            Backdrop.Plain -> {}
        }
    }, content = content)
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.secondary)
}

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
                    else "Fix it on your $mac: Settings › ${if (mac == "PC") "Phone" else "iPhone"}. Turn on Reach from anywhere there and update Triage; if it still says home only, turn on UPnP or NAT-PMP in your router's settings.",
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
