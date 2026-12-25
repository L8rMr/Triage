import SwiftUI

/// Apps: what's using the most, and quitting it.
struct AppsScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var apps: [AppInfo] = []
    @State private var sort: String
    init(sort: String = "cpu") { _sort = State(initialValue: sort) }
    @State private var picked: AppInfo?
    @State private var confirm: (app: AppInfo, force: Bool)?
    @State private var error: String?
    @State private var toast: String?
    @State private var loaded = false

    private func ranked(_ a: [AppInfo]) -> [AppInfo] {
        sort == "cpu" ? a.sorted { $0.cpu > $1.cpu } : a.sorted { $0.memory > $1.memory }
    }
    /// The answer first: which app. (Not Triage itself: the computer keeps that open.)
    private var culprit: AppInfo? { ranked(apps).first { $0.system != true && $0.name != "Triage" } }

    private var sentence: String {
        guard let a = culprit else { return loaded ? "Nothing is open right now." : "Looking at \(Computers.display(link.macName))…" }
        return "\(a.name) is using the most."
    }
    private var note: String? {
        guard let a = culprit else { return nil }
        let cpu = Fmt.pct(a.cpu) + " of the processor", mem = Fmt.mem(a.memory) + " of memory"
        return sort == "cpu" ? "\(cpu) and \(mem)." : "\(mem) and \(cpu)."
    }

    var body: some View {
        let m = model
        Page("Apps", sentence: sentence, note: note, help: "What's open on \(Computers.display(link.macName)), biggest first, updated every 3 seconds. Tap an app to quit it. Quit asks each app to close the normal way, so you can save first.", plain: true) {
            Worn { s in if let own = s.apps(m) { own } else { AppsLayout(m: m, pick: { picked = $0 }) } }
        }
        .task {
            // live while this screen is up
            while !Task.isCancelled {
                await load()
                if Demo.shot == "quit", confirm == nil, let a = apps.first(where: { $0.name == "Google Chrome" }) { confirm = (a, false) }
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .refreshable { await load(rerank: true) }
        .onChange(of: sort) { _, _ in withAnimation(.snappy) { apps = ranked(apps) } }
        .ask({ (a: AppInfo) in a.name }, about: $picked, message: { "Using \(Fmt.pct($0.cpu)) of the processor and \(Fmt.mem($0.memory)) of memory. Force Quit loses unsaved work." }) { a in
            Button("Force Quit", role: .destructive) { quit(a, force: true) }
            Button("Quit") { quit(a, force: false) }
        }
        .ask(question, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            if let c = confirm {
                if c.force { Button("Force Quit", role: .destructive) { quit(c.app, force: true) } } else { Button("Quit") { quit(c.app, force: false) } }
            }
        } message: {
            Text(confirm?.force == true ? "Unsaved work in \(confirm?.app.name ?? "the app") will be lost." : "It closes the normal way, so it can ask you to save first.")
        }
        .trouble($error)
        .overlay(alignment: .bottom) { Toast(text: toast) }
    }

    private var question: String {
        guard let c = confirm else { return "" }
        return (c.force ? "Force quit " : "Quit ") + c.app.name + " on " + Computers.display(link.macName) + "?"
    }

    private var model: AppsModel {
        AppsModel(computer: Computers.display(link.macName), apps: ranked(apps), byMemory: Binding(get: { sort == "mem" }, set: { sort = $0 ? "mem" : "cpu" }), worst: culprit, canEdit: link.canEdit,
                  quit: { confirm = ($0, false) }, force: { confirm = ($0, true) })
    }

    private func load(rerank: Bool = false) async {
        defer { loaded = true }
        guard let d = try? await link.call("apps"), let list = d["apps"], let fresh: [AppInfo] = decode(list) else { return }
        if apps.isEmpty || rerank { apps = ranked(fresh); return }
        // update numbers in place, drop apps that quit, add new ones at the bottom
        let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var next = apps.compactMap { byID[$0.id] }
        let known = Set(next.map(\.id))
        next += ranked(fresh.filter { !known.contains($0.id) })
        apps = next
    }

    private func quit(_ a: AppInfo, force: Bool) {
        Task {
            do {
                _ = try await link.call("quitApp", ["id": a.id, "force": force])
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                // say it's quit once it really has: an app can stay open to ask about unsaved work
                toast = "Quitting \(a.name)…"
                for _ in 0..<5 {
                    try? await Task.sleep(for: .seconds(1.2))
                    await load()
                    if !apps.contains(where: { $0.id == a.id }) { break }
                }
                if !apps.contains(where: { $0.id == a.id }) { Skins.current.happened(.quit(app: a.name)) }
                toast = apps.contains(where: { $0.id == a.id }) ? "\(a.name) is still open. It may be asking to save something." : "\(a.name) has quit"
                try? await Task.sleep(for: .seconds(2.5))
                toast = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// The shared arrangement of Apps.
struct AppsLayout: View {
    let m: AppsModel
    let pick: (AppInfo) -> Void
    private var pad: CGFloat { Skins.tokens.pad }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let a = m.worst, m.canEdit { Button("Quit \(a.name)") { m.quit(a) }.buttonStyle(MainButton()).frame(maxWidth: 420) }
            Choose("Sort by", m.byMemory, [("Processor", false), ("Memory", true)]).frame(maxWidth: 420)
            VStack(spacing: 0) {
                ForEach(m.apps) { a in row(a).modifier(Placed(first: a.id == m.apps.first?.id, last: a.id == m.apps.last?.id)) }
            }
            .modifier(Carded())
            Text(m.canEdit ? "\(W.os) itself stays open." : "View only. Turn on Full control in Triage › \(W.phonePage) on your \(W.mac) to quit apps from here.").type(.footnote).foregroundStyle(Color.quiet)
        }
        .padding(.horizontal, pad)
    }

    private func row(_ a: AppInfo) -> some View {
        let can = m.canEdit && a.system != true, mem = m.byMemory.wrappedValue
        return Button { if can { pick(a) } } label: {
            HStack(spacing: 14) {
                Letter(a.name)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.name).lineLimit(1)
                    Text(a.system == true ? "\(W.os) itself" : "\(a.processes ?? 1) process\((a.processes ?? 1) == 1 ? "" : "es")").type(.footnote).foregroundStyle(Color.quiet)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    // the number you sorted by is the big one
                    Text(mem ? Fmt.mem(a.memory) : Fmt.pct(a.cpu)).type(.body.weight(.semibold).monospacedDigit())
                    Text(mem ? "\(Fmt.pct(a.cpu)) processor" : Fmt.mem(a.memory)).type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet)
                }
            }
        }
        .buttonStyle(RowPress()).accessibilityElement(children: .combine).accessibilityHint(can ? "Quit or force quit it" : "")
        .swipes(can ? [SwipeAct(title: "Quit", icon: "close") { m.quit(a) }, SwipeAct(title: "Force", icon: "close", destructive: true) { m.force(a) }] : [])
        .contextMenu {
            if can {
                Button { m.quit(a) } label: { Label("Quit \(a.name)", systemImage: "xmark.circle") }
                Button(role: .destructive) { m.force(a) } label: { Label("Force Quit", systemImage: "bolt.slash") }
            }
        }
    }
}
/// An app's first letter, standing in for its icon.
struct Letter: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View {
        Text(String(name.prefix(1)).uppercased()).type(.headline).foregroundStyle(Color.ink).frame(width: 36, height: 36)
            .background(Skins.tokens.selection, in: RoundedRectangle(cornerRadius: min(Skins.tokens.radius, 18), style: .continuous)).accessibilityHidden(true)
    }
}
