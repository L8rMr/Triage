import SwiftUI
import Combine
import AppKit

// MARK: - Themed segmented control (menu panel tabs, Settings pickers)

/// A tab strip that follows the theme. Labels always have a readable color, selected or not.
struct ThemeSegments<T: Hashable>: View {
    @Binding var selection: T
    let options: [(value: T, label: String, symbol: String?)]
    /// Icons only; the label becomes the tooltip and the VoiceOver name.
    var iconOnly = false
    @Namespace private var ns

    init(selection: Binding<T>, options: [(T, String, String?)], iconOnly: Bool = false) {
        _selection = selection
        self.options = options.map { (value: $0.0, label: $0.1, symbol: $0.2) }
        self.iconOnly = iconOnly
    }
    init(selection: Binding<T>, options: [(T, String)]) {
        self.init(selection: selection, options: options.map { ($0.0, $0.1, nil) })
    }

    var body: some View {
        if Skins.current.native { earlier } else {
            Skins.current.choice(ChoiceParts(options: options.enumerated().map { i, o in
                ChoiceParts.Option(id: i, label: o.label, symbol: o.symbol, on: o.value == selection) { selection = o.value }
            }, iconOnly: iconOnly))
        }
    }

    private var earlier: some View {
        let chrome = ThemeStore.shared.current.chrome
        return HStack(spacing: chrome == .win95 || chrome == .mac1bit ? 0 : 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                let on = o.value == selection
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { selection = o.value }
                } label: {
                    HStack(spacing: 5) {
                        if let s = o.symbol { Icon(s).font(.system(size: iconOnly ? 14 : 11, weight: .semibold)) }
                        if !iconOnly || o.symbol == nil { Text(o.label).font(.ui(size: 12, weight: on ? .semibold : .medium)).lineLimit(1) }
                    }
                    .foregroundStyle(textColor(on, chrome))
                    .frame(maxWidth: .infinity, minHeight: 28.d)
                    .padding(.horizontal, 6)
                    .background { segmentBackground(on, chrome) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(o.label)
                .accessibilityLabel(o.label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(trackPadding(chrome))
        .background { track(chrome) }
    }

    private func textColor(_ on: Bool, _ c: ChromeStyle) -> Color {
        let t = ThemeStore.shared.current
        switch c {
        case .win95, .xp, .win11, .aqua, .gnome: return Color(hex6: on ? 0x000000 : 0x3A3A3A)
        case .mac1bit: return on ? .white : .black
        case .terminal: return on ? t.bg : t.accent
        case .braun: return on ? .white : Color(hex6: 0x2B2B2B)
        case .vitalos: return on ? t.selectionText : .secondary
        case .apple: return on ? Theme.ink : Theme.ink2
        }
    }

    private func trackPadding(_ c: ChromeStyle) -> CGFloat {
        switch c { case .win95, .mac1bit, .terminal: return 0; default: return 3 }
    }

    @ViewBuilder private func track(_ c: ChromeStyle) -> some View {
        let t = ThemeStore.shared.current
        switch c {
        case .win95: Color.clear
        case .mac1bit: Rectangle().stroke(.black, lineWidth: 1)
        case .terminal: Rectangle().strokeBorder(t.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        case .xp: RoundedRectangle(cornerRadius: 4).fill(Color(hex6: 0xECE9D8)).overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(hex6: 0x919B9C)))
        case .aqua: Capsule().fill(LinearGradient(colors: [Color(hex6: 0xF4F4F4), Color(hex6: 0xD9D9D9)], startPoint: .top, endPoint: .bottom)).overlay(Capsule().stroke(Color(hex6: 0x9A9A9A)))
        case .braun: Capsule().fill(Color(hex6: 0xE3DFD5))
        case .vitalos: RoundedRectangle(cornerRadius: 10, style: .continuous).fill(t.card).overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(t.stroke))
        default: RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.ink.opacity(0.07))
        }
    }

    @ViewBuilder private func segmentBackground(_ on: Bool, _ c: ChromeStyle) -> some View {
        let t = ThemeStore.shared.current
        switch c {
        case .win95:
            Color(hex6: on ? 0xDFDFDF : 0xC0C0C0).modifier(Bevel(raised: !on))
        case .mac1bit:
            Rectangle().fill(on ? Color.black : .white).overlay(Rectangle().stroke(.black, lineWidth: 0.5))
        case .terminal:
            if on { Rectangle().fill(t.accent) }
        case .xp:
            if on {
                RoundedRectangle(cornerRadius: 3).fill(.white)
                    .overlay(alignment: .top) { Rectangle().fill(Color(hex6: 0xF7B852)).frame(height: 2) }
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex6: 0x919B9C)))
                    .matchedGeometryEffect(id: "seg", in: ns)
            }
        case .aqua:
            if on {
                Capsule().fill(LinearGradient(stops: [.init(color: Color(hex6: 0x9CCBFF), location: 0), .init(color: Color(hex6: 0x3A8EE6), location: 0.5), .init(color: Color(hex6: 0x1F6FD1), location: 0.51), .init(color: Color(hex6: 0x6AB4FF), location: 1)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().stroke(Color(hex6: 0x1D5FB8)))
                    .matchedGeometryEffect(id: "seg", in: ns)
            }
        case .braun:
            if on { Capsule().fill(Color(hex6: 0xF25C05)).matchedGeometryEffect(id: "seg", in: ns) }
        case .win11:
            if on {
                RoundedRectangle(cornerRadius: 6).fill(.white).shadow(color: .black.opacity(0.08), radius: 1, y: 1)
                    .overlay(alignment: .bottom) { Capsule().fill(ThemeStore.shared.accent).frame(width: 16, height: 3).offset(y: -1) }
                    .matchedGeometryEffect(id: "seg", in: ns)
            }
        case .vitalos:
            if on {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(t.selection)
                    .matchedGeometryEffect(id: "seg", in: ns)
            }
        default:
            if on {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    .matchedGeometryEffect(id: "seg", in: ns)
            }
        }
    }
}

// MARK: - Shell pieces

/// Top strip: command bar, back/forward, help, and the heart-rate pill.
struct WorkbenchHeader: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject var store = ThemeStore.shared

    var body: some View {
        let color = Beats.color(monitor.bpm)
        ZStack {
            DragArea()
            HStack(spacing: 12) {
                NavButtons()
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint,
                                  size: 14, focusToken: model.searchFocus) { model.route = .search }
                    .padding(.horizontal, 12).frame(height: 36.d).frame(maxWidth: 620)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: min(10, store.current.radius + 4), style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: min(10, store.current.radius + 4), style: .continuous).stroke(Theme.stroke))
                SearchHelpButton { ex in model.search.text = ex; model.route = .search }
                Spacer(minLength: 8)
                Button { model.route = .heart } label: {
                    HStack(spacing: 8) {
                        PulseLine(bpm: monitor.bpm, color: color).frame(width: 56, height: 18)
                        Text("\(Int(monitor.bpm.rounded())) bpm").font(.ui(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(color)
                        Text(Beats.word(monitor.bpm)).font(.ui(size: 11)).foregroundStyle(color.opacity(0.85))
                    }
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(color.opacity(0.12), in: Capsule())
                    .overlay(Capsule().stroke(color.opacity(0.3)))
                }
                .buttonStyle(.plain)
                .help("Your Mac's heart rate. Click for more.")
                BellButton()
                HelpButton()
            }
            .padding(.leading, store.usesCustomChrome ? 14 : 84)
            .padding(.trailing, 16)
        }
        .frame(height: 52.d)
        .padding(.top, store.usesCustomChrome ? WindowChrome.height(store.current.chrome) : 0)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }
}

/// The column of big icons on the left.
struct WorkbenchRail: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("utilities.pinned") private var pinnedRaw = "clean,tidy,clipboard,pdf"
    @ObservedObject private var theme = ThemeStore.shared       // Appearance › Show in the sidebar
    @State private var dropTargeted = false

    /// Favorite tools that aren't already a page in the rail.
    private var favorites: [ToolID] {
        pinnedRaw.split(separator: ",").compactMap { ToolID(rawValue: String($0)) }.filter { $0 != .clean }   // Space is already a page
    }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Nav.main) { item in
                let on = item.isOn(model.route)
                Button { model.route = item.route } label: {
                    VStack(spacing: 4) {
                        Icon(item.symbol).font(.system(size: 18))
                        Text(item.title).font(.ui(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 64.d, height: 56.d)
                    .foregroundStyle(on ? Theme.selectionText : Theme.ink2)
                    .background(on ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: min(14, ThemeStore.shared.current.radius + 4), style: .continuous))
                    .overlay(alignment: .topTrailing) { badge(item) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.title)
                .contextMenu {
                    Button("Open \(item.title)") { model.route = item.route }
                    if item.id == "files" { Button("Open in Two Panes") { model.route = .files; if model.panes.count < 2 { model.toggleSplit() } } }
                }
            }
            favoritesSection
            Spacer(minLength: 0)
            Button { model.route = .settings } label: {
                Icon("gearshape.fill").font(.system(size: 16)).frame(width: 64, height: 44)
                    .foregroundStyle(model.route == .settings ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).iconHelp("Settings (⌘,)")
        }
        .padding(.vertical, 12)
        .frame(width: 84.d)
        .background(SidebarFill())
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).padding(4)
                    .allowsHitTesting(false)
            }
        }
        // drop a tool card here to make it a favorite (or drop a favorite back on the rail to move it to the end)
        .dropDestination(for: String.self) { items, _ in
            var changed = false
            for s in items {
                guard let raw = FavoriteDrag.tool(from: s) else { continue }
                Favorites.add(raw); changed = true
            }
            return changed
        } isTargeted: { dropTargeted = $0 }
        .overlay(alignment: .trailing) { Rectangle().fill(Theme.stroke).frame(width: 1) }
    }

    @ViewBuilder private var favoritesSection: some View {
        if !favorites.isEmpty || dropTargeted {
            Rectangle().fill(Theme.stroke).frame(width: 36, height: 1).padding(.vertical, 6)
        }
        ScrollView(showsIndicators: false) {
            VStack(spacing: 4) {
                ForEach(favorites) { t in
                    let on = model.route == t.route
                    VStack(spacing: 4) {   // same size as the pages above
                        Icon(t.symbol).font(.system(size: 18))
                        Text(t.title).font(.ui(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(width: 64.d, height: 56.d)
                    .foregroundStyle(on ? Theme.selectionText : Theme.ink2)
                    .background(on ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: min(14, ThemeStore.shared.current.radius + 4), style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture { model.route = t.route }
                    .accessibilityAddTraits(.isButton)
                    .help("\(t.title) · right-click or drag off the bar to remove")
                    .draggable(FavoriteDrag.fav(t)) {
                        Label(t.title, icon: t.symbol).padding(8).background(.regularMaterial, in: Capsule())
                    }
                    .contextMenu {
                        Button("Open \(t.title)") { model.route = t.route }
                        Button("Remove from Favorites") { Favorites.remove(t.rawValue) }
                    }
                }
                if dropTargeted {
                    Icon("plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
                        .frame(width: 64.d, height: 40.d)
                }
            }
        }
        .frame(maxHeight: 420)
    }

    @ViewBuilder private func badge(_ item: NavItem) -> some View {
        if item.id == "heart", (monitor.heart?.stress ?? 0) >= 0.65 {
            Circle().fill(Theme.warn).frame(width: 9, height: 9).offset(x: -10, y: 8)
        } else if item.id == "space", monitor.snap.diskTotal > 0, Double(monitor.snap.diskFree) / Double(monitor.snap.diskTotal) < 0.12 {
            Circle().fill(Theme.heat).frame(width: 9, height: 9).offset(x: -10, y: 8)
        }
    }
}

// MARK: - Home

struct WorkbenchHome: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("utilities.pinned") private var pinnedTools = "clean,tidy,clipboard,pdf"
    @AppStorage("home.welcomeDone") private var welcomeDone = false
    @AppStorage("home.aiCardDone") private var aiCardDone = false
    @ObservedObject private var aiConnect = AIConnect.shared
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var waiting = Needs.shared

    var body: some View {
        let s = monitor.snap
        let heart = monitor.heart
        let color = heart?.color ?? Theme.accent
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Clock.now, format: .dateTime.weekday(.wide).month(.wide).day()).font(.ui(size: 13)).foregroundStyle(.secondary)
                    Text(Clock.greeting).font(.ui(size: 30, weight: .bold))
                    Text(heart.map { $0.stress >= 0.65 ? $0.diagnosis : "Your Mac is running easy." + (tips.isEmpty ? " Nothing needs you right now." : "") } ?? " ")
                        .font(.ui(size: 14)).foregroundStyle(.secondary).lineLimit(2)
                }
                ForEach(waiting.list) { n in
                    HStack(spacing: 12) {
                        Icon(n.symbol).font(.system(size: 16)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 1) { Text(n.title).font(.ui(size: 14, weight: .semibold)); Text(n.text).font(.ui(size: 12)).foregroundStyle(.secondary) }
                        Spacer(minLength: 8)
                        if !n.button.isEmpty { Button(n.button) { waiting.act(n, model, monitor) }.buttonStyle(.main) }
                    }
                    .padding(14).glass(12, .need)
                }
                tipLine
                renewCard
                nudges

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
                    card("HEART", value: "\(Int(monitor.bpm.rounded())) bpm", color: color,
                         note: Beats.word(monitor.bpm), cta: (heart?.stress ?? 0) >= 0.45 ? "See why" : "Open") { model.route = .heart } extra: {
                        PulseLine(bpm: monitor.bpm, color: color).frame(height: 30)
                    }
                    let free = s.diskFree, total = max(s.diskTotal, 1)
                    card("STORAGE", value: Fmt.bytes(free), color: Double(free) / Double(total) < 0.12 ? Theme.heat : Theme.good,
                         note: "free of \(Fmt.bytes(total))", cta: "Free up space") { model.route = .clean } extra: {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.stroke.opacity(0.6))
                                Capsule().fill(Double(free) / Double(total) < 0.12 ? Theme.heat : Theme.accent)
                                    .frame(width: g.size.width * (1 - Double(free) / Double(total)))
                            }
                        }
                        .frame(height: 8)
                        .frame(height: 30)         // as tall as the pulse and the graph beside it, so the three cards line up
                    }
                    card("MEMORY", value: Fmt.mem(s.memUsed), color: s.memFraction > 0.85 ? Theme.warn : Theme.mem,
                         note: "of \(Fmt.mem(s.memTotal)) · \(s.swapUsed == 0 ? "no swap" : "swap " + Fmt.mem(s.swapUsed))", cta: "See apps") { model.route = .apps } extra: {
                        Sparkline(values: monitor.memHistory, maxValue: 100, color: Theme.mem).frame(height: 30)
                    }
                }

                GlanceDashboard()

                VStack(alignment: .leading, spacing: 8) {
                    Heading("Jump to")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: jumpMinW), spacing: 12)], spacing: 12) {
                        ForEach(jumpTools) { t in
                            jumpTile(t.title, t.symbol) { model.route = t.route }
                                .contextMenu {
                                    Button("Open \(t.title)") { model.route = t.route }
                                    Button("Remove from Favorites") { Favorites.remove(t.rawValue) }
                                }
                        }
                        ForEach(Places.favorites + model.pinned, id: \.path) { u in
                            jumpTile(Places.name(u), Places.symbol(u)) { model.route = .files; model.active.go(u) }
                                .contextMenu {
                                    Button("Open") { model.route = .files; model.active.go(u) }
                                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                                    Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(u.path, forType: .string) }
                                }
                        }
                    }
                }
                .background(GeometryReader { g in Color.clear.preference(key: JumpTopKey.self, value: g.frame(in: .named("home")).minY) })
            }
            .padding(28.d)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .coordinateSpace(name: "home")
        .onPreferenceChange(JumpTopKey.self) { jumpTop = $0 }
        .onAppear { pageSize = geo.size }
        .onChange(of: geo.size) { _, v in pageSize = v }
        }
    }

    // MARK: 30, 7 and 1 days before a key's updates run out (RenewReminder)

    @ObservedObject private var license = License.shared

    @ViewBuilder private var renewCard: some View {
        if !Shots.active, license.reminderBanner != nil, let d = license.updatesDaysLeft {
            nudge("clock.badge.exclamationmark", RenewReminder.title(d), RenewReminder.detail(), button: "Get Updates Forever",
                  action: { NSWorkspace.shared.open(license.renewLink) }, close: { license.dismissReminder() })
                .frame(maxWidth: 440, alignment: .leading)
        }
    }

    // MARK: First-run cards: what works now, and the one extra worth setting up

    private var showAICard: Bool { !aiCardDone && !(aiConnect.connected.contains("claude") && !remote.devices.isEmpty) }

    @ViewBuilder private var nudges: some View {
        if !Shots.active && (!welcomeDone || showAICard) {
            HStack(alignment: .top, spacing: 14) {
                if !welcomeDone {
                    nudge("heart.text.square.fill", "Triage works now. Turn on extras when you need them.",
                          "Files, Wi-Fi names, Bluetooth, and the Sound Mixer each ask macOS the first time you open them. Nothing to set up before you start.",
                          button: "See extras", action: { model.showPermissions = true }, close: { welcomeDone = true })
                }
                if showAICard {
                    nudge("iphone.radiowaves.left.and.right", "Get a tap on your phone when Claude Code needs you",
                          "Permission prompts and questions buzz your iPhone once you've stepped away from this Mac.",
                          button: "Set it up", action: { model.showAISetup = true }, close: { aiCardDone = true })
                }
            }
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func nudge(_ symbol: String, _ title: String, _ detail: String, button: String,
                       action: @escaping () -> Void, close: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Icon(symbol).font(.system(size: 18)).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.ui(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(button, action: action).controlSize(.small)
            }
            Spacer(minLength: 0)
            Button(action: { withAnimation { close() } }) { Icon("xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).iconHelp("Hide this")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(12)
    }

    // MARK: Suggestions: one calm line, never more

    /// What the line shows. It only changes when the advice has actually changed AND the last change was at least
    /// 30 s ago, so the page never twitches while you're reading it. The rest wait in a menu.
    @State private var tips: [Suggestion] = []
    @State private var tipsChangedAt = Date.distantPast
    private let tipClock = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    private func refreshTips(force: Bool = false) {
        guard let h = monitor.heart else { return }
        let next = Array(Coach.suggestions(h, monitor.snap, apps: monitor.apps).prefix(6))
        guard next.map(\.id) != tips.map(\.id) else { return }
        guard force || Date().timeIntervalSince(tipsChangedAt) >= 30 else { return }
        withAnimation(.easeInOut(duration: 0.35)) { tips = next }
        tipsChangedAt = Date()
    }

    private var tipLine: some View {
        HStack(spacing: 10) {
            if let t = tips.first {
                Icon(t.symbol).font(.system(size: 13)).foregroundStyle(Theme.accent).frame(width: 18)
                Text(t.title).font(.ui(size: 13, weight: .semibold)).lineLimit(1)
                Text(t.detail).font(.ui(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 8)
                if let label = t.actionLabel { Button(label) { run(t.action) }.controlSize(.small) }
                if tips.count > 1 {
                    Menu("+\(tips.count - 1) more") {
                        ForEach(tips.dropFirst()) { o in
                            if let label = o.actionLabel {
                                Button { run(o.action) } label: { Label("\(o.title) · \(label)", icon: o.symbol) }
                            } else {
                                Button { model.route = .heart } label: { Label(o.title, icon: o.symbol) }
                            }
                        }
                        Divider()
                        Button("Open Heart") { model.route = .heart }
                    }
                    .menuStyle(.borderlessButton).fixedSize().font(.ui(size: 12))
                }
            } else {
                Icon("checkmark.circle").font(.system(size: 13)).foregroundStyle(Theme.good).frame(width: 18)
                Text("Nothing to fix right now").font(.ui(size: 13)).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 12).frame(height: 36)          // same height whatever it says: nothing below moves
        .frame(maxWidth: 900, alignment: .leading)
        .glass(10)
        .contentTransition(.opacity)
        .onAppear { refreshTips(force: true) }
        .onReceive(tipClock) { _ in refreshTips() }
    }

    // Jump To fills the page down to ~85% of its height; the last 15% stays empty.
    @State private var jumpTop: CGFloat = 400
    @State private var pageSize: CGSize = .zero
    private var jumpTools: [ToolID] { pinnedTools.split(separator: ",").compactMap { ToolID(rawValue: String($0)) } }
    private var jumpCount: Int { jumpTools.count + Places.favorites.count + model.pinned.count }
    private var jumpMinW: CGFloat { 120 }
    private var jumpTileH: CGFloat { 58.d }   // small and tidy: the dashboard above is the show

    private func jumpTile(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        let h = jumpTileH
        return Button(action: action) {
            VStack(spacing: 5) {
                Icon(symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.accent)
                Text(title).font(.ui(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).frame(height: h)
            .glass(12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func run(_ a: Suggestion.Action) {
        switch a {
        case .quit(let app): monitor.quit(app); UndoCenter.shared.show("Quit \(app.name)")
        case .route(let r): model.route = r
        case .openSettings(let u): if let url = URL(string: u) { NSWorkspace.shared.open(url) }
        case .none: break
        }
    }

    private func card<Extra: View>(_ label: String, value: String, color: Color, note: String, cta: String,
                                   action: @escaping () -> Void, @ViewBuilder extra: () -> Extra) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Text(label).font(.ui(size: 11, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
                Text(value).font(.ui(size: 30, weight: .semibold, design: .monospaced)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                extra()
                Text(note).font(.ui(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                Text(cta + " →").font(.ui(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 170.d, alignment: .topLeading)
            .glass(18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Files workspace with locations sidebar

struct SavedServer: Codable, Hashable, Identifiable {
    var id: String { url }
    let name: String
    let url: String
    let proto: String
}

final class Locations: ObservableObject {
    static let shared = Locations()
    @Published private(set) var volumes: [URL] = []
    @Published private(set) var network: [URL] = []
    @Published private(set) var cloud: [URL] = []
    @Published var servers: [SavedServer] = (try? JSONDecoder().decode([SavedServer].self, from: UserDefaults.standard.data(forKey: "servers") ?? Data())) ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(servers), forKey: "servers") }
    }

    init() {
        refresh()
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
        }
    }

    func refresh() {
        Work.quick.async {
            let vols = Places.volumes
            let local = vols.filter { (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) ?? true }
            let remote = vols.filter { (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == false }
            let cloud = Places.cloudRoots
            DispatchQueue.main.async { self.volumes = local; self.network = remote; self.cloud = cloud }
        }
    }

    func free(_ u: URL) -> String? {
        guard let v = try? u.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage else { return nil }
        return Fmt.bytes(v) + " free"
    }

    func eject(_ u: URL) {
        Work.quick.async {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: u)
                DispatchQueue.main.async { UndoCenter.shared.show("\(u.lastPathComponent) is safe to unplug"); self.refresh() }
            } catch {
                DispatchQueue.main.async { UndoCenter.shared.show("Couldn’t eject \(u.lastPathComponent): something on it is still open") }
            }
        }
    }

    /// macOS mounts SMB, AFP, WebDAV and FTP itself and asks for the password in its own sheet (saved to Keychain if you like).
    func connect(_ s: SavedServer) {
        guard let url = URL(string: s.url) else { return }
        if !servers.contains(s) { servers.append(s) }
        NSWorkspace.shared.open(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.refresh() }
    }
}

struct FilesWorkspace: View {
    @ObservedObject private var phones = PhoneFiles.shared
    var body: some View {
        HStack(spacing: 0) {
            if !Skins.current.showsPlaces {
                LocationsSidebar().frame(width: 232.d)
                Rectangle().fill(Theme.stroke).frame(width: 1)
            }
            if let id = phones.showing { PhonePane(id: id).id(id) } else { BrowserView() }
        }
        .onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
}

struct LocationsSidebar: View {
    /// Inside a skin's own sidebar: short lines under Files, with no scrolling, headings, or color of their own.
    var inline = false
    @EnvironmentObject var model: AppModel
    @ObservedObject var places = Locations.shared
    @ObservedObject private var phones = PhoneFiles.shared
    @State private var connecting = false

    @ObservedObject private var home = HomeModel.shared
    private var trashSize: String? { home.trash.flatMap { $0 > 0 ? Fmt.gb($0, 1) : nil } }

    var body: some View {
        Group {
            if inline { VStack(alignment: .leading, spacing: 0) { list } } else {
                ScrollView { VStack(alignment: .leading, spacing: 2) { list }.padding(.horizontal, 8).padding(.vertical, 10) }.background(SidebarFill())
            }
        }
        .sheet(isPresented: $connecting) { ConnectServerSheet().themedPanel() }
    }

    @ViewBuilder private var list: some View {
        section("Favorites")
        ForEach(Places.favorites, id: \.path) { row($0) }
        ForEach(model.pinned, id: \.path) { u in
            row(u).contextMenu {
                common(u)
                Divider()
                Button("Remove from Sidebar") { model.unpin(u) }
            }
        }
        if !places.cloud.isEmpty {
            section("iCloud & Cloud")
            ForEach(places.cloud, id: \.path) { row($0) }
        }
        section("Locations")
        row(URL(fileURLWithPath: "/"), note: Shots.active ? "268 GB free" : places.free(URL(fileURLWithPath: "/")))
        ForEach(places.volumes, id: \.path) { u in
            row(u, note: places.free(u), eject: { places.eject(u) }).contextMenu {
                common(u)
                Divider()
                Button("Eject \(u.lastPathComponent)") { places.eject(u) }
            }
        }
        let here = phones.phones, left = phones.showing.map { s in !here.contains { $0.id == s } } ?? false
        if !here.isEmpty || left { section("Phones") }
        ForEach(here) { p in
            Button { model.route = .files; phones.showing = p.id } label: { label(p.name, symbol: "iphone", note: p.sharing == "off" ? "off" : nil, dot: nil, on: phones.showing == p.id) }.buttonStyle(.plain)
        }
        if left { label("Phone", symbol: "iphone", note: "away", dot: nil, on: true) }
        section("Network")
        ForEach(places.network, id: \.path) { u in
            row(u, symbol: "server.rack", dot: Theme.good, eject: { places.eject(u) }).contextMenu {
                common(u)
                Divider()
                Button("Disconnect") { places.eject(u) }
            }
        }
        ForEach(places.servers.filter { s in !places.network.contains { $0.lastPathComponent.lowercased() == (URL(string: s.url)?.lastPathComponent.lowercased() ?? "") } }) { s in
            Button { places.connect(s) } label: {
                label(s.name, symbol: "server.rack", note: s.proto, dot: Theme.stroke, on: false)
            }
            .buttonStyle(.plain)
            .help("Click to connect to \(s.url)")
            .contextMenu {
                Button("Connect") { places.connect(s) }
                Button("Copy Address") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.url, forType: .string) }
                Divider()
                Button("Forget This Server") { places.servers.removeAll { $0 == s } }
            }
        }

        row(Places.trash, symbol: "trash", note: trashSize)
        if inline {
            Menu {
                Button("Choose a Folder…") { model.chooseFolders() }
                Button("Connect to a Server…") { connecting = true }
            } label: { label("Add…", symbol: "plus", note: nil, dot: nil, on: false) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        } else {
            VStack(spacing: 6) {
                Button { model.chooseFolders() } label: { addLabel("Add a folder to the sidebar") }.buttonStyle(.plain)
                Button { connecting = true } label: { addLabel("Connect to a server") }.buttonStyle(.plain)
            }
            .padding(.top, 14)
        }
    }

    @ViewBuilder private func section(_ t: String) -> some View {
        if !inline { Heading(t).padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4) }
    }

    private func isCurrent(_ u: URL) -> Bool {
        if phones.showing != nil { return false }
        if case .files? = model.route {} else if case .place? = model.route {} else { return false }
        return model.active.url.standardizedFileURL.path == u.standardizedFileURL.path
    }

    private func row(_ u: URL, symbol: String? = nil, note: String? = nil, dot: Color? = nil, eject: (() -> Void)? = nil) -> some View {
        Button { model.route = .files; model.active.go(u) } label: {
            label(u.path == "/" ? "This Mac" : Places.name(u), symbol: symbol ?? Places.symbol(u), note: note, dot: dot, on: isCurrent(u), eject: eject)
        }
        .buttonStyle(.plain)
        .contextMenu { common(u) }
        .dropDestination(for: URL.self) { urls, _ in model.drop(urls, into: u); return true }
    }

    @ViewBuilder private func common(_ u: URL) -> some View {
        Button("Open") { model.route = .files; model.active.go(u) }
        Button("Open in Second Pane") {
            model.route = .files
            if model.panes.count < 2 { model.toggleSplit() }
            model.panes.last?.go(u)
        }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
        Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(u.path, forType: .string) }
        if !Places.favorites.contains(u) && !model.pinned.contains(u) { Button("Add to Sidebar") { model.pin(u) } }
    }

    @ViewBuilder private func label(_ name: String, symbol: String, note: String?, dot: Color?, on: Bool, eject: (() -> Void)? = nil) -> some View {
        if inline { InlinePlace(name: name, note: note, on: on, eject: eject) } else { full(name, symbol: symbol, note: note, dot: dot, on: on, eject: eject) }
    }

    private func full(_ name: String, symbol: String, note: String?, dot: Color?, on: Bool, eject: (() -> Void)?) -> some View {
        HStack(spacing: 10) {
            Icon(symbol).font(.system(size: 13)).foregroundStyle(on ? Theme.selectionText : Theme.accent).frame(width: 18)
            Text(name).font(.ui(size: 13, weight: on ? .semibold : .regular)).lineLimit(1).foregroundStyle(on ? Theme.selectionText : Theme.ink)
            Spacer(minLength: 4)
            if let note { Text(note).font(.ui(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            if let eject {
                Button(action: eject) { Icon("eject.fill").font(.system(size: 10)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).iconHelp("Eject")
            }
        }
        .padding(.horizontal, 10).frame(height: 32.d)
        .background(on ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: min(8, ThemeStore.shared.current.radius), style: .continuous))
        .contentShape(Rectangle())
    }

    private func addLabel(_ t: String) -> some View {
        HStack { Icon("plus"); Text(t).font(.ui(size: 12, weight: .semibold)); Spacer() }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10).frame(height: 34)
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.stroke, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .contentShape(Rectangle())
    }
}

/// A folder under Files in the sidebar: a short line with no icon.
private struct InlinePlace: View {
    let name: String, note: String?, on: Bool, eject: (() -> Void)?
    @State private var hover = false
    var body: some View {
        HStack(spacing: 6) {
            Text(name).font(.ui(size: 13, weight: on ? .semibold : .regular)).lineLimit(1)
            Spacer(minLength: 4)
            if let note { Text(note).font(.ui(size: 11)).foregroundStyle(Theme.ink2).lineLimit(1) }
            if let eject { Button(action: eject) { Image(systemName: "eject.fill").font(.system(size: 9)) }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Eject") }
        }
        .padding(.leading, 40).padding(.trailing, 10).frame(height: 22.d).frame(maxWidth: .infinity)
        .background(on ? Theme.selection : hover ? Skins.current.palette.hover : .clear, in: RoundedRectangle(cornerRadius: min(7, Skins.current.metrics.radius), style: .continuous))
        .contentShape(Rectangle()).onHover { hover = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct ConnectServerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var proto = "SMB"
    @State private var address = ""
    @State private var name = ""

    private let protos: [(String, String, String, String)] = [
        ("SMB", "smb://", "Windows PCs, NAS boxes, shared Macs", "192.168.1.20/Share"),
        ("WebDAV", "https://", "Nextcloud, Synology WebDAV, many web drives", "cloud.example.com/remote.php/dav"),
        ("FTP", "ftp://", "Older file servers (macOS mounts FTP read-only)", "files.example.com"),
        ("AFP", "afp://", "Older Macs and Time Capsules", "192.168.1.30"),
        ("SFTP", "sftp://", "Linux servers over SSH", "user@server.com"),
    ]

    var body: some View {
        let p = protos.first { $0.0 == proto } ?? protos[0]
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect to a server").font(.ui(size: 18, weight: .semibold))
            ThemeSegments(selection: $proto, options: protos.map { ($0.0, $0.0) })
            Text(p.2).font(.ui(size: 12)).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                Text(p.1).font(.ui(size: 13, design: .monospaced)).foregroundStyle(.secondary)
                TextField(p.3, text: $address).fieldLook()
            }
            TextField("Name in the sidebar (optional)", text: $name).fieldLook()
            if proto == "SFTP" {
                Text("macOS can't mount SFTP by itself. Install macFUSE and SSHFS, then mount the server to a folder and add that folder to the sidebar.")
                    .font(.ui(size: 11)).foregroundStyle(Theme.heat).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("macOS asks for your username and password and can save them in your Keychain. The server then shows up under Network.")
                    .font(.ui(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Connect") {
                    let clean = address.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"^[a-z]+://"#, with: "", options: .regularExpression)
                    let label = name.isEmpty ? (clean.split(separator: "/").first.map(String.init) ?? clean) : name
                    Locations.shared.connect(SavedServer(name: label, url: p.1 + clean, proto: proto))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || proto == "SFTP")
            }
        }
        .padding(22)
        .frame(width: 460)
    }
}


/// Favorite tools: shown in the sidebar and in Home's Jump To. Stored as a comma list in "utilities.pinned".
enum Favorites {
    static let key = "utilities.pinned"
    static var list: [String] {
        (UserDefaults.standard.string(forKey: key) ?? "clean,tidy,clipboard,pdf").split(separator: ",").map(String.init)
    }
    static func add(_ raw: String) {
        var l = list.filter { $0 != raw }; l.append(raw)
        UserDefaults.standard.set(l.joined(separator: ","), forKey: key)
    }
    static func remove(_ raw: String) {
        UserDefaults.standard.set(list.filter { $0 != raw }.joined(separator: ","), forKey: key)
    }
}

/// What a dragged tool carries: a tool card says "add me", a sidebar favorite says "I'm already there".
enum FavoriteDrag {
    static func card(_ t: ToolID) -> String { "vitalos-tool:" + t.rawValue }
    static func fav(_ t: ToolID) -> String { "vitalos-fav:" + t.rawValue }
    /// Any tool drag, card or favorite, as a ToolID raw value.
    static func tool(from s: String) -> String? {
        for p in ["vitalos-tool:", "vitalos-fav:"] where s.hasPrefix(p) {
            let raw = String(s.dropFirst(p.count)); return ToolID(rawValue: raw) != nil ? raw : nil
        }
        return nil
    }
    static func favorite(from s: String) -> String? {
        guard s.hasPrefix("vitalos-fav:") else { return nil }
        return String(s.dropFirst("vitalos-fav:".count))
    }
}


private struct JumpTopKey: PreferenceKey {
    static var defaultValue: CGFloat = 400
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}


/// The ? next to the search box: what you can type, with an example of each that runs when clicked.
struct SearchHelpButton: View {
    var run: (String) -> Void
    @State private var open = false

    static let topics: [(String, [String])] = [
        ("Find files", ["presentations in 2025", "big videos last month", "invoice pdf"]),
        ("Do the math", ["1200 * 12 * 0.0725", "(450 + 120) / 3"]),
        ("Convert money", ["100 usd to eur", "$50 in rubles"]),
        ("Quit apps", ["quit chrome", "quit idle apps"]),
        ("Sound", ["volume 30", "mute"]),
        ("Wi-Fi and Bluetooth", ["wifi off", "bluetooth on"]),
        ("Clean up", ["free up space", "duplicates"]),
        ("Open a tool or page", ["disk map", "pdf editor", "settings"]),
        ("Change the look", ["theme"]),
        ("Your iPhone", ["iphone", "ai alerts"]),
        ("Reminders", ["remind me to restart"]),
    ]

    var body: some View {
        Button { open.toggle() } label: { Icon("questionmark.circle").font(.system(size: 16)) }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help("What can I type here?")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("What you can type").font(.ui(size: 15, weight: .semibold))
                    Text("Click one to try it.").font(.ui(size: 12)).foregroundStyle(.secondary)
                    ForEach(Self.topics, id: \.0) { what, ex in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(what).font(.ui(size: 13, weight: .medium)).frame(width: 150, alignment: .leading)
                            HStack(spacing: 6) {
                                ForEach(ex, id: \.self) { e in
                                    Button { open = false; run(e) } label: {
                                        Text(e).font(.ui(size: 12, design: .monospaced)).foregroundStyle(Theme.accent)
                                            .padding(.horizontal, 8).padding(.vertical, 3)
                                            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.stroke))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(16).frame(width: 580, alignment: .leading).background(Theme.panel)
            }
    }
}


enum SearchWords { static let hint = "Find a file, or say what you want done" }

/// The bell: how many things need you, and the list. One step from anywhere.
struct BellButton: View {
    @ObservedObject private var needs = Needs.shared
    @State private var open = false
    var body: some View {
        let n = needs.list.count, p = Skins.current.palette
        Button { open.toggle() } label: {
            ToolGlyph(symbol: "bell", kit: "alerts", on: open).overlay(alignment: .topTrailing) {
                if n > 0 {
                    Text(n > 9 ? "9+" : "\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(p.onStrain).padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                        .background(p.strain, in: Capsule()).offset(x: 1, y: 1)
                }
            }
        }
        .buttonStyle(.plain).iconHelp(n == 0 ? "Alerts" : "Alerts, \(n) waiting")
        .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
    }
}
