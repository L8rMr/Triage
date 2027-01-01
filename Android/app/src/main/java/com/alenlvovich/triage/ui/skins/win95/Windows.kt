package com.alenlvovich.triage.ui.skins.win95

import androidx.compose.foundation.ScrollState
import com.alenlvovich.triage.ui.theme.turned
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.ScrollableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.runtime.SideEffect
import androidx.core.view.WindowCompat
import androidx.compose.ui.window.DialogWindowProvider
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.alenlvovich.triage.ui.skin.EveryEdge

// Windows over the page, for Windows 95 and Windows XP alike: they open at once, and only their looks differ.

/** What's open over the page: its title bar goes gray under a question. */
internal object Desk {
    var over by mutableIntStateOf(0)
    /** The page a question is about, for its title bar. */
    var page by mutableStateOf("Triage")
}

/** A sheet's own first line becomes its window's title. Null: draw it on the page. */
internal val LocalCaption = staticCompositionLocalOf<MutableState<String?>?> { null }

/** Room for one window over the whole screen, [dim] behind it; a tap outside closes it. [darkClock]: the phone's own clock, which still shows above it, in dark letters. */
@Composable
internal fun Over(close: () -> Unit, dim: Float = 0f, darkClock: Boolean = true, content: @Composable BoxScope.() -> Unit) = Dialog(close, DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    EveryEdge(dim)
    val view = LocalView.current
    (view.parent as? DialogWindowProvider)?.window?.let { w -> val over = turned(); SideEffect { WindowCompat.getInsetsController(w, view).run { isAppearanceLightStatusBars = darkClock != over; isAppearanceLightNavigationBars = !over } } }
    DisposableEffect(Unit) { Desk.over++; onDispose { Desk.over-- } }
    Box(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "Close", onClick = close), content = content)
}

/** A tap on the window itself isn't a tap outside. */
@Composable
internal fun Modifier.solid() = clickable(remember { MutableInteractionSource() }, null) {}

/** A menu hangs from the lower edge of what opened it, its right side in line when there's no room to the right; above when there's none below. */
@Composable
internal fun Hanging(open: Boolean, close: () -> Unit, content: @Composable () -> Unit) {
    if (!open) return
    val margin = with(LocalDensity.current) { 6.dp.roundToPx() }
    Popup(remember(margin) { Below(margin) }, close, PopupProperties(focusable = true)) { content() }
}

private class Below(private val margin: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val x = if (anchorBounds.left + popupContentSize.width <= windowSize.width - margin) anchorBounds.left else anchorBounds.right - popupContentSize.width
        val under = windowSize.height - margin - anchorBounds.bottom >= popupContentSize.height
        val y = if (under) anchorBounds.bottom else if (anchorBounds.top - popupContentSize.height >= margin) anchorBounds.top - popupContentSize.height else windowSize.height - margin - popupContentSize.height
        return IntOffset(x.coerceIn(minOf(margin, maxOf(0, windowSize.width - popupContentSize.width)), maxOf(0, windowSize.width - popupContentSize.width)), maxOf(margin, y))
    }
}

/** Where a page is: how far down, and how much of it shows, both 0 to 1. Null when it all fits. */
internal fun ScrollableState.place(): Pair<Float, Float>? {
    if (!canScrollForward && !canScrollBackward) return null
    return when (this) {
        is ScrollState -> { val all = (maxValue + viewportSize).toFloat(); if (all <= 0) null else value / all to viewportSize / all }
        is LazyListState -> {
            val i = layoutInfo; val seen = i.visibleItemsInfo; if (seen.isEmpty()) return null
            val each = seen.sumOf { it.size }.toFloat() / seen.size; val all = maxOf(1f, each * i.totalItemsCount + i.beforeContentPadding + i.afterContentPadding)
            val room = (i.viewportEndOffset - i.viewportStartOffset).toFloat(); val part = (room / all).coerceIn(0.05f, 1f)
            (if (!canScrollForward) 1f - part else ((seen[0].index * each - seen[0].offset) / all).coerceIn(0f, 1f - part)) to part
        }
        else -> null
    }
}

/** Whether this page has ever been longer than the screen: a bar that comes stays, so the page never shuffles. */
@Composable
internal fun rememberLong(at: ScrollableState): Boolean {
    var long by remember(at) { mutableStateOf(false) }
    if (!long && (at.canScrollForward || at.canScrollBackward)) long = true
    return long
}
