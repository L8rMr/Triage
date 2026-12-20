import Foundation

/// Arithmetic mod p = 2^255 − 19, just enough for the Elligator 2 map that pairing with a typed code needs (Cpace.swift).
/// Four 64-bit limbs, little-endian; values stay below 2^256 and are reduced fully only when compared or written out.
/// No CryptoKit here, so CI checks it on Linux against the same vectors as the PC and Android (`Field25519.selfCheck`).
struct Fe: Equatable {
    var l: (UInt64, UInt64, UInt64, UInt64)

    static func == (a: Fe, b: Fe) -> Bool {
        let x = a.canonical.l, y = b.canonical.l
        return x.0 == y.0 && x.1 == y.1 && x.2 == y.2 && x.3 == y.3
    }

    init(_ a: UInt64, _ b: UInt64 = 0, _ c: UInt64 = 0, _ d: UInt64 = 0) { l = (a, b, c, d) }

    /// 32 bytes, little-endian, top bit ignored.
    init(bytes: [UInt8]) {
        precondition(bytes.count == 32)
        func w(_ i: Int) -> UInt64 { (0..<8).reduce(UInt64(0)) { $0 | UInt64(bytes[i * 8 + $1]) << (8 * UInt64($1)) } }
        l = (w(0), w(1), w(2), w(3) & 0x7FFF_FFFF_FFFF_FFFF)
    }

    var bytes: [UInt8] {
        let c = canonical.l
        return [c.0, c.1, c.2, c.3].flatMap { v in (0..<8).map { UInt8(truncatingIfNeeded: v >> (8 * UInt64($0))) } }
    }

    static let p = Fe(0xFFFF_FFFF_FFFF_FFED, .max, .max, 0x7FFF_FFFF_FFFF_FFFF)
    static let zero = Fe(0), one = Fe(1)

    private var limbs: [UInt64] { [l.0, l.1, l.2, l.3] }
    private init(_ a: [UInt64]) { l = (a[0], a[1], a[2], a[3]) }

    /// Fully reduced (0 ≤ x < p).
    var canonical: Fe {
        var x = limbs
        let p = Fe.p.limbs
        for _ in 0..<3 {
            // x ≥ p ? x − p : x
            var d = [UInt64](repeating: 0, count: 4), borrow: UInt64 = 0
            for i in 0..<4 {
                let (s1, b1) = x[i].subtractingReportingOverflow(p[i])
                let (s2, b2) = s1.subtractingReportingOverflow(borrow)
                d[i] = s2; borrow = (b1 ? 1 : 0) + (b2 ? 1 : 0)
            }
            if borrow == 0 { x = d }
        }
        return Fe(x)
    }

    var isZero: Bool { self == .zero }

    /// Adds `c · 38` (c · 2^256 ≡ 38c) until nothing carries out.
    private static func fold(_ x: inout [UInt64], _ carry: UInt64) {
        var c = carry
        while c != 0 {
            let (h, lo) = c.multipliedFullWidth(by: 38)
            var add = lo, next = h
            for i in 0..<4 {
                let (s, o) = x[i].addingReportingOverflow(add)
                x[i] = s
                add = o ? 1 : 0
                if add == 0 { break }
            }
            next &+= add
            c = next
        }
    }

    static func + (a: Fe, b: Fe) -> Fe {
        var x = a.limbs; let y = b.limbs
        var c: UInt64 = 0
        for i in 0..<4 {
            let (s1, o1) = x[i].addingReportingOverflow(y[i])
            let (s2, o2) = s1.addingReportingOverflow(c)
            x[i] = s2; c = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        fold(&x, c)
        return Fe(x)
    }

    /// −a as 2p − a (a reduced first, so nothing borrows).
    static prefix func - (a: Fe) -> Fe {
        let y = a.canonical.limbs
        let twoP: [UInt64] = [0xFFFF_FFFF_FFFF_FFDA, .max, .max, .max]
        var d = [UInt64](repeating: 0, count: 4), borrow: UInt64 = 0
        for i in 0..<4 {
            let (s1, b1) = twoP[i].subtractingReportingOverflow(y[i])
            let (s2, b2) = s1.subtractingReportingOverflow(borrow)
            d[i] = s2; borrow = (b1 ? 1 : 0) + (b2 ? 1 : 0)
        }
        return Fe(d)
    }

    static func - (a: Fe, b: Fe) -> Fe { a + (-b) }

    static func * (a: Fe, b: Fe) -> Fe {
        let x = a.limbs, y = b.limbs
        var t = [UInt64](repeating: 0, count: 8)
        for i in 0..<4 {
            var carry: UInt64 = 0
            for j in 0..<4 {
                let (h, lo) = x[i].multipliedFullWidth(by: y[j])
                let (s1, o1) = t[i + j].addingReportingOverflow(lo)
                let (s2, o2) = s1.addingReportingOverflow(carry)
                t[i + j] = s2
                carry = h &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0)
            }
            t[i + 4] = carry
        }
        // t = lo + hi · 2^256 ≡ lo + 38 · hi
        var r = [UInt64](repeating: 0, count: 4)
        var c: UInt64 = 0
        for i in 0..<4 {
            let (h, lo) = t[i + 4].multipliedFullWidth(by: 38)
            let (s1, o1) = t[i].addingReportingOverflow(lo)
            let (s2, o2) = s1.addingReportingOverflow(c)
            r[i] = s2
            c = h &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0)
        }
        fold(&r, c)
        return Fe(r)
    }

    /// a^e, e as four little-endian limbs.
    func pow(_ e: [UInt64]) -> Fe {
        var r = Fe.one
        for i in stride(from: 3, through: 0, by: -1) {
            for bit in stride(from: 63, through: 0, by: -1) {
                r = r * r
                if (e[i] >> UInt64(bit)) & 1 == 1 { r = r * self }
            }
        }
        return r
    }

    /// 1/a (0 for 0).
    var inverse: Fe { pow([0xFFFF_FFFF_FFFF_FFEB, .max, .max, 0x7FFF_FFFF_FFFF_FFFF]) }
    /// a square (or zero) mod p.
    var isSquare: Bool {
        let e = pow([0xFFFF_FFFF_FFFF_FFF6, .max, .max, 0x3FFF_FFFF_FFFF_FFFF])
        return e == .zero || e == .one
    }
}

enum Field25519 {
    static let A = Fe(486662)

    /// Elligator 2 for Curve25519 (RFC 9380 §6.7.1, Z = 2): a field element to a point's u-coordinate (32 bytes).
    static func map(_ r: Fe) -> [UInt8] {
        let d = Fe.one + Fe(2) * r * r
        var x1 = -A * d.inverse
        if x1.isZero { x1 = -A }
        let gx1 = x1 * x1 * x1 + A * x1 * x1 + x1
        return (gx1.isSquare ? x1 : -x1 - A).bytes
    }

    static func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
    static func unhex(_ s: String) -> [UInt8] {
        let c = Array(s.utf8)
        return stride(from: 0, to: c.count, by: 2).map { UInt8(String(decoding: c[$0..<$0 + 2], as: UTF8.self), radix: 16)! }
    }

    /// The shared vectors (r → u), the same ones the PC's smoke test and Android's CpaceTest use. Exit code: failures.
    static func selfCheck() -> Int32 {
        let vectors = [
            ("bfc343b558d7a521cbd91056cc2490c6bf2faaf972f996026bddf724a6459447", "d38d09fef888a536dbb9966f2c984fff576e63d58af676957681dd5ef8b31648"),
            ("4b2e555eaec099db8bba2ba5290f831123b5b3124ae7165829d2815437421021", "d4e5d191231cf25f79b8a0c969234a37d0e482276f3245dd8700bad755739f5c"),
            ("d1fc88ddf61c2bb7715102070bb6f48a24e5934b01d00a0c725e2ef04992642b", "f84f3a8b22980ee0c2ab46f84444bdb404b64576771d29682923739fb425fa05"),
            ("acf5384675b17b59eb9f04b1c59947c71ed840f52e6746faf7af574f92bbbe25", "c50ec4154c0650850eb2253f9161fb6419d909e7cb5db8acded3058119861674"),
            ("0100000000000000000000000000000000000000000000000000000000000000", "9cdb525555555555555555555555555555555555555555555555555555555555"),
            ("ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f", "9cdb525555555555555555555555555555555555555555555555555555555555"),
        ]
        var failures: Int32 = 0
        for (r, u) in vectors {
            let got = hex(map(Fe(bytes: unhex(r))))
            let ok = got == u
            print("cpace map \(r.prefix(8))…: \(ok ? "ok" : "FAIL (\(got))")")
            if !ok { failures += 1 }
        }
        return failures
    }
}
