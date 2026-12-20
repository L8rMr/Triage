import CryptoKit
import Foundation

/// Pairing with a typed code, as a PAKE (CPace on X25519, Elligator 2 map). The 6-digit code never crosses the wire,
/// not even as a hash or a proof: someone in the middle gets one guess per try, never a way to test codes offline.
/// The same steps, byte for byte, as the PC (Cpace.cs) and Android (Cpace.kt); the field math is in Field25519.swift.
enum Cpace {
    /// The point both sides derive from the code and this connection.
    static func generator(code: String, sid: Data) -> Data {
        let c = Data(code.utf8)
        let h = SHA512.hash(data: Data("Triage-CPace255".utf8) + Data([UInt8(truncatingIfNeeded: c.count)]) + c + sid)
        return Data(Field25519.map(Fe(bytes: Array(h.prefix(32)))))
    }

    /// k · u on Curve25519 (nil for a low-order point: CryptoKit refuses an all-zero result).
    static func x25519(_ k: Data, _ u: Data) -> Data? {
        guard k.count == 32, u.count == 32,
              let priv = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: k),
              let pub = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: u),
              let s = try? priv.sharedSecretFromKeyAgreement(with: pub) else { return nil }
        let out = s.withUnsafeBytes { Data($0) }
        return out.allSatisfy { $0 == 0 } ? nil : out
    }

    static func isk(sid: Data, yPhone: Data, yPc: Data, k: Data) -> Data {
        Data(SHA256.hash(data: Data("Triage-CPace-ISK".utf8) + sid + yPhone + yPc + k))
    }

    static func tag(_ isk: Data, _ who: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(who.utf8), using: SymmetricKey(data: isk)))
    }

    /// One side of an exchange: a fresh scalar, and our share Y = y·G.
    struct Side {
        private let y: Data
        let share: Data
        init?(generator: Data, scalar: Data? = nil) {
            y = scalar ?? Curve25519.KeyAgreement.PrivateKey().rawRepresentation
            guard let s = Cpace.x25519(y, generator) else { return nil }
            share = s
        }
        func shared(_ peer: Data) -> Data? { Cpace.x25519(y, peer) }
    }
}

extension Cpace {
    /// `Triage --cpace-check` (CI): the field math, then a whole exchange against the shared vectors. Exit code = failures.
    static func selfCheck() -> Int32 {
        var failures = Field25519.selfCheck()
        func h(_ s: String) -> Data { Data(Field25519.unhex(s)) }
        func check(_ ok: Bool, _ what: String) { print("cpace \(what): \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        let sid = h("4b2736d71c7fcbc6e3b59c784e3ce320e40dc3f0ef78ef57d56ba6a6f069f7c8")
        let g = generator(code: "482913", sid: sid)
        check(g == h("d38d09fef888a536dbb9966f2c984fff576e63d58af676957681dd5ef8b31648"), "generator")
        guard let phone = Side(generator: g, scalar: h("d1a3630a3b300928fb5715966bcebc55f528fad018aee883edfdc31d743af86b")),
              let pc = Side(generator: g, scalar: h("63d68c761ab3c64ca65f924465f2d7f016276ab8477aa75e3e07816f2dda2b5e")),
              let k = phone.shared(pc.share) else { check(false, "exchange"); return failures }
        check(phone.share == h("2d9d9d2cc0ea34db79fc975b541abcdad57ae23ad2d69c026b5365a4c418612a"), "phone share")
        check(pc.share == h("7502e048cff7320f3ad1457ae0059024716c8feabf6b4eca121357ea61af8c12"), "PC share")
        check(k == h("8c62408956402c82c751fa06cdb5e6ad2e6c783f78e07694b045d1a6f90f3f47") && pc.shared(phone.share) == k, "shared key")
        let i = isk(sid: sid, yPhone: phone.share, yPc: pc.share, k: k)
        check(i == h("caa0faa362125f0da99ec17007028a0eeef8a4a6be2cb439d25c0e161b3be556"), "session key")
        check(tag(i, "pc") == h("216e5417feadc4219f50e69e79476d3d1afec52947ac13cefa2e6cac3c30c665"), "PC tag")
        check(tag(i, "phone") == h("c86d7af8f4ec09c53d2d9401926e3bd60ad1b4c4772c4ed0b241237815a11a89"), "phone tag")
        check(x25519(phone.share, Data(count: 32)) == nil, "low-order point refused")
        return failures
    }
}
