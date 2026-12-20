package com.alenlvovich.triage.core

import com.alenlvovich.triage.core.crypto.Bytes
import com.alenlvovich.triage.core.crypto.Cpace
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The shared CPace vectors: the PC's smoke test and the Swift check use the same numbers. */
class CpaceTest {
    private val sid = Bytes.unhex("4b2736d71c7fcbc6e3b59c784e3ce320e40dc3f0ef78ef57d56ba6a6f069f7c8")
    private val ya = Bytes.unhex("d1a3630a3b300928fb5715966bcebc55f528fad018aee883edfdc31d743af86b")
    private val yb = Bytes.unhex("63d68c761ab3c64ca65f924465f2d7f016276ab8477aa75e3e07816f2dda2b5e")

    @Test fun generatorMatchesTheVectors() {
        assertEquals("d38d09fef888a536dbb9966f2c984fff576e63d58af676957681dd5ef8b31648", Bytes.hex(Cpace.generator("482913", sid)))
        assertEquals("d4e5d191231cf25f79b8a0c969234a37d0e482276f3245dd8700bad755739f5c", Bytes.hex(Cpace.generator("000000", sid)))
        assertEquals("f84f3a8b22980ee0c2ab46f84444bdb404b64576771d29682923739fb425fa05", Bytes.hex(Cpace.generator("111111", sid)))
        assertEquals("c50ec4154c0650850eb2253f9161fb6419d909e7cb5db8acded3058119861674", Bytes.hex(Cpace.generator("123456", sid)))
    }

    @Test fun exchangeMatchesTheVectors() {
        val g = Cpace.generator("482913", sid)
        val phone = Cpace.Side(g, ya); val pc = Cpace.Side(g, yb)
        assertEquals("2d9d9d2cc0ea34db79fc975b541abcdad57ae23ad2d69c026b5365a4c418612a", Bytes.hex(phone.share))
        assertEquals("7502e048cff7320f3ad1457ae0059024716c8feabf6b4eca121357ea61af8c12", Bytes.hex(pc.share))
        val k = phone.shared(pc.share)!!
        assertArrayEquals(k, pc.shared(phone.share))
        assertEquals("8c62408956402c82c751fa06cdb5e6ad2e6c783f78e07694b045d1a6f90f3f47", Bytes.hex(k))
        val isk = Cpace.isk(sid, phone.share, pc.share, k)
        assertEquals("caa0faa362125f0da99ec17007028a0eeef8a4a6be2cb439d25c0e161b3be556", Bytes.hex(isk))
        assertEquals("216e5417feadc4219f50e69e79476d3d1afec52947ac13cefa2e6cac3c30c665", Bytes.hex(Cpace.tag(isk, "pc")))
        assertEquals("c86d7af8f4ec09c53d2d9401926e3bd60ad1b4c4772c4ed0b241237815a11a89", Bytes.hex(Cpace.tag(isk, "phone")))
    }

    @Test fun wrongCodeDoesNotAgree() {
        val phone = Cpace.Side(Cpace.generator("482913", sid), ya)
        val pc = Cpace.Side(Cpace.generator("482914", sid), yb)
        assertEquals(false, phone.shared(pc.share).contentEquals(pc.shared(phone.share)))
    }

    @Test fun lowOrderPointIsRefused() {
        assertNull(Cpace.x25519(ya, ByteArray(32)))
    }
}
