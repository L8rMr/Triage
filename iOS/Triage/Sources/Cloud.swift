import Foundation
import CloudKit
import Network
import Security

// MARK: - Your Macs, from your iCloud (same Apple ID = no code, found anywhere)

enum CloudIDs {
    static let container = "iCloud.com.alenlvovich.triage"
    static let zone = CKRecordZone.ID(zoneName: "Triage", ownerName: CKCurrentUserDefaultName)
    /// AI alerts: a zone of their own, watched as a whole (iCloud production refuses new record-type sign-ups).
    static let alertZone = CKRecordZone.ID(zoneName: "TriageAlerts", ownerName: CKCurrentUserDefaultName)
}

struct WolTarget: Equatable { let mac: String; let bcast: String?; let wired: Bool }

struct CloudMac: Identifiable, Equatable {
    let id: String            // the Mac's macID
    let name: String
    let secret: Data
    let lan: [String]
    let tailscale: String?
    var publicHost: String?
    let publicPort: Int?
    let port: Int
    let mode: String
    let seen: Date
    /// Public IPv6 addresses (from the computer's own card; iCloud records don't carry them).
    var v6: [String] = []
    /// Known through iCloud (can knock through it). False for a card the computer handed over itself.
    var fromCloud = true
    /// What the computer said about its own doors last time it was reached ("QUIC listening · router UDP 52385 · …").
    var doors: String? = nil
    /// The same home's address as another computer reports it now: a PC that isn't in iCloud sits behind the same
    /// router as a Mac that is, so when the home's address changes, the Mac's fresh one is the PC's too.
    var homeNow: String? = nil
    /// The computer's token at Triage's introducer (from its card): lets this phone ask it to knock.
    var rv: String? = nil
    /// Wake-on-LAN: its network cards' hardware and broadcast addresses (from its card).
    var wol: [WolTarget] = []
    /// Reachable away from home (not just on its Wi-Fi): iCloud, the introducer, a router door, or IPv6.
    var reachableAway: Bool { fromCloud || rv != nil || publicHost != nil || !v6.isEmpty }
    /// The router's TCP door to the Mac's WebSocket port, when it opened one (sent inside "mode": "full;tcp=52384").
    var tcpPort: Int? { mode.split(separator: ";").first { $0.hasPrefix("tcp=") }.flatMap { Int($0.dropFirst(4)) } }
    /// "mac" or "windows" (a PC adds "os=windows" to "mode").
    var os: String { mode.split(separator: ";").first { $0.hasPrefix("os=") }.map { String($0.dropFirst(3)) } ?? "mac" }
    /// The router door wants TLS around the WebSocket.
    var tls: Bool { mode.split(separator: ";").contains("tls") }
    /// The computer said a VPN (a work VPN, say) carries its traffic.
    var vpn: Bool { mode.split(separator: ";").contains("vpn") }
}

final class CloudDirectory: ObservableObject {
    static let shared = CloudDirectory()
    /// Every computer reachable from anywhere: what iCloud knows, plus the cards paired computers handed this phone.
    @Published private(set) var macs: [CloudMac] = Cards.all
    private var fromICloud: [CloudMac] = []

    /// iCloud's records win (they can knock); a card fills in what iCloud lacks or stands in when there's no iCloud.
    private func merged() -> [CloudMac] {
        let cards = Cards.all
        var out = fromICloud.map { m -> CloudMac in
            var m = m
            if let c = cards.first(where: { $0.id == m.id }) { m.v6 = c.v6; m.doors = c.doors; m.rv = c.rv; m.wol = c.wol }
            return m
        }
        for c in cards where !out.contains(where: { $0.id == c.id || $0.name == c.name }) { out.append(c) }
        return Self.withHomeNow(out)
    }

    /// Computers seen behind the same address are remembered as sharing a home. Later, if one of them (in iCloud,
    /// so always fresh) reports a new address, the others that can't say so themselves are tried there too.
    /// Computers on different networks never match, so nothing changes for them.
    static func withHomeNow(_ all: [CloudMac]) -> [CloudMac] {
        var twins = UserDefaults.standard.dictionary(forKey: "home.twins") as? [String: String] ?? [:]
        let fresh = all.filter { $0.fromCloud && $0.publicHost != nil }
        for m in all where !m.fromCloud {
            if let h = m.publicHost, let t = fresh.first(where: { $0.publicHost == h && $0.id != m.id }) { twins[m.id] = t.id }
        }
        UserDefaults.standard.set(twins, forKey: "home.twins")
        return all.map { m in
            var m = m
            if !m.fromCloud, let tid = twins[m.id], let t = fresh.first(where: { $0.id == tid }),
               let h = t.publicHost, h != m.publicHost { m.homeNow = h }
            return m
        }
    }

    /// A computer just handed over a fresh card.
    func cardsChanged() { DispatchQueue.main.async { self.macs = self.merged() } }
    @Published private(set) var status = ""

    private lazy var container = CKContainer(identifier: CloudIDs.container)
    private var db: CKDatabase { container.privateCloudDatabase }

    /// Pairing keys learned from iCloud, by macID (the Mac checks them during the handshake).
    static func secret(for macID: String) -> Data? { Keychain.get("cloud-\(macID)") }
    static var knownMacIDs: [String] { UserDefaults.standard.stringArray(forKey: "cloud.macIDs") ?? [] }

    func refreshSoon() { Task { try? await Task.sleep(for: .seconds(2)); await refresh() } }

    func refresh() async {
        do {
            guard try await container.accountStatus() == .available else {
                await MainActor.run { status = "Sign in to iCloud to find your computers anywhere" }
                return
            }
            var records: [CKRecord] = []
            var notes: [String] = []
            do {
                let changes = try await db.recordZoneChanges(inZoneWith: CloudIDs.zone, since: nil)
                for (_, result) in changes.modificationResultsByID {
                    switch result {
                    case .success(let mod): records.append(mod.record)
                    case .failure(let e): notes.append(e.localizedDescription)
                    }
                }
            } catch { notes.append(error.localizedDescription) }
            // Belt and braces: ask for the Macs this phone already knows by name.
            let have = Set(records.map(\.recordID.recordName))
            let ids = Self.knownMacIDs.map { CKRecord.ID(recordName: "mac-\($0)", zoneID: CloudIDs.zone) }.filter { !have.contains($0.recordName) }
            if !ids.isEmpty, let got = try? await db.records(for: ids) {
                for (_, r) in got { if case .success(let rec) = r { records.append(rec) } }
            }
            // And ask for every Mac record outright (works even when the zone's change feed comes back empty).
            if !records.contains(where: { $0.recordType == "TriageMac" }) {
                do {
                    let q = CKQuery(recordType: "TriageMac", predicate: NSPredicate(value: true))
                    let res = try await db.records(matching: q, inZoneWith: CloudIDs.zone, resultsLimit: 20)
                    for (_, r) in res.matchResults { if case .success(let rec) = r { records.append(rec) } }
                } catch { notes.append(error.localizedDescription) }
            }
            var found: [CloudMac] = []
            for r in records {
                guard r.recordType == "TriageMac", let id = r["macID"] as? String, let secret = r["secret"] as? Data else { continue }
                found.append(CloudMac(id: id, name: r["name"] as? String ?? "Mac", secret: secret, lan: r["lan"] as? [String] ?? [],
                                      tailscale: r["tailscale"] as? String, publicHost: r["publicHost"] as? String,
                                      publicPort: r["publicPort"] as? Int, port: r["port"] as? Int ?? 52384,
                                      mode: r["mode"] as? String ?? "full", seen: r["seen"] as? Date ?? .distantPast))
                Keychain.set(secret, for: "cloud-\(id)")
            }
            found.sort { $0.seen > $1.seen }
            if !found.isEmpty { UserDefaults.standard.set(found.map(\.id), forKey: "cloud.macIDs") }
            let why = found.isEmpty
                ? "No Mac in this iPhone's iCloud (\(records.count) record\(records.count == 1 ? "" : "s") found\(notes.first.map { " · " + $0 } ?? "")). Is the Mac signed into the same Apple Account?"
                : ""
            await MainActor.run { fromICloud = found; macs = merged(); status = Cards.all.isEmpty ? why : "" }
        } catch {
            await MainActor.run { status = "iCloud: \(error.localizedDescription)" }
        }
    }

    /// Ask the Mac (through iCloud) to open its router toward us, and wait for its fresh address.
    func knock(_ mac: CloudMac, from me: (host: String, port: Int)) async throws -> (host: String, port: Int) {
        let id = CKRecord.ID(recordName: "punch-\(mac.id)", zoneID: CloudIDs.zone)
        let rec = CKRecord(recordType: "TriagePunch", recordID: id)
        rec["phoneHost"] = me.host
        rec["phonePort"] = me.port
        rec["state"] = "ask"
        rec["at"] = Date()
        try await CloudSave.one(rec, in: db)
        // the Mac checks every few seconds
        for _ in 0..<24 {
            try await Task.sleep(for: .milliseconds(500))
            if let r = try? await db.record(for: id), (r["state"] as? String) == "ready",
               let h = (r["macHost"] as? String) ?? mac.publicHost, let p = (r["macPort"] as? Int) ?? mac.publicPort {
                return (h, p)
            }
        }
        throw LinkError("\(mac.name) didn't answer. Make sure it's awake with Triage open.")
    }
}

// MARK: - Length-prefixed messages over QUIC (mirror of the Mac's framer)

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
            // the same 16 MB ceiling as the WebSocket: whatever answers can't make the phone hold more
            if len > 16 << 20 { framer.markFailed(error: .posix(.EMSGSIZE)); return 0 }
            let msg = NWProtocolFramer.Message(definition: Self.definition)
            if !framer.deliverInputNoCopy(length: Int(len), message: msg, isComplete: true) { return 0 }
        }
    }

    static var context: NWConnection.ContentContext {
        NWConnection.ContentContext(identifier: "triage", metadata: [NWProtocolFramer.Message(definition: definition)])
    }
}

// MARK: - STUN

enum Stun {
    static let servers: [(String, UInt16)] = [("stun.l.google.com", 19302), ("stun.cloudflare.com", 3478), ("stun1.l.google.com", 19302)]

    struct Seen { let host: String; let port: Int; let local: NWEndpoint }

    /// Our public address as the internet sees it, plus the exact local address/port the answer came back to
    /// (QUIC then leaves from that same spot, so the router mapping matches). Works on IPv4, IPv6 and NAT64 networks.
    static func query() async -> Seen? {
        for (h, p) in servers {
            if let r = await once(h, p) { return r }
        }
        return nil
    }

    private final class Once: @unchecked Sendable {
        let lock = NSLock(); var done = false
        func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
    }

    private static func once(_ host: String, _ port: UInt16) async -> Seen? {
        await withCheckedContinuation { cont in
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            params.preferNoProxies = true
            // Ask over IPv4 on purpose (the Mac's address is IPv4): on IPv6-only carriers the phone still gets the
            // carrier's IPv4 mapping this way, through NAT64.
            let target: NWEndpoint.Host = ipv4(host).map { .ipv4($0) } ?? NWEndpoint.Host(host)
            let c = NWConnection(host: target, port: NWEndpoint.Port(rawValue: port)!, using: params)
            let gate = Once()
            let finish: (Seen?) -> Void = { r in
                guard gate.take() else { return }
                c.cancel()
                cont.resume(returning: r)
            }
            var req = Data([0x00, 0x01, 0x00, 0x00, 0x21, 0x12, 0xA4, 0x42])
            req.append(Data((0..<12).map { _ in UInt8.random(in: 0...255) }))
            c.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    let local = c.currentPath?.localEndpoint
                    c.send(content: req, completion: .contentProcessed { _ in })
                    c.receiveMessage { d, _, _, _ in
                        guard let local, let m = d.flatMap(parse) else { finish(nil); return }
                        finish(Seen(host: m.host, port: m.port, local: local))
                    }
                case .failed, .cancelled: finish(nil)
                default: break
                }
            }
            c.start(queue: .global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) { finish(nil) }
        }
    }

    private static func ipv4(_ name: String) -> IPv4Address? {
        var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_DGRAM, ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(name, nil, &hints, &res) == 0, let r = res else { return nil }
        defer { freeaddrinfo(res) }
        guard let sa = r.pointee.ai_addr else { return nil }
        return sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sin in
            withUnsafeBytes(of: sin.pointee.sin_addr) { IPv4Address(Data($0)) }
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

// MARK: Which network the phone is on (Wi-Fi addresses are pointless on cellular)

final class PathWatch {
    static let shared = PathWatch()
    private let monitor = NWPathMonitor()
    private(set) var onWiFi = true
    /// The real network under any VPN (Wi-Fi or cellular). Internet routes to the Mac use it directly.
    private(set) var physical: NWInterface?
    /// A VPN tunnel is carrying traffic (work VPNs, for example).
    private(set) var vpn = false
    var changed: (() -> Void)?

    private init() {
        monitor.pathUpdateHandler = { [weak self] p in
            guard let self else { return }
            let wifi = p.usesInterfaceType(.wifi) || p.usesInterfaceType(.wiredEthernet)
            let real = p.availableInterfaces.filter { [.wifi, .wiredEthernet, .cellular].contains($0.type) }
            // iOS always has utun interfaces of its own; a VPN is only "on" when traffic actually goes through a tunnel
            let vpnWas = self.vpn
            self.vpn = p.usesInterfaceType(.other)
            self.physical = real.first { $0.type != .cellular && wifi } ?? real.first { $0.type == .cellular } ?? real.first
            let was = self.onWiFi
            self.onWiFi = wifi
            if was != wifi || vpnWas != self.vpn { DispatchQueue.main.async { self.changed?() } }
        }
        monitor.start(queue: DispatchQueue(label: "triage.path"))
    }
}


/// CloudKit reports a failed record inside the result, not by throwing: surface it.
enum CloudSave {
    static func one(_ rec: CKRecord, in db: CKDatabase) async throws {
        let r = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .allKeys)
        if case .failure(let e)? = r.saveResults[rec.recordID] { throw e }
    }
}


// MARK: The Mac's address in the form this network can route

enum Resolve {
    /// On IPv6-only carriers (T-Mobile and others) an IPv4 address only works through the phone's IPv4 translator,
    /// which a direct (non-VPN) route can't use. getaddrinfo turns the IPv4 address into the carrier's NAT64 IPv6
    /// form when the network needs it; on normal networks it hands the IPv4 back unchanged.
    static func routable(_ host: String) -> NWEndpoint.Host {
        var hints = addrinfo(ai_flags: AI_DEFAULT, ai_family: AF_UNSPEC, ai_socktype: SOCK_STREAM, ai_protocol: 0,
                             ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &res) == 0, let first = res else { return NWEndpoint.Host(host) }
        defer { freeaddrinfo(res) }
        var v6: IPv6Address?, v4: IPv4Address?
        var p: UnsafeMutablePointer<addrinfo>? = first
        while let cur = p {
            if let sa = cur.pointee.ai_addr {
                if sa.pointee.sa_family == sa_family_t(AF_INET6), v6 == nil {
                    v6 = sa.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { s in withUnsafeBytes(of: s.pointee.sin6_addr) { IPv6Address(Data($0)) } }
                } else if sa.pointee.sa_family == sa_family_t(AF_INET), v4 == nil {
                    v4 = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { s in withUnsafeBytes(of: s.pointee.sin_addr) { IPv4Address(Data($0)) } }
                }
            }
            p = cur.pointee.ai_next
        }
        if let v6 { return .ipv6(v6) }
        if let v4 { return .ipv4(v4) }
        return NWEndpoint.Host(host)
    }
}

// MARK: - Cards: how to find a paired computer from anywhere, straight from the computer (no iCloud, no server)

enum Cards {
    private static let key = "link.cards"
    private static var raw: [[String: Any]] {
        get { (UserDefaults.standard.data(forKey: key)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? [] }
        set { UserDefaults.standard.set(try? JSONSerialization.data(withJSONObject: newValue), forKey: key) }
    }

    static var all: [CloudMac] {
        raw.compactMap { d -> CloudMac? in
            guard let id = d["id"] as? String, let name = d["name"] as? String else { return nil }
            var mode = "full"
            if let t = d["tcp"] as? Int { mode += ";tcp=\(t)" + (d["tls"] as? Bool == true ? ";tls" : "") }
            mode += ";os=\(d["os"] as? String ?? "mac")"
            return CloudMac(id: id, name: name, secret: Data(), lan: d["lan"] as? [String] ?? [], tailscale: nil,
                            publicHost: d["publicHost"] as? String, publicPort: d["publicPort"] as? Int,
                            port: d["port"] as? Int ?? 52384, mode: mode,
                            seen: Date(timeIntervalSince1970: d["seen"] as? Double ?? 0),
                            v6: d["v6"] as? [String] ?? [], fromCloud: false, doors: d["doors"] as? String,
                            rv: d["rv"] as? String,
                            wol: (d["wol"] as? [[String: Any]] ?? []).compactMap { w in
                                guard let m = w["mac"] as? String, m.range(of: "^([0-9a-f]{2}:){5}[0-9a-f]{2}$", options: .regularExpression) != nil else { return nil }
                                return WolTarget(mac: m, bcast: w["bcast"] as? String, wired: w["wired"] as? Bool ?? false)
                            })
        }
    }

    /// Keep the newest card per computer. An address the router stopped forwarding is dropped; one it still
    /// forwards (or a home address) is kept even when this connection's card left it out.
    /// Another computer answered at this address: it's no longer this one's.
    static func dropLan(_ host: String, from name: String) {
        var r = raw
        for i in r.indices where (r[i]["name"] as? String) == name {
            r[i]["lan"] = (r[i]["lan"] as? [String] ?? []).filter { $0 != host }
        }
        raw = r
        CloudDirectory.shared.cardsChanged()
    }

    static func save(_ card: [String: Any]) {
        guard let id = card["id"] as? String else { return }
        var c = card
        c["seen"] = Date().timeIntervalSince1970
        if c["wol"] == nil, let old = raw.first(where: { $0["id"] as? String == id }) { c["wol"] = old["wol"] }   // keep how to wake it
        if c["publicHost"] == nil, let old = raw.first(where: { $0["id"] as? String == id }) {
            // no door this time (router asleep?): keep the last known public address to try anyway
            c["publicHost"] = old["publicHost"]; c["tcp"] = old["tcp"]; c["publicPort"] = old["publicPort"]; c["tls"] = old["tls"]
        }
        raw = [c] + raw.filter { $0["id"] as? String != id }.prefix(11)
        CloudDirectory.shared.cardsChanged()
    }

    static func forget(name: String) {
        raw = raw.filter { $0["name"] as? String != name }
        CloudDirectory.shared.cardsChanged()
    }

    static func forget(id: String) {
        raw = raw.filter { $0["id"] as? String != id }
        CloudDirectory.shared.cardsChanged()
    }
}

// MARK: - Triage's introducer (a Cloudflare Worker): knocks for us when the computer isn't in iCloud

enum IntroducerClient {
    static let base = "https://triage-relay.alenlvovich.workers.dev"

    /// Ask the computer (through the introducer) to open its router toward us; it answers with its fresh address.
    static func knock(_ mac: CloudMac, from me: (host: String, port: Int)) async throws -> (host: String, port: Int) {
        guard let rv = mac.rv, let url = URL(string: "\(base)/knock/\(rv)") else { throw LinkError("No introducer token for \(mac.name)") }
        var req = URLRequest(url: url, timeoutInterval: 9)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["host": me.host, "port": me.port])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let o = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
            throw LinkError(o["error"] as? String ?? "The introducer couldn't reach \(mac.name)")
        }
        // the computer's own STUN answer; failing that, the home address the introducer saw and the port it last had
        guard let h = (o["host"] as? String) ?? (o["home"] as? String) else { throw LinkError("\(mac.name) didn't say where to find it") }
        return (h, (o["port"] as? Int) ?? mac.publicPort ?? 52385)
    }
}
