package com.alenlvovich.triage.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Cancel
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.theme.CardStyle
import com.alenlvovich.triage.ui.theme.Readable
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The look (Look.swift on the iPhone): a quiet page, one living line, and few colors. Green means the pulse, the
// selected thing, or the main button. Everything else is text on cards.

/** The big plain sentence a screen opens with. */
@Composable
fun Headline(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.semantics { heading() }, color = Triage.palette.text,
        style = MaterialTheme.typography.headlineLarge.copy(fontWeight = FontWeight.Bold, letterSpacing = (-0.6).sp))
}

/** A group's name, in the page's own words. */
@Composable
fun GroupLabel(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier.semantics { heading() }, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.secondary)
}

enum class ButtonKind { Main, Soft, Danger }

/** The main button on a page: filled, full width, with words you can read on any color. */
@Composable
fun MainButton(text: String, modifier: Modifier = Modifier, kind: ButtonKind = ButtonKind.Main, enabled: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    val fill = when (kind) { ButtonKind.Main -> MaterialTheme.colorScheme.primary; ButtonKind.Soft -> p.text.copy(alpha = 0.08f); ButtonKind.Danger -> p.warn }
    Button(onClick, modifier.fillMaxWidth().heightIn(min = 50.dp), enabled = enabled, shape = RoundedCornerShape(if (p.radius >= 12) 25.dp else p.radius.dp),
        colors = ButtonDefaults.buttonColors(containerColor = fill, contentColor = if (kind == ButtonKind.Soft) p.text else Readable.on(fill)),
        elevation = null, contentPadding = PaddingValues(horizontal = 18.dp, vertical = 12.dp)) {
        Text(text, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
    }
}

/** A round button with its word under it. */
@Composable
fun RoundAction(title: String, icon: ImageVector, modifier: Modifier = Modifier, square: Boolean = false, enabled: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    val shape = RoundedCornerShape(if (p.radius < 12) p.radius.dp else if (square) 18.dp else 30.dp)
    Column(modifier.clip(RoundedCornerShape(12.dp)).clickable(enabled = enabled, role = Role.Button, onClick = onClick).padding(vertical = 4.dp).alpha(if (enabled) 1f else 0.4f),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(60.dp).background(p.card, shape).let { if (p.cardStyle != CardStyle.Quiet) it.border(1.dp, p.stroke, shape) else it }, contentAlignment = Alignment.Center) {
            Icon(icon, null, Modifier.size(25.dp), tint = p.accent)
        }
        Text(title, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.Medium, color = p.text, textAlign = TextAlign.Center)
    }
}

/** Search, the same on every page. */
@Composable
fun SearchField(text: String, set: (String) -> Unit, hint: String, modifier: Modifier = Modifier, go: () -> Unit = {}) {
    val p = Triage.palette
    val focus = androidx.compose.ui.platform.LocalFocusManager.current
    androidx.compose.material3.TextField(text, set, modifier.fillMaxWidth(), singleLine = true,
        placeholder = { Text(hint, color = p.secondary, maxLines = 1) },
        leadingIcon = { Icon(Icons.Outlined.Search, null, tint = p.secondary) },
        trailingIcon = if (text.isEmpty()) null else ({ androidx.compose.material3.IconButton(onClick = { set("") }) { Icon(Icons.Outlined.Cancel, "Clear", tint = p.secondary) } }),
        shape = RoundedCornerShape(minOf(p.radius, 18f).dp),
        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(autoCorrectEnabled = false, imeAction = androidx.compose.ui.text.input.ImeAction.Search),
        keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSearch = { focus.clearFocus(); go() }),
        colors = androidx.compose.material3.TextFieldDefaults.colors(focusedContainerColor = p.card, unfocusedContainerColor = p.card, focusedTextColor = p.text, unfocusedTextColor = p.text,
            cursorColor = p.accent, focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent))
}

/** Left-handed (Settings › This phone): the controls under your thumb swap sides. */
@Composable
fun Handed(content: @Composable () -> Unit) {
    val left = com.alenlvovich.triage.core.Core.prefs.bool("left.handed")
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides
        if (left) androidx.compose.ui.unit.LayoutDirection.Rtl else androidx.compose.ui.unit.LayoutDirection.Ltr, content = content)
}

/** A thin level: the text color when all is well, and only amber or red when it isn't. */
@Composable
fun LevelLine(fraction: Double, stress: Double = 0.0) {
    val p = Triage.palette
    Box(Modifier.fillMaxWidth().height(if (p.oneBit) 7.dp else 3.dp).clip(RoundedCornerShape(50)).background(p.text.copy(alpha = 0.1f))) {
        val m = Modifier.fillMaxWidth(fraction.coerceIn(0.01, 1.0).toFloat()).fillMaxHeight().clip(RoundedCornerShape(50))
        if (p.oneBit) VitalFill(stress, m) else Box(m.background(if (stress >= 0.75) p.warn else if (stress >= 0.6) p.heat else p.text))
    }
}

/** One heartbeat across the whole phone, drawn once: the moment a computer answers for the first time. */
@Composable
fun FirstBeat(name: String, done: () -> Unit) {
    val p = Triage.palette
    val view = LocalView.current
    val drawn = remember { Animatable(0f) }
    var shown by remember { mutableStateOf(false) }
    val words = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        launch { drawn.animateTo(1f, tween(1500, easing = FastOutSlowInEasing)) }
        delay(760)
        view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS)      // one tap in the hand, as the line jumps
        delay(420); shown = true
        words.animateTo(1f, tween(350))
    }
    ThemeBackdrop(Modifier.clickable(enabled = false) {}) {
        Column(Modifier.fillMaxSize().systemBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            Spacer(Modifier.weight(1f))
            Canvas(Modifier.fillMaxWidth().height(140.dp)) {
                val mid = size.height * 0.6f
                drawLine(p.text.copy(alpha = 0.16f), Offset(0f, mid), Offset(size.width, mid), 2.dp.toPx())
                val pts = listOf(0f to 0f, 0.38f to 0f, 0.41f to 0.07f, 0.436f to 0f, 0.47f to 0f, 0.49f to -0.07f, 0.526f to 0.52f, 0.565f to -0.25f, 0.59f to 0f,
                    0.637f to 0f, 0.668f to 0.09f, 0.70f to 0f, 1f to 0f)
                val path = Path().apply { pts.forEachIndexed { i, (x, y) -> if (i == 0) moveTo(x * size.width, mid - y * size.height) else lineTo(x * size.width, mid - y * size.height) } }
                val m = PathMeasure().apply { setPath(path, false) }
                val part = Path(); m.getSegment(0f, m.length * drawn.value, part, true)
                drawPath(part, p.accent, style = Stroke(2.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            Column(Modifier.padding(24.dp).alpha(words.value), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Connected to $name", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold, color = p.text, textAlign = TextAlign.Center)
                Text("You only pair once.", style = MaterialTheme.typography.bodyLarge, color = p.secondary)
            }
            Spacer(Modifier.weight(2f))
            MainButton("See How It's Doing", Modifier.padding(24.dp).alpha(words.value), enabled = shown, onClick = done)
        }
    }
}
