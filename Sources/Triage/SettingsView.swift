import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    enum Section: String, CaseIterable, Identifiable {
        // what you come to Settings for first; the look sits lower, next to the other set-once pages
        case general = "General", menubar = "Menu Bar", heart = "Heart & Readings", iphone = "iPhone", log = "Connection Log"
        case files = "Files", privacy = "Privacy & Permissions", shortcuts = "Shortcuts", appearance = "Appearance", updates = "Updates", advanced = "Advanced", license = "License"
        var id: String { rawValue }
        /// Appearance, Menu Bar, Heart & Readings, and Files are parts of General now (one page to scroll)
        var mergedIntoGeneral: Bool { [.appearance, .menubar, .heart, .files].contains(self) }
        static var sidebar: [Section] { allCases.filter { !$0.mergedIntoGeneral } }
        var symbol: String {
            switch self {
            case .appearance: return "paintpalette.fill"
            case .general: return "gearshape.fill"
            case .menubar: return "menubar.rectangle"
            case .heart: return "heart.fill"
            case .iphone: return "iphone.gen3"
            case .log: return "clock.arrow.circlepath"
            case .files: return "folder.fill"
            case .privacy: return "hand.raised.fill"
            case .shortcuts: return "command"
            case .advanced: return "wrench.and.screwdriver.fill"
            case .updates: return "arrow.down.circle.fill"
            case .license: return "checkmark.seal.fill"
            }
        }
        var tint: Color {
            switch self {
            case .appearance: return Color(hex6: 0x5E5CE6)
            case .general: return Color(hex6: 0x8E8E93)
            case .menubar: return Color(hex6: 0x0A84FF)
            case .heart: return Color(hex6: 0xFF375F)
            case .iphone: return Color(hex6: 0x30D158)
            case .log: return Color(hex6: 0x0A84FF)
            case .files: return Color(hex6: 0x64D2FF)
            case .privacy: return Color(hex6: 0x636366)
            case .shortcuts: return Color(hex6: 0xAC8E68)
            case .advanced: return Color(hex6: 0x48484A)
            case .updates: return Color(hex6: 0x30B0C7)
            case .license: return Color(hex6: 0xFF9F0A)
            }
        }
    }

    /// A page of the main window (true), as on the PC; the old separate window otherwise.
    var embedded = false
    @AppStorage("settings.section") private var section = Section.general.rawValue
    @ObservedObject private var remote = RemoteServer.shared       // the sidebar carries the phone's name
    @ObservedObject private var license = License.shared

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                // Pro you already own isn't a page to visit: it's one quiet line at the bottom
                ForEach(Section.sidebar.filter { !(license.isLicensed && $0 == .license) }) { s in
                    let on = section == s.rawValue || (s == .general && (Section(rawValue: section)?.mergedIntoGeneral ?? false))
                    Button { section = s.rawValue } label: {
                        HStack(spacing: 10) {
                            Image(systemName: s.symbol).font(.system(size: 12)).foregroundStyle(.white)
                                .frame(width: 24, height: 24).background(s.tint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text(s == .iphone ? "Phone" : s.rawValue)          // one name on every computer, so a phone can say where to go
                                .font(.ui(size: 13, weight: on ? .semibold : .regular))
                            Spacer()
                        }
                        .padding(.horizontal, 8).frame(height: 34)
                        .background(on ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .foregroundStyle(on ? Theme.selectionText : Color.primary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if license.isLicensed, case .licensed(let i) = license.state {
                    Button { section = Section.license.rawValue } label: {
                        Label(i.lifetime || i.gift ? "Full version · Lifetime" : i.planName, systemImage: "checkmark.seal.fill")
                            .font(.ui(size: 11, weight: section == Section.license.rawValue ? .semibold : .regular))
                            .foregroundStyle(Theme.good).lineLimit(1).padding(.horizontal, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .frame(width: 220.d)
            .background(Theme.sidebar)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        page
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // a link to Appearance (or Menu Bar, Heart, Files) opens General at that part
                .onAppear { if let s = Section(rawValue: section), s.mergedIntoGeneral { DispatchQueue.main.async { proxy.scrollTo(s.rawValue, anchor: .top) } } }
                .onChange(of: section) { _, v in if let s = Section(rawValue: v), s.mergedIntoGeneral { DispatchQueue.main.async { proxy.scrollTo(s.rawValue, anchor: .top) } } }
            }
        }
        .frame(width: embedded ? nil : 860.d, height: embedded ? nil : 620.d)
        .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil)
    }

    @ViewBuilder private var page: some View {
        switch Section(rawValue: section) ?? .general {
        case .general, .appearance, .menubar, .heart, .files:
            // General, then the look, the menu bar, Heart & Readings, and Files: one page to scroll
            GeneralPage().id(Section.general.rawValue)
            Divider().padding(.vertical, 8)
            AppearancePage().id(Section.appearance.rawValue)
            Divider().padding(.vertical, 8)
            MenuBarPage().id(Section.menubar.rawValue)
            Divider().padding(.vertical, 8)
            HeartPage().id(Section.heart.rawValue)
            Divider().padding(.vertical, 8)
            FilesPage().id(Section.files.rawValue)
        case .iphone: IPhonePage()
        case .log: ConnectionLogPage()
        case .privacy: PermissionsView(firstRun: false)
        case .shortcuts: ShortcutsPage()
        case .advanced: AdvancedPage()
        case .updates:
            VStack(alignment: .leading, spacing: 4) {
                Text("Updates").font(.ui(size: 24, weight: .bold))
                Text("Which version this is, and how new ones arrive.").font(.ui(size: 12)).foregroundStyle(.secondary)
            }
            UpdatesGroup()
        case .license: LicensePage()
        }
    }
}

// MARK: - Building blocks

private struct PageHeader: View {
    let title: String, subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.ui(size: 24, weight: .bold))
            Text(subtitle).font(.ui(size: 12)).foregroundStyle(.secondary)
        }
    }
}

private struct Group_<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).font(.ui(size: 10, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 6)
            VStack(alignment: .leading, spacing: 0) { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(12)
    }
}

private struct Row<Trailing: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(size: 13))
                if let hint { Text(hint).font(.ui(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 14).frame(minHeight: 46)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke.opacity(0.5)).frame(height: 0.5) }
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @ObservedObject var store = ThemeStore.shared
    private let accents: [String] = ["", "0A84FF", "5E5CE6", "BF5AF2", "FF375F", "FF453A", "FF9F0A", "FFD60A", "30D158", "64D2FF", "8E8E93"]

    private func swatches(selection: Binding<String>) -> some View {
        HStack(spacing: 8) {
            ForEach(accents, id: \.self) { hex in
                Button { selection.wrappedValue = hex } label: {
                    Circle()
                        .fill(hex.isEmpty ? AnyShapeStyle(AngularGradient(colors: [.green, .blue, .pink, .orange, .green], center: .center)) : AnyShapeStyle(Color(hexString: hex) ?? .gray))
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Color.primary, lineWidth: selection.wrappedValue == hex ? 2 : 0).padding(-3))
                }
                .buttonStyle(.plain)
                .help(hex.isEmpty ? "Theme's own" : "#\(hex)")
            }
        }
    }

    /// Rail pages (Home always stays) and Home widgets you can hide.
    static let railPages = [("heart", "Heart"), ("files", "Files"), ("space", "Free Up Space"), ("apps", "Apps"), ("tools", "Tools")]
    static let homeWidgets = [("clock", "Clock"), ("vitals", "Vitals"), ("disk", "Disk"), ("topapps", "Top apps"), ("downloads", "Downloads"), ("pinned", "Pinned"), ("recent", "Recent files")]

    private func showToggle(_ title: String, _ id: String) -> some View {
        Row(title: title, hint: "") {
            Toggle("", isOn: Binding(get: { store.shown(id) }, set: { on in if on { store.hidden.remove(id) } else { store.hidden.insert(id) } }))
                .labelsHidden().toggleStyle(.switch)
        }
    }

    var body: some View {
        PageHeader(title: "Appearance", subtitle: "Each theme changes colors, type, cards, buttons, and the window frame. Your files and settings stay the same.")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5), spacing: 12) {
            ForEach(AppTheme.all) { t in
                Button { store.themeID = t.id; store.accentHex = "" } label: { ThemeTile(theme: t, selected: store.themeID == t.id) }
                    .buttonStyle(.plain)
                    .overlay(alignment: .topTrailing) { if !Pro.allowsTheme(t.id) { Image(systemName: "lock.fill").font(.system(size: 10)).padding(6).foregroundStyle(.secondary) } }
                    .help(t.about)
            }
        }
        Text(store.current.about).font(.ui(size: 12)).foregroundStyle(.secondary)
        if !Pro.allowsTheme(store.themeID) { ProLocked(feature: "Every theme", compact: true) }

        Group_(title: "Look") {
            Row(title: "Mode", hint: store.current.scheme == nil ? "Follows your Mac, or pick one" : "This theme has its own look") {
                ThemeSegments(selection: $store.mode, options: [("auto", "Auto"), ("light", "Light"), ("dark", "Dark")])
                    .frame(width: 220.d).disabled(store.current.scheme != nil).opacity(store.current.scheme != nil ? 0.5 : 1)
            }
            Row(title: "All buttons", hint: "One color for buttons, switches, and highlights. The first uses the theme's own") {
                swatches(selection: Binding(get: { store.accentHex }, set: { store.accentHex = $0; store.buttonHex = ""; store.highlightHex = "" }))
            }
            Row(title: "Buttons and switches", hint: "Their own color; the first follows All buttons") {
                swatches(selection: $store.buttonHex)
            }
            Row(title: "Highlights", hint: "Icons, selection, and chart lines; the first follows All buttons") {
                swatches(selection: $store.highlightHex)
            }
            Row(title: "Layout density", hint: "Touch makes every control larger") {
                ThemeSegments(selection: $store.density, options: [("compact", "Compact"), ("comfortable", "Comfortable"), ("touch", "Touch")]).frame(width: 300.d)
            }
            Row(title: "Text size", hint: "\(Int(store.textScale * 100))%") {
                Slider(value: $store.textScale, in: 0.85...1.3, step: 0.05).frame(width: 220.d)
            }
        }
        Group_(title: "Effects") {
            Row(title: "Theme window frames", hint: "Draw the theme's own title bar and window buttons") { Toggle("", isOn: $store.chromeOn).labelsHidden().toggleStyle(.switch) }
            Row(title: "Phosphor glow", hint: "Soft glow on the CRT theme") { Toggle("", isOn: $store.glowOn).labelsHidden().toggleStyle(.switch) }
            Row(title: "Reduce motion", hint: "Follows your system setting. Stops the moving heart line.") { Toggle("", isOn: $store.reduceMotion).labelsHidden().toggleStyle(.switch) }
        }
        Group_(title: "Show in the sidebar") {
            ForEach(Self.railPages, id: \.0) { id, title in showToggle(title, "rail.\(id)") }
        }
        Group_(title: "Show on Home") {
            ForEach(Self.homeWidgets, id: \.0) { id, title in showToggle(title, "home.\(id)") }
        }
    }
}

private struct ThemeTile: View {
    let theme: AppTheme, selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                theme.swatch.desk
                VStack(spacing: 0) {
                    theme.swatch.bar.frame(height: 10)
                    HStack(alignment: .top, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(theme.sidebar).frame(width: 18)
                        VStack(alignment: .leading, spacing: 4) {
                            RoundedRectangle(cornerRadius: 1).fill(theme.selectionText == .white ? Color.black.opacity(0.6) : Color.gray.opacity(0.6)).frame(width: 40, height: 5)
                            RoundedRectangle(cornerRadius: 1).fill(Color.gray.opacity(0.45)).frame(width: 56, height: 4)
                            RoundedRectangle(cornerRadius: theme.radius == 0 ? 0 : 3).fill(theme.swatch.accent).frame(width: 30, height: 9)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(5)
                    Spacer(minLength: 0)
                }
                .background(theme.swatch.window)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius == 0 ? 0 : 4))
                .overlay(RoundedRectangle(cornerRadius: theme.radius == 0 ? 0 : 4).stroke(theme.chrome == .mac1bit ? Color.black : .clear, lineWidth: 1))
                .padding(.horizontal, 10).padding(.top, 10)
            }
            .frame(height: 74).clipped()
            VStack(alignment: .leading, spacing: 1) {
                Text(theme.name).font(.system(size: 12, weight: .semibold))
                Text(theme.era).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(8)
        }
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected ? Theme.accent : Color.primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
    }
}

// MARK: - Other pages

private struct GeneralPage: View {
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @AppStorage("tour.seen") private var tourSeen = false

    var body: some View {
        PageHeader(title: "General", subtitle: "Make Triage yours.")
        Group_(title: "Startup") {
            Row(title: "Open at login", hint: loginError ?? "Starts quietly in the menu bar") {
                Toggle("", isOn: Binding(get: { login }, set: { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = nil }
                    catch { loginError = "macOS said no: \(error.localizedDescription)" }
                    UserDefaults.standard.set(!on, forKey: "login.turnedOff")      // turned off by you: never switched back on
                    login = SMAppService.mainApp.status == .enabled
                })).labelsHidden().toggleStyle(.switch)
            }
            Row(title: "Show the welcome tour again", hint: "Next time Triage opens") {
                Button("Show") { tourSeen = false }
            }
        }
        ContactGroup()
    }
}

/// Settings › General › Talk to the developer: one email to hello@triage.fyi, already addressed, with the version and
/// macOS filled in so a reply can get straight to it. Nothing else about you goes in it.
private struct ContactGroup: View {
    static func mail() {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let body = "Feedback, a feature you wish for, a question, or a problem (if it's about connecting, attach the diagnostics):\n\n\n—\nTriage \(v) for Mac · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
        var c = URLComponents(); c.scheme = "mailto"; c.path = "hello@triage.fyi"
        c.queryItems = [URLQueryItem(name: "subject", value: "Triage for Mac"), URLQueryItem(name: "body", value: body)]
        if let u = c.url { NSWorkspace.shared.open(u) }
    }

    var body: some View {
        Group_(title: "Talk to the developer") {
            Row(title: "Contact the developer", hint: "Feedback, a feature idea, a question, or a problem: it goes straight to the person who makes Triage.") {
                Button("Email…") { Self.mail() }
            }
        }
    }
}

/// Updates from GitHub: status, the newest change, install now, and automatic on/off.
private struct UpdatesGroup: View {
    @ObservedObject private var u = Updater.shared

    var status: String {
        switch u.state {
        case .idle: return Updater.buildsFromSource ? "Checks GitHub every few hours" : "Checks for new versions every day"
        case .checking: return Updater.buildsFromSource ? "Checking GitHub…" : "Checking for a new version…"
        case .upToDate: return "Up to date" + (u.lastCheck.map { " · checked \($0.formatted(.relative(presentation: .named)))" } ?? "")
        case .available: return "New version: \(u.latest?.message ?? "")"
        case .building(let s): return s
        case .failed(let s): return "Couldn't update: \(s)"
        }
    }

    var body: some View {
        Group_(title: "Updates") {
            Row(title: "Triage \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · \(String(Updater.installed.prefix(7)))", hint: status) {
                switch u.state {
                case .available: Button("Update now") { u.install() }.buttonStyle(.borderedProminent)
                case .building, .checking:
                    if let p = u.progress { ProgressView(value: p).progressViewStyle(.linear).frame(width: 160) }
                    else { ProgressView().progressViewStyle(.linear).frame(width: 160) }
                case .failed: HStack { if Updater.buildsFromSource { Button("Show log") { NSWorkspace.shared.open(u.log) } }; Button("Try again") { Task { await u.check() } } }
                default: Button("Check now") { Task { await u.check() } }
                }
            }
            Row(title: "Update automatically", hint: Updater.buildsFromSource ? "Downloads new versions from GitHub, builds them with your Xcode signing, and reopens Triage"
                                                                            : "Triage checks for new versions and installs them for you") {
                Toggle("", isOn: Binding(get: { u.automatic }, set: { u.automatic = $0 })).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}

private struct MenuBarPage: View {
    @AppStorage("bar.items") private var items = "heart"
    @AppStorage("bar.icon") private var showIcon = true
    @AppStorage("panel.tab") private var tab = "vitals"
    private var on: Set<String> { Set(items.split(separator: ",").map(String.init)) }

    var body: some View {
        PageHeader(title: "Menu Bar", subtitle: "What sits at the top of your screen. Preview: \(MenuBarText.compose(SystemMonitor.shared, items: items, icon: false))")
        Group_(title: "In the menu bar") {
            ForEach(BarItem.allCases) { item in
                Row(title: item.title) {
                    Toggle("", isOn: Binding(get: { on.contains(item.rawValue) }, set: { _ in items = BarItem.toggle(item, in: items) }))
                        .labelsHidden().toggleStyle(.switch)
                }
            }
            Row(title: "Heart icon") { Toggle("", isOn: $showIcon).labelsHidden().toggleStyle(.switch) }
        }
        Group_(title: "Panel") {
            Row(title: "Opens on") {
                ThemeSegments(selection: $tab, options: [("vitals", "Vitals"), ("net", "Connectivity"), ("sound", "Sound")]).frame(width: 320.d)
            }
        }
    }
}

private struct HeartPage: View {
    @AppStorage("heart.rate") private var rate = 1.5
    @AppStorage("heart.bgrate") private var bgRate = 5.0
    @ObservedObject var store = ThemeStore.shared

    var body: some View {
        PageHeader(title: "Heart & Readings", subtitle: "How often Triage checks your Mac. Slower readings use less battery.")
        Group_(title: "Readings") {
            Row(title: "While a window is open", hint: "Every \(rate.formatted()) seconds") {
                ThemeSegments(selection: $rate, options: [(1.0, "1 s"), (1.5, "1.5 s"), (3.0, "3 s")]).frame(width: 220.d)
            }
            Row(title: "In the background", hint: "Menu bar numbers update at this pace") {
                ThemeSegments(selection: $bgRate, options: [(5.0, "5 s"), (15.0, "15 s"), (60.0, "60 s")]).frame(width: 220.d)
            }
            Row(title: "Still heart line", hint: "Same as Reduce motion in Appearance") { Toggle("", isOn: $store.reduceMotion).labelsHidden().toggleStyle(.switch) }
        }
    }
}

private struct IPhonePage: View {
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var cloud = CloudPresence.shared
    @State private var showSetup = false
    @State private var showInvite = false

    var body: some View {
        PageHeader(title: remote.phoneTitle, subtitle: "Check on this Mac from your iPhone over Wi-Fi: vitals, files, apps. Everything stays on your network, encrypted end to end.")
        Button { showSetup = true } label: {
            Label("Get a tap on your phone when Claude Code needs you", systemImage: "iphone.radiowaves.left.and.right")
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $showSetup) { AISetupSheet().themedPanel() }
        .sheet(isPresented: $showInvite) { InviteSheet().themedPanel() }
        Group_(title: "Remote access") {
            Row(title: "Your iPhone can", hint: remote.mode == .full ? "Quit apps and move files to the Trash. Every action is logged below."
                    : remote.mode == .view ? "Look, but not touch" : "Nothing: Triage isn't listening") {
                ThemeSegments(selection: Binding(get: { remote.mode.rawValue }, set: { remote.mode = RemoteMode(rawValue: $0) ?? .off }),
                              options: RemoteMode.allCases.map { ($0.rawValue, $0.title) }).frame(width: 320.d)
            }
            if let w = remote.watcher {
                Row(title: "Remote desktop", hint: "\(w) is viewing and controlling this Mac") {
                    Button("Stop") { remote.endDesktop() }
                }
            }
            if remote.mode != .off {
                Row(title: "Reach this Mac from anywhere", hint: remote.reachAnywhere
                        ? "Paired iPhones connect away from home. Triage asks your router to open ports 52385 and 52386 and keeps this Mac's address in your iCloud."
                        : "Off: your iPhone connects on this Wi-Fi only. Nothing is opened on your router and nothing goes to iCloud.") {
                    Toggle("", isOn: $remote.reachAnywhere).labelsHidden().toggleStyle(.switch)
                }
            }
            if remote.pairingBlocked {
                Row(title: "Pairing is off", hint: "Someone typed too many wrong codes, so new iPhones can't pair. Phones already paired still connect.") {
                    Button("Turn pairing back on") { remote.resumePairing() }
                }
            }
            if remote.exposed { Row(title: "From anywhere", hint: PortMap.tcp.mapped.map { "Ready. Your router forwards \($0.host):\($0.port) to this Mac, so paired iPhones connect from anywhere." }
                    ?? "Home Wi-Fi only for now: your router isn't letting phones in from outside. Turn on UPnP in your router's app.") {
                Text(cloud.status).font(.ui(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.trailing).frame(maxWidth: 360, alignment: .trailing)
            } }
            if remote.exposed { Row(title: "Pair from anywhere", hint: "For a phone that isn't on this Wi-Fi and has no iCloud (Android): a one-time code, good for 10 minutes.") {
                Button("Show a code") { showInvite = true }
            } }
            if remote.mode != .off { Row(title: "Stay reachable", hint: "This Mac never goes to sleep while iPhone access is on, so your iPhone can always get in. The screen still turns off. A MacBook with its lid closed sleeps anyway unless it's plugged in with a display attached.") {
                Toggle("", isOn: Binding(get: { remote.keepAwake }, set: { remote.setKeepAwake($0, by: "This Mac") })).labelsHidden().toggleStyle(.switch)
            } }
            Row(title: "Status", hint: nil) {
                HStack(spacing: 6) {
                    Circle().fill(remote.listening ? (remote.connected.isEmpty ? Color.orange : Color.green) : Color.secondary).frame(width: 8, height: 8)
                    Text(remote.status).font(.ui(size: 12)).foregroundStyle(.secondary)
                }
            }
        }
        ReadyForAwayGroup()
        GetPhoneCard()
        ProGate(Pro.isUnlocked ? nil : "AI alerts") { AIAlertsGroup() }
        Group_(title: "Paired phones") {
            if remote.devices.isEmpty {
                Row(title: "None yet", hint: "Open Triage on your iPhone or Android phone. This Mac shows a 6-digit code to type in.") { EmptyView() }
            }
            ForEach(remote.devices) { d in
                Row(title: d.name, hint: (d.model.map { "\($0) · " } ?? (d.isAndroid ? "Android · " : ""))
                        + "Paired \(d.paired.formatted(date: .abbreviated, time: .omitted))"
                        + (d.lastSeen.map { " · last seen \($0.formatted(.relative(presentation: .named)))" } ?? "")) {
                    HStack(spacing: 10) {
                        Image(systemName: d.symbol).foregroundStyle(.secondary)
                            .help(d.isAndroid ? "Android phone" : d.os == "ios" ? "iPhone or iPad" : "Phone")
                        if remote.mode == .full {       // with View only for everyone there's nothing to limit
                            ThemeSegments(selection: Binding(get: { d.viewOnly == true ? "view" : "full" },
                                                             set: { remote.setViewOnly(d, $0 == "view") }),
                                          options: [("view", "View only"), ("full", "Full control")]).frame(width: 190.d)
                                .accessibilityLabel("What \(d.name) can do")
                        }
                        Button("Forget") { remote.forget(d) }
                    }
                }
            }
        }
        // what happened lives in its own page now: Settings › Connection Log
    }
}

// MARK: - Connection Log

/// Settings › Connection Log: every connection, knock, and door, newest first, with problems in orange.
private struct ConnectionLogPage: View {
    @ObservedObject private var remote = RemoteServer.shared
    @State private var filter = "all"

    static func trouble(_ a: String) -> Bool {
        let l = a.lowercased()
        return ["didn't", "couldn't", "failed", "unavailable", "refused", "blocked", "no answer", "lost", "wrong", "denied"].contains { l.contains($0) }
    }

    private var shown: [RemoteEvent] {
        switch filter {
        case "trouble": return remote.log.filter { Self.trouble($0.action) }
        case "phones": return remote.log.filter { !["Internet", "This Mac"].contains($0.device) }
        default: return remote.log
        }
    }

    private func when(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day().hour().minute().second()) }

    var body: some View {
        PageHeader(title: "Connection Log", subtitle: "Every time a phone connects or drops, and why when it fails.")
        Group_(title: "Show") {
            HStack(spacing: 8) {
                Picker("", selection: $filter) {
                    Text("Everything").tag("all"); Text("Devices").tag("phones"); Text("Failed connections").tag("trouble")
                }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
                Spacer()
                Button("Copy") {
                    let text = shown.map { "\(when($0.t))  \($0.device)  \($0.action)" }.joined(separator: "\n")
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text.isEmpty ? "(empty)" : text, forType: .string)
                }
                Button("Clear") { remote.clearLog() }
            }
            .padding(.vertical, 6)
        }
        Group_(title: "\(shown.count) of the last \(remote.log.count) events") {
            if shown.isEmpty { Row(title: filter == "trouble" ? "No failed connections" : "Nothing yet") { EmptyView() } }
            ForEach(shown) { e in
                if Self.trouble(e.action) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.action).font(.system(size: 13, weight: .medium)).foregroundStyle(.orange)
                        Text("\(e.device) · \(when(e.t))").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                } else {
                    Row(title: e.action, hint: "\(e.device) · \(when(e.t))") { EmptyView() }
                }
            }
        }
    }
}

// MARK: - Ready for away?

/// Three ticks before you leave home: reachable from outside, Screen Recording, Accessibility. Each red one says why
/// in one sentence and has a Fix button, because none of them can be fixed from the phone.
private struct ReadyForAwayGroup: View {
    @ObservedObject private var remote = RemoteServer.shared
    @State private var check = AwayCheck.now()
    private let clock = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        Group_(title: "Ready for away?") {
            Row(title: check.ready ? "Works away from home ✓" : "Only works on home Wi-Fi for now",
                hint: check.ready ? "Your iPhone can reach, see, and control this Mac from anywhere." : "Fix the red ones before you leave. They can't be fixed from your phone.") { EmptyView() }
            tick("Reachable from outside", ok: check.reachable, why: check.reachWhy) {
                if remote.mode == .off {
                    Button("Turn on") { remote.mode = .view; refresh() }
                } else if AwayCheck.anywhereSetting != false {
                    Button("Check again") {
                        PortMap.udp.stop(); PortMap.tcp.stop()
                        CloudPresence.shared.openDoors()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { refresh() }
                    }
                }
            }
            if !check.screen || !check.control {
                Row(title: "Let your iPhone see and control this Mac", hint: "Needs Screen Recording and Accessibility. You can't grant these from your phone later.") {
                    Button("Allow both") { Task { await Permissions.shared.askRemoteControl(); refresh() } }.buttonStyle(.borderedProminent)
                }
            }
            tick("Screen Recording", ok: check.screen, why: "Without it your iPhone sees a blank screen.") {
                Button("Fix") { fix(.screen, asked: "perm.screen.asked") }
            }
            // macOS only applies Screen Recording after Triage restarts, so a switch turned on in System Settings
            // still reads as off here until then. Offer the restart right where the red tick is.
            if !check.screen && UserDefaults.standard.bool(forKey: "perm.screen.asked") {
                Row(title: "Turned it on already?", hint: "macOS applies Screen Recording only after Triage reopens. If it still shows off after that, remove Triage from the list in System Settings with the minus button, then press Fix again.") {
                    Button("Reopen Triage") { Self.reopen() }.buttonStyle(.borderedProminent)
                }
            }
            tick("Accessibility", ok: check.control, why: "Without it your iPhone can watch but can't click or type.") {
                Button("Fix") { fix(.accessibility, asked: "perm.ax.asked") }
            }
        }
        .onReceive(clock) { _ in refresh() }
    }

    private func refresh() { check = AwayCheck.now() }

    /// Quits and opens this same copy of Triage again a moment later.
    static func reopen() {
        let path = Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "'\\''")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; /usr/bin/open '\(path)'"]
        try? p.run()
        NSApp.terminate(nil)
    }

    /// Asks the first time; after that macOS won't ask again, so open the right pane in System Settings.
    private func fix(_ p: Perm, asked: String) {
        if UserDefaults.standard.bool(forKey: asked) { p.openSettings() }
        else { Task { await Permissions.shared.ask(p); refresh() } }
    }

    private func tick<Fix: View>(_ title: String, ok: Bool, why: String, @ViewBuilder fix: () -> Fix) -> some View {
        let button = fix()
        return Row(title: title, hint: ok ? nil : why) {
            HStack(spacing: 10) {
                if !ok { button }
                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 16)).foregroundStyle(ok ? Theme.good : Theme.heat)
                    .accessibilityLabel(ok ? "Ready" : "Not ready")
            }
        }
    }
}

// MARK: - AI alerts

private struct AIAlertsGroup: View {
    @ObservedObject private var ai = AIAlerts.shared
    @ObservedObject private var remote = RemoteServer.shared
    @State private var said: String?

    var body: some View {
        Group_(title: "AI alerts") {
            Row(title: "The triage command", hint: ai.installedAt.map { "Installed at \($0.replacingOccurrences(of: NSHomeDirectory(), with: "~"))" }
                    ?? "Not installed yet. It goes in /usr/local/bin if you can write there, otherwise ~/.local/bin. No password needed.") {
                if ai.installedAt == nil {
                    Button("Install command") { said = ai.install() }
                } else {
                    Button("Remove") { ai.uninstall(); said = nil }
                }
            }
            if let said { Row(title: said) { EmptyView() } }
            ConnectAIRows()
            PingPrefsRows()
            CommandRow(title: "Any other agent: put this line in its instructions", text: AIConnect.line)
            CommandRow(title: "Send an alert yourself", text: "\(ai.command) notify \"Waiting at a sign-in\"")
            Row(title: "Try it", hint: ai.last ?? (remote.mode == .off ? "Turn on iPhone access above first, so tapping the alert can open this Mac's screen." : "Sends a test alert to your iPhone.")) {
                Button("Send a test") { ai.sendTest() }
            }
            // The test always goes out; real pings follow the away rule. Say so right here.
            Row(title: AIPrefs.awayRule + (AIPrefs.awaySeconds == 0 ? "" : " Change this under Automatic pings."),
                hint: CloudPresence.shared.canAlert ? nil : "To get alerts with the phone app closed, sign both into the same Apple Account.") { EmptyView() }
        }
    }
}

// What agents may ping you for, your own rule, and quiet hours. Saved choices rewrite every connected tool's skill and note.
private struct PingPrefsRows: View {
    @State private var allow: [String: Bool] = Dictionary(uniqueKeysWithValues: AIPrefs.kinds.map { ($0.id, AIPrefs.allowed($0.id)) })
    @State private var finished = AIPrefs.finished
    @State private var rule = AIPrefs.rule
    @State private var quietOn = AIPrefs.quietOn
    @State private var start = AIPrefs.quietStart
    @State private var end = AIPrefs.quietEnd
    @State private var answer = AIPrefs.answer
    @State private var reply = AIPrefs.reply
    @State private var signin = SignInWatch.on

    private func time(_ m: Binding<Int>) -> Binding<Date> {
        Binding(get: { Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(m.wrappedValue) * 60) },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); m.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0) })
    }

    var body: some View {
        Row(title: "Answer from your phone", hint: "When Claude Code or Codex asks to run something, your phone shows exactly what, with Approve and Deny. It needs Full control, and it only asks your phone while you're away from this Mac. Codex asks you to look at the new hook once, the next time you open it.") {
            Toggle("", isOn: Binding(get: { answer }, set: { answer = $0; AIPrefs.answer = $0 })).labelsHidden().toggleStyle(.switch)
        }
        if answer {
            Row(title: "Send the next instruction", hint: "When one of them finishes while you're away, it waits up to an hour for your reply. Touch this Mac and it lets go.") {
                Toggle("", isOn: Binding(get: { reply }, set: { reply = $0; AIPrefs.reply = $0 })).labelsHidden().toggleStyle(.switch)
            }
        }
        Row(title: "Passwords and admin prompts", hint: "If a password box, a sign-in page, or an admin prompt is waiting and nobody's at this Mac, your phone hears, whichever AI or app brought it up. Triage only sees that it's there and which app it's in, never what's in the box. Codes and CAPTCHAs are caught when the page's name says so, which needs Accessibility turned on for Triage.") {
            Toggle("", isOn: Binding(get: { signin }, set: { signin = $0; SignInWatch.on = $0 })).labelsHidden().toggleStyle(.switch)
        }
        ForEach(AIPrefs.kinds) { k in
            Row(title: AIPrefs.labels[k.id]?.0 ?? k.title, hint: AIPrefs.labels[k.id]?.1) {
                Toggle("", isOn: Binding(get: { allow[k.id] ?? true }, set: { allow[k.id] = $0; AIPrefs.setAllowed(k.id, $0) }))
                    .labelsHidden().toggleStyle(.switch)
            }
        }
        Row(title: "Automatic pings", hint: "Claude Code and Codex ping on their own whenever they stop and wait for you. To keep your desk quiet, they only buzz your phone once you've been away from this Mac for:") {
            AwayPicker()
        }
        Row(title: "When a long task finishes", hint: "Long means more than a few minutes.") {
            Picker("", selection: Binding(get: { finished }, set: { finished = $0; AIPrefs.finished = $0 })) {
                Text("Never").tag("never")
                Text("Only when I ask").tag("asked")
                Text("Always").tag("always")
            }.labelsHidden().frame(width: 170)
        }
        Row(title: "Your own rule", hint: "In your words; it comes before everything above. For example: Never ping me about work repos. Or: Always ping before any git push.") {
            TextField("Optional", text: $rule, onCommit: { AIPrefs.rule = rule })
                .textFieldStyle(.roundedBorder).frame(width: 280)
                .onChange(of: rule) { _, v in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if v == rule { AIPrefs.rule = v } }
                }
        }
        Row(title: "Quiet hours", hint: quietOn ? "Triage holds alerts from \(AIPrefs.hhmm(start)) to \(AIPrefs.hhmm(end)) and sends them when quiet hours end. Triage enforces this itself, whatever the agent does." : "Hold alerts overnight and send them in the morning.") {
            HStack(spacing: 6) {
                if quietOn {
                    DatePicker("", selection: time(Binding(get: { start }, set: { start = $0; AIPrefs.quietStart = $0 })), displayedComponents: .hourAndMinute).labelsHidden()
                    Text("to").foregroundStyle(.secondary)
                    DatePicker("", selection: time(Binding(get: { end }, set: { end = $0; AIPrefs.quietEnd = $0 })), displayedComponents: .hourAndMinute).labelsHidden()
                }
                Toggle("", isOn: Binding(get: { quietOn }, set: { quietOn = $0; AIPrefs.quietOn = $0 })).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}

/// How long the keyboard and mouse have to be still before you count as away: a few usual times, or your own.
struct AwayPicker: View {
    var changed: () -> Void = {}
    @State private var secs = AIPrefs.awaySeconds
    @State private var own = !AIPrefs.awayChoices.contains(AIPrefs.awaySeconds)
    var body: some View {
        HStack(spacing: 6) {
            if own {
                TextField("", value: Binding(get: { secs }, set: { set($0) }), format: .number).frame(width: 60).multilineTextAlignment(.trailing).accessibilityLabel("Seconds away")
                Text("seconds")
            }
            Picker("", selection: Binding(get: { own ? -1 : secs }, set: { v in own = v < 0; if v >= 0 { set(v) } })) {
                ForEach(AIPrefs.awayChoices, id: \.self) { Text(AIPrefs.awayText($0)).tag($0) }
                Text("Custom…").tag(-1)
            }.labelsHidden().frame(width: 130)
        }
    }
    private func set(_ v: Int) { AIPrefs.awaySeconds = v; secs = AIPrefs.awaySeconds; changed() }
}

// "Connect your AI": each AI tool found on this Mac, one button to tell it how to reach the iPhone
private struct ConnectAIRows: View {
    @ObservedObject private var c = AIConnect.shared
    @State private var said: String?
    @State private var tick = 0

    var body: some View {
        if c.connectable.contains(where: { !c.connected.contains($0.id) }) {
            Row(title: "Connect your AI", hint: nil) {
                Button("Connect all") { said = c.connectAll() }
            }
        }
        ForEach(c.tools) { t in
            Row(title: t.name, hint: ([t.hint, t.id == "codex" ? c.codexNote : nil]
                    .compactMap { $0 }.joined(separator: " ")) + (tick > 0 ? "" : "")) {
                if t.file == nil {
                    EmptyView()
                } else if c.connected.contains(t.id) {
                    HStack(spacing: 8) {
                        Text("Connected").font(.ui(size: 12)).foregroundStyle(.green)
                        Button("Disconnect") { c.disconnect(t); said = nil }
                    }
                } else {
                    Button("Connect") { said = c.connect(t) ? "Connected \(t.name)." : "Couldn't write to \(t.name)'s instructions; copy the line below instead." }
                }
            }
        }
        // a visible status line per tool: "Last ping from Claude Code: skipped — you were at the Mac (12:41)"
        ForEach(c.tools.filter { AIPrefs.last($0.name) != nil }) { t in
            let line = AIPrefs.lastLine(t.name) ?? ""
            Row(title: line + (tick > 0 ? "" : "")) {
                Circle().fill(line.contains("skipped") || line.contains("not sent") ? Theme.heat : Theme.good).frame(width: 8, height: 8)
            }
        }
        if let said { Row(title: said) { EmptyView() } }
        Color.clear.frame(height: 0).onReceive(NotificationCenter.default.publisher(for: .aiLastChanged)) { _ in tick += 1 }
    }
}

private struct CommandRow: View {
    let title: String
    let text: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.ui(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                }
            }
            Text(text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke.opacity(0.5)).frame(height: 0.5) }
    }
}

private struct FilesPage: View {
    @AppStorage("files.hidden") private var hidden = false
    @AppStorage("clean.autoEmpty") private var autoEmpty = false
    var body: some View {
        PageHeader(title: "Files", subtitle: "How the file manager starts out.")
        Group_(title: "Browsing") {
            Row(title: "Show hidden files", hint: "Files that start with a dot. ⇧⌘. switches it in any window") {
                Toggle("", isOn: $hidden).labelsHidden().toggleStyle(.switch)
            }
        }
        Group_(title: "Free Up Space") {
            Row(title: "Auto-empty Triage's clears after 7 days", hint: "Clears go to the Trash so you can undo them, and your disk gets the space back when they're emptied. With this on, Triage empties just its own clears a week later. The rest of your Trash is left alone.") {
                Toggle("", isOn: $autoEmpty).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}

private struct ShortcutsPage: View {
    private let keys: [(String, String, String)] = [
        ("Smart Search from any app", "Works anywhere on your Mac", "⌥ Space"),
        ("Search inside Triage", "", "⌘ K"),
        ("Home", "", "⌘ 1"), ("Heart", "", "⌘ 0"), ("Apps", "", "⌘ 2"), ("Files", "", "⌘ 4"),
        ("New folder", "", "⇧⌘ N"), ("Show hidden files", "", "⇧⌘ ."), ("Settings", "", "⌘ ,"),
    ]
    var body: some View {
        PageHeader(title: "Shortcuts", subtitle: "Keys that save you a trip to the mouse.")
        Group_(title: "Keys") {
            ForEach(keys, id: \.0) { k in
                Row(title: k.0, hint: k.1.isEmpty ? nil : k.1) { Text(k.2).font(.ui(size: 12, design: .monospaced)).foregroundStyle(.secondary) }
            }
        }
    }
}

private struct AdvancedPage: View {
    @AppStorage("perf.log") private var perfLog = true
    @ObservedObject private var lid = LidAwake.shared
    @AppStorage("net.introducer") private var introducer = true
    @AppStorage("net.ipv6") private var ipv6 = true
    @AppStorage("net.router") private var router = true
    @AppStorage("remote.fullIdle") private var fullIdle = 0
    @State private var customIdle = false
    @State private var unit = 1
    static let presets = [0, 15, 60, 240, 1440]
    @ObservedObject private var crashes = CrashReports.shared
    @State private var usage = ""
    @State private var confirmReset = false

    var body: some View {
        PageHeader(title: "Advanced", subtitle: "For tinkerers.")
        Group_(title: "Performance") {
            Row(title: "Triage right now", hint: "Its own memory use, the same number Activity Monitor shows") { Text(usage).font(.ui(size: 12, design: .monospaced)) }
            if !Updater.isRelease {   // a developer tool: release builds never show it
                Row(title: "Usage log", hint: "Writes Triage's CPU and memory to TestFiles/perf.log once a minute") { Toggle("", isOn: $perfLog).labelsHidden().toggleStyle(.switch) }
            }
        }
        Group_(title: "Diagnostics") {
            Row(title: "Export diagnostics", hint: "One text file to send when something won't connect: versions, how remote access is set up, which ways in are open, paired phones, and the Connection Log. No key, secrets, or files.") {
                Button("Export…") { Diagnostics.export() }
            }
        }
        Group_(title: "Remote access network") {
            Row(title: "Triage's introducer", hint: "Lets a phone away from home ask this Mac to open the way in, through any router. These take effect when Triage restarts; turn them off only to narrow down a phone that won't connect from away.") {
                Toggle("", isOn: $introducer).labelsHidden().toggleStyle(.switch)
            }
            Row(title: "Use IPv6", hint: "Direct connections over IPv6, the most reliable way on cellular when your internet has it.") {
                Toggle("", isOn: $ipv6).labelsHidden().toggleStyle(.switch)
            }
            Row(title: "Ask the router to open ports", hint: "UPnP and NAT-PMP. Harmless when the router ignores it.") {
                Toggle("", isOn: $router).labelsHidden().toggleStyle(.switch)
            }
            Row(title: "Restart Triage", hint: "Applies the switches above.") {
                Button("Restart") {
                    let path = Bundle.main.bundleURL.path
                    // the path goes in as its own argument ($0), never spliced into the shell text
                    let p = Process(); p.launchPath = "/bin/sh"; p.arguments = ["-c", "sleep 1; open \"$0\"", path]
                    try? p.run(); NSApp.terminate(nil)
                }
            }
        }
        if LidAwake.hasLid {
            Group_(title: "Lid") {
                Row(title: "Stay reachable with the lid closed", hint: lid.note.isEmpty
                    ? "While it's plugged in, closing the lid won't sleep this Mac, so your phone can still reach it. On battery, or with Triage closed, it sleeps as usual. Asks for your password once."
                    : lid.note) {
                    Toggle("", isOn: Binding(get: { lid.on }, set: { lid.set($0) })).labelsHidden().toggleStyle(.switch)
                }
            }
        }
        Group_(title: "Security") {
            Row(title: "Full control turns off after", hint: "With no phone connected for this long, Full control drops to View only, so a lost phone can look but not click. The Connection Log notes when it happens.") {
                VStack(alignment: .trailing, spacing: 6) {
                    Picker("", selection: Binding(get: { Self.presets.contains(fullIdle) && !customIdle ? fullIdle : -1 },
                                                  set: { v in customIdle = v == -1; if v != -1 { fullIdle = v } else if fullIdle == 0 { fullIdle = 30 } })) {
                        Text("Never").tag(0); Text("15 minutes").tag(15); Text("1 hour").tag(60); Text("4 hours").tag(240); Text("1 day").tag(1440)
                        Text("Custom…").tag(-1)
                    }
                    .labelsHidden().frame(width: 140)
                    if customIdle || !Self.presets.contains(fullIdle) {
                        // a number and a unit, saved as you type
                        HStack(spacing: 6) {
                            TextField("", value: Binding(get: { fullIdle / unit }, set: { fullIdle = max(1, min($0, 525_600 / unit)) * unit }), format: .number)
                                .frame(width: 56).multilineTextAlignment(.trailing)
                            Picker("", selection: Binding(get: { unit }, set: { u in let n = max(1, fullIdle / unit); unit = u; fullIdle = n * u })) {
                                Text("minutes").tag(1); Text("hours").tag(60); Text("days").tag(1440)
                            }
                            .labelsHidden().frame(width: 96)
                        }
                    }
                }
            }
        }
        if CrashReports.available {
            Group_(title: "Crash reports") {
                Row(title: "Send a report after a crash", hint: "The kind of error, where in Triage's code, and version numbers. Never file names, screenshots, or anything you typed.") {
                    Picker("", selection: Binding(get: { crashes.choice }, set: { crashes.choice = $0 })) {
                        ForEach(CrashReports.Choice.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().frame(width: 120)
                }
            }
        }
        Group_(title: "Reset") {
            Row(title: "Reset all settings", hint: "Theme, menu bar, and panel choices. Files, servers, and your signature stay.") {
                Button("Reset…") { confirmReset = true }
            }
        }
        .onAppear {
            usage = String(format: "%.0f MB", PerfLog.footprintMB())
            unit = fullIdle > 0 && fullIdle % 1440 == 0 ? 1440 : fullIdle > 0 && fullIdle % 60 == 0 ? 60 : 1
        }
        .confirmationDialog("Reset all Triage settings?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) {
                for k in ["theme.id", "theme.accent", "theme.mode", "theme.density", "theme.text", "theme.motion", "theme.chrome", "theme.glow",
                          "bar.items", "bar.icon", "panel.tab", "heart.rate", "heart.bgrate", "files.hidden", "perf.log"] {
                    UserDefaults.standard.removeObject(forKey: k)
                }
                let s = ThemeStore.shared
                s.themeID = "apple"; s.accentHex = ""; s.mode = "auto"; s.density = "comfortable"; s.textScale = 1; s.chromeOn = true; s.glowOn = true
                s.followSystemMotion()
            }
        }
    }
}


/// Settings › Advanced › Export diagnostics: one text file with what's needed to see why something isn't working.
/// No license key, pairing secrets, or files; the paired phones' names and this Mac's addresses are in it.
enum Diagnostics {
    static func build() -> String {
        let r = RemoteServer.shared
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var out = [String]()
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        out.append("Triage diagnostics · \(f.string(from: Date())) \(TimeZone.current.identifier)")
        out.append("Triage \(v) for Mac · macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(ProcessInfo.processInfo.processorCount) cores")
        out.append("")
        out.append("License")
        out.append("  \(License.shared.state)")
        out.append("")
        out.append("Remote access")
        out.append("  Mode \(r.mode.rawValue) · reach from anywhere \(r.reachAnywhere ? "on" : "off") · \(r.listening ? "listening on \(r.port)" : "not listening")")
        out.append("  Status: \(r.status)")
        let idle = RemoteServer.fullControlIdleMinutes
        out.append("  Full control turns off after \(idle > 0 ? "\(idle) min" : "never")")
        out.append("  Router: UDP \(PortMap.udp.mapped.map { "\($0.host):\($0.port)" } ?? "not forwarded") · TCP \(PortMap.tcp.mapped.map { "\($0.host):\($0.port)" } ?? "not forwarded")")
        out.append("  Introducer \(Introducer.shared.connected ? "connected" : "not connected")")
        let v6 = NetAddrs.publicV6()
        out.append("  IPv6: \(v6.isEmpty ? "none" : v6.joined(separator: ", "))")
        out.append("  Options: introducer \(NetOptions.introducer ? "on" : "off") · IPv6 \(NetOptions.ipv6 ? "on" : "off") · router ports \(NetOptions.router ? "on" : "off")")
        out.append("")
        out.append("Paired phones")
        for d in r.devices { out.append("  \(d.name) · \(d.os ?? "?") \(d.model ?? "") · paired \(f.string(from: d.paired))\(d.lastSeen.map { " · last seen \(f.string(from: $0))" } ?? "")") }
        out.append("")
        out.append("Connection Log (newest first)")
        for e in r.log { out.append("  \(f.string(from: e.t))  \(e.device)  \(e.action)") }
        return out.joined(separator: "\n") + "\n"
    }

    static func export() {
        let p = NSSavePanel()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HHmm"
        p.nameFieldStringValue = "Triage diagnostics \(f.string(from: Date())).txt"
        p.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        guard p.runModal() == .OK, let url = p.url else { return }
        do { try build().write(to: url, atomically: true, encoding: .utf8); NSWorkspace.shared.activateFileViewerSelecting([url]) }
        catch { NSSound.beep() }
    }
}
