package com.alenlvovich.triage.feature.files

import androidx.compose.material.icons.outlined.Info
import com.alenlvovich.triage.ui.components.SwipeTint
import com.alenlvovich.triage.ui.components.SwipeRow
import com.alenlvovich.triage.ui.components.SwipeAction
import android.webkit.MimeTypeMap
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.CreateNewFolder
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Draw
import androidx.compose.material.icons.filled.Autorenew
import androidx.compose.material.icons.filled.DriveFileRenameOutline
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.UploadFile
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.FileCopy
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.feature.tools.openTool
import com.alenlvovich.triage.core.files.PhoneDrive
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import androidx.compose.material.icons.filled.Restore
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.decodeOrNull
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import java.io.File
import java.time.LocalDate

private const val PRO = "Remote files"

/** One folder on the computer (FolderScreen in FilesScreen.swift): browse, search, sort, open, share, upload, change. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun FolderScreen(nav: NavHostController, path: String, global: Boolean = false, initialQuery: String? = null) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val deliver = rememberDeliver(c)
    val prefs = Core.prefs
    val src = LocalFiles.current
    val w = fileWords()
    val macName = w.name
    val canEdit = w.canEdit
    // the phone's own files need no computer, so no license either
    fun allow() = src.phone || Core.pro.allow(PRO)
    val inTrash = src.phone && "/${PhoneDrive.TRASH}" in path

    var grid by remember { mutableStateOf(prefs.bool("files.grid")) }
    var sort by remember { mutableStateOf(FileSort.of(prefs.string("files.sort"))) }
    var hidden by remember { mutableStateOf(prefs.bool("files.hidden")) }

    var entries by remember { mutableStateOf<List<FileEntry>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var results by remember { mutableStateOf<List<FileEntry>?>(null) }
    var selection by remember { mutableStateOf(setOf<String>()) }
    var selecting by remember { mutableStateOf(false) }
    var inspected by remember { mutableStateOf<FileEntry?>(null) }
    var menuFor by remember { mutableStateOf<String?>(null) }
    var topMenu by remember { mutableStateOf(false) }
    var renaming by remember { mutableStateOf<FileEntry?>(null) }
    var newName by remember { mutableStateOf("") }
    var makingFolder by remember { mutableStateOf(false) }
    var pickOp by remember { mutableStateOf<String?>(null) }
    var pickItems by remember { mutableStateOf<List<FileEntry>>(emptyList()) }
    var confirmTrash by remember { mutableStateOf<List<FileEntry>?>(null) }
    var preview by remember { mutableStateOf<Pair<File, FileEntry>?>(null) }
    var editing by remember { mutableStateOf<PdfSource?>(null) }

    val shown = sortEntries(results ?: entries, sort)
    val picked = shown.filter { it.id in selection }
    val title = if (results != null) "Results" else Paths.name(path)

    fun link() = Core.links.active.value

    suspend fun load() {
        loading = true
        try {
            val d = src.call("list", args("path" to path, "hidden" to hidden))
            entries = (d["entries"] ?: JsonArray(emptyList())).decodeOrNull<List<FileEntry>>() ?: emptyList()
        } catch (e: Exception) { c.fail(e) }
        loading = false
    }

    suspend fun search() {
        val q = query.trim()
        if (q.isEmpty()) { results = null; return }
        loading = true
        val a = mutableMapOf<String, Any?>("q" to q, "limit" to 200)
        if (!global) a["scope"] = path
        runCatching { src.call("search", args(*a.toList().toTypedArray())) }.getOrNull()?.let { d ->
            results = (d["hits"] ?: JsonArray(emptyList())).decodeOrNull<List<FileEntry>>() ?: emptyList()
        }
        loading = false
    }

    /** After a change: redo the search if we're showing results, else reload the folder. */
    suspend fun refresh() { if (results != null) search() else load() }

    suspend fun fetch(items: List<FileEntry>): List<File> {
        if (!allow()) return emptyList()
        val out = mutableListOf<File>()
        for ((i, e) in items.withIndex()) {
            if (!src.phone) c.busy = FileWords.getting(i, items.size, e.name)
            c.progress = 0.0
            try {
                out += src.get(e.path, { PhoneFiles.downloadTarget(ctx, e.path) }) { c.progress = it }
            } catch (x: Exception) { c.fail(x); break }
        }
        c.busy = null
        return out
    }

    fun openFile(e: FileEntry) = scope.launch { fetch(listOf(e)).firstOrNull()?.let { preview = it to e } }
    fun editPdf(e: FileEntry) = scope.launch { fetch(listOf(e)).firstOrNull()?.let { editing = PdfSource(it, e.path) } }

    /** Computer → phone: download, then share or save. */
    fun save(items: List<FileEntry>) = scope.launch {
        val files = fetch(items)
        if (files.isEmpty()) return@launch
        if (src.phone) PhoneFiles.share(ctx, files) else deliver.files = files
        selecting = false; selection = emptySet()
    }

    fun simple(op: String, e: FileEntry, done: String) {
        if (!allow()) return
        scope.launch {
            try { src.call(op, args("path" to e.path)); c.say(done) } catch (x: Exception) { c.fail(x) }
        }
    }

    fun rename(e: FileEntry, to: String) {
        if (!allow()) return
        scope.launch {
            if (!src.phone && !link().canRenameFiles) { c.error = "Update Triage on your ${if (link().isPC) "PC" else "Mac"} to rename files from the phone."; return@launch }
            try { src.call("rename", args("path" to e.path, "name" to to)); refresh() } catch (x: Exception) { c.fail(x) }
        }
    }

    fun mkdir(n: String) {
        if (!allow()) return
        scope.launch { try { src.call("mkdir", args("dir" to path, "name" to n)); load() } catch (x: Exception) { c.fail(x) } }
    }

    fun runOp(op: String, items: List<FileEntry>, dir: String) {
        if (!allow()) return
        scope.launch {
            try {
                val d = src.call(op, args("paths" to items.map { it.path }, "dir" to dir))
                val ok = (d["done"] as? JsonArray)?.size ?: 0
                c.say(FileWords.movedOrCopied(op, ok, dir))
                selecting = false; selection = emptySet()
                refresh()
            } catch (x: Exception) { c.fail(x) }
        }
    }

    fun trash(items: List<FileEntry>) {
        if (!allow()) return
        scope.launch {
            try {
                val d = src.call("trash", args("paths" to items.map { it.path }))
                val done = (d["trashed"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content }?.toSet() ?: emptySet()
                val freed = items.filter { it.path in done }.mapNotNull { it.size }.sum()
                c.say(if (inTrash) "Deleted" else "${com.alenlvovich.triage.core.models.Fmt.bytes(freed)} moved to the ${w.trash}")
                entries = entries.filter { it.path !in done }
                results = results?.filter { it.path !in done }
                selecting = false; selection = emptySet(); inspected = null
            } catch (x: Exception) { c.fail(x) }
        }
    }

    fun putBack(items: List<FileEntry>) {
        scope.launch {
            try {
                val n = (src.call("untrash", args("paths" to items.map { it.path }))["done"] as? JsonArray)?.size ?: 0
                c.say("Put back $n item${if (n == 1) "" else "s"}"); selecting = false; selection = emptySet(); inspected = null; load()
            } catch (x: Exception) { c.fail(x) }
        }
    }

    /** This phone → a computer's Downloads. */
    fun sendTo(l: MacLink, items: List<FileEntry>) {
        if (!Core.pro.allow(PRO)) return
        scope.launch {
            var sent = 0
            for (e in items) {
                c.busy = "Sending ${e.name}…"; c.progress = 0.0
                try {
                    withContext(Dispatchers.IO) {
                        val dir = l.call("favorites")["places"].let { (it as? JsonArray)?.decodeOrNull<List<com.alenlvovich.triage.core.models.Place>>() }?.firstOrNull { it.name == "Downloads" }?.path ?: "~/Downloads"
                        val f = src.get(e.path, { File("") }) {}
                        f.inputStream().use { l.upload(it, f.length(), e.name, dir) { p -> c.progress = p } }
                    }
                    sent++
                } catch (x: Exception) { c.fail(x); break }
            }
            c.busy = null; selecting = false; selection = emptySet()
            if (sent > 0) c.say("Sent $sent file${if (sent == 1) "" else "s"} to Downloads on ${l.macName.value}")
        }
    }

    /** Phone → computer: anything the system picker can reach (this phone, Drive, other apps). */
    val pickFiles = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isEmpty() || !allow()) return@rememberLauncherForActivityResult
        scope.launch {
            var sent = 0
            for (u in uris) {
                val name = PhoneFiles.nameOf(ctx, u)
                c.busy = "Sending $name…"; c.progress = 0.0
                // straight from the file, a piece at a time (a big video no longer fails with "Couldn't read")
                try {
                    withContext(Dispatchers.IO) {
                        val input = ctx.contentResolver.openInputStream(u) ?: throw java.io.IOException("Couldn't read $name")
                        input.use { link().upload(it, PhoneFiles.sizeOf(ctx, u), name, path) { p -> c.progress = p } }
                    }
                    sent++
                } catch (x: Exception) { c.fail(x) }
            }
            c.busy = null
            if (sent > 0) { c.say(FileWords.sent(sent, macName)); load() }
        }
    }
    val pickPhotos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { uris ->
        if (uris.isEmpty() || !allow()) return@rememberLauncherForActivityResult
        scope.launch {
            var sent = 0
            for ((i, u) in uris.withIndex()) {
                val ext = ctx.contentResolver.getType(u)?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) } ?: "jpg"
                val name = FileWords.photoName(LocalDate.now(), i + 1, ext)
                c.busy = "Sending ${i + 1} of ${uris.size}…"; c.progress = 0.0
                try {
                    withContext(Dispatchers.IO) {
                        val input = ctx.contentResolver.openInputStream(u) ?: throw java.io.IOException("Couldn't read $name")
                        input.use { link().upload(it, PhoneFiles.sizeOf(ctx, u), name, path) { p -> c.progress = p } }
                    }
                    sent++
                } catch (x: Exception) { c.fail(x) }
            }
            c.busy = null
            if (sent > 0) { c.say("Sent $sent to $macName"); load() }
        }
    }

    fun actions(e: FileEntry): List<FileAction> {
        val a = mutableListOf<FileAction>()
        if (!e.isDir) {
            a += FileAction("Open", Icons.Filled.Visibility) { openFile(e) }
            a += FileAction(if (src.phone) "Share" else "Share or Save to Phone", Icons.Filled.Share) { save(listOf(e)) }
            if (FileWords.isPdf(e) && !src.phone) a += FileAction("Sign or Edit PDF", Icons.Filled.Draw) { editPdf(e) }
            if (!src.phone && canEdit) a += FileAction("Convert…", Icons.Filled.Autorenew) { com.alenlvovich.triage.feature.tools.ConvertThis.file = e; nav.openTool("convert") }
        }
        if (results != null) a += FileAction("Show Enclosing Folder", Icons.Filled.Folder) { nav.navigate(folderRoute(Paths.parent(e.path), phone = src.phone)) }
        a += FileAction("Copy Path", Icons.Filled.Link) { PhoneClipboard.copy(ctx, e.path); c.say("Path copied") }
        if (inTrash) return a.filter { it.title == "Open" } + listOf(
            FileAction("Put Back", Icons.Filled.Restore) { putBack(listOf(e)) },
            FileAction("Delete for Good", Icons.Filled.Delete, destructive = true) { confirmTrash = listOf(e) })
        if (src.phone && !e.isDir) for (l in Core.links.live.filter { it.phase.value == Phase.Ready && it.mode.value == "full" })
            a += FileAction("Send to ${l.macName.value}", Icons.Filled.Computer) { sendTo(l, listOf(e)) }
        if (canEdit) {
            if (!src.phone) {
                a += FileAction("Open on ${w.short}", Icons.Filled.Computer) { simple("open", e, "Opened on $macName") }
                a += FileAction("Show in ${w.finder} on ${w.short}", Icons.Filled.Search) { simple("reveal", e, "Shown in ${w.finder}") }
            }
            if (e.trashable == true) {
                a += FileAction("Rename", Icons.Filled.DriveFileRenameOutline) { newName = e.name; renaming = e }
                a += FileAction("Move to…", Icons.Filled.DriveFileMove) { pickItems = listOf(e); pickOp = "move" }
            }
            a += FileAction("Copy to…", Icons.Filled.ContentCopy) { pickItems = listOf(e); pickOp = "copy" }
            a += FileAction("Duplicate", Icons.Filled.FileCopy) { runOp("copy", listOf(e), Paths.parent(e.path)) }
            if (e.trashable == true) a += FileAction("Move to ${w.trash}", Icons.Filled.Delete, destructive = true) { confirmTrash = listOf(e) }
        }
        return a
    }

    fun tap(e: FileEntry) {
        when {
            selecting -> selection = if (e.id in selection) selection - e.id else selection + e.id
            e.isDir -> nav.navigate(folderRoute(e.path, phone = src.phone))
            else -> openFile(e)
        }
    }

    LaunchedEffect(path, hidden) {
        PhoneFiles.sweep(ctx)
        if (initialQuery != null && results == null) { query = initialQuery; search() } else if (!global) load() else loading = false
    }

    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            TitleBar(title) {
                // Up one folder: the back button goes to the last screen you saw, which after a search or a jump isn't the folder above
                val up = Paths.parent(path)
                if (!global && !selecting && up.isNotEmpty() && up != path)
                    IconButton(onClick = { nav.navigate(folderRoute(up, phone = src.phone)) }) { Icon(Icons.Filled.ArrowUpward, "Up one folder", tint = p.accent) }
                if (selecting) TextButton(onClick = { selecting = false; selection = emptySet() }) { Text("Done", color = p.accent, fontWeight = FontWeight.SemiBold) }
                else Box {
                    IconButton(onClick = { topMenu = true }) { Icon(Icons.Filled.MoreVert, "More", tint = p.accent) }
                    DropdownMenu(topMenu, onDismissRequest = { topMenu = false }) {
                        if (src.phone && !inTrash) { MenuRow("New Folder", Icons.Filled.CreateNewFolder) { topMenu = false; newName = "New Folder"; makingFolder = true }; HorizontalDivider() }
                        if (canEdit && !src.phone) {
                            MenuLabel("Send to $macName")
                            MenuRow("Files from this phone", Icons.Filled.UploadFile) { topMenu = false; pickFiles.launch(arrayOf("*/*")) }
                            MenuRow("Photos & Videos", Icons.Filled.PhotoLibrary) {
                                topMenu = false; pickPhotos.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageAndVideo))
                            }
                            MenuRow("New Folder", Icons.Filled.CreateNewFolder) { topMenu = false; newName = "New Folder"; makingFolder = true }
                            HorizontalDivider()
                        }
                        MenuRow("Select", Icons.Filled.CheckCircle) { topMenu = false; selecting = true }
                        MenuLabel("View")
                        MenuRow("Icons", Icons.Filled.GridView, checked = grid) { grid = true; prefs.putBool("files.grid", true); topMenu = false }
                        MenuRow("List", Icons.AutoMirrored.Filled.List, checked = !grid) { grid = false; prefs.putBool("files.grid", false); topMenu = false }
                        MenuLabel("Sort By")
                        for (s in FileSort.entries) MenuRow(s.label, Icons.AutoMirrored.Filled.Sort, checked = sort == s) {
                            sort = s; prefs.put("files.sort", s.key); topMenu = false
                        }
                        HorizontalDivider()
                        MenuRow("Show Hidden Files", if (hidden) Icons.Filled.Visibility else Icons.Filled.VisibilityOff, checked = hidden) {
                            hidden = !hidden; prefs.putBool("files.hidden", hidden); topMenu = false
                        }
                        if (canEdit && !src.phone) {
                            HorizontalDivider()
                            MenuRow("Show in ${w.finder} on ${w.short}", Icons.Filled.Computer) {
                                topMenu = false; simple("reveal", FileEntry(title, path, dir = true), "Shown in ${w.finder}")
                            }
                        }
                    }
                }
            }
            OutlinedTextField(
                value = query, onValueChange = { query = it; if (it.isEmpty()) results = null },
                placeholder = { Text(if (global) "Ask ${w.whose}" else "Search this folder") },
                leadingIcon = { Icon(Icons.Filled.Search, null, tint = p.secondary) },
                trailingIcon = { if (query.isNotEmpty()) IconButton(onClick = { query = ""; results = null }) { Icon(Icons.Filled.Close, "Clear", tint = p.secondary) } },
                singleLine = true, shape = RoundedCornerShape(12.dp),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { scope.launch { search() } }),
                colors = OutlinedTextFieldDefaults.colors(focusedBorderColor = p.accent, unfocusedBorderColor = p.stroke, focusedTextColor = p.text, unfocusedTextColor = p.text, cursorColor = p.accent),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp),
            )
            PullToRefreshBox(isRefreshing = refreshing, onRefresh = { scope.launch { refreshing = true; refresh(); refreshing = false } }, modifier = Modifier.weight(1f)) {
                val empty = !loading && shown.isEmpty()
                if (grid) {
                    LazyVerticalGrid(GridCells.Adaptive(100.dp), Modifier.fillMaxSize(), contentPadding = PaddingValues(14.dp),
                        verticalArrangement = Arrangement.spacedBy(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        items(shown, key = { it.id }) { e ->
                            Box {
                                FileCell(e, e.id in selection, Modifier.combinedClickable(onClick = { tap(e) }, onLongClick = { menuFor = e.id }))
                                RowMenu(menuFor == e.id, actions(e), onInfo = { inspected = e }) { menuFor = null }
                            }
                        }
                    }
                } else {
                    LazyColumn(Modifier.fillMaxSize()) {
                        items(shown, key = { it.id }) { e ->
                            // the iPhone's swipes: Trash and Info from the right, To Phone from the left
                            val trailing = buildList {
                                if (inTrash) add(SwipeAction("Put Back", p.accent, Icons.Filled.Restore) { putBack(listOf(e)) })
                                else if (canEdit && e.trashable == true) add(SwipeAction("Trash", SwipeTint.destructive, Icons.Filled.Delete) { confirmTrash = listOf(e) })
                                add(SwipeAction("Info", SwipeTint.gray, Icons.Outlined.Info) { inspected = e })
                            }
                            val leading = if (e.isDir) emptyList() else if (src.phone) listOf(SwipeAction("Share", p.accent, Icons.Filled.Share) { save(listOf(e)) }) else listOf(SwipeAction("To Phone", p.accent, Icons.Filled.PhoneAndroid) { save(listOf(e)) })
                            SwipeRow(trailing = if (selecting) emptyList() else trailing, leading = if (selecting) emptyList() else leading) {
                                Box {
                                    FileRow(e, subtitle = if (results == null) null else Paths.tilde(Paths.parent(e.path), w.home),
                                        selected = if (selecting) e.id in selection else null,
                                        modifier = Modifier.combinedClickable(onClick = { tap(e) }, onLongClick = { menuFor = e.id }),
                                        more = if (selecting) null else { { menuFor = e.id } })
                                    Box(Modifier.align(Alignment.BottomEnd)) { RowMenu(menuFor == e.id, actions(e), onInfo = { inspected = e }) { menuFor = null } }
                                }
                            }
                        }
                    }
                }
                if (empty) Text(if (results != null) "Nothing matched." else "This folder is empty.",
                    Modifier.align(Alignment.TopCenter).padding(top = 40.dp), color = p.secondary)
                if (loading && shown.isEmpty()) androidx.compose.material3.CircularProgressIndicator(Modifier.align(Alignment.Center), color = p.accent)
            }
            if (selecting) SelectionBar(
                count = selection.size, bytes = FileWords.totalBytes(picked), canEdit = canEdit,
                anyFiles = picked.any { !it.isDir }, anyTrashable = picked.any { it.trashable == true }, any = picked.isNotEmpty(),
                onSave = { save(picked.filter { !it.isDir }) },
                onMove = { pickItems = picked.filter { it.trashable == true }; pickOp = "move" },
                onCopy = { pickItems = picked; pickOp = "copy" },
                onTrash = { confirmTrash = picked.filter { it.trashable == true } },
            )
        }
        ChromeOverlay(c, bottomPad = if (selecting) 80 else 24)
    }

    inspected?.let { e -> FileInfoSheet(e, actions(e)) { inspected = null } }
    pickOp?.let { op ->
        FolderPicker(path, if (op == "move") "Move Here" else "Copy Here", onCancel = { pickOp = null }) { dir -> pickOp = null; runOp(op, pickItems, dir) }
    }
    renaming?.let { e ->
        NameDialog("Rename", newName, { newName = it }, confirm = "Rename", onCancel = { renaming = null }) { renaming = null; rename(e, newName) }
    }
    if (makingFolder) NameDialog("New Folder", newName, { newName = it }, confirm = "Create", onCancel = { makingFolder = false }) { makingFolder = false; mkdir(newName) }
    confirmTrash?.let { t ->
        AlertDialog(
            onDismissRequest = { confirmTrash = null },
            title = { Text(if (inTrash) "Delete ${if (t.size == 1) "“${t[0].name}”" else "${t.size} items"} for good?" else FileWords.trashTitle(t, w.trash)) },
            text = { Text(if (inTrash) "This can't be undone." else if (src.phone) "They stay in Triage's Trash for ${PhoneDrive.KEEP_DAYS} days, so you can still put them back." else "They go to the ${w.trash} on $macName, so you can still put them back.") },
            confirmButton = { TextButton(onClick = { confirmTrash = null; trash(t) }) { Text(if (inTrash) "Delete" else "Move to ${w.trash}", color = p.warn) } },
            dismissButton = { TextButton(onClick = { confirmTrash = null }) { Text("Cancel") } },
        )
    }
    preview?.let { (f, e) ->
        PreviewDialog(f, onEditPdf = if (FileWords.isPdf(e) && !src.phone) ({ preview = null; editing = PdfSource(f, e.path) }) else null) { preview = null }
    }
    editing?.let { src -> PdfEditDialog(src) { editing = null; scope.launch { refresh() } } }
}

@Composable
private fun RowMenu(open: Boolean, actions: List<FileAction>, onInfo: () -> Unit, onDismiss: () -> Unit) {
    val p = Triage.palette
    DropdownMenu(open, onDismissRequest = onDismiss) {
        for (a in actions) DropdownMenuItem(
            text = { Text(a.title, color = if (a.destructive) p.warn else p.text) },
            leadingIcon = { Icon(a.icon, null, tint = if (a.destructive) p.warn else p.accent) },
            onClick = { onDismiss(); a.run() },
        )
        DropdownMenuItem(text = { Text("Get Info") }, leadingIcon = { Icon(Icons.Filled.Info, null, tint = p.accent) }, onClick = { onDismiss(); onInfo() })
    }
}

@Composable
fun MenuLabel(text: String) {
    Text(text, Modifier.padding(horizontal = 16.dp, vertical = 6.dp), style = MaterialTheme.typography.labelSmall, color = Triage.palette.secondary)
}

@Composable
fun MenuRow(text: String, icon: ImageVector, checked: Boolean? = null, enabled: Boolean = true, onClick: () -> Unit) {
    val p = Triage.palette
    DropdownMenuItem(
        text = { Text(text) }, enabled = enabled,
        leadingIcon = { Icon(icon, null, tint = p.accent) },
        trailingIcon = { if (checked == true) Icon(Icons.Filled.Check, null, tint = p.accent) },
        onClick = onClick,
    )
}

/** Rename / New Folder: one field and a button. */
@Composable
fun NameDialog(title: String, value: String, onChange: (String) -> Unit, confirm: String, label: String = "Name", message: String? = null,
               onCancel: () -> Unit, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                message?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                OutlinedTextField(value, onChange, label = { Text(label) }, singleLine = true,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { onConfirm() }))
            }
        },
        confirmButton = { TextButton(onClick = onConfirm) { Text(confirm) } },
        dismissButton = { TextButton(onClick = onCancel) { Text("Cancel") } },
    )
}

@Composable
private fun SelectionBar(count: Int, bytes: Double, canEdit: Boolean, anyFiles: Boolean, anyTrashable: Boolean, any: Boolean,
                         onSave: () -> Unit, onMove: () -> Unit, onCopy: () -> Unit, onTrash: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().background(p.card).padding(horizontal = 8.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween) {
        IconButton(onClick = onSave, enabled = anyFiles) { Icon(if (LocalFiles.current.phone) Icons.Filled.Share else Icons.Filled.PhoneAndroid, if (LocalFiles.current.phone) "Share" else "To Phone", tint = if (anyFiles) p.accent else p.stroke) }
        IconButton(onClick = onMove, enabled = canEdit && anyTrashable) { Icon(Icons.Filled.DriveFileMove, "Move", tint = if (canEdit && anyTrashable) p.accent else p.stroke) }
        IconButton(onClick = onCopy, enabled = canEdit && any) { Icon(Icons.Filled.ContentCopy, "Copy", tint = if (canEdit && any) p.accent else p.stroke) }
        Text(FileWords.selection(count, bytes), style = MaterialTheme.typography.labelMedium, color = p.secondary)
        IconButton(onClick = onTrash, enabled = canEdit && anyTrashable) { Icon(Icons.Filled.Delete, "Trash", tint = if (canEdit && anyTrashable) p.warn else p.stroke) }
    }
}

