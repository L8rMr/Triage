import Foundation
import CryptoKit

/// Keys for answering a Windows PC's approval and sign-in prompts from this phone.
///
/// The PC's prompt helper runs as the system and trusts nothing else on the PC, so this phone seals every click and
/// key meant for a prompt with a key only it and the helper know. The helper shows that key once, as a QR code on a
/// screen of its own; this phone scans it (triage://pair-prompt?pc=…&kid=…&k=…). The Triage app on the PC only passes
/// the sealed batches along.
enum PromptKeys {
    private static let aad = Data("triage-prompt-v1".utf8)

    private struct Entry: Codable { let kid: String; let k: String }

    private static func account(_ pc: String) -> String { "prompt:" + pc }

    static func has(_ pc: String) -> Bool { Keychain.get(account(pc)) != nil }

    /// A scanned code. Returns the PC's id, or nil when it isn't one of these.
    @discardableResult
    static func take(_ code: String) -> String? {
        guard code.hasPrefix("triage://pair-prompt"), let c = URLComponents(string: code) else { return nil }
        func q(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        guard let pc = q("pc"), let kid = q("kid"), let k = q("k"), bytes(kid)?.count == 8, bytes(k)?.count == 32,
              let d = try? JSONEncoder().encode(Entry(kid: kid, k: k)) else { return nil }
        Keychain.set(d, for: account(pc))
        return pc
    }

    static func forget(_ pc: String) { Keychain.delete(account(pc)) }

    /// The events, sealed for the PC's helper: base64 of key id (8) · nonce (12) · ciphertext · tag (16).
    static func seal(_ events: [[String: Any]], for pc: String) -> String? {
        guard let d = Keychain.get(account(pc)), let e = try? JSONDecoder().decode(Entry.self, from: d),
              let kid = bytes(e.kid), let k = bytes(e.k) else { return nil }
        let body: [String: Any] = ["c": nextCounter(), "t": Int(Date().timeIntervalSince1970), "ev": events]
        guard let plain = try? JSONSerialization.data(withJSONObject: body),
              let box = try? AES.GCM.seal(plain, using: SymmetricKey(data: k), authenticating: aad),
              let combined = box.combined else { return nil }
        return (kid + combined).base64EncodedString()
    }

    /// Always rising, even across restarts: the helper turns away anything it has seen before.
    private static func nextCounter() -> Int64 {
        let d = UserDefaults.standard
        let next = max(Int64(d.integer(forKey: "prompt.counter")) + 1, Int64(Date().timeIntervalSince1970 * 1000))
        d.set(next, forKey: "prompt.counter")
        return next
    }

    private static func bytes(_ b64url: String) -> Data? {
        var s = b64url.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s)
    }
}
