package com.alenlvovich.triage.ui

import com.alenlvovich.triage.ui.components.SwipeMath
import com.alenlvovich.triage.ui.components.SwipeMath.Rest
import org.junit.Assert.assertEquals
import org.junit.Test

/** Where a swiped row comes to rest, like a List row's .swipeActions on the iPhone. */
class SwipeRowTest {
    private val reveal = 152f   // two buttons
    private val width = 400f

    @Test fun dragPastHalfTheButtonsStaysOpen() {
        assertEquals(Rest.Open, SwipeMath.rest(-100f, reveal, width, 0f, fullSwipe = false))
        assertEquals(Rest.Closed, SwipeMath.rest(-60f, reveal, width, 0f, fullSwipe = false))
        assertEquals(Rest.Open, SwipeMath.rest(90f, 76f, width, 0f, fullSwipe = true))   // leading side
    }

    @Test fun flicksWin() {
        assertEquals(Rest.Open, SwipeMath.rest(-30f, reveal, width, -1500f, fullSwipe = false))
        assertEquals(Rest.Closed, SwipeMath.rest(-120f, reveal, width, 1500f, fullSwipe = false))
    }

    @Test fun fullSwipeRunsTheFirstAction() {
        assertEquals(Rest.Full, SwipeMath.rest(-260f, reveal, width, 0f, fullSwipe = true))
        // not allowed (Apps): it just stays open
        assertEquals(Rest.Open, SwipeMath.rest(-260f, reveal, width, 0f, fullSwipe = false))
        assertEquals(width, SwipeMath.limit(reveal, width, fullSwipe = true), 0f)
        assertEquals(reveal * 1.15f, SwipeMath.limit(reveal, width, fullSwipe = false), 0.01f)
    }

    @Test fun nothingBehindNothingMoves() {
        assertEquals(Rest.Closed, SwipeMath.rest(-50f, 0f, width, 0f, fullSwipe = true))
        assertEquals(0f, SwipeMath.limit(0f, width, fullSwipe = true), 0f)
    }
}
