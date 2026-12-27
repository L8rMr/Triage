import SwiftUI
import AppKit

/// The sidebar is the map, and floats at the left. Over the page: the arrows, what this page has, the small pulse, Alerts, and search.
struct AplShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @AppStorage("vitalos.sidebar") private var sidebar = true
    var body: some View {
        HStack(spacing: 0) {
            if sidebar { AplSidebar(shown: $sidebar).frame(width: 216).padding(8) }
            VStack(spacing: 0) {
                AplBar(sidebar: $sidebar).frame(height: 52)
                parts.page
            }
        }
        .ignoresSafeArea(edges: .top)
        .background { Button("") { sidebar.toggle() }.keyboardShortcut("s", modifiers: [.command, .option]).buttonStyle(.plain).opacity(0).accessibilityHidden(true) }
    }
}

// MARK: - The toolbar

private struct AplBar: View {
    @Binding var sidebar: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @AppStorage("inspector") private var info = true
    @State private var alerts = false
    @State private var speed = false
    @State private var volume = false

    var body: some View {
        let route = model.route ?? .home, files = model.isInBrowser && PhoneFiles.shared.showing == nil, big = route == .home || route == .heart
        GeometryReader { g in
            let tight = g.size.width < 860
            ZStack {
                DragArea()
                HStack(spacing: 10) {
                    if !sidebar { glass { key("preview", "Show the sidebar (⌥⌘S)", flip: true) { sidebar = true } }.padding(.leading, 76) }
                    glass {
                        key("back", "Back (⌘[)", off: !model.canGoBack) { model.goBack() }
                        key("forward", "Forward (⌘])", off: !model.canGoForward) { model.goForward() }
                    }
                    if files { AplFolderName(pane: model.active).layoutPriority(-1) }
                    Spacer(minLength: 0).allowsHitTesting(false)
                    if files { AplFileTools(pane: model.active, tight: tight) }
                    if route == .home {
                        glass {
                            key("speedup", "Speed Up") { speed = true }.popover(isPresented: $speed, arrowEdge: .bottom) { SpeedUpPanel { speed = false }.environmentObject(monitor).themedPanel() }
                            key("volume", "Volume") { volume = true }.popover(isPresented: $volume, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).themedPanel() }
                            key("sleep", "Sleep") { QuickAction.sleep() }
                        }
                    }
                    if !big { AplChip(words: !tight || !files) }
                    glass { key("alerts", needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting") { alerts.toggle() }.popover(isPresented: $alerts, arrowEdge: .bottom) { AlertsList { alerts = false }.environmentObject(model).environmentObject(monitor).themedPanel() } }
                        .overlay(alignment: .topTrailing) { if !needs.list.isEmpty { AplBadge(n: needs.list.count).offset(x: 3, y: -3).allowsHitTesting(false) } }
                    InlineSearchField(engine: model.search, placeholder: files || tight ? "Search" : SearchWords.hint, focusToken: model.searchFocus) { model.route = .search }
                        .environment(\.aplInGlass, true).padding(.horizontal, 4).frame(width: files ? (tight ? 128 : 150) : tight ? 170 : 336, height: 36).background { AplGlass() }
                    if files { glass { key("preview", "Preview, and “Can I delete this?” (⌥⌘I)", on: info) { info.toggle() } } }
                }
                .padding(.leading, sidebar ? 8 : 8).padding(.trailing, 12)
            }
        }
    }
    private func glass<C: View>(@ViewBuilder _ c: () -> C) -> some View { HStack(spacing: 0) { c() }.padding(.horizontal, 3).frame(height: 36).background { AplGlass() } }
    private func key(_ icon: String, _ help: String, off: Bool = false, on: Bool = false, flip: Bool = false, _ run: @escaping () -> Void) -> some View { AplKey(icon: icon, help: help, off: off, on: on, flip: flip, run: run) }
}
/// One symbol in a glass capsule.
struct AplKey: View {
    let icon: String, help: String
    var off = false, on = false, flip = false
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            Icon(kit: icon, "circle", size: 18).scaleEffect(x: flip ? -1 : 1).foregroundStyle(off ? Apl.mark : on ? Theme.accent : Apl.ink).frame(width: 34, height: 30)
                .background { if hover && !off { Capsule().fill(Apl.gray) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(off).onHover { hover = $0 }.iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// Still beating, on every page. Choosing it opens Heart.
private struct AplChip: View {
    let words: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Button { model.route = .heart } label: {
            HStack(spacing: 9) {
                PulseLine(bpm: monitor.bpm, color: Apl.green, place: .strip).frame(width: words ? 64 : 40, height: 22)
                Text("\(Int(monitor.bpm.rounded()))" + (words ? " bpm" : "")).font(Apl.font(13, .semibold)).monospacedDigit().foregroundStyle(Apl.ink).fixedSize()
            }
            .padding(.leading, 12).padding(.trailing, 13).frame(height: 36).background { AplGlass() }.contentShape(Capsule())
        }
        .buttonStyle(.plain).help("\(Beats.line(monitor.bpm)). Click for more.")
    }
}
private struct AplFolderName: View {
    @ObservedObject var pane: Pane
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Places.name(pane.url)).font(Apl.font(15, .bold)).lineLimit(1).truncationMode(.middle).accessibilityAddTraits(.isHeader)
            Text("\(pane.items.count) item\(pane.items.count == 1 ? "" : "s")").font(Apl.font(11)).foregroundStyle(Apl.ink2).lineLimit(1)
        }
        .foregroundStyle(Apl.ink)
    }
}
private struct AplFileTools: View {
    @ObservedObject var pane: Pane
    let tight: Bool
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @State private var filter = false
    var body: some View {
        HStack(spacing: 10) {
            if !tight {
                HStack(spacing: 0) {
                    view("list", "List", on: how == "list") { show("list") }
                    view("grid", "Icons", on: how == "grid") { show("grid") }
                    view("panes", "Two folders side by side (⌘D)", on: how == "panes") { show("panes") }
                }
                .padding(.horizontal, 3).frame(height: 36).background { AplGlass() }
                Button { filter.toggle() } label: {
                    HStack(spacing: 5) { Text("Filter").font(Apl.font(13)); Icon(kit: "down", "chevron.down", size: 12).foregroundStyle(Apl.ink2) }.foregroundStyle(pane.isFiltered ? Theme.accent : Apl.ink).padding(.horizontal, 14).frame(height: 36).background { AplGlass() }.contentShape(Capsule())
                }
                .buttonStyle(.plain).popover(isPresented: $filter, arrowEdge: .bottom) { FilterPopover(title: "Name and kind", options: pane.kindOptions, selection: $pane.filterKinds, text: $pane.filterText).themedPanel() }
            }
            Menu {
                // a narrow window has no room for the three buttons, so they're the first thing in here
                if tight { Picker("View As", selection: Binding(get: { how }, set: { show($0) })) { Text("List").tag("list"); Text("Icons").tag("grid"); Text("Two Folders").tag("panes") }.pickerStyle(.inline) }
                EraFileMenu(pane: pane)
            } label: { Icon(kit: "more", "ellipsis", size: 18).foregroundStyle(Apl.ink).frame(width: 36, height: 36).background { AplGlass() }.contentShape(Capsule()) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("New folder, sort, and more")
        }
        .background { EraFileKeys(pane: pane) }
    }
    private var how: String { model.panes.count > 1 ? "panes" : mode }
    private func show(_ to: String) {
        if to == how { return }
        if to == "panes" { model.toggleSplit(); return }
        if to == "grid", !Pro.allow("Icon view") { return }
        mode = to
        if model.panes.count > 1 { model.toggleSplit() }
    }
    private func view(_ icon: String, _ help: String, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Icon(kit: icon, "list.bullet", size: 18).foregroundStyle(Apl.ink).frame(width: 34, height: 30).background { if on { Capsule().fill(Apl.gray); Capsule().fill(Apl.gray).opacity(0.5) } }.contentShape(Rectangle()) }
            .buttonStyle(.plain).iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - The sidebar

private struct AplSidebar: View {
    @Binding var shown: Bool
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @AppStorage("apple.files") private var folders = false
    @AppStorage("apple.tools") private var tools = false
    /// Folded by hand while in Files: it stays folded until you leave.
    @State private var shut = false
    @ObservedObject private var store = ThemeStore.shared

    var body: some View {
        let mine = Nav.pinned(pinned), open = folders || model.isInBrowser && !shut
        VStack(spacing: 0) {
            ZStack(alignment: .trailing) {
                DragArea()
                Button { shown = false } label: { Icon(kit: "preview", "sidebar.left", size: 18).scaleEffect(x: -1).foregroundStyle(Apl.ink2).frame(width: 30, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("Hide the sidebar (⌥⌘S)").padding(.trailing, 9)
            }
            .frame(height: 38)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    computer
                    ForEach(Nav.main) { i in
                        NavButton(item: i) { on, hover in AplRow(icon: i.icon, symbol: i.symbol, title: i.title, on: on && !(i.id == "files" && open) && !(i.id == "tools" && tools && isTool), hover: hover) }
                            .overlay(alignment: .trailing) {
                                if i.id == "files" {
                                    HStack(spacing: 0) {
                                        if open { sign("add", "Add a folder") { model.chooseFolders() } }
                                        sign(open ? "down" : "forward", open ? "Hide the folders" : "Show the folders") { shut = open; folders = !open }
                                    }
                                } else if i.id == "tools" { sign(tools ? "down" : "forward", tools ? "Hide the tools" : "Show the tools") { tools.toggle() } }
                            }
                        if i.id == "files", open { LocationsSidebar(inline: true) }
                        if i.id == "tools", tools {
                            ForEach(ToolGroup.all.flatMap(\.items).filter { $0.tool != nil && $0.tool != .clean }) { t in
                                Button { model.route = t.route } label: { AplRow(icon: t.icon, symbol: t.symbol, title: t.title, on: model.route == t.route, hover: false, inset: 26).contentShape(Rectangle()) }.buttonStyle(.plain)
                            }
                        }
                    }
                    if !mine.isEmpty { Text("Pinned").font(Apl.font(11, .semibold)).foregroundStyle(Apl.ink2).padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 4) }
                    ForEach(mine) { i in NavButton(item: i) { on, hover in AplRow(icon: i.icon, symbol: i.symbol, title: i.title, on: on, hover: hover) } }
                }
                .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 6)
            }
            HStack(spacing: 2) {
                NavButton(item: Nav.settings) { on, hover in AplRow(icon: "settings", symbol: "gearshape", title: "Settings", on: on, hover: hover, soft: true) }
                AplSign(icon: "help", help: "Help", size: 18) { model.showHelp = true }
            }
            .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 10)
        }
        .background { AplGlass(r: 14, fill: Apl.side) }
        .takesTools()
        .onChange(of: model.isInBrowser) { _, now in if !now { shut = false } }
    }
    private var isTool: Bool { if case .tool? = model.route { return true }; return model.route == .tidy }
    private func sign(_ icon: String, _ help: String, _ run: @escaping () -> Void) -> some View { AplSign(icon: icon, help: help, size: 12, run: run) }

    /// Which computer this is, and what you can do with all of it.
    private var computer: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(Apl.green).frame(width: 9, height: 9).frame(width: 18)
                Text(Clock.computer).font(Apl.font(13, .semibold)).foregroundStyle(Apl.ink).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(Apl.ink2)
            }
            .padding(.horizontal, 8).frame(height: 28.d).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)").help("On for \(Clock.upFor)")
    }
}
/// A small sign with its own place to press.
private struct AplSign: View {
    let icon: String, help: String, size: CGFloat
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) { Icon(kit: icon, "chevron.right", size: size).foregroundStyle(Apl.ink2).frame(width: 28, height: 28).background { if hover { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Apl.gray) } }.contentShape(Rectangle()) }
            .buttonStyle(.plain).onHover { hover = $0 }.iconHelp(help)
    }
}
struct AplRow: View {
    let icon: String, symbol: String, title: String, on: Bool, hover: Bool
    var inset: CGFloat = 8, note: String? = nil, soft = false
    var body: some View {
        HStack(spacing: 8) {
            Icon(kit: icon, symbol, size: 18).foregroundStyle(soft ? Apl.ink2 : Apl.ink)
            Text(title).font(Apl.font(13, on ? .semibold : .regular)).foregroundStyle(Apl.ink).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 0)
            if let note { Text(note).font(Apl.font(11)).foregroundStyle(Apl.ink2).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .padding(.leading, inset).padding(.trailing, 8).frame(height: 28.d)
        .background { if on || hover { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Apl.chosen).opacity(on ? 1 : 0.5) } }
    }
}
