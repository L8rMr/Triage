import SwiftUI
import AppKit
import QuickLook

// What the three Windows looks share: the window's buttons, drawn menus, where things live, the list of files, and two charts.
// Nothing here draws in any one look's style: each hands in its own.

// MARK: - The window

enum WinDo {
    private static func act(_ f: (NSWindow) -> Void) { if let w = NSApp.keyWindow ?? NSApp.mainWindow { f(w) } }
    static func close() { act { $0.performClose(nil) } }
    static func minimize() { act { $0.miniaturize(nil) } }
    static func zoom() { act { $0.zoom(nil) } }
    static func send(_ s: Selector) { NSApp.sendAction(s, to: nil, from: nil) }
}

/// Whether the title bar is lit. In pictures it always is.
struct WinActive<Content: View>: View {
    @Environment(\.controlActiveState) private var state
    @ViewBuilder let content: (Bool) -> Content
    var body: some View { content(Shots.active || state != .inactive) }
}

/// Where you are, in words and as a picture from the kit.
struct WinPlace {
    let title: String, icon: String
    @MainActor static func now(_ m: AppModel) -> WinPlace {
        let r = m.route ?? .home
        switch r {
        case .files, .place: return WinPlace(title: Places.name(m.active.url), icon: m.active.url.path == Places.trash.path ? "trash" : "folder")
        case .search: return WinPlace(title: "Search", icon: "search")
        case .tidy: return WinPlace(title: ToolID.tidy.title, icon: ToolID.tidy.kit)
        case .tool(let t): return WinPlace(title: t.title, icon: t.kit)
        case .heart, .extra: return WinPlace(title: "Heart", icon: "heart")
        default:
            let n = (Nav.all + [Nav.settings]).first { $0.route == r } ?? Nav.all[0]
            return WinPlace(title: n.title, icon: n.icon)
        }
    }
    /// What a page found and its note, as one line of whole sentences.
    static func line(_ p: HeadParts) -> String {
        let said = [p.kicker == nil ? nil : p.title, p.note].compactMap { $0 }.filter { !$0.isEmpty }
        guard said.count > 1 else { return said.first ?? "" }
        return said.map { ".?!:".contains($0.last ?? ".") ? $0 : $0 + "." }.joined(separator: " ")
    }
    /// The picture that goes with a page's name.
    static func icon(_ title: String) -> String? {
        if let other = ["Heart": "heart", "Help": "help", "Search": "search", "Processor": "processor", "Memory": "memory", "Heat": "sensors", "Disk": "storage", "Battery": "battery"][title] { return other }
        return (Nav.all + [Nav.settings]).first { $0.title == title }?.icon ?? ToolID.allCases.first { $0.title == title }?.kit
    }
}

/// A folder, drive, phone, or server at the side.
struct WinSpot: Identifiable {
    let id: String, name: String, icon: String
    var note: String? = nil
    var on = false
    var url: URL? = nil
    var mine = false
    var eject: (() -> Void)? = nil
    let go: () -> Void

    @MainActor static func all(_ m: AppModel) -> [WinSpot] {
        let l = Locations.shared, phones = PhoneFiles.shared, here = m.isInBrowser && phones.showing == nil ? m.active.url.standardizedFileURL.path : ""
        func icon(_ u: URL) -> String { u.path == Places.home.path ? "home" : u.path == Places.downloads.path ? "download" : KitNames.of(Places.symbol(u)) ?? "folder" }
        func spot(_ u: URL, _ kit: String? = nil, note: String? = nil, mine: Bool = false, eject: (() -> Void)? = nil) -> WinSpot {
            WinSpot(id: u.path, name: Places.name(u), icon: kit ?? icon(u), note: note, on: here == u.standardizedFileURL.path, url: u, mine: mine, eject: eject) { m.route = .files; m.active.go(u) }
        }
        var out = Places.favorites.map { spot($0) }
        out += m.pinned.map { spot($0, mine: true) }
        out += l.cloud.map { spot($0) }
        let root = URL(fileURLWithPath: "/")
        out.append(spot(root, "storage", note: Shots.active ? "268 GB free" : l.free(root)))
        out += l.volumes.map { u in spot(u, "storage", note: l.free(u)) { l.eject(u) } }
        out += phones.phones.map { p in WinSpot(id: "phone." + p.id, name: p.name, icon: "phone", note: p.sharing == "off" ? "off" : nil, on: phones.showing == p.id) { m.route = .files; phones.showing = p.id } }
        out += l.network.map { u in spot(u, "network") { l.eject(u) } }
        out += l.servers.map { s in WinSpot(id: "server." + s.url, name: s.name, icon: "ports", note: s.proto) { l.connect(s) } }
        out.append(spot(Places.trash, "trash"))
        return out
    }
}

/// What a place at the side can do with a right-click, and with files dropped on it.
struct WinSpotWays: ViewModifier {
    let spot: WinSpot
    @EnvironmentObject var model: AppModel
    func body(content: Content) -> some View {
        content
            .rightClick {
                Button("Open", action: spot.go)
                if let u = spot.url {
                    Button("Open in Second Pane") { model.route = .files; if model.panes.count < 2 { model.toggleSplit() }; model.panes.last?.go(u) }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                    Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(u.path, forType: .string) }
                    if spot.mine { Button("Remove from Sidebar") { model.unpin(u) } }
                }
                if let e = spot.eject { Button("Eject \(spot.name)", action: e) }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard let u = spot.url else { return false }
                model.drop(urls, into: u)
                return true
            }
    }
}

/// "Add a folder", with its two ways.
struct WinAddPlace<Look: View>: View {
    @EnvironmentObject var model: AppModel
    @State private var connecting = false
    @ViewBuilder let look: Look
    var body: some View {
        Menu {
            Button("Choose a Folder…") { model.chooseFolders() }
            Button("Connect to a Server…") { connecting = true }
        } label: { look }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .sheet(isPresented: $connecting) { ConnectServerSheet().themedPanel() }
    }
}

/// The computer's own menu, wherever its name stands.
struct WinComputerMenu<Look: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder let look: Look
    var body: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: { look }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)").help("On for \(Clock.upFor)")
    }
}

/// Buttons with something behind them: the panel hangs from the button itself.
struct WinPop: View {
    enum What { case speed, volume, alerts }
    let what: What
    let face: (_ open: Bool, _ flip: @escaping () -> Void) -> AnyView
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open = false
    var body: some View {
        face(open) { open.toggle() }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                Group {
                    switch what {
                    case .speed: SpeedUpPanel { open = false }
                    case .volume: MixerPanel().padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true)
                    case .alerts: AlertsList { open = false }
                    }
                }
                .environmentObject(model).environmentObject(monitor).themedPanel()
            }
    }
}

// MARK: - Menus, drawn

struct WinItem: Identifiable {
    let id = UUID()
    var title = "", key = "", icon: String? = nil
    var on = true, ticked = false, line = false
    var kids: [WinItem] = []
    var run: () -> Void = {}
    static var rule: WinItem { WinItem(line: true) }
}
struct WinMenu { let title: String, items: [WinItem] }

final class WinMenuState: ObservableObject {
    @Published var open: Int?
    @Published var frames: [Int: CGRect] = [:]
}
private struct WinFrames: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { $1 } }
}

/// How a look draws its menus.
struct WinMenuStyle {
    var font: Font, row: CGFloat, gutter: CGFloat, icons: Bool
    var ink: Color, off: Color, pick: Color, pickInk: Color, rule: Color
    let box: (AnyView) -> AnyView
}

enum WinMenus {
    static let titles = ["File", "Edit", "View", "Go", "Tools", "Help"]

    @MainActor static func make(_ i: Int, _ m: AppModel) -> [WinItem] {
        let files = m.isInBrowser, p = m.active, picked = Array(p.selection), d = UserDefaults.standard
        switch i {
        case 0:
            return [
                WinItem(title: "New Folder", key: "⇧⌘N", icon: "newfolder") { if !m.isInBrowser { m.route = .files }; m.newFolder() },
                WinItem(title: "Open", icon: "folder", on: files && !picked.isEmpty) { picked.prefix(10).forEach { m.open($0, in: p) } },
                WinItem(title: "Quick Look", key: "Space", icon: "preview", on: files && !picked.isEmpty) { m.peek = picked.first },
                .rule,
                WinItem(title: "Move to Trash", key: "⌘⌫", icon: "trash", on: files && !picked.isEmpty) { m.trash(picked) },
                WinItem(title: "Show in Finder", on: files) { NSWorkspace.shared.activateFileViewerSelecting(picked.isEmpty ? [p.url] : picked) },
                .rule,
                WinItem(title: "Close", key: "⌘W") { WinDo.close() },
            ]
        case 1:
            return [
                WinItem(title: "Undo", key: "⌘Z", icon: "undo", on: UndoCenter.shared.last != nil) { UndoCenter.shared.undoLast() },
                .rule,
                WinItem(title: "Cut", key: "⌘X") { WinDo.send(#selector(NSText.cut(_:))) },
                WinItem(title: "Copy", key: "⌘C") { WinDo.send(#selector(NSText.copy(_:))) },
                WinItem(title: "Paste", key: "⌘V") { WinDo.send(#selector(NSText.paste(_:))) },
                .rule,
                WinItem(title: "Select All", key: "⌘A") { if m.isInBrowser { p.selection = Set(p.visible.map(\.url)) } else { WinDo.send(#selector(NSText.selectAll(_:))) } },
                .rule,
                WinItem(title: "Find", key: "⌘K", icon: "search") { m.searchFocus += 1 },
            ]
        case 2:
            let mode = Pro.isUnlocked ? d.string(forKey: "viewMode") ?? "list" : "list", side = d.object(forKey: "inspector") as? Bool ?? true
            func sort(_ t: String, _ k: String) -> WinItem { WinItem(title: "Sort by " + t, on: files, ticked: files && p.sortKey == k) { p.setSort(k, ascending: k == "name" || k == "kind") } }
            return [
                WinItem(title: "Large Icons", on: files, ticked: files && mode == "grid") { if Pro.allow("Icon view") { d.set("grid", forKey: "viewMode") } },
                WinItem(title: "Details", on: files, ticked: files && mode == "list") { d.set("list", forKey: "viewMode") },
                .rule, sort("Name", "name"), sort("Size", "size"), sort("Type", "kind"), sort("Date Modified", "modified"), .rule,
                WinItem(title: "Two Panes", key: "⌘D", on: files, ticked: m.panes.count > 1) { m.toggleSplit() },
                WinItem(title: "Preview", key: "⌥⌘I", on: files, ticked: files && side) { d.set(!side, forKey: "inspector") },
                WinItem(title: "Hidden Files", key: "⇧⌘.", on: files, ticked: p.showHidden) { p.showHidden.toggle() },
                .rule,
                WinItem(title: "Refresh", on: files) { m.reloadAll() },
            ]
        case 3:
            var out: [WinItem] = [
                WinItem(title: "Back", key: "⌘[", icon: "back", on: m.canGoBack) { m.goBack() },
                WinItem(title: "Forward", key: "⌘]", icon: "forward", on: m.canGoForward) { m.goForward() },
                .rule,
            ]
            for (n, x) in Nav.all.enumerated() { out.append(WinItem(title: x.title, key: "⌘\(n + 1)", icon: x.icon, ticked: x.isOn(m.route)) { m.route = x.route }) }
            let last: [WinItem] = [.rule,
                    WinItem(title: "Downloads", icon: "download") { m.route = .files; m.active.go(Places.downloads) },
                    WinItem(title: "Trash", icon: "trash") { m.route = .files; m.active.go(Places.trash) }]
            return out + last
        case 4:
            let groups: [WinItem] = ToolGroup.all.map { g in
                let kids: [WinItem] = g.items.map { t in WinItem(title: t.title, icon: t.icon) { m.route = t.route } }
                return WinItem(title: g.title, kids: kids)
            }
            let last: [WinItem] = [.rule,
                    WinItem(title: "Sleep", icon: "sleep") { QuickAction.sleep() },
                    WinItem(title: "Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() },
                    .rule,
                    WinItem(title: "Settings", key: "⌘,", icon: "settings") { m.route = .settings }]
            return groups + last
        default:
            return [
                WinItem(title: "How to Use Triage", key: "⇧⌘/", icon: "help") { m.showHelp = true },
                WinItem(title: "Quick Tour") { m.startTour(.quick) },
                WinItem(title: "In-Depth Tour") { m.startTour(.deep) },
                .rule,
                WinItem(title: "About Triage", icon: "appmark") { OpenSettings.section("License") },
            ]
        }
    }
}

/// File, Edit, View. The menus also stand in the Mac's own menu bar.
struct WinMenuBar: View {
    @ObservedObject var state: WinMenuState
    let look: (_ title: String, _ open: Bool, _ hover: Bool) -> AnyView
    var body: some View {
        HStack(spacing: 0) { ForEach(WinMenus.titles.indices, id: \.self) { i in Word(i: i, state: state, look: look) } }
            .onPreferenceChange(WinFrames.self) { f in DispatchQueue.main.async { if state.frames != f { state.frames = f } } }
    }
    private struct Word: View {
        let i: Int
        @ObservedObject var state: WinMenuState
        let look: (String, Bool, Bool) -> AnyView
        @State private var hover = false
        var body: some View {
            Button { state.open = state.open == i ? nil : i } label: { look(WinMenus.titles[i], state.open == i, hover).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .onHover { h in hover = h; if h, state.open != nil { state.open = i } }
                .background(GeometryReader { g in Color.clear.preference(key: WinFrames.self, value: [i: g.frame(in: .named("winshell"))]) })
        }
    }
}

/// Over the whole window while a menu is open: a click anywhere else closes it.
struct WinMenuDrop: View {
    @ObservedObject var state: WinMenuState
    let style: WinMenuStyle
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let i = state.open, let f = state.frames[i] {
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001).contentShape(Rectangle()).onTapGesture { state.open = nil }.padding(.top, f.maxY).accessibilityHidden(true)
                Button("") { state.open = nil }.keyboardShortcut(.cancelAction).buttonStyle(.plain).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
                WinMenuList(items: WinMenus.make(i, model), style: style) { state.open = nil }.offset(x: f.minX, y: f.maxY)
            }
        }
    }
}

struct WinMenuList: View {
    let items: [WinItem], style: WinMenuStyle, close: () -> Void
    @State private var at: Int?
    var body: some View {
        style.box(AnyView(VStack(alignment: .leading, spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                if items[i].line { style.rule.frame(height: 1).padding(.vertical, 4).padding(.horizontal, 1).frame(maxWidth: .infinity) }
                else { row(items[i], i).zIndex(at == i ? 1 : 0) }
            }
        }
        .fixedSize()))
    }

    private func row(_ x: WinItem, _ i: Int) -> some View {
        let lit = at == i && x.on
        return Button {
            guard x.on, x.kids.isEmpty else { return }
            close(); x.run()
        } label: {
            HStack(spacing: 0) {
                ZStack {
                    if x.ticked { CheckMark().stroke(lit ? style.pickInk : style.ink, lineWidth: 1.8).frame(width: 9, height: 8) }
                    else if style.icons, let n = x.icon { Icon(kit: n, "circle", size: 16).opacity(x.on ? 1 : 0.4) }
                }
                .frame(width: style.gutter)
                Text(x.title)
                Spacer(minLength: 28)
                if x.kids.isEmpty { Text(x.key) } else { Image(systemName: "arrowtriangle.right.fill").font(.system(size: 6)) }
            }
            .font(style.font).foregroundStyle(!x.on ? style.off : lit ? style.pickInk : style.ink).lineLimit(1)
            .padding(.trailing, 10).frame(height: style.row).frame(maxWidth: .infinity)
            .background(lit ? style.pick : .clear).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { at = i } }
        .overlay(alignment: .topLeading) {
            if at == i, !x.kids.isEmpty {
                GeometryReader { g in AnyView(WinMenuList(items: x.kids, style: style, close: close).fixedSize().offset(x: g.size.width - 3, y: -3)) }
            }
        }
    }
}

// MARK: - The list of files

/// A list with columns, in whichever order and clothes a look wants. Choosing works as everywhere: Command adds, Shift takes a run.
struct WinFiles: View {
    enum Part: CaseIterable { case name, size, kind, date }
    struct Look {
        var order: [Part], height: CGFloat, headHeight: CGFloat
        var words: Font, ink2: Color, icon: CGFloat, date: CGFloat = 128, dateName = "Modified"
        let head: (_ title: String, _ sorted: Bool, _ up: Bool, _ right: Bool) -> AnyView
        let row: (_ row: AnyView, _ on: Bool, _ hover: Bool) -> AnyView
        /// Behind a column that's sorted.
        var sorted: Color? = nil
        /// Room at the sides of the rows and heads.
        var side: CGFloat = 0
    }
    @ObservedObject var pane: Pane
    let look: Look
    @EnvironmentObject var model: AppModel
    @Environment(\.narrow) private var narrow
    @AppStorage("inspector") private var inspector = true
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue
    @State private var anchor: URL?

    private var parts: [Part] { narrow || model.panes.count > 1 ? look.order.filter { $0 != .kind } : look.order }
    private func key(_ p: Part) -> String { switch p { case .name: return "name"; case .size: return "size"; case .kind: return "kind"; case .date: return "modified" } }
    private func title(_ p: Part) -> String { switch p { case .name: return "Name"; case .size: return "Size"; case .kind: return "Type"; case .date: return look.dateName } }
    private func width(_ p: Part) -> CGFloat? { switch p { case .name: return nil; case .size: return 78; case .kind: return 104; case .date: return look.date } }

    var body: some View {
        let l = parts, groups = Grouper.group(pane.visible, by: GroupBy(rawValue: groupBy) ?? .none)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(l, id: \.self) { p in
                    let k = key(p), now = pane.sortKey == k
                    Button { pane.setSort(k, ascending: now ? !pane.sortAscending : p == .name || p == .kind) } label: {
                        look.head(title(p), now, pane.sortAscending, p == .size).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).frame(width: width(p)).frame(maxWidth: p == .name ? .infinity : nil)
                }
            }
            .frame(height: look.headHeight).padding(.horizontal, look.side)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { g in
                        if !g.id.isEmpty { Heading(g.id).padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 4) }
                        ForEach(g.items) { f in line(f, l) }
                    }
                }
                .padding(.horizontal, look.side).padding(.bottom, 4)
            }
            .background {
                HStack(spacing: 0) {
                    ForEach(l, id: \.self) { p in
                        ((look.sorted != nil && pane.sortKey == key(p) ? look.sorted : nil) ?? Color.clear).frame(width: width(p)).frame(maxWidth: p == .name ? .infinity : nil)
                    }
                }
                .padding(.horizontal, look.side)
                .contentShape(Rectangle()).onTapGesture { pane.selection = [] }
            }
        }
    }

    private func line(_ f: FileItem, _ l: [Part]) -> some View {
        let on = pane.selection.contains(f.url)
        return WinHover { hover in
            look.row(AnyView(HStack(spacing: 0) {
                ForEach(l, id: \.self) { p in cell(f, p, on).frame(width: width(p), alignment: p == .size ? .trailing : .leading).frame(maxWidth: p == .name ? .infinity : nil, alignment: .leading) }
            }
            .frame(height: look.height)), on, hover)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.open(f.url, in: pane) }
        .onTapGesture { choose(f) }
        .fileAccessibility(f, selected: on, open: { model.open(f.url, in: pane) }, select: { choose(f) })
        .rightClick { FileMenu(urls: on ? Array(pane.selection) : [f.url], pane: pane, model: model) }
        .draggable(f.url)
    }

    @ViewBuilder private func cell(_ f: FileItem, _ p: Part, _ on: Bool) -> some View {
        switch p {
        case .name:
            HStack(spacing: 5) {
                Skins.current.fileArt(f, look.icon)
                Text(f.name).font(look.words).lineLimit(1).truncationMode(.middle).nameLook(on)
                Spacer(minLength: 4)
                if !inspector { SafetyBadge(url: f.url) }
            }
            .padding(.leading, 4).padding(.trailing, 6)
        case .size: Text(f.isDir ? "" : Fmt.gb(f.size, 1)).font(look.words).monospacedDigit().lineLimit(1).padding(.trailing, 8)
        case .kind: Text(FileWords.kind(f.url.pathExtension, folder: f.isDir)).font(look.words).foregroundStyle(look.ink2).lineLimit(1).padding(.leading, 6)
        case .date: Text(Self.when(f.modified)).font(look.words).monospacedDigit().foregroundStyle(look.ink2).lineLimit(1).padding(.leading, 6)
        }
    }
    static func when(_ d: Date) -> String { d > .distantPast ? stamp.string(from: d) : "" }
    private static let stamp: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "M/d/yy h:mm a"; return f }()

    private func choose(_ f: FileItem) {
        model.activePane = model.panes.firstIndex { $0.id == pane.id } ?? 0
        let flags = NSEvent.modifierFlags, all = pane.visible
        if flags.contains(.shift), let a = anchor, let i = all.firstIndex(where: { $0.url == a }), let j = all.firstIndex(where: { $0.url == f.url }) {
            pane.selection = Set(all[min(i, j)...max(i, j)].map(\.url))
        } else if flags.contains(.command) {
            if pane.selection.contains(f.url) { pane.selection.remove(f.url) } else { pane.selection.insert(f.url) }
            anchor = f.url
        } else { pane.selection = [f.url]; anchor = f.url }
    }
}
extension Skin {
    @MainActor func fileArt(_ f: FileItem, _ size: CGFloat) -> AnyView {
        // this look's own pictures of kinds of files, where the kit has them in color
        let kind = "kind-\(f.isDir ? "folder" : FileWords.icon(f.url.pathExtension)).png"
        if f.url.pathExtension != "app", let art = kit.art(kind) { return AnyView(Image(nsImage: art).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size).accessibilityHidden(true)) }
        return AnyView(FileIcon(url: f.url, folder: f.isDir, size: size - 2))
    }
}

struct WinHover<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @State private var on = false
    var body: some View { content(on).onHover { on = $0 } }
}

/// The folders themselves, one or two of them, with everything a folder can say (not allowed, empty, still opening) in the shared words.
struct WinPanes: View {
    let look: WinFiles.Look
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(model.panes.enumerated()), id: \.element.id) { i, p in
                One(pane: p, look: look, mode: Pro.isUnlocked ? mode : "list", active: i == model.activePane).simultaneousGesture(TapGesture().onEnded { model.activePane = i })
            }
        }
    }
    private struct One: View {
        @ObservedObject var pane: Pane
        let look: WinFiles.Look, mode: String, active: Bool
        @EnvironmentObject var model: AppModel
        @State private var over = false
        var body: some View {
            if mode == "grid" || pane.accessDenied || pane.visible.isEmpty { PaneView(pane: pane, isActive: active, mode: mode).padding(.top, 8) }
            else {
                VStack(spacing: 0) {
                    if model.panes.count > 1 {
                        HStack { Crumbs(pane: pane); Spacer(minLength: 0) }.padding(.horizontal, 8).frame(height: 24)
                        Rectangle().fill(active ? Theme.accent : Theme.stroke).frame(height: 1)
                    }
                    WinFiles(pane: pane, look: look)
                }
                .overlay { if over { Rectangle().strokeBorder(Theme.accent, lineWidth: 2) } }
                .dropDestination(for: URL.self) { urls, _ in model.drop(urls, into: pane.url); return true } isTargeted: { over = $0 }
            }
        }
    }
}

/// The keys the shared Files page answers to, for a look that lays Files out itself.
struct WinFileKeys: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("inspector") private var inspector = true
    var body: some View {
        Group {
            Button("") { model.peek = pane.selection.first }.keyboardShortcut(.space, modifiers: []).disabled(pane.selection.isEmpty)
            Button("") { model.trash(Array(pane.selection)) }.keyboardShortcut(.delete, modifiers: .command).disabled(pane.selection.isEmpty)
            Button("") { pane.goUp() }.keyboardShortcut(.upArrow, modifiers: .command)
            Button("") { inspector.toggle() }.keyboardShortcut("i", modifiers: [.command, .option])
        }
        .buttonStyle(.plain).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }
}

/// Files, laid out by a look: its list, the preview beside it (or over it when there's no room), and a phone's files.
struct WinFilesPage<Under: View>: View {
    let look: WinFiles.Look, rule: Color
    @ViewBuilder let under: Under
    /// Two folders need the preview's room; it comes over them once a file is chosen.
    private var over: Bool { narrow || model.panes.count > 1 }
    @EnvironmentObject var model: AppModel
    @ObservedObject private var phones = PhoneFiles.shared
    @AppStorage("inspector") private var inspector = true
    @Environment(\.narrow) private var narrow
    var body: some View {
        Group {
            if let id = phones.showing { PhonePane(id: id).id(id) } else {
                HStack(spacing: 0) {
                    VStack(spacing: 0) { WinPanes(look: look); under }
                    if inspector && !over { side }
                }
                .overlay(alignment: .trailing) { if inspector && over && !model.active.selection.isEmpty { side } }
                .background { WinFileKeys(pane: model.active) }
                .quickLookPreview($model.peek)
            }
        }
        .onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
    private var side: some View {
        HStack(spacing: 0) { rule.frame(width: 1); InspectorSlot(pane: model.active) }.background(Skins.current.palette.bg)
    }
}

/// What the bottom line says about the folder in front of you.
struct WinFilesCount: View {
    @ObservedObject var pane: Pane
    let look: (_ things: String, _ size: String) -> AnyView
    var body: some View {
        let picked = pane.items.filter { pane.selection.contains($0.url) }, l = picked.isEmpty ? pane.items : picked
        let n = pane.items.count
        look(picked.isEmpty ? "\(n) thing\(n == 1 ? "" : "s")" : "\(picked.count) of \(n) chosen", Fmt.gb(l.reduce(0) { $0 + $1.size }, 1))
    }
}

// MARK: - Old downloads, by name

/// The biggest downloads nobody has opened in 90 days, for a Home that lists them.
final class WinOld: ObservableObject {
    static let shared = WinOld()
    @Published private(set) var list: [(name: String, url: URL, size: Int64)] = []
    private var at = Date.distantPast
    func load() {
        if Shots.active { list = (Sample.targets.first { $0.id == "olddl" }?.parts ?? []).map { ($0.name, $0.url, $0.size) }; return }
        guard Date().timeIntervalSince(at) > 300 else { return }
        at = Date()
        Task { @MainActor in
            let cut = Date().addingTimeInterval(-90 * 86_400)
            let old: [FileItem] = await Work.run {
                let all = FS.list(Places.downloads, showHidden: false).filter { !$0.isDir && $0.added < cut }
                return Array(all.sorted { $0.size > $1.size }.prefix(4))
            }
            list = old.map { ($0.name, $0.url, $0.size) }
        }
    }
}

// MARK: - Charts

/// A round disk seen from a little above. Parts of the whole, in order, each with the color of its side wall.
struct WinPie: View, Equatable {
    struct Part: Equatable { let part: Double, color: Color, side: Color }
    let parts: [Part], ink: Color, deep: CGFloat, from: Double
    var body: some View {
        Canvas { g, box in
            let top = CGRect(x: 1, y: 1, width: box.width - 2, height: box.height - deep - 2), low = top.offsetBy(dx: 0, dy: deep)
            func at(_ a: Double, _ r: CGRect) -> CGPoint { CGPoint(x: r.midX + r.width / 2 * CGFloat(cos(a)), y: r.midY + r.height / 2 * CGFloat(sin(a))) }
            func arc(_ a: Double, _ b: Double, _ r: CGRect) -> [CGPoint] { (0...48).map { at(a + (b - a) * Double($0) / 48, r) } }
            let line = GraphicsContext.Shading.color(ink), full = 2 * Double.pi
            var a = from
            for p in parts where p.part > 0 {
                let b = a + p.part * full
                // the side shows only along the front: 0 to 180 degrees
                for turn in [-full, 0, full] {
                    let s = max(a, turn), e = min(b, turn + .pi)
                    if e > s {
                        var side = Path(); side.addLines(arc(s, e, top) + arc(s, e, low).reversed()); side.closeSubpath()
                        g.fill(side, with: .color(p.side)); g.stroke(side, with: line, lineWidth: 1)
                    }
                }
                a = b
            }
            a = from
            for p in parts where p.part > 0 {
                let b = a + p.part * full
                var slice = Path(); slice.addLines([CGPoint(x: top.midX, y: top.midY)] + arc(a, b, top)); slice.closeSubpath()
                g.fill(slice, with: .color(p.color)); g.stroke(slice, with: line, lineWidth: 1)
                a = b
            }
        }
        .accessibilityHidden(true)
    }
}

/// The day's heart rates as parts of a chart, 0 to 1 across and up.
enum WinDay {
    static func beats(_ d: HomeModel.Day, _ lo: Double, _ hi: Double) -> [CGPoint] {
        let span = max(d.to.timeIntervalSince(d.from), 1)
        return d.beats.map { CGPoint(x: $0.t.timeIntervalSince(d.from) / span, y: min(max(($0.bpm - lo) / (hi - lo), 0), 1)) }
    }
    static func line(_ v: [Double], _ lo: Double, _ hi: Double) -> [CGPoint] {
        v.enumerated().map { CGPoint(x: Double($0.offset) / Double(max(v.count - 1, 1)), y: min(max(($0.element - lo) / (hi - lo), 0), 1)) }
    }
}
