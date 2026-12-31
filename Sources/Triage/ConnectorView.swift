import SwiftUI
import AppKit

// MARK: - Settings › AI: which AI apps can use Triage, and what each may do

/// `Row` and `Group_` are the Settings page's own; they come in from there so this looks like every other section.
struct ConnectorClientPage: View {
    let id: String
    @ObservedObject private var store = ConnectorStore.shared
    @State private var said: String?

    private static func word(_ l: ConnectorLevel) -> String { switch l { case .off: return "Off"; case .ask: return "Ask me"; case .allow: return "Allow" } }

    var body: some View {
        if let c = store.clients.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ConnectorKind.all) { k in
                    line(k.title, k.hint) {
                        if k.choices == [.off, .allow] {
                            Toggle(k.title, isOn: Binding(get: { c.level(k.id) == .allow }, set: { v in store.set(id) { $0.levels[k.id] = v ? .allow : .off } })).noLabel().toggleStyle(.skinSwitch)
                        } else {
                            Choose(k.title, selection: Binding(get: { c.level(k.id) }, set: { v in store.set(id) { $0.levels[k.id] = v } }), options: k.choices.map { ($0, Self.word($0)) })
                        }
                    }
                    if k.id == "names" { folders(c) }
                }
                if c.id != ConnectorStore.script { line(c.blocked ? "\(c.name) is cut off" : "Cut off \(c.name)", c.blocked ? "It can't see or do anything here until you let it back in." : "Stops everything at once. Your choices above are kept.") {
                    Button(c.blocked ? "Let Back In" : "Cut Off") { store.set(id) { $0.blocked.toggle() } }
                } }
            }
            .disabled(false)
        }
    }

    @ViewBuilder private func folders(_ c: ConnectorClient) -> some View {
        line("Read text files", c.folders.isEmpty ? "Only in folders you pick. None yet. Never keys, passwords, or hidden files" : said ?? "Only in these folders. Never keys, passwords, or hidden files") {
            Button("Add Folder…") { add() }
        }
        ForEach(c.folders, id: \.self) { f in
            HStack(spacing: 10) {
                Icon("folder").foregroundStyle(Theme.ink2)
                Text(RemoteAPI.tilde(f)).font(.ui(size: 12)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Button("Remove") { store.set(id) { $0.folders.removeAll { $0 == f } } }.accessibilityLabel("Remove \(RemoteAPI.tilde(f))")
            }
            .padding(.vertical, 6).padding(.leading, 28).padding(.trailing, 14)
        }
    }

    private func line<T: View>(_ title: String, _ hint: String, @ViewBuilder _ t: () -> T) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                Text(hint).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            t()
        }
        .padding(.vertical, 8).padding(.leading, 28).padding(.trailing, 14).frame(minHeight: 44)
        .overlay(alignment: .top) { Hairline().padding(.leading, 28).padding(.trailing, 14) }
    }

    private func add() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true
        p.prompt = "Allow Reading"; p.message = "Its text files can be read by this AI app, and go to the company that runs it when it does."
        guard p.runModal() == .OK else { return }
        let ok = p.urls.map(\.path).filter(ConnectorView.readable)
        said = ok.count < p.urls.count ? "Pick a folder inside your home folder, not the whole of it, and not Library or a hidden one." : nil
        store.set(id) { c in for f in ok where !c.folders.contains(f) { c.folders.append(f) } }
    }
}

enum ConnectorView {
    /// Not all of home, and nowhere the phone's View only wouldn't go either.
    static func readable(_ f: String) -> Bool { RemoteAPI.viewable(f) && URL(fileURLWithPath: f).resolvingSymlinksInPath().path != URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path }

    static func about(_ c: ConnectorClient) -> String {
        if c.blocked { return "Cut off" }
        let can = ConnectorKind.all.filter { c.level($0.id) != .off && $0.id != "look" && $0.id != "phone" }.count + (c.folders.isEmpty ? 0 : 1)
        let what = c.level("look") == .off ? (can == 0 ? "Can't see anything here" : "\(can) thing\(can == 1 ? "" : "s") turned on") : can == 0 ? "Looks only" : "Looks, and \(can) more thing\(can == 1 ? "" : "s") you turned on"
        return what + (c.seen.map { ". Last asked " + when($0) } ?? ". Hasn't asked for anything yet")
    }
    private static func when(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        return s < 90 ? "just now" : Calendar.current.isDateInToday(d) ? "at " + Clock.time(d) : Clock.short(d).lowercasedFirst
    }
}

// MARK: - The card that asks you, over whatever you're doing

final class ConnectorHUD {
    static let shared = ConnectorHUD()
    private var waiting: [Ask] = [], panel: NSPanel?, up: String?

    func add(_ a: Ask) { waiting.append(a); NSSound(named: "Glass")?.play(); next() }
    func drop(_ id: String) { waiting.removeAll { $0.id == id }; if up == id { close() }; next() }

    private func next() {
        guard up == nil, let a = waiting.first else { return }
        let left = waiting.count - 1
        let view = VStack(spacing: 0) {
            AskSheet(ask: a) { self.later(a.id) }
            if left > 0 { Text("\(left) more waiting").font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.bottom, 14) }
        }
        let host = NSHostingView(rootView: view.themedPanel())
        let size = host.fittingSize
        // it never takes the keyboard from what you're typing in, so a Return meant for something else can't say yes
        let p = AskPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: false)
        p.title = "Triage"
        p.level = .floating
        p.becomesKeyOnlyIfNeeded = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        p.closed = { [weak self] in self?.later(a.id) }
        if let s = NSScreen.main?.visibleFrame { p.setFrameTopLeftPoint(NSPoint(x: s.maxX - p.frame.width - 20, y: s.maxY - 20)) }
        p.orderFrontRegardless()
        // a click already on its way to whatever was here before doesn't answer
        p.ignoresMouseEvents = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { p.ignoresMouseEvents = false }
        panel = p; up = a.id
    }

    /// "Not Now": off the screen, still waiting on Home and on the phone.
    private func later(_ id: String) { waiting.removeAll { $0.id == id }; if up == id { close() }; next() }
    private func close() { let p = panel; panel = nil; up = nil; p?.orderOut(nil) }
}

private final class AskPanel: NSPanel {
    var closed: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func performClose(_ sender: Any?) { closed() }
    override func close() { closed() }
}
