package com.alenlvovich.triage.core.pro

import org.bouncycastle.crypto.params.Ed25519PublicKeyParameters
import org.bouncycastle.crypto.signers.Ed25519Signer
import java.time.LocalDate
import java.util.Base64

// Triage Pro license keys: the same 80 bytes the Worker (Tools/license) mints and the Mac (License.swift) and PC
// (License.cs) check, offline, against the public key below. Nothing ever asks a server whether a key is good.
//
//   payload (16 bytes): v1 | plan | computers | people | issued (2) | updates-until (2) | id (8)
//   Beta keys (plan 6) are version 2, and their updates-until is the day the beta ends. A plan byte we don't know,
//   or a plan in the wrong version, is no key at all.
//   then Ed25519(payload), 64 bytes; written in base32 (A–Z, 2–7) in groups of 8 after "TRIAGE-".

data class LicenseInfo(
    val plan: String,               // pro, family, appstore, test (a sandbox key), lifetime (Founder's), beta
    val computers: Int,
    val people: Int,
    val issued: LocalDate,
    /** null for Founder's Lifetime: updates forever. */
    val updatesUntil: LocalDate?,
    val id: String,                 // 8 bytes of a hash of the buyer's email, hex
    val founder: Int? = null,
) {
    val lifetime get() = plan == "lifetime"
    /** Pro or Family with updates-until "never": a gift key from Triage, outside the 1,000 founder numbers. */
    val gift get() = !lifetime && !expires && updatesUntil == null
    /** A free beta-tester key: Pro until the beta ends (updatesUntil), whatever the build, then free. */
    val beta get() = plan == "beta"
    /** Keys that stop on a date rather than covering builds up to one: beta keys and sandbox test keys. */
    val expires get() = beta || plan == "test"
    val planName get() = (if (plan == "family") "Triage Family" else if (lifetime) "Founder's Lifetime · updates forever" else if (beta) "Triage Beta" else "Full version") + if (gift) " · updates forever" else ""

    companion object {
        /** After a beta: the thank-you (and the 40% off Founder's Lifetime) shown once a beta key runs out. */
        const val BETA_ENDED_TITLE = "Beta ended — thanks!"
        const val BETA_ENDED_LINE = "Your beta key ran out, so Triage is on the free plan now. Thank you for testing. Keep the full version for \$5 once: every update, forever."
        const val BETA_OFFER_URL = "https://triage.fyi/beta/thanks/"
    }
    val seats get() = if (plan == "family") "$people people, up to $computers computers, every phone"
        else "You, on up to $computers computers (any mix of Mac and PC), plus all your phones"
}

object LicenseKey {
    const val PUBLIC_KEY = "jdz3zwb+GNU3/QZyyLTmIVxKplgqu/tNq+F7UjQXWD8=" // LICENSE_PUBLIC_KEY (Tools/license/keygen.mjs --write)
    private const val ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
    private val EPOCH: LocalDate = LocalDate.of(2024, 1, 1)
    private val PLANS = mapOf(1 to "pro", 2 to "family", 3 to "appstore", 4 to "test", 5 to "lifetime", 6 to "beta")

    /** Forgiving: any case, spaces or dashes, with or without "TRIAGE-", and 0/1/8 typed for O/I/B. */
    fun decode(text: String, publicKey: String = PUBLIC_KEY): LicenseInfo? {
        var s = text.uppercase().filter { it in 'A'..'Z' || it in '0'..'9' }
            .map { when (it) { '0' -> 'O'; '1' -> 'I'; '8' -> 'B'; else -> it } }.joinToString("")
        if (s.length == 134 && s.startsWith("TRIAGE")) s = s.drop(6)
        if (s.length != 128) return null
        val b = unbase32(s) ?: return null
        if (b.size != 80) return null
        val plan = PLANS[b[1].toInt() and 0xFF] ?: return null
        if (b[0].toInt() != (if (plan == "beta") 2 else 1)) return null
        val ok = runCatching {
            val v = Ed25519Signer()
            v.init(false, Ed25519PublicKeyParameters(Base64.getDecoder().decode(publicKey), 0))
            v.update(b, 0, 16)
            v.verifySignature(b.copyOfRange(16, 80))
        }.getOrDefault(false)
        if (!ok) return null
        fun u(i: Int) = b[i].toInt() and 0xFF
        fun day(i: Int) = EPOCH.plusDays(((u(i) shl 8) or u(i + 1)).toLong())
        val life = plan == "lifetime"
        return LicenseInfo(
            plan = plan, computers = u(2), people = u(3), issued = day(4),
            updatesUntil = if (life || (plan != "beta" && plan != "test" && ((u(6) shl 8) or u(7)) == 0xFFFF)) null else day(6),   // a gift key's "never" counts as forever too
            id = b.copyOfRange(8, 16).joinToString("") { "%02x".format(it.toInt() and 0xFF) },
            founder = if (life) (u(14) shl 8) or u(15) else null,
        )
    }

    private fun unbase32(s: String): ByteArray? {
        val out = ArrayList<Byte>(80)
        var bits = 0; var value = 0
        for (c in s) {
            val i = ALPHABET.indexOf(c)
            if (i < 0) return null
            value = ((value shl 5) or i) and 0xFFFF; bits += 5
            if (bits >= 8) { out += ((value shr (bits - 8)) and 0xFF).toByte(); bits -= 8 }
        }
        return out.toByteArray()
    }

    /**
     * Does this key unlock a build made on [build]? Twelve months of updates: keys cover builds made before their
     * updates-until date. Test keys (sandbox purchases) and beta keys only until their date, whatever the build. Lifetime: always.
     */
    fun covers(i: LicenseInfo, build: LocalDate, now: LocalDate): Boolean {
        val until = i.updatesUntil ?: return true
        return if (i.expires) !now.isAfter(until.plusDays(1)) else !build.isAfter(until.plusDays(1))
    }

    /** Activation links: https://triage.fyi/activate#TRIAGE-… and triage://license?key=TRIAGE-… */
    fun fromLink(uri: String): String? {
        val u = runCatching { java.net.URI(uri) }.getOrNull() ?: return null
        val raw = when {
            u.scheme == "triage" && u.host == "license" ->
                u.rawQuery?.split('&')?.firstOrNull { it.startsWith("key=") }?.removePrefix("key=")
            (u.scheme == "https" || u.scheme == "http") && u.path?.trimEnd('/') == "/activate" ->
                u.rawFragment ?: u.rawQuery?.split('&')?.firstOrNull { it.startsWith("key=") }?.removePrefix("key=")
            else -> null
        } ?: return null
        return java.net.URLDecoder.decode(raw.replace("+", "%2B"), "UTF-8").takeIf { it.isNotBlank() }
    }
}
