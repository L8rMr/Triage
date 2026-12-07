package com.alenlvovich.triage.feature.remote

import android.view.KeyEvent
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class KeyboardTest {
    @Test fun macLayoutMatchesMacKeyboardSwift() {
        val r = KeyLayout.rows(pc = false)
        assertEquals(5, r.size)
        assertEquals(listOf("escape") + (1..12).map { "f$it" }, r[0].map { it.key })
        assertEquals(listOf("`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "delete"), r[1].map { it.key })
        assertEquals("tab", r[2][0].key); assertEquals("\\", r[2].last().key); assertEquals("|", r[2].last().shifted)
        assertEquals("caps", r[3][0].key); assertEquals("return", r[3].last().key)
        assertEquals(listOf("shift", "shift"), r[4].mapNotNull { it.mod })
        assertEquals(listOf(1.4) + List(12) { 1.0 }, r[0].map { it.width })
        assertEquals("sun.min", r[0][1].symbol); assertEquals("speaker.wave.3", r[0][12].symbol)
        assertEquals(listOf("fn", "ctrl", "opt", "cmd", null, "cmd", "opt"), KeyLayout.bottom(false).map { it.mod })
        assertEquals(11.5, KeyLayout.bottom(false).sumOf { it.width }, 1e-9)
    }

    @Test fun pcLayoutHasWindowsLabels() {
        val r = KeyLayout.rows(pc = true)
        assertEquals(listOf("Esc") + (1..12).map { "F$it" } + "Del", r[0].map { it.label })
        assertEquals("forwarddelete", r[0].last().key)
        assertEquals("Backspace", r[1].last().label); assertEquals("delete", r[1].last().key)
        assertEquals("Enter", r[3].last().label)
        assertTrue(r[0].all { it.symbol == null })            // plain F-keys on a PC laptop
        assertEquals(listOf("Ctrl", "Win", "Alt", "", "Alt", "Ctrl"), KeyLayout.bottom(true).map { it.label })
        assertEquals(listOf("ctrl", "win", "opt", null, "opt", "ctrl"), KeyLayout.bottom(true).map { it.mod })
    }

    @Test fun keyIds() {
        assertEquals("q", KeyLayout.key("2.1", pc = false)?.key)
        assertEquals("space", KeyLayout.key("b.4", pc = false)?.key)
        assertEquals("space", KeyLayout.key("b.3", pc = true)?.key)
        assertEquals("up", KeyLayout.key("a.up", pc = false)?.key)
        assertNull(KeyLayout.key("9.9", pc = false))
        assertNull(KeyLayout.key("x", pc = false))
        // without the F-row the rows shift up
        assertEquals("q", KeyLayout.key("1.1", pc = false, showFRow = false)?.key)
    }

    @Test fun balloonText() {
        val a = KeyLayout.key("3.1", false)!!
        assertEquals("a", KeyLayout.popText(a, false)); assertEquals("A", KeyLayout.popText(a, true))
        val one = KeyLayout.key("1.1", false)!!
        assertEquals("1", KeyLayout.popText(one, false)); assertEquals("!", KeyLayout.popText(one, true))
        assertNull(KeyLayout.popText(KeyLayout.key("0.3", false)!!, false))     // F-keys
        assertNull(KeyLayout.popText(KeyLayout.key("b.4", false)!!, false))     // space repeats, no balloon
    }

    @Test fun stickyModifiers() {
        var (m, l) = KeyLayout.tapMod("cmd", emptySet(), emptySet())
        assertEquals(setOf("cmd"), m); assertEquals(emptySet<String>(), l)
        KeyLayout.tapMod("cmd", m, l).let { m = it.first; l = it.second }
        assertEquals(emptySet<String>(), m); assertEquals(setOf("cmd"), l)          // second tap locks
        KeyLayout.tapMod("cmd", m, l).let { m = it.first; l = it.second }
        assertEquals(emptySet<String>(), m); assertEquals(emptySet<String>(), l)    // third lets go
    }

    @Test fun echo() {
        assertEquals("⇧⌘A", KeyLayout.echoTag("a", listOf("shift", "cmd"), pc = false))
        assertEquals("Ctrl+⇧A", KeyLayout.echoTag("a", listOf("shift", "ctrl"), pc = true))
        assertEquals("⌫", KeyLayout.echoTag("delete", emptyList(), false))
        var e = KeyLayout.echoPush(emptyList(), "⌫")
        e = KeyLayout.echoPush(e, "⌫"); e = KeyLayout.echoPush(e, "⌫")
        assertEquals(listOf("⌫×3"), e)
        e = KeyLayout.echoPush(listOf("5"), "5")
        assertEquals(listOf("5×2"), e)
        assertEquals(14, (1..20).fold(emptyList<String>()) { acc, i -> KeyLayout.echoPush(acc, "k$i") }.size)
    }

    @Test fun hardwareKeys() {
        val none = { emptyList<String>() }
        assertEquals(listOf(Ev.key("left", listOf("shift"))), HardwareKeys.events(KeyEvent.KEYCODE_DPAD_LEFT, 0, false, false, false, true, none, false))
        assertEquals(listOf(Ev.key("c", listOf("cmd"))), HardwareKeys.events(KeyEvent.KEYCODE_C, 'c'.code, true, false, false, false, none, false))
        assertEquals(listOf(Ev.key("space", listOf("ctrl"))), HardwareKeys.events(KeyEvent.KEYCODE_SPACE, ' '.code, false, false, true, false, none, false))
        assertNull(HardwareKeys.events(KeyEvent.KEYCODE_A, 'a'.code, false, false, false, false, none, false))   // the text field types it
        assertEquals(listOf(Ev.text("a")), HardwareKeys.events(KeyEvent.KEYCODE_A, 'a'.code, false, false, false, false, none, true))
        assertEquals(listOf(Ev.key("a", listOf("cmd"))), HardwareKeys.events(KeyEvent.KEYCODE_A, 'a'.code, false, false, false, false, { listOf("cmd") }, true))
        assertEquals(listOf(Ev.key("return", emptyList())), HardwareKeys.events(KeyEvent.KEYCODE_ENTER, '\n'.code, false, false, false, false, none, true))
        assertEquals(listOf(Ev.key("delete", emptyList())), HardwareKeys.events(KeyEvent.KEYCODE_DEL, 0, false, false, false, false, none, true))
    }

    private class Dict(val bad: Map<String, List<String>>, val complete: Map<String, List<String>> = emptyMap()) : SpellDict {
        override fun misspelled(word: String) = word.lowercase() in bad
        override fun guesses(word: String) = bad[word.lowercase()] ?: emptyList()
        override fun completions(word: String) = complete[word.lowercase()] ?: emptyList()
    }

    @Test fun spellerFixesAndUndoes() {
        var t = 0L
        val s = Speller(Dict(mapOf("teh" to listOf("the", "tea"))), now = { t })
        val keys = mutableListOf<String>(); val typed = mutableListOf<String>(); val flashed = mutableListOf<String>()
        for (k in listOf("t", "e", "h")) s.track(k, shifted = false, plain = true)
        assertEquals(listOf("teh", "the", "tea"), s.suggestions)
        s.correct({ keys += it }, { typed += it }, { flashed += it })
        assertEquals(listOf("delete", "delete", "delete"), keys); assertEquals(listOf("the"), typed); assertEquals(listOf("the"), flashed)
        s.track("space", false, true)
        val fix = s.lastFix!!
        keys.clear(); typed.clear()
        s.undo(fix, { keys += it }, { typed += it })
        assertEquals(4, keys.size); assertEquals(listOf("teh"), typed)
        // learned: no second correction of the same word
        s.track("space", false, true)
        for (k in listOf("t", "e", "h")) s.track(k, false, true)
        typed.clear(); s.correct({}, { typed += it }, {})
        assertTrue(typed.isEmpty())
        // a pause forgets the word
        t += 7_000; s.track("x", false, true)
        assertEquals("x", s.word)
    }

    @Test fun spellerLeavesCapsAndShortcutsAlone() {
        val s = Speller(Dict(mapOf("iphone" to listOf("phone"))))
        for (k in listOf("i", "P", "h", "o", "n", "e")) s.track(k.lowercase(), shifted = k[0].isUpperCase(), plain = true)
        val typed = mutableListOf<String>()
        s.correct({}, { typed += it }, {})
        assertTrue(typed.isEmpty())
        s.track("c", false, plain = false)
        assertEquals("", s.word)
        assertEquals(1, Speller.distance("kitten", "kittn")); assertEquals(3, Speller.distance("kitten", "sitting"))
        assertFalse(Speller.distance("", "abc") != 3)
    }

    @Test fun suggestionTapReplacesTheWord() {
        val s = Speller(Dict(emptyMap(), mapOf("hel" to listOf("hello", "help"))))
        for (k in listOf("h", "e", "l")) s.track(k, false, true)
        assertEquals(listOf("hel", "hello", "help"), s.suggestions)
        val keys = mutableListOf<String>(); val typed = mutableListOf<String>()
        s.use("hello", { keys += it }, { typed += it })
        assertEquals(3, keys.size); assertEquals(listOf("hello "), typed)
    }

    @Test fun completionsComeFromTheCheckersGuesses() {
        // the checker's guesses for a word in progress: only the ones that carry on from it are completions
        assertEquals(listOf("hello", "help"), Speller.completionsFrom("hel", listOf("he'll", "hello", "Hello", "help", "hel", "hell o")))
        assertEquals(listOf("Thanks"), Speller.completionsFrom("Th", listOf("Thanks", "the")).take(1))
        assertTrue(Speller.completionsFrom("", listOf("a")).isEmpty())
    }

    @Test fun hingeSplitsTheRemoteLikeTheDuo() {
        // a hinge 1000…1040 px down the window, the remote starting 100 px down and 2000 tall
        assertEquals(900f to 940f, Hinge.local(HingeBand(1000f, 1040f), 100f, 2000f))
        // above or below the view: no split
        assertNull(Hinge.local(HingeBand(10f, 40f), 100f, 2000f))
        assertNull(Hinge.local(HingeBand(2200f, 2240f), 100f, 2000f))
        assertNull(Hinge.local(null, 0f, 2000f))
        // only a horizontal fold that's bent (or splits two screens) counts
        assertTrue(Hinge.counts(horizontal = true, halfOpen = true, separating = false))
        assertTrue(Hinge.counts(horizontal = true, halfOpen = false, separating = true))
        assertFalse(Hinge.counts(horizontal = true, halfOpen = false, separating = false))
        assertFalse(Hinge.counts(horizontal = false, halfOpen = true, separating = true))
    }

    @Test fun videoPackets() {
        // a keyframe: 'V', H.264, key, 2 sets (SPS 0x67…, PPS 0x68…), then two NALs with 4-byte lengths
        val sps = byteArrayOf(0x67, 0x42, 0x00, 0x1f); val pps = byteArrayOf(0x68, 0xce.toByte(), 0x3c)
        val nal1 = byteArrayOf(0x65, 1, 2, 3); val nal2 = byteArrayOf(0x65, 9)
        val d = byteArrayOf(0x56, 0, 1, 2, 0, 4) + sps + byteArrayOf(0, 3) + pps +
            byteArrayOf(0, 0, 0, 4) + nal1 + byteArrayOf(0, 0, 0, 2) + nal2
        val p = VideoPacket.parse(d)!!
        assertFalse(p.hevc); assertTrue(p.key); assertEquals(2, p.sets.size)
        assertArrayEquals(sps, p.sets[0]); assertArrayEquals(pps, p.sets[1])
        assertArrayEquals(byteArrayOf(0, 0, 0, 1) + nal1 + byteArrayOf(0, 0, 0, 1) + nal2, VideoPacket.annexB(p.body))
        val csd = VideoPacket.csd(p.sets, hevc = false)
        assertArrayEquals(byteArrayOf(0, 0, 0, 1) + sps, csd[0]); assertArrayEquals(byteArrayOf(0, 0, 0, 1) + pps, csd[1])
        assertEquals(1, VideoPacket.csd(p.sets, hevc = true).size)
        // a delta frame from an HEVC Mac
        val q = VideoPacket.parse(byteArrayOf(0x56, 1, 0, 0, 0, 0, 1, 0x02))!!
        assertTrue(q.hevc); assertFalse(q.key); assertTrue(q.sets.isEmpty())
        // truncated or garbled: nothing
        assertNull(VideoPacket.parse(byteArrayOf(0x56, 0, 1, 1, 0, 9, 1)))
        assertNull(VideoPacket.parse(byteArrayOf(0x46, 0, 0, 0, 0)))
        assertNull(VideoPacket.annexB(byteArrayOf(0, 0, 0, 9, 1)))
        assertTrue(VideoPacket.same(p.sets, listOf(sps.copyOf(), pps.copyOf())))
        assertFalse(VideoPacket.same(null, p.sets))
    }
}
