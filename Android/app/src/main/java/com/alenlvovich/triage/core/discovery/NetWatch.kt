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

    /**
     * The real network under a VPN (Wi-Fi first, else cellular): internet ways in can go out on it directly, as the
     * iPhone's "around the VPN" routes do. Android allows it unless the VPN's owner made it mandatory.
     */
    @Suppress("DEPRECATION")   // allNetworks: the only way to list every network, VPN or not, before API 31
    override val physical: Network?
        get() {
            val nets = cm.allNetworks.mapNotNull { n -> cm.getNetworkCapabilities(n)?.let { n to it } }
                .filter { (_, c) -> !c.hasTransport(NetworkCapabilities.TRANSPORT_VPN) && c.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) }
            return nets.firstOrNull { (_, c) -> c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || c.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) }?.first
                ?: nets.firstOrNull { (_, c) -> c.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) }?.first
                ?: nets.firstOrNull()?.first
        }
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
