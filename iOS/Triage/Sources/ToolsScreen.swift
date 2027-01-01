import SwiftUI
import UIKit

// MARK: - Every tool, in one list
//
// Each has a name that never changes (`id`, the same as Android's), so hiding or pinning one survives a new title.

struct ToolDef: Identifiable, Hashable {
    let id: String, title: String, symbol: String, group: String
    /// Words people might type for it that aren't in its title.
    var also: String = ""
    /// Under its name, in a few words.
    var brief: String { ToolDef.brief[id] ?? "" }
    /// Its picture in the kit: nearly always its own name.
    var kit: String { id == "exposure" ? "lock" : id }
    /// What it's for, in one line.
    var what: String { ToolDef.what[id] ?? "" }

    static let groups = ["Make room", "Speed up", "Files and PDFs", "This computer"]

    static let brief: [String: String] = [
        "space": "Clear what's safe",
        "diskmap": "What's biggest",
        "dupes": "Same file twice",
        "forgotten": "Big and unopened",
        "uninstall": "Remove whole apps",
        "browsers": "Caches and cookies",
        "emptytrash": "Get the space back",
        "apps": "What's slowing it",
        "startup": "What opens itself",
        "network": "What's using it",
        "heart": "How hard it works",
        "history": "The last few days",
        "game": "FPS as you play",
        "pdf": "Sign and fill in",
        "convert": "Change a file type",
        "rename": "Many files at once",
        "clips": "What was copied",
        "tidy": "Sort into folders",
        "autopilot": "Tidies by itself",
        "sound": "Louder or quieter",
        "wifi": "Which network",
        "sensors": "How hot it is",
        "drives": "Is a disk failing?",
        "ports": "Local servers",
        "terminal": "Type commands",
        "privacy": "What's watching",
        "crashes": "What went wrong",
        "exposure": "What others reach",
        "stats": "What Triage did",
        "alerts": "What to tell you",
        "awake": "",
        "displayoff": "It keeps running",
        "sleep": "Until you wake it",
    ]
    static let what: [String: String] = [
        "space": "What can safely go, and how much you get back",
        "diskmap": "See which folders fill the disk",
        "dupes": "The same file twice, on the computer or this phone",
        "forgotten": "Big files nobody has opened in months",
        "uninstall": "Remove apps and what they leave behind",
        "browsers": "Clear caches, cookies, and nosy extensions",
        "emptytrash": "Get the space back for good",
        "apps": "See what's slowing it down, and quit it",
        "startup": "What opens by itself when it turns on",
        "network": "Which app is using the internet",
        "heart": "How hard it's working, as a heartbeat",
        "history": "How it's been doing over the last days",
        "game": "FPS and temperatures while you play",
        "pdf": "Sign, fill in, mark up, and black out",
        "convert": "Photos, documents, music, and video into another kind",
        "rename": "Give many files new names at once",
        "clips": "What was copied on the computer",
        "tidy": "Sort loose downloads into folders",
        "autopilot": "Rules that tidy folders by themselves",
        "sound": "Turn it up, down, or off, app by app",
        "wifi": "Which network, and how strong",
        "sensors": "How hot it is, and how fast the fans spin",
        "drives": "Is a disk about to fail?",
        "ports": "Local servers and Docker",
        "terminal": "Its command line, container logs, and Compose",
        "privacy": "Which app is watching or listening",
        "crashes": "What crashed, when, and why",
        "exposure": "What others can reach on it, and what lets them in",
        "stats": "What Triage has done, by day, week, month, and year",
        "alerts": "Get told when it's hot, full, or has a question",
        "awake": "Keep it on so you can reach it",
        "displayoff": "Turn the screen off, and leave it running",
        "sleep": "Put it to sleep",
    ]

    static let all: [ToolDef] = [
        .init(id: "space", title: "Free Up Space", symbol: "internaldrive", group: "Make room", also: "clean storage disk full cache junk"),
        .init(id: "diskmap", title: "Disk Map", symbol: "square.grid.3x3.square", group: "Make room", also: "storage big folders what's using"),
        .init(id: "dupes", title: "Duplicate Finder", symbol: "doc.on.doc", group: "Make room", also: "copies same files twice"),
        .init(id: "forgotten", title: "Forgotten Files", symbol: "clock", group: "Make room", also: "old big unused"),
        .init(id: "uninstall", title: "App Uninstaller", symbol: "minus.square", group: "Make room", also: "remove delete apps"),
        .init(id: "browsers", title: "Browser Cleanup", symbol: "globe", group: "Make room", also: "chrome safari cookies cache extensions"),
        .init(id: "emptytrash", title: "Empty Trash", symbol: "trash", group: "Make room", also: "recycle bin delete"),
        .init(id: "apps", title: "Apps", symbol: "square.stack.3d.up", group: "Speed up", also: "running quit slow cpu memory processor task manager"),
        .init(id: "startup", title: "Startup Items", symbol: "power", group: "Speed up", also: "login boot open at start"),
        .init(id: "network", title: "Network by App", symbol: "arrow.up.arrow.down", group: "Speed up", also: "internet slow upload download"),
        .init(id: "heart", title: "Heart", symbol: "waveform.path.ecg", group: "Speed up", also: "monitor pulse bpm busy"),
        .init(id: "history", title: "Health History", symbol: "chart.xyaxis.line", group: "Speed up", also: "past days report"),
        .init(id: "game", title: "Game Stats", symbol: "gamecontroller", group: "Speed up", also: "fps overlay"),
        .init(id: "pdf", title: "PDF Editor", symbol: "signature", group: "Files and PDFs", also: "sign fill redact document"),
        .init(id: "convert", title: "Converter", symbol: "arrow.triangle.2.circlepath", group: "Files and PDFs", also: "heic jpg mp4 format change"),
        .init(id: "rename", title: "Batch Rename", symbol: "character.cursor.ibeam", group: "Files and PDFs", also: "names numbers"),
        .init(id: "clips", title: "Clipboard", symbol: "doc.on.clipboard", group: "Files and PDFs", also: "copy paste history"),
        .init(id: "tidy", title: "Tidy Downloads", symbol: "tray.and.arrow.down", group: "Files and PDFs", also: "sort organize folder"),
        .init(id: "autopilot", title: "Folder Autopilot", symbol: "wand.and.stars", group: "Files and PDFs", also: "rules automatic organize"),
        .init(id: "sound", title: "Volume", symbol: "speaker.wave.2", group: "This computer", also: "sound mixer mute speaker louder quieter"),
        .init(id: "wifi", title: "Wi-Fi", symbol: "wifi", group: "This computer", also: "network internet signal"),
        .init(id: "sensors", title: "Temperatures and Fans", symbol: "thermometer.medium", group: "This computer", also: "hot heat gpu graphics sensors"),
        .init(id: "drives", title: "Drive Health", symbol: "stethoscope", group: "This computer", also: "ssd smart disk failing"),
        .init(id: "ports", title: "Servers and Ports", symbol: "server.rack", group: "This computer", also: "docker localhost developer"),
        .init(id: "terminal", title: "Terminal", symbol: "terminal", group: "This computer", also: "command line shell console ssh docker container logs compose bash zsh powershell cmd developer"),
        .init(id: "privacy", title: "Camera and Mic", symbol: "video", group: "This computer", also: "privacy spying recording"),
        .init(id: "crashes", title: "Crash History", symbol: "exclamationmark.triangle", group: "This computer", also: "froze error quit"),
        .init(id: "exposure", title: "Exposure Map", symbol: "lock.shield", group: "This computer", also: "ports router firewall network security hackers open"),
        .init(id: "stats", title: "Your Stats", symbol: "gauge.with.dots.needle.67percent", group: "This computer", also: "deleted gb count history total usage"),
        .init(id: "alerts", title: "Alerts", symbol: "bell", group: "This computer", also: "notifications warn tell me hot ai questions"),
        .init(id: "awake", title: "Keep Awake", symbol: "cup.and.saucer", group: "This computer", also: "don't sleep stay on reachable"),
        .init(id: "displayoff", title: "Display Off", symbol: "display", group: "This computer", also: "screen turn off"),
        .init(id: "sleep", title: "Sleep", symbol: "moon", group: "This computer", also: "turn off shut down power"),
    ]

    static func find(_ q: String, in list: [ToolDef]) -> [ToolDef] {
        let w = q.lowercased().split(separator: " ")
        guard !w.isEmpty else { return list }
        // titles first, then the words people use for them
        let t = list.filter { d in w.allSatisfy { d.title.lowercased().contains($0) } }
        return t + list.filter { d in !t.contains(d) && w.allSatisfy { (d.title + " " + d.also + " " + d.what).lowercased().contains($0) } }
    }

    @ViewBuilder var screen: some View {
        switch id {
        case "space": SpaceScreen()
        case "diskmap": DiskMapScreen()
        case "dupes": WhoseDuplicates()
        case "forgotten": ForgottenScreen()
        case "uninstall": UninstallerScreen()
        case "browsers": ReportScreen(id: "browsers", title: title, help: "Clear each browser's cache or cookies, and see which extensions can read every site. Bookmarks, passwords, and history are never touched.")
        case "apps": AppsScreen()
        case "startup": StartupScreen()
        case "network": NetworkScreen()
        case "heart": HeartScreen()
        case "history": HistoryScreen()
        case "game": ReportScreen(id: "game", title: title, help: "FPS, temperatures, and more from the PC while you play, updated every second. Prop the phone beside your keyboard. Show or hide the overlay on the PC from here too.")
        case "pdf": PDFEditorScreen()
        case "convert": ConverterScreen()
        case "rename": RenameScreen()
        case "clips": ClipsScreen()
        case "tidy": TidyScreen()
        case "autopilot": AutopilotScreen()
        case "sound": SoundScreen()
        case "wifi": WiFiScreen()
        case "sensors": ReportScreen.sensors
        case "drives": DrivesScreen()
        case "ports": PortsScreen()
        case "terminal": TerminalScreen()
        case "privacy": ReportScreen(id: "privacy", title: title, help: "Which app on the \(W.mac) has the camera or mic on right now, and when others used them.")
        case "stats": StatsScreen()
        case "exposure": ReportScreen(id: "exposure", title: title, help: "What other devices, and the whole internet, can reach on the \(W.mac), and what lets them in. You can close a port your router opened from here. Blocking a program is done on the \(W.mac).")
        case "crashes": ReportScreen(id: "crashes", title: title, help: "Apps that crashed or froze, and times the whole \(W.mac) went down, with the reason in plain words.")
        default: AlertsScreen()
        }
    }
}

struct ToolsScreen: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var custom = ThemeModel.shared     // Settings › Show and hide, and the pins
    @State private var query = ""
    @State private var pinning = false
    @State private var askEmpty = false
    @State private var askSleep = false
    @State private var error: String?
    @State private var toast: String?
    /// The tool a new copy of this page starts on (the guide, and triage://go links).
    static var start: String?
    @State private var opened: ToolDef?

    /// What this computer has, and you haven't hidden.
    private var tools: [ToolDef] {
        ToolDef.all.filter { custom.shown("tool.\($0.id)") && has($0) }
    }

    /// Whether this computer can do it, hidden or not.
    private func has(_ t: ToolDef) -> Bool {
        (t.id != "game" || link.isPC && link.ops.contains("toolGame")) && (t.id != "exposure" || link.ops.contains("toolExposure")) && (t.id != "terminal" || link.ops.contains("toolTerm"))
    }

    var body: some View {
        Page("Tools", help: "Everything Triage can do on \(Computers.display(link.macName)). Things that delete go to its \(W.trash) first. Touch and hold a tool to see what it does, or to pin it.", plain: true) {
            let m = model
            Worn { s in if let own = s.tools(m) { own } else { ToolsLayout(m: m, note: m.note) } }
        }
        .navigationDestination(item: $opened) { $0.screen }
        .onAppear {
            guard let id = ToolsScreen.start else { return }
            ToolsScreen.start = nil
            if let t = ToolDef.all.first(where: { $0.id == id }), has(t) { opened = t }
            else if id == "game", !link.isPC { Task { await say("Game Stats is for a PC.") } }
            else { Task { await say("\(Computers.display(link.macName)) doesn't have that yet. Update Triage there.") } }
        }
        .skinSheet(isPresented: $pinning) { PinSheet(tools: tools, name: name) }
        .ask("Put \(Computers.display(link.macName)) to sleep?", isPresented: $askSleep) {
            Button("Sleep") { act("sleepMac", "Going to sleep") }
        } message: { Text("The phone loses its connection until the \(W.mac) wakes up.") }
        .ask("Empty the \(W.trash) on \(Computers.display(link.macName))?", isPresented: $askEmpty) {
            Button("Empty \(W.trash)", role: .destructive) { act("emptyTrash", "\(W.trash) emptied", ["confirm": "EMPTY"]); Skins.current.happened(.emptied) }
        } message: { Text("Everything in it is gone for good, including things you put there before. You can't undo this.") }
        .trouble($error)
        .overlay(alignment: .bottom) { Toast(text: toast) }
    }

    private var model: ToolsModel {
        let q = query.trimmingCharacters(in: .whitespaces), all = tools
        return ToolsModel(
            computer: Computers.display(link.macName), pulse: PulseOf<EmptyView>.read(link), query: $query,
            pinned: custom.pinned.compactMap { id in all.first { $0.id == id }.map(item) },
            groups: ToolDef.groups.map { g in ToolsModel.Shelf(name: g, items: all.filter { $0.group == g }.map(item)) }.filter { !$0.items.isEmpty },
            found: q.isEmpty ? nil : ToolDef.find(q, in: all).map(item), editPins: { pinning = true },
            note: link.canEdit ? nil : "This phone can only look. To change things from here, turn on Full control in Triage › \(W.phonePage) on the \(W.mac).")
    }
    private func item(_ t: ToolDef) -> ToolsModel.Item {
        let has = custom.pinned.contains(t.id), now = ["emptytrash", "sleep", "displayoff", "awake"].contains(t.id)
        return .init(id: t.id, title: name(t), brief: t.id == "awake" ? on(t) ? "On" : "Off" : t.brief, what: t.what, icon: t.kit, on: on(t), enabled: !now || link.canEdit, pinned: has,
                     go: { go(t) }, pin: { custom.setPinned(t.id, !has) })
    }

    private func name(_ t: ToolDef) -> String { t.id == "emptytrash" ? "Empty \(W.trash)" : t.title }
    private func on(_ t: ToolDef) -> Bool { t.id == "awake" && link.vitals?.keepAwake == true }

    /// A page, or (for a few) something it does right here.
    private func go(_ t: ToolDef) {
        switch t.id {
        case "emptytrash": if Pro.allow("Tools") { askEmpty = true }
        case "sleep": if Pro.allow("Tools") { askSleep = true }
        case "displayoff": act("sleepDisplay", "Display off")
        case "awake": awake()
        default: opened = t
        }
    }

    private func awake() {
        let on = !(link.vitals?.keepAwake ?? false)
        Task {
            do { try await link.setKeepAwake(on); await say(on ? "\(Computers.display(link.macName)) will stay awake" : "It can sleep again") }
            catch { self.error = error.localizedDescription }
        }
    }
    private func say(_ s: String) async {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        toast = s
        try? await Task.sleep(for: .seconds(2)); if toast == s { toast = nil }
    }
    private func act(_ op: String, _ done: String, _ args: [String: Any] = [:]) {
        Task {
            do { _ = try await link.call(op, args); await say(done) }
            catch { self.error = error.localizedDescription }
        }
    }
}

/// The shared arrangement of Tools: search, what's pinned, then the four groups.
struct ToolsLayout: View {
    let m: ToolsModel
    let note: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pageWidth) private var across
    private var pad: CGFloat { Skins.tokens.pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchBox("Find a tool", text: m.query).padding(.horizontal, pad)
            if let found = m.found {
                VStack(spacing: 0) {
                    if found.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.").padding(Skins.tokens.inset) }
                    ForEach(found) { t in ToolOpen(t) { GoRow(icon: t.icon, title: t.title, detail: t.what) }.modifier(Placed(first: t.id == found.first?.id, last: t.id == found.last?.id)) }
                }
                .modifier(Carded()).padding(.horizontal, pad).padding(.top, 16)
            } else {
                HStack { GroupLabel("Pinned"); Button("Edit", action: m.editPins).buttonStyle(.word) }.padding(.horizontal, pad).padding(.top, 14)
                if m.pinned.isEmpty {
                    Text("Touch and hold a tool to pin it here.").foregroundStyle(Color.quiet).padding(.horizontal, pad)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize >= .accessibility1 ? 2 : 4), spacing: 16) {
                        ForEach(m.pinned) { t in ToolOpen(t, plain: true) { Worn { $0.round(RoundLook(title: t.title, icon: t.icon, on: t.on, pinned: true)) } } }
                    }
                    .frame(maxWidth: 560).padding(.horizontal, pad).padding(.top, 4)
                }
                ForEach(m.groups) { g in
                    GroupLabel(g.name).padding(.horizontal, pad).padding(.top, 26).padding(.bottom, 10)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: typeSize >= .xxLarge ? 1 : across.columns(of: 185, 2, 3)), spacing: 2) {
                        ForEach(g.items) { t in ToolOpen(t, plain: true) { Worn { $0.toolTile(ToolTile(title: t.title, brief: t.brief, icon: t.icon, on: t.on)) } } }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8).modifier(Carded()).padding(.horizontal, pad)
                }
                if let note { Text(note).type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, pad).padding(.top, 14) }
            }
        }
    }
}
/// The look's surface behind anything.
struct Carded: ViewModifier { func body(content: Content) -> some View { let c = AnyView(content); return Worn { $0.card(c) } } }

/// A tool you can tap, or hold to read about and pin.
struct ToolOpen<L: View>: View {
    let t: ToolsModel.Item, plain: Bool
    let label: L
    init(_ t: ToolsModel.Item, plain: Bool = false, @ViewBuilder label: () -> L) { self.t = t; self.plain = plain; self.label = label() }
    var body: some View {
        Group {
            if plain { Button(action: t.go) { label }.buttonStyle(PlainPress()) } else { Button(action: t.go) { label }.buttonStyle(RowPress()) }
        }
        .disabled(!t.enabled).opacity(t.enabled ? 1 : 0.45)
        .accessibilityElement(children: .combine).accessibilityValue(t.id == "awake" ? t.on ? "On" : "Off" : "")
        .contextMenu { Section(t.what) { Button(action: t.pin) { Label(t.pinned ? "Unpin" : "Pin to the Top", systemImage: t.pinned ? "pin.slash" : "pin") } } }
    }
}

/// Pick up to four for the top.
private struct PinSheet: View {
    let tools: [ToolDef]
    let name: (ToolDef) -> String
    @ObservedObject private var custom = ThemeModel.shared
    var body: some View {
        SheetStack("Done") {
            Page("Pinned tools", pulse: false) {
                Section {
                    ForEach(tools) { t in
                        let on = custom.pinned.contains(t.id)
                        TickRow(on) { custom.setPinned(t.id, !on) } label: { HStack(spacing: 12) { Icon(t.kit).foregroundStyle(Color.phosphor); Text(name(t)) } }
                    }
                } footer: { Text("Up to four. Picking a fifth takes the oldest one off.") }
            }
        }
    }
}

// MARK: - Free Up Space (same suggestions as the computer, with the files behind each one)

struct SpaceScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var targets: [SpaceTarget] = []
    @State private var loading = true
    @State private var picks: Set<String> = []          // part paths
    @State private var confirm = false
    @State private var moved: Double?
    @State private var askEmpty = false
    @State private var undo: UndoOffer.Offer?
    @State private var error: String?
    @State private var toast: String?

    /// The safe ones first, then the ones to look through.
    private var cleanable: [SpaceTarget] { let l = targets.filter { $0.id != "trash" && $0.size > 0 }; return l.filter(\.safe) + l.filter { !$0.safe } }
    private func bytes(_ l: [SpaceTarget]) -> Double { l.flatMap(\.parts).filter { picks.contains($0.path) }.map(\.size).reduce(0, +) }
    private var pickedBytes: Double { bytes(cleanable) }
    private func picked(safe: Bool) -> Double { bytes(cleanable.filter { $0.safe == safe }) }
    private var trash: Double { targets.first { $0.id == "trash" }?.size ?? 0 }
    /// A PC deletes caches outright (apps make them again) and puts your own files in the Recycle Bin; a Mac puts it all in the Trash.
    private var how: String {
        let n = cleanable.filter { state($0) != .off }.count, they = n == 1 ? "It goes" : n == 2 ? "Both go" : "They go"
        let undoable = W.pc || !link.ops.contains("undoRun") ? "you can put things back from there" : "you can undo it"
        if !W.pc { return "\(they) to the \(W.trash), and \(undoable). The space comes back when the \(W.trash) is emptied." }
        return picked(safe: false) <= 0 ? "Deleted right away. Apps make these again when they need them."
            : "Your own files go to the \(W.trash), and \(undoable). The rest is deleted right away, and apps make it again."
    }

    var body: some View {
        let m = model
        Page("Free Up Space", sentence: headline, note: m.groups.isEmpty ? nil : "Triage ticked what's safe. The rest is your call.",
             help: "What can go from \(Computers.display(link.macName)), biggest wins first. Tap a group to see the files in it. Nothing leaves until you say so.", plain: true) {
            Worn { s in if let own = s.space(m) { own } else { SpaceLayout(m: m) } }
        } foot: {
            if m.canEdit && !picks.isEmpty { Button("Free Up \(Fmt.bytes(pickedBytes))", action: m.clear).buttonStyle(MainButton()) }
        }
        .task { await load() }
        .refreshable { await load() }
        .ask("Free up \(Fmt.bytes(pickedBytes))?", isPresented: $confirm) {
            Button("Free Up \(Fmt.bytes(pickedBytes))") { clean() }
        } message: {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(cleanable.filter { state($0) != .off }) { t in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) { Text(SpaceWords.title(t)).type(.body.weight(.semibold)).foregroundStyle(Color.ink); Text(SpaceWords.detail(t)).type(.footnote) }
                        Spacer(minLength: 8)
                        Text(Fmt.bytes(bytes([t]))).type(.body.weight(.semibold).monospacedDigit()).foregroundStyle(Color.ink)
                    }
                    Rectangle().fill(Color.stroke).frame(height: 1)
                }
                Text(how).foregroundStyle(Color.ink)
            }
        }
        .skinSheet(isPresented: Binding(get: { moved != nil }, set: { if !$0 { moved = nil } })) {
            VStack(alignment: .leading, spacing: 12) {
                Headline("\(Fmt.bytes(moved ?? 0)) is in the \(W.trash).", small: true)
                Text("The space comes back when the \(W.trash) is emptied.").foregroundStyle(Color.quiet)
                Spacer(minLength: 8)
                if let u = undo { Button("Undo") { moved = nil; Task { await UndoOffer.shared.undo(u.id, on: u.computer); await load() } }.buttonStyle(MainButton(kind: .soft)) }
                Button("Empty \(W.trash)…") { moved = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { askEmpty = true } }.buttonStyle(MainButton(kind: .danger))
                Button("Not Now") { moved = nil }.buttonStyle(MainButton(kind: undo == nil ? .soft : .main))
            }
            .padding(24).padding(.top, 8).presentationDetents([.medium, .large])
        }
        .ask("Empty the \(W.trash) on \(Computers.display(link.macName))?", isPresented: $askEmpty) {
            Button("Empty \(W.trash)", role: .destructive) { empty() }
        } message: { Text("Everything in it is gone for good, including things you put there before. You can't undo this.") }
        .trouble($error)
        .overlay(alignment: .bottom) { Toast(text: toast) }
    }

    private var headline: String {
        if loading && targets.isEmpty { return "Measuring \(Computers.display(link.macName))…" }
        let all = cleanable.map(\.size).reduce(0, +)
        return all <= 0 ? "Nothing worth clearing right now." : "You could get \(Fmt.bytes(all)) back."
    }

    private var model: SpaceModel {
        SpaceModel(computer: Computers.display(link.macName), loading: loading, groups: cleanable.map { t in
            .init(id: t.id, title: SpaceWords.title(t), detail: SpaceWords.detail(t), size: t.size, safe: t.safe, state: state(t), parts: t.parts, hidden: max(0, t.count - t.parts.count)) { toggleAll(t) }
        }, isPicked: { picks.contains($0) }, toggle: { toggle($0) }, picked: pickedBytes, total: cleanable.map(\.size).reduce(0, +), trash: trash, canEdit: link.canEdit,
           clear: { confirm = true }, empty: { askEmpty = true })
    }

    private func state(_ t: SpaceTarget) -> CheckState {
        let n = t.parts.filter { picks.contains($0.path) }.count
        return n == 0 ? .off : n == t.parts.count ? .on : .some
    }
    private func toggle(_ p: String) { if picks.contains(p) { picks.remove(p) } else { picks.insert(p) } }
    private func toggleAll(_ t: SpaceTarget) {
        let all = Set(t.parts.map(\.path))
        if all.isSubset(of: picks) { picks.subtract(all) } else { picks.formUnion(all) }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let d = try await link.call("space")
            targets = decode(d["targets"] ?? []) ?? []
            if picks.isEmpty { picks = Set(targets.filter { $0.safe && $0.id != "trash" }.flatMap(\.parts).map(\.path)) }   // safe ones start picked
        } catch { self.error = error.localizedDescription }
    }

    private func empty() {
        Task {
            do {
                _ = try await link.call("emptyTrash", ["confirm": "EMPTY"])
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                Skins.current.happened(.emptied)
                UndoOffer.shared.offer = nil
                toast = "\(W.trash) emptied"
                try? await Task.sleep(for: .seconds(2)); toast = nil
                await load()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func clean() {
        Task {
            do {
                let d = try await link.call("clean", ["paths": Array(picks)])
                let size = d["freed"] as? Double ?? Double(d["freed"] as? Int ?? 0)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                Skins.current.happened(.cleared(bytes: size))
                // a PC says how much is only in its Recycle Bin (an older one doesn't: your own files, then)
                let binned = !W.pc ? size : d["binned"] as? Double ?? (d["binned"] as? Int).map(Double.init) ?? min(size, picked(safe: false))
                picks = []
                // it isn't free until the Trash is emptied, so say that, and offer it. (A PC deletes caches outright: those are free now.)
                if binned > 1 {
                    undo = (d["undo"] as? String).map { .init(id: $0, title: d["undoTitle"] as? String ?? "", computer: link.macName) }
                    moved = binned
                } else {
                    toast = "\(Fmt.bytes(size)) freed on \(Computers.display(link.macName))"
                    Task { try? await Task.sleep(for: .seconds(3)); toast = nil }
                }
                await load()
            } catch { self.error = error.localizedDescription }
        }
    }
}

/// The shared arrangement of Free Up Space: a strip sized by gigabytes, then each group with its files.
struct SpaceLayout: View {
    let m: SpaceModel
    @State private var open: Set<String> = []
    @Environment(\.dynamicTypeSize) private var type
    private var pad: CGFloat { Skins.tokens.pad }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if m.loading && m.groups.isEmpty { Waiting("This takes a moment on a full disk.").padding(.horizontal, pad) }
            if !m.groups.isEmpty {
                strip.padding(.horizontal, pad)
                VStack(spacing: 0) { ForEach(m.groups) { g in row(g).modifier(Placed(first: g.id == m.groups.first?.id, last: g.id == m.groups.last?.id)) } }.modifier(Carded()).padding(.horizontal, pad)
            }
            if m.trash > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        Icon("trash").type(.title3.weight(.regular)).foregroundStyle(Color.quiet)
                        VStack(alignment: .leading, spacing: 1) { Text("In the \(W.trash)").type(.body.weight(.semibold)); Text("Emptying it can't be undone").type(.footnote).foregroundStyle(Color.quiet) }
                        Spacer(minLength: 4)
                        Text(Fmt.bytes(m.trash)).type(.body.weight(.semibold).monospacedDigit())
                    }
                    if m.canEdit { Button("Empty \(W.trash)…", role: .destructive, action: m.empty).buttonStyle(.word) }
                }
                .padding(Skins.tokens.inset).modifier(Carded()).padding(.horizontal, pad)
            }
        }
    }

    /// One piece for each group, wide by its size. What's ticked is filled.
    private var strip: some View {
        Worn { $0.shares(m.groups.map { Share(id: $0.id, part: $0.size / max(m.total, 1), state: $0.state) }) }
            .animation(.easeOut(duration: 0.2), value: m.picked).accessibilityHidden(true)
    }

    private func row(_ g: SpaceModel.Group) -> some View {
        let shown = open.contains(g.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Button(action: g.toggle) { Worn { $0.check(g.state, enabled: true) }.padding(10).contentShape(Rectangle()) }.buttonStyle(PlainPress()).padding(-10)
                    .accessibilityLabel(g.title).accessibilityValue(g.state == .on ? "Ticked" : g.state == .some ? "Some ticked" : "Not ticked")
                Button { withAnimation(.easeOut(duration: 0.2)) { if shown { open.remove(g.id) } else { open.insert(g.id) } } } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(g.title).type(.body.weight(.semibold))
                            Text(g.detail).type(.footnote).foregroundStyle(Color.quiet)
                            Text(g.safe ? "Safe to clear" : "Your call").type(.footnote).foregroundStyle(Color.quiet)
                            // the biggest text needs the row's whole width for its words
                            if type >= .accessibility1 { Text(Fmt.bytes(g.size)).type(.body.weight(.semibold).monospacedDigit()) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if type < .accessibility1 { Text(Fmt.bytes(g.size)).type(.body.weight(.semibold).monospacedDigit()) }
                        Icon("down").type(.footnote).foregroundStyle(Color.quiet).rotationEffect(.degrees(shown ? 180 : 0))
                    }
                }
                .buttonStyle(RowPress()).accessibilityHint(shown ? "Hides its files" : "Shows its files")
            }
            if shown {
                ForEach(g.parts) { p in
                    TickRow(m.isPicked(p.path)) { m.toggle(p.path) } label: {
                        HStack { Text(p.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4); Text(Fmt.bytes(p.size)).monospacedDigit().foregroundStyle(Color.quiet) }.type(.subheadline)
                    }
                    .padding(.leading, 6).frame(minHeight: 40)
                }
                if g.hidden > 0 { Text("And \(g.hidden) smaller things").type(.footnote).foregroundStyle(Color.quiet).padding(.leading, 6) }
            }
        }
    }
}

/// The usual suggestions in words anyone knows; anything new from the computer shows as it comes.
enum SpaceWords {
    private static let known: [String: (String, String)] = [
        "derived": ("Leftovers from Xcode", "A coding app. It makes these again when it needs them."),
        "simcache": ("iPhone simulator leftovers", "From a coding app. Made again when needed."),
        "npm": ("Leftovers from coding tools", "Downloaded again when needed."),
        "brew": ("Homebrew downloads", "Old installers it no longer needs."),
        "pip": ("Leftovers from Python", "A coding tool. Downloaded again when needed."),
        "logs": ("App logs", "Notes apps write and rarely read."),
        "olddl": ("Old downloads", "In Downloads for more than 90 days."),
        "bigdl": ("Big recent downloads", "Over 500 MB, from the last 90 days."),
    ]
    static func title(_ t: SpaceTarget) -> String { known[t.id]?.0 ?? t.title }
    static func detail(_ t: SpaceTarget) -> String { known[t.id]?.1 ?? t.detail }
}

// MARK: - Clipboard (the Mac's history, both directions)

struct ClipsScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var clips: [Clip] = []
    @State private var toast: String?
    @State private var error: String?

    var body: some View {
        Page("Clipboard", help: "What was copied on \(Computers.display(link.macName)), newest first. Tap one to copy it to this phone.") {
            Section {
                Button { sendPhoneClipboard() } label: { GoRow(icon: "send", title: "Send this phone's clipboard to \(link.macName)", arrow: false) }.buttonStyle(.rowPress)
                    .disabled(!link.canEdit)
            }
            Section {
                if clips.isEmpty {
                    if link.canEdit { EmptyNote("clips", "Nothing copied yet") }
                    else { Text("This phone can only look, and copied text can hold secrets, so it isn't shown. Turn on Full control in Triage › \(W.phonePage) on the \(W.mac).").foregroundStyle(Color.quiet) }
                }
                ForEach(clips) { c in
                    Button {
                        Pasteboard.copyLocal(c.text)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        flash("Copied to this phone")
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.text).lineLimit(3).multilineTextAlignment(.leading)
                            Text([c.source, Fmt.date(c.date)].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")).type(.footnote).foregroundStyle(Color.quiet)
                        }
                    }
                    .buttonStyle(.rowPress)
                }
            } header: { Text("Copied on \(link.macName)") }
        }
        .task { await load() }
        .refreshable { await load() }
        .overlay(alignment: .bottom) { Toast(text: toast) }
        .trouble($error)
    }

    private func load() async {
        guard link.canEdit else { return }
        do { clips = decode(try await link.call("clips")["clips"] ?? []) ?? [] } catch { self.error = error.localizedDescription }
    }

    private func flash(_ s: String) {
        toast = s
        Task { try? await Task.sleep(for: .seconds(1.8)); if toast == s { toast = nil } }
    }

    private func sendPhoneClipboard() {
        guard let s = UIPasteboard.general.string, !s.isEmpty else { flash("The iPhone clipboard is empty"); return }
        Task {
            do { _ = try await link.call("setClipboard", ["text": s]); flash("On \(link.macName)'s clipboard"); await load() }
            catch { self.error = error.localizedDescription }
        }
    }
}
