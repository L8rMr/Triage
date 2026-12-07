package com.alenlvovich.triage.feature.remote

import android.app.Activity
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map

/** A hinge across the window, top and bottom edge in window pixels. */
data class HingeBand(val top: Float, val bottom: Float)

/**
 * The iPhone's `fold(proxy)` (the display's division region): a phone half folded like a laptop puts the computer on
 * the top half and the keyboard and trackpad on the bottom. Android tells us through Jetpack WindowManager.
 */
object Hinge {
    /**
     * Where a hinge sits inside a view that starts [rootTop] px down the window and is [rootHeight] px tall, as
     * (top, bottom) in the view's own pixels. Null when it isn't across the view (pure, for tests).
     */
    fun local(band: HingeBand?, rootTop: Float, rootHeight: Float): Pair<Float, Float>? {
        band ?: return null
        val t = band.top - rootTop
        val b = band.bottom - rootTop
        if (rootHeight <= 0f || b <= 0f || t >= rootHeight) return null
        return t.coerceIn(0f, rootHeight) to b.coerceIn(0f, rootHeight)
    }

    /** Only a horizontal fold that's bent (or a hinge that splits two screens) counts, like the iPhone's check. */
    fun counts(horizontal: Boolean, halfOpen: Boolean, separating: Boolean) = horizontal && (halfOpen || separating)
}

/** The horizontal hinge of a half-folded phone, in window pixels, or null (flat, closed, or not a foldable). */
@Composable
fun rememberHorizontalHinge(activity: Activity?): HingeBand? {
    val flow = remember(activity) {
        if (activity == null) flowOf(null)
        else WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).map { info ->
            info.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull { f ->
                Hinge.counts(f.orientation == FoldingFeature.Orientation.HORIZONTAL, f.state == FoldingFeature.State.HALF_OPENED, f.isSeparating)
            }?.let { HingeBand(it.bounds.top.toFloat(), it.bounds.bottom.toFloat()) }
        }
    }
    val band by flow.collectAsState(null)
    return band
}
