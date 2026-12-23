package com.alenlvovich.triage.core.files

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.MediaScannerConnection
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.os.storage.StorageManager
import android.provider.Settings
import android.util.Size
import com.alenlvovich.triage.core.Core
import com.alenlvovich.triage.core.link.Links
import com.alenlvovich.triage.core.link.LinkEvent
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.Phase
import com.alenlvovich.triage.core.link.args
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import java.io.ByteArrayOutputStream
import java.io.File

/** What a paired computer may do with this phone's files. Off until the person turns it on, on this phone. */
enum class Sharing(val key: String) {
    Off("off"), Look("look"), Full("full");
    companion object { fun of(k: String?) = entries.firstOrNull { it.key == k } ?: Off }
    /** Whether a computer asking for this gets an answer. */
    fun allows(op: String) = when (this) { Off -> false; Look -> op in PhoneDrive.READ; Full -> op in PhoneDrive.READ || op in PhoneDrive.WRITE }
}

/** This phone's files on Android: the permission, pictures of files, and answering the computers it's paired with. */
object PhoneShare {
    private lateinit var app: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val _sharing = MutableStateFlow(Sharing.Off)
    val sharing: StateFlow<Sharing> = _sharing

    val home: String get() = Environment.getExternalStorageDirectory().path

    val drive: PhoneDrive by lazy {
        val main = Environment.getExternalStorageDirectory()
        val cards = app.getSystemService(StorageManager::class.java).storageVolumes.filter { !it.isPrimary && it.state == Environment.MEDIA_MOUNTED }
            .mapNotNull { v -> (if (Build.VERSION.SDK_INT >= 30) v.directory else null)?.let { v.getDescription(app) to it } }
        PhoneDrive(listOf("This phone" to main) + cards, thumb = ::thumb, changed = { fs -> MediaScannerConnection.scanFile(app, fs.map { it.path }.toTypedArray(), null, null) })
    }

    fun init(context: Context) {
        app = context
        _sharing.value = Sharing.of(Core.prefs.string("phone.sharing"))
        scope.launch { if (allowed()) runCatching { drive.sweep() } }
        // each computer hears once per connection, and again when the switch moves
        scope.launch {
            val told = java.util.WeakHashMap<MacLink, Int>()
            Core.links.version.collect { for (l in Core.links.all.value) if (l.phase.value == Phase.Ready && told.put(l, l.session.value) != l.session.value) tell(l) }
        }
        scope.launch {
            Core.links.events.collect { (l, e) -> if (e is LinkEvent.Other && e.t == "phoneAsk") scope.launch { answer(l, e.body) } }
        }
    }

    fun share(s: Sharing) {
        _sharing.value = s; Core.prefs.put("phone.sharing", s.key)
        for (l in Core.links.all.value) if (l.phase.value == Phase.Ready) scope.launch { tell(l) }
    }

    /** Lets a computer know whether this phone's files are there to be asked for. Older computers don't have the question. */
    suspend fun tell(l: MacLink) {
        if (l.supports("phoneFiles")) runCatching { l.call("phoneFiles", args("sharing" to (if (allowed()) _sharing.value else Sharing.Off).key, "home" to home)) }
    }

    private suspend fun answer(l: MacLink, q: JsonObject) {
        val id = (q["id"] as? JsonPrimitive)?.contentOrNull ?: return
        val op = (q["op"] as? JsonPrimitive)?.contentOrNull ?: ""
        val said = try {
            if (!allowed()) throw PhoneDrive.Refused("Triage isn't allowed to see the files on this phone. Allow it in Triage › Files › This phone.")
            if (!_sharing.value.allows(op)) throw PhoneDrive.Refused(if (_sharing.value == Sharing.Look) "This phone only lets computers look. Change it in Triage on the phone: Files › This phone." else "This phone isn't sharing its files. Turn it on in Triage on the phone: Files › This phone.")
            args("id" to id, "ok" to true, "data" to drive.answer(op, q["args"] as? JsonObject ?: JsonObject(emptyMap())))
        } catch (e: PhoneDrive.Refused) { args("id" to id, "ok" to false, "error" to e.message) }
        catch (e: Exception) { args("id" to id, "ok" to false, "error" to "The phone couldn't do that") }
        l.send("phoneAnswer", said)
    }

    // MARK: Android's permission

    fun allowed(): Boolean = if (Build.VERSION.SDK_INT >= 30) Environment.isExternalStorageManager()
        else app.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED

    /** Android's own "All files access" page for Triage. */
    fun permissionPage(ctx: Context): Intent =
        Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:${ctx.packageName}"))
            .takeIf { it.resolveActivity(ctx.packageManager) != null } ?: Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)

    // MARK: Pictures of files

    private fun thumb(f: File, size: Int): ByteArray? = runCatching {
        val s = Size(size, size)
        val bmp = when (PhoneDrive.kind(f.name)) {
            "photos" -> ThumbnailUtils.createImageThumbnail(f, s, null)
            "videos" -> ThumbnailUtils.createVideoThumbnail(f, s, null)
            "audio" -> ThumbnailUtils.createAudioThumbnail(f, s, null)
            else -> if (f.name.endsWith(".pdf", true)) pdf(f, size) else null
        } ?: return null
        ByteArrayOutputStream().also { bmp.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray()
    }.getOrNull()

    private fun pdf(f: File, size: Int): Bitmap = ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
        PdfRenderer(fd).use { r -> r.openPage(0).use { pg ->
            val k = size.toFloat() / maxOf(pg.width, pg.height)
            Bitmap.createBitmap((pg.width * k).toInt().coerceAtLeast(1), (pg.height * k).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
                .also { it.eraseColor(Color.WHITE); pg.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY) }
        } }
    }
}
