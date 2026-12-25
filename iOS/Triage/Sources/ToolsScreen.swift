import SwiftUI
import UIKit

// MARK: - Every tool, in one list
//
// Each has a name that never changes (`id`, the same as Android's), so hiding or pinning one survives a new title.

struct ToolDef: Identifiable, Equatable {
    let id: String, title: String, symbol: String, group: String
    /// Words people might type for it that aren't in its title.
    var also: String = ""
    /// Under its name, in a few words.
    var brief: String { ToolDef.brief[id] ?? "" }
    /// What it's for, in one line.
    var what: String { ToolDef.what[id] ?? "" }

    static let groups = ["Make room", "Speed up", "Files and PDFs", "This computer"]

    static let brief: [String: String] = [
        "space": "Remove what's safe",
        "diskmap": "What's the biggest",
        "dupes": "Same file twice",
        "forgotten": "Big and unopened",
        "uninstall": "Remove whole apps",
        "browsers": "Cache and cookies",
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
        "privacy": "What's watching",
        "crashes": "What went wrong",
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
        "privacy": "Which app is watching or listening",
        "crashes": "What crashed, when, and why",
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
        .init(id: "apps", title: "Running Apps", symbol: "square.stack.3d.up", group: "Speed up", also: "quit slow cpu memory processor task manager"),
        .init(id: "startup", title: "Startup Items", symbol: "power", group: "Speed up", also: "login boot open at start"),
        .init(id: "network", title: "Network by App", symbol: "arrow.up.arrow.down", group: "Speed up", also: "internet slow upload download"),
        .init(id: "heart", title: "Heart Monitor", symbol: "waveform.path.ecg", group: "Speed up", also: "pulse bpm busy"),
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
        .init(id: "privacy", title: "Camera and Mic", symbol: "video", group: "This computer", also: "privacy spying recording"),
        .init(id: "crashes", title: "Crash History", symbol: "exclamationmark.triangle", group: "This computer", also: "froze error quit"),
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
        case "sensors": ReportScreen(id: "sensors", title: title, help: "How hot the \(W.mac) is, how fast its fans spin, and how hard the graphics chip is working and for which app. Updated every 2 seconds.")
        case "drives": DrivesScreen()
        case "ports": PortsScreen()
        case "privacy": ReportScreen(id: "privacy", title: title, help: "Which app on the \(W.mac) has the camera or mic on right now, and when others used them.")
        case "crashes": ReportScreen(id: "crashes", title: title, help: "Apps that crashed or froze, and times the whole \(W.mac) went down, with the reason in plain words.")
        default: AlertsScreen()
        }
    }
}

struct ToolsScreen: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var custom = ThemeModel.shared     // Settings › Show and hide, and the pins
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var hsc
    @State private var query = ""
    @State private var pinning = false
    @State private var askEmpty = false
    @State private var reallyEmpty = false
    @State private var askSleep = false
    @State private var error: String?
    @State private var toast: String?

    /// What this computer has, and you haven't hidden.
    private var tools: [ToolDef] {
        ToolDef.all.filter { t in custom.shown("tool.\(t.id)") && (t.id != "game" || link.isPC && link.ops.contains("toolGame")) }
    }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .leading), count: typeSize >= .accessibility1 ? 1 : hsc == .regular ? 3 : 2)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline("Tools").padding(.top, 6)
                search.padding(.top, 14)
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    let pins = custom.pinned.compactMap { id in tools.first { $0.id == id } }
                    HStack {
                        GroupLabel("Pinned")
                        Button("Edit") { pinning = true }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                    .padding(.top, 14)
                    if pins.isEmpty {
                        Text("Touch and hold a tool to pin it here.").font(.subheadline).foregroundStyle(Color.quiet)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize >= .accessibility1 ? 2 : 4), spacing: 16) {
                            ForEach(pins) { t in open(t) { RoundAction(title: name(t), symbol: t.symbol, square: true) } }
                        }
                        .frame(maxWidth: 560).padding(.top, 2)
                    }
                    ForEach(ToolDef.groups, id: \.self) { g in
                        let list = tools.filter { $0.group == g }
                        if !list.isEmpty {
                            GroupLabel(g).padding(.top, 28).padding(.bottom, 10)
                            card(list)
                        }
                    }
                    if !link.canEdit {
                        Text("This phone can only look. To change things from here, turn on Full control in Triage › \(W.phonePage) on the \(W.mac).")
                            .font(.footnote).foregroundStyle(Color.quiet).padding(.top, 14)
                    }
                } else {
                    let found = ToolDef.find(query, in: tools)
                    if found.isEmpty { Text("No tool called that. Try what you want to do, like “sign” or “slow”.").foregroundStyle(Color.quiet).padding(.top, 24) }
                    else { list(found).padding(.top, 18) }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.immediately)
        .themeBackdrop()
        .navigationTitle("Tools")
        .toolbarTitleDisplayMode(.inline)
        .tabTop("Everything Triage can do on \(Computers.display(link.macName)). Things that delete go to its \(W.trash) first. Touch and hold a tool to see what it does, or to pin it.")
        .sheet(isPresented: $pinning) { PinSheet(tools: tools, name: name) }
        .confirmationDialog("Put \(Computers.display(link.macName)) to sleep?", isPresented: $askSleep, titleVisibility: .visible) {
            Button("Sleep") { act("sleepMac", "Going to sleep") }
        } message: { Text("The phone loses its connection until the \(W.mac) wakes up.") }
        // two steps on purpose: emptying the Trash can't be undone
        .confirmationDialog("Empty the \(W.trash) on \(Computers.display(link.macName))?", isPresented: $askEmpty, titleVisibility: .visible) {
            Button("Continue", role: .destructive) { reallyEmpty = true }
        } message: { Text("Everything in it is deleted for good.") }
        .alert("This can't be undone", isPresented: $reallyEmpty) {
            Button("Empty \(W.trash)", role: .destructive) { act("emptyTrash", "\(W.trash) emptied", ["confirm": "EMPTY"]) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Files in the \(W.trash) on \(Computers.display(link.macName)) will be permanently deleted.") }
        .alert("Couldn't do that", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .overlay(alignment: .bottom) { Toast(text: toast) }
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.quiet).accessibilityHidden(true)
            TextField("Search tools", text: $query, prompt: Text("Search tools").foregroundStyle(Color.quiet)).autocorrectionDisabled().submitLabel(.done)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quiet).frame(width: 44, height: 44) }
                    .accessibilityLabel("Clear").padding(.trailing, -12)
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 46)
        .modifier(ThemedCard())
    }

    private func card(_ list: [ToolDef]) -> some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(list) { t in
                open(t) {
                    HStack(spacing: 10) {
                        Image(systemName: t.symbol).font(.body.weight(.medium)).foregroundStyle(Color.phosphor).frame(width: 26)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name(t)).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Text(t.id == "awake" ? on(t) ? "On" : "Off" : t.brief).font(.caption).foregroundStyle(on(t) ? Color.phosphor : Color.quiet).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .contentShape(Rectangle())
                }
            }
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
        .modifier(ThemedCard())
    }

    /// Search results, with what each one is for.
    private func list(_ found: [ToolDef]) -> some View {
        VStack(spacing: 0) {
            ForEach(found) { t in
                open(t) {
                    HStack(spacing: 14) {
                        Image(systemName: t.symbol).font(.body.weight(.medium)).foregroundStyle(Color.phosphor).frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name(t)).fontWeight(.medium)
                            Text(t.what).font(.subheadline).foregroundStyle(Color.quiet).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
                }
                if t != found.last { Divider() }
            }
        }
        .padding(.horizontal, 14)
        .modifier(ThemedCard())
    }

    private func name(_ t: ToolDef) -> String { t.id == "emptytrash" ? "Empty \(W.trash)" : t.title }
    private func on(_ t: ToolDef) -> Bool { t.id == "awake" && link.vitals?.keepAwake == true }

    /// A page, or (for the last few) something it does right here.
    @ViewBuilder private func open<L: View>(_ t: ToolDef, @ViewBuilder _ label: () -> L) -> some View {
        Group {
            switch t.id {
            case "emptytrash": Button { if Pro.allow("Tools") { askEmpty = true } } label: { label() }.disabled(!link.canEdit)
            case "sleep": Button { if Pro.allow("Tools") { askSleep = true } } label: { label() }.disabled(!link.canEdit)
            case "displayoff": Button { act("sleepDisplay", "Display off") } label: { label() }.disabled(!link.canEdit)
            case "awake": Button { awake() } label: { label() }.disabled(!link.canEdit).accessibilityValue(on(t) ? "On" : "Off")
            default: NavigationLink { t.screen } label: { label() }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            let has = custom.pinned.contains(t.id)
            Section(t.what) { Button { custom.setPinned(t.id, !has) } label: { Label(has ? "Unpin" : "Pin to the Top", systemImage: has ? "pin.slash" : "pin") } }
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

/// Pick up to four for the top.
private struct PinSheet: View {
    let tools: [ToolDef]
    let name: (ToolDef) -> String
    @ObservedObject private var custom = ThemeModel.shared
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        ForEach(tools) { t in
                            let on = custom.pinned.contains(t.id)
                            Button { custom.setPinned(t.id, !on) } label: {
                                HStack {
                                    Label { Text(name(t)).foregroundStyle(Color.primary) } icon: { Image(systemName: t.symbol).foregroundStyle(Color.phosphor) }
                                    Spacer()
                                    if on { Image(systemName: "checkmark").foregroundStyle(Color.phosphor) }
                                }
                            }
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    } footer: { Text("Up to four. Picking a fifth takes the oldest one off.").head() }
                }
                .listRowBackground(Color.glass700)
            }
            .scrollContentBackground(.hidden).themeBackdrop()
            .navigationTitle("Pinned tools").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct Toast: View {
    let text: String?
    var body: some View {
        Group {
            if let text {
                Text(text).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: text)
    }
}

// MARK: - Free Up Space (same suggestions as the Mac, with the files behind each one)

struct SpaceScreen: View {
    @EnvironmentObject var link: MacLink
    @State private var targets: [SpaceTarget] = []
    @State private var loading = true
    @State private var open: Set<String> = []
    @State private var picks: Set<String> = []          // part paths
    @State private var confirm = false
    @State private var moved: Double?
    @State private var askEmpty = false
    @State private var undo: UndoOffer.Offer?
    @State private var error: String?
    @State private var toast: String?

    /// The safe ones first, then the ones to look through.
    private var cleanable: [SpaceTarget] { let l = targets.filter { $0.id != "trash" && $0.size > 0 }; return l.filter(\.safe) + l.filter { !$0.safe } }
    private var pickedBytes: Double { cleanable.flatMap(\.parts).filter { picks.contains($0.path) }.map(\.size).reduce(0, +) }
    private func picked(safe: Bool) -> Double { cleanable.filter { $0.safe == safe }.flatMap(\.parts).filter { picks.contains($0.path) }.map(\.size).reduce(0, +) }
    /// A PC deletes caches outright (apps make them again) and puts your own files in the Recycle Bin; a Mac puts it all in the Trash.
    private var how: String {
        if !W.pc { return "It stays in the \(W.trash) until you empty it." }
        return picked(safe: false) <= 0 ? "Deleted right away. Apps make these again when they need them."
            : "Your own files go to the \(W.trash). The rest is deleted, and apps make it again."
    }

    var body: some View {
        List {
            Group {
                if !cleanable.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.bytes(cleanable.filter(\.safe).map(\.size).reduce(0, +))).font(.largeTitle.weight(.bold))
                        Text("you can safely remove on \(Computers.display(link.macName))").foregroundStyle(Color.quiet)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16)).listRowBackground(Color.clear)
                }
                if !loading && cleanable.isEmpty { Text("Nothing worth clearing right now.").foregroundStyle(Color.quiet) }
                if loading { HStack { ProgressView(); Text("Measuring \(link.macName)…").foregroundStyle(Color.quiet) } }
                ForEach(cleanable) { t in
                    Section {
                        DisclosureGroup(isExpanded: Binding(get: { open.contains(t.id) }, set: { if $0 { open.insert(t.id) } else { open.remove(t.id) } })) {
                            ForEach(t.parts) { p in
                                Button { toggle(p.path) } label: {
                                    HStack {
                                        Image(systemName: picks.contains(p.path) ? "checkmark.circle.fill" : "circle").foregroundStyle(picks.contains(p.path) ? Color.phosphor : Color.quiet)
                                        Text(p.name).lineLimit(1)
                                        Spacer()
                                        Text(Fmt.bytes(p.size)).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                            if t.count > t.parts.count { Text("+ \(t.count - t.parts.count) smaller items").font(.caption).foregroundStyle(Color.quiet) }
                        } label: {
                            HStack(spacing: 12) {
                                Button { toggleAll(t) } label: {
                                    Image(systemName: state(t)).font(.title3).foregroundStyle(state(t) == "circle" ? Color.quiet : Color.phosphor)
                                }
                                .buttonStyle(.plain)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(SpaceWords.title(t)).font(.subheadline.weight(.semibold))
                                    Text(SpaceWords.detail(t)).font(.footnote).foregroundStyle(Color.quiet).lineLimit(2)
                                }
                                Spacer()
                                Text(Fmt.bytes(t.size)).font(.subheadline.monospacedDigit().weight(.semibold))
                            }
                        }
                    } header: { if t.id == cleanable.first(where: { !$0.safe })?.id { Text("Check these first").head() } }
                }
                if let trash = targets.first(where: { $0.id == "trash" }), trash.size > 0 {
                    Section {
                        HStack {
                            Label("In the \(W.trash)", systemImage: "trash")
                            Spacer()
                            Text(Fmt.bytes(trash.size)).monospacedDigit().foregroundStyle(Color.quiet)
                        }
                        if link.canEdit { Button("Empty \(W.trash)…", role: .destructive) { askEmpty = true } }
                    } footer: { Text("This space comes back when the \(W.trash) is emptied.").head() }
                }
            }
            .listRowBackground(Color.glass700)      // the theme's card, not iOS gray
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackdrop()
        .listSectionSpacing(12)
        .navigationTitle("Free Up Space")
        .whose(Computers.display(link.macName))
        .safeAreaInset(edge: .bottom) {
            if link.canEdit && !picks.isEmpty {
                VStack(spacing: 6) {
                    Button(W.pc ? "Clear \(Fmt.bytes(pickedBytes))" : "Move \(Fmt.bytes(pickedBytes)) to the \(W.trash)") { confirm = true }
                    Text(how).multilineTextAlignment(.center).font(.subheadline).foregroundStyle(Color.quiet)
                }
                .buttonStyle(MainButton())
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background { ThemeBackdrop().ignoresSafeArea() }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(W.pc ? "Clear \(picks.count) items (\(Fmt.bytes(pickedBytes))) on \(Computers.display(link.macName))?" : "Move \(picks.count) items (\(Fmt.bytes(pickedBytes))) to the \(W.trash) on \(Computers.display(link.macName))?", isPresented: $confirm, titleVisibility: .visible) {
            Button(W.pc ? "Clear" : "Move to \(W.trash)", role: .destructive) { clean() }
        } message: { Text(W.pc ? how : W.putBack) }
        .sheet(isPresented: Binding(get: { moved != nil }, set: { if !$0 { moved = nil } })) {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "trash").font(.system(size: 40, weight: .light)).foregroundStyle(Color.phosphor).accessibilityHidden(true)
                Text("\(Fmt.bytes(moved ?? 0)) is in the \(W.trash)").font(.title2.weight(.bold)).multilineTextAlignment(.center)
                Text("Empty the \(W.trash) to get the space back.").foregroundStyle(Color.quiet).multilineTextAlignment(.center)
                Spacer()
                Button("Empty \(W.trash)…") { moved = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { askEmpty = true } }.buttonStyle(MainButton(kind: .danger))
                Button("Not Now") { moved = nil }.buttonStyle(MainButton(kind: .soft))
                if let u = undo { Button("Undo") { moved = nil; Task { await UndoOffer.shared.undo(u.id, on: u.computer); await load() } }.font(.body.weight(.semibold)).frame(minHeight: 44) }
            }
            .padding(24).themeBackdrop().presentationDetents([.medium, .large])
        }
        .alert("Empty the \(W.trash) on \(Computers.display(link.macName))?", isPresented: $askEmpty) {
            Button("Empty \(W.trash)", role: .destructive) { empty() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Everything in it is deleted for good, including things you put there before. This can't be undone.") }
        .alert("Couldn't do that", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .overlay(alignment: .bottom) { Toast(text: toast) }
    }

    private func state(_ t: SpaceTarget) -> String {
        let n = t.parts.filter { picks.contains($0.path) }.count
        return n == 0 ? "circle" : n == t.parts.count ? "checkmark.circle.fill" : "minus.circle.fill"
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
        List {
            Group {
                Section {
                    Button { sendPhoneClipboard() } label: { Label("Send iPhone clipboard to \(link.macName)", systemImage: "iphone.and.arrow.forward") }
                        .disabled(!link.canEdit)
                }
                Section(header: Text("\(link.macName)'s clipboard history").head()) {
                    if clips.isEmpty { Text(link.canEdit ? "Nothing copied yet." : "This phone can only look, and copied text can hold secrets, so it isn't shown. Turn on Full control in Triage › \(W.phonePage) on the \(W.mac).").foregroundStyle(Color.quiet) }
                    ForEach(clips) { c in
                        Button {
                            Pasteboard.copyLocal(c.text)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            flash("Copied to iPhone")
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.text).lineLimit(3).foregroundStyle(Color.primary)
                                Text([c.source, Fmt.date(c.date)].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(Color.quiet)
                            }
                        }
                    }
                }
            }
            .listRowBackground(Color.glass700)      // the theme's card, not iOS gray
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .themeBackdrop()
        .navigationTitle("Clipboard")
        .whose(Computers.display(link.macName))
        .task { await load() }
        .refreshable { await load() }
        .overlay(alignment: .bottom) { Toast(text: toast) }
        .alert("Couldn't do that", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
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
