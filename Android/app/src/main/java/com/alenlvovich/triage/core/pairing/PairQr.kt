package com.alenlvovich.triage.core.pairing

import java.net.URI
import java.net.URLDecoder
import java.util.Base64

/**
 * The QR on the computer's pairing HUD: triage://pair?m=<macID>&f=<key fingerprint>&t=<128-bit token, base64url>.
 * Same checks, same wording as submit(qr:) in Link.swift.
 */
object PairQr {
    sealed interface Result {
        data class Ok(val token: ByteArray) : Result
        data class Refused(val why: String) : Result
    }

    fun looksLikePairing(s: String) = s.startsWith("triage://pair") || s.startsWith("triage://invite")

    fun items(qr: String): Map<String, String> {
        val query = runCatching { URI(qr).rawQuery }.getOrNull() ?: qr.substringAfter('?', "")
        return query.split('&').filter { it.contains('=') }.associate {
            val (k, v) = it.split('=', limit = 2)
            URLDecoder.decode(k, "UTF-8") to URLDecoder.decode(v, "UTF-8")
        }
    }

    /** base64url without padding → bytes (null when it isn't base64). */
    fun token(t: String): ByteArray? {
        var s = t.replace('-', '+').replace('_', '/')
        while (s.length % 4 != 0) s += "="
        return runCatching { Base64.getDecoder().decode(s) }.getOrNull()
    }

    fun check(qr: String, macID: String, fingerprint: String): Result {
        val i = items(qr)
        val m = i["m"]
        if (m != null && m != macID) return Result.Refused("That code is for another computer.")
        if (i["f"] != fingerprint) return Result.Refused("That code is from an older or different connection. Scan the one showing now.")
        val tok = token(i["t"] ?: "")
        return if (tok != null && tok.size == 16) Result.Ok(tok) else Result.Refused("That isn't a Triage pairing code.")
    }
}
