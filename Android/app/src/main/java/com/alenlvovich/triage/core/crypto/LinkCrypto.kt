package com.alenlvovich.triage.core.crypto

import org.bouncycastle.crypto.agreement.ECDHBasicAgreement
import org.bouncycastle.crypto.digests.SHA256Digest
import org.bouncycastle.crypto.ec.CustomNamedCurves
import org.bouncycastle.crypto.generators.HKDFBytesGenerator
import org.bouncycastle.crypto.macs.HMac
import org.bouncycastle.crypto.modes.ChaCha20Poly1305
import org.bouncycastle.crypto.params.AEADParameters
import org.bouncycastle.crypto.params.ECDomainParameters
import org.bouncycastle.crypto.params.ECPrivateKeyParameters
import org.bouncycastle.crypto.params.ECPublicKeyParameters
import org.bouncycastle.crypto.params.HKDFParameters
import org.bouncycastle.crypto.params.KeyParameter
import org.bouncycastle.util.BigIntegers
import java.math.BigInteger
import java.security.MessageDigest
import java.security.SecureRandom

// The same primitives as CryptoKit on the iPhone (Link.swift) and BouncyCastle on the PC:
// P-256 ECDH (raw 64-byte X||Y public keys), HKDF-SHA256, HMAC-SHA256 and ChaChaPoly in its "combined" form
// (12-byte nonce || ciphertext || 16-byte tag). Pure JVM, so the unit tests check it against the vectors.

object Bytes {
    fun cat(vararg parts: ByteArray): ByteArray {
        val out = ByteArray(parts.sumOf { it.size })
        var i = 0
        for (p in parts) { p.copyInto(out, i); i += p.size }
        return out
    }
    fun hex(b: ByteArray): String = b.joinToString("") { "%02x".format(it.toInt() and 0xFF) }
    fun unhex(s: String): ByteArray = ByteArray(s.length / 2) { s.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
    fun utf8(s: String): ByteArray = s.toByteArray(Charsets.UTF_8)
}

/** One P-256 key pair, fresh for every connection attempt (CryptoKit's P256.KeyAgreement.PrivateKey). */
class P256Key private constructor(private val d: BigInteger) {
    private val pub = domain.g.multiply(d).normalize()

    /** CryptoKit's rawRepresentation: X || Y, 32 bytes each, no 0x04 prefix. */
    val publicRaw: ByteArray = Bytes.cat(
        BigIntegers.asUnsignedByteArray(32, pub.affineXCoord.toBigInteger()),
        BigIntegers.asUnsignedByteArray(32, pub.affineYCoord.toBigInteger()),
    )

    /** CryptoKit's sharedSecretFromKeyAgreement: the 32-byte X coordinate. Throws on a key that isn't on the curve. */
    fun shared(peerRaw: ByteArray): ByteArray {
        val agree = ECDHBasicAgreement()
        agree.init(ECPrivateKeyParameters(d, domain))
        val z = agree.calculateAgreement(ECPublicKeyParameters(decode(peerRaw), domain))
        return BigIntegers.asUnsignedByteArray(32, z)
    }

    companion object {
        private val curve = CustomNamedCurves.getByName("secp256r1")
        val domain = ECDomainParameters(curve.curve, curve.g, curve.n, curve.h)
        private val random = SecureRandom()

        fun generate(): P256Key {
            while (true) {
                val d = BigIntegers.createRandomBigInteger(256, random)
                if (d.signum() > 0 && d < domain.n) return P256Key(d)
            }
        }

        /** For tests: a fixed private scalar (hex). */
        fun fromPrivate(hex: String) = P256Key(BigInteger(hex, 16))

        fun decode(raw: ByteArray) = when (raw.size) {
            64 -> domain.curve.decodePoint(Bytes.cat(byteArrayOf(4), raw))
            65 -> domain.curve.decodePoint(raw)
            else -> throw IllegalArgumentException("Not a P-256 public key")
        }.also { require(it.isValid) { "Not a P-256 public key" } }

        fun isValid(raw: ByteArray) = runCatching { decode(raw) }.isSuccess
    }
}

object LinkCrypto {
    private val random = SecureRandom()

    fun sha256(d: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(d)

    fun hmac(key: ByteArray, data: ByteArray): ByteArray {
        val m = HMac(SHA256Digest())
        m.init(KeyParameter(key))
        m.update(data, 0, data.size)
        return ByteArray(32).also { m.doFinal(it, 0) }
    }

    fun hkdf(ikm: ByteArray, salt: ByteArray, info: String, length: Int = 32): ByteArray {
        val g = HKDFBytesGenerator(SHA256Digest())
        g.init(HKDFParameters(ikm, salt, Bytes.utf8(info)))
        return ByteArray(length).also { g.generateBytes(it, 0, length) }
    }

    /** ChaChaPoly.seal(…).combined: nonce || ciphertext || tag. [aad] is CryptoKit's `authenticating:`. */
    fun seal(key: ByteArray, plain: ByteArray, nonce: ByteArray = ByteArray(12).also { random.nextBytes(it) }, aad: ByteArray? = null): ByteArray {
        val c = ChaCha20Poly1305()
        c.init(true, AEADParameters(KeyParameter(key), 128, nonce, aad))
        val out = ByteArray(c.getOutputSize(plain.size))
        val n = c.processBytes(plain, 0, plain.size, out, 0)
        c.doFinal(out, n)
        return Bytes.cat(nonce, out)
    }

    /** Opens a combined box; null when it isn't one (wrong key, plain JSON, tampered). */
    fun open(key: ByteArray, combined: ByteArray, aad: ByteArray? = null): ByteArray? {
        if (combined.size < 12 + 16) return null
        return try {
            val c = ChaCha20Poly1305()
            c.init(false, AEADParameters(KeyParameter(key), 128, combined.copyOfRange(0, 12), aad))
            val out = ByteArray(c.getOutputSize(combined.size - 12))
            val n = c.processBytes(combined, 12, combined.size - 12, out, 0)
            c.doFinal(out, n)
            out
        } catch (e: Exception) { null }
    }
}

/**
 * The handshake's math, exactly as Link.swift does it. The phone says hello with its public key; the computer answers
 * with its own and a nonce. Everything below is bound to both keys and that nonce (the transcript).
 */
class Handshake(val mine: P256Key, val serverPub: ByteArray, val nonce: ByteArray) {
    val shared: ByteArray by lazy { mine.shared(serverPub) }

    fun transcript(label: String) = Bytes.cat(Bytes.utf8(label), mine.publicRaw, serverPub, nonce)

    /** submit(code:): proof = HMAC(SHA256(code), transcript("pair")); secret = HKDF(shared, salt: code, "triage-pair-v1"). */
    fun pairProof(code: String) = LinkCrypto.hmac(LinkCrypto.sha256(Bytes.utf8(code)), transcript("pair"))
    fun pairSecret(code: String) = LinkCrypto.hkdf(shared, Bytes.utf8(code), "triage-pair-v1")

    /** A typed code, as CPace (Cpace.kt): the connection's id the generator is bound to. */
    val pakeSid: ByteArray by lazy { LinkCrypto.sha256(transcript("pake")) }
    /** The pairing secret once both CPace tags check out: HKDF(shared, salt: ISK, "triage-pair-v2"). */
    fun pakeSecret(isk: ByteArray) = LinkCrypto.hkdf(shared, isk, "triage-pair-v2")

    /** submit(qr:): the 16-byte one-time token stands in for the code. */
    fun qrProof(token: ByteArray) = LinkCrypto.hmac(token, transcript("pairqr"))
    fun qrSecret(token: ByteArray) = LinkCrypto.hkdf(shared, token, "triage-pair-v1")

    /** A paired phone proves it holds the secret. */
    fun authMac(secret: ByteArray) = LinkCrypto.hmac(secret, transcript("auth"))

    /** unlock(_:): the session key for this connection. */
    fun sessionKey(secret: ByteArray) = LinkCrypto.hkdf(shared, Bytes.cat(secret, nonce), "triage-session-v1")

    /** The first 8 bytes of SHA-256 of the computer's key, hex: what the pairing QR carries as "f". */
    val fingerprint: String get() = Bytes.hex(LinkCrypto.sha256(serverPub).copyOfRange(0, 8))
}
