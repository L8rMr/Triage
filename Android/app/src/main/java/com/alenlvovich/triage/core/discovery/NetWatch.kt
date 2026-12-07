package com.alenlvovich.triage.core.discovery

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import com.alenlvovich.triage.core.link.NetState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Which network the phone is on (Wi-Fi addresses are pointless on cellular), and whether a VPN carries traffic. */
class NetWatch(context: Context) : NetState {
    private val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val _state = MutableStateFlow(read(cm.getNetworkCapabilities(cm.activeNetwork)))
    /** (onWiFi, vpn) */
    val state: StateFlow<Pair<Boolean, Boolean>> = _state
    override val onWiFi get() = _state.value.first
    override val vpn get() = _state.value.second
    var changed: (() -> Unit)? = null

    private fun read(c: NetworkCapabilities?): Pair<Boolean, Boolean> {
        if (c == null) return true to false
        val wifi = c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || c.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        return wifi to c.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
    }

    fun start() {
        cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                val now = read(caps)
                if (now != _state.value) { _state.value = now; changed?.invoke() }
            }
            override fun onLost(network: Network) { changed?.invoke() }
        })
    }
}
