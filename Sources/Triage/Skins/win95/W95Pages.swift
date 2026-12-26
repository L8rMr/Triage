import SwiftUI
import AppKit

private func hour(_ d: Date) -> String { d.formatted(.dateTime.hour()).replacingOccurrences(of: "\u{202F}", with: " ") }

// MARK: - Home

struct W95Home: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @Environment(\.narrow) private var narrow

    private var under: String {
        let n = needs.list.count
        return n == 0 ? Needs.sentence(0) : "\(Needs.sentence(n)) Everything else on \(Clock.computer) is doing well."
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    W95Title(icon: "appmark", title: Clock.greeting + ".", under: under, trailing: AnyView(date))
                    if !needs.list.isEmpty { W95Needs() }
                    if HomeNotices.any { HomeNotices() }
                    if narrow { small } else { big }
                }
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 8)
                .frame(minHeight: geo.size.height, alignment: .top)
            }
        }
        .onAppear { HomeModel.shared.load(); HeatProbe.shared.start(); WinOld.shared.load() }
        .onDisappear { HeatProbe.shared.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { HomeModel.shared.load() } } }
    }

    private var date: some View {
        TimelineView(.everyMinute) { _ in
            Text("\(Clock.now.formatted(.dateTime.weekday(.wide).month(.wide).day())), \(Clock.time(Clock.now))").font(W95.font()).foregroundStyle(Color.black).lineLimit(1).fixedSize()
        }
        .frame(height: 32, alignment: .top)
    }
    private var storage: Bool { store.shown("home.storage") }
    private var memory: Bool { store.shown("home.memory") }

    @ViewBuilder private var big: some View {
        HStack(alignment: .top, spacing: 11) {
            W95HomeHeart()
            if storage { W95Storage().frame(width: 220 + W95.grow * 12) }
            if memory { W95Memory().frame(width: 262 + W95.grow * 12) }
        }
        .frame(minHeight: 280 + W95.grow * 9, maxHeight: .infinity)
        HStack(alignment: .top, spacing: 11) { cells }.frame(height: 168 + W95.grow * 8)
    }
    @ViewBuilder private var small: some View {
        W95HomeHeart().frame(height: 280 + W95.grow * 9)
        if storage || memory {
            HStack(alignment: .top, spacing: 11) { if storage { W95Storage() }; if memory { W95Memory() } }.frame(height: 290 + W95.grow * 9)
        }
        if store.shown("home.day") { HStack(alignment: .top, spacing: 11) { W95ScreenTime(); W95HeartDay() }.frame(height: 168 + W95.grow * 8) }
        if store.shown("home.downloads") || store.shown("home.recent") { HStack(alignment: .top, spacing: 11) { files }.frame(height: 168 + W95.grow * 8) }
    }
    @ViewBuilder private var cells: some View {
        if store.shown("home.day") { W95ScreenTime(); W95HeartDay() }
        files
    }
    @ViewBuilder private var files: some View {
        if store.shown("home.downloads") { W95Downloads() }
        if store.shown("home.recent") { W95Recent() }
    }
}

/// Select, then act: the buttons beside the list are for the line that's chosen, and the first one already is.
private struct W95Needs: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var picked: String?
    private let cols = [W95Col(title: "What"), W95Col(title: "Why")]
    var body: some View {
        let l = needs.list, now = l.first { $0.id == picked } ?? l.first
        W95Group("What needs you now") {
            HStack(alignment: .top, spacing: 9) {
                W95Well {
                    VStack(spacing: 0) {
                        W95Heads(cols: cols)
                        ForEach(l.prefix(4)) { n in
                            W95Line(cols, icon: AnyView(W95Pix(n.icon == "ai" ? "w95.terminal" : n.icon)), name: n.title, on: n.id == now?.id, words: [n.text])
                                .onTapGesture(count: 2) { needs.act(n, model, monitor) }.onTapGesture { picked = n.id }.help(n.text)
                                .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { needs.act(n, model, monitor) }
                        }
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: max(52 + W95.grow * 2, 24 + W95.grow + CGFloat(min(l.count, 4)) * (17 + W95.grow)))
                if let now {
                    VStack(spacing: 6) {
                        if !now.button.isEmpty { Button { needs.act(now, model, monitor) } label: { Text(now.button == "Review" ? "Review…" : now.button).frame(minWidth: 84) }.buttonStyle(.main) }
                        WinPop(what: .alerts) { _, flip in AnyView(Button(action: flip) { Text("All Alerts").frame(minWidth: 84) }.buttonStyle(.normal)) }
                    }
                    .fixedSize()
                }
            }
        }
    }
}

private struct W95HomeHeart: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var heat = HeatProbe.shared
    var body: some View {
        let cpu = Readings.processor(monitor), hot = Readings.heat(monitor, heat.celsius), bat = Readings.battery(monitor)
        W95Group("Heart") {
            VStack(alignment: .leading, spacing: 3) {
                Button { model.route = .heart } label: { W95Scope(place: .home).contentShape(Rectangle()) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
                    .frame(minHeight: 110, maxHeight: .infinity).padding(.bottom, 2)
                HStack(spacing: 3) {
                    W95Cell(w95Bold("\(Int(monitor.bpm.rounded())) bpm")).frame(width: 66 + W95.grow * 5)
                    W95Cell(w95Bold(Beats.word(monitor.bpm) + ".", monitor.bpm < 100 ? "Nothing is working hard." : monitor.heart?.diagnosis ?? ""))
                }
                HStack(spacing: 3) {
                    W95Cell("Processor \(cpu.amount)").frame(width: 100 + W95.grow * 6)
                    W95Cell("Heat \(hot.amount)").frame(width: 84 + W95.grow * 5)
                    if let bat { W95Cell("Battery \(bat.amount), \(bat.who.lowercasedFirst)") }
                }
                HStack {
                    Text("On for \(Clock.upFor)").font(W95.font()).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("Open Heart") { model.route = .heart }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct W95Fact: View {
    let name: String, value: String
    var key: Color? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let key { Rectangle().fill(key).overlay { Rectangle().strokeBorder(Color.black, lineWidth: 1) }.frame(width: 13, height: 13) }
            Text(name)
            Spacer(minLength: 6)
            Text(value).font(W95.font(bold: key != nil))
        }
        .font(W95.font()).foregroundStyle(Color.black).lineLimit(1).frame(height: 18 + W95.grow)
    }
}

private struct W95Storage: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let total = monitor.snap.diskTotal, free = monitor.snap.diskFree, part = Double(free) / Double(max(total, 1))
        W95Group("Storage") {
            VStack(spacing: 0) {
                WinPie(parts: [.init(part: part, color: W95.pink, side: W95.purple), .init(part: 1 - part, color: W95.blue, side: W95.navy)], ink: .black, deep: 24, from: -2 * .pi * part)
                    .equatable().frame(maxWidth: 200).frame(minHeight: 90, idealHeight: 118, maxHeight: 132).padding(.bottom, 8)
                W95Fact(name: "Used", value: Fmt.gb(total - free), key: W95.blue)
                W95Fact(name: "Free", value: Fmt.gb(free), key: W95.pink)
                W95Etch().padding(.vertical, 5)
                W95Fact(name: "In all", value: Fmt.gb(total))
                if let f = home.freeable { W95Fact(name: "Could be freed", value: Fmt.gb(f, 1)) }
                Spacer(minLength: 4)
                HStack { Spacer(); Button("Free Up Space") { model.route = .clean } }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct W95Memory: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    private let cols = [W95Col(title: "App"), W95Col(title: "Memory", width: 68, right: true)]
    var body: some View {
        let s = monitor.snap, gb = Int((Double(s.memTotal) / 1_073_741_824).rounded())
        let top = Array(monitor.apps.filter { !$0.isSystem }.sorted { $0.memory > $1.memory }.prefix(4))
        W95Group("Memory") {
            VStack(spacing: 8) {
                W95ChartFrame(chart: W95Chart(points: WinDay.line(monitor.memHistory, 0, 100), fill: W95.blue, edge: W95.navy), scale: ["\(gb)", "\(gb / 2)", "0"], under: ["90 seconds ago", "Now"])
                    .frame(minHeight: 90, maxHeight: .infinity)
                W95Well {
                    VStack(spacing: 0) {
                        W95Heads(cols: cols)
                        ForEach(top) { a in W95Line(cols, icon: AnyView(W95AppPic(app: a)), name: a.name, words: [Fmt.gb(a.memory, 1)]).onTapGesture(count: 2) { model.route = .apps } }
                    }
                }
                HStack {
                    w95Bold("\(Fmt.gb(s.memUsed).replacingOccurrences(of: " GB", with: "")) of \(Fmt.gb(s.memTotal))", "in use").foregroundStyle(Color.black).lineLimit(1)
                    Spacer(minLength: 8)
                    Button("See Apps") { model.route = .apps }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct W95ScreenTime: View {
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let d = home.day, most = max(d.top.map(\.secs).max() ?? 1, 1)
        W95Group("Screen time, last 24 hours") {
            VStack(alignment: .leading, spacing: 0) {
                if d.total >= 60 { w95Bold(Fmt.hours(d.total), "in all").padding(.bottom, 4) } else { Text("It shows up here as you use this Mac.").fixedSize(horizontal: false, vertical: true) }
                ForEach(d.top.prefix(4)) { a in
                    HStack(spacing: 6) {
                        Text(a.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        GeometryReader { g in W95.navy.frame(width: max(1, (g.size.width - 2) * CGFloat(a.secs / most))).padding(1) }.frame(width: 72, height: 12).background { W95Bevel(.status, fill: .white) }
                        Text(Fmt.hours(a.secs)).fixedSize().frame(width: 46 + W95.grow * 3, alignment: .trailing)
                    }
                    .frame(height: 26 + W95.grow)
                }
                Spacer(minLength: 0)
            }
            .font(W95.font()).foregroundStyle(Color.black)
        }
        .frame(maxHeight: .infinity)
    }
}

private struct W95DayChart: View {
    let day: HomeModel.Day
    var under: [String]
    var body: some View { W95ChartFrame(chart: W95Chart(points: WinDay.beats(day, 40, 120), fill: W95.green, edge: W95.deepGreen), scale: ["120", "80", "40"], under: under) }
}

private struct W95HeartDay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let d = home.day
        W95Group("Heart, last 24 hours") {
            VStack(spacing: 4) {
                Button { model.route = .tool(.history) } label: { W95DayChart(day: d, under: [hour(d.from), hour(d.from.addingTimeInterval(43_200)), "Now"]).contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Health History")
                W95Etch()
                HStack(spacing: 4) {
                    w95Bold("", "Average") + w95Bold(d.beats.isEmpty ? " –" : " \(Int(d.average.rounded()))")
                    Spacer(minLength: 4)
                    w95Bold("", "Highest") + w95Bold(d.beats.isEmpty ? " –" : " \(Int(d.peak.rounded()))") + w95Bold("", d.peakAt.map { "at " + Clock.time($0) } ?? "")
                }
                .lineLimit(1).minimumScaleFactor(0.9).foregroundStyle(Color.black)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct W95ShortList: View {
    let items: [(name: String, url: URL, note: String)]
    let open: (URL) -> Void
    private let cols = [W95Col(title: ""), W95Col(title: "", width: 72 + W95.grow * 5, right: true)]
    var body: some View {
        W95Well {
            VStack(spacing: 0) {
                ForEach(items.indices, id: \.self) { i in
                    W95Line(cols, icon: AnyView(W95Pix(FileWords.icon(items[i].url.pathExtension))), name: items[i].name, words: [items[i].note])
                        .onTapGesture(count: 2) { open(items[i].url) }.help("\(items[i].name). Double-click to open it.")
                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { open(items[i].url) }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 72 + W95.grow * 4)
    }
}

private struct W95Downloads: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var old = WinOld.shared
    var body: some View {
        W95Group("Downloads") {
            VStack(alignment: .leading, spacing: 6) {
                Group { if home.old.count > 0 { w95Bold(Fmt.gb(home.old.bytes, 1), "unopened in 90 days") } else { Text("Nothing old is in there.").font(W95.font()) } }.foregroundStyle(Color.black).lineLimit(1)
                W95ShortList(items: old.list.map { ($0.name, $0.url, Fmt.gb($0.size, 1)) }) { _ in model.route = .tidy }
                Spacer(minLength: 0)
                HStack { Spacer(); Button("Tidy Downloads") { model.route = .tidy } }
            }
        }
        .frame(maxHeight: .infinity)
    }
}
private struct W95Recent: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        W95Group("Recent files") {
            VStack(alignment: .leading, spacing: 6) {
                Text(home.recent.isEmpty ? "Files you change show up here." : "Newest first").font(W95.font()).foregroundStyle(Color.black).lineLimit(1)
                W95ShortList(items: home.recent.map { ($0.name, $0.url, Clock.short($0.modified)) }) { NSWorkspace.shared.open($0) }
                Spacer(minLength: 0)
                HStack { Spacer(); Button("Open Files") { model.route = .files } }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Heart

struct W95HeartPage: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @Environment(\.narrow) private var narrow
    @State private var part = "processor"
    @State private var detail: VitalID?

    private var cols: [W95Col] {
        [W95Col(title: "Part", width: 104 + W95.grow * 5), W95Col(title: "Level", width: 148), W95Col(title: "Now", width: 176 + W95.grow * 8), W95Col(title: "What is behind it")]
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    W95Title(icon: "heart", title: "Heart", under: "One heartbeat for the whole computer: processor, memory, heat, disk, and battery together. Lower is calmer.")
                    W95Group("Right now") {
                        VStack(spacing: 4) {
                            W95Scope(place: .heart, grid: 16).frame(minHeight: 130, maxHeight: .infinity)
                            HStack(spacing: 3) {
                                W95Cell(w95Bold("\(Int(monitor.bpm.rounded())) bpm")).frame(width: 76 + W95.grow * 5)
                                W95Cell(w95Bold(Beats.word(monitor.bpm) + ".", monitor.bpm < 100 ? "Nothing here needs you." : monitor.heart?.diagnosis ?? ""))
                                W95Cell("Health \(monitor.heart?.health ?? 100) of 100").frame(width: 122 + W95.grow * 8)
                                if !narrow { W95Cell("On for \(Clock.upFor)").frame(width: 150 + W95.grow * 12) }
                            }
                        }
                    }
                    .frame(minHeight: 190, maxHeight: .infinity)
                    Text("What is driving it:").font(W95.font()).padding(.top, 2)
                    list
                    if narrow {
                        behind.frame(height: 186 + W95.grow * 9)
                        HStack(alignment: .top, spacing: 11) { minute; day }.frame(height: 178 + W95.grow * 8)
                    } else {
                        HStack(alignment: .top, spacing: 11) { behind.frame(minWidth: 330); minute; day }.frame(height: 186 + W95.grow * 9)
                    }
                    if let h = monitor.heart { SuggestionsCard(reading: h) }
                }
                .foregroundStyle(Color.black).padding(12).frame(minHeight: geo.size.height, alignment: .top)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }

    private var list: some View {
        W95Well {
            VStack(spacing: 0) {
                W95Heads(cols: cols)
                ForEach(Readings.heart(monitor, home, heat.celsius)) { r in
                    W95Line(cols, icon: AnyView(W95Pix(W95ReadingRow.icon(r.id))), name: r.name, on: r.id == part, height: 19,
                            rest: [AnyView(W95Blocks(value: r.value, mark: r.mark).frame(width: 134)), AnyView(Text(W95ReadingRow.now(r)).lineLimit(1)), AnyView(Text(r.who).lineLimit(1))])
                        .onTapGesture(count: 2) { detail = Readings.detail(r.id) }.onTapGesture { part = r.id }
                        .help("Double-click for more. The red line is where Triage will speak up.")
                        .accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { detail = Readings.detail(r.id) }
                }
            }
        }
    }
    private var behind: some View {
        let name = Readings.heart(monitor, home, heat.celsius).first { $0.id == part }?.name ?? "it"
        return W95Behind(title: "Behind " + name, byMemory: part == "memory")
    }
    private var minute: some View {
        let past = monitor.bpmHistory
        return W95Group("Last 90 seconds") {
            VStack(spacing: 5) {
                W95ChartFrame(chart: W95Chart(points: WinDay.line(past, 40, 120), fill: W95.green, edge: W95.deepGreen), scale: ["120", "80", "40"], under: ["Then", "Now"])
                HStack(spacing: 2) { Text("Lowest"); Text(" \(Int((past.min() ?? 0).rounded()))").font(W95.font(bold: true)); Spacer(minLength: 4); Text("Highest"); Text(" \(Int((past.max() ?? 0).rounded()))").font(W95.font(bold: true)) }
                    .font(W95.font()).lineLimit(1).frame(height: 23 + W95.grow)
            }
        }
        .frame(maxHeight: .infinity)
    }
    private var day: some View {
        W95Group("Last 24 hours") {
            VStack(spacing: 5) {
                W95DayChart(day: home.day, under: [hour(home.day.from), "Now"])
                HStack(spacing: 2) { Text("Average").font(W95.font()); Text(home.day.beats.isEmpty ? " –" : " \(Int(home.day.average.rounded()))").font(W95.font(bold: true)); Spacer(minLength: 4); Button("History") { model.route = .tool(.history) } }.lineLimit(1)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// The five apps behind it. Choose one, and the button is for that one.
private struct W95Behind: View {
    let title: String, byMemory: Bool
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @State private var picked: String?
    private let cols = [W95Col(title: "App"), W95Col(title: "Processor", width: 72, right: true), W95Col(title: "Memory", width: 72, right: true)]
    private var five: [AppUsage] {
        let l = monitor.apps.filter { !$0.isSystem }, by = byMemory
        return Array(l.sorted { a, b in by || a.cpu == b.cpu ? a.memory > b.memory : a.cpu > b.cpu }.prefix(5))
    }
    var body: some View {
        let l = five, now = l.first { $0.id == picked } ?? l.first
        W95Group(title) {
            VStack(spacing: 7) {
                W95Well {
                    VStack(spacing: 0) {
                        W95Heads(cols: cols)
                        ForEach(l) { a in W95Line(cols, icon: AnyView(W95AppPic(app: a)), name: a.name, on: a.id == now?.id, words: ["\(Int(a.cpu.rounded()))%", Fmt.gb(a.memory, 1)]).onTapGesture { picked = a.id } }
                        Spacer(minLength: 0)
                    }
                }
                HStack(spacing: 6) {
                    Text("Quitting asks the app to save first.").font(W95.font()).lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Quit App") { if let a = now { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") } }.disabled(!(now?.canQuit ?? false))
                    Button("See All Apps") { model.route = .apps }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Apps

struct W95AppsPage: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @Environment(\.narrow) private var narrow
    @State private var key = "memory"
    @State private var up = false
    @State private var picked: String?
    @State private var filter = ""
    @State private var confirm: AppUsage?

    private var cols: [W95Col] {
        [W95Col(title: "App", key: "name"), W95Col(title: "Processor", width: 84, right: true, key: "cpu"), W95Col(title: "Memory", width: 84, right: true, key: "memory")]
            + (narrow ? [] : [W95Col(title: "Last 90 seconds", width: 112), W95Col(title: "Kind", width: 130)])
    }
    private var list: [AppUsage] {
        let l = monitor.apps.filter { a in filter.isEmpty || TextFilter.matches(a.name, filter) || a.processes.contains { TextFilter.matches($0.name, filter) } }
        let s: [AppUsage]
        switch key {
        case "name": s = l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "cpu": s = l.sorted { $0.cpu == $1.cpu ? $0.memory < $1.memory : $0.cpu < $1.cpu }
        default: s = l.sorted { $0.memory < $1.memory }
        }
        return up ? s : s.reversed()
    }
    private static func kind(_ a: AppUsage) -> String { a.isSystem ? "macOS" : a.bundlePath != nil ? "App" : "Tool or service" }

    var body: some View {
        let l = list, now = l.first { $0.id == picked } ?? l.first
        VStack(alignment: .leading, spacing: 9) {
            W95Title(icon: "apps", title: "Apps", under: "What is open now, and what it is using. Click a heading to sort by it.")
            W95Well {
                VStack(spacing: 0) {
                    W95Heads(cols: cols, sort: (key: key, up: up)) { k in if key == k { up.toggle() } else { key = k; up = k == "name" } }
                    ScrollView {
                        LazyVStack(spacing: 0) { ForEach(l) { a in row(a, on: a.id == now?.id) } }
                    }
                }
            }
            HStack(spacing: 6) {
                Text("Name contains:").font(W95.font())
                TextField("Name contains", text: $filter, prompt: Text("")).fieldLook().frame(width: 150)
                if let now {
                    Text("\(now.name): \(now.processes.count) process\(now.processes.count == 1 ? "" : "es"), \(Int(now.cpu.rounded()))% of the processor, and \(Fmt.gb(now.memory, 1)) of memory.").font(W95.font()).lineLimit(2).padding(.leading, 10)
                }
                Spacer(minLength: 8)
                Button("See Files") { if let p = now?.bundlePath { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) } }.disabled(now?.bundlePath == nil)
                Button("Quit App") { if let now { quit(now) } }.buttonStyle(.main).disabled(!(now?.canQuit ?? false))
            }
        }
        .foregroundStyle(Color.black).padding(12)
        .onAppear { SystemMonitor.liveApps = true }
        .onDisappear { SystemMonitor.liveApps = false }
        .question($confirm) { a in
            Question(title: "Quit \(a.name)?", text: "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(a) }])
        }
    }
    private func row(_ a: AppUsage, on: Bool) -> some View {
        var rest: [AnyView] = [AnyView(Text("\(Int(a.cpu.rounded()))%")), AnyView(Text(Fmt.gb(a.memory, 1)))]
        if !narrow { rest += [AnyView(W95Trend(values: a.history).equatable()), AnyView(Text(Self.kind(a)))] }
        return W95Line(cols, icon: AnyView(W95AppPic(app: a)), name: a.name, on: on, height: 18, rest: rest)
            .onTapGesture { picked = a.id }
            .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { picked = a.id }
            .help(a.processes.prefix(8).map { "\($0.name), \(Fmt.pct($0.cpu))" }.joined(separator: "\n"))
            .contextMenu {
                if let p = a.bundlePath {
                    Button("Bring to Front") { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == p }?.activate() }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
                }
                Button("Copy Name") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(a.name, forType: .string) }
                if a.canQuit { Button("Quit \(a.name)") { quit(a) } }
            }
    }
    private func quit(_ a: AppUsage) { if a.bundlePath == nil { confirm = a } else { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") } }
}

// MARK: - Files

struct W95FilesPage: View {
    @EnvironmentObject var model: AppModel
    private var look: WinFiles.Look {
        WinFiles.Look(order: [.name, .size, .kind, .date], height: 17 + W95.grow, headHeight: 18 + W95.grow, words: W95.font(), ink2: .black, icon: 18, date: 126 + W95.grow * 8,
                      head: { t, on, up, right in AnyView(W95Head(title: t, sorted: on, up: up, right: right)) },
                      row: { c, _, _ in AnyView(c.foregroundStyle(Color.black)) })
    }
    var body: some View {
        WinFilesPage(look: look, rule: W95.shadow) {
            VStack(spacing: 0) { W95Etch(); W95Narrow(pane: model.active) }.background { W95.face }
        }
        .background { Color.white }
    }
}

/// What narrows the list, under it.
private struct W95Narrow: View {
    @ObservedObject var pane: Pane
    var body: some View {
        HStack(spacing: 6) {
            Text("Name contains:").lineLimit(1).fixedSize()
            TextField("Name contains", text: $pane.filterText, prompt: Text("")).fieldLook().frame(minWidth: 70, maxWidth: 170)
            Text("Type:").padding(.leading, 6)
            W95Drop(all: "All files", options: pane.kindOptions, picked: $pane.filterKinds)
            Text("Modified:").padding(.leading, 6)
            W95Drop(all: "Any time", options: pane.dateOptions, picked: $pane.filterDates)
            Spacer(minLength: 0)
        }
        .font(W95.font()).foregroundStyle(Color.black).padding(.horizontal, 6).padding(.vertical, 5)
    }
}
private struct W95Drop: View {
    let all: String, options: [FilterOption]
    @Binding var picked: Set<String>
    var body: some View {
        Menu {
            Button(all) { picked = [] }
            Divider()
            ForEach(options) { o in Button("\(o.label) (\(o.count))") { picked = [o.id] } }
        } label: {
            HStack(spacing: 4) {
                Text(picked.isEmpty ? all : picked.count == 1 ? options.first { picked.contains($0.id) }?.label ?? all : "\(picked.count) kinds").lineLimit(1)
                Spacer(minLength: 0)
                W95Glyph(.down).drawn().frame(width: 16, height: 17 + W95.grow).background { W95Bevel(.window) }
            }
            .font(W95.font()).foregroundStyle(Color.black).padding(.leading, 5).padding(.trailing, 2).frame(minWidth: 80, maxWidth: 124).frame(height: 21 + W95.grow).background { W95Bevel(.field, fill: .white) }.contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    }
}

// MARK: - Free Up Space: a square for every gigabyte

struct W95DiskMap: View {
    let p: DiskParts
    var body: some View {
        W95Group("Macintosh HD, \(Fmt.gb(p.total))") {
            VStack(alignment: .leading, spacing: 7) {
                GeometryReader { g in
                    let across = max(10, Int((g.size.width - 8) / 14)), down = max(1, Int((g.size.height - 27 - W95.grow) / 14)), each = Self.each(p.total, across * down)
                    VStack(alignment: .leading, spacing: 7) {
                        W95Well { W95Squares(total: count(p.total, each), used: count(p.total - p.free, each), ticked: p.ticked > 0 ? max(1, count(p.ticked, each)) : 0, across: across).equatable().padding(.leading, 2).padding(.top, 2) }
                        HStack(spacing: 18) {
                            key(W95.teal, "In use, \(Fmt.gb(p.total - p.free - p.ticked, 1))")
                            key(W95.maroon, "Ticked, \(Fmt.gb(p.ticked, 1))")
                            key(.white, "Free, \(Fmt.gb(p.free, 1))")
                            Spacer(minLength: 0)
                            Text("Each square is \(each) GB.").lineLimit(1)
                        }
                        .font(W95.font()).frame(height: 13 + W95.grow)
                    }
                }
                .frame(height: 142 + W95.grow)
            }
            .foregroundStyle(Color.black)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Macintosh HD. \(Fmt.gb(p.total - p.free - p.ticked, 1)) in use, \(Fmt.gb(p.ticked, 1)) ticked, \(Fmt.gb(p.free, 1)) free.")
        .help("It shows amounts, not places: a disk doesn't say where a file lies.")
    }
    private func count(_ v: Int64, _ each: Int) -> Int { Int((Double(v) / 1e9 / Double(each)).rounded()) }
    private static func each(_ total: Int64, _ room: Int) -> Int {
        var n = 1
        while Double(total) / 1e9 / Double(n) > Double(room), n < 1024 { n *= 2 }
        return n
    }
    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Rectangle().fill(c).overlay { Rectangle().strokeBorder(W95.shadow, lineWidth: 1) }.frame(width: 11, height: 11); Text(t).lineLimit(1) }
    }
}
private struct W95Squares: View, Equatable {
    let total: Int, used: Int, ticked: Int, across: Int
    var body: some View {
        Canvas { g, _ in
            func box(_ i: Int) -> CGRect { CGRect(x: CGFloat(i % across) * 14, y: CGFloat(i / across) * 14, width: 13, height: 13) }
            // what's ticked, spread evenly in small runs through what's in use
            var marks = Set<Int>()
            if ticked > 0, used > ticked {
                let runs = min(6, (ticked + 1) / 2), gap = used / (runs + 1)
                for t in 0..<ticked { marks.insert(min(used - 1, gap * (t % runs + 1) + (t % runs) * 7 % 11 + t / runs)) }
            }
            var full = Path(), hot = Path(), free = Path(), line = Path(), slash = Path()
            for i in 0..<total {
                let b = box(i)
                if marks.contains(i) { hot.addRect(b); slash.move(to: CGPoint(x: b.minX + 3, y: b.minY + 3)); slash.addLine(to: CGPoint(x: b.maxX - 3, y: b.maxY - 3)) }
                else if i < used { full.addRect(b) }
                else { free.addRect(b); line.addRect(b.insetBy(dx: 0.5, dy: 0.5)) }
            }
            g.fill(full, with: .color(W95.teal)); g.fill(hot, with: .color(W95.maroon)); g.fill(free, with: .color(.white))
            g.stroke(line, with: .color(W95.shadow), lineWidth: 1); g.stroke(slash, with: .color(W95.c(0xFFFF00)), lineWidth: 2)
        }
    }
}

// MARK: - The menu bar panel's top

struct W95PanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                W95Pix("appmark")
                Text("Triage - \(Clock.computer)").font(W95.font(bold: true)).foregroundStyle(Color.white).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 3).frame(height: 18 + W95.grow).background { W95.navy }.padding(3)
            VStack(spacing: 3) {
                W95Scope(place: .panel).frame(height: 66)
                HStack(spacing: 3) {
                    W95Cell(w95Bold("\(Int(monitor.bpm.rounded())) bpm")).frame(width: 70 + W95.grow * 5)
                    W95Cell(w95Bold(Beats.word(monitor.bpm) + ".", needs.list.isEmpty ? "Nothing needs you." : Needs.sentence(needs.list.count)))
                }
            }
            .padding(.horizontal, 12)
        }
        .contentShape(Rectangle()).padding(.top, -16)
    }
}
