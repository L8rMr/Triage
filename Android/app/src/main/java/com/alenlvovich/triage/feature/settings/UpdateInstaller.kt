package com.alenlvovich.triage.feature.settings

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

/**
 * Settings › Updates' "Update": downloads the newer APK from GitHub into the app's cache, checks it is Triage, newer,
 * and signed with the same key as this copy, then hands it to Android's installer. Android still shows its own
 * "Do you want to update this app?" sheet (an app can't skip that), and the first time it asks you to let Triage
 * install apps. Your settings, computers, and Pro key stay: it's an update, not a reinstall.
 */
object UpdateInstaller {
    /** What went wrong, in a sentence for Settings. */
    class Failed(message: String) : Exception(message)

    private val http by lazy {
        OkHttpClient.Builder().connectTimeout(15, TimeUnit.SECONDS).readTimeout(60, TimeUnit.SECONDS).build()
    }

    /** May this app open the installer? (Settings › Apps › Triage › Install unknown apps.) */
    fun allowed(ctx: Context): Boolean = ctx.packageManager.canRequestPackageInstalls()

    /** The system page where you turn on "Allow from this source" for Triage. */
    fun allowIntent(ctx: Context): Intent =
        Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${ctx.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /** Only Triage's own releases: the APK URL comes from GitHub's API, but never trust it blindly. */
    fun trustedUrl(url: String): Boolean {
        val u = runCatching { java.net.URI(url) }.getOrNull() ?: return false
        return u.scheme == "https" && u.host?.lowercase() == "github.com" &&
            u.path?.startsWith("/L8rMr/Triage/releases/download/", ignoreCase = true) == true && u.path?.contains("..") != true
    }

    /** Where GitHub's redirect may end: its asset hosts (the request itself had to start at Triage's releases). */
    private fun trustedFinal(url: okhttp3.HttpUrl): Boolean =
        url.isHttps && url.host.lowercase().let { it == "objects.githubusercontent.com" || it == "release-assets.githubusercontent.com" ||
            (it == "github.com" && url.encodedPath.startsWith("/L8rMr/Triage/releases/download/", ignoreCase = true)) }

    /** Download to cache/update/Triage-update.apk, reporting 0..1 when the size is known. */
    suspend fun download(ctx: Context, url: String, progress: (Float?) -> Unit): File = withContext(Dispatchers.IO) {
        if (!trustedUrl(url)) throw Failed("That download isn't from Triage's GitHub page, so it wasn't opened")
        val dir = File(ctx.cacheDir, "update").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val out = File(dir, "Triage-update.apk")
        val req = Request.Builder().url(url).header("User-Agent", "Triage-Android").build()
        http.newCall(req).execute().use { r ->
            if (!r.isSuccessful) throw Failed("GitHub answered ${r.code}. Try again in a minute.")
            if (!trustedFinal(r.request.url)) throw Failed("That download didn't come from Triage's GitHub page, so it wasn't opened")
            val body = r.body ?: throw Failed("GitHub sent an empty download")
            val total = body.contentLength().takeIf { it > 0 }
            body.byteStream().use { input ->
                out.outputStream().use { o ->
                    val buf = ByteArray(64 * 1024)
                    var done = 0L
                    var last = -1
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        o.write(buf, 0, n)
                        done += n
                        val pct = total?.let { (done * 100 / it).toInt() }
                        if (pct != last) { last = pct ?: -1; progress(total?.let { done.toFloat() / it }) }
                    }
                }
            }
        }
        out
    }

    /** Is this APK Triage, newer than what's installed, and signed by the same key? Throws Failed when not. */
    fun check(ctx: Context, apk: File) {
        val pm = ctx.packageManager
        @Suppress("DEPRECATION")
        val got = pm.getPackageArchiveInfo(apk.path, PackageManager.GET_SIGNING_CERTIFICATES)
            ?: throw Failed("The download didn't finish properly. Try again.")
        if (got.packageName != ctx.packageName) throw Failed("That download isn't Triage, so it wasn't installed")
        @Suppress("DEPRECATION")
        val mine = pm.getPackageInfo(ctx.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        if (got.longVersionCode <= mine.longVersionCode) throw Failed("You already have this build or a newer one")
        val a = certs(got); val b = certs(mine)
        if (a.isEmpty() || a != b)
            throw Failed("That build is signed differently from the Triage you have, so Android wouldn't update it. Get Triage from its download page instead.")
    }

    fun certs(info: PackageInfo): Set<String> {
        val s = info.signingInfo ?: return emptySet()
        val sigs = if (s.hasMultipleSigners()) s.apkContentsSigners else s.signingCertificateHistory
        return sigs.orEmpty().map { sha256(it.toByteArray()) }.toSet()
    }

    fun sha256(b: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(b).joinToString("") { "%02x".format(it) }

    /** Open Android's installer on the checked APK. */
    fun install(ctx: Context, apk: File) {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", apk)
        val i = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        ctx.startActivity(i)
    }
}


/**
 * The update downloading in the background: it keeps going while you use the rest of the app (it used to stop the
 * moment you left Settings, so you had to sit and watch it). Settings shows its progress; when it's checked, Android's
 * installer opens, right away if Triage is on screen, else as soon as you come back to it.
 */
object UpdateJob {
    sealed interface State {
        data object Idle : State
        data class Downloading(val progress: Float?) : State
        data object Checking : State
        /** Downloaded and checked: waiting for Triage to be on screen to open the installer. */
        data class Ready(val apk: File) : State
        data class Failed(val why: String) : State
    }
    private val _state = kotlinx.coroutines.flow.MutableStateFlow<State>(State.Idle)
    val state: kotlinx.coroutines.flow.StateFlow<State> = _state
    private val scope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + Dispatchers.Main)
    private var job: kotlinx.coroutines.Job? = null
    /** Is Triage on screen? MainActivity keeps this (an installer can't open over another app). */
    @Volatile var foreground = false

    val busy get() = _state.value is State.Downloading || _state.value is State.Checking

    fun start(ctx: Context, url: String) {
        if (busy) return
        val app = ctx.applicationContext
        // already downloaded and checked: straight to the installer, no second download
        (_state.value as? State.Ready)?.let { if (it.apk.exists()) { offer(app); return } }
        _state.value = State.Downloading(null)
        job = scope.launch {
            try {
                val f = UpdateInstaller.download(app, url) { v -> _state.value = State.Downloading(v) }
                _state.value = State.Checking
                withContext(Dispatchers.IO) { UpdateInstaller.check(app, f) }
                _state.value = State.Ready(f)
                offer(app)
            } catch (e: UpdateInstaller.Failed) {
                _state.value = State.Failed(e.message ?: "Couldn't update")
            } catch (e: kotlinx.coroutines.CancellationException) {
                _state.value = State.Idle; throw e
            } catch (e: Exception) {
                _state.value = State.Failed("The download stopped (${e.message ?: "no connection"}). Tap Update to try again.")
            }
        }
    }

    /** Open the installer when Triage is on screen (MainActivity calls this again when you come back). */
    fun offer(ctx: Context) {
        val r = _state.value as? State.Ready ?: return
        if (!foreground) return
        runCatching { UpdateInstaller.install(ctx, r.apk) }
    }
}
