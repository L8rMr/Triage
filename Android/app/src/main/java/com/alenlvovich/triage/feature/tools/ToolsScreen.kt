package com.alenlvovich.triage.feature.tools

import android.net.Uri
import android.os.Bundle
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.AutoFixHigh
import androidx.compose.material.icons.filled.Autorenew
import androidx.compose.material.icons.filled.BugReport
import androidx.compose.material.icons.filled.DeveloperBoard
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.SportsEsports
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Coffee
import androidx.compose.material.icons.filled.ContentPaste
import androidx.compose.material.icons.filled.Dashboard
import androidx.compose.material.icons.filled.DeleteForever
import androidx.compose.material.icons.filled.DeleteSweep
import androidx.compose.material.icons.filled.DesktopAccessDisabled
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.DriveFileRenameOutline
import androidx.compose.material.icons.filled.FileCopy
import androidx.compose.material.icons.filled.HealthAndSafety
import androidx.compose.material.icons.filled.HistoryToggleOff
import androidx.compose.material.icons.filled.Layers
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.MoveToInbox
import androidx.compose.material.icons.filled.NetworkCheck
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.navArgument
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.feature.files.ClipsScreen
import com.alenlvovich.triage.feature.files.FilesRoutes
import com.alenlvovich.triage.feature.files.PdfEditorScreen
import com.alenlvovich.triage.feature.files.SpaceScreen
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

/** One tool on the list: where it goes, its icon, its line. */
data class ToolEntry(val id: String, val title: String, val icon: ImageVector, val blurb: String)

fun toolSections(mac: String): List<Pair<String, List<ToolEntry>>> = listOf(
    "Everyday" to listOf(
        ToolEntry("pdf", "PDF Editor", Icons.Filled.PictureAsPdf, "Mark up, sign, redact, fill, and rearrange"),
        ToolEntry("convert", "Converter", Icons.Filled.Autorenew, "Images, PDFs, documents, audio, video, data"),
        ToolEntry("rename", "Batch Rename", Icons.Filled.DriveFileRenameOutline, "Patterns, numbering, find and replace"),
        ToolEntry("clips", "Clipboard", Icons.Filled.ContentPaste, "The $mac's clipboard history"),
        ToolEntry("tidy", "Tidy Downloads", Icons.Filled.MoveToInbox, "Sort loose downloads into folders"),
        ToolEntry("autopilot", "Folder Autopilot", Icons.Filled.AutoFixHigh, "Rules that tidy folders on their own"),
        ToolEntry("wifi", "Wi-Fi", Icons.Filled.Wifi, "The $mac's network, signal, and nearby networks"),
        ToolEntry("sound", "Sound Mixer", Icons.Filled.Tune, "Volume for every app and the output"),
        ToolEntry("game", "Game Stats", Icons.Filled.SportsEsports, "FPS and temperatures while you play"),
        ToolEntry("privacy", "Camera and Mic", Icons.Filled.Videocam, "Which app has them on, and which had them before"),
    ),
    "Make room" to listOf(
        ToolEntry("space", "Free Up Space", Icons.Filled.AutoAwesome, "Cleanup suggestions, safe and undoable"),
        ToolEntry("diskmap", "Disk Map", Icons.Filled.Dashboard, "What's eating the disk, as a map"),
        ToolEntry("dupes", "Duplicate Finder", Icons.Filled.FileCopy, "Identical files, keep just one"),
        ToolEntry("forgotten", "Forgotten Files", Icons.Filled.HistoryToggleOff, "Big files you haven't opened in ages"),
        ToolEntry("uninstall", "App Uninstaller", Icons.Filled.DeleteSweep, "Remove apps and what they leave behind"),
        ToolEntry("browsers", "Browser Cleanup", Icons.Filled.Public, "Cache, cookies, and nosy extensions"),
    ),
    "Fix a slow $mac" to listOf(
        ToolEntry(Routes.HEART, "Heart monitor", Icons.Filled.MonitorHeart, "How hard the $mac is working right now"),
        ToolEntry(Routes.APPS, "Apps", Icons.Filled.Layers, "What's running, and quit what's stuck"),
        ToolEntry("history", "Health History", Icons.AutoMirrored.Filled.ShowChart, "Heart rate over days, peaks, and a report card"),
        ToolEntry("startup", "Startup Items", Icons.Filled.PowerSettingsNew, "What opens at login or runs in the background"),
        ToolEntry("network", "Network by App", Icons.Filled.NetworkCheck, "Who's uploading and downloading right now"),
        ToolEntry("ports", "Servers & Ports", Icons.Filled.Dns, "Local servers and Docker, with one-tap stop"),
        ToolEntry("drives", "Drive Health", Icons.Filled.HealthAndSafety, "SMART status, wear, hours, and temperature"),
        ToolEntry("sensors", "GPU, Fans, and Sensors", Icons.Filled.DeveloperBoard, "Graphics use, fan speeds, and temperatures"),
        ToolEntry("alerts", "Alerts", Icons.Filled.Notifications, "Pick what to watch, and hear about it here"),
        ToolEntry("crashes", "Crash History", Icons.Filled.BugReport, "What crashed, when, and why"),
    ),
)

@Composable
fun ToolsScreen(nav: NavHostController) {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words()
    val name = macName()
    val edit = canEdit()
    val scope = rememberCoroutineScope()
    val link by Core.repo.link.collectAsState()
    val v by link.vitals.collectAsState()
    var askSleep by remember { mutableStateOf(false) }
    var askEmpty by remember { mutableStateOf(false) }
    var reallyEmpty by remember { mutableStateOf(false) }

    HelpBar(null, "Every Triage tool from the ${w.mac}, run from here. Things that delete go to the ${w.mac}'s ${w.trash} first, so they can be undone.")

    fun act(op: String, done: String, a: kotlinx.serialization.json.JsonObject = args()) = scope.launch {
        s.attempt { Core.repo.call(op, a); s.flash(view, done) }
    }

    val ops by link.ops.collectAsState()
    val hiddenTools by Core.theme.hidden.collectAsState()
    ToolChrome(s) {
        ToolList {
            for ((title, all) in toolSections(w.mac)) {
                val tools = all.filter { "tool.${it.id}" !in hiddenTools && (it.id != "game" || "toolGame" in ops) }
                if (tools.isEmpty()) continue
                section(title, key = title) {
                    tools.forEachIndexed { i, t ->
                        ToolRow(t) {
                            when (t.id) {
                                Routes.HEART, Routes.APPS -> nav.navigate(t.id)
                                // these three are the Files feature's screens
                                "pdf" -> nav.navigate(FilesRoutes.PDF)
                                "clips" -> nav.navigate(FilesRoutes.CLIPS)
                                "space" -> nav.navigate(FilesRoutes.SPACE)
                                else -> nav.openTool(t.id)
                            }
                        }
                        if (i != tools.lastIndex) RowDivider()
                    }
                }
            }
            section(name, footer = if (edit) "Keep awake stops the ${w.mac} from sleeping while you're away, so it stays reachable."
                                   else "View only. Turn on Full control in Triage › Settings › iPhone on the ${w.mac} for these.", key = "computer") {
                KeepAwakeRow(v, s)
                if (edit) {
                    RowDivider(); ActionRow(Icons.Filled.DesktopAccessDisabled, "Turn off display") { act("sleepDisplay", "Display off") }
                    RowDivider(); ActionRow(Icons.Filled.Bedtime, "Put to sleep") { askSleep = true }
                    RowDivider(); ActionRow(Icons.Filled.DeleteForever, "Empty ${w.trash}", Triage.palette.warn) { askEmpty = true }
                }
            }
        }
    }

    if (askSleep) Confirm("Put $name to sleep?", "The phone loses its connection until the ${w.mac} wakes up.", "Sleep", danger = false,
        onDismiss = { askSleep = false }) { act("sleepMac", "Sleeping") }
    // two steps on purpose: emptying the Trash can't be undone
    if (askEmpty) Confirm("Empty the ${w.trash} on $name?", "Everything in it is deleted for good.", "Continue",
        onDismiss = { askEmpty = false }) { reallyEmpty = true }
    if (reallyEmpty) Confirm("This can't be undone", "Files in the ${w.trash} on $name will be permanently deleted.", "Empty ${w.trash}",
        onDismiss = { reallyEmpty = false }) { act("emptyTrash", "${w.trash} emptied", args("confirm" to "EMPTY")) }
}

@Composable
private fun ToolRow(t: ToolEntry, onClick: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.clickable(onClick = onClick).then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(t.icon, null, tint = p.accent)
        Column(Modifier.weight(1f)) {
            Text(t.title, style = MaterialTheme.typography.bodyLarge, color = p.text)
            Text(t.blurb, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = p.secondary)
    }
}

@Composable
fun ActionRow(icon: ImageVector, title: String, color: Color = Triage.palette.accent, onClick: () -> Unit) {
    Row(Modifier.clickable(onClick = onClick).then(RowPad).padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(icon, null, tint = color)
        Text(title, style = MaterialTheme.typography.bodyLarge, color = color)
    }
}

@Composable
private fun KeepAwakeRow(v: Vitals?, s: ToolState) {
    val p = Triage.palette
    val scope = rememberCoroutineScope()
    Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(Icons.Filled.Coffee, null, tint = p.accent)
        Text("Keep awake", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, color = p.text)
        Switch(checked = v?.keepAwake ?: false, onCheckedChange = { on -> scope.launch { s.attempt { Core.repo.call("keepAwake", args("on" to on)) } } })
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
        "dupes" -> DuplicatesScreen()
        "forgotten" -> ForgottenScreen()
        "uninstall" -> UninstallerScreen()
        "startup" -> StartupScreen()
        "network" -> NetworkScreen()
        "ports" -> PortsScreen()
        "history" -> HistoryScreen()
        "drives" -> DrivesScreen()
        "sensors" -> ReportScreen("sensors", "GPU, Fans, and Sensors", "How hard the graphics chip is working and for which app, how fast the fans spin, and how hot the ${w.mac} is. Updated every 2 seconds.")
        "alerts" -> ReportScreen("alerts", "Alerts", "Pick what the ${w.mac} should tell you about: a busy processor, full memory, heat, space, battery, or the internet going down. Every paired phone hears about it, even with Triage closed.")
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

