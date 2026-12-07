package com.alenlvovich.triage.feature.remote

import java.io.ByteArrayOutputStream

/**
 * One "V" frame from the computer (ScreenShare.swift's VideoEncoder.package, H264.cs on the PC):
 * 'V', codec (1 = HEVC, 0 = H.264), keyframe flag, then on keyframes a count and that many 16-bit-length parameter
 * sets (SPS/PPS, or VPS/SPS/PPS), then the NAL units each with a 4-byte big-endian length (AVCC).
 */
class VideoPacket(val hevc: Boolean, val key: Boolean, val sets: List<ByteArray>, val body: ByteArray) {
    companion object {
        private val START = byteArrayOf(0, 0, 0, 1)

        fun parse(d: ByteArray): VideoPacket? {
            if (d.size <= 4 || d[0] != 0x56.toByte()) return null
            val hevc = d[1].toInt() == 1
            val key = d[2].toInt() == 1
            var i = 3
            val sets = mutableListOf<ByteArray>()
            if (key) {
                val n = d[i].toInt() and 0xFF; i += 1
                repeat(n) {
                    if (i + 2 > d.size) return null
                    val len = ((d[i].toInt() and 0xFF) shl 8) or (d[i + 1].toInt() and 0xFF); i += 2
                    if (i + len > d.size) return null
                    sets += d.copyOfRange(i, i + len); i += len
                }
            }
            return VideoPacket(hevc, key, sets, d.copyOfRange(i, d.size))
        }

        /** 4-byte lengths → Annex B start codes, which is what MediaCodec eats. Null if the lengths don't add up. */
        fun annexB(avcc: ByteArray): ByteArray? {
            val out = ByteArrayOutputStream(avcc.size + 16)
            var i = 0
            while (i + 4 <= avcc.size) {
                val len = ((avcc[i].toInt() and 0xFF) shl 24) or ((avcc[i + 1].toInt() and 0xFF) shl 16) or
                    ((avcc[i + 2].toInt() and 0xFF) shl 8) or (avcc[i + 3].toInt() and 0xFF)
                i += 4
                if (len < 0 || i + len > avcc.size) return null
                out.write(START); out.write(avcc, i, len)
                i += len
            }
            return if (i == avcc.size) out.toByteArray() else null
        }

        /** Parameter sets as codec-specific data: H.264 wants SPS in csd-0 and PPS in csd-1; HEVC all of them in csd-0. */
        fun csd(sets: List<ByteArray>, hevc: Boolean): List<ByteArray> {
            fun join(l: List<ByteArray>) = ByteArrayOutputStream().apply { l.forEach { write(START); write(it) } }.toByteArray()
            if (hevc) return listOf(join(sets))
            val sps = sets.filter { it.isNotEmpty() && (it[0].toInt() and 0x1F) == 7 }
            val pps = sets.filter { it.isNotEmpty() && (it[0].toInt() and 0x1F) == 8 }
            return if (sps.isNotEmpty() && pps.isNotEmpty()) listOf(join(sps), join(pps)) else listOf(join(sets))
        }

        fun same(a: List<ByteArray>?, b: List<ByteArray>): Boolean = a != null && a.size == b.size && a.indices.all { a[it].contentEquals(b[it]) }
    }
}
