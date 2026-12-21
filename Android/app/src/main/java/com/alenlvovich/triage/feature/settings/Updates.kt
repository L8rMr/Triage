package com.alenlvovich.triage.feature.settings

import com.alenlvovich.triage.BuildConfig
import com.alenlvovich.triage.core.models.WireJson
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.time.Instant
import java.util.concurrent.TimeUnit

/**
 * For the sideloaded APK only (BuildConfig.UPDATE_CHECK; a Play build leaves updates to Play): reads the
 * GitHub release this build's branch publishes to (BuildConfig.UPDATE_TAG: "android-beta" from integrate/all,
 * "android-latest" from main; both release-signed with the same key), and says whether it's newer than this build. Never
 * installs anything: "Update" opens the APK's download in the browser and Android's installer takes it from there.
 */
object Updates {
    const val BETA = "android-beta"
    const val STABLE = "android-latest"

    /** Which release this copy follows: Settings › Updates › "Get beta builds", else the channel it was built for. */
    fun channel(): String = when (com.alenlvovich.triage.core.Core.prefs.string("update.channel")) {
        BETA -> BETA
        STABLE -> STABLE
        else -> BuildConfig.UPDATE_TAG
    }
    fun setBeta(on: Boolean) = com.alenlvovich.triage.core.Core.prefs.put("update.channel", if (on) BETA else STABLE)

    val RELEASE get() = "https://api.github.com/repos/L8rMr/triage/releases/tags/${channel()}"
    val PAGE get() = "https://github.com/L8rMr/triage/releases/tag/${channel()}"

    data class Latest(
        /** The CI run that built it (this build's versionCode is its own run's number). */
        val code: Int?,
        val sha: String?,
        /** "2026-12-06T18:04:11Z" */
        val published: String?,
        val apk: String?,
    )

    /** The release JSON from GitHub's API; null when it isn't one. */
    fun parse(json: String): Latest? {
        val o = runCatching { WireJson.parseToJsonElement(json) as? JsonObject }.getOrNull() ?: return null
        fun s(k: String) = (o[k] as? JsonPrimitive)?.takeIf { it.isString }?.content
        if (s("tag_name") == null) return null
        val body = s("body") ?: ""
        val code = Regex("""versionCode\D{0,3}(\d+)""").find(body)?.groupValues?.get(1)?.toIntOrNull()
        val sha = s("target_commitish")?.takeIf { Regex("^[0-9a-f]{7,40}$").matches(it) }
            ?: Regex("""Built from ([0-9a-f]{7,40})""").find(body)?.groupValues?.get(1)
        val apk = (o["assets"] as? JsonArray)?.mapNotNull { it as? JsonObject }
            ?.firstOrNull { (it["name"] as? JsonPrimitive)?.content?.endsWith(".apk") == true }
            ?.let { (it["browser_download_url"] as? JsonPrimitive)?.content }
        return Latest(code, sha, s("published_at") ?: s("created_at"), apk)
    }

    /** This build's commit, from the versionName CI stamps ("1.4 · abc1234"); null for a local build. */
    fun shaOf(versionName: String): String? =
        versionName.substringAfter("· ", "").trim().takeIf { Regex("^[0-9a-f]{7,40}$").matches(it) }

    /**
     * Newer than this build? By versionCode when the release notes say it ("versionCode 123", which CI writes). Older
     * notes said only "Built from <sha>": then it's newer when it's a different commit published after this build was made.
     */
    fun isNewer(l: Latest, myCode: Int, mySha: String?, builtAt: Long): Boolean {
        l.code?.let { return it > myCode }
        val sha = l.sha ?: return false
        if (mySha != null && (sha.startsWith(mySha) || mySha.startsWith(sha))) return false
        val at = l.published?.let { runCatching { Instant.parse(it).epochSecond }.getOrNull() } ?: return false
        return at > builtAt
    }

    private val http by lazy { OkHttpClient.Builder().callTimeout(15, TimeUnit.SECONDS).build() }

    /** Ask GitHub. Throws with a sentence to show when it can't. */
    suspend fun fetch(): Latest = withContext(Dispatchers.IO) {
        val req = Request.Builder().url(RELEASE).header("Accept", "application/vnd.github+json").header("User-Agent", "Triage-Android").build()
        http.newCall(req).execute().use { r ->
            if (r.code == 404) throw IllegalStateException(if (channel() == BETA) "No beta build has been published yet" else "No release build has been published yet")
            // GitHub allows 60 checks an hour per network without an account: say so instead of a bare code
            if (r.code == 403 || r.code == 429) throw IllegalStateException("GitHub is limiting checks from this network for a bit. Try again in an hour.")
            if (!r.isSuccessful) throw IllegalStateException("GitHub answered ${r.code}. Try again later.")
            parse(r.body?.string() ?: "") ?: throw IllegalStateException("GitHub sent something this phone can't read")
        }
    }
}
