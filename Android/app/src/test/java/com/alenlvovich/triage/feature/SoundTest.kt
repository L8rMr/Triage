package com.alenlvovich.triage.feature

import com.alenlvovich.triage.core.sound.SoundCodec
import com.alenlvovich.triage.core.sound.SoundQueue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same cases, with the same numbers, as SoundTests.cs on Windows and SoundCheck on the Mac and iPhone. */
class SoundTest {
    private fun sum(b: Sequence<Byte>): Long { var h = 2166136261L; for (x in b) h = ((h xor (x.toLong() and 255)) * 16777619L) and 0xffffffffL; return h }

    @Test fun samePacketsOnEveryPlatform() {
        var x = 12345
        val tune = ShortArray(9600 * 2)
        for (i in 0 until 9600) {
            x = x * 1103515245 + 12345
            val saw = i * 601 % 48_000 - 24_000; val sq = if (i / 55 % 2 == 0) 9000 else -9000; val noise = (x ushr 16 and 1023) - 512
            tune[i * 2] = (saw / 2 + noise).toShort(); tune[i * 2 + 1] = (sq + noise / 2).toShort()
        }
        val l = SoundCodec.Voice(); val r = SoundCodec.Voice()
        val sent = (0 until 10).map { SoundCodec.pack(tune.copyOfRange(it * 1920, it * 1920 + 1920), it, l, r) }
        assertEquals(2572533139L, sum(sent.asSequence().flatMap { it.asSequence() }))
        val back = sent.asSequence().flatMap { SoundCodec.open(it)!!.asSequence() }
        assertEquals(1033201173L, sum(back.flatMap { sequenceOf((it.toInt() shr 8).toByte(), it.toByte()) }))
    }

    @Test fun theBuffer() {
        val q = SoundQueue(); val part = ShortArray(1920) { 1000 }; val ear = ShortArray(1024)
        repeat(4) { q.add(part) }; q.take(ear); assertTrue(ear.all { it == 0.toShort() })      // 80 ms isn't enough to start
        q.add(part); q.take(ear); assertTrue(ear.all { it == 1000.toShort() } && q.playing)
        repeat(40) { q.add(part) }; assertTrue(q.have <= SoundQueue.MOST)                      // after a stall it skips ahead
        repeat(40) { q.take(ear) }; assertFalse(q.playing); assertTrue(ear.all { it == 0.toShort() })
    }

    @Test fun junkDoesNotBreakIt() {
        val r = java.util.Random(7)
        repeat(5000) { val b = ByteArray(r.nextInt(1500)).also(r::nextBytes); if (it % 2 == 0 && b.size > 2) { b[0] = 0x41; b[1] = 1 }; SoundCodec.open(b)?.let { o -> assertEquals((b.size - 10) * 2, o.size) } }
        assertNull(SoundCodec.open(ByteArray(0))); assertNull(SoundCodec.open(byteArrayOf(0x46, 1, 2)))
    }
}
