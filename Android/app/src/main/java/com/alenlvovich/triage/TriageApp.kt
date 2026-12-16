package com.alenlvovich.triage

import android.app.Application
import com.alenlvovich.triage.core.Core

class TriageApp : Application() {
    override fun onCreate() {
        super.onCreate()
        instance = this
        // The QUIC library's TLS uses Java's names for RSA-PSS; Android's differ. Without this mapping, a computer with an
        // RSA certificate fails the handshake ("Missing RSASSA-PSS support") and the internet route never connects.
        for (pkg in listOf("tech.kwik.agent15.env", "net.luminis.tls.env")) runCatching {
            val c = Class.forName("$pkg.PlatformMapping")
            val p = Class.forName("$pkg.PlatformMapping\$Platform")
            val android = p.enumConstants!!.first { (it as Enum<*>).name == "Android" }
            c.getMethod("usePlatformMapping", p).invoke(null, android)
        }
        Core.init(this)
    }
    companion object { lateinit var instance: TriageApp }
}
