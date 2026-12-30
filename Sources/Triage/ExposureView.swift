import SwiftUI
import AppKit

/// Exposure Map: what on this Mac others can reach, from where, and the two walls in between.
struct ExposureView: View {
    private enum Asking { case close(Hole), block(Door), wall }
    @State private var x: Exposed?
    @State private var router = RouterSays()
    @State private var notes: [String] = []
    @State private var shut: [String] = []
    @State private var asking = false
    @State private var all = false
    @State private var said: String?
    @State private var question: Asking?

    static let phones = Tunnel(name: "Triage", what: "Lets the phones you paired in from anywhere, encrypted from end to end.", pid: getpid(), ours: true)
    private var sure: Bool { x?.wall == "on" || x?.wall == "shut" }

    var body: some View {
        ToolPage(tool: .exposure, finding: x.map { ExposeSay.headline($0) } ?? "Looking at what others can reach.") {
            Button(asking ? "Asking Your Router" : "Check Again") { Task { await ask() } }.disabled(asking)
        } content: {
            ScrollView {
                // not a lazy one: see XRayView
                VStack(alignment: .leading, spacing: 18) {
                    if let x { page(x) } else { HStack(spacing: 10) { Busy(); Text("Reading what's waiting for a call, and the firewall").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) }
                }
                .padding(.bottom, 20)
            }
        }
        .task {
            if Shots.active { x = ExposureDemo.now; router = ExposureDemo.now.router; notes = ExposeSay.notes(ExposureDemo.now); shut = ["/Applications/Old Game.app"]; return }
            await read(); Task { await ask() }; while !Task.isCancelled { try? await Task.sleep(for: .seconds(4)); await read() }
        }
        .question(Binding(get: { question.map { q in Held(q: q) } }, set: { question = $0?.q })) { ask($0.q) }
    }
    private struct Held { var q: Asking }

    private func ask(_ q: Asking) -> Question {
        switch q {
        case .close(let h): return Question(title: "Close port \(String(h.outside)) at your router?", text: "Your router stops sending it \(h.about.isEmpty ? "" : "to \(h.about) ")here. Whoever uses it from outside, like a game or a server, loses it. The program that opened it can ask for it again.", answers: [.init(label: "Close It", danger: true) { close(h) }])
        case .block(let d): return Question(title: "Keep other devices away from \(d.name)?", text: "It keeps working on this Mac. Nothing else on your network, or outside, gets through to it, on any port. You can unblock it here. macOS asks for your password.", answers: [.init(label: "Block It", danger: true) { change(ExposeReader.blockWith(d.ear.path), "Triage wants to keep other devices away from \(d.name).", "\(d.name) only answers this Mac now.") { remember(ExposeReader.target(d.ear.path), true) } }])
        case .wall: return Question(title: "Turn on the firewall?", text: "macOS then lets in its own programs and signed apps, and asks you about any other. You can turn it off in System Settings, under Network. macOS asks for your password.", answers: [.init(label: "Turn It On") { change("\(ExposeReader.tool) --setglobalstate on", "Triage wants to turn on the firewall.", "The firewall is on.") {} }])
        }
    }

    private func off<T>(_ work: @escaping () -> T) async -> T { await withCheckedContinuation { c in Work.quick.async { c.resume(returning: work()) } } }
    private func read() async {
        let r = router, phones = RemoteServer.shared.mode != .off && Introducer.shared.connected
        let got = await off { () -> (Exposed, [String], [String]) in
            var x = ExposeReader.read(r); if phones { x.tunnels.insert(Self.phones, at: 0) }
            let blocked = Set(ExposeReader.wall().listed.filter { !$0.allow }.map(\.path)); return (x, ExposeSay.notes(x) { XRayer.made($0.ear.path) }, ExposeReader.shut.filter(blocked.contains))
        }
        guard !Task.isCancelled, r == router else { return }; if x != got.0 { x = got.0 }; if notes != got.1 { notes = got.1 }; if shut != got.2 { shut = got.2 }
    }
    /// The router is on your own network, and it can take a few seconds.
    private func ask() async { guard !Shots.active, !asking else { return }; asking = true; router = await off { RouterDoors.ask() }; asking = false; await read() }
    private func close(_ h: Hole) { guard !Shots.active else { return }; Task { let ok = await off { RouterDoors.close(h) }; said = ok ? "Port \(h.outside) is closed." : "The router didn't close it. You can do it in the router's own app."; await ask() } }
    private func change(_ cmd: String, _ why: String, _ done: String, _ then: @escaping () -> Void) {
        guard !Shots.active else { return }; DispatchQueue.main.async { if let no = Admin.run(cmd, prompt: why) { said = no } else { then(); said = done }; Task { await read() } }
    }
    private func remember(_ t: String, _ on: Bool) { var l = ExposeReader.shut.filter { $0 != t }; if on { l.append(t) }; UserDefaults.standard.set(l, forKey: ExposeReader.shutKey) }
    private func open(_ pane: String) { if !Shots.active, let u = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(u) } }

    // MARK: Pieces

    private func group<T: View>(_ title: String, _ note: String? = nil, @ViewBuilder _ rows: () -> T) -> some View { VStack(alignment: .leading, spacing: 8) { Heading(title, note: note); VStack(spacing: 0) { rows() }.glass(12, .group) } }
    private func row<T: View>(_ title: String, _ hint: String?, first: Bool = false, warm: Bool = false, @ViewBuilder _ right: () -> T) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                if warm { Icon("exclamationmark.triangle", size: 14).foregroundStyle(Theme.warn).frame(width: 18) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                    if let hint, !hint.isEmpty { Text(hint).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                HStack(spacing: 8) { right() }.fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 42)
        }
    }
    private func xray(_ pid: Int32) -> some View { Button("X-Ray") { if !Shots.active { XRayView.open(pid) } } }

    @ViewBuilder private func door(_ x: Exposed, _ d: Door, first: Bool) -> some View {
        row(d.name, ExposeSay.about(d), first: first) {
            if d.from == .world, !d.ours, let h = x.router.holes.first(where: { $0.on && $0.outside == d.outside && $0.udp == d.ear.udp && x.me.all.contains($0.to) }) { Button("Close") { question = .close(h) } }
            if d.from != .here, d.system, [22, 445, 548, 5900, 3283, 3031, 5000, 7000, 88, 631].contains(d.ear.port) { Button("Settings") { open("com.apple.Sharing-Settings.extension") } }
            else if d.from != .here, !d.ours, !d.system, d.hint.isEmpty, sure, !d.ear.path.isEmpty { Button("Block") { question = .block(d) } }
            if d.ear.pid > 1, !d.ours { xray(d.ear.pid) }
        }
    }

    @ViewBuilder private func page(_ x: Exposed) -> some View {
        let world = x.at(.world), home = x.at(.home), here = x.at(.here), mine = x.router.holes.filter { h in h.on && x.me.all.contains(h.to) }
        let loose = mine.filter { h in !world.contains { $0.outside == h.outside && $0.ear.udp == h.udp } }
        if let said { Text(said).font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
        ExposureMap(x: x)
        if !notes.isEmpty { group("Worth a look", "Facts, not a verdict. Plenty of these are on purpose.") { ForEach(Array(notes.prefix(10).enumerated()), id: \.offset) { i, n in row(n, nil, first: i == 0, warm: true) {} } } }
        if world.isEmpty && x.tunnels.isEmpty && loose.isEmpty {
            group("From the internet") { row("Nothing", x.router.answered ? "Neither your router nor a program on this Mac lets anybody in." : "Nothing on this Mac lets anybody in, and your router didn't say.", first: true) {} }
        } else {
            group("From the internet", "Anybody, anywhere, who finds the address.") {
                ForEach(Array(world.enumerated()), id: \.offset) { i, d in door(x, d, first: i == 0) }
                ForEach(Array(x.tunnels.enumerated()), id: \.offset) { i, t in row(t.name, t.what, first: i == 0 && world.isEmpty) { if t.pid > 1, !t.ours { xray(t.pid) } } }
                ForEach(Array(loose.enumerated()), id: \.offset) { i, h in row(h.about.isEmpty ? "Port \(h.outside)" : h.about, "Your router sends port \(h.outside)\(h.udp ? " (UDP)" : "") to port \(h.inside) here, and nothing gets it now.", first: i == 0 && world.isEmpty && x.tunnels.isEmpty) { Button("Close") { question = .close(h) } } }
            }
        }
        group("From your network", "Anything on the same Wi-Fi or cable: phones, TVs, guests.") {
            if home.isEmpty { row("Nothing", "No program answers other devices.", first: true) {} } else { ForEach(Array(home.enumerated()), id: \.offset) { i, d in door(x, d, first: i == 0) } }
        }
        if !here.isEmpty {
            group("Only this Mac", "Waiting for a call, but nobody else gets through.") {
                if all { ForEach(Array(here.enumerated()), id: \.offset) { i, d in door(x, d, first: i == 0) } } else {
                    let names = ExposureMap.names(here); row("\(here.count.formatted()) program\(here.count == 1 ? "" : "s")", names.prefix(5).joined(separator: ", ") + (names.count > 5 ? ", and more" : ""), first: true) { Button("Show") { all = true } }
                }
            }
        }
        group("What's in between") {
            row("Your router", asking && !x.router.asked ? "Asking it now." : ExposeSay.router(x) + (x.router.address.isEmpty ? "" : " Its address on the outside is \(x.router.address)."), first: true) {}
            row("macOS' firewall", ["off": "Off.", "shut": "On, and set to turn everybody away.", "on": "On. It works by app: signed ones get through unless you block them."][x.wall] ?? "macOS wouldn't say.") {
                if x.wall == "off" { Button("Turn On") { question = .wall } }; Button("Open") { open("com.apple.Network-Settings.extension?Firewall") }
            }
            if ExposeSay.long(x.me) { row("An address of its own", "This Mac also has a long internet address (IPv6). Most routers keep strangers off it, and Triage can't tell from in here whether yours does.") {} }
            ForEach(shut, id: \.self) { t in row(((t as NSString).lastPathComponent as NSString).deletingPathExtension, "You blocked it. \(t)") { Button("Unblock") { change(ExposeReader.allowWith(t), "Triage wants to let other devices reach this app again.", "Unblocked.") { remember(t, false) } } } }
        }
        VStack(alignment: .leading, spacing: 8) {
            Heading("About this map", note: "It comes from macOS, its firewall, and your own router, so nothing leaves your network. It can't see another company's firewall, or ports you forwarded by hand if the router keeps them to itself.")
            HStack(spacing: 8) {
                Button("Copy All") { ClipboardStore.shared.copyText(ExposeSay.text(x)); said = "Copied." }
                Button("Servers and Ports") { if !Shots.active { SearchCommands.go("ports") } }
            }
        }
    }
}

/// The internet, your network, and this Mac, left to right, with the two walls between them. Each program stands where it can be reached from.
struct ExposureMap: View {
    let x: Exposed

    static func names(_ l: [Door]) -> [String] { var o: [String] = []; for d in l where !d.ours && !o.contains(d.name) { o.append(d.name) }; return o }
    private var world: [String] { let l = Self.names(x.at(.world)); return l + x.tunnels.filter { !$0.ours && !l.contains($0.name) }.map(\.name) }
    private var phones: Bool { x.at(.world).contains { $0.ours } || x.tunnels.contains { $0.ours } }
    private var holes: [Hole] { x.router.holes.filter { h in h.on && x.me.all.contains(h.to) } }
    /// A port Triage opened for your phones is no reason to worry.
    private var foreign: Bool { let ours = x.at(.world).filter(\.ours); return holes.contains { h in !ours.contains { $0.outside == h.outside && $0.ear.udp == h.udp } } }
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            place("The internet", world, world.isEmpty ? Theme.ink : Theme.warn, phones ? "Your phones, with Triage" : "")
            wall("Router", x.router.answered ? holes.isEmpty ? "closed" : "open" : "didn't say", sure: x.router.answered, gap: !holes.isEmpty, warn: foreign)
            place("Your network", Self.names(x.at(.home)), Theme.ink)
            wall("Firewall", x.wall.isEmpty ? "didn't say" : x.wall == "off" ? "off" : "on", sure: !x.wall.isEmpty, gap: x.wall == "off", warn: x.wall == "off")
            place("Only this Mac", Self.names(x.at(.here)), Theme.ink2)
        }
        .fixedSize(horizontal: false, vertical: true).padding(16).glass(12, .group)
    }
    private func place(_ title: String, _ names: [String], _ ink: Color, _ also: String = "") -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.ui(size: 13)).foregroundStyle(Theme.ink2); Text(names.count.formatted()).font(.ui(size: 30, weight: .semibold)).foregroundStyle(ink).padding(.bottom, 4)
            ForEach(names.prefix(names.count > 5 ? 4 : 5), id: \.self) { Text($0).font(.ui(size: 12)).lineLimit(1) }
            if names.count > 5 { Text("and \((names.count - 4).formatted()) more").font(.ui(size: 12)).foregroundStyle(Theme.ink2) }; if !also.isEmpty { Text(also).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(title): \(names.isEmpty ? "nothing" : names.joined(separator: ", "))\(also.isEmpty ? "" : ". " + also)")
    }
    /// A gap in it when it lets something through.
    private func wall(_ name: String, _ state: String, sure: Bool, gap: Bool, warn: Bool) -> some View {
        let ink = warn ? Theme.warn : sure ? Theme.good : Theme.ink2
        return VStack(spacing: 6) {
            VStack(spacing: gap ? 22 : 0) { Rectangle().fill(ink); Rectangle().fill(ink) }.frame(width: 4).frame(maxHeight: .infinity).opacity(sure ? 1 : 0.45)
            VStack(spacing: 1) { Text(name).font(.ui(size: 12, weight: .semibold)); Text(state).font(.ui(size: 11)).foregroundStyle(Theme.ink2) }
        }
        .frame(width: 88).frame(minHeight: 118).padding(.leading, 4).padding(.trailing, 14).accessibilityElement(children: .combine)
    }
}

/// The made-up story in the pictures.
enum ExposureDemo {
    static let now: Exposed = {
        var x = Exposed(); let me = "192.168.1.20", lets = "It's signed, so the firewall lets it in.", only = "It only answers programs on this computer."; x.me = Mine(all: [me]); x.wall = "on"
        x.router = RouterSays(asked: true, answered: true, address: "203.0.113.24", holes: [Hole(outside: 25565, inside: 25565, to: me, about: "Minecraft"), Hole(outside: 32400, inside: 32400, to: me, about: "Media server")])
        x.tunnels = [Tunnel(name: "Triage", what: "Lets the phones you paired in from anywhere, encrypted from end to end.", pid: 1, ours: true)]
        func d(_ port: Int, _ z: Zone, _ app: String, _ path: String, _ why: String, box: String = "", system: Bool = false, outside: Int = 0, pid: Int32 = 4410) -> Door { ExposeSay.named(Door(ear: Ear(pid: pid, app: app, path: path, port: port, on: ["0.0.0.0"]), from: z, why: why, outside: outside), box, system: system, ours: false, shares: "Shared: Family Photos.") }
        x.doors = [
            d(25565, .world, "java", "/usr/bin/java", "Your router sends port 25565 here.", outside: 25565), d(445, .home, "launchd", "/sbin/launchd", "It's part of macOS, so the firewall lets it in.", system: true, pid: 1), d(3000, .home, "node", "/opt/homebrew/bin/node", lets), d(6379, .home, "com.docker.backend", "/Applications/Docker.app/Contents/MacOS/com.docker.backend", lets, box: "redis"), d(8096, .home, "Jellyfin", "/Applications/Jellyfin.app/Contents/MacOS/Jellyfin", lets),
            d(631, .here, "cupsd", "/usr/sbin/cupsd", only, system: true), d(5432, .here, "postgres", "/opt/homebrew/bin/postgres", only), d(27060, .here, "Steam", "/Applications/Steam.app/Contents/MacOS/steam_osx", only),
        ]
        return x
    }()
}

/// The same map for the phones and the AI apps, as a report. Blocking a program needs a password typed at the Mac, so from a phone only the router's ports can be closed.
enum ExposureReport {
    private static let lock = NSLock()
    private static var router: (at: Date, says: RouterSays) = (.distantPast, RouterSays())
    static func make() -> Report {
        if lock.withLock({ Date().timeIntervalSince(router.at) > 30 }) { let now = RouterDoors.ask(); lock.withLock { router = (Date(), now) } }
        var x = ExposeReader.read(lock.withLock { router.says }); if DispatchQueue.main.sync(execute: { RemoteServer.shared.mode != .off && Introducer.shared.connected }) { x.tunnels.insert(ExposureView.phones, at: 0) }
        return report(x, ExposeSay.notes(x) { XRayer.made($0.ear.path) })
    }
    static func report(_ x: Exposed, _ notes: [String]) -> Report {
        func close(_ h: Hole) -> Report.Act { .init(id: "close:\(h.udp ? "udp" : "tcp"):\(h.outside)", label: "Close", ask: "Close port \(h.outside) at your router? Whoever uses it from outside, like a game or a server, loses it.", danger: true) }
        let mine = x.router.holes.filter { h in h.on && x.me.all.contains(h.to) }, world = x.at(.world), home = x.at(.home), here = x.at(.here), strangers = world.contains { !$0.ours } || x.tunnels.contains { !$0.ours }; func hole(_ d: Door) -> Hole? { mine.first { $0.outside == d.outside && $0.udp == d.ear.udp } }
        var out = world.enumerated().map { i, d in Report.Row(id: "w\(i)", title: d.name, sub: ExposeSay.about(d), tone: d.ours ? .plain : .warn, act: d.ours ? nil : hole(d).map(close)) } + x.tunnels.enumerated().map { i, t in Report.Row(id: "t\(i)", title: t.name, sub: t.what, tone: t.ours ? .plain : .warn) }
        out += mine.filter { h in !world.contains { $0.outside == h.outside && $0.ear.udp == h.udp } }.enumerated().map { i, h in Report.Row(id: "r\(i)", title: h.about.isEmpty ? "Port \(h.outside)" : h.about, sub: "Your router sends port \(h.outside)\(h.udp ? " (UDP)" : "") here, and nothing gets it now.", act: close(h)) }
        if out.isEmpty { out = [.init(id: "none", title: "Nothing", sub: x.router.answered ? "Neither your router nor a program lets anybody in." : "No program lets anybody in, and your router didn't say.")] }
        var s: [Report.Section] = []; if !notes.isEmpty { s.append(.init(title: "Worth a look", note: "Facts, not a verdict. Plenty of these are on purpose.", rows: notes.prefix(10).enumerated().map { i, n in .init(id: "n\(i)", title: n, tone: .warn) })) }
        s.append(.init(title: "From the internet", rows: out)); s.append(.init(title: "From your network", note: "Anything on the same Wi-Fi or cable: phones, TVs, guests.", rows: home.isEmpty ? [.init(id: "alone", title: "Nothing", sub: "No program answers other devices.")] : home.enumerated().map { i, d in .init(id: "h\(i)", title: d.name, sub: ExposeSay.about(d)) }))
        let names = ExposureMap.names(here); if !names.isEmpty { s.append(.init(title: "Only the computer itself", rows: [.init(id: "here", title: "\(names.count) program\(names.count == 1 ? "" : "s")", sub: names.prefix(6).joined(separator: ", ") + (names.count > 6 ? ", and more" : ""))])) }
        s.append(.init(title: "What's in between", note: "To block a program, use Exposure Map on the computer.", rows: [.init(id: "router", title: "Router", sub: ExposeSay.router(x)), .init(id: "wall", title: "Firewall", value: ["on": "On", "off": "Off", "shut": "Lets nobody in"][x.wall] ?? "", tone: x.wall == "off" ? .warn : .plain)]))
        return Report(headline: ExposeSay.headline(x), tone: strangers ? .warn : .ok, sections: s)
    }
    /// "close:tcp:25565", and only if the router really sends that port here.
    static func act(_ id: String) throws -> String {
        let p = id.split(separator: ":").map(String.init), now = RouterDoors.ask(), me = ExposeReader.addresses(); guard p.count == 3, p[0] == "close", let port = Int(p[2]), let h = now.holes.first(where: { $0.outside == port && $0.udp == (p[1] == "udp") && me.all.contains($0.to) }) else { throw ReportError(errorDescription: "That port isn't open any more") }
        guard RouterDoors.close(h) else { throw ReportError(errorDescription: "The router didn't close it. You can do it in the router's own app.") }; lock.withLock { router.at = .distantPast }; return "Port \(port) is closed"
    }
}

/// Runs a command as root once macOS has asked for the password (the standard dialog). Main thread. Nil when it worked, else what to say.
enum Admin {
    static func run(_ cmd: String, prompt: String) -> String? {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        var err: NSDictionary?; _ = NSAppleScript(source: "do shell script \"\(esc(cmd))\" with prompt \"\(esc(prompt))\" with administrator privileges")?.executeAndReturnError(&err)
        guard let err else { return nil }; return err[NSAppleScript.errorNumber] as? Int == -128 ? "Cancelled: nothing changed." : "macOS said no: \(err[NSAppleScript.errorMessage] as? String ?? "unknown error")"
    }
}
