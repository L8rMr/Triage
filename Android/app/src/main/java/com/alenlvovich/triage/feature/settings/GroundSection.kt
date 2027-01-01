package com.alenlvovich.triage.feature.settings

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.Rgb
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Choice
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.ModalBottomSheet
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.OutlinedTextField
import com.alenlvovich.triage.ui.skin.Slider
import com.alenlvovich.triage.ui.skin.TextButton
import com.alenlvovich.triage.ui.theme.Ground
import com.alenlvovich.triage.ui.theme.Triage
import com.alenlvovich.triage.ui.theme.natural
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val Backs = listOf("FFFFFF", "F4E8CF", "DCE9DF", "CFE0F4", "F8D3DF", "4A2C2A", "0F3B3A", "12264F", "2D1B45", "3A3A3C", "000000").map { Rgb.of(it)!!.argb }

/** Settings › Appearance: your own background color, inverted colors, and the wallpaper (GroundSection in Ground.swift). */
@Composable
internal fun GroundSection() {
    val p = Triage.palette; val ctx = LocalContext.current; val scope = rememberCoroutineScope()
    val set by Core.theme.ground.collectAsState()
    var why by remember { mutableStateOf<String?>(null) }
    val photo = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u ->
        if (u != null) scope.launch {
            why = withContext(Dispatchers.IO) { Ground.keep(ctx, u) }
            if (why == null) Core.theme.setGround(Core.theme.ground.value.copy(paper = "own", stamp = System.currentTimeMillis()))
        }
    }
    @Composable fun small(t: String) = Text(t, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
    Section("Background") {
        ColorRow("Background color", Backs, Rgb.of(set.back)?.argb) { Core.theme.setGround(set.copy(back = it?.let { c -> Rgb.of(c).hex }.orEmpty())) }
        small("If words would be hard to read on a color, Triage uses its nearest readable shade.")
        Text("Invert colors", Modifier.padding(top = 6.dp), style = MaterialTheme.typography.bodyLarge, color = p.text)
        Choice(listOf("" to "Off", "smart" to "Light and dark", "full" to "Everything"), set.invert) { Core.theme.setGround(set.copy(invert = it)) }
        small(when (set.invert) { "full" -> "Everything, like a photo negative."; "smart" -> "Light and dark trade places. Pictures stay as they are."; else -> "Trade light for dark, or turn every color over." })
    }
    Section("Wallpaper") {
        val mine = remember(set.stamp, set.paper) { Ground.own(ctx).exists() }
        val tiles = listOf(Ground.Paper("", "None", "")) + Ground.papers + (if (mine) listOf(Ground.Paper("own", "Yours", "Your own picture")) else emptyList())
        BoxWithConstraints { val across = if (maxWidth > 480.dp) 5 else 3
            Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (row in tiles.chunked(across)) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (t in row) {
                        val on = set.paper == t.id
                        Column(Modifier.weight(1f).selectable(on, role = Role.RadioButton) { Core.theme.setGround(set.copy(paper = t.id)) }.padding(vertical = 4.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                            val edge = p.soft(12f)
                            var small by remember { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
                            LaunchedEffect(t.id, p, set.stamp, set.invert) { small = if (t.id.isEmpty()) null else withContext(Dispatchers.Default) { Ground.image(ctx, "", p, set.copy(paper = t.id, strength = 0.7f), wide = false, small = true) } }
                            Box(Modifier.fillMaxWidth().height(132.dp).clip(edge).background(p.bg).border(if (on) 3.dp else 1.dp, if (on) p.text else p.edge, edge), contentAlignment = Alignment.Center) {
                                small?.let { Image(it, null, Modifier.fillMaxSize().padding(if (on) 3.dp else 1.dp).natural(t.id == "own"), contentScale = ContentScale.Crop) } ?: if (t.id.isEmpty()) Icon(Icons.Filled.Close, null, tint = p.secondary) else Unit
                            }
                            Text(t.title, Modifier.semantics { if (t.what.isNotEmpty()) contentDescription = "${t.title}. ${t.what}" }, style = MaterialTheme.typography.labelMedium, fontWeight = if (on) FontWeight.Bold else FontWeight.Medium, color = p.text, textAlign = TextAlign.Center)
                        }
                    }
                    repeat(across - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
        OutlinedButton(onClick = { photo.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }, Modifier.fillMaxWidth()) { Text(if (mine) "Pick another picture" else "Use your own picture") }
        why?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = p.warn) }
        if (set.paper.isNotEmpty()) {
            var v by remember(set.strength) { mutableFloatStateOf(set.strength) }
            Text("How strong", Modifier.padding(top = 6.dp), style = MaterialTheme.typography.bodyLarge, color = p.text)
            Slider(v, { v = it }, Modifier.fillMaxWidth().semantics { contentDescription = "How strong the wallpaper is" }, onValueChangeFinished = { Core.theme.setGround(Core.theme.ground.value.copy(strength = v)) })
        }
        small("Ours are drawn in your theme's colors. All of them stay faint enough to read over.")
    }
}

/** A row of colors to press, the theme's own first, and a wheel for any other. */
@Composable
internal fun ColorRow(title: String, colors: List<Int>, now: Int?, set: (Int?) -> Unit) {
    val p = Triage.palette; var wheel by remember { mutableStateOf(false) }; val mine = now != null && now !in colors
    Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        Text(title, style = MaterialTheme.typography.bodyLarge, color = p.text)
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(top = 8.dp).selectableGroup(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            // no color of your own
            Box(Modifier.size(32.dp).border(if (now == null) 2.dp else 1.dp, if (now == null) p.text else p.stroke, p.round).selectable(now == null, role = Role.RadioButton) { set(null) }.semantics { contentDescription = "$title: theme color" }, contentAlignment = Alignment.Center) {
                Text("A", style = MaterialTheme.typography.labelSmall, color = p.secondary)
            }
            Box(Modifier.size(32.dp).background(Brush.sweepGradient(hues), p.round).border(if (mine) 3.dp else 0.dp, if (mine) p.text else Color.Transparent, p.round).selectable(mine, role = Role.Button) { wheel = true }.semantics { contentDescription = "$title: any color, with a wheel" }, contentAlignment = Alignment.Center) {
                Box(Modifier.size(15.dp).background(if (mine) Color(now!!) else Color.White, p.round))
            }
            for (c in colors) Box(Modifier.size(32.dp).background(Color(c), p.round).border(if (now == c) 3.dp else 1.dp, if (now == c) p.text else p.stroke, p.round).selectable(now == c, role = Role.RadioButton) { set(c) }.semantics { contentDescription = "$title: color ${Rgb.of(c).hex}" })
        }
    }
    if (wheel) ModalBottomSheet({ wheel = false }) { WheelSheet(title, now, set) { wheel = false } }
}

@Composable
internal fun WheelSheet(title: String, now: Int?, set: (Int?) -> Unit, close: () -> Unit) = Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 20.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
    Text(title, style = MaterialTheme.typography.titleLarge, color = Triage.palette.text)
    ColorWheel(now?.let { Rgb.of(it) } ?: Rgb(0x2F, 0x8F, 0xC8)) { set(it.argb) }
    Button(onClick = close, Modifier.fillMaxWidth()) { Text("Done") }
    TextButton(onClick = { set(null); close() }) { Text("Use the theme's own") }
}

/** Hue, strength, and brightness, 0 to 1 each. */
internal data class Hsv(val h: Float, val s: Float, val v: Float) {
    val rgb: Rgb get() {
        fun part(n: Int): Int { val k = (n + h * 6) % 6; return ((v - v * s * minOf(k, 4 - k, 1f).coerceAtLeast(0f)) * 255).roundToInt() }
        return Rgb(part(5), part(3), part(1))
    }
    companion object {
        fun of(c: Rgb): Hsv {
            val r = c.r / 255f; val g = c.g / 255f; val b = c.b / 255f; val hi = maxOf(r, g, b); val d = hi - minOf(r, g, b)
            if (d <= 0) return Hsv(0f, 0f, hi)
            val h = if (hi == r) (g - b) / d else if (hi == g) (b - r) / d + 2 else (r - g) / d + 4
            return Hsv((h / 6 + 1) % 1, d / hi, hi)
        }
    }
}
private val hues = (0..12).map { Color(Hsv((it % 12) / 12f, 1f, 1f).rgb.argb) }

/** Around is the hue, out from the middle is how strong, and the bar under it is how bright. [done] is called when you let go: a new color redraws the whole app. */
@Composable
internal fun ColorWheel(start: Rgb, done: (Rgb) -> Unit) {
    val p = Triage.palette; var at by remember { mutableStateOf(Hsv.of(start)) }; var typed by remember { mutableStateOf(start.hex) }; val say by rememberUpdatedState(done)
    fun go(h: Hsv) { at = h; typed = h.rgb.hex; say(h.rgb) }
    fun DrawScope.dot(o: Offset) { val r = 11.dp.toPx(); drawCircle(Color(at.rgb.argb), r, o); drawCircle(Color.White, r - 1.dp.toPx(), o, style = Stroke(2.5.dp.toPx())); drawCircle(Color.Black.copy(alpha = 0.55f), r, o, style = Stroke(1.dp.toPx())) }
    Canvas(Modifier.size(264.dp).pointerInput(Unit) {
        awaitEachGesture {
            fun move(o: Offset) { val x = o.x / size.width * 2 - 1; val y = o.y / size.height * 2 - 1; val s = hypot(x, y).coerceAtMost(1f); at = Hsv(if (s > 0.02f) ((atan2(y, x) / (2 * PI) + 1) % 1).toFloat() else at.h, s, if (at.v < 0.06f) 1f else at.v) }      // from black, every hue would still be black
            val d = awaitFirstDown(); d.consume(); move(d.position)
            while (true) { val e = awaitPointerEvent().changes.firstOrNull { it.id == d.id } ?: break; e.consume(); if (!e.pressed) break; move(e.position) }
            go(at)
        }
    }.semantics { contentDescription = "Color wheel"; stateDescription = "#" + at.rgb.hex; progressBarRangeInfo = ProgressBarRangeInfo(at.h, 0f..1f, 23); setProgress { v -> go(at.copy(h = v % 1f)); true } }) {
        val r = size.minDimension / 2
        drawCircle(Brush.sweepGradient(hues)); drawCircle(Brush.radialGradient(listOf(Color.White, Color.White.copy(alpha = 0f)))); drawCircle(Color.Black.copy(alpha = 1 - at.v)); drawCircle(p.edge, r - 0.5.dp.toPx(), style = Stroke(1.dp.toPx()))
        val t = at.h * 2 * PI; dot(center + Offset((cos(t) * at.s * r).toFloat(), (sin(t) * at.s * r).toFloat()))
    }
    Canvas(Modifier.width(264.dp).height(44.dp).pointerInput(Unit) {
        awaitEachGesture {
            val r = 11.dp.toPx(); fun move(o: Offset) { at = at.copy(v = ((o.x - r) / (size.width - 2 * r)).coerceIn(0f, 1f)) }
            val d = awaitFirstDown(); d.consume(); move(d.position)
            while (true) { val e = awaitPointerEvent().changes.firstOrNull { it.id == d.id } ?: break; e.consume(); if (!e.pressed) break; move(e.position) }
            go(at)
        }
    }.semantics { contentDescription = "Brightness"; stateDescription = "${(at.v * 100).roundToInt()} percent"; progressBarRangeInfo = ProgressBarRangeInfo(at.v, 0f..1f); setProgress { v -> go(at.copy(v = v.coerceIn(0f, 1f))); true } }) {
        val h = 16.dp.toPx(); val r = 11.dp.toPx(); val o = Offset(0f, (size.height - h) / 2); val s = size.copy(height = h)
        drawRoundRect(Brush.horizontalGradient(listOf(Color.Black, Color(at.copy(v = 1f).rgb.argb))), o, s, CornerRadius(h / 2)); drawRoundRect(p.edge, o, s, CornerRadius(h / 2), style = Stroke(1.dp.toPx()))
        dot(Offset(r + at.v * (size.width - 2 * r), size.height / 2))
    }
    fun enter() { val c = Rgb.of(typed.trim('#', ' ').takeIf { it.length == 6 }); if (c == null) typed = at.rgb.hex else go(Hsv.of(c)) }
    OutlinedTextField(typed, { typed = it.take(7) }, Modifier.width(264.dp), label = { Text("Color code") }, singleLine = true, keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false, imeAction = ImeAction.Done), keyboardActions = KeyboardActions(onDone = { enter() }))
}
