package com.alenlvovich.triage.feature.remote

import android.os.Build
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Gesture
import androidx.compose.material.icons.filled.KeyboardHide
import com.alenlvovich.triage.ui.skin.LocalDeck
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.clickable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject

// MARK: - The multi-touch surface

/**
 * The screen picture or the trackpad: raw pointer events into [Gestures], recognized gestures into [handler]. The
 * handler asks for display frames while a scroll or a glide is going, one scroll message per frame.
 */
@Composable
fun InputSurface(handler: InputHandler, frames: Boolean, modifier: Modifier = Modifier) {
    val density = LocalDensity.current.density.toDouble()
    LaunchedEffect(frames) {
        if (frames) while (true) withFrameNanos { t -> handler.frame(t / 1e9) }
    }
    Box(modifier.pointerInput(handler) {
        val g = Gestures(handler, density)
        g.exclusiveTwo = { handler.mode == InputMode.Trackpad }
        try {
            awaitPointerEventScope {
                while (true) {
                    val deadline = g.holdDeadline()
                    val ev = if (deadline != null) {
                        val wait = deadline - SystemClock.uptimeMillis()
                        if (wait <= 0) null else withTimeoutOrNull(wait) { awaitPointerEvent() }
                    } else awaitPointerEvent()
                    if (ev == null) { g.tick(SystemClock.uptimeMillis()); continue }
                    val moved = ArrayList<Triple<Long, Double, Double>>()
                    var at = SystemClock.uptimeMillis()
                    for (c in ev.changes) {
                        val x = c.position.x.toDouble(); val y = c.position.y.toDouble()
                        val id = c.id.value
                        at = c.uptimeMillis
                        when {
                            c.pressed && !c.previousPressed -> { if (g.idle) handler.touchDown(); g.down(id, x, y, c.uptimeMillis) }
                            !c.pressed && c.previousPressed -> g.up(id, x, y, c.uptimeMillis)
                            c.pressed && c.positionChanged() -> moved += Triple(id, x, y)
                        }
                        c.consume()
                    }
                    if (moved.isNotEmpty()) g.moveAll(moved, at)
                    g.tick(SystemClock.uptimeMillis())
                }
            }
        } finally {
            g.cancel(SystemClock.uptimeMillis())
            handler.detach()
        }
    })
}

// MARK: - Hardware keyboards

/** A hardware keyboard (or a Chromebook's): arrows, escape and shortcuts go straight through, like the iPhone. */
object HardwareKeys {
    private val special = mapOf(
        KeyEvent.KEYCODE_DPAD_LEFT to "left", KeyEvent.KEYCODE_DPAD_RIGHT to "right", KeyEvent.KEYCODE_DPAD_UP to "up",
        KeyEvent.KEYCODE_DPAD_DOWN to "down", KeyEvent.KEYCODE_ESCAPE to "escape", KeyEvent.KEYCODE_TAB to "tab",
        KeyEvent.KEYCODE_FORWARD_DEL to "forwarddelete", KeyEvent.KEYCODE_MOVE_HOME to "home", KeyEvent.KEYCODE_MOVE_END to "end",
        KeyEvent.KEYCODE_PAGE_UP to "pageup", KeyEvent.KEYCODE_PAGE_DOWN to "pagedown",
    )

    /**
     * What one key press sends, or null to leave it to the text field. [char] is the typed character (0 if none);
     * [armed] are the on-screen modifiers. With [text] true (no text field in front) plain characters, return and
     * backspace go out too.
     */
    fun events(code: Int, char: Int, meta: Boolean, alt: Boolean, ctrl: Boolean, shift: Boolean, armed: () -> List<String>, text: Boolean): List<JsonObject>? {
        val m = buildList { if (meta) add("cmd"); if (alt) add("opt"); if (ctrl) add("ctrl"); if (shift) add("shift") }
        special[code]?.let { return listOf(Ev.key(it, m)) }
        if (meta || ctrl || alt) {
            val c = if (code == KeyEvent.KEYCODE_SPACE) "space" else if (char > 0) String(Character.toChars(char)).lowercase() else keyName(code)
            if (!c.isNullOrEmpty()) return listOf(Ev.key(c, m))
        }
        if (!text) return null
        return when {
            code == KeyEvent.KEYCODE_ENTER || code == KeyEvent.KEYCODE_NUMPAD_ENTER -> listOf(Ev.key("return", armed()))
            code == KeyEvent.KEYCODE_DEL -> listOf(Ev.key("delete", armed()))
            char > 0 -> {
                val s = String(Character.toChars(char))
                val a = armed()
                // a modifier is armed: ⌘ + "c" is a shortcut, not the letter c
                if (a.isNotEmpty()) listOf(Ev.key(s.lowercase(), a)) else listOf(Ev.text(s))
            }
            else -> null
        }
    }

    private fun keyName(code: Int): String? = when (code) {
        in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> ('a' + (code - KeyEvent.KEYCODE_A)).toString()
        in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 -> ('0' + (code - KeyEvent.KEYCODE_0)).toString()
        else -> null
    }
}

/** Hardware key events in Compose → [HardwareKeys]. */
fun Modifier.hardwareKeys(send: (List<JsonObject>) -> Unit, armed: () -> List<String>, text: Boolean): Modifier = onPreviewKeyEvent { e ->
    if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
    val n = e.nativeKeyEvent
    val ev = HardwareKeys.events(n.keyCode, n.unicodeChar, e.isMetaPressed, e.isAltPressed, e.isCtrlPressed, e.isShiftPressed, armed, text)
        ?: return@onPreviewKeyEvent false
    send(ev); true
}

/** A focus holder for hardware keyboards while no text field is up (KeyCapture in the Swift). */
@Composable
fun KeyCapture(active: Boolean, send: (List<JsonObject>) -> Unit, armed: () -> List<String>) {
    val focus = remember { FocusRequester() }
    Box(Modifier.size(1.dp).focusRequester(focus).hardwareKeys(send, armed, text = true).focusable())
    LaunchedEffect(active) { if (active) runCatching { focus.requestFocus() } }
}

// MARK: - The phone's keyboard, mirrored live onto the computer

private const val SENTINEL = "​"   // lets backspace on an empty strip still reach the computer

/**
 * The phone keyboard types into a little strip you can see; every change (a swiped word, an autocorrection, a
 * prediction, a backspace) goes to the computer as the difference, so its text always matches the strip.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SwipeTyper(active: Boolean, setActive: (Boolean) -> Unit, send: (List<JsonObject>) -> Unit, mods: () -> List<String>, mac: String,
               pc: Boolean = false, fullKeyboard: (() -> Unit)? = null) {
    if (!active) return
    // keys the phone keyboard doesn't have: tap a modifier, then type; Esc, Tab, and the arrows go straight out
    var sticky by remember { mutableStateOf(setOf<String>()) }
    val outer = mods
    val mods: () -> List<String> = { (outer() + sticky).distinct() }
    val accent = phosphor()
    val view = LocalView.current
    val focus = remember { FocusRequester() }
    val kb = LocalSoftwareKeyboardController.current
    var value by remember { mutableStateOf(TextFieldValue(SENTINEL, TextRange(1))) }
    var sent by remember { mutableStateOf("") }
    val glow = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    val sendNow by rememberUpdatedState(send)
    val modsNow by rememberUpdatedState(mods)

    // Every keystroke that leaves: a light tap you feel, and the strip's edge glows for a moment
    fun felt(ev: List<JsonObject>) {
        if (sticky.isNotEmpty()) sticky = emptySet()
        val ret = ev.any { it.s("key") == "return" }
        view.performHapticFeedback(if (ret && Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.KEYBOARD_TAP)
        scope.launch { glow.snapTo(1f); glow.animateTo(0f, tween(if (ret) 500 else 280)) }
        sendNow(ev)
    }

    fun reset() { sent = ""; value = TextFieldValue(SENTINEL, TextRange(1)) }

    androidx.compose.foundation.layout.Column(verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp)) {
    Row(Modifier.fillMaxWidth().horizontalScroll(androidx.compose.foundation.rememberScrollState()),
        horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp)) {
        @Composable
        fun chip(label: String, spoken: String, on: Boolean = false, tap: () -> Unit) = Box(
            Modifier.height(40.dp).defaultMinSize(minWidth = 48.dp)
                .background(if (on) accent.copy(alpha = 0.35f) else LocalDeck.current.key, RoundedCornerShape(10.dp))
                .clickable { view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP); tap() }
                .padding(horizontal = 12.dp).semantics { contentDescription = spoken },
            contentAlignment = Alignment.Center,
        ) { Text(label, color = LocalDeck.current.ink, fontSize = 15.sp) }
        fun key(k: String) { felt(listOf(Ev.key(k, mods()))) }
        fun toggle(m: String) { sticky = if (m in sticky) sticky - m else sticky + m }
        chip(if (pc) "Esc" else "esc", "Escape") { key("escape") }
        chip(if (pc) "Tab" else "tab", "Tab") { key("tab") }
        chip(if (pc) "Ctrl" else "⌃", "Control", "ctrl" in sticky) { toggle("ctrl") }
        chip(if (pc) "Alt" else "⌥", if (pc) "Alt" else "Option", "opt" in sticky) { toggle("opt") }
        chip(if (pc) "Win" else "⌘", if (pc) "Windows key" else "Command", (if (pc) "win" else "cmd") in sticky) { toggle(if (pc) "win" else "cmd") }
        chip("←", "Left arrow") { key("left") }
        chip("↑", "Up arrow") { key("up") }
        chip("↓", "Down arrow") { key("down") }
        chip("→", "Right arrow") { key("right") }
        chip(if (pc) "Del" else "⌦", "Forward delete") { key("forwarddelete") }
        if (fullKeyboard != null) chip("⌨ All keys", "Use the full $mac keyboard") { fullKeyboard() }
    }
    Row(
        Modifier.fillMaxWidth().background(LocalDeck.current.key, RoundedCornerShape(12.dp)).padding(start = 12.dp, end = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.Gesture, null, tint = accent)
        Spacer(Modifier.width(8.dp))
        Box(Modifier.weight(1f).height(34.dp).border(1.5.dp, accent.copy(alpha = glow.value), RoundedCornerShape(8.dp)).padding(horizontal = 8.dp),
            contentAlignment = Alignment.CenterStart) {
            BasicTextField(
                value = value,
                onValueChange = { v ->
                    if (!v.text.startsWith(SENTINEL)) {
                        // backspace on an empty strip still deletes on the computer
                        felt(listOf(Ev.key("delete", modsNow()))); reset(); return@BasicTextField
                    }
                    val now = v.text.removePrefix(SENTINEL)
                    when (val r = mirror(sent, now, modsNow())) {
                        is Mirror.Shortcut -> { felt(listOf(r.event)); sent = r.keep; value = TextFieldValue(SENTINEL + r.keep, TextRange(r.keep.length + 1)) }
                        is Mirror.Events -> {
                            if (r.events.isNotEmpty()) felt(r.events)
                            sent = r.keep
                            value = if (r.keep == now) v else TextFieldValue(SENTINEL + r.keep, TextRange(r.keep.length + 1))
                        }
                    }
                },
                singleLine = true,
                textStyle = TextStyle(color = LocalDeck.current.ink, fontSize = 17.sp),
                cursorBrush = SolidColor(accent),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Send),
                keyboardActions = KeyboardActions(onSend = { felt(listOf(Ev.key("return", modsNow()))); reset() }),
                modifier = Modifier.fillMaxWidth().focusRequester(focus).hardwareKeys(send = { felt(it) }, armed = { modsNow() }, text = false)
                    .semantics { contentDescription = "Type for the $mac" },
                decorationBox = { inner ->
                    if (value.text == SENTINEL) Text("Type or swipe… it appears on the $mac as you go", color = LocalDeck.current.dim, fontSize = 17.sp, maxLines = 1)
                    inner()
                },
            )
        }
        IconButton(onClick = { setActive(false) }, Modifier.semantics { contentDescription = "Hide phone keyboard" }) {
            Icon(Icons.Filled.KeyboardHide, null, tint = LocalDeck.current.ink)
        }
    }
    }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() }; kb?.show() }
    // the keyboard was put away by hand (back, the hide key): the strip goes too
    val imeUp = WindowInsets.isImeVisible
    var wasUp by remember { mutableStateOf(false) }
    SideEffect { if (imeUp) wasUp = true }
    LaunchedEffect(imeUp) { if (!imeUp && wasUp) setActive(false) }
    DisposableEffect(Unit) { onDispose { kb?.hide() } }
}
