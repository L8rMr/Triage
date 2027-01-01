import SwiftUI
import StoreKit

@main
struct TriageRemoteApp: App {
    @UIApplicationDelegateAdaptor(TriageAppDelegate.self) private var appDelegate
    @ObservedObject private var links = Links.shared
    @StateObject private var browser = MacBrowser()

    init() {
        ThemeModel.allows = { Skins.scheme($0) }
        ThemeModel.ground = { Ground.scheme($0) }
        ThemeModel.picked = { Ground.set($0) }; Ground.set(ThemeModel.shared.backHex)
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
        .skinSheet(item: $pro.asking) { ProAskSheet(ask: $0) }     // a Pro feature reached for while locked
        // the receipt email's "Unlock Triage": triage://license?key=… or the https Universal Link
        // …and triage://go/exposure: that page (it waits until a computer is on screen)
        .onOpenURL { url in if let k = LicenseLink.key(from: url) { pro.openLink(k) } else if let id = Guide.asked(url) { GuideWalk.shared.open(id) } }
        // touch and hold the app icon › a computer: straight to it
        .onReceive(NotificationCenter.default.publisher(for: .openComputer).receive(on: DispatchQueue.main)) { _ in openPending() }
        .onAppear { openPending() }
        .ask({ (u: Pro.Unlocked) in u.title }, about: $pro.unlocked, cancel: "OK", message: { $0.message }) { _ in }
        // the launch after a crash: one question, and the report goes only on Send
        .ask(CrashReports.askTitle, isPresented: $crashes.asking, cancel: nil) {
            Button("Don't Send", role: .cancel) { crashes.answer(send: false) }.askCancel()
            Button("Send Report") { crashes.answer(send: true) }
        } message: { Text(CrashReports.askText) }
        .skinSheet(item: $asks.open) { OpenedAlert(open: $0, link: link) }     // a tapped alert, and answering an AI agent, connected or not
        .themeBackdrop()
        .overlay { Worn { s in if let o = s.overlay() { o } } }
        .overlay { DialogLayer(host: .window) }
        .modifier(Dressed())
        .modifier(Inverted(clock: true))
        .preferredColorScheme(theme.scheme)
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
        .onChange(of: link.phase == .ready && !link.reconnecting) { _, up in Skins.current.happened(up ? .connected : .lost) }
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
        // (initial: the tap may be what started the app)
        .onChange(of: alerts.openRemote, initial: true) { _, name in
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
    /// Its icon in the kit.
    var icon: String { rawValue }
    var symbol: String { IconNames.find(rawValue).symbol }
    /// The phone's tab bar holds five; the heart monitor lives on Home (and in the sidebar when there's room).
    static let tabs: [Pane] = [.home, .files, .remote, .tools, .settings]
}

/// Remote fills the phone when it's asked to, or an app is; the tabs step aside.
final class RemoteRoom: ObservableObject {
    static let shared = RemoteRoom()
    @Published var full = false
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
    @ObservedObject private var asks = AskCenter.shared
    @State private var firstBeat = false
    @ObservedObject private var room = RemoteRoom.shared
    @ObservedObject private var walk = GuideWalk.shared

    var body: some View {
        // every screen's wording (PC or Mac, Recycle Bin or Trash) and the keyboard follow the computer you're on
        content.id(link.platform)
    }

    /// Tapping the tab you're on goes back to its first page: a new stack.
    @State private var again: [Pane: Int] = [:]
    @State private var typing = false
    @State private var showComputers = false
    @State private var showHeart = false

    private func tab(_ p: Pane) -> TabItem {
        TabItem(pane: p, on: section == p, badge: p == .home ? asks.everything.count : 0) {
            if section == p { again[p, default: 0] += 1 } else { section = p; Skins.current.happened(.opened(p)) }
        }
    }
    private var side: Sidebar {
        let live = Links.shared.live.isEmpty ? [link] : Links.shared.live
        return Sidebar(computers: live.map { l in
            .init(id: l.macName, name: Computers.display(l.macName), on: l === link, pc: l.isPC, live: l.phase == .ready && !l.reconnecting, bpm: l.phase == .ready && !l.reconnecting ? l.vitals?.bpm : nil,
                  show: { withAnimation(.snappy) { Links.shared.select(l) } }, close: { Links.shared.close(l) })
        }, more: { showComputers = true }, pages: Pane.allCases.map(tab))
    }

    private var content: some View {
        let wide = hsc == .regular, pulse = PulseOf<EmptyView>.read(link)
        return Worn { s in
            s.shell(Shell(wide: wide, tabs: Pane.tabs.map(tab), sidebar: side, full: section == .remote && (wide || room.full), typing: typing, pulse: pulse,
                          line: { h in AnyView(PulseLine(reading: pulse, height: h) { showHeart = true }) }, openHeart: { showHeart = true }) { under in
                // edge to edge where nothing's docked: the pages know the phone's own safe areas
                let edges: Edge.Set = under > 0 || typing || wide || room.full ? .all : .top
                return AnyView(pages(wide).ignoresSafeArea(.container, edges: edges).environment(\.under, typing ? 0 : under).environment(\.wideShell, wide))
            })
        }
        .themeBackdrop()
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in if !wide { typing = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .skinSheet(isPresented: $showComputers) { ComputersSheet { showComputers = false } }
        .skinSheet(isPresented: $showHeart) { SheetStack { HeartScreen() }.environmentObject(link) }
        // one place to switch computers per layout: the sidebar's Computers list when open, the title-bar menu when
        // closed (the remote screen keeps its own chips). The old floating strip sat on top of the title bar.
        .onChange(of: section) { old, new in
            MainView.lastSection = new
            if new == .remote { previous = old == .remote ? .home : old }
            if new != .remote { room.full = false }
            if hsc != .regular && (new == .heart || new == .help) { section = .home }
        }
        // one stack, so what's waiting never sits on top of the connection's own news
        .overlay(alignment: .top) {
            VStack(spacing: 6) {
                if link.reconnecting || link.rejoining {
                    Worn { $0.strip(Strip(text: finding.text, icon: finding.symbol, warm: true)) }.padding(.horizontal, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if section != .remote && section != .home { AskBar() }       // Home has it on the page
            }
            .padding(.top, 50)
        }
        .animation(.snappy, value: link.reconnecting || link.rejoining)
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, hsc == .regular ? 20 : 76) }
        // the tour, and what's new after an update. Never over Remote, a page someone is using, or a picture for the App Store.
        .overlay(alignment: .bottom) { if !typing { GuideCard().padding(.bottom, hsc == .regular ? 24 : 80) } }
        .onChange(of: walk.want, initial: true) { _, id in if let id { walk.want = nil; follow(id) } }
        .task(id: link.session) {
            guard !Shots.on, !Demo.autostart, !link.isDemo, link.phase == .ready else { return }
            let newcomer = link.justPaired
            try? await Task.sleep(for: .seconds(newcomer ? 4 : 3))
            guard link.phase == .ready, section == .home, asks.everything.isEmpty, !Task.isCancelled else { return }
            walk.offerOnce(newcomer: newcomer)
        }
        // paired for the first time: one heartbeat, then Home
        .overlay { if firstBeat { FirstBeat(name: Computers.display(link.macName)) { withAnimation(.easeOut(duration: 0.3)) { firstBeat = false } }.transition(.opacity) } }
        .onChange(of: link.justPaired, initial: true) { _, p in if p && !link.beaten && !Demo.autostart { link.beaten = true; firstBeat = true; section = .home } }
        // the sample Mac says so on every screen, with the way out (hidden for the App Store screenshot runs)
        .overlay(alignment: .bottom) {
            if link.isDemo && !Demo.autostart {
                Worn { $0.strip(Strip(text: "This is a sample.", icon: "computer", action: ("Add Your Computer", { link.stopDemo() }))) }
                .padding(.horizontal, 16).padding(.bottom, hsc == .regular ? 16 : 76)
                .accessibilityHint("Leaves the sample and goes back to pairing")
            }
        }
        // a tapped "your AI needs you" alert for this computer: straight to its screen
        .onReceive(AlertCenter.shared.$openRemote) { name in openRemoteIfAsked(name) }
        // …or the computer's own alert: what's behind it
        .skinSheet(item: $alertPage) { p in
            SheetStack("Done") {
                switch p {
                case .apps: AppsScreen()
                case .space: SpaceScreen()
                case .alerts: AlertsScreen()
                }
            }
            .environmentObject(link)
        }
        .onChange(of: link.session) { _, _ in openRemoteIfAsked(AlertCenter.shared.openRemote) }
        .onChange(of: link.macName) { _, _ in openRemoteIfAsked(AlertCenter.shared.openRemote) }      // another computer that was up already
    }

    /// The guide's page: a tab, a tool, or a page of Settings, each on a stack of its own so Back makes sense. Anything
    /// else (only on the computer, or a link we don't know) opens the guide.
    private func follow(_ id: String) {
        let where_ = Guide.named(id).flatMap(\.place).flatMap(Guide.place) ?? .settings(.guide)
        showHeart = false; alertPage = nil; showComputers = false
        switch where_ {
        case .tab(.heart): if hsc == .regular { section = .heart } else { section = .home; showHeart = true }
        case .tab(.help): section = hsc == .regular ? .help : .settings
        case .tab(let p): again[p, default: 0] += 1; section = p
        case .tool(let t): ToolsScreen.start = t; again[.tools, default: 0] += 1; section = .tools
        case .settings(let p): SettingsScreen.lastPage = p; again[.settings, default: 0] += 1; section = .settings
        }
    }

    private func openRemoteIfAsked(_ name: String?) {
        guard let name, link.phase == .ready, link.macName == name else { return }
        if let p = AlertCenter.shared.openPage { alertPage = p } else { section = .remote }
        DispatchQueue.main.async { AlertCenter.shared.openRemote = nil; AlertCenter.shared.openPage = nil }
    }

    /// Real navigation, whatever's drawn around it: a stack in every tab, or one beside the sidebar.
    @ViewBuilder private func pages(_ wide: Bool) -> some View {
        if wide {
            NavigationStack { screen(section).environment(\.stackRoot, true).environment(\.tabRoot, true) }.id("\(section.rawValue) \(again[section] ?? 0)")
        } else {
            TabView(selection: $section) {
                ForEach(Pane.tabs) { p in
                    Tab(value: p) {
                        NavigationStack { screen(p).environment(\.stackRoot, true).environment(\.tabRoot, true) }.id(again[p] ?? 0)
                            .toolbar(.hidden, for: .tabBar)
                    } label: { Text(p.title) }
                }
            }
        }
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
