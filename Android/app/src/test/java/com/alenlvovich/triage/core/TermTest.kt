package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.term.Row
import com.alenlvovich.triage.core.term.TermRun
import com.alenlvovich.triage.core.term.Vt
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.int
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64

/** The terminal's screen, against recordings of vim, tmux, less, and others. The right answers came from xterm.js. */
class TermTest {
    @Test fun recordings() {
        val all = Json.parseToJsonElement(javaClass.classLoader!!.getResource("vt-vectors.json")!!.readText()) as JsonArray; assertTrue(all.size > 200)
        for (e in all) {
            val c = e as JsonObject
            fun s(k: String) = (c[k] as JsonPrimitive).content
            fun n(k: String) = (c[k] as JsonPrimitive).int
            fun l(k: String) = (c[k] as JsonArray).map { (it as JsonPrimitive).content }
            val v = Vt(n("cols"), n("rows")); v.feed(Base64.getDecoder().decode(s("data")))
            assertEquals(s("name"), l("text"), v.screen.map { r -> (0 until v.cols).joinToString("") { v.text(r.ch[it]) }.trimEnd(' ') })
            assertEquals(s("name"), l("style"), v.screen.map { r ->
                val o = ArrayList<Pair<Int, String>>()
                for (i in 0 until v.cols) { val k = if (r.ch[i] == Row.BLANK && r.fl[i] and (Row.LINE or Row.INVERSE or Row.STRIKE) == 0) "-1,${r.bg[i]},0" else "${r.fg[i]},${r.bg[i]},${r.fl[i]}"; if (o.lastOrNull()?.second == k) o[o.size - 1] = o.last().first + 1 to k else o.add(1 to k) }
                if (o.size == 1 && o[0].second == "-1,-1,0") "" else o.joinToString(" ") { "${it.first}*${it.second}" }
            })
            assertEquals(s("name"), n("x") to n("y"), v.x to v.y); assertEquals(s("name"), s("reply"), v.replies.toString())
        }
    }
    /** Turning the phone wraps long lines again and loses nothing. */
    @Test fun turning() {
        val v = Vt(40, 8); v.feed("one long line of words that goes on past the edge of the screen 日本語 \u001b[31mred\u001b[0m\r\nshort\r\n$ ls".toByteArray()); val was = v.allText()
        for ((c, r) in listOf(17 to 20, 90 to 5, 23 to 3, 40 to 8)) { v.resize(c, r); assertEquals("$c by $r", was, v.allText()) }
        v.feed(" -la".toByteArray()); assertEquals("$was -la", v.allText())
    }
    @Test fun keys() { assertEquals("\u0003", TermRun.control('c')); assertEquals("\u001b", TermRun.control('[')); assertEquals("\u0000", TermRun.control(' ')); assertNull(TermRun.control('é')) }
    /** A program can't put anything on the clipboard, and what's pasted can't leave its brackets. */
    @Test fun keepsOut() {
        val v = Vt(40, 4); v.feed("\u001b]52;c;aGk=\u0007\u001b]0;my title\u0007ok".toByteArray()); assertEquals("my title", v.title); assertEquals("ok", v.allText())
        assertEquals("a\r[201~rm -rf\r", TermRun.clean("a\n\u001b[201~rm -rf\r\n"))
    }
}
