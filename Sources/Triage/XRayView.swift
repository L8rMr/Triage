import SwiftUI
import AppKit

/// Process X-Ray: one running process, all the way through.
struct XRayView: View {
    /// Which one to show, from wherever it was asked for.
    private static var target: Int32 = 0
    static let asked = Notification.Name("triage.xray")
    static func open(_ pid: Int32) { target = pid; SearchCommands.go("xray"); NotificationCenter.default.post(name: asked, object: nil) }

    @State private var scan: Scan?
    @State private var pid: Int32 = 0
    @State private var busy = false
    @State private var back: [Int32] = []
    @State private var all: [(pid: Int32, name: String)] = []
    @State private var find = ""
    @State private var said: String?
    @State private var ending: Scan?

    private var now: Double { Shots.active ? Clock.now.timeIntervalSince1970 : Date().timeIntervalSince1970 }
    private var title: String { pid == 0 ? "Pick a process to see all the way through it." : busy ? "Looking through it." : scan.map { XRaySay.headline($0, now) } ?? "It has finished." }

    var body: some View {
        ToolPage(tool: .xray, finding: title) {
            if pid == 0 { TextField("Name or number", text: $find).textFieldStyle(.roundedBorder).frame(width: 200) } else {
                HStack(spacing: 8) {
                    if !back.isEmpty { Button("Previous") { look(back.removeLast()) } }
                    Button("Choose Another") { choose() }
                    if !busy { Button("Look Again") { look(pid) } }
                }
            }
        } content: {
            ScrollView {
                // not a lazy one: with a few tall sections of different heights, SwiftUI lays that out forever once it scrolls
                VStack(alignment: .leading, spacing: 18) {
                    if let said { Text(said).font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
                    if pid == 0 { pick } else if busy { HStack(spacing: 10) { Busy(); Text("Reading what macOS knows").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) } else if let s = scan { page(s) } else { foot("That process isn't running any more.") }
                }
                .padding(.bottom, 20)
            }
        }
        .onAppear { if Shots.active { scan = XRayDemo.scan; pid = XRayDemo.scan.pid } else { take() } }
        .onReceive(NotificationCenter.default.publisher(for: Self.asked)) { _ in take() }
        .question($ending) { s in Question(title: "End \(s.name)?", text: "It closes at once, and anything not saved in it is lost.", answers: [.init(label: "End It", danger: true) { end(s) }]) }
    }

    private func take() { if Self.target > 0 { let t = Self.target; Self.target = 0; back = []; look(t) } else if pid == 0 { list() } }
    private func look(_ to: Int32) {
        if Shots.active { return }; pid = to; busy = true; scan = nil; said = nil
        Work.quick.async { let s = XRayer.read(to); DispatchQueue.main.async { if pid == to { scan = s; busy = false } } }
    }
    private func to(_ p: Int32) { if !Shots.active { back.append(pid); look(p) } }
    private func choose() { pid = 0; find = ""; scan = nil; back = []; said = nil; list() }
    private func list() { Work.quick.async { let l = XRayer.everyone().values.filter { $0.pid > 0 }.map { (pid: $0.pid, name: XRayer.name($0)) }.sorted { ($0.name.lowercased(), $0.pid) < ($1.name.lowercased(), $1.pid) }; DispatchQueue.main.async { all = l } } }
    private func end(_ s: Scan) {
        // the number could belong to another one by now
        guard let o = XRayer.everyone()[s.pid], abs(o.started - s.started) < 0.01, kill(s.pid, SIGKILL) == 0 else { said = "macOS wouldn't let Triage end it."; return }
        Tally.count("apps.forced"); if let b = back.popLast() { look(b) } else { choose() }; said = "Ended \(s.name)."
    }

    // MARK: Pieces

    private func group<T: View>(_ title: String, _ note: String? = nil, @ViewBuilder _ rows: () -> T) -> some View { VStack(alignment: .leading, spacing: 8) { Heading(title, note: note); VStack(spacing: 0) { rows() }.glass(12, .group) } }
    private func foot(_ t: String) -> some View { Text(t).font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
    private func row<T: View>(_ title: String, _ hint: String?, first: Bool = false, warm: Bool = false, @ViewBuilder _ right: () -> T) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                if warm { Icon("exclamationmark.triangle", size: 14).foregroundStyle(Theme.warn).frame(width: 18) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                    if let hint, !hint.isEmpty { Text(hint).font(.ui(size: 12)).foregroundStyle(Theme.ink2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                right()
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 42)
        }
    }
    private func link(_ k: Kin, _ first: Bool) -> some View {
        Button { to(k.pid) } label: { row(k.name, "Process \(k.pid)" + (k.started > 0 ? ", started \(XRaySay.ago(now - k.started))" : ""), first: first) { Icon("chevron.right", size: 11).foregroundStyle(Theme.ink2) }.contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private func copy(_ t: String) -> some View { Button("Copy") { ClipboardStore.shared.copyText(t); said = "Copied." } }

    private var pick: some View {
        let q = find.trimmingCharacters(in: .whitespaces), hit = all.filter { q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || "\($0.pid)" == q }
        return VStack(alignment: .leading, spacing: 8) {
            if !hit.isEmpty { VStack(spacing: 0) { ForEach(Array(hit.prefix(200).enumerated()), id: \.element.pid) { i, p in Button { look(p.pid) } label: { row(p.name, nil, first: i == 0) { Text(String(p.pid)).font(.ui(size: 12)).foregroundStyle(Theme.ink2) }.contentShape(Rectangle()) }.buttonStyle(.plain) } }.glass(12, .group) }
            if hit.isEmpty, !all.isEmpty { foot("Nothing running is called that.") }
            if hit.count > 200 { foot("And \((hit.count - 200).formatted()) more. Type part of a name to find one.") }
        }
    }

    @ViewBuilder private func page(_ s: Scan) -> some View {
        let notes = XRaySay.notes(s)
        if !notes.isEmpty { group("Worth a look", "Facts, not a verdict. Plenty of good software does one of these.") { ForEach(Array(notes.enumerated()), id: \.offset) { i, n in row(n, nil, first: i == 0, warm: true) {} } } }
        group("What it is", "Process \(s.pid).") {
            row("File", s.path.isEmpty ? "macOS keeps this one to itself." : s.path, first: true) { if !s.path.isEmpty { Button("Show File") { if !Shots.active { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: s.path)]) } } } }
            row("Made by", s.by.say + ".") {}
            if !s.version.isEmpty { row("Version", s.version) {} }
            if !s.command.isEmpty { row("Command", s.command.count > 900 ? s.command.prefix(900) + "…" : s.command) { copy(s.command) } }
            if !s.folder.isEmpty, s.folder != "/" { row("Working in", GuardPaths.tilde(s.folder)) {} }
            row("Runs as", s.user + (s.admin ? ", the administrator" : "")) {}
            if !s.hash.isEmpty { row("Fingerprint", s.hash) { copy(s.hash); Button("Look It Up…") { if !Shots.active, let u = URL(string: "https://www.virustotal.com/gui/file/" + s.hash) { NSWorkspace.shared.open(u) } }.help("Opens VirusTotal with this fingerprint. The file itself isn't sent.") } }
        }
        group("How it got here", "The first one at the top. Each started the next.") {
            ForEach(Array(s.from.reversed().enumerated()), id: \.offset) { i, k in
                if k.gone { row("Something that has finished", "It was process \(k.pid).", first: i == 0) {} } else if k.pid == 1 { row("launchd", "The Mac's own starter. Apps you open start from here.", first: i == 0) {} } else { link(k, i == 0) }
            }
            row(s.name, "This one" + (s.started > 0 ? ", started \(XRaySay.ago(now - s.started))" : ""), first: s.from.isEmpty) {}
            ForEach(s.startsBy, id: \.self) { x in row("Starts by itself", x + ".") {} }
        }
        if !s.kids.isEmpty { group("What it started") { ForEach(Array(s.kids.prefix(40).enumerated()), id: \.element.pid) { i, k in link(k, i == 0) } } }
        if s.locked { foot("It belongs to \(s.user), so macOS keeps its command, connections, and files to itself.") } else {
            group("What it's talking to", s.ports.isEmpty && s.talks.isEmpty ? "Nothing right now." : "Right now. Addresses aren't looked up anywhere.") {
                ForEach(Array(s.ports.enumerated()), id: \.element.port) { i, p in row("Port \(String(p.port))", p.everyone ? "Open to other computers on your network." : "Only for programs on this Mac.", first: i == 0) {} }
                ForEach(Array(s.talks.prefix(60).enumerated()), id: \.element) { i, t in row(t.to, "Port \(String(t.port))" + (XRaySay.port(t.port).isEmpty ? "" : ", \(XRaySay.port(t.port))"), first: i == 0 && s.ports.isEmpty) { Text(t.state).font(.ui(size: 12)).foregroundStyle(Theme.ink2) } }
            }
            group("Loaded inside it", s.inside.isEmpty ? "\(s.modules.formatted()) file\(s.modules == 1 ? "" : "s"), all its own or part of macOS." : "\(s.modules.formatted()) files. These came from somewhere else.") {
                ForEach(Array(s.inside.prefix(60).enumerated()), id: \.element.path) { i, m in row((m.path as NSString).lastPathComponent, "\(GuardPaths.tilde(m.path)). \(["signed", "system"].contains(m.by.kind) ? "Made by \(m.by.who)" : m.by.say).", first: i == 0) {} }
            }
            if !s.files.isEmpty { group("Files it has open", s.files.count > 40 ? "\(s.files.count.formatted()) of them. The first 40:" : nil) { ForEach(Array(s.files.prefix(40).enumerated()), id: \.element) { i, f in row((f as NSString).lastPathComponent, GuardPaths.tilde(f), first: i == 0) {} } } }
        }
        VStack(alignment: .leading, spacing: 8) {
            Heading("All of this", note: "As text, with passwords and keys in the command hidden.")
            HStack(spacing: 8) { copy(XRaySay.text(s, now)); if !s.locked, s.by.kind != "system", s.pid != getpid() { Button("End It…") { if !Shots.active { ending = s } } } }
        }
    }
}

/// "X-Ray" in an app's menu: its own process, not a helper's.
struct XRayButton: View {
    let app: AppUsage
    var body: some View { if let p = app.processes.first(where: { $0.pid > 0 && app.bundlePath.map(XRayer.path($0.pid).hasPrefix) == true && $0.name == app.name }) ?? app.processes.filter({ $0.pid > 0 }).min(by: { $0.pid < $1.pid }) { Button("X-Ray") { XRayView.open(p.pid) } } }
}
extension View {
    /// A process in a list: a press sees through it.
    @ViewBuilder func xrays(_ pid: Int32) -> some View { if pid > 0 { Button { XRayView.open(pid) } label: { contentShape(Rectangle()) }.buttonStyle(.plain).help("See all the way through it") } else { self } }
}

/// The made-up story in the pictures.
enum XRayDemo {
    static let scan: Scan = {
        func ago(_ m: Double) -> Double { Clock.now.timeIntervalSince1970 - m * 60 }; let h = NSHomeDirectory()
        var s = Scan(); s.pid = 18432; s.name = "node"; s.path = "/opt/homebrew/Cellar/node/24.4.0/bin/node"; s.folder = h + "/Projects/website"; s.command = "node server.js --port 3000 --token ghp_••••"; s.user = "alex"; s.hash = "9f2c51e0a7b34d6681cfa0d2e95b7743c1f8e6602ab94d50e3377fd1c08a4be2"; s.started = ago(12); s.by = Maker(kind: "local")
        s.from = [Kin(pid: 17120, name: "claude", started: ago(41)), Kin(pid: 9044, name: "zsh", started: ago(95)), Kin(pid: 9040, name: "Terminal", started: ago(96)), Kin(pid: 1, name: "launchd", started: ago(4100))]
        s.kids = [Kin(pid: 18520, name: "esbuild", started: ago(11))]; s.ports = [(port: 3000, everyone: true)]; s.talks = [Talk(to: "140.82.112.22", port: 443, state: "connected"), Talk(to: "104.16.24.34", port: 443, state: "connected")]
        s.modules = 14; s.inside = [LoadedFile(path: h + "/Projects/website/node_modules/better-sqlite3/build/Release/better_sqlite3.node", by: Maker(kind: "local"))]; s.files = [h + "/Projects/website/data/shop.db", h + "/Projects/website/logs/server.log"]
        return s
    }()
}
