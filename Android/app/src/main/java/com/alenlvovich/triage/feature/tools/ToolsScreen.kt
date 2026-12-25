package com.alenlvovich.triage.feature.tools

import android.net.Uri
import android.os.Bundle
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.outlined.AutoFixHigh
import androidx.compose.material.icons.outlined.Autorenew
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.material.icons.outlined.BugReport
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Coffee
import androidx.compose.material.icons.outlined.ContentPaste
import androidx.compose.material.icons.outlined.Dashboard
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.DesktopWindows
import androidx.compose.material.icons.outlined.Dns
import androidx.compose.material.icons.outlined.DriveFileRenameOutline
import androidx.compose.material.icons.outlined.FileCopy
import androidx.compose.material.icons.outlined.HealthAndSafety
import androidx.compose.material.icons.outlined.History
import androidx.compose.material.icons.outlined.IndeterminateCheckBox
import androidx.compose.material.icons.outlined.Layers
import androidx.compose.material.icons.outlined.MonitorHeart
import androidx.compose.material.icons.outlined.MoveToInbox
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.PictureAsPdf
import androidx.compose.material.icons.outlined.PowerSettingsNew
import androidx.compose.material.icons.outlined.Public
import androidx.compose.material.icons.outlined.SportsEsports
import androidx.compose.material.icons.outlined.Storage
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material.icons.outlined.Thermostat
import androidx.compose.material.icons.outlined.Timeline
import androidx.compose.material.icons.outlined.Videocam
import androidx.compose.material.icons.outlined.Wifi
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.navArgument
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.feature.files.ClipsScreen
import com.alenlvovich.triage.feature.files.FilesRoutes
import com.alenlvovich.triage.feature.files.PdfEditorScreen
import com.alenlvovich.triage.feature.files.SpaceScreen
import com.alenlvovich.triage.ui.components.GroupLabel
import com.alenlvovich.triage.ui.components.Headline
import com.alenlvovich.triage.ui.components.RoundAction
import com.alenlvovich.triage.ui.components.SearchField
import com.alenlvovich.triage.ui.components.TriageCard
import com.alenlvovich.triage.ui.nav.Routes
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

// Every Triage tool from the computer, run from here (ToolsScreen.swift). Each tool is a route: tool/<id>.

const val TOOL_ROUTE = "tool/{id}?path={path}"
val toolArgs = listOf(
    navArgument("id") { type = NavType.StringType },
    navArgument("path") { type = NavType.StringType; nullable = true; defaultValue = null },
)

fun NavHostController.openTool(id: String, path: String? = null) =
    navigate("tool/$id" + (path?.let { "?path=" + Uri.encode(it) } ?: ""))

/**
 * One tool on the list (ToolDef on the iPhone). Its [id] never changes, so hiding or pinning one survives a new title.
 * [also]: words people might type for it that aren't in its title.
 */
data class ToolEntry(val id: String, val title: String, val icon: ImageVector, val group: String, val also: String = "", val what: String = "", val brief: String = "")

val toolGroups = listOf("Make room", "Speed up", "Files and PDFs", "This computer")

val allTools: List<ToolEntry> = listOf(
    ToolEntry("space", "Free Up Space", Icons.Outlined.Storage, "Make room", "clean storage disk full cache junk", "What can safely go, and how much you get back", "Remove what's safe"),
    ToolEntry("diskmap", "Disk Map", Icons.Outlined.Dashboard, "Make room", "storage big folders what's using", "See which folders fill the disk", "What's the biggest"),
    ToolEntry("dupes", "Duplicate Finder", Icons.Outlined.FileCopy, "Make room", "copies same files twice", "The same file twice, on the computer or this phone", "Same file twice"),
    ToolEntry("forgotten", "Forgotten Files", Icons.Outlined.History, "Make room", "old big unused", "Big files nobody has opened in months", "Big and unopened"),
    ToolEntry("uninstall", "App Uninstaller", Icons.Outlined.IndeterminateCheckBox, "Make room", "remove delete apps", "Remove apps and what they leave behind", "Remove whole apps"),
    ToolEntry("browsers", "Browser Cleanup", Icons.Outlined.Public, "Make room", "chrome safari cookies cache extensions", "Clear caches, cookies, and nosy extensions", "Cache and cookies"),
    ToolEntry("emptytrash", "Empty Trash", Icons.Outlined.Delete, "Make room", "recycle bin delete", "Get the space back for good", "Get the space back"),
    ToolEntry("apps", "Running Apps", Icons.Outlined.Layers, "Speed up", "quit slow cpu memory processor task manager", "See what's slowing it down, and quit it", "What's slowing it"),
    ToolEntry("startup", "Startup Items", Icons.Outlined.PowerSettingsNew, "Speed up", "login boot open at start", "What opens by itself when it turns on", "What opens itself"),
    ToolEntry("network", "Network by App", Icons.Outlined.SwapVert, "Speed up", "internet slow upload download", "Which app is using the internet", "What's using it"),
    ToolEntry("heart", "Heart Monitor", Icons.Outlined.MonitorHeart, "Speed up", "pulse bpm busy", "How hard it's working, as a heartbeat", "How hard it works"),
    ToolEntry("history", "Health History", Icons.Outlined.Timeline, "Speed up", "past days report", "How it's been doing over the last days", "The last few days"),
    ToolEntry("game", "Game Stats", Icons.Outlined.SportsEsports, "Speed up", "fps overlay", "FPS and temperatures while you play", "FPS as you play"),
    ToolEntry("pdf", "PDF Editor", Icons.Outlined.PictureAsPdf, "Files and PDFs", "sign fill redact document", "Sign, fill in, mark up, and black out", "Sign and fill in"),
    ToolEntry("convert", "Converter", Icons.Outlined.Autorenew, "Files and PDFs", "heic jpg mp4 format change", "Photos, documents, music, and video into another kind", "Change a file type"),
    ToolEntry("rename", "Batch Rename", Icons.Outlined.DriveFileRenameOutline, "Files and PDFs", "names numbers", "Give many files new names at once", "Many files at once"),
    ToolEntry("clips", "Clipboard", Icons.Outlined.ContentPaste, "Files and PDFs", "copy paste history", "What was copied on the computer", "What was copied"),
    ToolEntry("tidy", "Tidy Downloads", Icons.Outlined.MoveToInbox, "Files and PDFs", "sort organize folder", "Sort loose downloads into folders", "Sort into folders"),
    ToolEntry("autopilot", "Folder Autopilot", Icons.Outlined.AutoFixHigh, "Files and PDFs", "rules automatic organize", "Rules that tidy folders by themselves", "Tidies by itself"),
    ToolEntry("sound", "Volume", Icons.AutoMirrored.Outlined.VolumeUp, "This computer", "sound mixer mute speaker louder quieter", "Turn it up, down, or off, app by app", "Louder or quieter"),
    ToolEntry("wifi", "Wi-Fi", Icons.Outlined.Wifi, "This computer", "network internet signal", "Which network, and how strong", "Which network"),
    ToolEntry("sensors", "Temperatures and Fans", Icons.Outlined.Thermostat, "This computer", "hot heat gpu graphics sensors", "How hot it is, and how fast the fans spin", "How hot it is"),
    ToolEntry("drives", "Drive Health", Icons.Outlined.HealthAndSafety, "This computer", "ssd smart disk failing", "Is a disk about to fail?", "Is a disk failing?"),
    ToolEntry("ports", "Servers and Ports", Icons.Outlined.Dns, "This computer", "docker localhost developer", "Local servers and Docker", "Local servers"),
    ToolEntry("privacy", "Camera and Mic", Icons.Outlined.Videocam, "This computer", "privacy spying recording", "Which app is watching or listening", "What's watching"),
    ToolEntry("crashes", "Crash History", Icons.Outlined.BugReport, "This computer", "froze error quit", "What crashed, when, and why", "What went wrong"),
    ToolEntry("alerts", "Alerts", Icons.Outlined.Notifications, "This computer", "notifications warn tell me hot ai questions", "Get told when it's hot, full, or has a question", "What to tell you"),
    ToolEntry("awake", "Keep Awake", Icons.Outlined.Coffee, "This computer", "don't sleep stay on reachable", "Keep it on so you can reach it", ""),
    ToolEntry("displayoff", "Display Off", Icons.Outlined.DesktopWindows, "This computer", "screen turn off", "Turn the screen off, and leave it running", "It keeps running"),
    ToolEntry("sleep", "Sleep", Icons.Outlined.Bedtime, "This computer", "turn off shut down power", "Put it to sleep", "Until you wake it"),
)

object ToolFind {
    /** Titles first, then the words people use for them. */
    fun find(q: String, list: List<ToolEntry>): List<ToolEntry> {
        val w = q.lowercase().split(' ').filter { it.isNotEmpty() }
        if (w.isEmpty()) return list
        val t = list.filter { d -> w.all { it in d.title.lowercase() } }
        return t + list.filter { d -> d !in t && w.all { it in "${d.title} ${d.also} ${d.what}".lowercase() } }
    }
}

@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun ToolsScreen(nav: NavHostController) {
    val s = rememberToolState()
    val view = LocalView.current
    val p = Triage.palette
    val w = words()
    val macName = macName()
    val nicks by Core.links.computers.nicks.collectAsState()
    val name = nicks[macName] ?: com.alenlvovich.triage.core.link.Computers.pretty(macName)
    val edit = canEdit()
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    val v by link.vitals.collectAsState()
    val ops by link.ops.collectAsState()
    val hidden by Core.theme.hidden.collectAsState()
    val pinned by Core.theme.pinned.collectAsState()
    var query by rememberSaveable { mutableStateOf("") }
    var pinning by remember { mutableStateOf(false) }
    var askSleep by remember { mutableStateOf(false) }
    var askEmpty by remember { mutableStateOf(false) }
    var reallyEmpty by remember { mutableStateOf(false) }

    HelpBar(null, "Everything Triage can do on $name. Things that delete go to its ${w.trash} first. Touch and hold a tool to see what it does, or to pin it.")

    fun act(op: String, done: String, a: kotlinx.serialization.json.JsonObject = args()) = scope.launch {
        s.attempt { Core.repo.call(op, a); s.flash(view, done) }
    }
    val awake = v?.keepAwake ?: false
    fun title(t: ToolEntry) = if (t.id == "emptytrash") "Empty ${w.trash}" else t.title
    fun open(t: ToolEntry) {
        when (t.id) {
            Routes.HEART, Routes.APPS -> nav.navigate(t.id)
            // these three are the Files feature's screens
            "pdf" -> nav.navigate(FilesRoutes.PDF)
            "clips" -> nav.navigate(FilesRoutes.CLIPS)
            "space" -> nav.navigate(FilesRoutes.SPACE)
            "alerts" -> nav.navigate(Routes.ALERTS)
            // the last few do it right here
            "emptytrash" -> if (Core.pro.allow("Tools")) askEmpty = true
            "sleep" -> if (Core.pro.allow("Tools")) askSleep = true
            "displayoff" -> act("sleepDisplay", "Display off")
            "awake" -> act("keepAwake", if (awake) "It may sleep again" else "$name stays awake", args("on" to !awake))
            else -> nav.openTool(t.id)
        }
    }
    val can = { t: ToolEntry -> edit || t.id !in setOf("emptytrash", "sleep", "displayoff") }
    val tools = allTools.filter { "tool.${it.id}" !in hidden && (it.id != "game" || "toolGame" in ops) }

    ToolChrome(s) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val scale = LocalDensity.current.fontScale
            val columns = if (scale > 1.3f) 1 else if (maxWidth > 640.dp) 3 else 2
            @Composable
            fun cell(t: ToolEntry, m: Modifier) {
                var menu by remember { mutableStateOf(false) }
                Box(m) {
                    Row(Modifier.fillMaxWidth().heightIn(min = 54.dp).clip(androidx.compose.foundation.shape.RoundedCornerShape(12.dp))
                        .combinedClickable(enabled = can(t), role = Role.Button, onClickLabel = "Open", onLongClickLabel = "Pin or hide", onLongClick = { menu = true }) { open(t) }
                        .alpha(if (can(t)) 1f else 0.4f).padding(horizontal = 8.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(t.icon, null, Modifier.size(24.dp), tint = p.accent)
                        Column {
                            Text(title(t), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, color = p.text)
                            Text(if (t.id == "awake") (if (awake) "On" else "Off") else t.brief, style = MaterialTheme.typography.bodySmall, color = if (t.id == "awake" && awake) p.accent else p.secondary)
                        }
                    }
                    DropdownMenu(menu, onDismissRequest = { menu = false }) {
                        Text(t.what, Modifier.widthIn(max = 260.dp).padding(horizontal = 12.dp, vertical = 8.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                        val on = t.id in pinned
                        DropdownMenuItem(text = { Text(if (on) "Unpin" else "Pin to the top") }, onClick = { menu = false; Core.theme.setPinned(t.id, !on) })
                        DropdownMenuItem(text = { Text("Hide") }, onClick = { menu = false; Core.theme.setShown("tool.${t.id}", false) })
                    }
                }
            }
            @Composable
            fun card(list: List<ToolEntry>) = TriageCard(padding = 6) {
                for (row in list.chunked(columns)) Row(Modifier.fillMaxWidth()) {
                    for (i in 0 until columns) row.getOrNull(i)?.let { cell(it, Modifier.weight(1f)) } ?: Spacer(Modifier.weight(1f))
                }
            }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
                Headline("Tools", Modifier.padding(top = 4.dp, bottom = 14.dp))
                SearchField(query, { query = it }, "Search tools")
                if (query.isBlank()) {
                    val pins = pinned.mapNotNull { id -> tools.firstOrNull { it.id == id } }
                    Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        GroupLabel("Pinned", Modifier.weight(1f))
                        TextButton(onClick = { pinning = true }) { Text("Edit") }
                    }
                    if (pins.isEmpty()) Text("Touch and hold a tool to pin it here.", style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                    else Row(Modifier.widthIn(max = 560.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        for (t in pins) RoundAction(title(t), t.icon, Modifier.weight(1f), square = true, enabled = can(t)) { open(t) }
                        repeat(4 - pins.size) { Spacer(Modifier.weight(1f)) }
                    }
                    for (g in toolGroups) {
                        val list = tools.filter { it.group == g }
                        if (list.isEmpty()) continue
                        GroupLabel(g, Modifier.padding(top = 28.dp, bottom = 10.dp))
                        card(list)
                    }
                    if (!edit) Text("This phone can only look. To change things from here, turn on Full control in Triage › ${w.phonePage} on the ${w.mac}.",
                        Modifier.padding(top = 14.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                } else {
                    val found = ToolFind.find(query, tools)
                    Spacer(Modifier.height(18.dp))
                    if (found.isEmpty()) Text("No tool called that. Try what you want to do, like “sign” or “slow”.", color = p.secondary)
                    else TriageCard(padding = 0) {
                        found.forEachIndexed { i, t ->
                            if (i > 0) RowDivider()
                            Row(Modifier.clickable(enabled = can(t), role = Role.Button) { open(t) }.alpha(if (can(t)) 1f else 0.4f).then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                Icon(t.icon, null, Modifier.size(24.dp), tint = p.accent)
                                Column(Modifier.weight(1f)) {
                                    Text(title(t), style = MaterialTheme.typography.bodyLarge, color = p.text)
                                    Text(t.what, style = MaterialTheme.typography.bodyMedium, color = p.secondary)
                                }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(28.dp))
            }
        }
    }

    if (pinning) PinSheet(tools, ::title) { pinning = false }
    if (askSleep) Confirm("Put $name to sleep?", "The phone loses its connection until the ${w.mac} wakes up.", "Sleep", danger = false,
        onDismiss = { askSleep = false }) { act("sleepMac", "Going to sleep") }
    // two steps on purpose: emptying the Trash can't be undone
    if (askEmpty) Confirm("Empty the ${w.trash} on $name?", "Everything in it is deleted for good.", "Continue",
        onDismiss = { askEmpty = false }) { reallyEmpty = true }
    if (reallyEmpty) Confirm("This can't be undone", "Files in the ${w.trash} on $name will be permanently deleted.", "Empty ${w.trash}",
        onDismiss = { reallyEmpty = false }) { act("emptyTrash", "${w.trash} emptied", args("confirm" to "EMPTY")) }
}

/** Which four are at the top. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun PinSheet(tools: List<ToolEntry>, title: (ToolEntry) -> String, onClose: () -> Unit) {
    val p = Triage.palette
    val pinned by Core.theme.pinned.collectAsState()
    androidx.compose.material3.ModalBottomSheet(onDismissRequest = onClose, containerColor = p.bg) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding()) {
            Text("Pinned tools", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = p.text)
            Text("Four at most. Picking a fifth takes the place of the oldest.", Modifier.padding(top = 4.dp, bottom = 12.dp), style = MaterialTheme.typography.bodyMedium, color = p.secondary)
            TriageCard(padding = 0) {
                for (t in tools) {
                    val on = t.id in pinned
                    Row(Modifier.toggleable(on, role = Role.Checkbox) { Core.theme.setPinned(t.id, it) }.then(RowPad).heightIn(min = 36.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Icon(t.icon, null, tint = p.accent)
                        Text(title(t), Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
                        if (on) Icon(Icons.Outlined.Check, null, tint = p.accent)
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

/** Where tool/<id> goes. */
@Composable
fun ToolHost(nav: NavHostController, a: Bundle?) {
    val path = a?.getString("path")
    val w = words()
    when (a?.getString("id")) {
        "pdf" -> PdfEditorScreen(nav)
        "clips" -> ClipsScreen(nav)
        "space" -> SpaceScreen(nav)
        "diskmap" -> DiskMapScreen(nav, path)
        "dupes" -> com.alenlvovich.triage.feature.files.WhoseDuplicates()
        "forgotten" -> ForgottenScreen()
        "uninstall" -> UninstallerScreen()
        "startup" -> StartupScreen()
        "network" -> NetworkScreen()
        "ports" -> PortsScreen()
        "history" -> HistoryScreen()
        "drives" -> DrivesScreen()
        "sensors" -> ReportScreen("sensors", "Temperatures and Fans", "How hot the ${w.mac} is, how fast its fans spin, and how hard the graphics chip is working and for which app. Updated every 2 seconds.")
        "alerts" -> ReportScreen("alerts", "All alerts", "Pick what the ${w.mac} should tell you about: a busy processor, full memory, heat, space, battery, or the internet going down. Every paired phone hears about it. With Triage closed, this phone looks about every 15 minutes.")
        "crashes" -> ReportScreen("crashes", "Crash History", "Apps that crashed or froze, and times the whole ${w.mac} went down, with the reason in plain words.")
        "game" -> ReportScreen("game", "Game Stats", "FPS, temperatures, and more from the ${w.mac} while you play, updated every second. Prop the phone beside your keyboard. Show or hide the overlay on the ${w.mac} from here too.")
        "privacy" -> ReportScreen("privacy", "Camera and Mic", "Which app on the ${w.mac} has the camera or mic on right now, and when others used them.")
        "browsers" -> ReportScreen("browsers", "Browser Cleanup", "Clear each browser's cache or cookies, and see which extensions can read every site. Bookmarks, passwords, and history are never touched.")
        "wifi" -> WiFiScreen()
        "sound" -> SoundScreen()
        "tidy" -> TidyScreen()
        "autopilot" -> AutopilotScreen()
        "convert" -> ConverterScreen()
        "rename" -> RenameScreen()
        else -> Unit
    }
}

