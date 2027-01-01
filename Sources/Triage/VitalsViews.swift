import SwiftUI
import AppKit

struct AppsView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @Environment(\.narrow) private var narrow
    @State private var sort = ColumnSort(key: "memory", ascending: false)
    @State private var expanded: Set<String> = []
    @State private var filter = ""
    @State private var types: Set<String> = []
    @State private var loads: Set<String> = []
    @State private var confirmQuit: AppUsage?

    private static func type(_ a: AppUsage) -> String {
        a.isSystem ? "macOS" : (a.bundlePath != nil ? "Apps" : "Tools and services")
    }
    private static func load(_ a: AppUsage) -> String {
        a.cpu >= 20 ? "Busy, over 20%" : a.cpu >= 2 ? "Active, 2 to 20%" : "Idle, under 2%"
    }
    private var typeOptions: [FilterOption] {
        ["Apps", "Tools and services", "macOS"].compactMap { t in
            let n = monitor.apps.filter { Self.type($0) == t }.count
            let sym = t == "Apps" ? "app" : t == "macOS" ? "apple.logo" : "terminal"
            return n > 0 ? FilterOption(id: t, label: t, symbol: sym, count: n) : nil
        }
    }
    private var loadOptions: [FilterOption] {
        ["Busy, over 20%", "Active, 2 to 20%", "Idle, under 2%"].map { l in
            FilterOption(id: l, label: l, symbol: "gauge.with.dots.needle.33percent", count: monitor.apps.filter { Self.load($0) == l }.count)
        }
    }
    private var memOptions: [FilterOption] {
        ["Over 1 GB", "100 MB to 1 GB", "Under 100 MB"].map { x in
            FilterOption(id: x, label: x, symbol: "memorychip", count: monitor.apps.filter { Self.memBucket($0.memory) == x }.count)
        }
    }
    @State private var mems: Set<String> = []
    private static func memBucket(_ m: UInt64) -> String { m >= 1 << 30 ? "Over 1 GB" : m >= 100 << 20 ? "100 MB to 1 GB" : "Under 100 MB" }

    /// The app's name, or a process inside it.
    private static func named(_ a: AppUsage, _ f: String) -> Bool { TextFilter.matches(a.name, f) || a.processes.contains { TextFilter.matches($0.name, f) } }

    private var filtersOn: Bool { !filter.isEmpty || !types.isEmpty || !loads.isEmpty || !mems.isEmpty }

    private var sorted: [AppUsage] {
        let list = monitor.apps.filter {
            (filter.isEmpty || Self.named($0, filter))
                && (types.isEmpty || types.contains(Self.type($0)))
                && (loads.isEmpty || loads.contains(Self.load($0)))
                && (mems.isEmpty || mems.contains(Self.memBucket($0.memory)))
        }
        let s: [AppUsage]
        switch sort.key {
        case "name": s = list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "cpu": s = list.sorted { $0.cpu == $1.cpu ? $0.memory < $1.memory : $0.cpu < $1.cpu }
        default: s = list.sorted { $0.memory < $1.memory }
        }
        return sort.ascending ? s : s.reversed()
    }

    private var sentence: String {
        guard let top = monitor.apps.filter({ !$0.isSystem }).max(by: { $0.cpu < $1.cpu }), top.cpu >= 2 else { return "Every app is taking it easy." }
        let hard = monitor.snap.cpu > 80 || monitor.snap.memFraction > 0.9
        return hard ? "\(top.name) is working the Mac hard." : "\(top.name) is the busiest, and that's fine."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageHead(kicker: "Apps", title: sentence) {
                HStack(spacing: 8) {
                    FilterField(hint: "Filter", text: $filter).frame(width: 160)
                    ThemeSegments(selection: Binding(get: { sort.key == "cpu" ? "cpu" : "memory" }, set: { sort = ColumnSort(key: $0, ascending: false) }),
                                  options: [("cpu", "Processor"), ("memory", "Memory")]).frame(width: 200)
                }
            }
            if filtersOn {
                FilterSummary(shown: sorted.count, total: monitor.apps.count, bytes: nil) { filter = ""; types = []; loads = []; mems = [] }
            }
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(sorted) { app in
                            AppRow(app: app, expanded: expanded.contains(app.id),
                                   onToggle: { if expanded.contains(app.id) { expanded.remove(app.id) } else { expanded.insert(app.id) } },
                                   onQuit: { quit(app) })
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Text("Each little line runs from 0 to 20%, or higher for a busier app. Quit asks an app to close the normal way, so you can save first.")
                                .font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("Uninstall an App") { model.route = .tool(.uninstaller) }.buttonStyle(.quiet)
                        }
                        .padding(.vertical, 12)
                    } header: {
                        VStack(spacing: 0) { headings; Hairline() }.background(Skins.current.backdrop())
                    }
                }
                .padding(.bottom, 30)
            }
            .modifier(WholeRows(row: Skins.current.metrics.appRow.d, above: 29))
        }
        .pagePad()
        .onAppear { SystemMonitor.liveApps = true }
        .onDisappear { SystemMonitor.liveApps = false }
        .question($confirmQuit) { a in
            Question(title: "Quit \(a.name)?", text: a.isSimulator ? "Turns off every simulated iPhone and iPad. What's on them is kept." : "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(a) }])
        }
    }

    private var headings: some View {
        HStack(spacing: 16) {
            Color.clear.frame(width: 28, height: 1)
            ColumnHeader("App", sortKey: "name", sort: $sort, options: typeOptions, selection: $types, text: $filter)
            ColumnHeader("Processor", width: 100, sortKey: "cpu", sort: $sort, options: loadOptions, selection: $loads, defaultAscending: false, right: true)
            ColumnHeader("Memory", width: 100, sortKey: "memory", sort: $sort, options: memOptions, selection: $mems, defaultAscending: false, right: true)
            if !narrow { TableTitle("Processor, last 90 seconds").frame(width: 180, alignment: .leading) }
            Color.clear.frame(width: 64, height: 1)
        }
        .frame(height: 28)
    }

    /// An app closes the normal way and asks you to save by itself. A bare process can't, so that one gets a question.
    private func quit(_ a: AppUsage) {
        if a.bundlePath == nil { confirmQuit = a } else { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") }
    }
}

struct AppRow: View {
    let app: AppUsage
    let expanded: Bool
    var onToggle: () -> Void
    var onQuit: () -> Void
    @Environment(\.narrow) private var narrow

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                AppIcon(app: app)
                Text(app.name).font(.ui(size: 14, weight: .medium)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(Int(app.cpu.rounded()))%").foregroundStyle(app.cpu > 80 ? Theme.warn : Theme.ink).frame(width: 100, alignment: .trailing)
                Text(Fmt.gb(app.memory, 1)).frame(width: 100, alignment: .trailing)
                if !narrow {
                    Trend(values: app.history, range: 0...max(20, app.history.max() ?? 0), floor: true).frame(width: 180, height: 22)
                }
                Button("Quit", action: onQuit).disabled(!app.canQuit).frame(width: 64)
                    .help(app.canQuit ? "Ask \(app.name) to close" : "macOS needs this one").accessibilityLabel("Quit \(app.name)")
            }
            .font(.ui(size: 14)).monospacedDigit()
            .frame(minHeight: Skins.current.metrics.appRow.d)
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggle)
            .accessibilityElement(children: .contain).accessibilityAction(named: expanded ? "Hide processes" : "Show processes", onToggle)
            .help("\(app.processes.count) process\(app.processes.count == 1 ? "" : "es"). Click to see \(app.processes.count == 1 ? "it" : "them").")
            .rightClick {
                Button(expanded ? "Hide Processes" : "Show Processes", action: onToggle)
                if let p = app.bundlePath {
                    Button("Bring to Front") { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == p }?.activate() }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
                }
                Button("Copy Name") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(app.name, forType: .string) }
                if app.canQuit {
                    Divider()
                    Button("Quit \(app.name)", action: onQuit)
                }
            }

            if expanded {
                VStack(spacing: 4) {
                    ForEach(app.processes.prefix(12)) { p in
                        HStack(spacing: 16) {
                            Text(p.name).lineLimit(1).truncationMode(.middle)
                            Text(p.pid > 0 ? String(p.pid) : "").font(.ui(size: 11, design: .monospaced)).foregroundStyle(Theme.ink3)
                            Spacer()
                            Text(Fmt.pct(p.cpu)).frame(width: 100, alignment: .trailing)
                            Text(Fmt.gb(p.memory, 1)).foregroundStyle(Theme.ink2).frame(width: 100, alignment: .trailing)
                            Color.clear.frame(width: narrow ? 64 : 260, height: 1)
                        }
                        .font(.ui(size: 12)).monospacedDigit().xrays(p.pid)
                    }
                    if app.processes.count > 12 {
                        Text("And \(app.processes.count - 12) more").font(.ui(size: 12)).foregroundStyle(Theme.ink2).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.leading, 44).padding(.bottom, 12)
            }
        }
        .glass(12, .row, inset: 0)
    }
}

/// The app's own icon where there is one, or its first letter in a circle.
struct AppIcon: View {
    let app: AppUsage
    var size: CGFloat = 28
    var body: some View {
        if app.bundlePath == nil, !app.isSystem, !Skins.current.asBefore {
            Text(app.name.prefix(1).uppercased()).font(.ui(size: size * 0.46, weight: .semibold)).foregroundStyle(Theme.ink2).frame(width: size, height: size)
                .overlay(Circle().strokeBorder(Skins.current.palette.edge, lineWidth: 1)).accessibilityHidden(true)
        } else { Image(nsImage: Icons.icon(for: app)).resizable().frame(width: size, height: size).natural().accessibilityHidden(true) }
    }
}

struct HardwareView: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var probe = NetProbe.shared
    @State private var detail: VitalID?
    @State private var showNetwork = false

    private var chip: String { Shots.active ? "Apple M3 Pro" : MacFacts.chip }

    var body: some View {
        let s = monitor.snap
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHead(kicker: "Hardware", title: "\(Clock.computer), with \(chip).", note: "\(Fmt.gb(s.memTotal)) of memory, \(Fmt.gb(s.diskTotal)) of storage, and \(MacFacts.macOS)")
                ReadingList(readings: Readings.heart(monitor, home, heat.celsius)) { detail = Readings.detail($0.id) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Skins.current.metrics.factBox), spacing: 28, alignment: .top)], alignment: .leading, spacing: 20) {
                    split
                    network
                    facts
                    if let b = s.battery { battery(b) }
                }
                HStack(spacing: 8) {
                    Button("Drive Health") { model.route = .tool(.diskhealth) }
                    Button("Temperatures and Fans") { model.route = .tool(.sensors) }
                    Button("Wi-Fi") { model.route = .tool(.wifi) }
                }
            }
            .pagePad()
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .sheet(isPresented: $showNetwork) { NetworkDetailSheet().environmentObject(monitor).themedPanel() }
        .onAppear { heat.start(); probe.start(); home.load() }
        .onDisappear { heat.stop() }
    }

    /// Where the memory goes, and why the apps in Apps don't add up to all of it.
    private var split: some View {
        let s = monitor.snap, total = Double(max(s.memTotal, 1))
        let parts: [(String, UInt64, Color)] = [("Apps", s.memApp, Theme.series(0)), ("macOS", s.memWired, Theme.series(1)), ("Compressed", s.memCompressed, Theme.series(2))]
        return VStack(alignment: .leading, spacing: 8) {
            Heading("Where the memory goes")
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(parts.indices, id: \.self) { i in Rectangle().fill(parts[i].2).frame(width: max(0, g.size.width * Double(parts[i].1) / total)) }
                    Rectangle().fill(Skins.current.palette.track)
                }
                .clipShape(RoundedRectangle(cornerRadius: min(5, Skins.current.metrics.radius)))
            }
            .frame(height: 10)
            ForEach(parts.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    Circle().fill(parts[i].2).frame(width: 8, height: 8)
                    FactRow(parts[i].0, Fmt.gb(parts[i].1, 1))
                }
            }
            FactRow("Spilled onto the disk", s.swapUsed == 0 ? "None" : Fmt.gb(s.swapUsed, 1))
        }
        .padding(14).glass(12, .tile)
    }

    private var network: some View {
        Button { showNetwork = true } label: {
            VStack(alignment: .leading, spacing: 8) {
                Heading("Internet")
                FactRow("Coming in", Fmt.rate(monitor.snap.netIn))
                Trend(values: monitor.netInHistory, color: Theme.series(0)).frame(height: 28)
                FactRow("Going out", Fmt.rate(monitor.snap.netOut))
                Trend(values: monitor.netOutHistory, color: Theme.series(1)).frame(height: 28)
                Text(probe.summary).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(Skins.current.leastScale < 1 ? 1 : nil)
            }
            .padding(14).glass(12, .tile).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("See the connection, how fast it answers, and the busiest moment lately")
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading("This Mac")
            FactRow("Chip", chip)
            FactRow("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)")
            FactRow("Model", Shots.active ? "MacBook Pro" : MacFacts.model)
            FactRow("On for", Clock.upFor)
            if !Shots.active, let d = MacFacts.setupDate { FactRow("Set up", MacFacts.setUp(d)) }
        }
        .padding(14).glass(12, .tile)
    }

    private func battery(_ b: BatteryInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading("Battery")
            if let h = b.health { FactRow("Holds", "\(Int(h))% of new"); Meter(value: h / 100, mark: 0.8, tone: h < 80 ? .strain : .reading) }
            if let c = b.cycles { FactRow("Charge cycles", "\(c) of 1,000") }
            FactRow("Power", b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in")
        }
        .padding(14).glass(12, .tile)
    }
}

/// A fact and its value, at either end of the line.
struct FactRow: View {
    let name: String, value: String
    init(_ name: String, _ value: String) { self.name = name; self.value = value }
    var body: some View {
        HStack(spacing: 12) {
            Text(name).foregroundStyle(Theme.ink2)
            Spacer(minLength: 8)
            Text(value).monospacedDigit().lineLimit(1).truncationMode(.middle)
        }
        .font(.ui(size: 13)).accessibilityElement(children: .combine)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow
    @AppStorage("bar.items") private var items = "heart"
    @AppStorage("bar.icon") private var showIcon = true
    @ObservedObject private var remote = RemoteServer.shared

    var body: some View {
        let text = MenuBarText.compose(monitor, items: items, icon: showIcon)
        // the menu bar drops images that sit inside Text, so draw heart + reading as one template image
        Image(nsImage: MenuBarImage.make(icon: showIcon || text.isEmpty, text: text, phone: !remote.connected.isEmpty))
            // always on screen, so it can reopen the main window for Settings after the window was closed
            .onAppear { OpenSettings.openMainWindow = { openWindow(id: "main") } }
    }
}

enum MenuBarImage {
    static func make(icon: Bool, text: String, phone: Bool = false) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let t = text as NSString
        let ts = text.isEmpty ? .zero : t.size(withAttributes: attrs)
        let heart = icon ? NSImage(systemSymbolName: "heart.fill", accessibilityDescription: "Triage")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)) : nil
        let hs = heart?.size ?? .zero
        let gap: CGFloat = heart != nil && !text.isEmpty ? 4 : 0
        // a paired iPhone is looking: say so right in the menu bar
        let iphone = phone ? NSImage(systemSymbolName: RemoteServer.shared.watcher != nil ? "iphone.gen3.radiowaves.left.and.right" : "iphone.gen3", accessibilityDescription: "iPhone connected")?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold)) : nil
        let ps = iphone?.size ?? .zero
        let pgap: CGFloat = iphone != nil ? 5 : 0
        let size = NSSize(width: ceil(hs.width + gap + ts.width + pgap + ps.width), height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            if let heart { heart.draw(in: NSRect(x: 0, y: (18 - hs.height) / 2, width: hs.width, height: hs.height)) }
            if !text.isEmpty { t.draw(at: NSPoint(x: hs.width + gap, y: (18 - ts.height) / 2), withAttributes: attrs) }
            if let iphone { iphone.draw(in: NSRect(x: hs.width + gap + ts.width + pgap, y: (18 - ps.height) / 2, width: ps.width, height: ps.height)) }
            return true
        }
        img.isTemplate = true   // the menu bar tints it for light, dark and highlighted
        return img
    }
}

struct MenuPanel: View {
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow
    @AppStorage("panel.tab") private var tab = "vitals"
    @AppStorage("bar.items") private var barItems = "heart"
    @AppStorage("bar.icon") private var showIcon = true
    @ObservedObject private var bt = BluetoothModel.shared
    @ObservedObject private var wifi = WiFiModel.shared
    @State private var customizing = false
    @State private var cacheBytes: Int64?
    @State private var clearing = false
    @State private var micMuted = false
    @State private var speed: String?
    @State private var testing = false
    @State private var showNetworks = false

    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var needs = Needs.shared

    var body: some View {
        Group { if Skins.current.asBefore { earlier } else { drawn } }
            .onAppear { bt.start(); micMuted = Mic.muted; heat.start(); home.load(); if Skins.current.asBefore { measureCaches() } }
            .onDisappear { bt.stop(); heat.stop() }
    }

    // MARK: The panel, in the shared pieces

    private var drawn: some View {
        let pad = min(16, Skins.current.metrics.pad)
        return VStack(alignment: .leading, spacing: 12) {
            Button { openMain(.heart) } label: {
                Group { if let own = Skins.current.panelHead() { own } else { panelTop(pad) } }.contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
            Group {
                ThemeSegments(selection: Binding(get: { customizing ? "" : (tab == "wifi" ? "net" : tab) }, set: { tab = $0; customizing = false }),
                              options: [("vitals", "Vitals"), ("net", "Connectivity"), ("sound", "Sound")])
                // a fixed height: the menu bar window moves when its size changes, so every tab gets the same box
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if customizing { customize }
                        else {
                            switch tab {
                            case "net", "wifi": connectivity.onAppear { Permissions.shared.askWhenNeeded(.bluetooth) }
                            case "sound": sound.onAppear { Permissions.shared.askWhenNeeded(.audio) }
                            default: readings
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(height: 318)
                Hairline()
                HStack(spacing: 8) {
                    Button { openMain(nil) } label: { Text("Open Triage").frame(maxWidth: .infinity) }.buttonStyle(.main)
                    Button { openMain(.clean) } label: { Text("Free Up Space").frame(maxWidth: .infinity) }
                }
                HStack(spacing: 14) {
                    Button("Search") { GlobalSearch.shared.show() }.help("Search from any app (⌥Space)")
                    Button("Settings") { OpenSettings.section(nil) }
                    Button("Menu Bar") { customizing.toggle() }.help("Choose what shows in the menu bar")
                    Spacer()
                    Button("Quit") { NSApp.terminate(nil) }.help("Quit Triage")
                }
                .buttonStyle(.quiet).controlSize(.small)
                TrialChip()
            }
            .padding(.horizontal, pad)
        }
        .padding(.top, 16).padding(.bottom, 12)
        .frame(width: 340)
    }

    private func panelTop(_ pad: CGFloat) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 6) {
                Text(Needs.sentence(needs.list.count)).font(.ui(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 170, alignment: .leading)
                Spacer(minLength: 4)
                Text("\(Int(monitor.bpm.rounded()))").font(.ui(size: 30, weight: .medium)).monospacedDigit().fixedSize()
                Text("bpm, \(Beats.word(monitor.bpm))").font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.bottom, 4).fixedSize()
            }
            .padding(.horizontal, pad)
            PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: .panel).frame(height: 58).background(Skins.current.pulse(.panel).back ?? .clear)
        }
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Readings.panel(monitor, home, heat.celsius)) { r in
                HStack(spacing: 14) {
                    Text(r.name).frame(width: Skins.current.metrics.panelName, alignment: .leading)
                    Meter(value: r.value, mark: r.mark, tone: r.tone, id: r.id)
                    Text(r.short + (r.past.map { ", \($0)" } ?? "")).monospacedDigit().foregroundStyle(r.past == nil ? Theme.ink2 : Theme.ink).lineLimit(1).minimumScaleFactor(0.8).frame(width: 96, alignment: .trailing)
                }
                .font(.ui(size: 13)).frame(height: 29)
                .accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken)
            }
            Hairline().padding(.vertical, 8)
            Text("Using the most").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            ForEach(Array(monitor.apps.filter(\.canQuit).sorted { $0.memory > $1.memory }.prefix(3))) { app in
                HStack(spacing: 14) {
                    Text(app.name).lineLimit(1)
                    Spacer()
                    Text(Fmt.gb(app.memory, 1)).monospacedDigit().foregroundStyle(Theme.ink2)
                    Button("Quit") { monitor.quit(app); UndoCenter.shared.show("Asked \(app.name) to quit") }.buttonStyle(.quiet).accessibilityLabel("Quit \(app.name)")
                }
                .font(.ui(size: 13)).frame(height: 30)
            }
            if let e = Skins.current.extra(.panel) { e.padding(.top, 8) }
        }
    }

    // MARK: The panel from before skins, for the looks that keep it

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ThemeSegments(selection: Binding(get: { customizing ? "" : (tab == "wifi" ? "net" : tab) }, set: { tab = $0; customizing = false }),
                              options: [("vitals", "Vitals", "heart.fill"), ("net", "Connectivity", "wifi"), ("sound", "Sound", "speaker.wave.2.fill")], iconOnly: true)
                Button { customizing.toggle() } label: {
                    Icon("slider.horizontal.3").frame(width: 26, height: 22)
                        .foregroundStyle(customizing ? Theme.accent : Theme.ink2)
                }
                .buttonStyle(.quiet).iconHelp("Choose what shows in the menu bar")
            }
            // Fixed height: the menu bar window re-anchors when its size changes, so every tab gets the same box.
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    if customizing { customize }
                    else {
                        switch tab {
                        case "net", "wifi": connectivity.onAppear { Permissions.shared.askWhenNeeded(.bluetooth) }
                        case "sound": sound.onAppear { Permissions.shared.askWhenNeeded(.audio) }
                        default: vitals
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(height: 352)
            footer
        }
        .padding(10)
        .frame(width: 340)
        .background(Theme.bg)
    }

    // MARK: Vitals

    private var vitals: some View {
        let s = monitor.snap
        let color = Beats.color(monitor.bpm)
        return VStack(alignment: .leading, spacing: 8) {
            Button { openMain(.heart) } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Int(monitor.bpm.rounded()))")
                            .font(.ui(size: 26, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(color)
                        Text("bpm · \(Skins.current.beatWord(monitor.bpm))").font(.ui(size: 10)).foregroundStyle(Theme.ink2)
                    }
                    .fixedSize()
                    PulseLine(bpm: monitor.bpm, color: color, place: .panel).frame(height: 36)
                }
                .padding(8)
                .background(Skins.current.pulse(.panel).back ?? Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Your Mac's heart rate. Click for more.")

            if !needs.list.isEmpty {
                Button { openMain(.home) } label: {
                    HStack(spacing: 8) {
                        Icon("bell.fill").font(.ui(size: 11)).foregroundStyle(Theme.accent)
                        Text(Needs.sentence(needs.list.count)).font(.ui(size: 12, weight: .semibold))
                        Spacer(minLength: 4)
                        Icon("chevron.right").font(.ui(size: 9, weight: .bold)).foregroundStyle(Theme.ink2)
                    }
                    .padding(.horizontal, 8).frame(minHeight: 26).background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("See what it is, and answer it")
            }

            HStack(spacing: 6) {
                stat("CPU", Fmt.pct(s.cpu), Theme.cpu)
                stat("Memory", Fmt.mem(s.memUsed), Theme.mem)
                stat("Heat", monitor.heart?.factors.first { $0.id == "thermal" }?.reading ?? "—", Theme.net)
                stat("Disk free", Fmt.bytes(s.diskFree), Theme.accent)
            }

            Heading("Using the most").padding(.top, 2)
            ForEach(Array(monitor.topByCPU.filter { $0.canQuit }.prefix(3))) { app in
                HStack(spacing: 8) {
                    Image(nsImage: Icons.icon(for: app)).resizable().frame(width: 18, height: 18).natural()
                    Text(app.name).font(.ui(size: 12)).lineLimit(1)
                    Spacer()
                    Text(Fmt.pct(app.cpu)).font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.load(app.cpu))
                    Text(Fmt.mem(app.memory)).font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2)
                        .frame(width: 58, alignment: .trailing)
                    Button {
                        monitor.quit(app)
                        UndoCenter.shared.show("Quit \(app.name) · \(Fmt.mem(app.memory)) of memory back")
                    } label: {
                        Icon("xmark").font(.ui(size: 9, weight: .bold))
                            .frame(width: 22, height: 22)
                            .background(Theme.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain).iconHelp("Quit \(app.name)")
                }
                .frame(minHeight: 28)
            }
            fixes.padding(.top, 2)
        }
    }

    private func stat(_ t: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t).font(.ui(size: 9)).foregroundStyle(Theme.ink2)
            Text(v).font(.ui(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(c)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 7).padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var fixes: some View {
        let idle = QuickFix.idleApps(monitor.apps)
        let idleBytes = idle.reduce(UInt64(0)) { $0 + $1.1 }
        let swap = monitor.snap.swapUsed
        return HStack(spacing: 6) {
            fix(idle.isEmpty ? "No idle apps" : "Quit \(idle.count) idle",
                idle.isEmpty ? "memory (RAM) in use" : "frees \(Fmt.bytes(idleBytes)) RAM",
                help: idle.isEmpty ? "Every open app is in use." : "Quits apps with no windows open: " + idle.compactMap { $0.0.localizedName }.joined(separator: ", "),
                enabled: !idle.isEmpty) {
                idle.forEach { $0.0.terminate() }; Tally.count("apps.quit", idle.count)
                UndoCenter.shared.show("Quit \(idle.count) idle app\(idle.count == 1 ? "" : "s") · \(Fmt.bytes(idleBytes)) of memory back")
            }
            fix("Restart tonight", swap > 0 ? "resets \(Fmt.mem(swap)) swap" : "a fresh start",
                help: "Reminds you at 10 pm. A restart clears swap, the overflow memory macOS writes to disk.", enabled: true) {
                QuickFix.remindRestartTonight()
            }
            fix(clearing ? "Clearing…" : cacheBytes.flatMap { $0 > 0 ? "Clear \(Fmt.bytes($0))" : nil } ?? "Clear caches", "of disk (caches)",
                help: "Clear caches (moves them to the Trash; empty it to get the space). Developer and app caches that rebuild on their own.",
                enabled: (cacheBytes ?? 0) > 0 && !clearing) { clearCaches() }
        }
    }

    private func fix(_ title: String, _ sub: String, help: String, enabled: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 1) {
                Text(title).font(.ui(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65)
                Text(sub).font(.ui(size: 9)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.65)
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(enabled ? Theme.button : Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .foregroundStyle(enabled ? Theme.onButton : Theme.ink2)
        }
        .buttonStyle(.plain).disabled(!enabled).iconHelp(help)
    }

    private func measureCaches() {
        Task {
            let list = await Work.run { Cleaner.targets(includeDownloads: false).filter { $0.safe } }
            var total: Int64 = 0
            for t in list { let m = await Work.runHeavy { Cleaner.measure(t) }; total += m.size ?? 0 }
            cacheBytes = total
        }
    }

    private func clearCaches() {
        clearing = true
        DispatchQueue.global(qos: .userInitiated).async {
            let urls = Cleaner.targets(includeDownloads: false).filter { $0.safe }.flatMap { Cleaner.resolve($0.source) }
            let moved = FileOps.trash(urls)
            DispatchQueue.main.async {
                clearing = false
                let freed = cacheBytes ?? 0
                cacheBytes = 0
                TrashKeeper.remember(moved, bytes: freed)
                UndoCenter.shared.show("Moved \(Fmt.bytes(freed)) of caches to the Trash. Empty it to get the space.") { FileOps.moveBack(moved); measureCaches() }
            }
        }
    }

    // MARK: Connectivity

    private var connectivity: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Icon(wifi.powerOn ? "wifi" : "wifi.slash").frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(wifi.powerOn ? (wifi.ssid ?? "Not connected") : "Wi-Fi is off").font(.ui(size: 13, weight: .semibold)).lineLimit(1)
                    Text(wifiDetail).font(.ui(size: 10)).foregroundStyle(Theme.ink2).lineLimit(1)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { wifi.powerOn }, set: { wifi.setPower($0) }))
                    .toggleStyle(.skinSwitch).noLabel().controlSize(.small)
            }
            .padding(.vertical, 8)

            if wifi.powerOn {
                HStack(spacing: 6) {
                    tool(testing ? "Testing…" : "Speed test", speed ?? "about 15 s") { runSpeedTest() }
                    tool("Copy IP", wifi.ip ?? "—") {
                        if let ip = wifi.ip { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(ip, forType: .string); UndoCenter.shared.show("Copied \(ip)") }
                    }
                    tool("Wi-Fi settings", "passwords, sharing") {
                        if let u = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") { NSWorkspace.shared.open(u) }
                    }
                }
                Button { showNetworks.toggle(); if showNetworks { wifi.scan() } } label: {
                    HStack { Text("Other networks").font(.ui(size: 12, weight: .semibold)); Spacer(); Icon(showNetworks ? "chevron.down" : "chevron.right").font(.ui(size: 10)) }
                        .foregroundStyle(Theme.ink2).frame(minHeight: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showNetworks { WiFiPanel(compact: true) }
            }

            Group { if Skins.current.asBefore { Hairline() } else { Divider() } }.padding(.vertical, 2)
            HStack(spacing: 10) {
                Icon("wave.3.right").foregroundStyle(Theme.cpu).frame(width: 20)
                Text("Bluetooth").font(.ui(size: 13, weight: .semibold))
                Spacer()
                Toggle("", isOn: Binding(get: { bt.powerOn }, set: { bt.setPower($0) }))
                    .toggleStyle(.skinSwitch).noLabel().controlSize(.small)
            }
            if bt.powerOn {
                if bt.devices.isEmpty {
                    Text("No paired devices yet. Pair new ones in System Settings, Bluetooth.").font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                }
                ForEach(bt.devices) { d in
                    Button { bt.toggle(d) } label: {
                        HStack(spacing: 10) {
                            Icon(d.symbol).font(.ui(size: 11))
                                .frame(width: 26, height: 26)
                                .background(d.connected ? Theme.button : Theme.ink.opacity(0.08), in: Circle())
                                .foregroundStyle(d.connected ? Theme.onButton : Theme.ink2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(d.name).font(.ui(size: 12, weight: .semibold)).lineLimit(1)
                                Text(bt.busy == d.id ? "Working…" : d.connected ? (d.detail ?? "Connected") : "Not connected · click to connect")
                                    .font(.ui(size: 10)).foregroundStyle(Theme.ink2).lineLimit(1)
                            }
                            Spacer()
                            if d.connected, let b = d.battery {
                                Text("\(b)%").font(.ui(size: 11, design: .monospaced)).foregroundStyle(b < 25 ? Theme.warn : Theme.ink2)
                            }
                        }
                        .frame(minHeight: 34).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(d.connected ? 1 : 0.65)
                    .help(d.connected ? "Click to disconnect \(d.name)" : "Click to connect \(d.name)")
                }
            }
        }
    }

    private var wifiDetail: String {
        guard wifi.powerOn, wifi.ssid != nil else { return wifi.powerOn ? "Pick a network below" : "Turn it on with the switch" }
        let bars = wifi.rssi > -60 ? "strong" : wifi.rssi > -72 ? "good" : "weak"
        return "\(Int(wifi.txRate)) Mbps link · \(bars) signal"
    }

    private func tool(_ t: String, _ sub: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 1) {
                Text(t).font(.ui(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(min(0.7, Skins.current.leastScale))
                Text(sub).font(.ui(size: 9)).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(min(0.7, Skins.current.leastScale))
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(Skins.current.palette.hover, in: RoundedRectangle(cornerRadius: min(9, Skins.current.metrics.radius), style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func runSpeedTest() {
        guard !testing else { return }
        testing = true
        Work.quick.async {
            let out = Shell.run("/usr/bin/networkQuality", ["-c", "-s"], timeout: 40)
            var text = "couldn’t test"
            if let d = out.data(using: .utf8), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                let dl = (j["dl_throughput"] as? Double ?? 0) / 1_000_000, ul = (j["ul_throughput"] as? Double ?? 0) / 1_000_000
                text = String(format: "%.0f↓ %.0f↑ Mbps", dl, ul)
            }
            DispatchQueue.main.async { speed = text; testing = false }
        }
    }

    // MARK: Sound

    private var sound: some View {
        VStack(alignment: .leading, spacing: 10) {
            MixerPanel(compact: true)
            HStack(spacing: 10) {
                Button { Mic.setMuted(!micMuted); micMuted = Mic.muted } label: {
                    Icon(micMuted ? "mic.slash.fill" : "mic.fill")
                        .frame(width: 26, height: 26)
                        .background(micMuted ? Theme.warn : Theme.button, in: RoundedRectangle(cornerRadius: min(7, Skins.current.metrics.radius), style: .continuous))
                        .foregroundStyle(micMuted ? Skins.current.palette.onStrain : Theme.onButton)
                }
                .buttonStyle(.plain).iconHelp(micMuted ? "Unmute the microphone" : "Mute the microphone for every app")
                VStack(alignment: .leading, spacing: 1) {
                    Text(Mic.name).font(.ui(size: 12, weight: .semibold)).lineLimit(1)
                    Text(micMuted ? "Muted for every app" : "On. Click to mute it everywhere").font(.ui(size: 10)).foregroundStyle(Theme.ink2)
                }
                Spacer()
            }
            .padding(.vertical, 8)
        }
    }

    // MARK: Customize

    private var customize: some View {
        let on = Set(barItems.split(separator: ",").map(String.init))
        return VStack(alignment: .leading, spacing: 2) {
            Heading("Show in menu bar")
            Text("Pick what you want to see without opening anything.").font(.ui(size: 11)).foregroundStyle(Theme.ink2).padding(.bottom, 4)
            ForEach(BarItem.allCases) { item in
                let sel = on.contains(item.rawValue)
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Toggle(item.title, isOn: Binding(get: { sel }, set: { _ in barItems = BarItem.toggle(item, in: barItems) })).toggleStyle(.skinCheck).font(.ui(size: 12))
                        Spacer()
                        Text(MenuBarText.compose(monitor, items: item.rawValue, icon: true))
                            .font(.ui(size: 11, design: .monospaced)).foregroundStyle(Theme.ink2).lineLimit(1)
                    }
                    .frame(minHeight: 28)
                }
            }
            Toggle("Show the heart icon", isOn: $showIcon).font(.ui(size: 12)).padding(.top, 4)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) { footButtons; TrialChip() }.controlSize(.small)
    }
    private var footButtons: some View {
        HStack {
            Button { GlobalSearch.shared.show() } label: { Icon("magnifyingglass") }
                .iconHelp("Smart Search (⌥Space)")
            Button { OpenSettings.section(nil) } label: { Icon("gearshape") }
                .iconHelp("Settings")
            Button { openMain(.clean) } label: { Icon("internaldrive") }
                .iconHelp("Free Up Space")
            Button("Open Triage") { openMain() }
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
    }

    private func openMain(_ to: Route? = nil) {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        switch to {
        case .heart: SearchCommands.go("heart")
        case .clean: SearchCommands.go("clean")
        case .home: SearchCommands.go("home")
        default: break
        }
    }
}


