package com.alenlvovich.triage.core.crash

import com.alenlvovich.triage.core.store.Prefs
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.io.IOException
import java.net.URI
import java.util.UUID
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * Opt-in crash reports. Nothing is sent unless the person says yes: after a crash the next launch asks once, and
 * Settings › Crash reports has Ask me / Always / Never.
 *
 * The report is built here from a short list of fields: the kind of error, where in the code it happened, and the Triage
 * and Android versions. Error messages are left out because they can hold file names. It goes straight to Sentry's
 * intake with no Sentry library in the app.
 *
 * Off entirely in builds made without TRIAGE_CRASH_DSN. See Tools/CRASH_REPORTS.md.
 */
class CrashReports(private val prefs: Prefs, private val dir: File, dsn: String, private val release: String, private val android: String) {
    /** Where reports go, from a Sentry DSN (https://key@host/project). */
    data class Address(val url: String, val key: String) {
        companion object {
            fun from(dsn: String): Address? = runCatching {
                val u = URI(dsn.trim())
                val project = u.path.trim('/')
                require(u.scheme == "https" && !u.userInfo.isNullOrEmpty() && !u.host.isNullOrEmpty())
                require(project.isNotEmpty() && project.all { it in '0'..'9' })
                Address("https://${u.host}/api/$project/envelope/", u.userInfo.substringBefore(':'))
            }.getOrNull()
        }
    }

    private val to = Address.from(dsn)
    val available get() = to != null
    private val file get() = File(dir, "crash-pending.json")
    private val http by lazy { OkHttpClient.Builder().callTimeout(20, TimeUnit.SECONDS).build() }

    /** A crash is waiting for an answer. */
    val asking = MutableStateFlow(false)

    /** "ask" (the default), "always" or "never" */
    var choice: String
        get() = prefs.string("crash.send")?.takeIf { it == "always" || it == "never" } ?: "ask"
        set(v) { prefs.put("crash.send", v); if (v == "never") answer(false) }

    /** First thing at launch: catch crashes from here on, and settle the one from last time. */
    fun start() {
        if (!available) return
        val before = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            record(e)
            before?.uncaughtException(t, e)
        }
        if (!file.exists()) return
        when (choice) { "always" -> answer(true); "never" -> answer(false); else -> asking.value = true }
    }

    fun record(e: Throwable) {
        if (!available || choice == "never") return
        runCatching { file.writeText(event(e).toString()) }
    }

    /** The person's answer (or their standing choice). The report is deleted either way, unless the phone is offline. */
    fun answer(send: Boolean) {
        asking.value = false
        if (!send) { file.delete(); return }
        thread(name = "crash-report") { runCatching { deliver() } }
    }

    private fun deliver() {
        val to = to ?: return
        if (!file.exists()) return
        val json = file.readText()
        file.delete()
        try { http.newCall(request(to, json) ?: return).execute().close() }
        catch (_: IOException) { if (!file.exists()) file.writeText(json) }
    }

    companion object {
        fun request(to: Address, json: String): Request? {
            val id = runCatching { Json.parseToJsonElement(json).jsonObject["event_id"]!!.jsonPrimitive.content }.getOrNull() ?: return null
            val body = "{\"event_id\":\"$id\"}\n{\"type\":\"event\",\"length\":${json.toByteArray().size}}\n$json\n"
            return Request.Builder().url(to.url)
                .header("X-Sentry-Auth", "Sentry sentry_version=7, sentry_client=triage/1, sentry_key=${to.key}")
                .post(body.toByteArray().toRequestBody("application/x-sentry-envelope".toMediaType())).build()
        }
    }

    /** The whole report. If it isn't written here, it isn't sent. */
    fun event(e: Throwable): JsonObject {
        // the cause first and the outermost last, frames oldest first: the order Sentry reads
        val chain = generateSequence(e) { it.cause }.take(5).toList().reversed()
        return buildJsonObject {
            put("event_id", UUID.randomUUID().toString().replace("-", ""))
            put("timestamp", System.currentTimeMillis() / 1000)
            put("platform", "java")
            put("level", "fatal")
            put("release", release)
            putJsonObject("sdk") { put("name", "triage"); put("version", "1"); putJsonObject("settings") { put("infer_ip", "never") } }
            putJsonObject("contexts") { putJsonObject("os") { put("name", "Android"); put("version", android) } }
            putJsonObject("exception") {
                putJsonArray("values") {
                    for (x in chain) addJsonObject {
                        put("type", x.javaClass.name)
                        putJsonObject("stacktrace") {
                            putJsonArray("frames") {
                                for (f in x.stackTrace.take(100).reversed()) addJsonObject {
                                    put("module", f.className)
                                    put("function", f.methodName)
                                    f.fileName?.let { put("filename", it) }
                                    if (f.lineNumber > 0) put("lineno", f.lineNumber)
                                    put("in_app", f.className.startsWith("com.alenlvovich.triage"))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
