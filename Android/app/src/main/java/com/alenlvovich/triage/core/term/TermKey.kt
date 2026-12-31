package com.alenlvovich.triage.core.term

import android.app.Activity
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import com.alenlvovich.triage.core.AppLock
import com.alenlvovich.triage.core.link.LinkException
import kotlinx.coroutines.suspendCancellableCoroutine
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * This phone's key for one computer's Terminal. It lives in the phone's keystore, never leaves it, and every use needs a
 * fingerprint, a face, or the PIN (TermKey in TerminalScreen.swift on the iPhone).
 */
object TermKey {
    /** You closed the question. */
    class Stopped : Exception()

    private const val STORE = "AndroidKeyStore"
    private fun name(mac: String) = "terminal.$mac"
    private fun store() = KeyStore.getInstance(STORE).apply { load(null) }

    private fun make(mac: String) {
        val b = KeyGenParameterSpec.Builder(name(mac), KeyProperties.PURPOSE_SIGN).setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1")).setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(true).setInvalidatedByBiometricEnrollment(false)
        if (Build.VERSION.SDK_INT >= 30) b.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL)
        KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, STORE).apply { initialize(b.build()) }.generateKeyPair()
    }

    private fun two(n: BigInteger): ByteArray { val b = n.toByteArray(); return ByteArray(32).also { o -> val k = minOf(32, b.size); System.arraycopy(b, b.size - k, o, 32 - k, k) } }
    /** A point as the computers read it: 4, then x, then y. */
    fun plain(k: ECPublicKey): ByteArray = byteArrayOf(4) + two(k.w.affineX) + two(k.w.affineY)

    fun says(phone: String, nonce: String) = "triage-terminal-v1|$phone|$nonce".toByteArray()

    /** Asks the computer for a question with [ask] (our public key in; the question and what it calls this phone out), asks you, and signs it. */
    suspend fun sign(a: Activity, mac: String, ask: suspend (String) -> Pair<String, String>): String {
        if (!AppLock.possible(a)) throw LinkException("Terminal needs a PIN on this phone. Set one in the phone's Settings first.")
        if (store().getKey(name(mac), null) == null) make(mac)
        val s = Signature.getInstance("SHA256withECDSA")
        try { s.initSign(store().getKey(name(mac), null) as PrivateKey) }
        catch (_: KeyPermanentlyInvalidatedException) { store().deleteEntry(name(mac)); make(mac); s.initSign(store().getKey(name(mac), null) as PrivateKey) }
        val (nonce, phone) = ask(Base64.encodeToString(plain(store().getCertificate(name(mac)).publicKey as ECPublicKey), Base64.NO_WRAP))
        val ok = prove(a, s); ok.update(says(phone, nonce))
        return Base64.encodeToString(ok.sign(), Base64.NO_WRAP)
    }

    private suspend fun prove(a: Activity, s: Signature): Signature = suspendCancellableCoroutine { c ->
        val b = BiometricPrompt.Builder(a).setTitle("Open the terminal")
        val stop = CancellationSignal()
        if (Build.VERSION.SDK_INT >= 30) b.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
        else b.setNegativeButton("Cancel", a.mainExecutor) { _, _ -> stop.cancel(); if (c.isActive) c.resumeWithException(Stopped()) }
        c.invokeOnCancellation { stop.cancel() }
        b.build().authenticate(BiometricPrompt.CryptoObject(s), stop, a.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) { if (c.isActive) c.resume(r?.cryptoObject?.signature ?: s) }
            override fun onAuthenticationError(code: Int, msg: CharSequence?) {
                if (!c.isActive) return
                if (code == BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED || code == BiometricPrompt.BIOMETRIC_ERROR_CANCELED) c.resumeWithException(Stopped()) else c.resumeWithException(LinkException(msg?.toString() ?: "That didn't work. Try again."))
            }
        })
    }
}
