package com.alenlvovich.triage.core

import android.app.Activity
import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.SystemClock
import android.view.WindowManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Settings › General › Lock Triage: fingerprint, face, or the phone's PIN before this phone can be used to look at or
 * control a computer (AppLock.swift on the iPhone). The connection stays up underneath; only the screen is locked.
 */
object AppLock {
    const val KEY = "app.lock"
    /** Switching apps for a moment doesn't ask again. */
    const val GRACE_MS = 60_000L

    private val _locked = MutableStateFlow(false)
    val locked: StateFlow<Boolean> = _locked
    val note = MutableStateFlow<String?>(null)
    private var left: Long? = null
    private var started = false
    private var asking = false

    val on get() = Core.prefs.bool(KEY)

    /** Should coming back after [away] ms ask again? (null: a fresh launch) */
    fun shouldLock(on: Boolean, away: Long?): Boolean = on && (away == null || away < 0 || away >= GRACE_MS)

    /** The phone has a PIN, pattern, or password: without one there's nothing to lock with. */
    fun possible(a: Activity) = a.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true

    fun onStart(a: Activity) {
        secure(a)
        val away = left?.let { SystemClock.elapsedRealtime() - it }
        if ((!started || away != null) && shouldLock(on, if (started) away else null)) _locked.value = true
        started = true; left = null
        if (_locked.value) ask(a)
    }
    fun onStop() { left = SystemClock.elapsedRealtime() }

    /** The recent-apps picture stays blank while the lock is on. */
    fun secure(a: Activity) {
        if (on) a.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else a.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    /** The switch in Settings: turning it on or off both need you. */
    fun set(a: Activity, v: Boolean, done: (Boolean) -> Unit) = verify(a, if (v) "Lock Triage" else "Turn off the lock") { ok ->
        if (ok) { Core.prefs.putBool(KEY, v); secure(a) }
        done(ok)
    }

    fun ask(a: Activity) {
        // the phone's PIN was removed since: nothing left to check against
        if (!possible(a)) { _locked.value = false; return }
        verify(a, "Unlock Triage") { ok -> if (ok) _locked.value = false }
    }

    private fun verify(a: Activity, title: String, done: (Boolean) -> Unit) {
        if (asking) return
        asking = true; note.value = null
        val b = BiometricPrompt.Builder(a).setTitle(title)
        if (Build.VERSION.SDK_INT >= 30)
            b.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
        else @Suppress("DEPRECATION") b.setDeviceCredentialAllowed(true)
        runCatching {
            b.build().authenticate(CancellationSignal(), a.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) { asking = false; done(true) }
                override fun onAuthenticationError(code: Int, msg: CharSequence?) {
                    asking = false
                    if (code != BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED && code != BiometricPrompt.BIOMETRIC_ERROR_CANCELED) note.value = msg?.toString()
                    done(false)
                }
            })
        }.onFailure { asking = false; note.value = it.message; done(false) }
    }
}
