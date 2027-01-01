import SwiftUI
import AppKit
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        if AppBundler.relaunchAsBundleIfNeeded() { exit(0) }
        RenameMigration.run()
        CrashReports.shared.onAsk = { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Self.askAboutCrash() } }
        CrashReports.shared.start()   // opt-in; does nothing in builds without a report address
        _ = License.shared            // trial clock and key, before any gate asks
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // Dock icon when run straight from Xcode (build.sh bakes it into the .app instead).
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") == nil {
            let icon = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().appendingPathComponent("Resources/AppIcon-1024.png")
            if let img = NSImage(contentsOf: icon) { NSApp.applicationIconImage = img }
        }
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--open-pdf"), i + 1 < args.count { Self.openInEditor(URL(fileURLWithPath: args[i + 1])) }
        HotKey.shared.action = { GlobalSearch.shared.toggle() }
        HotKey.shared.register()
        ThemeStore.shared.wear()
        Tally.start()                 // before anything it counts (Tools › Your Stats)
        RuleStore.shared.start()
        ClipboardStore.shared.start()
        PrivacyWatch.shared.start()   // who has the camera or mic on (Tools › Camera and Mic)
        RemoteServer.shared.start()   // iPhone companion (off until turned on in Settings)
        LidAwake.shared.start()       // Settings › Advanced › Stay reachable with the lid closed
        AIAlerts.shared.start()       // `triage notify …` from AI agents → the iPhone
        AgentGuard.shared.tell = { t, w in DispatchQueue.main.async { HealthLog.shared.notify(title: t, body: w); Webhooks.shared.tell("agent", t, w); AIAlerts.shared.guardAlert(t, w) } }
        AgentGuard.shared.start()     // what AI agents may do here (Tools › Agent Guard)
        Updater.shared.start()        // new code on GitHub → build, install, reopen
        TrashKeeper.start()           // empties Triage's own clears from the Trash when they're due
        // ⌘⇧2: grab text from anywhere on screen · ⌥⇧V: clipboard history
        HotKey.shared.register(id: 2, keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey)) {
            if Pro.allow("Grab text from the screen", page: "clipboard") { ClipboardStore.shared.captureScreenText() }
        }
        HotKey.shared.register(id: 3, keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey | shiftKey)) {
            if Pro.allow("Clipboard history", page: "clipboard") { ClipboardPanel.shared.toggle() }
        }
    }

    /// Finder "Open With → Triage", or launched with --open-pdf <path>. A triage://license link (from the receipt
    /// email's activation page) unlocks Pro instead.
    func application(_ app: NSApplication, open urls: [URL]) {
        for u in urls {
            if let key = LicenseLink.key(from: u) { License.shared.openLink(key) }
            else if u.isFileURL { Self.openInEditor(u) }
            else if let id = Guide.asked(u) { Self.openGuide(id) }
            else { NSApp.activate(ignoringOtherApps: true) }      // another triage:// link: just come forward
        }
    }

    /// triage://go/exposure: that page. One we don't know, or one with no page here: the guide, so you're never nowhere.
    static func openGuide(_ id: String) {
        SearchCommands.go("guide:" + id)
        if !NSApp.windows.contains(where: { $0.identifier?.rawValue.contains("main") == true && $0.isVisible }) { OpenSettings.openMainWindow?() }
    }

    /// The launch after a crash: one question, and the report goes only on Send.
    private static func askAboutCrash() {
        guard CrashReports.shared.asking else { return }
        let a = NSAlert()
        a.messageText = CrashReports.askTitle
        a.informativeText = CrashReports.askText + "\n\nChange this any time in Settings › Advanced."
        a.addButton(withTitle: "Send Report")
        a.addButton(withTitle: "Don't Send")
        NSApp.activate(ignoringOtherApps: true)
        CrashReports.shared.answer(send: a.runModal() == .alertFirstButtonReturn)
    }

    static func openInEditor(_ u: URL) {
        let ext = u.pathExtension.lowercased()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if ext == "pdf" { PDFEditorModel.shared.open(u) } else { PDFEditorModel.shared.openImage(u) }
            NotificationCenter.default.post(name: .vitalOSShowPDF, object: nil)
        }
    }

    // Closing the window keeps Triage alive in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct TriageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var monitor = SystemMonitor.shared
    @StateObject private var model = AppModel()
    @StateObject private var undo = UndoCenter.shared

    private static func fnKey(_ code: Int) -> KeyEquivalent {
        KeyEquivalent(Character(UnicodeScalar(UInt32(code)) ?? " "))
    }

    var body: some Scene {
        Window("Triage", id: "main") {
            RootView()
                .environmentObject(monitor)
                .environmentObject(model)
                .environmentObject(undo)
                .frame(minWidth: 900, minHeight: 600)
                .themed()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 736)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Search…") { model.searchFocus += 1 }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Search From Anywhere (⌥Space)") { GlobalSearch.shared.show() }
                Button("New Folder") { model.route = model.isInBrowser ? model.route : .files; model.newFolder() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button(model.panes.count > 1 ? "Close Second Folder" : "Show Two Folders") {
                    if !model.isInBrowser { model.route = .files }
                    model.toggleSplit()
                }
                .keyboardShortcut("d", modifiers: .command)
                Button("Copy to Other Folder") { model.transfer(Array(model.active.selection), move: false) }
                    .keyboardShortcut(Self.fnKey(NSF5FunctionKey), modifiers: [])
                Button("Move to Other Folder") { model.transfer(Array(model.active.selection), move: true) }
                    .keyboardShortcut(Self.fnKey(NSF6FunctionKey), modifiers: [])
                Divider()
                Button("Open in Terminal") { FileOps.openTerminal(at: model.active.url) }
                    .keyboardShortcut("t", modifiers: [.command, .option, .shift])
            }
            // Typing undoes typing. Anywhere else, Command+Z puts back the last thing Triage moved. (macOS's own Undo stays gray when nothing has the keyboard.)
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") {
                    if let u = (NSApp.keyWindow?.firstResponder as? NSText)?.undoManager, u.canUndo { u.undo() } else { undo.undoLast() }
                }
                .keyboardShortcut("z", modifiers: .command)
                Button("Redo") { _ = NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
            // ⌘, opens Settings as a page of this window
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { OpenSettings.section(nil) }.keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .help) {
                Button("How to Use Triage") { model.showHelp = true }
                    .keyboardShortcut("/", modifiers: [.command, .shift])
                Button("Extras & Permissions…") { model.showPermissions = true }
                Button("Quick Tour") { model.startTour(.quick) }
                Button("What's New") { model.startTour(.new) }
                Button("In-Depth Tour") { model.startTour(.deep) }
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { EditUndo.undo() }.keyboardShortcut("z", modifiers: .command)
                Button("Redo") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(before: .sidebar) {
                Button("Back") { model.goBack() }.keyboardShortcut("[", modifiers: .command)
                Button("Forward") { model.goForward() }.keyboardShortcut("]", modifiers: .command)
                Divider()
            }
            CommandGroup(after: .sidebar) {
                ForEach(Array(Nav.all.enumerated()), id: \.element.id) { i, n in      // Command+1 to 7, in the sidebar's order
                    Button(n.title) { model.route = n.route }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                }
                Divider()
                Button("Show Hidden Files") { model.active.showHidden.toggle() }
                    .keyboardShortcut(".", modifiers: [.command, .shift])
            }
        }


        MenuBarExtra {
            PanelRoot()
                .environmentObject(monitor)
                .environmentObject(model)
                .themedPanel()
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var license = License.shared
    @ObservedObject private var needs = Needs.shared

    /// Pages opened from Smart Search actions.
    private func go(_ p: String) {
        UserDefaults.standard.removeObject(forKey: "pending.route")
        switch p {
        case "home": model.route = .home
        case "heart": model.route = .heart
        case "apps": model.route = .apps
        case "hardware": model.route = .hardware
        case "files": model.route = .files
        case "utilities": model.route = .utilities
        case "clean": model.route = .clean
        case "tidy": model.route = .tidy
        case "settings": model.route = .settings
        default:
            if p.hasPrefix("guide:") {      // triage://go/…
                if let e = Guide.named(String(p.dropFirst(6))), e.opens { model.showHelp = false; Guide.go(e, model) } else { model.showHelp = true }
            } else if let t = ToolID(rawValue: p) { model.route = .tool(t) }
        }
    }

    /// The page, with the undo message and the tour over it. The skin puts the window around it.
    private var page: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    // a sidebar favorite dropped anywhere off the sidebar comes off the favorites
                    .dropDestination(for: String.self) { items, _ in
                        let gone = items.compactMap(FavoriteDrag.favorite(from:))
                        gone.forEach(Favorites.remove)
                        return !gone.isEmpty
                    }
                NewsCard().animation(.easeOut(duration: 0.2), value: model.news)
                TourOverlay()
                    .animation(.easeOut(duration: 0.2), value: model.tourIndex)
                    .animation(.easeOut(duration: 0.2), value: model.tourActive)
                if let t = undo.toast, !(model.isInBrowser && PhoneFiles.shared.showing == nil) {   // Files says it in its own bottom line
                    ToastView(toast: t, center: undo).padding(.bottom, 16).transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: undo.toast?.id)
            .environment(\.narrow, geo.size.width <= 860)
        }
    }

    var body: some View {
        Skins.current.shell(ShellParts(page: AnyView(page)))
        .sheet(isPresented: Binding(get: { !model.pendingTrash.isEmpty }, set: { if !$0 { model.pendingTrash = [] } })) {
            TrashReview().environmentObject(model).themedPanel()
        }
        .sheet(item: $needs.reviewing) { a in AskSheet(ask: a) { needs.reviewing = nil; needs.refresh(monitor) }.themedPanel() }
        .sheet(item: $license.asking) { ProAskSheet(ask: $0).themedPanel() }
        .sheet(isPresented: $model.showHelp) {
            HelpCenter().environmentObject(model).themedPanel()
        }
        .sheet(isPresented: $model.showPermissions) {
            PermissionsView().themedPanel()
        }
        .sheet(isPresented: $model.showAISetup) {
            AISetupSheet().themedPanel()
        }
        .task {
            // Value first: no permission wall. Home and the live heart need nothing; each extra is asked for
            // the first time its feature opens.
            UserDefaults.standard.set(true, forKey: "perm.onboarded")
            if !UserDefaults.standard.bool(forKey: "tour.seen") {
                try? await Task.sleep(nanoseconds: 800_000_000)
                model.startTour(.quick)
            } else {
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                if !model.tourActive, !model.showHelp { model.news = Guide.new(since: Guide.seen) }
            }
        }
        .onChange(of: model.route) { _, r in
            if case .place(let u)? = r { model.active.go(u) }
        }
        .onAppear { NavInput.install(model) }
        .onReceive(NotificationCenter.default.publisher(for: .vitalOSShowPDF)) { _ in model.route = .tool(.pdf) }
        .onReceive(NotificationCenter.default.publisher(for: .vitalOSGo)) { n in if let p = n.object as? String { go(p) } }
        .onAppear { if let p = UserDefaults.standard.string(forKey: "pending.route") { go(p) } }
        .onChange(of: model.showSearch) { _, show in
            guard show else { return }
            model.showSearch = false
            model.searchFocus += 1
        }
        .onAppear {
            let m = model
            let openHere: (URL) -> Void = { url in
                let isFolder = FS.isFolder(url)
                m.route = .files
                m.active.go(isFolder ? url : url.deletingLastPathComponent())
                if !isFolder { m.active.selection = [url] }
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first { $0.identifier?.rawValue == "main" || $0.title == "Triage" }?.makeKeyAndOrderFront(nil)
            }
            GlobalSearch.shared.engine.onOpenInTriage = openHere
            model.search.onOpenInTriage = openHere
        }
    }

    @ViewBuilder private var detail: some View {
        if let own = Skins.current.page(model.route ?? .home) { own } else { shared }
    }

    @ViewBuilder private var shared: some View {
        switch model.route ?? .home {
        case .home: Skins.current.home()
        case .search: SearchPage()
        case .heart: HeartView()
        case .apps: AppsView()
        case .hardware: HardwareView()
        case .files, .place: FilesWorkspace()
        case .clean: CleanView()
        case .tidy: ProGate(Pro.locks(.tidy)) { TidyView() }
        case .utilities: UtilitiesView()
        case .settings: SettingsView(embedded: true)     // in the window, like the PC app (no separate Settings window)
        case .tool(let t): ProGate(Pro.locks(t)) { t.page }
        case .extra: Skins.current.home()
        }
    }
}

struct AddFolderPopover: View {
    @EnvironmentObject var model: AppModel
    let close: () -> Void

    private var suggestions: [URL] {
        (Places.cloudRoots + Places.volumes).filter { c in
            !(Places.favorites + model.pinned).contains { $0.path == c.path }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add to sidebar").font(.ui(size: 13, weight: .semibold))
            Button {
                close()
                DispatchQueue.main.async { model.chooseFolders() }
            } label: {
                Label("Choose a folder…", icon: "folder.badge.plus")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Heading("Cloud drives and disks")
            if suggestions.isEmpty {
                Text("None found. Google Drive, Dropbox, OneDrive, Box, and iDrive appear here once their Mac apps are installed and syncing.")
                    .font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(suggestions, id: \.self) { u in
                    Button { model.pin(u); close() } label: {
                        HStack {
                            Icon(Places.symbol(u)).foregroundStyle(Theme.accent).frame(width: 18)
                            Text(Places.name(u)).lineLimit(1)
                            Spacer()
                            Icon("plus.circle").foregroundStyle(Theme.ink2)
                        }
                        .font(.ui(size: 12))
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(width: 280)
    }
}

/// Back / forward arrows by the ? button.
struct NavButtons: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if Skins.current.native {
            HStack(spacing: 2) {
                navButton("chevron.left", enabled: model.canGoBack, help: "Back (⌘[)") { model.goBack() }
                navButton("chevron.right", enabled: model.canGoForward, help: "Forward (⌘])") { model.goForward() }
            }
            .padding(2)
            .background(Theme.ink.opacity(0.06), in: Capsule())
        } else {
            HStack(spacing: 4) {
                Button { model.goBack() } label: { ToolGlyph(symbol: "chevron.left") }.buttonStyle(.plain).disabled(!model.canGoBack).iconHelp("Back (⌘[)")
                Button { model.goForward() } label: { ToolGlyph(symbol: "chevron.right") }.buttonStyle(.plain).disabled(!model.canGoForward).iconHelp("Forward (⌘])")
            }
        }
    }

    private func navButton(_ symbol: String, enabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Icon(symbol).font(.ui(size: 11, weight: .bold)).frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Theme.ink : Theme.ink2.opacity(0.4))
        .disabled(!enabled)
        .iconHelp(help)
    }
}

/// Mouse side buttons and three-finger swipes move back and forward, like Safari.
enum NavInput {
    private static var monitor: Any?
    static func install(_ model: AppModel) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .swipe]) { e in
            if NSApp.keyWindow is SearchPanel { return e }
            switch e.type {
            case .otherMouseDown where e.buttonNumber == 3: model.goBack(); return nil
            case .otherMouseDown where e.buttonNumber == 4: model.goForward(); return nil
            case .swipe where e.deltaX > 0: model.goBack(); return nil
            case .swipe where e.deltaX < 0: model.goForward(); return nil
            default: return e
            }
        }
    }
}


/// Shown before deleting anything that looks risky, with the reasons.
struct TrashReview: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Icon("exclamationmark.triangle.fill", size: 24).foregroundStyle(Theme.net)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check before you delete").font(.ui(size: 17, weight: .bold))
                    Text("Some of these look like things you or your apps still need.").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                }
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(model.pendingTrash.sorted { $0.verdict.level > $1.verdict.level }) { c in
                        HStack(alignment: .top, spacing: 10) {
                            FileIcon(url: c.url, size: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(c.url.lastPathComponent).font(.ui(size: 12, weight: .semibold)).lineLimit(1)
                                    Spacer()
                                    Label(c.verdict.level.title, icon: c.verdict.level.symbol)
                                        .font(.ui(size: 11, weight: .medium)).foregroundStyle(c.verdict.level.color)
                                }
                                ForEach(c.verdict.reasons, id: \.self) { r in
                                    Text(r).font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { Hairline() }
                    }
                }
            }
            .frame(maxHeight: 360)
            HStack {
                let safe = model.pendingTrash.filter { $0.verdict.level < .caution }.map(\.url)
                Button("Cancel") { model.pendingTrash = [] }.keyboardShortcut(.cancelAction)
                Spacer()
                if !safe.isEmpty && safe.count < model.pendingTrash.count {
                    Button("Only the safe ones (\(safe.count))") { model.trashNow(safe) }
                }
                Button("Move All to Trash") { model.trashNow(model.pendingTrash.map(\.url)) }
                    .buttonStyle(.main)
            }
        }
        .padding(24)
        .frame(width: 520)
    }
}

extension Notification.Name { static let vitalOSShowPDF = Notification.Name("TriageShowPDF") }


/// VitalOS → Triage, once: carry settings over from the old bundle ID and move the support folder
/// (health history, screen time, Autopilot rules, clipboard history), so nothing is lost with the new name.
enum RenameMigration {
    static let oldID = "com.alenlvovich.vitalos" as CFString
    static func run() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "migrated.fromVitalOS") else { return }
        // settings: every key the old app stored that the new one doesn't have yet
        let user = kCFPreferencesCurrentUser, host = kCFPreferencesAnyHost
        if let keys = CFPreferencesCopyKeyList(oldID, user, host) as? [String],
           let old = CFPreferencesCopyMultiple(keys as CFArray, oldID, user, host) as? [String: Any] {
            for (k, v) in old where d.object(forKey: k) == nil { d.set(v, forKey: k) }
        }
        // support folder
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let oldDir = base.appendingPathComponent("VitalOS", isDirectory: true)
        let newDir = base.appendingPathComponent("Triage", isDirectory: true)
        if fm.fileExists(atPath: oldDir.path) {
            if !fm.fileExists(atPath: newDir.path) || ((try? fm.contentsOfDirectory(atPath: newDir.path))?.isEmpty ?? true) {
                try? fm.removeItem(at: newDir)
                try? fm.moveItem(at: oldDir, to: newDir)
            }
        }
        d.set(true, forKey: "migrated.fromVitalOS")
    }
}

/// Command+Z: typing first, where there's typing to take back. Otherwise the last thing Triage did. The search field often still has the
/// cursor after a file is moved, so asking only whether a text field is in use left the file in the Trash.
enum EditUndo {
    @MainActor static func undo() {
        if let t = NSApp.keyWindow?.firstResponder as? NSText, t.undoManager?.canUndo == true { NSApp.sendAction(Selector(("undo:")), to: nil, from: nil); return }
        if UndoCenter.shared.last == nil, NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) { return }
        UndoCenter.shared.undoLast()
    }
}

/// The menu bar panel: the skin's own when it has one.
struct PanelRoot: View {
    @ObservedObject private var store = ThemeStore.shared
    var body: some View { if let p = Skins.current.panel() { p } else { MenuPanel() } }
}
