package com.alenlvovich.triage.core.link

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit

/**
 * Triage's introducer (Cloudflare Worker, relay/ on the `relay` branch): the way in from anywhere when the computer's
 * router opens no door, with no iCloud and no port forwarding. The computer keeps a line open to the introducer under a
 * token it puts in its pairing card ("rv"). The phone posts its own STUN address to /knock/<token>; the computer opens
 * its router toward that address and answers with its own; then QUIC from the same local port goes straight through.
 * Same as IntroducerClient in the iPhone app. The introducer only passes two addresses along: it never sees the link.
 */
object Introducer {
    const val BASE = "https://triage-relay.alenlvovich.workers.dev"
    /** The computer's QUIC door (same on Mac and PC). */
    const val QUIC_PORT = 52385
    private val http by lazy { OkHttpClient.Builder().callTimeout(9, TimeUnit.SECONDS).build() }

    class Refused(why: String) : Exception(why)

    /** Blocking (call on IO). The computer's address to dial, or an error to show. */
    fun knock(token: String, me: Pair<String, Int>, fallbackPort: Int?, base: String = BASE): Pair<String, Int> {
        require(Regex("^[0-9a-f]{32}$").matches(token)) { "Not an introducer token" }
        val body = buildJsonObject { put("host", me.first); put("port", me.second) }.toString()
        http.newCall(Request.Builder().url("$base/knock/$token").post(body.toRequestBody("application/json".toMediaType())).build()).execute().use { r ->
            val o = runCatching { Json.parseToJsonElement(r.body?.string() ?: "{}").jsonObject }.getOrNull()
            if (!r.isSuccessful) throw Refused(o?.get("error")?.jsonPrimitive?.content ?: "The introducer couldn't reach the computer")
            // the computer's own STUN answer; failing that, the home address the introducer saw and the port it last had
            val host = o?.get("host")?.jsonPrimitive?.content ?: o?.get("home")?.jsonPrimitive?.content
                ?: throw Refused("The computer didn't say where to find it")
            val port = o?.get("port")?.jsonPrimitive?.intOrNull ?: fallbackPort ?: 52385
            return host to port
        }
    }
}
