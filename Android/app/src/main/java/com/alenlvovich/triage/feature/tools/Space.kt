package com.alenlvovich.triage.feature.tools

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.InsertDriveFile
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Archive
import androidx.compose.material.icons.filled.AudioFile
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.RemoveCircle
import androidx.compose.material.icons.filled.VideoFile
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.Clip
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Place
import com.alenlvovich.triage.core.models.SpaceTarget
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.launch

/** The SF Symbol names the computer sends, as Material icons. */
fun symbolIcon(name: String): ImageVector = when {
    name.startsWith("folder") -> Icons.Filled.Folder
    name.startsWith("photo") -> Icons.Filled.Image
    name.startsWith("film") || name.startsWith("video") -> Icons.Filled.VideoFile
    name.startsWith("waveform") || name.startsWith("music") -> Icons.Filled.AudioFile
    name.startsWith("doc.richtext") || name.startsWith("doc.text") -> Icons.Filled.Description
    name.startsWith("app") -> Icons.Filled.Apps
    name.startsWith("shippingbox") || name.startsWith("archivebox") -> Icons.Filled.Archive
    name.startsWith("chevron.left.forwardslash") -> Icons.Filled.Code
    name.startsWith("trash") -> Icons.Filled.Delete
    else -> Icons.AutoMirrored.Filled.InsertDriveFile
}

/** A tick in front of a row: on, off, or some (a group). */
@Composable
fun Tick(state: Boolean?, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Icon(when (state) { true -> Icons.Filled.CheckCircle; null -> Icons.Filled.RemoveCircle; false -> Icons.Outlined.Circle },
        null, modifier, tint = if (state == false) p.secondary else p.accent)
}

// MARK: Free Up Space (same suggestions as the Mac, with the files behind each one)

object SpacePicks {
    fun cleanable(t: List<SpaceTarget>) = t.filter { it.id != "trash" && it.size > 0 }
    /** Safe ones start picked. */
    fun initial(t: List<SpaceTarget>) = t.filter { it.safe && it.id != "trash" }.flatMap { it.parts }.map { it.path }.toSet()
    fun bytes(t: List<SpaceTarget>, picks: Set<String>) = cleanable(t).flatMap { it.parts }.filter { it.path in picks }.sumOf { it.size }
    /** true all, false none, null some. */
    fun state(t: SpaceTarget, picks: Set<String>): Boolean? {
        val n = t.parts.count { it.path in picks }
        return if (n == 0) false else if (n == t.parts.size) true else null
    }
    fun toggleAll(t: SpaceTarget, picks: Set<String>): Set<String> {
        val all = t.parts.map { it.path }.toSet()
        return if (picks.containsAll(all)) picks - all else picks + all
    }
}

@Composable
fun SpaceScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val w = words(); val name = macName(); val edit = canEdit()
    val scope = rememberCoroutineScope()
    var targets by remember { mutableStateOf<List<SpaceTarget>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    val open = remember { mutableStateMapOf<String, Boolean>() }
    var picks by remember { mutableStateOf<Set<String>>(emptySet()) }
    var confirm by remember { mutableStateOf(false) }
    TitleBar("Free Up Space")

    suspend fun load() {
        loading = true
        s.attempt {
            targets = Core.repo.fetch<List<SpaceTarget>>("space", field = "targets")
            if (picks.isEmpty()) picks = SpacePicks.initial(targets)
        }
        loading = false
    }
    LaunchedEffect(Unit) { load() }
    val picked = SpacePicks.bytes(targets, picks)

    ToolChrome(s, bottom = { if (edit && picks.isNotEmpty()) BottomAction("Move ${Fmt.bytes(picked)} to the ${w.trash}") { confirm = true } }) {
        ToolList(onRefresh = { load() }) {
            if (loading) item(key = "busy") { Busy("Measuring $name…") }
            for (t in SpacePicks.cleanable(targets)) {
                section(key = t.id) {
                    val st = SpacePicks.state(t, picks)
                    Row(Modifier.clickable { open[t.id] = open[t.id] != true }.then(RowPad), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        IconButton(onClick = { picks = SpacePicks.toggleAll(t, picks) }, Modifier.size(32.dp)) { Tick(st) }
                        Icon(symbolIcon(t.symbol), null, Modifier.width(22.dp), tint = if (t.safe) Triage.palette.accent else Triage.palette.heat)
                        Column(Modifier.weight(1f)) {
                            Text(t.title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.text)
                            Text(t.detail, style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary, maxLines = 2)
                        }
                        Text(Fmt.bytes(t.size), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = Triage.palette.text)
                        Icon(if (open[t.id] == true) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, null, tint = Triage.palette.secondary)
                    }
                    AnimatedVisibility(open[t.id] == true) {
                        Column {
                            for (part in t.parts) {
                                RowDivider()
                                Row(Modifier.clickable { picks = if (part.path in picks) picks - part.path else picks + part.path }.then(RowPad).padding(start = 32.dp),
                                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Tick(part.path in picks)
                                    Text(part.name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis, color = Triage.palette.text)
                                    Text(Fmt.bytes(part.size), style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                                }
                            }
                            if (t.count > t.parts.size) { RowDivider(); Quiet("+ ${t.count - t.parts.size} smaller items") }
                        }
                    }
                }
            }
            targets.firstOrNull { it.id == "trash" && it.size > 0 }?.let { trash ->
                section(footer = "Empty it from Tools when you're sure.", key = "trash") {
                    Row(RowPad, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(Icons.Filled.Delete, null, tint = Triage.palette.accent)
                        Text("Trash", Modifier.weight(1f), color = Triage.palette.text)
                        Text(Fmt.bytes(trash.size), color = Triage.palette.secondary)
                    }
                }
            }
        }
    }
    if (confirm) Confirm("Move ${picks.size} items (${Fmt.bytes(picked)}) to the ${w.trash} on $name?", null, "Move to ${w.trash}",
        onDismiss = { confirm = false }) {
        scope.launch {
            s.attempt {
                val d = Core.repo.call("clean", args("paths" to picks.toList()))
                val freed = d.dbl("freed") ?: 0.0
                picks = emptySet()
                launch { load() }
                s.flash(view, "Breathing room: ${Fmt.bytes(freed)} freed. Your ${w.mac} thanks you.", 3000)
            }
        }
    }
}

// MARK: Clipboard (the computer's history, both directions)

@Composable
fun ClipsScreen() {
    val s = rememberToolState()
    val view = LocalView.current
    val name = macName(); val edit = canEdit()
    val clip = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var clips by remember { mutableStateOf<List<Clip>>(emptyList()) }
    TitleBar("Clipboard")
    suspend fun load() { runCatching { Core.repo.fetch<List<Clip>>("clips", field = "clips") }.getOrNull()?.let { clips = it } }
    LaunchedEffect(Unit) { load() }
    fun say(t: String) = scope.launch { s.flash(view, t, 1800) }

    ToolChrome(s) {
        ToolList(onRefresh = { load() }) {
            section(key = "send") {
                Row(Modifier.clickable(enabled = edit) {
                    val t = clip.getText()?.text
                    if (t.isNullOrEmpty()) say("The phone's clipboard is empty")
                    else scope.launch { s.attempt { Core.repo.call("setClipboard", args("text" to t)); say("On $name's clipboard"); load() } }
                }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.AutoMirrored.Filled.Send, null, tint = if (edit) Triage.palette.accent else Triage.palette.secondary)
                    Text("Send phone clipboard to $name", color = if (edit) Triage.palette.accent else Triage.palette.secondary)
                }
            }
            section("$name's clipboard history", key = "history") {
                if (clips.isEmpty()) Quiet("Nothing copied yet.")
                clips.forEachIndexed { i, c ->
                    Column(Modifier.clickable { clip.setText(AnnotatedString(c.text)); say("Copied to phone") }.then(RowPad), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(c.text, maxLines = 3, overflow = TextOverflow.Ellipsis, color = Triage.palette.text)
                        Text(listOfNotNull(c.source?.takeIf { it.isNotEmpty() }, Fmt.date(c.date).takeIf { it.isNotEmpty() }).joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary)
                    }
                    if (i != clips.lastIndex) RowDivider()
                }
            }
        }
    }
}

// MARK: Pickers on the computer (MacFilePicker / FolderChooser)

/** Ordering in a picked folder: folders first, then by name. */
fun pickOrder(e: List<FileEntry>) = e.sortedWith(compareBy<FileEntry>({ if (it.isDir) 0 else 1 }, { it.name.lowercase() }))

/** A full-screen sheet with its own top bar and back handling. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Sheet(title: String, onClose: () -> Unit, onBack: (() -> Unit)? = null, actions: @Composable () -> Unit = {}, content: @Composable () -> Unit) {
    val p = Triage.palette
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        BackHandler(onBack != null) { onBack?.invoke() }
        ThemeBackdrop {
            Column(Modifier.fillMaxSize()) {
                TopAppBar(
                    title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    navigationIcon = {
                        if (onBack != null) IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back") }
                        else IconButton(onClick = onClose) { Icon(Icons.Filled.Close, "Cancel") }
                    },
                    actions = { actions() },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = p.bg, titleContentColor = p.text, navigationIconContentColor = p.accent, actionIconContentColor = p.accent),
                )
                content()
            }
        }
    }
}

/** Pick files on the computer: browse its places and folders, tick what you want. */
@Composable
fun MacFilePicker(title: String = "Choose Files", exts: Set<String>? = null, multiple: Boolean = true, onClose: () -> Unit, onPick: (List<FileEntry>) -> Unit) {
    val name = macName()
    val stack = remember { mutableStateListOf<FileEntry>() }
    val picked = remember { mutableStateMapOf<String, FileEntry>() }
    var places by remember { mutableStateOf<List<Place>>(emptyList()) }
    LaunchedEffect(Unit) { runCatching { Core.repo.fetch<List<Place>>("favorites", field = "places") }.getOrNull()?.let { places = it } }
    val here = stack.lastOrNull()
    val back: (() -> Unit)? = if (stack.isEmpty()) null else ({ stack.removeAt(stack.lastIndex); Unit })
    Sheet(here?.name ?: title, onClose, onBack = back, actions = {
        TextButton(onClick = { onPick(picked.values.sortedBy { it.name.lowercase() }); onClose() }, enabled = picked.isNotEmpty()) {
            Text(if (picked.isEmpty()) "Choose" else "Choose ${picked.size}", fontWeight = FontWeight.SemiBold)
        }
    }) {
        if (here == null) {
            ToolList {
                section("On $name", key = "places") {
                    places.forEachIndexed { i, pl ->
                        FolderRow(symbolIcon(pl.symbol), pl.name) { stack.add(FileEntry(pl.name, pl.path, dir = true)) }
                        if (i != places.lastIndex) RowDivider()
                    }
                }
            }
        } else {
            PickFolder(here.path, { stack.add(it) }) { e ->
                val ok = exts?.contains(e.ext) ?: true
                val on = picked.containsKey(e.path)
                Row(Modifier.clickable(enabled = ok) {
                    if (on) picked.remove(e.path) else { if (!multiple) picked.clear(); picked[e.path] = e }
                }.then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    val a = if (ok) 1f else 0.35f
                    Tick(on, Modifier.size(22.dp))
                    Icon(symbolIcon(e.symbol), null, Modifier.width(22.dp), tint = Triage.palette.secondary.copy(alpha = a))
                    Column(Modifier.weight(1f)) {
                        Text(e.name, maxLines = 1, overflow = TextOverflow.Ellipsis, color = Triage.palette.text.copy(alpha = a))
                        Text(Fmt.bytes(e.size ?: 0.0) + " · " + Fmt.date(e.modified), style = MaterialTheme.typography.bodySmall, color = Triage.palette.secondary.copy(alpha = a))
                    }
                }
            }
        }
    }
}

@Composable
private fun FolderRow(icon: ImageVector, title: String, onClick: () -> Unit) {
    Row(Modifier.clickable(onClick = onClick).then(RowPad), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(icon, null, tint = Triage.palette.accent)
        Text(title, Modifier.weight(1f), color = Triage.palette.text)
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = Triage.palette.secondary)
    }
}

@Composable
private fun PickFolder(path: String, open: (FileEntry) -> Unit, file: @Composable (FileEntry) -> Unit) {
    var entries by remember(path) { mutableStateOf<List<FileEntry>>(emptyList()) }
    var loading by remember(path) { mutableStateOf(true) }
    LaunchedEffect(path) {
        runCatching { Core.repo.fetch<List<FileEntry>>("list", args("path" to path), field = "entries") }.getOrNull()?.let { entries = pickOrder(it) }
        loading = false
    }
    ToolList {
        if (loading) item(key = "busy") { CircularProgressIndicator(Modifier.padding(16.dp)) }
        rows(entries, key = { it.path }, headerKey = path) { e ->
            if (e.isDir) FolderRow(Icons.Filled.Folder, e.name) { open(e) } else file(e)
        }
    }
}

/** Pick a folder on the computer (for scans). */
@Composable
fun FolderChooser(title: String, onClose: () -> Unit, pick: (String) -> Unit) {
    var places by remember { mutableStateOf<List<Place>>(emptyList()) }
    LaunchedEffect(Unit) { runCatching { Core.repo.fetch<List<Place>>("favorites", field = "places") }.getOrNull()?.let { places = it } }
    Sheet(title, onClose) {
        ToolList {
            section(key = "places") {
                places.forEachIndexed { i, pl ->
                    FolderRow(symbolIcon(pl.symbol), pl.name) { pick(pl.path); onClose() }
                    if (i != places.lastIndex) RowDivider()
                }
            }
        }
    }
}
