package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.crypto.Bytes
import com.alenlvovich.triage.core.crypto.Handshake
import com.alenlvovich.triage.core.crypto.LinkCrypto
import com.alenlvovich.triage.core.crypto.P256Key
import com.alenlvovich.triage.core.discovery.Found
import com.alenlvovich.triage.core.link.Card
import com.alenlvovich.triage.core.link.Cards
import com.alenlvovich.triage.core.link.MacLink
import com.alenlvovich.triage.core.link.NetState
import com.alenlvovich.triage.core.link.Route
import com.alenlvovich.triage.core.link.args
import com.alenlvovich.triage.core.link.featureFromRefusal
import com.alenlvovich.triage.core.models.Glance
import com.alenlvovich.triage.core.models.Vitals
import com.alenlvovich.triage.core.models.WireJson
import com.alenlvovich.triage.core.models.decodeOrNull
import com.alenlvovich.triage.core.pairing.PairQr
import com.alenlvovich.triage.core.pro.LicenseKey
import com.alenlvovich.triage.core.transport.Endpoints
import com.alenlvovich.triage.core.transport.LengthFramer
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

private fun resource(name: String): JsonObject =
    WireJson.parseToJsonElement(CryptoVectorsTest::class.java.classLoader!!.getResource(name)!!.readText()).jsonObject
private fun JsonObject.s(k: String) = this[k]!!.jsonPrimitive.content
private fun JsonObject.h(k: String) = Bytes.unhex(s(k))

/** The handshake and frames, against vectors computed independently from Link.swift (see link-vectors.json). */
class CryptoVectorsTest {
    private val v = resource("link-vectors.json")
    private val phone = P256Key.fromPrivate(v.s("phonePrivate"))
    private val server = P256Key.fromPrivate(v.s("serverPrivate"))
    private val hs = Handshake(phone, v.h("serverPub"), v.h("nonce"))

    @Test fun publicKeysAreRaw64() {
        assertEquals(v.s("phonePub"), Bytes.hex(phone.publicRaw))
        assertEquals(v.s("serverPub"), Bytes.hex(server.publicRaw))
        assertEquals(v.s("pubB64"), java.util.Base64.getEncoder().encodeToString(phone.publicRaw))
    }

    @Test fun ecdhBothWays() {
        assertEquals(v.s("shared"), Bytes.hex(hs.shared))
        assertEquals(v.s("shared"), Bytes.hex(server.shared(phone.publicRaw)))
    }

    @Test fun codePairing() {
        assertEquals(v.s("pairProof"), Bytes.hex(hs.pairProof(v.s("code"))))
        val secret = hs.pairSecret(v.s("code"))
        assertEquals(v.s("pairSecret"), Bytes.hex(secret))
        assertEquals(v.s("sessionKey"), Bytes.hex(hs.sessionKey(secret)))
        assertEquals(v.s("authMac"), Bytes.hex(hs.authMac(secret)))
    }

    @Test fun qrPairing() {
        assertEquals(v.s("fingerprint"), hs.fingerprint)
        val r = PairQr.check(v.s("qr"), "MAC-1234", hs.fingerprint)
        assertTrue(r is PairQr.Result.Ok)
        val token = (r as PairQr.Result.Ok).token
        assertEquals(v.s("qrToken"), Bytes.hex(token))
        assertEquals(v.s("qrProof"), Bytes.hex(hs.qrProof(token)))
        assertEquals(v.s("qrSecret"), Bytes.hex(hs.qrSecret(token)))
        assertEquals("That code is for another computer.", (PairQr.check(v.s("qr"), "OTHER", hs.fingerprint) as PairQr.Result.Refused).why)
        assertTrue(PairQr.check(v.s("qr"), "MAC-1234", "0000000000000000") is PairQr.Result.Refused)
    }

    @Test fun sealedFramesMatchCryptoKitCombined() {
        val key = v.h("sessionKey")
        val sealed = LinkCrypto.seal(key, v.s("plain").toByteArray(), v.h("sealNonce"))
        assertEquals(v.s("sealed"), Bytes.hex(sealed))
        assertEquals(v.s("plain"), String(LinkCrypto.open(key, v.h("sealed"))!!))
        assertArrayEquals(v.h("frame"), LinkCrypto.open(key, v.h("sealedFrame")))
        // tampered, wrong key, plain JSON: not a box
        val bad = v.h("sealed").also { it[20] = (it[20].toInt() xor 1).toByte() }
        assertNull(LinkCrypto.open(key, bad))
        assertNull(LinkCrypto.open(ByteArray(32), v.h("sealed")))
        assertNull(LinkCrypto.open(key, "{\"t\":\"error\"}".toByteArray()))
        // a fresh random nonce round-trips
        assertEquals("hi", String(LinkCrypto.open(key, LinkCrypto.seal(key, "hi".toByteArray()))!!))
    }

    @Test fun badPublicKeyRefused() {
        assertFalse(P256Key.isValid(ByteArray(64)))
        assertFalse(P256Key.isValid(ByteArray(10)))
        assertTrue(P256Key.isValid(P256Key.generate().publicRaw))
    }
}

/** License keys: the Smoke test's vectors (Tools/license minted them), checked offline like License.swift / License.cs. */
class LicenseTest {
    private val v = resource("license-vectors.json")
    private val fam = v["family"]!!.jsonObject
    private val life = v["lifetime"]!!.jsonObject

    @Test fun familyKey() {
        val i = LicenseKey.decode(fam.s("key").lowercase().replace("-", " "), fam.s("publicKey"))!!
        assertEquals("family", i.plan); assertEquals(10, i.computers); assertEquals(5, i.people)
        assertEquals("af7482ecf4887620", i.id)
        assertEquals(LocalDate.parse("2026-01-10"), i.issued)
        assertEquals(LocalDate.parse("2027-01-10"), i.updatesUntil)
        assertTrue(LicenseKey.covers(i, LocalDate.of(2026, 6, 1), LocalDate.of(2030, 1, 1)))
        assertFalse(LicenseKey.covers(i, LocalDate.of(2027, 3, 1), LocalDate.of(2027, 3, 1)))
        val test = i.copy(plan = "test")
        assertFalse(LicenseKey.covers(test, LocalDate.of(2026, 1, 1), LocalDate.of(2027, 2, 1)))
        assertTrue(LicenseKey.covers(test, LocalDate.of(2099, 1, 1), LocalDate.of(2026, 6, 1)))
    }

    @Test fun tamperedOrForeignRefused() {
        assertNull(LicenseKey.decode(fam.s("key").replace("TRIAGE-AEBAUBIC", "TRIAGE-AEBAUBID"), fam.s("publicKey")))
        // signed by a throwaway key, so the shipped public key says no
        assertNull(LicenseKey.decode(fam.s("key")))
        assertEquals(v.s("shippedPublicKey"), LicenseKey.PUBLIC_KEY)
        assertNull(LicenseKey.decode("TRIAGE-NOPE"))
    }

    @Test fun lifetimeKey() {
        val i = LicenseKey.decode(life.s("key"), life.s("publicKey"))!!
        assertEquals("lifetime", i.plan); assertTrue(i.lifetime); assertEquals(42, i.founder)
        assertEquals(3, i.computers); assertEquals(1, i.people); assertNull(i.updatesUntil)
        assertTrue(LicenseKey.covers(i, LocalDate.of(2099, 1, 1), LocalDate.of(2099, 1, 1)))
        assertTrue(i.planName.contains("updates forever"))
    }

    @Test fun betaKey() {
        val beta = v["beta"]!!.jsonObject
        val i = LicenseKey.decode(beta.s("key").lowercase().replace("-", " "), beta.s("publicKey"))!!
        assertEquals("beta", i.plan); assertTrue(i.beta); assertTrue(i.expires)
        assertEquals(3, i.computers); assertEquals(1, i.people); assertEquals("32755137d13cdca8", i.id)
        assertEquals(LocalDate.parse("2026-12-07"), i.issued)
        assertEquals(LocalDate.parse("2027-03-31"), i.updatesUntil)
        assertEquals("Triage Beta", i.planName)
        // Pro until the beta ends, whatever the build; free after
        assertTrue(LicenseKey.covers(i, LocalDate.of(2099, 1, 1), LocalDate.of(2027, 3, 31)))
        assertFalse(LicenseKey.covers(i, LocalDate.of(2026, 1, 1), LocalDate.of(2027, 4, 2)))
        // a plan nobody knows, or beta in a version-1 key, is refused even with a good signature
        assertNull(LicenseKey.decode(beta.s("unknownPlan"), beta.s("publicKey")))
        assertNull(LicenseKey.decode(beta.s("betaInV1"), beta.s("publicKey")))
        assertNull(LicenseKey.decode(beta.s("key")))
        assertTrue(com.alenlvovich.triage.core.pro.LicenseInfo.BETA_ENDED_LINE.contains("\$5 once"))
    }

    @Test fun activationLinks() {
        val k = fam.s("key")
        assertEquals(k, LicenseKey.fromLink("https://triage.fyi/activate#$k"))
        assertEquals(k, LicenseKey.fromLink("https://triage.alenlvovich.com/activate#$k"))
        assertEquals(k, LicenseKey.fromLink("triage://license?key=$k"))
        assertNull(LicenseKey.fromLink("https://triage.fyi/buy"))
        assertNull(LicenseKey.fromLink("triage://pair?t=abc"))
    }

    @Test fun refusalNamesTheFeature() {
        assertEquals("Remote screen", featureFromRefusal("Part of Triage Pro: Remote screen. Unlock it on this Mac (Settings › License) or buy Pro on the iPhone."))
        assertNull(featureFromRefusal("No such file"))
    }
}

class WireTest {
    @Test fun lengthFramer() {
        val a = "hello".toByteArray(); val b = ByteArray(300) { it.toByte() }
        val buf = LengthFramer.frame(a) + LengthFramer.frame(b) + byteArrayOf(0, 0, 1)
        val (msgs, used) = LengthFramer.parse(buf)
        assertEquals(2, msgs.size); assertArrayEquals(a, msgs[0]); assertArrayEquals(b, msgs[1]); assertEquals(4 + 5 + 4 + 300, used)
        assertEquals(listOf(0, 0, 0, 5), LengthFramer.frame(a).take(4).map { it.toInt() })
    }

    @Test fun endpoints() {
        assertEquals("ws://192.168.1.20:52384/", Endpoints.url("192.168.1.20", false))
        assertEquals("ws://host:9000/", Endpoints.url(" host:9000 ", false))
        assertEquals("wss://[2600::1]:443/", Endpoints.url("[2600::1]:443", true))
        assertEquals("ws://[fe80::1:2]:52384/", Endpoints.url("fe80::1:2", false))
    }

    private class Net(override val onWiFi: Boolean, override val vpn: Boolean) : NetState

    @Test fun planOrder() {
        val card = Card(id = "M", name = "Studio", lan = listOf("10.0.0.2", "10.0.0.3", "10.0.0.4"), publicHost = "1.2.3.4", publicPort = 52385,
            tcpPort = 52384, tls = true, v6 = listOf("2600::9"))
        val found = Found("Studio", "10.0.0.2", 52384, "mac")
        // Link.swift's order: Wi-Fi, QUIC, the TCP door, IPv6, QUIC again, then the knock (here through the relay)
        val home = MacLink.plan(card, listOf(found), Net(onWiFi = true, vpn = false), knock = true)
        assertEquals(listOf("Wi-Fi", "Wi-Fi", "Wi-Fi", "Internet (QUIC)", "Internet (secure door)", "Internet (IPv6)", "Internet (QUIC)", "Internet (relay knock)"),
            home.map { it.label })
        assertTrue(home[0] is Route.Lan)
        assertEquals(Route.Quic("1.2.3.4", 52385), home[3])
        // with a VPN on: every internet way in around the VPN first (not the knock), then all of them through it
        val away = MacLink.plan(card, emptyList(), Net(onWiFi = false, vpn = true))
        val ways = listOf("Internet (QUIC)", "Internet (secure door)", "Internet (secure door, HTTPS port)", "Internet (IPv6)", "Internet (QUIC)")
        assertEquals(ways.map { "$it · around the VPN" } + ways, away.map { it.label })
        assertEquals("1.2.3.4:443", ((away[2] as Route.AroundVpn).inner as Route.Secure).host)
        assertEquals("[2600::9]:52384", (away[8] as Route.Address).host)
        // no UDP door in the card: no QUIC
        assertTrue(MacLink.plan(card.copy(publicPort = null), emptyList(), Net(onWiFi = false, vpn = false)).none { it is Route.Quic })
    }

    @Test fun introducerRoute() {
        // a PC whose router opens no door: on cellular the introducer is the way in (no door, no iCloud, no forwarding)
        val tok = "0123456789abcdef0123456789abcdef"
        val pc = Card(id = "P", name = "Den PC", os = "windows", rv = tok, doors = "QUIC off · router UDP none · router TCP none")
        val away = MacLink.plan(pc, emptyList(), Net(onWiFi = false, vpn = false))
        assertEquals(listOf("Internet (introduced)"), away.map { it.label })
        assertEquals(tok, (away[0] as Route.Introduce).card.rv)
        // with a door too: after the direct ways, before IPv6 and the relay knock; and never "around the VPN" (it picks its own network)
        val both = MacLink.plan(pc.copy(publicHost = "1.2.3.4", publicPort = 52385, v6 = listOf("2600::9")), emptyList(), Net(onWiFi = false, vpn = false), knock = true)
        assertEquals(listOf("Internet (QUIC)", "Internet (IPv6, introduced)", "Internet (introduced)", "Internet (IPv6)", "Internet (QUIC)", "Internet (relay knock)"), both.map { it.label })
        assertTrue(MacLink.plan(pc, emptyList(), Net(onWiFi = false, vpn = true)).none { it is Route.AroundVpn && it.inner is Route.Introduce })
        // the card keeps only a real token, and no token means no introduced route
        val parsed = Cards.parse(listOf(kotlinx.serialization.json.buildJsonObject {
            put("id", kotlinx.serialization.json.JsonPrimitive("P")); put("name", kotlinx.serialization.json.JsonPrimitive("Den PC"))
            put("rv", kotlinx.serialization.json.JsonPrimitive("not-a-token"))
        }))
        assertEquals(null, parsed[0].rv)
        assertTrue(MacLink.plan(parsed[0], emptyList(), Net(onWiFi = false, vpn = false)).none { it is Route.Introduce })
    }

    @Test fun modelsDecode() {
        val v = WireJson.parseToJsonElement("""{"t":1,"bpm":88.5,"cpu":12,"memUsed":8,"memTotal":16,"diskFree":1,"diskTotal":4,"newField":[1],"battery":{"percent":50,"charging":true,"onAC":true}}""")
            .decodeOrNull<Vitals>()!!
        assertEquals(88.5, v.bpm, 0.0); assertEquals(0.5, v.memFraction, 0.0); assertTrue(v.battery!!.charging)
        val g = WireJson.parseToJsonElement("""{"todayTotal":0,"today":[],"week":[],"heart":[],"heartAvg":0,"heartPeak":0,"hungry":[{"name":"VitalOS","share":0.2}]}""")
            .decodeOrNull<Glance>()!!
        assertEquals("Triage", g.hungry[0].name)
        val a = args("path" to "/x", "offset" to 4, "deep" to listOf("a"), "none" to null)
        assertEquals("""{"path":"/x","offset":4,"deep":["a"],"none":null}""", a.toString())
        assertEquals(4, a["offset"]!!.jsonPrimitive.int)
    }

    @Test fun giveUpLeavesTimeForEveryWay() {
        // six ways in (QUIC, IPv6-introduced, introduced, IPv6 x2, relay knock) all get their try
        assertTrue(MacLink.budgetFor(6) >= 6 * 5)
        assertEquals(60, MacLink.budgetFor(20))
    }

    @Test fun connectionLogKeepsTheNewestAndSpotsTrouble() {
        val mem = mutableMapOf<String, String?>()
        val prefs = object : com.alenlvovich.triage.core.store.Prefs {
            override fun string(key: String) = mem[key]
            override fun put(key: String, value: String?) { mem[key] = value }
        }
        val log = com.alenlvovich.triage.core.link.ConnLog.of(prefs)
        log.clear()
        log.add("Lich", "Internet (IPv6, introduced): No answer in 5 s")
        log.add("Lich", "Connected over Internet (relay knock) (phone on cellular)")
        assertEquals("Connected over Internet (relay knock) (phone on cellular)", log.all.value.first().text)
        assertTrue(log.all.value.last().trouble)
        assertFalse(log.all.value.first().trouble)
        repeat(400) { log.add("Lich", "line $it") }
        assertEquals(com.alenlvovich.triage.core.link.ConnLog.MAX, log.all.value.size)
        log.clear()
        assertTrue(log.all.value.isEmpty())
    }

    @Test fun connectionWordsArePlain() {
        val w = com.alenlvovich.triage.core.link.ConnWords
        for (s in listOf("Trying a fast internet link (QUIC) to 1.2.3.4", "Asking Triage's introducer to knock on the computer's door",
            "Asking Triage's introducer to open the computer's IPv6 door", "Asking the computer through the Triage relay to open a door", "Something new"))
            for (bad in listOf("QUIC", "door", "knock", "introducer", "relay", "IPv6", "1.2.3.4")) assertEquals("$s says $bad", false, bad in w.step(s, "Lich"))
        assertEquals("Looking for Lich on this Wi-Fi", w.step("Looking on this Wi-Fi", "Lich"))
        assertEquals("Connected over the internet", w.log("Connected over Internet (QUIC)"))
        assertEquals("No answer over the internet", w.log("Internet (QUIC): No answer from 1.2.3.4"))
        assertEquals("No answer on this Wi-Fi", w.log("Wi-Fi door at 10.0.0.2:52385 didn't answer"))
        assertEquals("Disconnected", w.log("Disconnected"))
    }

    @Test fun appLockAsksAfterAMinuteAway() {
        assertEquals(false, AppLock.shouldLock(false, null))
        assertEquals(true, AppLock.shouldLock(true, null))
        assertEquals(false, AppLock.shouldLock(true, 5_000))
        assertEquals(true, AppLock.shouldLock(true, 60_000))
        assertEquals(true, AppLock.shouldLock(true, -1))
    }

    @Test fun memoryIsCountedTheWayTheMakerDoes() {
        assertEquals("16 GB", com.alenlvovich.triage.core.models.Fmt.mem(16.0 * 1024 * 1024 * 1024))
        assertEquals("512 MB", com.alenlvovich.triage.core.models.Fmt.mem(512.0 * 1024 * 1024))
    }
}
