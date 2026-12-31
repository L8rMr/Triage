import ServiceManagement
import Foundation
import Network
import CryptoKit
import AppKit
import SwiftUI
import Combine
import IOKit.pwr_mgt
import CoreImage
import Security

// MARK: - Triage Remote: the iPhone companion's way in
//
// Bonjour service `_triage._tcp`, WebSocket frames over TCP on the local network.
// Handshake (plain JSON):  hello ⇄ hello  →  pair (6-digit code shown on this Mac) | auth (stored secret)
// Every frame after that is ChaChaPoly-sealed with a fresh per-connection key
// (P-256 ECDH, HKDF-SHA256 salted with the long-term pairing secret), so a replayed
// or sniffed session is useless and a stolen phone can be forgotten from Settings.

enum RemoteMode: String, CaseIterable, Identifiable {
    case off, view, full
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "Off"
        case .view: return "View only"
        case .full: return "Full control"
        }
    }
}

struct RemoteDevice: Codable, Identifiable {
    let id: String
    var name: String
    var paired: Date
    var lastSeen: Date?
    /// "ios" or "android", when the phone said (older phones don't).
    var os: String?
    /// What the phone said it is: "iPhone · iOS 27.1", "Pixel 9 · Android 16".
    var model: String?
    /// This phone may only look, even while Full control is on for the others. Missing (older files) means it follows
    /// the Mac's own setting.
    var viewOnly: Bool?

    var isAndroid: Bool { os == "android" }
    var symbol: String { isAndroid ? "candybarphone" : os == "ios" && (model ?? "").hasPrefix("iPad") ? "ipad" : "iphone" }
}

struct RemoteEvent: Codable, Identifiable {
    var id = UUID()
    let t: Date
    var device: String
    let action: String
}

final class RemoteServer: ObservableObject {
    static let shared = RemoteServer()
    static let serviceType = "_triage._tcp"
    static let preferredPort: UInt16 = 52384

    struct PairingRequest: Identifiable, Equatable {
        let id = UUID()
        let session: UUID
        let device: String
        let code: String
        /// What the QR on the HUD holds: a one-time 128-bit token and this connection's key fingerprint.
        let qr: String
        /// The code (and QR) only show after the person at the Mac clicks Allow.
        var allowed = false
    }

    @Published private(set) var listening = false
    @Published private(set) var port: UInt16 = 0
    @Published private(set) var status = "Off"
    @Published private(set) var devices: [RemoteDevice] = [] {
        didSet { limitedLock.withLock { limited = Set(devices.filter { $0.viewOnly == true }.map(\.id)); listed = Set(devices.map(\.id)) } }
    }
    private let limitedLock = NSLock()
    private var limited: Set<String> = []          // ids of the View only phones: read on `queue` and main
    private var listed: Set<String> = []
    /// The list of phones was damaged and started again, so any limits in it are gone: a phone that isn't on the new
    /// list may only look until it pairs again.
    private var listLost = false

    /// What one phone may do: the Mac's setting, or View only when this phone was limited.
    func access(for id: String?) -> RemoteMode {
        guard mode == .full, let id else { return mode }
        return limitedLock.withLock { limited.contains(id) || (listLost && !listed.contains(id)) } ? .view : .full
    }

    /// Settings › Paired phones: View only or Full control for one phone. A connected phone is dropped so it
    /// reconnects (by itself) with the new access; anything it was doing on the screen stops now.
    func setViewOnly(_ d: RemoteDevice, _ on: Bool) {
        guard let i = devices.firstIndex(where: { $0.id == d.id }), (devices[i].viewOnly ?? false) != on else { return }
        devices[i].viewOnly = on
        save()
        record("This Mac", on ? "\(d.name) set to View only" : "\(d.name) set to follow this Mac's access")
        if on, let w = watchingSession, connectedDevice[w] == d.id { endDesktop() }
        queue.async { self.sessions.values.filter { $0.deviceID == d.id }.forEach { $0.hangUp() } }
    }
    @Published private(set) var connected: [UUID: String] = [:]
    /// Which paired phone each connected session is (on main): the same phone on a new connection takes over its screen.
    private var connectedDevice: [UUID: String] = [:]
    @Published private(set) var log: [RemoteEvent] = []
    @Published private(set) var pairing: PairingRequest?
    @Published private(set) var keepAwake = false
    /// Too many wrong codes: pairing stays off until someone turns it back on in Settings.
    @Published private(set) var pairingBlocked = UserDefaults.standard.bool(forKey: "remote.pairBlocked")

    /// Stable id the phone files this Mac's pairing secret under.
    static var macID: String {
        if let s = UserDefaults.standard.string(forKey: "remote.macID") { return s }
        let s = UUID().uuidString
        UserDefaults.standard.set(s, forKey: "remote.macID")
        return s
    }

    /// True while a phone is watching live vitals, so the monitor keeps its foreground pace.
    static var watching = false

    @Published var mode: RemoteMode = RemoteMode(rawValue: UserDefaults.standard.string(forKey: "remote.mode") ?? "off") ?? .off {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "remote.mode")
            if mode != oldValue { record("This Mac", "Remote access set to \(mode.title)"); apply(); CloudPresence.shared.exposureChanged() }
        }
    }

    /// Separate from iPhone access: only when this is on does Triage open router ports, listen for QUIC/TLS from the
    /// internet, learn its public address (STUN) and publish itself to iCloud. Off: home network only, nothing phones out.
    @Published var reachAnywhere = UserDefaults.standard.bool(forKey: "remote.reachAnywhere") {
        didSet {
            UserDefaults.standard.set(reachAnywhere, forKey: "remote.reachAnywhere")
            guard reachAnywhere != oldValue, started else { return }
            record("This Mac", reachAnywhere ? "Reach from anywhere: on" : "Reach from anywhere: off (home network only)")
            applyReach()
        }
    }

    /// iPhone access is on and reachable from outside the home network.
    var exposed: Bool { mode != .off && reachAnywhere }

    let queue = DispatchQueue(label: "triage.remote")
    private var listener: NWListener?
    private var sessions: [UUID: RemoteSession] = [:]      // touched only on `queue`
    private var assertion: IOPMAssertionID = 0
    private var vitalsSink: AnyCancellable?
    private var themeSink: AnyCancellable?
    private var retry: DispatchWorkItem?
    private var started = false

    private init() {}

    func start() {
        load()
        migrateSecrets()
        startIdleWatch()
        // New setting: Macs already paired with a phone keep reaching it from anywhere; new installs start home-only.
        if UserDefaults.standard.object(forKey: "remote.reachAnywhere") == nil {
            reachAnywhere = mode != .off && !devices.isEmpty
        }
        started = true
        apply()
        if UserDefaults.standard.bool(forKey: "remote.keepAwake") { setKeepAwake(true, by: nil) }
        CloudPresence.shared.start()            // reachable from anywhere through the user's iCloud
        SoundShare.shared.quiet(false)          // speakers left off by a Triage that never got to put them back
        Relay.shared.start()                    // …and through the Triage relay for phones without iCloud (Android)
        vitalsSink = SystemMonitor.shared.$bpm
            .receive(on: DispatchQueue.main)        // @Published fires in willSet; hop once so we read the new values
            .sink { [weak self] _ in self?.pushVitals() }
        // the Mac's theme changed: phones that follow it repaint
        themeSink = ThemeStore.shared.$themeID
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] id in
                guard let self, self.listening else { return }
                self.queue.async { self.sessions.values.forEach { $0.push("theme", ["id": id]) } }
            }
    }

    // MARK: Listener

    private func apply() {
        if mode != .full { PocketTerminal.shared.end() }
        if mode == .off { stop(); return }
        guard listener == nil else { status = listening ? statusLine : status; return }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true                      // remote desktop: send every tiny input/frame now, not batched
        // a phone that vanished without closing (out of range, battery died): noticed within about a minute (30 s
        // quiet, then 3 probes 10 s apart) instead of never, so Full control can drop and quiet updates install
        tcp.enableKeepalive = true; tcp.keepaliveIdle = 30; tcp.keepaliveInterval = 10; tcp.keepaliveCount = 3
        let params = NWParameters(tls: nil, tcp: tcp)
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 16 << 20
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        params.includePeerToPeer = false
        let l: NWListener
        do {
            if let p = NWEndpoint.Port(rawValue: Self.preferredPort), let fixed = try? NWListener(using: params, on: p) { l = fixed }
            else { l = try NWListener(using: params) }
        } catch {
            status = "Couldn't start: \(error.localizedDescription)"
            return
        }
        l.service = NWListener.Service(name: Host.current().localizedName ?? "Mac", type: Self.serviceType)
        l.stateUpdateHandler = { [weak self, weak l] st in
            DispatchQueue.main.async { self?.listenerChanged(st, l) }
        }
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        listener = l
        status = "Starting…"
        l.start(queue: queue)
        if exposed { startTLS() }
    }

    /// "Reach from anywhere" flipped while iPhone access is on.
    private func applyReach() {
        if exposed {
            startTLS()
            if listening { CloudPresence.shared.openDoors() }
        } else {
            closeDoors()
            queue.async { self.sessions.values.filter(\.fromOutside).forEach { $0.reject("This Mac only answers on its home network now") } }
        }
        CloudPresence.shared.exposureChanged()
    }

    /// Router ports, the QUIC door and the TLS door: everything the internet could reach.
    private func closeDoors() {
        PortMap.udp.stop(); PortMap.tcp.stop()
        tlsListener?.cancel(); tlsListener = nil
        CloudPresence.shared.closeQUIC()
    }

    /// The router door's own listener: the same WebSocket, wrapped in TLS. Carrier middleboxes can't read it, so
    /// they can't stall it (on cellular they let a plain connection in, then choke the WebSocket upgrade).
    /// Who's who is still proven by the pairing keys inside; the certificate is only the wrapping.
    static let tlsPort: UInt16 = 52386
    private var tlsListener: NWListener?

    private func startTLS() {
        guard tlsListener == nil, let identity = QuicIdentity.load(), let sid = sec_identity_create(identity) else { return }
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, sid)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        // a phone that vanished without closing (out of range, battery died): noticed within about a minute (30 s
        // quiet, then 3 probes 10 s apart) instead of never, so Full control can drop and quiet updates install
        tcp.enableKeepalive = true; tcp.keepaliveIdle = 30; tcp.keepaliveInterval = 10; tcp.keepaliveCount = 3
        let params = NWParameters(tls: tls, tcp: tcp)
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 16 << 20
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        guard let p = NWEndpoint.Port(rawValue: Self.tlsPort), let l = try? NWListener(using: params, on: p) else { return }
        l.newConnectionHandler = { [weak self] c in self?.accept(c) }
        l.stateUpdateHandler = { [weak self] st in
            if case .failed(let e) = st { self?.record("Internet", "Secure door closed: \(e.localizedDescription)"); DispatchQueue.main.async { self?.tlsListener = nil } }
        }
        tlsListener = l
        l.start(queue: queue)
    }

    private var statusLine: String {
        connected.isEmpty ? "Waiting for your iPhone on port \(port)" : "\(connected.values.sorted().joined(separator: ", ")) connected"
    }

    private func listenerChanged(_ st: NWListener.State, _ l: NWListener?) {
        switch st {
        case .ready:
            listening = true
            port = l?.port?.rawValue ?? 0
            status = statusLine
            if exposed { CloudPresence.shared.openDoors() }     // the router's doors, iCloud or not
            if UserDefaults.standard.bool(forKey: "remote.keepAwake") { setKeepAwake(true, by: nil) }   // stay reachable again
        case .failed(let e):
            listening = false
            status = "Stopped: \(e.localizedDescription). Retrying…"
            listener?.cancel(); listener = nil
            retry?.cancel()
            let w = DispatchWorkItem { [weak self] in self?.apply() }
            retry = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: w)
        case .cancelled:
            listening = false
        default: break
        }
    }

    private func stop() {
        closeDoors()                                // remote access off: close the router doors too
        retry?.cancel()
        listener?.cancel(); listener = nil
        queue.async { [weak self] in
            self?.sessions.values.forEach { $0.close() }
            self?.sessions.removeAll()
        }
        listening = false
        connected = [:]
        pairing = nil
        PairingHUD.shared.hide()
        let keep = UserDefaults.standard.bool(forKey: "remote.keepAwake")
        setKeepAwake(false, by: nil)
        UserDefaults.standard.set(keep, forKey: "remote.keepAwake")
        Self.watching = false
        status = "Off"
    }

    /// A phone arriving over the internet (QUIC + length-prefixed frames instead of WebSocket).
    func acceptFramed(_ c: NWConnection) {     // on queue
        guard exposed, !throttled(c) else { c.cancel(); return }
        let s = RemoteSession(conn: c, server: self, framed: true)
        sessions[s.id] = s
        s.start()
    }

    private var attempts: [String: (start: Date, n: Int)] = [:]

    static func host(_ c: NWConnection) -> String? {
        guard case .hostPort(let host, _) = c.endpoint else { return nil }
        return "\(host)".split(separator: "%").first.map(String.init) ?? ""
    }

    /// The home network (or this Mac itself, or the user's own Tailscale network).
    static func isLocal(_ h: String) -> Bool {
        if h.hasPrefix("192.168.") || h.hasPrefix("10.") || h.hasPrefix("fe80") || h.hasPrefix("fd") || h.hasPrefix("169.254.")
            || h.hasPrefix("127.") || h == "::1" { return true }
        let p = h.split(separator: ".").compactMap { Int($0) }
        if p.count == 4 && p[0] == 172 && (16...31).contains(p[1]) { return true }
        if p.count == 4 && p[0] == 100 && (64...127).contains(p[1]) { return true }     // Tailscale
        if h.contains(":"), NetAddrs.publicV6().contains(where: { ToolHub.prefix64($0) == ToolHub.prefix64(h) }) { return true }
        return false
    }

    /// Internet addresses get 12 tries a minute, home-network ones 30; past that they're dropped unanswered.
    /// Only this Mac itself is never throttled.
    func throttled(_ c: NWConnection) -> Bool {     // on queue
        guard let h = Self.host(c) else { return false }
        if h.hasPrefix("127.") || h == "::1" { return false }
        let limit = Self.isLocal(h) ? 30 : 12
        if attempts.count > 500 { attempts.removeAll() }
        let now = Date()
        var e: (start: Date, n: Int) = attempts[h].flatMap { now.timeIntervalSince($0.start) < 60 ? $0 : nil } ?? (start: now, n: 0)
        e.n += 1
        attempts[h] = e
        return e.n > limit
    }

    private func accept(_ c: NWConnection) {   // on queue
        if throttled(c) { c.cancel(); return }
        // home network only unless "Reach from anywhere" is on
        if !exposed, let h = Self.host(c), !Self.isLocal(h) { c.cancel(); return }
        let s = RemoteSession(conn: c, server: self)
        sessions[s.id] = s
        s.start()
    }

    func dropped(_ s: RemoteSession) {        // on queue
        sessions[s.id] = nil
        PhoneFiles.shared.gone(s.id)
        RemoteInput.releaseHeld()         // a drag cut off by a dropped connection doesn't leave the button down
        if pairingSession == s.id { pairingSession = nil }
        stopWatching(s)
        if s.clipSync { clipboardWatchChanged() }
        if s.appWatch { DispatchQueue.main.async { self.appWatchChanged(nil) } }
        let anyWatching = sessions.values.contains { $0.subscribed }
        DispatchQueue.main.async {
            self.lastPhone = Date()
            self.connectedDevice[s.id] = nil
            if let name = self.connected.removeValue(forKey: s.id) { self.record(name, "Disconnected") }
            if self.pairing?.session == s.id { self.endPairing() }
            Self.watching = anyWatching
            if self.listening { self.status = self.statusLine }
        }
    }

    func authenticated(_ s: RemoteSession) {  // on queue
        CloudPresence.shared.warm()             // a phone is around: answer knocks quickly for a while
        Relay.shared.warm()
        DispatchQueue.main.async {
            self.connected[s.id] = s.deviceName
            self.connectedDevice[s.id] = s.deviceID
            self.lastPhone = Date()
            if let i = self.devices.firstIndex(where: { $0.id == s.deviceID }) {
                let old = self.devices[i].name
                // renamed on the phone: its earlier lines in the log take the new name too
                if !old.isEmpty && old != s.deviceName { self.relabel({ $0.device == old }, s.deviceName) }
                self.devices[i].lastSeen = Date()
                self.devices[i].name = s.deviceName
                if let o = s.deviceOS { self.devices[i].os = o }
                if let m = s.deviceModel { self.devices[i].model = m }
                self.save()
            }
            // knocks don't say who's knocking; the phone that gets in right after was the one
            let since = Date().addingTimeInterval(-90)
            self.relabel({ $0.t >= since && ["Phone", "iPhone"].contains($0.device) && $0.action.hasPrefix("Opened a direct internet connection") }, s.deviceName)
            self.record(s.deviceName, "Connected")
            self.status = self.statusLine
        }
    }

    // MARK: Pairing
    //
    // One phone pairs at a time, and only after the person at the Mac clicks Allow. Wrong codes count across every
    // connection: 5 pause pairing for 10 minutes, 20 turn it off until it's turned back on in Settings.

    private var pairingSession: UUID?          // on queue
    private static let failsKey = "remote.pairFails", pausedKey = "remote.pairPausedUntil", blockedKey = "remote.pairBlocked"

    /// nil when this new phone may start pairing; otherwise why not.
    func pairingRefusal(_ s: RemoteSession) -> String? {     // on queue
        let d = UserDefaults.standard
        if d.bool(forKey: Self.blockedKey) { return "Pairing is off on this Mac after too many wrong codes. Turn it back on in Triage › Settings › Phone." }
        let left = d.double(forKey: Self.pausedKey) - Date().timeIntervalSince1970
        if left > 0 { return "Too many wrong codes. Pairing is paused on this Mac for \(Int(left / 60) + 1) more minutes." }
        if let p = pairingSession, p != s.id, sessions[p] != nil { return "Another device is pairing with this Mac. Try again in a minute." }
        // one pairing request per address every 10 s, so nobody can keep popping the HUD up
        let from = Self.host(s.conn) ?? ""
        if !(from.hasPrefix("127.") || from == "::1") {
            if let at = lastAsk[from], -at.timeIntervalSinceNow < 10 { return "Wait a few seconds, then try pairing again." }
            if lastAsk.count > 200 { lastAsk.removeAll() }
            lastAsk[from] = Date()
        }
        return nil
    }
    private var lastAsk: [String: Date] = [:]          // on queue

    /// The phone's way in: a 6-digit code and a 128-bit QR token, shown once the person at the Mac allows it.
    func beginPairing(_ s: RemoteSession, fingerprint: String) -> (code: String, token: Data) {     // on queue
        pairingSession = s.id
        let code = String(format: "%06d", Int.random(in: 0...999_999))
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let token = Data(bytes)
        let t = token.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let qr = "triage://pair?t=\(t)&f=\(fingerprint)&m=\(Self.macID)"
        DispatchQueue.main.async {
            let req = PairingRequest(session: s.id, device: s.deviceName, code: code, qr: qr)
            self.pairing = req
            PairingHUD.shared.show(req)
            NSSound(named: "Glass")?.play()
        }
        return (code, token)
    }

    /// The person clicked Allow: show the code and QR, and let the phone try.
    func allowPairing() {
        guard var p = pairing, !p.allowed else { return }
        p.allowed = true
        pairing = p
        PairingHUD.shared.show(p)
        queue.async { self.sessions[p.session]?.pairingAllowed() }
    }

    /// A wrong code or QR proof. Answers true when pairing just got paused or turned off.
    func pairingFailed(_ s: RemoteSession) -> Bool {     // on queue
        let d = UserDefaults.standard
        let n = d.integer(forKey: Self.failsKey) + 1
        d.set(n, forKey: Self.failsKey)
        if n >= 20 {
            d.set(true, forKey: Self.blockedKey)
            DispatchQueue.main.async { self.pairingBlocked = true }
            record("This Mac", "Pairing turned off: \(n) wrong codes. Turn it back on in Settings")
            return true
        }
        if n % 5 == 0 {
            d.set(Date().timeIntervalSince1970 + 600, forKey: Self.pausedKey)
            record("This Mac", "Pairing paused for 10 minutes: \(n) wrong codes")
            return true
        }
        return false
    }

    /// Settings › Phone: "Turn pairing back on".
    func resumePairing() {
        let d = UserDefaults.standard
        d.removeObject(forKey: Self.failsKey); d.removeObject(forKey: Self.pausedKey); d.removeObject(forKey: Self.blockedKey)
        pairingBlocked = false
        record("This Mac", "Pairing turned back on")
    }

    func endPairing() {
        pairing = nil
        PairingHUD.shared.hide()
    }

    /// The person clicked Cancel on the Mac.
    func cancelPairing() {
        guard let p = pairing else { return }
        endPairing()
        queue.async { self.sessions[p.session]?.reject("Pairing was cancelled on the Mac") }
    }

    /// False when macOS wouldn't keep the key: then nothing is paired (it used to look paired, and the phone was
    /// refused at its next connection).
    func storePairing(id: String, name: String, secret: Data) -> Bool {     // on queue
        guard RemoteKeychain.set(secret, for: Self.pairKey(id)) else {
            record(name, "Pairing failed: this Mac couldn't save the key in its Keychain")
            DispatchQueue.main.async { self.endPairing() }
            return false
        }
        pairingSession = nil
        limitedLock.withLock { _ = listed.insert(id) }
        UserDefaults.standard.removeObject(forKey: Self.failsKey)
        let sess = sessions.values.first { $0.deviceID == id }       // on queue, where sessions live
        DispatchQueue.main.async {
            // pairing again never lifts a limit you put on this phone
            let limit = self.devices.first { $0.id == id }?.viewOnly
            self.devices.removeAll { $0.id == id }
            self.devices.append(RemoteDevice(id: id, name: name, paired: Date(), lastSeen: Date(), os: sess?.deviceOS, model: sess?.deviceModel, viewOnly: limit))
            UserDefaults.standard.set(true, forKey: "getPhone.everPaired")   // Home stops offering "Get Triage on your phone"
            // a paired phone needs Triage running: after a restart it wasn't, and the phone was refused. Open at
            // login comes on with the first phone (macOS shows its own notice), unless you turned it off yourself.
            if SMAppService.mainApp.status != .enabled, !UserDefaults.standard.bool(forKey: "login.turnedOff") {
                try? SMAppService.mainApp.register()
                self.record("This Mac", "Open at login turned on, so your phone can reach this Mac after a restart")
            }
            self.save()
            self.endPairing()
            self.record(name, "Paired")
        }
        return true
    }

    /// Pairing secrets live under their own prefix, apart from the iCloud pairing key, and only for UUID-shaped phone ids.
    static func pairKey(_ id: String) -> String { "pair:" + id }
    func secret(for id: String) -> Data? { UUID(uuidString: id) == nil ? nil : RemoteKeychain.get(Self.pairKey(id)) }

    /// Older builds filed pairing secrets under the bare phone id: move them under "pair:" once.
    private func migrateSecrets() {
        for d in devices {
            guard let old = RemoteKeychain.get(d.id) else { continue }
            if UUID(uuidString: d.id) != nil, RemoteKeychain.get(Self.pairKey(d.id)) == nil { RemoteKeychain.set(old, for: Self.pairKey(d.id)) }
            if RemoteKeychain.get(Self.pairKey(d.id)) != nil || UUID(uuidString: d.id) == nil { RemoteKeychain.delete(d.id) }
        }
    }

    func forget(_ d: RemoteDevice) {
        RemoteKeychain.delete(Self.pairKey(d.id))
        devices.removeAll { $0.id == d.id }
        save()
        TermAccess.set(d.id, false)
        record(d.name, "Forgotten on this Mac")
        queue.async { self.sessions.values.filter { $0.deviceID == d.id }.forEach { $0.reject("This iPhone was removed on the Mac") } }
    }

    // MARK: Remote desktop

    @Published private(set) var watcher: String?
    private var watchingSession: UUID?
    private var clipTimer: Timer?
    private var clipCount = NSPasteboard.general.changeCount

    private var displayAssertion: IOPMAssertionID = 0

    /// Wake a sleeping display and keep it on: a dark screen can't be streamed.
    private func holdDisplay(_ on: Bool) {
        if on {
            var wake: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Triage remote desktop" as CFString, kIOPMUserActiveLocal, &wake)
            if displayAssertion == 0 {
                IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                            "Triage: remote desktop in use" as CFString, &displayAssertion)
            }
        } else if displayAssertion != 0 {
            IOPMAssertionRelease(displayAssertion)
            displayAssertion = 0
        }
    }

    /// Another phone is already watching: its name. Only one screen stream at a time.
    func screenBusy(for s: RemoteSession) -> String? {     // on main
        guard let id = watchingSession, id != s.id, connected[id] != nil else { return nil }
        // the same phone on a new connection (Wi-Fi to cellular, a dropped link): its old one is stale, so the new one takes over
        if let d = connectedDevice[id], d == s.deviceID {
            record(s.deviceName, "Picked up remote desktop on its new connection")
            queue.async { self.sessions[id]?.close() }
            return nil
        }
        return watcher ?? "Another phone"
    }

    /// On main.
    func isWatching(_ s: RemoteSession) -> Bool { watchingSession == s.id }

    /// Sound goes beside the picture and never waits for it.
    func sendSound(_ packet: Data, to id: UUID) { queue.async { self.sessions[id]?.pushSound(packet) } }

    func startWatching(_ s: RemoteSession) {
        let id = s.id
        if let had = SoundShare.shared.owner, had != id { SoundShare.shared.stop(owner: had) }      // the new phone asks for its own
        DispatchQueue.main.async { self.holdDisplay(true) }
        ScreenShare.shared.onFrame = { [weak self] frame in
            guard let self else { return }
            self.queue.async {
                guard let ss = self.sessions[id] else { return }
                if ss.pushBinary(frame, sent: { ScreenShare.shared.frameSent($0) }) { return }
                // dropped: the link is backed up. The bitrate steps down; video asks for a keyframe (throttled in ScreenShare)
                ScreenShare.shared.frameDropped()
                if frame.first == 0x56 { ScreenShare.shared.requestKeyframe() }
            }
        }
        ScreenShare.shared.onAppGone = { [weak self] wid in
            self?.queue.async { self?.sessions[id]?.push("appGone", ["id": Int(wid)]) }
        }
        DispatchQueue.main.async { self.followPointer(id) }
        DispatchQueue.main.async {
            if self.watchingSession != id { self.record(s.deviceName, "Started remote desktop") }
            self.watchingSession = id
            self.watcher = s.deviceName
        }
    }

    private var pointerTimer: Timer?
    private var promptTicks = 0
    private var lastPrompt: String?
    private var seenPrompt: String?
    private var lastPointer = CGPoint(x: -1, y: -1)
    private let scrollContext = ScrollContext()

    /// While the phone watches, tell it where the pointer is (on the shown screen, 0…1), so a zoomed-in phone can
    /// follow it like a strategy game's camera. Only when it moves; at most 30 times a second.
    private func followPointer(_ id: UUID) {
        pointerTimer?.invalidate()
        scrollContext.reset()
        pointerTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            let p = CGEvent(source: nil)?.location ?? .zero
            // a password, Touch ID, or passkey sheet: macOS ignores clicks sent by apps there, so the phone says so
            self.promptTicks += 1
            if self.promptTicks % 15 == 0 {
                // seen twice before the phone hears: one that's closing as you answer it isn't news
                let at = PromptWatch.current(), now = at == nil || at == self.seenPrompt ? at : self.lastPrompt; self.seenPrompt = at
                if now != self.lastPrompt {
                    self.lastPrompt = now
                    let body: [String: Any] = now.map { ["active": true, "kind": "auth", "control": false,
                        "text": "\($0) is asking for your password, Touch ID, or a passkey. macOS only takes the real keyboard and mouse there, so answer it at the Mac."] }
                        ?? ["active": false]
                    self.queue.async { self.sessions[id]?.push("prompt", body) }
                }
            }
            // what's under the pointer scrolls? (older phones ignore "ctx")
            self.scrollContext.tick(moved: p != self.lastPointer, at: p) { body in
                self.queue.async { self.sessions[id]?.push("ctx", body) }
            }
            guard p != self.lastPointer else { return }
            self.lastPointer = p
            if let a = ScreenShare.shared.app {             // App mode: on the window's picture
                guard let n = AppFit.unmap(p, crop: a.crop, out: a.out) else { return }
                self.queue.async { self.sessions[id]?.push("cursor", ["x": n.x, "y": n.y]) }
                return
            }
            let d = CGDisplayBounds(ScreenShare.shared.displayID)
            guard d.width > 0, d.contains(p) else { return }
            let x = (p.x - d.minX) / d.width, y = (p.y - d.minY) / d.height
            self.queue.async { self.sessions[id]?.push("cursor", ["x": x, "y": y]) }
        }
    }

    func stopWatching(_ s: RemoteSession) {
        DispatchQueue.main.async {
            if s.appWatch { s.appWatch = false; self.appWatchChanged(nil) }
            guard self.watchingSession == s.id else { return }
            SoundShare.shared.stop(owner: nil)
            self.pointerTimer?.invalidate(); self.pointerTimer = nil
            AppFocus.shared.restore()
            ScreenShare.shared.stop(owner: s.id)     // (a newer connection's stream is left alone)
            self.holdDisplay(false)
            self.watchingSession = nil
            self.watcher = nil
            self.record(s.deviceName, "Ended remote desktop")
        }
    }

    /// The person at the Mac pulled the plug on the phone's remote session.
    func endDesktop() {
        guard let id = watchingSession else { return }
        SoundShare.shared.stop(owner: nil)
        pointerTimer?.invalidate(); pointerTimer = nil
        AppFocus.shared.restore()
        ScreenShare.shared.stop(owner: nil)
        holdDisplay(false)
        record(watcher ?? "iPhone", "Remote desktop stopped from the Mac")
        watchingSession = nil
        watcher = nil
        queue.async { self.sessions[id]?.push("desktopEnded", [:]) }
    }

    // MARK: App mode's window list

    private var appWatchTimer: Timer?
    private var appSig = ""

    /// A phone opened or closed App mode's switcher: while any phone watches, look at the open windows once a
    /// second and push "windows" when one opens, closes or is retitled. `sig`: what the phone was just sent.
    func appWatchChanged(_ sig: String?) {       // on main
        if let sig { appSig = sig }
        queue.async {
            let any = self.sessions.values.contains { $0.appWatch }
            DispatchQueue.main.async {
                if any && self.appWatchTimer == nil {
                    let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.pollWindows() }
                    RunLoop.main.add(t, forMode: .common)
                    self.appWatchTimer = t
                } else if !any {
                    self.appWatchTimer?.invalidate(); self.appWatchTimer = nil
                }
            }
        }
    }

    private func pollWindows() {
        let wins = AppWindows.list()
        let sig = AppWindows.signature(wins)
        guard sig != appSig else { return }
        appSig = sig
        let body = AppWindows.wire(wins)
        queue.async { self.sessions.values.filter { $0.appWatch }.forEach { $0.push("windows", body) } }
    }

    /// Phones that asked for it get whatever the Mac copies, as it happens.
    func clipboardWatchChanged() {
        queue.async {
            let any = self.sessions.values.contains { $0.clipSync }
            DispatchQueue.main.async {
                if any && self.clipTimer == nil {
                    self.clipCount = NSPasteboard.general.changeCount
                    let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.pollClipboard() }
                    RunLoop.main.add(t, forMode: .common)
                    self.clipTimer = t
                } else if !any {
                    self.clipTimer?.invalidate(); self.clipTimer = nil
                }
            }
        }
    }

    func noteOwnClipboardChange() {
        DispatchQueue.main.async { self.clipCount = NSPasteboard.general.changeCount }
    }

    private func pollClipboard() {
        let c = NSPasteboard.general.changeCount
        guard c != clipCount else { return }
        clipCount = c
        guard !ClipboardPolicy.isPrivate(NSPasteboard.general),      // password managers' copies stay on the Mac
              let text = NSPasteboard.general.string(forType: .string), !text.isEmpty, text.count < 200_000 else { return }
        queue.async { self.sessions.values.filter { $0.clipSync }.forEach { $0.push("clipboard", ["text": text]) } }
    }

    // MARK: Live vitals

    /// "Your AI needs you": hand the alert to every phone that's connected right now. Answers how many got it.
    func pushAlert(_ body: [String: Any], done: @escaping (Int) -> Void) {
        guard listening else { done(0); return }
        queue.async {
            let live = self.sessions.values.filter { $0.ready && $0.subscribed }
            var less = body; less["ask"] = nil              // View only: told, but can't answer
            live.forEach { $0.push("alert", self.access(for: $0.deviceID) == .full ? body : less) }
            DispatchQueue.main.async { done(live.count) }
        }
    }

    /// An answered question comes off every phone that's connected.
    func pushAlertGone(_ id: String) {
        queue.async { self.sessions.values.filter { $0.ready && $0.subscribed }.forEach { $0.push("alertGone", ["id": id]) } }
    }

    /// Is there a paired phone that's allowed to do more than look?
    var canControl: Bool {
        let look = { self.mode == .full && self.devices.contains { $0.viewOnly != true } }
        return Thread.isMainThread ? look() : DispatchQueue.main.sync(execute: look)
    }

    private func pushVitals() {
        guard listening, Self.watching else { return }
        let v = RemoteAPI.vitals()
        queue.async { self.sessions.values.filter { $0.subscribed }.forEach { $0.push("vitals", v) } }
    }

    func subscriptionChanged() {             // on queue
        let any = sessions.values.contains { $0.subscribed }
        DispatchQueue.main.async { Self.watching = any }
    }

    // MARK: Keep awake

    /// Survives restarts and app updates: the Mac stays awake until someone turns it off.
    func setKeepAwake(_ on: Bool, by device: String?) {
        UserDefaults.standard.set(on, forKey: "remote.keepAwake")
        if on && mode == .off { return }        // remembered; applies when iPhone access is turned on
        guard on != keepAwake else { return }
        if on {
            let r = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                "Triage: stay reachable for your iPhone" as CFString, &assertion)
            keepAwake = r == kIOReturnSuccess
        } else {
            IOPMAssertionRelease(assertion)
            assertion = 0
            keepAwake = false
        }
        if let device { record(device, on ? "Stay reachable: on (the Mac won't sleep)" : "Stay reachable: off (the Mac can sleep)") }
    }

    // MARK: Activity log + storage

    /// What the log on disk still remembers, for Your Stats' first day.
    static func keptLog() -> [(device: String, action: String, at: Double)] {
        guard let d = try? Data(contentsOf: Shell.supportDir.appendingPathComponent("remote-log.json")), let v = try? JSONDecoder().decode([RemoteEvent].self, from: d) else { return [] }
        return v.map { ($0.device, $0.action, $0.t.timeIntervalSince1970) }
    }

    func record(_ device: String, _ action: String) {
        let e = RemoteEvent(t: Date(), device: device, action: action)
        Tally.shared?.log(device, action, e.t.timeIntervalSince1970)
        let apply = {
            // the same line again within a minute (internet scanners knocking, say) counts up instead of pushing
            // real phone actions out of the 300 kept
            if let head = self.log.first, head.device == device, Date().timeIntervalSince(head.t) < 60 {
                let base = head.action.replacingOccurrences(of: #" \(×\d+\)$"#, with: "", options: .regularExpression)
                if base == action {
                    let n = (head.action.range(of: #"(?<=\(×)\d+(?=\)$)"#, options: .regularExpression).flatMap { Int(head.action[$0]) } ?? 1) + 1
                    self.log[0] = RemoteEvent(t: Date(), device: device, action: "\(action) (×\(n))")
                    self.saveLog()
                    return
                }
            }
            self.log.insert(e, at: 0)
            if self.log.count > 300 { self.log.removeLast(self.log.count - 300) }
            self.saveLog()
        }
        if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
    }

    func clearLog() { log = []; saveLog() }

    /// Settings names the phone's page after the phone: what you called it in the app ("Lvovich iPhone"), the one seen
    /// most recently when there are several, else "iPhone".
    var phoneTitle: String {
        guard let n = devices.max(by: { ($0.lastSeen ?? $0.paired) < ($1.lastSeen ?? $1.paired) })?.name, !n.isEmpty else { return "iPhone" }
        return n.count > 22 ? String(n.prefix(21)) + "…" : n
    }

    // MARK: Full control times out

    /// Settings › Advanced › Security: Full control drops to View only after this many minutes with no phone connected
    /// (0 = never). Someone who gets hold of a phone later can look, not click.
    static var fullControlIdleMinutes: Int {
        get { UserDefaults.standard.integer(forKey: "remote.fullIdle") }
        set { UserDefaults.standard.set(newValue, forKey: "remote.fullIdle") }
    }
    private var lastPhone = Date()
    private var idleTimer: Timer?

    func startIdleWatch() {
        DispatchQueue.main.async {
            guard self.idleTimer == nil else { return }
            self.idleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.checkIdle() }
        }
    }

    private func checkIdle() {
        let m = Self.fullControlIdleMinutes
        guard m > 0, mode == .full else { return }
        if !connected.isEmpty { lastPhone = Date(); return }
        guard Date().timeIntervalSince(lastPhone) >= Double(m * 60) else { return }
        mode = .view
        let span = m % 1440 == 0 ? "\(m / 1440) day\(m == 1440 ? "" : "s")" : m % 60 == 0 ? "\(m / 60) hour\(m == 60 ? "" : "s")" : "\(m) minute\(m == 1 ? "" : "s")"
        record("This Mac", "No phone for \(span): Full control switched to View only")
    }

    private func relabel(_ which: (RemoteEvent) -> Bool, _ name: String) {   // on main
        var changed = false
        for i in log.indices where which(log[i]) { log[i].device = name; changed = true }
        if changed { saveLog() }
    }

    private var devicesURL: URL { Shell.supportDir.appendingPathComponent("remote-devices.json") }
    private var logURL: URL { Shell.supportDir.appendingPathComponent("remote-log.json") }

    private func load() {
        let dec = JSONDecoder()
        let bad = devicesURL.appendingPathExtension("damaged")
        var damaged = false
        if let d = try? Data(contentsOf: devicesURL) {
            if let v = try? dec.decode([RemoteDevice].self, from: d) {
                devices = v
                if !v.isEmpty { UserDefaults.standard.set(true, forKey: "getPhone.everPaired") }
            } else {
                // damaged: keep a copy before the next save writes over it, and say so in the log
                try? FileManager.default.removeItem(at: bad)
                try? FileManager.default.copyItem(at: devicesURL, to: bad)
                damaged = true
            }
        }
        limitedLock.withLock { listLost = damaged || FileManager.default.fileExists(atPath: bad.path) }
        if let d = try? Data(contentsOf: logURL), let v = try? dec.decode([RemoteEvent].self, from: d) { log = v }
        if damaged { record("This Mac", "Couldn't read the list of paired phones, so it was started again. Phones paired before can only look until they pair again.") }
    }
    private func save() {
        do { try JSONEncoder().encode(devices).write(to: devicesURL, options: .atomic) }
        catch { record("This Mac", "Couldn't save the list of paired phones: \(error.localizedDescription)") }
    }
    private func saveLog() { try? JSONEncoder().encode(log).write(to: logURL, options: .atomic) }
}

// MARK: - One phone connection

final class RemoteSession {
    let id = UUID()
    let conn: NWConnection
    unowned let server: RemoteServer

    var deviceID: String?
    var deviceName = "iPhone"
    var deviceOS: String?
    var deviceModel: String?
    var subscribed = false
    var term = TermGate()                   // Pocket Terminal, unlocked by the phone's own key (on main)
    var clipSync = false
    var appWatch = false                    // App mode's switcher is open: push "windows" when they change
    private var framesInFlight = 0
    private var sentAt: [Date] = []         // when each in-flight frame left; a slot frees itself after a second regardless
    private var needKey = false             // a video frame was dropped: everything until the next keyframe is useless

    private let eph = P256.KeyAgreement.PrivateKey()
    private var clientPub: P256.KeyAgreement.PublicKey?
    private let nonce = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
    private var key: SymmetricKey?
    /// The handshake is done: sealed messages can go out.
    var ready: Bool { key != nil && !closed }
    private var code: String?
    private var pairToken: Data?
    private var pairAllowed = false
    private var attempts = 0
    /// A typed-code exchange answered and not yet confirmed by the phone.
    private var pakeIsk: Data?
    /// Uploads this connection started: opaque id → the file it created. Later chunks name the id, never a path.
    var uploads: [String: URL] = [:]       // on main
    private var lastSeq = 0
    private var closed = false

    let framed: Bool
    private var cloudCandidate = false
    /** Pair from anywhere: the open invite this unknown phone named in its hello (Settings › Phone › Pair from anywhere). */
    private var inviteToken: Data?

    init(conn: NWConnection, server: RemoteServer, framed: Bool = false) {
        self.conn = conn
        self.server = server
        self.framed = framed
    }

    private var context: NWConnection.ContentContext {
        framed ? TriageFramer.context
               : NWConnection.ContentContext(identifier: "triage", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)])
    }

    func start() {
        let framed = self.framed, peer = "\(conn.endpoint)"
        let remote: Bool = {
            guard case .hostPort(let h, _) = conn.endpoint else { return false }
            let ip = "\(h)"
            return !(ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || ip.hasPrefix("fe80") || ip.hasPrefix("127.") || ip.hasPrefix("::1") || ip.hasPrefix("169.254."))
        }()
        if framed || remote { internetPeer = peer }
        if framed { server.record("Internet", "Connection attempt from \(peer)") }
        else if remote { server.record("Internet", "TCP connection from \(peer)") }
        let loud = framed || remote          // internet connections: log every step, so a failed way in can be explained
        conn.stateUpdateHandler = { [weak self] st in
            switch st {
            case .ready: if loud { self?.server.record("Internet", framed ? "Secure link up with \(peer)" : "WebSocket open with \(peer)") }
            case .failed(let e):
                if loud { self?.server.record("Internet", "Link from \(peer) failed: \(e.localizedDescription) (\(e))") }
                self?.close()
            case .waiting(let e): if loud { self?.server.record("Internet", "Link from \(peer) waiting: \(e.localizedDescription)") }
            case .cancelled: self?.close()
            default: break
            }
        }
        conn.start(queue: server.queue)
        receive()
        // Anyone who hasn't finished the handshake in two minutes goes away.
        server.queue.asyncAfter(deadline: .now() + 120) { [weak self] in
            if let self, self.key == nil { self.close() }
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        conn.cancel()
        server.dropped(self)
    }

    private var internetPeer: String?
    /// Came from outside the home network (QUIC or a public address; Tailscale counts as home).
    var fromOutside: Bool { framed || !(RemoteServer.host(conn).map(RemoteServer.isLocal) ?? true) }

    /// The person at the Mac clicked Allow on the pairing HUD.
    func pairingAllowed() {     // on queue
        guard code != nil, key == nil else { return }
        pairAllowed = true
        sendPlain(["t": "pairing", "state": "allowed"])      // older phones ignore it
    }

    static let noKey = "This Mac couldn't save the pairing key in its Keychain, so nothing was paired. Restart the Mac and try again."

    /// Close without a "bye": the phone keeps its key and connects again by itself.
    func hangUp() { close() }     // on queue

    func reject(_ why: String) {
        if let p = internetPeer { server.record("Internet", "Refused \(p): \(why)") }
        // a phone that isn't paired yet: say why it was turned away, so a failed pairing shows up in the log
        else if pairToken != nil || pakeIsk != nil || code != nil { server.record(deviceName, "Pairing stopped: \(why)") }
        if key != nil { push("bye", ["reason": why]) } else { sendPlain(["t": "error", "error": why]) }
        server.queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.close() }
    }

    private func receive() {
        conn.receiveMessage { [weak self] data, ctx, _, err in
            guard let self, !self.closed else { return }
            if let err { if let p = self.internetPeer { self.server.record("Internet", "Read from \(p) failed: \(err.localizedDescription)") }; self.close(); return }
            if !self.framed, let meta = ctx?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata,
               meta.opcode == .close { self.close(); return }
            if let data, !data.isEmpty { self.handle(data) }
            if !self.closed { self.receive() }
        }
    }

    // MARK: Sending

    private func sendRaw(_ d: Data) {
        conn.send(content: d, contentContext: context, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func sendPlain(_ o: [String: Any]) {
        if let d = try? JSONSerialization.data(withJSONObject: o) { sendRaw(d) }
    }

    func sendSecure(_ o: [String: Any]) {
        guard let key, !closed,
              let d = try? JSONSerialization.data(withJSONObject: RemoteAPI.jsonSafe(o)),
              let box = try? ChaChaPoly.seal(d, using: key) else { return }
        sendRaw(box.combined)
    }

    func push(_ type: String, _ body: [String: Any]) { sendSecure(["t": type, "body": body]) }

    private var soundOut = 0
    /// On queue. A link that's 200 ms behind drops sound instead of piling it up.
    func pushSound(_ packet: Data) {
        guard let key, !closed, soundOut < 10, let box = try? ChaChaPoly.seal(packet, using: key) else { return }
        soundOut += 1
        conn.send(content: box.combined, contentContext: context, isComplete: true, completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.server.queue.async { self.soundOut -= 1 }
        })
    }

    /// Screen frames: sealed raw bytes, at most two on the wire, so a slow moment drops frames instead of building lag.
    /// Returns false when the frame was dropped (link busy): video then needs a fresh keyframe.
    @discardableResult
    func pushBinary(_ payload: Data, sent: ((Double) -> Void)? = nil) -> Bool {       // on queue
        guard let key, !closed else { return false }
        let video = payload.first == 0x56
        let isKey = video && payload.count > 2 && payload[payload.startIndex + 2] == 1
        // Slots normally free when the send completes; on a slow internet path that can lag, so they also age out.
        let now = Date()
        sentAt.removeAll { now.timeIntervalSince($0) > 1.0 }
        framesInFlight = min(framesInFlight, sentAt.count)
        if video && needKey && !isKey { return true }            // waiting for a keyframe: don't spend the link on frames that can't show
        let limit = video ? (isKey ? 8 : 4) : 2                  // a keyframe always gets through a busy moment
        guard framesInFlight < limit, let box = try? ChaChaPoly.seal(payload, using: key) else {
            if video { needKey = true }
            return false
        }
        if isKey { needKey = false }
        framesInFlight += 1
        sentAt.append(now)
        let started = ProcessInfo.processInfo.systemUptime
        conn.send(content: box.combined, contentContext: context, isComplete: true, completion: .contentProcessed { [weak self] _ in
            sent?((ProcessInfo.processInfo.systemUptime - started) * 1000)
            guard let self else { return }
            self.server.queue.async {
                self.framesInFlight = max(0, self.framesInFlight - 1)
                if !self.sentAt.isEmpty { self.sentAt.removeFirst() }
            }
        })
        return true
    }

    // MARK: Handshake

    private var serverPubRaw: Data { eph.publicKey.rawRepresentation }

    private func transcript(_ label: String) -> Data {
        Data(label.utf8) + (clientPub?.rawRepresentation ?? Data()) + serverPubRaw + nonce
    }

    private func handle(_ data: Data) {
        if key != nil { handleSecure(data); return }
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let t = o["t"] as? String else {
            reject("Unreadable message"); return
        }
        switch t {
        case "hello":
            guard server.mode != .off else { reject("Remote access is off on this Mac"); return }
            // phones name themselves with a UUID; anything else could collide with this Mac's other secrets
            guard let id = o["id"] as? String, UUID(uuidString: id) != nil,
                  let pubB64 = o["pub"] as? String, let pubData = Data(base64Encoded: pubB64),
                  let pub = try? P256.KeyAgreement.PublicKey(rawRepresentation: pubData) else { reject("Bad hello"); return }
            deviceID = id
            deviceName = String(((o["name"] as? String) ?? "iPhone").prefix(60))
            deviceOS = (o["os"] as? String).flatMap { ["ios", "android"].contains($0) ? $0 : nil }
            deviceModel = (o["model"] as? String).map { String($0.prefix(60)) }
            clientPub = pub
            let known = server.secret(for: id) != nil
            // newer iPhones send salted hashes of the iCloud computers they know (not the ids themselves)
            let sameCloud = ((o["cloud"] as? [String]) ?? []).contains(RemoteServer.macID) || {
                guard let salt = (o["cloudSalt"] as? String).flatMap({ Data(base64Encoded: $0) }), salt.count >= 16 else { return false }
                let mine = SHA256.hash(data: salt + Data(RemoteServer.macID.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
                return ((o["cloudH"] as? [String]) ?? []).contains(mine)
            }()
            // a phone holding this Mac's pair-from-anywhere code (no iCloud: Android) is expected from the internet
            let invited = known ? nil : (o["invite"] as? String).flatMap { Relay.shared.inviteToken(for: $0) }
            if let p = internetPeer { server.record("Internet", "Hello from \(deviceName) at \(p) (\(known ? "paired" : "not paired"))") }
            // From the internet, a phone this Mac has never paired gets nothing back, not even our name:
            // to a scanner the port looks dead. (Pairing happens only on the home network anyway.)
            if !known && !ToolHub.overLAN(self) && !sameCloud && invited == nil {
                DispatchQueue.main.async { RemoteServer.shared.record("Internet", "Ignored an unknown device") }
                close(); return
            }
            // one new phone at a time, and none while pairing is paused after wrong codes
            if !known && !sameCloud, let why = server.pairingRefusal(self) {
                server.record(deviceName, "Pairing refused: \(why)")
                reject(why); return
            }
            sendPlain(["t": "hello", "v": 1, "name": Host.current().localizedName ?? "Mac", "macID": RemoteServer.macID,
                       "pub": serverPubRaw.base64EncodedString(), "nonce": nonce.base64EncodedString(),
                       "paired": known, "mode": server.access(for: deviceID).rawValue, "pake": 1])
            // Same iCloud account? The phone read our pairing key from the private database: no code needed.
            cloudCandidate = !known && sameCloud
            inviteToken = cloudCandidate ? nil : invited
            if !known && !cloudCandidate && inviteToken == nil {
                // A new phone pairs with a code only on the same network: nobody on the internet can pop the code up.
                guard ToolHub.overLAN(self) else { reject("Pair on the same Wi-Fi first (or sign the phone into the same iCloud account)"); return }
                let fp = SHA256.hash(data: serverPubRaw).prefix(8).map { String(format: "%02x", $0) }.joined()
                let p = server.beginPairing(self, fingerprint: fp)
                code = p.code
                pairToken = p.token
            }

        case "repair":
            // A phone this Mac knows, that forgot its key (Forget on the phone): pair it again, by the same rules as a
            // new phone (same Wi-Fi, Allow on the Mac, then the code). The old key stays until the new pairing replaces it.
            guard deviceID != nil, clientPub != nil, code == nil, inviteToken == nil else { return }
            guard ToolHub.overLAN(self) else { reject("Pair on the same Wi-Fi first"); return }
            if let why = server.pairingRefusal(self) { server.record(deviceName, "Pairing refused: \(why)"); reject(why); return }
            server.record(deviceName, "Asked to pair again (forgotten on the phone)")
            let fp = SHA256.hash(data: serverPubRaw).prefix(8).map { String(format: "%02x", $0) }.joined()
            let p = server.beginPairing(self, fingerprint: fp)
            code = p.code
            pairToken = p.token

        case "auth":
            guard let id = deviceID, let secret = server.secret(for: id),
                  let macB64 = o["mac"] as? String, let mac = Data(base64Encoded: macB64),
                  HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: transcript("auth"), using: SymmetricKey(data: secret))
            else { reject("This iPhone isn't paired with this Mac any more"); return }
            unlock(with: secret)
            sendSecure(["t": "ready", "body": RemoteAPI.hello(mode: server.access(for: deviceID))])
            server.authenticated(self)

        case "cloudPair":
            guard cloudCandidate, let id = deviceID, let clientPub,
                  let proof = (o["proof"] as? String).flatMap({ Data(base64Encoded: $0) }) else { reject("Not pairing"); return }
            let cloud = CloudPresence.cloudSecret
            guard HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: transcript("cloudpair"), using: SymmetricKey(data: cloud)),
                  let shared = try? eph.sharedSecretFromKeyAgreement(with: clientPub) else {
                reject("This iPhone isn't on the same iCloud account"); return
            }
            let secretData = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: cloud, sharedInfo: Data("triage-pair-v1".utf8),
                                                            outputByteCount: 32).withUnsafeBytes { Data($0) }
            guard server.storePairing(id: id, name: deviceName, secret: secretData) else { reject(Self.noKey); return }
            server.record(deviceName, "Paired through iCloud")
            unlock(with: secretData)
            sendSecure(["t": "ready", "body": RemoteAPI.hello(mode: server.access(for: deviceID))])
            server.authenticated(self)

        case "pair":
            if let n = (o["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { deviceName = String(n.prefix(40)) }
            if (o["invite"] as? Bool) == true { pairInvited(o); return }
            if let y = (o["pake"] as? String).flatMap({ Data(base64Encoded: $0) }) { pairTyped(y); return }
            guard let code, let token = pairToken, let id = deviceID, let clientPub,
                  let proofB64 = o["proof"] as? String, let proof = Data(base64Encoded: proofB64) else { reject("Not pairing"); return }
            // scanned QR: the 128-bit token keys the proof (nothing to guess or crack); typed: the 6-digit code
            let qr = (o["qr"] as? Bool) == true
            // a typed code as a plain proof could be cracked offline by someone in the middle: only the PAKE now
            guard qr else { reject("Update Triage on this phone to pair with a typed code, or scan the QR code on the Mac."); return }
            let k = qr ? SymmetricKey(data: token) : SymmetricKey(data: SHA256.hash(data: Data(code.utf8)))
            // before Allow there's no code on screen to guess: say so, and count nothing (else anyone on the network
            // could run up the lockout without the person at the Mac ever seeing a request)
            guard pairAllowed else { sendPlain(["t": "error", "error": "Click Allow on the Mac first", "retry": true]); return }
            guard HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: transcript(qr ? "pairqr" : "pair"), using: k) else {
                attempts += 1
                let paused = server.pairingFailed(self)
                if paused || attempts >= 3 {
                    DispatchQueue.main.async { self.server.endPairing() }
                    server.record(deviceName, paused ? "Pairing failed: too many wrong codes" : "Pairing failed: wrong code three times")
                    reject(paused ? "Too many wrong codes. Pairing is paused on this Mac." : "Wrong code three times. Start pairing again.")
                } else {
                    sendPlain(["t": "error", "error": "Wrong code", "retry": true])
                }
                return
            }
            guard let shared = try? eph.sharedSecretFromKeyAgreement(with: clientPub) else { reject("Key exchange failed"); return }
            let secret = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: qr ? token : Data(code.utf8),
                                                        sharedInfo: Data("triage-pair-v1".utf8), outputByteCount: 32)
            let secretData = secret.withUnsafeBytes { Data($0) }
            guard server.storePairing(id: id, name: deviceName, secret: secretData) else { reject(Self.noKey); return }
            self.code = nil
            self.pairToken = nil
            unlock(with: secretData)
            sendSecure(["t": "ready", "body": RemoteAPI.hello(mode: server.access(for: deviceID)).merging(["secret": secretData.base64EncodedString()]) { $1 }])
            server.authenticated(self)

        case "pakeConfirm":
            guard let isk = pakeIsk, code != nil, let id = deviceID, let clientPub,
                  let tag = (o["tag"] as? String).flatMap({ Data(base64Encoded: $0) }) else { reject("Not pairing"); return }
            pakeIsk = nil
            guard HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: Data("phone".utf8), using: SymmetricKey(data: isk)) else {
                server.record(deviceName, tag.isEmpty ? "Pairing: the phone says the code didn't match" : "Pairing: the phone's confirmation didn't match")
                _ = wrongCode(); return
            }
            guard let shared = try? eph.sharedSecretFromKeyAgreement(with: clientPub) else { reject("Key exchange failed"); return }
            let secretData = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: isk, sharedInfo: Data("triage-pair-v2".utf8),
                                                            outputByteCount: 32).withUnsafeBytes { Data($0) }
            guard server.storePairing(id: id, name: deviceName, secret: secretData) else { reject(Self.noKey); return }
            self.code = nil
            self.pairToken = nil
            unlock(with: secretData)
            sendSecure(["t": "ready", "body": RemoteAPI.hello(mode: server.access(for: deviceID)).merging(["secret": secretData.base64EncodedString()]) { $1 }])
            server.authenticated(self)

        default:
            reject("Say hello first")
        }
    }

    /// A typed code, as CPace: our share and a tag only the right code reproduces. The phone checks the tag, then
    /// confirms with its own. Each try is one guess for anyone in the middle, and tries are counted here.
    private func pairTyped(_ yPhone: Data) {
        server.record(deviceName, "Pairing: got a typed code")
        guard let code, deviceID != nil, clientPub != nil else {
            reject(code == nil ? "This Mac isn't pairing right now. Start again on the phone." : "Not pairing"); return
        }
        guard pairAllowed else {
            server.record(deviceName, "Pairing: code came before Allow was clicked")
            sendPlain(["t": "error", "error": "Click Allow on the Mac first", "retry": true]); return
        }
        if pakeIsk != nil { pakeIsk = nil; guard wrongCode(quiet: true) else { return } }     // the last try's code was wrong
        let sid = Data(SHA256.hash(data: transcript("pake")))
        guard let side = Cpace.Side(generator: Cpace.generator(code: code, sid: sid)) else { reject("Couldn't start pairing. Try again."); return }
        guard yPhone.count == 32, let k = side.shared(yPhone) else { reject("The phone's pairing key wasn't valid (\(yPhone.count) bytes)"); return }
        let isk = Cpace.isk(sid: sid, yPhone: yPhone, yPc: side.share, k: k)
        pakeIsk = isk
        sendPlain(["t": "pake", "y": side.share.base64EncodedString(), "tag": Cpace.tag(isk, "pc").base64EncodedString()])
    }

    /// One wrong code. Three on this connection, or too many on this Mac, ends pairing. Answers whether to go on.
    private func wrongCode(quiet: Bool = false) -> Bool {
        attempts += 1
        let paused = server.pairingFailed(self)
        if paused || attempts >= 3 {
            DispatchQueue.main.async { self.server.endPairing() }
            server.record(deviceName, paused ? "Pairing failed: too many wrong codes" : "Pairing failed: wrong code three times")
            reject(paused ? "Too many wrong codes. Pairing is paused on this Mac." : "Wrong code three times. Start pairing again.")
            return false
        }
        if !quiet { sendPlain(["t": "error", "error": "Wrong code", "retry": true]) }
        return true
    }

    /// Pair from anywhere: the code made in Settings stands in for the 6-digit one, its proof bound to both keys.
    private func pairInvited(_ o: [String: Any]) {
        guard let token = inviteToken, let id = deviceID, let clientPub,
              let proof = (o["proof"] as? String).flatMap({ Data(base64Encoded: $0) }) else { reject("Not pairing"); return }
        guard HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: transcript("pairinvite"), using: SymmetricKey(data: token)),
              let shared = try? eph.sharedSecretFromKeyAgreement(with: clientPub) else {
            Relay.shared.inviteFailed()
            _ = server.pairingFailed(self)
            server.record(deviceName, "Pairing from anywhere failed: wrong code")
            reject("That code didn't match. Make a new one on the Mac.")
            return
        }
        let secretData = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: token, sharedInfo: Data("triage-pair-v1".utf8),
                                                        outputByteCount: 32).withUnsafeBytes { Data($0) }
        Relay.shared.inviteUsed()
        inviteToken = nil
        guard server.storePairing(id: id, name: deviceName, secret: secretData) else { reject(Self.noKey); return }
        server.record(deviceName, "Paired from anywhere with a code")
        unlock(with: secretData)
        sendSecure(["t": "ready", "body": RemoteAPI.hello(mode: server.access(for: deviceID))])
        server.authenticated(self)
    }

    /// Fresh key for this connection: ECDH of two throwaway keys, salted with the pairing secret and this Mac's nonce.
    private func unlock(with secret: Data) {
        guard let clientPub, let shared = try? eph.sharedSecretFromKeyAgreement(with: clientPub) else { return }
        key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: secret + nonce,
                                             sharedInfo: Data("triage-session-v1".utf8), outputByteCount: 32)
    }

    // MARK: Requests

    private func handleSecure(_ data: Data) {
        guard let key, let box = try? ChaChaPoly.SealedBox(combined: data),
              let plain = try? ChaChaPoly.open(box, using: key),
              let req = (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any] else { reject("Couldn't decrypt"); return }
        let seq = (req["n"] as? Int) ?? 0
        guard seq > lastSeq else { return }          // replayed frame
        lastSeq = seq
        let rid = req["id"] ?? seq
        let op = req["op"] as? String ?? ""
        let args = req["args"] as? [String: Any] ?? [:]

        if op == "input" {                         // the hot path: no reply, no main thread
            if server.access(for: deviceID) == .full, License.reallyUnlocked, let ev = args["events"] as? [[String: Any]] {
                if RemoteInput.trusted { RemoteInput.handle(ev) } else { RemoteInput.askForAccess() }
            }
            return
        }
        if op == "subscribe" {
            subscribed = (args["vitals"] as? Bool) ?? true
            server.subscriptionChanged()
            sendSecure(["t": "reply", "id": rid, "ok": true, "data": [:] as [String: Any]])
            return
        }
        RemoteAPI.perform(op, args, session: self, mode: server.access(for: deviceID)) { [weak self] result in
            guard let self else { return }
            self.server.queue.async {
                switch result {
                case .success(let d): self.sendSecure(["t": "reply", "id": rid, "ok": true, "data": d])
                case .failure(let e): self.sendSecure(["t": "reply", "id": rid, "ok": false, "error": e.message])
                }
            }
        }
    }
}

// MARK: - What the phone can ask for

struct RemoteError: Error { let message: String }

enum RemoteAPI {
    typealias Done = (Result<[String: Any], RemoteError>) -> Void

    static func hello(mode: RemoteMode) -> [String: Any] {
        var d = info()
        d["mode"] = mode.rawValue
        d["ops"] = allOps + (mode == .full ? Array(writeOps) : [])
        d["reach"] = Reach.card()
        d["away"] = AwayCheck.now().wire        // "Ready for away?": the phone shows the same verdict
        License.stamp(&d)
        return d
    }

    static func perform(_ op: String, _ a: [String: Any], session s: RemoteSession, mode: RemoteMode, done: @escaping Done) {
        DispatchQueue.main.async {
            // `rename` without a path is an older phone renaming itself (now `renameDevice`)
            let deviceRename = op == "renameDevice" || (op == "rename" && a["path"] == nil)
            // the free tier is vitals and looking around; control, file actions, tools and AI alerts need Pro (or the
            // trial) on this Mac. One list (License.freeOps), and a line the phone turns into its locked card.
            if let no = License.refusal(op, a) { done(.failure(RemoteError(message: no))); return }
            // View only is an allow-list: only the looking-around ops run; anything else, including an op added later
            // and forgotten on a list, needs Full control
            if mode != .full && !deviceRename && !allOps.contains(op) {
                done(.failure(RemoteError(message: "This Mac only allows viewing. Turn on Full control in Triage › Settings › Phone.")))
                return
            }
            // View only: your home folder, minus dotfiles and Library, for every op that names a place or answers with paths
            var done = done
            if mode != .full, scopedOps.contains(op) {
                let named = ["path", "root", "scope", "dir"].compactMap { a[$0] as? String } + ((a["paths"] as? [String]) ?? [])
                if (named.isEmpty && (op == "fetch" || op == "thumb")) || named.contains(where: { !viewable($0) }) {
                    done(.failure(RemoteError(message: "With View only, the iPhone sees your home folder (not Library or hidden files). Turn on Full control to see more.")))
                    return
                }
                let inner = done
                done = { r in inner(r.map { scrub($0) as? [String: Any] ?? $0 }) }
            }
            if deviceRename {
                // the phone's own name for itself (iOS won't tell apps the real one)
                let n = String(((a["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                if !n.isEmpty { s.deviceName = n; RemoteServer.shared.authenticated(s) }
                done(.success(["name": s.deviceName]))
                return
            }
            switch op {
            case "vitals": done(.success(vitals()))
            case "wake":     // a phone asking this Mac to wake another computer on the same network (an iPhone can't broadcast)
                RemoteServer.shared.record(s.deviceName, "Asked to wake \(a["name"] as? String ?? "a computer")")
                done(.success(["sent": Wake.send(mac: a["mac"] as? String ?? "", bcast: a["bcast"] as? String)]))
            case "license": license(a, s, done)
            case "info": done(.success(info()))
            case "appProcesses":
                // what one row of Apps is made of: every process under it, biggest first
                guard let app = SystemMonitor.shared.topByCPU.first(where: { $0.id == (a["id"] as? String ?? "") }) else {
                    done(.failure(RemoteError(message: "That app isn't running any more"))); return
                }
                let list: [[String: Any]] = app.processes.sorted { $0.memory > $1.memory }.prefix(200).map {
                    ["pid": Int($0.pid), "name": $0.name, "title": $0.name, "cpu": $0.cpu, "memory": Double($0.memory),
                     "critical": RemoteAPI.critical(pid: $0.pid, name: $0.name)]
                }
                done(.success(["id": app.id, "name": app.name, "processes": list]))
            case "endProcess":
                guard let pid = (a["pid"] as? Int).flatMap({ pid_t(exactly: $0) }), pid > 1 else { done(.failure(RemoteError(message: "Which process?"))); return }
                var buf = [CChar](repeating: 0, count: 256)
                proc_name(pid, &buf, 256)
                let name = String(cString: buf)
                guard !RemoteAPI.critical(pid: pid, name: name) else {
                    done(.failure(RemoteError(message: "\(name) is part of macOS, so Triage won't end it"))); return
                }
                guard kill(pid, (a["force"] as? Bool) == true ? SIGKILL : SIGTERM) == 0 else {
                    done(.failure(RemoteError(message: "macOS didn't let Triage end \(name)"))); return
                }
                RemoteServer.shared.record(s.deviceName, "Ended \(name) (process \(pid))")
                done(.success([:]))
            case "apps":
                // the 60 busiest by processor and the 60 biggest by memory, so the phone's Memory view keeps its rows
                let all = SystemMonitor.shared.topByCPU
                var seen = Set<String>()
                let pick = (Array(all.prefix(60)) + Array(all.sorted { $0.memory > $1.memory }.prefix(60))).filter { seen.insert($0.id).inserted }
                done(.success(["apps": pick.map(appDict)]))
            case "list": list(a, full: mode == .full, done)
            case "search":
                let scope = (a["scope"] as? String).map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
                RemoteSearch.run((a["q"] as? String) ?? "", limit: min(max((a["limit"] as? Int) ?? 80, 1), 300), scope: scope) { done(.success(["hits": $0])) }
            case "keepAwake":
                let on = (a["on"] as? Bool) ?? true
                RemoteServer.shared.setKeepAwake(on, by: s.deviceName)
                done(.success(["keepAwake": RemoteServer.shared.keepAwake]))
            case "quitApp": quitApp(a, s, done)
            case "trash": trash(a, s, done)
            case "emptyTrash":
                guard (a["confirm"] as? String) == "EMPTY" else { done(.failure(RemoteError(message: "Confirm on the phone first"))); return }
                FileOps.emptyTrash()
                RemoteServer.shared.record(s.deviceName, "Emptied the Trash")
                done(.success([:]))
            default:
                if !desktop(op, a, s, done) && !undoOps(op, a, s, done) && !more(op, a, s, done) && !tools(op, a, s, done) { done(.failure(RemoteError(message: "Unknown request \(op)"))) }
            }
        }
    }

    // MARK: Readings

    static func vitals() -> [String: Any] {
        let m = SystemMonitor.shared, s = m.snap
        var d: [String: Any] = [
            "t": Date().timeIntervalSince1970, "bpm": m.bpm, "bpmHistory": m.bpmHistory,
            "cpu": s.cpu, "cpuHistory": m.cpuHistory,
            "memUsed": s.memUsed, "memTotal": s.memTotal, "memApp": s.memApp, "memWired": s.memWired,
            "memCompressed": s.memCompressed, "swap": s.swapUsed, "pressure": s.pressureLevel,
            "netIn": s.netIn, "netOut": s.netOut, "diskFree": s.diskFree, "diskTotal": s.diskTotal,
            "thermal": s.thermal.rawValue, "uptime": MacFacts.uptime,
            "keepAwake": RemoteServer.shared.keepAwake,
            "top": m.topByCPU.prefix(6).map(appDict),
        ]
        License.stamp(&d)
        if let h = m.heart {
            d["health"] = h.health
            d["status"] = h.status
            d["factors"] = h.factors.map { ["id": $0.id, "channel": $0.channel, "label": $0.label, "stress": $0.stress,
                                            "reading": $0.reading, "cause": $0.cause ?? ""] }
        }
        if let b = s.battery {
            d["battery"] = ["percent": b.percent, "charging": b.charging, "onAC": b.onAC,
                            "minutesLeft": b.minutesLeft ?? -1, "cycles": b.cycles ?? -1, "health": b.health ?? -1]
        }
        return d
    }

    static func info() -> [String: Any] {
        var d: [String: Any] = ["name": Host.current().localizedName ?? "Mac", "model": MacFacts.model, "chip": MacFacts.chip,
                                "os": MacFacts.macOS, "boot": MacFacts.bootDate.timeIntervalSince1970,
                                "memTotal": ProcessInfo.processInfo.physicalMemory, "home": NSHomeDirectory(),
                                "user": NSFullUserName(), "theme": ThemeStore.shared.themeID]
        if let setup = MacFacts.setupDate { d["setup"] = setup.timeIntervalSince1970 }
        return d
    }

    /// macOS itself (or Triage): ending one of these logs you out, blanks the screen, or crashes the Mac.
    static func critical(pid: pid_t, name: String) -> Bool {
        pid <= 1 || pid == getpid() || ["kernel_task", "launchd", "WindowServer", "loginwindow", "logd", "opendirectoryd", "securityd",
                                         "coreservicesd", "configd", "mds", "UserEventAgent", "Triage"].contains(name)
    }

    static func appDict(_ a: AppUsage) -> [String: Any] {
        ["id": a.id, "name": a.name, "cpu": a.cpu, "memory": a.memory, "processes": a.processes.count,
         "system": !a.canQuit, "bundle": a.bundlePath ?? ""]
    }

    // MARK: Files

    private static let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .totalFileAllocatedSizeKey,
                                                 .contentModificationDateKey, .isHiddenKey, .isPackageKey, .contentTypeKey]

    static func entry(_ u: URL) -> [String: Any] {
        let v = try? u.resourceValues(forKeys: Set(keys))
        var d: [String: Any] = ["name": u.lastPathComponent, "path": u.path,
                                "dir": (v?.isDirectory ?? false) && !(v?.isPackage ?? false)]
        if let s = v?.fileSize ?? v?.totalFileAllocatedSize { d["size"] = s }
        if let m = v?.contentModificationDate { d["modified"] = m.timeIntervalSince1970 }
        if let t = v?.contentType { d["type"] = t.identifier }
        d["trashable"] = trashable(u.path)
        return d
    }

    static func list(_ a: [String: Any], full: Bool, _ done: @escaping Done) {
        let path = (a["path"] as? String).map { ($0 as NSString).expandingTildeInPath } ?? NSHomeDirectory()
        let hidden = ((a["hidden"] as? Bool) ?? false) && full
        DispatchQueue.global(qos: .userInitiated).async {
            let u = URL(fileURLWithPath: path)
            do {
                let items = try FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: keys,
                                                                        options: hidden ? [] : [.skipsHiddenFiles])
                let entries = items.prefix(3000).map(entry).sorted {
                    let d0 = $0["dir"] as? Bool ?? false, d1 = $1["dir"] as? Bool ?? false
                    if d0 != d1 { return d0 }
                    return ($0["name"] as? String ?? "").localizedStandardCompare($1["name"] as? String ?? "") == .orderedAscending
                }
                done(.success(["path": u.path, "parent": u.deletingLastPathComponent().path, "entries": entries]))
            } catch {
                done(.failure(RemoteError(message: "Can't open \(u.lastPathComponent): \(error.localizedDescription)")))
            }
        }
    }

    /// Ops that name places on disk or answer with file paths.
    static let scopedOps: Set<String> = ["list", "fetch", "thumb", "search", "toolDiskMap", "toolScan", "renamePreview", "convertTargets"]

    /// Drops every listed item whose path a View-only phone may not see (search hits, disk map, scan results).
    static func scrub(_ v: Any) -> Any {
        switch v {
        case let d as [String: Any]: return d.mapValues(scrub)
        case let list as [Any]:
            return list.filter { !((($0 as? [String: Any])?["path"] as? String).map { !viewable($0) } ?? false) }.map(scrub)
        default: return v
        }
    }

    /// What a View-only phone may look at: your home folder, never Library (except iCloud Drive) or dotfiles.
    static func viewable(_ raw: String) -> Bool {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        let p = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath).standardizedFileURL.resolvingSymlinksInPath().path
        guard p == home || p.hasPrefix(home + "/") else { return false }
        let parts = p.dropFirst(home.count).split(separator: "/").map(String.init)
        if parts.contains(where: { $0.hasPrefix(".") }) { return false }
        if parts.first == "Library" && !(parts.count >= 3 && parts[1] == "Mobile Documents") { return false }
        return true
    }

    /// Only things inside your home folder, never a top-level folder itself, never Library (except caches) or dotfiles.
    static func trashable(_ raw: String) -> Bool {
        let home = NSHomeDirectory()
        let u = URL(fileURLWithPath: raw).standardizedFileURL
        let parent = u.deletingLastPathComponent().resolvingSymlinksInPath().path
        let p = parent + "/" + u.lastPathComponent
        guard p.hasPrefix(home + "/") else { return false }
        let parts = p.dropFirst(home.count + 1).split(separator: "/").map(String.init)
        guard let top = parts.first else { return false }
        if parts.contains(where: { $0.hasPrefix(".") }) { return false }
        if parts.count == 1 && ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures",
                                "Public", "Applications", "Projects"].contains(top) { return false }
        if top == "Library" && !(parts.count > 2 && parts[1] == "Caches") { return false }
        return true
    }

    static func trash(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        let paths = (a["paths"] as? [String]) ?? []
        guard !paths.isEmpty, paths.count <= 500 else { done(.failure(RemoteError(message: "Pick between 1 and 500 items"))); return }
        DispatchQueue.global(qos: .userInitiated).async {
            // Duplicate Finder: whatever the phone ticked, one copy of every file stays
            var paths = paths
            var trashed: [String] = [], failed: [[String: String]] = [], moves: [Moved] = []
            // (only copies that are really there count: one deleted a minute ago can't be the one that stays)
            for g in a["groups"] as? [[String]] ?? [] {
                let real = g.filter { FileManager.default.fileExists(atPath: $0) }
                if real.allSatisfy({ paths.contains($0) }), let k = real.first { paths.removeAll { $0 == k }; failed.append(["path": k, "error": "It's the last copy, so it stays"]) }
            }
            for p in paths {
                guard trashable(p) else { failed.append(["path": p, "error": "Protected location"]); continue }
                do {
                    let u = URL(fileURLWithPath: p)
                    var at: NSURL?
                    try FileManager.default.trashItem(at: u, resultingItemURL: &at)
                    trashed.append(p)
                    if let at { moves.append(Moved(from: u, to: at as URL)) }
                } catch {
                    failed.append(["path": p, "error": error.localizedDescription])
                }
            }
            Tally.trashed(moves); if !(a["groups"] as? [[String]] ?? []).isEmpty { Tally.count("space.copies", moves.count) }
            DispatchQueue.main.async {
                for p in trashed { RemoteServer.shared.record(s.deviceName, "Moved to Trash: \(p.replacingOccurrences(of: NSHomeDirectory(), with: "~"))") }
                done(.success(undoable(["trashed": trashed, "failed": failed], "Moved \(trashed.count) item\(trashed.count == 1 ? "" : "s") to the Trash", moves)))
            }
        }
    }

    static func quitApp(_ a: [String: Any], _ s: RemoteSession, _ done: @escaping Done) {
        guard let id = a["id"] as? String, let app = SystemMonitor.shared.apps.first(where: { $0.id == id }) else {
            done(.failure(RemoteError(message: "That app isn't running any more"))); return
        }
        guard app.canQuit, app.bundlePath != Bundle.main.bundlePath else {
            done(.failure(RemoteError(message: "\(app.name) can't be quit from the phone"))); return
        }
        let force = (a["force"] as? Bool) ?? false
        if force, !app.isSimulator { app.processes.filter { $0.pid > 1 }.forEach { kill($0.pid, SIGKILL) }; Tally.count("apps.forced") } else { SystemMonitor.shared.quit(app) }
        RemoteServer.shared.record(s.deviceName, (force ? "Force quit " : "Quit ") + app.name)
        done(.success(["quit": app.name]))
    }

    /// JSONSerialization chokes on non-finite doubles; scrub them.
    static func jsonSafe(_ v: Any) -> Any {
        switch v {
        case let d as Double: return d.isFinite ? d : 0
        case let a as [Any]: return a.map(jsonSafe)
        case let m as [String: Any]: return m.mapValues(jsonSafe)
        default: return v
        }
    }
}

// MARK: - Smart Search for the phone (same parser as ⌘Space search, one-shot)

final class RemoteSearch: NSObject {
    private static var live = Set<RemoteSearch>()
    private let query = NSMetadataQuery()
    private var parsed = SmartQuery()
    private var limit = 80
    private var done: (([[String: Any]]) -> Void)?

    static func run(_ text: String, limit: Int, scope: URL? = nil, done: @escaping ([[String: Any]]) -> Void) {
        var p = SmartParser.parse(text)
        if let scope, p.scope == nil { p.scope = scope }
        guard p.hasCriteria || scope != nil, let pred = NSPredicate(fromMetadataQueryString: p.metadataQuery) else { done([]); return }
        let r = RemoteSearch()
        r.parsed = p; r.limit = limit; r.done = done
        r.query.predicate = pred
        r.query.searchScopes = p.scope.map { [$0] } ?? [NSMetadataQueryUserHomeScope]
        live.insert(r)
        NotificationCenter.default.addObserver(r, selector: #selector(finished), name: .NSMetadataQueryDidFinishGathering, object: r.query)
        r.query.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak r] in r?.finished() }
    }

    private static let junk = ["/Library/Caches/", "/node_modules/", "/DerivedData/", "/Library/Containers/",
                               "/Library/Group Containers/", "/.Trash/", "/Library/Developer/"]

    @objc private func finished() {
        guard let done else { return }
        self.done = nil
        query.stop()
        NotificationCenter.default.removeObserver(self)
        var out: [(hit: [String: Any], size: Int64, date: Double)] = []
        for i in 0..<min(query.resultCount, 4000) {
            guard let item = query.result(at: i) as? NSMetadataItem,
                  let path = item.value(forAttribute: "kMDItemPath") as? String,
                  !path.contains("/."), !Self.junk.contains(where: { path.contains($0) }) else { continue }
            let size = (item.value(forAttribute: "kMDItemFSSize") as? NSNumber)?.int64Value ?? 0
            let mod = (item.value(forAttribute: "kMDItemFSContentChangeDate") as? Date) ?? .distantPast
            let used = item.value(forAttribute: "kMDItemLastUsedDate") as? Date
            var h: [String: Any] = ["name": (item.value(forAttribute: "kMDItemDisplayName") as? String) ?? (path as NSString).lastPathComponent,
                                    "path": path, "size": size, "modified": mod.timeIntervalSince1970,
                                    "trashable": RemoteAPI.trashable(path)]
            if let t = item.value(forAttribute: "kMDItemContentType") as? String { h["type"] = t }
            if let used { h["used"] = used.timeIntervalSince1970 }
            out.append((h, size, (used ?? mod).timeIntervalSince1970))
        }
        switch parsed.order {
        case "size-desc": out.sort { $0.size > $1.size }
        case "size-asc": out.sort { $0.size < $1.size }
        case "date-asc": out.sort { $0.date < $1.date }
        default: out.sort { $0.date > $1.date }
        }
        done(out.prefix(limit).map(\.hit))
        Self.live.remove(self)
    }
}

// MARK: - Keychain for pairing secrets

enum RemoteKeychain {
    static let service = "com.alenlvovich.triage.remote"

    /// True once the Keychain really holds it.
    @discardableResult static func set(_ d: Data, for account: String) -> Bool {
        if Shots.active { return false }
        delete(account)
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                  kSecAttrLabel: "Triage iPhone pairing"]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ account: String) -> Data? {
        if Shots.active { return nil }       // pictures never touch your keys, and never wait on macOS asking about them
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func delete(_ account: String) {
        if Shots.active { return }
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - The code on the Mac's screen, Apple TV style

final class PairingHUD {
    static let shared = PairingHUD()
    private var panel: NSPanel?

    func show(_ req: RemoteServer.PairingRequest) {
        hide()
        let host = NSHostingView(rootView: PairingCard(req: req))
        let size = host.fittingSize
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.maxY - size.height - 40))
        }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; p.animator().alphaValue = 1 }
        panel = p
    }

    func hide() {
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; p.animator().alphaValue = 0 }, completionHandler: { p.orderOut(nil) })
    }
}

private struct PairingCard: View {
    let req: RemoteServer.PairingRequest
    private let green = Color(hex6: 0x2BF59A)

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Icon("iphone.radiowaves.left.and.right").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(green)
                Text("\(req.device) wants to connect").font(.system(size: 14, weight: .semibold))
            }
            if req.allowed {
                if let qr = Self.qr(req.qr) {
                    Image(decorative: qr, scale: 1).interpolation(.none).resizable().frame(width: 168, height: 168)
                        .padding(10).background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Text("Scan this with Triage on your iPhone, or type the code:")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink2).multilineTextAlignment(.center)
                Text(req.code.prefix(3) + " " + req.code.suffix(3))
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .kerning(4)
                    .foregroundStyle(green)
                    .shadow(color: green.opacity(0.6), radius: 10)
                Button("Not now") { RemoteServer.shared.cancelPairing() }
                    .buttonStyle(.normal).controlSize(.small)
            } else {
                Text("Only allow a phone you're holding right now. The code shows after you click Allow.")
                    .font(.system(size: 12)).foregroundStyle(Theme.ink2).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("Not now") { RemoteServer.shared.cancelPairing() }
                        .buttonStyle(.normal)
                    Button("Allow") { RemoteServer.shared.allowPairing() }
                        .buttonStyle(.main).tint(green)
                }
                .controlSize(.regular)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 20)
        .frame(width: 360)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(Color(hex6: 0x0E1513).opacity(0.85), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(green.opacity(0.35), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    /// Black-on-white QR, one pixel per module (scaled up without smoothing).
    static func qr(_ text: String) -> CGImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(text.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }
}


/// The Mac's own sign-in sheets (password, Touch ID, passkeys). macOS ignores clicks and typing that apps send to
/// them, on purpose, so the phone can't answer them; it can only say they're there.
enum PromptWatch {
    private static let owners: [String: String] = [
        "SecurityAgent": "macOS", "coreautha": "macOS", "AuthenticationServicesAgent": "A website",
        "LocalAuthenticationRemoteService": "macOS", "AuthenticationServicesHelper": "A website",
    ]

    /// Who's asking ("macOS", "A website"), or nil when no such sheet is on screen. The lock screen's own box doesn't count:
    /// the phone can type in that one.
    static func current() -> String? {
        guard (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool != true else { return nil }
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for w in list {
            // these programs keep small windows of their own around after the sheet has gone
            if let owner = w[kCGWindowOwnerName as String] as? String, let who = owners[owner], let b = w[kCGWindowBounds as String] as? [String: Double],
               (b["Width"] ?? 0) > 150, (b["Height"] ?? 0) > 80, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 { return who }
        }
        return nil
    }
}
