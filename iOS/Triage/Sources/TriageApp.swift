import SwiftUI
import StoreKit

@main
struct TriageRemoteApp: App {
    @UIApplicationDelegateAdaptor(TriageAppDelegate.self) private var appDelegate
    @ObservedObject private var links = Links.shared
    @StateObject private var browser = MacBrowser()

    init() {
        CrashReports.shared.start()              // first, so a crash while opening is caught; opt-in, and nothing without a report address
        WidgetFeed.shared.register()      // background refreshes for the Home Screen widgets
        DispatchQueue.global(qos: .utility).async { DownloadCache.purge() }      // yesterday's downloaded copies
    }

    var body: some Scene {
        WindowGroup {
            // the computer on screen; the others stay connected underneath (Links)
            Root(link: links.active, browser: browser)
        }
    }
}

private struct Root: View {
    @ObservedObject var link: MacLink
    @ObservedObject var browser: MacBrowser
    @ObservedObject private var alerts = AlertCenter.shared
    @ObservedObject private var asks = AskCenter.shared
    @ObservedObject private var cloud = CloudDirectory.shared
    @ObservedObject private var theme = ThemeModel.shared
    @ObservedObject private var pro = Pro.shared
    @ObservedObject private var crashes = CrashReports.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview
    private var links: Links { Links.shared }

    private func openPending() {
        guard let n = AppShortcuts.pending else { return }
        AppShortcuts.pending = nil
        links.switchTo(n, lan: browser.macs)
    }

    var body: some View {
        Group {
            if link.phase == .ready || link.rejoining || Shots.on {
                MainView()
            } else {
                ConnectView(browser: browser)
            }
        }
        .id(theme.activeID)                       // repaint everything when the theme changes
        .environmentObject(link)
        .environmentObject(browser)
        .sheet(item: $pro.asking) { ProAskSheet(ask: $0) }     // a Pro feature reached for while locked
        // the receipt email's "Unlock Triage": triage://license?key=… or the https Universal Link
        .onOpenURL { url in if let k = LicenseLink.key(from: url) { pro.openLink(k) } }
        // touch and hold the app icon › a computer: straight to it
        .onReceive(NotificationCenter.default.publisher(for: .openComputer).receive(on: DispatchQueue.main)) { _ in openPending() }
        .onAppear { openPending() }
        .alert(pro.unlocked?.title ?? "", isPresented: Binding(get: { pro.unlocked != nil }, set: { if !$0 { pro.unlocked = nil } }),
               presenting: pro.unlocked) { _ in Button("OK") {} } message: { u in Text(u.message) }
        // the launch after a crash: one question, and the report goes only on Send
        .alert(CrashReports.askTitle, isPresented: $crashes.asking) {
            Button("Send Report") { crashes.answer(send: true) }
            Button("Don't Send", role: .cancel) { crashes.answer(send: false) }
        } message: { Text(CrashReports.askText) }
        .sheet(item: $asks.open) { AskSheet(open: $0).tint(theme.buttonTint) }     // answering an AI agent, connected or not
        .preferredColorScheme(theme.scheme)
        .tint(theme.buttonTint)                 // Settings › Colors › Buttons and switches (or All buttons)
        .fontDesign(theme.palette.mono ? .monospaced : .default)
        .font(Font.themeBody)                     // the theme's typeface, still scaling with the reader's text size
        .themeBackdrop()
        .onAppear {
            WidgetFeed.shared.start()
            Pro.shared.start()
            if Demo.autostart { link.startDemo() }
            browser.start()
            PathWatch.shared.changed = { Links.shared.networkChanged(); CloudDirectory.shared.refreshSoon() }
            Task { await cloud.refresh(); fallBackToHost() }
        }
        .onAppear { AppLock.shared.launched() }
        .onChange(of: scenePhase) { _, p in
            AppLock.shared.scene(p)
            switch p {
            case .active: browser.start(); links.resume(); AlertCenter.shared.sweep(); Pro.shared.checkIn(); Task { await cloud.refresh(); fallBackToHost(); await AlertCenter.shared.refresh() }
            case .background: links.suspend(); browser.stop(); WidgetFeed.shared.schedule()
            default: break
            }
        }
        .onChange(of: theme.activeID) { _, _ in WidgetFeed.shared.themeChanged() }
        // a happy, regular user: after a minute on a live connection, ask once per version for an App Store rating
        .onChange(of: link.phase) { _, p in
            guard p == .ready, ReviewAsk.connected() else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(60))
                guard link.phase == .ready, scenePhase == .active else { return }
                ReviewAsk.markAsked(); requestReview()
            }
        }
        // iCloud answered late (or the Mac just showed up there): go find it
        .onChange(of: cloud.macs.count) { _, n in if n > 0 { fallBackToHost(); links.keepUp(lan: browser.macs) } }
        // Nothing found yet: keep asking iCloud every 10 seconds while the connect screen is up
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if Links.shared.active.phase != .ready && cloud.macs.isEmpty { await cloud.refresh() }
            }
        }
        // On screen and connected: bring back the other computers that were connected last time
        .onChange(of: link.session) { _, _ in links.keepUp(lan: browser.macs) }
        // A tapped "your AI needs you" alert: go to that computer (MainView then opens its screen)
        .onChange(of: alerts.openRemote) { _, name in
            guard let name, !(link.phase == .ready && link.macName == name) else { return }
            links.switchTo(name, lan: browser.macs)
        }
        // Paired before? Walk straight back in as soon as Bonjour sees that Mac.
        .onChange(of: browser.macs) { _, macs in
            // Already in over the internet and now home: hop onto Wi-Fi (every connected computer).
            links.upgrade(macs)
            if link.phase == .ready { links.keepUp(lan: macs); return }
            // Bonjour can hold on to a Mac it saw on Wi-Fi after you've left; only walk in when actually on Wi-Fi
            guard link.phase == .idle, PathWatch.shared.onWiFi, let want = link.rememberedMac, links.link(for: want) == nil,
                  let mac = macs.first(where: { $0.id == want }) else { return }
            link.connect(mac)
        }
    }

    /// Not on the Mac's Wi-Fi? If Bonjour hasn't found it after a moment, go the long way round:
    /// find the Mac through iCloud and connect straight to it across the internet.
    func fallBackToHost() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            let link = Links.shared.active
            guard link.phase == .idle || { if case .failed = link.phase { return true }; return false }() else { return }
            // "Pair another computer" is on screen while that one's connected underneath: leave it be
            if let want = link.rememberedMac, let other = Links.shared.link(for: want), other !== link { return }
            if PathWatch.shared.onWiFi, let want = link.rememberedMac, browser.macs.contains(where: { $0.id == want }) { return }
            // only the computer you chose; with none chosen yet, the one computer in your iCloud. Never a different one
            // (a Mac that couldn't be found used to "fall back" to the only other computer there, like your PC)
            let mine = link.rememberedMac.map { want in cloud.macs.first { $0.name == want } }
                ?? (cloud.macs.count == 1 ? cloud.macs.first : nil)
            if let mine, Links.shared.link(for: mine.name) == nil || Links.shared.link(for: mine.name) === link {
                link.connect(anywhere: mine, lan: browser.macs)
            }
        }
    }
}

enum Pane: String, CaseIterable, Identifiable, Hashable {
    case home, heart, files, remote, tools, settings, help
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return "Home"
        case .heart: return "Heart"
        case .files: return "Files"
        case .remote: return "Remote"
        case .tools: return "Tools"
        case .settings: return "Settings"
        case .help: return "How to"
        }
    }
    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .heart: return "waveform.path.ecg"
        case .files: return "folder.fill"
        case .remote: return "display"
        case .tools: return "wrench.and.screwdriver.fill"
        case .settings: return "gearshape.fill"
        case .help: return "questionmark.circle.fill"
        }
    }
    /// The phone's tab bar holds five; the heart monitor lives on Home (and in the sidebar when there's room).
    static let tabs: [Pane] = [.home, .files, .remote, .tools, .settings]
}

/// Closed iPhone Duo (or any iPhone): tabs. Open Duo, iPad: sidebar + detail, and Remote goes edge to edge.
/// Decided by size class, never by screen size, so folding mid-use just reflows.
struct MainView: View {
    @State private var alertPage: AlertPage?
    @EnvironmentObject var link: MacLink
    @Environment(\.horizontalSizeClass) private var hsc
    // every fresh open starts on Home; a theme change (which rebuilds every screen) keeps you where you were
    static var lastSection: Pane = Demo.shot != nil ? Demo.pane : Shots.files ? .files : Shots.on ? .settings : .home
    @State private var section: Pane = MainView.lastSection
    @State private var previous: Pane = .home
    @State private var columns: NavigationSplitViewVisibility = .automatic
    @ObservedObject private var asks = AskCenter.shared
    @State private var firstBeat = false

    var body: some View {
        // every screen's wording (PC or Mac, Recycle Bin or Trash) and the keyboard follow the computer you're on
        content.id(link.platform)
    }

    private var content: some View {
        Group {
            if hsc == .regular {
                NavigationSplitView(columnVisibility: $columns) {
                    List(selection: Binding(get: { Optional(section) }, set: { section = $0 ?? .home })) {
                        ComputersSection()
                        Section {
                            ForEach(Pane.allCases) { s in Label { Text(s.title) } icon: { s.icon(ThemeModel.current) }.tag(s) }
                        }
                    }
                    .navigationTitle("Triage")
                    .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 320)
                } detail: {
                    NavigationStack { screen(section) }
                }
            } else {
                TabView(selection: $section) {
                    ForEach(Pane.tabs) { s in
                        Tab(value: s) {
                            NavigationStack { screen(s) }
                        } label: {
                            Label { Text(s.title) } icon: { s.icon(ThemeModel.current) }   // the theme's era: pixels on Phosphor
                        }
                        .badge(s == .home ? asks.everything.count : 0)
                    }
                }
            }
        }
        // one place to switch computers per layout: the sidebar's Computers list when open, the title-bar menu when
        // closed (the remote screen keeps its own chips). The old floating strip sat on top of the title bar.
        .onChange(of: section) { old, new in
            MainView.lastSection = new
            if new == .remote { previous = old == .remote ? .home : old; columns = .detailOnly } else { columns = .automatic }
            if hsc != .regular && new == .heart { section = .home }
        }
        // one stack, so what's waiting never sits on top of the connection's own news
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                if link.reconnecting || link.rejoining {
                    Label(finding.text, systemImage: finding.symbol)
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if section != .remote && section != .home { AskBar() }       // Home has it on the page
            }
            .padding(.top, 4)
        }
        .animation(.snappy, value: link.reconnecting || link.rejoining)
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, hsc == .regular ? 20 : 66) }
        // paired for the first time: one heartbeat, then Home
        .overlay { if firstBeat { FirstBeat(name: Computers.display(link.macName)) { withAnimation(.easeOut(duration: 0.3)) { firstBeat = false } }.transition(.opacity) } }
        .onChange(of: link.justPaired, initial: true) { _, p in if p && !link.beaten && !Demo.autostart { link.beaten = true; firstBeat = true; section = .home } }
        // the sample Mac says so on every screen, with the way out (hidden for the App Store screenshot runs)
        .overlay(alignment: .bottom) {
            if link.isDemo && !Demo.autostart {
                Button { link.stopDemo() } label: {
                    Label("This is a sample. Add your computer", systemImage: "laptopcomputer")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.bottom, hsc == .regular ? 16 : 62)
                .accessibilityHint("Leaves the sample and goes back to pairing")
            }
        }
        // a tapped "your AI needs you" alert for this computer: straight to its screen
        .onReceive(AlertCenter.shared.$openRemote) { name in openRemoteIfAsked(name) }
        // …or the computer's own alert: what's behind it
        .sheet(item: $alertPage) { p in
            NavigationStack {
                Group {
                    switch p {
                    case .apps: AppsScreen()
                    case .space: SpaceScreen()
                    case .alerts: AlertsScreen()
                    }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { alertPage = nil } } }
            }
            .environmentObject(link)
        }
        .onChange(of: link.session) { _, _ in openRemoteIfAsked(AlertCenter.shared.openRemote) }
    }

    private func openRemoteIfAsked(_ name: String?) {
        guard let name, link.phase == .ready, link.macName == name else { return }
        if let p = AlertCenter.shared.openPage { alertPage = p } else { section = .remote }
        DispatchQueue.main.async { AlertCenter.shared.openRemote = nil; AlertCenter.shared.openPage = nil }
    }

    /// What finding the computer again looks like, in words.
    private var finding: (text: String, symbol: String) {
        // on some other Wi-Fi than the computer's: say so first, it's usually why
        let away = link.macName.isEmpty ? nil : CloudDirectory.shared.macs.first { $0.name == link.macName }?.lan
        if PathWatch.shared.onWiFi, away.flatMap(OtherWiFi.differs) != nil { return ("\(Computers.display(link.macName)) is on another Wi-Fi. Trying the internet…", "wifi.exclamationmark") }
        if link.step.isEmpty || link.step.hasPrefix("Connected") {
            return ("Reconnecting to \(link.macName.isEmpty ? (link.rememberedMac.map(Computers.display) ?? "your computer") : Computers.display(link.macName))…", "arrow.triangle.2.circlepath")
        }
        return (ConnWords.step(link.step, Computers.display(link.macName)), "arrow.triangle.2.circlepath")
    }

    @ViewBuilder private func screen(_ s: Pane) -> some View {
        if let shot = Demo.shot, s == Demo.pane { Demo.screen(shot) } else { page(s) }
    }

    @ViewBuilder private func page(_ s: Pane) -> some View {
        switch s {
        case .home: HomeScreen(go: { section = $0 })
        case .heart: HeartScreen()
        case .files: FilesScreen(path: nil)
        case .remote: ProGate("Remote screen") { RemoteScreen(exit: { section = previous }) }
        case .tools: ToolsScreen()
        case .settings: SettingsScreen()
        case .help: HowToScreen()
        }
    }
}

/// The sidebar's one computer switcher: every connected computer with its live heart rate, the one on screen checked,
/// then the rest (switch to one you've used, or pair another).
private struct ComputersSection: View {
    @EnvironmentObject var link: MacLink
    @ObservedObject private var links = Links.shared

    var body: some View {
        Section(header: Text("Computers").head()) {
            ForEach(links.live.isEmpty ? [link] : links.live, id: \.macName) { l in Row(l: l, on: l === link) }
            ComputerMenu(title: "Switch or pair…")
        }
    }

    private struct Row: View {
        @ObservedObject var l: MacLink
        let on: Bool
        var body: some View {
            Button { withAnimation(.snappy) { Links.shared.select(l) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: l.isPC ? "pc" : "laptopcomputer").foregroundStyle(on ? Color.phosphor : Color.quiet).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Computers.display(l.macName)).font(.subheadline.weight(on ? .semibold : .regular)).lineLimit(1)   // your nickname, as everywhere else
                        if l.phase == .ready, !l.reconnecting, let v = l.vitals {
                            Text("\(Int(v.bpm)) bpm\(v.status.map { " · \($0)" } ?? "")").font(.caption.monospacedDigit()).foregroundStyle(Color.pulse(v.bpm))
                        } else {
                            Text(l.reconnecting ? "Reconnecting…" : "Connecting…").font(.caption).foregroundStyle(Color.quiet)
                        }
                    }
                    Spacer(minLength: 4)
                    if on { Image(systemName: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Color.phosphor) }
                }
            }
            .buttonStyle(.plain)
            .contextMenu { Button(role: .destructive) { Links.shared.close(l) } label: { Label("Disconnect", systemImage: "xmark") } }
            .accessibilityLabel("\(l.macName)\(on ? ", on screen" : "")")
        }
    }
}
