package com.alenlvovich.triage.core.sound

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Process
import kotlin.concurrent.thread

/** Plays the computer's sound while its screen is up. Mixes with whatever else the phone is playing; the volume buttons work as usual. */
object SoundPlayer {
    private val queue = SoundQueue()
    @Volatile private var run: Any? = null
    val on get() = run != null

    @Synchronized fun start() {
        if (run != null) return
        val me = Any(); run = me
        queue.clear()
        thread(name = "triage-sound", isDaemon = true) {
            Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
            val f = AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(SoundCodec.RATE).setChannelMask(AudioFormat.CHANNEL_OUT_STEREO).build()
            val a = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build()
            val least = AudioTrack.getMinBufferSize(SoundCodec.RATE, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT).coerceAtLeast(480 * 4 * 2)
            val chunk = ShortArray(480 * 2)      // 10 ms
            while (run === me) {
                val t = try {
                    AudioTrack.Builder().setAudioAttributes(a).setAudioFormat(f).setBufferSizeInBytes(least).setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY).build()
                } catch (e: Exception) { Thread.sleep(1000); continue }
                try {
                    t.play()
                    while (run === me) {
                        queue.take(chunk)
                        if (t.write(chunk, 0, chunk.size) < 0) break      // the phone's sound system restarted, or its output went away: open it again
                    }
                } catch (e: IllegalStateException) { Thread.sleep(200) } finally { runCatching { t.pause(); t.flush() }; t.release() }
            }
        }
    }

    @Synchronized fun stop() { run = null; queue.clear() }

    fun take(packet: ByteArray) { if (run != null) SoundCodec.open(packet)?.let { queue.add(it) } }
}
