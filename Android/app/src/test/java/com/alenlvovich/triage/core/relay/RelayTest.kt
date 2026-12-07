package com.alenlvovich.triage.core.relay

import com.alenlvovich.triage.core.crypto.Bytes
import com.alenlvovich.triage.core.crypto.Handshake
import com.alenlvovich.triage.core.crypto.LinkCrypto
import com.alenlvovich.triage.core.crypto.P256Key
import com.alenlvovich.triage.core.store.MemoryPrefs
import com.alenlvovich.triage.core.store.MemorySecrets
import com.alenlvovich.triage.core.transport.Endpoints
import com.alenlvovich.triage.core.transport.LengthFramer
import com.alenlvovich.triage.core.transport.Stun
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The relay's crypto against the shared vector (droid-scripts/relay_vectors.py, Python `cryptography`; the Worker's
 * test-relay.mjs and the PC's Smoke test check the same numbers, and the Mac derives them with CryptoKit the same way).
 */
class RelayTest {
    private val secret = Bytes.unhex("101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f")
    private val env = "QEFCQ0RFRkdISUpL86rzXfLKq4lrXleplAHAIPKOtWZOhEERxWDFQF45fHJ8fkj68w7CDPJIp8VLzmAMX9rQ//sz3x2iw8fn6Y99AdmyacAleUXNJ7eCnkfyA0oICvRWLlC1VppEa3K0SYX/UA=="
    private val plain = """{"id":"alert-1","title":"Claude Code needs you","message":"Waiting at a sign-in"}"""

    @Test fun keys() {
        val k = RelayKeys(secret)
        assertEquals("59334a0dc520797ea5d3423cd20d77753aff7fe5954c1395463582f57501d920", Bytes.hex(k.auth))
        assertEquals("debed4677823fcc9c712c3b0966d0acd", k.id)
        assertEquals("ac62b063d26f194200263f371458d3a4428034c38312456dccc061c3d0d280aa", Bytes.hex(k.key))
        assertEquals("ccf8f9dfbb850df4165fc8a6eb08ccd1aec8a390dcf214c638613a3530c377bd", k.sign("POST", "/api/relay/push", 1765000000, """{"x":1}"""))
    }

    @Test fun alertEnvelope() {
        val k = RelayKeys(secret)
        // sealing with the vector's nonce gives the vector's bytes, and the vector opens to the alert
        assertEquals(env, k.seal("alert", Bytes.utf8(plain), Bytes.unhex("404142434445464748494a4b")))
        assertEquals(plain, k.open("alert", env)!!.toString(Charsets.UTF_8))
        assertEquals("Claude Code needs you", k.openJson("alert", env)!!["title"].toString().trim('"'))
        // bound to its kind: an alert can't be passed off as a card or a knock answer
        assertNull(k.open("card", env))
        // and to the pairing: another computer's key opens nothing
        assertNull(RelayKeys(ByteArray(32) { 9 }).open("alert", env))
        // a fresh seal round-trips
        assertEquals("hi", k.open("knock", k.seal("knock", Bytes.utf8("hi")))!!.toString(Charsets.UTF_8))
    }

    @Test fun invites() {
        val t = Bytes.unhex("6162636465666768696a")
        assertEquals("MFRG-GZDF-MZTW-Q2LK", Invite.format(t))
        assertArrayEquals(t, Invite.parse("MFRG-GZDF-MZTW-Q2LK"))
        assertArrayEquals(t, Invite.parse(" mfrg gzdf mztw q2lk "))
        assertArrayEquals(t, Invite.parse("triage://invite?c=MFRGGZDFMZTWQ2LK&m=ABC"))
        assertEquals("ABC", Invite.macID("triage://invite?c=MFRGGZDFMZTWQ2LK&m=ABC"))
        assertNull(Invite.parse("MFRG-GZDF"))
        assertNull(Invite.parse("triage://pair?t=x"))
        assertEquals("f707ef0fcc9cea885a500c6c96ff4714", Invite.id(t))
        assertEquals("051d2c8a01fb1aa78e15de3343018c8fb89f5c3954b81aa3f01cb66011b67a58", Bytes.hex(Invite.key(t)))
        // the card a computer leaves under the invite opens with the code only
        val card = """{"id":"M","name":"Studio","publicHost":"1.2.3.4","publicPort":52385}"""
        val sealed = java.util.Base64.getEncoder().encodeToString(LinkCrypto.seal(Invite.key(t), Bytes.utf8(card), aad = RelayKeys.aad("invite")))
        assertEquals("Studio", Invite.openCard(t, sealed)!!["name"].toString().trim('"'))
        assertNull(Invite.openCard(Bytes.unhex("00000000000000000000"), sealed))
        // pairing with it: the proof and secret are bound to both ends' keys, like the QR's
        val phone = P256Key.fromPrivate("1"); val server = P256Key.fromPrivate("2")
        val nonce = ByteArray(32) { it.toByte() }
        val mine = Handshake(phone, server.publicRaw, nonce)
        val theirs = Handshake(server, phone.publicRaw, nonce)
        assertArrayEquals(Invite.secret(mine, t), LinkCrypto.hkdf(theirs.shared, t, "triage-pair-v1"))
        assertEquals(32, Invite.proof(mine, t).size)
    }

    @Test fun mailboxes() {
        val prefs = MemoryPrefs(); val secrets = MemorySecrets()
        secrets.set("pair.MAC-1", secret)
        val r = Relay(prefs, secrets, null)
        r.paired("MAC-1", secret)
        assertEquals("MAC-1", r.byID("debed4677823fcc9c712c3b0966d0acd")!!.first)
        assertNull(r.byID("00000000000000000000000000000000"))
        assertTrue(!r.knows("MAC-1"))        // no relay configured: nothing to knock through
    }

    @Test fun stunAndFraming() {
        // a STUN answer with XOR-MAPPED-ADDRESS 203.0.113.7:54321
        val port = 54321 xor 0x2112
        val ip = listOf(203, 0, 113, 7).zip(listOf(0x21, 0x12, 0xA4, 0x42)) { a, k -> a xor k }
        val head = ByteArray(20).also { it[1] = 0x01; it[0] = 0x01 }
        val attr = byteArrayOf(0x00, 0x20, 0x00, 0x08, 0x00, 0x01, (port shr 8).toByte(), port.toByte()) + ip.map { it.toByte() }.toByteArray()
        assertEquals("203.0.113.7" to 54321, Stun.parse(head + attr))
        // the QUIC door's frames: 4-byte big-endian length, then the message (TriageFramer)
        val f = LengthFramer.frame(Bytes.utf8("hello")) + LengthFramer.frame(Bytes.utf8("x"))
        val (msgs, used) = LengthFramer.parse(f)
        assertEquals(listOf("hello", "x"), msgs.map { it.toString(Charsets.UTF_8) })
        assertEquals(f.size, used)
        assertEquals("quic://[2600::1]:52385", Endpoints.parse("[2600::1]:52385").quicUrl)
        assertEquals("quic://1.2.3.4:52385", Endpoints.HostPort("1.2.3.4", 52385).quicUrl)
    }
}
