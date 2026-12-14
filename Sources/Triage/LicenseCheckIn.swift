import Foundation
import CryptoKit

/// Tells triage.fyi a key is in use, so the tracker can show which keys were redeemed and on how many computers, and so a
/// key that leaked can be revoked. Sends a SHA-256 of the key (never the key), a random id made for this install, the
/// platform, and the app version: nothing else. When a key is entered, then about once a day. Offline, or the server
/// down: nothing changes, the key keeps working, and it tries again later. Shared by the Mac and the iPhone.
enum LicenseCheckIn {
    static var url = URL(string: ProcessInfo.processInfo.environment["TRIAGE_LICENSE_SEEN"] ?? "https://triage.fyi/api/license/seen")!
    private static let d = UserDefaults.standard
    private static var running = false
    private static let lock = NSLock()

    /// SHA-256 of the key, trimmed and upper-cased, as lowercase hex: the same on every platform and in the tracker.
    static func hash(_ key: String) -> String {
        SHA256.hash(data: Data(key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// A random id for this install, made once. Not tied to the device, the person, or the key.
    static var installID: String {
        if let id = d.string(forKey: "install.id"), id.count >= 8 { return id }
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        d.set(id, forKey: "install.id")
        return id
    }

    /// The server said this key is revoked (kept with the key's hash, so another key clears it).
    static func revoked(_ key: String?) -> Bool { key.map { d.string(forKey: "license.revoked") == hash($0) } ?? false }
    /// Computers this key was last seen on; 0 before the first check-in. Phones don't count.
    static var computers: Int { d.integer(forKey: "license.computers") }

    /// A new key was entered: forget what the server said about the last one.
    static func reset() { d.removeObject(forKey: "license.computers"); d.removeObject(forKey: "license.checkedIn") }

    /// force: right after a key is entered; otherwise at most once every 20 hours. `done` runs on the main queue
    /// when the server answered, so the caller can refresh what it shows.
    static func run(key: String?, platform: String, force: Bool = false, done: (() -> Void)? = nil) {
        guard let key, !key.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let last = d.double(forKey: "license.checkedIn")
        if !force && Date().timeIntervalSince1970 - last < 20 * 3600 { return }
        lock.lock(); if running { lock.unlock(); return }; running = true; lock.unlock()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        var r = URLRequest(url: url, timeoutInterval: 15)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["k": hash(key), "i": installID, "p": platform, "v": version])
        URLSession.shared.dataTask(with: r) { data, resp, _ in
            defer { lock.lock(); running = false; lock.unlock() }
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let data,
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["ok"] as? Bool == true else { return }
            DispatchQueue.main.async {
                apply(key: key, revoked: o["revoked"] as? Bool == true, computers: o["computers"] as? Int ?? 0)
                done?()
            }
        }.resume()
    }

    static func apply(key: String, revoked: Bool, computers: Int) {
        if revoked { d.set(hash(key), forKey: "license.revoked") } else { d.removeObject(forKey: "license.revoked") }
        d.set(computers, forKey: "license.computers")
        d.set(Date().timeIntervalSince1970, forKey: "license.checkedIn")
    }
}
