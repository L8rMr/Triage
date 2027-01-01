import Foundation
import Darwin

// Live Connections: who every app on this Mac is connected to. Windows has the same (Triage.Core/Wires/Wires.cs): change both together.

/// One open connection. into: the other side called this Mac. down and up: bytes so far, or -1.
struct Wire: Equatable {
    var pid: Int32, app: String, path: String, to: String, port: Int, state: String, into = false, udp = false, down = -1, up = -1
    var key: String { "\(pid) \(to) \(port) \(into) \(udp)" }
}
/// The connections of one app, however many processes it has.
struct WireApp: Identifiable {
    var name: String, path: String, by = Maker(kind: "unknown"), wires: [Wire]
    var id: String { path.isEmpty ? name : path }
    var pid: Int32 { Dictionary(grouping: wires, by: \.pid).max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }?.key ?? 0 }
}
struct Arrival: Equatable { var at: Double, app: String, to: String, port: Int, into: Bool }

/// Whose network an address is in, from a list inside Triage: nothing is looked up.
enum Nets {
    private static let list = """
        Apple 17.0.0.0/8 2620:149::/32 2403:300::/32
        Google 8.8.8.0/24 8.8.4.0/24 34.64.0.0/10 34.128.0.0/10 35.184.0.0/13 35.192.0.0/12 35.208.0.0/12 35.224.0.0/12 35.240.0.0/13 64.233.160.0/19 66.102.0.0/20 72.14.192.0/18 74.125.0.0/16 108.177.0.0/17 142.250.0.0/15 172.217.0.0/16 172.253.0.0/16 173.194.0.0/16 192.178.0.0/15 209.85.128.0/17 216.58.192.0/19 216.239.32.0/19 2607:f8b0::/32 2a00:1450::/32 2001:4860::/32 2404:6800::/32
        Microsoft 13.64.0.0/11 13.104.0.0/14 20.33.0.0/16 20.34.0.0/15 20.36.0.0/14 20.40.0.0/13 20.48.0.0/12 20.64.0.0/10 20.160.0.0/12 20.180.0.0/14 20.184.0.0/13 20.192.0.0/10 40.74.0.0/15 40.76.0.0/14 40.80.0.0/12 40.96.0.0/12 40.112.0.0/13 40.120.0.0/14 40.124.0.0/16 51.104.0.0/15 52.96.0.0/12 52.112.0.0/14 52.120.0.0/14 52.136.0.0/13 52.146.0.0/15 52.148.0.0/14 52.152.0.0/13 52.160.0.0/11 52.224.0.0/11 104.40.0.0/13 104.208.0.0/13 150.171.0.0/16 204.79.197.0/24 2603:1000::/24 2620:1ec::/36
        Amazon 3.0.0.0/8 13.32.0.0/12 13.224.0.0/14 13.249.0.0/16 18.128.0.0/9 34.192.0.0/10 35.160.0.0/12 44.192.0.0/10 52.0.0.0/11 52.32.0.0/11 54.144.0.0/12 54.160.0.0/12 54.192.0.0/12 54.208.0.0/12 54.224.0.0/11 99.84.0.0/16 108.156.0.0/14 143.204.0.0/16 2600:1f00::/24 2600:9000::/28
        Cloudflare 1.1.1.0/24 1.0.0.0/24 104.16.0.0/13 104.24.0.0/14 172.64.0.0/13 162.158.0.0/15 188.114.96.0/20 190.93.240.0/20 198.41.128.0/17 141.101.64.0/18 108.162.192.0/18 173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 197.234.240.0/22 131.0.72.0/22 2606:4700::/32 2400:cb00::/32 2803:f800::/32 2a06:98c0::/29
        GitHub 140.82.112.0/20 192.30.252.0/22 185.199.108.0/22 143.55.64.0/20 2606:50c0::/32
        Fastly 151.101.0.0/16 199.232.0.0/16 146.75.0.0/17 2a04:4e40::/32
        Akamai 2.16.0.0/13 23.32.0.0/11 23.192.0.0/11 95.100.0.0/15 96.6.0.0/15 96.16.0.0/15 104.64.0.0/10 184.24.0.0/13 184.50.0.0/15 184.84.0.0/14 2600:1400::/24
        Meta 31.13.24.0/21 31.13.64.0/18 66.220.144.0/20 69.63.176.0/20 69.171.224.0/19 129.134.0.0/16 157.240.0.0/16 163.70.128.0/17 173.252.64.0/18 179.60.192.0/22 2a03:2880::/32
        Anthropic 160.79.104.0/21 2607:6bc0::/48
        Netflix 23.246.0.0/18 45.57.0.0/17 108.175.32.0/20 198.38.96.0/19 198.45.48.0/20
        Valve 146.66.152.0/21 155.133.224.0/19 162.254.192.0/21 185.25.180.0/22 208.64.200.0/22
        Telegram 91.108.4.0/22 91.108.8.0/21 91.108.16.0/21 91.108.56.0/22 149.154.160.0/20
        """
    private static let homes = "10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16 100.64.0.0/10 fc00::/7 fe80::/10"
    private struct Net { var who: String, net: [UInt8], bits: Int }
    private static let all: [Net] = list.split(separator: "\n").flatMap { l -> [Net] in let p = l.split(separator: " ").map(String.init); return p.dropFirst().compactMap { cut(p[0], $0) } }
    private static let home: [Net] = homes.split(separator: " ").compactMap { cut("", String($0)) }
    private static func cut(_ who: String, _ cidr: String) -> Net? { let p = cidr.split(separator: "/"); guard p.count == 2, let b = bytes(String(p[0])), let n = Int(p[1]) else { return nil }; return Net(who: who, net: b, bits: n) }
    static var count: Int { all.count + home.count }
    private static func within(_ a: [UInt8], _ n: Net) -> Bool {
        guard a.count == n.net.count else { return false }; let whole = n.bits / 8, rest = n.bits % 8
        guard a.prefix(whole).elementsEqual(n.net.prefix(whole)) else { return false }; return rest == 0 || (a[whole] ^ n.net[whole]) >> (8 - rest) == 0
    }
    static func bytes(_ ip: String) -> [UInt8]? {
        let s = String(ip.prefix { $0 != "%" }); var four = in_addr(), six = in6_addr()
        if inet_pton(AF_INET, s, &four) == 1 { return withUnsafeBytes(of: &four) { Array($0) } }
        guard inet_pton(AF_INET6, s, &six) == 1 else { return nil }; let b = withUnsafeBytes(of: &six) { Array($0) }
        return b.prefix(10).allSatisfy { $0 == 0 } && b[10] == 255 && b[11] == 255 ? Array(b.suffix(4)) : b
    }
    /// "" when it isn't a network Triage knows.
    static func who(_ ip: String) -> String { guard let b = bytes(ip) else { return "" }; return all.filter { within(b, $0) }.max { $0.bits < $1.bits }?.who ?? "" }
    /// Your own network at home or work, a VPN's included.
    static func near(_ ip: String) -> Bool { guard let b = bytes(ip) else { return false }; return home.contains { within(b, $0) } }
    static func loop(_ ip: String) -> Bool { guard let b = bytes(ip) else { return false }; return b.count == 4 ? b[0] == 127 || b == [0, 0, 0, 0] : b.dropLast().allSatisfy { $0 == 0 } }
}

/// Words for what's connected. Pure, so every case is tested.
enum WireSay {
    private static func n(_ v: Int, _ one: String, _ many: String? = nil) -> String { "\(v.formatted()) \(v == 1 ? one : many ?? one + "s")" }
    private static func some(_ x: [String]) -> String { var d: [String] = []; for s in x where !d.contains(s) { d.append(s) }; return d.prefix(3).joined(separator: ", ") + (d.count > 3 ? ", and \(d.count - 3) more" : "") }
    static func apps(_ all: [Wire], _ made: ((Wire) -> Maker)? = nil) -> [WireApp] {
        Dictionary(grouping: all) { $0.path.isEmpty ? $0.app : $0.path }.values.map { g in WireApp(name: g[0].app, path: g[0].path, by: g[0].path.isEmpty ? Maker(kind: "unknown") : made?(g[0]) ?? Maker(kind: "unknown"), wires: g.sorted { ($0.to, $0.port, $0.pid) < ($1.to, $1.port, $1.pid) }) }
            .sorted { ($1.wires.count, $0.name.lowercased(), $0.path) < ($0.wires.count, $1.name.lowercased(), $1.path) }
    }
    static func headline(_ apps: [WireApp]) -> String {
        apps.isEmpty ? "Nothing is connected right now." : "\(n(apps.count, "app is", "apps are")) connected to \(n(Set(apps.flatMap(\.wires).map(\.to)).count, "place"))."
    }
    /// Its name when it's known, else the address.
    static func place(_ w: Wire, _ names: [String: String]) -> String { names[w.to].flatMap { $0.isEmpty ? nil : $0 } ?? w.to }
    static func whose(_ ip: String) -> String { let who = Nets.who(ip); return Nets.near(ip) ? "your network" : who.isEmpty ? "" : "\(who)'s network" }
    /// Under the place: the address (when the place is a name), whose it is, and what the port is for.
    static func about(_ w: Wire, _ names: [String: String]) -> String {
        var p: [String] = []; if place(w, names) != w.to { p.append(w.to) }; let o = whose(w.to); if !o.isEmpty { p.append(p.isEmpty ? o.prefix(1).uppercased() + o.dropFirst() : o) }
        let what = XRaySay.port(w.port); p.append((p.isEmpty ? "Port " : "port ") + "\(w.port)" + (what.isEmpty ? "" : " (\(what))") + (w.udp ? ", UDP" : "")); if w.into { p.append("they connected to this computer") }; return p.joined(separator: ", ")
    }
    /// Facts worth a second look, the most telling first. Not a verdict.
    static func notes(_ apps: [WireApp]) -> [String] {
        var l: [String] = []
        for a in apps { let c = a.wires.filter { $0.into && !Nets.near($0.to) }; if !c.isEmpty { l.append("\(some(c.map(\.to))), outside your network, connected to \(a.name) on this computer (port \(Set(c.map(\.port)).sorted().prefix(4).map(String.init).joined(separator: ", "))).") } }
        for a in apps {
            let far = Set(a.wires.map(\.to).filter { !Nets.near($0) }).count; if far == 0 { continue }
            if a.by.kind == "broken" { l.append("\(a.name) was changed after it was signed, and it's connected to \(n(far, "place")) outside your network.") }
            else if XRaySay.odd(a.path) { l.append("\(a.name) runs from a folder where programs don't usually live, and it's connected to \(n(far, "place")) outside your network.") }
            else if a.by.kind == "unsigned" { l.append("Nobody signed \(a.name), and it's connected to \(n(far, "place")) outside your network.") }
        }
        for a in apps { let c = a.wires.filter { !$0.into && !Nets.near($0.to) && [21, 23, 110, 143, 1883, 5900].contains($0.port) }; if let f = c.first { l.append("\(a.name) is talking to \(some(c.map(\.to))) on port \(f.port), which usually has no encryption.") } }
        let web = apps.filter { $0.wires.contains { !$0.into && !$0.udp && $0.port == 80 && !Nets.near($0.to) } }.map(\.name)
        if !web.isEmpty { l.append("\(some(web)) \(Set(web).count == 1 ? "is" : "are") using the web without encryption (port 80). Some of that is normal, like checking certificates.") }
        return l
    }
    /// By place: every address grouped under its name's last two parts, or whose network it's in, or itself.
    static func places(_ apps: [WireApp], _ names: [String: String]) -> [(place: String, apps: [String], count: Int)] {
        Dictionary(grouping: apps.flatMap { a in a.wires.map { (a.name, spot($0, names)) } }) { $0.1.lowercased() }.values
            .map { g in (place: g[0].1, apps: Set(g.map(\.0)).sorted { ($0.lowercased(), $0) < ($1.lowercased(), $1) }, count: g.count) }.sorted { ($1.count, $0.place.lowercased()) < ($0.count, $1.place.lowercased()) }
    }
    private static func spot(_ w: Wire, _ names: [String: String]) -> String {
        let n = names[w.to] ?? ""; if Nets.near(w.to) { return n.isEmpty ? w.to : n }
        if n.contains(".") { let p = n.split(separator: ".").map(String.init); let two = p.count > 2 && p.last!.count == 2 && ["co", "com", "net", "org", "gov", "ac", "edu"].contains(p[p.count - 2].lowercased()); return p.suffix(two ? 3 : 2).joined(separator: ".") }
        let who = Nets.who(w.to); return who.isEmpty ? w.to : "\(who)'s network"
    }
    static func text(_ apps: [WireApp], _ names: [String: String]) -> String { apps.flatMap { a in a.wires.map { "\(a.name) (\($0.pid))\t\($0.into ? "from" : "to") \(place($0, names))\t\($0.to):\($0.port)\t\($0.state)" } }.joined(separator: "\n") }
}

/// What turned up since the page was opened, and how long each has been there. Pure.
struct WireWatch {
    private var since: [String: Double] = [:], known = Set<String>(), begun = false
    /// New meetings: an app and a place that weren't together before. The newest first.
    private(set) var new: [Arrival] = []
    mutating func take(_ now: [Wire], _ t: Double) {
        let here = Set(now.map(\.key)); since = since.filter { here.contains($0.key) }
        for w in now { if since[w.key] == nil { since[w.key] = begun ? t : 0 }; if known.insert("\(w.app) \(w.to) \(w.into)").inserted, begun { new.insert(Arrival(at: t, app: w.app, to: w.to, port: w.port, into: w.into), at: 0) } }
        if new.count > 50 { new.removeLast(new.count - 50) }; if known.count > 20000 { known = [] }; begun = true
    }
    /// 0: it was there before the page was opened.
    func began(_ w: Wire) -> Double { since[w.key] ?? 0 }
}

enum WireReader {
    /// Off the main thread. nettop sees every process, not only your own, and asks nobody: about 50 ms.
    static func read() -> [Wire] {
        parse(Shell.run("/usr/bin/nettop", ["-L", "1", "-n", "-x", "-J", "state,bytes_in,bytes_out"], timeout: 6)) { pid, short in
            let p = XRayer.path(pid); if let r = p.range(of: ".app/") { let b = String(p[..<r.lowerBound]) + ".app"; return ((b as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: ""), b) }
            return (p.isEmpty ? short : (p as NSString).lastPathComponent, p)
        }
    }
    /// "Safari.812,,1,2," then its connections, "tcp4 192.168.1.5:5000<->17.1.1.1:443,Established,1,2,", until the next process.
    static func parse(_ out: String, _ who: (Int32, String) -> (name: String, path: String)) -> [Wire] {
        struct Raw { var pid: Int32, here: (ip: String, port: Int), there: (ip: String, port: Int), state: String, udp: Bool, down: Int, up: Int }
        var pid: Int32 = 0, shorts: [Int32: String] = [:], raw: [Raw] = [], open = Set<Int>()
        for line in out.split(separator: "\n") {
            let c = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init); guard c.count >= 4 else { continue }
            if let r = c[0].range(of: "<->"), let gap = c[0].firstIndex(of: " "), c[0].hasPrefix("tcp") || c[0].hasPrefix("udp") {
                let six = c[0].hasPrefix("tcp6") || c[0].hasPrefix("udp6"), here = end(String(c[0][c[0].index(after: gap)..<r.lowerBound]), six), there = end(String(c[0][r.upperBound...]), six)
                if c[1] == "Listen" { open.insert(here.port) } else { raw.append(Raw(pid: pid, here: here, there: there, state: c[1], udp: c[0].hasPrefix("udp"), down: Int(c[2]) ?? -1, up: Int(c[3]) ?? -1)) }
            } else if let dot = c[0].lastIndex(of: "."), let p = Int32(c[0][c[0].index(after: dot)...]) { pid = p; shorts[p] = String(c[0][..<dot]) }
        }
        var named: [Int32: (name: String, path: String)] = [:]
        return raw.compactMap { r in
            guard r.pid > 0, r.there.port > 0, r.there.ip != "*", !Nets.loop(r.there.ip), r.there.ip != r.here.ip, !["TimeWait", "Closed"].contains(r.state) else { return nil }
            let w = named[r.pid] ?? who(r.pid, shorts[r.pid] ?? ""); named[r.pid] = w; let into = !r.udp && open.contains(r.here.port)      // whoever listens: macOS itself does, for sshd
            return Wire(pid: r.pid, app: w.name, path: w.path, to: r.there.ip, port: into ? r.here.port : r.there.port, state: r.udp || r.state == "Established" ? "connected" : r.state.hasPrefix("Syn") ? "connecting" : "closing", into: into, udp: r.udp, down: r.down, up: r.up)
        }
    }
    /// "17.1.1.1:443", or "2606:4700::1.443" for the long kind.
    private static func end(_ s: String, _ six: Bool) -> (ip: String, port: Int) {
        guard let i = s.lastIndex(of: six ? "." : ":") else { return (s, 0) }; let ip = String(s[..<i]); return (ip.hasPrefix("::ffff:") && ip.contains(".") ? String(ip.dropFirst(7)) : ip, Int(s[s.index(after: i)...]) ?? 0)
    }

    private static let lock = NSLock()
    private static var names: [String: String] = [:]
    static func known() -> [String: String] { lock.withLock { names } }
    /// Asks this Mac's own DNS server for the names of these addresses. Only when somebody presses the button.
    static func ask(_ ips: [String]) {
        let l = Array(Set(ips)).prefix(300), q = OperationQueue(); q.maxConcurrentOperationCount = 16
        for ip in l { q.addOperation { if let n = name(ip) { lock.withLock { names[ip] = n } } } }
        // one that never answers isn't waited for
        let end = Date().addingTimeInterval(12); while q.operationCount > 0, Date() < end { Thread.sleep(forTimeInterval: 0.1) }; q.cancelAllOperations()
    }
    private static func name(_ ip: String) -> String? {
        var hint = addrinfo(), a: UnsafeMutablePointer<addrinfo>?; hint.ai_flags = AI_NUMERICHOST; guard getaddrinfo(ip, nil, &hint, &a) == 0, let a else { return nil }; defer { freeaddrinfo(a) }
        var b = [CChar](repeating: 0, count: Int(NI_MAXHOST)); guard getnameinfo(a.pointee.ai_addr, a.pointee.ai_addrlen, &b, socklen_t(b.count), nil, 0, NI_NAMEREQD) == 0 else { return nil }
        let n = String(cString: b); return n.isEmpty || n == ip ? nil : n.hasSuffix(".") ? String(n.dropLast()) : n
    }
}
