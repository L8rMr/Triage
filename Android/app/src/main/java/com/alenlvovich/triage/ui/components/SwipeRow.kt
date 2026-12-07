package com.alenlvovich.triage.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.matchParentSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

/** One button behind a row (the iPhone's `.swipeActions`). [tint] is the button's fill. */
class SwipeAction(val label: String, val tint: Color, val icon: ImageVector? = null, val run: () -> Unit)

/** Where a swipe comes to rest (pure, so it's tested): open, closed, or all the way across (the first action). */
object SwipeMath {
    enum class Rest { Closed, Open, Full }

    /**
     * [offset] is how far the row moved (px, + to the right), [reveal] the width of the buttons on that side,
     * [width] the row's width, [velocity] px/s. A flick opens or closes; a drag past half of the buttons stays open;
     * past 60 % of the row runs the first action if [fullSwipe].
     */
    fun rest(offset: Float, reveal: Float, width: Float, velocity: Float, fullSwipe: Boolean): Rest {
        if (reveal <= 0f || offset == 0f) return Rest.Closed
        val d = abs(offset)
        if (fullSwipe && width > 0f && d > width * 0.6f) return Rest.Full
        val outward = velocity * offset > 0
        if (abs(velocity) > 800f) return if (outward) Rest.Open else Rest.Closed
        return if (d > reveal / 2) Rest.Open else Rest.Closed
    }

    /** How far a drag may go: up to the whole row when a full swipe is allowed, else a little past the buttons. */
    fun limit(reveal: Float, width: Float, fullSwipe: Boolean) = if (reveal <= 0f) 0f else if (fullSwipe) width else reveal * 1.15f
}

/** Only one row is open at a time, like a List on the iPhone. */
private object OpenRow { var key by mutableStateOf<Any?>(null) }

/**
 * A row you can swipe to reveal buttons, like a List row's `.swipeActions` on the iPhone: [trailing] slide in from the
 * right (the first one at the edge, and a full swipe runs it), [leading] from the left. Long-press menus stay as they
 * are; TalkBack gets the same actions as custom actions.
 */
@Composable
fun SwipeRow(
    modifier: Modifier = Modifier,
    trailing: List<SwipeAction> = emptyList(),
    leading: List<SwipeAction> = emptyList(),
    fullSwipe: Boolean = true,
    content: @Composable () -> Unit,
) {
    if (trailing.isEmpty() && leading.isEmpty()) { Box(modifier) { content() }; return }
    val p = Triage.palette
    val density = LocalDensity.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val me = remember { Any() }
    val x = remember { Animatable(0f) }
    val quiet = remember { MutableInteractionSource() }
    var width by remember { mutableStateOf(0f) }
    var armed by remember { mutableStateOf(false) }
    val button = with(density) { 76.dp.toPx() }
    val rightReveal = trailing.size * button
    val leftReveal = leading.size * button

    fun settle(to: Float) = scope.launch { x.animateTo(to, spring(stiffness = 600f)) }
    fun close() = settle(0f)
    fun run(a: SwipeAction) { close(); if (OpenRow.key === me) OpenRow.key = null; a.run() }

    // another row opened: this one closes
    LaunchedEffect(OpenRow.key) { if (OpenRow.key !== me && x.value != 0f) close() }

    val drag = rememberDraggableState { d ->
        val lo = -SwipeMath.limit(rightReveal, width, fullSwipe && trailing.isNotEmpty())
        val hi = SwipeMath.limit(leftReveal, width, fullSwipe && leading.isNotEmpty())
        val v = (x.value + d).coerceIn(lo, hi)
        scope.launch { x.snapTo(v) }
        if (v != 0f && OpenRow.key !== me) OpenRow.key = me
        // the full swipe announces itself with a tick, like the iPhone
        val pastFull = width > 0f && abs(v) > width * 0.6f && fullSwipe
        if (pastFull != armed) { armed = pastFull; if (pastFull) haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove) }
    }

    Box(
        modifier.clipToBounds().onSizeChanged { width = it.width.toFloat() }.semantics {
            customActions = (leading + trailing).map { a -> CustomAccessibilityAction(a.label) { a.run(); true } }
        },
    ) {
        val off = x.value
        // the buttons behind the row
        if (off < 0f) Row(Modifier.matchParentSize(), horizontalArrangement = Arrangement.End) {
            val each = maxOf(-off, 0f) / trailing.size
            for (a in trailing.asReversed()) ActionButton(a, with(density) { each.toDp() }) { run(a) }
        }
        if (off > 0f) Row(Modifier.matchParentSize(), horizontalArrangement = Arrangement.Start) {
            val each = off / leading.size
            for (a in leading) ActionButton(a, with(density) { each.toDp() }) { run(a) }
        }
        Box(
            Modifier.offset { IntOffset(off.roundToInt(), 0) }
                .then(if (off != 0f) Modifier.background(p.bg) else Modifier)
                .draggable(drag, Orientation.Horizontal, onDragStopped = { v ->
                    armed = false
                    val side = if (x.value < 0f) trailing else leading
                    val reveal = if (x.value < 0f) rightReveal else leftReveal
                    when (SwipeMath.rest(x.value, reveal, width, v, fullSwipe)) {
                        SwipeMath.Rest.Full -> side.firstOrNull()?.let { a ->
                            // slide all the way across, then do it
                            x.animateTo(if (x.value < 0f) -width else width, spring(stiffness = 900f))
                            run(a)
                        } ?: close()
                        SwipeMath.Rest.Open -> settle(if (x.value < 0f) -rightReveal else leftReveal)
                        SwipeMath.Rest.Closed -> close()
                    }
                }),
        ) {
            content()
            // an open row: a tap anywhere on it closes it, like the iPhone
            if (off != 0f) Box(Modifier.matchParentSize().clickable(quiet, null) { close() })
        }
    }
}

@Composable
private fun ActionButton(a: SwipeAction, width: androidx.compose.ui.unit.Dp, onClick: () -> Unit) {
    Column(
        Modifier.width(width).fillMaxHeight().background(a.tint).clickable(onClick = onClick).padding(horizontal = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
    ) {
        a.icon?.let { Icon(it, null, Modifier.size(20.dp), tint = Color.White) }
        Text(a.label, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, textAlign = TextAlign.Center)
    }
}

/** The iPhone's swipe colors: red for destructive, gray for Info, the theme's amber and accent for the rest. */
object SwipeTint {
    val destructive = Color(0xFFFF3B30)
    val gray = Color(0xFF8E8E93)
}
