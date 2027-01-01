import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    /// The raw names are stored and linked to, so they stay as they were; `title` is what people read.
    enum Section: String, CaseIterable, Identifiable {
        case appearance = "Appearance", phone = "iPhone", alerts = "Alerts", menubar = "Menu Bar", files = "Files", ai = "AI"
        case privacy = "Privacy & Permissions", advanced = "Advanced", plan = "License"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .phone: return "Phone"
            case .menubar: return "Menu bar"
            case .privacy: return "Privacy"
            case .plan: return "Plan"
            default: return rawValue
            }
        }
        var icon: (kit: String, symbol: String) {
            switch self {
            case .appearance: return ("appearance", "paintpalette")
            case .phone: return ("phone", "iphone.gen3")
            case .alerts: return ("alerts", "bell")
            case .menubar: return ("computer", "menubar.rectangle")
            case .files: return ("files", "folder")
            case .ai: return ("ai", "text.bubble")
            case .privacy: return ("lock", "hand.raised")
            case .advanced: return ("settings", "gearshape")
            case .plan: return ("plan", "creditcard")
            }
        }
        /// Where a section from an earlier version lives now.
        static func of(_ raw: String) -> Section {
            if let s = Section(rawValue: raw) { return s }
            return raw == "Connection Log" ? .phone : ["General", "Heart & Readings", "Shortcuts", "Updates"].contains(raw) ? .advanced : .appearance
        }
    }

    /// A page of the main window (true), as on the PC; the old separate window otherwise.
    var embedded = false
    @AppStorage("settings.section") private var section = Section.appearance.rawValue
    /// The part of the page to scroll to (Guide.go).
    @AppStorage("settings.jump") private var jump = ""
    @Environment(\.narrow) private var narrow

    var body: some View {
        let now = Section.of(section)
        ScrollViewReader { far in
            Group { if embedded, let own = Skins.current.settings(parts(now)) { own } else { both(now) } }
                .onChange(of: jump, initial: true) { _, j in
                    guard !j.isEmpty else { return }
                    jump = ""
                    // the page it's on has to be there first
                    for wait in [0.25, 0.7] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { withAnimation(.easeOut(duration: 0.2)) { far.scrollTo("part " + j, anchor: .top) } } }
                }
        }
    }

    private func parts(_ now: Section) -> SettingsParts {
        let lines = Section.allCases.map { s in
            SettingsParts.Line(id: s.rawValue, title: s.title, icon: s.icon.kit, symbol: s.icon.symbol, on: s == now, pick: { section = s.rawValue })
        }
        return SettingsParts(lines: lines, title: now.title, page: AnyView(VStack(alignment: .leading, spacing: 18) { page(now) }.frame(maxWidth: .infinity, alignment: .leading)))
    }

    private func both(_ now: Section) -> some View {
        let m = Skins.current.metrics
        return VStack(alignment: .leading, spacing: 10) {
            PageHead(title: "Settings")
            if m.settingsTabs { tabbed(now) } else {
            HStack(alignment: .top, spacing: narrow ? 20 : 32) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) { ForEach(Section.allCases) { s in line(s, on: s == now) } }
                }
                .frame(width: narrow ? 154 : 168)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) { page(now) }
                        .padding(.bottom, 30).padding(.trailing, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(now)
            }
            }
        }
        .padding(.horizontal, m.pad).padding(.top, m.top)
        .frame(maxWidth: m.widest == .infinity ? .infinity : m.widest + m.pad * 2, alignment: .topLeading)
        .frame(width: embedded ? nil : 860.d, height: embedded ? nil : 620.d)
        .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil, alignment: .topLeading)
    }

    /// One sheet with its sections along the top.
    private func tabbed(_ now: Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Skins.current.choice(ChoiceParts(options: Section.allCases.enumerated().map { i, s in
                ChoiceParts.Option(id: i, label: s.title, symbol: nil, on: s == now) { section = s.rawValue }
            }, iconOnly: false)).zIndex(1)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { page(now) }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(now).glass(0, .float)
        }
        .padding(.bottom, m0.pad)
    }
    private var m0: Metrics { Skins.current.metrics }

    private func line(_ s: Section, on: Bool) -> some View {
        Button { section = s.rawValue } label: {
            HStack(spacing: 10) {
                Icon(kit: s.icon.kit, s.icon.symbol, on: on, size: 20).foregroundStyle(Theme.on(on, on ? Theme.accent : Theme.ink2))
                Text(s.title).font(.ui(size: 13, weight: on ? .semibold : .regular)).foregroundStyle(on ? Theme.selectionText : Theme.ink).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 32.d).rowLook(on).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func page(_ s: Section) -> some View {
        switch s {
        case .appearance: AppearancePage()
        case .phone: IPhonePage(); ConnectionLogPage()
        case .alerts: AlertsPage()
        case .menubar: MenuBarPage()
        case .files: FilesPage()
        case .ai: ProGate(Pro.isUnlocked ? nil : "AI alerts") { ConnectorGroup(); AIAlertsGroup(); ScriptsGroup(); WebhooksGroup() }
        case .privacy: PermissionsView(embedded: true)
        case .advanced: StartupGroup(); UpdatesGroup(); ReadingsGroup(); ShortcutsGroup(); AdvancedPage(); ContactGroup()
        case .plan: LicensePage()
        }
    }
}

// MARK: - Building blocks

private struct Group_<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Heading(title, note: note)
                .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 0) { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(12)
        .id("part " + title)
    }
}

private struct Row<Trailing: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(size: 13)).fixedSize(horizontal: false, vertical: true)
                if let hint, !hint.isEmpty { Text(hint).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 8).padding(.horizontal, 14).frame(minHeight: 48)
        .overlay(alignment: .top) { Hairline().padding(.horizontal, 14) }
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @ObservedObject var store = ThemeStore.shared
    @State private var open = ThemeStore.shared.wheel
    private let accents: [String] = ["", "0A84FF", "5E5CE6", "BF5AF2", "FF375F", "FF453A", "FF9F0A", "FFD60A", "30D158", "64D2FF", "8E8E93"]

    private let grounds: [String] = ["", "FFFFFF", "F4E8CF", "DCE9DF", "CFE0F4", "F8D3DF", "4A2C2A", "0F3B3A", "12264F", "2D1B45", "3A3A3C", "000000"]

    /// A new color redraws all of Triage, this page too: come back to where you were.
    private func stay(_ part: String) { UserDefaults.standard.set(part, forKey: "settings.jump") }

    /// A row of colors, and a wheel for any other. `id` is what the wheel belongs to while it's open.
    @ViewBuilder private func colorRow(_ title: String, _ hint: String, _ id: String, _ colors: [String], _ now: String, _ set: @escaping (String) -> Void) -> some View {
        Row(title: title, hint: hint) {
            swatches(colors, selection: Binding(get: { now }, set: { set($0); stay("Colors") }), wheel: id)
        }
        if open == id {
            HStack { Spacer(minLength: 0); ColorWheel(now.isEmpty ? NSColor(store.accent).usingColorSpace(.sRGB).map { RGB(Int($0.redComponent * 255), Int($0.greenComponent * 255), Int($0.blueComponent * 255)).hex } ?? "" : now, ink: Theme.ink, edge: Theme.stroke) { set($0); stay("Colors") } }
                .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 14)
        }
    }

    private func swatches(_ colors: [String], selection: Binding<String>, wheel: String) -> some View {
        HStack(spacing: 8) {
            ForEach(colors, id: \.self) { hex in
                Button { selection.wrappedValue = hex } label: {
                    Circle()
                        .fill(hex.isEmpty ? AnyShapeStyle(AngularGradient(colors: [.green, .blue, .pink, .orange, .green], center: .center)) : AnyShapeStyle(Color(hexString: hex) ?? .gray))
                        .frame(width: 20, height: 20)
                        .overlay(Circle().stroke(Theme.ink, lineWidth: selection.wrappedValue == hex ? 2 : 0).padding(-3))
                }
                .buttonStyle(.plain)
                .help(hex.isEmpty ? "Theme's own" : "#\(hex)").accessibilityLabel(hex.isEmpty ? "Theme's own" : "Color \(hex)")
            }
            let mine = !selection.wrappedValue.isEmpty && !colors.contains(selection.wrappedValue)
            Button { open = open == wheel ? "" : wheel; store.wheel = open } label: {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)).frame(width: 24, height: 24)
                    .overlay(Circle().fill(mine ? Color(hexString: selection.wrappedValue) ?? .white : .white).frame(width: 11, height: 11))
                    .overlay(Circle().stroke(Theme.ink, lineWidth: mine ? 2 : 0).padding(-3))
            }
            .buttonStyle(.plain).help("Any color").accessibilityLabel("Any color, with a wheel")
        }
    }

    private func paper(_ id: String, _ title: String, _ what: String) -> some View {
        let on = store.paper == id, edge = RoundedRectangle(cornerRadius: min(8, Skins.current.metrics.radius))
        return Button {
            if id == "own" && (store.paper == "own" || !FileManager.default.fileExists(atPath: Ground.own.path)) { Ground.choose() } else { store.paper = id }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                ZStack {
                    Theme.bg
                    if let i = PaperThumb.of(id) { Image(nsImage: i).resizable().scaledToFill().frame(width: 124, height: 78).clipped().modifier(Kept(on: id == "own")) }
                    else { Icon(id.isEmpty ? "xmark" : "photo", size: 18).foregroundStyle(Theme.ink2) }
                }
                .frame(width: 124, height: 78).clipShape(edge).overlay(edge.strokeBorder(on ? Theme.ink : Theme.stroke, lineWidth: on ? 2.5 : 1))
                Text(title).font(.ui(size: 12, weight: on ? .semibold : .regular)).foregroundStyle(Theme.ink).lineLimit(1)
            }
            .frame(width: 124)
        }
        .buttonStyle(.plain).help(what).accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func showToggle(_ title: String, _ id: String) -> some View {
        Row(title: title) {
            Toggle("", isOn: Binding(get: { store.shown(id) }, set: { on in if on { store.hidden.remove(id) } else { store.hidden.insert(id) } }))
                .noLabel().toggleStyle(.skinSwitch)
        }
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 12)], spacing: 12) {
            ForEach(AppTheme.all) { t in
                Button { store.themeID = t.id; store.accentHex = "" } label: { ThemeTile(theme: t, selected: store.themeID == t.id) }
                    .buttonStyle(.plain)
                    .overlay(alignment: .topTrailing) { if !Pro.allowsTheme(t.id) { Icon("lock.fill").font(.system(size: 10)).padding(6).foregroundStyle(Theme.ink2) } }
                    .help(t.about)
            }
        }
        Text(store.current.about).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
        if !Pro.allowsTheme(store.themeID) { ProLocked(feature: "Every theme", compact: true) }
        if let own = Skins.current.choices() { own }

        Group_(title: "Look") {
            let fixed = store.current.scheme != nil || !store.backHex.isEmpty
            Row(title: "Light and dark", hint: store.current.scheme != nil ? "This theme comes in one" : fixed ? "Follows your background color" : "Auto follows your Mac") {
                ThemeSegments(selection: Binding(get: { store.lightOrDark }, set: { store.mode = $0 }), options: [("auto", "Auto"), ("light", "Light"), ("dark", "Dark")])
                    .frame(width: 220.d).disabled(fixed).opacity(fixed ? 0.5 : 1)
            }
            Row(title: "Density", hint: "Touch makes every control bigger") {
                ThemeSegments(selection: $store.density, options: [("compact", "Compact"), ("comfortable", "Comfortable"), ("touch", "Touch")]).frame(width: 300.d)
            }
            Row(title: "Text size", hint: "\(Int(store.textScale * 100))%") {
                Slide(value: $store.textScale, in: 0.85...1.3, step: 0.05).frame(width: 220.d)
            }
        }
        Group_(title: "Colors") {
            colorRow("Background", "Panels shift with it. If words would be hard to read on a color, Triage uses its nearest readable shade", "back", grounds, store.backHex) { store.backHex = $0 }
            colorRow("All buttons", "One color for buttons, switches, and highlights. The first uses the theme's own", "all", accents, store.accentHex) { store.accentHex = $0; store.buttonHex = ""; store.highlightHex = "" }
            colorRow("Buttons and switches", "Their own color; the first follows All buttons", "buttons", accents, store.buttonHex) { store.buttonHex = $0 }
            colorRow("Highlights", "Icons, selection, and chart lines; the first follows All buttons", "marks", accents, store.highlightHex) { store.highlightHex = $0 }
            Row(title: "Invert colors", hint: store.invert == "full" ? "Everything, like a photo negative" : store.invert == "smart" ? "Light and dark trade places. Pictures stay as they are" : "Trade light for dark, or turn every color over") {
                ThemeSegments(selection: $store.invert, options: [("", "Off"), ("smart", "Light and dark"), ("full", "Everything")]).frame(width: 300.d)
            }
            if !(store.backHex + store.accentHex + store.buttonHex + store.highlightHex + store.invert).isEmpty {
                Row(title: "Back to the theme's own", hint: "Undoes every color above") {
                    Button("Use Theme Colors") { store.wheel = ""; open = ""; store.invert = ""; store.backHex = ""; store.accentHex = ""; store.buttonHex = ""; store.highlightHex = ""; stay("Colors") }
                }
            }
        }
        Group_(title: "Wallpaper", note: "Ours are drawn in your theme's colors. Faint enough that words stay easy to read.") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 12)], alignment: .leading, spacing: 12) {
                paper("", "None", "No wallpaper")
                ForEach(Ground.papers) { paper($0.id, $0.title, $0.what) }
                paper("own", store.paper == "own" ? "Change Yours…" : "Your Own…", "Any picture on this Mac")
            }
            .padding(.horizontal, 14).padding(.bottom, 12)
            if !store.paper.isEmpty {
                Row(title: "How strong", hint: "All the way up is as strong as it gets with words still readable") {
                    Slide(value: $store.paperStrength, in: 0...1, step: 0.1).frame(width: 220.d)
                }
            }
        }
        let extras = Skins.current.extras
        if !extras.isEmpty {
            Group_(title: "Extras", note: "Only in this theme. Nothing you need depends on them.") { ForEach(extras) { ExtraRow(extra: $0) } }
        }
        Group_(title: "Motion and frame") {
            if Skins.current.ownFrame { Row(title: "The theme's own window frame", hint: "Its title bar and window buttons, instead of your Mac's") { Toggle("The theme's own window frame", isOn: $store.chromeOn).noLabel().toggleStyle(.skinSwitch) } }
            if Skins.current.glows { Row(title: "Glow", hint: "The soft light around bright lines and words") { Toggle("Glow", isOn: $store.glowOn).noLabel().toggleStyle(.skinSwitch) } }
            Row(title: "Reduce motion", hint: "Follows your Mac until you change it. The heart line stands still.") { Toggle("Reduce motion", isOn: $store.reduceMotion).noLabel().toggleStyle(.skinSwitch) }
        }
        Group_(title: "Show in the sidebar") {
            ForEach(Nav.all.filter { $0.id != "home" }) { showToggle($0.title, "rail.\($0.id)") }
        }
        Group_(title: "Show on Home") {
            ForEach(Skins.current.homeParts) { showToggle($0.title, "home.\($0.id)") }
        }
    }
}

private struct Kept: ViewModifier { let on: Bool; func body(content: Content) -> some View { if on { content.natural() } else { content } } }

/// The little wallpapers in Settings, kept while this theme and these colors are on.
private enum PaperThumb {
    private static var made: [String: NSImage] = [:], of = ""
    static func of(_ id: String) -> NSImage? {
        guard !id.isEmpty else { return nil }
        let s = ThemeStore.shared, now = s.revision + s.invert + "\(s.ownStamp)"
        if now != of { made = [:]; of = now }
        if let i = made[id] { return i }
        let dark = s.scheme == .dark || s.scheme == nil && NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        guard let c = Ground.image(id, wide: true, dark: dark, small: true) else { return nil }
        let i = NSImage(cgImage: c, size: .zero); made[id] = i
        return i
    }
}

private struct ExtraRow: View {
    let extra: Extra
    @State private var on = false
    var body: some View {
        Row(title: extra.title, hint: extra.text) {
            Toggle(extra.title, isOn: Binding(get: { on }, set: { on = $0; UserDefaults.standard.set($0, forKey: "extra.\(extra.id)"); ThemeStore.shared.wear() })).noLabel().toggleStyle(.skinSwitch)
        }
        .onAppear { on = extra.on }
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
                Text(theme.name).font(.ui(size: 12, weight: .semibold)).foregroundStyle(selected ? Theme.selectionText : Theme.ink).lineLimit(1)
                Text(theme.era).font(.ui(size: 11)).foregroundStyle(selected ? Theme.selectionText.opacity(0.85) : Theme.ink2).lineLimit(2, reservesSpace: true)
            }
            .padding(8)
        }
        .background(selected ? Theme.selection : .clear)
        .clipShape(RoundedRectangle(cornerRadius: min(10, Skins.current.metrics.radius), style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: min(10, Skins.current.metrics.radius), style: .continuous).strokeBorder(selected ? Theme.accent : Theme.stroke, lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())          // the empty space beside its name picks it too
        .accessibilityElement(children: .combine).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Other pages

private struct StartupGroup: View {
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @AppStorage("tour.seen") private var tourSeen = false

    var body: some View {
        Group_(title: "Startup") {
            Row(title: "Open at login", hint: loginError ?? "Starts quietly in the menu bar") {
                Toggle("", isOn: Binding(get: { login }, set: { on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginError = nil }
                    catch { loginError = "macOS said no: \(error.localizedDescription)" }
                    UserDefaults.standard.set(!on, forKey: "login.turnedOff")      // turned off by you: never switched back on
                    login = SMAppService.mainApp.status == .enabled
                })).noLabel().toggleStyle(.skinSwitch)
            }
            Row(title: "Show the welcome tour again", hint: "Next time Triage opens") {
                Button("Show") { tourSeen = false }
            }
        }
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
                case .available: Button("Update now") { u.install() }.buttonStyle(.main)
                case .building, .checking:
                    if let p = u.progress { ProgressBar(value: p).frame(width: 160) }
                    else { Busy("Working on it…") }
                case .failed: HStack { if Updater.buildsFromSource { Button("Show log") { NSWorkspace.shared.open(u.log) } }; Button("Try again") { Task { await u.check() } } }
                default: Button("Check now") { Task { await u.check() } }
                }
            }
            Row(title: "Update automatically", hint: Updater.buildsFromSource ? "Downloads new versions from GitHub, builds them with your Xcode signing, and reopens Triage"
                                                                            : "Triage checks for new versions and installs them for you") {
                Toggle("", isOn: Binding(get: { u.automatic }, set: { u.automatic = $0 })).noLabel().toggleStyle(.skinSwitch)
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
        Group_(title: "In the menu bar", note: "What sits at the top of your screen. Right now: \(MenuBarText.compose(SystemMonitor.shared, items: items, icon: false))") {
            ForEach(BarItem.allCases) { item in
                Row(title: item.title) {
                    Toggle("", isOn: Binding(get: { on.contains(item.rawValue) }, set: { _ in items = BarItem.toggle(item, in: items) }))
                        .noLabel().toggleStyle(.skinSwitch)
                }
            }
            Row(title: "The heart") { Toggle("", isOn: $showIcon).noLabel().toggleStyle(.skinSwitch) }
        }
        Group_(title: "Panel") {
            Row(title: "Opens on") {
                ThemeSegments(selection: $tab, options: [("vitals", "Vitals"), ("net", "Connectivity"), ("sound", "Sound")]).frame(width: 320.d)
            }
        }
    }
}

private struct ReadingsGroup: View {
    @AppStorage("heart.rate") private var rate = 1.5
    @AppStorage("heart.bgrate") private var bgRate = 5.0

    var body: some View {
        Group_(title: "Readings", note: "How often Triage checks your Mac. Slower uses less battery.") {
            Row(title: "While a window is open", hint: "Every \(rate.formatted()) seconds") {
                ThemeSegments(selection: $rate, options: [(1.0, "1 s"), (1.5, "1.5 s"), (3.0, "3 s")]).frame(width: 220.d)
            }
            Row(title: "In the background", hint: "Menu bar numbers update at this pace") {
                ThemeSegments(selection: $bgRate, options: [(5.0, "5 s"), (15.0, "15 s"), (60.0, "60 s")]).frame(width: 220.d)
            }
        }
    }
}

private struct IPhonePage: View {
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var cloud = CloudPresence.shared
    @State private var showSetup = false
    @State private var showInvite = false

    var body: some View {
        Heading(remote.phoneTitle)
        Text("Check on this Mac from your phone: vitals, files, and apps. Everything stays between the two of them, encrypted end to end.").font(.ui(size: 13)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
        Button { showSetup = true } label: { Text("Get a tap on your phone when Claude Code needs you") }
        .buttonStyle(.quiet)
        .sheet(isPresented: $showSetup) { AISetupSheet().themedPanel() }
        .sheet(isPresented: $showInvite) { InviteSheet().themedPanel() }
        Group_(title: "Remote access") {
            Row(title: "Your phone can", hint: remote.mode == .full ? "Quit apps and move files to the Trash. Every action is logged below."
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
                    Toggle("", isOn: $remote.reachAnywhere).noLabel().toggleStyle(.skinSwitch)
                }
            }
            if remote.pairingBlocked {
                Row(title: "Pairing is off", hint: "Someone typed too many wrong codes, so new iPhones can't pair. Phones already paired still connect.") {
                    Button("Turn pairing back on") { remote.resumePairing() }
                }
            }
            if remote.exposed { Row(title: "From anywhere", hint: PortMap.tcp.mapped.map { "Ready. Your router forwards \($0.host):\($0.port) to this Mac, so paired iPhones connect from anywhere." }
                    ?? "Home Wi-Fi only for now: your router isn't letting phones in from outside. Turn on UPnP in your router's app.") {
                Text(cloud.status).font(.ui(size: 12)).foregroundStyle(Theme.ink2).multilineTextAlignment(.trailing).frame(maxWidth: 360, alignment: .trailing)
            } }
            if remote.exposed { Row(title: "Pair from anywhere", hint: "For a phone that isn't on this Wi-Fi and has no iCloud (Android): a one-time code, good for 10 minutes.") {
                Button("Show a code") { showInvite = true }
            } }
            if remote.mode != .off { Row(title: "Stay reachable", hint: "This Mac never goes to sleep while iPhone access is on, so your iPhone can always get in. The screen still turns off. A MacBook with its lid closed sleeps anyway unless it's plugged in with a display attached.") {
                Toggle("", isOn: Binding(get: { remote.keepAwake }, set: { remote.setKeepAwake($0, by: "This Mac") })).noLabel().toggleStyle(.skinSwitch)
            } }
            Row(title: "Status", hint: nil) {
                HStack(spacing: 6) {
                    Circle().fill(remote.listening ? (remote.connected.isEmpty ? Color.orange : Color.green) : Theme.ink2).frame(width: 8, height: 8)
                    Text(remote.status).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                }
            }
        }
        ReadyForAwayGroup()
        GetPhoneCard()
        Group_(title: "Paired phones") {
            if remote.devices.isEmpty {
                Row(title: "None yet", hint: "Open Triage on your iPhone or Android phone. This Mac shows a 6-digit code to type in.") { EmptyView() }
            }
            ForEach(remote.devices) { d in
                Row(title: d.name, hint: (d.model.map { "\($0) · " } ?? (d.isAndroid ? "Android · " : ""))
                        + "Paired \(d.paired.formatted(date: .abbreviated, time: .omitted))"
                        + (d.lastSeen.map { " · last seen \($0.formatted(.relative(presentation: .named)))" } ?? "")) {
                    HStack(spacing: 10) {
                        Icon(d.symbol).foregroundStyle(Theme.ink2)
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
        if remote.mode == .full && !remote.devices.isEmpty { TerminalGroup() }
    }
}

/// Settings › Phone › Terminal: which phones may open this Mac's command line. Off until it's turned on here, one phone at a time.
private struct TerminalGroup: View {
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var term = PocketTerminal.shared
    @State private var tick = 0
    var body: some View {
        let _ = tick
        Group_(title: "Terminal", note: "This Mac's command line on your phone, under Tools. Whoever opens it can do anything you can do here, so the phone asks for Face ID, a fingerprint, or its passcode every time, and this Mac checks the answer.") {
            ForEach(remote.devices) { d in
                let on = TermAccess.on(d.id)
                Row(title: d.name, hint: d.viewOnly == true ? "This phone has View only." : !on ? "Off" : TermAccess.waiting(d.id) ? "On. Open Tools › Terminal on it to finish." : "On") {
                    Toggle(d.name, isOn: Binding(get: { on && d.viewOnly != true }, set: { TermAccess.set(d.id, $0); remote.record(d.name, $0 ? "Terminal turned on" : "Terminal turned off"); tick += 1 }))
                        .noLabel().toggleStyle(.skinSwitch).disabled(d.viewOnly == true)
                }
            }
            if term.running > 0 {
                Row(title: term.running == 1 ? "1 terminal is running" : "\(term.running) terminals are running", hint: "They keep going when the phone goes away.") { Button("End All") { term.end() } }
            }
        }
    }
}

// MARK: - Alerts

/// When to speak up: the same numbers as the small marks on every reading.
private struct AlertsPage: View {
    @State private var tick = 0
    @State private var said: String?
    @AppStorage("watch.sound") private var sound = true
    private let names = ["disk": "Storage has", "mem": "Memory is", "hot": "Heat is", "cpu": "Processor is", "battery": "Battery is", "heart": "Heart rate is", "net": "The internet is"]

    var body: some View {
        let w = Watch.shared, _ = tick
        Group_(title: "Speak up when", note: "These are the small marks you see on every line. You hear about it once, then not again until it has calmed down.") {
            ForEach(["disk", "mem", "hot", "cpu", "battery", "heart", "net"].compactMap { WatchKind.of($0) }, id: \.id) { AlertLine(kind: $0, name: names[$0.id] ?? $0.title) { do { said = try Watch.shared.act($0) } catch { said = nil }; tick += 1 } }
        }
        Group_(title: "How", note: "Quiet hours in Settings › AI hold these for your phones too. If the internet is down, your phones hear about it once it's back.") {
            Row(title: "Send alerts to my phone", hint: !Pro.isUnlocked ? "Part of the full version. Alerts still show on this Mac." : RemoteServer.shared.devices.isEmpty ? "No phone is paired yet. Alerts still show on this Mac." : "iPhone, iPad, and Android, even with Triage closed.") {
                Toggle("Send alerts to my phone", isOn: Binding(get: { w.toPhones }, set: { _ = try? w.act("phones:\($0 ? 1 : 0)"); tick += 1 })).noLabel().toggleStyle(.skinSwitch)
            }
            Row(title: "Play a sound") { Toggle("Play a sound", isOn: $sound).noLabel().toggleStyle(.skinSwitch) }
            if w.waitingCount > 0 { Row(title: "\(w.waitingCount) alert\(w.waitingCount == 1 ? "" : "s") waiting to go out", hint: AIPrefs.quietNow() ? "Held until your quiet hours end." : "This Mac couldn't reach your phones. It keeps trying for 12 hours.") { EmptyView() } }
            Row(title: "Try it", hint: said ?? "Shows an alert here and on every phone.") { Button("Send a Test") { said = (try? w.act("test")) ?? said; tick += 1 } }
        }
        if !w.lately.isEmpty {
            Group_(title: "Lately") { ForEach(w.lately.prefix(8), id: \.t) { p in Row(title: p.title, hint: p.text) { Text(Clock.short(Date(timeIntervalSince1970: p.t))).font(.ui(size: 12)).foregroundStyle(Theme.ink2) } } }
        }
    }
}

private struct AlertLine: View {
    let kind: WatchKind, name: String
    let act: (String) -> Void
    @Environment(\.narrow) private var narrow

    var body: some View {
        let w = Watch.shared, on = w.on(kind.id), now = w.limit(kind), i = kind.limits.firstIndex(of: now) ?? 0
        HStack(spacing: narrow ? 12 : 20) {
            Text(name).font(.ui(size: 14)).frame(width: narrow ? 104 : 120, alignment: .leading)
            Group {
                if kind.limits.isEmpty { Color.clear.frame(height: 1) }
                else { Slide(value: Binding(get: { Double(i) }, set: { let n = kind.limits[Int($0.rounded())]; if n != now { act("limit:\(kind.id):\(n)") } }), in: 0...Double(max(kind.limits.count - 1, 1)), step: 1) }
            }
            .frame(minWidth: 80, maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 0) {
                Text(words(now)).font(.ui(size: 14)).foregroundStyle(Theme.ink2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
                if on, !kind.minutes.isEmpty {
                    Menu {
                        ForEach(kind.minutes, id: \.self) { m in Button(WatchKind.forText(m)) { act("for:\(kind.id):\(m)") } }
                    } label: { Text("for \(WatchKind.forText(w.mins(kind)))").font(.ui(size: 12)).foregroundStyle(Theme.accent) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("How long before Triage speaks up")
                }
            }
            .frame(width: narrow ? 104 : 128, alignment: .leading)
            Toggle(kind.title, isOn: Binding(get: { on }, set: { act("on:\(kind.id):\($0 ? 1 : 0)") })).noLabel().toggleStyle(.skinSwitch)
        }
        .padding(.horizontal, 14).frame(minHeight: 56)
        .overlay(alignment: .top) { Hairline().padding(.horizontal, 14) }
        .accessibilityElement(children: .contain).accessibilityLabel("\(name) \(words(now))")
    }

    private func words(_ v: Int) -> String {
        switch kind.id {
        case "disk": return "under \(v) GB free"
        case "mem": return "over \(v)% used"
        case "hot": return v >= 3 ? "very hot" : "hot"
        case "battery": return "under \(v)%"
        case "heart": return "over \(v) bpm"
        case "net": return "down"
        default: return "over \(v)%"
        }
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
        Group_(title: "Connection log", note: "Every time a phone connects or drops, and why when it fails.") {
            HStack(spacing: 8) {
                ThemeSegments(selection: $filter, options: [("all", "Everything"), ("phones", "Devices"), ("trouble", "Trouble")]).frame(maxWidth: 340)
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
                        Text("\(e.device) · \(when(e.t))").font(.system(size: 11)).foregroundStyle(Theme.ink2)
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
                    Button("Allow both") { Task { await Permissions.shared.askRemoteControl(); refresh() } }.buttonStyle(.main)
                }
            }
            tick("Screen Recording", ok: check.screen, why: "Without it your iPhone sees a blank screen.") {
                Button("Fix") { fix(.screen, asked: "perm.screen.asked") }
            }
            // macOS only applies Screen Recording after Triage restarts, so a switch turned on in System Settings
            // still reads as off here until then. Offer the restart right where the red tick is.
            if !check.screen && UserDefaults.standard.bool(forKey: "perm.screen.asked") {
                Row(title: "Turned it on already?", hint: "macOS applies Screen Recording only after Triage reopens. If it still shows off after that, remove Triage from the list in System Settings with the minus button, then press Fix again.") {
                    Button("Reopen Triage") { Self.reopen() }.buttonStyle(.main)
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
                Icon(ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 16)).foregroundStyle(ok ? Theme.good : Theme.heat)
                    .accessibilityLabel(ok ? "Ready" : "Not ready")
            }
        }
    }
}

// MARK: - The connector: AI apps that can ask Triage about this Mac

private struct ConnectorGroup: View {
    @ObservedObject private var store = ConnectorStore.shared
    @ObservedObject private var setup = ConnectorSetup.shared
    @State private var said: String?
    @State private var open: String? = SystemMonitor.demo ? "claude" : nil

    var body: some View {
        Group_(title: "Connect Triage to your AI", note: "Ask Claude, Codex, and others why this Mac is slow, what's filling it, or what happened last night.") {
            Row(title: "Let AI apps use Triage", hint: store.on ? "Each one starts by looking only. You decide the rest below." : "Off: they can't see or do anything here.") {
                Toggle("Let AI apps use Triage", isOn: Binding(get: { store.on }, set: { store.turn($0) })).noLabel().toggleStyle(.skinSwitch)
            }
            ForEach(setup.apps) { a in
                let on = setup.connected.contains(a.id)
                Row(title: a.name, hint: on ? store.clients.first { $0.id == a.id }.map(ConnectorView.about) ?? "Connected" : "Adds Triage to \(a.name)'s own list of connectors.") {
                    HStack(spacing: 8) {
                        if on, store.clients.contains(where: { $0.id == a.id }) { more(a.id) }
                        Button(on ? "Disconnect" : "Connect") {
                            on ? setup.disconnect(a) { said = $0 ?? "Took Triage out of \(a.name)." } : setup.connect(a) { said = $0 ?? "Added Triage to \(a.name). \(a.after)" }
                        }
                        .disabled(setup.busy != nil)
                    }
                }
                if open == a.id { ConnectorClientPage(id: a.id) }
            }
            // ones that were set up by hand, or that have been taken out since
            ForEach(store.clients.filter { c in c.id != ConnectorStore.script && !setup.apps.contains { $0.id == c.id && setup.connected.contains(c.id) } }) { c in
                Row(title: c.name, hint: ConnectorView.about(c)) {
                    HStack(spacing: 8) { more(c.id); Button("Forget") { store.forget(c.id); if open == c.id { open = nil } } }
                }
                if open == c.id { ConnectorClientPage(id: c.id) }
            }
            if let said { Row(title: said) { EmptyView() } }
            if store.tampered { Row(title: "Something other than Triage changed these choices, so every AI app went back to looking only.") { EmptyView() } }
            CommandRow(title: "Any other AI app: add these lines to its connector (MCP) settings", text: ConnectorSetup.lines)
            Row(title: "Where it goes", hint: "What an AI app looks up here goes to the company that runs it, like anything you type to it. Everything it does is in Settings › Phone, in the Connection Log.") { EmptyView() }
        }
        .onAppear { setup.refresh() }
    }

    private func more(_ id: String) -> some View { Button(open == id ? "Done" : "Permissions") { open = open == id ? nil : id } }
}

// MARK: - Scripts and webhooks

private struct ScriptsGroup: View {
    @ObservedObject private var store = ConnectorStore.shared
    @ObservedObject private var ai = AIAlerts.shared
    @State private var open = false

    var body: some View {
        Group_(title: "Scripts", note: "Use Triage from Terminal, a script, or anything that can run a command.") {
            Row(title: "Let scripts use Triage", hint: store.scripts ? "Looking is on. Anything that changes this Mac is off until you turn it on under Permissions." : "Off: the triage command can only send you alerts.") {
                HStack(spacing: 10) {
                    if store.scripts { Button(open ? "Done" : "Permissions") { open.toggle() } }
                    Toggle("Let scripts use Triage", isOn: Binding(get: { store.scripts }, set: { store.turnScripts($0) })).noLabel().toggleStyle(.skinSwitch)
                }
            }
            if store.scripts, open { ConnectorClientPage(id: ConnectorStore.script) }
            CommandRow(title: "How this Mac is doing, for a program to read", text: "\(ai.command) overview --json")
            CommandRow(title: "Everything it can do", text: "\(ai.command) tools")
            Row(title: "Any program you run can use this command", hint: "So keep changes on “Ask me” unless you need them to happen without you.") { EmptyView() }
        }
    }
}

private struct WebhooksGroup: View {
    @ObservedObject private var hooks = Webhooks.shared
    @State private var url = ""
    @State private var said: String?
    @State private var busy: String?
    @State private var copied: String?

    var body: some View {
        Group_(title: "Webhooks", note: "Sends the alerts you've turned on, and Agent Guard's, to Slack, Discord, or an address of your own.") {
            ForEach(hooks.all) { h in
                Row(title: h.name, hint: h.tail + (h.last.map { ". \($0)" } ?? ". Nothing sent yet")) {
                    HStack(spacing: 8) {
                        Button(busy == h.id ? "Sending…" : "Test") { busy = h.id; hooks.test(h.id) { _ in busy = nil } }.disabled(busy != nil)
                        if Webhook.kind(h.url) == .plain {
                            Button(copied == h.id ? "Copied" : "Copy Key") {
                                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(h.secret, forType: .string)
                                copied = h.id; DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = nil }
                            }
                            .help("Checks that a message really came from this Mac: X-Triage-Signature is an HMAC-SHA256 of the timestamp, a dot, and the body")
                        }
                        Button("Remove") { hooks.remove(h.id) }
                        Toggle("Send alerts to \(h.name)", isOn: Binding(get: { h.on }, set: { hooks.turn(h.id, $0) })).noLabel().toggleStyle(.skinSwitch)
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("https://hooks.slack.com/…", text: $url).fieldLook().onSubmit(add).accessibilityLabel("Webhook address")
                Button("Add", action: add).disabled(url.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .overlay(alignment: .top) { Hairline().padding(.horizontal, 14) }
            if let said { Row(title: said) { EmptyView() } }
            Row(title: "Where it goes", hint: "Straight from this Mac to that address: the alert's words, this Mac's name, and the time.") { EmptyView() }
        }
    }
    private func add() { said = hooks.add(url); if said == nil { url = "" } }
}

// MARK: - AI alerts

private struct AIAlertsGroup: View {
    @ObservedObject private var ai = AIAlerts.shared
    @ObservedObject private var remote = RemoteServer.shared
    @State private var said: String?

    var body: some View {
        Group_(title: "AI alerts", note: "Your phone hears when an AI helper on this Mac needs you.") {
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
            Toggle("", isOn: Binding(get: { answer }, set: { answer = $0; AIPrefs.answer = $0 })).noLabel().toggleStyle(.skinSwitch)
        }
        if answer {
            Row(title: "Send the next instruction", hint: "When one of them finishes while you're away, it waits up to an hour for your reply. Touch this Mac and it lets go.") {
                Toggle("", isOn: Binding(get: { reply }, set: { reply = $0; AIPrefs.reply = $0 })).noLabel().toggleStyle(.skinSwitch)
            }
        }
        Row(title: "Passwords and admin prompts", hint: "If a password box, a sign-in page, or an admin prompt is waiting and nobody's at this Mac, your phone hears, whichever AI or app brought it up. Triage only sees that it's there and which app it's in, never what's in the box. Codes and CAPTCHAs are caught when the page's name says so, which needs Accessibility turned on for Triage.") {
            Toggle("", isOn: Binding(get: { signin }, set: { signin = $0; SignInWatch.on = $0 })).noLabel().toggleStyle(.skinSwitch)
        }
        ForEach(AIPrefs.kinds) { k in
            Row(title: AIPrefs.labels[k.id]?.0 ?? k.title, hint: AIPrefs.labels[k.id]?.1) {
                Toggle("", isOn: Binding(get: { allow[k.id] ?? true }, set: { allow[k.id] = $0; AIPrefs.setAllowed(k.id, $0) }))
                    .noLabel().toggleStyle(.skinSwitch)
            }
        }
        Row(title: "Automatic pings", hint: "Claude Code and Codex ping on their own whenever they stop and wait for you. To keep your desk quiet, they only buzz your phone once you've been away from this Mac for:") {
            AwayPicker()
        }
        Row(title: "When a long task finishes", hint: "Long means more than a few minutes.") {
            Choose("When a long task finishes", selection: Binding(get: { finished }, set: { finished = $0; AIPrefs.finished = $0 }), options: [("never", "Never"), ("asked", "Only when I ask"), ("always", "Always")])
        }
        Row(title: "Your own rule", hint: "In your words; it comes before everything above. For example: Never ping me about work repos. Or: Always ping before any git push.") {
            TextField("Optional", text: $rule, onCommit: { AIPrefs.rule = rule })
                .fieldLook().frame(width: 280)
                .onChange(of: rule) { _, v in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if v == rule { AIPrefs.rule = v } }
                }
        }
        Row(title: "Quiet hours", hint: quietOn ? "Triage holds alerts from \(AIPrefs.hhmm(start)) to \(AIPrefs.hhmm(end)) and sends them when quiet hours end. Triage enforces this itself, whatever the agent does." : "Hold alerts overnight and send them in the morning.") {
            HStack(spacing: 6) {
                if quietOn {
                    DatePicker("", selection: time(Binding(get: { start }, set: { start = $0; AIPrefs.quietStart = $0 })), displayedComponents: .hourAndMinute).noLabel()
                    Text("to").foregroundStyle(Theme.ink2)
                    DatePicker("", selection: time(Binding(get: { end }, set: { end = $0; AIPrefs.quietEnd = $0 })), displayedComponents: .hourAndMinute).noLabel()
                }
                Toggle("", isOn: Binding(get: { quietOn }, set: { quietOn = $0; AIPrefs.quietOn = $0 })).noLabel().toggleStyle(.skinSwitch)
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
            Choose("How long away", selection: Binding(get: { own ? -1 : secs }, set: { v in own = v < 0; if v >= 0 { set(v) } }),
                   options: AIPrefs.awayChoices.map { ($0, AIPrefs.awayText($0)) } + [(-1, "Custom…")])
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
                        Text("Connected").font(.ui(size: 12)).foregroundStyle(Theme.good)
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
                Text(title).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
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
                .padding(8).background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .overlay(alignment: .top) { Hairline().padding(.horizontal, 14) }
    }
}

private struct FilesPage: View {
    @AppStorage("files.hidden") private var hidden = false
    @AppStorage("clean.autoEmpty") private var autoEmpty = false
    var body: some View {
        Group_(title: "Browsing") {
            Row(title: "Show hidden files", hint: "Files that start with a dot. ⇧⌘. switches it in any window") {
                Toggle("", isOn: $hidden).noLabel().toggleStyle(.skinSwitch)
            }
        }
        Group_(title: "Free Up Space") {
            Row(title: "Auto-empty Triage's clears after 7 days", hint: "Clears go to the Trash so you can undo them, and your disk gets the space back when they're emptied. With this on, Triage empties just its own clears a week later. The rest of your Trash is left alone.") {
                Toggle("", isOn: $autoEmpty).noLabel().toggleStyle(.skinSwitch)
            }
        }
    }
}

private struct ShortcutsGroup: View {
    private let keys: [(String, String, String)] = [
        ("Smart Search from any app", "Works anywhere on your Mac", "⌥ Space"),
        ("Search inside Triage", "", "⌘ K"),
        ("Home, Files, Free Up Space, Apps, Hardware, Tools", "In that order", "⌘ 1 to 6"),
        ("New folder", "", "⇧⌘ N"), ("Show hidden files", "", "⇧⌘ ."), ("Settings", "", "⌘ ,"),
    ]
    var body: some View {
        Group_(title: "Shortcuts") {
            ForEach(keys, id: \.0) { k in
                Row(title: k.0, hint: k.1.isEmpty ? nil : k.1) { Text(k.2).font(.ui(size: 12, design: .monospaced)).foregroundStyle(Theme.ink2) }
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
        Group_(title: "Performance") {
            Row(title: "Triage right now", hint: "Its own memory use, the same number Activity Monitor shows") { Text(usage).font(.ui(size: 12, design: .monospaced)) }
            if !Updater.isRelease {   // a developer tool: release builds never show it
                Row(title: "Usage log", hint: "Writes Triage's CPU and memory to TestFiles/perf.log once a minute") { Toggle("", isOn: $perfLog).noLabel().toggleStyle(.skinSwitch) }
            }
        }
        Group_(title: "Diagnostics") {
            Row(title: "Export diagnostics", hint: "One text file to send when something won't connect: versions, how remote access is set up, which ways in are open, paired phones, and the Connection Log. No key, secrets, or files.") {
                Button("Export…") { Diagnostics.export() }
            }
        }
        Group_(title: "Remote access network") {
            Row(title: "Triage's introducer", hint: "Lets a phone away from home ask this Mac to open the way in, through any router. These take effect when Triage restarts; turn them off only to narrow down a phone that won't connect from away.") {
                Toggle("", isOn: $introducer).noLabel().toggleStyle(.skinSwitch)
            }
            Row(title: "Use IPv6", hint: "Direct connections over IPv6, the most reliable way on cellular when your internet has it.") {
                Toggle("", isOn: $ipv6).noLabel().toggleStyle(.skinSwitch)
            }
            Row(title: "Ask the router to open ports", hint: "UPnP and NAT-PMP. Harmless when the router ignores it.") {
                Toggle("", isOn: $router).noLabel().toggleStyle(.skinSwitch)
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
                    Toggle("", isOn: Binding(get: { lid.on }, set: { lid.set($0) })).noLabel().toggleStyle(.skinSwitch)
                }
            }
        }
        Group_(title: "Security") {
            Row(title: "Full control turns off after", hint: "With no phone connected for this long, Full control drops to View only, so a lost phone can look but not click. The Connection Log notes when it happens.") {
                VStack(alignment: .trailing, spacing: 6) {
                    Choose("Full control turns off after", selection: Binding(get: { Self.presets.contains(fullIdle) && !customIdle ? fullIdle : -1 },
                                                  set: { v in customIdle = v == -1; if v != -1 { fullIdle = v } else if fullIdle == 0 { fullIdle = 30 } }),
                           options: [(0, "Never"), (15, "15 minutes"), (60, "1 hour"), (240, "4 hours"), (1440, "1 day"), (-1, "Custom…")])
                    if customIdle || !Self.presets.contains(fullIdle) {
                        // a number and a unit, saved as you type
                        HStack(spacing: 6) {
                            TextField("", value: Binding(get: { fullIdle / unit }, set: { fullIdle = max(1, min($0, 525_600 / unit)) * unit }), format: .number)
                                .frame(width: 56).multilineTextAlignment(.trailing)
                            Choose("Unit", selection: Binding(get: { unit }, set: { u in let n = max(1, fullIdle / unit); unit = u; fullIdle = n * u }),
                                   options: [(1, "minutes"), (60, "hours"), (1440, "days")])
                        }
                    }
                }
            }
        }
        if CrashReports.available {
            Group_(title: "Crash reports") {
                Row(title: "Send a report after a crash", hint: "The kind of error, where in Triage's code, and version numbers. Never file names, screenshots, or anything you typed.") {
                    Choose("Send a report after a crash", selection: Binding(get: { crashes.choice }, set: { crashes.choice = $0 }), options: CrashReports.Choice.allCases.map { ($0, $0.label) })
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
        .question($confirmReset) {
            Question(title: "Reset all settings?", text: "Theme, menu bar, and panel choices go back to how they came. Your files, servers, and signature stay.", answers: [.init(label: "Reset") {
                for k in ["theme.id", "theme.accent", "theme.buttonColor", "theme.highlightColor", "theme.background", "theme.wallpaper", "theme.wallpaperStrength", "theme.invert", "theme.mode", "theme.density", "theme.text", "theme.motion", "theme.chrome", "theme.glow",
                          "bar.items", "bar.icon", "panel.tab", "heart.rate", "heart.bgrate", "files.hidden", "perf.log", "vitalos.sidebar"] {
                    UserDefaults.standard.removeObject(forKey: k)
                }
                let s = ThemeStore.shared
                s.themeID = "apple"; s.accentHex = ""; s.buttonHex = ""; s.highlightHex = ""; s.backHex = ""; s.paper = ""; s.paperStrength = 0.7; s.invert = ""; s.mode = "auto"; s.density = "comfortable"; s.textScale = 1; s.chromeOn = true; s.glowOn = true
                s.followSystemMotion()
                UserDefaults.standard.removeObject(forKey: "theme.mode")      // nothing picked: a theme opens in its own again
            }])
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
