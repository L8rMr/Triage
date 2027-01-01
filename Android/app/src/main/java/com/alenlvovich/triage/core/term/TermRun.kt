package com.alenlvovich.triage.core.term

import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.args
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.longOrNull

@Serializable data class Term(val id: String, val name: String = "", val kind: String = "shell", val began: Double = 0.0, val code: Int? = null)

/**
 * One terminal on this phone: what it said so far, and what's typed into it (TermRun in TerminalScreen.swift). Everything
 * here is on the main thread. [fresh]: just opened from here. Picking one up again replays what it said, and the questions
 * in there were answered long ago.
 */
class TermRun(val t: Term, private val link: MacLink, private val fresh: Boolean, cols: Int, rows: Int) {
    val vt = Vt(cols, rows)
    var beat by mutableIntStateOf(0); private set
    var code by mutableStateOf<Int?>(null); private set
    var trouble by mutableStateOf<String?>(null); private set
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var loop: Job? = null
    private var at = 0L
    private var quiet = if (fresh) 0L else -1L
    private val typed = java.io.ByteArrayOutputStream()
    private var sending = false
    private var size: Pair<Int, Int>? = if (fresh) cols to rows else null
    private var sizing: Job? = null

    fun begin() { if (loop == null) loop = scope.launch { while (isActive && read()) Unit } }
    fun stop() { loop?.cancel(); loop = null }

    private suspend fun read(): Boolean {
        try {
            val d = link.call("toolTerm", args("do" to "read", "id" to t.id, "from" to at, "wait" to 10.0), 30_000)
            fun n(k: String, e: Long) = (d[k] as? JsonPrimitive)?.longOrNull ?: e
            trouble = null
            val from = n("from", at); val to = n("to", at); val end = n("end", to)
            if (quiet < 0) quiet = end
            if (from > at && at > 0) vt.feed(byteArrayOf(27, 'c'.code.toByte()))      // some of it is gone: start clean
            val b = (d["data"] as? JsonPrimitive)?.content?.let { runCatching { Base64.decode(it, Base64.DEFAULT) }.getOrNull() }
            if (b != null && b.isNotEmpty()) {
                vt.feed(b)
                if (vt.replies.isNotEmpty()) { if (from >= quiet) send(vt.replies.toString().toByteArray()); vt.replies.clear() }
                beat++
            }
            at = to
            if (link.isDemo) delay(150)
            (d["code"] as? JsonPrimitive)?.intOrNull?.let { code = it; return false }
            return true
        } catch (e: CancellationException) {
            if (scope.isActive && loop?.isActive == true) { trouble = "Reconnecting…"; delay(1000); return true }      // that was only the clock running out
            throw e
        } catch (e: Exception) {
            val m = e.message ?: ""
            if (m == LOCKED || m == "That terminal has closed") { trouble = m; return false }
            trouble = "Reconnecting…"; delay(1000); return true
        }
    }

    /** One message at a time, so letters can't overtake each other; what's typed meanwhile goes together in the next. */
    fun send(b: ByteArray) { if (code == null) { typed.write(b); push() } }
    fun say(s: String) = send(s.toByteArray())
    private fun push() {
        if (sending || typed.size() == 0) return
        sending = true; val b = typed.toByteArray(); typed.reset()
        scope.launch {
            runCatching { link.call("toolTerm", args("do" to "write", "id" to t.id, "data" to Base64.encodeToString(b, Base64.NO_WRAP))) }.onFailure { trouble = "That didn't get through. Try again." }
            sending = false; push()
        }
    }
    fun fit(cols: Int, rows: Int) {
        if (vt.cols != cols || vt.rows != rows) { vt.resize(cols, rows); beat++ }
        if (size == cols to rows) return
        size = cols to rows; sizing?.cancel()
        sizing = scope.launch { delay(120); runCatching { link.call("toolTerm", args("do" to "size", "id" to t.id, "cols" to cols, "rows" to rows)) } }
    }
    fun paste(s: String) {
        val c = clean(s); say(if (vt.bracketed) "\u001b[200~$c\u001b[201~" else c)
    }
    fun close() { stop(); scope.launch { runCatching { link.call("toolTerm", args("do" to "close", "id" to t.id)) } } }
    fun arrow(k: Char) = (if (vt.appCursor) "\u001bO" else "\u001b[") + k

    companion object {
        const val LOCKED = "Terminal is locked"
        /** Pasted text can't leave its brackets, and its line ends are the Enter key's. */
        fun clean(s: String) = s.replace("\r\n", "\r").replace('\n', '\r').replace("\u001b", "")
        /** Control and a letter: ⌃C is 3, ⌃[ is Escape. */
        fun control(c: Char): String? = when (val v = c.uppercaseChar().code) { in 64..95 -> (v - 64).toChar().toString(); 32 -> "\u0000"; 63 -> "\u007f"; else -> null }
    }
}
