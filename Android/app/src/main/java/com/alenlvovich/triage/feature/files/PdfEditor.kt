package com.alenlvovich.triage.feature.files

import android.graphics.Bitmap
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.horizontalScroll
import kotlin.math.roundToInt
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.BasicTextField
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.AddBox
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CleaningServices
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Draw
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.FormatUnderlined
import androidx.compose.material.icons.filled.Gesture
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.Highlight
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.PhoneAndroid
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Rotate90DegreesCw
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Square
import androidx.compose.material.icons.filled.StrikethroughS
import androidx.compose.material.icons.filled.TextFields
import androidx.compose.material.icons.filled.BorderColor
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.navigation.NavHostController
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.core.models.Place
import com.alenlvovich.triage.ui.components.SectionLabel
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.nav.TitleBar
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

// MARK: - PDF Editor on the phone
//
// Opens a PDF from the computer (or the phone), and edits it here with a finger or stylus: draw and mark up,
// highlight / underline / strike words, type text, sign, drop in pictures, redact for real (redacted pages are
// flattened so the hidden words are gone), fill forms, and organize pages. Saves back to the computer (replacing the
// original, which goes to the Trash, or as a copy) or shares from the phone.

/** Tools › PDF Editor: open from the computer or the phone, and the recent ones. */
@Composable
fun PdfEditorScreen(nav: NavHostController) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val macName by Core.repo.macName.collectAsState("")
    val w = Core.repo.words
    var recent by remember { mutableStateOf(Core.prefs.string("pdf.recent").orEmpty().split("\n").filter { it.isNotEmpty() }) }
    var pickingMac by remember { mutableStateOf(false) }
    var open by remember { mutableStateOf<PdfSource?>(null) }

    fun openMac(path: String) = scope.launch {
        c.busy = "Getting ${Paths.name(path)}…"; c.progress = 0.0
        try {
            val f = withContext(Dispatchers.IO) { Core.links.active.value.download(path, PhoneFiles.downloadTarget(ctx, path)) { c.progress = it } }
            open = PdfSource(f, path)
            recent = pushRecent(recent, path)
            Core.prefs.put("pdf.recent", recent.joinToString("\n"))
        } catch (e: Exception) { c.fail(e) }
        c.busy = null
    }
    val pickPhone = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { u ->
        if (u == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val name = PhoneFiles.nameOf(ctx, u)
                val f = withContext(Dispatchers.IO) {
                    val t = PhoneFiles.downloadTarget(ctx, name)
                    ctx.contentResolver.openInputStream(u)?.use { i -> t.outputStream().use { o -> i.copyTo(o) } } ?: error("Couldn't read that file")
                    t
                }
                open = PdfSource(f, null)
            } catch (e: Exception) { c.fail(e) }
        }
    }

    ThemeBackdrop {
        Column(Modifier.fillMaxSize()) {
            TitleBar("PDF Editor") {
                HelpTip("Open a PDF from the ${w.mac} or the phone. ✏️ draws, T adds text, ✍️ signs, 🖼 adds a picture, ■ blacks out, the eraser removes marks, ▦ rearranges pages. Select text to highlight or redact it.")
            }
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.fillMaxWidth().themedCard()) {
                    BigRow(Icons.Filled.Computer, "Open a PDF on $macName") { pickingMac = true }
                    HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
                    BigRow(Icons.Filled.PhoneAndroid, "Open a PDF on this phone") { pickPhone.launch(arrayOf("application/pdf")) }
                }
                Text("Draw, highlight, add text, sign, insert pictures, redact, fill forms, and rearrange pages. Save back to the ${w.mac} or share it.",
                    Modifier.padding(horizontal = 6.dp), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                if (recent.isNotEmpty()) {
                    SectionLabel("Recent on $macName", Modifier.padding(start = 6.dp, top = 10.dp))
                    Column(Modifier.fillMaxWidth().themedCard()) {
                        recent.forEachIndexed { i, path ->
                            if (i > 0) HorizontalDivider(color = p.stroke.copy(alpha = 0.5f))
                            BigRow(Icons.Filled.PictureAsPdf, Paths.name(path)) { openMac(path) }
                        }
                    }
                }
            }
        }
        ChromeOverlay(c)
    }
    if (pickingMac) MacFilePicker("Open a PDF", setOf("pdf"), onCancel = { pickingMac = false }) { e -> pickingMac = false; openMac(e.path) }
    open?.let { src -> PdfEditDialog(src) { open = null } }
}

@Composable
private fun BigRow(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, onClick: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(icon, null, tint = p.accent)
        Text(title, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Pick a file on the computer: browse its places and folders, tick one. */
@Composable
fun MacFilePicker(title: String, exts: Set<String>?, onCancel: () -> Unit, onPick: (FileEntry) -> Unit) {
    val p = Triage.palette
    val macName by Core.repo.macName.collectAsState("")
    val stack = remember { mutableStateListOf<String>() }
    var places by remember { mutableStateOf<List<Place>>(emptyList()) }
    var entries by remember { mutableStateOf<List<FileEntry>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var picked by remember { mutableStateOf<FileEntry?>(null) }
    val here = stack.lastOrNull()
    LaunchedEffect(here) {
        loading = true
        if (here == null) runCatching { Core.repo.fetch<List<Place>>("favorites", field = "places") }.getOrNull()?.let { places = it }
        else entries = runCatching { Core.repo.fetch<List<FileEntry>>("list", args("path" to here), field = "entries") }.getOrDefault(emptyList())
            .sortedWith { a, b -> if (a.isDir != b.isDir) (if (a.isDir) -1 else 1) else naturalOrder.compare(a.name, b.name) }
        loading = false
    }
    Dialog(onDismissRequest = onCancel, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        ThemeBackdrop {
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (here != null) IconButton(onClick = { stack.removeAt(stack.lastIndex) }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.accent) }
                    else TextButton(onClick = onCancel) { Text("Cancel", color = p.accent) }
                    Text(here?.let { Paths.name(it) } ?: title, Modifier.weight(1f), color = p.text, fontWeight = FontWeight.SemiBold,
                        textAlign = TextAlign.Center, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    TextButton(onClick = { picked?.let(onPick) }, enabled = picked != null) { Text("Choose", fontWeight = FontWeight.SemiBold) }
                }
                HorizontalDivider(color = p.stroke)
                LazyColumn(Modifier.fillMaxSize()) {
                    if (loading) item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = p.accent) } }
                    if (here == null) {
                        item { SectionLabel("On $macName", Modifier.padding(16.dp)) }
                        itemsIndexed(places) { _, pl -> BigRow(symbolIcon(pl.symbol), pl.name) { stack += pl.path } }
                    } else itemsIndexed(entries, key = { _, e -> e.path }) { _, e ->
                        if (e.isDir) BigRow(Icons.Filled.Folder, e.name) { stack += e.path }
                        else {
                            val ok = exts == null || Paths.ext(e.name) in exts
                            val on = picked?.path == e.path
                            Row(Modifier.fillMaxWidth().alpha(if (ok) 1f else 0.35f).clickable(enabled = ok) { picked = if (on) null else e }
                                .padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Icon(if (on) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, null, tint = if (on) p.accent else p.secondary)
                                Icon(e.icon(), null, Modifier.width(22.dp), tint = p.secondary)
                                Column(Modifier.weight(1f)) {
                                    Text(e.name, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(Fmt.bytes(e.size ?: 0.0) + " · " + Fmt.date(e.modified), style = MaterialTheme.typography.bodySmall, color = p.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The editor, full screen over whatever opened it. */
@Composable
fun PdfEditDialog(source: PdfSource, onClose: () -> Unit) {
    Dialog(onDismissRequest = {}, properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnBackPress = false)) {
        PdfEditView(source, onClose)
    }
}

private val inkColors = listOf(0xFF000000.toInt(), 0xFF0A84FF.toInt(), 0xFFFF3B30.toInt(), 0xFFFFCC00.toInt(), 0xFF34C759.toInt())

@Composable
fun PdfEditView(source: PdfSource, onClose: () -> Unit) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = rememberChrome()
    val deliver = rememberDeliver(c)
    val m = remember(source) { PdfEditorModel(ctx, source) }
    val macName by Core.repo.macName.collectAsState("")
    val mode by Core.repo.mode.collectAsState("")
    val info by Core.repo.info.collectAsState(null)
    val canEdit = mode == "full"
    val w = Core.repo.words
    val list = rememberLazyListState()

    var askText by remember { mutableStateOf(false) }
    var text by remember { mutableStateOf("") }
    var editingWords by remember { mutableStateOf(false) }
    var signing by remember { mutableStateOf(false) }
    var showPages by remember { mutableStateOf(false) }
    var saveMenu by remember { mutableStateOf(false) }
    var askSave by remember { mutableStateOf(false) }
    var confirmLeave by remember { mutableStateOf(false) }
    var finding by remember { mutableStateOf(false) }
    var findText by remember { mutableStateOf("") }
    var hits by remember { mutableStateOf<List<Sel>>(emptyList()) }
    var hit by remember { mutableStateOf(0) }
    LaunchedEffect(m) { m.open() }
    DisposableEffect(m) { onDispose { m.close() } }
    BackHandler { if (m.dirty) confirmLeave = true else onClose() }

    val pickPhoto = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u ->
        if (u == null) return@rememberLauncherForActivityResult
        scope.launch {
            val bmp = withContext(Dispatchers.IO) { decodeScaled(ctx, u, 1600) }
            if (bmp != null) m.place(Placeable.Image(bmp, 220f)) else c.error = "Couldn't read that picture"
        }
    }

    fun exportThen(block: suspend (File) -> Unit) = scope.launch {
        c.busy = "Saving…"; c.progress = 0.3
        try { val f = m.export(); c.busy = null; block(f) } catch (e: Exception) { c.busy = null; c.fail(e) }
    }

    fun saveMac(replace: Boolean) {
        val path = source.macPath ?: return
        exportThen { f ->
            c.busy = "Saving to $macName…"; c.progress = 0.0
            try {
                val dir = Paths.parent(path)
                val file = Paths.name(path)
                if (replace) Core.repo.call("trash", args("paths" to listOf(path)))
                val data = withContext(Dispatchers.IO) { f.readBytes() }
                val landed = withContext(Dispatchers.IO) { Core.links.active.value.upload(data, if (replace) file else "${Paths.base(file)} (edited).pdf", dir) { c.progress = it } }
                m.dirty = false
                c.say("Saved ${Paths.name(landed)}")
            } catch (e: Exception) { c.fail(e) }
            c.busy = null
        }
    }

    fun saveMacNew() = exportThen { f ->
        c.busy = "Saving to $macName…"; c.progress = 0.0
        try {
            val dir = Paths.join(info?.home ?: "~", "Downloads")
            val data = withContext(Dispatchers.IO) { f.readBytes() }
            val landed = withContext(Dispatchers.IO) { Core.links.active.value.upload(data, source.local.name, dir) { c.progress = it } }
            m.dirty = false
            c.say("Saved to Downloads as ${Paths.name(landed)}")
        } catch (e: Exception) { c.fail(e) }
        c.busy = null
    }

    fun jump(i: Int) {
        if (hits.isEmpty()) return
        hit = ((i % hits.size) + hits.size) % hits.size
        val h = hits[hit]
        m.selection = h
        val idx = m.refs.indexOfFirst { it.key == h.aKey }
        if (idx >= 0) scope.launch { list.animateScrollToItem(idx) }
    }

    val hint = when (m.mode) {
        PdfMode.Place -> "Tap the page where it goes"
        PdfMode.Erase -> "Tap a mark, box, picture, or note to remove it"
        PdfMode.Box -> "Drag over what to black out"
        else -> null
    }
    val pageNow = (list.firstVisibleItemIndex + 1).coerceAtMost(m.refs.size)

    ThemeBackdrop {
        Column(Modifier.fillMaxSize().imePadding()) {
            // top bar: Close, the name, Undo, Save
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { if (m.dirty) confirmLeave = true else onClose() }) { Text("Close", color = p.accent) }
                Text(source.local.name, Modifier.weight(1f), color = p.text, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                IconButton(onClick = { m.undo() }, enabled = m.canUndo) { Icon(Icons.AutoMirrored.Filled.Undo, "Undo", tint = if (m.canUndo) p.accent else p.stroke) }
                Box {
                    TextButton(onClick = { saveMenu = true }) { Text("Save", color = p.accent, fontWeight = FontWeight.SemiBold) }
                    DropdownMenu(saveMenu, onDismissRequest = { saveMenu = false }) {
                        if (source.macPath != null && canEdit) MenuRow("Save to $macName", Icons.Filled.Computer) { saveMenu = false; askSave = true }
                        else if (canEdit) MenuRow("Save to $macName (Downloads)", Icons.Filled.Computer) { saveMenu = false; saveMacNew() }
                        MenuRow("Share or save to phone", Icons.Filled.Share) { saveMenu = false; exportThen { deliver.files = listOf(it) } }
                        if (source.macPath != null && canEdit) MenuRow("Edit existing words on the ${w.mac}", Icons.Filled.EditNote) {
                            saveMenu = false
                            scope.launch { runCatching { Core.repo.call("open", args("path" to source.macPath)) }; c.say("Opened on $macName") }
                        }
                    }
                }
            }
            Box(Modifier.weight(1f).fillMaxWidth()) {
                val failed = m.failed
                if (failed != null) Text(failed, Modifier.padding(20.dp), color = p.secondary)
                else if (m.pages == null) CircularProgressIndicator(Modifier.align(Alignment.Center), color = p.accent)
                else ZoomablePages(m, list)
                hint?.let {
                    Text(it, Modifier.align(Alignment.TopCenter).padding(top = 8.dp).background(p.card, RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 8.dp),
                        style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = p.text)
                }
                if (m.refs.isNotEmpty() && hint == null) Text("$pageNow of ${m.refs.size}",
                    Modifier.align(Alignment.TopEnd).padding(8.dp).background(p.card.copy(alpha = 0.85f), RoundedCornerShape(50)).padding(horizontal = 10.dp, vertical = 4.dp),
                    style = MaterialTheme.typography.labelSmall, color = p.secondary)
                Column(Modifier.align(Alignment.BottomCenter).padding(bottom = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    if (finding) FindBar(findText, { findText = it }, hits.size, hit, onGo = {
                        scope.launch { hits = m.find(findText); if (hits.isEmpty()) c.say("Nothing matched.") else jump(0) }
                    }, onPrev = { jump(hit - 1) }, onNext = { jump(hit + 1) }, onClose = { finding = false; hits = emptyList(); m.selection = null })
                    if (m.mode == PdfMode.Draw) InkBar(m)
                    else if (m.selection != null && m.mode == PdfMode.View) SelectionBar(
                        onChange = { text = m.selectedText; editingWords = true },
                        onMark = { m.markSelection(it) },
                    )
                }
                ChromeOverlay(c, bottomPad = 90)
            }
            // the tools, along the bottom
            Row(Modifier.fillMaxWidth().background(p.card).padding(horizontal = 4.dp, vertical = 2.dp), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                ToolButton(Icons.Filled.Draw, "Draw", m.mode == PdfMode.Draw) { m.switchMode(if (m.mode == PdfMode.Draw) PdfMode.View else PdfMode.Draw) }
                ToolButton(Icons.Filled.TextFields, "Add text", false) { text = ""; askText = true }
                ToolButton(Icons.Filled.Gesture, "Signature", false) { signing = true }
                ToolButton(Icons.Filled.Image, "Picture", false) { pickPhoto.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
                ToolButton(Icons.Filled.Square, "Black out", m.mode == PdfMode.Box) { m.switchMode(if (m.mode == PdfMode.Box) PdfMode.View else PdfMode.Box) }
                ToolButton(Icons.Filled.CleaningServices, "Eraser", m.mode == PdfMode.Erase) { m.switchMode(if (m.mode == PdfMode.Erase) PdfMode.View else PdfMode.Erase) }
                ToolButton(Icons.Filled.GridView, "Pages", false) { m.switchMode(PdfMode.View); showPages = true }
                ToolButton(Icons.Filled.Search, "Find", finding) { finding = !finding }
            }
        }
    }

    if (askText) AlertDialog(
        onDismissRequest = { askText = false },
        title = { Text("Add text") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Pick a color, then tap where it goes.", style = MaterialTheme.typography.bodySmall)
                OutlinedTextField(text, { text = it }, label = { Text("Text") })
            }
        },
        confirmButton = {
            Row {
                for ((name, col) in listOf("Black" to 0xFF000000.toInt(), "Blue" to 0xFF0A84FF.toInt(), "Red" to 0xFFFF3B30.toInt())) {
                    TextButton(onClick = {
                        askText = false
                        val t = text.trim()
                        if (t.isNotEmpty()) m.place(Placeable.Words(t, col))
                    }) { Text(name) }
                }
            }
        },
        dismissButton = { TextButton(onClick = { askText = false }) { Text("Cancel") } },
    )
    if (editingWords) NameDialog("Change these words", text, { text = it }, confirm = "Replace", label = "New words",
        message = "Covers the selected words and types yours in their place. Leave empty to just white them out.",
        onCancel = { editingWords = false }) { editingWords = false; m.replaceSelection(text) }
    if (signing) SignatureSheet(onCancel = { signing = false }) { bmp -> signing = false; m.place(Placeable.Image(bmp, 150f)) }
    if (showPages) PagesSheet(m) { showPages = false }
    if (askSave) AlertDialog(
        onDismissRequest = { askSave = false },
        title = { Text("Save to $macName") },
        text = { Text("Replacing moves the original to the ${w.trash} on the ${w.mac}, so you can get it back.") },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End) {
                TextButton(onClick = { askSave = false; saveMac(true) }) { Text("Replace the original") }
                TextButton(onClick = { askSave = false; saveMac(false) }) { Text("Save as a copy") }
                TextButton(onClick = { askSave = false }) { Text("Cancel") }
            }
        },
    )
    if (confirmLeave) AlertDialog(
        onDismissRequest = { confirmLeave = false },
        title = { Text("Leave without saving?") },
        confirmButton = { TextButton(onClick = { confirmLeave = false; onClose() }) { Text("Discard changes", color = p.warn) } },
        dismissButton = { TextButton(onClick = { confirmLeave = false }) { Text("Cancel") } },
    )
}

/**
 * The pages, pinch to zoom (up to 4×) and pan, like PDFView. Two fingers always zoom and move; one finger scrolls (or
 * draws, in Draw). While the fingers are down the zoom is a quick picture scale; when they lift, the pages are laid out
 * at the new size (sharp again) and the scroll keeps what was under your fingers.
 */
@Composable
private fun ZoomablePages(m: PdfEditorModel, list: LazyListState) {
    val scope = rememberCoroutineScope()
    val hs = rememberScrollState()
    var zoom by remember { mutableFloatStateOf(1f) }
    var live by remember { mutableFloatStateOf(1f) }
    var shift by remember { mutableStateOf(Offset.Zero) }
    BoxWithConstraints(Modifier.fillMaxSize().clipToBounds().pointerInput(Unit) {
        awaitEachGesture {
            awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
            var pinched = false
            while (true) {
                val e = awaitPointerEvent(PointerEventPass.Initial)
                if (e.changes.none { it.pressed }) break
                if (e.changes.count { it.pressed } < 2) continue
                pinched = true
                val c = e.calculateCentroid(useCurrent = true)
                if (c.isSpecified) {
                    val g = PdfZoom.step(zoom, live, shift.x, shift.y, e.calculateZoom(), e.calculatePan().x, e.calculatePan().y, c.x, c.y)
                    live = g.first; shift = Offset(g.second, g.third)
                }
                e.changes.forEach { it.consume() }
            }
            if (pinched) {
                val k = live; val t = shift
                val x0 = hs.value; val idx = list.firstVisibleItemIndex; val off = list.firstVisibleItemScrollOffset
                zoom = (zoom * k).coerceIn(1f, PdfZoom.MAX)
                live = 1f; shift = Offset.Zero
                scope.launch {
                    withFrameNanos { }; withFrameNanos { }     // the pages are laid out at the new size first
                    hs.scrollTo(PdfZoom.scrollAfter(x0.toFloat(), k, t.x).roundToInt())
                    list.scrollToItem(idx, 0)
                    list.scrollBy(PdfZoom.scrollAfter(off.toFloat(), k, t.y))
                }
            }
        }
    }) {
        val vw = maxWidth
        Box(Modifier.fillMaxSize().graphicsLayer {
            scaleX = live; scaleY = live; translationX = shift.x; translationY = shift.y; transformOrigin = TransformOrigin(0f, 0f)
        }) {
            Box(Modifier.fillMaxSize().horizontalScroll(hs, enabled = zoom > 1f && m.mode != PdfMode.Box && m.mode != PdfMode.Draw)) {
                LazyColumn(Modifier.width(vw * zoom).fillMaxHeight(), state = list, contentPadding = PaddingValues(10.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp), userScrollEnabled = m.mode != PdfMode.Box) {
                    itemsIndexed(m.refs, key = { _, r -> r.key }) { _, r -> EditablePage(m, r) }
                }
            }
        }
    }
}

/** The zoom arithmetic (pure, tested). */
object PdfZoom {
    const val MAX = 4f

    /**
     * One pinch frame: the live scale and shift after a [z]× pinch and a pan of ([px], [py]) around the fingers'
     * middle ([cx], [cy]), keeping the laid-out zoom × live scale between 1 and [MAX].
     */
    fun step(zoom: Float, live: Float, sx: Float, sy: Float, z: Float, px: Float, py: Float, cx: Float, cy: Float): Triple<Float, Float, Float> {
        val nl = (live * z).coerceIn(1f / zoom, MAX / zoom)
        val k = nl / live
        return Triple(nl, cx - (cx - sx) * k + px, cy - (cy - sy) * k + py)
    }

    /** Where a scroll position lands once a live [k]× scale and [shift] become the layout. */
    fun scrollAfter(scroll: Float, k: Float, shift: Float) = scroll * k - shift
}

@Composable
private fun ToolButton(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, on: Boolean, onClick: () -> Unit) {
    val p = Triage.palette
    IconButton(onClick = onClick, Modifier.background(if (on) p.accent.copy(alpha = 0.25f) else Color.Transparent, RoundedCornerShape(8.dp))) {
        Icon(icon, label, tint = p.accent)
    }
}

/** One page: the PDF underneath, the marks on top, and whatever the finger is doing in this mode. */
@Composable
private fun EditablePage(m: PdfEditorModel, r: PageRef) {
    val (pw, ph) = m.size(r)
    val turned = r.rot % 180 != 0
    val aspect = if (turned) ph.toFloat() / pw else pw.toFloat() / ph
    BoxWithConstraints(Modifier.fillMaxWidth().aspectRatio(aspect), contentAlignment = Alignment.Center) {
        val innerW = if (turned) maxHeight else maxWidth
        val innerH = if (turned) maxWidth else maxHeight
        Box(Modifier.requiredSize(innerW, innerH).graphicsLayer(rotationZ = r.rot.toFloat())) {
            val pages = m.pages
            if (r.blank || pages == null) Box(Modifier.fillMaxSize().background(Color.White))
            else PdfPageImage(pages, r.src, Modifier.fillMaxSize(), version = m.version)
            MarksLayer(m, r, pw.toFloat())
        }
    }
}

@Composable
private fun MarksLayer(m: PdfEditorModel, r: PageRef, pw: Float) {
    val p = Triage.palette
    var words by remember(r.key) { mutableStateOf<List<Word>>(emptyList()) }
    LaunchedEffect(r.key, m.pages) { words = m.words(r) }
    val live = remember { mutableStateListOf<Offset>() }
    var boxFrom by remember { mutableStateOf<Offset?>(null) }
    var boxTo by remember { mutableStateOf<Offset?>(null) }
    var anchor by remember { mutableStateOf<Int?>(null) }
    val here = remember { arrayOfNulls<LayoutCoordinates>(1) }
    val scope = rememberCoroutineScope()
    DisposableEffect(r.key) { onDispose { m.frames.remove(r.key) } }
    // the form field being typed in, or whose list is open
    var typingIn by remember { mutableStateOf<FormWidget?>(null) }
    var choosing by remember { mutableStateOf<FormWidget?>(null) }
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val s = with(density) { maxWidth.toPx() } / pw
        fun pt(o: Offset) = Offset(o.x / s, o.y / s)
        // the word under the finger on whichever page it's over now (a selection can run onto the next page)
        fun wordUnder(o: Offset): Pair<Long, Int>? {
            val c = here[0]
            if (c != null && c.isAttached) m.wordAtScreen(c.localToWindow(o))?.let { return it }
            return PdfGeometry.wordAt(words, pt(o), 40f)?.let { r.key to it }
        }
        val handleTol = with(density) { 22.dp.toPx() } / s
        // a tap on a form field: type in it, tick it, or open its list (like tapping a field in PDFKit)
        fun tapField(o: Offset): Boolean {
            val f = m.widgetAt(r, pt(o)) ?: return false
            m.selection = null
            when (f.kind) {
                FormWidget.Kind.Text -> typingIn = f
                FormWidget.Kind.Choice -> choosing = f
                else -> m.toggle(f)
            }
            return true
        }
        val gestures = when (m.mode) {
            PdfMode.View -> Modifier
                .pointerInput(r.key, "tap") { detectTapGestures(onTap = { o -> if (!tapField(o)) m.selection = null }) }
                .pointerInput(r.key, words) {
                    detectDragGesturesAfterLongPress(
                        onDragStart = { o -> PdfGeometry.wordAt(words, pt(o))?.let { i -> anchor = i; m.selection = Sel(r.key, i, r.key, i) } },
                        onDrag = { ch, _ -> val a = anchor; if (a != null) wordUnder(ch.position)?.let { (k, i) -> m.selection = Sel(r.key, a, k, i) } },
                        onDragEnd = { anchor = null },
                    )
                }
                // the selection's two handles: drag either end, like selecting text on the iPhone
                .pointerInput(r.key, words, "handles") {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        val (start, end) = m.ends() ?: return@awaitEachGesture
                        val piece = m.selectedPieces().firstOrNull { it.first == r.key } ?: return@awaitEachGesture
                        val lo = piece.second; val hi = piece.second + piece.third.size - 1
                        val which = PdfGeometry.handleAt(words, lo, hi, pt(down.position), handleTol) ?: return@awaitEachGesture
                        // only the page holding that end has its handle
                        if ((which == 0 && start.first != r.key) || (which == 1 && end.first != r.key)) return@awaitEachGesture
                        val fixed = if (which == 0) end else start
                        down.consume()
                        while (true) {
                            val e = awaitPointerEvent()
                            val ch = e.changes.firstOrNull() ?: break
                            if (!ch.pressed) break
                            ch.consume()
                            wordUnder(ch.position)?.let { (k, i) -> m.selection = Sel(fixed.first, fixed.second, k, i) }
                        }
                    }
                }
            PdfMode.Place -> Modifier.pointerInput(r.key, "place") { detectTapGestures(onTap = { o -> m.placeAt(r.key, pt(o)) }) }
            PdfMode.Erase -> Modifier.pointerInput(r.key, "erase") {
                detectTapGestures(onTap = { o -> if (m.eraseAt(r.key, pt(o))) scope.launch { m.redraw() } })
            }
            PdfMode.Box -> Modifier.pointerInput(r.key, "box") {
                detectDragGestures(
                    onDragStart = { o -> boxFrom = pt(o); boxTo = pt(o) },
                    onDrag = { ch, _ -> ch.consume(); boxTo = pt(ch.position) },
                    onDragEnd = {
                        val a = boxFrom; val b = boxTo
                        if (a != null && b != null) {
                            val rect = Rect(minOf(a.x, b.x), minOf(a.y, b.y), maxOf(a.x, b.x), maxOf(a.y, b.y))
                            if (rect.width > 4 && rect.height > 4) m.add(r.key, Mark.Box(rect, Mark.Fill.Redact))
                        }
                        boxFrom = null; boxTo = null
                    },
                    onDragCancel = { boxFrom = null; boxTo = null },
                )
            }
            // one finger draws, two fingers scroll and zoom
            PdfMode.Draw -> Modifier.pointerInput(r.key, "draw") {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    live.clear()
                    if (m.ink == InkKind.Eraser) m.eraseInk(r.key, pt(down.position)) else live += pt(down.position)
                    var two = false
                    while (true) {
                        val e = awaitPointerEvent()
                        if (e.changes.size > 1) { two = true; live.clear(); break }
                        val ch = e.changes.first()
                        if (!ch.pressed) break
                        if (ch.isConsumed) { two = true; live.clear(); break }
                        ch.consume()
                        if (m.ink == InkKind.Eraser) m.eraseInk(r.key, pt(ch.position)) else live += pt(ch.position)
                    }
                    if (!two && live.isNotEmpty() && m.ink != InkKind.Eraser) {
                        m.add(r.key, Mark.Ink(live.toList(), m.inkColor, if (m.ink == InkKind.Marker) m.inkWidth * 5 else m.inkWidth, m.ink == InkKind.Marker))
                    }
                    live.clear()
                }
            }
        }
        val fields = m.widgetsFor(r)
        Canvas(Modifier.fillMaxSize().onGloballyPositioned { c -> here[0] = c; m.frames[r.key] = c to s }.then(gestures)) {
            // the form, as filled so far: a light field color, the words, the ticks (PdfRenderer doesn't draw fields)
            for (f in fields) drawField(f, m.formValues[f.field].orEmpty(), s, f == typingIn)
            for (mk in m.marksOn(r.key)) drawMark(mk, s)
            val ends = m.ends()
            m.selectedPieces().firstOrNull { it.first == r.key }?.third?.let { ws ->
                for (l in PdfGeometry.lines(ws)) drawRect(p.accent.copy(alpha = 0.3f), Offset(l.box.left * s, l.box.top * s), Size(l.box.width * s, l.box.height * s))
                // the handles: a bar at each end, a dot above the start and below the end (each on its own page)
                val a = ws.first().box; val b = ws.last().box
                val knob = 5.dp.toPx(); val bar = 2.dp.toPx()
                if (ends?.first?.first == r.key) {
                    drawLine(p.accent, Offset(a.left * s, a.top * s), Offset(a.left * s, a.bottom * s), bar)
                    drawCircle(p.accent, knob, Offset(a.left * s, a.top * s - knob))
                }
                if (ends?.second?.first == r.key) {
                    drawLine(p.accent, Offset(b.right * s, b.top * s), Offset(b.right * s, b.bottom * s), bar)
                    drawCircle(p.accent, knob, Offset(b.right * s, b.bottom * s + knob))
                }
            }
            if (live.size > 1) {
                val path = Path().apply { moveTo(live[0].x * s, live[0].y * s); for (o in live.drop(1)) lineTo(o.x * s, o.y * s) }
                val marker = m.ink == InkKind.Marker
                drawPath(path, Color(m.inkColor).copy(alpha = if (marker) 0.35f else 1f),
                    style = Stroke((if (marker) m.inkWidth * 5 else m.inkWidth) * s, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            val a = boxFrom; val b = boxTo
            if (a != null && b != null) {
                val tl = Offset(minOf(a.x, b.x) * s, minOf(a.y, b.y) * s)
                val sz = Size(kotlin.math.abs(a.x - b.x) * s, kotlin.math.abs(a.y - b.y) * s)
                drawRect(Color.Black.copy(alpha = 0.6f), tl, sz)
                drawRect(Color.Red, tl, sz, style = Stroke(2f))
            }
        }
        // typing in a text field, right on the page
        typingIn?.let { f -> FieldEditor(m, f, s) { typingIn = null } }
        choosing?.let { f ->
            Box(Modifier.offset { IntOffset((f.rect.left * s).roundToInt(), (f.rect.bottom * s).roundToInt()) }) {
                DropdownMenu(true, onDismissRequest = { choosing = null }) {
                    for ((saved, shown) in f.options) androidx.compose.material3.DropdownMenuItem(
                        text = { Text(shown) },
                        trailingIcon = { if (m.formValues[f.field] == saved) Icon(Icons.Filled.CheckCircle, null, tint = p.accent) },
                        onClick = { m.setField(f.field, saved); choosing = null },
                    )
                }
            }
        }
    }
}

/** A field's box on the page with what's in it (the iPhone shows fields tinted, filled in place). */
private fun DrawScope.drawField(f: FormWidget, value: String, s: Float, editing: Boolean) {
    val tl = Offset(f.rect.left * s, f.rect.top * s)
    val sz = Size(f.rect.width * s, f.rect.height * s)
    drawRect(Color(0xFFE8EEFF), tl, sz)
    drawRect(Color(0xFF8FA8E8), tl, sz, style = Stroke(1f))
    if (editing) return
    val h = f.rect.height
    when (f.kind) {
        FormWidget.Kind.Check, FormWidget.Kind.Radio -> if (value == f.on && value.isNotEmpty()) drawIntoCanvas { cv ->
            textPaint.typeface = Typeface.DEFAULT_BOLD
            textPaint.color = android.graphics.Color.BLACK
            textPaint.textSize = h * 0.85f * s
            val mark = if (f.kind == FormWidget.Kind.Check) "✓" else "●"
            val w = textPaint.measureText(mark)
            cv.nativeCanvas.drawText(mark, tl.x + (sz.width - w) / 2, tl.y + sz.height * 0.82f, textPaint)
        }
        else -> if (value.isNotEmpty()) drawIntoCanvas { cv ->
            textPaint.typeface = PdfFonts.typeface(TextLook("helvetica"))
            textPaint.color = android.graphics.Color.BLACK
            val size = FormLayout.fontSize(h, f.multiline)
            textPaint.textSize = size * s
            val shown = if (f.kind == FormWidget.Kind.Choice) f.options.firstOrNull { it.first == value }?.second ?: value else value
            cv.nativeCanvas.save()
            cv.nativeCanvas.clipRect(tl.x, tl.y, tl.x + sz.width, tl.y + sz.height)
            val lines = if (f.multiline) shown.split('\n') else listOf(shown.replace('\n', ' '))
            for ((i, l) in lines.withIndex()) {
                val y = if (f.multiline) tl.y + (2f + size * 0.9f + i * size * 1.15f) * s else tl.y + (sz.height + size * 0.7f * s) / 2
                cv.nativeCanvas.drawText(l, tl.x + 2f * s, y, textPaint)
            }
            cv.nativeCanvas.restore()
        }
    }
}

/** Typing into a text field on the page: the words go in when you press Done or tap elsewhere. */
@Composable
private fun FieldEditor(m: PdfEditorModel, f: FormWidget, s: Float, done: () -> Unit) {
    val density = LocalDensity.current
    val focus = remember { FocusRequester() }
    var text by remember(f) { mutableStateOf(TextFieldValue(m.formValues[f.field].orEmpty(), TextRange(m.formValues[f.field].orEmpty().length))) }
    var focused by remember { mutableStateOf(false) }
    fun commit() { m.setField(f.field, text.text); done() }
    val size = FormLayout.fontSize(f.rect.height, f.multiline) * s
    BasicTextField(
        text, { text = it },
        Modifier.offset { IntOffset((f.rect.left * s).roundToInt(), (f.rect.top * s).roundToInt()) }
            .size(with(density) { (f.rect.width * s).toDp() }, with(density) { (f.rect.height * s).toDp() })
            .background(Color.White).border(1.5.dp, Triage.palette.accent)
            .padding(horizontal = with(density) { (2f * s).toDp() })
            .focusRequester(focus)
            .onFocusChanged { st -> if (st.isFocused) focused = true else if (focused) commit() },
        textStyle = TextStyle(color = Color.Black, fontSize = with(density) { size.toSp() }),
        singleLine = !f.multiline,
        keyboardOptions = KeyboardOptions(imeAction = if (f.multiline) ImeAction.Default else ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { commit() }),
    )
    LaunchedEffect(f) { runCatching { focus.requestFocus() } }
}

/** How big a field's words are drawn: like PDFKit's auto size, within reason (pure, tested). */
object FormLayout {
    fun fontSize(height: Float, multiline: Boolean): Float = if (multiline) 10f else (height * 0.62f).coerceIn(6f, 14f)
}

private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.SANS_SERIF }

private fun DrawScope.drawMark(mk: Mark, s: Float) {
    when (mk) {
        is Mark.Ink -> {
            if (mk.points.isEmpty()) return
            val path = Path().apply { moveTo(mk.points[0].x * s, mk.points[0].y * s); for (o in mk.points.drop(1)) lineTo(o.x * s, o.y * s) }
            if (mk.points.size == 1) path.lineTo(mk.points[0].x * s + 0.5f, mk.points[0].y * s + 0.5f)
            drawPath(path, Color(mk.color).copy(alpha = if (mk.marker) 0.35f else 1f), style = Stroke(mk.width * s, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
        is Mark.Box -> drawRect(when (mk.fill) { Mark.Fill.Highlight -> Color(0x80FFCC00); Mark.Fill.White -> Color.White; Mark.Fill.Redact -> Color.Black },
            Offset(mk.rect.left * s, mk.rect.top * s), Size(mk.rect.width * s, mk.rect.height * s))
        is Mark.Line -> drawLine(Color(mk.color), Offset(mk.from.x * s, mk.from.y * s), Offset(mk.to.x * s, mk.to.y * s), mk.width * s)
        is Mark.Text -> drawIntoCanvas { cv ->
            textPaint.typeface = PdfFonts.typeface(mk.look)
            textPaint.textSize = mk.size * s
            textPaint.color = mk.color
            for ((i, line) in mk.lines.withIndex()) {
                val wpx = textPaint.measureText(line)
                val x = if (mk.rightEdge) mk.at.x * s - wpx else mk.at.x * s
                cv.nativeCanvas.drawText(line, x, (mk.at.y + mk.size * 0.85f + i * mk.size * 1.2f) * s, textPaint)
            }
        }
        is Mark.Picture -> drawIntoCanvas { cv ->
            cv.nativeCanvas.drawBitmap(mk.bitmap, null, RectF(mk.rect.left * s, mk.rect.top * s, mk.rect.right * s, mk.rect.bottom * s), null)
        }
    }
}

@Composable
private fun InkBar(m: PdfEditorModel) {
    val p = Triage.palette
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text("One finger draws · two fingers scroll", style = MaterialTheme.typography.labelSmall, color = p.secondary)
        Row(Modifier.padding(top = 4.dp).background(p.card, RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (k in InkKind.entries) {
                val icon = when (k) { InkKind.Pen -> Icons.Filled.Draw; InkKind.Marker -> Icons.Filled.BorderColor; InkKind.Eraser -> Icons.Filled.CleaningServices }
                IconButton(onClick = { m.ink = k }, Modifier.size(34.dp).background(if (m.ink == k) p.accent.copy(alpha = 0.3f) else Color.Transparent, CircleShape)) {
                    Icon(icon, k.name, tint = p.accent)
                }
            }
            Box(Modifier.width(1.dp).height(24.dp).background(p.stroke))
            for (col in inkColors) {
                val on = m.inkColor == col && m.ink != InkKind.Eraser
                Box(Modifier.size(30.dp).clickable { m.inkColor = col; if (m.ink == InkKind.Eraser) m.ink = InkKind.Pen }, contentAlignment = Alignment.Center) {
                    Box(Modifier.size(22.dp).background(Color(col), CircleShape).then(if (on) Modifier.border(2.5.dp, p.text, CircleShape) else Modifier))
                }
            }
            Box(Modifier.width(1.dp).height(24.dp).background(p.stroke))
            Box(Modifier.size(30.dp).clickable { m.inkWidth = if (m.inkWidth >= 8f) 2f else m.inkWidth * 2 }, contentAlignment = Alignment.Center) {
                Box(Modifier.size((4 + m.inkWidth * 1.6f).dp).background(p.text, CircleShape))
            }
        }
    }
}

@Composable
private fun SelectionBar(onChange: () -> Unit, onMark: (String) -> Unit) {
    val p = Triage.palette
    Row(Modifier.background(p.card, RoundedCornerShape(50)).padding(horizontal = 12.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        IconButton(onClick = onChange) { Icon(Icons.Filled.EditNote, "Change words", tint = p.accent) }
        IconButton(onClick = { onMark("highlight") }) { Icon(Icons.Filled.Highlight, "Highlight", tint = p.accent) }
        IconButton(onClick = { onMark("underline") }) { Icon(Icons.Filled.FormatUnderlined, "Underline", tint = p.accent) }
        IconButton(onClick = { onMark("strike") }) { Icon(Icons.Filled.StrikethroughS, "Strike", tint = p.accent) }
        IconButton(onClick = { onMark("redact") }) { Icon(Icons.Filled.Square, "Redact", tint = p.warn) }
    }
}

@Composable
private fun FindBar(q: String, onQ: (String) -> Unit, count: Int, at: Int, onGo: () -> Unit, onPrev: () -> Unit, onNext: () -> Unit, onClose: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.padding(horizontal = 12.dp, vertical = 6.dp).fillMaxWidth().background(p.card, RoundedCornerShape(14.dp)).padding(horizontal = 8.dp),
        verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(q, onQ, Modifier.weight(1f), singleLine = true, placeholder = { Text("Find") },
            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(imeAction = androidx.compose.ui.text.input.ImeAction.Search),
            keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSearch = { onGo() }))
        if (count > 0) Text("${at + 1} of $count", Modifier.padding(horizontal = 6.dp), style = MaterialTheme.typography.labelSmall, color = p.secondary)
        IconButton(onClick = onPrev, enabled = count > 0) { Icon(Icons.Filled.KeyboardArrowUp, "Previous", tint = p.accent) }
        IconButton(onClick = onNext, enabled = count > 0) { Icon(Icons.Filled.KeyboardArrowDown, "Next", tint = p.accent) }
        IconButton(onClick = onClose) { Icon(Icons.Filled.Close, "Close", tint = p.secondary) }
    }
}

// MARK: - Signature

/** Your signature stays on this phone only (app-private storage, not backed up). */
object SignatureStore {
    private fun file(ctx: android.content.Context) = File(ctx.filesDir, "signature.png")
    fun load(ctx: android.content.Context): Bitmap? = file(ctx).takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) }
    fun save(ctx: android.content.Context, b: Bitmap) { runCatching { file(ctx).outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) } } }
}

@Composable
private fun SignatureSheet(onCancel: () -> Unit, done: (Bitmap) -> Unit) {
    val p = Triage.palette
    val ctx = LocalContext.current
    val saved = remember { SignatureStore.load(ctx) }
    var drawingNew by remember { mutableStateOf(saved == null) }
    val strokes = remember { mutableStateListOf<List<Offset>>() }
    val live = remember { mutableStateListOf<Offset>() }
    Dialog(onDismissRequest = onCancel) {
        Column(Modifier.fillMaxWidth().background(p.bg, RoundedCornerShape(20.dp)).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onCancel) { Text("Cancel") }
                Text("Signature", Modifier.weight(1f), textAlign = TextAlign.Center, fontWeight = FontWeight.SemiBold, color = p.text)
                Spacer(Modifier.width(64.dp))
            }
            if (saved != null && !drawingNew) {
                androidx.compose.foundation.Image(saved.asImageBitmap(), null,
                    Modifier.fillMaxWidth().height(140.dp).background(Color.White, RoundedCornerShape(14.dp)).padding(12.dp))
                Button(onClick = { done(saved) }, Modifier.fillMaxWidth()) { Text("Use this signature") }
                OutlinedButton(onClick = { drawingNew = true }, Modifier.fillMaxWidth()) { Text("Draw a new one") }
            } else {
                Canvas(Modifier.fillMaxWidth().height(220.dp).background(Color.White, RoundedCornerShape(14.dp))
                    .pointerInput(Unit) {
                        detectDragGestures(
                            onDragStart = { o -> live.clear(); live += o },
                            onDrag = { ch, _ -> ch.consume(); live += ch.position },
                            onDragEnd = { if (live.isNotEmpty()) strokes += live.toList(); live.clear() },
                        )
                    }) {
                    drawLine(Color.Gray.copy(alpha = 0.4f), Offset(24.dp.toPx(), size.height - 50.dp.toPx()), Offset(size.width - 24.dp.toPx(), size.height - 50.dp.toPx()), 1.dp.toPx())
                    for (st in strokes + listOf(live.toList())) {
                        if (st.size < 2) continue
                        val path = Path().apply { moveTo(st[0].x, st[0].y); for (o in st.drop(1)) lineTo(o.x, o.y) }
                        drawPath(path, Color.Black, style = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                    }
                }
                Row {
                    TextButton(onClick = { strokes.clear() }) { Text("Clear") }
                    Spacer(Modifier.weight(1f))
                    val stroke = with(LocalDensity.current) { 4.dp.toPx() }
                    TextButton(onClick = {
                        val img = signatureBitmap(strokes, stroke) ?: return@TextButton
                        SignatureStore.save(ctx, img)
                        done(img)
                    }) { Text("Use", fontWeight = FontWeight.SemiBold) }
                }
            }
        }
    }
}

/** The strokes, cropped to what was drawn, on a transparent picture. */
private fun signatureBitmap(strokes: List<List<Offset>>, width: Float): Bitmap? {
    val all = strokes.flatten()
    if (all.isEmpty()) return null
    val pad = 6f + width
    val l = all.minOf { it.x } - pad; val t = all.minOf { it.y } - pad
    val r = all.maxOf { it.x } + pad; val b = all.maxOf { it.y } + pad
    val bmp = Bitmap.createBitmap(maxOf(1, (r - l).toInt()), maxOf(1, (b - t).toInt()), Bitmap.Config.ARGB_8888)
    val cv = android.graphics.Canvas(bmp)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = android.graphics.Color.BLACK; style = Paint.Style.STROKE; strokeWidth = width
        strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
    }
    for (st in strokes) {
        if (st.size < 2) continue
        val path = android.graphics.Path().apply { moveTo(st[0].x - l, st[0].y - t); for (o in st.drop(1)) lineTo(o.x - l, o.y - t) }
        cv.drawPath(path, paint)
    }
    return bmp
}

// MARK: - Pages

@Composable
private fun PagesSheet(m: PdfEditorModel, onDone: () -> Unit) {
    val p = Triage.palette
    var selected by remember { mutableStateOf<Int?>(null) }
    Dialog(onDismissRequest = onDone, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        ThemeBackdrop {
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Spacer(Modifier.width(64.dp))
                    Text("Pages", Modifier.weight(1f), textAlign = TextAlign.Center, fontWeight = FontWeight.SemiBold, color = p.text)
                    TextButton(onClick = onDone) { Text("Done", fontWeight = FontWeight.SemiBold) }
                }
                LazyVerticalGrid(GridCells.Adaptive(100.dp), Modifier.weight(1f), contentPadding = PaddingValues(14.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    items(m.refs.size, key = { m.refs[it].key }) { i ->
                        val r = m.refs[i]
                        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { selected = if (selected == i) null else i }) {
                            Box(Modifier.height(130.dp).fillMaxWidth()
                                .border(if (selected == i) 3.dp else 1.dp, if (selected == i) p.accent else p.stroke, RoundedCornerShape(4.dp)).padding(3.dp),
                                contentAlignment = Alignment.Center) {
                                Box(Modifier.fillMaxSize().graphicsLayer(rotationZ = r.rot.toFloat(), scaleX = if (r.rot % 180 != 0) 0.75f else 1f, scaleY = if (r.rot % 180 != 0) 0.75f else 1f),
                                    contentAlignment = Alignment.Center) {
                                    val pages = m.pages
                                    if (r.blank || pages == null) Box(Modifier.fillMaxSize().background(Color.White))
                                    else PdfPageImage(pages, r.src, version = m.version)
                                }
                            }
                            Text("${i + 1}", style = MaterialTheme.typography.labelSmall, color = p.text)
                        }
                    }
                }
                val sel = selected
                Row(Modifier.fillMaxWidth().background(p.card).padding(horizontal = 6.dp, vertical = 4.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                    IconButton(onClick = { sel?.let { m.move(it, -1); selected = it - 1 } }, enabled = sel != null && sel > 0) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Move left", tint = p.accent) }
                    IconButton(onClick = { sel?.let { m.move(it, 1); selected = it + 1 } }, enabled = sel != null && sel < m.refs.size - 1) { Icon(Icons.AutoMirrored.Filled.ArrowForward, "Move right", tint = p.accent) }
                    IconButton(onClick = { sel?.let { m.rotate(it) } }, enabled = sel != null) { Icon(Icons.Filled.Rotate90DegreesCw, "Rotate", tint = p.accent) }
                    IconButton(onClick = { sel?.let { m.duplicate(it); selected = it + 1 } }, enabled = sel != null) { Icon(Icons.Filled.ContentCopy, "Duplicate", tint = p.accent) }
                    IconButton(onClick = { m.blank(sel); selected = ((sel ?: (m.refs.size - 2)) + 1) }) { Icon(Icons.Filled.AddBox, "Blank page", tint = p.accent) }
                    IconButton(onClick = { sel?.let { m.delete(it); selected = null } }, enabled = sel != null && m.refs.size > 1) { Icon(Icons.Filled.Delete, "Delete", tint = p.warn) }
                }
            }
        }
    }
}

/** A picked picture, no bigger than [max] pixels on its long side. */
private fun decodeScaled(ctx: android.content.Context, u: android.net.Uri, max: Int): Bitmap? = runCatching {
    val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    ctx.contentResolver.openInputStream(u)?.use { BitmapFactory.decodeStream(it, null, o) }
    var s = 1
    while (maxOf(o.outWidth, o.outHeight) / s > max) s *= 2
    ctx.contentResolver.openInputStream(u)?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = s }) }
}.getOrNull()

