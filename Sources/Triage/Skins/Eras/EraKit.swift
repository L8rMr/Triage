import SwiftUI
import AppKit

// What the looks of older Macs share: a scroll bar that's always there, the window's three acts, the day hour by hour, what's
// behind the heart, and a list of apps you choose from. No looks here, only facts and acts.

enum EraWindow {
    private static var w: NSWindow? { NSApp.keyWindow ?? NSApp.mainWindow }
    static func close() { w?.performClose(nil) }
    static func hide() { w?.miniaturize(nil) }
    static func fill() { w?.zoom(nil) }
}

// MARK: - A scroll bar of our own

/// Follows the biggest scrolling area under it, whoever made it, and hides macOS's own bar there.
final class EraScroll: ObservableObject {
    /// 0 at the top, 1 at the end.
    @Published private(set) var at: CGFloat = 0
    /// How much of it all shows, 0 to 1. 1: there's nothing to scroll.
    @Published private(set) var shows: CGFloat = 1
    /// Where the scrolling area is, in the finder's own space.
    @Published private(set) var area = CGRect.zero
    fileprivate var place: (() -> CGRect)?
    fileprivate weak var view: NSScrollView? { didSet { if view !== oldValue { listen() } } }
    private var tokens: [NSObjectProtocol] = []
    var more: Bool { shows < 0.999 }

    private func listen() {
        tokens.forEach(NotificationCenter.default.removeObserver); tokens = []
        guard let v = view else { tell(); return }
        v.contentView.postsBoundsChangedNotifications = true
        v.documentView?.postsFrameChangedNotifications = true
        v.contentView.postsFrameChangedNotifications = true
        let c = NotificationCenter.default
        tokens.append(c.addObserver(forName: NSView.boundsDidChangeNotification, object: v.contentView, queue: .main) { [weak self] _ in self?.tell() })
        tokens.append(c.addObserver(forName: NSView.frameDidChangeNotification, object: v.contentView, queue: .main) { [weak self] _ in self?.tell() })
        if let d = v.documentView { tokens.append(c.addObserver(forName: NSView.frameDidChangeNotification, object: d, queue: .main) { [weak self] _ in self?.tell() }) }
        tell()
    }
    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }

    fileprivate func tell() {
        var a: CGFloat = 0, s: CGFloat = 1
        if let v = view, let d = v.documentView {
            // the drawn bar stands in for macOS's own, which shouldn't take room either
            if v.scrollerStyle != .overlay { v.scrollerStyle = .overlay }
            v.verticalScroller?.alphaValue = 0
            let all = d.frame.height, seen = v.contentView.bounds.height, y = v.contentView.bounds.origin.y
            if all > seen + 1, seen > 0 { s = seen / all; let part = min(max(y / (all - seen), 0), 1); a = d.isFlipped ? part : 1 - part }
        }
        let box = view == nil ? .zero : place?() ?? .zero
        guard abs(a - at) > 0.0005 || abs(s - shows) > 0.0005 || box != area else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.at != a { self.at = a }
            if self.shows != s { self.shows = s }
            if self.area != box { self.area = box }
        }
    }
    /// By this many points.
    func move(_ by: CGFloat) { guard let v = view, let d = v.documentView else { return }; go(offset(v, d) + by, v, d) }
    func page(_ way: CGFloat) { move(way * ((view?.contentView.bounds.height ?? 0) - 24)) }
    func jump(_ to: CGFloat) { guard let v = view, let d = v.documentView else { return }; go(to * (d.frame.height - v.contentView.bounds.height), v, d) }
    private func offset(_ v: NSScrollView, _ d: NSView) -> CGFloat { let y = v.contentView.bounds.origin.y; return d.isFlipped ? y : d.frame.height - v.contentView.bounds.height - y }
    private func go(_ y: CGFloat, _ v: NSScrollView, _ d: NSView) {
        let most = max(0, d.frame.height - v.contentView.bounds.height), to = min(max(y, 0), most)
        v.contentView.scroll(to: NSPoint(x: v.contentView.bounds.origin.x, y: d.isFlipped ? to : most - to))
        v.reflectScrolledClipView(v.contentView)
    }
}

/// Behind the page: finds the area that scrolls.
struct EraScrollFinder: NSViewRepresentable {
    let scroll: EraScroll
    /// Changes when the page does.
    let page: String
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ v: Finder, context: Context) { v.scroll = scroll; v.look(page) }

    final class Finder: NSView {
        weak var scroll: EraScroll?
        private var page = "", tries = 0, had = false
        private var token: NSObjectProtocol?
        override var isFlipped: Bool { true }
        /// A page can swap its scrolling area without changing its name (Settings does, from part to part): look for the new one.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let t = token { NotificationCenter.default.removeObserver(t); token = nil }
            guard let w = window else { return }
            token = NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: w, queue: .main) { [weak self] _ in
                guard let self, self.had, self.scroll?.view?.window == nil else { return }
                self.had = false; self.tries = 0; self.look(self.page)
            }
        }
        deinit { if let t = token { NotificationCenter.default.removeObserver(t) } }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func layout() { super.layout(); if scroll?.view == nil { look(page) } else { scroll?.tell() } }
        func look(_ p: String) {
            if p == page, let v = scroll?.view, v.window != nil, v.window === window { return }
            if p != page { page = p; tries = 0 }
            tries += 1
            guard tries < 12 else { return }
            for wait in [0.02, 0.2] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.find() } }
        }
        private func find() {
            guard let root = window?.contentView else { return }
            let mine = convert(bounds, to: nil).insetBy(dx: -2, dy: -2)
            var best: NSScrollView?, size: CGFloat = 0
            func walk(_ v: NSView) {
                if let s = v as? NSScrollView, !(s.documentView is NSTextView), !s.isHidden {
                    let f = s.convert(s.bounds, to: nil)
                    if mine.contains(f), f.width * f.height > size { best = s; size = f.width * f.height }
                }
                for k in v.subviews { walk(k) }
            }
            walk(root)
            if best != nil { tries = 0; had = true }
            scroll?.place = { [weak self, weak best] in
                guard let self, let b = best, b.window != nil else { return .zero }
                return self.convert(b.bounds, from: b)
            }
            if scroll?.view !== best { scroll?.view = best } else { scroll?.tell() }
        }
    }
}

// MARK: - The day, hour by hour

struct EraDay {
    /// 24 bars, the last one now. 0: asleep or off.
    var bars: [Double] = Array(repeating: 0, count: 24)
    /// The hour each bar starts.
    var first = Date()
    init(_ d: HomeModel.Day) {
        let c = Calendar.current, hour = c.dateInterval(of: .hour, for: d.to)?.start ?? d.to
        first = c.date(byAdding: .hour, value: -23, to: hour) ?? d.from
        for b in d.beats {
            let i = Int((b.t.timeIntervalSince(first) / 3600).rounded(.down))
            if i >= 0, i < 24 { bars[i] = max(bars[i], b.bpm) }
        }
    }
    /// "10 AM" every so many bars, and Now.
    func label(_ i: Int, every n: Int) -> String? {
        if i == 23 { return "Now" }
        guard i % n == 0, i < 22 else { return nil }
        return (Calendar.current.date(byAdding: .hour, value: i, to: first) ?? first).formatted(.dateTime.hour()).replacingOccurrences(of: "\u{202F}", with: "\u{A0}")
    }
    static func average(_ d: HomeModel.Day) -> String { d.beats.count > 2 ? "\(Int(d.average.rounded()))" : "–" }
    static func highest(_ d: HomeModel.Day) -> String {
        guard d.beats.count > 2, let at = d.peakAt else { return "Counting starts now." }
        return "Highest \(Int(d.peak.rounded())), at \(Clock.time(at))."
    }
}

// MARK: - What's behind each line of the heart

enum EraBehind {
    /// The kit's drawing for a line.
    static func icon(_ id: String) -> (kit: String, symbol: String) {
        switch id {
        case "processor": return ("processor", "cpu")
        case "memory": return ("memory", "memorychip")
        case "heat": return ("sensors", "thermometer.medium")
        case "battery": return ("battery", "battery.100")
        default: return ("storage", "internaldrive")
        }
    }
    static func say(_ r: Reading) -> String { r.past == nil ? "Nothing here needs fixing." : r.who.isEmpty ? "This is where it's working hard." : r.who + "." }
    /// Where a line's own page is: its fix.
    static func ways(_ id: String) -> [(title: String, route: Route)] {
        switch id {
        case "storage": return [("Free Up Space", .clean), ("Disk Map", .tool(.diskmap)), ("Drive Health", .tool(.diskhealth))]
        case "heat": return [("Temperatures and Fans", .tool(.sensors))]
        case "battery": return [("Hardware", .hardware)]
        default: return [("All Apps", .apps)]
        }
    }
    static func apps(_ m: SystemMonitor, by id: String) -> [AppUsage] {
        let real = m.apps.filter { !$0.isSystem }
        return id == "memory" ? real.sorted { $0.memory > $1.memory } : real.sorted { ($0.cpu, $0.memory) > ($1.cpu, $1.memory) }
    }
    /// Facts for the lines that aren't about apps.
    static func facts(_ r: Reading, _ m: SystemMonitor, _ h: HomeModel) -> [(String, String)] {
        let s = m.snap
        switch r.id {
        case "storage":
            var out = [("In use", Fmt.gb(s.diskTotal - s.diskFree)), ("Free", Fmt.gb(s.diskFree))]
            if let f = h.freeable { out.append(("Could go", Fmt.gb(f, 1))) }
            if let b = h.biggest { out.append(("The biggest", "\(b.name), \(Fmt.gb(b.bytes, 1))")) }
            return out
        case "battery":
            guard let b = s.battery else { return [] }
            var out = [("Now", "\(Int(b.percent.rounded()))%"), ("Power", b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in")]
            if let w = b.health { out.append(("Holds", "\(Int(w))% of new")) }
            if let c = b.cycles { out.append(("Charged", "\(c) times")) }
            return out
        default: return []
        }
    }
    /// An app closes the normal way and asks you to save by itself.
    static func quit(_ a: AppUsage, _ m: SystemMonitor) { m.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") }
}

// MARK: - A list of apps, one chosen

struct EraShelf {
    let apps: [AppUsage], now: AppUsage?, sentence: String
    let sort: Binding<ColumnSort>, filter: Binding<String>, pick: (AppUsage) -> Void, quit: (AppUsage) -> Void
}
/// What the Apps page has besides its looks: the order, the filter, the chosen one, and the question before a process with no windows.
struct EraApps<Look: View>: View {
    @ViewBuilder let look: (EraShelf) -> Look
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @State private var sort = ColumnSort(key: "memory", ascending: false)
    @State private var filter = ""
    @State private var picked: String?
    @State private var asking: AppUsage?

    private var sorted: [AppUsage] {
        let all = monitor.apps.filter { TextFilter.matches($0.name, filter) }
        let up: [AppUsage]
        switch sort.key {
        case "name": up = all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "cpu": up = all.sorted { ($0.cpu, $0.memory) < ($1.cpu, $1.memory) }
        default: up = all.sorted { $0.memory < $1.memory }
        }
        return sort.ascending ? up : up.reversed()
    }
    private var sentence: String {
        guard let top = monitor.apps.filter({ !$0.isSystem }).max(by: { $0.cpu < $1.cpu }), top.cpu >= 2 else { return "Every app is taking it easy." }
        return monitor.snap.cpu > 80 || monitor.snap.memFraction > 0.9 ? "\(top.name) is working the Mac hard." : "\(top.name) is the busiest, and that's fine."
    }
    var body: some View {
        let list = sorted, now = list.first { $0.id == picked } ?? list.first { !$0.isSystem } ?? list.first
        look(EraShelf(apps: list, now: now, sentence: sentence, sort: $sort, filter: $filter, pick: { picked = $0.id }, quit: { a in
            if a.bundlePath == nil { asking = a } else { EraBehind.quit(a, monitor) }
        }))
        .onAppear { SystemMonitor.liveApps = true }
        .onDisappear { SystemMonitor.liveApps = false }
        .question($asking) { a in
            Question(title: "Quit \(a.name)?", text: "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(a) }])
        }
    }
}
/// What a right click on an app offers.
struct EraAppMenu: View {
    let app: AppUsage, quit: () -> Void
    var body: some View {
        if let p = app.bundlePath {
            Button("Bring to Front") { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == p }?.activate() }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
        }
        Button("Copy Name") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(app.name, forType: .string) }
        if app.canQuit { Divider(); Button("Quit \(app.name)", action: quit) }
    }
}

// MARK: - Tools

/// One tool on the Tools page: a press opens it, and it can be dragged or pinned to the desktop, toolbar, or sidebar.
struct EraTool<Look: View>: View {
    let item: ToolGroup.Item
    @ViewBuilder let look: (_ hover: Bool) -> Look
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var raw = "clean,tidy,clipboard,pdf"
    @State private var hover = false
    var body: some View {
        look(hover).contentShape(Rectangle())
            .onTapGesture { model.route = item.route }        // a tap, not a Button: Buttons swallow the mouse, so drags never start
            .onHover { hover = $0 }
            .draggable(FavoriteDrag.card(item.tool ?? .clean)) { Text(item.title).padding(8) }
            .help(item.tool?.blurb ?? item.text)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { model.route = item.route }
            .contextMenu {
                Button("Open \(item.title)") { model.route = item.route }
                if let t = item.tool, t != .clean {
                    let on = raw.split(separator: ",").contains(Substring(t.rawValue))
                    Button(on ? "Stop Keeping It at Hand" : "Keep It at Hand") { if on { Favorites.remove(t.rawValue) } else { Favorites.add(t.rawValue) } }
                }
            }
    }
}
extension ToolGroup {
    /// The groups with only the tools a search leaves.
    static func matching(_ q: String) -> [ToolGroup] {
        all.compactMap { g in
            let left = g.items.filter { q.isEmpty || TextFilter.matches($0.title + " " + $0.text + " " + ($0.tool?.blurb ?? ""), q) }
            return left.isEmpty ? nil : ToolGroup(title: g.title, items: left)
        }
    }
}

// MARK: - Files

/// The keys the Files page answers to when a skin draws its own head.
struct EraFileKeys: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("inspector") private var info = true
    var body: some View {
        Group {
            Button("") { model.peek = pane.selection.first }.keyboardShortcut(.space, modifiers: []).disabled(pane.selection.isEmpty)
            Button("") { model.trash(Array(pane.selection)) }.keyboardShortcut(.delete, modifiers: .command).disabled(pane.selection.isEmpty)
            Button("") { pane.goUp() }.keyboardShortcut(.upArrow, modifiers: .command)
            Button("") { info.toggle() }.keyboardShortcut("i", modifiers: [.command, .option])
        }
        .buttonStyle(.plain).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }
}
/// What can be done here, for the button with the gear or the dots.
struct EraFileMenu: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue
    var body: some View {
        Button("New Folder") { model.newFolder() }
        Button("Enclosing Folder") { pane.goUp() }
        Button("Select All") { pane.selection = Set(pane.visible.map(\.url)) }
        Button("Peek") { model.peek = pane.selection.first }.disabled(pane.selection.isEmpty)
        Button("Open in Terminal") { FileOps.openTerminal(at: pane.url) }
        Divider()
        Picker("Sort By", selection: Binding(get: { pane.sortKey }, set: { pane.setSort($0, ascending: pane.sortAscending) })) {
            Text("Name").tag("name"); Text("Kind").tag("kind"); Text("Date Changed").tag("modified"); Text("Date Added").tag("added"); Text("Size").tag("size")
        }
        Picker("Order", selection: Binding(get: { pane.sortAscending }, set: { pane.setSort(pane.sortKey, ascending: $0) })) {
            Text("Smallest or Oldest First").tag(true); Text("Biggest or Newest First").tag(false)
        }
        Picker("Group By", selection: $groupBy) { ForEach(GroupBy.allCases) { Text($0.rawValue).tag($0.rawValue) } }
        Toggle("Show Hidden Files", isOn: $pane.showHidden)
        Divider()
        if model.panes.count > 1 {
            Button("Copy to Other Folder (F5)") { model.transfer(Array(pane.selection), move: false) }.disabled(pane.selection.isEmpty)
            Button("Move to Other Folder (F6)") { model.transfer(Array(pane.selection), move: true) }.disabled(pane.selection.isEmpty)
        }
        Button("Move to Trash") { model.trash(Array(pane.selection)) }.disabled(pane.selection.isEmpty)
    }
}
/// List, icons, or two folders, the way the Files page keeps them.
struct EraFileViews: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        ThemeSegments(selection: Binding(get: { Pro.isUnlocked ? mode : "list" }, set: { if $0 == "list" || Pro.allow("Icon view") { mode = $0 } }),
                      options: [("list", "List", "list.bullet"), ("grid", "Icons", "square.grid.2x2")], iconOnly: true)
    }
}
/// The panes themselves, side by side.
struct EraPanes: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(model.panes.enumerated()), id: \.element.id) { i, pane in
                PaneView(pane: pane, isActive: i == model.activePane, mode: Pro.isUnlocked ? mode : "list")
                    .simultaneousGesture(TapGesture().onEnded { model.activePane = i })
            }
        }
    }
}

/// Home's facts, asked for while it shows.
struct EraHomeLife: ViewModifier {
    func body(content: Content) -> some View {
        content.onAppear { HomeModel.shared.load(); HeatProbe.shared.start() }.onDisappear { HeatProbe.shared.stop() }
            .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { HomeModel.shared.load() } } }
    }
}

/// A list that ends on a whole line: `top` is what stands above the first one, `row` how tall each is.
struct EraWhole<Content: View>: View {
    let top: CGFloat, row: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        GeometryReader { g in
            let lines = max(1, ((g.size.height - top) / max(row, 1)).rounded(.down))
            content.frame(height: min(g.size.height, top + lines * row), alignment: .top)
        }
    }
}
