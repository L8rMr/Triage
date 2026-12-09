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
    private val frameAad = "triage-frame-v1".toByteArray()

    sealed interface Taken { data class Added(val pc: String) : Taken; data class Replaced(val pc: String) : Taken; data class OtherHelper(val pc: String) : Taken; data object NotACode : Taken }
    private fun account(pc: String) = "prompt:$pc"
    private val rng = SecureRandom()

    fun has(pc: String) = Core.secrets.get(account(pc)) != null

    /**
     * A scanned code. A code from a different helper for the same PC (a fake setup screen, or Triage reinstalled)
     * never silently replaces the key: it needs [force]. Stored as key id (8) · key (32) · helper id.
     */
    fun take(code: String, pc: String, force: Boolean = false): Taken {
        if (!code.startsWith("triage://pair-prompt")) return Taken.NotACode
        val q = runCatching { URI(code).rawQuery }.getOrNull() ?: return Taken.NotACode
        val m = q.split("&").mapNotNull { p -> p.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to URLDecoder.decode(it[1], "UTF-8") } }.toMap()
        val hid = m["hid"] ?: return Taken.NotACode
        val kid = m["kid"]?.let(::bytes)?.takeIf { it.size == 8 } ?: return Taken.NotACode
        val k = m["k"]?.let(::bytes)?.takeIf { it.size == 32 } ?: return Taken.NotACode
        val old = Core.secrets.get(account(pc))
        // a key from another helper (or an older one without a helper id) is never swapped silently
        if (old != null && (old.size <= 40 || String(old.copyOfRange(40, old.size)) != hid) && !force) return Taken.OtherHelper(pc)
        Core.secrets.set(account(pc), kid + k + hid.toByteArray())
        return if (old == null) Taken.Added(pc) else Taken.Replaced(pc)
    }

    private var lastFrameAt = 0L

    /** A picture of the prompt sealed by the PC's helper: the "F" frame inside, if it's genuine and fresh. */
    @Synchronized fun open(frame: String, pc: String): Pair<Long, ByteArray>? {
        val stored = Core.secrets.get(account(pc))?.takeIf { it.size >= 40 } ?: return null
        val blob = runCatching { Base64.getDecoder().decode(frame) }.getOrNull() ?: return null
        if (blob.size <= 36 || !blob.copyOfRange(0, 8).contentEquals(stored.copyOfRange(0, 8))) return null
        val plain = runCatching {
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, SecretKeySpec(stored.copyOfRange(8, 40), "AES"), GCMParameterSpec(128, blob, 8, 12))
            c.updateAAD(frameAad)
            c.doFinal(blob, 20, blob.size - 20)
        }.getOrNull() ?: return null
        if (plain.size <= 13) return null
        var at = 0L
        for (i in 0 until 8) at = (at shl 8) or (plain[i].toLong() and 0xFF)
        val now = System.currentTimeMillis()
        if (kotlin.math.abs(now - at) >= 3_000 || at <= lastFrameAt) return null   // old or out of order: not shown
        lastFrameAt = at
        return at to plain.copyOfRange(8, plain.size)
    }

    fun forget(pc: String) = Core.secrets.delete(account(pc))

    private val lastSent = HashMap<String, Long>()

    /**
     * The events, sealed for the PC's helper: base64 of key id (8) · nonce (12) · ciphertext · tag (16). Each batch
     * names the one before it (the helper ignores clicks after a gap until the next check-in, an empty batch) and the
     * prompt picture on screen when it was made. Padded so its size doesn't give away what was typed.
     */
    @Synchronized fun seal(events: List<JsonObject>, pc: String, seen: Long = 0): String? {
        val stored = Core.secrets.get(account(pc))?.takeIf { it.size >= 40 } ?: return null
        val kid = stored.copyOfRange(0, 8); val k = stored.copyOfRange(8, 40)
        val ctr = nextCounter()
        val json = buildJsonObject {
            put("c", ctr); put("p", lastSent[pc] ?: -1); put("t", System.currentTimeMillis() / 1000); put("f", seen)
            put("ev", JsonArray(events))
        }.toString()
        val pad = (256 - json.length % 256) % 256
        val body = (json.dropLast(1) + " ".repeat(pad) + "}").toByteArray()
        lastSent[pc] = ctr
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
