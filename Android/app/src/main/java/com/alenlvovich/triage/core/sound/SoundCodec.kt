package com.alenlvovich.triage.core.sound

// The computer's sound on the phone, the pure half (tested on the JVM). 48,000 stereo samples a second, squeezed 4 to 1
// (IMA ADPCM), in packets of 20 ms that each open by themselves. Mac and iPhone: Sources/Triage/SoundCodec.swift.
// Windows: Remote/SoundCodec.cs. The same test numbers are in all three: change them together.
//
// A packet: 'A', 1, sequence (2 bytes), then for left and right the last value (2 bytes) and step (1), then one byte per
// moment, left in the low half. Big-endian.

object SoundCodec {
    const val RATE = 48_000
    const val HEADER = 10
    private val steps = intArrayOf(
        7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
        337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894,
        6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
    )
    private val moves = intArrayOf(-1, -1, -1, -1, 2, 4, 6, 8)

    class Voice(var last: Int = 0, var step: Int = 0)

    private fun take(v: Voice, code: Int): Short {
        val step = steps[v.step]
        var d = step shr 3
        if (code and 4 != 0) d += step
        if (code and 2 != 0) d += step shr 1
        if (code and 1 != 0) d += step shr 2
        v.last = (v.last + if (code and 8 != 0) -d else d).coerceIn(-32768, 32767)
        v.step = (v.step + moves[code and 7]).coerceIn(0, 88)
        return v.last.toShort()
    }

    /** Left, right, left, right… Null for anything that isn't one of these packets. */
    fun open(p: ByteArray): ShortArray? {
        if (p.size <= HEADER || p.size > HEADER + 4800 || p[0] != 0x41.toByte() || p[1] != 1.toByte()) return null
        fun two(i: Int) = ((p[i].toInt() and 255 shl 8) or (p[i + 1].toInt() and 255)).toShort().toInt()
        val l = Voice(two(4), p[6].toInt() and 255); val r = Voice(two(7), p[9].toInt() and 255)
        if (l.step > 88 || r.step > 88) return null
        val o = ShortArray((p.size - HEADER) * 2)
        for (i in HEADER until p.size) { val b = p[i].toInt() and 255; o[(i - HEADER) * 2] = take(l, b and 15); o[(i - HEADER) * 2 + 1] = take(r, b shr 4) }
        return o
    }

    /** Only the computers send; this is here so the tests can check all three platforms make the same packets. */
    fun pack(pcm: ShortArray, seq: Int, l: Voice, r: Voice): ByteArray {
        fun code(v: Voice, s: Int): Int {
            var d = s - v.last; var c = 0; val step = steps[v.step]
            if (d < 0) { c = 8; d = -d }
            if (d >= step) { c = c or 4; d -= step }
            if (d >= step shr 1) { c = c or 2; d -= step shr 1 }
            if (d >= step shr 2) c = c or 1
            take(v, c)
            return c
        }
        val n = pcm.size / 2; val o = ByteArray(HEADER + n)
        o[0] = 0x41; o[1] = 1; o[2] = (seq shr 8).toByte(); o[3] = seq.toByte()
        o[4] = (l.last shr 8).toByte(); o[5] = l.last.toByte(); o[6] = l.step.toByte()
        o[7] = (r.last shr 8).toByte(); o[8] = r.last.toByte(); o[9] = r.step.toByte()
        for (i in 0 until n) { val a = code(l, pcm[i * 2].toInt()); o[HEADER + i] = (a or (code(r, pcm[i * 2 + 1].toInt()) shl 4)).toByte() }
        return o
    }
}

/** What the phone plays from: a little sound kept in hand, so a late packet isn't heard. Counts are moments (left and right together). */
class SoundQueue {
    private val ring = ShortArray(32_768 * 2)
    private var head = 0
    private var count = 0
    @get:Synchronized var playing = false; private set
    @get:Synchronized val have get() = count / 2

    @Synchronized fun add(pcm: ShortArray) {
        for (s in pcm) {
            if (count == ring.size) { head = (head + 1) % ring.size; count-- }
            ring[(head + count) % ring.size] = s; count++
        }
        // never fall behind the picture: skip ahead instead
        if (count / 2 > MOST) { val skip = count - START * 2; head = (head + skip) % ring.size; count -= skip }
        if (count / 2 >= START) playing = true
    }

    /** Fills `to` completely; quiet when there's nothing. */
    @Synchronized fun take(to: ShortArray) {
        for (i in to.indices) {
            if (!playing || count == 0) { playing = false; to[i] = 0; continue }
            to[i] = ring[head]; head = (head + 1) % ring.size; count--
        }
    }

    @Synchronized fun clear() { head = 0; count = 0; playing = false }

    companion object { const val START = 4800; const val MOST = 14_400 }      // 100 ms to start, 300 ms at most
}
