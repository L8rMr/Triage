import Foundation
import Darwin

// Exposure Map: what on this computer others can reach, from where, and what lets them. Windows has the same (Triage.Core/Exposure): change both together.

enum Zone: Int { case here, home, world }

/// A program waiting for a call, before anybody has judged who can make one. on: the addresses it waits at.
struct Ear: Equatable { var pid: Int32, app: String, path: String, port: Int, on: [String], udp = false }
/// What a firewall says about one of them. pass: "all", "near" (your own network only), or "none".
struct WallSays: Equatable { var pass: String, why = "" }
/// One port the router sends to a computer at home.
struct Hole: Equatable { var outside: Int, inside: Int, to: String, udp = false, about = "", on = true }
/// asked: it was looked for. answered: it said something. address: what it's called on the internet.
struct RouterSays: Equatable { var asked = false, answered = false, address = "", holes: [Hole] = [] }
/// Something that lets people in through a server of its own, so neither the router nor the firewall has a say.
struct Tunnel: Equatable { var name: String, what: String, pid: Int32 = 0, ours = false }
/// The addresses this computer has. virtual: ones only virtual machines on it can call.
struct Mine: Equatable { var all: [String] = [], virtual: [String] = [] }

/// A judged one: who can reach it, and why.
struct Door: Equatable {
    var ear: Ear, from: Zone, why: String, outside = 0, name = "", hint = "", ours = false, system = false
    /// Its other ports, when the same goes for all of them.
    var more: [Int] = []
    var ports: [Int] { [ear.port] + more }
}

struct Exposed: Equatable {
    var doors: [Door] = [], tunnels: [Tunnel] = [], router = RouterSays(), me = Mine()
    /// "on", "off", "shut" (nobody gets in), or "" when it couldn't be read.
    var wall = "", network = "", guests: [String] = []
    func at(_ z: Zone) -> [Door] { doors.filter { $0.from == z } }
}

/// Who can reach what. Pure, so every case is tested.
enum Judge {
    private static func any(_ ip: String) -> Bool { ["0.0.0.0", "::", "*", ""].contains(ip) }
    private static func loop(_ ip: String) -> Bool { !any(ip) && Nets.loop(ip) }
    static func doors(_ ears: [Ear], _ wall: (Ear) -> WallSays, _ router: RouterSays, _ me: Mine) -> [Door] {
        var o: [Door] = []
        for e in ears {
            var on: [String] = []; for a in e.on.map(plain) where !on.contains(a) { on.append(a) }; let open = on.filter { !loop($0) }
            if open.isEmpty { if !e.udp { o.append(Door(ear: e, from: .here, why: "It only answers programs on this computer.")) }; continue }
            if open.allSatisfy({ me.virtual.contains($0) }) { if !e.udp { o.append(Door(ear: e, from: .here, why: "It only answers virtual machines on this computer.")) }; continue }
            let v = wall(e), hole = router.holes.first { h in h.on && h.inside == e.port && h.udp == e.udp && me.all.contains(h.to) && open.contains { any($0) || $0 == h.to } }
            // UDP has no real "waiting", so only what the router sends here counts
            if e.udp && hole == nil { continue }
            if v.pass == "none" { o.append(Door(ear: e, from: .here, why: v.why)); continue }
            let own = me.all.first { a in !a.contains(":") && !Nets.near(a) && !Nets.loop(a) && open.contains { any($0) || $0 == a } }
            if v.pass == "all", let hole { o.append(Door(ear: e, from: .world, why: "Your router sends port \(hole.outside) here.", outside: hole.outside)) }
            else if v.pass == "all", let own { o.append(Door(ear: e, from: .world, why: "This computer is right on the internet, as \(own).", outside: e.port)) }
            else if !open.contains(where: any), open.allSatisfy(vpn) { o.append(Door(ear: e, from: .home, why: "Only devices on your VPN can call it.")) }
            else { o.append(Door(ear: e, from: .home, why: v.why)) }
        }
        return o.sorted { ($1.from.rawValue, $0.ear.port, $0.ear.app.lowercased()) < ($0.from.rawValue, $1.ear.port, $1.ear.app.lowercased()) }
    }
    private static func plain(_ ip: String) -> String { let s = String(ip.prefix { $0 != "%" }); return s.hasPrefix("::ffff:") && s.contains(".") ? String(s.dropFirst(7)) : s }
    /// Tailscale's range, and the long kind it uses.
    private static func vpn(_ ip: String) -> Bool { guard let b = Nets.bytes(ip) else { return false }; return b.count == 4 ? b[0] == 100 && (64..<128).contains(b[1]) : b.starts(with: [0xfd, 0x7a, 0x11, 0x5c]) }

    /// Programs that let people in through a server of their own. By the program's file name.
    private static let known: [String: (name: String, what: String)] = [
        "cloudflared": ("Cloudflare Tunnel", "tunnel"), "ngrok": ("ngrok", "tunnel"), "code-tunnel": ("Visual Studio Code tunnel", "tunnel"), "devtunnel": ("Dev Tunnels", "tunnel"), "frpc": ("frp", "tunnel"), "bore": ("bore", "tunnel"), "localtonet": ("Localtonet", "tunnel"), "playit": ("playit.gg", "tunnel"), "playit-agent": ("playit.gg", "tunnel"), "zrok": ("zrok", "tunnel"),
        "teamviewer": ("TeamViewer", "remote"), "teamviewer_service": ("TeamViewer", "remote"), "teamviewer_host": ("TeamViewer", "remote"), "anydesk": ("AnyDesk", "remote"), "remoting_host": ("Chrome Remote Desktop", "remote"), "remoting_me2me_host": ("Chrome Remote Desktop", "remote"), "rustdesk": ("RustDesk", "remote"), "parsecd": ("Parsec", "remote"), "srstreamerdaemon": ("Splashtop", "remote"), "splashtop streamer": ("Splashtop", "remote"), "logmein": ("LogMeIn", "remote"), "screenconnect.clientservice": ("ScreenConnect", "remote"), "dwagent": ("DWService", "remote"), "dwagsvc": ("DWService", "remote"), "supremo": ("Supremo", "remote"),
    ]
    private static let images = [("cloudflare/cloudflared", "Cloudflare Tunnel"), ("ngrok/ngrok", "ngrok"), ("snowdreamtech/frpc", "frp"), ("fatedier/frpc", "frp"), ("playit-cloud/playit", "playit.gg")]
    static let watching = "Lets people see and control this computer, through its own servers."
    /// Which programs need their command line read, to say what they carry.
    static func needsLine(_ file: String) -> Bool { file == "ssh" || known[file.lowercased()]?.what == "tunnel" }
    /// From the running programs (number, file name, and command line when it's known) and the running containers (name and image).
    static func tunnels(_ running: [(pid: Int32, file: String, command: String)], _ containers: [(name: String, image: String)]) -> [Tunnel] {
        var o: [Tunnel] = []; func add(_ t: Tunnel) { if !o.contains(where: { $0.name == t.name && $0.what == t.what }) { o.append(t) } }
        for r in running {
            if let k = known[r.file.lowercased()] { let p = k.what == "tunnel" ? port(r.command) : 0; add(Tunnel(name: k.name, what: k.what == "remote" ? watching : "Carries people from the internet to \(p > 0 ? "port \(p)" : "something") here, whatever the router says.", pid: r.pid)) }
            else if r.file == "ssh", let m = r.command.firstMatch(of: #/\s-[a-zA-Z]*R\s*(\S+)/#) { let end = m.1.split(separator: ":"); add(Tunnel(name: "ssh, the other way around", what: "Whoever is on the other computer can reach port \(end.count > 1 ? end.last! : end[0]) here.", pid: r.pid)) }
        }
        for c in containers { if let i = images.first(where: { c.image.localizedCaseInsensitiveContains($0.0) }) { add(Tunnel(name: i.1, what: "Runs in Docker as \(c.name). It carries people from the internet to something here, whatever the router says.")) } }
        return o.sorted { ($0.name.lowercased(), $0.what) < ($1.name.lowercased(), $1.what) }
    }
    private static func port(_ command: String) -> Int { guard let m = command.firstMatch(of: #/(?:localhost:|127\.0\.0\.1:|0\.0\.0\.0:|\s:?)(\d{2,5})(?=$|[\s\/"'])/#), let p = Int(m.1), p > 9, p < 65536 else { return 0 }; return p }

    /// Which container a port belongs to, from what Docker prints: "0.0.0.0:8096->8096/tcp, [::]:8096->8096/tcp".
    static func container(_ port: Int, _ containers: [(name: String, ports: String)]) -> String {
        for c in containers { for m in c.ports.matches(of: #/:(\d+)(?:-(\d+))?->/#) { if let a = Int(m.1) { let b = m.2.flatMap { Int($0) } ?? a; if port >= a && port <= b { return c.name } } } }
        return ""
    }
}

/// Words. Pure.
enum ExposeSay {
    private static func n(_ v: Int, _ one: String) -> String { "\(v.formatted()) \(v == 1 ? one : one + "s")" }
    private static func and(_ l: [String]) -> String { l.count < 2 ? l.first ?? "" : l.count == 2 ? "\(l[0]) and \(l[1])" : l.dropLast().joined(separator: ", ") + ", and " + l.last! }
    private static func ports(_ p: [Int]) -> String { let l = Set(p).sorted(); return (l.count == 1 ? "port " : "ports ") + and(l.prefix(4).map(String.init) + (l.count > 4 ? ["\(l.count - 4) more"] : [])) }

    /// What waits at a port, when it's the computer itself waiting. "" when nothing is known.
    static func service(_ port: Int) -> String {
        [22: "SSH", 445: "File sharing", 139: "File sharing", 548: "File sharing (AFP)", 5900: "Screen Sharing", 3283: "Remote Management", 3031: "Remote Apple Events", 5000: "AirPlay", 7000: "AirPlay", 88: "Sign-in for sharing", 631: "Printer sharing", 80: "Web server", 443: "Web server", 21: "File transfer (FTP)", 23: "Telnet"][port] ?? ""
    }
    private static let stores = [6379: "Redis", 27017: "MongoDB", 9200: "Elasticsearch", 11211: "Memcached", 5984: "CouchDB", 3306: "MySQL", 5432: "PostgreSQL", 1433: "SQL Server", 8086: "InfluxDB"]
    private static func dev(_ d: Door) -> Bool { (d.ear.path.isEmpty ? d.ear.app : (d.ear.path as NSString).lastPathComponent).lowercased().wholeMatch(of: #/(node|python[\d.]*|ruby|php|deno|bun|java|dotnet|go|vite|flask|uvicorn|gunicorn)/#) != nil }
    private static func once(_ l: [String]) -> [String] { var o: [String] = []; for s in l where !o.contains(s) { o.append(s) }; return o }

    /// People at home, and people on the internet. Triage's own way in is counted apart: only paired phones get through it.
    static func headline(_ x: Exposed, _ pc: String = "Mac") -> String {
        let world = Set(x.at(.world).filter { !$0.ours }.map(\.name)).count + x.tunnels.filter { !$0.ours }.count, ours = x.at(.world).contains { $0.ours } || x.tunnels.contains { $0.ours }, home = Set(x.at(.home).filter { !$0.ours }.map(\.name)).count
        let near = "\(n(home, "thing")) can be reached from your network."
        if world > 0 { return "\(n(world, "thing")) on this \(pc) can be reached from the internet\(home > 0 ? ", and \(home.formatted()) more from your network" : "")." }
        if ours { return "From the internet, only your paired phones can reach this \(pc). \(home == 0 ? "Nothing else answers your network." : near)" }
        return "Nothing on this \(pc) \(x.router.answered || !x.router.asked ? "can be reached from" : "looks open to") the internet. \(home == 0 ? "Nothing can be reached from your network either." : near)"
    }

    /// Under a name: the program, its port, and why they get in.
    static func about(_ d: Door) -> String {
        var p: [String] = []; if !d.name.isEmpty, d.name != d.ear.app, !d.system { p.append(d.ear.app) }; let spot = ports(d.ports) + (d.ear.udp ? " (UDP)" : ""); p.append(p.isEmpty ? spot.prefix(1).uppercased() + spot.dropFirst() : spot)
        if d.outside > 0, d.outside != d.ear.port { p.append("port \(d.outside) from outside") }; return p.joined(separator: ", ") + "." + (d.why.isEmpty ? "" : " " + d.why) + (d.hint.isEmpty ? "" : " " + d.hint)
    }

    /// Facts worth a second look, the most telling first. Not a verdict.
    static func notes(_ x: Exposed, _ pc: String = "Mac", _ made: ((Door) -> Maker)? = nil) -> [String] {
        var l: [String] = []; let world = x.at(.world).filter { !$0.ours }, home = x.at(.home).filter { !$0.ours }
        for d in world { l.append([3389, 22, 5900, 445, 139, 23, 5985, 2375].contains(d.ear.port) || stores[d.ear.port] != nil ? "\(d.name) is open to the whole internet (port \(d.outside)). Break-in programs try that one around the clock." : "Anybody on the internet can reach \(d.name) (port \(d.outside)).") }
        for t in x.tunnels where !t.ours && t.what != Judge.watching { l.append("\(t.name) is running. \(t.what)") }
        for t in x.tunnels where !t.ours && t.what == Judge.watching { l.append("\(t.name) is running, so somebody with its code or password can control this \(pc) from anywhere. If you didn't put it there, take it off.") }
        // the router sends something here, and nothing is waiting for it
        for h in x.router.holes where h.on && x.me.all.contains(h.to) && !x.doors.contains(where: { $0.ports.contains(h.inside) && $0.ear.udp == h.udp }) { l.append("Your router sends port \(h.outside)\(h.udp ? " (UDP)" : "") to this \(pc), and nothing is waiting for it now. Whatever uses port \(h.inside) next will be on the internet.") }
        if !x.guests.isEmpty, x.doors.contains(where: { $0.ear.port == 445 && $0.from != .here }) { l.append("Anybody on your network can open \(and(x.guests.map { "“\($0)”" })) without a password, because guests are let in.") }
        for d in home where d.ports.contains(2375) { l.append("Docker takes orders from anybody on your network (port 2375). That's as good as full control of this \(pc)."); _ = d }
        for d in home { if let s = stores[d.ear.port] { l.append("\(s) answers anybody on your network (port \(d.ear.port)). Plenty of setups have no password.") } }
        for d in home where [21, 23].contains(d.ear.port) { l.append("\(d.name) answers your network on port \(d.ear.port), which has no encryption, so passwords can be read along the way.") }
        if let made { for d in home + world where !d.system && !d.ear.path.isEmpty {
            if XRaySay.odd(d.ear.path) { l.append("\(d.ear.app) runs from a folder where programs don't usually live, and others can reach it (port \(d.ear.port)).") } else if made(d).kind == "broken" { l.append("\(d.ear.app) was changed after it was signed, and others can reach it (port \(d.ear.port)).") }
        } }
        let devs = home.filter { dev($0) && stores[$0.ear.port] == nil }; for a in once(devs.map(\.ear.app)) { l.append("\(a) answers everybody on your network (\(ports(devs.filter { $0.ear.app == a }.flatMap(\.ports)))). If that's only for you, start it on 127.0.0.1 instead.") }
        if x.wall == "off" { l.append("The firewall is off, so whatever waits for a call gets it.") }
        if !x.router.address.isEmpty, Nets.near(x.router.address) { l.append("Your router's own address is \(x.router.address), which isn't on the internet. Another router, or your provider, stands in front of it.") }
        return once(l)
    }

    /// The router, in a line or two.
    static func router(_ x: Exposed, _ pc: String = "Mac") -> String {
        if !x.router.asked { return "Triage hasn't asked it yet." }; if !x.router.answered { return "It didn't answer, so it either opens nothing by itself (UPnP is off) or isn't there. Ports you forwarded by hand are in its own app." }
        let on = x.router.holes.filter(\.on), here = on.filter { x.me.all.contains($0.to) }.count, others = on.count - here
        return (on.isEmpty ? "It isn't sending anything from the internet to your home." : "It sends \(n(here, "port")) to this \(pc)\(others > 0 ? ", and \(others.formatted()) to other things at home" : "").") + " Ports you forwarded by hand may only show in its own app."
    }
    /// This computer has an address of its own on the internet, the long kind.
    static func long(_ me: Mine) -> Bool { me.all.contains { $0.contains(":") && ($0.hasPrefix("2") || $0.hasPrefix("3")) } }
    static func text(_ x: Exposed) -> String {
        (x.doors.map { d in "\(["here", "network", "internet"][d.from.rawValue])\t\(d.name)\t\(d.ear.app) (\(d.ear.pid))\t\(d.ear.udp ? "udp" : "tcp") \(d.ports.map(String.init).joined(separator: " "))\t\(d.ear.on.joined(separator: " "))\t\(d.why)" } + x.tunnels.map { "internet\t\($0.name)\t\($0.what)" } + x.router.holes.map { "router\t\($0.udp ? "udp" : "tcp") \($0.outside) to \($0.to):\($0.inside)\t\($0.about)" }).joined(separator: "\n")
    }

    /// One program, one line, however many ports it has. What the router sends here stays apart, since each can be closed.
    static func fold(_ doors: [Door]) -> [Door] {
        var o: [Door] = []
        for d in doors { if d.from != .world, let i = o.firstIndex(where: { $0.name == d.name && $0.ear.pid == d.ear.pid && $0.ear.udp == d.ear.udp && $0.from == d.from && $0.why == d.why }) { if !o[i].ports.contains(d.ear.port) { o[i].more.append(d.ear.port) } } else { o.append(d) } }
        return o
    }
    /// The name people know it by, and what to do about it. The system's own are called by what they're for.
    static func named(_ d: Door, _ container: String, system: Bool, ours: Bool, shares: String = "") -> Door {
        var d = d; if ours { d.name = "Triage"; d.ours = true; d.hint = "It only talks to the phones you paired."; return d }
        if !container.isEmpty { d.name = container; d.hint = d.from == .here ? "" : "To keep it in, publish it as 127.0.0.1:\(d.ear.port) in Docker."; return d }
        let what = system ? service(d.ear.port) : ""; d.system = system; d.name = !what.isEmpty ? what : system && d.ear.app == "rapportd" ? "Handoff and nearby devices" : stores[d.ear.port].flatMap { dev(d) ? nil : $0 } ?? (d.ear.pid == 1 ? "macOS" : d.ear.app); d.hint = d.ear.port == 445 && d.from != .here ? shares : ""; return d
    }
}

/// macOS' own firewall, from what its tool prints. It works by program, not by port, and only on the way in.
struct MacWall: Equatable {
    /// 0: off. 1: on. 2: on, and nobody gets in.
    var state = -1, builtIn = true, signed = true, listed: [(path: String, allow: Bool)] = []
    static func == (a: MacWall, b: MacWall) -> Bool { a.state == b.state && a.builtIn == b.builtIn && a.signed == b.signed && a.listed.map(\.path) == b.listed.map(\.path) && a.listed.map(\.allow) == b.listed.map(\.allow) }
    static func parse(_ s: String) -> MacWall {
        var w = MacWall(); if let m = s.firstMatch(of: #/State = (\d)/#) { w.state = Int(m.1) ?? -1 }; var path = ""
        for raw in s.split(separator: "\n") {
            let l = raw.trimmingCharacters(in: .whitespaces); if l.contains("built-in signed software") { w.builtIn = l.contains("ENABLED") } else if l.contains("downloaded signed software") { w.signed = l.contains("ENABLED") }
            else if let m = l.wholeMatch(of: #/\d+ : (\/.*)/#) { path = String(m.1).trimmingCharacters(in: .whitespaces) } else if !path.isEmpty, l.hasPrefix("("), l.contains("incoming connections") { w.listed.append((path, l.hasPrefix("(Allow"))); path = "" }
        }
        return w
    }
    /// shut: what Triage blocked. macOS keeps no note of who did.
    func ask(_ e: Ear, _ by: (String) -> Maker, _ shut: Set<String> = []) -> WallSays {
        if state == 0 { return WallSays(pass: "all", why: "The firewall is off.") }; if state == 2 { return WallSays(pass: "none", why: "The firewall turns everybody else away.") }; if state != 1 { return WallSays(pass: "all", why: "") }
        // macOS itself waits for these, and hands the call to the program that answers it
        let hands = [22: "sshd", 445: "smbd", 5900: "screensharing"][e.port].flatMap { e.pid == 1 ? $0 : nil }
        if let l = listed.first(where: { l in hands.map { l.path.contains($0) } ?? (l.path == e.path || e.path.hasPrefix(l.path + "/")) }) { return l.allow ? WallSays(pass: "all", why: "The firewall lets it in.") : WallSays(pass: "none", why: shut.contains(l.path) ? "You blocked it." : "The firewall blocks it.") }
        if e.pid == 1 { return builtIn ? WallSays(pass: "all", why: "It's part of macOS, so the firewall lets it in.") : WallSays(pass: "none", why: "The firewall asks you before it lets anybody in.") }
        let k = by(e.path).kind; if k == "system" && builtIn { return WallSays(pass: "all", why: "It's part of macOS, so the firewall lets it in.") }; if ["system", "signed"].contains(k) && signed { return WallSays(pass: "all", why: "It's signed, so the firewall lets it in.") }
        return WallSays(pass: "none", why: "The firewall asks you before it lets anybody in.")
    }
}

/// Reading all of it from macOS. Off the main thread.
enum ExposeReader {
    static let tool = "/usr/libexec/ApplicationFirewall/socketfilterfw"
    static let shutKey = "exposure.shut"
    static var shut: [String] { UserDefaults.standard.stringArray(forKey: shutKey) ?? [] }
    static func wall() -> MacWall { MacWall.parse(["--getglobalstate", "--getallowsigned", "--listapps"].map { Shell.run(tool, [$0], timeout: 6) }.joined(separator: "\n")) }

    /// "launchd.1,,", then what it waits at: "tcp4 *:22<->*:*,Listen,", "tcp6 ::1.5432<->*.*,Listen,", or "udp4 *:5353<->*:*,,".
    static func ears(_ out: String, udp: Bool, _ who: (Int32, String) -> (name: String, path: String)) -> [Ear] {
        var pid: Int32 = 0, short = "", o: [Ear] = [], named: [Int32: (name: String, path: String)] = [:]
        for line in out.split(separator: "\n") {
            let c = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init); guard c.count >= 2 else { continue }
            if let r = c[0].range(of: "<->"), let gap = c[0].firstIndex(of: " ") {
                let u = c[0].hasPrefix("udp"); guard u ? udp : c[0].hasPrefix("tcp") && c[1] == "Listen", pid > 0 else { continue }
                let six = c[0].hasPrefix("tcp6") || c[0].hasPrefix("udp6"), end = String(c[0][c[0].index(after: gap)..<r.lowerBound]); if u, !["*:*", "*.*"].contains(String(c[0][r.upperBound...])) { continue }
                guard let i = end.lastIndex(of: six ? "." : ":"), let port = Int(end[end.index(after: i)...]), port > 0 else { continue }; let ip = String(end[..<i]), on = ip == "*" ? (six ? "::" : "0.0.0.0") : ip
                if let k = o.firstIndex(where: { $0.pid == pid && $0.port == port && $0.udp == u }) { if !o[k].on.contains(on) { o[k].on.append(on) } } else { let w = named[pid] ?? who(pid, short); named[pid] = w; o.append(Ear(pid: pid, app: w.name, path: w.path, port: port, on: [on], udp: u)) }
            } else if let dot = c[0].lastIndex(of: "."), let p = Int32(c[0][c[0].index(after: dot)...]) { pid = p; short = String(c[0][..<dot]) }
        }
        return o
    }

    static func addresses() -> Mine {
        var o = Mine(), a: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&a) == 0 else { return o }; defer { freeifaddrs(a) }; var i = a
        while let x = i {
            defer { i = x.pointee.ifa_next }; let f = Int32(x.pointee.ifa_flags); guard f & IFF_UP != 0, f & IFF_LOOPBACK == 0, let s = x.pointee.ifa_addr, [AF_INET, AF_INET6].contains(Int32(s.pointee.sa_family)) else { continue }
            var b = [CChar](repeating: 0, count: Int(NI_MAXHOST)); guard getnameinfo(s, socklen_t(s.pointee.sa_len), &b, socklen_t(b.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(String(cString: b).prefix { $0 != "%" }), name = String(cString: x.pointee.ifa_name); if !o.all.contains(ip) { o.all.append(ip) }
            // what virtual machines are plugged into. bridge0 is the real one, for Thunderbolt.
            if ["vmenet", "vmnet", "vboxnet", "vnic"].contains(where: name.hasPrefix) || name.hasPrefix("bridge") && (Int(name.dropFirst(6)) ?? 0) >= 100 { o.virtual.append(ip) }
        }
        return o
    }

    /// The folders this Mac shares, and which of them guests can open.
    static func shares(_ out: String, guestsIn: Bool) -> (say: String, guests: [String]) {
        var all: [String] = [], open: [String] = [], name = "", inside = false, shared = false, guest = false
        for raw in out.split(separator: "\n") {
            let l = raw.trimmingCharacters(in: .whitespaces); func v(_ k: String) -> String? { l.hasPrefix(k) ? l.dropFirst(k.count).trimmingCharacters(in: .whitespaces) : nil }
            if l.hasPrefix("smb:") { inside = true; name = ""; shared = false; guest = false } else if inside, let x = v("name:") { name = x } else if inside, let x = v("shared:") { shared = x == "1" } else if inside, let x = v("guest access:") { guest = x == "1" } else if inside, l == "}" { inside = false; if shared, !name.isEmpty { all.append(name); if guest && guestsIn { open.append(name) } } }
        }
        return (all.isEmpty ? "No folder is shared now." : "Shared: \(all.prefix(4).joined(separator: ", "))\(all.count > 4 ? ", and \(all.count - 4) more" : "").", open)
    }

    private static let lock = NSLock()
    private static var boxes: (at: Date, all: [(name: String, image: String, ports: String)]) = (.distantPast, [])
    private static func containers() -> [(name: String, image: String, ports: String)] {
        if let b = lock.withLock({ Date().timeIntervalSince(boxes.at) < 20 ? boxes.all : nil }) { return b }
        guard let d = Shell.which(["/usr/local/bin/docker", "/opt/homebrew/bin/docker", "/Applications/Docker.app/Contents/Resources/bin/docker"]) else { return [] }
        let l = Shell.run(d, ["ps", "--format", "{{.Names}}\t{{.Image}}\t{{.Ports}}"], timeout: 6).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }.filter { $0.count >= 3 }.map { (name: $0[0], image: $0[1], ports: $0[2]) }
        lock.withLock { boxes = (Date(), l) }; return l
    }
    private static func who(_ pid: Int32, _ short: String) -> (name: String, path: String) { let p = XRayer.path(pid); if let r = p.range(of: ".app/") { return ((String(p[..<r.lowerBound]) as NSString).lastPathComponent, p) }; return (p.isEmpty ? short : (p as NSString).lastPathComponent, p) }

    /// The router isn't asked here: that can take seconds. See RouterDoors.
    static func read(_ router: RouterSays) -> Exposed {
        var x = Exposed(); x.router = router; x.me = addresses(); let w = wall(), held = Set(shut), docker = containers(), me = getpid(); x.wall = ["off", "on", "shut"].indices.contains(w.state) ? ["off", "on", "shut"][w.state] : ""
        let e = ears(Shell.run("/usr/bin/nettop", ["-L", "1", "-n", "-x", "-J", "state"], timeout: 6), udp: router.holes.contains(where: \.udp), who)
        var d = Judge.doors(e, { w.ask($0, XRayer.made, held) }, router, x.me); var said = ""
        if d.contains(where: { $0.ear.port == 445 && $0.from != .here }) { let s = shares(Shell.run("/usr/sbin/sharing", ["-l"], timeout: 6), guestsIn: Shell.run("/usr/bin/defaults", ["read", "/Library/Preferences/SystemConfiguration/com.apple.smb.server", "AllowGuestAccess"], timeout: 4).trimmingCharacters(in: .whitespacesAndNewlines) == "1"); said = s.say; x.guests = s.guests }
        d = d.map { ExposeSay.named($0, $0.ear.path.localizedCaseInsensitiveContains("docker") || $0.ear.path.contains("OrbStack") ? Judge.container($0.ear.port, docker.map { ($0.name, $0.ports) }) : "", system: $0.ear.pid == 1 || ["/System/", "/usr/libexec/", "/usr/sbin/"].contains(where: $0.ear.path.hasPrefix), ours: $0.ear.pid == me, shares: said) }; x.doors = ExposeSay.fold(d)
        x.tunnels = Judge.tunnels(XRayer.everyone().values.filter { !macOS(XRayer.path($0.pid)) }.sorted { $0.pid < $1.pid }.map { let f = XRayer.name($0); return ($0.pid, f, Judge.needsLine(f) ? Shell.run("/bin/ps", ["-o", "args=", "-p", "\($0.pid)"], timeout: 3) : "") }, docker.map { ($0.name, $0.image) })
        return x
    }

    /// macOS' own helpers. One of them is called parsecd, for Siri's suggestions, and has nothing to do with the remote control app.
    static func macOS(_ path: String) -> Bool { path.hasPrefix("/System/") || path.hasPrefix("/usr/libexec/") }
    /// What the firewall knows a program by: its app, or the file itself.
    static func target(_ path: String) -> String { path.range(of: ".app/").map { String(path[..<$0.lowerBound]) + ".app" } ?? path }
    /// For the shell, which macOS runs once somebody types their password.
    static func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    static func blockWith(_ path: String) -> String { let t = quoted(target(path)); return "\(tool) --add \(t) >/dev/null; \(tool) --blockapp \(t)" }
    static func allowWith(_ target: String) -> String { "\(tool) --unblockapp \(quoted(target))" }
}

/// What the router sends in from the internet, over UPnP. It stays inside your own network.
enum RouterDoors {
    private static let kinds = ["urn:schemas-upnp-org:service:WANIPConnection:2", "urn:schemas-upnp-org:service:WANIPConnection:1", "urn:schemas-upnp-org:service:WANPPPConnection:1"]
    /// Off the main thread: up to three seconds when nothing answers.
    static func ask() -> RouterSays {
        guard let (url, kind) = find() else { return RouterSays(asked: true) }; var r = RouterSays(asked: true, answered: true)
        for i in 0..<200 { guard let x = soap(url, kind, "GetGenericPortMappingEntry", "<NewPortMappingIndex>\(i)</NewPortMappingIndex>"), let h = hole(x) else { break }; if !r.holes.contains(h) { r.holes.append(h) } }
        r.address = soap(url, kind, "GetExternalIPAddress", "").map { value($0, "NewExternalIPAddress") } ?? ""; return r
    }
    /// True once the router no longer lists it.
    static func close(_ h: Hole) -> Bool {
        guard let (url, kind) = find() else { return false }; _ = soap(url, kind, "DeletePortMapping", "<NewRemoteHost></NewRemoteHost><NewExternalPort>\(h.outside)</NewExternalPort><NewProtocol>\(h.udp ? "UDP" : "TCP")</NewProtocol>")
        let now = ask(); return now.answered && !now.holes.contains { $0.outside == h.outside && $0.udp == h.udp }
    }
    static func hole(_ x: String) -> Hole? { guard let a = Int(value(x, "NewExternalPort")), let b = Int(value(x, "NewInternalPort")) else { return nil }; return Hole(outside: a, inside: b, to: value(x, "NewInternalClient"), udp: value(x, "NewProtocol").uppercased() == "UDP", about: value(x, "NewPortMappingDescription"), on: value(x, "NewEnabled") != "0") }
    static func value(_ x: String, _ tag: String) -> String {
        guard let a = x.range(of: "<\(tag)>"), let b = x.range(of: "<", range: a.upperBound..<x.endIndex) else { return "" }; var s = x[a.upperBound..<b.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        for (k, v) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&#39;", "'"), ("&amp;", "&")] { s = s.replacingOccurrences(of: k, with: v) }; return s
    }
    /// Where to send orders, from a router's own description of itself. Only ever an address on your own network.
    static func control(_ xml: String, at: URL) -> (URL, String)? {
        for k in kinds { if let r = xml.range(of: k), let c = xml.range(of: "<controlURL>", range: r.upperBound..<xml.endIndex), let e = xml.range(of: "</controlURL>", range: c.upperBound..<xml.endIndex), let u = URL(string: xml[c.upperBound..<e.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines), relativeTo: at)?.absoluteURL, home(u) { return (u, k) } }; return nil
    }
    static func home(_ u: URL) -> Bool { u.scheme == "http" && Nets.near(u.host ?? "") }
    private static func curl(_ a: [String]) -> String { Shell.run("/usr/bin/curl", ["-s", "-f", "-m", "4", "--proto", "=http", "--max-filesize", "1000000"] + a, timeout: 6) }
    private static func soap(_ u: URL, _ kind: String, _ action: String, _ body: String) -> String? {
        let env = "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:\(action) xmlns:u=\"\(kind)\">\(body)</u:\(action)></s:Body></s:Envelope>"
        let r = curl(["-H", "Content-Type: text/xml; charset=\"utf-8\"", "-H", "SOAPAction: \"\(kind)#\(action)\"", "--data-raw", env, "--", u.absoluteString]); return r.contains("Envelope") ? r : nil
    }
    private static func find() -> (URL, String)? {
        let s = socket(AF_INET, SOCK_DGRAM, 0); guard s >= 0 else { return nil }; defer { Darwin.close(s) }; var to = sockaddr_in(); to.sin_family = sa_family_t(AF_INET); to.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); to.sin_port = in_port_t(1900).bigEndian; inet_pton(AF_INET, "239.255.255.250", &to.sin_addr)
        for k in kinds + ["urn:schemas-upnp-org:device:InternetGatewayDevice:1"] {
            let m = Array("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\nST: \(k)\r\n\r\n".utf8)
            _ = withUnsafePointer(to: &to) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(s, m, m.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        }
        var wait = timeval(tv_sec: 0, tv_usec: 500_000); setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size)); let end = Date().addingTimeInterval(3); var seen = Set<String>(), b = [UInt8](repeating: 0, count: 4096)
        while Date() < end {
            let got = recv(s, &b, b.count, 0); guard got > 0 else { continue }; let text = String(decoding: b.prefix(got), as: UTF8.self)
            guard let l = text.split(whereSeparator: \.isNewline).first(where: { $0.lowercased().hasPrefix("location:") }) else { continue }; let at = l.dropFirst(9).trimmingCharacters(in: .whitespaces)
            guard seen.insert(at).inserted, let u = URL(string: at), home(u), let c = control(curl(["--", at]), at: u) else { continue }; return c
        }
        return nil
    }
}
