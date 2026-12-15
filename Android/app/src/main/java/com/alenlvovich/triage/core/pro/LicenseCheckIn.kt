package com.alenlvovich.triage.core.pro

import com.alenlvovich.triage.core.store.Prefs
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.TimeUnit

/**
 * Tells triage.fyi a key is in use, so the tracker can show which keys were redeemed, and so a key that leaked can be
 * revoked. Sends a SHA-256 of the key (never the key), a random id made for this install, "android", and the app
 * version: nothing else. When a key is entered, then about once a day. Offline: nothing changes, it tries again later.
 * Phones never count toward a key's 3 computers.
 */
class LicenseCheckIn(private val prefs: Prefs, private val url: String = "https://triage.fyi/api/license/seen") {
    companion object {
        /** SHA-256 of the key, trimmed and upper-cased, as lowercase hex: the same everywhere, tracker included. */
        fun hash(key: String): String =
            MessageDigest.getInstance("SHA-256").digest(key.trim().uppercase().toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
    }

    private val http by lazy { OkHttpClient.Builder().callTimeout(15, TimeUnit.SECONDS).build() }

    /** A random id for this install, made once. Not tied to the phone, the person, or the key. */
    val installId: String
        get() = prefs.string("install.id")?.takeIf { it.length >= 8 } ?: UUID.randomUUID().toString().replace("-", "").also { prefs.put("install.id", it) }

    /** The server said this key is revoked (kept with its hash, so another key clears it). */
    fun revoked(key: String?): Boolean = key != null && prefs.string("license.revoked") == hash(key)

    fun reset() { prefs.put("license.checkedIn", null) }

    /** Blocking: call off the main thread. force right after a key is entered. True when the server answered. */
    fun run(key: String?, version: String, force: Boolean = false): Boolean {
        if (key.isNullOrBlank()) return false
        val last = prefs.double("license.checkedIn") ?: 0.0
        if (!force && System.currentTimeMillis() / 1000.0 - last < 20 * 3600) return false
        val body = buildJsonObject { put("k", hash(key)); put("i", installId); put("p", "android"); put("v", version) }.toString()
        return runCatching {
            http.newCall(Request.Builder().url(url).post(body.toRequestBody("application/json".toMediaType())).build()).execute().use { r ->
                if (!r.isSuccessful) return@use false
                val o = Json.parseToJsonElement(r.body?.string() ?: return@use false).jsonObject
                if (o["ok"]?.jsonPrimitive?.booleanOrNull != true) return@use false
                apply(key, o["revoked"]?.jsonPrimitive?.booleanOrNull == true, o["computers"]?.jsonPrimitive?.intOrNull ?: 0)
                true
            }
        }.getOrDefault(false)
    }

    fun apply(key: String, revoked: Boolean, computers: Int) {
        prefs.put("license.revoked", if (revoked) hash(key) else null)
        prefs.put("license.computers", computers.toString())
        prefs.put("license.checkedIn", (System.currentTimeMillis() / 1000.0).toString())
    }
}
