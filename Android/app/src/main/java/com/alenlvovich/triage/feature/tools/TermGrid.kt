package com.alenlvovich.triage.feature.tools

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.InputType
import android.view.GestureDetector
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.term.Row
import com.alenlvovich.triage.core.term.TermRun
import kotlin.math.abs
import kotlin.math.roundToInt

/** Letters, colors, and how many fit (TermLook in TerminalScreen.swift). */
object TermLook {
    private const val KEY = "terminal.size"
    var points: Float
        get() = Core.prefs.string(KEY)?.toFloatOrNull() ?: 12.5f
        set(v) = Core.prefs.put(KEY, v.coerceIn(7f, 24f).toString())

    class Colors(val page: Int, val ink: Int, val cursor: Int, val sixteen: IntArray, val ownInk: Boolean = false)
    /** The screen of its time: a glass tube in green, a console window, black on white, or a plain dark one. */
    fun colors(theme: String): Colors {
        val modern = intArrayOf(0x1D2226, 0xF07178, 0x8FD18A, 0xE6C27A, 0x7DB4F5, 0xD39CF0, 0x73CFD0, 0xD5DADD, 0x6B757C, 0xFF9AA0, 0xB2EBAD, 0xFFE0A3, 0xA9CEFF, 0xE8C2FF, 0xA5ECEC, 0xFFFFFF)
        val dos = intArrayOf(0x000000, 0xCD3131, 0x00A800, 0xA87C00, 0x3B6FE0, 0xB050B0, 0x00A8A8, 0xC0C0C0, 0x808080, 0xFF6060, 0x55FF55, 0xFFFF55, 0x7C9CFF, 0xFF70FF, 0x55FFFF, 0xFFFFFF)
        return when (theme) {
            "phosphor" -> Colors(0x04120A, 0x5FE08A, 0xA8FFC4, intArrayOf(0x04120A, 0x4FC878, 0x7CFFA6, 0x8CF0AE, 0x4CBF72, 0x66D98E, 0x74EBA0, 0xA8FFC4, 0x3A8F58, 0x8CFFB4, 0xA8FFC4, 0xC2FFD6, 0x7CF0A2, 0x9CFFC0, 0xB0FFCC, 0xE0FFEA))
            "mac1bit" -> Colors(0xFFFFFF, 0x000000, 0x000000, IntArray(16), true)
            "win95", "xp" -> Colors(0x000000, 0xC0C0C0, 0xC0C0C0, dos)
            "win11" -> Colors(0x0C0C0C, 0xCCCCCC, 0xFFFFFF, intArrayOf(0x0C0C0C, 0xE74856, 0x16C60C, 0xC19C00, 0x3B78FF, 0xB4009E, 0x3A96DD, 0xCCCCCC, 0x767676, 0xF0707C, 0x4FE047, 0xF9F1A5, 0x7AA2FF, 0xD65CC6, 0x61D6D6, 0xF2F2F2))
            "gnome" -> Colors(0x300A24, 0xEEEEEC, 0xFFFFFF, intArrayOf(0x2E3436, 0xEF5350, 0x6FC01A, 0xC4A000, 0x6A9BE0, 0xA97BB0, 0x1FB5B8, 0xD3D7CF, 0x8A8D88, 0xFF6E6E, 0x8AE234, 0xFCE94F, 0x8FB6EA, 0xC9A0CE, 0x34E2E2, 0xEEEEEC))
            else -> Colors(0x101417, 0xE4E8EA, 0x4ED6A4, modern)
        }
    }
    /** The 256 colors: these sixteen, a 6 by 6 by 6 cube, and grays. */
    fun rgb(c: Int, p: Colors): Int {
        if (c >= Row.RGB) return c and 0xFFFFFF
        if (c < 16) return p.sixteen[c]
        if (c >= 232) { val g = 8 + (c - 232) * 10; return g shl 16 or (g shl 8) or g }
        val n = c - 16; val v = intArrayOf(0, 95, 135, 175, 215, 255); return v[n / 36] shl 16 or (v[n / 6 % 6] shl 8) or v[n % 6]
    }
    fun paint(px: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.MONOSPACE; textSize = px }
    fun cell(px: Float): Pair<Float, Float> { val p = paint(px); val f = p.fontMetrics; return p.measureText("0") to kotlin.math.ceil((f.descent - f.ascent) * 1.04f) }
    /** What's likely to fit before it's on screen, so the first words are already the right width. */
    fun fits(c: Context): Pair<Int, Int> {
        val m = c.resources.displayMetrics; val (w, h) = cell(points * m.scaledDensity)
        return ((m.widthPixels - 12 * m.density) / w).toInt().coerceAtLeast(20) to ((m.heightPixels - 170 * m.density) / h).toInt().coerceAtLeast(5)
    }
}

/** The grid itself: draws the letters, takes the keyboard, scrolls back (TermGrid in TerminalScreen.swift). */
class TermGrid(c: Context) : View(c) {
    var run: TermRun? = null
        set(v) { field = v; if (v != null) { pastWas = v.vt.past.size; refit() } }
    var colors = TermLook.colors("")
        set(v) { field = v; setBackgroundColor(OPAQUE or v.page); invalidate() }
    /** Control is waiting for its letter. */
    var held: () -> Boolean = { false }
    var used: () -> Unit = {}
    var copy: () -> Unit = {}

    private val d = resources.displayMetrics.density
    private val edge = 6 * d
    var points = TermLook.points; private set
    private var px = points * resources.displayMetrics.scaledDensity
    private var cw = TermLook.cell(px).first
    private var ch = TermLook.cell(px).second
    private val ink = TermLook.paint(px)
    private val fill = Paint()
    private var back = 0
    private var pastWas = 0
    private var slid = 0f
    private var composing = ""

    init { defaultFocusHighlightEnabled = false; isFocusable = true; isFocusableInTouchMode = true; contentDescription = "Terminal"; importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES }

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) = refit()
    private fun refit() {
        if (width < 40 * d || height <= 0) return
        run?.fit(((width - 2 * edge) / cw).toInt().coerceAtLeast(10), ((height - edge) / ch).toInt().coerceAtLeast(2)); invalidate()
    }
    fun bigger(to: Float) {
        points = (to.coerceIn(7f, 24f) * 2).roundToInt() / 2f; TermLook.points = points; px = points * resources.displayMetrics.scaledDensity
        ink.textSize = px; val (w, h) = TermLook.cell(px); cw = w; ch = h; refit()
    }
    /** New words arrived. Reading further up stays where it is. */
    fun heard() {
        val n = run?.vt?.past?.size ?: return
        if (back > 0) back = (back + (n - pastWas).coerceAtLeast(0)).coerceAtMost(n)
        pastWas = n; invalidate()
    }
    fun bottom() { if (back != 0) { back = 0; invalidate() } }

    // MARK: Drawing

    private val box = RectF()
    override fun onDraw(g: Canvas) {
        val vt = run?.vt ?: return
        g.clipRect(0, 0, width, height)
        val n = vt.past.size; val first = n - back; val f = ink.fontMetrics; val lift = (ch - (f.descent - f.ascent)) / 2 - f.ascent
        for (r in 0 until vt.rows) {
            val i = first + r; if (i < 0) continue
            val row = if (i < n) vt.past[i] else vt.screen.getOrNull(i - n) ?: continue
            val top = edge / 2 + r * ch; val here = if (back == 0 && vt.cursorShown && r == vt.y) vt.x else -1
            var c = 0; val many = minOf(row.size, vt.cols)
            while (c < many) {
                // as far as the look stays the same, and every letter is one cell wide
                var e = c + 1
                if (c != here && simple(row.ch[c])) while (e < many && e != here && row.fg[e] == row.fg[c] && row.bg[e] == row.bg[c] && row.fl[e] == row.fl[c] && simple(row.ch[e])) e++
                if (e < many && row.ch[e] == Row.TAIL) e++
                box.set(edge + c * cw, top, edge + e * cw, top + ch); part(g, row, c, e, lift, c == here)
                c = e
            }
        }
        if (back > 0) { val h = height * vt.rows.toFloat() / (n + vt.rows); val y = (height - h) * first / n.coerceAtLeast(1); fill.color = 0x80000000.toInt() or colors.ink; box.set(width - 4 * d, y, width - d, y + h.coerceAtLeast(24 * d)); g.drawRoundRect(box, 2 * d, 2 * d, fill) }
    }
    private fun simple(c: Int) = c in 32..126
    private fun part(g: Canvas, r: Row, a: Int, e: Int, lift: Float, cursor: Boolean) {
        val vt = run!!.vt; val fl = r.fl[a]; var fg = r.fg[a]; val bg = r.bg[a]
        if (fl and Row.BOLD != 0 && fg in 0..7) fg += 8
        var i = if (fg == -1) colors.ink else TermLook.rgb(fg, colors); var p = if (bg == -1) colors.page else TermLook.rgb(bg, colors)
        if (colors.ownInk) { i = colors.ink; if (bg != -1) p = 0xD0D0D0 }        // one bit of color: a shade behind it is all there is
        if (fl and Row.INVERSE != 0) { val x = i; i = p; p = x }
        if (cursor) { p = colors.cursor; i = colors.page }
        if (p != colors.page || cursor) { fill.color = OPAQUE or p; g.drawRect(box, fill) }
        if (fl and Row.HIDDEN != 0) return
        ink.color = (if (fl and Row.DIM != 0 && !colors.ownInk) 0x99000000.toInt() else OPAQUE) or i
        if (e - a == 1 && block(g, r.ch[a])) return
        val s = StringBuilder(); for (q in a until e) s.append(vt.text(r.ch[q]))
        if (fl and (Row.LINE or Row.STRIKE) == 0 && s.isBlank()) return
        ink.isFakeBoldText = fl and Row.BOLD != 0; ink.textSkewX = if (fl and Row.ITALIC != 0) -0.2f else 0f; ink.isUnderlineText = fl and Row.LINE != 0; ink.isStrikeThruText = fl and Row.STRIKE != 0
        g.drawText(s, 0, s.length, box.left, box.top + lift, ink)
    }
    /** Lines and blocks are drawn to the edges of their cells, so boxes and bars have no gaps. */
    private fun block(g: Canvas, c: Int): Boolean {
        if (c !in 0x2500..0x2593) return false
        fill.color = ink.color; val w = box.width(); val h = box.height()
        fun part(x: Float, y: Float, ww: Float, hh: Float) = g.drawRect(box.left + w * x, box.top + h * y, box.left + w * (x + ww), box.top + h * (y + hh), fill)
        when (c) {
            0x2580 -> { part(0f, 0f, 1f, .5f); return true }
            in 0x2581..0x2588 -> { val k = (c - 0x2580) / 8f; part(0f, 1 - k, 1f, k); return true }
            in 0x2589..0x258f -> { part(0f, 0f, (0x2590 - c) / 8f, 1f); return true }
            0x2590 -> { part(.5f, 0f, .5f, 1f); return true }
            in 0x2591..0x2593 -> { fill.alpha = fill.alpha * (c - 0x2590) / 4; part(0f, 0f, 1f, 1f); return true }
        }
        val arms = ARMS[c] ?: return false         // left 1, right 2, up 4, down 8
        val t = if (c == 0x2501 || c == 0x2503) (px / 6).coerceAtLeast(2f) else (px / 12).roundToInt().coerceAtLeast(1).toFloat(); val x = box.centerX() - t / 2; val y = box.centerY() - t / 2
        if (arms and 1 != 0) g.drawRect(box.left, y, x + t, y + t, fill)
        if (arms and 2 != 0) g.drawRect(x, y, box.right, y + t, fill)
        if (arms and 4 != 0) g.drawRect(x, box.top, x + t, y + t, fill)
        if (arms and 8 != 0) g.drawRect(x, y, x + t, box.bottom, fill)
        return true
    }

    // MARK: Fingers

    private fun spot(x: Float, y: Float): String { val vt = run!!.vt; return "${((x - edge) / cw).toInt().plus(1).coerceIn(1, vt.cols)};${((y - edge / 2) / ch).toInt().plus(1).coerceIn(1, vt.rows)}" }
    private val taps = GestureDetector(c, object : GestureDetector.SimpleOnGestureListener() {
        override fun onDown(e: MotionEvent): Boolean { slid = 0f; return true }
        override fun onSingleTapUp(e: MotionEvent): Boolean {
            val r = run ?: return true; performClick()
            if (r.vt.mouse > 0 && r.vt.mouseSgr && back == 0 && keyboardUp()) { val s = spot(e.x, e.y); r.say("\u001b[<0;${s}M\u001b[<0;${s}m") } else keyboard()
            return true
        }
        override fun onScroll(a: MotionEvent?, e: MotionEvent, dx: Float, dy: Float): Boolean {
            val r = run ?: return true; if (e.pointerCount > 1) return true
            slid -= dy; val rows = (slid / ch).toInt(); if (rows == 0) return true
            slid -= rows * ch
            if (r.vt.mouse > 0 && r.vt.mouseSgr) r.say("\u001b[<${if (rows > 0) 64 else 65};${spot(e.x, e.y)}M".repeat(abs(rows).coerceAtMost(8)))
            else if (r.vt.alt) r.say(r.arrow(if (rows > 0) 'A' else 'B').repeat(abs(rows).coerceAtMost(20)))
            else { back = (back + rows).coerceIn(0, r.vt.past.size); pastWas = r.vt.past.size; invalidate() }
            return true
        }
        override fun onLongPress(e: MotionEvent) { performHapticFeedback(HapticFeedbackConstants.LONG_PRESS); copy() }
    })
    private val pinch = ScaleGestureDetector(c, object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
        var from = 0f; var by = 1f
        override fun onScaleBegin(s: ScaleGestureDetector): Boolean { from = points; by = 1f; return true }
        override fun onScale(s: ScaleGestureDetector): Boolean { by *= s.scaleFactor; val to = ((from * by).coerceIn(7f, 24f) * 2).roundToInt() / 2f; if (to != points) bigger(to); return true }
    })
    @android.annotation.SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean { pinch.onTouchEvent(e); if (!pinch.isInProgress) taps.onTouchEvent(e); return true }
    override fun performClick(): Boolean { super.performClick(); return true }

    // MARK: Keys

    private val ime get() = context.getSystemService(InputMethodManager::class.java)
    private fun keyboardUp() = rootWindowInsets?.let { if (android.os.Build.VERSION.SDK_INT >= 30) it.isVisible(android.view.WindowInsets.Type.ime()) else @Suppress("DEPRECATION") (it.systemWindowInsetBottom > 150 * d) } ?: false
    fun keyboard() { requestFocus(); ime.showSoftInput(this, 0) }
    fun hide() { ime.hideSoftInputFromWindow(windowToken, 0) }

    /** What's typed: Control turns its letter into a key, and a new line is Enter. */
    fun type(s: String) {
        val r = run ?: return; bottom()
        if (held() && s.isNotEmpty()) { used(); if (s.length == 1) TermRun.control(s[0])?.let { r.say(it); return } }
        r.say(s.replace('\n', '\r'))
    }
    override fun onCheckIsTextEditor() = true
    override fun onCreateInputConnection(o: EditorInfo): InputConnection {
        // a password's keyboard: no guesses, no corrections, and each letter as it's typed
        o.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        o.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_FULLSCREEN or EditorInfo.IME_ACTION_NONE; composing = ""
        return object : BaseInputConnection(this, false) {
            override fun commitText(t: CharSequence, at: Int): Boolean { swapTo(t.toString()); composing = ""; return true }
            // some keyboards show a word as it's made: only what changed is sent
            override fun setComposingText(t: CharSequence, at: Int): Boolean { swapTo(t.toString()); composing = t.toString(); return true }
            override fun finishComposingText(): Boolean { composing = ""; return true }
            override fun deleteSurroundingText(before: Int, after: Int): Boolean { if (before > 0) { type("\u007f".repeat(before)); composing = composing.dropLast(before) }; return true }
            override fun performEditorAction(a: Int): Boolean { type("\r"); return true }
            override fun sendKeyEvent(e: KeyEvent): Boolean { if (e.action == KeyEvent.ACTION_DOWN) onKeyDown(e.keyCode, e); return true }
            private fun swapTo(t: String) { val same = composing.commonPrefixWith(t).length; val gone = composing.length - same; if (gone > 0) type("\u007f".repeat(gone)); if (t.length > same) type(t.substring(same)) }
        }
    }
    override fun onKeyDown(k: Int, e: KeyEvent): Boolean {
        val r = run ?: return super.onKeyDown(k, e)
        val s = when (k) {
            KeyEvent.KEYCODE_DPAD_UP -> r.arrow('A'); KeyEvent.KEYCODE_DPAD_DOWN -> r.arrow('B'); KeyEvent.KEYCODE_DPAD_RIGHT -> r.arrow('C'); KeyEvent.KEYCODE_DPAD_LEFT -> r.arrow('D')
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> "\r"; KeyEvent.KEYCODE_DEL -> "\u007f"; KeyEvent.KEYCODE_FORWARD_DEL -> "\u001b[3~"; KeyEvent.KEYCODE_ESCAPE -> "\u001b"
            KeyEvent.KEYCODE_TAB -> if (e.isShiftPressed) "\u001b[Z" else "\t"; KeyEvent.KEYCODE_MOVE_HOME -> r.arrow('H'); KeyEvent.KEYCODE_MOVE_END -> r.arrow('F'); KeyEvent.KEYCODE_PAGE_UP -> "\u001b[5~"; KeyEvent.KEYCODE_PAGE_DOWN -> "\u001b[6~"
            else -> {
                val c = e.getUnicodeChar(e.metaState and (KeyEvent.META_CTRL_MASK or KeyEvent.META_ALT_MASK).inv())
                if (c == 0 || e.isSystem) return super.onKeyDown(k, e)
                val t = String(Character.toChars(c))
                if (e.isCtrlPressed) (TermRun.control(t[0]) ?: return super.onKeyDown(k, e)) else { type((if (e.isAltPressed) "\u001b" else "") + t); return true }
            }
        }
        bottom(); r.say(s); return true
    }

    /** The last of what's on screen, for TalkBack. */
    override fun onInitializeAccessibilityNodeInfo(i: android.view.accessibility.AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(i); val vt = run?.vt ?: return
        i.text = vt.screen.map { r -> (0 until r.end()).joinToString("") { vt.text(r.ch[it]) } }.filter { it.isNotBlank() }.takeLast(12).joinToString("\n")
    }

    companion object {
        private const val OPAQUE = 0xFF shl 24
        private val ARMS = mapOf(0x2500 to 3, 0x2501 to 3, 0x2502 to 12, 0x2503 to 12, 0x250c to 10, 0x2510 to 9, 0x2514 to 6, 0x2518 to 5, 0x251c to 14, 0x2524 to 13, 0x252c to 11, 0x2534 to 7, 0x253c to 15, 0x256d to 10, 0x256e to 9, 0x2570 to 6, 0x256f to 5)
    }
}
