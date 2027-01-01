@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package com.alenlvovich.triage.feature.remote

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.res.Configuration
import android.graphics.SurfaceTexture
import android.provider.MediaStore
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.Surface
import android.view.TextureView
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.statusBarsIgnoringVisibility
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.FilterNone
import androidx.compose.material.icons.filled.FlashOn
import androidx.compose.material.icons.filled.Fullscreen
import androidx.compose.material.icons.filled.FullscreenExit
import androidx.compose.material.icons.filled.Gesture
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardHide
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.Mouse
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.SignalCellularAlt
import androidx.compose.material.icons.filled.TextFields
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.ViewModule
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.ZoomOutMap
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.LinkEvent
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.sound.SoundPlayer
import com.alenlvovich.triage.ui.components.ProGate
import com.alenlvovich.triage.ui.nav.TabMemory
import com.alenlvovich.triage.ui.nav.tab
import com.alenlvovich.triage.ui.skin.Button
import com.alenlvovich.triage.ui.skin.Choice
import com.alenlvovich.triage.ui.skin.CircularProgressIndicator
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import com.alenlvovich.triage.ui.skin.HorizontalDivider
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.LocalDeck
import com.alenlvovich.triage.ui.skin.deckKey
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.rememberHeart
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

/** Requests that must finish after the screen is gone (screenStop, clipSync off). */
private val after = CoroutineScope(SupervisorJob() + Dispatchers.IO)

/** The Remote tab: the computer's screen, with touch, keyboard and mouse. Back goes to the tab you came from. */
@Composable
fun RemoteScreen(nav: NavHostController) {
    ProGate("Remote screen") {
        androidx.compose.runtime.DisposableEffect(Unit) { Core.theme.upright.value = true; onDispose { Core.theme.upright.value = false } }      // the computer's own colors
        // closing goes back to the tab you came from (the iPhone's `section = previous`)
        val exit = { nav.tab(TabMemory.beforeRemote) }
        androidx.activity.compose.BackHandler { exit() }
        RemoteDesktop(exit, openHeart = { nav.navigate("heart") }, staying = { nav.currentDestination?.route == com.alenlvovich.triage.ui.nav.Routes.REMOTE })
    }
}

/** A string or bool setting kept in Prefs, like the iPhone's @AppStorage. */
@Composable
private fun pref(key: String, default: String): MutableState<String> {
    val s = remember { mutableStateOf(Core.prefs.string(key) ?: default) }
    return remember {
        object : MutableState<String> by s {
            override var value: String
                get() = s.value
                set(v) { s.value = v; Core.prefs.put(key, v) }
        }
    }
}

@Composable
private fun prefBool(key: String, default: Boolean): MutableState<Boolean> {
    val s = remember { mutableStateOf(Core.prefs.bool(key, default)) }
    return remember {
        object : MutableState<Boolean> by s {
            override var value: Boolean
                get() = s.value
                set(v) { s.value = v; Core.prefs.putBool(key, v) }
        }
    }
}

private tailrec fun Context.activity(): Activity? = when (this) { is Activity -> this; is ContextWrapper -> baseContext.activity(); else -> null }

/** How many Remote screens are up: going full screen makes a new one, and the stream belongs to that one. */
private var remotesUp = 0

/** What a visit to Remote remembers while its screen is made again: turning the phone, or going in and out of full screen. */
private object Visit {
    val display = mutableStateOf<Int?>(null)
    val typing = mutableStateOf(false)
    val barKeys = mutableStateOf(false)
    val zoom = mutableStateOf(1.0)
    val appID = mutableStateOf<Int?>(null)
    val appRing = mutableStateOf<List<Int>>(emptyList())
    val modeBeforeApp = mutableStateOf<String?>(null)
    fun over() { display.value = null; typing.value = false; barKeys.value = false; zoom.value = 1.0; appID.value = null; appRing.value = emptyList(); modeBeforeApp.value = null }
}

/** [staying]: this is still the page on screen, so if it goes away it's only being made again (full screen, a new theme). */
@Composable
fun RemoteDesktop(exit: () -> Unit, openHeart: () -> Unit, staying: () -> Boolean = { false }) {
    val ctx = LocalContext.current
    val view = LocalView.current
    val density = LocalDensity.current
    val conf = LocalConfiguration.current
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboardManager.current
    val link by Core.links.active.collectAsState()
    val macName by link.macName.collectAsState()
    val platform by link.platform.collectAsState()
    val session by link.session.collectAsState()
    val pc = platform == "windows"
    val mac = if (pc) "PC" else "Mac"

    // What a finger on the screen picture does: "trackpad" (Cursor) or "touch" (Finger)
    var mode by pref("remote.mode", "trackpad")
    // Which keyboard comes up: "mac" (the full computer keyboard) or "iphone" (the phone's own, swipe typing)
    // a tall phone held upright starts on its own keyboard (bigger keys, swipe typing); the full one is a tap away
    var scanningPrompt by remember { mutableStateOf(false) }
    var replaceCode by remember { mutableStateOf<String?>(null) }
    fun tookPromptCode(code: String, force: Boolean) {
        val pcID = Core.links.active.value.macID ?: run { RemoteFrames.flash("Connect to the PC first"); return }
        when (val r = PromptKeys.take(code, pcID, force)) {
            PromptKeys.Taken.NotACode -> RemoteFrames.flash("That's not a Triage prompt code")
            is PromptKeys.Taken.OtherHelper -> replaceCode = code
            is PromptKeys.Taken.Added, is PromptKeys.Taken.Replaced -> {
                val pc = if (r is PromptKeys.Taken.Added) r.pc else (r as PromptKeys.Taken.Replaced).pc
                if (pc == RemoteFrames.promptPC && !RemoteFrames.sealedMode) { RemoteFrames.promptControl = true; if (RemoteFrames.sealedMode) RemoteFrames.blank() }
                PromptKeys.seal(emptyList(), pc)?.let { Core.repo.send("secureInput", buildJsonObject { put("b", it) }) }   // check in: the PC's setup screen closes
                RemoteFrames.flash("Scanned. The PC's setup screen closes once it hears from this phone.", 3.0)
            }
        }
    }
    var keyboard by pref("remote.keyboard", if (conf.screenWidthDp < 520 && conf.screenHeightDp > conf.screenWidthDp) "iphone" else "mac")
    var deckTab by pref("remote.deck", "both")
    var clipAuto by prefBool("remote.clipAuto", true)
    var compactFull by prefBool("remote.compactFull", false)
    var appFit by prefBool("remote.appFit", true)
    // the computer's sound: on, but not on cellular unless asked for, and the computer's own speakers left alone
    var soundOn by prefBool("sound.on", true)
    var soundCellular by prefBool("sound.cellular", false)
    var soundQuiet by prefBool("sound.quiet", false)
    var soundOK by remember { mutableStateOf(false) }          // this computer can send it
    var soundTold by remember { mutableStateOf("") }           // why not, said once
    val net by Core.net.state.collectAsState()
    val soundPlays = soundOn && (net.first || soundCellular)
    val plays by androidx.compose.runtime.rememberUpdatedState(soundPlays)
    val sensitivity = remember { Core.prefs.double("remote.sensitivity") ?: 1.6 }
    val edgePan = remember { Core.prefs.bool("remote.edgePan", true) }
    val fingers = remember { Core.prefs.string("remote.fingers")?.toDoubleOrNull()?.toInt() ?: 3 }
    RemoteFrames.smart = remember { Core.prefs.bool("remote.smartScroll", true) }

    var starting by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var noInput by remember { mutableStateOf(false) }
    var displays by remember { mutableStateOf<List<Display>>(emptyList()) }
    var display by Visit.display
    var mods by remember { mutableStateOf<Set<String>>(emptySet()) }
    var locked by remember { mutableStateOf<Set<String>>(emptySet()) }
    var typing by Visit.typing
    var barKeys by Visit.barKeys
    var showControls by remember { mutableStateOf(false) }
    var showApps by remember { mutableStateOf(false) }
    var showShortcuts by remember { mutableStateOf(false) }
    var showMenu by remember { mutableStateOf(false) }
    var chrome by remember { mutableStateOf(true) }
    var zoom by Visit.zoom
    var pan by remember { mutableStateOf(Pt(0.0, 0.0)) }
    var localCursor by remember { mutableStateOf(false) }
    var streamLink by remember { mutableStateOf<MacLink?>(null) }
    // App mode: one window of the computer's, filling the phone
    var appsOK by remember { mutableStateOf(false) }
    var appID by Visit.appID
    var appRing by Visit.appRing
    var showSwitcher by remember { mutableStateOf(false) }
    var modeBeforeApp by Visit.modeBeforeApp
    var viewSize by remember { mutableStateOf(Sz(0.0, 0.0)) }          // dp
    var sentSize by remember { mutableStateOf<Sz?>(null) }
    var startJob by remember { mutableStateOf<Job?>(null) }
    var fitJob by remember { mutableStateOf<Job?>(null) }
    val hardwareKeys = conf.keyboard == Configuration.KEYBOARD_QWERTY && conf.hardKeyboardHidden == Configuration.HARDKEYBOARDHIDDEN_NO

    // Half folded like a laptop (a horizontal hinge): the computer on the top half, keyboard and trackpad below.
    val hinge = rememberHorizontalHinge(remember(ctx) { ctx.activity() })
    var rootTop by remember { mutableFloatStateOf(0f) }
    // Open foldable, a tablet, a phone held sideways, or Full screen picked: the computer edge to edge.
    val regular = conf.screenWidthDp >= 600
    val compactHeight = conf.screenHeightDp < 480
    val fullScreen = hinge == null && (regular || compactHeight || compactFull || appID != null)
    // a phone held upright keeps the app around it: the computer's name on top, the tabs below. Otherwise it's all screen.
    val inShell = hinge == null && !fullScreen
    androidx.compose.runtime.SideEffect { com.alenlvovich.triage.ui.nav.ScreenBar.full = !inShell }
    DisposableEffect(Unit) { onDispose { if (!staying()) com.alenlvovich.triage.ui.nav.ScreenBar.full = false } }
    val p = com.alenlvovich.triage.ui.theme.Triage.palette
    val dark = com.alenlvovich.triage.ui.skin.Deck.dark(if (com.alenlvovich.triage.ui.theme.Readable.luminance(p.accent) < 0.08) Color.White else p.accent)
    val deck = if (inShell) LocalSkin.current.deck(p) else dark
    val demo = Core.links.onScreen.isDemo

    fun takeMods(): List<String> {
        val m = (mods + locked).toList()
        if (mods.isNotEmpty()) mods = emptySet()
        return m
    }
    fun send(events: List<JsonObject>) {
        // a Windows prompt is up and this phone holds the PC's prompt key: sealed for the PC's helper instead
        if (RemoteFrames.sealedMode) {
            // only while the helper's own picture is current; nothing goes out the ordinary way during the prompt
            val pc = RemoteFrames.promptPC
            val sealedBatch = if (RemoteFrames.sealedLive && pc != null) PromptKeys.seal(events, pc, RemoteFrames.sealedAt) else null
            if (sealedBatch == null) RemoteFrames.flash("Waiting for the PC's picture of the prompt")
            else Core.repo.send("secureInput", buildJsonObject { put("b", sealedBatch) })
            return
        }
        Core.repo.send("input", inputArgs(events))
    }
    fun sendKey(k: String, m: List<String>) = send(keyEvents(k, m))
    fun haptic(c: Int) { view.performHapticFeedback(c) }

    // MARK: Talking to the computer

    val paused = remember { booleanArrayOf(false) }
    /** Tells the computer whether to send its sound, and plays it. Safe to call as often as anything changes. */
    suspend fun syncSound() {
        val l = streamLink ?: return
        if (!soundOK || !plays) {
            SoundPlayer.stop()
            if (soundOK) runCatching { l.call("screenSound", args("on" to false)) }
            return
        }
        val d = runCatching { l.call("screenSound", args("on" to true, "quiet" to soundQuiet)) }.getOrNull() ?: return
        if (!plays || paused[0]) return
        val why = d["why"]?.jsonPrimitive?.contentOrNull.orEmpty()
        if (d["on"]?.jsonPrimitive?.booleanOrNull == true) {
            soundTold = ""
            SoundPlayer.start()
            if (soundQuiet && d["quiet"]?.jsonPrimitive?.booleanOrNull != true) RemoteFrames.flash("This computer's speakers can't be muted from here")
        } else if (why.isNotEmpty() && why != soundTold) { soundTold = why; RemoteFrames.flash(why) }
    }

    suspend fun start() {
        error = null
        starting = true
        RemoteFrames.reset()
        val l = Core.links.active.value
        if (streamLink != null && streamLink !== l) {          // another computer: its own windows
            appsOK = false; appID = null; appRing = emptyList(); sentSize = null
            modeBeforeApp?.let { mode = it; modeBeforeApp = null }
        }
        streamLink = l
        var p = StreamPrefs.of(Core.prefs.string("remote.quality"))
        if (l.viaInternet) p = p.away()
        RemoteFrames.needKeyframe = { l.send("keyframe") }
        val app = appID; val size = viewSize
        val a = streamArgs(p, RemoteFrames.codec, l.isPC, display,
            if (app != null && size.w > 0) AppView(app, appFit, size.w, size.h, density.density.toDouble()) else null)
        try {
            val d = l.call("screenStart", a)
            if (app != null) sentSize = size
            localCursor = d["localCursor"]?.jsonPrimitive?.booleanOrNull == true
            display = d["display"]?.jsonPrimitive?.intOrNull
            noInput = d["input"]?.jsonPrimitive?.booleanOrNull == false
            soundOK = d["sound"]?.jsonPrimitive?.booleanOrNull == true
            syncSound()
            runCatching { l.call("displays") }.getOrNull()?.let { displays = displays(it) }
            runCatching { l.call("clipSync", args("on" to true)) }
            // a computer that lists its windows gets App mode (older ones answer "Unknown request")
            if (!appsOK) runCatching { l.call("appWindows", args("watch" to (showSwitcher || appID != null))) }.getOrNull()?.let {
                RemoteFrames.takeWindows(it); appsOK = true
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            if (app != null) {
                // the window closed on the way: back to the whole screen, and the switcher to pick another
                appID = null; sentSize = null
                modeBeforeApp?.let { mode = it; modeBeforeApp = null }
                RemoteFrames.flash(e.message ?: "That window closed")
                starting = false
                showSwitcher = true
                start()
                return
            }
            error = e.message ?: "Couldn't start the screen"
        }
        starting = false
    }

    fun restart() { startJob?.cancel(); startJob = scope.launch { start() } }

    fun stop() {
        SoundPlayer.stop()
        val l = streamLink ?: Core.links.active.value
        after.launch {
            runCatching { l.call("screenStop") }
            runCatching { l.call("clipSync", args("on" to false)) }
        }
    }

    // in the background the picture pauses (no data spent on a screen nobody sees); back on screen it picks up
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(owner) {
        val o = androidx.lifecycle.LifecycleEventObserver { _, e ->
            when (e) {
                // turning the phone stops and starts the activity too: that's not leaving, and a stop sent now could
                // land after the new screen's start and end it
                androidx.lifecycle.Lifecycle.Event.ON_STOP -> if (ctx.activity()?.isChangingConfigurations != true) { paused[0] = true; startJob?.cancel(); stop() }
                androidx.lifecycle.Lifecycle.Event.ON_START -> if (paused[0]) { paused[0] = false; restart() }
                else -> {}
            }
        }
        owner.lifecycle.addObserver(o)
        onDispose { owner.lifecycle.removeObserver(o) }
    }

    fun pasteOnMac(s: String) {
        if (s.isEmpty()) return
        // a Windows prompt is up: typed in, sealed for the PC's helper (never through the PC's clipboard)
        if (RemoteFrames.sealedMode) { send(listOf(buildJsonObject { put("k", "text"); put("s", s) })); return }
        scope.launch {
            try { Core.repo.call("pasteOnMac", args("text" to s)); RemoteFrames.flash("Pasted on ${Core.links.computers.display(macName)}") }
            catch (e: CancellationException) { throw e }
            catch (e: Exception) { RemoteFrames.flash(e.message ?: "Couldn't paste") }
        }
    }
    fun pastePhone() = pasteOnMac(clipboard.getText()?.text ?: "")

    fun screenshot() {
        scope.launch {
            try {
                val d = Core.repo.call("screenshot")
                val png = d.s("png")?.let { android.util.Base64.decode(it, android.util.Base64.DEFAULT) } ?: return@launch
                val uri = withContext(Dispatchers.IO) {
                    val cv = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, "$macName ${System.currentTimeMillis()}.png")
                        put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                        put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Triage")
                    }
                    val r = ctx.contentResolver
                    r.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cv)?.also { u -> r.openOutputStream(u)?.use { it.write(png) } }
                } ?: return@launch
                ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }, null))
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { RemoteFrames.flash(e.message ?: "Couldn't take a screenshot") }
        }
    }

    // MARK: App mode

    val appName = appID?.let { id -> RemoteFrames.windows.firstOrNull { it.id == id }?.app }

    /** Once the layout has settled (going full screen, turning the phone), ask the computer for the window at this size. */
    fun fitSoon() {
        fitJob?.cancel()
        fitJob = scope.launch {
            delay(350)
            if (appID != null) restart()
        }
    }

    fun enterApp(id: Int) {
        // your Cursor or Finger choice stays as it is (it used to switch to Finger on its own)
        appID = id
        zoom = 1.0; pan = Pt(0.0, 0.0)
        chrome = false; barKeys = false; typing = false
        haptic(HapticFeedbackConstants.CLOCK_TICK)
        RemoteFrames.windows.firstOrNull { it.id == id }?.app?.let { RemoteFrames.flash(it, 0.9) }
        fitSoon()
    }

    fun leaveApp() {
        if (appID == null) return
        fitJob?.cancel()
        appID = null; sentSize = null
        modeBeforeApp?.let { mode = it; modeBeforeApp = null }
        zoom = 1.0; pan = Pt(0.0, 0.0)
        chrome = true
        restart()
    }

    fun pickApp(w: AppWin?) {
        if (w == null) { leaveApp(); return }
        appRing = pickRing(appRing, w.id)
        enterApp(w.id)
    }

    /** The bottom bar's swipe: the next (1) or previous (-1) open window. */
    fun swapApp(step: Int) {
        val r = swapRing(appRing, RemoteFrames.windows.map { it.id }, appID, step)
        if (r == null) {
            haptic(HapticFeedbackConstants.LONG_PRESS)
            RemoteFrames.flash("No other app open")
            return
        }
        appRing = r.first
        enterApp(r.second)
    }

    fun switchDisplay(id: Int) { display = id; restart() }

    /** Four-finger swipe on the picture: next or previous screen, with its name flashed so you know where you are. */
    fun nextDisplayStep(step: Int) {
        val next = nextDisplay(displays.map { it.id }, display, step)
        if (next == null) { RemoteFrames.flash("Only one display"); return }
        RemoteFrames.flash(displays.firstOrNull { it.id == next }?.name ?: "Display")
        switchDisplay(next)
    }

    // MARK: Lifecycle

    // the computer's screen, from the start; again on every reconnection (the stream ended with the old connection)
    // and when another connected computer is put on screen
    LaunchedEffect(link, session) {
        delay(80)          // opened straight into full screen, this one is replaced at once: the one that stays asks
        if (link.phase.value == Phase.Ready) restart()
    }
    DisposableEffect(Unit) {
        view.keepScreenOn = true
        remotesUp++
        onDispose {
            view.keepScreenOn = false
            startJob?.cancel(); fitJob?.cancel()
            remotesUp--
            if (staying() && ctx.activity()?.isChangingConfigurations != true) {
                // the new screen carries on, like when the phone turns: a stop sent now could land after its start. If there's no
                // new one after all, it's stopped then.
                val l = streamLink
                after.launch {
                    delay(2000)
                    if (withContext(Dispatchers.Main) { (remotesUp == 0).also { if (it) Visit.over() } }) { SoundPlayer.stop(); l?.let { runCatching { it.call("screenStop") }; runCatching { it.call("clipSync", args("on" to false)) } } }
                }
            } else if (ctx.activity()?.isChangingConfigurations != true) {       // rotating: the new screen carries on
                stop()
                modeBeforeApp?.let { Core.prefs.put("remote.mode", it) }
                RemoteFrames.reset()
                Visit.over()
            }
        }
    }
    // frames and pushes from the computer on screen
    LaunchedEffect(Unit) { withContext(Dispatchers.Default) { Core.repo.frames.collect { RemoteFrames.receive(it) } } }
    LaunchedEffect(Unit) {
        Core.repo.events.collect { e ->
            when (e) {
                is LinkEvent.Cursor -> if (!RemoteFrames.sealedMode) RemoteFrames.cursor = Pt(e.x, e.y)   // in a prompt the helper draws the pointer
                is LinkEvent.Ctx -> ScrollCtx.parse(e.body)?.let { RemoteFrames.context(it) }
                is LinkEvent.Windows -> RemoteFrames.takeWindows(e.body)
                is LinkEvent.AppGone -> RemoteFrames.appGone = e.id
                is LinkEvent.DesktopEnded -> RemoteFrames.ended = true
                is LinkEvent.Other -> if (e.t == "prompt") {
                    val active = e.body["active"]?.let { (it as? kotlinx.serialization.json.JsonPrimitive)?.content == "true" } == true
                    val said = if (active) (e.body["text"] as? kotlinx.serialization.json.JsonPrimitive)?.content else null
                    if (said != RemoteFrames.prompt) RemoteFrames.promptRead = false
                    RemoteFrames.prompt = said
                    fun str(k: String) = (e.body[k] as? kotlinx.serialization.json.JsonPrimitive)?.content
                    RemoteFrames.promptHelper = str("helper") == "true"
                    RemoteFrames.promptWhat = str("what")
                    val pcId = Core.links.active.value.macID         // the paired PC's own id, never one the message names
                    val wasSealed = RemoteFrames.sealedMode
                    RemoteFrames.promptPC = pcId
                    RemoteFrames.promptControl = str("control") == "true" || (RemoteFrames.promptHelper && pcId?.let(PromptKeys::has) == true)
                    if (RemoteFrames.sealedMode && !wasSealed) RemoteFrames.blank()
                    // set up for this PC: check in, so the PC knows which phone to seal the prompt's pictures for
                    if (RemoteFrames.prompt != null && RemoteFrames.promptControl && pcId != null)
                        PromptKeys.seal(emptyList(), pcId)?.let { Core.repo.send("secureInput", buildJsonObject { put("b", it) }) }
                } else if (e.t == "sframe") {
                    val b = (e.body["b"] as? kotlinx.serialization.json.JsonPrimitive)?.content
                    val pcId = RemoteFrames.promptPC
                    if (b != null && pcId != null && RemoteFrames.prompt != null)
                        withContext(Dispatchers.Default) { PromptKeys.open(b, pcId) }?.let { (at, f) -> RemoteFrames.sealedSeen(at); RemoteFrames.receive(f, sealed = true) }
                }
                is LinkEvent.Clipboard -> RemoteFrames.flash("Copied from ${Core.links.computers.display(Core.links.active.value.macName.value)}")
                else -> {}
            }
        }
    }
    LaunchedEffect(Unit) { snapshotFlow { RemoteFrames.ended }.collect { if (it) exit() } }
    // while a prompt this phone answers is up: check in (keeps the chain unbroken and the pictures coming), and blank
    // a picture that went stale
    LaunchedEffect(Unit) {
        while (true) {
            kotlinx.coroutines.delay(800)
            val pcId = RemoteFrames.promptPC
            if (RemoteFrames.sealedMode && pcId != null) {
                PromptKeys.seal(emptyList(), pcId)?.let { Core.repo.send("secureInput", buildJsonObject { put("b", it) }) }
                if (!RemoteFrames.sealedLive && (RemoteFrames.image != null || RemoteFrames.video)) RemoteFrames.blank()
            }
        }
    }
    LaunchedEffect(Unit) {
        snapshotFlow { RemoteFrames.appGone }.collect { gone ->
            if (gone == null) return@collect
            RemoteFrames.appGone = null
            if (gone != appID) return@collect
            haptic(HapticFeedbackConstants.LONG_PRESS)
            RemoteFrames.flash("That window closed")
            leaveApp()
            showSwitcher = true
        }
    }
    // the computer's window list stays fresh while the switcher is open or an app is shown
    val watching = showSwitcher || appID != null
    LaunchedEffect(watching) {
        if (appsOK) runCatching { Core.repo.call("appWindows", args("watch" to watching)) }.getOrNull()?.let { RemoteFrames.takeWindows(it) }
    }
    // turned the phone (or opened the foldable): the window is fitted again to the new shape
    LaunchedEffect(viewSize) { if (appID != null && viewSize != sentSize && viewSize.w > 0) fitSoon() }
    LaunchedEffect(appFit) { if (appID != null) fitSoon() }
    LaunchedEffect(soundPlays, soundQuiet) { syncSound() }
    LaunchedEffect(Unit) {
        snapshotFlow { deckTab }.drop(1).collect { tab -> if (tab == "trackpad") typing = false else if (keyboard == "iphone" && !fullScreen) typing = true }
    }
    LaunchedEffect(typing) { if (!typing && keyboard == "iphone" && fullScreen) barKeys = false }

    // full screen: no status or navigation bars; they come back with a swipe from the edge
    DisposableEffect(fullScreen) {
        val w = ctx.activity()?.window
        val c = w?.let { WindowCompat.getInsetsController(it, view) }
        if (!fullScreen) c?.show(WindowInsetsCompat.Type.systemBars())
        if (fullScreen && c != null) {
            c.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            c.hide(WindowInsetsCompat.Type.systemBars())
        }
        onDispose { if (!staying() || !fullScreen) c?.show(WindowInsetsCompat.Type.systemBars()) }
    }

    // MARK: Layout

    val reduceMotion = remember { runCatching { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false) }
    val armed = { takeMods() }

    @Composable
    fun Screen(modifier: Modifier) {
        BoxWithConstraints(modifier.background(Color.Black).clipToBounds()) {
            val box = Sz(constraints.maxWidth.toDouble(), constraints.maxHeight.toDouble())
            val img = RemoteFrames.image
            val src = RemoteFrames.videoSize ?: img?.let { Sz(it.width.toDouble(), it.height.toDouble()) } ?: Sz(16.0, 10.0)
            val fitted = Geo.fit(src, box)
            val z = zoom; val pn = pan
            Box(Modifier.fillMaxSize().graphicsLayer {
                scaleX = z.toFloat(); scaleY = z.toFloat(); translationX = pn.x.toFloat(); translationY = pn.y.toFloat()
                transformOrigin = TransformOrigin.Center
            }) {
                val fw = with(density) { fitted.w.toFloat().toDp() }; val fh = with(density) { fitted.h.toFloat().toDp() }
                val at = Modifier.offset { IntOffset(fitted.x.roundToInt(), fitted.y.roundToInt()) }.size(fw, fh)
                if (RemoteFrames.video) VideoView(at)
                else if (img != null) Image(img, null, at, contentScale = ContentScale.FillBounds)
                // Finger mode taps right where you touch, so there's no pointer to steer: don't draw one
                val c = RemoteFrames.cursor
                if (localCursor && mode != "touch" && c != null) {
                    val pt = max(9f, min(14f, (fitted.h / density.density * 0.024).toFloat()))
                    Canvas(at) {
                        val s = pt * density.density * 1.25f / z.toFloat()
                        val tip = Offset((c.x * size.width).toFloat(), (c.y * size.height).toFloat())
                        val path = Path().apply {
                            moveTo(tip.x, tip.y); lineTo(tip.x, tip.y + s); lineTo(tip.x + s * 0.28f, tip.y + s * 0.74f)
                            lineTo(tip.x + s * 0.48f, tip.y + s * 1.08f); lineTo(tip.x + s * 0.6f, tip.y + s * 1.02f)
                            lineTo(tip.x + s * 0.42f, tip.y + s * 0.7f); lineTo(tip.x + s * 0.74f, tip.y + s * 0.7f); close()
                        }
                        drawPath(path, Color.White)
                        drawPath(path, Color.Black, style = Stroke(width = 1.2f * density.density / z.toFloat()))
                    }
                }
            }
            val handler = rememberInput(density.density.toDouble())
            SideEffect {
                handler.mode = if (mode == "touch") InputMode.Touch else InputMode.Trackpad
                handler.sensitivity = sensitivity
                handler.mods = armed
                handler.send = { send(it) }
                handler.normalize = { x, y -> Geo.normalize(Pt(x, y), box, fitted, zoom, pan) }
                handler.onPinch = { scale, tx, ty, _ ->
                    val (nz, np) = Geo.pinch(zoom, pan, scale, tx, ty); zoom = nz; pan = np
                }
                handler.onDisplaySwipe = { nextDisplayStep(it) }
                handler.fingers = { fingers }
                handler.smartScroll = { RemoteFrames.smart && RemoteFrames.scrollCtx?.scrollable == true }
                handler.reduceMotion = { reduceMotion }
                handler.tick = { haptic(HapticFeedbackConstants.KEYBOARD_TAP) }
                handler.thunk = { haptic(HapticFeedbackConstants.CONTEXT_CLICK) }
            }
            InputSurface(handler, inputFrames.value, Modifier.fillMaxSize().systemGestureExclusion())
            // Zoomed in? The view follows the pointer: nudge it toward an edge and the picture scrolls to keep it in sight.
            LaunchedEffect(box, fitted) {
                snapshotFlow { RemoteFrames.cursor }.collect { c ->
                    if (c != null && zoom > 1.01 && edgePan) Geo.follow(c, fitted, box, zoom, pan)?.let { pan = it }
                }
            }
        }
    }

    @Composable
    fun Trackpad(modifier: Modifier) {
        val handler = rememberInput(density.density.toDouble())
        SideEffect {
            handler.mode = InputMode.Trackpad
            handler.sensitivity = sensitivity
            handler.mods = armed
            handler.send = { send(it) }
            handler.normalize = { _, _ -> null }
            handler.onPinch = null
            handler.onDisplaySwipe = null
            handler.fingers = { fingers }
            handler.reduceMotion = { reduceMotion }
            handler.tick = { haptic(HapticFeedbackConstants.KEYBOARD_TAP) }
            handler.thunk = { haptic(HapticFeedbackConstants.CONTEXT_CLICK) }
        }
        Box(modifier, contentAlignment = Alignment.Center) {
            val d = LocalDeck.current; val shape = RoundedCornerShape(d.radius.dp)
            Box(Modifier.matchParentSize().let { m -> d.well?.let { w -> m.drawBehind { w() } } ?: m.background(d.pad, shape).border(1.dp, d.padEdge, shape) })
            Text("Slide to move. Tap to click.\nTwo fingers scroll, or tap for a right-click.", Modifier.padding(horizontal = 12.dp), color = d.dim, style = d.word(14f), textAlign = TextAlign.Center)
            InputSurface(handler, inputFrames.value, Modifier.matchParentSize().semantics { contentDescription = "Trackpad" })
        }
    }

    @Composable
    fun Keys(modifier: Modifier) {
        MacKeyboard(pc, mods, locked, { a, b -> mods = a; locked = b }, { k, m -> sendKey(k, m) }, { t -> send(listOf(Ev.text(t))) }, modifier)
    }

    fun pickPointer(m: String) {
        mode = m
        RemoteFrames.flash(if (m == "touch") "Finger: tap where you want to click" else "Cursor: slide to move the pointer, tap to click", 1.0)
    }

    @Composable
    fun PointerSwitch(titles: Boolean) = Segments("Pointer", listOf(
        SegOption("trackpad", Icons.Filled.Mouse, "Cursor", hint = "Your finger moves the pointer; a tap clicks where the pointer is"),
        SegOption("touch", Icons.Filled.TouchApp, "Finger", hint = "Tap right where you want to click; drag to drag"),
    ), mode, titles) { pickPointer(it) }

    fun pickKeyboard(k: String) {
        keyboard = k
        RemoteFrames.flash(if (k == "iphone") "Phone keyboard: swipe typing and autocorrect" else "$mac keyboard: every key, F-row, and modifiers", 1.0)
        // the one that was up goes away and the other comes up right now
        if (fullScreen) barKeys = true else if (deckTab == "trackpad") deckTab = "both"
        typing = k == "iphone"
    }

    @Composable
    fun KeyboardSwitch(titles: Boolean) = Segments("Keyboard", listOf(
        SegOption("mac", Icons.Filled.Keyboard, mac, spoken = "$mac keyboard", hint = "Every key, with the F-row, and modifiers"),
        SegOption("iphone", Icons.Filled.TextFields, "Phone", spoken = "Phone keyboard", hint = "Swipe typing and autocorrect"),
    ), keyboard, titles) { pickKeyboard(it) }

    @Composable
    fun Switches(titles: Boolean) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { PointerSwitch(titles); KeyboardSwitch(titles) }

    val remoteHelp = "Cursor or Finger: with Cursor, sliding on the screen picture moves the pointer and a tap clicks where it is. With Finger, tap right where you want to click, and drag to drag. " +
        "The trackpad below always works like a trackpad: tap clicks, two-finger tap right-clicks, two fingers scroll, three (or four) fingers swipe for Mission Control and Spaces. " +
        "$mac or phone keyboard: the $mac keyboard has every key, the F-row, and modifiers (tap a modifier once for the next key, twice to lock). The phone keyboard has swipe typing and autocorrect. A hardware keyboard works with either. " +
        "Shortcuts, Apps, and Paste (your phone's clipboard, pasted on the $mac) sit next to them."

    @Composable
    fun Tools() = Row(verticalAlignment = Alignment.CenterVertically) {
        HelpTip(remoteHelp)
        Box {
            IconBox(Icons.Filled.FlashOn, "Shortcuts") { showShortcuts = true }
            if (showShortcuts) Bubble({ showShortcuts = false }) {
                ShortcutGrid { s -> haptic(HapticFeedbackConstants.KEYBOARD_TAP); send(listOf(Ev.key(s.key, s.mods))); showShortcuts = false }
            }
        }
        IconBox(if (appsOK) Icons.Outlined.Layers else Icons.Filled.Apps, "Apps") { if (appsOK) showSwitcher = true else showApps = true }
        IconBox(Icons.Filled.ContentPaste, "Paste") { pastePhone() }
        IconBox(Icons.AutoMirrored.Filled.VolumeUp, "Volume") { showControls = true }
    }

    /** Under More: what you set once, or use now and then. */
    @Composable
    fun MoreItems(close: () -> Unit) {
        @Composable
        fun choice(t: String, icon: ImageVector, on: Boolean, pick: () -> Unit) =
            DropdownMenuItem(text = { Text(t) }, leadingIcon = { Icon(icon, null) }, trailingIcon = { if (on) Icon(Icons.Filled.Check, "On") }, onClick = { close(); pick() })
        choice("Cursor: slide to move it", Icons.Filled.Mouse, mode != "touch") { pickPointer("trackpad") }
        choice("Finger: tap where you want", Icons.Filled.TouchApp, mode == "touch") { pickPointer("touch") }
        HorizontalDivider()
        choice("$mac keyboard", Icons.Filled.Keyboard, keyboard != "iphone") { pickKeyboard("mac") }
        choice("Phone keyboard", Icons.Filled.TextFields, keyboard == "iphone") { pickKeyboard("iphone") }
        HorizontalDivider()
        choice("Shortcuts", Icons.Filled.FlashOn, false) { showShortcuts = true }
        choice("Volume and sleep", Icons.AutoMirrored.Filled.VolumeUp, false) { showControls = true }
    }

    /** Sound, displays, and the picture itself. */
    @Composable
    fun OptionItems(close: () -> Unit) {
        // in the shell there's no bar over the picture for the sound, so it's here too
        if (inShell && soundOK) DropdownMenuItem(text = { Text("Hear the computer") }, leadingIcon = { Icon(Icons.AutoMirrored.Filled.VolumeUp, null) }, trailingIcon = { if (soundPlays) Icon(Icons.Filled.Check, "On") },
            onClick = { if (soundPlays) soundOn = false else { soundOn = true; if (!net.first) soundCellular = true } })
        if (soundOK) {
            DropdownMenuItem(text = { Text("Turn off the $mac's speakers while I listen") }, leadingIcon = { Icon(Icons.AutoMirrored.Filled.VolumeOff, null) },
                trailingIcon = { if (soundQuiet) Icon(Icons.Filled.Check, null) }, onClick = { soundQuiet = !soundQuiet })
            DropdownMenuItem(text = { Text("Sound on cellular too") }, leadingIcon = { Icon(Icons.Filled.SignalCellularAlt, null) },
                trailingIcon = { if (soundCellular) Icon(Icons.Filled.Check, null) }, onClick = { soundCellular = !soundCellular })
            HorizontalDivider()
        }
        if (displays.size > 1) {
            for (d in displays) DropdownMenuItem(text = { Text(d.name) }, leadingIcon = { if ((display ?: 0) == d.id) Icon(Icons.Filled.Check, null) else Icon(Icons.Filled.DesktopWindows, null) },
                onClick = { close(); switchDisplay(d.id) })
            HorizontalDivider()
        }
        if (appID != null) DropdownMenuItem(text = { Text("All screen") }, leadingIcon = { Icon(Icons.Filled.FilterNone, null) }, onClick = { close(); leaveApp() })
        if (appsOK) DropdownMenuItem(text = { Text("Fit app to phone") }, leadingIcon = { Icon(Icons.Filled.PhoneAndroid, null) },
            trailingIcon = { if (appFit) Icon(Icons.Filled.Check, null) }, onClick = { appFit = !appFit })
        if (pc) DropdownMenuItem(text = { Text("Answer Windows prompts from this phone…") }, leadingIcon = { Icon(Icons.Filled.Lock, null) },
            onClick = { close(); scanningPrompt = true })
        DropdownMenuItem(text = { Text("Reset Zoom") }, leadingIcon = { Icon(Icons.Filled.ZoomOutMap, null) }, onClick = { close(); zoom = 1.0; pan = Pt(0.0, 0.0) })
        DropdownMenuItem(text = { Text("Screenshot to phone") }, leadingIcon = { Icon(Icons.Filled.CameraAlt, null) }, onClick = { close(); screenshot() })
        DropdownMenuItem(text = { Text("Copy from $mac to phone automatically") }, leadingIcon = { Icon(Icons.Filled.ContentPaste, null) },
            trailingIcon = { if (clipAuto) Icon(Icons.Filled.Check, null) }, onClick = { clipAuto = !clipAuto })
    }

    /** A phone's one row: Apps, Paste, and the rest under More. */
    @Composable
    fun More() = Row(verticalAlignment = Alignment.CenterVertically) {
        var open by remember { mutableStateOf(false) }
        IconBox(if (appsOK) Icons.Outlined.Layers else Icons.Filled.Apps, "Apps") { if (appsOK) showSwitcher = true else showApps = true }
        IconBox(Icons.Filled.ContentPaste, "Paste") { pastePhone() }
        Box {
            IconBox(Icons.Filled.MoreHoriz, "More") { open = true }
            DropdownMenu(open, { open = false }) { MoreItems { open = false } }
            if (showShortcuts) Bubble({ showShortcuts = false }) {
                ShortcutGrid { s -> haptic(HapticFeedbackConstants.KEYBOARD_TAP); send(listOf(Ev.key(s.key, s.mods))); showShortcuts = false }
            }
        }
    }

    @Composable
    fun DeckTabs() = Segments("Layout", listOf(
        SegOption("both", Icons.Filled.LaptopMac, "Both", spoken = "Keyboard and trackpad"),
        SegOption("trackpad", Icons.Filled.Gesture, "Trackpad"),
        SegOption("keys", Icons.Filled.ViewModule, "Keys", spoken = "Keyboard only"),
    ), deckTab, icons = false) { deckTab = it }

    /** Where the keyboard goes when the phone keyboard is picked but put away: one tap brings it back. */
    @Composable
    fun PhoneKeyboardButton(modifier: Modifier) = Row(
        modifier.fillMaxWidth().heightIn(min = 44.dp).deckKey(LocalDeck.current).clickable { typing = true },
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.TextFields, null, tint = LocalDeck.current.ink); Spacer(Modifier.width(8.dp))
        Text("Type with the phone keyboard", color = LocalDeck.current.ink, style = LocalDeck.current.word(15f, FontWeight.SemiBold))
    }

    @Composable
    fun ClickButton(title: String, b: String, modifier: Modifier) = Box(
        modifier.fillMaxHeight().deckKey(LocalDeck.current)
            .clickable { haptic(HapticFeedbackConstants.KEYBOARD_TAP); send(listOf(Ev.click(b, takeMods()))) },
        contentAlignment = Alignment.Center,
    ) { Text(title, color = LocalDeck.current.ink, style = LocalDeck.current.word(15f, FontWeight.SemiBold)) }

    /** The keys a phone's own keyboard doesn't have, in one row over the shell. */
    @Composable
    fun QuickKeys() = Row(Modifier.fillMaxWidth().height(46.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        val d = LocalDeck.current
        val keys = listOf("esc" to "escape", "tab" to "tab") + (if (pc) listOf("ctrl" to "+ctrl", "win" to "+win", "alt" to "+opt") else listOf("ctrl" to "+ctrl", "opt" to "+opt", "cmd" to "+cmd")) + listOf("←" to "left", "→" to "right")
        for ((label, k) in keys) {
            val mod = k.takeIf { it.startsWith("+") }?.drop(1)
            val on = mod != null && (mod in mods || mod in locked)
            Box(Modifier.weight(1f).fillMaxHeight().deckKey(d, on).clickable(role = androidx.compose.ui.semantics.Role.Button) {
                haptic(HapticFeedbackConstants.KEYBOARD_TAP)
                if (mod != null) { val (a, b) = KeyLayout.tapMod(mod, mods, locked); mods = a; locked = b } else sendKey(k, takeMods())
            }.semantics { contentDescription = when (label) { "←" -> "Left arrow"; "→" -> "Right arrow"; else -> label }; if (mod != null) selected = on }, contentAlignment = Alignment.Center) {
                Text(label, color = if (on) d.onLit else d.ink, style = d.word(15f), maxLines = 1, softWrap = false)
            }
        }
    }

    /** Under the picture on a phone held upright, inside the shell: which half you want, then the keys and the pad. */
    @Composable
    fun ShellDeck(modifier: Modifier) = Column(modifier.padding(horizontal = 16.dp).padding(bottom = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Choice(listOf("both" to "Both", "trackpad" to "Trackpad", "keys" to "Keys"), deckTab) { deckTab = it }
        when (deckTab) {
            "keys" -> if (keyboard == "iphone") {
                if (!typing) { PhoneKeyboardButton(Modifier.weight(1f)); QuickKeys() }
            } else Keys(Modifier.fillMaxWidth().weight(1f))
            "trackpad" -> {
                Trackpad(Modifier.fillMaxWidth().weight(1f))
                Row(Modifier.fillMaxWidth().height(48.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    ClickButton("Click", "left", Modifier.weight(1f)); ClickButton("Right-click", "right", Modifier.weight(1f))
                }
            }
            else -> { Trackpad(Modifier.fillMaxWidth().weight(1f)); if (!typing) QuickKeys() }
        }
        if (!typing) com.alenlvovich.triage.ui.components.Handed { Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton({ if (appsOK) showSwitcher = true else showApps = true }, Modifier.weight(1f)) { Text("Apps") }
            OutlinedButton({ pastePhone() }, Modifier.weight(1f)) { Text("Paste") }
            Box(Modifier.weight(1f)) {
                var open by remember { mutableStateOf(false) }
                OutlinedButton({ open = true }, Modifier.fillMaxWidth()) { Text("More") }
                DropdownMenu(open, { open = false }) { MoreItems { open = false }; HorizontalDivider(); OptionItems { open = false } }
                if (showShortcuts) Bubble({ showShortcuts = false }) {
                    CompositionLocalProvider(LocalDeck provides dark) { ShortcutGrid { s -> haptic(HapticFeedbackConstants.KEYBOARD_TAP); send(listOf(Ev.key(s.key, s.mods))); showShortcuts = false } }
                }
            }
        } }
        SwipeTyper(typing, { typing = it }, { send(it) }, armed, mac, pc) { keyboard = "mac"; typing = false; deckTab = "keys" }
    }

    /** The bottom half, laptop-style: keyboard over trackpad, or either one on its own. */
    @Composable
    fun Deck(modifier: Modifier) = Column(modifier.background(Color(0xFF121212)).navigationBarsPadding().imePadding().padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        com.alenlvovich.triage.ui.components.Handed { BoxWithConstraints(Modifier.fillMaxWidth()) {
            val bw = maxWidth
            if (bw > 620.dp) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                DeckTabs(); Switches(true); Spacer(Modifier.weight(1f)); Tools()
            } else Row(verticalAlignment = Alignment.CenterVertically) { DeckTabs(); Spacer(Modifier.weight(1f)); More() }
        } }
        when (deckTab) {
            "keys" -> if (keyboard == "iphone") {
                if (typing) Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                    Text("Type or swipe below. It goes straight to the $mac.", color = LocalDeck.current.dim, fontSize = 13.sp)
                } else PhoneKeyboardButton(Modifier.weight(1f))
            } else Keys(Modifier.fillMaxWidth().weight(1f))
            "trackpad" -> {
                Trackpad(Modifier.fillMaxWidth().weight(1f))
                Row(Modifier.fillMaxWidth().height(44.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    ClickButton("Click", "left", Modifier.weight(1f)); ClickButton("Right-click", "right", Modifier.weight(1f))
                }
            }
            else -> if (keyboard == "iphone") {
                // the phone keyboard slides up from the bottom: the trackpad gets the room above it
                Trackpad(Modifier.fillMaxWidth().weight(1f))
                if (!typing) PhoneKeyboardButton(Modifier.height(44.dp))
            } else BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                val kh = maxHeight * 0.62f
                val side = maxWidth * 0.18f
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Keys(Modifier.fillMaxWidth().height(kh))
                    Trackpad(Modifier.padding(horizontal = side).fillMaxWidth().weight(1f))    // centered, like a MacBook's
                }
            }
        }
        SwipeTyper(typing, { typing = it }, { send(it) }, armed, mac, pc) { keyboard = "mac"; typing = false; if (fullScreen) barKeys = true else if (deckTab == "trackpad") deckTab = "both" }
    }

    @Composable
    fun BarButton(icon: ImageVector, label: String, spoken: String = label, action: () -> Unit) = Column(
        Modifier.sizeIn(minWidth = 54.dp, minHeight = 46.dp).clickable(onClick = action).semantics { contentDescription = spoken },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
    ) {
        PlainIcon(icon, Modifier.size(20.dp))
        Text(label, color = Color.White, fontSize = 11.sp, maxLines = 1)
    }

    @Composable
    fun BarActions() = Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        BarButton(if (barKeys) Icons.Filled.KeyboardHide else if (keyboard == "iphone") Icons.Filled.TextFields else Icons.Filled.Keyboard,
            if (barKeys) "Hide keys" else "Keys",
            if (barKeys) "Hide keyboard" else if (keyboard == "iphone") "Show phone keyboard" else "Show $mac keyboard") {
            barKeys = !barKeys
            typing = barKeys && keyboard == "iphone"
        }
        BarButton(Icons.Filled.TouchApp, "Click") { send(listOf(Ev.click("left", takeMods()))) }
        BarButton(Icons.Filled.MoreHoriz, "Right", "Right-click") { send(listOf(Ev.click("right", takeMods()))) }
        BarButton(if (appsOK) Icons.Outlined.Layers else Icons.Filled.Apps, "Apps") { if (appsOK) showSwitcher = true else showApps = true }
        BarButton(Icons.Filled.ContentPaste, "Paste") { pastePhone() }
        BarButton(Icons.Filled.KeyboardArrowDown, "Hide", "Hide controls") { chrome = false }
    }

    /** Full screen: a slim dock that hides away. */
    @Composable
    fun FloatingBar(modifier: Modifier) = Column(
        modifier.widthIn(max = 680.dp).background(Color(0xE61C1C1E), RoundedCornerShape(24.dp)).padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (barKeys && keyboard == "mac") Keys(Modifier.widthIn(max = 620.dp).fillMaxWidth().height(if (regular) 250.dp else 210.dp))
        BoxWithConstraints {
            val bw = maxWidth
            if (bw > 640.dp) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { Switches(true); BarActions() }
            else Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.horizontalScroll(rememberScrollState())) { Switches(bw > 360.dp) }
                Row(Modifier.horizontalScroll(rememberScrollState())) { BarActions() }
            }
        }
        SwipeTyper(typing, { typing = it }, { send(it) }, armed, mac, pc) { keyboard = "mac"; typing = false; if (fullScreen) barKeys = true else if (deckTab == "trackpad") deckTab = "both" }
    }

    /** App mode's home bar: swipe up for the open apps, sideways to swap between them, tap for the controls. */
    @Composable
    fun AppEdgeBar(modifier: Modifier) {
        var drag by remember { mutableStateOf(Offset.Zero) }
        Box(
            modifier.fillMaxWidth().height(38.dp).systemGestureExclusion()
                .pointerInput(Unit) {
                    detectDragGestures(onDragStart = { drag = Offset.Zero }, onDragEnd = {
                        val dx = drag.x / density.density; val dy = drag.y / density.density
                        if (dy < -24 && abs(dy) > abs(dx)) showSwitcher = true
                        else if (abs(dx) > 40) swapApp(if (dx > 0) 1 else -1)
                    }) { c, d -> c.consume(); drag += d }
                }
                .pointerInput(Unit) { detectTapGestures { chrome = true } }
                .semantics { contentDescription = "App bar. Swipe up for open apps, sideways to swap apps, tap for controls" },
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.width(134.dp).height(5.dp).background(Color.White.copy(alpha = 0.6f), CircleShape))
        }
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
    @Composable
    fun TopBar(laptop: Boolean = false) = Row(
        // below the clock and the camera even while they're hidden: Android keeps touches up there for itself
        Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.statusBarsIgnoringVisibility).padding(horizontal = 12.dp).padding(top = 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        RoundButton(Icons.Filled.Close, "Close remote") { exit() }
        // more than one computer connected: flip the screen between them
        ComputerStrip(Modifier.weight(1f), tight = laptop)
        if (appsOK && !laptop) RoundButton(if (appID == null) Icons.Outlined.Layers else Icons.Filled.Layers, "Open apps") { showSwitcher = true }
        if (!regular && !compactHeight && appID == null) {
            RoundButton(if (compactFull) Icons.Filled.FullscreenExit else Icons.Filled.Fullscreen, if (compactFull) "Keyboard and trackpad" else "Full screen") {
                compactFull = !compactFull; chrome = true
            }
        }
        if (soundOK) RoundButton(if (soundPlays) Icons.AutoMirrored.Filled.VolumeUp else Icons.AutoMirrored.Filled.VolumeOff, if (soundPlays) "Mute the computer's sound on this phone" else "Hear the computer") {
            if (soundPlays) soundOn = false else { soundOn = true; if (!net.first) soundCellular = true }
        }
        Box {
            RoundButton(Icons.Filled.Tune, "Remote options") { showMenu = true }
            DropdownMenu(showMenu, { showMenu = false }) {
                OptionItems { showMenu = false }
            }
        }
    }

    CompositionLocalProvider(LocalDeck provides deck) { BoxWithConstraints(Modifier.fillMaxSize().background(if (inShell) deck.bg else Color.Black).onGloballyPositioned { rootTop = it.positionInWindow().y }) {
        val vs = Sz(maxWidth.value.toDouble(), maxHeight.value.toDouble())
        val maxWidth0 = maxWidth; val maxHeight0 = maxHeight
        SideEffect { if (vs != viewSize) viewSize = vs }
        val fold = Hinge.local(hinge, rootTop, constraints.maxHeight.toFloat())
        if (fold != null) {
            // half folded: the picture down to the hinge, the hinge left black, the deck on the bottom half
            Column(Modifier.fillMaxSize()) {
                // the controls in a strip of their own, so nothing covers the picture
                Column(Modifier.fillMaxWidth().height(with(density) { fold.first.toDp() })) {
                    TopBar(laptop = true)
                    Spacer(Modifier.height(4.dp))
                    Screen(Modifier.fillMaxWidth().weight(1f))
                }
                Spacer(Modifier.fillMaxWidth().height(with(density) { (fold.second - fold.first).toDp() }))
                Deck(Modifier.fillMaxWidth().weight(1f))
            }
        } else if (fullScreen) {
            // the whole display is the computer. Controls float and fade away.
            Box(Modifier.fillMaxSize()) {
                Screen(Modifier.fillMaxSize())
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
                    AnimatedVisibility(chrome, enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
                        Box(Modifier.fillMaxWidth().navigationBarsPadding().imePadding().padding(horizontal = 8.dp).padding(bottom = 12.dp), contentAlignment = Alignment.BottomCenter) { FloatingBar(Modifier) }
                    }
                    if (!chrome) {
                        if (appID != null) AppEdgeBar(Modifier.padding(bottom = 4.dp))
                        else Box(Modifier.sizeIn(minHeight = 44.dp).clickable { chrome = true }.padding(horizontal = 14.dp).semantics { contentDescription = "Show controls" },
                            contentAlignment = Alignment.Center) {
                            Box(Modifier.width(64.dp).height(6.dp).background(Color.White.copy(alpha = 0.35f), CircleShape))
                        }
                    }
                }
            }
        } else {
            // a phone held upright: the picture, the pulse, and the controls, with the app's own bars around them
            Column(Modifier.fillMaxSize().background(deck.bg)) {
                val keysOnly = typing && deckTab == "keys" && keyboard == "iphone"        // no pad to draw: the picture gets its room
                Box(Modifier.fillMaxWidth().let { if (keysOnly) it.weight(1f) else it.height(minOf(maxWidth0 * 0.64f, maxHeight0 * 0.42f)) }) {
                    if (demo) SamplePicture(Modifier.fillMaxSize()) else Screen(Modifier.fillMaxSize())
                    Box(Modifier.align(Alignment.BottomEnd).padding(8.dp)) { RoundButton(Icons.Filled.Fullscreen, "Full screen") { compactFull = true; chrome = true } }
                }
                val heart = rememberHeart()
                if (!typing) LocalSkin.current.Strip(heart, Modifier, openHeart) else Spacer(Modifier.height(8.dp))
                ShellDeck(Modifier.fillMaxWidth().let { if (keysOnly) it else it.weight(1f) })
            }
        }
        // the top bar; hidden in full screen without controls, it mustn't eat taps meant for the computer
        if (fold == null && fullScreen && chrome) Box(Modifier.align(Alignment.TopCenter)) { TopBar() }
        // the flash note
        RemoteFrames.note?.let { n ->
            Text(n, Modifier.align(Alignment.TopCenter).let { if (inShell) it.padding(top = 10.dp) else it.statusBarsPadding().padding(top = 56.dp) }
                .background(Color(0xCC2C2C2E), RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 8.dp),
                color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
        RemoteFrames.prompt?.takeIf { !RemoteFrames.promptRead }?.let { p ->
            var slid by remember(p) { mutableStateOf(0f) }
            val what = "Windows is asking for approval or a sign-in"
            Row(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(start = 14.dp, end = 14.dp, bottom = 120.dp)
                .graphicsLayer { translationX = slid; alpha = 1f - (kotlin.math.abs(slid) / 900f).coerceAtMost(0.6f) }
                .pointerInput(p) {
                    detectHorizontalDragGestures(onDragEnd = { if (kotlin.math.abs(slid) > 60.dp.toPx()) RemoteFrames.promptRead = true else slid = 0f }, onDragCancel = { slid = 0f }) { c, d -> c.consume(); slid += d }
                }
                .background(Color(0xE62C2C2E), RoundedCornerShape(14.dp)).padding(12.dp),
                horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(10.dp)) {
                Text(if (RemoteFrames.sealedLive) "🔓" else "🛡", fontSize = 15.sp)
                Column(Modifier.weight(1f, fill = false), verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
                    Text(when {
                        RemoteFrames.promptControl && RemoteFrames.sealedLive -> "$what. You can answer it from here. This picture comes straight from Windows' approval screen."
                        RemoteFrames.promptControl -> "$what. Waiting for the PC's own picture of it…"
                        RemoteFrames.promptHelper -> "$what. Answer it at the PC for now. To answer prompts from this phone next time, set it up once: on the PC, open Triage → Settings → Windows prompts → Set up, then on this phone open the screen menu → Answer Windows prompts and scan the code."
                        else -> p
                    }, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
                Box(Modifier.size(44.dp).offset(x = 12.dp, y = (-12).dp).clickable(onClickLabel = "Dismiss") { RemoteFrames.promptRead = true }.semantics { contentDescription = "Dismiss" }, contentAlignment = Alignment.Center) {
                    Icon(Icons.Filled.Close, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(18.dp))
                }
            }
        }
        if (scanningPrompt) com.alenlvovich.triage.ui.connect.PairScanner(onFound = { code ->
            scanningPrompt = false
            tookPromptCode(code, false)
        }, onCancel = { scanningPrompt = false })
        replaceCode?.let { c ->
            com.alenlvovich.triage.ui.skin.AlertDialog(onDismissRequest = { replaceCode = null },
                title = { Text("This code is from a different setup") },
                text = { Text("This phone already answers prompts on this PC with a different code. Only use the new one if you reinstalled Triage or Windows on the PC. A program on the PC could show a fake setup screen to get your passwords.") },
                confirmButton = { com.alenlvovich.triage.ui.skin.TextButton(onClick = { replaceCode = null; tookPromptCode(c, true) }) { Text("Use the new code") } },
                dismissButton = { com.alenlvovich.triage.ui.skin.TextButton(onClick = { replaceCode = null }) { Text("Cancel") } })
        }
        Status(Modifier.align(if (inShell) Alignment.TopCenter else Alignment.Center).padding(top = if (inShell) 24.dp else 0.dp), if (demo && inShell) null else error, !(demo && inShell) && starting && RemoteFrames.image == null && !RemoteFrames.video, noInput, demo && !inShell,
            appName?.let { "Bringing up $it…" } ?: "Connecting to ${Core.links.computers.display(macName)}'s screen…", mac, { restart() }, exit)
        // a hardware keyboard types into the computer whichever keyboard is picked
        if (hardwareKeys) KeyCapture(!typing && !showApps, { send(it) }, armed)
    } }

    if (showControls) com.alenlvovich.triage.ui.skin.ModalBottomSheet(onDismissRequest = { showControls = false }) {
        Column(Modifier.padding(start = 20.dp, end = 20.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(macName, style = androidx.compose.material3.MaterialTheme.typography.titleLarge, color = com.alenlvovich.triage.ui.theme.Triage.palette.text)
            com.alenlvovich.triage.ui.nav.ComputerControls(com.alenlvovich.triage.core.Core.links.active.collectAsState().value) { showControls = false }
        }
    }
    if (showApps) AppSwitcher(macName, mac) { showApps = false }
    if (showSwitcher) WindowSwitcher(appID, macName, mac, pick = { pickApp(it) }, launch = {
        showSwitcher = false
        scope.launch { delay(450); showApps = true }
    }, dismiss = { showSwitcher = false })
}

/** Scroll frames for every input surface: on while any of them is scrolling or gliding. */
private val inputFrames = mutableStateOf(false)
private var framesWanted = 0

@Composable
private fun rememberInput(dp: Double): InputHandler {
    var mine by remember { mutableStateOf(false) }
    val h = remember(dp) {
        InputHandler(dp) { want ->
            if (want != mine) { mine = want; framesWanted += if (want) 1 else -1; inputFrames.value = framesWanted > 0 }
        }
    }
    DisposableEffect(h) { onDispose { if (mine) { mine = false; framesWanted -= 1; inputFrames.value = framesWanted > 0 } } }
    return h
}

@Composable
private fun RoundButton(icon: ImageVector, label: String, action: () -> Unit) = Box(
    Modifier.size(44.dp).background(Color(0x993A3A3C), CircleShape).clickable(onClick = action).semantics { contentDescription = label },
    contentAlignment = Alignment.Center,
) { PlainIcon(icon) }

/** White on the black screen in every theme: a theme's own colored icons can disappear there. */
@Composable
private fun PlainIcon(icon: ImageVector, modifier: Modifier = Modifier) = androidx.compose.material3.Icon(icon, null, modifier, tint = Color.White)

/** The dark card's second button, readable in every theme. */
@Composable
private fun PlainButton(label: String, action: () -> Unit) = Box(
    Modifier.sizeIn(minWidth = 72.dp, minHeight = 48.dp).border(1.dp, Color.White.copy(alpha = 0.5f), CircleShape).clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = action).padding(horizontal = 18.dp),
    contentAlignment = Alignment.Center,
) { Text(label, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold) }

/** An icon with its word under it: nobody should have to guess what one does. */
@Composable
private fun IconBox(icon: ImageVector, label: String, action: () -> Unit) = Column(
    Modifier.sizeIn(minWidth = 52.dp, minHeight = 46.dp).clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = action),
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
) {
    PlainIcon(icon, Modifier.size(20.dp))
    Text(label, color = Color.White, fontSize = 11.sp, maxLines = 1)
}

/** The sample has no screen to send: a still picture of one, and what you'd be looking at. */
@Composable
private fun SampleDesk(modifier: Modifier, close: () -> Unit) = Column(modifier.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
    SamplePicture(Modifier.fillMaxWidth().widthIn(max = 640.dp).aspectRatio(1.54f))
    Text("This is a sample picture. With your own computer, its real screen is here, and your finger is the mouse.", color = Color.White, textAlign = TextAlign.Center)
    PlainButton("Close", close)
}

@Composable
private fun SamplePicture(modifier: Modifier) {
    androidx.compose.foundation.Canvas(modifier.semantics { contentDescription = "A picture of a computer's screen" }) {
        val w = size.width; val h = size.height
        fun r(x: Float, y: Float, a: Float, b: Float, c: Color, k: Float = 0.012f) =
            drawRoundRect(c, androidx.compose.ui.geometry.Offset(x * w, y * h), androidx.compose.ui.geometry.Size(a * w, b * h), androidx.compose.ui.geometry.CornerRadius(k * w))
        drawRoundRect(Brush.linearGradient(listOf(Color(0xFF0A7357), Color(0xFF12344A))), cornerRadius = androidx.compose.ui.geometry.CornerRadius(0.02f * w))
        r(0f, 0f, 1f, 0.045f, Color(0x55000000), 0.0f)
        r(0.10f, 0.13f, 0.52f, 0.60f, Color(0xFFF7F9F8)); r(0.10f, 0.13f, 0.14f, 0.60f, Color(0xFFE3EAE6))
        for (i in 0..2) drawCircle(listOf(Color(0xFFB93A1C), Color(0xFFF2B33D), Color(0xFF2CCB9B))[i], 0.007f * w, androidx.compose.ui.geometry.Offset((0.12f + i * 0.022f) * w, 0.17f * h))
        for (i in 0..5) { r(0.27f, 0.22f + i * 0.08f, 0.03f, 0.045f, Color(0xFF9CC5B7), 0.005f); r(0.315f, 0.232f + i * 0.08f, 0.16f + (i % 3) * 0.04f, 0.02f, Color(0xFFB9C6C0), 0.004f) }
        for (i in 0..4) r(0.12f, 0.24f + i * 0.07f, 0.09f, 0.018f, Color(0xFFB2C1BA), 0.004f)
        r(0.46f, 0.32f, 0.44f, 0.48f, Color(0xFF14211D)); for (i in 0..6) r(0.49f, 0.39f + i * 0.05f, 0.10f + ((i * 5) % 7) * 0.035f, 0.018f, if (i % 3 == 0) Color(0xFF2CCB9B) else Color(0xFF53665E), 0.004f)
        r(0.27f, 0.875f, 0.46f, 0.095f, Color(0x66FFFFFF), 0.02f)
        for (i in 0..7) r(0.285f + i * 0.055f, 0.892f, 0.042f, 0.06f, listOf(Color(0xFFF2B33D), Color(0xFFFFFFFF), Color(0xFF2CCB9B), Color(0xFF7FB5D6))[i % 4], 0.009f)
    }
}

@Composable
private fun Status(modifier: Modifier, error: String?, waiting: Boolean, noInput: Boolean, sample: Boolean, waitingText: String, mac: String, retry: () -> Unit, close: () -> Unit) {
    when {
        sample -> Box(Modifier.fillMaxSize().background(Color(0xFF111413)).clickable(enabled = false) {}, contentAlignment = Alignment.Center) { SampleDesk(Modifier, close) }
        error != null -> Column(
            modifier.padding(30.dp).background(Color(0xF22C2C2E), RoundedCornerShape(20.dp)).padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            PlainIcon(Icons.Filled.Warning, Modifier.size(36.dp))
            Text(error, color = Color.White, textAlign = TextAlign.Center)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = retry) { Text("Try again") }
                PlainButton("Close", close)
            }
        }
        waiting -> Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(color = Color.White)
            Text(waitingText, color = Color.White.copy(alpha = 0.8f), fontSize = 13.sp)
        }
        noInput -> Box(Modifier.fillMaxSize().padding(bottom = 90.dp), contentAlignment = Alignment.BottomCenter) {
            Text("Viewing only: allow Triage under Accessibility on the $mac to control it.", color = Color.White, fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 16.dp).background(Color(0xCC2C2C2E), RoundedCornerShape(50)).padding(10.dp))
        }
    }
}

/** The video picture: a TextureView whose Surface the decoder draws into. */
@Composable
private fun VideoView(modifier: Modifier) {
    AndroidView(factory = { c ->
        TextureView(c).apply {
            isOpaque = true
            surfaceTextureListener = object : TextureView.SurfaceTextureListener {
                override fun onSurfaceTextureAvailable(st: SurfaceTexture, w: Int, h: Int) { RemoteFrames.decoder.setSurface(Surface(st)) }
                override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, w: Int, h: Int) {}
                override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean { RemoteFrames.decoder.setSurface(null); return true }
                override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
            }
        }
    }, modifier = modifier)
}
