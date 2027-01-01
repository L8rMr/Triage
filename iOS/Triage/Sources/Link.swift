import Foundation
import Network
import Combine
import CryptoKit
import Security
import UIKit
import SwiftUI
import UniformTypeIdentifiers

// The phone's side of Triage Remote. Mirrors RemoteServer.swift on the Mac:
// hello ⇄ hello → pair (6-digit code) | auth (stored secret) → ChaChaPoly frames.

struct LinkError: Error, LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

struct FoundMac: Identifiable, Hashable {
    let id: String          // Bonjour service name = the Mac's name
    let endpoint: NWEndpoint
    var quic = false        // the direct internet door (QUIC through a punched hole)
    var localPort: UInt16?  // QUIC must leave from the port STUN saw, or the hole doesn't match
    var local: NWEndpoint?  // …and from the same address family/interface
    var os = "mac"          // "mac" or "windows", from the Bonjour TXT record
    var tls = false         // TLS around the WebSocket (the router door)
}

/// Every computer this phone has used (Macs and PCs), newest first, so you can flip between them.
struct Computer: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var os: String          // "mac" or "windows"
    var last: Date
    /// The computer's own id (its macID): what pairing, cards and Forget go by. A name can change or repeat.
    var mac: String?
    var isPC: Bool { os == "windows" }
    var symbol: String { isPC ? "pc" : "laptopcomputer" }
    var kind: String { isPC ? "PC" : "Mac" }
}

enum Computers {
    static var all: [Computer] {
        get { (UserDefaults.standard.data(forKey: "link.computers")).flatMap { try? JSONDecoder().decode([Computer].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "link.computers") }
    }
    static func note(_ name: String, os: String, mac: String? = nil) {
        // the same computer under a new name (renamed): carry this phone's nickname, place and default over
        if let mac, let old = all.first(where: { $0.mac == mac && $0.name != name })?.name {
            if let n = nicks[old] { setNick(name, n); setNick(old, nil) }
            order = order.map { $0 == old ? name : $0 }
            if defaultName == old { defaultName = name }
        }
        var l = all.filter { $0.name != name && (mac == nil || $0.mac != mac) }
        l.insert(Computer(name: name, os: os, last: Date(), mac: mac ?? all.first { $0.name == name }?.mac), at: 0)
        all = Array(l.prefix(12))
        AppShortcuts.update()
    }
    static func forget(_ name: String) {
        all = all.filter { $0.name != name }
        setNick(name, nil); order = order.filter { $0 != name }
        if defaultName == name { defaultName = nil }
    }
    /// The computer's id, from this list or its saved card.
    static func mac(of name: String) -> String? { all.first { $0.name == name }?.mac ?? Cards.all.first { $0.name == name }?.id }
    /// Forget means everything: the pairing key (by the computer's id), its card, and its place in the list.
    static func forgetEverything(name: String, id: String? = nil) {
        if let id = id ?? mac(of: name) {
            Keychain.delete(id)
            PromptKeys.forget(id)
            Cards.forget(id: id)
        }
        Cards.forget(name: name)
        forget(name)
    }
    static func os(of name: String) -> String? { all.first { $0.name == name }?.os }

    // the switcher's own choices (this phone only): a nickname, the order, and which computer opens first
    static var nicks: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "link.nicks") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "link.nicks"); Links.shared.version += 1; AppShortcuts.update() }
    }
    /// What to call it here: your nickname, else the computer's own name.
    static func display(_ name: String) -> String { nicks[name].flatMap { $0.isEmpty ? nil : $0 } ?? pretty(name) }
    /// The computer's own name, tidied: "user's MacBook Air" (macOS's name for a generic account) is just
    /// "MacBook Air", ".local" and "(2)" go, and Windows' made-up "DESKTOP-4F7K2QX" becomes "Windows PC".
    static func pretty(_ raw: String) -> String {
        var n = raw.trimmingCharacters(in: .whitespaces)
        if n.hasSuffix(".local") { n = String(n.dropLast(6)) }
        n = n.replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression)
        if n.range(of: #"^(DESKTOP|LAPTOP|WIN|PC)-[A-Z0-9]{5,}$"#, options: [.regularExpression, .caseInsensitive]) != nil { return "Windows PC" }
        if let r = n.range(of: #"^(.+?)['’]s\s+(.+)$"#, options: .regularExpression) {
            let parts = n[r].split(separator: " ", maxSplits: 1)
            let owner = parts.first.map { $0.replacingOccurrences(of: "’s", with: "").replacingOccurrences(of: "'s", with: "").lowercased() } ?? ""
            if ["user", "admin", "administrator", "owner", "mac", "apple", "me", "guest"].contains(owner), parts.count == 2 { return String(parts[1]) }
            return n.replacingOccurrences(of: "'s ", with: "’s ")
        }
        return n.isEmpty ? raw : n
    }
    static func setNick(_ name: String, _ nick: String?) {
        var n = nicks
        let t = nick?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if t.isEmpty || t == name { n[name] = nil } else { n[name] = String(t.prefix(40)) }
        nicks = n
    }
    static var order: [String] {
        get { UserDefaults.standard.stringArray(forKey: "link.order") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "link.order"); Links.shared.version += 1; AppShortcuts.update() }
    }
    static var defaultName: String? {
        get { UserDefaults.standard.string(forKey: "link.default") }
        set { UserDefaults.standard.set(newValue, forKey: "link.default"); Links.shared.version += 1 }
    }
    /// The order you chose, then the rest newest first.
    static func sorted(_ names: [String]) -> [String] {
        let o = order, last = Dictionary(all.map { ($0.name, $0.last) }, uniquingKeysWith: { a, _ in a })
        return names.sorted { a, b in
            let ia = o.firstIndex(of: a) ?? Int.max, ib = o.firstIndex(of: b) ?? Int.max
            return ia != ib ? ia < ib : (last[a] ?? .distantPast) > (last[b] ?? .distantPast)
        }
    }
    static func move(_ name: String, in names: [String], by d: Int) {
        var l = sorted(names)
        guard let i = l.firstIndex(of: name) else { return }
        let j = max(0, min(l.count - 1, i + d)); guard i != j else { return }
        l.remove(at: i); l.insert(name, at: j)
        order = l
    }
}

/// Words that depend on which kind of computer you're connected to.
enum W {
    /// Which kind of computer: the live link's word first, then what this phone remembers about the one it's reaching
    /// for (so "Not connected to your PC" stays right while reconnecting, before the computer has said hello).
    static var pc: Bool {
        let l = MacLink.shared
        if l.phase == .ready { return l.platform == "windows" }
        return Computers.os(of: l.macName).map { $0 == "windows" } ?? (l.platform == "windows")
    }
    static var mac: String { pc ? "PC" : "Mac" }
    static var trash: String { pc ? "Recycle Bin" : "Trash" }
    static var finder: String { pc ? "File Explorer" : "Finder" }
    static var os: String { pc ? "Windows" : "macOS" }
    /// The computer's page about phones is called "Phone" on a PC.
    static var phonePage: String { "Settings › Phone" }
    /// After something moved to the Trash: undone from here when the computer can, else from its Trash.
    static var putBack: String { MacLink.shared.ops.contains("undoRun") && !pc ? "You can undo it here for a day." : "You can put them back from the \(trash) on the \(mac)." }
    static var symbol: String { pc ? "pc" : "laptopcomputer" }
}

/// One way of reaching the Mac. Tried in order until one answers.
indirect enum Route {
    case aroundVPN(Route)              // the same way in, asking iOS to go out on the phone's own network instead of a VPN tunnel
    case lan(FoundMac)                 // Bonjour on this Wi-Fi
    case address(String, String)       // host, label ("Wi-Fi", "Tailscale")
    case secure(String, String)        // the same, wrapped in TLS (the router door: carriers can't meddle with it)
    case direct(CloudMac)              // the Mac's internet address, when its router forwards the port
    case p2p(CloudMac)                 // straight across the internet, both sides opening their routers (iCloud relays the knock)
    case introduce(CloudMac)           // the same, with Triage's introducer relaying the knock (no iCloud needed)

    var label: String {
        switch self {
        case .lan: return "Wi-Fi"
        case .address(_, let l), .secure(_, let l): return l
        case .direct: return "Internet (QUIC)"
        case .p2p: return "Internet (iCloud knock)"
        case .introduce: return "Internet (introduced)"
        case .aroundVPN(let r): return r.label + " · around the VPN"
        }
    }
}

final class MacBrowser: ObservableObject {
    @Published private(set) var macs: [FoundMac] = []
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = false
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_triage._tcp", domain: nil), using: params)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let list = results.compactMap { r -> FoundMac? in
                guard case let .service(name, _, _, _) = r.endpoint else { return nil }
                var m = FoundMac(id: name, endpoint: r.endpoint)
                if case let .bonjour(txt) = r.metadata, let os = txt["os"] { m.os = os }
                else if let os = Computers.os(of: name) { m.os = os }
                return m
            }.sorted { $0.id < $1.id }
            DispatchQueue.main.async { self?.macs = list }
        }
        b.stateUpdateHandler = { [weak self] st in
            if case .failed = st { DispatchQueue.main.async { self?.browser = nil } }
        }
        b.start(queue: .main)
        browser = b
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}

/// One live connection to one computer. The phone can hold several at once (see Links): the one on screen streams;
/// the others just keep their pulse coming.
final class MacLink: ObservableObject {
    /// The computer on screen right now.
    static var shared: MacLink { Links.shared.active }
    /// This iPhone's own files, behind the same calls: every Files screen given this one works on the phone itself.
    static let phone = MacLink(local: true)
    let local: Bool

    init(local: Bool = false) {
        self.local = local
        guard local else { return }
        macName = "this iPhone"; mode = "full"; phase = .ready; info = decode(["name": "This iPhone", "home": "/"])
    }
    #if targetEnvironment(simulator)
    init(sample: String) { local = false; macName = sample; mode = "full"; phase = .ready }
    #endif
    /// What to call it and its Trash.
    var word: String { local ? "iPhone" : W.mac }
    var trashWord: String { local ? "Trash" : W.trash }

    /// This link is the one on screen (set by Links on main; read from the link's queue for screen frames).
    fileprivate(set) var foreground = true
    /// The computer's theme, kept so switching back to it repaints right away.
    private(set) var macTheme: String?

    enum Phase: Equatable {
        case idle
        case connecting(String)
        case needsCode(wrong: Bool)
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var macName = ""
    /// What to call it on screen: your name for it, or its own, tidied.
    var shown: String { Computers.display(macName) }
    @Published private(set) var mode = "view"
    @Published private(set) var info: MacInfo?
    @Published private(set) var vitals: Vitals?
    @Published private(set) var reconnecting = false
    /// Dialing a computer this phone already uses (the app was closed, or iOS cleared it from memory): keep the
    /// app's screens up with "Reconnecting" instead of the connect screen, as if it never left.
    var rejoining: Bool {
        if case .connecting(let n) = phase, let r = rememberedMac, !r.isEmpty, n == r { return true }
        return false
    }
    /// Bumps every time a (re)connection is ready: screens that stream (the remote desktop) restart on it.
    @Published private(set) var session = 0
    /// How we're talking right now: Wi-Fi, Tailscale, Internet (direct).
    @Published private(set) var route = ""
    /// The computer's pairing HUD: true once someone clicked Allow there (newer computers say so).
    @Published private(set) var pairAllowed = false
    /// Why a scanned pairing QR wasn't used.
    @Published private(set) var scanNote: String?
    /// Will this computer answer away from home? From what it reported on this connection: true when its router
    /// forwards a door (or it says so itself, or we're already in over the internet), false when it's home Wi-Fi
    /// only, nil when it didn't say (an older computer).
    @Published private(set) var worksAway: Bool?
    /// This connection is the first one after pairing: the phone shows the away-from-home verdict once.
    @Published var justPaired = false
    /// The first heartbeat has played for this pairing.
    var beaten = false

    var canEdit: Bool { mode == "full" }

    /// "mac" or "windows": the computer at the other end (a Mac's hello doesn't say, so Mac is the default).
    @Published private(set) var platform = UserDefaults.standard.string(forKey: "link.platform") ?? "mac" {
        didSet { UserDefaults.standard.set(platform, forKey: "link.platform") }
    }
    /// What the computer can do (from its hello). Empty means an older Mac that didn't say: assume everything.
    @Published private(set) var ops: Set<String> = []
    /// The computer is Triage Pro (licensed or in its trial), so this phone is too. Older computers don't say: not Pro.
    @Published private(set) var pro = false
    /// No key there yet: not Pro, or only trying it.
    @Published private(set) var needsKey = false
    /// Days left in the computer's own free trial; nil when it isn't in one.
    @Published private(set) var trialDays: Int?
    var isPC: Bool { platform == "windows" }
    func supports(_ op: String) -> Bool { ops.isEmpty || ops.contains(op) }

    /// The Mac we talk to without asking, once paired.
    // the computer you set to open first (switcher › long-press › Open first), else the last one on screen
    @Published var rememberedMac: String? = UserDefaults.standard.string(forKey: "link.default") ?? UserDefaults.standard.string(forKey: "link.mac") {
        didSet { UserDefaults.standard.set(rememberedMac, forKey: "link.mac") }
    }

    private let q = DispatchQueue(label: "triage.link")
    private var conn: NWConnection?
    private var target: FoundMac?
    private var eph = P256.KeyAgreement.PrivateKey()
    private var serverPub: P256.KeyAgreement.PublicKey?
    private var nonce = Data()
    private(set) var macID: String?
    private var key: SymmetricKey?
    private var seq = 0
    private var pending: [Int: (Result<[String: Any], LinkError>) -> Void] = [:]
    private var wantConnected = false
    private var attempt = 0
    private var plan: [Route] = []         // what's left to try for this connection
    private var cloudMac: CloudMac?        // known through iCloud: lets every reconnect re-plan its way in
    private var gen = 0                    // bumps on every attempt, so stale timers stay quiet
    private var heard = false              // the Mac said hello on this attempt
    private var label = ""

    let deviceID: String = {
        if let s = UserDefaults.standard.string(forKey: "link.deviceID") { return s }
        let s = UUID().uuidString
        UserDefaults.standard.set(s, forKey: "link.deviceID")
        return s
    }()

    /// iOS hides the phone's real name from apps, so it's whatever you call it in Settings.
    /// "iPhone · iOS 27.1": what the computer shows next to this phone's name.
    static var phoneModel: String { "\(UIDevice.current.model) · \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)" }

    var deviceName: String {
        let n = (UserDefaults.standard.string(forKey: "device.name") ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? UIDevice.current.name : n
    }

    // MARK: Connect / disconnect


    static func endpoint(_ host: String) -> NWEndpoint {
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        // "[2600:…]:52384" or a bare IPv6 address
        if h.hasPrefix("["), let close = h.firstIndex(of: "]") {
            let addr = String(h[h.index(after: h.startIndex)..<close])
            let rest = h[h.index(after: close)...]
            let port = rest.hasPrefix(":") ? UInt16(rest.dropFirst()) ?? 52384 : 52384
            return .hostPort(host: NWEndpoint.Host(addr), port: NWEndpoint.Port(rawValue: port)!)
        }
        if h.filter({ $0 == ":" }).count > 1 { return .hostPort(host: NWEndpoint.Host(h), port: 52384) }
        let parts = h.split(separator: ":")
        let port = parts.count == 2 ? UInt16(parts[1]) ?? 52384 : 52384
        let name = String(parts.first ?? Substring(h))
        return .hostPort(host: Resolve.routable(name), port: NWEndpoint.Port(rawValue: port)!)
    }

    func connect(host: String) {
        if isDemo { stopDemo() }
        let h = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty else { return }
        start([.address(h, h.hasPrefix("100.") ? "Tailscale" : "Wi-Fi")], cloud: nil)
    }

    var viaInternet: Bool { route != "Wi-Fi" && !route.isEmpty }

    func connect(_ mac: FoundMac) {
        if isDemo { stopDemo() }
        // Bonjour first; if it's also in iCloud, a dropped Wi-Fi can fall through to the internet.
        let cloud = CloudDirectory.shared.macs.first { $0.name == mac.id }
        start((PathWatch.shared.onWiFi ? [.lan(mac)] : []) + (cloud.map { Self.plan(for: $0, lan: []) } ?? []), cloud: cloud)
    }

    /// From anywhere: this Wi-Fi, the Mac's own Wi-Fi addresses, then straight across the internet.
    func connect(anywhere mac: CloudMac, lan: [FoundMac]) {
        if isDemo { stopDemo() }
        start(Self.plan(for: mac, lan: lan), cloud: mac)
    }

    static func plan(for mac: CloudMac, lan: [FoundMac]) -> [Route] {
        var p: [Route] = []
        if PathWatch.shared.onWiFi, let m = lan.first(where: { $0.id == mac.name }) { p.append(.lan(m)) }
        if PathWatch.shared.onWiFi { p += mac.lan.prefix(2).map { .address("\($0):\(mac.port)", "Wi-Fi") } }
        // Away: QUIC through the router's door first. It's encrypted from the first byte, so carrier middleboxes
        // can't meddle (on cellular they let the TCP door's connection in, then stall the WebSocket). Then the
        // TCP door, IPv6 straight in, QUIC again (a just-woken computer answers the second knock), and (iCloud only) a knock.
        let quic = mac.publicHost != nil && mac.publicPort != nil
        // The home's address changed, and a computer in iCloud behind the same router says what it is now: the same
        // doors there. Freshest word on it, so first.
        if let h = mac.homeNow {
            if quic { var m = mac; m.publicHost = h; p.append(.direct(m)) }
            if let t = mac.tcpPort { p.append(mac.tls ? .secure("\(h):\(t)", "Internet (home's new address)") : .address("\(h):\(t)", "Internet (home's new address)")) }
        }
        if quic { p.append(.direct(mac)) }
        // Triage's introducer: the computer opens its router toward us (needs no iCloud, no port forwarding, no fixed
        // address). Early, so it's tried well inside the time limit; a forwarded door above still wins when it works.
        if mac.rv != nil { p.append(.introduce(mac)) }
        if let h = mac.publicHost, let t = mac.tcpPort { p.append(mac.tls ? .secure("\(h):\(t)", "Internet (secure door)") : .address("\(h):\(t)", "Internet (router door)")) }
        // Behind a work VPN only ordinary HTTPS tends to get out. If you forwarded outside port 443 to this computer
        // yourself (routers often won't let an app ask for it), that's the way in. Pairing proves it's the right one.
        if PathWatch.shared.vpn, mac.tls, let h = mac.publicHost, mac.tcpPort != 443 { p.append(.secure("\(h):443", "Internet (secure door, HTTPS port)")) }
        p += mac.v6.prefix(2).map { .address("[\($0)]:\(mac.port)", "Internet (IPv6)") }
        if quic { p.append(.direct(mac)) }
        if mac.fromCloud { p.append(.p2p(mac)) }
        // A VPN on the phone (a work profile, say) can swallow connections to home. Try every internet way in on the
        // phone's own network first, then through the VPN as usual.
        if PathWatch.shared.vpn {
            var home: [Route] = [], away: [Route] = []
            for r in p {
                switch r {
                case .lan: home.append(r)
                case .address(_, let l): if l == "Wi-Fi" { home.append(r) } else { away.append(r) }
                case .p2p, .introduce: break
                default: away.append(r)
                }
            }
            var around: [Route] = []
            for r in away { around.append(Route.aroundVPN(r)) }
            var rest: [Route] = []
            for r in p {
                if case .lan = r { continue }
                if case .address(_, let l) = r, l == "Wi-Fi" { continue }
                rest.append(r)
            }
            p = home + around + rest
        }
        return p
    }

    /// What happened on the last attempt, way by way (shown when the phone can't get through).
    @Published private(set) var notes: [String] = []
    private func note(_ s: String) { DispatchQueue.main.async { self.notes = Array((self.notes + [s]).suffix(8)) }; ConnLog.shared.add(target?.id ?? macName, s) }

    /// What the phone is doing right now, and since when (shown live on the connect screen).
    @Published private(set) var step = ""
    @Published private(set) var startedAt = Date()
    private func say(_ s: String) { DispatchQueue.main.async { self.step = s } }
    /// A first connection gives up after this long and says why; a link that was up keeps retrying.
    static var giveUpAfter: TimeInterval { PathWatch.shared.vpn ? 28 : 16 }     // a VPN doubles the ways to try
    /// This attempt asks iOS for the phone's own network (cellular or Wi-Fi), not the VPN tunnel. iOS allows it unless
    /// the VPN's owner made the tunnel mandatory; then the attempt fails fast and the normal way is tried next.
    private var aroundVPN = false
    private var connectedOnce = false
    private var startID = 0
    /// The ways in this connection started with, to dial again after the app was in the background.
    private var startPlan: [Route] = []

    /// The computer this connection set out for. Whatever answers must be that one (see the hello check).
    private var wanted: String?
    /// Addresses where another computer answered this round: not tried again until the next start.
    private var wrongHosts: Set<String> = []

    /// "host:port" this way in knocks on (to skip one where another computer answered).
    private static func door(of r: Route) -> String? {
        switch r {
        case .aroundVPN(let i): return door(of: i)
        case .address(let h, _), .secure(let h, _): return h.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        case .direct(let c): return c.publicHost.flatMap { h in c.publicPort.map { "\(h):\($0)" } }
        case .lan, .p2p, .introduce: return nil
        }
    }

    private static func name(of r: Route) -> String? {
        switch r {
        case .aroundVPN(let i): return name(of: i)
        case .lan(let m): return m.id
        case .direct(let c), .p2p(let c), .introduce(let c): return c.name
        case .address, .secure: return nil
        }
    }

    private func start(_ routes: [Route], cloud: CloudMac?) {
        DispatchQueue.main.async { self.notes = []; self.step = "Starting"; self.startedAt = Date() }
        q.async {
            self.connectedOnce = false
            self.startID += 1
            let round = self.startID
            self.q.asyncAfter(deadline: .now() + Self.giveUpAfter) { [weak self] in
                guard let self, self.wantConnected, !self.connectedOnce, self.key == nil, self.startID == round else { return }
                self.note("Gave up after \(Int(Self.giveUpAfter)) seconds")
                if let d = cloud?.doors { self.note("Last seen at home, it reported: \(d)") }
                self.fail("Couldn't reach \(cloud?.name ?? self.target?.id ?? "your \(W.mac)") in \(Int(Self.giveUpAfter)) seconds")
            }
            self.wantConnected = true
            self.cloudMac = cloud
            self.wanted = cloud?.name ?? routes.lazy.compactMap(Self.name(of:)).first
            self.wrongHosts = []
            // words on screen ("Mac" or "PC") follow the computer we're going to, not the last one this link reached
            if let w = self.wanted, let os = Computers.os(of: w) ?? cloud?.os { DispatchQueue.main.async { self.platform = os } }
            self.plan = routes
            self.startPlan = routes
            self.attempt = 0
            self.next()
        }
    }

    /// Try the next way in. On q.
    private func next() {
        guard wantConnected else { return }
        guard !plan.isEmpty else {
            // nothing left this round: lost() waits a moment, then starts over from the top (fresh addresses)
            lost("Couldn't reach \(macName.isEmpty ? "your \(W.mac)" : shown)")
            return
        }
        var r = plan.removeFirst()
        if Self.door(of: r).map(wrongHosts.contains) == true { next(); return }
        aroundVPN = false
        if case .aroundVPN(let inner) = r { r = inner; aroundVPN = true }
        label = r.label
        switch r {
        case .lan: say("Looking on this Wi-Fi")
        case .address(let h, let l), .secure(let h, let l): say(l == "Wi-Fi" ? "Trying the computer's address \(h)" : "Trying \(l.lowercased()) at \(h)")
        case .direct(let m): say("Trying a fast internet link (QUIC) to \(m.publicHost ?? "")")
        case .p2p: say("Asking the computer through iCloud to open a door")
        case .introduce: say("Asking Triage's introducer to knock on the computer's door")
        case .aroundVPN: break
        }
        switch r {
        case .lan(let m): target = m; open()
        case .address(let h, let l):
            guard !h.isEmpty else { next(); return }
            target = FoundMac(id: cloudMac?.name ?? h, endpoint: Self.endpoint(h))
            label = l
            open()
        case .secure(let h, let l):
            var t = FoundMac(id: cloudMac?.name ?? h, endpoint: Self.endpoint(h))
            t.tls = true
            target = t
            label = l
            open()
        case .direct(let mac):
            guard let h = mac.publicHost, let pt = mac.publicPort, let raw = UInt16(exactly: pt), raw > 0, let port = NWEndpoint.Port(rawValue: raw) else { next(); return }
            target = FoundMac(id: mac.name, endpoint: .hostPort(host: Resolve.routable(h), port: port), quic: true, localPort: nil)
            open()
        case .aroundVPN: next()                 // never nested
        case .p2p(let mac), .introduce(let mac):
            let g = gen
            let introduced: Bool = { if case .introduce = r { return true } else { return false } }()
            DispatchQueue.main.async { if self.phase != .ready { self.phase = .connecting(mac.name) } else { self.reconnecting = true } }
            Task {
                do {
                    guard let me = await Stun.query() else { throw LinkError("Couldn't learn this network's internet address (STUN blocked)") }
                    self.note("Asked \(mac.name) \(introduced ? "through Triage's introducer" : "through iCloud") to open its door")
                    let there = introduced ? try await IntroducerClient.knock(mac, from: (me.host, me.port))
                                           : try await CloudDirectory.shared.knock(mac, from: (me.host, me.port))
                    self.q.async {
                        guard self.gen == g, self.wantConnected else { return }
                        // the computer's address in the form this network can dial: on IPv6-only carriers (T-Mobile and
                        // others) its IPv4 goes through the carrier's NAT64, matching the IPv6 spot STUN left us on
                        // a port the cloud got wrong is a failed route, never a crash
                        guard let raw = UInt16(exactly: there.port), raw > 0, let port = NWEndpoint.Port(rawValue: raw) else {
                            self.fellThrough("The computer sent back a port that can't be right (\(there.port))"); return
                        }
                        self.target = FoundMac(id: mac.name, endpoint: .hostPort(host: Resolve.routable(there.host), port: port),
                                               quic: true, localPort: nil, local: me.local)
                        self.open()
                    }
                } catch {
                    self.q.async { if self.gen == g { self.fellThrough(error.localizedDescription) } }
                }
            }
        }
    }

    /// This way in didn't work. On q.
    private func fellThrough(_ why: String) {
        note("\(label): \(why)")
        if !plan.isEmpty { say("\(label) didn't answer · trying the next way") }
        if !plan.isEmpty { teardown(); next() } else { lost(why) }
    }

    private func open() {   // on q
        guard let target else { return }
        teardown()
        gen += 1
        heard = false
        // a new way in may reach another computer: nothing from the last one (its id, its name) carries over until
        // this one says hello, so Forget can never hit the wrong pairing
        macID = nil
        helloName = nil
        let g = gen
        DispatchQueue.main.async {
            self.macName = target.id
            if self.phase != .ready { self.phase = .connecting(target.id) } else { self.reconnecting = true }
        }
        let params: NWParameters
        if target.quic {
            let quic = NWProtocolQUIC.Options(alpn: ["triage"])
            quic.idleTimeout = 180_000      // (the default 30 s ended it during a quick app switch)
            quic.idleTimeout = 60_000
            // The certificate is the Mac's own; who it really is gets proven inside, by the pairing secret.
            sec_protocol_options_set_verify_block(quic.securityProtocolOptions, { _, _, done in done(true) }, q)
            params = NWParameters(quic: quic)
            params.allowLocalEndpointReuse = true
            if let l = target.local { params.requiredLocalEndpoint = l }
            params.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: TriageFramer.definition), at: 0)
        } else {
            let tcp = NWProtocolTCP.Options()
            tcp.noDelay = true            // every touch goes out now, not batched: this is what makes the remote feel immediate
            tcp.connectionTimeout = 4
            var tlsOpts: NWProtocolTLS.Options? = nil
            if target.tls {
                // the computer's own certificate; who it really is gets proven inside, by the pairing secret
                let o = NWProtocolTLS.Options()
                sec_protocol_options_set_verify_block(o.securityProtocolOptions, { _, _, done in done(true) }, q)
                tlsOpts = o
            }
            params = NWParameters(tls: tlsOpts, tcp: tcp)
            let ws = NWProtocolWebSocket.Options()
            ws.autoReplyPing = true
            ws.maximumMessageSize = 16 << 20
            params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        }
        if aroundVPN, let t = PathWatch.shared.physical?.type { params.requiredInterfaceType = t; label += " · around the VPN" }
        params.serviceClass = .interactiveVideo
        // Straight to the Mac: never through iCloud Private Relay or another proxy. Relays open the connection but
        // stall the conversation, and the link is end-to-end encrypted anyway.
        params.preferNoProxies = true
        // Away from home, go out on the phone's real network (cellular or Wi-Fi), not through a VPN tunnel: work VPNs
        // carry the traffic to a corporate network that won't pass it to a home Mac. If the VPN insists on carrying
        // everything, iOS keeps it in the tunnel anyway.
        // Pick the network TYPE, never one specific interface: phones carry several cellular interfaces (pdp_ip0, 1, …)
        // and only the system knows which one carries internet traffic; pinning the wrong one gives "Network is down".
        // No interface steering: a managed VPN that must carry everything makes any "go around it" request
        // unsatisfiable ("Network is down"). Let iOS route; the end-to-end encryption doesn't care which way.
        let c = NWConnection(to: target.endpoint, using: params)
        // Quick fail: a way in that hasn't said hello in a few seconds isn't the one; move on.
        let wait: Double = target.quic || label != "Wi-Fi" ? 5 : 3
        linkUp = false
        q.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.gen == g, !self.heard, self.key == nil else { return }
            // the link itself is up and hello is on its way: a slow first handshake (cold QUIC, a VPN in the path)
            // deserves a few more seconds before giving up on this way in
            if self.linkUp {
                self.q.asyncAfter(deadline: .now() + 6) { [weak self] in
                    guard let self, self.gen == g, !self.heard, self.key == nil else { return }
                    self.fellThrough("Reached it, but no hello back in \(Int(wait) + 6) s")
                }
                return
            }
            self.fellThrough("No answer in \(Int(wait)) s")
        }
        do {
            self.quic = target.quic
            self.eph = P256.KeyAgreement.PrivateKey()
            self.key = nil
            self.seq = 0
            self.conn = c
            c.stateUpdateHandler = { [weak self, weak c] st in
                guard let self, let c, c === self.conn else { return }
                switch st {
                case .ready:
                    self.linkUp = true
                    self.say("Reached the \(W.mac) · saying hello")
                    self.sendPlain(["t": "hello", "v": 1, "id": self.deviceID, "name": self.deviceName,
                                             "os": "ios", "model": Self.phoneModel,
                                             // which iCloud computers this phone knows, as salted hashes: a computer
                                             // can tell its own id is there, a stranger learns nothing about the rest
                                             "cloudSalt": self.cloudSalt.base64EncodedString(),
                                             "cloudH": CloudDirectory.knownMacIDs.map { Self.cloudHash($0, salt: self.cloudSalt) },
                                             "pub": self.eph.publicKey.rawRepresentation.base64EncodedString()])
                case .failed(let e): self.dropped("Couldn't reach \(target.id): \(e.localizedDescription)")
                case .waiting(let e):
                    let p = c.currentPath
                    let why: String = {
                        guard let p else { return "" }
                        var bits = ["path \(p.status)"]
                        if #available(iOS 14.2, *), p.status == .unsatisfied { bits.append("reason \(p.unsatisfiedReason)") }
                        bits.append("via " + (p.availableInterfaces.map { "\($0.name)(\($0.type))" }.joined(separator: ",").nilIfEmpty ?? "none"))
                        return " [" + bits.joined(separator: " · ") + "]"
                    }()
                    self.dropped("\(e.localizedDescription)\(why)")
                case .cancelled: break
                default: break
                }
            }
            c.start(queue: self.q)
            self.receive(c)
        }
    }
    private var quic = false
    private var linkUp = false          // this attempt's connection is open (the computer just hasn't answered yet)

    /// A connection ended. Before the Mac answered: try the next way in. After: reconnect. On q.
    private func dropped(_ why: String) {
        if !heard && !plan.isEmpty { fellThrough(why) } else { if !heard { note("\(label): \(why)") }; lost(why) }
    }

    /// Going to the background: hang up politely, come back on resume. (Links waits ~25 s first, so a quick app
    /// switch keeps the connection.)
    func suspend() {
        q.async { self.teardown() }
    }

    /// Back on screen. Still connected (a quick switch): nothing to do. Hung up: dial again the same way we came in,
    /// Wi-Fi, iCloud or a typed address, keeping the screens up with "Reconnecting" instead of starting over.
    func resume() {
        q.async {
            guard self.wantConnected, self.conn == nil else { return }
            guard self.target != nil || self.cloudMac != nil || !self.startPlan.isEmpty else { return }
            self.attempt = 0
            self.connectedOnce = true
            DispatchQueue.main.async { if self.phase == .ready { self.reconnecting = true } }
            if self.target == nil && self.cloudMac == nil { self.plan = self.startPlan; self.next() } else { self.replan() }
        }
    }

    /// Start over from the best way in (on q). Wi-Fi came back, or the network changed under us.
    private func replan() {
        if let c = cloudMac {
            let lan: [Route] = target.flatMap { t -> Route? in if case .service = t.endpoint { return .lan(t) }; return nil }.map { [$0] } ?? []
            plan = lan + Self.plan(for: c, lan: [])
            next()
        } else { open() }
    }

    /// Wi-Fi ↔ cellular: don't wait for the old road to time out, take the best one now.
    func networkChanged() {
        // Gave up while a VPN blocked the way, and the VPN just went off: try again on our own, no tap needed.
        if case .failed = phase, !PathWatch.shared.vpn, let c = cloudMac, !wantConnected {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.connect(anywhere: c, lan: []) }
            return
        }
        q.async {
            guard self.wantConnected, self.conn != nil else { return }
            let onWiFi = PathWatch.shared.onWiFi
            // leaving Wi-Fi kills Wi-Fi routes; arriving on Wi-Fi, Bonjour's upgrade(to:) does the hop
            if !onWiFi && self.label == "Wi-Fi" { self.attempt = 0; self.replan() }
        }
    }

    /// Bonjour just saw our Mac while we're on the long way round: hop onto Wi-Fi without dropping the screen.
    func upgrade(to mac: FoundMac) {
        q.async {
            guard self.wantConnected, self.label != "Wi-Fi" else { return }
            self.plan = (self.cloudMac.map { Self.plan(for: $0, lan: []) } ?? [])
            self.target = mac
            self.label = "Wi-Fi"
            self.open()
        }
    }

    /// Go to another computer you've used (other links stay up): instantly if it's already connected.
    func switchTo(_ name: String, lan: [FoundMac]) { Links.shared.switchTo(name, lan: lan) }

    /// Connect this link to a computer you've used: Wi-Fi first when it's here, otherwise through iCloud.
    func reach(_ name: String, lan: [FoundMac]) {      // on main
        macName = name
        phase = .connecting(name)
        let here = lan.first { $0.id == name }
        if PathWatch.shared.onWiFi, let m = here { connect(m) }
        else if let c = CloudDirectory.shared.macs.first(where: { $0.name == name }) { connect(anywhere: c, lan: lan) }
        else if let m = here { connect(m) }
        else { phase = .failed("\(name) isn't on this Wi-Fi or in your iCloud right now") }
    }

    func disconnect() {
        if isDemo { stopDemo(); return }
        if case .ready = phase { ConnLog.shared.add(macName, "Disconnected") }
        wantConnected = false
        q.async { self.teardown() }
        DispatchQueue.main.async { self.phase = .idle; self.vitals = nil; self.reconnecting = false }
    }

    func forgetMac() {
        if isDemo { stopDemo(); return }
        Computers.forgetEverything(name: macName, id: macID)
        Links.shared.forgot(macName)
        rememberedMac = nil
        disconnect()
    }

    private func teardown() {         // on q
        conn?.stateUpdateHandler = nil
        conn?.cancel()
        conn = nil
        key = nil
        heard = false
        let p = pending
        pending = [:]
        DispatchQueue.main.async { p.values.forEach { $0(.failure(LinkError("Disconnected"))) } }
    }

    private func lost(_ why: String) {   // on q
        let wasReady = key != nil
        teardown()
        guard wantConnected else { return }
        attempt += 1
        if wasReady || (connectedOnce && attempt <= 6) {
            DispatchQueue.main.async { if wasReady { self.reconnecting = true } }
            let delay = min(Double(attempt) * 1.5, 8)
            q.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.wantConnected, self.conn == nil else { return }
                self.replan()
            }
        } else {
            DispatchQueue.main.async { self.phase = .failed(why); self.reconnecting = false }
        }
    }

    private func fail(_ why: String, forget: Bool = false) {   // on q
        ConnLog.shared.add(target?.id ?? macName, why)
        wantConnected = false
        if forget, let id = macID { Keychain.delete(id) }
        teardown()
        DispatchQueue.main.async { self.phase = .failed(why); self.reconnecting = false }
    }

    // MARK: Wire

    private func receive(_ c: NWConnection) {
        c.receiveMessage { [weak self, weak c] data, ctx, _, err in
            guard let self, let c, c === self.conn else { return }
            if let err { self.dropped(err.localizedDescription); return }
            if let meta = ctx?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata,
               meta.opcode == .close { self.lost("The \(W.mac) hung up"); return }
            if let data, !data.isEmpty { self.handle(data) }
            if c === self.conn { self.receive(c) }
        }
    }

    private func sendRaw(_ d: Data) {
        let ctx = quic ? TriageFramer.context
            : NWConnection.ContentContext(identifier: "triage", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)])
        conn?.send(content: d, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
    }

    private func sendPlain(_ o: [String: Any]) {
        if let d = try? JSONSerialization.data(withJSONObject: o) { sendRaw(d) }
    }

    private func sendSealed(_ o: [String: Any]) {
        guard let key, let d = try? JSONSerialization.data(withJSONObject: o),
              let box = try? ChaChaPoly.seal(d, using: key) else { return }
        sendRaw(box.combined)
    }

    private func transcript(_ label: String) -> Data {
        Data(label.utf8) + eph.publicKey.rawRepresentation + (serverPub?.rawRepresentation ?? Data()) + nonce
    }

    private func unlock(_ secret: Data) {
        guard let serverPub, let shared = try? eph.sharedSecretFromKeyAgreement(with: serverPub) else { return }
        key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: secret + nonce,
                                             sharedInfo: Data("triage-session-v1".utf8), outputByteCount: 32)
    }

    private func handle(_ data: Data) {   // on q
        var plainJSON: [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
        if let key {
            if let box = try? ChaChaPoly.SealedBox(combined: data), let plain = try? ChaChaPoly.open(box, using: key) {
                sealedSeen = true
                if plain.first == 0x41 { if foreground { SoundPlayer.shared.take(plain) }; return }      // "A": the computer's sound
                if plain.first == 0x46 || plain.first == 0x56 { if foreground { RemoteFrames.shared.receive(plain) }; return }   // "F" JPEG or "V" video frame
                if let o = (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any] { handleSecure(o); return }
            }
            // A rejected auth (or a wrong code) comes back in plain JSON, but only before anything sealed arrived: once
            // the session is up, plain JSON is someone else talking, never the computer, and is ignored.
            guard !sealedSeen, let o = plainJSON else { lost("Garbled message"); return }
            self.key = nil
            pendingSecret = nil
            handlePlain(o)
            return
        }
        if let o = plainJSON { handlePlain(o) }
    }

    private func handlePlain(_ o: [String: Any]) {   // on q
        guard let t = o["t"] as? String else { return }
        switch t {
        case "hello":
            guard let pubB64 = o["pub"] as? String, let pubData = Data(base64Encoded: pubB64),
                  let pub = try? P256.KeyAgreement.PublicKey(rawRepresentation: pubData),
                  let n = (o["nonce"] as? String).flatMap({ Data(base64Encoded: $0) }) else { fail("That doesn't look like Triage"); return }
            serverPub = pub
            nonce = n
            heard = true
            sealedSeen = false
            pakeSide = nil
            serverPake = (o["pake"] as? Int ?? 0) >= 1
            say("The \(W.mac) answered · checking this iPhone is paired")
            macID = o["macID"] as? String ?? (o["name"] as? String)
            let name = o["name"] as? String ?? "Mac"
            let paired = o["paired"] as? Bool ?? false
            let os = o["platform"] as? String ?? "mac"
            // a different computer answered (an old address now belongs to another one, or a mixed-up card):
            // stop and say so, never quietly switch to it
            // (only when it's another computer this phone knows, so a renamed Mac or a "(2)" from Bonjour still gets in)
            let squash = { (x: String) in x.lowercased().replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression).filter { $0.isLetter || $0.isNumber } }
            // by the computer's id when this phone knows it (a renamed computer still gets in, a look-alike name doesn't);
            // by name only for a computer this phone hasn't seen an id for yet
            let wantedID = wanted.flatMap(Computers.mac(of:))
            let other: Bool = {
                guard let w = wanted else { return false }
                if let wantedID, let got = o["macID"] as? String { return wantedID != got }
                return squash(w) != squash(name) && Computers.os(of: name) != nil
            }()
            if let w = wanted, other {
                // that address belongs to another computer now (routers hand addresses out again): forget it for
                // this computer, hang up on the wrong one, and carry on with the other ways in
                // address and port: both computers sit behind the same home internet address, each with its own door
                let hp = target.flatMap { t -> (String, String)? in if case .hostPort(let h, let p) = t.endpoint { return ("\(h)", "\(p)") }; return nil }
                note("\(name) answered at \(hp.map { "\($0.0):\($0.1)" } ?? "an old address") instead of \(w); skipping that door")
                if let (h, p) = hp {
                    wrongHosts.insert("\(h):\(p)")
                    if h.hasPrefix("192.168.") || h.hasPrefix("10.") || h.hasPrefix("172.") { Cards.dropLan(h, from: w) }
                }
                teardown()
                next()
                return
            }
            helloName = name
            DispatchQueue.main.async { self.macName = name; self.platform = os }
            if paired, let id = macID, let secret = Keychain.get(id) {
                let mac = HMAC<SHA256>.authenticationCode(for: transcript("auth"), using: SymmetricKey(data: secret))
                unlock(secret)
                sendPlain(["t": "auth", "mac": Data(mac).base64EncodedString()])
            } else if !paired, let id = macID, let cloud = CloudDirectory.secret(for: id),
                      let shared = try? eph.sharedSecretFromKeyAgreement(with: pub) {
                // Same iCloud account: prove it with the Mac's iCloud key and pair without a code.
                let proof = HMAC<SHA256>.authenticationCode(for: transcript("cloudpair"), using: SymmetricKey(data: cloud))
                let s = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: cloud, sharedInfo: Data("triage-pair-v1".utf8),
                                                       outputByteCount: 32).withUnsafeBytes { Data($0) }
                pendingSecret = (id, s)
                sendPlain(["t": "cloudPair", "proof": Data(proof).base64EncodedString()])
                unlock(s)
            } else {
                // the computer still knows this phone but the phone forgot it (Forget here): ask to pair again,
                // so it shows Allow and a code instead of waiting for a key this phone no longer has
                if paired { sendPlain(["t": "repair"]) }
                // the key stays until a new pairing replaces it or you choose Forget: an unsigned "not paired" could
                // come from anyone on the network
                DispatchQueue.main.async { self.phase = .needsCode(wrong: false); self.reconnecting = false; self.pairAllowed = false; self.scanNote = nil }
            }
        case "pairing":
            if o["state"] as? String == "allowed" { DispatchQueue.main.async { self.pairAllowed = true } }
        case "pake":
            pakeAnswer(o)
        case "error":
            if o["retry"] as? Bool == true {
                DispatchQueue.main.async { self.phase = .needsCode(wrong: true) }
            } else {
                let why = o["error"] as? String ?? "The \(W.mac) said no"
                fail(why)        // plain JSON: never a reason to forget the key (only a sealed "bye" is)
            }
        default: break
        }
    }

    /// The person typed the code shown on the Mac.
    /// As CPace: the code itself never leaves the phone, not even as a proof someone could test codes against.
    func submit(code: String) {
        q.async {
            guard self.serverPub != nil, self.macID != nil else { return }
            guard self.serverPake else {
                // an older computer only takes the old proof, which someone in the middle could crack: scan instead
                self.fail("Update Triage on \(self.helloName ?? "the computer") to pair with a typed code, or scan its QR code.")
                return
            }
            let sid = Data(SHA256.hash(data: self.transcript("pake")))
            guard let side = Cpace.Side(generator: Cpace.generator(code: code, sid: sid)) else { return }
            self.pakeSide = (side, sid)
            self.sendPlain(["t": "pair", "pake": side.share.base64EncodedString(), "name": self.deviceName])
        }
    }

    /// The computer's share and tag: the right code makes the same tag here. Then our tag, and the sealed "ready".
    /// A wrong code: an empty tag, so the computer counts the try and says "Wrong code".
    private func pakeAnswer(_ o: [String: Any]) {   // on q
        guard let ps = pakeSide, let id = macID, let serverPub,
              let y = (o["y"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let tag = (o["tag"] as? String).flatMap({ Data(base64Encoded: $0) }) else { return }
        pakeSide = nil
        let (side, sid) = ps
        guard let k = side.shared(y),
              case let isk = Cpace.isk(sid: sid, yPhone: side.share, yPc: y, k: k),
              HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: Data("pc".utf8), using: SymmetricKey(data: isk)),
              let shared = try? eph.sharedSecretFromKeyAgreement(with: serverPub) else {
            sendPlain(["t": "pakeConfirm", "tag": ""])
            return
        }
        let secretData = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: isk, sharedInfo: Data("triage-pair-v2".utf8),
                                                        outputByteCount: 32).withUnsafeBytes { Data($0) }
        pendingSecret = (id, secretData)
        sendPlain(["t": "pakeConfirm", "tag": Cpace.tag(isk, "phone").base64EncodedString()])
        unlock(secretData)
    }
    private var pendingSecret: (String, Data)?
    private var pakeSide: (Cpace.Side, Data)?
    private var serverPake = false
    /// Something sealed came in on this connection: from now on plain JSON is ignored.
    private var sealedSeen = false
    /// The name the computer gave in its hello (on q: the main-thread macName isn't read from here).
    private var helloName: String?
    /// Random, one per link, for the hashed iCloud list in its hello.
    private lazy var cloudSalt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    static func cloudHash(_ id: String, salt: Data) -> String {
        SHA256.hash(data: salt + Data(id.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// The person scanned the QR on the computer's pairing HUD: a 128-bit one-time token (nothing to guess) and the
    /// fingerprint of the key this connection got, so a look-alike in the middle can't stand in for the computer.
    func submit(qr: String) {
        q.async {
            guard let serverPub = self.serverPub, let id = self.macID,
                  let shared = try? self.eph.sharedSecretFromKeyAgreement(with: serverPub) else { return }
            let items = URLComponents(string: qr)?.queryItems ?? []
            func item(_ n: String) -> String? { items.first { $0.name == n }?.value }
            var t = (item("t") ?? "").replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while t.count % 4 != 0 { t += "=" }
            let fp = SHA256.hash(data: serverPub.rawRepresentation).prefix(8).map { String(format: "%02x", $0) }.joined()
            let why: String? = {
                if let m = item("m"), m != id { return "That code is for another computer." }
                guard item("f") == fp else { return "That code is from an older or different connection. Scan the one showing now." }
                return Data(base64Encoded: t)?.count == 16 ? nil : "That isn't a Triage pairing code."
            }()
            if let why { DispatchQueue.main.async { self.scanNote = why }; return }
            let token = Data(base64Encoded: t)!
            let proof = HMAC<SHA256>.authenticationCode(for: self.transcript("pairqr"), using: SymmetricKey(data: token))
            let secretData = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: token, sharedInfo: Data("triage-pair-v1".utf8),
                                                            outputByteCount: 32).withUnsafeBytes { Data($0) }
            DispatchQueue.main.async { self.scanNote = nil }
            self.pendingSecret = (id, secretData)
            self.sendPlain(["t": "pair", "qr": true, "proof": Data(proof).base64EncodedString(), "name": self.deviceName])
            self.unlock(secretData)
        }
    }

    private func handleSecure(_ o: [String: Any]) {   // on q
        let t = o["t"] as? String ?? ""
        switch t {
        case "ready":
            let fresh = pendingSecret != nil
            if let (id, s) = pendingSecret {
                if !Keychain.set(s, for: id) { note("This iPhone couldn't save the pairing key, so it will need to pair again next time") }
                pendingSecret = nil
            }
            attempt = 0
            connectedOnce = true
            say("Connected over \(label)")
            ConnLog.shared.add(target?.id ?? macName, "Connected over \(label) (phone on \(PathWatch.shared.onWiFi ? "Wi-Fi" : "cellular"))")
            let body = o["body"] as? [String: Any] ?? [:]
            let info: MacInfo? = decode(body)
            let mode = body["mode"] as? String ?? "view"
            // the computer's own name from its hello: a typed address ("192.168.1.20") is how it was reached, not its name
            let name = helloName ?? target?.id
            let theme = body["theme"] as? String
            let os = body["platform"] as? String ?? "mac"
            let macID = self.macID
            let ops = Set(body["ops"] as? [String] ?? [])
            // a computer that knows licensing always says; one from before licensing has nothing to lock
            let pro = body["pro"] as? Bool ?? !ops.contains("license")
            let days = body["trialDays"] as? Int, trial = body["trialDays"] != nil
            let via = label
            // a newer computer sends its "Ready for away?" check ({ready, reachable, screen, control});
            // an older one only has its card, where a router door means it's reachable
            let away: Bool? = ((body["away"] as? [String: Any])?["reachable"] as? Bool)
                ?? (body["reach"] as? [String: Any]).map { r in (r["away"] as? Bool) ?? (r["publicHost"] != nil) }
            // the computer's card: how to find it again from anywhere (kept on the phone, no iCloud needed)
            if var card = body["reach"] as? [String: Any] {
                if (card["name"] as? String ?? "").isEmpty { card["name"] = name ?? "" }
                Cards.save(card)
                if cloudMac == nil, let c = Cards.all.first(where: { $0.id == card["id"] as? String }) { cloudMac = c }
            }
            DispatchQueue.main.async {
                self.route = via
                self.worksAway = (via != "Wi-Fi") ? true : away
                if fresh { self.beaten = false; self.justPaired = true }
                self.platform = os
                self.ops = ops
                self.pro = pro
                self.needsKey = !pro || trial
                self.trialDays = days
                Pro.shared.computersChanged()
                if let name { Computers.note(name, os: os, mac: macID) }
                if let theme { self.macTheme = theme; if self.foreground { ThemeModel.shared.macThemeID = theme } }
                self.info = info
                self.mode = mode
                self.phase = .ready
                self.reconnecting = false
                self.session += 1
                if case .service = self.target?.endpoint, self.foreground { self.rememberedMac = name }
                Links.shared.ready(self)
                PhoneShare.shared.tell(self)
                Task { await AskCenter.shared.refresh(self) }
                Pro.shared.ready(self)     // the key goes wherever it's missing: this computer, or this phone
            }
            Task { _ = try? await self.call("subscribe", ["vitals": true]) }
            // a computer that can send "your AI needs you" alerts: ask for notifications once, now that it's paired
            // (Home offers notifications in words, after the first look: NotifyCard)
        case "reply":
            let id = o["id"] as? Int ?? -1
            guard let done = pending.removeValue(forKey: id) else { return }
            let r: Result<[String: Any], LinkError> = (o["ok"] as? Bool == true)
                ? .success(o["data"] as? [String: Any] ?? [:])
                : .failure(LinkError(o["error"] as? String ?? "Something went wrong"))
            // the computer checks Pro itself: its "Part of Triage Pro: Remote screen. …" opens the locked card here
            if case .failure(let e) = r, let f = Pro.feature(fromRefusal: e.message) {
                DispatchQueue.main.async { Pro.shared.asking = ProAsk(feature: f) }
            }
            DispatchQueue.main.async { done(r) }
        case "vitals":
            if let v: Vitals = decode(o["body"] ?? [:]) { DispatchQueue.main.async { self.vitals = v } }
            if let p = (o["body"] as? [String: Any])?["pro"] as? Bool {
                let days = (o["body"] as? [String: Any])?["trialDays"] as? Int
                let need = !p || (o["body"] as? [String: Any])?["trialDays"] != nil
                DispatchQueue.main.async { if self.trialDays != days { self.trialDays = days; Pro.shared.computersChanged() } }
                DispatchQueue.main.async { if self.needsKey != need { self.needsKey = need }; if self.pro != p { self.pro = p; Pro.shared.computersChanged() } }
            }
        case "theme":
            if let id = (o["body"] as? [String: Any])?["id"] as? String {
                DispatchQueue.main.async {
                    self.macTheme = id
                    if self.foreground { withAnimation(.easeInOut(duration: 0.4)) { ThemeModel.shared.macThemeID = id } }
                }
            }
        case "clipboard":
            if let t = (o["body"] as? [String: Any])?["text"] as? String, UserDefaults.standard.object(forKey: "remote.clipAuto") as? Bool ?? true {
                DispatchQueue.main.async {
                    Pasteboard.copyLocal(t)
                    if self.foreground { RemoteFrames.shared.flash("Copied from \(self.shown)") }
                }
            }
        case "cursor":
            if let b = o["body"] as? [String: Any], let x = b["x"] as? Double, let y = b["y"] as? Double {
                // while a sealed prompt picture is up the pointer is drawn into it by the PC's helper: no second one
                DispatchQueue.main.async { if self.foreground && !RemoteFrames.shared.sealedMode { RemoteFrames.shared.cursor = CGPoint(x: x, y: y) } }
            }
        case "alert":
            if let b = o["body"] as? [String: Any] {
                let from = target?.id ?? ""
                DispatchQueue.main.async { AlertCenter.shared.show(b, from: self.macName.isEmpty ? from : self.macName) }
                // A receipt: the computer only trusts the link if the phone answers; otherwise it goes through iCloud.
                if let id = b["id"] as? String { send("alertSeen", ["id": id]) }
                if (b["id"] as? String)?.hasPrefix("ask-") == true { Task { await AskCenter.shared.refresh(self) } }
            }
        case "phoneAsk":         // the computer asking for this iPhone's files: the person's own switch decides
            if let b = o["body"] as? [String: Any] { DispatchQueue.main.async { PhoneShare.shared.answer(self, b) } }
        case "alertGone":
            if let id = (o["body"] as? [String: Any])?["id"] as? String { DispatchQueue.main.async { AskCenter.shared.gone(id) } }
        case "ctx":
            if let b = o["body"] as? [String: Any], let c = ScrollCtx(b) {
                DispatchQueue.main.async { if self.foreground { RemoteFrames.shared.context(c) } }
            }
        case "windows":          // App mode's switcher: a window opened, closed or was retitled
            if let b = o["body"] as? [String: Any] {
                DispatchQueue.main.async { if self.foreground { RemoteFrames.shared.takeWindows(b) } }
            }
        case "appGone":          // the window App mode shows closed
            if let id = (o["body"] as? [String: Any])?["id"] as? Int {
                DispatchQueue.main.async { if self.foreground { RemoteFrames.shared.appGone = id } }
            }
        case "prompt":           // an approval or sign-in prompt on the computer (nil text: it's gone)
            let b = o["body"] as? [String: Any] ?? [:]
            let text = (b["active"] as? Bool) == true ? b["text"] as? String : nil
            let control = (b["control"] as? Bool) == true
            let helper = (b["helper"] as? Bool) == true
            let what = b["what"] as? String
            let pc = macID                 // the paired PC's own id, never one the message names
            DispatchQueue.main.async {
                guard self.foreground else { return }
                let f = RemoteFrames.shared
                f.promptHelper = helper; f.promptWhat = what; f.promptPC = pc
                f.promptControl = control || (helper && pc.map(PromptKeys.has) == true)
                f.prompt = text
                // set up for this PC: check in, so the PC knows which phone to seal the prompt's pictures for
                if text != nil, f.promptControl, let pc, let sealed = PromptKeys.seal([], for: pc) { self.send("secureInput", ["b": sealed]) }
            }
        case "sframe":           // a picture of a Windows prompt, sealed by the PC's prompt helper for this phone
            if let b = (o["body"] as? [String: Any])?["b"] as? String {
                DispatchQueue.main.async {
                    guard self.foreground, RemoteFrames.shared.prompt != nil, let pc = RemoteFrames.shared.promptPC,
                          let f = PromptKeys.open(frame: b, for: pc) else { return }
                    RemoteFrames.shared.sealedSeen(at: f.at)
                    RemoteFrames.shared.receive(f.frame, sealed: true)
                }
            }
        case "desktopEnded":
            DispatchQueue.main.async { if self.foreground { RemoteFrames.shared.ended = true } }
        case "bye":
            let why = (o["body"] as? [String: Any])?["reason"] as? String ?? "The \(W.mac) closed the connection"
            fail(why, forget: why.contains("removed"))
        default: break
        }
    }

    /// This phone may ask it for the paid things. False: it would only say no, and each no opens the buy card, so nothing
    /// that runs by itself (what's waiting, the volume, what can be undone) asks.
    var mayAsk: Bool { isDemo || local || pro || !ops.contains("license") }

    // MARK: Sample computer ("Try it without a computer"; see Demo.swift)

    @Published private(set) var isDemo = false
    private var demoTimer: Timer?

    func startDemo() {                    // on main
        Demo.reset()
        isDemo = true
        macName = Demo.name
        ops = Demo.ops
        pro = true               // the sample shows everything; it never counts as having bought anything (Pro.viaComputer)
        info = decode(Demo.info)
        vitals = decode(Demo.vitals())
        route = "Sample"
        worksAway = false
        mode = "full"
        phase = .ready
        reconnecting = false
        session += 1
        demoTimer?.invalidate()
        demoTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.isDemo else { return }
            self.vitals = decode(Demo.vitals())
        }
    }

    func stopDemo() {                     // on main
        demoTimer?.invalidate()
        demoTimer = nil
        isDemo = false
        vitals = nil
        info = nil
        macName = ""
        route = ""
        phase = .idle
        Task { @MainActor in AskCenter.shared.forget(Demo.name) }       // nothing from the sample stays behind
    }

    // MARK: Requests

    func call(_ op: String, _ args: [String: Any] = [:], timeout: Double = 25) async throws -> [String: Any] {
        if isDemo { return try Demo.respond(op, args) }
        if local { return try await PhoneShare.shared.ask(op, args) }
        let d = try await callComputer(op, args, timeout: timeout)
        if d["undo"] != nil { let n = macName; Task { @MainActor in UndoOffer.shared.take(d, from: n) } }
        return d
    }

    private func callComputer(_ op: String, _ args: [String: Any], timeout: Double) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { cont in
            q.async {
                guard self.key != nil, self.conn != nil else { cont.resume(throwing: LinkError("Not connected to your \(W.mac)")); return }
                self.seq += 1
                let id = self.seq
                self.pending[id] = { r in
                    switch r {
                    case .success(let d): cont.resume(returning: d)
                    case .failure(let e): cont.resume(throwing: e)
                    }
                }
                self.sendSealed(["id": id, "n": id, "op": op, "args": args])
                self.q.asyncAfter(deadline: .now() + timeout) {
                    if let done = self.pending.removeValue(forKey: id) {
                        DispatchQueue.main.async { done(.failure(LinkError("Your \(W.mac) took too long to answer"))) }
                    }
                }
            }
        }
    }

    /// Fire and forget (mouse and keys): no reply, no waiting.
    func send(_ op: String, _ args: [String: Any]) {
        if isDemo { return }
        q.async {
            guard self.key != nil, self.conn != nil else { return }
            self.seq += 1
            self.sendSealed(["id": self.seq, "n": self.seq, "op": op, "args": args])
        }
    }

    /// Tell the connected computer this phone's new name, so its Settings and activity log show it right away.
    /// (Older computers call it `rename`, which newer ones keep as an alias when there's no path.)
    func rename(_ name: String) async {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        if ops.contains("renameDevice") { _ = try? await call("renameDevice", ["name": n]) }
        else if ops.contains("rename") { _ = try? await call("rename", ["name": n]) }
    }

    /// File rename needs a computer that tells it apart from the phone's own name (older ones renamed the phone).
    var canRenameFiles: Bool { local || ops.contains("renameDevice") }

    func setKeepAwake(_ on: Bool) async throws {
        _ = try await call("keepAwake", ["on": on])
    }

    /// Mac → phone, 4 MB at a time, into a cache folder Quick Look and Share can open.
    func download(_ path: String, progress: @escaping (Double) -> Void) async throws -> URL {
        if local { return try await PhoneShare.shared.file(path) }
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            // the same folder for the same file every launch (Swift's hashValue changes each launch, so copies piled up)
            .appendingPathComponent("Downloads/" + SHA256.hash(data: Data((macID ?? "") .utf8) + Data(path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined(),
                                    isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent(FilePath.name(path))
        FileManager.default.createFile(atPath: out.path, contents: nil)
        let h = try FileHandle(forWritingTo: out)
        defer { try? h.close() }
        var offset = 0
        while true {
            let d = try await call("fetch", ["path": path, "offset": offset])
            guard let b64 = d["data"] as? String, let data = Data(base64Encoded: b64) else { throw LinkError("The \(W.mac) sent something unreadable") }
            try h.write(contentsOf: data)
            offset += data.count
            let size = max(d["size"] as? Int ?? 1, 1)
            await MainActor.run { progress(min(Double(offset) / Double(size), 1)) }
            if (d["done"] as? Bool) == true || data.isEmpty { break }
        }
        return out
    }

    /// Phone → Mac, 4 MB at a time. Returns the path it landed at (renamed if the name was taken).
    func upload(_ data: Data, name: String, to dir: String, progress: @escaping (Double) -> Void) async throws -> String {
        try await upload(size: data.count, name: name, to: dir, progress: progress) { off, len in data.subdata(in: off..<off + len) }
    }

    /// A file straight from disk, a piece at a time: a multi-GB video never sits in memory whole.
    func upload(file: URL, name: String, to dir: String, progress: @escaping (Double) -> Void) async throws -> String {
        let h = try FileHandle(forReadingFrom: file)
        defer { try? h.close() }
        let size = Int((try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0)
        return try await upload(size: size, name: name, to: dir, progress: progress) { off, len in
            try h.seek(toOffset: UInt64(off))
            return try h.read(upToCount: len) ?? Data()
        }
    }

    /// Away from home the pieces are 1 MB, at home 4 MB; each gets time for its size at a crawling 64 kbit/s, never under 25 s.
    private func upload(size: Int, name: String, to dir: String, progress: @escaping (Double) -> Void,
                        piece: (Int, Int) throws -> Data) async throws -> String {
        let chunk = viaInternet ? 1 << 20 : 4 << 20
        var target: String?
        var uploadID: String?
        var i = 0
        repeat {
            let bytes = try piece(i, min(chunk, size - i))
            var args: [String: Any] = ["data": bytes.base64EncodedString(), "last": i + chunk >= size]
            // newer computers hand back an upload id for later chunks; older ones only know the path
            if let uploadID { args["upload"] = uploadID } else if let target { args["target"] = target } else { args["dir"] = dir; args["name"] = name }
            let d = try await call("upload", args, timeout: max(25, Double(bytes.count) * 4 / 32_000))
            target = d["target"] as? String
            uploadID = d["upload"] as? String
            i += chunk
            let done = Double(min(i, size)) / Double(max(size, 1))
            await MainActor.run { progress(done) }
        } while i < size
        return target ?? dir
    }
}

// MARK: - Several computers at once

/// Keeps a live link to each computer you're using (up to three), so every pulse stays current and switching is
/// instant. Only the computer on screen streams its display; the others send vitals only.
final class Links: ObservableObject {
    static let shared = Links()
    static let maxLive = 3

    @Published private(set) var all: [MacLink]
    @Published private(set) var active: MacLink
    /// Bumps when any link connects, drops or changes computer, so the switcher redraws (vitals don't bump it).
    @Published var version = 0
    private var bags: [ObjectIdentifier: AnyCancellable] = [:]

    private init() {
        let l = MacLink()
        all = [l]
        active = l
        watch(l)
    }

    private func watch(_ l: MacLink) {
        bags[ObjectIdentifier(l)] = l.$phase.map { _ in () }.merge(with: l.$macName.map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.version += 1 }
    }

    #if targetEnvironment(simulator)
    /// Made-up computers for a picture, the last one on screen. None: back to a fresh start.
    func sample(_ names: String...) { all = names.isEmpty ? [MacLink()] : names.map { MacLink(sample: $0) }; active = all.last! }
    #endif

    /// Computers to keep connected next time (the one on screen comes back through rememberedMac).
    private var saved: [String] {
        get { UserDefaults.standard.stringArray(forKey: "link.live") ?? [] }
        set { UserDefaults.standard.set(Array(newValue.prefix(Self.maxLive)), forKey: "link.live") }
    }

    /// Links that are connected, connecting or retrying, by name: the switcher shows these.
    var live: [MacLink] { all.filter { !$0.macName.isEmpty && $0.phase != .idle } }

    func link(for name: String) -> MacLink? { all.first { $0.macName == name && $0.phase != .idle } }

    /// Put this computer on screen. The one before stops streaming its display and keeps sending vitals.
    func select(_ l: MacLink) {
        guard l !== active else { return }
        let old = active
        if old.phase == .ready { old.send("screenStop", [:]); old.send("clipSync", ["on": false]) }
        old.foreground = false
        l.foreground = true
        active = l
        if l.phase == .ready, !l.macName.isEmpty { l.rememberedMac = l.macName }
        if let t = l.macTheme { withAnimation(.easeInOut(duration: 0.4)) { ThemeModel.shared.macThemeID = t } }
        if old.phase == .idle || old.macName.isEmpty { all.removeAll { $0 === old } }
        remember()
    }

    /// Go to a computer: instantly if it's already connected, otherwise on a new link (the others stay up).
    func switchTo(_ name: String, lan: [FoundMac]) {
        if active.isDemo { if name == Demo.name { return }; active.stopDemo() }          // from the sample to your own: the sample goes
        if link(for: name) == nil && active.phase == .ready && !Pro.allow("A second computer") { return }
        if let l = link(for: name) {
            select(l)
            if case .failed = l.phase { l.reach(name, lan: lan) }
            return
        }
        let l = fresh()
        l.rememberedMac = name
        select(l)
        l.reach(name, lan: lan)
        trim()
    }

    /// "Pair another computer": a fresh link on the connect screen, the others stay connected.
    func addAnother() {
        // from the sample: your own computer takes its place
        if active.isDemo { active.stopDemo(); return }
        if Pro.allow("A second computer") { select(fresh()) }
    }

    /// Back on another live computer from the connect screen.
    func back(to l: MacLink) { select(l) }

    /// For answering an agent on a computer that isn't on screen.
    func extraLink() -> MacLink? { live.count < Self.maxLive ? fresh() : nil }

    private func fresh() -> MacLink {
        if let l = all.first(where: { $0 !== active && $0.phase == .idle }) { return l }
        let l = MacLink()
        l.foreground = false
        all.append(l)
        watch(l)
        return l
    }

    /// At most maxLive links: the one used longest ago hangs up.
    private func trim() {
        while live.count > Self.maxLive, let drop = live.first(where: { $0 !== active }) {
            drop.disconnect()
            all.removeAll { $0 === drop }
        }
    }

    /// A link just connected (on main). Two links to the same computer make no sense: keep this one.
    func ready(_ l: MacLink) {
        for other in all where other !== l && other.macName == l.macName {
            if other === active { select(l) }
            other.disconnect()
            all.removeAll { $0 === other }
        }
        if l === active { l.rememberedMac = l.macName }
        remember()
    }

    /// Hang up one computer that isn't on screen.
    func close(_ l: MacLink) {
        guard l !== active else { l.disconnect(); return }
        l.disconnect()
        all.removeAll { $0 === l }
        remember()
    }

    func forgot(_ name: String) { saved = saved.filter { $0 != name } }

    private func remember() {
        let names = ([active] + all.filter { $0 !== active }).filter { $0.phase == .ready }.map(\.macName).filter { !$0.isEmpty }
        if !names.isEmpty { saved = names }
    }

    /// After launch (or coming home): bring back the other computers that were connected last time.
    func keepUp(lan: [FoundMac]) {
        guard active.phase == .ready, Pro.shared.isUnlocked || Pro.shared.trialDaysLeft != nil else { return }
        for name in saved where link(for: name) == nil && name != active.macName && live.count < Self.maxLive {
            let known = lan.contains { $0.id == name } || CloudDirectory.shared.macs.contains { $0.name == name }
            guard known else { continue }
            let l = fresh()
            l.reach(name, lan: lan)
        }
    }

    // Everyone at once
    /// Leaving the app: keep the connections for ~25 s (iOS lets us finish up that long), so checking a code in
    /// Messages or answering a text doesn't drop the computer. Gone longer: hang up, and resume() dials back in.
    private var hangUp: DispatchWorkItem?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    func suspend() {
        hangUp?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.all.forEach { $0.suspend() }
            self.endBackgroundTask()
        }
        hangUp = w
        if bgTask == .invalid {
            bgTask = UIApplication.shared.beginBackgroundTask(withName: "triage.keep") { [weak self] in
                self?.hangUp?.perform(); self?.hangUp = nil      // iOS wants its time back: hang up now
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: w)
    }
    func resume() {
        hangUp?.cancel(); hangUp = nil
        endBackgroundTask()
        all.forEach { $0.resume() }
    }
    private func endBackgroundTask() {
        guard bgTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(bgTask)
        bgTask = .invalid
    }
    func networkChanged() { all.forEach { $0.networkChanged() } }
    func upgrade(_ macs: [FoundMac]) {
        for l in all where l.phase == .ready && l.viaInternet {
            if let m = macs.first(where: { $0.id == l.macName }) { l.upgrade(to: m) }
        }
    }
    func rename(_ name: String) async { for l in all where l.phase == .ready { await l.rename(name) } }
}

func decode<T: Decodable>(_ o: Any) -> T? {
    guard JSONSerialization.isValidJSONObject(o), let d = try? JSONSerialization.data(withJSONObject: o) else { return nil }
    return try? JSONDecoder().decode(T.self, from: d)
}

/// Downloaded copies (opened, shared, or previewed) older than a day are cleared at launch.
enum DownloadCache {
    static func purge() {
        let fm = FileManager.default
        let dir = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Downloads", isDirectory: true)
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let cutoff = Date().addingTimeInterval(-86_400)
        for u in items where ((try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < cutoff {
            try? fm.removeItem(at: u)
        }
    }
}

enum Keychain {
    static let service = "com.alenlvovich.triage.ios.pairing"

    /// True once the Keychain really holds it.
    @discardableResult static func set(_ d: Data, for account: String) -> Bool {
        delete(account)
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ account: String) -> Data? {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                  kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func delete(_ account: String) {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] as CFDictionary)
    }
}

private extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

/// Copies that come from the computer stay on this iPhone (no Universal Clipboard) and clear themselves after two minutes.
enum Pasteboard {
    static func copyLocal(_ text: String) {
        UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
    }
}


/// Settings › Connection Log: every attempt, each way in it tried and why one failed, connects and drops, kept across
/// launches (the newest 300). The connect screen only shows the last few lines of one attempt.
final class ConnLog: ObservableObject {
    static let shared = ConnLog()
    struct Entry: Codable, Identifiable, Hashable {
        var id = UUID()
        let t: Date
        let computer: String
        let text: String
        var trouble: Bool { ConnLog.isTrouble(text) }
    }
    static let max = 300
    private static let key = "link.log"
    @Published private(set) var all: [Entry]

    private init() {
        all = (UserDefaults.standard.data(forKey: Self.key)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func add(_ computer: String, _ text: String) {
        DispatchQueue.main.async {
            self.all = Array(([Entry(t: Date(), computer: computer, text: text)] + self.all).prefix(Self.max))
            if let d = try? JSONEncoder().encode(self.all) { UserDefaults.standard.set(d, forKey: Self.key) }
        }
    }

    func clear() { all = []; UserDefaults.standard.removeObject(forKey: Self.key) }

    func text(_ l: [Entry]) -> String {
        let f = DateFormatter(); f.dateFormat = "MMM d, h:mm:ss a"
        return l.map { "\(f.string(from: $0.t))  \($0.computer.isEmpty ? "-" : $0.computer)  \($0.text)" }.joined(separator: "\n")
    }

    static func isTrouble(_ s: String) -> Bool {
        let l = s.lowercased()
        return ["didn't", "couldn't", "failed", "no answer", "gave up", "can't", "refused", "lost", "unavailable", "blocked"].contains { l.contains($0) }
    }
}
