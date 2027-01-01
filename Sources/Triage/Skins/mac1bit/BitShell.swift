import SwiftUI
import AppKit

/// What's on the desktop: where windows were dragged, which ones were made wide, and whether they're put away.
final class BitDesk: ObservableObject {
    static let shared = BitDesk()
    @Published var moves: [String: CGSize] = [:]
    @Published var wide: Set<String> = []
    @Published var away = false
    @Published var finding = false
    func cleanUp() { moves = [:]; wide = []; away = false }

    /// Pages that put their own windows on the desktop. The rest get one around them.
    static func own(_ r: Route) -> Bool {
        switch r { case .home, .heart, .apps, .hardware, .clean, .files, .place, .utilities: return true; default: return false }
    }
    static func title(_ r: Route) -> String {
        switch r {
        case .home: return "Home"
        case .search: return "Find"
        case .heart, .extra: return "Heart"
        case .apps: return "Apps"
        case .hardware: return "\(Clock.computer) Info"
        case .files, .place: return "Files"
        case .clean: return "Free Up Space"
        case .tidy: return ToolID.tidy.title
        case .utilities: return "Tools"
        case .settings: return "Settings"
        case .tool(let t): return t.title
        }
    }
}

// MARK: - Windows on the desktop

/// A window: a striped title bar with its boxes, a scroll bar down its side, and a foot that stays.
struct BitWindow<Content: View, Foot: View>: View {
    let title: String
    var key: String? = nil
    /// The one in front has stripes, boxes, and a working scroll bar.
    var front = true
    /// A small window that's always in front: a patterned title bar.
    var palette = false
    var scrolls = true
    var close: (() -> Void)? = nil
    var zoom: (() -> Void)? = nil
    @ViewBuilder var content: Content
    @ViewBuilder var foot: Foot
    @StateObject private var scroll = EraScroll()
    @ObservedObject private var desk = BitDesk.shared
    @State private var drag: CGSize?

    var body: some View {
        let id = key ?? title, moved = desk.moves[id] ?? .zero
        VStack(spacing: 0) {
            bar.frame(height: 18)
                .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                    .onChanged { drag = CGSize(width: $0.translation.width.rounded(), height: max(-26 - moved.height, $0.translation.height.rounded())) }
                    .onEnded { _ in if let d = drag { desk.moves[id] = CGSize(width: moved.width + d.width, height: moved.height + d.height) }; drag = nil })
                .simultaneousGesture(TapGesture(count: 2).onEnded { zoom?() })
            BitLine()
            HStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(EraScrollFinder(scroll: scroll, page: id)).clipped()
                if scrolls { BitSide(); BitBar(scroll: scroll, front: front) }
            }
            if Foot.self != EmptyView.self { VStack(spacing: 0) { foot }.frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { BitLine() } }
        }
        .foregroundStyle(Color.black).font(Bit.body)
        .padding(1).background { BitFrame(raised: true) }
        .overlay { if let d = drag { Rectangle().strokeBorder(Color.black, style: StrokeStyle(lineWidth: 1, dash: [1, 1])).offset(d).allowsHitTesting(false) } }
        .offset(moved)
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }

    private var bar: some View {
        ZStack {
            if palette { BitFill(.light) }
            else if front { VStack(spacing: 1) { ForEach(0..<6, id: \.self) { _ in Color.black.frame(height: 1) } }.padding(.horizontal, 1).padding(.top, 1).background { Color.white } }
            else { Color.white }
            Text(title).font(Bit.bold).lineLimit(1).truncationMode(.middle).padding(.horizontal, 8).frame(height: 18).background { Color.white }.padding(.horizontal, 28).accessibilityAddTraits(.isHeader)
            HStack {
                if let close, front || palette { box(zoom: false, close).iconHelp("Put this window away") }
                Spacer(minLength: 0)
                if let zoom, front { box(zoom: true, zoom).iconHelp("Make this window wider, or put it back") }
            }
            .padding(.horizontal, 7)
        }
        .contentShape(Rectangle())
    }
    private func box(zoom: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            ZStack(alignment: .topLeading) { BitFrame(); if zoom { Rectangle().strokeBorder(Color.black, lineWidth: 1).frame(width: 7, height: 7) } }
                .frame(width: 11, height: 11).padding(.horizontal, 1).background { Color.white }.frame(height: 18).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
extension BitWindow where Foot == EmptyView {
    init(title: String, key: String? = nil, front: Bool = true, palette: Bool = false, scrolls: Bool = true, close: (() -> Void)? = nil, zoom: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, key: key, front: front, palette: palette, scrolls: scrolls, close: close, zoom: zoom, content: content) { EmptyView() }
    }
}

/// Arrows, a box that never changes size, and a track that's gray only when there's more to see.
struct BitBar: View {
    @ObservedObject var scroll: EraScroll
    var front = true
    var body: some View {
        let live = front && scroll.more
        VStack(spacing: 0) {
            arrow(.up, -40, live); BitLine()
            GeometryReader { g in
                let room = max(g.size.height - 16, 1)
                ZStack(alignment: .top) {
                    if live { BitFill(.light) } else { Color.white }
                    if live {
                        VStack(spacing: 0) { BitLine(); Color.white; BitLine() }.frame(height: 16).offset(y: (room * scroll.at).rounded())
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in if live { scroll.jump(min(max((v.location.y - 8) / room, 0), 1)) } })
            }
            BitLine(); arrow(.down, 40, live); BitLine()
            ZStack { Color.white; if front { BitArt(name: .size) } }.frame(height: 14)
        }
        .frame(width: 15).background { Color.white }.accessibilityHidden(true)
    }
    private func arrow(_ n: BitArt.Name, _ by: CGFloat, _ live: Bool) -> some View {
        Button { scroll.move(by) } label: { ZStack { Color.white; if front { BitArt(name: n) } }.frame(width: 15, height: 15).contentShape(Rectangle()) }
            .buttonStyle(.plain).buttonRepeatBehavior(.enabled).disabled(!live)
    }
}

/// Where a page's windows stand: the main one, and what explains it at the right, ten dots apart. In a small window only the main one shows.
struct BitPosts<Main: View>: View {
    let name: String
    var wide: CGFloat = 780, side: CGFloat = 340, least: CGFloat = 560
    /// How tall the first window at the right is. nil: they share.
    var first: CGFloat? = nil
    var sides: [AnyView] = []
    /// Told whether the ones at the right are there.
    @ViewBuilder let main: (_ together: Bool) -> Main
    @ObservedObject private var desk = BitDesk.shared
    var body: some View {
        GeometryReader { g in
            let w = g.size.width.rounded(.down), h = g.size.height
            let together = !sides.isEmpty && !desk.wide.contains(name) && w >= least + 10 + side
            let right = min(max(w - 10 - wide, side), 480), m = together ? min(980, w - 10 - right) : desk.wide.contains(name) ? w : min(980, w)
            HStack(alignment: .top, spacing: 10) {
                main(together).frame(width: m, height: h)
                if together {
                    VStack(spacing: 11) {
                        ForEach(sides.indices, id: \.self) { i in
                            sides[i].frame(width: right, height: tall(i, h))
                        }
                    }
                }
            }
        }
    }
    private func tall(_ i: Int, _ h: CGFloat) -> CGFloat {
        guard sides.count > 1 else { return h }
        let top: CGFloat = min(first ?? ((h - 11) / 2).rounded(.down), h - 170)
        return i == 0 ? top : h - 11 - top
    }
}
func bitAway() { BitDesk.shared.away = true }
/// The zoom box: the main window takes the whole desktop, or goes back beside the others.
func bitZoom(_ name: String) { let d = BitDesk.shared; if d.wide.contains(name) { d.wide.remove(name) } else { d.wide.insert(name) } }

// MARK: - The screen

/// One screen in a window: the menu bar with every command, the desktop with an icon for every place, and the page's own windows.
struct BitShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @ObservedObject private var desk = BitDesk.shared
    @State private var open: String?
    @State private var titles: [String: CGFloat] = [:]
    @State private var token = 0

    var body: some View {
        let route = model.route ?? .home
        GeometryReader { g in
            let two = !BitIcons.one(g.size.height), column: CGFloat = two ? 176 : 88
            ZStack(alignment: .topLeading) {
                if PageGround.any { PageGround(own: .white) } else { BitFill(.medium) }
                VStack(alignment: .leading, spacing: 11) {
                    if desk.finding || route == .search { finder }
                    if !desk.away {
                        if BitDesk.own(route) { parts.page }
                        else { BitWindow(title: BitDesk.title(route), key: "page", close: bitAway) { parts.page }.frame(maxWidth: 980) }
                    } else { Spacer(minLength: 0) }
                }
                .padding(.leading, 8).padding(.top, 27).padding(.bottom, 11).padding(.trailing, column + 12)
                BitIcons(two: two, tall: g.size.height).frame(width: column).padding(.top, 25).padding(.trailing, 5).frame(maxWidth: .infinity, alignment: .topTrailing)
                if open != nil { Color.clear.contentShape(Rectangle()).onTapGesture { open = nil } }
                BitMenuBar(open: $open, titles: $titles, find: find)
                if let o = open, let x = titles[o] { BitMenu(items: BitCommands.items(o, model), done: { open = nil }).offset(x: x, y: 19) }
            }
            .coordinateSpace(name: "bit")
        }
        .ignoresSafeArea()
        .onChange(of: model.route) { _, r in desk.away = false; open = nil; desk.finding = r == .search }
        .onChange(of: model.searchFocus) { _, _ in if route != .home { find() } }
        .onExitCommand { open = nil }
    }

    private func find() {
        if (model.route ?? .home) == .home, !desk.away { if !desk.finding { desk.finding = true } } else { desk.finding = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { token += 1 }
    }
    /// Find, from any page: a small window over the others.
    private var finder: some View {
        BitWindow(title: "Find", key: "find", palette: true, scrolls: false, close: { desk.finding = false; if model.route == .search { model.goBack() } }) {
            VStack(alignment: .leading, spacing: 5) {
                InlineSearchField(engine: model.search, placeholder: "", focusToken: token) { model.route = .search }
                Text(SearchWords.hint).font(Bit.small)
            }
            .padding(10)
        }
        .frame(width: 400, height: 78)
    }
}

/// The desktop's icons down the right side, in one column or, when the window is short, in two.
private struct BitIcons: View {
    let two: Bool, tall: CGFloat
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var desk = BitDesk.shared
    static func one(_ h: CGFloat) -> Bool { (h - 32) / CGFloat(Nav.main.count + Nav.pinned(UserDefaults.standard.string(forKey: "utilities.pinned") ?? "clean,tidy,clipboard,pdf").count + 2) >= 54 }

    var body: some View {
        let mine = Nav.pinned(pinned), all = Nav.main + mine + [Nav.settings], n = all.count + 1, rows = two ? (n + 1) / 2 : n
        let step = min(two ? 80 : 64, max(44, ((tall - 32) / CGFloat(rows)).rounded(.down)))
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<(two ? 2 : 1), id: \.self) { c in
                VStack(spacing: 0) {
                    ForEach(Array(all.enumerated()).filter { $0.offset / rows == c }, id: \.element.id) { _, i in
                        NavButton(item: i) { on, _ in face(i.icon, i.title, on: on && !desk.away, alias: mine.contains { $0.id == i.id }).frame(width: 88, height: step, alignment: .top) }
                    }
                    if (n - 1) / rows == c {
                        Button { model.route = .files; model.active.go(Places.trash) } label: { face("trash", "Trash", on: false, alias: false).frame(width: 88, height: step, alignment: .top).contentShape(Rectangle()) }
                            .buttonStyle(.plain).help("What you threw away waits here")
                            .rightClick { Button("Open") { model.route = .files; model.active.go(Places.trash) }; Button("Empty Trash…") { model.route = .clean } }
                    }
                }
            }
        }
        .takesTools()
    }
    private func face(_ icon: String, _ name: String, on: Bool, alias: Bool) -> some View {
        VStack(spacing: 2) {
            BitPic(name: icon, big: true, on: on)
            Text(name).font(alias && !Bit.big ? Bit.face(12, italic: true) : Bit.small).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 3).foregroundStyle(on ? Color.white : Color.black).background { on ? Color.black : Color.white }
        }
    }
}

/// The bar across the top. Its empty part moves the window, and two clicks there fill the screen.
private struct BitMenuBar: View {
    @Binding var open: String?
    @Binding var titles: [String: CGFloat]
    let find: () -> Void
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var alerts = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                DragArea()
                HStack(spacing: 0) {
                    ForEach(BitCommands.titles, id: \.self) { title($0) }
                    Spacer(minLength: 0).allowsHitTesting(false)
                    Button { model.route = .heart } label: {
                        let hard = monitor.bpm.rounded() >= 140
                        HStack(spacing: 8) {
                            PulseLine(bpm: monitor.bpm, color: hard ? .white : .black, place: .strip).frame(width: 64, height: 18).background { hard ? Color.black : Color.clear }
                            Text("\(Int(monitor.bpm.rounded())) bpm").fixedSize()
                        }
                        .padding(.horizontal, 8).frame(height: 19).contentShape(Rectangle())
                    }
                    .help("\(Beats.line(monitor.bpm)). Open Heart")
                    Text(Clock.time(Clock.now)).fixedSize().padding(.horizontal, 8)
                    Button { alerts.toggle() } label: { HStack(spacing: 2) { BitPic(name: "alerts"); if !needs.list.isEmpty { BitCount(n: needs.list.count) } }.padding(.horizontal, 6).frame(height: 19).contentShape(Rectangle()) }
                        .iconHelp(needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting")
                        .popover(isPresented: $alerts, arrowEdge: .bottom) { AlertsList { alerts = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                    Button(action: find) { BitPic(name: "search").padding(.horizontal, 8).frame(height: 19).contentShape(Rectangle()) }.iconHelp("Find (⌘K)")
                    Button { model.showHelp = true } label: { BitPic(name: "help").padding(.horizontal, 8).frame(height: 19).contentShape(Rectangle()) }.iconHelp("Help")
                    title("window")
                }
                .buttonStyle(.plain).padding(.leading, ThemeStore.shared.chromeOn ? 6 : 74).padding(.trailing, 6)
            }
            .frame(height: 19).background { Color.white }
            .simultaneousGesture(TapGesture(count: 2).onEnded { if open == nil { EraWindow.fill() } })
            BitLine()
        }
        .font(Bit.bold).foregroundStyle(Color.black)
    }

    private func title(_ t: String) -> some View {
        let on = open == t
        return Button { open = on ? nil : t } label: {
            Group {
                switch t {
                case "Triage": BitPic(name: "appmark", on: on)
                case "window": BitArt(name: .window, ink: on ? .white : .black)
                default: Text(t).fixedSize()
                }
            }
            .padding(.horizontal, 8).frame(height: 19).foregroundStyle(on ? Color.white : Color.black).background { on ? Color.black : Color.white }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(GeometryReader { g in
            let f = g.frame(in: .named("bit"))
            Color.clear.onAppear { titles[t] = t == "window" ? f.maxX - 184 : f.minX }.onChange(of: f.minX) { _, x in titles[t] = t == "window" ? f.maxX - 184 : x }
        })
        .onHover { if $0, open != nil { open = t } }
        .iconHelp(t == "window" ? "This window: hide, fill the screen, or close" : t)
    }
}

// MARK: - The menus

struct BitItem {
    enum Kind { case item, head, line }
    var kind = Kind.item
    let title: String
    var keys = "", checked = false, on = true
    var run: () -> Void = {}
    static var line: BitItem { BitItem(kind: .line, title: "") }
    static func head(_ t: String) -> BitItem { BitItem(kind: .head, title: t) }
}

private struct BitMenu: View {
    let items: [BitItem]
    let done: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                switch items[i].kind {
                case .line: BitDots().frame(height: 16)
                case .head: Text(items[i].title).font(Bit.smallBold).padding(.leading, 10).frame(height: 16)
                case .item: BitMenuRow(item: items[i], done: done)
                }
            }
        }
        .fixedSize().padding(1).background { BitFrame(raised: true) }.foregroundStyle(Color.black)
    }
}
private struct BitMenuRow: View {
    let item: BitItem
    let done: () -> Void
    @State private var hover = false
    var body: some View {
        let lit = hover && item.on
        Button { done(); item.run() } label: {
            HStack(spacing: 0) {
                ZStack { if item.checked { BitArt(name: .check, ink: lit ? .white : .black) } }.frame(width: 22)
                Text(item.title).font(item.on ? Bit.bold : Bit.body).lineLimit(1)
                Spacer(minLength: 24)
                Text(item.keys).font(Bit.bold)
            }
            .padding(.trailing, 10).frame(minWidth: 170, maxWidth: .infinity).frame(height: 16)
            .foregroundStyle(lit ? Color.white : Color.black).background { lit ? Color.black : Color.white }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!item.on).onHover { hover = $0 }.accessibilityAddTraits(item.checked ? .isSelected : [])
    }
}

/// Every command there is. The Mac's own menu bar has the same ones, with the same keys.
enum BitCommands {
    static let titles = ["Triage", "File", "Edit", "View", "Special", "Tools", "Windows"]

    static func items(_ t: String, _ m: AppModel) -> [BitItem] {
        func go(_ name: String, _ r: Route, _ keys: String = "") -> BitItem { BitItem(title: name, keys: keys, run: { m.route = r }) }
        func settings(_ name: String, _ s: String?) -> BitItem { BitItem(title: name, run: { OpenSettings.section(s) }) }
        let pane = m.active, files = m.isInBrowser, picked = Array(pane.selection)
        switch t {
        case "Triage":
            return [settings("About Triage…", "Advanced"), settings("Plan…", "License"), settings("Check for a New Version…", "Advanced"), .line, BitItem(title: "Help", run: { m.showHelp = true })]
        case "File":
            let one = files && picked.count == 1, some = files && !picked.isEmpty
            return [BitItem(title: "New Folder", keys: "⇧⌘N", on: files, run: { m.newFolder() }), BitItem(title: "Open", on: one, run: { if let u = picked.first { m.open(u) } }),
                    BitItem(title: "Preview", on: some, run: { m.peek = picked.first }), BitItem(title: "Can I Delete This?", on: one, run: { UserDefaults.standard.set(true, forKey: "inspector") }), .line,
                    BitItem(title: "Move to Trash", keys: "⌘⌫", on: some, run: { m.trash(picked) }), .line, BitItem(title: "Find…", keys: "⌘K", run: { m.searchFocus += 1 }), .line,
                    BitItem(title: "Close", run: bitAway), BitItem(title: "Quit Triage", keys: "⌘Q", run: { NSApp.terminate(nil) })]
        case "Edit":
            let undo = UndoCenter.shared.last != nil
            return [BitItem(title: undo ? "Undo" : "Can't Undo", keys: "⌘Z", on: undo, run: { UndoCenter.shared.undoLast() }), .line,
                    BitItem(title: "Select All", on: files, run: { pane.selection = Set(pane.visible.map(\.url)) }), go("Show Clipboard", .tool(.clipboard)), .line, BitItem(title: "Settings…", keys: "⌘,", run: { m.route = .settings })]
        case "View": return view(m, pane, files)
        case "Special":
            return [BitItem(title: "Speed Up", run: { m.route = .apps }), go("Volume…", .tool(.sound)), BitItem(title: "Sleep", run: { QuickAction.sleep() }), .line,
                    settings("Phone Access…", "iPhone"), BitItem(title: "Remind Me to Restart Tonight", run: { QuickFix.remindRestartTonight() }), .line, go("Empty Trash…", .clean)]
        case "Tools":
            var out: [BitItem] = []
            for g in ToolGroup.all {
                out.append(.head(g.title))
                for x in g.items { out.append(go(x.title, x.route, x.id == "clean" ? "⌘3" : x.id == "apps" ? "⌘4" : x.id == "hardware" ? "⌘5" : "")) }
                out.append(.line)
            }
            return out + [go("All Tools", .utilities, "⌘6")]
        case "Windows":
            var out: [BitItem] = []
            for (i, n) in Nav.all.enumerated() { out.append(BitItem(title: n.title, keys: "⌘\(i + 1)", checked: n.isOn(m.route), run: { BitDesk.shared.away = false; m.route = n.route })) }
            return out + [.line, BitItem(title: "Back", keys: "⌘[", on: m.canGoBack, run: { m.goBack() }), BitItem(title: "Forward", keys: "⌘]", on: m.canGoForward, run: { m.goForward() }), .line,
                          BitItem(title: "Clean Up Windows", on: !BitDesk.shared.moves.isEmpty || !BitDesk.shared.wide.isEmpty || BitDesk.shared.away, run: { BitDesk.shared.cleanUp() }), .line, BitItem(title: Clock.computer, checked: true, run: { m.route = .hardware })]
        default:
            return [BitItem(title: "Hide Triage", keys: "⌘M", run: { EraWindow.hide() }), BitItem(title: "Fill the Screen", run: { EraWindow.fill() }), .line, BitItem(title: "Close Triage", keys: "⌘W", run: { EraWindow.close() })]
        }
    }

    private static func view(_ m: AppModel, _ pane: Pane, _ files: Bool) -> [BitItem] {
        let d = UserDefaults.standard, store = ThemeStore.shared, mode = d.string(forKey: "viewMode") ?? "list"
        func text(_ by: Double) { store.textScale = min(max(store.textScale + by, 0.85), 1.3) }
        var out = [BitItem(title: "as List", checked: files && mode == "list", on: files, run: { d.set("list", forKey: "viewMode") }),
                   BitItem(title: "as Icons", checked: files && mode == "grid", on: files, run: { if Pro.allow("Icon view") { d.set("grid", forKey: "viewMode") } }),
                   BitItem(title: "Two Folders", keys: "⌘D", checked: m.panes.count > 1, on: files, run: { m.toggleSplit() }), BitItem.line]
        for (k, t) in [("name", "by Name"), ("size", "by Size"), ("kind", "by Kind"), ("modified", "by Date")] {
            out.append(BitItem(title: t, checked: files && pane.sortKey == k, on: files, run: { pane.setSort(k, ascending: k == "name" || k == "kind") }))
        }
        out += [.line, BitItem(title: "Show Hidden Files", keys: "⇧⌘.", checked: pane.showHidden, on: files, run: { pane.showHidden.toggle() }), .line]
        out += [BitItem(title: "Larger Text", on: store.textScale < 1.29, run: { text(0.15) }), BitItem(title: "Smaller Text", on: store.textScale > 0.86, run: { text(-0.15) })]
        return out
    }
}
