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
import com.alenlvovich.triage.ui.skin.Button
import androidx.compose.material3.ButtonDefaults
import com.alenlvovich.triage.ui.skin.Icon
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
import com.alenlvovich.triage.ui.skin.ActionSpec
import com.alenlvovich.triage.ui.skin.ButtonSpec
import com.alenlvovich.triage.ui.skin.IconSpec
import com.alenlvovich.triage.ui.skin.KitNames
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.Place
import com.alenlvovich.triage.ui.skin.TitleKind
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// The pieces with Triage's own names (Look.swift on the iPhone). Each asks the skin to draw it; the ones named like
// Material's are in ui/skin/Pieces.kt.

/** The big plain sentence a screen opens with. */
@Composable
fun Headline(text: String, modifier: Modifier = Modifier) = LocalSkin.current.Title(text, TitleKind.Sentence, modifier)

/** A group's name, in the page's own words. */
@Composable
fun GroupLabel(text: String, modifier: Modifier = Modifier) = LocalSkin.current.Label(text, modifier)

/** [Main]: filled. [Soft]: the other one beside it. [Other]: an edge. [Text]: only words. [Danger]: removes something for good. */
enum class ButtonKind { Main, Soft, Danger, Other, Text, TextDanger }

/** The main button on a page: filled, full width, with words you can read on any color. */
@Composable
fun MainButton(text: String, modifier: Modifier = Modifier, kind: ButtonKind = ButtonKind.Main, enabled: Boolean = true, onClick: () -> Unit) =
    LocalSkin.current.Button(ButtonSpec(kind, enabled, true, Place.Page, onClick), modifier.fillMaxWidth()) { Text(text, textAlign = TextAlign.Center) }

/** A round button with its word under it. [name]: the kit's name for the icon. */
@Composable
fun RoundAction(title: String, icon: ImageVector, modifier: Modifier = Modifier, square: Boolean = false, enabled: Boolean = true, name: String? = null, onClick: () -> Unit) =
    LocalSkin.current.Round(ActionSpec(name ?: title, title, IconSpec(icon, name ?: KitNames.of(icon)), enabled, square, onClick), modifier)

/** Left-handed (Settings › This phone): the controls under your thumb swap sides. */
@Composable
fun Handed(content: @Composable () -> Unit) {
    val left = com.alenlvovich.triage.core.Core.prefs.bool("left.handed")
    androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalLayoutDirection provides
        if (left) androidx.compose.ui.unit.LayoutDirection.Rtl else androidx.compose.ui.unit.LayoutDirection.Ltr, content = content)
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
    ThemeBackdrop(Modifier.clickable(remember { androidx.compose.foundation.interaction.MutableInteractionSource() }, null) {}) {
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
