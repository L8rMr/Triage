package com.alenlvovich.triage.feature.files

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.core.models.Fmt
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.serialization.json.JsonPrimitive
import java.text.DateFormat
import java.util.Base64
import java.util.Date

/** One thing you can do to a file: the long-press menu, the Info sheet and the swipe all list the same ones. */
data class FileAction(val title: String, val icon: ImageVector, val destructive: Boolean = false, val run: () -> Unit)

/** Thumbnails from the computer, kept while the app runs (ThumbCache on the iPhone). */
object ThumbCache {
    val shared = LruCache<String, ImageBitmap>(400)
}

/** Real thumbnails from the computer for pictures, PDFs and videos; icons for the rest. */
@Composable
fun ThumbView(entry: FileEntry, size: Int, modifier: Modifier = Modifier) {
    val p = Triage.palette
    val src = LocalFiles.current
    val key = "${if (src.phone) "phone" else ""}${entry.path}|$size"
    var image by remember(key) { mutableStateOf(ThumbCache.shared.get(key)) }
    LaunchedEffect(key) {
        if (image != null || !FileWords.wantsThumb(entry)) return@LaunchedEffect
        val d = runCatching { src.call("thumb", args("path" to entry.path, "size" to size)) }.getOrNull() ?: return@LaunchedEffect
        val b64 = (d["jpg"] as? JsonPrimitive)?.content ?: return@LaunchedEffect
        val bytes = runCatching { Base64.getDecoder().decode(b64) }.getOrNull() ?: return@LaunchedEffect
        val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap() ?: return@LaunchedEffect
        ThumbCache.shared.put(key, bmp)
        image = bmp
    }
    Box(modifier, contentAlignment = Alignment.Center) {
        val img = image
        if (img != null) Image(img, null, Modifier.fillMaxSize().clip(RoundedCornerShape(6.dp)), contentScale = ContentScale.Crop)
        else Icon(entry.icon(), null, Modifier.fillMaxSize().padding(if (entry.isDir) 2.dp else 6.dp), tint = if (entry.isDir) p.accent else p.secondary)
    }
}

@Composable
fun FileRow(entry: FileEntry, subtitle: String?, selected: Boolean?, modifier: Modifier = Modifier, more: (() -> Unit)? = null) {
    val p = Triage.palette
    Row(modifier.fillMaxWidth().padding(start = 16.dp, end = if (more == null) 16.dp else 4.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (selected != null) Icon(if (selected) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked, null, Modifier.size(22.dp),
            tint = if (selected) p.accent else p.stroke)
        ThumbView(entry, 80, Modifier.size(36.dp))
        Column(Modifier.weight(1f)) {
            Text(entry.shown, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodyLarge)
            val sub = subtitle ?: entry.modified?.let { "Modified ${Fmt.date(it)}" } ?: ""
            if (sub.isNotEmpty()) Text(sub, style = MaterialTheme.typography.bodySmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        val s = entry.size
        if (s != null && !entry.isDir) Text(Fmt.bytes(s), style = MaterialTheme.typography.bodySmall, color = p.secondary)
        if (more != null) androidx.compose.material3.IconButton(onClick = more) { Icon(Icons.Filled.MoreVert, "More for ${entry.shown}", tint = p.secondary) }
    }
}

@Composable
fun FileCell(entry: FileEntry, selected: Boolean, modifier: Modifier = Modifier) {
    val p = Triage.palette
    Column(modifier.fillMaxWidth()
        .background(if (selected) p.accent.copy(alpha = 0.15f) else androidx.compose.ui.graphics.Color.Transparent, RoundedCornerShape(12.dp))
        .padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box {
            ThumbView(entry, 200, Modifier.size(72.dp))
            if (selected) Icon(Icons.Filled.CheckCircle, null, Modifier.align(Alignment.BottomEnd).offset(6.dp, 6.dp).size(22.dp), tint = p.accent)
        }
        Text(entry.shown, style = MaterialTheme.typography.labelMedium, color = p.text, maxLines = 2, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
        val s = entry.size
        if (s != null && !entry.isDir) Text(Fmt.bytes(s), style = MaterialTheme.typography.labelSmall, color = p.secondary)
    }
}

private fun stamp(t: Double) = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date((t * 1000).toLong()))

/** Info: a big thumbnail, the facts, and every action. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FileInfoSheet(entry: FileEntry, actions: List<FileAction>, onDismiss: () -> Unit) {
    val p = Triage.palette
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false), containerColor = p.bg) {
        LazyColumn(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
            item {
                Column(Modifier.fillMaxWidth().padding(12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    ThumbView(entry, 400, Modifier.size(140.dp))
                    Text(entry.shown, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text, textAlign = TextAlign.Center)
                }
            }
            item {
                Column(Modifier.padding(horizontal = 20.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    entry.size?.let { Fact("Size", Fmt.bytes(it)) }
                    entry.modified?.let { Fact("Modified", stamp(it)) }
                    entry.used?.let { Fact("Last opened", stamp(it)) }
                    entry.type?.let { Fact("Kind", kindName(it, entry.name)) }
                    Fact("Where", Paths.parent(entry.path))
                }
                HorizontalDivider(color = p.stroke)
            }
            items(actions, key = { it.title }) { a ->
                Row(Modifier.fillMaxWidth().clickable { onDismiss(); a.run() }.padding(horizontal = 20.dp, vertical = 13.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Icon(a.icon, null, tint = if (a.destructive) p.warn else p.accent)
                    Text(a.title, color = if (a.destructive) p.warn else p.text)
                }
            }
            if (entry.trashable != true) item {
                Text("Triage protects system, Library, and hidden files from remote changes.", Modifier.padding(20.dp),
                    style = MaterialTheme.typography.bodySmall, color = p.secondary)
            }
        }
    }
}

@Composable
private fun Fact(label: String, value: String) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, color = p.text, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.weight(1f))
        Text(value, color = p.secondary, style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.End, modifier = Modifier.weight(2f, fill = false))
    }
}

/** "public.jpeg" → "JPEG image"; the computer's type id read the way a person would say it. */
fun kindName(type: String, name: String): String {
    val t = type.lowercase()
    val ext = Paths.ext(name).uppercase()
    return when {
        t == "public.folder" || t == "folder" -> "Folder"
        t.contains("pdf") -> "PDF document"
        t.contains("image") || t.contains("jpeg") || t.contains("png") || t.contains("heic") -> if (ext.isNotEmpty()) "$ext image" else "Image"
        t.contains("movie") || t.contains("video") || t.contains("mpeg-4") -> if (ext.isNotEmpty()) "$ext video" else "Video"
        t.contains("audio") || t.contains("mp3") -> if (ext.isNotEmpty()) "$ext audio" else "Audio"
        t.contains("application-bundle") || t.contains("application") && ext == "APP" -> "Application"
        t.contains("zip") || t.contains("archive") -> "Archive"
        t.contains("text") -> if (ext.isNotEmpty()) "$ext text" else "Text"
        ext.isNotEmpty() -> "$ext file"
        else -> type
    }
}

/** Browse to a folder on the computer to move or copy into. */
@Composable
fun FolderPicker(start: String, verb: String, onCancel: () -> Unit, choose: (String) -> Unit) {
    val p = Triage.palette
    val src = LocalFiles.current
    var path by remember { mutableStateOf(start) }
    val dirs = remember { mutableStateListOf<FileEntry>() }
    var loading by remember { mutableStateOf(true) }
    LaunchedEffect(path) {
        loading = true
        dirs.clear()
        runCatching { src.fetch<List<FileEntry>>("list", args("path" to path), field = "entries") }.getOrNull()
            ?.filter { it.isDir }?.sortedWith { a, b -> naturalOrder.compare(a.name, b.name) }?.let { dirs.addAll(it) }
        loading = false
    }
    Dialog(onDismissRequest = onCancel, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        ThemeBackdrop {
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = onCancel) { Text("Cancel", color = p.accent) }
                    Text(Paths.name(path), Modifier.weight(1f), color = p.text, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center,
                        maxLines = 1, overflow = TextOverflow.Ellipsis)
                    TextButton(onClick = { choose(path) }) { Text(verb, color = p.accent, fontWeight = FontWeight.SemiBold) }
                }
                HorizontalDivider(color = p.stroke)
                LazyColumn(Modifier.fillMaxSize()) {
                    if (!Paths.isRoot(path) && !(src.phone && path == com.alenlvovich.triage.core.files.PhoneShare.home)) item {
                        PickRow(Icons.Filled.ArrowUpward, "Up to ${Paths.name(Paths.parent(path))}") { path = Paths.parent(path) }
                    }
                    if (loading) item { Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = p.accent) } }
                    items(dirs, key = { it.path }) { d -> PickRow(Icons.Filled.Folder, d.name) { path = d.path } }
                }
            }
        }
    }
}

@Composable
private fun PickRow(icon: ImageVector, title: String, onClick: () -> Unit) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 18.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Icon(icon, null, tint = p.accent)
        Text(title, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.width(0.dp).weight(1f))
    }
}
