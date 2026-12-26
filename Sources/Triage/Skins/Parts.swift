import SwiftUI
import AppKit
import QuickLook
import CoreText

// Small helpers for Rig, Save Point, Daybook, and Flip: facts and behavior, with no look of their own.

/// The window's three buttons, for a shell that draws them.
enum WindowKey: CaseIterable {
    case close, mini, zoom
    var name: String { self == .close ? "Close" : self == .mini ? "Minimize" : "Zoom" }
    func press() {
        guard let w = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        switch self { case .close: w.performClose(nil); case .mini: w.miniaturize(nil); case .zoom: w.zoom(nil) }
    }
}

/// Fonts by their PostScript name, kept once made. Digits all as wide as each other.
enum KitFont {
    private static var kept: [String: NSFont] = [:]
    static func ns(_ name: String, _ size: CGFloat) -> NSFont {
        let key = "\(name) \(size)"
        if let f = kept[key] { return f }
        var f = NSFont(name: name, size: size) ?? .systemFont(ofSize: size)
        let even: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]
        let d = f.fontDescriptor.addingAttributes([.featureSettings: [even]])
        f = NSFont(descriptor: d, size: size) ?? f
        kept[key] = f
        return f
    }
    static func font(_ name: String, _ size: CGFloat) -> Font { Font(ns(name, size) as CTFont) }
}

/// Digits only as tall as they are: no room above or below, so they can be set to the point.
struct TightDigits: View {
    let text: String, font: NSFont
    init(_ text: String, _ name: String, cap: CGFloat) {
        self.text = text
        let one = KitFont.ns(name, 100)
        font = KitFont.ns(name, (100 * cap / max(one.capHeight, 1)).rounded())
    }
    var body: some View {
        let cap = font.capHeight
        Text(text).font(Font(font as CTFont)).lineLimit(1).fixedSize()
            .offset(y: cap - font.ascender).frame(height: cap, alignment: .top)
            .alignmentGuide(.lastTextBaseline) { _ in cap }.alignmentGuide(.firstTextBaseline) { _ in cap }
    }
}

extension Color {
    /// Always this color, light or dark.
    init(kit: String) { self = Color(nsColor: NSColor(kit: kit) ?? .gray) }
}

// MARK: - Keeping a page fed

private struct HomeFeed: ViewModifier {
    let apps: Bool
    func body(content: Content) -> some View {
        content
            .onAppear { HomeModel.shared.load(); HeatProbe.shared.start(); if apps { SystemMonitor.liveApps = true } }
            .onDisappear { HeatProbe.shared.stop(); if apps { SystemMonitor.liveApps = false } }
            .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { HomeModel.shared.load() } } }
    }
}
extension View {
    /// The day, the recent files, and the temperature while this is on screen. `apps`: the app list twice as often, too.
    func homeFeed(apps: Bool = false) -> some View { modifier(HomeFeed(apps: apps)) }
}

enum OpenReading {
    /// What a reading on Home leads to.
    static func home(_ r: Reading, _ model: AppModel, _ detail: Binding<VitalID?>) {
        switch r.id {
        case "storage": model.route = .clean
        case "memory", "processor": AppsDesk.shared.sort = ColumnSort(key: r.id == "memory" ? "memory" : "cpu", ascending: false); model.route = .apps
        case "heat": model.route = .tool(.sensors)
        default: detail.wrappedValue = Readings.detail(r.id)
        }
    }
    static func icon(_ id: String) -> (kit: String, symbol: String) {
        switch id {
        case "processor": return ("processor", "cpu")
        case "memory": return ("memory", "memorychip")
        case "heat": return ("sensors", "thermometer.medium")
        case "battery": return ("battery", "battery.100")
        default: return ("storage", "internaldrive")
        }
    }
}

// MARK: - Things to press that a page only draws

/// Speed Up, with the panel that comes out of it.
struct SpeedKey<L: View>: View {
    @ViewBuilder let label: L
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open = false
    var body: some View {
        Button { open = true } label: { label }.help("See what's slowing it").accessibilityLabel("Speed Up")
            .popover(isPresented: $open, arrowEdge: .bottom) { SpeedUpPanel { open = false }.environmentObject(monitor).themedPanel() }
    }
}
struct VolumeKey<L: View>: View {
    @ViewBuilder let label: L
    @State private var open = false
    var body: some View {
        Button { open = true } label: { label }.help("Louder, softer, or off").accessibilityLabel("Volume")
            .popover(isPresented: $open, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true).themedPanel() }
    }
}

/// Which computer this is, and what you can do with all of it.
struct ComputerMenu<L: View>: View {
    @ViewBuilder let label: L
    @EnvironmentObject var model: AppModel
    var body: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: { label }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)").help("On for \(Clock.upFor)")
    }
}

/// One tool on the Tools page: press it, drag it to the sidebar, or pin it from its menu.
struct ToolSpot<L: View>: View {
    let item: ToolGroup.Item
    @ViewBuilder let look: (_ hover: Bool) -> L
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var raw = "clean,tidy,clipboard,pdf"
    @State private var hover = false
    private var pinned: Bool { item.tool.map { raw.split(separator: ",").contains(Substring($0.rawValue)) } ?? false }
    var body: some View {
        look(hover).contentShape(Rectangle())
            .onTapGesture { model.route = item.route }      // a tap: Buttons swallow the mouse, so drags never start
            .onHover { hover = $0 }
            .draggable(FavoriteDrag.card(item.tool ?? .clean)) { Text(item.title).padding(8) }
            .help(item.tool?.blurb ?? item.text)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { model.route = item.route }
            .contextMenu {
                Button("Open \(item.title)") { model.route = item.route }
                if let t = item.tool, t != .clean { Button(pinned ? "Take Off the Sidebar" : "Keep in the Sidebar") { if pinned { Favorites.remove(t.rawValue) } else { Favorites.add(t.rawValue) } } }
            }
    }
}
extension ToolGroup {
    static func found(_ query: String) -> [ToolGroup] {
        guard !query.isEmpty else { return all }
        return all.compactMap { g in
            let hits = g.items.filter { TextFilter.matches($0.title + " " + $0.text + " " + ($0.tool?.blurb ?? ""), query) }
            return hits.isEmpty ? nil : ToolGroup(title: g.title, items: hits)
        }
    }
}

// MARK: - Apps

/// What's shown on Apps, in which order, and which one is picked. The shell may want to know, too.
final class AppsDesk: ObservableObject {
    static let shared = AppsDesk()
    @Published var sort = ColumnSort(key: "memory", ascending: false)
    @Published var filter = ""
    @Published var kinds: Set<String> = []
    @Published var picked: String?
    @Published var open: Set<String> = []
    @Published var asking: AppUsage?

    static func kind(_ a: AppUsage) -> String { a.isSystem ? "macOS" : a.bundlePath != nil ? "Apps" : "Tools and services" }
    func kindOptions(_ m: SystemMonitor) -> [FilterOption] {
        [("Apps", "app"), ("Tools and services", "terminal"), ("macOS", "apple.logo")].compactMap { k, s in
            let n = m.apps.filter { Self.kind($0) == k }.count
            return n > 0 ? FilterOption(id: k, label: k, symbol: s, count: n) : nil
        }
    }
    func list(_ m: SystemMonitor) -> [AppUsage] {
        let f = filter
        let some = m.apps.filter { a in
            (f.isEmpty || TextFilter.matches(a.name, f) || a.processes.contains { TextFilter.matches($0.name, f) }) && (kinds.isEmpty || kinds.contains(Self.kind(a)))
        }
        let up: [AppUsage]
        switch sort.key {
        case "name": up = some.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "cpu": up = some.sorted { $0.cpu == $1.cpu ? $0.memory < $1.memory : $0.cpu < $1.cpu }
        default: up = some.sorted { $0.memory < $1.memory }
        }
        return sort.ascending ? up : up.reversed()
    }
    func one(_ m: SystemMonitor) -> AppUsage? { let l = list(m); return l.first { $0.id == picked } ?? l.first { !$0.isSystem } ?? l.first }
    /// An app closes the normal way and asks you to save by itself. A bare process can't, so that one gets a question.
    func quit(_ a: AppUsage, _ m: SystemMonitor) {
        if a.bundlePath == nil { asking = a } else { m.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") }
    }
    func sentence(_ m: SystemMonitor) -> String {
        guard let top = m.apps.filter({ !$0.isSystem }).max(by: { $0.cpu < $1.cpu }), top.cpu >= 2 else { return "Every app is taking it easy." }
        return m.snap.cpu > 80 || m.snap.memFraction > 0.9 ? "\(top.name) is working the Mac hard." : "\(top.name) is the busiest, and that's fine."
    }
}
private struct DeskHost: ViewModifier {
    @ObservedObject private var desk = AppsDesk.shared
    @EnvironmentObject var monitor: SystemMonitor
    func body(content: Content) -> some View {
        content.onAppear { SystemMonitor.liveApps = true }.onDisappear { SystemMonitor.liveApps = false; desk.filter = ""; desk.kinds = [] }
            .question($desk.asking) { a in
                Question(title: "Quit \(a.name)?", text: a.isSimulator ? "Turns off every simulated iPhone and iPad. What's on them is kept." : "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(a) }])
            }
    }
}
extension View {
    func appsDesk() -> some View { modifier(DeskHost()) }
    /// A row's right-click menu on Apps.
    func appMenu(_ a: AppUsage, _ m: SystemMonitor) -> some View {
        contextMenu {
            Button(AppsDesk.shared.open.contains(a.id) ? "Hide Processes" : "Show Processes") { AppsDesk.shared.flip(a) }
            if let p = a.bundlePath {
                Button("Bring to Front") { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == p }?.activate() }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
            }
            Button("Copy Name") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(a.name, forType: .string) }
            if a.canQuit { Divider(); Button("Quit \(a.name)") { AppsDesk.shared.quit(a, m) } }
        }
    }
}
extension AppsDesk {
    func flip(_ a: AppUsage) { if open.contains(a.id) { open.remove(a.id) } else { open.insert(a.id) } }
}
/// The processes inside an app, under its row.
struct ProcessList: View {
    let app: AppUsage
    var body: some View {
        VStack(spacing: 4) {
            ForEach(app.processes.prefix(12)) { p in
                HStack(spacing: 16) {
                    Text(p.name).lineLimit(1).truncationMode(.middle)
                    Text(p.pid > 0 ? "\(p.pid)" : "").foregroundStyle(Theme.ink2)
                    Spacer()
                    Text(Fmt.pct(p.cpu)).frame(width: 80, alignment: .trailing)
                    Text(Fmt.gb(p.memory, 1)).foregroundStyle(Theme.ink2).frame(width: 90, alignment: .trailing)
                }
                .font(.ui(size: 12)).monospacedDigit()
            }
            if app.processes.count > 12 { Text("And \(app.processes.count - 12) more").font(.ui(size: 12)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

// MARK: - Places, for Files

struct PlaceFace { let name: String, symbol: String, note: String?, on: Bool, hover: Bool, eject: (() -> Void)? }

/// The folders beside Files, in two groups: yours, and the Mac's. The skin draws a line; pressing, dropping, and right-clicking are here.
struct PlacesList<L: View>: View {
    enum Part { case yours, mac }
    let part: Part
    @ViewBuilder let look: (PlaceFace) -> L
    @EnvironmentObject var model: AppModel
    @ObservedObject private var places = Locations.shared
    @ObservedObject private var phones = PhoneFiles.shared
    @ObservedObject private var home = HomeModel.shared
    @State private var connecting = false

    init(_ part: Part, @ViewBuilder look: @escaping (PlaceFace) -> L) { self.part = part; self.look = look }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { if part == .yours { yours } else { mac } }
            .sheet(isPresented: $connecting) { ConnectServerSheet().themedPanel() }
    }

    @ViewBuilder private var yours: some View {
        ForEach(Places.favorites, id: \.path) { folder($0) }
        ForEach(model.pinned, id: \.path) { u in folder(u, pinned: true) }
        ForEach(places.cloud, id: \.path) { folder($0) }
        Menu {
            Button("Choose a Folder…") { model.chooseFolders() }
            Button("Connect to a Server…") { connecting = true }
        } label: { PlaceSpot(name: "Add…", symbol: "plus", note: nil, on: false, eject: nil, look: look) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    }
    @ViewBuilder private var mac: some View {
        folder(URL(fileURLWithPath: "/"), note: Shots.active ? "268 GB free" : places.free(URL(fileURLWithPath: "/")))
        ForEach(places.volumes, id: \.path) { u in folder(u, note: places.free(u), eject: { places.eject(u) }) }
        ForEach(phones.phones) { p in
            Button { model.route = .files; phones.showing = p.id } label: { PlaceSpot(name: p.name, symbol: "iphone", note: p.sharing == "off" ? "off" : nil, on: phones.showing == p.id, eject: nil, look: look) }.buttonStyle(.plain)
        }
        ForEach(places.network, id: \.path) { u in folder(u, symbol: "network", eject: { places.eject(u) }) }
        ForEach(places.servers.filter(away)) { s in
            Button { places.connect(s) } label: { PlaceSpot(name: s.name, symbol: "network", note: s.proto, on: false, eject: nil, look: look) }
                .buttonStyle(.plain).help("Click to connect to \(s.url)")
                .contextMenu {
                    Button("Connect") { places.connect(s) }
                    Button("Copy Address") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s.url, forType: .string) }
                    Divider()
                    Button("Forget This Server") { places.servers.removeAll { $0 == s } }
                }
        }
        folder(Places.trash, symbol: "trash", note: home.trash.flatMap { $0 > 0 ? Fmt.gb($0, 1) : nil })
    }
    private func away(_ s: SavedServer) -> Bool {
        let name = URL(string: s.url)?.lastPathComponent.lowercased() ?? ""
        return !places.network.contains { $0.lastPathComponent.lowercased() == name }
    }
    private func here(_ u: URL) -> Bool {
        guard phones.showing == nil, model.isInBrowser else { return false }
        return model.active.url.standardizedFileURL.path == u.standardizedFileURL.path
    }
    private func folder(_ u: URL, symbol: String? = nil, note: String? = nil, pinned: Bool = false, eject: (() -> Void)? = nil) -> some View {
        Button { model.route = .files; model.active.go(u) } label: {
            PlaceSpot(name: u.path == "/" ? "This Mac" : Places.name(u), symbol: symbol ?? Self.symbol(u), note: note, on: here(u), eject: eject, look: look)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open") { model.route = .files; model.active.go(u) }
            Button("Open in Second Pane") {
                model.route = .files
                if model.panes.count < 2 { model.toggleSplit() }
                model.panes.last?.go(u)
            }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
            Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(u.path, forType: .string) }
            if pinned { Divider(); Button("Remove from Sidebar") { model.unpin(u) } }
            else if !Places.favorites.contains(u), !model.pinned.contains(u) { Button("Add to Sidebar") { model.pin(u) } }
            if let eject { Divider(); Button("Eject \(u.lastPathComponent)", action: eject) }
        }
        .dropDestination(for: URL.self) { urls, _ in model.drop(urls, into: u); return true }
    }
    /// Symbols the kits have a drawing for.
    private static func symbol(_ u: URL) -> String {
        if u.path == "/" { return "laptopcomputer" }
        switch u.lastPathComponent {
        case "Desktop": return "macwindow"
        case "Applications": return "app"
        case "Projects": return "hammer"
        default: let s = Places.symbol(u); return s == "icloud" || s == "cloud" ? "folder" : s
        }
    }
}
private struct PlaceSpot<L: View>: View {
    let name: String, symbol: String, note: String?, on: Bool, eject: (() -> Void)?
    let look: (PlaceFace) -> L
    @State private var hover = false
    var body: some View {
        look(PlaceFace(name: name, symbol: symbol, note: note, on: on, hover: hover, eject: eject)).contentShape(Rectangle()).onHover { hover = $0 }
            .accessibilityElement(children: .combine).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct EjectKey: View {
    let eject: () -> Void
    var body: some View { Button(action: eject) { Image(systemName: "eject.fill").font(.system(size: 10)) }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Eject") }
}

// MARK: - The day

extension HomeModel.Day {
    /// The heart over the day in so many steps, 0 to 1 across, with the highest moment kept exact. A new run starts after a sleep.
    func runs(_ steps: Int) -> [[(x: Double, bpm: Double)]] {
        let span = max(to.timeIntervalSince(from), 1)
        var bins: [Int: [Double]] = [:]
        for b in beats { bins[min(steps - 1, max(0, Int(b.t.timeIntervalSince(from) / span * Double(steps)))), default: []].append(b.bpm) }
        let top = peakAt.map { min(steps - 1, max(0, Int($0.timeIntervalSince(from) / span * Double(steps)))) }
        var out: [[(x: Double, bpm: Double)]] = [], run: [(x: Double, bpm: Double)] = [], last = -9
        for i in bins.keys.sorted() {
            guard let v = bins[i] else { continue }
            if i - last > max(2, steps / 48), !run.isEmpty { out.append(run); run = [] }
            if i == top, let at = peakAt { run.append((x: at.timeIntervalSince(from) / span, bpm: peak)) }
            else { run.append((x: (Double(i) + 0.5) / Double(steps), bpm: v.reduce(0, +) / Double(v.count))) }
            last = i
        }
        if !run.isEmpty { out.append(run) }
        return out
    }
    /// "Average 72, highest 112 at 4:10 PM"
    var heartLine: String {
        guard beats.count > 2, let at = peakAt else { return "It fills in as Triage listens." }
        return "Average \(Int(average.rounded())), highest \(Int(peak.rounded())) at \(at.formatted(date: .omitted, time: .shortened))"
    }
    /// A few hours to write under a chart: 0 to 1 across, and its name.
    func hours(_ between: ClosedRange<Double>) -> [(x: Double, name: String)] {
        let span = max(to.timeIntervalSince(from), 1)
        var t = Calendar.current.startOfDay(for: from), out: [(x: Double, name: String)] = []
        while t < to {
            let x = t.timeIntervalSince(from) / span
            if between.contains(x) { out.append((x: x, name: t.formatted(.dateTime.hour()))) }
            t = t.addingTimeInterval(6 * 3600)
        }
        return out
    }
    var firstHour: String { from.addingTimeInterval(1800).formatted(.dateTime.hour()) }
}

enum HeartWords {
    static func sentence(_ m: SystemMonitor) -> String {
        guard let h = m.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "Nothing is working hard." }
        return h.diagnosis
    }
    static func health(_ m: SystemMonitor) -> Int { m.heart?.health ?? 100 }
    static func lately(_ m: SystemMonitor) -> String {
        let low = Int((m.bpmHistory.min() ?? m.bpm).rounded()), high = Int((m.bpmHistory.max() ?? m.bpm).rounded())
        return (low == high ? "\(low)" : "\(low) to \(high)") + " bpm in the last 90 seconds"
    }
}

/// A menu for a recent file on Home.
extension View {
    func recentMenu(_ f: FileItem, _ model: AppModel) -> some View {
        contextMenu {
            Button("Open") { NSWorkspace.shared.open(f.url) }
            Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
        }
    }
}

/// Files with a phone's folder open: the shared pane, beside whatever the skin puts at its left.
struct FilesGate<L: View>: View {
    @ViewBuilder let mine: L
    @ObservedObject private var phones = PhoneFiles.shared
    var body: some View {
        Group {
            if let id = phones.showing { HStack(spacing: 0) { LocationsSidebar().frame(width: 232.d); PhonePane(id: id).id(id) } } else { mine }
        }
        .onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
}

/// The folders side by side, as Files shows them.
struct PanesRow: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(model.panes.enumerated()), id: \.element.id) { i, pane in
                PaneView(pane: pane, isActive: i == model.activePane, mode: Pro.isUnlocked ? mode : "list")
                    .simultaneousGesture(TapGesture().onEnded { model.activePane = i })
            }
        }
        .quickLookPreview($model.peek)
    }
}

/// A list that stops after a whole row, whatever the window's height. `gap`: what's between rows, and not after the last.
struct WholeRowList<C: View>: View {
    let row: CGFloat
    var gap: CGFloat = 0
    @ViewBuilder let content: C
    var body: some View {
        GeometryReader { g in
            let n = ((g.size.height + gap) / (row + gap)).rounded(.down)
            ScrollView { content }.frame(height: n < 1 ? g.size.height : n * (row + gap) - gap)
        }
    }
}
