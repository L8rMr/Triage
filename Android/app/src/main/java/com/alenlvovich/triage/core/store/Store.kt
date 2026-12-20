package com.alenlvovich.triage.core.store

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap

/** A small key-value store: UserDefaults on the iPhone. */
interface Prefs {
    fun string(key: String): String?
    fun put(key: String, value: String?)
    fun bool(key: String, default: Boolean = false) = string(key)?.toBooleanStrictOrNull() ?: default
    fun putBool(key: String, value: Boolean) = put(key, value.toString())
    fun double(key: String): Double? = string(key)?.toDoubleOrNull()
}

/** Secrets: the Keychain on the iPhone. Pairing secrets are bytes, kept base64. */
interface Secrets {
    fun get(account: String): ByteArray?
    fun set(account: String, value: ByteArray)
    fun delete(account: String)
}

class SharedPrefs(private val p: SharedPreferences) : Prefs {
    override fun string(key: String): String? = p.getString(key, null)
    override fun put(key: String, value: String?) { p.edit().apply { if (value == null) remove(key) else putString(key, value) }.apply() }
}

/**
 * Pairing secrets and the license key, sealed with AES-256-GCM by a key that never leaves the Android Keystore
 * (EncryptedSharedPreferences). Not in backups: the manifest turns backup off, like the iPhone's ThisDeviceOnly.
 */
class KeystoreSecrets(private val context: Context) : Secrets {
    /**
     * Opened on first use, not at launch. A Keystore that can't open the old key (after a restore to a new phone, a
     * lock-screen change on some phones, or a Keystore bug) used to crash the app at every launch. Now the sealed
     * store is reset once (the phone pairs again); if the Keystore still won't work, secrets live in memory for this run.
     */
    private val p: SharedPreferences? by lazy {
        runCatching { open() }.recoverCatching {
            context.deleteSharedPreferences(FILE)
            runCatching { java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry(MasterKey.DEFAULT_MASTER_KEY_ALIAS) }
            open()
        }.getOrNull()
    }
    private val fallback = MemorySecrets()

    private fun open(): SharedPreferences {
        val master = MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build()
        return EncryptedSharedPreferences.create(
            context, FILE, master,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }

    override fun get(account: String): ByteArray? {
        val p = p ?: return fallback.get(account)
        return runCatching { p.getString(account, null) }.getOrNull()?.let { runCatching { Base64.getDecoder().decode(it) }.getOrNull() }
    }
    override fun set(account: String, value: ByteArray) {
        val p = p ?: return fallback.set(account, value)
        runCatching { p.edit().putString(account, Base64.getEncoder().encodeToString(value)).apply() }.onFailure { fallback.set(account, value) }
    }
    override fun delete(account: String) {
        fallback.delete(account)
        runCatching { p?.edit()?.remove(account)?.apply() }
    }

    private companion object { const val FILE = "triage.secrets" }
}

/** For tests and previews. */
class MemoryPrefs : Prefs {
    private val m = ConcurrentHashMap<String, String>()
    override fun string(key: String): String? = m[key]
    override fun put(key: String, value: String?) { if (value == null) m.remove(key) else m[key] = value }
}

class MemorySecrets : Secrets {
    private val m = ConcurrentHashMap<String, ByteArray>()
    override fun get(account: String) = m[account]
    override fun set(account: String, value: ByteArray) { m[account] = value }
    override fun delete(account: String) { m.remove(account) }
}
