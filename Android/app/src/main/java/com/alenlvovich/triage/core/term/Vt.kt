package com.alenlvovich.triage.core.term

/**
 * The terminal's brain: bytes from a shell go in, a grid of letters and colors comes out. No drawing, no network.
 * The same code as Vt.swift on the iPhone, and both are checked against the same recordings (vt-vectors.json), whose
 * right answers came from xterm.js.
 */
class Row(cols: Int) {
    var ch = IntArray(cols) { BLANK }      // a letter; MARKED + n for one with accents (Vt.marks); TAIL for a wide letter's second half
    var fg = IntArray(cols) { -1 }         // -1 the page's own; 0..255 the palette; RGB or 0xRRGGBB
    var bg = IntArray(cols) { -1 }
    var fl = IntArray(cols)
    /** This row runs on into the next: one long line, wrapped. */
    var wraps = false
    /** Its last cell is empty only because a wide letter didn't fit there. */
    var pads = false

    val size get() = ch.size
    fun fit(cols: Int) {
        val n = size
        if (n == cols) return
        ch = ch.copyOf(cols); fg = fg.copyOf(cols); bg = bg.copyOf(cols); fl = fl.copyOf(cols)
        for (i in n until cols) { ch[i] = BLANK; fg[i] = -1; bg[i] = -1; fl[i] = 0 }
    }
    fun copy() = Row(0).also { it.ch = ch.copyOf(); it.fg = fg.copyOf(); it.bg = bg.copyOf(); it.fl = fl.copyOf(); it.wraps = wraps; it.pads = pads }
    /** Where the writing ends. */
    fun end(): Int { var n = size; while (n > 0 && ch[n - 1] == BLANK && bg[n - 1] == -1) n--; return n }

    companion object {
        const val BLANK = 32
        const val TAIL = -1
        const val MARKED = 0x200000
        const val RGB = 0x1000000
        const val BOLD = 1
        const val DIM = 2
        const val ITALIC = 4
        const val LINE = 8
        const val INVERSE = 16
        const val HIDDEN = 32
        const val STRIKE = 64
    }
}

class Vt(cols: Int, rows: Int, private val keep: Int = 3000) {
    var cols = cols.coerceAtLeast(2); private set
    var rows = rows.coerceAtLeast(1); private set
    /** What scrolled off the top, oldest first. */
    val past = ArrayDeque<Row>()
    var screen = Array(this.rows) { Row(this.cols) }; private set
    var x = 0; private set
    var y = 0; private set
    var cursorShown = true; private set
    var title = ""; private set
    /** What the shell asked to be told (where the cursor is, what kind of terminal this is). Send it, then clear it. */
    val replies = StringBuilder()
    var bells = 0; private set
    val marks = ArrayList<String>()

    var appCursor = false; private set        // arrows as ESC O A
    var bracketed = false; private set        // pasted text comes in brackets
    var alt = false; private set              // a full-screen app (vim, less) has the screen
    var mouse = 0; private set                // 0 none, 1000 clicks, 1002 drags, 1003 everything
    var mouseSgr = false; private set
    private var origin = false
    private var wrap = true
    private var insert = false
    private var newline = false

    private var fg = -1
    private var bg = -1
    private var fl = 0
    private var pending = false               // the last column is full: the next letter starts a new row
    private var top = 0
    private var bottom = this.rows - 1
    private var tabs = BooleanArray(this.cols) { it % 8 == 0 }
    private val sets = intArrayOf(0, 0)       // 1: line drawing
    private var shift = 0
    private var last = 0

    private class Saved(val x: Int, val y: Int, val fg: Int, val bg: Int, val fl: Int, val sets: IntArray, val shift: Int, val origin: Boolean, val pending: Boolean)
    private var saved: Saved? = null
    private var savedMain: Saved? = null
    private var main: Array<Row>? = null
    private var mainTop = 0
    private var mainBottom = 0

    // MARK: Bytes in

    private enum class S { GROUND, ESC, ESC_MID, CSI, CSI_SKIP, OSC, STRING }
    private var s = S.GROUND
    private var esc = false                   // inside OSC or a string: the last byte was ESC
    private val nums = IntArray(32)
    private val sub = BooleanArray(32)        // this number followed a colon
    private var n = 0
    private var seen = false
    private var mark = 0
    private var mid = 0
    private val osc = java.io.ByteArrayOutputStream()
    private var need = 0
    private var code = 0
    private var least = 0

    fun feed(b: ByteArray, from: Int = 0, to: Int = b.size) { for (i in from until to) byte(b[i].toInt() and 0xff) }

    private fun byte(c: Int) {
        when (s) {
            S.OSC -> { osc(c); return }
            S.STRING -> { if (c == 0x18 || c == 0x1a) s = S.GROUND else if (esc) { s = S.GROUND; esc = false; if (c != 0x5c) { s = S.ESC; escape(c) } } else if (c == 0x1b) esc = true; return }
            S.GROUND -> {
                if (need > 0) {
                    if (c and 0xc0 == 0x80) {
                        code = code shl 6 or (c and 0x3f)
                        if (--need == 0) put(if (code < least || code > 0x10ffff || code in 0xd800..0xdfff) 0xfffd else code)
                        return
                    }
                    need = 0; put(0xfffd)
                }
                when {
                    c < 0x20 -> control(c)
                    c < 0x7f -> put(c)
                    c == 0x7f -> {}
                    c in 0xc2..0xdf -> { need = 1; code = c and 0x1f; least = 0x80 }
                    c in 0xe0..0xef -> { need = 2; code = c and 0x0f; least = 0x800 }
                    c in 0xf0..0xf4 -> { need = 3; code = c and 0x07; least = 0x10000 }
                    else -> put(0xfffd)
                }
                return
            }
            else -> {}
        }
        if (c == 0x18 || c == 0x1a) { s = S.GROUND; return }
        if (c == 0x1b) { begin(); return }
        if (c < 0x20) { control(c); return }
        if (c == 0x7f) return
        when (s) {
            S.ESC -> escape(c)
            S.ESC_MID -> if (c < 0x30) mid = c else { s = S.GROUND; escaped(c) }
            S.CSI -> csi(c)
            S.CSI_SKIP -> if (c >= 0x40) s = S.GROUND
            else -> {}
        }
    }

    private fun begin() { s = S.ESC; mid = 0; mark = 0; n = 0; seen = false; nums.fill(0); sub.fill(false) }

    private fun control(c: Int) {
        if (c != 27) last = 0
        when (c) {
            7 -> bells++
            8 -> { if (x > 0) x--; pending = false }
            9 -> tab(1)
            10, 11, 12 -> { down(); if (newline) x = 0 }
            13 -> { x = 0; pending = false }
            14 -> shift = 1
            15 -> shift = 0
            27 -> begin()
        }
    }

    private fun escape(c: Int) {
        s = S.GROUND; if (c != '['.code) last = 0
        when (c.toChar()) {
            '[' -> s = S.CSI
            ']' -> { s = S.OSC; osc.reset(); esc = false }
            'P', 'X', '^', '_' -> { s = S.STRING; esc = false }
            '7' -> save()
            '8' -> restore()
            'D' -> down()
            'E' -> { x = 0; down() }
            'M' -> up()
            'H' -> if (x < cols) tabs[x] = true
            'c' -> reset()
            else -> if (c in 0x20..0x2f) { mid = c; s = S.ESC_MID }
        }
    }

    private fun escaped(c: Int) {
        when (mid.toChar()) {
            '(' -> sets[0] = if (c == '0'.code) 1 else 0
            ')' -> sets[1] = if (c == '0'.code) 1 else 0
            '#' -> if (c == '8'.code) { for (r in screen) { for (i in 0 until cols) { r.ch[i] = 'E'.code; r.fg[i] = -1; r.bg[i] = -1; r.fl[i] = 0 }; r.wraps = false }; x = 0; y = 0; pending = false }
        }
    }

    private fun osc(c: Int) {
        if (c == 7 || (esc && c == 0x5c)) { s = S.GROUND; esc = false; told(); return }
        if (c == 0x18 || c == 0x1a) { s = S.GROUND; esc = false; return }
        if (esc) { esc = false; told(); begin(); escape(c); return }
        if (c == 0x1b) { esc = true; return }
        if (osc.size() < 2048) osc.write(c)
    }

    /** Only the name of the window. The clipboard (52) stays out of a program's reach, on purpose. */
    private fun told() {
        val t = osc.toString("UTF-8"); val i = t.indexOf(';')
        if (i > 0 && (t.substring(0, i) == "0" || t.substring(0, i) == "2")) title = t.substring(i + 1).filter { it >= ' ' }.take(200)
    }

    private fun csi(c: Int) {
        when (c) {
            in 0x30..0x39 -> { seen = true; if (n < 32) nums[n] = (nums[n] * 10 + c - 0x30).coerceAtMost(99999) }
            0x3a, 0x3b -> { seen = true; if (n < 31) { n++; nums[n] = 0; sub[n] = c == 0x3a } else s = S.CSI_SKIP }
            in 0x3c..0x3f -> if (!seen && n == 0 && mark == 0) mark = c else s = S.CSI_SKIP
            in 0x20..0x2f -> mid = c
            else -> { s = S.GROUND; if (c in 0x40..0x7e) run(c.toChar()) }
        }
    }

    private fun arg(i: Int, d: Int = 1) = if (i <= n && nums[i] > 0) nums[i] else d

    private fun run(c: Char) {
        if (c != 'b') last = 0               // only a letter just written can be repeated
        if (mark == '?'.code) { when { c == 'h' && mid == 0 -> modes(true); c == 'l' && mid == 0 -> modes(false); c == 'J' && mid == 0 -> erase(nums[0]); c == 'K' && mid == 0 -> eraseLine(nums[0]); c == 'n' && nums[0] == 6 -> replies.append("\u001b[?${y + 1 - (if (origin) top else 0)};${x + 1}R") }; return }
        if (mark == '>'.code) { if (c == 'c' && nums[0] == 0) replies.append("\u001b[>0;276;0c"); return }
        if (mark != 0) return
        if (mid != 0) { if (mid == '!'.code && c == 'p') soft(); return }
        when (c) {
            '@' -> { val r = screen[y]; val k = arg(0).coerceAtMost(cols - x); pending = false; split(r, x); shiftRight(r, x, k); clear(r, x, x + k) }
            'A' -> { y = (y - arg(0)).coerceAtLeast(if (y >= top) top else 0); pending = false }
            'B', 'e' -> { y = (y + arg(0)).coerceAtMost(if (y <= bottom) bottom else rows - 1); pending = false }
            'C', 'a' -> { x = (x + arg(0)).coerceAtMost(cols - 1); pending = false }
            'D' -> { x = (x - arg(0)).coerceAtLeast(0); pending = false }
            'E' -> { y = (y + arg(0)).coerceAtMost(if (y <= bottom) bottom else rows - 1); x = 0; pending = false }
            'F' -> { y = (y - arg(0)).coerceAtLeast(if (y >= top) top else 0); x = 0; pending = false }
            'G', '`' -> { x = (arg(0) - 1).coerceAtMost(cols - 1); pending = false }
            'H', 'f' -> go(arg(0) - 1, arg(1) - 1)
            'I' -> tab(arg(0))
            'J' -> erase(nums[0])
            'K' -> eraseLine(nums[0])
            'L' -> if (y in top..bottom) { scrollDown(y, bottom, arg(0)); x = 0; pending = false }
            'M' -> if (y in top..bottom) { scrollUp(y, bottom, arg(0), false); x = 0; pending = false }
            'P' -> { val r = screen[y]; val k = arg(0).coerceAtMost(cols - x); pending = false; split(r, x); split(r, x + k); shiftLeft(r, x, k); clear(r, cols - k, cols) }
            'S' -> scrollUp(top, bottom, arg(0), false)
            'T' -> if (n == 0) scrollDown(top, bottom, arg(0), true)
            'X' -> { val r = screen[y]; val to = (x + arg(0)).coerceAtMost(cols); pending = false; split(r, x); split(r, to); clear(r, x, to) }
            'Z' -> { pending = false; repeat(arg(0).coerceAtMost(cols)) { if (x > 0) { x--; while (x > 0 && !tabs[x]) x-- } } }
            'b' -> if (last > 0) repeat(arg(0).coerceAtMost(cols * rows)) { put(last, true) }
            'c' -> if (nums[0] == 0) replies.append("\u001b[?1;2c")
            'd' -> go(arg(0) - 1, x)
            'g' -> if (nums[0] == 0) { if (x < cols) tabs[x] = false } else if (nums[0] == 3) tabs.fill(false)
            'h', 'l' -> for (i in 0..n) when (nums[i]) { 4 -> insert = c == 'h'; 20 -> newline = c == 'h' }
            'm' -> colors()
            'n' -> if (nums[0] == 5) replies.append("\u001b[0n") else if (nums[0] == 6) replies.append("\u001b[${y + 1 - (if (origin) top else 0)};${x + 1}R")
            'r' -> { val a = arg(0) - 1; val b = (if (n >= 1 && nums[1] > 0) nums[1] else rows).coerceAtMost(rows) - 1; if (b > a) { top = a; bottom = b; go(0, 0) } }
            's' -> save()
            'u' -> restore()
            else -> {}
        }
    }

    private fun go(row: Int, col: Int) {
        y = if (origin) (row + top).coerceIn(top, bottom) else row.coerceIn(0, rows - 1)
        x = col.coerceIn(0, cols - 1); pending = false
    }

    private fun modes(on: Boolean) {
        for (i in 0..n) when (nums[i]) {
            1 -> appCursor = on
            6 -> { origin = on; go(0, 0) }
            7 -> wrap = on
            25 -> cursorShown = on
            47, 1047 -> swap(on)
            1048 -> if (on) save() else restore()
            1049 -> if (on) { save(); swap(true) } else { swap(false); restore() }
            1000, 1002, 1003 -> mouse = if (on) nums[i] else 0
            1006 -> mouseSgr = on
            2004 -> bracketed = on
        }
    }

    private fun swap(on: Boolean) {
        if (on == alt) return
        alt = on
        if (on) { main = screen; mainTop = top; mainBottom = bottom; top = 0; bottom = rows - 1; savedMain = saved; saved = null; screen = Array(rows) { blank() } }
        else { screen = main ?: screen; main = null; top = mainTop; bottom = mainBottom; saved = savedMain; savedMain = null }
        for (i in screen.indices) screen[i].fit(cols)
    }

    private fun save() { saved = Saved(x, y, fg, bg, fl, sets.copyOf(), shift, origin, pending) }
    private fun restore() {
        val v = saved
        if (v == null) { x = 0; y = 0; fg = -1; bg = -1; fl = 0; sets.fill(0); shift = 0; origin = false; pending = false; return }
        x = v.x.coerceAtMost(cols - 1); y = v.y.coerceAtMost(rows - 1); fg = v.fg; bg = v.bg; fl = v.fl
        v.sets.copyInto(sets); shift = v.shift; origin = v.origin; pending = v.pending && x == cols - 1
    }

    private fun soft() { cursorShown = true; appCursor = false; origin = false; insert = false; wrap = true; top = 0; bottom = rows - 1; fg = -1; bg = -1; fl = 0; sets.fill(0); shift = 0; saved = null }

    private fun reset() {
        if (alt) swap(false)
        soft(); newline = false; bracketed = false; mouse = 0; mouseSgr = false; past.clear(); marks.clear(); title = ""
        screen = Array(rows) { Row(cols) }; tabs = BooleanArray(cols) { it % 8 == 0 }; x = 0; y = 0; pending = false; last = 0
    }

    // MARK: Letters

    private fun put(c0: Int, again: Boolean = false) {
        var c = c0
        if (!again && c in 0x60..0x7e && sets[shift] == 1) c = LINES[c - 0x60].code
        val w = width(c)
        if (w == 0) { if (!again) accent(c); return }
        last = c
        if (pending && wrap) { screen[y].wraps = true; x = 0; pending = false; down(true) }
        if (w == 2 && x == cols - 1) {
            if (!wrap) return
            val r = screen[y]; r.wraps = true; r.pads = true; split(r, x); r.ch[x] = Row.BLANK; r.fg[x] = fg; r.bg[x] = bg; r.fl[x] = fl; x = 0; down(true)
        }
        val r = screen[y]
        if (insert) { split(r, x); shiftRight(r, x, w) }
        else { split(r, x); split(r, x + w) }
        if (x + w >= cols) r.pads = false
        r.ch[x] = c; r.fg[x] = fg; r.bg[x] = bg; r.fl[x] = fl
        if (w == 2) { r.ch[x + 1] = Row.TAIL; r.fg[x + 1] = fg; r.bg[x + 1] = bg; r.fl[x + 1] = fl }
        if (insert && r.ch[cols - 1] != Row.TAIL && width(plain(r.ch[cols - 1])) == 2) r.ch[cols - 1] = Row.BLANK
        x += w
        if (x >= cols) { x = cols - 1; pending = true } else pending = false
    }

    private fun plain(c: Int) = if (c >= Row.MARKED) marks[c - Row.MARKED].codePointAt(0) else if (c < 0) Row.BLANK else c

    private fun accent(c: Int) {
        val r = screen[y]; var i = if (pending) x else x - 1
        if (i < 0) return
        if (r.ch[i] == Row.TAIL && i > 0) i--
        val had = r.ch[i]; if (had == Row.TAIL) return
        val t = text(had)
        if (t.length > 24 || marks.size > 20_000) return
        marks.add(t + String(Character.toChars(c))); r.ch[i] = Row.MARKED + marks.size - 1
    }

    fun text(c: Int): String = when { c == Row.TAIL -> ""; c >= Row.MARKED -> marks.getOrElse(c - Row.MARKED) { " " }; else -> String(Character.toChars(c)) }

    /** Half of a wide letter can't stay behind when its other half goes. [at] is the first cell that changes. */
    private fun split(r: Row, at: Int) { if (at in 1 until cols && r.ch[at] == Row.TAIL) { r.ch[at] = Row.BLANK; r.ch[at - 1] = Row.BLANK } }

    private fun clear(r: Row, from: Int, to: Int) { for (i in from until to) { r.ch[i] = Row.BLANK; r.fg[i] = -1; r.bg[i] = bg; r.fl[i] = 0 } }
    private fun blank() = Row(cols).also { clear(it, 0, cols) }

    private fun shiftRight(r: Row, at: Int, by: Int) { for (a in arrayOf(r.ch, r.fg, r.bg, r.fl)) System.arraycopy(a, at, a, at + by, (cols - at - by).coerceAtLeast(0)) }
    private fun shiftLeft(r: Row, at: Int, by: Int) { for (a in arrayOf(r.ch, r.fg, r.bg, r.fl)) System.arraycopy(a, at + by, a, at, (cols - at - by).coerceAtLeast(0)) }

    private fun tab(k: Int) { if (pending) return; repeat(k.coerceAtMost(cols)) { if (x < cols - 1) { x++; while (x < cols - 1 && !tabs[x]) x++ } } }

    private fun down(soft: Boolean = false) {
        if (!soft) { screen[y].wraps = false; pending = false }
        if (y == bottom) scrollUp(top, bottom, 1, top == 0 && !alt) else if (y < rows - 1) y++
    }
    private fun up() { pending = false; if (y == top) scrollDown(top, bottom, 1) else if (y > 0) y-- }

    private fun scrollUp(a: Int, b: Int, k0: Int, keepIt: Boolean) {
        val k = k0.coerceAtMost(b - a + 1)
        if (keepIt) for (i in 0 until k) { past.addLast(screen[a + i]); if (past.size > keep) past.removeFirst() }
        for (i in a..b) screen[i] = if (i + k <= b) screen[i + k] else blank()
        if (!keepIt && a > 0) screen[a - 1].wraps = false
    }
    private fun scrollDown(a: Int, b: Int, k0: Int, plain: Boolean = false) {
        val k = k0.coerceAtMost(b - a + 1)
        for (i in b downTo a) screen[i] = if (i - k >= a) screen[i - k] else if (plain) Row(cols) else blank()
        screen[b].wraps = false; if (a > 0) screen[a - 1].wraps = false
    }

    private fun erase(how: Int) {
        when (how) {
            0 -> { eraseLine(0); for (i in y + 1 until rows) screen[i] = blank() }
            1 -> { for (i in 0 until y) screen[i] = blank(); eraseLine(1) }
            2 -> { for (i in 0 until rows) screen[i] = blank(); pending = false }
            3 -> past.clear()
        }
    }
    private fun eraseLine(how: Int) {
        val r = screen[y]
        when (how) {
            0 -> { if (pending) return; split(r, x); clear(r, x, cols); r.wraps = false }      // past the last column: nothing's left to erase
            1 -> { split(r, x + 1); clear(r, 0, x + 1) }
            2 -> { clear(r, 0, cols); r.wraps = false }
        }
        pending = false
    }

    // MARK: Colors

    private fun colors() {
        var i = 0
        while (i <= n) {
            val v = nums[i]
            when (v) {
                0 -> { fg = -1; bg = -1; fl = 0 }
                1 -> fl = fl or Row.BOLD
                2 -> fl = fl or Row.DIM
                3 -> fl = fl or Row.ITALIC
                4 -> { val none = i < n && sub[i + 1] && nums[i + 1] == 0; fl = if (none) fl and Row.LINE.inv() else fl or Row.LINE }
                7 -> fl = fl or Row.INVERSE
                8 -> fl = fl or Row.HIDDEN
                9 -> fl = fl or Row.STRIKE
                21 -> fl = fl or Row.LINE
                22 -> fl = fl and (Row.BOLD or Row.DIM).inv()
                23 -> fl = fl and Row.ITALIC.inv()
                24 -> fl = fl and Row.LINE.inv()
                27 -> fl = fl and Row.INVERSE.inv()
                28 -> fl = fl and Row.HIDDEN.inv()
                29 -> fl = fl and Row.STRIKE.inv()
                in 30..37 -> fg = v - 30
                39 -> fg = -1
                in 40..47 -> bg = v - 40
                49 -> bg = -1
                in 90..97 -> fg = v - 90 + 8
                in 100..107 -> bg = v - 100 + 8
                38, 48 -> {
                    val colon = i < n && sub[i + 1]
                    val end = if (colon) { var e = i + 1; while (e < n && sub[e + 1]) e++; e } else n
                    var used = 0; var c = Int.MIN_VALUE
                    if (i + 2 <= end && nums[i + 1] == 5) { c = nums[i + 2].coerceIn(0, 255); used = 2 }
                    else if (i + 1 <= end && nums[i + 1] == 2) {
                        val at = if (colon && end - i >= 5) i + 3 else i + 2       // 38:2::r:g:b has an empty place for a color space
                        if (at + 2 <= end) c = Row.RGB or (nums[at].coerceAtMost(255) shl 16) or (nums[at + 1].coerceAtMost(255) shl 8) or nums[at + 2].coerceAtMost(255)
                        used = at + 2 - i
                    }
                    if (c != Int.MIN_VALUE) { if (v == 38) fg = c else bg = c }
                    i = if (colon) end else if (used > 0) (i + used).coerceAtMost(n) else n
                }
            }
            i++
            while (i <= n && sub[i]) i++
        }
    }

    // MARK: A new size

    /** Long lines wrap again to the new width, so turning the phone never cuts one. A full-screen app redraws itself. */
    fun resize(c: Int, r: Int) {
        val nc = c.coerceAtLeast(2); val nr = r.coerceAtLeast(1)
        if (nc == cols && nr == rows) return
        if (alt) {
            val m = main; val sv = savedMain
            screen = Array(nr) { i -> if (i < rows) screen[i].also { it.fit(nc) } else Row(nc) }
            if (m != null) { val (s2, _, sy) = flow(m, sv?.x ?: 0, sv?.y ?: 0, nc, nr); main = s2; savedMain = sv?.let { Saved(it.x.coerceAtMost(nc - 1), sy, it.fg, it.bg, it.fl, it.sets, it.shift, it.origin, false) } }
            x = x.coerceAtMost(nc - 1); y = y.coerceAtMost(nr - 1)
        } else {
            val (s2, nx, ny) = flow(screen, x + (if (pending) 1 else 0), y, nc, nr)
            screen = s2; x = nx.coerceAtMost(nc - 1); y = ny
        }
        pending = false; cols = nc; rows = nr; top = 0; bottom = nr - 1; mainTop = 0; mainBottom = nr - 1
        tabs = BooleanArray(nc) { it % 8 == 0 }
    }

    private fun flow(from: Array<Row>, cx: Int, cy: Int, nc: Int, nr: Int): Triple<Array<Row>, Int, Int> {
        val old = ArrayList<Row>(past); val at = old.size + cy; old.addAll(from)
        var lastRow = old.size - 1; while (lastRow > at && old[lastRow].end() == 0) lastRow--       // empty rows under the cursor
        val out = ArrayList<Row>(); var px = 0; var py = 0; var i = 0
        while (i <= lastRow) {
            var j = i; while (j < lastRow && old[j].wraps) j++
            // one whole line, i through j
            var r = Row(nc); var k = 0; out.add(r)
            for (q in i..j) {
                val o = old[q]; val e = if (q < j) o.size - (if (o.pads) 1 else 0) else o.end()
                val stop = if (q == at) maxOf(e, minOf(cx, o.size)) else e
                var m = 0
                while (m < stop) {
                    val wide = m + 1 < o.size && o.ch[m + 1] == Row.TAIL
                    val w = if (wide) 2 else 1
                    if (k + w > nc) { r.wraps = true; r.pads = k < nc; r = Row(nc); out.add(r); k = 0 }
                    if (q == at && (m == cx || (wide && m + 1 == cx))) { px = k; py = out.size - 1 }
                    for (u in 0 until w) { r.ch[k + u] = o.ch[m + u]; r.fg[k + u] = o.fg[m + u]; r.bg[k + u] = o.bg[m + u]; r.fl[k + u] = o.fl[m + u] }
                    k += w; m += w
                }
                if (q == at && cx >= stop) { if (k >= nc) { r.wraps = true; r = Row(nc); out.add(r); k = 0 }; px = k; py = out.size - 1 }
            }
            i = j + 1
        }
        if (out.isEmpty()) out.add(Row(nc))
        val first = maxOf(0, out.size - nr).coerceAtMost(py)          // the cursor stays on the screen
        past.clear(); for (q in 0 until first) past.addLast(out[q]); while (past.size > keep) past.removeFirst()
        return Triple(Array(nr) { q -> out.getOrNull(first + q) ?: Row(nc) }, px, (py - first).coerceAtMost(nr - 1))
    }

    // MARK: Reading it

    /** Everything, as plain text: for Copy. Wrapped rows come back as the one line they were. */
    fun allText(): String {
        val b = StringBuilder(); val all = past + screen
        for ((i, r) in all.withIndex()) {
            val e = if (r.wraps) r.size - (if (r.pads) 1 else 0) else r.end()
            for (q in 0 until e) b.append(text(r.ch[q]))
            if (!r.wraps && i < all.size - 1) b.append('\n')
        }
        return b.toString().trimEnd()
    }

    companion object {
        private const val LINES = "◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·"
        private val WIDE = intArrayOf(0x1100, 0x115f, 0x231a, 0x231b, 0x2329, 0x232a, 0x23e9, 0x23ec, 0x23f0, 0x23f0, 0x23f3, 0x23f3, 0x25fd, 0x25fe, 0x2614, 0x2615, 0x2648, 0x2653, 0x267f, 0x267f, 0x2693, 0x2693,
            0x26a1, 0x26a1, 0x26aa, 0x26ab, 0x26bd, 0x26be, 0x26c4, 0x26c5, 0x26ce, 0x26ce, 0x26d4, 0x26d4, 0x26ea, 0x26ea, 0x26f2, 0x26f3, 0x26f5, 0x26f5, 0x26fa, 0x26fa, 0x26fd, 0x26fd, 0x2705, 0x2705,
            0x270a, 0x270b, 0x2728, 0x2728, 0x274c, 0x274c, 0x274e, 0x274e, 0x2753, 0x2755, 0x2757, 0x2757, 0x2795, 0x2797, 0x27b0, 0x27b0, 0x27bf, 0x27bf, 0x2b1b, 0x2b1c, 0x2b50, 0x2b50, 0x2b55, 0x2b55,
            0x2e80, 0x303e, 0x3041, 0x33ff, 0x3400, 0x4dbf, 0x4e00, 0x9fff, 0xa000, 0xa4cf, 0xa960, 0xa97f, 0xac00, 0xd7a3, 0xf900, 0xfaff, 0xfe10, 0xfe19, 0xfe30, 0xfe6f, 0xff00, 0xff60, 0xffe0, 0xffe6,
            0x16fe0, 0x18aff, 0x1b000, 0x1b2ff, 0x1f004, 0x1f004, 0x1f0cf, 0x1f0cf, 0x1f18e, 0x1f18e, 0x1f191, 0x1f19a, 0x1f200, 0x1f320, 0x1f32d, 0x1f335, 0x1f337, 0x1f37c, 0x1f37e, 0x1f393, 0x1f3a0, 0x1f3ca,
            0x1f3cf, 0x1f3d3, 0x1f3e0, 0x1f3f0, 0x1f3f4, 0x1f3f4, 0x1f3f8, 0x1f43e, 0x1f440, 0x1f440, 0x1f442, 0x1f4fc, 0x1f4ff, 0x1f53d, 0x1f54b, 0x1f54e, 0x1f550, 0x1f567, 0x1f57a, 0x1f57a, 0x1f595, 0x1f596,
            0x1f5a4, 0x1f5a4, 0x1f5fb, 0x1f64f, 0x1f680, 0x1f6c5, 0x1f6cc, 0x1f6cc, 0x1f6d0, 0x1f6d2, 0x1f6d5, 0x1f6d7, 0x1f6dc, 0x1f6df, 0x1f6eb, 0x1f6ec, 0x1f6f4, 0x1f6fc, 0x1f7e0, 0x1f7eb, 0x1f7f0, 0x1f7f0,
            0x1f90c, 0x1f93a, 0x1f93c, 0x1f945, 0x1f947, 0x1f9ff, 0x1fa70, 0x1faff, 0x20000, 0x3fffd)
        private val NONE = intArrayOf(0x300, 0x36f, 0x483, 0x489, 0x591, 0x5bd, 0x5bf, 0x5bf, 0x5c1, 0x5c2, 0x5c4, 0x5c5, 0x5c7, 0x5c7, 0x610, 0x61a, 0x64b, 0x65f, 0x670, 0x670, 0x6d6, 0x6dc, 0x6df, 0x6e4, 0x6e7, 0x6e8, 0x6ea, 0x6ed,
            0x93c, 0x93c, 0x941, 0x948, 0x94d, 0x94d, 0xe31, 0xe31, 0xe34, 0xe3a, 0xe47, 0xe4e, 0x1ab0, 0x1aff, 0x1dc0, 0x1dff, 0x200b, 0x200f, 0x202a, 0x202e, 0x2060, 0x2064, 0x20d0, 0x20f0, 0x302a, 0x302d,
            0x3099, 0x309a, 0xfe00, 0xfe0f, 0xfe20, 0xfe2f, 0xfeff, 0xfeff, 0x1f3fb, 0x1f3ff, 0xe0100, 0xe01ef)
        private fun within(t: IntArray, c: Int): Boolean {
            var a = 0; var b = t.size / 2 - 1
            while (a <= b) { val m = (a + b) / 2; if (c < t[m * 2]) b = m - 1 else if (c > t[m * 2 + 1]) a = m + 1 else return true }
            return false
        }
        /** How many cells a letter takes: none for an accent, two for most emoji and East Asian writing. */
        fun width(c: Int): Int = when { c < 0x300 -> 1; within(NONE, c) -> 0; c >= 0x1100 && within(WIDE, c) -> 2; else -> 1 }
    }
}
