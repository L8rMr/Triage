import Foundation
import CryptoKit

/// Keys for answering a Windows PC's approval and sign-in prompts from this phone.
///
/// The PC's prompt helper runs as the system and trusts nothing else on the PC, so this phone seals every click and
/// key meant for a prompt with a key only it and the helper know, and only shows pictures of the prompt that the
/// helper sealed with the same key. The helper shows that key once, as a QR code on a screen of its own; this phone
/// scans it (triage://pair-prompt?pc=…&hid=…&kid=…&k=…). The Triage app on the PC only passes sealed things along.
enum PromptKeys {
    private static let inputAAD = Data("triage-prompt-v1".utf8)
    private static let frameAAD = Data("triage-frame-v1".utf8)

    private struct Entry: Codable { let kid: String; let k: String; let hid: String? }

    enum Taken { case added(String), replaced(String), otherHelper(String), notACode }

    private static func account(_ pc: String) -> String { "prompt:" + pc }

    static func has(_ pc: String) -> Bool { Keychain.get(account(pc)) != nil }

    private static func entry(_ pc: String) -> Entry? {
        Keychain.get(account(pc)).flatMap { try? JSONDecoder().decode(Entry.self, from: $0) }
    }

    /// A scanned code. A code from a different helper for the same PC (a fake setup screen, or Triage reinstalled)
    /// never silently replaces the key: it needs `force`.
    static func take(_ code: String, force: Bool = false) -> Taken {
        guard code.hasPrefix("triage://pair-prompt"), let c = URLComponents(string: code) else { return .notACode }
        func q(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        guard let pc = q("pc"), let hid = q("hid"), let kid = q("kid"), let k = q("k"),
              bytes(kid)?.count == 8, bytes(k)?.count == 32 else { return .notACode }
        let old = entry(pc)
        if let old, old.hid != hid, !force { return .otherHelper(pc) }
        guard let d = try? JSONEncoder().encode(Entry(kid: kid, k: k, hid: hid)) else { return .notACode }
        Keychain.set(d, for: account(pc))
        return old == nil ? .added(pc) : .replaced(pc)
    }

    static func forget(_ pc: String) { Keychain.delete(account(pc)) }

    /// The events, sealed for the PC's helper: base64 of key id (8) · nonce (12) · ciphertext · tag (16).
    static func seal(_ events: [[String: Any]], for pc: String) -> String? {
        guard let e = entry(pc), let kid = bytes(e.kid), let k = bytes(e.k) else { return nil }
        let body: [String: Any] = ["c": nextCounter(), "t": Int(Date().timeIntervalSince1970), "ev": events]
        guard let plain = try? JSONSerialization.data(withJSONObject: body),
              let box = try? AES.GCM.seal(plain, using: SymmetricKey(data: k), authenticating: inputAAD),
              let combined = box.combined else { return nil }
        return (kid + combined).base64EncodedString()
    }

    private static var lastFrameAt: Int64 = 0

    /// A picture of the prompt sealed by the PC's helper: the "F" frame inside, if it's genuine and fresh.
    static func open(frame b64: String, for pc: String) -> Data? {
        guard let e = entry(pc), let kid = bytes(e.kid), let k = bytes(e.k), let blob = Data(base64Encoded: b64),
              blob.count > 8 + 12 + 16, blob.prefix(8) == kid,
              let box = try? AES.GCM.SealedBox(combined: blob.dropFirst(8)),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: k), authenticating: frameAAD),
              plain.count > 13 else { return nil }
        let at = plain.prefix(8).reduce(Int64(0)) { $0 << 8 | Int64($1) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        guard abs(now - at) < 10_000, at > lastFrameAt else { return nil }   // old or out of order: not shown
        lastFrameAt = at
        return Data(plain.dropFirst(8))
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
