package com.alenlvovich.triage.feature.remote

/**
 * One key of the computer keyboard (MacKeyboard.swift): [key] is the name the computer understands; modifiers carry
 * no key name, they arm or lock instead. [symbol] names the iPhone's SF Symbol; the Compose side maps it to an icon.
 */
data class K(
    val label: String,
    val shifted: String? = null,
    val key: String,
    val width: Double = 1.0,
    val mod: String? = null,
    val small: Boolean = false,
    val symbol: String? = null,
)

/** A MacBook keyboard (or a PC laptop's), key for key, with every key at a fixed id ("3.5", "b.2", "a.up"). */
object KeyLayout {
    /** The MacBook top row: what each F-key does by default (hold fn for plain F1–F12). */
    val fSymbols = listOf("sun.min", "sun.max", "rectangle.3.group", "magnifyingglass", "mic", "moon",
        "backward.fill", "playpause.fill", "forward.fill", "speaker.slash", "speaker.wave.1", "speaker.wave.3")

    val repeating = setOf("delete", "left", "right", "up", "down", "space")

    private val num = listOf("`" to "~", "1" to "!", "2" to "@", "3" to "#", "4" to "$", "5" to "%", "6" to "^", "7" to "&",
        "8" to "*", "9" to "(", "0" to ")", "-" to "_", "=" to "+")

    private fun letters(s: String) = s.map { K(it.toString(), key = it.toString()) }

    fun rows(pc: Boolean, showFRow: Boolean = true, compact: Boolean = false): List<List<K>> =
        if (compact) compactRows(pc, showFRow) else if (pc) pcRows(showFRow) else macRows(showFRow)

    /** Toggles the F-row on a narrow phone; never sent to the computer. */
    const val FROW = "__frow"

    /**
     * A tall phone held upright: ten keys across like the phone's own keyboard, so every key is big enough to hit.
     * The punctuation a laptop keeps at the row ends moves to one small row on top, with Esc and Tab, and the
     * F-keys come and go with the F1–12 key.
     */
    private fun compactRows(pc: Boolean, showFRow: Boolean): List<List<K>> {
        val r = mutableListOf<List<K>>()
        if (showFRow) r += (1..12).map { K("F$it", key = "f$it", small = true, symbol = if (pc) null else fSymbols[it - 1]) }
        r += listOf(K(if (pc) "Esc" else "esc", key = "escape", width = 1.3, small = true), K(if (pc) "Tab" else "tab", key = "tab", width = 1.3, small = true)) +
            listOf("`" to "~", "-" to "_", "=" to "+", "[" to "{", "]" to "}", "\\" to "|", ";" to ":", "/" to "?").map { K(it.first, it.second, it.first, small = true) } +
            listOf(K("F1–12", key = FROW, width = 1.4, small = true))
        r += listOf("1" to "!", "2" to "@", "3" to "#", "4" to "$", "5" to "%", "6" to "^", "7" to "&", "8" to "*", "9" to "(", "0" to ")")
            .map { K(it.first, it.second, it.first) }
        r += letters("qwertyuiop")
        r += letters("asdfghjkl") + K("'", "\"", "'")
        r += listOf(K(if (pc) "Shift" else "shift", key = "", width = 1.5, mod = "shift", small = true)) + letters("zxcvbnm") +
            listOf(K(",", "<", ","), K(".", ">", "."), K(if (pc) "⌫" else "delete", key = "delete", width = 1.5, small = true))
        return r
    }

    /** The bottom row on a narrow phone: modifiers, space, return; the arrows sit after them. */
    fun compactBottom(pc: Boolean): List<K> = if (pc) listOf(
        K("Ctrl", key = "", width = 1.2, mod = "ctrl", small = true, symbol = "control"),
        K("Win", key = "", width = 1.0, mod = "win", small = true, symbol = "square.grid.2x2"),
        K("Alt", key = "", width = 1.0, mod = "opt", small = true, symbol = "option"),
        K("", key = "space", width = 3.6),
        K("Enter", key = "return", width = 1.6, small = true),
    ) else listOf(
        K("control", key = "", width = 1.0, mod = "ctrl", small = true, symbol = "control"),
        K("option", key = "", width = 1.0, mod = "opt", small = true, symbol = "option"),
        K("command", key = "", width = 1.2, mod = "cmd", small = true, symbol = "command"),
        K("", key = "space", width = 3.6),
        K("return", key = "return", width = 1.6, small = true),
    )

    /** A PC laptop keyboard: Esc, plain F-keys, Delete · Backspace, Tab, Caps Lock, Enter, Shift. */
    private fun pcRows(showFRow: Boolean): List<List<K>> {
        val r = mutableListOf<List<K>>()
        if (showFRow) {
            r += listOf(K("Esc", key = "escape", width = 1.2, small = true)) +
                (1..12).map { K("F$it", key = "f$it", small = true) } +
                listOf(K("Del", key = "forwarddelete", width = 1.2, small = true))
        }
        r += num.map { K(it.first, it.second, it.first) } + K("Backspace", key = "delete", width = 1.9, small = true)
        r += listOf(K("Tab", key = "tab", width = 1.5, small = true)) + letters("qwertyuiop") +
            listOf(K("[", "{", "["), K("]", "}", "]"), K("\\", "|", "\\"))
        r += listOf(K("Caps Lock", key = "caps", width = 1.8, small = true)) + letters("asdfghjkl") +
            listOf(K(";", ":", ";"), K("'", "\"", "'"), K("Enter", key = "return", width = 1.8, small = true))
        r += listOf(K("Shift", key = "", width = 2.3, mod = "shift", small = true)) + letters("zxcvbnm") +
            listOf(K(",", "<", ","), K(".", ">", "."), K("/", "?", "/"), K("Shift", key = "", width = 2.3, mod = "shift", small = true))
        return r
    }

    private fun macRows(showFRow: Boolean): List<List<K>> {
        val r = mutableListOf<List<K>>()
        if (showFRow) {
            r += listOf(K("esc", key = "escape", width = 1.4, small = true)) +
                (1..12).map { K("F$it", key = "f$it", small = true, symbol = fSymbols[it - 1]) }
        }
        r += num.map { K(it.first, it.second, it.first) } + K("delete", key = "delete", width = 1.5, small = true)
        r += listOf(K("tab", key = "tab", width = 1.5, small = true)) + letters("qwertyuiop") +
            listOf(K("[", "{", "["), K("]", "}", "]"), K("\\", "|", "\\"))
        r += listOf(K("caps lock", key = "caps", width = 1.8, small = true)) + letters("asdfghjkl") +
            listOf(K(";", ":", ";"), K("'", "\"", "'"), K("return", key = "return", width = 1.8, small = true))
        r += listOf(K("shift", key = "", width = 2.3, mod = "shift", small = true)) + letters("zxcvbnm") +
            listOf(K(",", "<", ","), K(".", ">", "."), K("/", "?", "/"), K("shift", key = "", width = 2.3, mod = "shift", small = true))
        return r
    }

    /** fn ⌃ ⌥ ⌘ [space] ⌘ ⌥ (or Ctrl Win Alt [space] Alt Ctrl); the arrows sit after them. */
    fun bottom(pc: Boolean): List<K> = if (pc) listOf(
        K("Ctrl", key = "", width = 1.25, mod = "ctrl", small = true, symbol = "control"),
        K("Win", key = "", width = 1.0, mod = "win", small = true, symbol = "square.grid.2x2"),
        K("Alt", key = "", width = 1.25, mod = "opt", small = true, symbol = "option"),
        K("", key = "space", width = 5.5),
        K("Alt", key = "", width = 1.25, mod = "opt", small = true, symbol = "option"),
        K("Ctrl", key = "", width = 1.25, mod = "ctrl", small = true, symbol = "control"),
    ) else listOf(
        K("fn", key = "", width = 1.0, mod = "fn", small = true, symbol = "globe"),
        K("control", key = "", width = 1.0, mod = "ctrl", small = true, symbol = "control"),
        K("option", key = "", width = 1.0, mod = "opt", small = true, symbol = "option"),
        K("command", key = "", width = 1.25, mod = "cmd", small = true, symbol = "command"),
        K("", key = "space", width = 5.0),
        K("command", key = "", width = 1.25, mod = "cmd", small = true, symbol = "command"),
        K("option", key = "", width = 1.0, mod = "opt", small = true, symbol = "option"),
    )

    val arrows = mapOf(
        "up" to K("▲", key = "up", small = true), "left" to K("◀", key = "left", small = true),
        "down" to K("▼", key = "down", small = true), "right" to K("▶", key = "right", small = true),
    )

    /** "3.5" is row 3, key 5; "b.2" the bottom row; "a.up" an arrow. */
    fun key(id: String, pc: Boolean, showFRow: Boolean = true, compact: Boolean = false): K? {
        val p = id.split(".")
        if (p.size != 2) return null
        if (p[0] == "b") return p[1].toIntOrNull()?.let { (if (compact) compactBottom(pc) else bottom(pc)).getOrNull(it) }
        if (p[0] == "a") return arrows[p[1]]
        val r = p[0].toIntOrNull() ?: return null
        val c = p[1].toIntOrNull() ?: return null
        return rows(pc, showFRow, compact).getOrNull(r)?.getOrNull(c)
    }

    /** The letter that pops up in the balloon, or null for keys without one. */
    fun popText(k: K, shifted: Boolean): String? {
        if (k.symbol != null || k.small || k.mod != null || k.key in repeating) return null
        k.shifted?.let { return if (shifted) it else k.label }
        return if (k.label.length == 1 && shifted) k.label.uppercase() else k.label
    }

    /** Modifier taps: once arms it for the next key, twice locks it, a third time lets go. */
    fun tapMod(mod: String, mods: Set<String>, locked: Set<String>): Pair<Set<String>, Set<String>> = when (mod) {
        in locked -> (mods - mod) to (locked - mod)
        in mods -> (mods - mod) to (locked + mod)
        else -> (mods + mod) to locked
    }

    /** What a press reads as in the echo strip: ⌘⇧A, ⌫, Ctrl+C on a PC. */
    fun echoTag(key: String, m: List<String>, pc: Boolean): String {
        val marks = (if (pc) listOf("ctrl" to "Ctrl+", "opt" to "Alt+", "win" to "⊞+", "shift" to "⇧", "cmd" to "Ctrl+")
                     else listOf("ctrl" to "⌃", "opt" to "⌥", "shift" to "⇧", "cmd" to "⌘"))
            .filter { it.first in m }.joinToString("") { it.second }
        val names = mapOf("delete" to "⌫", "return" to "↩", "tab" to "⇥", "space" to "␣", "escape" to "esc",
            "left" to "←", "right" to "→", "up" to "↑", "down" to "↓")
        var face = names[key] ?: key
        if (face.length == 1 && "shift" in m) face = face.uppercase()
        return marks + face
    }

    /** A held key reads "⌫×14", not fourteen ⌫s; at most 14 tags. */
    fun echoPush(echo: List<String>, tag: String): List<String> {
        val last = echo.lastOrNull()
        if (last != null && (last == tag || last.startsWith("$tag×"))) {
            val n = (if (last == tag) 1 else last.substringAfterLast("×").toIntOrNull() ?: 1) + 1
            return echo.dropLast(1) + "$tag×$n"
        }
        return (echo + tag).takeLast(14)
    }
}
