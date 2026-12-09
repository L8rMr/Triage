package com.alenlvovich.triage.feature.remote

import com.alenlvovich.triage.core.Core
import java.net.URI
import java.net.URLDecoder
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * Keys for answering a Windows PC's approval and sign-in prompts from this phone (PromptKeys.swift on the iPhone).
 * The PC's prompt helper runs as the system and trusts nothing else on the PC, so every click and key meant for a
 * prompt is sealed with a key only this phone and the helper know. The helper shows it once as a QR code on a screen
 * of its own; this phone scans it. The Triage app on the PC only passes the sealed batches along.
 */
object PromptKeys {
    private val aad = "triage-prompt-v1".toByteArray()
    private fun account(pc: String) = "prompt:$pc"
    private val rng = SecureRandom()

    fun has(pc: String) = Core.secrets.get(account(pc)) != null

    /** A scanned code: keeps the key and returns the PC's id, or null when it isn't one of these. */
    fun take(code: String): String? {
        if (!code.startsWith("triage://pair-prompt")) return null
        val q = runCatching { URI(code).rawQuery }.getOrNull() ?: return null
        val m = q.split("&").mapNotNull { p -> p.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to URLDecoder.decode(it[1], "UTF-8") } }.toMap()
        val pc = m["pc"] ?: return null
        val kid = m["kid"]?.let(::bytes)?.takeIf { it.size == 8 } ?: return null
        val k = m["k"]?.let(::bytes)?.takeIf { it.size == 32 } ?: return null
        Core.secrets.set(account(pc), kid + k)
        return pc
    }

    fun forget(pc: String) = Core.secrets.delete(account(pc))

    /** The events, sealed for the PC's helper: base64 of key id (8) · nonce (12) · ciphertext · tag (16). */
    fun seal(events: List<JsonObject>, pc: String): String? {
        val stored = Core.secrets.get(account(pc))?.takeIf { it.size == 40 } ?: return null
        val kid = stored.copyOfRange(0, 8); val k = stored.copyOfRange(8, 40)
        val body = buildJsonObject {
            put("c", nextCounter()); put("t", System.currentTimeMillis() / 1000)
            put("ev", JsonArray(events))
        }.toString().toByteArray()
        val nonce = ByteArray(12).also(rng::nextBytes)
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, SecretKeySpec(k, "AES"), GCMParameterSpec(128, nonce))
        c.updateAAD(aad)
        return Base64.getEncoder().encodeToString(kid + nonce + c.doFinal(body))
    }

    /** Always rising, even across restarts: the helper turns away anything it has seen before. */
    @Synchronized private fun nextCounter(): Long {
        val last = Core.prefs.string("prompt.counter")?.toLongOrNull() ?: 0
        val next = maxOf(last + 1, System.currentTimeMillis())
        Core.prefs.put("prompt.counter", next.toString())
        return next
    }

    private fun bytes(b64url: String) = runCatching { Base64.getUrlDecoder().decode(b64url) }.getOrNull()
}
