package com.alenlvovich.triage.feature.files

import android.graphics.Bitmap
import com.alenlvovich.triage.ui.theme.natural
import android.graphics.BitmapFactory
import android.graphics.Color as AColor
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.rememberTransformableState
import androidx.compose.foundation.gestures.transformable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.alenlvovich.triage.ui.components.ThemeBackdrop
import com.alenlvovich.triage.ui.skin.CircularProgressIndicator
import com.alenlvovich.triage.ui.skin.Icon
import com.alenlvovich.triage.ui.skin.IconButton
import com.alenlvovich.triage.ui.theme.Triage
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Android's own PDF renderer, one page at a time (it can't do two at once), off the main thread. */
class PdfPages(file: File) : AutoCloseable {
    private val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    private val r = PdfRenderer(fd)
    private val lock = Mutex()
    val count = r.pageCount
    /** Each page's size in points, as displayed (the page's own rotation and crop applied). */
    val sizes: List<Pair<Int, Int>> = (0 until count).map { i -> r.openPage(i).use { it.width to it.height } }
    private var closed = false

    suspend fun render(index: Int, widthPx: Int): Bitmap? = lock.withLock {
        if (closed || index !in 0 until count) return@withLock null
        withContext(Dispatchers.IO) {
            r.openPage(index).use { pg ->
                val w = widthPx.coerceIn(64, 2400)
                val h = (w.toFloat() * pg.height / maxOf(pg.width, 1)).toInt().coerceAtLeast(1)
                val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                bmp.eraseColor(AColor.WHITE)
                pg.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                bmp
            }
        }
    }

    override fun close() {
        closed = true
        runCatching { r.close() }; runCatching { fd.close() }
    }
}

/** One page, drawn as wide as it's laid out. */
@Composable
fun PdfPageImage(pages: PdfPages, index: Int, modifier: Modifier = Modifier, version: Int = 0) {
    val (pw, ph) = pages.sizes.getOrElse(index) { 612 to 792 }
    BoxWithConstraints(modifier.fillMaxWidth().aspectRatio(pw.toFloat() / maxOf(ph, 1)).background(Color.White)) {
        val px = with(LocalDensity.current) { maxWidth.toPx() }.toInt()
        var bmp by remember(pages, index) { mutableStateOf<Bitmap?>(null) }
        LaunchedEffect(pages, index, px, version) { bmp = pages.render(index, px) }
        bmp?.let { Image(it.asImageBitmap(), null, Modifier.fillMaxSize().natural(), contentScale = ContentScale.FillBounds) }
    }
}

/** Open a file that came from the computer: pictures, PDFs and text right here, anything else in another app. */
@Composable
fun PreviewDialog(file: File, onEditPdf: (() -> Unit)?, onClose: () -> Unit) {
    val ctx = LocalContext.current
    val p = Triage.palette
    val ext = Paths.ext(file.name)
    val kind = when {
        ext in setOf("png", "jpg", "jpeg", "gif", "webp", "bmp", "heic", "heif") -> "image"
        ext == "pdf" -> "pdf"
        ext in setOf("txt", "md", "csv", "json", "log", "xml", "html", "css", "js", "ts", "kt", "swift", "py", "sh", "yml", "yaml", "ini", "cfg", "conf", "plist", "tsv", "cs", "c", "h", "cpp", "java", "go", "rs", "rb", "sql") -> "text"
        else -> "other"
    }
    if (kind == "other") {
        LaunchedEffect(file) {
            if (!PhoneFiles.openElsewhere(ctx, file)) PhoneFiles.share(ctx, listOf(file))
            onClose()
        }
        return
    }
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        ThemeBackdrop {
            Column(Modifier.fillMaxSize()) {
                Header(file.name, onBack = onClose) {
                    if (onEditPdf != null && kind == "pdf") IconButton(onClick = onEditPdf) { Icon(Icons.Filled.Edit, "Edit PDF", tint = p.accent) }
                    IconButton(onClick = { PhoneFiles.openElsewhere(ctx, file) }) { Icon(Icons.AutoMirrored.Filled.OpenInNew, "Open in another app", tint = p.accent) }
                    IconButton(onClick = { PhoneFiles.share(ctx, listOf(file)) }) { Icon(Icons.Filled.Share, "Share", tint = p.accent) }
                }
                Box(Modifier.weight(1f).fillMaxWidth()) {
                    when (kind) {
                        "image" -> ZoomImage(file)
                        "pdf" -> PdfScroll(file)
                        else -> TextPreview(file)
                    }
                }
            }
        }
    }
}

@Composable
private fun ZoomImage(file: File) {
    var bmp by remember(file) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(file) {
        bmp = withContext(Dispatchers.IO) {
            val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, o)
            var s = 1
            while (maxOf(o.outWidth, o.outHeight) / s > 3000) s *= 2
            BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = s })
        }
    }
    var scale by remember { mutableFloatStateOf(1f) }
    var dx by remember { mutableFloatStateOf(0f) }
    var dy by remember { mutableFloatStateOf(0f) }
    val t = rememberTransformableState { z, pan, _ ->
        scale = (scale * z).coerceIn(1f, 8f)
        if (scale == 1f) { dx = 0f; dy = 0f } else { dx += pan.x; dy += pan.y }
    }
    Box(Modifier.fillMaxSize().transformable(t), contentAlignment = Alignment.Center) {
        val b = bmp
        if (b == null) CircularProgressIndicator()
        else Image(b.asImageBitmap(), null, Modifier.fillMaxSize().graphicsLayer(scaleX = scale, scaleY = scale, translationX = dx, translationY = dy),
            contentScale = ContentScale.Fit)
    }
}

@Composable
private fun PdfScroll(file: File) {
    var pages by remember { mutableStateOf<PdfPages?>(null) }
    var failed by remember { mutableStateOf<String?>(null) }
    DisposableEffect(file) {
        runCatching { PdfPages(file) }.onSuccess { pages = it }.onFailure { failed = "This PDF can't be shown here: ${it.message ?: "it may be locked"}" }
        onDispose { pages?.close() }
    }
    val pg = pages
    if (pg == null) { failed?.let { Text(it, Modifier.padding(20.dp), color = Triage.palette.secondary) }; return }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        items(pg.count) { i -> PdfPageImage(pg, i) }
    }
}

@Composable
private fun TextPreview(file: File) {
    var text by remember(file) { mutableStateOf("") }
    LaunchedEffect(file) {
        text = withContext(Dispatchers.IO) {
            file.inputStream().use { s ->
                val buf = ByteArray(512 * 1024)
                val n = s.read(buf).coerceAtLeast(0)
                String(buf, 0, n, Charsets.UTF_8) + if (file.length() > n) "\n…" else ""
            }
        }
    }
    Box(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).horizontalScroll(rememberScrollState()).padding(14.dp)) {
        Text(text, style = com.alenlvovich.triage.ui.skin.LocalSkin.current.code(MaterialTheme.typography.bodySmall), color = Triage.palette.text)
    }
}
