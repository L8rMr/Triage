package com.alenlvovich.triage.core.link

import com.alenlvovich.triage.core.store.Prefs
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer

/**
 * Settings › Connection Log: every connection attempt, each way in it tried and why one failed, connects and
 * drops, kept across launches (the newest 300). The connect screen only shows the last few lines of one attempt.
 */
class ConnLog private constructor(private val prefs: Prefs) {
    @Serializable data class Entry(val t: Long, val computer: String, val text: String) {
        val trouble: Boolean get() = isTrouble(text)
    }

    private val _all = MutableStateFlow(load())
    val all: StateFlow<List<Entry>> = _all

    private fun load(): List<Entry> = prefs.string(KEY)
        ?.let { runCatching { WireJson.decodeFromString(ListSerializer(Entry.serializer()), it) }.getOrNull() } ?: emptyList()

    @Synchronized fun add(computer: String?, text: String) {
        val l = (listOf(Entry(System.currentTimeMillis(), computer ?: "", text)) + _all.value).take(MAX)
        _all.value = l
        prefs.put(KEY, WireJson.encodeToString(ListSerializer(Entry.serializer()), l))
    }

    @Synchronized fun clear() { _all.value = emptyList(); prefs.put(KEY, null) }

    /** As plain text, newest first, for Copy. */
    fun text(l: List<Entry> = _all.value): String {
        val f = java.text.SimpleDateFormat("MMM d, h:mm:ss a", java.util.Locale.getDefault())
        return l.joinToString("\n") { "${f.format(java.util.Date(it.t))}  ${it.computer.ifEmpty { "-" }}  ${it.text}" }
    }

    companion object {
        const val KEY = "link.log"
        const val MAX = 300
        @Volatile private var shared: ConnLog? = null
        fun of(prefs: Prefs): ConnLog = shared ?: synchronized(this) { shared ?: ConnLog(prefs).also { shared = it } }

        private val troubleWords = listOf("didn't", "couldn't", "failed", "no answer", "gave up", "can't", "refused", "lost", "unavailable", "blocked")
        fun isTrouble(s: String) = troubleWords.any { s.contains(it, ignoreCase = true) }
    }
}
