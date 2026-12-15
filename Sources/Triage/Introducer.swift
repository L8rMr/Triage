import Foundation

// MARK: - The introducer: a way in when no direct one works
//
// This computer keeps one small WebSocket open to Triage's introducer (a Cloudflare Worker). A paired phone that
// can't reach us directly (no router forwarding, a changed home address, a strict network) asks the introducer to
// knock. We answer with our fresh internet address and open our router toward the phone, exactly like the iCloud
// knock; then the phone opens QUIC straight to us. Screens, files and keys never pass through the introducer. We're
// known there only by a random token we hand our paired phones on every connection.

final class Introducer {
    static let shared = Introducer()
    static let base = "wss://triage-relay.alenlvovich.workers.dev"

    /// Random, made once, handed to paired phones in our card. Possession is what lets a phone knock.
    static var token: String {
        if let t = UserDefaults.standard.string(forKey: "introducer.token"), t.count == 32 { return t }
        var b = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, b.count, &b)
        let t = b.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(t, forKey: "introducer.token")
        return t
    }

    private(set) var connected = false
    private var task: URLSessionWebSocketTask?
    private var ping: Timer?
    private var backoff: Double = 2
    private var started = false

    func start() {
        guard NetOptions.introducer else { return }     // Settings › Advanced › Triage's introducer
        DispatchQueue.main.async {
            guard !self.started else { return }
            self.started = true
            self.connect()
        }
    }

    /// On main.
    private func connect() {
        guard RemoteServer.shared.mode != .off else { retry(); return }
        guard let url = URL(string: "\(Self.base)/c/\(Self.token)") else { return }
        let t = URLSession.shared.webSocketTask(with: url)
        task = t
        t.resume()
        receive(t)
        ping?.invalidate()
        // the introducer answers "ping" without waking up; the router keeps our outgoing connection alive
        ping = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in
            t.send(.string("ping")) { if $0 != nil { DispatchQueue.main.async { self?.dropped(t) } } }
        }
        t.send(.string("ping")) { [weak self] e in
            DispatchQueue.main.async {
                guard let self, self.task === t else { return }
                if e != nil { self.dropped(t) } else { self.connected = true; self.backoff = 2 }
            }
        }
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            guard let self else { return }
            switch r {
            case .failure: DispatchQueue.main.async { self.dropped(t) }
            case .success(let m):
                if case .string(let s) = m, let d = s.data(using: .utf8),
                   let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any], o["t"] as? String == "knock",
                   let host = o["host"] as? String, let port = o["port"] as? Int, let n = o["n"] as? Int {
                    Task { await self.knocked(n: n, host: host, port: port, on: t) }
                }
                self.receive(t)
            }
        }
    }

    /// A phone is at the door: open our router toward it and say where to find us.
    private func knocked(n: Int, host: String, port: Int, on t: URLSessionWebSocketTask) async {
        guard RemoteServer.shared.mode != .off else { return }
        var me = PortMap.udp.mapped
        if me == nil { me = await Stun.query(localPort: CloudIDs.quicPort) }
        Punch.knock(from: CloudIDs.quicPort, to: host, port: port)
        var a: [String: Any] = ["t": "ready", "n": n]
        if let me { a["host"] = me.host; a["port"] = me.port }
        if let d = try? JSONSerialization.data(withJSONObject: a), let s = String(data: d, encoding: .utf8) {
            try? await t.send(.string(s))
        }
        RemoteServer.shared.record("Phone", "Opened a direct internet connection (introduced)")
    }

    /// On main.
    private func dropped(_ t: URLSessionWebSocketTask) {
        guard task === t else { return }
        connected = false
        task = nil
        ping?.invalidate()
        t.cancel(with: .goingAway, reason: nil)
        retry()
    }

    /// On main.
    private func retry() {
        let wait = backoff
        backoff = min(backoff * 2, 120)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.connect() }
    }
}
