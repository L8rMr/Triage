package com.alenlvovich.triage.feature.remote

import android.content.Context
import android.media.AudioManager
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.textservice.SentenceSuggestionsInfo
import android.view.textservice.SpellCheckerSession
import android.view.textservice.SuggestionsInfo
import android.view.textservice.TextInfo
import android.view.textservice.TextServicesManager
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.BrightnessHigh
import androidx.compose.material.icons.filled.BrightnessLow
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.FastForward
import androidx.compose.material.icons.filled.FastRewind
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.NightsStay
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.automirrored.filled.VolumeDown
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** The theme's accent, unless it would vanish on the dark deck (1-bit black): then white. */
@Composable
internal fun phosphor(): Color {
    val a = Triage.palette.accent
    return if (0.2126f * a.red + 0.7152f * a.green + 0.0722f * a.blue < 0.25f) Color.White else a
}

/**
 * A MacBook keyboard (or a PC laptop's when the computer is Windows), drawn key for key: esc + F-row, number row,
 * QWERTY, fn ⌃ ⌥ ⌘ space ⌘ ⌥ and the inverted-T arrows. Modifiers work like Sticky Keys: tap once for the next key,
 * twice to lock. One touch layer over the whole keyboard, every finger on its own, acting the instant it lands.
 */
@Composable
fun MacKeyboard(
    pc: Boolean,
    mods: Set<String>,
    locked: Set<String>,
    setMods: (Set<String>, Set<String>) -> Unit,
    press: (key: String, mods: List<String>) -> Unit,
    type: (String) -> Unit,
    modifier: Modifier = Modifier,
    showFRow: Boolean = true,
) {
    val ctx = LocalContext.current
    val view = LocalView.current
    val accent = phosphor()
    // a tall phone held upright: ten keys across, big enough to hit, F-keys on request
    val conf = androidx.compose.ui.platform.LocalConfiguration.current
    val compact = conf.screenWidthDp < 520 && conf.screenHeightDp > conf.screenWidthDp
    var fRow by remember { mutableStateOf(false) }
    val showF = if (compact) fRow else showFRow
    val rows = remember(pc, showF, compact) { KeyLayout.rows(pc, showF, compact) }
    val bottom = remember(pc, compact) { if (compact) KeyLayout.compactBottom(pc) else KeyLayout.bottom(pc) }
    val pressNow by rememberUpdatedState(press)
    val typeNow by rememberUpdatedState(type)
    val setModsNow by rememberUpdatedState(setMods)
    val curMods by rememberUpdatedState(mods)
    val curLocked by rememberUpdatedState(locked)
    val shifted = "shift" in mods || "shift" in locked
    val fnOn = "fn" in mods || "fn" in locked
    val autocorrect = remember { Core.prefs.bool("remote.autocorrect", true) }
    val feel = remember { KeyFeel(ctx, view) }
    val scope = rememberCoroutineScope()

    var suggestions by remember { mutableStateOf<List<String>>(emptyList()) }
    val dict = remember { AndroidSpellDict(ctx) }
    val spell = remember { Speller(dict).also { s -> s.changed = { suggestions = s.suggestions } } }
    DisposableEffect(Unit) {
        dict.arrived = { spell.refresh() }
        onDispose { dict.close() }
    }

    val pressed = remember { mutableStateListOf<String>() }
    var balloon by remember { mutableStateOf<String?>(null) }
    val echo = remember { mutableStateListOf<String>() }
    var echoAt by remember { mutableStateOf(0L) }
    val repeats = remember { HashMap<String, Job>() }
    val faces = remember { mutableStateMapOf<String, Rect>() }   // root coordinates
    var origin by remember { mutableStateOf(Offset.Zero) }

    fun keyOf(id: String): K? = KeyLayout.key(id, pc, showF, compact)

    fun sent(key: String, m: List<String>) {
        val next = KeyLayout.echoPush(echo.toList(), KeyLayout.echoTag(key, m, pc))
        echo.clear(); echo.addAll(next)
        val at = System.nanoTime(); echoAt = at
        scope.launch { delay(1600); if (echoAt == at) echo.clear() }
    }

    fun fire(k: K) {
        val m = (curMods + curLocked).toList()
        val plain = m.all { it == "shift" }
        // Backspace right after an autocorrect puts your own word back
        val fix = spell.lastFix
        if (k.key == "delete" && plain && fix != null) {
            spell.undo(fix, { pressNow(it, emptyList()) }, typeNow)
            sent("↶" + fix.typed, emptyList())
            if (curMods.isNotEmpty()) setModsNow(emptySet(), curLocked)
            return
        }
        // a word just ended: fix it first if it's misspelled, then the space or punctuation goes out
        if (plain && k.key in spell.enders && autocorrect) spell.correct({ pressNow(it, emptyList()) }, typeNow) { sent("✓$it", emptyList()) }
        pressNow(k.key, m)
        sent(k.key, m)
        spell.track(k.key, "shift" in m, plain)
        if (curMods.isNotEmpty()) setModsNow(emptySet(), curLocked)
    }

    fun down(id: String) {
        val k = keyOf(id) ?: return
        pressed += id
        if (k.key == KeyLayout.FROW) { feel.modifier(); fRow = !fRow; return }
        k.mod?.let { mod ->
            feel.modifier()
            val (a, b) = KeyLayout.tapMod(mod, curMods, curLocked)
            setModsNow(a, b)
            return
        }
        if (k.key == "caps") {
            feel.modifier()
            setModsNow(curMods, if ("shift" in curLocked) curLocked - "shift" else curLocked + "shift")
            return
        }
        feel.down(if (k.key == "delete") KeyFeel.Sound.Delete else if (k.small) KeyFeel.Sound.Small else KeyFeel.Sound.Key)
        if (KeyLayout.popText(k, "shift" in curMods || "shift" in curLocked) != null) balloon = id
        fire(k)
        if (k.key in KeyLayout.repeating) {
            repeats.remove(id)?.cancel()
            repeats[id] = scope.launch {
                delay(420)
                val started = System.currentTimeMillis()
                // belt and braces: never more than 8 seconds of repeating
                while (System.currentTimeMillis() - started < 8000) { fire(k); feel.tick(); delay(60) }
            }
        }
    }

    fun up(id: String) {
        repeats.remove(id)?.cancel()
        val k = keyOf(id)
        if (k != null && k.mod == null && k.key != "caps") feel.up()
        // keep the light on long enough to be seen, even after a lightning-fast tap
        scope.launch { delay(70); pressed.remove(id); if (balloon == id) balloon = null }
    }

    DisposableEffect(Unit) { onDispose { repeats.values.forEach { it.cancel() }; repeats.clear(); spell.reset() } }

    Box(modifier) {
    Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        if (autocorrect) SuggestionBar(suggestions) { w ->
            feel.down(KeyFeel.Sound.Key)
            spell.use(w, { pressNow(it, emptyList()) }, typeNow)
            sent(w, emptyList())
        }
        BoxWithConstraints(
            Modifier.fillMaxWidth().weight(1f)
                .onGloballyPositioned { origin = it.positionInRoot() }
        ) {
            val w = maxWidth
            val n = rows.size + 1
            val h: Dp = min(((maxHeight - (4 * n).dp) / n).value, (if (compact) w / 10 * 1.3f else w / 15 * 1.05f).value).coerceAtLeast(18f).dp
            Column(Modifier.align(Alignment.BottomCenter), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                rows.forEachIndexed { i, row ->
                    // every row fills exactly the width there is: no key ever hangs off an edge
                    val units = row.sumOf { it.width }
                    val unit = (w - (4 * (row.size - 1)).dp) / units.toFloat()
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        row.forEachIndexed { j, k ->
                            val id = "$i.$j"
                            KeyFace(k, unit * k.width.toFloat(), if ((i == 0 && showF) || (compact && i == (if (showF) 1 else 0))) h * 0.72f else h, id in pressed || (k.key == KeyLayout.FROW && fRow), balloon == id,
                                mods, locked, shifted, fnOn, accent) { faces[id] = it }
                        }
                    }
                }
                // fn ⌃ ⌥ ⌘ [space] ⌘ ⌥ ◀▲▼▶, in laptop proportions, summing to the full width
                val units = bottom.sumOf { it.width } + 3
                val unit = (w - (4 * bottom.size).dp) / units.toFloat()
                val arrow = (unit * 3 - 4.dp) / 3
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    bottom.forEachIndexed { j, k ->
                        val id = "b.$j"
                        KeyFace(k, unit * k.width.toFloat(), h, id in pressed, balloon == id, mods, locked, shifted, fnOn, accent) { faces[id] = it }
                    }
                    Column(Modifier.width(unit * 3), verticalArrangement = Arrangement.spacedBy(2.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        val half = h / 2 - 1.dp
                        KeyFace(KeyLayout.arrows.getValue("up"), arrow, half, "a.up" in pressed, false, mods, locked, shifted, fnOn, accent) { faces["a.up"] = it }
                        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            for (d in listOf("left", "down", "right")) {
                                val id = "a.$d"
                                KeyFace(KeyLayout.arrows.getValue(d), arrow, half, id in pressed, false, mods, locked, shifted, fnOn, accent) { faces[id] = it }
                            }
                        }
                    }
                }
            }
            // the balloon, above every row so nothing covers it
            val b = balloon
            val bk = b?.let { keyOf(it) }
            val rect = b?.let { faces[it] }
            val text = bk?.let { KeyLayout.popText(it, shifted) }
            if (text != null && rect != null) KeyBalloon(text, rect.translate(-origin), accent)
            // one touch layer: a touch in a gap goes to the nearest key, release always ends that touch's key
            Box(Modifier.fillMaxSize().semantics { contentDescription = "Keyboard" }.pointerInput(pc, showF, compact) {
                val active = HashMap<PointerId, String>()
                try {
                    awaitPointerEventScope {
                        while (true) {
                            val ev = awaitPointerEvent()
                            for (c in ev.changes) {
                                if (c.pressed && !c.previousPressed) {
                                    val p = c.position + origin
                                    val id = faces.entries.firstOrNull { it.value.contains(p) }?.key
                                        ?: faces.entries.minByOrNull { dist(p, it.value) }?.takeIf { dist(p, it.value) < 10 * density }?.key
                                    if (id != null) { active[c.id] = id; down(id) }
                                    c.consume()
                                } else if (!c.pressed && c.previousPressed) {
                                    active.remove(c.id)?.let { up(it) }
                                    c.consume()
                                }
                            }
                        }
                    }
                } finally { active.values.forEach { up(it) }; active.clear() }
            })
        }
    }
    // the last keys that went to the computer, so every press is confirmed
    if (echo.isNotEmpty()) {
        Text(echo.joinToString(" "), color = accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.TopEnd).offset(y = (-30).dp)
                .background(Color.Black.copy(alpha = 0.65f), RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp))
    }
    }
    LaunchedEffect(Unit) { feel.prepare() }
}

private fun dist(p: Offset, r: Rect): Float {
    val dx = max(max(r.left - p.x, 0f), p.x - r.right); val dy = max(max(r.top - p.y, 0f), p.y - r.bottom)
    return kotlin.math.sqrt(dx * dx + dy * dy)
}

/** The suggestion strip: your word as typed, then the best fixes and completions. Tap one to use it. */
@Composable
private fun SuggestionBar(words: List<String>, use: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().height(30.dp).alpha(if (words.isEmpty()) 0f else 1f), verticalAlignment = Alignment.CenterVertically) {
        words.forEachIndexed { i, w ->
            if (i > 0) Box(Modifier.width(1.dp).height(18.dp).background(Color.White.copy(alpha = 0.15f)))
            Box(Modifier.weight(1f).fillMaxHeight().clickable { use(w) }, contentAlignment = Alignment.Center) {
                Text(if (i == 0 && words.size > 1) "“$w”" else w, color = Color.White, fontSize = 15.sp,
                    fontWeight = if (i == 1) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

private fun icon(symbol: String): ImageVector? = when (symbol) {
    "sun.min" -> Icons.Filled.BrightnessLow
    "sun.max" -> Icons.Filled.BrightnessHigh
    "rectangle.3.group" -> Icons.Filled.Dashboard
    "magnifyingglass" -> Icons.Filled.Search
    "mic" -> Icons.Filled.Mic
    "moon" -> Icons.Filled.NightsStay
    "backward.fill" -> Icons.Filled.FastRewind
    "playpause.fill" -> Icons.Filled.PlayArrow
    "forward.fill" -> Icons.Filled.FastForward
    "speaker.slash" -> Icons.AutoMirrored.Filled.VolumeOff
    "speaker.wave.1" -> Icons.AutoMirrored.Filled.VolumeDown
    "speaker.wave.3" -> Icons.AutoMirrored.Filled.VolumeUp
    "globe" -> Icons.Filled.Language
    "square.grid.2x2" -> Icons.Filled.Apps
    else -> null
}

/** Modifier glyphs drawn as text (they're in every Android font fallback). */
private fun glyph(symbol: String): String? = when (symbol) { "control" -> "⌃"; "option" -> "⌥"; "command" -> "⌘"; else -> null }

/** How a key looks. It never handles touches itself: it says where it is, and the touch layer does the rest. */
@Composable
private fun KeyFace(
    k: K, width: Dp, h: Dp, lit: Boolean, ballooned: Boolean,
    mods: Set<String>, locked: Set<String>, shifted: Boolean, fnOn: Boolean, accent: Color,
    place: (Rect) -> Unit,
) {
    val on = k.mod?.let { it in mods || it in locked } ?: false
    val lock = k.mod?.let { it in locked } ?: (k.key == "caps" && "shift" in locked)
    val fg = if (lit || on) Color.Black else Color.White
    val bg = when { lit -> accent; on -> accent.copy(alpha = if (lock) 1f else 0.75f); else -> Color.White.copy(alpha = 0.11f) }
    val hv = h.value
    Box(
        Modifier.size(width, h)
            .scale(if (lit && !ballooned) 0.94f else 1f)
            .background(bg, RoundedCornerShape(6.dp))
            .onGloballyPositioned { c: LayoutCoordinates -> val o = c.positionInRoot(); place(Rect(o, androidx.compose.ui.geometry.Size(c.size.width.toFloat(), c.size.height.toFloat()))) },
        contentAlignment = Alignment.Center,
    ) {
        when {
            k.mod != null && k.symbol != null -> Column(Modifier.fillMaxSize().padding(start = 4.dp, bottom = 3.dp), verticalArrangement = Arrangement.Bottom) {
                val ic = icon(k.symbol)
                if (ic != null) Icon(ic, null, tint = fg, modifier = Modifier.size(max(9f, hv * 0.28f).dp))
                else Text(glyph(k.symbol) ?: "", color = fg, fontSize = max(9f, hv * 0.28f).sp, maxLines = 1)
                Text(k.label, color = fg, fontSize = max(7f, hv * 0.2f).sp, maxLines = 1)
            }
            k.mod != null -> Text("⇧ " + k.label, color = fg, fontSize = max(8f, hv * 0.24f).sp, maxLines = 1)
            k.key == "caps" -> Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(5.dp).background(if (lock) accent else Color.White.copy(alpha = 0.25f), CircleShape))
                Text(" " + k.label, color = fg, fontSize = max(8f, hv * 0.22f).sp, maxLines = 1)
            }
            k.symbol != null -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                if (!fnOn) icon(k.symbol)?.let { Icon(it, null, tint = fg, modifier = Modifier.size(max(9f, hv * 0.36f).dp)) }
                Text(k.label, color = fg.copy(alpha = if (fnOn) 1f else 0.5f), fontSize = max(6f, hv * 0.2f).sp, maxLines = 1)
            }
            k.shifted != null -> Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(k.shifted, color = fg.copy(alpha = if (shifted) 1f else 0.55f), fontSize = max(8f, hv * 0.26f).sp, maxLines = 1, lineHeight = max(8f, hv * 0.26f).sp)
                Text(k.label, color = fg.copy(alpha = if (shifted) 0.55f else 1f), fontSize = max(10f, hv * 0.32f).sp, maxLines = 1, lineHeight = max(10f, hv * 0.32f).sp)
            }
            else -> Text(if (k.label.length == 1 && shifted) k.label.uppercase() else k.label, color = fg,
                fontSize = (if (k.small) max(8f, hv * 0.24f) else max(12f, hv * 0.42f)).sp,
                fontWeight = if (k.small) FontWeight.Normal else FontWeight.Medium, maxLines = 1)
        }
    }
}

/** The balloon: the key grows up out of itself, wider than the key, with the letter big at the top. */
@Composable
private fun KeyBalloon(text: String, key: Rect, accent: Color) {
    val d = LocalDensity.current
    val bw = max(key.width * 1.55f, key.width + with(d) { 18.dp.toPx() })
    val bh = key.height * 1.25f
    val top = key.top - bh + with(d) { 6.dp.toPx() }
    with(d) {
        Box(Modifier.offset { IntOffset(key.left.roundToInt(), key.top.roundToInt()) }.size(key.width.toDp(), key.height.toDp())
            .background(accent, RoundedCornerShape(6.dp)))
        Box(
            Modifier.offset { IntOffset((key.center.x - bw / 2).roundToInt(), top.roundToInt()) }.size(bw.toDp(), bh.toDp())
                .shadow(6.dp, RoundedCornerShape(11.dp)).background(accent, RoundedCornerShape(11.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Text(text, color = Color.Black, fontSize = max(22f, key.height.toDp().value * 0.62f).sp, maxLines = 1)
        }
    }
}

/** What a key press feels like: a firm tap down, a softer one up, and the keyboard click (Settings › Remote › Key clicks). */
class KeyFeel(ctx: Context, private val view: View) {
    private val audio = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val clicks get() = Core.prefs.bool("remote.keyClicks", true)

    fun prepare() {}
    enum class Sound { Key, Delete, Small }

    fun down(sound: Sound) {
        view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        if (clicks) when (sound) {
            Sound.Key -> audio.playSoundEffect(AudioManager.FX_KEYPRESS_STANDARD)
            Sound.Delete -> audio.playSoundEffect(AudioManager.FX_KEYPRESS_DELETE)
            Sound.Small -> audio.playSoundEffect(AudioManager.FX_KEYPRESS_SPACEBAR)
        }
    }
    fun up() { view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_RELEASE) }
    fun tick() { view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK) }
    fun modifier() {
        view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
        if (clicks) audio.playSoundEffect(AudioManager.FX_KEYPRESS_SPACEBAR)
    }
}

/**
 * The phone's spell checker behind the speller. Android answers asynchronously, so each word is asked about as it's
 * typed and the answer kept; [arrived] tells the speller to redraw its strip. A Cyrillic word is checked in Russian
 * (or the Cyrillic language you use), a Latin one in your Latin-letter language, like the iPhone.
 */
class AndroidSpellDict(private val ctx: Context) : SpellDict, SpellCheckerSession.SpellCheckerSessionListener {
    private data class Answer(val bad: Boolean, val guesses: List<String>)
    private val cache = object : LinkedHashMap<String, Answer>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Answer>?) = size > 200
    }
    private val asked = HashMap<Int, String>()
    private var seq = 0
    private val sessions = HashMap<Boolean, SpellCheckerSession?>()
    @Volatile var arrived: () -> Unit = {}

    private fun cyrillic(w: String) = w.any { it.code in 0x0400..0x04FF }

    private fun session(cyr: Boolean): SpellCheckerSession? = sessions.getOrPut(cyr) {
        val tsm = ctx.getSystemService(Context.TEXT_SERVICES_MANAGER_SERVICE) as? TextServicesManager ?: return@getOrPut null
        val locales = ctx.resources.configuration.locales
        val cyrLangs = setOf("ru", "uk", "be", "bg", "sr", "mk", "kk")
        var loc: Locale? = null
        for (i in 0 until locales.size()) { val l = locales[i]; if ((l.language in cyrLangs) == cyr) { loc = l; break } }
        if (loc == null) loc = if (cyr) Locale("ru", "RU") else Locale.US
        runCatching { tsm.newSpellCheckerSession(null, loc, this, false) }.getOrNull()
    }

    override fun prefetch(word: String) {
        val w = word.lowercase()
        if (w.length < 2 || cache.containsKey(w) || w in asked.values) return
        val s = session(cyrillic(w)) ?: return
        seq += 1
        asked[seq] = w
        runCatching { s.getSentenceSuggestions(arrayOf(TextInfo(w, 0, w.length, 0, seq)), 5) }
    }

    override fun misspelled(word: String) = cache[word.lowercase()]?.bad ?: false
    override fun guesses(word: String) = cache[word.lowercase()]?.guesses ?: emptyList()
    // Android's checker has no completion call; its guesses for a word in progress ("hel" → help, hello) are the
    // completions, so the strip offers them like the iPhone's (UITextChecker.completions)
    override fun completions(word: String): List<String> = Speller.completionsFrom(word, cache[word.lowercase()]?.guesses.orEmpty())

    override fun onGetSuggestions(results: Array<out SuggestionsInfo>?) {}

    override fun onGetSentenceSuggestions(results: Array<out SentenceSuggestionsInfo>?) {
        var any = false
        for (r in results ?: return) {
            if (r.suggestionsCount == 0) {
                // nothing to say about it: a real word. The sequence of the whole sentence isn't given back here, so
                // the oldest open question is the one answered.
                asked.keys.minOrNull()?.let { k -> asked.remove(k)?.let { cache[it] = Answer(false, emptyList()); any = true } }
                continue
            }
            val info = r.getSuggestionsInfoAt(0)
            val w = asked.remove(info.sequence) ?: continue
            val bad = (info.suggestionsAttributes and SuggestionsInfo.RESULT_ATTR_LOOKS_LIKE_TYPO) != 0 &&
                (info.suggestionsAttributes and SuggestionsInfo.RESULT_ATTR_IN_THE_DICTIONARY) == 0
            val g = (0 until max(info.suggestionsCount, 0)).map { info.getSuggestionAt(it) }
            cache[w] = Answer(bad, g)
            any = true
        }
        if (any) arrived()
    }

    fun close() { sessions.values.forEach { runCatching { it?.close() } }; sessions.clear() }
}
