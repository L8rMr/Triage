package com.alenlvovich.triage.feature.tools

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Terminal
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.alenlvovich.triage.core.AppLock
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.term.Term
import com.alenlvovich.triage.core.term.TermKey
import com.alenlvovich.triage.core.term.TermRun
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.feature.settings.LinkRow
import com.alenlvovich.triage.ui.components.MainButton
import com.alenlvovich.triage.ui.nav.ScreenBar
import com.alenlvovich.triage.ui.skin.DropdownMenu
import com.alenlvovich.triage.ui.skin.DropdownMenuItem
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.skin.LocalSkin
import com.alenlvovich.triage.ui.skin.ModalBottomSheet
import com.alenlvovich.triage.ui.skin.OutlinedButton
import com.alenlvovich.triage.ui.skin.SheetTitle
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

// Pocket Terminal: the computer's command line (TerminalScreen.swift on the iPhone). The computer decides whether this
// phone may (Settings › Phone there), and asks for a signature from a key only your finger, face, or PIN can use, every
// time this page opens.

@Serializable data class TermShell(val id: String, val name: String = "")
@Serializable data class TermBox(val id: String, val name: String = "", val image: String = "", val status: String = "", val running: Boolean = false, val project: String = "")
@Serializable data class TermProject(val name: String, val status: String = "")

/**
 * What the page knows. Kept out of the page, because going full screen makes the page again (Nav.kt), and that isn't
 * leaving: only when no Terminal page has been up for a moment is it locked.
 */
private object TermDesk {
    enum class Now { Looking, Off, Locked, Open }
    var now by mutableStateOf(Now.Looking)
    var terminals by mutableStateOf<List<Term>>(emptyList())
    var shells by mutableStateOf<List<TermShell>>(emptyList())
    var docker by mutableStateOf(false)
    var dockerUp by mutableStateOf(true)
    var looked by mutableStateOf(false)
    var boxes by mutableStateOf<List<TermBox>>(emptyList())
    var projects by mutableStateOf<List<TermProject>>(emptyList())
    var going by mutableStateOf<TermRun?>(null)
    var asking by mutableStateOf(false)
    var link: MacLink? = null
    private var up = 0
    private val later = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    fun came() { up++; later.removeCallbacksAndMessages(null) }
    /** [turning]: the phone is being turned, and the page comes right back, however long that takes. */
    fun left(turning: Boolean) { up--; if (!turning) gone(10) }
    /** Ten looks in a row, not one second: a slow phone can take longer than that to put the page back, and looks at nothing meanwhile. */
    private fun gone(more: Int) { later.postDelayed({ if (up <= 0) { if (more > 1) gone(more - 1) else { lock(); now = Now.Looking } } }, 80) }
    fun lock() {
        going?.stop(); going = null; if (now == Now.Open) now = Now.Locked
        terminals = emptyList(); boxes = emptyList(); projects = emptyList(); looked = false
        val l = link ?: return; scope.launch { runCatching { l.call("toolTerm", args("do" to "lock")) } }
    }
    fun take(d: JsonObject) { terminals = d.list("terminals"); shells = d.list("shells"); docker = d.bool("docker") ?: false }
}

@Composable
fun TerminalScreen(start: String? = null) {
    val s = rememberToolState(); val w = words(); val p = Triage.palette; val scope = rememberCoroutineScope(); val c = LocalContext.current; val activity = LocalContext.current as? Activity
    val link by Core.repo.link.collectAsState()
    val t = TermDesk
    var down by remember { mutableStateOf<TermProject?>(null) }

    suspend fun ask(what: String, vararg more: Pair<String, Any?>): JsonObject = try { link.call("toolTerm", args("do" to what, *more)) }
        catch (e: Exception) { if (e.message == TermRun.LOCKED) t.now = TermDesk.Now.Locked; throw e }
    suspend fun boxes() {
        if (!t.docker) return
        val d = runCatching { ask("docker") }.getOrNull() ?: return
        t.dockerUp = d.bool("running") ?: false; t.boxes = d.list("containers"); t.projects = d.list("projects"); t.looked = true
    }
    suspend fun home() { runCatching { ask("home") }.getOrNull()?.let { t.take(it); boxes() } }
    suspend fun unlock() {
        val a = activity ?: return
        if (t.asking) return
        t.asking = true
        try {
            val sig = TermKey.sign(a, link.macID ?: link.macName.value) { key -> link.call("toolTerm", args("do" to "ask", "key" to key)).let { (it.str("nonce") ?: "") to (it.str("phone") ?: "") } }
            t.take(link.call("toolTerm", args("do" to "unlock", "sig" to sig))); t.now = TermDesk.Now.Open; boxes()
        } catch (_: TermKey.Stopped) {} catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { s.error = e.message ?: "That didn't work. Try again." }
        finally { t.asking = false }
    }
    suspend fun look(first: Boolean) {
        val d = try { ask("state") } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { if (first) s.error = e.message; return }
        if (d.bool("on") != true) { t.now = TermDesk.Now.Off; return }
        if (d.bool("open") == true) { t.now = TermDesk.Now.Open; home() } else { t.now = TermDesk.Now.Locked; unlock() }
    }
    fun open(vararg a: Pair<String, Any?>) = scope.launch {
        s.attempt { val (cols, rows) = TermLook.fits(c); val r = ask("open", *a, "cols" to cols, "rows" to rows); t.going = TermRun(com.alenlvovich.triage.core.models.WireJson.decodeFromJsonElement(Term.serializer(), r), link, true, cols, rows) }
    }
    fun resume(x: Term) { val (cols, rows) = TermLook.fits(c); t.going = TermRun(x, link, false, cols, rows) }
    fun compose(x: TermProject, verb: String) = open("kind" to "compose", "project" to x.name, "verb" to verb)

    SideEffect { t.link = link; ScreenBar.full = t.going != null }
    DisposableEffect(Unit) { t.came(); onDispose { t.left(activity?.isChangingConfigurations == true); if (t.going == null) ScreenBar.full = false } }
    // out of the app: locked, there and here. Coming back asks again. (The PIN's own screen can cover the app; that isn't leaving.)
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { if (activity?.isChangingConfigurations != true && !t.asking && t.now == TermDesk.Now.Open) t.lock() }
    LifecycleEventEffect(Lifecycle.Event.ON_START) { if (t.now == TermDesk.Now.Locked && !t.asking) scope.launch { delay(300); if (t.now == TermDesk.Now.Locked) unlock() } }
    LaunchedEffect(link) {
        if (t.now == TermDesk.Now.Looking) {
            look(true)
            if (start == "shell") t.terminals.firstOrNull()?.let { resume(it) } else if (start != null) open("kind" to start, "container" to "a1")
        }
        while (true) { delay(if (t.now == TermDesk.Now.Open) 5000 else 3000); if (t.now == TermDesk.Now.Off || t.now == TermDesk.Now.Looking) look(false) else if (t.now == TermDesk.Now.Open && t.going == null) home() }
    }

    t.going?.let { r -> TerminalView(r) { end -> if (end) { r.close(); t.terminals = t.terminals.filter { it.id != r.t.id } } else r.stop(); t.going = null; scope.launch { home() } }; return }

    HelpBar("Terminal", "${macName()}'s command line. Whatever you start keeps running when you leave, until you close it. Logs and Compose are here too if it has Docker.")
    ToolChrome(s) {
        ToolList {
            when (t.now) {
                TermDesk.Now.Looking -> section(key = "looking") { Busy("Checking…") }
                TermDesk.Now.Off -> section("Terminal is off", key = "off") {
                    Text("Turn it on on the ${w.mac} first: Triage › Settings › Phone › Terminal, next to this phone's name. It's off until you do, because whoever opens it can do anything you can do there.", RowPad, style = MaterialTheme.typography.bodyMedium, color = p.text)
                }
                TermDesk.Now.Locked -> section("Terminal is locked", key = "locked") {
                    Quiet("Your ${w.mac} wants to know it's you every time.")
                    MainButton(if (t.asking) "Waiting…" else "Unlock", Modifier.padding(horizontal = 18.dp, vertical = 8.dp), enabled = !t.asking) { scope.launch { unlock() } }
                }
                TermDesk.Now.Open -> {
                    if (t.terminals.isNotEmpty()) rows(t.terminals, { it.id }, "Open now") { x ->
                        Row(Modifier.fillMaxWidth().padding(end = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                            val since = java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date((x.began * 1000).toLong()))
                            Box(Modifier.weight(1f)) { LinkRow(x.name, Icons.Outlined.Terminal, when (x.code) { null -> "Running since $since"; 0 -> "Finished"; else -> "Stopped with code ${x.code}" }, "terminal") { resume(x) } }
                            OutlinedButton(onClick = { t.terminals = t.terminals.filter { it.id != x.id }; scope.launch { runCatching { ask("close", "id" to x.id) } } }, Modifier.semantics { contentDescription = "Close ${x.name}" }) { Text("Close") }
                        }
                    }
                    rows(t.shells, { it.id }, "Open a new one") { x -> LinkRow(x.name, Icons.Outlined.Terminal, null, "terminal") { open("kind" to "shell", "shell" to x.id) } }
                    if (t.docker) when {
                        !t.looked -> section("Docker", key = "docker") { Busy("Looking for containers…") }
                        !t.dockerUp -> section("Docker", key = "docker") { Quiet("Docker isn't running on the ${w.mac}.") }
                        else -> {
                            if (t.boxes.isEmpty()) section("Containers", key = "docker") { Quiet("No containers.") }
                            else rows(t.boxes, { it.id }, "Containers") { x ->
                                Column(RowPad, Arrangement.spacedBy(8.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Dot(x.running, 8)
                                        Column { Text(x.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text); Text(x.status, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                                    }
                                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        OutlinedButton(onClick = { open("kind" to "logs", "container" to x.id) }, Modifier.semantics { contentDescription = "${x.name} logs" }) { Text("Logs") }
                                        if (x.running) OutlinedButton(onClick = { open("kind" to "exec", "container" to x.id) }, Modifier.semantics { contentDescription = "Open a shell in ${x.name}" }) { Text("Open a Shell") }
                                    }
                                }
                            }
                            if (t.projects.isNotEmpty()) rows(t.projects, { it.name }, "Compose") { x ->
                                Row(RowPad, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f)) { Text(x.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = p.text); Text(x.status, style = MaterialTheme.typography.bodySmall, color = p.secondary) }
                                    OutlinedButton(onClick = { compose(x, "logs") }, Modifier.semantics { contentDescription = "${x.name} logs" }) { Text("Logs") }
                                    Box {
                                        var more by remember { mutableStateOf(false) }
                                        IconButton(onClick = { more = true }) { Icon(Icons.Outlined.MoreVert, "More for ${x.name}", name = "more") }
                                        DropdownMenu(more, { more = false }) {
                                            for ((word, verb) in listOf("Up" to "up", "Restart" to "restart", "Pull" to "pull", "Stop" to "stop")) DropdownMenuItem(text = { Text(word) }, onClick = { more = false; compose(x, verb) })
                                            DropdownMenuItem(text = { Text("Down…", color = p.warn) }, onClick = { more = false; down = x })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    down?.let { x -> Confirm("Take ${x.name} down?", "Its containers stop and are removed. What they keep in volumes stays.", "Take Down", onDismiss = { down = null }) { compose(x, "down") } }
}

/** The whole screen: a name on top, the grid, and the keys a phone's keyboard doesn't have. [done] (true: close it for good). */
@OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
@Composable
private fun TerminalView(r: TermRun, done: (Boolean) -> Unit) {
    val skin = LocalSkin.current.id; val look = remember(skin) { TermLook.colors(skin) }
    val ink = Color(0xFF000000.toInt() or look.ink); val page = Color(0xFF000000.toInt() or look.page)
    val line = if (look.ownInk) ink else ink.copy(alpha = 0.18f)          // one bit of color has no half tones
    val view = LocalView.current; val c = LocalContext.current
    // sideways with the keyboard up there is hardly any room: the name and the clock make way for the lines
    val short = LocalConfiguration.current.screenHeightDp < 480; val tight = short && WindowInsets.isImeVisible && r.trouble == null && r.code == null
    var ctrl by remember { mutableStateOf(false) }; var more by remember { mutableStateOf(false) }; var copying by remember { mutableStateOf(false) }; var ending by remember { mutableStateOf(false) }
    val grid = remember(r) { TermGrid(c) }
    val board = c.getSystemService(ClipboardManager::class.java)

    BackHandler { done(false) }
    LaunchedEffect(r) { r.begin(); grid.requestFocus(); if (r.t.kind != "logs" && !com.alenlvovich.triage.core.link.Demo.quiet) { delay(350); grid.keyboard() } }
    LaunchedEffect(r.trouble) { if (r.trouble == TermRun.LOCKED) done(false) }
    DisposableEffect(skin) {
        val bars = (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view) }; val was = bars?.isAppearanceLightStatusBars; val nav = bars?.isAppearanceLightNavigationBars
        bars?.isAppearanceLightStatusBars = look.page == 0xFFFFFF; bars?.isAppearanceLightNavigationBars = look.page == 0xFFFFFF
        onDispose { grid.hide(); if (was != null) bars.isAppearanceLightStatusBars = was; if (nav != null) bars.isAppearanceLightNavigationBars = nav }
    }

    DisposableEffect(tight) {
        val bars = (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view) }
        if (tight) bars?.hide(WindowInsetsCompat.Type.statusBars())
        onDispose { if (tight) bars?.show(WindowInsetsCompat.Type.statusBars()) }
    }

    Column(Modifier.fillMaxSize().background(page).windowInsetsPadding(WindowInsets.safeDrawing)) {
        if (!tight) Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(48.dp).clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button) { done(false) }.semantics { contentDescription = "Back. It keeps running." }, Alignment.Center) { androidx.compose.material3.Icon(Icons.Outlined.ExpandMore, null, tint = ink) }
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                @Suppress("UNUSED_EXPRESSION") r.beat          // the name can change with what's running
                Text(r.vt.title.ifEmpty { r.t.name }, color = ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                (r.trouble ?: r.code?.let { if (it == 0) "Finished" else "Stopped with code $it" })?.let { Text(it, color = ink.copy(alpha = 0.8f), fontSize = 12.sp) }
            }
            Box {
                Box(Modifier.size(48.dp).clip(RoundedCornerShape(8.dp)).clickable(role = Role.Button) { more = true }.semantics { contentDescription = "More" }, Alignment.Center) { androidx.compose.material3.Icon(Icons.Outlined.MoreVert, null, tint = ink) }
                DropdownMenu(more, { more = false }) {
                    DropdownMenuItem(text = { Text("Copy Text…") }, onClick = { more = false; copying = true })
                    DropdownMenuItem(text = { Text("Bigger Letters") }, onClick = { grid.bigger(grid.points + 1) })
                    DropdownMenuItem(text = { Text("Smaller Letters") }, onClick = { grid.bigger(grid.points - 1) })
                    DropdownMenuItem(text = { Text("Close Terminal", color = Triage.palette.warn) }, onClick = { more = false; if (r.code == null) ending = true else done(true) })
                }
            }
        }
        if (!tight) Box(Modifier.fillMaxWidth().height(1.dp).background(line))
        val beat = r.beat
        AndroidView({ grid.also { g -> g.colors = look; g.held = { ctrl }; g.used = { ctrl = false }; g.copy = { copying = true }; g.run = r } }, Modifier.weight(1f).fillMaxWidth(), update = { if (beat >= 0) it.heard() })
        if (r.code == null) {
            Box(Modifier.fillMaxWidth().height(1.dp).background(line))
            Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 8.dp, vertical = if (tight) 3.dp else 6.dp), Arrangement.spacedBy(6.dp)) {
                @Composable fun Cap(t: String, says: String = t, on: Boolean? = null, go: () -> Unit) = Box(Modifier.heightIn(min = if (tight) 36.dp else 42.dp).widthIn(min = 42.dp).clip(RoundedCornerShape(8.dp)).background(if (on == true) ink else if (look.ownInk) page else ink.copy(alpha = 0.13f))
                    .then(if (look.ownInk) Modifier.border(1.dp, ink, RoundedCornerShape(8.dp)) else Modifier)
                    .clickable(role = Role.Button) { Haptics.tick(view); go() }.semantics { contentDescription = says; if (on != null) stateDescription = if (on) "On" else "Off" }.padding(horizontal = 10.dp), Alignment.Center) { Text(t, color = if (on == true) page else ink, fontSize = 15.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Medium) }
                fun say(x: String) { grid.bottom(); r.say(x) }
                Cap("esc", "Escape") { say("\u001b") }; Cap("tab", "Tab") { say("\t") }
                Cap("ctrl", "Control", ctrl) { ctrl = !ctrl; if (ctrl) grid.keyboard() }
                Cap("^C", "Control C") { say("\u0003") }
                Cap("←", "Left") { say(r.arrow('D')) }; Cap("↑", "Up") { say(r.arrow('A')) }; Cap("↓", "Down") { say(r.arrow('B')) }; Cap("→", "Right") { say(r.arrow('C')) }
                for (x in listOf("|", "/", "-", "~", "*", "$", "&", ">")) Cap(x) { say(x) }
                Cap("paste", "Paste") { board.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(c)?.toString()?.let { grid.bottom(); r.paste(it) } }
                Cap("home", "Home") { say(r.arrow('H')) }; Cap("end", "End") { say(r.arrow('F')) }; Cap("pg up", "Page up") { say("\u001b[5~") }; Cap("pg dn", "Page down") { say("\u001b[6~") }
            }
        }
    }
    if (ending) Confirm("Close this terminal?", "Whatever runs in it stops.", "Close Terminal", onDismiss = { ending = false }) { done(true) }
    if (copying) ModalBottomSheet({ copying = false }) {
        val text = remember { r.vt.allText() }
        Column(Modifier.padding(horizontal = 16.dp).padding(bottom = 16.dp)) {
            SheetTitle("Copy text")
            val at = rememberScrollState(); LaunchedEffect(Unit) { delay(50); at.scrollTo(at.maxValue) }
            SelectionContainer(Modifier.weight(1f, fill = false).padding(vertical = 10.dp)) { Text(text, Modifier.verticalScroll(at), color = Triage.palette.text, fontFamily = FontFamily.Monospace, fontSize = 12.sp, lineHeight = 16.sp) }
            MainButton("Copy Everything", Modifier.fillMaxWidth()) { board.setPrimaryClip(ClipData.newPlainText("Terminal", text)); Haptics.success(view); copying = false }
        }
    }
}
