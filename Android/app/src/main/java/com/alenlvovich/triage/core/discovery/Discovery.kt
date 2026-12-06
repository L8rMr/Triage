package com.alenlvovich.triage.core.discovery

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.util.ArrayDeque

/** A Triage computer on this Wi-Fi (the same Bonjour service the iPhone finds: _triage._tcp). */
data class Found(val name: String, val host: String, val port: Int, val os: String) {
    val isPC get() = os == "windows"
    val kind get() = if (isPC) "PC" else "Mac"
}

/**
 * Finds computers running Triage on this network. Android's NSD only resolves one service at a time,
 * so found services wait in a queue.
 */
class Discovery(context: Context) {
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private var lock: WifiManager.MulticastLock? = null
    private val _found = MutableStateFlow<List<Found>>(emptyList())
    val found: StateFlow<List<Found>> = _found
    private val pending = ArrayDeque<NsdServiceInfo>()
    private var resolving = false
    private var listener: NsdManager.DiscoveryListener? = null

    fun start() {
        if (listener != null) return
        lock = wifi.createMulticastLock("triage").apply { setReferenceCounted(false); acquire() }
        val l = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onServiceFound(info: NsdServiceInfo) = synchronized(pending) { pending.add(info); next() }
            override fun onServiceLost(info: NsdServiceInfo) {
                _found.value = _found.value.filter { it.name != info.serviceName }
            }
        }
        listener = l
        nsd.discoverServices("_triage._tcp", NsdManager.PROTOCOL_DNS_SD, l)
    }

    fun stop() {
        listener?.let { runCatching { nsd.stopServiceDiscovery(it) } }
        listener = null
        lock?.release(); lock = null
    }

    @Suppress("DEPRECATION")
    private fun next() {
        if (resolving) return
        val info = pending.pollFirst() ?: return
        resolving = true
        nsd.resolveService(info, object : NsdManager.ResolveListener {
            override fun onResolveFailed(s: NsdServiceInfo, errorCode: Int) = done()
            override fun onServiceResolved(s: NsdServiceInfo) {
                val host = s.host?.hostAddress?.substringBefore('%') ?: return done()
                val os = s.attributes["os"]?.toString(Charsets.UTF_8) ?: "mac"
                val f = Found(s.serviceName, host, s.port, os)
                _found.value = (_found.value.filter { it.name != f.name } + f).sortedBy { it.name.lowercase() }
                done()
            }
            fun done() = synchronized(pending) { resolving = false; next() }
        })
    }
}
