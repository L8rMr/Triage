package com.alenlvovich.triage.core.transport

import android.annotation.SuppressLint
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import okio.ByteString.Companion.toByteString
import java.nio.ByteBuffer
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

/** One open line to a computer. Messages are whole: a WebSocket message, or one length-prefixed QUIC frame. */
interface Transport {
    fun send(bytes: ByteArray): Boolean
    fun close()
}

interface TransportListener {
    fun onOpen()
    fun onMessage(bytes: ByteArray)
    /** The other side hung up (a WebSocket close). */
    fun onClosed(reason: String)
    fun onFailure(why: String)
}

fun interface TransportFactory {
    fun open(url: String, listener: TransportListener): Transport
    /** The same, leaving on a given network (around a VPN) or from a given UDP port (after a knock). */
    fun open(url: String, listener: TransportListener, opts: OpenOptions): Transport = open(url, listener)
}

/**
 * Where to connect, from what the person typed or a card carries: "192.168.1.20", "host:52384", "[2600:…]:52384" or a
 * bare IPv6 address (MacLink.endpoint in Link.swift). Android's own CLAT handles IPv4 literals on IPv6-only carriers,
 * so there's no NAT64 step here.
 */
object Endpoints {
    const val DEFAULT_PORT = 52384

    data class HostPort(val host: String, val port: Int) {
        val isV6 get() = host.contains(':')
        fun url(tls: Boolean) = (if (tls) "wss" else "ws") + "://" + (if (isV6) "[$host]" else host) + ":$port/"
        /** The QUIC door (Doors picks the transport by this scheme). */
        val quicUrl get() = "quic://" + (if (isV6) "[$host]" else host) + ":$port"
    }

    fun parse(text: String): HostPort {
        val h = text.trim()
        if (h.startsWith("[")) {
            val close = h.indexOf(']')
            if (close > 0) {
                val rest = h.substring(close + 1)
                val port = if (rest.startsWith(":")) rest.drop(1).toIntOrNull() ?: DEFAULT_PORT else DEFAULT_PORT
                return HostPort(h.substring(1, close), port)
            }
        }
        if (h.count { it == ':' } > 1) return HostPort(h, DEFAULT_PORT)
        val parts = h.split(':')
        val port = if (parts.size == 2) parts[1].toIntOrNull() ?: DEFAULT_PORT else DEFAULT_PORT
        return HostPort(parts.first(), port)
    }

    fun url(text: String, tls: Boolean) = parse(text).url(tls)
}

/** The QUIC door's framing (TriageFramer in Cloud.swift): a 4-byte big-endian length, then the message (Quic.kt). */
object LengthFramer {
    fun frame(msg: ByteArray): ByteArray = ByteBuffer.allocate(4 + msg.size).putInt(msg.size).put(msg).array()

    /** Whole messages from the front of [buf]; returns them and how many bytes they used. */
    fun parse(buf: ByteArray): Pair<List<ByteArray>, Int> {
        val out = mutableListOf<ByteArray>()
        var i = 0
        while (buf.size - i >= 4) {
            val len = ByteBuffer.wrap(buf, i, 4).int
            if (len < 0 || buf.size - i - 4 < len) break
            out += buf.copyOfRange(i + 4, i + 4 + len)
            i += 4 + len
        }
        return out to i
    }
}

/** The WebSocket doors: plain at home and through the router's TCP door, TLS around it for the "secure door". */
class WebSocketTransports : TransportFactory {
    private val base = OkHttpClient.Builder()
        .connectTimeout(4, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .pingInterval(20, TimeUnit.SECONDS)
        .proxy(java.net.Proxy.NO_PROXY)          // straight to the computer, never a proxy: the link is end-to-end encrypted
        .retryOnConnectionFailure(false)
        .build()

    // The computer's certificate is its own, self-signed. Who it really is gets proven inside, by the pairing secret
    // (the same as the iPhone's verify block that accepts it), so TLS here only keeps carriers from meddling.
    private val tlsClient: OkHttpClient by lazy {
        val trust = AnyCert()
        val ctx = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trust), SecureRandom()) }
        base.newBuilder().sslSocketFactory(ctx.socketFactory, trust).hostnameVerifier(AnyHost()).build()
    }

    override fun open(url: String, listener: TransportListener) = open(url, listener, OpenOptions())

    override fun open(url: String, listener: TransportListener, opts: OpenOptions): Transport {
        var client = if (url.startsWith("wss")) tlsClient else base
        // around a VPN: sockets (and any name lookup) on the phone's own network; a VPN that must carry everything
        // makes this fail fast, and the next way in goes through the VPN as usual
        opts.network?.let { n -> client = client.newBuilder().socketFactory(n.socketFactory).dns(object : okhttp3.Dns { override fun lookup(hostname: String) = n.getAllByName(hostname).toList() }).build() }
        val ws = client.newWebSocket(Request.Builder().url(url).build(), object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) = listener.onOpen()
            override fun onMessage(webSocket: WebSocket, bytes: ByteString) = listener.onMessage(bytes.toByteArray())
            override fun onMessage(webSocket: WebSocket, text: String) = listener.onMessage(text.toByteArray(Charsets.UTF_8))
            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(1000, null)
                listener.onClosed(reason)
            }
            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) =
                listener.onFailure(t.message ?: t.javaClass.simpleName)
        })
        return object : Transport {
            override fun send(bytes: ByteArray) = ws.send(bytes.toByteString())
            override fun close() { ws.cancel() }
        }
    }

    @SuppressLint("CustomX509TrustManager", "TrustAllX509TrustManager")
    private class AnyCert : X509TrustManager {
        override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
        override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
        override fun getAcceptedIssuers(): Array<X509Certificate> = arrayOf()
    }

    @SuppressLint("BadHostnameVerifier")
    private class AnyHost : javax.net.ssl.HostnameVerifier {
        override fun verify(hostname: String?, session: javax.net.ssl.SSLSession?) = true
    }
}
