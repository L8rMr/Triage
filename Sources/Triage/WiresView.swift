import SwiftUI
import AppKit

/// Live Connections: who every app is connected to, as it happens.
struct WiresView: View {
    @State private var apps: [WireApp]?
    @State private var names: [String: String] = [:]
    @State private var watch = WireWatch()
    @State private var open = Set<String>()
    @State private var view = "app"
    @State private var find = ""
    @State private var held = false
    @State private var asking = false
    @State private var said: String?

    private var now: Double { Shots.active ? Clock.now.timeIntervalSince1970 : Date().timeIntervalSince1970 }
    private var q: String { find.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ToolPage(tool: .live, finding: apps.map(WireSay.headline) ?? "Looking at who's connected.") {
            HStack(spacing: 8) {
                TextField("App, name, or address", text: $find).textFieldStyle(.roundedBorder).frame(width: 180)
                ThemeSegments(selection: $view, options: [("app", "By app"), ("place", "By place")])
            }
        } content: {
            ScrollView {
                // not a lazy one: see XRayView
                VStack(alignment: .leading, spacing: 18) {
                    if let apps { page(apps) } else { HStack(spacing: 10) { Busy(); Text("Reading what macOS knows").foregroundStyle(Theme.ink2) }.font(.ui(size: 13)) }
                }
                .padding(.bottom, 20)
            }
        }
        .task {
            if Shots.active { let d = WiresDemo.now(); apps = d.0; names = d.1; watch = d.2; open = [d.0[0].id]; return }
            while !Task.isCancelled { if !held { await read() }; try? await Task.sleep(for: .seconds(2)) }
        }
    }

    private func read() async {
        let r = await withCheckedContinuation { (c: CheckedContinuation<([Wire], [WireApp], [String: String]), Never>) in
            Work.quick.async { let w = WireReader.read(); c.resume(returning: (w, WireSay.apps(w) { XRayer.made(XRayer.path($0.pid)) }, WireReader.known())) }
        }
        guard !held, !Task.isCancelled else { return }; watch.take(r.0, now); if apps?.map(\.wires) != r.1.map(\.wires) { apps = r.1 }; names = r.2
    }
    private func ask() {
        guard !Shots.active, !asking, let apps else { return }; asking = true; said = nil; let had = names.count, l = apps.flatMap(\.wires).map(\.to).filter { names[$0] == nil }
        Work.quick.async { WireReader.ask(l); let n = WireReader.known(); DispatchQueue.main.async { asking = false; names = n; let more = n.count - had; said = more > 0 ? "Found \(more.formatted()) more name\(more == 1 ? "" : "s")." : "No more names to find." } }
    }

    // MARK: Pieces

    private func group<T: View>(_ title: String, _ note: String? = nil, @ViewBuilder _ rows: () -> T) -> some View { VStack(alignment: .leading, spacing: 8) { Heading(title, note: note); VStack(spacing: 0) { rows() }.glass(12, .group) } }
    private func foot(_ t: String) -> some View { Text(t).font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
    private func row<T: View>(_ title: String, _ hint: String?, first: Bool = false, warm: Bool = false, deep: Bool = false, @ViewBuilder _ right: () -> T) -> some View {
        VStack(spacing: 0) {
            if !first { Hairline(inset: 14) }
            HStack(spacing: 12) {
                if warm { Icon("exclamationmark.triangle", size: 14).foregroundStyle(Theme.warn).frame(width: 18) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                    if let hint, !hint.isEmpty { Text(hint).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 8)
                right()
            }
            .padding(.leading, deep ? 46 : 14).padding(.trailing, 14).padding(.vertical, 8).frame(minHeight: 42)
        }
    }
    private func quiet(_ t: String) -> some View { Text(t).font(.ui(size: 12)).foregroundStyle(Theme.ink2).monospacedDigit() }
    private func moved(_ w: [Wire]) -> String { let d = w.reduce(0) { $0 + max(0, $1.down) }, u = w.reduce(0) { $0 + max(0, $1.up) }; return d + u == 0 ? "" : "\(Fmt.bytes(Int64(d))) in, \(Fmt.bytes(Int64(u))) out" }

    @ViewBuilder private func page(_ all: [WireApp]) -> some View {
        let notes = WireSay.notes(all), hit = found(all)
        if let said { Text(said).font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
        if !notes.isEmpty, q.isEmpty { group("Worth a look", "Facts, not a verdict. Plenty of good software does one of these.") { ForEach(Array(notes.prefix(8).enumerated()), id: \.offset) { i, n in row(n, nil, first: i == 0, warm: true) {} } } }
        if !watch.new.isEmpty, q.isEmpty { group("New since you opened this") { ForEach(Array(watch.new.prefix(6).enumerated()), id: \.offset) { i, n in row(n.app, "\(n.into ? "From" : "To") \(names[n.to] ?? n.to), port \(String(n.port))", first: i == 0) { quiet(XRaySay.ago(now - n.at)) } } } }
        if hit.isEmpty { foot(q.isEmpty ? "No app is connected to anything outside this Mac." : "Nothing connected matches that.") } else if view == "place" {
            group("Connected now", "Grouped by name, or by whose network it is.") { ForEach(Array(WireSay.places(hit, names).prefix(200).enumerated()), id: \.element.place) { i, p in row(p.place, p.apps.prefix(6).joined(separator: ", ") + (p.apps.count > 6 ? ", and \(p.apps.count - 6) more" : ""), first: i == 0) { quiet(p.count.formatted()) } } }
        } else {
            group("Connected now") {
                ForEach(Array(hit.enumerated()), id: \.element.id) { i, a in
                    let on = open.contains(a.id) || !q.isEmpty, to = Set(a.wires.map(\.to)).count
                    Button { if open.contains(a.id) { open.remove(a.id) } else { open.insert(a.id) } } label: {
                        row(a.name, a.wires.count == 1 ? WireSay.place(a.wires[0], names) : "\(a.wires.count.formatted()) connections to \(to.formatted()) place\(to == 1 ? "" : "s")", first: i == 0) { quiet(moved(a.wires)); Icon(on ? "chevron.down" : "chevron.right", size: 11).foregroundStyle(Theme.ink2) }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityHint(on ? "Hides its connections" : "Shows its connections")
                    if on {
                        ForEach(Array(a.wires.prefix(80).enumerated()), id: \.offset) { _, w in
                            let since = watch.began(w); row(WireSay.place(w, names), WireSay.about(w, names) + (since > 0 ? ", started \(XRaySay.ago(now - since))" : ""), deep: true) { quiet(w.state == "connected" ? moved([w]) : w.state) }
                        }
                        row("See all the way through it", "Process \(a.pid)", deep: true) { Button("X-Ray") { if !Shots.active { XRayView.open(a.pid) } } }
                    }
                }
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            Heading("About this list", note: "Whose network it is comes from a list inside Triage, so nothing goes out unless you press Find Names. That asks your own DNS server.")
            HStack(spacing: 8) {
                Button(held ? "Carry On" : "Hold Still") { held.toggle() }
                Button(asking ? "Asking" : "Find Names") { ask() }.disabled(asking)
                Button("Copy All") { ClipboardStore.shared.copyText(WireSay.text(all, names)); said = "Copied." }
            }
        }
    }
    private func found(_ all: [WireApp]) -> [WireApp] {
        guard !q.isEmpty else { return all }; func has(_ s: String) -> Bool { s.localizedCaseInsensitiveContains(q) }
        return all.compactMap { a in if has(a.name) { return a }; var b = a; b.wires = a.wires.filter { has($0.to) || has(WireSay.place($0, names)) || has(WireSay.whose($0.to)) || String($0.port) == q }; return b.wires.isEmpty ? nil : b }
    }
}

/// The made-up story in the pictures.
enum WiresDemo {
    static func now() -> ([WireApp], [String: String], WireWatch) {
        let t = Clock.now.timeIntervalSince1970; func w(_ pid: Int32, _ app: String, _ path: String, _ to: String, port: Int = 443, into: Bool = false, _ down: Int, _ up: Int) -> Wire { Wire(pid: pid, app: app, path: path, to: to, port: port, state: "connected", into: into, down: down, up: up) }
        var l = [w(7120, "Google Chrome", "/Applications/Google Chrome.app", "140.82.112.22", 8_400_000, 310_000), w(7120, "Google Chrome", "/Applications/Google Chrome.app", "142.250.80.46", 2_100_000, 96_000), w(7120, "Google Chrome", "/Applications/Google Chrome.app", "104.16.24.34", 640_000, 12_000), w(9310, "Slack", "/Applications/Slack.app", "3.68.12.40", 410_000, 88_000), w(9310, "Slack", "/Applications/Slack.app", "52.20.88.7", 5_200_000, 41_000), w(612, "apsd", "/System/Library/PrivateFrameworks/ApplePushService.framework/apsd", "17.57.144.10", port: 5223, 44_000, 31_000), w(18432, "node", "/opt/homebrew/bin/node", "192.168.1.24", port: 3000, into: true, 9_000, 220_000)]
        var watch = WireWatch(); watch.take(l, t - 600); l.append(w(12040, "helper", "/private/tmp/helper", "203.0.113.9", port: 8080, 1_200, 48_000)); watch.take(l, t - 130)
        return (WireSay.apps(l) { _ in Maker(kind: "signed", who: "Someone") }, ["140.82.112.22": "github.com", "142.250.80.46": "mail.google.com", "104.16.24.34": "registry.npmjs.org", "3.68.12.40": "wss-primary.slack.com", "52.20.88.7": "files.slack.com", "192.168.1.24": "alex-phone"], watch)
    }
}
