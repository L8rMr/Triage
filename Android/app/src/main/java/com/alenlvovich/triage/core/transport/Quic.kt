package com.alenlvovich.triage.core.transport

import android.net.Network
import tech.kwik.core.DatagramSocketFactory
import tech.kwik.core.QuicClientConnection
import java.io.DataInputStream
import java.io.OutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.security.SecureRandom
import java.time.Duration
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** How one attempt leaves the phone: on a given network (around a VPN), and/or from a given UDP port (after a knock). */
data class OpenOptions(val network: Network? = null, val localPort: Int? = null)

/** Every door the computers have: QUIC for `quic://`, the WebSocket (plain or TLS) for the rest. */
class Doors(private val ws: WebSocketTransports = WebSocketTransports(), private val quic: QuicTransports = QuicTransports()) : TransportFactory {
    override fun open(url: String, listener: TransportListener) = open(url, listener, OpenOptions())
    override fun open(url: String, listener: TransportListener, opts: OpenOptions): Transport =
        if (url.startsWith("quic://")) quic.open(url, listener, opts) else ws.open(url, listener, opts)
}

/**
 * The internet door the iPhone tries first: QUIC on UDP 52385, ALPN "triage", one bidirectional stream carrying the same
 * messages as the WebSocket, each a 4-byte big-endian length then the bytes (TriageFramer in Cloud.swift, FramedLink on
 * the PC). Encrypted from the first byte, so carrier middleboxes can't stall it. The computer's certificate is its
 * own, self-signed: who it really is gets proven inside, by the pairing secret (as the iPhone's verify block does).
 * Kwik is pure Java (no platform QUIC on Android).
 */
class QuicTransports : TransportFactory {
    override fun open(url: String, listener: TransportListener) = open(url, listener, OpenOptions())
    override fun open(url: String, listener: TransportListener, opts: OpenOptions): Transport {
        val hp = Endpoints.parse(url.removePrefix("quic://").trimEnd('/'))
        return QuicLink(hp.host, hp.port, opts, listener).also { it.start() }
    }
}

private class QuicLink(val host: String, val port: Int, val opts: OpenOptions, val listener: TransportListener) : Transport {
    private val closed = AtomicBoolean(false)
    private val writer = Executors.newSingleThreadExecutor { r -> Thread(r, "triage.quic.out").apply { isDaemon = true } }
    @Volatile private var conn: QuicClientConnection? = null
    @Volatile private var out: OutputStream? = null

    fun start() {
        Thread({ run() }, "triage.quic").apply { isDaemon = true }.start()
    }

    private fun run() {
        try {
            val b = QuicClientConnection.newBuilder()
                .host(host).port(port)
                .applicationProtocol("triage")
                .noServerCertificateCheck()
                .connectTimeout(Duration.ofSeconds(5))
                // 3 minutes: Android freezes a backgrounded app within seconds, so it can't answer; a shorter idle
                // timeout ended the connection during a quick app switch and every return meant reconnecting
                .maxIdleTimeout(Duration.ofSeconds(180))
            if (opts.network != null || opts.localPort != null) b.socketFactory(SocketMaker(opts))
            val c = b.build()
            conn = c
            c.connect()
            // every 10 s: cellular carriers (T-Mobile's IPv6 with 464XLAT, say) forget an idle UDP path in well under a minute,
            // which dropped hole-punched connections about a minute in
            c.keepAlive(10)
            val s = c.createStream(true)
            out = s.outputStream
            if (closed.get()) { close(); return }
            listener.onOpen()
            val input = DataInputStream(s.inputStream)
            while (!closed.get()) {
                val n = input.readInt()
                if (n < 0 || n > 16 shl 20) throw IllegalStateException("A message too big to be Triage")
                val body = ByteArray(n)
                input.readFully(body)
                listener.onMessage(body)
            }
        } catch (t: Throwable) {
            // Throwable on purpose: a library call an older Android lacks fails this way in, not the app
            if (!closed.get()) listener.onFailure(t.message ?: t.javaClass.simpleName)
            close()
        }
    }

    override fun send(bytes: ByteArray): Boolean {
        val o = out ?: return false
        if (closed.get()) return false
        // close() can shut the writer between the check above and here: that's a closed link, not a crash
        return try {
            writer.execute {
                runCatching {
                    synchronized(o) { o.write(LengthFramer.frame(bytes)); o.flush() }
                }.onFailure { if (!closed.get()) listener.onFailure(it.message ?: "Send failed") }
            }
            true
        } catch (_: java.util.concurrent.RejectedExecutionException) { false }
    }

    override fun close() {
        if (!closed.compareAndSet(false, true)) return
        val c = conn
        writer.shutdown()
        Thread { runCatching { c?.close() } }.apply { isDaemon = true }.start()
    }
}

/** A UDP socket on the given network and/or port (the port a STUN answer saw, so the computer's punched hole matches). */
private class SocketMaker(val opts: OpenOptions) : DatagramSocketFactory {
    override fun createSocket(destination: InetAddress?): DatagramSocket = Udp.socket(opts)
}

object Udp {
    fun socket(opts: OpenOptions): DatagramSocket {
        val s = DatagramSocket(null)
        s.reuseAddress = true
        s.bind(InetSocketAddress(opts.localPort ?: 0))
        opts.network?.bindSocket(s)
        return s
    }
}

/** "What does the internet see me as?" The same STUN servers and parsing as the iPhone (Cloud.swift). Blocking. */
object Stun {
    private val servers = listOf("stun.l.google.com" to 19302, "stun.cloudflare.com" to 3478, "stun1.l.google.com" to 19302)

    /** (public host, public port) and the local UDP port the answer came back to. */
    fun query(network: Network? = null): Pair<Pair<String, Int>, Int>? {
        for ((h, p) in servers) {
            runCatching {
                // IPv4 on purpose (the computer's address is IPv4); on IPv6-only carriers this still goes out through NAT64
                val addr = (network?.getAllByName(h) ?: InetAddress.getAllByName(h)).firstOrNull { it is Inet4Address } ?: return@runCatching null
                Udp.socket(OpenOptions(network)).use { s ->
                    s.soTimeout = 2000
                    val req = ByteArray(20).also { SecureRandom().nextBytes(it) }
                    req[0] = 0; req[1] = 1; req[2] = 0; req[3] = 0; req[4] = 0x21; req[5] = 0x12; req[6] = 0xA4.toByte(); req[7] = 0x42
                    s.send(DatagramPacket(req, 20, addr, p))
                    val buf = ByteArray(512)
                    val pkt = DatagramPacket(buf, buf.size)
                    s.receive(pkt)
                    parse(buf.copyOf(pkt.length))?.let { it to s.localPort }
                }
            }.getOrNull()?.let { return it }
        }
        return null
    }

    /** XOR-MAPPED-ADDRESS (or MAPPED-ADDRESS), IPv4. */
    fun parse(d: ByteArray): Pair<String, Int>? {
        val b = d.map { it.toInt() and 0xFF }
        if (b.size < 20) return null
        var i = 20
        while (i + 4 <= b.size) {
            val t = (b[i] shl 8) or b[i + 1]; val l = (b[i + 2] shl 8) or b[i + 3]; val v = i + 4
            if ((t == 0x0020 || t == 0x0001) && l >= 8 && v + 8 <= b.size && b[v + 1] == 0x01) {
                var port = (b[v + 2] shl 8) or b[v + 3]
                var ip = listOf(b[v + 4], b[v + 5], b[v + 6], b[v + 7])
                if (t == 0x0020) {
                    port = port xor 0x2112
                    ip = ip.zip(listOf(0x21, 0x12, 0xA4, 0x42)) { a, k -> a xor k }
                }
                return ip.joinToString(".") to port
            }
            i = v + ((l + 3) and 3.inv())
        }
        return null
    }
}
