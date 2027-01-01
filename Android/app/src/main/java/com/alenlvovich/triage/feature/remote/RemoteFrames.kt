package com.alenlvovich.triage.feature.remote

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaCodec
import android.media.MediaCodecList
import android.media.MediaFormat
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.util.Base64
import android.view.Surface
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Two kinds of picture arrive: hardware video ("V", HEVC/H.264) decoded by MediaCodec straight onto a Surface, or
 * JPEGs ("F") from older computers. Video frames never touch the main thread. Everything the screen shows from the
 * computer's pushes lives here too (RemoteFrames in RemoteScreen.swift).
 */
object RemoteFrames {
    private val main = Handler(Looper.getMainLooper())

    var image by mutableStateOf<ImageBitmap?>(null); private set
    /** Set once video is coming (the view for it must exist before the decoder can start). */
    var video by mutableStateOf(false); private set
    var videoSize by mutableStateOf<Sz?>(null); private set
    var note by mutableStateOf<String?>(null); private set
    /** The computer has an approval or sign-in prompt up: what to say, and whether the phone can answer it. */
    var prompt by mutableStateOf<String?>(null)
    var promptControl by mutableStateOf(false)
    /** The message that was swiped away: it comes back only for the next one. */
    var promptRead by mutableStateOf(false)
    /** A Windows prompt this phone answers is up: only the helper's sealed pictures are shown. */
    val sealedMode get() = prompt != null && promptControl
    /** When the sealed picture on screen was taken (the PC's clock) and when it arrived (this phone's clock). */
    @Volatile var sealedAt = 0L; private set
    var sealedFreshAt by mutableStateOf(0L); private set
    @Volatile private var gen = 0
    fun sealedSeen(at: Long) { sealedAt = at; sealedFreshAt = SystemClock.elapsedRealtime() }
    /** The helper's picture is current: only then do taps count. */
    val sealedLive get() = sealedMode && SystemClock.elapsedRealtime() - sealedFreshAt < 1500
    /** A prompt came up, or its picture went stale: show nothing rather than a picture you might tap on wrongly. */
    fun blank() { gen++; main.post { image = null; video = false; videoSize = null; cursor = null }; sealedAt = 0; sealedFreshAt = 0L }
    /** The PC has Triage's prompt helper; what the prompt is; the PC's id (to find this phone's key for it). */
    var promptHelper by mutableStateOf(false)
    var promptWhat by mutableStateOf<String?>(null)
    var promptPC by mutableStateOf<String?>(null)
    var ended by mutableStateOf(false)
    /** Where the computer's pointer is on the shown screen (0…1), sent while streaming. */
    var cursor by mutableStateOf<Pt?>(null)
    /** What's under the computer's pointer: a page or list that scrolls, and in which app. Null from older computers. */
    var scrollCtx by mutableStateOf<ScrollCtx?>(null); private set
    /** App mode: the computer's open windows (front to back) and each app's icon, by process id. */
    var windows by mutableStateOf<List<AppWin>>(emptyList()); private set
    var appIcons by mutableStateOf<Map<Int, ImageBitmap>>(emptyMap()); private set
    /** The window App mode shows closed on the computer. */
    var appGone by mutableStateOf<Int?>(null)
    /** Fires when the decoder lost its place and needs a fresh full picture from the computer. */
    @Volatile var needKeyframe: () -> Unit = {}
    /** Settings › Smart scrolling (on unless turned off). */
    @Volatile var smart = true

    private var lastChip = "" to 0L
    private val busy = AtomicBoolean(false)
    private val jpegThread = HandlerThread("triage.jpeg").apply { start() }
    private val jpeg = Handler(jpegThread.looper)
    val decoder = VideoDecoder(
        needKeyframe = { needKeyframe() },
        size = { w, h -> main.post { if (videoSize != Sz(w.toDouble(), h.toDouble())) videoSize = Sz(w.toDouble(), h.toDouble()) } },
    )

    /** One decrypted frame from the link (any thread). */
    fun receive(d: ByteArray, sealed: Boolean = false) {
        if (d.isEmpty()) return
        // a Windows prompt this phone answers is up: only the helper's sealed pictures, so you tap what it really saw
        if (!sealed && prompt != null && promptControl) return
        val g = gen
        if (d[0] == 0x56.toByte()) {
            if (!video) main.post { video = true; if (image != null) image = null }
            decoder.feed(d)
            return
        }
        if (!busy.compareAndSet(false, true)) return       // still drawing the last one: skip this one
        jpeg.post {
            try {
                if (d.size <= 5) return@post
                val b: Bitmap = BitmapFactory.decodeByteArray(d, 5, d.size - 5) ?: return@post
                b.prepareToDraw()
                val img = b.asImageBitmap()
                // a picture decoded just as a prompt came up must not land on top of it
                main.post { if (g == gen && (sealed || !(prompt != null && promptControl))) { image = img; video = false; videoSize = null } }
            } finally { busy.set(false) }
        }
    }

    fun flash(s: String, seconds: Double = 1.8) {
        main.post {
            note = s
            main.postDelayed({ if (note == s) note = null }, (seconds * 1000).toLong())
        }
    }

    /** A newer computer says what's under its pointer. Only a change shows the chip, and not more than every few seconds. */
    fun context(c: ScrollCtx) {
        if (c == scrollCtx) return
        scrollCtx = c
        if (!c.scrollable || !smart || c.app.isEmpty()) return
        val now = SystemClock.elapsedRealtime()
        if (c.app == lastChip.first && now - lastChip.second < 30_000) return
        if (now - lastChip.second <= 3_000) return
        lastChip = c.app to now
        flash("Scrolling · ${c.app}", 1.1)
    }

    /** A window list from the computer (the reply to appWindows, or its "windows" push). */
    fun takeWindows(b: kotlinx.serialization.json.JsonObject) {
        val (ws, raw) = AppWin.list(b)
        val icons = appIcons.toMutableMap()
        for ((pid, v) in raw) {
            if (icons[pid] != null) continue
            val bytes = runCatching { Base64.decode(v, Base64.DEFAULT) }.getOrNull() ?: continue
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { icons[pid] = it.asImageBitmap() }
        }
        if (icons.size != appIcons.size) appIcons = icons
        if (ws != windows) windows = ws
    }

    fun reset() {
        image = null; video = false; videoSize = null; ended = false; scrollCtx = null
        prompt = null; promptRead = false; promptControl = false; promptHelper = false; promptWhat = null; promptPC = null
        decoder.reset()
    }

    /** Which codec to ask for: HEVC when this phone decodes it in hardware, H.264 otherwise (every computer falls back to it). */
    val codec: String by lazy { if (VideoDecoder.hardware("video/hevc")) "hevc" else "h264" }
}

/**
 * MediaCodec in asynchronous low-latency mode on its own thread: each frame is queued the moment a buffer is free and
 * rendered the moment it's decoded (no presentation clock). A decoder that fails, or a stream that starts without a
 * keyframe, asks the computer for a fresh one (twice a second at most).
 */
class VideoDecoder(private val needKeyframe: () -> Unit, private val size: (Int, Int) -> Unit) {
    companion object {
        fun hardware(mime: String): Boolean = runCatching {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { i ->
                !i.isEncoder && i.isHardwareAccelerated && i.supportedTypes.any { it.equals(mime, true) }
            }
        }.getOrDefault(false)
    }

    private val thread = HandlerThread("triage.video", android.os.Process.THREAD_PRIORITY_DISPLAY).apply { start() }
    private val h = Handler(thread.looper)
    private var codec: MediaCodec? = null
    private var surface: Surface? = null
    private var sets: List<ByteArray>? = null
    private var hevc = false
    private var waitingForKey = true
    private var lastAsk = 0L
    private var pts = 0L
    private val free = ArrayDeque<Int>()
    private val queue = ArrayDeque<ByteArray>()

    fun feed(d: ByteArray) { h.post { frame(d) } }

    /** The view's Surface came (or went): a decoder can only start with one. */
    fun setSurface(s: Surface?) {
        h.post {
            if (s === surface) return@post
            val old = surface
            release()
            old?.release()      // after the decoder let go of it
            surface = s
            if (s != null) { waitingForKey = true; ask(force = true) }
        }
    }

    fun reset() { h.post { release(); sets = null; waitingForKey = true } }

    private fun ask(force: Boolean = false) {
        val now = SystemClock.elapsedRealtime()
        if (force || now - lastAsk > 500) { lastAsk = now; needKeyframe() }
    }

    private fun frame(d: ByteArray) {      // on h
        val p = VideoPacket.parse(d) ?: return
        if (p.key && p.sets.isNotEmpty()) {
            if (codec == null || p.hevc != hevc || !VideoPacket.same(sets, p.sets)) {
                release()
                sets = p.sets; hevc = p.hevc
                start()
            }
            if (codec != null) waitingForKey = false
        }
        val c = codec
        if (waitingForKey || c == null) {
            // the first picture got lost on the way: ask again instead of staying blank
            ask(); return
        }
        val au = VideoPacket.annexB(p.body) ?: return
        queue.addLast(au)
        pump()
    }

    private fun start() {
        val s = surface ?: return
        val ps = sets ?: return
        val mime = if (hevc) "video/hevc" else "video/avc"
        try {
            val f = MediaFormat.createVideoFormat(mime, 1920, 1080)
            VideoPacket.csd(ps, hevc).forEachIndexed { i, b -> f.setByteBuffer("csd-$i", ByteBuffer.wrap(b)) }
            if (Build.VERSION.SDK_INT >= 30) f.setInteger(MediaFormat.KEY_LOW_LATENCY, 1)
            f.setInteger(MediaFormat.KEY_PRIORITY, 0)
            val c = MediaCodec.createDecoderByType(mime)
            c.setCallback(object : MediaCodec.Callback() {
                override fun onInputBufferAvailable(mc: MediaCodec, index: Int) { if (mc === codec) { free.addLast(index); pump() } }
                override fun onOutputBufferAvailable(mc: MediaCodec, index: Int, info: MediaCodec.BufferInfo) {
                    if (mc !== codec) return
                    runCatching { mc.releaseOutputBuffer(index, true) }
                }
                override fun onError(mc: MediaCodec, e: MediaCodec.CodecException) { if (mc === codec) failed() }
                override fun onOutputFormatChanged(mc: MediaCodec, format: MediaFormat) { if (mc === codec) report(format) }
            }, h)
            c.configure(f, s, null, 0)
            c.start()
            codec = c
            pts = 0
        } catch (e: Exception) {
            codec = null
            failed()
        }
    }

    private fun report(f: MediaFormat) {
        fun int(k: String) = if (f.containsKey(k)) f.getInteger(k) else null
        val l = int("crop-left"); val r = int("crop-right"); val t = int("crop-top"); val b = int("crop-bottom")
        val w = if (l != null && r != null) r - l + 1 else int(MediaFormat.KEY_WIDTH) ?: return
        val hh = if (t != null && b != null) b - t + 1 else int(MediaFormat.KEY_HEIGHT) ?: return
        if (w > 0 && hh > 0) size(w, hh)
    }

    private fun pump() {
        val c = codec ?: return
        try {
            while (free.isNotEmpty() && queue.isNotEmpty()) {
                val i = free.removeFirst()
                val au = queue.removeFirst()
                val buf = c.getInputBuffer(i) ?: continue
                buf.clear()
                if (au.size > buf.capacity()) { c.queueInputBuffer(i, 0, 0, pts, 0); continue }
                buf.put(au)
                c.queueInputBuffer(i, 0, au.size, pts, 0)
                pts += 16_666
            }
        } catch (e: Exception) { failed() }
    }

    private fun failed() {
        release()
        waitingForKey = true
        // a fresh keyframe brings its parameter sets, and with them a fresh decoder
        sets = null
        ask(force = true)
    }

    private fun release() {
        val c = codec
        codec = null
        free.clear(); queue.clear()
        if (c != null) runCatching { c.stop() }.also { runCatching { c.release() } }
    }
}
