package com.alenlvovich.triage.core.crypto

import org.bouncycastle.math.ec.rfc7748.X25519
import java.math.BigInteger
import java.security.MessageDigest
import java.security.SecureRandom

/**
 * Pairing with a typed code, as a PAKE (CPace on X25519, Elligator 2 map). The 6-digit code never crosses the wire,
 * not even as a hash or a proof: someone in the middle gets one guess per try, never a way to test codes offline.
 * The same steps, byte for byte, as the PC (Cpace.cs) and the Mac and iPhone (Cpace.swift); CoreTest checks the vectors.
 */
object Cpace {
    private val TWO: BigInteger = BigInteger.valueOf(2)   // (BigInteger.TWO needs Android 13)
    private val P: BigInteger = TWO.pow(255) - BigInteger.valueOf(19)
    private val A = BigInteger.valueOf(486662)
    private val MASK: BigInteger = TWO.pow(255) - BigInteger.ONE

    private fun le(b: ByteArray) = BigInteger(1, b.reversedArray())
    private fun enc(x: BigInteger): ByteArray {
        val be = x.mod(P).toByteArray().dropWhile { it == 0.toByte() }.toByteArray()
        val out = ByteArray(32)
        for (i in be.indices) out[i] = be[be.size - 1 - i]
        return out
    }

    /** Elligator 2 for Curve25519 (RFC 9380 §6.7.1, Z = 2): any field element to a point's u-coordinate. */
    fun map(r: BigInteger): ByteArray {
        val d = (BigInteger.ONE + TWO * r * r).mod(P)
        var x1 = (A.negate() * d.modPow(P - TWO, P)).mod(P)
        if (x1.signum() == 0) x1 = A.negate().mod(P)
        val gx1 = (x1 * x1 * x1 + A * x1 * x1 + x1).mod(P)
        val e = gx1.modPow((P - BigInteger.ONE).shiftRight(1), P)
        return enc(if (e.signum() == 0 || e == BigInteger.ONE) x1 else (x1.negate() - A).mod(P))
    }

    /** The point both sides derive from the code and this connection. */
    fun generator(code: String, sid: ByteArray): ByteArray {
        val c = code.toByteArray(Charsets.UTF_8)
        val h = MessageDigest.getInstance("SHA-512").digest(Bytes.cat(Bytes.utf8("Triage-CPace255"), byteArrayOf(c.size.toByte()), c, sid))
        return map(le(h.copyOf(32)).and(MASK).mod(P))
    }

    /** null for a low-order point (an all-zero result): refuse. */
    fun x25519(k: ByteArray, u: ByteArray): ByteArray? {
        if (k.size != 32 || u.size != 32) return null
        val out = ByteArray(32)
        X25519.scalarMult(k, 0, u, 0, out, 0)
        return if (out.all { it == 0.toByte() }) null else out
    }

    fun isk(sid: ByteArray, yPhone: ByteArray, yPc: ByteArray, k: ByteArray) =
        LinkCrypto.sha256(Bytes.cat(Bytes.utf8("Triage-CPace-ISK"), sid, yPhone, yPc, k))

    fun tag(isk: ByteArray, who: String) = LinkCrypto.hmac(isk, Bytes.utf8(who))

    /** One side of an exchange: a fresh scalar, and our share Y = y·G. */
    class Side(generator: ByteArray, private val y: ByteArray = ByteArray(32).also { SecureRandom().nextBytes(it) }) {
        val share: ByteArray = x25519(y, generator) ?: throw IllegalArgumentException("Bad generator")
        fun shared(peer: ByteArray) = x25519(y, peer)
    }
}
