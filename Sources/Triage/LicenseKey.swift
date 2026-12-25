import Foundation
import CryptoKit

// MARK: - License keys, checked offline (shared by the Mac and iPhone apps)
//
// Same bytes as Tools/license/worker/src/license.js and Windows/Triage.Core/Core/License.cs.

struct LicenseInfo: Equatable {
    let plan: String          // pro, family, appstore, test (a 14-day key from a sandbox purchase), lifetime (Founder's), beta
    let computers: Int
    let people: Int
    let issued: Date
    let updatesUntil: Date
    let id: String            // 8 bytes of a hash of the buyer's email, hex
    /// Founder's Lifetime only: which of the first 1,000 (the last 2 bytes of the id).
    var founder: Int? = nil

    /// Founder's Lifetime: every update forever (its updates-until is "never").
    var lifetime: Bool { plan == "lifetime" }
    /// Pro or Family with updates-until "never" (0xFFFF days, the year 2203): a gift key from Triage, outside the
    /// 1,000 founder numbers. Older builds read it as Pro with updates until 2203, which is the same thing.
    var gift: Bool { !lifetime && !expires && Calendar(identifier: .gregorian).component(.year, from: updatesUntil) >= 2200 }
    /// A free beta-tester key: Pro until the beta ends (updatesUntil holds that day), whatever the build, then free.
    var beta: Bool { plan == "beta" }
    /// Keys that stop on a date rather than covering builds up to one: beta keys and sandbox test keys.
    var expires: Bool { beta || plan == "test" }
    /// For keys that expire: still on at `now` (through the whole of the last day).
    func active(now: Date = Date()) -> Bool { !expires || now <= updatesUntil.addingTimeInterval(86400) }
    var planName: String { (plan == "family" ? "Triage Family" : lifetime ? "Founder's Lifetime · updates forever" : beta ? "Triage Beta" : "Full version") + (gift ? " · updates forever" : "") }
    var updatesLine: String {
        lifetime || gift ? "Updates forever, including future major versions."
            : beta ? "Full version until \(updatesUntil.formatted(date: .long, time: .omitted)), then Triage keeps going on the free plan. Thank you for testing."
            : "Updates until \(updatesUntil.formatted(date: .long, time: .omitted)). After that Triage keeps working as it is."
    }
    /// After a beta: the thank-you (and the 40% off Founder's Lifetime) the apps show once a beta key runs out.
    static let betaEndedTitle = "Beta ended — thanks!"
    static let betaEndedLine = "Your beta key ran out, so Triage is on the free plan now. Thank you for testing. Keep the full version for $5 once: every update, forever."
    static let betaOfferURL = URL(string: "https://triage.fyi/beta/thanks/")!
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
        // version 1 for every plan but beta (6), which is version 2; a plan byte we don't know is no key at all
        guard s.count == 128, let b = unbase32(s), b.count == 80, (1...6).contains(b[1]), b[0] == (b[1] == 6 ? 2 : 1),
              let raw = Data(base64Encoded: publicKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              key.isValidSignature(Data(b[16..<80]), for: Data(b[0..<16])) else { return nil }
        let day: (Int) -> Date = { epoch.addingTimeInterval(Double(Int(b[$0]) << 8 | Int(b[$0 + 1])) * 86400) }
        guard let plan = [1: "pro", 2: "family", 3: "appstore", 4: "test", 5: "lifetime", 6: "beta"][Int(b[1])] else { return nil }
        return LicenseInfo(plan: plan, computers: Int(b[2]), people: Int(b[3]), issued: day(4),
                           updatesUntil: plan == "lifetime" ? .distantFuture : day(6),
                           id: b[8..<16].map { String(format: "%02x", $0) }.joined(),
                           founder: plan == "lifetime" ? Int(b[14]) << 8 | Int(b[15]) : nil)
    }

    /// `--license-check` (CI): the beta key vector (Windows/Triage.Smoke and Android LicenseTest check the same one),
    /// its end date, and that unknown plans and mismatched versions are refused. Covers the iPhone too: it shares this file.
    static func selfCheck() -> Int32 {
        var failures: Int32 = 0
        func check(_ ok: Bool, _ what: String) { print("license: \(what) \(ok ? "ok" : "FAIL")"); if !ok { failures += 1 } }
        // minted by Tools/license/worker/src/license.js with a throwaway pair (private half discarded)
        let pub = "IMO2lSwJ12ajBUtineP+k7dzykntddOb820vnBbdLLo="
        let beta = "TRIAGE-AIDAGAIE-F4CKCMTV-KE35CPG4-VBAMYS4A-QBRBAZGD-5LOID7ZF-PZNTCPFU-6ZIA5VBL-VGATBPOR-LWVLIXZO-FWF333QA-DYFADC4Y-AE2UGF7N-CKFMLIVV-QN3BRD7K-UZRMDJQH"
        let unknownPlan = "TRIAGE-AEEQGAIE-F4CKCMTV-KE35CPG4-VDC3LGLJ-C6RMNJ7B-M2DKOW6Q-YZGAOOKG-MJFE72J6-VV5Y2TBT-NZMQ7CCF-CAVR7PQX-E2FJPIVW-6NQR32RW-AQ6374FB-FDN4Y2U2-YMG3XVAO"
        let betaV1 = "TRIAGE-AEDAGAIE-F4CKCMTV-KE35CPG4-VAQYI4SM-TOCUG6IQ-LDSYHUQP-U37IXUHB-GXEHVTMT-PHPRHWST-BJPQNABP-DAL6OBRL-F2YDALBM-DHSBE6IG-GEFLYTK6-HMHVKJOK-QPGH32YL"
        let day: (String) -> Date = { ISO8601DateFormatter().date(from: $0 + "T00:00:00Z")! }
        let i = decode(beta, publicKey: pub)
        check(i?.plan == "beta" && i?.beta == true && i?.expires == true, "the beta vector decodes as beta")
        check(i?.computers == 3 && i?.people == 1 && i?.id == "32755137d13cdca8", "Pro's seats and the id")
        check(i?.issued == day("2026-12-07") && i?.updatesUntil == day("2027-03-31"), "issued 2026-12-07, ends 2027-03-31")
        check(i?.active(now: day("2027-03-31").addingTimeInterval(23 * 3600)) == true, "on through its last day")
        check(i?.active(now: day("2027-04-02")) == false, "off after it")
        check(i?.planName == "Triage Beta", "named Triage Beta")
        check(decode(beta.lowercased().replacingOccurrences(of: "-", with: " "), publicKey: pub) == i, "forgiving input")
        check(decode(unknownPlan, publicKey: pub) == nil, "an unknown plan is refused")
        check(decode(betaV1, publicKey: pub) == nil, "a beta plan in a version-1 key is refused")
        check(decode(beta, publicKey: publicKey) == nil, "the vector fails against the shipped public key")
        check(decode(String(beta.dropLast()) + (beta.last == "A" ? "B" : "A"), publicKey: pub) == nil, "a tampered key is refused")
        return failures == 0 ? 0 : 1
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
