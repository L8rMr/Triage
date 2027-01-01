import SwiftUI
import AppKit

/// One of the three buttons at the end of a title bar.
struct W95Caption: View {
    let which: W95Glyph.Which, help: String, run: () -> Void
    var body: some View {
        Button(action: run) {
            W95Glyph(which).drawn().offset(y: which == .min ? 3 : 0).frame(width: 16 + W95.grow, height: 14 + W95.grow)
        }
        .buttonStyle(W95Press()).iconHelp(help)
    }
}

/// Title bar, menus, a toolbar with only what this page can use, one tree that holds everything, and the pulse in the status bar.
struct W95Shell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @StateObject private var menus = WinMenuState()
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.dialogs) private var dialogs

    var body: some View {
        let g = W95.grow
        VStack(spacing: 0) {
            WinActive { on in if let d = dialogs { W95Lit(center: d, on: on) } else { W95TitleBar(on: on) } }.frame(height: store.chromeOn ? 18 + g : 28)
            WinMenuBar(state: menus) { t, open, _ in
                AnyView(Text(t).font(W95.font()).foregroundStyle(open ? Color.white : Color.black).padding(.horizontal, 7).frame(height: 18 + g).background { open ? W95.navy : .clear })
            }
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 20 + g)
            W95Etch()
            W95Toolbar().frame(height: 29 + g)
            W95Etch().padding(.bottom, 2)
            HStack(spacing: 4) {
                VStack(spacing: 1) {
                    W95Cell("All of Triage").frame(height: 19 + g)
                    W95Tree()
                }
                .frame(width: 224 + g * 12)
                VStack(spacing: 1) {
                    W95PageHead(pane: model.active).frame(height: 19 + g)
                    parts.page.background { PageGround(own: .clear) }.clipped().padding(2).background { W95Bevel(.field) }
                }
            }
            W95Status().frame(height: 22 + g).padding(.top, 2)
        }
        .padding(4).background { W95Bevel(.window) }
        .coordinateSpace(name: "winshell")
        .overlay(alignment: .topLeading) { WinMenuDrop(state: menus, style: Self.menu) }
        .ignoresSafeArea(edges: .top)
    }

    static var menu: WinMenuStyle {
        WinMenuStyle(font: W95.font(), row: 18 + W95.grow, gutter: 21, icons: false, ink: .black, off: W95.shadow, pick: W95.navy, pickInk: .white, rule: W95.shadow) { c in
            AnyView(c.padding(3).background { W95Bevel(.window) })
        }
    }
}

/// Gray while a question is up.
private struct W95Lit: View {
    @ObservedObject var center: DialogCenter
    let on: Bool
    var body: some View { W95TitleBar(on: on && center.open == nil) }
}

private struct W95TitleBar: View {
    let on: Bool
    @EnvironmentObject var model: AppModel
    var body: some View {
        let own = ThemeStore.shared.chromeOn, now = WinPlace.now(model)
        ZStack {
            on ? W95.navy : W95.shadow
            DragArea()
            HStack(spacing: 0) {
                if own { W95Pix("appmark").padding(.leading, 2).padding(.trailing, 4) } else { Spacer(minLength: 0) }
                Text("\(model.route == .home ? Clock.computer : now.title) - Triage").font(W95.font(bold: true)).foregroundStyle(on ? Color.white : Color.black).lineLimit(1).allowsHitTesting(false)
                Spacer(minLength: 8)
                if own {
                    W95Caption(which: .min, help: "Minimize", run: WinDo.minimize)
                    W95Caption(which: .max, help: "Zoom", run: WinDo.zoom)
                    W95Caption(which: .close, help: "Close", run: WinDo.close).padding(.leading, 2).padding(.trailing, 2)
                }
            }
        }
    }
}

private struct W95Toolbar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    var body: some View {
        ViewThatFits(in: .horizontal) { bar(2); bar(1); bar(0) }
    }

    /// `room`: 2 has every word, 1 a shorter label, 0 pictures only and the shortest field.
    private func bar(_ room: Int) -> some View {
        HStack(spacing: 0) {
            WinComputerMenu {
                HStack(spacing: 5) {
                    W95Pix("computer"); Text(Clock.computer).font(W95.font()).foregroundStyle(Color.black).lineLimit(1); Spacer(minLength: 0)
                    W95Glyph(.down).drawn().frame(width: 16, height: 17).background { W95Bevel(.window) }
                }
                .padding(.leading, 5).padding(.trailing, 2).frame(width: room == 2 ? 220 : 160, height: 21 + W95.grow).background { W95Bevel(.field, fill: .white) }.contentShape(Rectangle())
            }
            .padding(.trailing, 9)
            W95Tool(icon: "back", help: "Back (⌘[)") { model.goBack() }.disabled(!model.canGoBack)
            W95Tool(icon: "forward", help: "Forward (⌘])") { model.goForward() }.disabled(!model.canGoForward)
            W95Tool(icon: "undo", words: room > 0 ? "Undo" : nil, help: undo.last == nil ? "There is nothing to undo." : "Undo (⌘Z)") { undo.undoLast() }.disabled(undo.last == nil).padding(.horizontal, 9)
            page(room > 0)
            Spacer(minLength: 12)
            Text(room == 2 ? "Find a file, or say what you want done:" : "Find:").font(W95.font()).foregroundStyle(Color.black).fixedSize().padding(.trailing, 6).accessibilityHidden(true)
            InlineSearchField(engine: model.search, placeholder: "", size: 13, focusToken: model.searchFocus) { model.route = .search }
                .accessibilityLabel(SearchWords.hint).frame(minWidth: room == 2 ? 190 : 140, idealWidth: room == 2 ? 190 : 140, maxWidth: 236).padding(.trailing, 5)
            W95Tool(icon: "help", help: "How to use Triage (⌘?)") { model.showHelp = true }
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder private func page(_ words: Bool) -> some View {
        switch model.route ?? .home {
        case .home:
            WinPop(what: .speed) { open, flip in AnyView(W95Tool(icon: "speedup", words: words ? "Speed Up" : nil, on: open, help: "See what's slowing this Mac", run: flip)) }
            WinPop(what: .volume) { open, flip in AnyView(W95Tool(icon: "volume", words: words ? "Volume" : nil, on: open, help: "Louder, softer, or off", run: flip)) }
            W95Tool(icon: "sleep", words: words ? "Sleep" : nil, help: "Put this Mac to sleep") { QuickAction.sleep() }
        case .heart, .extra:
            WinPop(what: .speed) { open, flip in AnyView(W95Tool(icon: "speedup", words: words ? "Speed Up" : nil, on: open, help: "See what's slowing this Mac", run: flip)) }
            W95Tool(icon: "sensors", words: words ? "Temperatures and Fans" : nil, help: "Temperatures and Fans") { model.route = .tool(.sensors) }
            W95Tool(icon: "hardware", words: words ? "Hardware" : nil, help: "Hardware") { model.route = .hardware }
        case .files, .place: W95FileTools(pane: model.active)
        case .clean: W95Tool(icon: "diskmap", words: words ? "Disk Map" : nil, help: "Disk Map") { model.route = .tool(.diskmap) }
        case .apps: W95Tool(icon: "uninstall", words: words ? "App Uninstaller" : nil, help: "App Uninstaller") { model.route = .tool(.uninstaller) }
        default: EmptyView()
        }
    }
}

/// Pictures only, as in every file window of the time, with a word for each when you point at it.
private struct W95FileTools: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var inspector = true
    var body: some View {
        let list = !Pro.isUnlocked || mode == "list"
        HStack(spacing: 0) {
            W95Tool(icon: "up", help: "Up one level (⌘↑)") { pane.goUp() }.padding(.trailing, 9)
            W95Tool(icon: "newfolder", help: "New Folder (⇧⌘N)") { model.newFolder() }
            W95Tool(icon: "w95.delete", help: "Move to Trash (⌘⌫)") { model.trash(Array(pane.selection)) }.disabled(pane.selection.isEmpty).padding(.trailing, 9)
            W95Tool(icon: "grid", on: !list, help: "Large Icons") { if Pro.allow("Icon view") { mode = "grid" } }
            W95Tool(icon: "list", on: list, help: "Details") { mode = "list" }.padding(.trailing, 9)
            W95Tool(icon: "panes", on: model.panes.count > 1, help: "Two Panes (⌘D)") { model.toggleSplit() }
            W95Tool(icon: "preview", on: inspector, help: "Preview (⌥⌘I)") { inspector.toggle() }
        }
    }
}

private struct W95PageHead: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View {
        let files = model.isInBrowser, name = WinPlace.now(model).title
        HStack(spacing: 8) {
            Text(files ? "Contents of \(name)" : name).lineLimit(1)
            Spacer(minLength: 8)
            if files { Text(Shots.active ? "/Users/Alex/\(pane.url.lastPathComponent)" : pane.url.path).lineLimit(1).truncationMode(.head) }
        }
        .font(W95.font()).foregroundStyle(Color.black).padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity).background { W95Bevel(.status) }
    }
}

// MARK: - The status bar

private struct W95Status: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        HStack(spacing: 2) {
            left
            W95Cell("Macintosh HD: \(Fmt.gb(monitor.snap.diskFree)) free").frame(width: 170 + W95.grow * 10)
            Button { model.route = .heart } label: {
                HStack(spacing: 6) {
                    PulseLine(bpm: monitor.bpm, color: W95.lime, place: .strip).frame(width: 140).background { Color.black }.padding(1)
                    w95Bold("\(Int(monitor.bpm.rounded())) bpm", Beats.word(monitor.bpm)).foregroundStyle(Color.black).fixedSize()
                }
                .padding(.trailing, 8).frame(maxHeight: .infinity).background { W95Bevel(.status) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Your Mac's heart rate. Click to open Heart.").accessibilityLabel("Heart, \(Beats.line(monitor.bpm))")
        }
    }

    @ViewBuilder private var left: some View {
        if let b = model.busy { W95Cell(b) }
        else if model.isInBrowser, let t = undo.toast { W95Cell(t.message + (t.undo == nil ? "" : " Click Undo to put it back.")) }
        else if model.isInBrowser { WinFilesCount(pane: model.active) { n, size in AnyView(W95Cell("\(n), \(size)")) } }
        else { W95Cell(words) }
    }
    private var words: String {
        switch model.route ?? .home {
        case .home: return needs.list.isEmpty ? "Nothing needs you right now." : "\(Needs.sentence(needs.list.count)) \(needs.list.first?.button == "Review" ? "Click Review to see it and answer." : "")"
        case .heart: return "Read every \((UserDefaults.standard.object(forKey: "heart.rate") as? Double ?? 1.5).formatted()) seconds"
        case .apps: return "\(monitor.apps.count) apps and services are open"
        case .clean: return "Everything you clear goes to the Trash first."
        case .utilities: return "\(ToolGroup.all.reduce(0) { $0 + $1.items.count }) tools"
        default: return "On for \(Clock.upFor)"
        }
    }
}

// MARK: - The tree

/// Dotted lines from each thing to the one it's under.
private struct W95Branch: View {
    /// For each level above: whether it goes on below this line.
    let above: [Bool], last: Bool, height: CGFloat
    var body: some View {
        Canvas { g, s in
            let mid = (height / 4).rounded(.down) * 2
            var p = Path()
            func down(_ x: CGFloat, _ to: CGFloat) { var y: CGFloat = 0; while y < to { p.addRect(CGRect(x: x, y: y, width: 1, height: 1)); y += 2 } }
            for (i, on) in above.enumerated() where on { down(CGFloat(i) * 19 + 8, height) }
            let x = CGFloat(above.count) * 19 + 8
            down(x, last ? mid + 1 : height)
            var a = x + 2
            while a < x + 11 { p.addRect(CGRect(x: a, y: mid, width: 1, height: 1)); a += 2 }
            g.fill(p, with: .color(W95.shadow))
        }
        .frame(width: CGFloat(above.count + 1) * 19, height: height).accessibilityHidden(true)
    }
}

private struct W95Tree: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var places = Locations.shared
    @ObservedObject private var phones = PhoneFiles.shared
    @State private var open: Set<String> = ["tools", "pinned", "Make room", "Speed up", "Files and PDFs", "This computer"]

    private var h: CGFloat { ((16 + W95.grow) / 2).rounded() * 2 }

    var body: some View {
        let mine = Nav.pinned(pinned), main = Nav.main
        W95Well {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) { W95Pix("computer"); Text(Clock.computer).font(W95.font()).foregroundStyle(Color.black).lineLimit(1) }.frame(height: h)
                    ForEach(main) { i in
                        NavButton(item: i) { on, _ in
                            face(i.title, i.icon, on: on && !(i.id == "files" && open.contains("files")) && !(i.id == "tools" && toolShows), above: [], last: false, box: i.id == "files" || i.id == "tools" ? i.id : nil)
                        }
                        .overlay(alignment: .leading) { if i.id == "files" || i.id == "tools" { twist(i.id, 0) } }
                        if i.id == "files", open.contains("files") { folders }
                        if i.id == "tools", open.contains("tools") { tools }
                    }
                    if !mine.isEmpty {
                        Button { flip("pinned") } label: { face("Pinned", "w95.pin", on: false, above: [], last: false, box: "pinned") }.buttonStyle(.plain).overlay(alignment: .leading) { twist("pinned", 0) }
                        if open.contains("pinned") {
                            ForEach(Array(mine.enumerated()), id: \.element.id) { n, i in NavButton(item: i) { on, _ in face(i.title, i.icon, on: on, above: [true], last: n == mine.count - 1) } }
                        }
                    }
                    WinPop(what: .alerts) { up, flip in
                        AnyView(Button(action: flip) { face(needs.list.isEmpty ? "Alerts" : "Alerts (\(needs.list.count))", "alerts", on: up, above: [], last: false) }.buttonStyle(.plain))
                    }
                    NavButton(item: Nav.settings) { on, _ in face("Settings", "settings", on: on, above: [], last: true) }
                }
                .padding(.vertical, 2).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .takesTools()
        .onAppear { if model.isInBrowser { browsing(true) } }
        .onChange(of: model.isInBrowser) { _, now in browsing(now) }
    }

    /// The tool that's open has a lit line of its own below.
    private var toolShows: Bool {
        guard open.contains("tools"), let r = model.route, r != .utilities else { return false }
        return ToolGroup.all.contains { g in open.contains(g.title) && g.items.contains { $0.route == r } }
    }

    /// The folders open with Files, and the groups of tools fold so what's pinned stays in view.
    private func browsing(_ on: Bool) {
        let groups = ToolGroup.all.map(\.title)
        if on { open.insert("files"); open.subtract(groups) } else { open.remove("files"); open.formUnion(groups) }
    }
    private func flip(_ id: String) { if open.contains(id) { open.remove(id) } else { open.insert(id) } }

    /// The little plus and minus.
    private func twist(_ id: String, _ depth: Int) -> some View {
        Button { flip(id) } label: { Color.clear.frame(width: 19, height: h).contentShape(Rectangle()) }
            .buttonStyle(.plain).padding(.leading, CGFloat(depth) * 19).iconHelp(open.contains(id) ? "Close" : "Open")
    }

    private func face(_ title: String, _ icon: String, on: Bool, above: [Bool], last: Bool, box: String? = nil) -> some View {
        HStack(spacing: 0) {
            W95Branch(above: above, last: last, height: h).overlay(alignment: .leading) {
                if let box { plus(open.contains(box)).offset(x: CGFloat(above.count) * 19 + 4) }
            }
            HStack(spacing: 2) { W95Pix(icon); W95Name(title, on: on) }
            Spacer(minLength: 0)
        }
        .frame(height: h).contentShape(Rectangle())
    }
    private func plus(_ shut: Bool) -> some View {
        ZStack {
            Color.white
            Rectangle().strokeBorder(W95.shadow, lineWidth: 1)
            Color.black.frame(width: 5, height: 1)
            if !shut { Color.black.frame(width: 1, height: 5) }
        }
        .frame(width: 9, height: 9)
    }

    private var folders: some View {
        let l = WinSpot.all(model)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(l) { s in
                Button(action: s.go) { face(s.name, s.icon, on: s.on, above: [true], last: false) }.buttonStyle(.plain).help(s.note.map { "\(s.name), \($0)" } ?? s.name).modifier(WinSpotWays(spot: s))
            }
            WinAddPlace { face("Add a Folder…", "newfolder", on: false, above: [true], last: true) }
        }
    }
    private var tools: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ToolGroup.all.enumerated()), id: \.element.id) { n, g in
                let end = n == ToolGroup.all.count - 1, kids = g.items.filter { $0.tool != nil && $0.tool != .clean }
                Button { flip(g.title) } label: { face(g.title, "folder", on: false, above: [true], last: end, box: g.title) }.buttonStyle(.plain).overlay(alignment: .leading) { twist(g.title, 1) }
                if open.contains(g.title) {
                    ForEach(Array(kids.enumerated()), id: \.element.id) { k, t in tool(t, above: [true, !end], last: k == kids.count - 1) }
                }
            }
        }
    }
    @ViewBuilder private func tool(_ t: ToolGroup.Item, above: [Bool], last: Bool) -> some View {
        let raw = t.tool?.rawValue ?? "", kept = pinned.split(separator: ",").contains(Substring(raw))
        Button { model.route = t.route } label: { face(t.title, t.icon, on: model.route == t.route && !kept, above: above, last: last) }
            .buttonStyle(.plain).help(t.text)
            .rightClick {
                Button("Open \(t.title)") { model.route = t.route }
                Button(kept ? "Unpin" : "Pin") { if kept { Favorites.remove(raw) } else { Favorites.add(raw) } }
            }
    }
}
