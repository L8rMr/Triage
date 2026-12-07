import Foundation
import CryptoKit

// MARK: - License keys, checked offline (shared by the Mac and iPhone apps)
//
// Same bytes as Tools/license/worker/src/license.js and Windows/Triage.Core/Core/License.cs.

struct LicenseInfo: Equatable {
    let plan: String          // pro, family, appstore, test (a 14-day key from a sandbox purchase), lifetime (Founder's)
    let computers: Int
    let people: Int
    let issued: Date
    let updatesUntil: Date
    let id: String            // 8 bytes of a hash of the buyer's email, hex
    /// Founder's Lifetime only: which of the first 1,000 (the last 2 bytes of the id).
    var founder: Int? = nil

    /// Founder's Lifetime: every update forever (its updates-until is "never").
    var lifetime: Bool { plan == "lifetime" }
    var planName: String { plan == "family" ? "Triage Family" : lifetime ? "Founder's Lifetime · updates forever" : "Triage Pro" }
    var updatesLine: String {
        lifetime ? "Updates forever, including future major versions."
            : "Updates until \(updatesUntil.formatted(date: .long, time: .omitted)). After that Triage keeps working as it is."
    }
    var seats: String {
        plan == "family" ? "\(people) people, up to \(computers) computers, every phone"
            : "You, on up to \(computers) computers (any mix of Mac and PC), plus all your phones"
    }
}

enum LicenseKey {
    static let publicKey = "jdz3zwb+GNU3/QZyyLTmIVxKplgqu/tNq+F7UjQXWD8=" // LICENSE_PUBLIC_KEY (Tools/license/keygen.mjs --write)
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
    private static let epoch = Date(timeIntervalSince1970: 1_704_067_200)   // 2024-01-01 UTC

    /// Forgiving: any case, spaces or dashes, with or without "TRIAGE-", and 0/1/8 typed for O/I/B.
    static func decode(_ text: String, publicKey: String = publicKey) -> LicenseInfo? {
        var s = String(String.UnicodeScalarView(text.uppercased().unicodeScalars.filter { (65...90).contains($0.value) || (48...57).contains($0.value) }))
        s = s.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "1", with: "I").replacingOccurrences(of: "8", with: "B")
        if s.count == 134 && s.hasPrefix("TRIAGE") { s.removeFirst(6) }
        guard s.count == 128, let b = unbase32(s), b.count == 80, b[0] == 1,
              let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(Data(b[16..<80]), for: Data(b[0..<16])) else { return nil }
        let day: (Int) -> Date = { epoch.addingTimeInterval(Double(Int(b[$0]) << 8 | Int(b[$0 + 1])) * 86400) }
        let plan = [1: "pro", 2: "family", 3: "appstore", 4: "test", 5: "lifetime"][Int(b[1])] ?? "pro"
        return LicenseInfo(plan: plan, computers: Int(b[2]), people: Int(b[3]), issued: day(4),
                           updatesUntil: plan == "lifetime" ? .distantFuture : day(6),
                           id: b[8..<16].map { String(format: "%02x", $0) }.joined(),
                           founder: plan == "lifetime" ? Int(b[14]) << 8 | Int(b[15]) : nil)
    }

    private static func unbase32(_ s: String) -> [UInt8]? {
        var out: [UInt8] = [], bits = 0, value = 0
        for c in s {
            guard let i = alphabet.firstIndex(of: c) else { return nil }
            value = (value << 5 | i) & 0xFFFF; bits += 5
            if bits >= 8 { out.append(UInt8((value >> (bits - 8)) & 0xFF)); bits -= 8 }
        }
        return out
    }
}


// MARK: - One-tap unlock from the receipt email
//
// The email's button is https://triage.fyi/activate#TRIAGE-… (the key in the fragment, so no server
// ever logs it). That page opens triage://license?key=TRIAGE-…; on the iPhone the https link itself is a Universal Link.
// Either way the key is checked here, offline, exactly like one pasted in Settings › License.

enum LicenseLink {
    static let host = "triage.fyi"
    /// Hosts whose /activate links unlock: the site, and its old address (receipts sent before the move still point there).
    static let hosts: Set<String> = [host, "www." + host, "triage.alenlvovich.com", "www.triage.alenlvovich.com"]

    /// The key a link carries; "" for a license link with no key in it; nil when the URL isn't a license link at all
    /// (triage://pair, triage://home, a file…), so the caller handles it as before.
    static func key(from url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        let frag = url.fragment.map { $0.removingPercentEncoding ?? $0 }
        if scheme == "triage" {
            guard ["license", "activate", "unlock"].contains(url.host?.lowercased() ?? "") else { return nil }
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name.lowercased() == "key" }?.value
            return (q ?? frag ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if scheme == "https" || scheme == "http" {
            guard let h = url.host?.lowercased(), hosts.contains(h), url.path.lowercased().hasPrefix("/activate") else { return nil }
            return (frag ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    /// Why a link's key can't work, before the signature is even checked; nil when it's the right shape.
    static func shapeProblem(_ key: String) -> String? {
        let s = key.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if s.isEmpty { return "That link has no key in it. Copy the key from your receipt email and paste it in Settings › License." }
        let n = s.hasPrefix("TRIAGE") ? s.count - 6 : s.count
        if n < 128 { return "That link's key is cut short (some mail apps break long links). Copy the key from your receipt email and paste it in Settings › License." }
        if n > 128 { return "That link's key has extra characters on the end. Copy the key from your receipt email and paste it in Settings › License." }
        return nil
    }

    /// `--link-check` (CI): links parse the way the email, the website and the apps write them.
    static func selfCheck() -> Int32 {
        var failures: Int32 = 0
        func check(_ ok: Bool, _ what: String) { print("link: \(what) \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        // the smoke test's Family vector (Windows/Triage.Smoke), signed by a throwaway pair whose private half is gone
        let pub = "ZShWQu+93VVuTRuappLnIYEB9uhFU5pzfJO3mvr+d54="
        let k = "TRIAGE-AEBAUBIC-4QCFDL3U-QLWPJCDW-EAMVGOEL-57ERW4YJ-RTWUFC2M-GZXCWRMF-WXSABYWP-IV4I6FXF-V4YU2CID-NKTMO72C-ZCX4DBMG-LJQ5RBFZ-BTDTK2TV-TEZG52D7-6IPOUHQA"
        let email = URL(string: "https://triage.fyi/activate#" + k)!
        check(key(from: email) == k, "the email's https link")
        check(key(from: URL(string: "https://triage.fyi/activate/#" + k)!) == k, "with a trailing slash")
        check(key(from: URL(string: "https://triage.alenlvovich.com/activate#" + k)!) == k, "an email sent before the move (old host)")
        check(key(from: URL(string: "https://example.com/activate#" + k)!) == nil, "someone else's /activate isn't one")
        check(key(from: URL(string: "triage://license?key=" + k)!) == k, "the page's triage:// link")
        check(key(from: URL(string: "triage://license#" + k)!) == k, "triage:// with the key in the fragment")
        check(key(from: URL(string: "triage://license")!) == "", "a license link with no key")
        check(key(from: URL(string: "triage://pair?t=1&f=2&m=3")!) == nil, "pairing links aren't license links")
        check(key(from: URL(string: "triage://home")!) == nil, "the widget's link isn't one")
        check(key(from: URL(string: "https://example.com/activate#" + k)!) == nil, "another site's link isn't one")
        check(key(from: URL(fileURLWithPath: "/tmp/a.pdf")) == nil, "a file isn't one")
        check(key(from: email).flatMap { LicenseKey.decode($0, publicKey: pub) }?.plan == "family", "the link's key checks out offline")
        check(LicenseKey.decode(k, publicKey: LicenseKey.publicKey) == nil, "a test key fails against the shipped public key")
        check(shapeProblem(k) == nil, "a whole key is the right shape")
        check(shapeProblem(String(k.dropLast(20)))?.contains("cut short") == true, "a cut-off key says so")
        check(shapeProblem("")?.contains("no key") == true, "an empty one says so")
        return failures == 0 ? 0 : 1
    }
}
