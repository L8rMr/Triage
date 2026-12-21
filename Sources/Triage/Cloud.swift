import Foundation
import CloudKit
import Network
import Security
import CryptoKit
import Darwin
import dnssd

// MARK: - Triage anywhere: iCloud introductions + a direct connection across the internet
//
// 1. This Mac keeps a small record in the user's private iCloud database: its name, a pairing key, its Wi-Fi and
//    Tailscale addresses, and its public internet address (learned from a STUN server).
// 2. A phone signed into the same Apple ID reads it: the Mac shows up anywhere, and pairs without a code.
// 3. To connect from outside, the phone posts its own public address; this Mac (checking every few seconds) sends a
//    few packets toward it from its QUIC port, which opens its router, and answers with a fresh address. The phone then
//    opens QUIC straight to the Mac. Screens, files and keys never pass through iCloud: only these few hundred bytes do.

enum CloudIDs {
    static let container = "iCloud.com.alenlvovich.triage"
    static let zone = CKRecordZone.ID(zoneName: "Triage", ownerName: CKCurrentUserDefaultName)
    /// AI alerts live in a zone of their own: the phone watches the whole zone, so nothing else may write here.
    static let alertZone = CKRecordZone.ID(zoneName: "TriageAlerts", ownerName: CKCurrentUserDefaultName)
    static let quicPort: UInt16 = 52385
}

final class CloudPresence: ObservableObject {
    static let shared = CloudPresence()

    @Published private(set) var status = "Starting…"
    @Published private(set) var publicAddress: String?

    private lazy var container = CKContainer(identifier: CloudIDs.container)
    private var db: CKDatabase { container.privateCloudDatabase }
    private var publishTimer: Timer?
    private var pollWork: DispatchWorkItem?
    private var pollDelay: TimeInterval = 3
    private var warmUntil = Date()
    private var keepAlive: Timer?
    private var quic: NWListener?
    private var lastPunch: Date?
    private var started = false

    /// Shared with phones through the private database only; proves "same iCloud account" during pairing.
    /// Kept in the Keychain (this Mac only); older builds kept it in preferences, so it moves over once.
    static var cloudSecret: Data {
        secretLock.lock(); defer { secretLock.unlock() }
        if let d = cachedSecret { return d }
        let account = "cloud-secret"
        if let d = RemoteKeychain.get(account) { cachedSecret = d; return d }
        let old = UserDefaults.standard.string(forKey: "remote.cloudSecret").flatMap { Data(base64Encoded: $0) }
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let d = old ?? Data(bytes)
        RemoteKeychain.set(d, for: account)
        if RemoteKeychain.get(account) == d { UserDefaults.standard.removeObject(forKey: "remote.cloudSecret") }
        else if old == nil { UserDefaults.standard.set(d.base64EncodedString(), forKey: "remote.cloudSecret") }   // no Keychain: don't lose it
        cachedSecret = d
        return d
    }
    private static var cachedSecret: Data?
    private static let secretLock = NSLock()

    func start() {
        guard !started else { return }
        started = true
        // A build without the iCloud entitlement would crash on CKContainer: check first.
        guard Self.entitled else {
            if RemoteServer.shared.exposed { startQUIC() }
            setStatus("This build isn't signed for iCloud. Build with Build Triage.command to turn it on.")
            return
        }
        Task { await setUp() }
    }

    static var entitled: Bool {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let v = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-identifiers" as CFString, nil)
        return (v as? [String])?.contains(CloudIDs.container) == true
    }

    private func setStatus(_ s: String) { DispatchQueue.main.async { self.status = s } }

    private func setUp() async {
        do {
            let st = try await container.accountStatus()
            guard st == .available else { setStatus("iCloud is off (optional): paired iPhones still connect straight through your router"); return }
        } catch {
            setStatus("iCloud isn't available: \(error.localizedDescription)")
            return
        }
        _ = try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: CloudIDs.zone), CKRecordZone(zoneID: CloudIDs.alertZone)], deleting: [])
        cloudReady = true
        DispatchQueue.main.async { self.exposureChanged() }
    }

    /// iPhone access or "Reach from anywhere" changed (on main). Only while both are on does this Mac publish itself,
    /// ping STUN and check for knocks; otherwise nothing leaves the Mac, and the old record comes out of iCloud.
    func exposureChanged() {
        if RemoteServer.shared.exposed {
            guard cloudReady, publishTimer == nil else { return }
            openDoors()
            Task { await publish() }
            publishTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in Task { await self?.publish() } }
            // the router forgets idle UDP mappings in about a minute; a tiny STUN ping keeps ours open
            keepAlive = Timer.scheduledTimer(withTimeInterval: 25, repeats: true) { [weak self] _ in Task { await self?.refreshAddress() } }
            if pathWatch == nil {
                let m = NWPathMonitor()
                m.pathUpdateHandler = { [weak self] _ in
                    // give DHCP a moment to hand out the new address, then check
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Task { await self?.refreshAddress() } }
                }
                m.start(queue: .main)
                pathWatch = m
            }
            warmUntil = Date().addingTimeInterval(900)
            pollDelay = 3
            schedulePoll(after: 3)
        } else {
            publishTimer?.invalidate(); publishTimer = nil
            keepAlive?.invalidate(); keepAlive = nil
            pollWork?.cancel(); pollWork = nil
            publicAddress = nil
            guard cloudReady else { return }
            setStatus(RemoteServer.shared.mode == .off ? "Off" : "Home network only. Turn on Reach from anywhere to connect away from home.")
            if UserDefaults.standard.bool(forKey: "cloud.published") { Task { await unpublish() } }
        }
    }

    /// A phone was just around: check for knocks every 3 s for the next 15 minutes, then slow down to once a minute.
    func warm() {
        DispatchQueue.main.async {
            self.warmUntil = Date().addingTimeInterval(900)
            guard self.pollWork != nil, self.pollDelay > 3 else { return }
            self.pollDelay = 3
            self.schedulePoll(after: 3)
        }
    }

    private func schedulePoll(after d: TimeInterval) {     // on main
        pollWork?.cancel()
        let w = DispatchWorkItem { [weak self] in Task { await self?.pollPunch() } }
        pollWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + d, execute: w)
    }

    // MARK: Publishing this Mac

    private var lastLan: [String] = []
    private var pathWatch: NWPathMonitor?

    private func refreshAddress() async {
        guard RemoteServer.shared.exposed else { return }
        // our address on this network changed (the router handed out a new one): tell the phones right away,
        // before another computer gets the old one and answers in our place
        let lan = NetAddrs.lan()
        if lan != lastLan {
            let first = lastLan.isEmpty
            lastLan = lan
            if !first {
                // a new network (or the same one, new address): the old router's door is gone. Forget it, tell
                // the phones where we are now (STUN), then ask this network's router for a door of its own.
                RemoteServer.shared.record("Internet", "Network changed. Updating where phones can find this Mac")
                await MainActor.run { PortMap.udp.stop(); PortMap.tcp.stop() }
                await publish()
                await MainActor.run { self.openDoors() }
                return
            }
        }
        if PortMap.udp.mapped != nil { return }       // the router forwards our port: that address doesn't drift
        guard let a = await Stun.query(localPort: CloudIDs.quicPort) else { return }
        let s = "\(a.host):\(a.port)"
        if s != publicAddress {
            DispatchQueue.main.async { self.publicAddress = s }
            await publish(known: a)
        }
    }

    private var cloudReady = false

    func publish(known: (host: String, port: Int)? = nil) async {
        guard cloudReady, RemoteServer.shared.exposed else { return }   // no iCloud: phones still get our addresses on every connection
        let a: (host: String, port: Int)?
        if let m = PortMap.udp.mapped { a = m }
        else if let known { a = known } else { a = await Stun.query(localPort: CloudIDs.quicPort) }
        if let a { DispatchQueue.main.async { self.publicAddress = "\(a.host):\(a.port)" } }
        let id = RemoteServer.macID
        let rec = CKRecord(recordType: "TriageMac", recordID: CKRecord.ID(recordName: "mac-\(id)", zoneID: CloudIDs.zone))
        rec["macID"] = id
        rec["name"] = Host.current().localizedName ?? "Mac"
        rec["secret"] = Self.cloudSecret
        rec["lan"] = NetAddrs.lan()
        rec["publicHost"] = a?.host
        rec["publicPort"] = a?.port
        rec["port"] = Int(RemoteServer.preferredPort)
        rec["quicPort"] = Int(CloudIDs.quicPort)
        rec["mode"] = RemoteServer.shared.mode.rawValue + (PortMap.tcp.mapped.map { ";tcp=\($0.port);tls" } ?? "") + (NetAddrs.onVPN() ? ";vpn" : "")
        rec["seen"] = Date()
        do {
            try await CloudSave.one(rec, in: db)
            UserDefaults.standard.set(true, forKey: "cloud.published")
            setStatus(a == nil ? "In iCloud · direct internet connection unavailable on this network"
                      : PortMap.udp.mapped != nil ? "In iCloud · reachable from anywhere (router door open)"
                      : "In iCloud · reachable from most networks (router has no automatic port forwarding)")
        } catch {
            setStatus("Couldn't update iCloud: \(error.localizedDescription)")
        }
    }

    /// Reach from anywhere went off: take this Mac's addresses back out of iCloud.
    private func unpublish() async {
        let id = CKRecord.ID(recordName: "mac-\(RemoteServer.macID)", zoneID: CloudIDs.zone)
        if (try? await db.modifyRecords(saving: [], deleting: [id])) != nil { UserDefaults.standard.set(false, forKey: "cloud.published") }
    }

    // MARK: "Your AI needs you" while the iPhone app is closed

    /// iCloud can carry an alert (the phone watches the TriageAlerts zone, and Apple pushes each change).
    var canAlert: Bool { cloudReady }

    /// One small record: who's asking, on which computer, and the short message. The phone deletes it when it lands;
    /// AIAlerts deletes it here after a few minutes either way.
    func postAlert(id: String, title: String, message: String) async throws {
        guard cloudReady else { throw RemoteError(message: "iCloud isn't available on this Mac") }
        if !alertZoneMade {
            _ = try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: CloudIDs.alertZone)], deleting: [])
            alertZoneMade = true
        }
        let rec = CKRecord(recordType: "TriageAlert", recordID: CKRecord.ID(recordName: id, zoneID: CloudIDs.alertZone))
        rec["macID"] = RemoteServer.macID
        rec["computer"] = Host.current().localizedName ?? "Mac"
        rec["os"] = "mac"
        rec["title"] = title
        rec["message"] = message
        rec["at"] = Date()
        try await CloudSave.one(rec, in: db)
    }

    func deleteAlerts(_ ids: [String]) async {
        guard cloudReady, !ids.isEmpty else { return }
        _ = try? await db.modifyRecords(saving: [], deleting: ids.map { CKRecord.ID(recordName: $0, zoneID: CloudIDs.alertZone) })
    }
    private var alertZoneMade = false

    // MARK: A phone knocking from the internet

    /// Every 3 s while a phone has been around lately, backing off to once a minute when nobody is.
    private func pollPunch() async {
        let served = await servePunch()
        DispatchQueue.main.async {
            guard self.pollWork != nil, RemoteServer.shared.exposed else { return }
            if served { self.warmUntil = Date().addingTimeInterval(900) }
            self.pollDelay = Date() < self.warmUntil ? 3 : min(self.pollDelay * 2, 60)
            self.schedulePoll(after: self.pollDelay)
        }
    }

    private func servePunch() async -> Bool {
        guard RemoteServer.shared.exposed else { return false }
        let id = CKRecord.ID(recordName: "punch-\(RemoteServer.macID)", zoneID: CloudIDs.zone)
        guard let rec = try? await db.record(for: id), (rec["state"] as? String) == "ask",
              let ph = rec["phoneHost"] as? String, let pp = rec["phonePort"] as? Int,
              let at = rec["at"] as? Date, -at.timeIntervalSinceNow < 30 else { return false }
        if let last = lastPunch, -last.timeIntervalSinceNow < 1 { return false }
        lastPunch = Date()
        // fresh mapping first (the router may have moved us), then open the door toward the phone
        var me = PortMap.udp.mapped
        if me == nil { me = await Stun.query(localPort: CloudIDs.quicPort) }
        Punch.knock(from: CloudIDs.quicPort, to: ph, port: pp)
        rec["state"] = "ready"
        rec["macHost"] = me?.host ?? (rec["macHost"] as? String)
        rec["macPort"] = me?.port ?? (rec["macPort"] as? Int)
        try? await CloudSave.one(rec, in: db)
        RemoteServer.shared.record("Phone", "Opened a direct internet connection")
        return true
    }

    // MARK: The internet-facing door: QUIC on a fixed port

    /// Ask the home router to forward our ports (UPnP / NAT-PMP through mDNSResponder) and listen for QUIC.
    /// Paired phones learn the addresses on every connection, so this works with or without iCloud.
    func openDoors() {
        guard RemoteServer.shared.exposed else { return }
        startQUIC()
        Introducer.shared.start()       // the way in when none of the direct ones work
        PortMap.udp.start(port: CloudIDs.quicPort) { [weak self] mapped in Task { await self?.publish(known: mapped) } }
        // and a TCP door for the same WebSocket the phone uses at home: gets through carrier networks and relays
        // that drop UDP replies
        PortMap.tcp.start(port: RemoteServer.tlsPort) { [weak self] _ in Task { await self?.publish() } }
    }

    var quicOpen: Bool { quic != nil }

    func closeQUIC() {
        quic?.cancel()
        quic = nil
    }

    fileprivate func startQUIC() {
        guard quic == nil else { return }
        guard let identity = QuicIdentity.load(), let sid = sec_identity_create(identity) else {
            setStatus("Couldn't create the connection certificate")
            return
        }
        let q = NWProtocolQUIC.Options(alpn: ["triage"])
        sec_protocol_options_set_local_identity(q.securityProtocolOptions, sid)
        q.idleTimeout = 180_000         // a phone frozen in the background for a quick app switch keeps its connection
        let params = NWParameters(quic: q)
        params.allowLocalEndpointReuse = true
        params.defaultProtocolStack.applicationProtocols.insert(NWProtocolFramer.Options(definition: TriageFramer.definition), at: 0)
        do {
            let l = try NWListener(using: params, on: NWEndpoint.Port(rawValue: CloudIDs.quicPort)!)
            l.newConnectionHandler = { c in RemoteServer.shared.acceptFramed(c) }
            l.stateUpdateHandler = { [weak self] st in
                switch st {
                case .ready: RemoteServer.shared.record("Internet", "QUIC door listening on UDP \(CloudIDs.quicPort)")
                case .failed(let e): self?.setStatus("Internet door closed: \(e.localizedDescription)"); self?.quic = nil
                    RemoteServer.shared.record("Internet", "QUIC door failed: \(e.localizedDescription)")
                default: break
                }
            }
            l.start(queue: RemoteServer.shared.queue)
            quic = l
        } catch {
            setStatus("Couldn't open the internet door: \(error.localizedDescription)")
        }
    }
}

// MARK: - Length-prefixed messages over a QUIC stream (same messages the WebSocket carries on Wi-Fi)

final class TriageFramer: NWProtocolFramerImplementation {
    static let label = "Triage"
    static let definition = NWProtocolFramer.Definition(implementation: TriageFramer.self)

    required init(framer: NWProtocolFramer.Instance) {}
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .ready }
    func wakeup(framer: NWProtocolFramer.Instance) {}
    func stop(framer: NWProtocolFramer.Instance) -> Bool { true }
    func cleanup(framer: NWProtocolFramer.Instance) {}

    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {
        var len = UInt32(messageLength).bigEndian
        framer.writeOutput(data: Data(bytes: &len, count: 4))
        try? framer.writeOutputNoCopy(length: messageLength)
    }

    func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        while true {
            var len: UInt32 = 0
            let got = framer.parseInput(minimumIncompleteLength: 4, maximumLength: 4) { buf, _ in
                guard let buf, buf.count >= 4 else { return 0 }
                var v: UInt32 = 0
                memcpy(&v, buf.baseAddress!, 4)
                len = UInt32(bigEndian: v)
                return 4
            }
            guard got else { return 4 }
            // the same 16 MB ceiling the WebSocket has: a stranger can't make us hold more before the handshake
            if len > 16 << 20 { framer.markFailed(error: .posix(.EMSGSIZE)); return 0 }
            let msg = NWProtocolFramer.Message(definition: Self.definition)
            if !framer.deliverInputNoCopy(length: Int(len), message: msg, isComplete: true) { return 0 }
        }
    }

    static var context: NWConnection.ContentContext {
        NWConnection.ContentContext(identifier: "triage", metadata: [NWProtocolFramer.Message(definition: definition)])
    }
}

// MARK: - STUN: "what does the internet see me as?"

enum Stun {
    static let servers: [(String, UInt16)] = [("stun.l.google.com", 19302), ("stun.cloudflare.com", 3478), ("stun1.l.google.com", 19302)]

    static func query(localPort: UInt16) async -> (host: String, port: Int)? {
        for (h, p) in servers {
            if let r = await once(h, p, localPort) { return r }
        }
        return nil
    }

    private final class Once: @unchecked Sendable {
        let lock = NSLock(); var done = false
        func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
    }

    private static func once(_ host: String, _ port: UInt16, _ local: UInt16) async -> (host: String, port: Int)? {
        await withCheckedContinuation { cont in
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            params.requiredLocalEndpoint = .hostPort(host: .ipv4(.any), port: NWEndpoint.Port(rawValue: local)!)
            let c = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: params)
            let gate = Once()
            let finish: ((host: String, port: Int)?) -> Void = { r in
                guard gate.take() else { return }
                c.cancel()
                cont.resume(returning: r)
            }
            var req = Data([0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xA4, 0x42])
            req.append(Data((0..<12).map { _ in UInt8.random(in: 0...255) }))
            c.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    c.send(content: req, completion: .contentProcessed { _ in })
                    c.receiveMessage { d, _, _, _ in finish(d.flatMap(parse)) }
                case .failed, .cancelled: finish(nil)
                default: break
                }
            }
            c.start(queue: .global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.5) { finish(nil) }
        }
    }

    static func parse(_ d: Data) -> (host: String, port: Int)? {
        let b = [UInt8](d)
        guard b.count >= 20 else { return nil }
        var i = 20
        while i + 4 <= b.count {
            let t = Int(b[i]) << 8 | Int(b[i + 1]), l = Int(b[i + 2]) << 8 | Int(b[i + 3]), v = i + 4
            if (t == 0x0020 || t == 0x0001), l >= 8, v + 8 <= b.count, b[v + 1] == 0x01 {
                var port = Int(b[v + 2]) << 8 | Int(b[v + 3])
                var ip = [b[v + 4], b[v + 5], b[v + 6], b[v + 7]]
                if t == 0x0020 {
                    port ^= 0x2112
                    ip = zip(ip, [UInt8(0x21), 0x12, 0xA4, 0x42]).map { $0 ^ $1 }
                }
                return (ip.map { String($0) }.joined(separator: "."), port)
            }
            i = v + ((l + 3) & ~3)
        }
        return nil
    }
}

// MARK: - Asking the home router to forward our port (mDNSResponder speaks UPnP and NAT-PMP for us)

final class PortMap {
    static let udp = PortMap(tcp: false)
    static let tcp = PortMap(tcp: true)
    let isTCP: Bool
    init(tcp: Bool) { isTCP = tcp }
    private(set) var mapped: (host: String, port: Int)?
    private var ref: DNSServiceRef?
    private var onChange: (((host: String, port: Int)) -> Void)?

    func stop() {
        guard let r = ref else { return }
        DNSServiceRefDeallocate(r)                  // mDNSResponder removes the router's forwarding
        ref = nil
        mapped = nil
        RemoteServer.shared.record("Internet", "Router \(isTCP ? "TCP" : "UDP") forwarding closed")
    }

    private var internalPort: UInt16 = 0
    private var anyPort = false

    func start(port: UInt16, onChange: @escaping ((host: String, port: Int)) -> Void) {
        guard NetOptions.router else { return }         // Settings › Advanced › Ask the router to open ports
        guard ref == nil else { return }
        self.onChange = onChange
        internalPort = port
        anyPort = false
        create(external: port)
    }

    /// When another computer at home (the PC) already owns this door, the router answers with no port. Ask once
    /// more for any free door; the phone learns the real one through iCloud, so its number doesn't matter.
    private func retryAnyPort() {
        guard !anyPort, let r = ref else { return }
        DNSServiceRefDeallocate(r); ref = nil
        anyPort = true
        RemoteServer.shared.record("Internet", "Router door \(internalPort) is taken by another computer. Asking for any free door")
        create(external: 0)
    }

    private func create(external: UInt16) {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let err = DNSServiceNATPortMappingCreate(&ref, 0, 0, DNSServiceProtocol(isTCP ? kDNSServiceProtocol_TCP : kDNSServiceProtocol_UDP),
                                                 internalPort.bigEndian, external.bigEndian, 7200, { _, _, _, err, addr, _, intPort, ext, _, ctx in
            guard let ctx else { return }
            let me = Unmanaged<PortMap>.fromOpaque(ctx).takeUnretainedValue()
            let extPort = Int(UInt16(bigEndian: ext))
            guard err == kDNSServiceErr_NoError, addr != 0, extPort != 0 else {
                me.mapped = nil
                if err == kDNSServiceErr_NoError && addr != 0 && !me.anyPort {
                    DispatchQueue.main.async { me.retryAnyPort() }
                    return
                }
                RemoteServer.shared.record("Internet", err == kDNSServiceErr_NoError
                    ? (addr == 0 ? "Router didn't answer. Turn on UPnP or NAT-PMP in its settings"
                                 : "Router refused every door for \(me.isTCP ? "TCP" : "UDP")")
                    : "Router \(me.isTCP ? "TCP" : "UDP") forwarding unavailable (error \(err))")
                return
            }
            let b = withUnsafeBytes(of: addr) { Array($0) }          // network order: first byte is the first octet
            let host = b.map { String($0) }.joined(separator: ".")
            me.mapped = (host, extPort)
            RemoteServer.shared.record("Internet", "Router forwards \(host):\(extPort) → this Mac's \(me.isTCP ? "TCP" : "UDP") \(UInt16(bigEndian: intPort))")
            me.onChange?((host, extPort))
        }, ctx)
        guard err == kDNSServiceErr_NoError, let ref else { self.ref = nil; return }
        DNSServiceSetDispatchQueue(ref, .main)
    }
}

// MARK: - Opening our router toward the phone

enum Punch {
    /// A few small UDP packets from our QUIC port toward the phone's public address. Our router now expects
    /// traffic from there, so the phone's QUIC handshake gets in. The socket closes quickly so QUIC answers it.
    static func knock(from local: UInt16, to host: String, port: Int) {
        guard let raw = UInt16(exactly: port), raw > 0, let p = NWEndpoint.Port(rawValue: raw) else { return }   // a bad port never crashes
        let params = NWParameters.udp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.any), port: NWEndpoint.Port(rawValue: local)!)
        let c = NWConnection(host: NWEndpoint.Host(host), port: p, using: params)
        c.stateUpdateHandler = { st in
            guard case .ready = st else { return }
            for i in 0..<4 {
                DispatchQueue.global().asyncAfter(deadline: .now() + Double(i) * 0.12) {
                    c.send(content: Data("triage-knock".utf8), completion: .contentProcessed { _ in })
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) { c.cancel() }
        }
        c.start(queue: .global(qos: .userInteractive))
    }
}

// MARK: - Addresses this Mac can be reached at

enum NetAddrs {
    private static func ipv4s() -> [(iface: String, ip: String)] {
        var out: [(String, String)] = []
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return [] }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = p {
            let ifa = cur.pointee
            if let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET), (Int32(ifa.ifa_flags) & IFF_UP) != 0, (Int32(ifa.ifa_flags) & IFF_LOOPBACK) == 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    out.append((String(cString: ifa.ifa_name), String(cString: host)))
                }
            }
            p = ifa.ifa_next
        }
        return out
    }

    /// Global IPv6 addresses (2000::/3): a phone with IPv6 can often reach these straight, no router door needed.
    static func publicV6() -> [String] {
        var out: [String] = []
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return [] }
        defer { freeifaddrs(ifap) }
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = p {
            let ifa = cur.pointee
            if let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET6), (Int32(ifa.ifa_flags) & IFF_UP) != 0, (Int32(ifa.ifa_flags) & IFF_LOOPBACK) == 0,
               String(cString: ifa.ifa_name).hasPrefix("en") {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if let f = ip.first, f == "2" || f == "3" { out.append(ip) }
                }
            }
            p = ifa.ifa_next
        }
        return Array(out.prefix(3))
    }

    static func lan() -> [String] {
        ipv4s().filter { !$0.ip.hasPrefix("100.") && !$0.ip.hasPrefix("169.254.") }.map(\.ip)
    }

    /// Tailscale hands out 100.64.0.0/10.
    static func tailscale() -> String? {
        ipv4s().first { a in
            let parts = a.ip.split(separator: ".").compactMap { Int($0) }
            return parts.count == 4 && parts[0] == 100 && (64...127).contains(parts[1])
        }?.ip
    }
}

// MARK: - The certificate QUIC needs (made once, kept in Application Support)

enum QuicIdentity {
    /// The .p12's password: random per Mac and kept in the Keychain (copies made before this used "triage").
    private static var password: String {
        if let d = RemoteKeychain.get("quic.p12"), let s = String(data: d, encoding: .utf8) { return s }
        return "triage"
    }

    static func load() -> SecIdentity? {
        let dir = Shell.supportDir
        let p12 = dir.appendingPathComponent("remote-quic.p12")
        let fm = FileManager.default
        if !fm.fileExists(atPath: p12.path) {
            // the private key is made in a folder only this account can open, and lives as a PEM for a moment only
            let tmp = fm.temporaryDirectory.appendingPathComponent("triage-quic-\(UUID().uuidString)")
            try? fm.createDirectory(at: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: tmp) }
            let key = tmp.appendingPathComponent("key.pem"), cert = tmp.appendingPathComponent("cert.pem")
            let pass = Data((0..<24).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
            RemoteKeychain.set(Data(pass.utf8), for: "quic.p12")
            run(["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key.path, "-out", cert.path, "-days", "3650", "-subj", "/CN=Triage"])
            run(["pkcs12", "-export", "-inkey", key.path, "-in", cert.path, "-out", p12.path, "-passout", "env:TRIAGE_P12"],
                env: ["TRIAGE_P12": pass])        // (not on the command line, where any process could read it)
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: p12.path)
        }
        guard let data = try? Data(contentsOf: p12) else { return nil }
        var opts: [String: Any] = [kSecImportExportPassphrase as String: password]
        if #available(macOS 15.0, *) { opts[kSecImportToMemoryOnly as String] = true }
        var items: CFArray?
        guard SecPKCS12Import(data as CFData, opts as CFDictionary, &items) == errSecSuccess,
              let first = (items as? [[String: Any]])?.first, let id = first[kSecImportItemIdentity as String] else { return nil }
        return (id as! SecIdentity)
    }

    private static func run(_ args: [String], env: [String: String] = [:]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        p.arguments = args
        if !env.isEmpty { p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 } }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }
}


/// CloudKit reports a failed record inside the result, not by throwing: surface it.
enum CloudSave {
    static func one(_ rec: CKRecord, in db: CKDatabase) async throws {
        let r = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
        if case .failure(let e)? = r.saveResults[rec.recordID] { throw e }
    }
}

// MARK: - The card a paired phone keeps to find this Mac again from anywhere

/// Handed over on every connection (no iCloud, no server of ours): home addresses, the router's forwarded doors,
/// and public IPv6 addresses. The phone tries them in order when it's away from home.
enum Reach {
    static func card() -> [String: Any] {
        var d: [String: Any] = [
            "id": RemoteServer.macID, "name": Host.current().localizedName ?? "Mac", "os": "mac",
            "port": Int(RemoteServer.preferredPort), "lan": NetAddrs.lan(), "v6": NetOptions.ipv6 ? NetAddrs.publicV6() : [],
        ]
        d["doors"] = "QUIC \(CloudPresence.shared.quicOpen ? "listening" : "off") · router UDP \(PortMap.udp.mapped.map { "\($0.port)" } ?? "none") · router TCP \(PortMap.tcp.mapped.map { "\($0.port)" } ?? "none")"
        if let t = PortMap.tcp.mapped { d["publicHost"] = t.host; d["tcp"] = t.port; d["tls"] = true }
        if let u = PortMap.udp.mapped { d["publicHost"] = u.host; d["publicPort"] = u.port }
        d["rv"] = Introducer.token          // lets this phone ask Triage's introducer to knock for it
        d["wol"] = Wake.mine()              // lets the phone wake this Mac (Wake for network access on) from home
        return d
    }
}


extension NetAddrs {
    /// A VPN is carrying this Mac's traffic (a work VPN, for example): a tunnel interface with an IPv4 address.
    /// macOS keeps utun interfaces of its own, but those only carry IPv6 link-local addresses.
    static func onVPN() -> Bool {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return false }
        defer { freeifaddrs(head) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = p.pointee
            let name = String(cString: i.ifa_name)
            guard name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec") || name.hasPrefix("tap") || name.hasPrefix("tun"),
                  (i.ifa_flags & UInt32(IFF_UP)) != 0, let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            // Tailscale is a tunnel too, but it's a way in, not a work VPN: its addresses are 100.64.0.0/10
            let first2 = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { withUnsafeBytes(of: $0.pointee.sin_addr) { Array($0.prefix(2)) } }
            if first2[0] == 100 && (64...127).contains(first2[1]) { continue }
            return true
        }
        return false
    }
}


/// Settings › Advanced › Remote access network: each way in can be turned off (for troubleshooting). Read at start.
enum NetOptions {
    private static func on(_ k: String) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? true }
    static var introducer: Bool { on("net.introducer") }
    static var ipv6: Bool { on("net.ipv6") }
    static var router: Bool { on("net.router") }
}
