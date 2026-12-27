import SwiftUI
import AppKit

// MARK: - Heart

/// The bedside monitor, what's raising the heart rate, and the Mac's hardware under it.
struct ClHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    private var rate: String { (UserDefaults.standard.object(forKey: "heart.rate") as? Double ?? 1.5).formatted() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ClTitle(title: "Heart", under: "One heartbeat for your whole Mac: processor, memory, heat, disk, and battery, read every \(rate) seconds. Your Mac's hardware is at the bottom.")
                ClMonitor()
                raising
                if let h = monitor.heart { diagnosis(h) }
                VStack(alignment: .leading, spacing: 2) {
                    Heading("Your Mac")
                    Text("\(ClMac.chip) · \(ClMac.model) · \(MacFacts.macOS) · on for \(Clock.upFor)").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    Text("Click a card to see what's behind it.").font(.ui(size: 11)).foregroundStyle(Theme.ink3).padding(.top, 4)
                }
                .padding(.top, 10)
                ClReadingCards()
                if let h = monitor.heart { SuggestionsCard(reading: h) }
                HStack(spacing: 8) {
                    Button("Health History") { model.route = .tool(.history) }
                    Button("Temperatures and Fans") { model.route = .tool(.sensors) }
                    Button("Hardware") { model.route = .hardware }
                }
            }
            .padding(28).padding(.top, 8).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .appsDesk()
        .onAppear { HomeModel.shared.load() }
    }

    /// The apps (and swap) pushing the heart rate up, each with its way to stop.
    private var raising: some View {
        let total = Double(max(monitor.snap.memTotal, 1))
        func weight(_ a: AppUsage) -> Double { a.cpu / 100 + Double(a.memory) / total }
        let top = Array(monitor.apps.filter { $0.canQuit && $0.bundlePath != Bundle.main.bundlePath }.sorted { weight($0) > weight($1) }.prefix(3)), swap = monitor.snap.swapUsed
        return VStack(alignment: .leading, spacing: 8) {
            Heading("What's raising it")
            ForEach(top) { a in
                HStack(spacing: 12) {
                    AppIcon(app: a, size: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.ui(size: 14, weight: .semibold)).lineLimit(1)
                        Text("\(Fmt.pct(a.cpu)) processor · \(Fmt.gb(a.memory, 1)) memory · \(a.processes.count) process\(a.processes.count == 1 ? "" : "es")").font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2)
                    }
                    Spacer(minLength: 8)
                    Button("Quit") { AppsDesk.shared.quit(a, monitor) }.accessibilityLabel("Quit \(a.name)")
                }
                .padding(12).background { ClPlate(radius: 12) }.contentShape(Rectangle())
                .rightClick {
                    Button("Quit \(a.name)") { AppsDesk.shared.quit(a, monitor) }
                    Button("Show in Apps") { model.route = .apps }
                }
            }
            if swap > 2_000_000_000 {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 18)).foregroundStyle(Theme.hot).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Swap is \(Fmt.gb(swap, 1))").font(.ui(size: 14, weight: .semibold))
                        Text("Memory that spilled onto the disk. Only a restart clears it.").font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button("Remind Me Tonight") { QuickFix.remindRestartTonight() }
                }
                .padding(12).background { ClPlate(radius: 12) }
            }
        }
    }

    private func diagnosis(_ h: HeartReading) -> some View {
        HStack(spacing: 12) {
            Image(systemName: h.driver == nil ? "checkmark.seal.fill" : "stethoscope").font(.system(size: 20)).foregroundStyle(h.color).frame(width: 28)
            Text(h.driver == nil ? "Normal sinus rhythm. Nothing is straining your Mac." : h.diagnosis).font(.ui(size: 14)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let d = h.driver {
                if d.id == "cpu" || d.id == "mem" { Button("See Apps") { model.route = .apps } }
                else if d.id == "disk" { Button("Free Up Space") { model.route = .clean } }
            }
        }
        .padding(14).frame(minHeight: 54).background { ClPlate() }
    }
}

/// Black in light and dark: the line, the last 90 seconds, and the number.
private struct ClMonitor: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let c = Cl.lit(monitor.bpm), bpm = Int(monitor.bpm.rounded()), past = monitor.bpmHistory, k = Cl.grow
        let low = Int((past.min() ?? monitor.bpm).rounded()), high = Int((past.max() ?? monitor.bpm).rounded())
        let strained = (monitor.heart?.stress ?? 0) >= 0.85, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("ECG  II").foregroundStyle(c); Spacer(); Text("×1  25 mm/s").foregroundStyle(Cl.gray) }.font(.ui(size: 11, weight: .medium, design: .monospaced))
                PulseLine(bpm: monitor.bpm, color: c, place: .heart).frame(height: 130)
                HStack { Text("HR, last 90 s"); Spacer(); Text(low == high ? "\(low)" : "\(low)–\(high)") }.font(.ui(size: 10, design: .monospaced)).foregroundStyle(Cl.gray)
                Sparkline(values: past, maxValue: 180, color: c).frame(height: 36).accessibilityHidden(true)
            }
            .padding(18).frame(maxWidth: .infinity)
            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1)
            VStack(alignment: .trailing, spacing: 2) {
                Text("HR").font(.ui(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(c)
                Text("\(bpm)").font(.ui(size: 76, weight: .semibold, design: .monospaced)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText()).animation(ThemeStore.shared.reduceMotion || Shots.active ? nil : .easeOut(duration: 0.4), value: bpm)
                Text("bpm").font(.ui(size: 12, design: .monospaced)).foregroundStyle(Cl.gray)
                Spacer(minLength: 10)
                Text(Cl.word(monitor.bpm).uppercased()).font(.ui(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(c)
                Text("HEALTH \(monitor.heart?.health ?? 100)/100").font(.ui(size: 12, design: .monospaced)).foregroundStyle(Cl.gray)
            }
            .padding(18).frame(width: 220 * min(k, 1.2), alignment: .trailing)
        }
        .background(Color.black, in: shape)
        .overlay(shape.strokeBorder(strained ? Color(hex6: 0xF15A30) : Cl.two("#D9DEE5", "#1A2D52"), lineWidth: strained ? 2 : 1))
    }
}

// MARK: - The hardware cards

/// A card for each reading. The whole card is the button.
private struct ClReadingCards: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var probe = NetProbe.shared
    @State private var detail: VitalID?
    @State private var showNetwork = false

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300 * Cl.grow), spacing: 16, alignment: .top)], spacing: 16) {
            card(Readings.processor(monitor)) { processor }
            card(Readings.memory(monitor)) { memory }
            Button { showNetwork = true } label: { plate { network } }.buttonStyle(.plain).help("See the connection, how fast it answers, and the busiest moment lately")
            if let r = Readings.battery(monitor), let b = monitor.snap.battery { card(r) { battery(b) } } else { plate { plugged } }
            card(Readings.heat(monitor, heat.celsius)) { warmth(Readings.heat(monitor, heat.celsius)) }
            card(Readings.storage(monitor, name: "Startup disk", home)) { disk }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .sheet(isPresented: $showNetwork) { NetworkDetailSheet().environmentObject(monitor).themedPanel() }
        .onAppear { heat.start(); probe.start() }
        .onDisappear { heat.stop() }
    }

    private func plate<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(14).frame(maxWidth: .infinity, minHeight: 158 * Cl.grow, alignment: .topLeading).clPlate().contentShape(Rectangle())
    }
    private func card<C: View>(_ r: Reading, @ViewBuilder _ content: () -> C) -> some View {
        let face = plate(content)
        return Button { detail = Readings.detail(r.id) } label: { face }
            .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { detail = Readings.detail(r.id) }
            .help(r.who)
    }
    private func big(_ s: String, _ size: CGFloat = 20) -> some View { Text(s).font(.ui(size: size, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7) }
    private func small(_ s: String) -> some View { Text(s).font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
    /// " · mostly Chrome" when one app is behind a busy reading.
    private func cause(_ id: String) -> String? {
        guard let f = monitor.heart?.factors.first(where: { $0.id == id }), let c = f.cause, f.stress > 0.3 else { return nil }
        return c
    }

    @ViewBuilder private var processor: some View {
        Heading("Processor")
        big(Fmt.pct(monitor.snap.cpu), 26)
        small("\(ClMac.cores) cores" + (cause("cpu").map { " · mostly \($0)" } ?? ""))
        Spacer(minLength: 0)
        Sparkline(values: monitor.cpuHistory, maxValue: 100, color: Cl.cpu).frame(height: 36).accessibilityHidden(true)
    }
    @ViewBuilder private var memory: some View {
        let s = monitor.snap, total = Double(max(s.memTotal, 1))
        let parts: [(name: String, bytes: UInt64, color: Color)] = [(name: "Apps", bytes: s.memApp, color: Cl.memory), (name: "macOS", bytes: s.memWired, color: Cl.network), (name: "Compressed", bytes: s.memCompressed, color: Cl.cpu)]
        Heading("Memory")
        big("\(Fmt.gb(s.memUsed, 1)) of \(Fmt.gb(s.memTotal))")
        if let c = cause("mem") { small("Mostly \(c)") }
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(parts.indices, id: \.self) { i in Rectangle().fill(parts[i].color).frame(width: max(0, g.size.width * CGFloat(Double(parts[i].bytes) / total))) }
                Rectangle().fill(Skins.current.palette.track)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
        HStack(spacing: 12) {
            ForEach(parts.indices, id: \.self) { i in
                HStack(spacing: 4) { Circle().fill(parts[i].color).frame(width: 7, height: 7); Text("\(parts[i].name) \(Fmt.gb(parts[i].bytes, 1))") }
            }
        }
        .font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.75)
        small(s.swapUsed == 0 ? "Nothing spilled onto the disk" : "\(Fmt.gb(s.swapUsed, 1)) spilled onto the disk (swap)")
    }
    @ViewBuilder private var network: some View {
        Heading("Network")
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) { big("↓ " + Fmt.rate(monitor.snap.netIn), 18); Sparkline(values: monitor.netInHistory, color: Cl.network).frame(height: 40) }
            VStack(alignment: .leading, spacing: 6) { big("↑ " + Fmt.rate(monitor.snap.netOut), 18); Sparkline(values: monitor.netOutHistory, color: Theme.good).frame(height: 40) }
        }
        Spacer(minLength: 0)
        HStack {
            small(probe.summary)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.ui(size: 10)).foregroundStyle(Theme.ink3).accessibilityHidden(true)
        }
    }
    private func battery(_ b: BatteryInfo) -> some View {
        ring("Battery", b.percent / 100, b.percent < 20 ? Theme.warn : Theme.good, b.charging ? "bolt.fill" : "battery.100", Fmt.pct(b.percent.rounded()), b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in",
             [b.cycles.map { "\($0) of 1,000 cycles" }, b.health.map { "holds \(Int($0))% of new" }].compactMap { $0 }.joined(separator: ", "))
    }
    @ViewBuilder private var plugged: some View { Heading("Power"); big("Plugged in, no battery", 18) }
    @ViewBuilder private func warmth(_ r: Reading) -> some View {
        Heading("Heat")
        HStack(spacing: 12) {
            Image(systemName: "thermometer.medium").font(.system(size: 30)).foregroundStyle(r.past == nil ? Theme.good : Theme.warn).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) { big(r.amount); small(r.past.map { "It's \($0). \(r.who)" } ?? r.who) }
        }
        Spacer(minLength: 0)
        small("On for \(Clock.upFor)")
    }
    private var disk: some View {
        let s = monitor.snap, full = s.diskUsedFraction
        return ring("Startup disk", full, full > 0.88 ? Theme.warn : full > 0.8 ? Theme.hot : Theme.good, "internaldrive.fill", "\(Fmt.gb(s.diskFree)) free", "of \(Fmt.gb(s.diskTotal))", "")
    }
    private func ring(_ name: String, _ value: Double, _ color: Color, _ symbol: String, _ amount: String, _ under: String, _ more: String) -> some View {
        HStack(spacing: 16) {
            ZStack { Ring(value: value, color: color, lineWidth: 9); Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Theme.ink2) }.frame(width: 70, height: 70).padding(5).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Heading(name)
                big(amount)
                Text(under).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                if !more.isEmpty { small(more) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }
}

struct ClHardware: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    var body: some View {
        let s = monitor.snap
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ClTitle(title: "Hardware", under: "\(Clock.computer), with \(ClMac.chip). \(Fmt.gb(s.memTotal)) of memory, \(Fmt.gb(s.diskTotal)) of storage, and \(MacFacts.macOS).")
                ClReadingCards()
                VStack(alignment: .leading, spacing: 8) {
                    Heading("This Mac").padding(.bottom, 2)
                    FactRow("Chip", ClMac.chip)
                    FactRow("Cores", "\(ClMac.cores)")
                    FactRow("Model", ClMac.model)
                    FactRow("On for", Clock.upFor)
                    if let d = ClMac.setUp { FactRow("Set up", MacFacts.setUp(d)) }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).clPlate()
                HStack(spacing: 8) {
                    Button("Drive Health") { model.route = .tool(.diskhealth) }
                    Button("Temperatures and Fans") { model.route = .tool(.sensors) }
                    Button("Wi-Fi") { model.route = .tool(.wifi) }
                }
            }
            .padding(28).padding(.top, 8).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onAppear { HomeModel.shared.load() }
    }
}

// MARK: - Apps

/// Three summaries, then a card for every app.
struct ClApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var desk = AppsDesk.shared
    @State private var view = "all"
    @State private var loads: Set<String> = []
    @State private var sizes: Set<String> = []
    @State private var detail: VitalID?
    @State private var showNetwork = false

    private static let loadNames = ["Busy, over 20%", "Active, 2 to 20%", "Idle, under 2%"], sizeNames = ["Over 1 GB", "100 MB to 1 GB", "Under 100 MB"]
    private static func load(_ a: AppUsage) -> String { a.cpu >= 20 ? loadNames[0] : a.cpu >= 2 ? loadNames[1] : loadNames[2] }
    private static func size(_ a: AppUsage) -> String { a.memory >= 1 << 30 ? sizeNames[0] : a.memory >= 100 << 20 ? sizeNames[1] : sizeNames[2] }
    /// Scroll bars that are always in sight take room beside the list. What stands over it keeps clear of them, too.
    private static var bar: CGFloat { NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0 }
    private func shows(_ a: AppUsage) -> Bool {
        let quick = view == "busy" ? a.cpu >= 5 : view == "heavy" ? a.memory >= 500_000_000 : true
        return quick && (loads.isEmpty || loads.contains(Self.load(a))) && (sizes.isEmpty || sizes.contains(Self.size(a)))
    }
    private var narrowed: Bool { view != "all" || !desk.filter.isEmpty || !desk.kinds.isEmpty || !loads.isEmpty || !sizes.isEmpty }
    private func options(_ names: [String], _ symbol: String, _ of: (AppUsage) -> String) -> [FilterOption] {
        names.map { n in FilterOption(id: n, label: n, symbol: symbol, count: monitor.apps.filter { of($0) == n }.count) }
    }

    var body: some View {
        let list = desk.list(monitor).filter(shows)
        GeometryReader { page in
            VStack(alignment: .leading, spacing: 14) {
                if page.size.width < 780 * Cl.grow {
                    ClTitle(title: "Apps", under: desk.sentence(monitor))
                    ways
                } else { ClTitle(title: "Apps", under: desk.sentence(monitor), trailing: AnyView(ways)) }
                summary(low: page.size.height < 620).padding(.trailing, Self.bar)
                if narrowed { FilterSummary(shown: list.count, total: monitor.apps.count, bytes: nil) { view = "all"; desk.filter = ""; desk.kinds = []; loads = []; sizes = [] }.padding(.horizontal, 14) }
                headings
                if list.isEmpty { Note(.empty, icon: "square.grid.2x2", "No app like that.", text: "Clear the filters to see them all.") }
                WholeRowList(row: ClAppRow.tall, gap: 6) {
                    LazyVStack(spacing: 6) {
                        ForEach(list) { a in ClAppRow(app: a, open: desk.open.contains(a.id)).appMenu(a, monitor) }
                        HStack(alignment: .firstTextBaseline) {
                            Text("Quit asks an app to close the normal way, so you can save first.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Button("Uninstall an App") { model.route = .tool(.uninstaller) }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
            .padding(.horizontal, 28).padding(.top, page.size.height < 620 ? 20 : 36).padding(.bottom, 14).frame(width: page.size.width, height: page.size.height, alignment: .topLeading)
        }
        .appsDesk()
        .vitalDetail($detail, monitor: monitor, model: model)
        .sheet(isPresented: $showNetwork) { NetworkDetailSheet().environmentObject(monitor).themedPanel() }
    }

    private var ways: some View {
        HStack(spacing: 10) {
            FilterField(hint: "Filter apps", text: $desk.filter, search: true).frame(width: 160)
            ThemeSegments(selection: $view, options: [("all", "All"), ("busy", "Busy"), ("heavy", "Lots of Memory")]).frame(width: 324 * Cl.grow)
        }
    }

    private func summary(low: Bool) -> some View {
        let s = monitor.snap
        return HStack(spacing: 14) {
            sum("Processor", Fmt.pct(s.cpu), "\(ClMac.cores) cores", monitor.cpuHistory, 100, Cl.cpu, low) { detail = Readings.detail("processor") }
            sum("Memory", Fmt.gb(s.memUsed, 1), "of \(Fmt.gb(s.memTotal)) · \(s.swapUsed == 0 ? "no swap" : "swap " + Fmt.gb(s.swapUsed, 1))", monitor.memHistory, 100, Cl.memory, low) { detail = Readings.detail("memory") }
            sum("Network", "↓ " + Fmt.rate(s.netIn), "↑ " + Fmt.rate(s.netOut), monitor.netInHistory, nil, Cl.network, low) { showNetwork = true }
        }
    }
    private func sum(_ name: String, _ value: String, _ under: String, _ past: [Double], _ most: Double?, _ color: Color, _ low: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: low ? 2 : 4) {
                Heading(name)
                Text(value).font(.ui(size: low ? 18 : 24, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(under).font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8)
                if !low { Sparkline(values: past, maxValue: most, color: color).frame(height: 30).padding(.top, 2).accessibilityHidden(true) }
            }
            .padding(low ? 10 : 14).frame(maxWidth: .infinity, alignment: .leading).clPlate().contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(value), \(under)").accessibilityAddTraits(.isButton).accessibilityAction(.default, go)
        .help("See what's behind it")
    }

    private var headings: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 28, height: 1)
            ColumnHeader("App", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
            ColumnHeader("Last 90 seconds", width: 120, sort: $desk.sort)
            ColumnHeader("Processor", width: ClAppRow.cpu, sortKey: "cpu", sort: $desk.sort, options: options(Self.loadNames, "gauge.with.dots.needle.33percent", Self.load), selection: $loads, defaultAscending: false)
            ColumnHeader("Memory", width: ClAppRow.memory, sortKey: "memory", sort: $desk.sort, options: options(Self.sizeNames, "memorychip", Self.size), selection: $sizes, defaultAscending: false)
            Color.clear.frame(width: ClAppRow.quit, height: 1)
        }
        .padding(.horizontal, 14).padding(.trailing, Self.bar).frame(height: 18 * Cl.grow)
    }
}

private struct ClAppRow: View {
    static var tall: CGFloat { 48 * max(ThemeStore.shared.densityScale, Face.scale) }
    static var cpu: CGFloat { 96 * Cl.grow }
    static var memory: CGFloat { 84 * Cl.grow }
    static var quit: CGFloat { 52 * Cl.grow }
    let app: AppUsage, open: Bool
    @EnvironmentObject var monitor: SystemMonitor
    @State private var hover = false

    var body: some View {
        let n = app.processes.count
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AppIcon(app: app, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.ui(size: 13, weight: .semibold)).lineLimit(1)
                    Text("\(n) process\(n == 1 ? "" : "es")").font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                }
                .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
                Sparkline(values: app.history, maxValue: max(20, app.history.max() ?? 0), color: Cl.cpu).frame(width: 120, height: 24).accessibilityHidden(true)
                Text(Fmt.pct(app.cpu)).font(.ui(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(app.cpu > 80 ? Theme.warn : Theme.ink).frame(width: Self.cpu, alignment: .leading)
                Text(Fmt.gb(app.memory, 1)).font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2).frame(width: Self.memory, alignment: .leading)
                Button("Quit") { AppsDesk.shared.quit(app, monitor) }.controlSize(.small).disabled(!app.canQuit).help(app.canQuit ? "Ask \(app.name) to close" : "macOS needs this one").accessibilityLabel("Quit \(app.name)").frame(width: Self.quit, alignment: .trailing)
            }
            .padding(.horizontal, 14).frame(height: Self.tall).contentShape(Rectangle())
            .onTapGesture { AppsDesk.shared.flip(app) }
            .accessibilityElement(children: .contain).accessibilityAction(named: open ? "Hide processes" : "Show processes") { AppsDesk.shared.flip(app) }
            .help("Click to see \(n == 1 ? "its process" : "its \(n) processes").")
            if open { ProcessList(app: app).padding(.leading, 54).padding(.trailing, 14).padding(.bottom, 12) }
        }
        .background { ClPlate(radius: 12, line: hover ? Theme.accent.opacity(0.35) : nil) }.onHover { hover = $0 }
    }
}

// MARK: - Free Up Space

struct ClSpace: View {
    let p: SpaceParts
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open: Set<String> = []

    private var bin: Int64 { p.list.first { $0.id == "trash" }?.size ?? 0 }
    /// The part of the disk that the Trash is holding.
    private var ghost: Double { let s = monitor.snap; return min(s.diskUsedFraction, Double(bin) / Double(max(s.diskTotal, 1))) }
    private var found: String { p.measuring ? "Looking for what could go." : p.total == 0 ? "Nothing to clear. This disk is tidy." : "You could get \(Fmt.gb(p.total, 1)) back." }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ClTitle(title: "Free Up Space", under: "Everything goes to the Trash first, and every clear has an Undo. Your disk gets the space back when the Trash is emptied.")
                HStack(spacing: 22) {
                    ring
                    VStack(alignment: .leading, spacing: 6) {
                        Text(found).font(.ui(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                        Text("Triage ticked what's safe. The rest is your call.").font(.ui(size: 13)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Button(p.working ?? (p.picked > 0 ? "Free Up \(Fmt.gb(p.picked, 1))" : "Nothing Ticked"), action: p.ask).buttonStyle(.main).controlSize(.large).disabled(p.picked == 0 || p.working != nil)
                            Button("Measure Again", action: p.measure).buttonStyle(.quiet)
                        }
                        .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                }
                .padding(18).clPlate()
                if bin > 0, p.result == nil {
                    HStack(spacing: 8) {
                        Image(systemName: "trash").font(.system(size: 12)).accessibilityHidden(true)
                        Text("\(Fmt.gb(bin, 1)) is waiting in the Trash. " + (ghost > 0.02 ? "The faded part of the ring comes back when it's emptied." : "Your disk gets it back when it's emptied.")).font(.ui(size: 12)).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(Theme.ink2)
                }
                if let r = p.result { r }
                VStack(alignment: .leading, spacing: 8) {
                    if !p.list.isEmpty { Heading("\(p.list.count) suggestion\(p.list.count == 1 ? "" : "s")") }
                    ForEach(p.list) { t in row(t) }
                }
            }
            .padding(28).padding(.top, 8).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    /// How full the disk is. What the Trash is holding is drawn faded.
    private var ring: some View {
        let s = monitor.snap, used = s.diskUsedFraction, ghost = self.ghost
        let color = used > 0.88 ? Theme.warn : used > 0.8 ? Theme.hot : Theme.good, side = 120 * min(Cl.grow, 1.25)
        return ZStack {
            Ring(value: used - ghost, color: color, lineWidth: 12)
            if ghost > 0.002 { Circle().trim(from: used - ghost, to: used).stroke(color.opacity(0.3), style: StrokeStyle(lineWidth: 12, lineCap: .butt, dash: [3, 2])).rotationEffect(.degrees(-90)) }
            VStack(spacing: 0) {
                Text(Fmt.gb(s.diskFree)).font(.ui(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                Text("free now").font(.ui(size: 11)).foregroundStyle(Theme.ink2)
            }
        }
        .frame(width: side, height: side).padding(6).accessibilityElement(children: .combine)
    }

    private func flip(_ t: CleanTarget) {
        guard !t.parts.isEmpty else { return }
        withAnimation(ThemeStore.shared.reduceMotion ? nil : .easeOut(duration: 0.2)) { if open.contains(t.id) { open.remove(t.id) } else { open.insert(t.id) } }
    }
    private func detail(_ t: CleanTarget) -> String {
        guard p.some(t) else { return t.detail }
        return "\(t.parts.filter { p.partOn(t, $0) }.count) of \(t.parts.count) ticked, \(Fmt.gb(p.bytes(t), 1))"
    }

    private func row(_ t: CleanTarget) -> some View {
        let on = p.on(t), wide = open.contains(t.id) && !t.parts.isEmpty, bin = t.id == "trash"
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                Toggle(t.title, isOn: Binding(get: { on }, set: { _ in p.toggle(t) })).toggleStyle(SkinCheck(some: p.some(t))).noLabel()
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(t.title).font(.ui(size: 13, weight: .semibold))
                        if !t.parts.isEmpty { Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.ink2).rotationEffect(.degrees(wide ? 90 : 0)).accessibilityHidden(true) }
                    }
                    Text(detail(t)).font(.ui(size: 12)).foregroundStyle(p.some(t) ? Theme.accent : Theme.ink2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Tag(bin ? "Can't be undone" : t.safe ? "Safe to clear" : "Your call", bin ? .strain : t.safe ? .good : .heat).fixedSize()
                Group { if let s = t.size { Text(Fmt.gb(s, 1)).font(.ui(size: 13, weight: .medium)).monospacedDigit() } else { Busy() } }.frame(width: 76 * Cl.grow, alignment: .trailing)
                Text(t.count > 0 ? "\(t.count) item\(t.count == 1 ? "" : "s")" : "").font(.ui(size: 11)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(1).frame(width: 64 * Cl.grow, alignment: .trailing)
            }
            .padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle()).onTapGesture { flip(t) }
            .modifier(Accordion(open: wide) { inside(t) })
        }
        .background { ClPlate(radius: 12) }
        .accessibilityElement(children: .contain).accessibilityAction(named: wide ? "Hide what's in it" : "Show what's in it") { flip(t) }
        .rightClick {
            Button(bin ? "Empty the Trash…" : "Free Up Just This…") { p.askOne(t) }.disabled((t.size ?? 0) == 0 || (!t.safe && !bin && !Pro.isUnlocked))
            if case .contents(let u) = t.source { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
            if case .files(let f) = t.source, !f.isEmpty { Button("Show \(f.count) in Finder") { NSWorkspace.shared.activateFileViewerSelecting(f) } }
            Button("Measure Again", action: p.measure)
        }
    }

    private func inside(_ t: CleanTarget) -> some View {
        let some = Array(t.parts.prefix(300)), pickable = t.id != "trash", rest = t.parts.dropFirst(300)
        return VStack(alignment: .leading, spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                Text("\(t.parts.count) thing\(t.parts.count == 1 ? "" : "s"), \(Fmt.gb(t.size ?? 0, 1))").font(.ui(size: 12, weight: .semibold)).foregroundStyle(Theme.ink2)
                Spacer(minLength: 8)
                if pickable {
                    Button("Select All") { p.setAll(t, true) }.buttonStyle(.quiet).controlSize(.small)
                    Button("None") { p.setAll(t, false) }.buttonStyle(.quiet).controlSize(.small)
                }
            }
            .padding(.vertical, 6)
            ForEach(some) { x in
                HStack(spacing: 10) {
                    if pickable { Toggle(x.name, isOn: Binding(get: { p.partOn(t, x) }, set: { _ in p.togglePart(t, x) })).toggleStyle(.skinCheck).noLabel() }
                    FileIcon(url: x.url, size: 18)
                    Text(x.name).font(.ui(size: 13)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(Fmt.gb(x.size, 1)).font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2)
                    Button { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } label: { Image(systemName: "arrow.up.forward.square") }.buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Show in Finder")
                }
                .padding(.vertical, 3).contentShape(Rectangle()).onTapGesture { if pickable { p.togglePart(t, x) } }
                .rightClick {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([x.url]) }
                    Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(x.url.path, forType: .string) }
                }
            }
            if !rest.isEmpty { Text("And \(rest.count) smaller, \(Fmt.gb(rest.reduce(0) { $0 + $1.size }, 1))").font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.vertical, 6) }
        }
        .padding(.leading, 45).padding(.trailing, 14).padding(.bottom, 10)
    }
}

// MARK: - Settings

/// The sections down the side, each with a colored icon, and the open one beside them.
struct ClSettings: View {
    let p: SettingsParts
    @Environment(\.narrow) private var narrow

    /// The section's symbol, filled, and its color.
    private static let faces: [String: (symbol: String, color: UInt32)] = [
        "Appearance": (symbol: "paintpalette.fill", color: 0x5E5CE6), "iPhone": (symbol: "iphone.gen3", color: 0x24A148), "Alerts": (symbol: "bell.fill", color: 0xE5484D), "Menu Bar": (symbol: "menubar.rectangle", color: 0x0A74E0),
        "Files": (symbol: "folder.fill", color: 0x2B8FC4), "AI": (symbol: "text.bubble.fill", color: 0x9A5BD6), "Privacy & Permissions": (symbol: "hand.raised.fill", color: 0x636366),
        "Advanced": (symbol: "wrench.and.screwdriver.fill", color: 0x57606C), "License": (symbol: "checkmark.seal.fill", color: 0xC77700),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) { ForEach(p.lines) { l in line(l) } }.padding(12)
            }
            .frame(width: (narrow ? 176 : 220) * Cl.grow).background(Theme.sidebar)
            Rectangle().fill(Theme.stroke).frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ClTitle(title: p.title)
                    p.page.environment(\.clRoom, 8)
                }
                .padding(24).padding(.top, 4).frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .id(p.title)
        }
    }

    private func line(_ l: SettingsParts.Line) -> some View {
        let c = Skins.current.palette, face = Self.faces[l.id]
        return Button(action: l.pick) {
            HStack(spacing: 10) {
                Image(systemName: face?.symbol ?? l.symbol).font(.system(size: 12)).foregroundStyle(.white).frame(width: 24, height: 24)
                    .background(Color(hex6: face?.color ?? 0x57606C), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).accessibilityHidden(true)
                Text(l.title).font(.ui(size: 13, weight: l.on ? .semibold : .regular)).foregroundStyle(l.on ? c.pickInk : c.ink).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 34.d).background(l.on ? c.pick : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(l.on ? .isSelected : [])
    }
}
