import Foundation
import CryptoKit

// MARK: - Webhooks: this Mac's alerts, to an address you pick
//
// Slack and Discord get a message they can show; anything else gets JSON, signed so the other end can tell it came from
// here. Straight from this Mac to that address: nothing of ours in between. The addresses are keys in themselves (anyone
// who has one can post), so they're in the Keychain. The PC has the same (Windows/Triage.Core/Remote/Webhooks.cs).

struct Webhook: Codable, Identifiable, Equatable {
    var id = UUID().uuidString.lowercased(), url: String, secret: String, on = true, last: String? = nil

    enum Kind { case slack, discord, plain }
    static func kind(_ url: String) -> Kind {
        guard let u = URLComponents(string: url), let h = u.host?.lowercased() else { return .plain }
        if h == "hooks.slack.com" { return .slack }
        if ["discord.com", "discordapp.com", "ptb.discord.com", "canary.discord.com"].contains(h), u.path.hasPrefix("/api/webhooks/") { return .discord }
        return .plain
    }
    /// What to call it on screen: never the whole address.
    var name: String {
        let h = URLComponents(string: url)?.host ?? "?"
        switch Self.kind(url) { case .slack: return "Slack"; case .discord: return "Discord"; case .plain: return h }
    }
    var tail: String { "Ends in " + url.suffix(4) }

    /// What's wrong with an address. nil: nothing.
    static func problem(_ s: String) -> String? {
        guard s.count <= 2000, let u = URLComponents(string: s), let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme), let h = u.host?.lowercased(), !h.isEmpty else { return "That isn't a web address. It starts with https://" }
        if u.user != nil || u.password != nil { return "Leave the name and password out of the address." }
        if scheme == "http", !near(h) { return "Use an https:// address. Plain http:// only works for something on your own network." }
        return nil
    }
    /// On this Mac, or on a network of yours.
    static func near(_ h: String) -> Bool {
        let h = h.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if h == "localhost" || h == "::1" || h.hasSuffix(".local") || h.hasSuffix(".lan") || h.hasSuffix(".home.arpa") || h.hasSuffix(".ts.net") { return true }
        let p = h.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
        guard p.count == 4, let a = p[0], let b = p[1], p[2] != nil, p[3] != nil else { return false }
        return a == 127 || a == 10 || a == 192 && b == 168 || a == 172 && (16...31).contains(b) || a == 100 && (64...127).contains(b) || a == 169 && b == 254
    }
}

struct WebhookEvent: Equatable {
    var id = UUID().uuidString.lowercased(), event = "alert", kind: String, title: String, message: String, computer: String, os = "mac", at: Int

    func body(_ k: Webhook.Kind) -> Data {
        let o: [String: Any]
        switch k {
        case .slack:
            func safe(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
            o = ["text": "*\(safe(title))*\n\(safe(message))\n\(safe(computer))"]
        case .discord: o = ["content": String("**\(title)**\n\(message)\n\(computer)".prefix(1900)), "allowed_mentions": ["parse": [String]()]]
        case .plain: o = ["version": 1, "id": id, "event": event, "kind": kind, "title": title, "message": message, "computer": computer, "os": os, "at": at]
        }
        return (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }
    static func sign(_ secret: String, _ at: Int, _ body: Data) -> String {
        "sha256=" + HMAC<SHA256>.authenticationCode(for: Data("\(at).".utf8) + body, using: SymmetricKey(data: Data(secret.utf8))).map { String(format: "%02x", $0) }.joined()
    }
}

final class Webhooks: NSObject, ObservableObject, URLSessionTaskDelegate {
    static let shared = Webhooks(load: { RemoteKeychain.get("webhooks") }, save: { $0.map { RemoteKeychain.set($0, for: "webhooks") } ?? { RemoteKeychain.delete("webhooks"); return true }() })
    static let most = 10

    @Published private(set) var all: [Webhook] = []
    private let keep: (Data?) -> Bool
    /// Tries again this long after each miss; the last one repeats, for a day.
    var waits: [Double] = [30, 120, 600, 1800]
    private var waiting = 0
    private lazy var web: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()

    /// The tests bring their own place to keep them.
    init(load: () -> Data?, save: @escaping (Data?) -> Bool) {
        keep = save
        super.init()
        if SystemMonitor.demo { all = [Webhook(id: "a", url: "https://hooks.slack.com/services/made/up/k3Qz", secret: "", last: "Sent at 9:41 AM"), Webhook(id: "b", url: "https://home.example.com/api/webhook/7f2c", secret: "")]; return }
        all = load().flatMap { try? JSONDecoder().decode([Webhook].self, from: $0) } ?? []
    }
    @discardableResult private func save() -> Bool { SystemMonitor.demo ? true : all.isEmpty ? keep(nil) : (try? JSONEncoder().encode(all)).map(keep) ?? false }

    // MARK: Changing them (main thread)

    /// What went wrong, or nil.
    func add(_ url: String) -> String? {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let p = Webhook.problem(u) { return p }
        if all.contains(where: { $0.url == u }) { return "That one's already here." }
        if all.count >= Self.most { return "Ten is the most. Remove one first." }
        var b = [UInt8](repeating: 0, count: 24)
        guard SecRandomCopyBytes(kSecRandomDefault, b.count, &b) == errSecSuccess else { return "Triage couldn't make a key for it. Try again." }
        all.append(Webhook(url: u, secret: "whk_" + b.map { String(format: "%02x", $0) }.joined()))
        if !save() { all.removeLast(); return "Triage couldn't save that in your Keychain." }
        return nil
    }
    func remove(_ id: String) { all.removeAll { $0.id == id }; save() }
    func turn(_ id: String, _ on: Bool) { change(id) { $0.on = on } }
    private func change(_ id: String, _ f: (inout Webhook) -> Void) { if let i = all.firstIndex(where: { $0.id == id }) { f(&all[i]); save() } }

    // MARK: Sending

    func tell(_ kind: String, _ title: String, _ message: String, at: Double = Date().timeIntervalSince1970) {
        guard Pro.isUnlocked, !SystemMonitor.demo else { return }
        for h in all where h.on { send(h.id, WebhookEvent(kind: kind, title: title, message: message, computer: Host.current().localizedName ?? "Mac", at: Int(at))) }
    }
    func test(_ id: String, _ done: @escaping (String) -> Void) {
        send(id, WebhookEvent(event: "test", kind: "test", title: "Triage can reach you here", message: "This is what an alert looks like.", computer: Host.current().localizedName ?? "Mac", at: Int(Date().timeIntervalSince1970)), test: done)
    }

    /// What an answer means: it arrived, it's worth trying again, or it never will be.
    enum Said: Equatable { case sent, again, no(String) }
    static func read(_ status: Int) -> Said {
        switch status {
        case 200..<300: return .sent
        case 408, 425, 429, 500...: return .again
        case 300..<400: return .no("It sent us somewhere else (\(status)). Use the address it points to")
        case 401, 403: return .no("It said no (\(status)). Check the address")
        case 404, 410: return .no("Nothing's there any more (\(status)). Make a new address")
        default: return .no("It didn't take it (\(status))")
        }
    }
    func wait(after tries: Int) -> Double { waits[min(tries, waits.count - 1)] }

    func send(_ id: String, _ e: WebhookEvent, tries: Int = 0, test: ((String) -> Void)? = nil) {
        guard let h = all.first(where: { $0.id == id }), h.on || test != nil, let u = URL(string: h.url) else { return }
        let k = Webhook.kind(h.url), b = e.body(k), now = Int(Date().timeIntervalSince1970)
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.httpBody = b
        r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue("Triage", forHTTPHeaderField: "User-Agent")
        if k == .plain {
            r.setValue(String(now), forHTTPHeaderField: "X-Triage-Timestamp")
            r.setValue(WebhookEvent.sign(h.secret, now, b), forHTTPHeaderField: "X-Triage-Signature")
        }
        web.dataTask(with: r) { [weak self] _, a, err in
            guard let self else { return }
            let said = (a as? HTTPURLResponse).map { Self.read($0.statusCode) } ?? .again
            var words: String
            switch said {
            case .sent: words = "Sent at " + Clock.time(Date())
            case .no(let w): words = w
            case .again:
                words = (a as? HTTPURLResponse).map { "It's having trouble (\($0.statusCode))" } ?? "Couldn't reach it"
                // a test says so now; an alert keeps trying for a day
                if test == nil, Double(now - e.at) < 86_400, self.waiting < 50 {
                    self.waiting += 1; words += ". Trying again"
                    DispatchQueue.main.asyncAfter(deadline: .now() + self.wait(after: tries)) { self.waiting -= 1; self.send(id, e, tries: tries + 1) }
                }
            }
            self.change(id) { $0.last = words }
            test?(words)
        }.resume()
    }
    /// Nowhere but the address you gave.
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
