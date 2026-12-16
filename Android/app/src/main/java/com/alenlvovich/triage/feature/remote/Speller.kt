package com.alenlvovich.triage.feature.remote

/** The phone's own dictionary, as the speller needs it. Answers may come late (Android checks asynchronously). */
interface SpellDict {
    /** True when the dictionary is sure it's misspelled, false when it's fine or not checked yet. */
    fun misspelled(word: String): Boolean
    fun guesses(word: String): List<String>
    fun completions(word: String): List<String>
    /** Ask about a word so the answer is ready when the word ends. */
    fun prefetch(word: String) {}
}

/**
 * Autocorrect for the computer keyboard (Speller in MacKeyboard.swift): follows the word you're typing, fixes a
 * misspelling when it ends (space, return, punctuation), offers fixes and completions in a strip, and lets backspace
 * undo a fix. Any key that moves the cursor (arrows, Tab, a shortcut) forgets the word, so it never rewrites text it
 * can't see. A pause of 6 s does too: you may have clicked elsewhere.
 */
class Speller(private val dict: SpellDict, private val now: () -> Long = { System.currentTimeMillis() }) {
    data class Fix(val typed: String, val fixed: String)

    val enders = setOf("space", "return", ".", ",", "?", "!", ";", ":")
    var suggestions: List<String> = emptyList(); private set
    var lastFix: Fix? = null; private set
    var word = ""; private set
    private var at = Long.MIN_VALUE / 2
    private val ignored = mutableSetOf<String>()
    /** Called whenever the suggestions change. */
    var changed: () -> Unit = {}

    fun reset() { word = ""; lastFix = null; set(emptyList()) }

    private fun set(s: List<String>) { if (s != suggestions) { suggestions = s; changed() } }

    /** What a key did to the word in progress. */
    fun track(key: String, shifted: Boolean, plain: Boolean) {
        if (now() - at > 6_000) word = ""
        at = now()
        if (key !in enders) lastFix = null
        if (!plain) { reset(); return }
        val c = key.singleOrNull()
        when {
            c != null && (c.isLetter() || c == '\'') -> word += if (shifted) key.uppercase() else key
            key == "delete" -> if (word.isNotEmpty()) word = word.dropLast(1)
            key in enders -> word = ""
            else -> { reset(); return }          // digits, arrows, tab, symbols: start over
        }
        refresh()
    }

    /** The answers for the current word arrived late: show them. */
    fun refresh() {
        if (word.isEmpty()) { set(emptyList()); return }
        dict.prefetch(word)
        if (word.length < 2) { set(listOf(word)); return }
        val out = mutableListOf(word)
        if (dict.misspelled(word)) out += dict.guesses(word).take(2)
        if (out.size < 3) out += dict.completions(word).filter { it.lowercase() != word.lowercase() }.take(3 - out.size)
        set(out.map { matchCase(it) })
    }

    private fun matchCase(w: String): String {
        val f = word.firstOrNull() ?: return w
        if (!f.isUpperCase() || w == word) return w
        return w.take(1).uppercase() + w.drop(1)
    }

    /** The word ended: if the dictionary is sure it's a typo (a close guess exists), swap it in. */
    fun correct(press: (String) -> Unit, type: (String) -> Unit, flash: (String) -> Unit) {
        try {
            if (word.length < 2 || word.lowercase() in ignored) return
            // ALL CAPS and words with capitals inside (iPhone, NetWatch) are left alone
            if (word.drop(1).any { it.isUpperCase() }) return
            if (!dict.misspelled(word)) return
            val g = dict.guesses(word).firstOrNull() ?: return
            if (distance(g.lowercase(), word.lowercase()) > 2) return
            val fixed = matchCase(g)
            repeat(word.length) { press("delete") }
            type(fixed)
            lastFix = Fix(word, fixed)
            flash(fixed)
            word = ""
        } finally { set(emptyList()) }
    }

    /** Backspace straight after a fix: remove the fix and the key after it, put back what you typed, and learn it. */
    fun undo(f: Fix, press: (String) -> Unit, type: (String) -> Unit) {
        repeat(f.fixed.length + 1) { press("delete") }
        type(f.typed)
        ignored += f.typed.lowercase()
        lastFix = null
        word = f.typed
        set(emptyList())
    }

    /** A tap on the strip: replace the word with that one and add a space. */
    fun use(w: String, press: (String) -> Unit, type: (String) -> Unit) {
        repeat(word.length) { press("delete") }
        type("$w ")
        if (w == word) ignored += w.lowercase()
        word = ""; lastFix = null; set(emptyList())
        at = now()
    }

    companion object {
        /** The guesses that carry on from what's typed: longer words that start with it, case ignored, no repeats. */
        fun completionsFrom(word: String, guesses: List<String>): List<String> {
            if (word.isEmpty()) return emptyList()
            return guesses.filter { it.length > word.length && it.startsWith(word, ignoreCase = true) && ' ' !in it }
                .distinctBy { it.lowercase() }
        }

        fun distance(a: String, b: String): Int {
            if (a.isEmpty()) return b.length
            if (b.isEmpty()) return a.length
            var prev = IntArray(b.length + 1) { it }
            for (i in 1..a.length) {
                val cur = IntArray(b.length + 1); cur[0] = i
                for (j in 1..b.length) cur[j] = minOf(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + if (a[i - 1] == b[j - 1]) 0 else 1)
                prev = cur
            }
            return prev[b.length]
        }
    }
}
