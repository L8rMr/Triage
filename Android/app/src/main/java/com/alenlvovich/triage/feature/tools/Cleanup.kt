package com.alenlvovich.triage.feature.tools

import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.TextButton
import com.alenlvovich.triage.ui.components.SwipeTint
import com.alenlvovich.triage.ui.components.SwipeRow
import com.alenlvovich.triage.ui.components.SwipeAction
import android.graphics.BitmapFactory
import android.util.Base64
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.feature.home.HelpBar
import com.alenlvovich.triage.feature.home.HelpTip
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import com.alenlvovich.triage.feature.files.LocalFiles
import com.alenlvovich.triage.feature.files.fileWords

/** A setting with a few choices, opened as a menu (a SwiftUI Picker in a List). */
@Composable
fun <T> ChoiceRow(label: String, options: List<Pair<T, String>>, selected: T, enabled: Boolean = true, onSelect: (T) -> Unit) {
    val p = Triage.palette
    var open by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.clickable(enabled = enabled) { open = true }.then(RowPad), verticalAlignment = Alignment.CenterVertically) {
            // the label stays whole; a long choice ("Headphones (PRO X 2 LIGHTSPEED)") shortens on its side
            Text(label, color = p.text, softWrap = false)
            Text(options.firstOrNull { it.first == selected }?.second ?: "", Modifier.weight(1f).padding(start = 12.dp), color = p.secondary,
                textAlign = androidx.compose.ui.text.style.TextAlign.End, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
            Icon(Icons.Filled.UnfoldMore, null, Modifier.padding(start = 4.dp).size(16.dp), tint = p.secondary)
        }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            for ((v, t) in options) DropdownMenuItem(text = { Text(t, fontWeight = if (v == selected) FontWeight.SemiBold else null) }, onClick = { open = false; onSelect(v) })
        }
    }
}

/** A button-like row in a section ("Find duplicates"). */
@Composable
fun ButtonRow(text: String, enabled: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    Text(text, Modifier.clickable(enabled = enabled, onClick = onClick).then(RowPad), fontWeight = FontWeight.SemiBold,
        color = if (enabled) p.accent else p.secondary)
}

// MARK: Duplicate Finder

@Serializable data class DupFile(val path: String, val size: Double = 0.0, val modified: Double = 0.0)

object Dupes {
    enum class Keep { Oldest, Newest, ShortestPath }

    /** Every copy but the one to keep in each group, marked for the Trash. */
    fun marked(groups: List<List<DupFile>>, keep: Keep): Set<String> {
        val out = HashSet<String>()
        for (g in groups) {
            val k = when (keep) {
                Keep.Oldest -> g.minByOrNull { it.modified }
                Keep.Newest -> g.maxByOrNull { it.modified }
                Keep.ShortestPath -> g.minByOrNull { it.path.length }
            }
            for (f in g) if (f.path != k?.path) out.add(f.path)
        }
        return out
    }

    /** A group never loses its last copy. */
    fun canMark(path: String, group: List<String>, marked: Set<String>) = group.any { it != path && it !in marked }

    /** After trashing: drop what went, and groups left with one copy. */
    fun after(groups: List<List<DupFile>>, gone: Collection<String>) = groups.map { g -> g.filter { it.path !in gone } }.filter { it.size > 1 }
}

@Composable
fun DuplicatesScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val src = LocalFiles.current
    val w = fileWords(); val edit = w.canEdit; val home = w.home
    val scope = rememberCoroutineScope()
    var groups by remember { mutableStateOf<List<List<DupFile>>>(emptyList()) }
    var running by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("") }
    var minMB by remember { mutableStateOf(1.0) }
    var root by remember { mutableStateOf<String?>(null) }
    var marked by remember { mutableStateOf<Set<String>>(emptySet()) }
    var started by remember { mutableStateOf(false) }
    var choosing by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    var keepMenu by remember { mutableStateOf(false) }
    val markedBytes = groups.flatten().filter { it.path in marked }.sumOf { it.size }

    suspend fun state() {
        s.attempt {
            val d = src.call("toolScan", args("kind" to "dupes", "action" to "state"))
            val was = running
            running = d.bool("running") ?: false
            status = d.str("status") ?: ""
            val g: List<List<DupFile>> = d.list("groups")
            if (g != groups || (was && !running)) { groups = g; marked = emptySet() }
            if (running) started = true
        }
    }
    LaunchedEffect(Unit) { state() }
    // while a scan runs, ask how it's going
    LaunchedEffect(running) { while (running) { delay(900); state() } }

    HelpBar("Duplicate Finder", "Finds files whose contents are identical, byte for byte. One copy of each always stays; the rest go to the ${w.trash}.")
    ToolChrome(s, bottom = {
        if (edit && marked.isNotEmpty() && !running)
            BottomAction("Move ${marked.size} copies (${Fmt.bytes(markedBytes)}) to the ${w.trash}", danger = true) { confirm = true }
    }) {
        ToolList {
            section(footer = if (running) status.ifEmpty { "Looking…" } else "Files count as duplicates only when their contents are identical, byte for byte.", key = "setup") {
                Row(Modifier.clickable { choosing = true }.then(RowPad)) {
                    Text("Look in", Modifier.weight(1f), color = Triage.palette.text)
                    Text(root?.let { fileName(it) } ?: if (src.phone) "This whole phone" else "Your home folder", color = Triage.palette.secondary)
                }
                RowDivider()
                ChoiceRow("Ignore files under", listOf(0.1 to "100 KB", 1.0 to "1 MB", 10.0 to "10 MB", 100.0 to "100 MB"), minMB) { minMB = it }
                RowDivider()
                ButtonRow(if (running) "Stop" else if (started) "Scan again" else "Find duplicates") {
                    scope.launch {
                        if (running) { runCatching { src.call("toolScan", args("kind" to "dupes", "action" to "stop")) }; state() }
                        else {
                            started = true
                            val a = mutableListOf<Pair<String, Any?>>("kind" to "dupes", "action" to "start", "minMB" to minMB)
                            root?.let { a.add("root" to it) }
                            runCatching { src.call("toolScan", args(*a.toTypedArray())) }
                            delay(900); state()
                        }
                    }
                }
            }
            if (groups.isNotEmpty()) {
                section(footer = "${groups.size} ${if (groups.size == 1) "file has" else "files have"} extra copies. Tick the ones you don't need, or keep one of each:", key = "keep") {
                    Box {
                        ButtonRow("Keep one of each…") { keepMenu = true }
                        DropdownMenu(keepMenu, onDismissRequest = { keepMenu = false }) {
                            for ((k, t) in listOf(Dupes.Keep.Oldest to "The oldest copy", Dupes.Keep.Newest to "The newest copy", Dupes.Keep.ShortestPath to "The one with the shortest path"))
                                DropdownMenuItem(text = { Text(t) }, onClick = { keepMenu = false; marked = Dupes.marked(groups, k) })
                        }
                    }
                }
                groups.forEachIndexed { gi, g ->
                    section(fileName(g.firstOrNull()?.path ?: "") + " · " + Fmt.bytes(g.firstOrNull()?.size ?: 0.0) + " × ${g.size}", key = "g$gi") {
                        g.forEachIndexed { i, f ->
                            val on = f.path in marked
                            Row(Modifier.clickable {
                                if (on) marked = marked - f.path
                                else if (Dupes.canMark(f.path, g.map { it.path }, marked)) marked = marked + f.path
                                else scope.launch { s.flash(view, "That's the last copy, so it stays") }
                            }.then(RowPad),
                                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                Icon(if (on) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, if (on) "Goes to the ${w.trash}" else "Stays",
                                    tint = if (on) Triage.palette.accent else Triage.palette.secondary)
                                Column {
                                    Text(folderOf(f.path, home), maxLines = 2, style = MaterialTheme.typography.bodyMedium, color = Triage.palette.text)
                                    Text("Modified " + Fmt.date(f.modified), style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                                }
                            }
                            if (i != g.lastIndex) RowDivider()
                        }
                    }
                }
            } else if (started && !running) item(key = "none") { Quiet("No duplicates found.") }
        }
    }
    if (choosing) FolderChooser("Look in", onClose = { choosing = false }) { root = it }
    if (confirm) Confirm("Move ${marked.size} duplicate copies to the ${w.trash}?", "One copy of every file stays. You can put them back from the ${w.trash}${if (src.phone) " for 30 days" else " on the ${w.short}"}.",
        "Move to ${w.trash}", onDismiss = { confirm = false }) {
        scope.launch {
            s.attempt {
                val done = src.call("trash", args("paths" to marked.toList(), "groups" to groups.map { g -> g.map { it.path } })).strings("trashed")
                groups = Dupes.after(groups, done)
                marked = marked - done.toSet()
                s.flash(view, "Moved ${done.size} to the ${w.trash}")
            }
        }
    }
}

// MARK: Forgotten Files

@Serializable data class Forgotten(val path: String, val size: Double = 0.0, val used: Double = 0.0)

@Composable
fun ForgottenScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val src = LocalFiles.current
    val w = fileWords(); val edit = w.canEdit; val home = w.home
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<Forgotten>>(emptyList()) }
    var running by remember { mutableStateOf(false) }
    var months by remember { mutableStateOf(12) }
    var minMB by remember { mutableStateOf(50) }
    var picks by remember { mutableStateOf<Set<String>>(emptySet()) }
    var confirm by remember { mutableStateOf(false) }
    var searched by remember { mutableStateOf(false) }

    HelpBar("Forgotten Files", if (src.phone) "Big files on this phone that haven't changed in a long time: good candidates to delete or send to a computer." else "Big files in your home folder you haven't opened in a long time: good candidates to delete or move off.")
    ToolChrome(s, bottom = {
        if (edit && picks.isNotEmpty()) BottomAction("Move ${picks.size} to the ${w.trash}", danger = true) { confirm = true }
    }) {
        ToolList {
            section(footer = if (src.phone) "Android doesn't keep when a file was last opened, so this goes by when it last changed." else "Big files in your home folder that you haven't opened in a long time.", key = "setup") {
                ChoiceRow(if (src.phone) "Not changed in" else "Not opened in", listOf(6 to "6 months", 12 to "1 year", 24 to "2 years", 36 to "3 years"), months) { months = it }
                RowDivider()
                ChoiceRow("Bigger than", listOf(10 to "10 MB", 50 to "50 MB", 200 to "200 MB", 1000 to "1 GB"), minMB) { minMB = it }
                RowDivider()
                ButtonRow(if (running) "Searching…" else "Find forgotten files", enabled = !running) {
                    scope.launch {
                        searched = true; running = true; picks = emptySet()
                        s.attempt {
                            var d = src.call("toolScan", args("kind" to "forgotten", "action" to "start", "months" to months, "minMB" to minMB))
                            while (d.bool("running") == true) {
                                delay(800)
                                d = src.call("toolScan", args("kind" to "forgotten", "action" to "state"))
                            }
                            items = d.list("items")
                        }
                        running = false
                    }
                }
            }
            if (items.isNotEmpty()) {
                rows(items, key = { it.path }, header = "${plural(items.size, "file")} · ${Fmt.bytes(items.sumOf { it.size })}", headerKey = "items") { f ->
                    val on = f.path in picks
                    Row(Modifier.clickable { picks = if (on) picks - f.path else picks + f.path }.then(RowPad),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Tick(on)
                        Column(Modifier.weight(1f)) {
                            Text(fileName(f.path), maxLines = 1, overflow = TextOverflow.Ellipsis, color = Triage.palette.text)
                            Text(folderOf(f.path, home) + (if (src.phone) " · last changed " else " · last opened ") + Fmt.date(f.used), maxLines = 1, overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                        }
                        Text(Fmt.bytes(f.size), style = MaterialTheme.typography.bodyMedium, color = Triage.palette.text)
                    }
                }
            } else if (searched && !running) item(key = "none") { Quiet("Nothing forgotten that big. Nice.") }
        }
    }
    if (confirm) Confirm("Move ${picks.size} files to the ${w.trash}?", null, "Move to ${w.trash}", onDismiss = { confirm = false }) {
        scope.launch {
            s.attempt {
                val done = src.call("trash", args("paths" to picks.toList())).strings("trashed").toSet()
                items = items.filter { it.path !in done }
                picks = picks - done
                s.flash(view, "Moved ${done.size} to the ${w.trash}")
            }
        }
    }
}

// MARK: App Uninstaller

@Serializable data class Installed(
    val path: String, val name: String, val size: Double = 0.0, val leftovers: Int = 0, val leftoverBytes: Double = 0.0,
    val version: String? = null, val bundleID: String? = null, val used: Double? = null,
)

object Uninstall {
    fun shown(apps: List<Installed>, query: String, bySize: Boolean): List<Installed> {
        val f = if (query.isEmpty()) apps else apps.filter { it.name.contains(query, ignoreCase = true) }
        return if (bySize) f.sortedByDescending { it.size + it.leftoverBytes } else f
    }
    fun detail(a: Installed) = listOfNotNull(
        a.version?.let { "v$it" }, a.used?.takeIf { it > 946684800 }?.let { "used " + Fmt.date(it) } ?: "never opened",
        if (a.leftovers > 0) "${a.leftovers} leftovers" else null,
    ).joinToString(" · ")
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun UninstallerScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val edit = canEdit()
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current
    var apps by remember { mutableStateOf<List<Installed>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var query by remember { mutableStateOf("") }
    var bySize by remember { mutableStateOf(true) }
    var sortMenu by remember { mutableStateOf(false) }
    var removing by remember { mutableStateOf<Installed?>(null) }
    var round by remember { mutableStateOf(0) }

    suspend fun load(refresh: Boolean) {
        try {
            val d = Core.repo.call("toolApps", args("refresh" to refresh))
            apps = d.list("apps"); loading = d.bool("loading") ?: false
        } catch (e: kotlinx.coroutines.CancellationException) { throw e } catch (e: Exception) { s.fail(e); loading = false }
    }
    LaunchedEffect(round) { load(round > 0); while (loading) { delay(1000); load(false) } }

    TitleBar("App Uninstaller") {
        Box {
            IconButton(onClick = { sortMenu = true }) { Icon(Icons.AutoMirrored.Filled.Sort, "Sort") }
            DropdownMenu(sortMenu, onDismissRequest = { sortMenu = false }) {
                DropdownMenuItem(text = { Text("Biggest first", fontWeight = if (bySize) FontWeight.SemiBold else null) }, onClick = { sortMenu = false; bySize = true })
                DropdownMenuItem(text = { Text("A to Z", fontWeight = if (!bySize) FontWeight.SemiBold else null) }, onClick = { sortMenu = false; bySize = false })
            }
        }
        HelpTip("Uninstalling takes the settings and caches an app left behind too. Everything goes to the ${w.trash}.")
    }
    ToolChrome(s) {
        ToolList(onRefresh = { round++ }) {
            item(key = "search") {
                com.alenlvovich.triage.ui.components.SearchField(query, { query = it }, "Find an app", Modifier.padding(bottom = 14.dp))
            }
            if (loading) item(key = "busy") { Busy("Measuring apps…") }
            rows(Uninstall.shown(apps, query, bySize), key = { it.path }, headerKey = "apps") { a ->
                var menu by remember { mutableStateOf(false) }
                // the iPhone's swipe: Uninstall from the right; long-press opens the same thing
                SwipeRow(trailing = if (edit) listOf(SwipeAction("Uninstall", SwipeTint.destructive) { removing = a }) else emptyList()) { Box {
                    Row(Modifier.combinedClickable(enabled = edit, onClick = {}, onLongClick = { haptic.performHapticFeedback(HapticFeedbackType.LongPress); menu = true })
                        .padding(horizontal = 16.dp, vertical = 10.dp).fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        AppIcon(a.path)
                        Column(Modifier.weight(1f)) {
                            Text(a.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.text)
                            Text(Uninstall.detail(a), style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(Fmt.bytes(a.size + a.leftoverBytes), style = MaterialTheme.typography.bodyMedium, color = Triage.palette.text)
                            if (edit) TextButton(onClick = { removing = a }, contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 8.dp)) { Text("Uninstall", color = Triage.palette.warn) }
                        }
                    }
                    DropdownMenu(menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text("Uninstall…", color = Triage.palette.warn) }, leadingIcon = { Icon(Icons.Filled.Delete, null, tint = Triage.palette.warn) },
                            onClick = { menu = false; removing = a })
                    }
                } }
            }
        }
    }
    removing?.let { a ->
        Confirm("Uninstall ${a.name}?",
            if (w.pc) "Its own uninstaller opens on the PC, and finishes there." else "The app (${Fmt.bytes(a.size)}) and ${a.leftovers} leftover item${if (a.leftovers == 1) "" else "s"} (${Fmt.bytes(a.leftoverBytes)}) go to the ${w.trash}. ${Core.links.onScreen.putBack}",
            "Uninstall ${a.name}", onDismiss = { removing = null }) {
            scope.launch {
                s.attempt {
                    Core.repo.call("uninstallApp", args("path" to a.path, "confirm" to "REMOVE"))
                    apps = apps.filter { it.path != a.path }
                    s.flash(view, if (w.pc) "${a.name}'s own uninstaller is open on the PC" else "${a.name} is in the ${w.trash}", 3500)
                }
            }
        }
    }
}

/** The computer's own app icon, fetched as a thumbnail. */
@Composable
fun AppIcon(path: String) {
    var img by remember(path) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(path) {
        if (img != null) return@LaunchedEffect
        val b = runCatching { Core.repo.call("thumb", args("path" to path, "size" to 96)).str("jpg") }.getOrNull() ?: return@LaunchedEffect
        img = runCatching { Base64.decode(b, Base64.DEFAULT).let { BitmapFactory.decodeByteArray(it, 0, it.size)?.asImageBitmap() } }.getOrNull()
    }
    val i = img
    if (i != null) Image(i, null, Modifier.size(34.dp)) else Icon(Icons.Filled.Apps, null, Modifier.size(34.dp), tint = Triage.palette.secondary)
}

