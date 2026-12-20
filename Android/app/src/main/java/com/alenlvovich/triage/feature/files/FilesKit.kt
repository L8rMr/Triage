package com.alenlvovich.triage.feature.files

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.provider.DocumentsContract
import android.view.HapticFeedbackConstants
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Cloud
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.DeleteSweep
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.Movie
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Memory
import androidx.compose.material.icons.filled.Terminal
import androidx.compose.material.icons.filled.Mail
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.alenlvovich.triage.core.models.FileEntry
import com.alenlvovich.triage.ui.components.themedCard
import com.alenlvovich.triage.ui.theme.Triage
import kotlinx.coroutines.delay
import java.io.File

// Bits every Files screen shares: the error alert and "done" toast (ToolChrome on the iPhone), the progress card,
// the header with a back arrow, icons for the iPhone's symbol names, and getting files in and out of the phone.

@Stable
class Chrome {
    var error by mutableStateOf<String?>(null)
    var toast by mutableStateOf<String?>(null)
    var busy by mutableStateOf<String?>(null)
    var progress by mutableDoubleStateOf(0.0)
    private var n = 0
    /** The toast's id, so a newer one isn't cleared by an older timer. */
    var toastId by mutableStateOf(0); private set
    fun say(s: String) { toast = s; toastId = ++n }
    /** A "Part of Triage Pro" refusal already opened the locked card; one dialog is enough. */
    fun fail(e: Throwable) { val m = e.message ?: "Something went wrong"; if (!m.startsWith("Part of Triage Pro")) error = m }
}

@Composable fun rememberChrome() = remember { Chrome() }

/** The error alert, the toast and the progress card over a screen. Put it last in the screen's Box. */
@Composable
fun BoxScope.ChromeOverlay(c: Chrome, bottomPad: Int = 24) {
    val p = Triage.palette
    c.busy?.let { b ->
        Column(Modifier.align(Alignment.Center).width(240.dp).themedCard().padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            LinearProgressIndicator(progress = { c.progress.toFloat().coerceIn(0f, 1f) }, Modifier.width(180.dp), color = p.accent, trackColor = p.stroke)
            Text(b, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold, color = p.text, textAlign = TextAlign.Center)
            Text("${(c.progress * 100).toInt()}%", style = MaterialTheme.typography.labelSmall, color = p.secondary)
        }
    }
    AnimatedVisibility(c.toast != null, Modifier.align(Alignment.BottomCenter).padding(bottom = bottomPad.dp),
        enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
        Text(c.toast ?: "", Modifier.background(p.card, RoundedCornerShape(50)).padding(horizontal = 16.dp, vertical = 10.dp),
            style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold, color = p.text)
    }
    val view = LocalView.current
    LaunchedEffect(c.toastId) {
        if (c.toast == null) return@LaunchedEffect
        // the iPhone's success tap
        view.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY)
        delay(2500); c.toast = null
    }
    c.error?.let { e ->
        AlertDialog(
            onDismissRequest = { c.error = null },
            confirmButton = { TextButton(onClick = { c.error = null }) { Text("OK") } },
            title = { Text("Couldn't do that") },
            text = { Text(e) },
        )
    }
}

/** A screen's own title row: back, the title, and its actions (the shell's bar has no room for them). */
@Composable
fun Header(title: String, onBack: (() -> Unit)?, subtitle: String? = null, actions: @Composable RowScope.() -> Unit = {}) {
    val p = Triage.palette
    Row(Modifier.fillMaxWidth().height(52.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        if (onBack != null) IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = p.accent) }
        else Box(Modifier.size(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, color = p.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
            subtitle?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = p.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis) }
        }
        actions()
    }
}

/** The iPhone's SF Symbol names (from FileEntry.symbol and the computer's places) as Material icons. */
fun symbolIcon(symbol: String): ImageVector {
    val s = symbol.lowercase()
    return when {
        s.startsWith("folder") -> Icons.Filled.Folder
        s == "photo" || s.startsWith("photo.") -> Icons.Filled.Image
        s.contains("photo") -> Icons.Filled.PhotoLibrary
        s.startsWith("film") || s.contains("video") || s.contains("movie") -> Icons.Filled.Movie
        s.startsWith("waveform") -> Icons.Filled.GraphicEq
        s.contains("music") -> Icons.Filled.MusicNote
        s.startsWith("doc.richtext") -> Icons.Filled.PictureAsPdf
        s.startsWith("app") || s.contains("square.stack") -> Icons.Filled.Apps
        s.startsWith("shippingbox") || s.contains("archive") -> Icons.Filled.Inventory2
        s.contains("chevron.left.forwardslash") -> Icons.Filled.Code
        s.startsWith("house") -> Icons.Filled.Home
        s.contains("arrow.down") || s.contains("download") -> Icons.Filled.Download
        s.contains("desktop") || s.contains("laptop") || s.contains("display") || s.contains("pc") -> Icons.Filled.Computer
        s.contains("externaldrive") || s.contains("internaldrive") || s.contains("server") -> Icons.Filled.Storage
        s.contains("icloud") || s.contains("cloud") -> Icons.Filled.Cloud
        s.contains("trash") -> Icons.Filled.Delete
        s.contains("sparkles") || s.contains("broom") -> Icons.Filled.DeleteSweep
        s.contains("memorychip") || s.contains("cpu") -> Icons.Filled.Memory
        s.contains("terminal") || s.contains("hammer") || s.contains("wrench") -> Icons.Filled.Terminal
        s.contains("envelope") || s.contains("mail") -> Icons.Filled.Mail
        s.contains("globe") || s.contains("safari") -> Icons.Filled.Language
        s.contains("clock") -> Icons.Filled.Schedule
        else -> Icons.Filled.Description
    }
}

fun FileEntry.icon(): ImageVector = symbolIcon(symbol)

/** Moving files between the phone and the rest of Android: the cache, the share sheet, the system's save dialog. */
object PhoneFiles {
    fun authority(ctx: Context) = ctx.packageName + ".files"

    /** A fresh folder for one download, so two files with the same name never clash. */
    fun downloadTarget(ctx: Context, remotePath: String): File {
        val dir = File(ctx.cacheDir, "dl/" + Integer.toHexString(remotePath.hashCode()) + "-" + System.nanoTime().toString(36))
        dir.mkdirs()
        return File(dir, Paths.safeName(Paths.name(remotePath)))
    }

    fun mime(name: String): String =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(Paths.ext(name)) ?: "application/octet-stream"

    fun uri(ctx: Context, f: File): Uri = FileProvider.getUriForFile(ctx, authority(ctx), f)

    /** The Android share sheet: Save to Drive, Nearby Share, any app. */
    fun share(ctx: Context, files: List<File>) {
        if (files.isEmpty()) return
        val uris = files.map { uri(ctx, it) }
        val types = files.map { mime(it.name) }.distinct()
        val type = if (types.size == 1) types[0] else types.map { it.substringBefore('/') }.distinct().singleOrNull()?.let { "$it/*" } ?: "*/*"
        val send = if (uris.size == 1) Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
                   else Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
        send.type = type
        send.clipData = ClipData.newRawUri(files[0].name, uris[0]).apply { uris.drop(1).forEach { addItem(ClipData.Item(it)) } }
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        ctx.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** Open in another app (the phone's Quick Look). False when nothing on the phone opens this kind of file. */
    fun openElsewhere(ctx: Context, f: File): Boolean {
        val i = Intent(Intent.ACTION_VIEW).setDataAndType(uri(ctx, f), mime(f.name))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        return runCatching { ctx.startActivity(Intent.createChooser(i, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true }.getOrDefault(false)
    }

    /** Copy into a file the person chose with the system's save dialog (CreateDocument). */
    fun copyTo(ctx: Context, f: File, dest: Uri) {
        ctx.contentResolver.openOutputStream(dest, "w")?.use { out -> f.inputStream().use { it.copyTo(out) } }
            ?: error("Couldn't write there")
    }

    /** Copy several into a folder the person chose (OpenDocumentTree). Returns how many landed. */
    fun copyToTree(ctx: Context, files: List<File>, tree: Uri): Int {
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        var n = 0
        for (f in files) {
            val doc = DocumentsContract.createDocument(ctx.contentResolver, parent, mime(f.name), f.name) ?: continue
            ctx.contentResolver.openOutputStream(doc, "w")?.use { out -> f.inputStream().use { it.copyTo(out) } }
            n++
        }
        return n
    }

    /** A picked file's display name. */
    fun nameOf(ctx: Context, u: Uri): String {
        runCatching {
            ctx.contentResolver.query(u, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0)?.let { return it }
            }
        }
        return u.lastPathSegment?.let { Paths.name(it) } ?: "file"
    }

    /** A picked file's size, when the provider says (for the progress bar). */
    fun sizeOf(ctx: Context, u: Uri): Long? = runCatching {
        ctx.contentResolver.query(u, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
    }.getOrNull()

    /** A picked file's bytes, all at once (small things: a PDF being edited). Uploads stream instead (MacLink.upload). */
    fun read(ctx: Context, u: Uri): ByteArray? = runCatching { ctx.contentResolver.openInputStream(u)?.use { it.readBytes() } }.getOrNull()

    /** Old downloads go when the app starts a new one a day later; Android also clears the cache when it's short. */
    fun sweep(ctx: Context) {
        val root = File(ctx.cacheDir, "dl")
        val old = System.currentTimeMillis() - 24 * 3600 * 1000L
        root.listFiles()?.filter { it.lastModified() < old }?.forEach { it.deleteRecursively() }
    }
}

/**
 * Copies that come from the computer stay on this phone: marked sensitive (no preview in the clipboard pop-up) and
 * cleared after two minutes if nothing else was copied since (Pasteboard.copyLocal on the iPhone).
 */
object PhoneClipboard {
    private val main = Handler(Looper.getMainLooper())

    fun copyLocal(ctx: Context, text: String) {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = ClipData.newPlainText("Triage", text)
        if (Build.VERSION.SDK_INT >= 33) clip.description.extras = PersistableBundle().apply { putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true) }
        cm.setPrimaryClip(clip)
        main.postDelayed({
            val now = runCatching { cm.primaryClip?.getItemAt(0)?.text?.toString() }.getOrNull()
            if (now == text) runCatching { cm.clearPrimaryClip() }
        }, 120_000)
    }

    /** Plain copy (a path you asked for): stays until something else is copied. */
    fun copy(ctx: Context, text: String) {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Triage", text))
    }

    fun read(ctx: Context): String? {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        return runCatching { cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.coerceToText(ctx)?.toString() }.getOrNull()
    }
}
