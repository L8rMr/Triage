package com.alenlvovich.triage.core.relay

import com.alenlvovich.triage.core.crypto.Bytes
import com.alenlvovich.triage.core.crypto.Handshake
import com.alenlvovich.triage.core.crypto.LinkCrypto
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.store.Prefs
import com.alenlvovich.triage.core.store.Secrets
import kotlinx.coroutines.delay
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.net.URI
import java.util.Base64
import java.util.concurrent.TimeUnit

// MARK: - The relay: what the iPhone gets from iCloud, for a phone without it
//
// Triage's own Worker (Tools/license/worker/src/relay.js) is a blind mailbox and push sender. Every pairing has one
// mailbox, named and keyed from the pairing secret only this phone and that computer hold:
//   auth = HKDF(secret, "triage-relay-auth-v1")   signs requests (HMAC-SHA256); the Worker files it once
//   id   = hex(SHA-256(auth))[0..32]              the mailbox name
//   key  = HKDF(secret, "triage-relay-key-v1")    ChaChaPoly for every envelope, bound to its kind ("alert", "card"…)
// The Worker and Google see ids, push tokens and ciphertext, nothing else: the same promise iCloud's private
// database makes the iPhone, without an Apple (or any) account.

/** One pairing's relay keys. */
class RelayKeys(secret: ByteArray) {
    val auth: ByteArray = LinkCrypto.hkdf(secret, ByteArray(0), "triage-relay-auth-v1")
    val id: String = Bytes.hex(LinkCrypto.sha256(auth).copyOfRange(0, 16))
    val key: ByteArray = LinkCrypto.hkdf(secret, ByteArray(0), "triage-relay-key-v1")

    fun seal(kind: String, plain: ByteArray, nonce: ByteArray? = null): String {
        val box = if (nonce != null) LinkCrypto.seal(key, plain, nonce, aad(kind)) else LinkCrypto.seal(key, plain, aad = aad(kind))
        return Base64.getEncoder().encodeToString(box)
    }

    fun open(kind: String, env: String): ByteArray? =
        runCatching { Base64.getDecoder().decode(env) }.getOrNull()?.let { LinkCrypto.open(key, it, aad(kind)) }

    fun openJson(kind: String, env: String): JsonObject? =
        open(kind, env)?.let { runCatching { WireJson.parseToJsonElement(it.toString(Charsets.UTF_8)) as? JsonObject }.getOrNull() }

    /** x-triage-sig: HMAC(auth, "METHOD\nPATH\nTIME\nhex(SHA-256(body))"). */
    fun sign(method: String, path: String, time: Long, body: String): String =
        Bytes.hex(LinkCrypto.hmac(auth, Bytes.utf8("$method\n$path\n$time\n" + Bytes.hex(LinkCrypto.sha256(Bytes.utf8(body))))))

    companion object {
        fun aad(kind: String) = Bytes.utf8("triage-relay-v1:$kind")
    }
}

/**
 * "Pair from anywhere": the computer shows a code (and QR) while Reach from anywhere is on. The code is 80 random bits
 * written as 16 letters; its holder reads the computer's sealed card from the relay and pairs over the internet, with
 * the code standing in for the 6-digit one (the proof is bound to both ends' keys, like the QR's token).
 */
object Invite {
    private const val ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

    /** The 10-byte token from a typed code or a scanned `triage://invite?c=…` QR; null when it isn't one. */
    fun parse(text: String): ByteArray? {
        val t = text.trim()
        val raw = if (t.startsWith("triage://invite")) {
            runCatching { URI(t).rawQuery }.getOrNull()?.split('&')?.firstOrNull { it.startsWith("c=") }?.drop(2) ?: return null
        } else t
        val c = raw.uppercase().filter { it.isLetterOrDigit() }.map { when (it) { '0' -> 'O'; '1' -> 'I'; '8' -> 'B'; else -> it } }.joinToString("")
        if (c.length != 16 || c.any { it !in ALPHABET }) return null
        var bits = 0L; var n = 0
        val out = java.io.ByteArrayOutputStream()
        for (ch in c) {
            bits = (bits shl 5) or ALPHABET.indexOf(ch).toLong(); n += 5
            if (n >= 8) { out.write(((bits shr (n - 8)) and 0xFF).toInt()); n -= 8 }
        }
        return out.toByteArray().takeIf { it.size == 10 }
    }

    fun format(token: ByteArray): String {
        val sb = StringBuilder()
        var bits = 0; var n = 0
        for (b in token) {
            bits = (bits shl 8) or (b.toInt() and 0xFF); n += 8
            while (n >= 5) { sb.append(ALPHABET[(bits shr (n - 5)) and 31]); n -= 5 }
        }
        return sb.chunked(4).joinToString("-")
    }

    /** The QR asks for the computer by id too, so a code for another computer says so. */
    fun macID(text: String): String? = if (text.trim().startsWith("triage://invite"))
        runCatching { URI(text.trim()).rawQuery }.getOrNull()?.split('&')?.firstOrNull { it.startsWith("m=") }?.drop(2) else null

    fun id(token: ByteArray) = Bytes.hex(LinkCrypto.hkdf(token, ByteArray(0), "triage-invite-id-v1", 16))
    fun key(token: ByteArray) = LinkCrypto.hkdf(token, ByteArray(0), "triage-invite-key-v1")
    fun proof(h: Handshake, token: ByteArray) = LinkCrypto.hmac(token, h.transcript("pairinvite"))
    fun secret(h: Handshake, token: ByteArray) = LinkCrypto.hkdf(h.shared, token, "triage-pair-v1")

    fun openCard(token: ByteArray, env: String): JsonObject? = runCatching {
        val plain = LinkCrypto.open(key(token), Base64.getDecoder().decode(env), RelayKeys.aad("invite")) ?: return null
        WireJson.parseToJsonElement(plain.toString(Charsets.UTF_8)) as? JsonObject
    }.getOrNull()
}

/** The Worker's HTTP side. Blocking: call from Dispatchers.IO. */
class RelayClient(private val base: String, client: OkHttpClient? = null) {
    private val http = client ?: OkHttpClient.Builder().connectTimeout(5, TimeUnit.SECONDS).readTimeout(8, TimeUnit.SECONDS).build()
    private val basePath = runCatching { URI(base).path.trimEnd('/') }.getOrDefault("/api/relay")
    private val jsonType = "application/json".toMediaType()

    private fun send(method: String, sub: String, body: String?, keys: RelayKeys?): Pair<Int, JsonObject?> {
        val b = Request.Builder().url(base.trimEnd('/') + sub)
        val payload = body ?: ""
        if (keys != null) {
            val t = System.currentTimeMillis() / 1000
            b.header("x-triage-relay", keys.id).header("x-triage-time", t.toString()).header("x-triage-sig", keys.sign(method, basePath + sub, t, payload))
        }
        b.method(method, if (method == "GET" || method == "DELETE") null else payload.toRequestBody(jsonType))
        return http.newCall(b.build()).execute().use { r ->
            r.code to runCatching { WireJson.parseToJsonElement(r.body?.string() ?: "") as? JsonObject }.getOrNull()
        }
    }

    fun register(k: RelayKeys): Boolean = runCatching {
        send("POST", "/register", buildJsonObject { put("id", k.id); put("auth", Base64.getEncoder().encodeToString(k.auth)) }.toString(), null).first == 200
    }.getOrDefault(false)

    fun put(k: RelayKeys, slot: String, env: String): Boolean = runCatching {
        send("PUT", "/box/$slot", buildJsonObject { put("env", env) }.toString(), k).first == 200
    }.getOrDefault(false)

    fun get(k: RelayKeys, slot: String): String? = runCatching {
        val (code, o) = send("GET", "/box/$slot", null, k)
        if (code == 200) (o?.get("env") as? JsonPrimitive)?.content else null
    }.getOrNull()

    fun delete(k: RelayKeys, slot: String) { runCatching { send("DELETE", "/box/$slot", null, k) } }

    fun invite(id: String): String? = runCatching {
        val (code, o) = send("GET", "/invite/$id", null, null)
        if (code == 200) (o?.get("env") as? JsonPrimitive)?.content else null
    }.getOrNull()
}

/** The computer opened its router toward this phone: QUIC to here, leaving from [localPort]. */
data class KnockAnswer(val host: String, val port: Int, val localPort: Int)

/**
 * This phone's relay mailboxes, one per paired computer (by macID), and what the app does with them: fresh route cards,
 * the knock, invites, and opening pushed alerts. Pairing secrets stay in [Secrets]; only the mailbox ids sit in prefs.
 */
class Relay(private val prefs: Prefs, private val secrets: Secrets, private val client: RelayClient?) {
    private val key = "relay.pairings"
    val enabled get() = client != null

    private fun all(): Map<String, String> = prefs.string(key)?.let { s ->
        runCatching { WireJson.parseToJsonElement(s).jsonObject.mapValues { (it.value as JsonPrimitive).content } }.getOrNull()
    } ?: emptyMap()

    private fun save(m: Map<String, String>) = prefs.put(key, JsonObject(m.mapValues { JsonPrimitive(it.value) }).toString())

    fun keys(macID: String): RelayKeys? = secrets.get("pair.$macID")?.let { RelayKeys(it) }

    /** The computer a pushed envelope came from: (macID, keys). */
    fun byID(rid: String): Pair<String, RelayKeys>? {
        for ((mac, id) in all()) if (id == rid) keys(mac)?.let { return mac to it }
        return null
    }

    fun knows(macID: String) = enabled && macID in all() && secrets.get("pair.$macID") != null

    /** A link is up with a paired computer: note its mailbox and file the auth key with the Worker (once). Blocking. */
    fun paired(macID: String, secret: ByteArray) {
        val k = RelayKeys(secret)
        val m = all()
        if (m[macID] != k.id) save(m + (macID to k.id))
        if (client == null || prefs.string("relay.reg.${k.id}") == "1") return
        if (client.register(k)) prefs.put("relay.reg.${k.id}", "1")
    }

    fun forget(macID: String) { val m = all(); m[macID]?.let { prefs.put("relay.reg.$it", null) }; save(m - macID) }

    /** The computer's newest route card from its mailbox (what iCloud's record gives the iPhone). Blocking. */
    fun freshCard(macID: String): JsonObject? {
        val k = keys(macID) ?: return null
        val env = client?.get(k, "card") ?: return null
        return k.openJson("card", env)?.takeIf { (it["id"] as? JsonPrimitive)?.content == macID }
    }

    /**
     * Ask the computer, through its mailbox, to open its router toward [me] (this phone's STUN-seen address), and wait
     * for its fresh address. The computer checks every few seconds while a phone has been around lately.
     */
    suspend fun knock(macID: String, me: Pair<String, Int>, localPort: Int): KnockAnswer? {
        val c = client ?: return null
        val k = keys(macID) ?: return null
        val at = System.currentTimeMillis() / 1000.0
        val ask = buildJsonObject { put("phoneHost", me.first); put("phonePort", me.second); put("at", at) }.toString()
        c.delete(k, "door")
        if (!c.put(k, "knock", k.seal("knock", Bytes.utf8(ask)))) return null
        repeat(24) {
            delay(500)
            val o = c.get(k, "door")?.let { k.openJson("door", it) } ?: return@repeat
            val t = (o["at"] as? JsonPrimitive)?.doubleOrNull ?: 0.0
            val h = (o["macHost"] as? JsonPrimitive)?.content
            val p = (o["macPort"] as? JsonPrimitive)?.intOrNull
            if (t >= at - 5 && h != null && p != null) return KnockAnswer(h, p, localPort)
        }
        return null
    }

    /** A computer's invite: its sealed card, or null (wrong code, or more than 10 minutes old). Blocking. */
    fun openInvite(token: ByteArray): JsonObject? = client?.invite(Invite.id(token))?.let { Invite.openCard(token, it) }
}
