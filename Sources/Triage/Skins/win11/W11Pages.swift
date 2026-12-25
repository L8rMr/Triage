import SwiftUI
import AppKit

// MARK: - Home

struct W11Home: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @Environment(\.narrow) private var narrow

    private var under: String { let n = needs.list.count; return n == 0 ? Needs.sentence(0) : "\(Clock.computer) is on. \(Needs.sentence(n))" }

    var body: some View {
        let side: CGFloat = narrow ? 24 : 32
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                W11Title(title: Clock.greeting, under: under, trailing: AnyView(actions))
                ForEach(needs.list.prefix(3)) { n in need(n) }
                if HomeNotices.any { HomeNotices() }
                if store.shown("home.vitals") { W11Vitals() }
                Text("At a glance").font(W11.font(14, bold: true)).foregroundStyle(Theme.ink).padding(.top, 6).padding(.bottom, -4).accessibilityAddTraits(.isHeader)
                if narrow { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2), spacing: 12) { cards } }
                else { HStack(alignment: .top, spacing: 12) { cards } }
            }
            .padding(.horizontal, side).padding(.top, 20).padding(.bottom, 24).frame(maxWidth: 1120 + side * 2, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onAppear { HomeModel.shared.load(); HeatProbe.shared.start() }
        .onDisappear { HeatProbe.shared.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { HomeModel.shared.load() } } }
    }

    private var actions: some View {
        HStack(spacing: 4) {
            Text(Clock.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(W11.font()).foregroundStyle(Theme.ink2).lineLimit(1).fixedSize().padding(.trailing, 6)
            WinPop(what: .speed) { up, flip in AnyView(W11Icon(icon: "speedup", symbol: "speedometer", words: narrow ? nil : "Speed up", on: up, side: 36, tall: 32, help: "Speed Up", run: flip)) }
            WinPop(what: .volume) { up, flip in AnyView(W11Icon(icon: "volume", symbol: "speaker.wave.2", words: narrow ? nil : "Volume", on: up, side: 36, tall: 32, help: "Volume", run: flip)) }
            W11Icon(icon: "sleep", symbol: "moon.zzz", words: narrow ? nil : "Sleep", side: 36, tall: 32, help: "Sleep") { QuickAction.sleep() }
        }
    }
    private func need(_ n: Need) -> some View {
        HStack(spacing: 14) {
            Icon(kit: n.icon, n.symbol, size: 16).foregroundStyle(n.hot ? Theme.hot : Theme.accent)
            (Text(W11Say.dot(n.title)).font(W11.font(14, bold: true)) + Text("  " + n.text).font(W11.font())).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 7).frame(minHeight: 48).background { W11Card(fill: W11.infoBg) }
    }

    @ViewBuilder private var cards: some View {
        if store.shown("home.day") { W11ScreenTime(); W11HeartDay() }
        if store.shown("home.downloads") { W11Downloads() }
        if store.shown("home.recent") { W11Recent() }
    }
}

/// Pick a reading at the left, see its graph at the right.
private struct W11Vitals: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var seen = "heart"
    @State private var detail: VitalID?
    @Environment(\.narrow) private var narrow

    private var readings: [Reading] { [Readings.storage(monitor, home), Readings.memory(monitor), Readings.processor(monitor), Readings.battery(monitor)].compactMap { $0 } }
    private func under(_ r: Reading) -> String {
        switch r.id {
        case "memory": return r.short + " used"
        case "processor": return r.amount + " busy" + (heat.celsius.map { ", \(Int($0.rounded())) °C" } ?? "")
        case "battery": return r.amount + ", " + r.who.lowercasedFirst
        default: return r.amount + " " + r.rest
        }
    }

    var body: some View {
        let l = readings, now = l.first { $0.id == seen }
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                pick("heart", "Heart", Beats.word(monitor.bpm), W11.beat(monitor.bpm), AnyView(Icon(kit: "heart", "heart", size: 20).foregroundStyle(W11.beat(monitor.bpm))))
                ForEach(l) { r in pick(r.id, r.name, under(r), W11.hue(r.id), AnyView(W11Trend(values: W11Say.past(r, monitor), color: W11.hue(r.id)).equatable())) }
                Spacer(minLength: 0)
            }
            .padding(4).frame(width: (narrow ? 226 : 248) * (1 + (Face.scale - 1) * 0.6))
            W11.line.frame(width: 1)
            right(now).padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 14)
        }
        .frame(minHeight: 296).background { W11Card() }
        .vitalDetail($detail, monitor: monitor, model: model)
    }

    private func pick(_ id: String, _ name: String, _ under: String, _ c: Color, _ picture: AnyView) -> some View {
        Button { seen = id } label: {
            WinHover { hover in
                HStack(spacing: 12) {
                    picture.frame(width: 60, height: 36).background(W11.plot).clipShape(RoundedRectangle(cornerRadius: 2)).overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(c, lineWidth: 1) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(W11.font()).foregroundStyle(Theme.ink)
                        Text(under).font(W11.font(12)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(minHeight: 56).background { W11RowBack(on: seen == id, hover: hover) }.contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain).accessibilityAddTraits(seen == id ? .isSelected : [])
    }

    private func right(_ r: Reading?) -> some View {
        let calm = monitor.bpm < 99.5, c = r.map { W11.hue($0.id) } ?? W11.beat(monitor.bpm)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(r?.name ?? "Heart").font(W11.font(14, bold: true)).foregroundStyle(Theme.ink)
                    Text(r.map { W11Say.dot($0.who) } ?? "One heartbeat for your whole Mac. \(calm ? "Nothing is raising it." : monitor.heart?.diagnosis ?? "")").font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(r?.short ?? "\(Int(monitor.bpm.rounded())) bpm").font(W11.font(28, bold: true)).monospacedDigit().foregroundStyle(Theme.ink).lineLimit(1).fixedSize()
            }
            .padding(.bottom, 10)
            Button { open(r) } label: {
                Group {
                    if let r { W11Plot(color: c) { W11Trend(values: W11Say.past(r, monitor), color: c, line: 1.5).equatable() } }
                    else { W11Plot(color: c) { PulseLine(bpm: monitor.bpm, color: c, place: .home) } }
                }
                .frame(minHeight: 148).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(r == nil ? "Open Heart" : "Last 90 seconds. The top is 100%.")
            HStack(alignment: .bottom, spacing: 8) {
                figure("Processor", "\(Int(monitor.snap.cpu.rounded()))%")
                figure("Memory", "\(Int((monitor.snap.memFraction * 100).rounded()))%")
                if let h = heat.celsius { figure("Heat", "\(Int(h.rounded())) °C") }
                figure("Disk", "\(Int((monitor.snap.diskUsedFraction * 100).rounded()))% full")
                if let b = monitor.snap.battery, !narrow { figure("Battery", "\(Int(b.percent.rounded()))%") }
                Button(r == nil ? "Open Heart" : r?.id == "storage" ? "Free Up Space" : r?.id == "battery" ? "See battery" : "Open Apps") { open(r) }.fixedSize()
            }
            .padding(.top, 14)
        }
    }
    private func figure(_ n: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(n).font(W11.font(12)).foregroundStyle(Theme.ink2)
            Text(v).font(W11.font(narrow ? 14 : 18)).monospacedDigit().foregroundStyle(Theme.ink).fixedSize()
        }
        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func open(_ r: Reading?) {
        switch r?.id {
        case nil: model.route = .heart
        case "storage": model.route = .clean
        case "battery": detail = Readings.detail("battery")
        default: model.route = .apps
        }
    }
}

private struct W11Glance<C: View>: View {
    let icon: String, title: String, open: () -> Void
    @ViewBuilder let content: C
    @State private var hover = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: open) {
                HStack(spacing: 8) { Icon(kit: icon, "circle", size: 16); Text(title).font(W11.font()).lineLimit(1).minimumScaleFactor(0.85).underline(hover) }.foregroundStyle(Theme.ink).contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { hover = $0 }
            content
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading).background { W11Card() }
    }
}
private struct W11ScreenTime: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let d = home.day, most = max(d.top.map(\.secs).max() ?? 1, 1)
        W11Glance(icon: "forgotten", title: "Screen time, last 24 hours", open: { model.route = .tool(.history) }) {
            Text(d.total >= 60 ? Fmt.hours(d.total) : "Starting now").font(W11.font(20, bold: true)).foregroundStyle(Theme.ink)
            VStack(spacing: 6) {
                ForEach(d.top.prefix(4)) { a in
                    HStack(spacing: 8) {
                        Text(a.name).foregroundStyle(Theme.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(W11.track); Capsule().fill(Theme.accent).frame(width: max(3, g.size.width * CGFloat(a.secs / most))) } }.frame(width: 48, height: 3)
                        Text(Fmt.hours(a.secs)).foregroundStyle(Theme.ink2).monospacedDigit().fixedSize().frame(width: 46 * Face.scale, alignment: .trailing)
                    }
                    .font(W11.font(12)).frame(height: 16 * Face.scale)
                }
            }
        }
    }
}
private struct W11HeartDay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    /// A point for every few minutes.
    private var points: [Double] { let l = home.day.beats, n = max(1, l.count / 90); return stride(from: 0, to: l.count, by: n).map { min(max((l[$0].bpm - 30) / 90, 0), 1) } }
    var body: some View {
        let d = home.day
        W11Glance(icon: "heart", title: "Heart, last 24 hours", open: { model.route = .tool(.history) }) {
            (Text("\(Int(d.average.rounded())) bpm ").font(W11.font(20, bold: true)).foregroundStyle(Theme.ink) + Text("on average").font(W11.font(12)).foregroundStyle(Theme.ink2)).lineLimit(1)
            W11Trend(values: points, color: W11.heart).equatable().frame(height: 50)
            VStack(alignment: .leading, spacing: 0) {
                HStack { Text(d.from.formatted(date: .omitted, time: .shortened)); Spacer(); Text("Now") }
                if let at = d.peakAt { Text("Highest: \(Int(d.peak.rounded())) at \(at.formatted(date: .omitted, time: .shortened))") }
            }
            .font(W11.font(12)).foregroundStyle(Theme.ink2)
        }
    }
}
private struct W11Downloads: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let n = home.old.count
        W11Glance(icon: "download", title: "Downloads", open: { model.route = .files; model.active.go(Places.downloads) }) {
            Text(n > 0 ? Fmt.gb(home.old.bytes, 1) : "All tidy").font(W11.font(20, bold: true)).foregroundStyle(Theme.ink)
            Text(n > 0 ? "\(n) file\(n == 1 ? "" : "s") you haven't opened in 90 days." : "Nothing old is waiting there.").font(W11.font()).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            Button("Tidy Downloads") { model.route = .tidy }.padding(.top, 2)
        }
    }
}
private struct W11Recent: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        W11Glance(icon: "history", title: "Recent files", open: { model.route = .files }) {
            if home.recent.isEmpty { Text("Files you change show up here.").font(W11.font()).foregroundStyle(Theme.ink2) }
            VStack(spacing: 0) {
                ForEach(home.recent) { f in
                    Button { NSWorkspace.shared.open(f.url) } label: {
                        WinHover { hover in
                            HStack(spacing: 10) {
                                Skins.current.fileArt(f, 20)
                                Text(f.name).font(W11.font()).foregroundStyle(Theme.ink).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 6)
                                Text(Clock.short(f.modified)).font(W11.font(12)).foregroundStyle(Theme.ink2).fixedSize()
                            }
                            .frame(height: 30.d).background { if hover { RoundedRectangle(cornerRadius: 4).fill(W11.rowDown).padding(.horizontal, -6) } }.contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain).help(f.name)
                }
            }
        }
    }
}

// MARK: - Heart

struct W11HeartPage: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @Environment(\.narrow) private var narrow
    @State private var open: Set<String> = []
    @State private var detail: VitalID?

    var body: some View {
        let side: CGFloat = narrow ? 24 : 32, c = W11.beat(monitor.bpm)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                W11Title(title: "Heart", under: "One heartbeat for your whole Mac: processor, memory, heat, disk, and battery.", trailing: AnyView(Button { model.route = .tool(.history) } label: { HStack(spacing: 8) { Icon(kit: "history", "clock", size: 16); Text("Health History") } }))
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Beats.word(monitor.bpm)).font(W11.font()).foregroundStyle(monitor.bpm < 99.5 ? Theme.ink : c)
                        Text("\(Int(monitor.bpm.rounded()))").font(W11.font(68, bold: true)).monospacedDigit().foregroundStyle(Theme.ink).fixedSize().frame(height: 72 * Face.scale).padding(.leading, -3)
                        Text("beats a minute").font(W11.font()).foregroundStyle(Theme.ink2)
                        Spacer(minLength: 6)
                        Text("Health \(monitor.heart?.health ?? 100) of 100").font(W11.font(12)).foregroundStyle(Theme.ink2)
                        Text("On for \(Clock.upFor)").font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(1)
                    }
                    .frame(width: 150 * Face.scale, alignment: .leading)
                    W11Plot(color: c) { PulseLine(bpm: monitor.bpm, color: c, place: .heart) }.frame(minHeight: 158 * Face.scale)
                }
                .padding(16).background { W11Card() }.padding(.top, 12)
                Text("What's driving it").font(W11.font(14, bold: true)).foregroundStyle(Theme.ink).padding(.top, 18).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
                VStack(spacing: 4) { ForEach(Readings.heart(monitor, home, heat.celsius)) { r in expander(r) } }
                if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 14) }
            }
            .padding(.horizontal, side).padding(.top, 20).padding(.bottom, 24).frame(maxWidth: 1120 + side * 2, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }

    /// A card that opens in place, with who's behind it and where to go.
    private func expander(_ r: Reading) -> some View {
        let on = open.contains(r.id)
        return VStack(spacing: 0) {
            Button {
                withAnimation(ThemeStore.shared.reduceMotion ? nil : .easeOut(duration: on ? 0.167 : 0.25)) { if on { open.remove(r.id) } else { open.insert(r.id) } }
            } label: {
                HStack(spacing: 16) {
                    Icon(kit: W11Say.icon(r.id), "circle", size: 20)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.name).font(W11.font())
                        Text(W11Say.dot(r.who)).font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    W11Trend(values: W11Say.past(r, monitor), color: W11.hue(r.id)).equatable().frame(width: narrow ? 100 : 140, height: 34)
                    Text(r.short + (r.past.map { ", \($0)" } ?? "")).font(W11.font()).monospacedDigit().foregroundStyle(r.past == nil ? Theme.ink : Theme.warn).lineLimit(1).frame(width: 112 * Face.scale, alignment: .trailing)
                    Image(systemName: on ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.ink2).frame(width: 14)
                }
                .foregroundStyle(Theme.ink).padding(.horizontal, 16).frame(minHeight: 66.d).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityHint(on ? "Closes it" : "Opens it")
            if on { inside(r) }
        }
        .background { W11Card() }
    }
    private func inside(_ r: Reading) -> some View {
        let byMemory = r.id == "memory", apps = r.id == "storage" || r.id == "battery" ? [] : top(byMemory)
        return VStack(spacing: 0) {
            ForEach(apps) { a in
                line {
                    AppIcon(app: a, size: 18); Text(a.name).lineLimit(1); Spacer(minLength: 8)
                    Text(byMemory ? Fmt.gb(a.memory, 1) : "\(Int(a.cpu.rounded()))%").monospacedDigit().foregroundStyle(Theme.ink2)
                    Button("Quit") { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") }.disabled(!a.canQuit)
                }
            }
            line {
                Text(Self.mark(r)).foregroundStyle(Theme.ink2)
                Spacer(minLength: 8)
                Button("More about it") { detail = Readings.detail(r.id) }
                Button(Self.way(r.id)) {
                    model.route = r.id == "storage" ? .clean : r.id == "heat" ? .tool(.sensors) : r.id == "battery" ? .hardware : .apps
                }
            }
        }
    }
    private static func way(_ id: String) -> String {
        switch id { case "storage": return "Free Up Space"; case "heat": return "Temperatures and Fans"; case "battery": return "Hardware"; default: return "Open Apps" }
    }
    private static func mark(_ r: Reading) -> String {
        guard let m = r.mark else { return "" }
        let hot = r.id == "heat", n = Int((m * (hot ? HeatProbe.most : 100)).rounded())
        return "Triage speaks up at \(n)\(hot ? " °C" : "%")."
    }
    private func top(_ byMemory: Bool) -> [AppUsage] { Array(monitor.apps.filter { !$0.isSystem }.sorted { a, b in byMemory ? a.memory > b.memory : a.cpu > b.cpu }.prefix(3)) }
    private func line<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 10) { content() }.font(W11.font()).foregroundStyle(Theme.ink).padding(.leading, 52).padding(.trailing, 14).frame(maxWidth: .infinity, minHeight: 48.d).background(W11.card2).overlay(alignment: .top) { W11.cardLine.frame(height: 1) }
    }
}

// MARK: - Files

struct W11FilesPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var phones = PhoneFiles.shared
    private var look: WinFiles.Look {
        WinFiles.Look(order: [.name, .date, .kind, .size], height: 32.d, headHeight: 34, words: W11.font(), ink2: Theme.ink2, icon: 20, date: 142 * Face.scale, dateName: "Date modified",
                      head: { t, on, up, right in
                          AnyView(HStack(spacing: 6) {
                              if right { Spacer(minLength: 0) }
                              Text(t).lineLimit(1)
                              if on { Image(systemName: up ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .medium)) }
                              if !right { Spacer(minLength: 0) }
                          }
                          .font(W11.font(12)).foregroundStyle(Theme.ink2).padding(.horizontal, 8).frame(maxHeight: .infinity)
                          .overlay(alignment: .bottom) { W11.line.frame(height: 1) }.overlay(alignment: .trailing) { W11.line.frame(width: 1, height: 16) })
                      },
                      row: { c, on, hover in AnyView(c.foregroundStyle(Theme.ink).background { W11RowBack(on: on, hover: hover) }) }, side: 14)
    }
    var body: some View {
        VStack(spacing: 0) {
            if phones.showing == nil { W11FileBar(pane: model.active) }
            WinFilesPage(look: look, rule: W11.line) { W11FileFoot(pane: model.active) }
        }
    }
}
private struct W11FileBar: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var inspector = true
    @AppStorage("groupBy") private var groupBy = GroupBy.none.rawValue
    @Environment(\.narrow) private var narrow
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                W11Icon(icon: "up", symbol: "arrow.up", side: 36, tall: 32, help: "Up to the folder around this (⌘↑)") { pane.goUp() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pane.crumbs, id: \.self) { u in
                            let last = u.path == pane.url.standardizedFileURL.path
                            Button { pane.go(u) } label: { Text(u.path == "/" ? Clock.computer : Places.name(u)).font(W11.font(14, bold: last)).foregroundStyle(last ? Theme.ink : Theme.ink2) }.buttonStyle(.plain)
                            if !last { Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(Theme.ink2).accessibilityHidden(true) }
                        }
                    }
                }
                FilterField(hint: "Filter this folder", text: $pane.filterText, search: true).frame(width: narrow ? 180 : 228)
            }
            .padding(.leading, 12).padding(.trailing, 14).padding(.top, 10).padding(.bottom, 4)
            HStack(spacing: 2) {
                W11Icon(icon: "add", symbol: "plus", words: "New folder", side: 36, tall: 32, help: "New Folder (⇧⌘N)") { model.newFolder() }
                bar
                W11Icon(icon: "preview", symbol: "eye", side: 36, tall: 32, help: "Quick Look (Space)") { model.peek = pane.selection.first }.disabled(pane.selection.isEmpty)
                W11Icon(icon: "trash", symbol: "trash", side: 36, tall: 32, help: "Move to Trash (⌘⌫)") { model.trash(Array(pane.selection)) }.disabled(pane.selection.isEmpty)
                bar
                Menu {
                    Picker("Sort by", selection: Binding(get: { pane.sortKey }, set: { pane.setSort($0, ascending: pane.sortAscending) })) { Text("Name").tag("name"); Text("Type").tag("kind"); Text("Date modified").tag("modified"); Text("Date added").tag("added"); Text("Size").tag("size") }
                    Picker("Order", selection: Binding(get: { pane.sortAscending }, set: { pane.setSort(pane.sortKey, ascending: $0) })) { Text("Smallest or oldest first").tag(true); Text("Biggest or newest first").tag(false) }
                    Picker("Group by", selection: $groupBy) { ForEach(GroupBy.allCases) { Text($0.rawValue).tag($0.rawValue) } }
                } label: { drop("Sort", "filter") }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                Menu {
                    Button("Everything") { pane.filterKinds = [] }
                    Divider()
                    ForEach(pane.kindOptions) { o in Button("\(o.label) (\(o.count))") { pane.filterKinds = [o.id] } }
                    Divider()
                    Toggle("Hidden files", isOn: $pane.showHidden)
                    Button("Open in Terminal") { FileOps.openTerminal(at: pane.url) }
                } label: { drop("View", "list") }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                Spacer(minLength: 6)
                W11Icon(icon: "panes", symbol: "rectangle.split.2x1", words: narrow ? nil : "Two panes", on: model.panes.count > 1, side: 36, tall: 32, help: "Two folders side by side (⌘D)") { model.toggleSplit() }
                W11Icon(icon: "preview", symbol: "sidebar.right", words: narrow ? nil : "Preview", on: inspector, side: 36, tall: 32, help: "Preview, and “Can I delete this?” (⌥⌘I)") { inspector.toggle() }
            }
            .padding(.horizontal, 12).frame(height: 44)
            W11.line.frame(height: 1)
        }
    }
    private var bar: some View { W11.line.frame(width: 1, height: 20).padding(.horizontal, 6) }
    private func drop(_ t: String, _ icon: String) -> some View {
        HStack(spacing: 8) { Icon(kit: icon, "circle", size: 16); Text(t).font(W11.font()); Image(systemName: "chevron.down").font(.system(size: 8, weight: .medium)).foregroundStyle(Theme.ink2) }.foregroundStyle(Theme.ink).padding(.horizontal, 10).frame(height: 32).contentShape(Rectangle())
    }
}
private struct W11FileFoot: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        VStack(spacing: 0) {
            W11.line.frame(height: 1)
            HStack(spacing: 10) {
                if let b = model.busy { Text(b) }
                else if let t = undo.toast { Text(t.message).foregroundStyle(Theme.ink).lineLimit(1); if t.undo != nil { Button("Undo") { undo.undoLast() }.buttonStyle(.quiet).controlSize(.small) } }
                else {
                    WinFilesCount(pane: pane) { n, size in AnyView(HStack(spacing: 10) { Text(n); W11.line.frame(width: 1, height: 14); Text(size) }) }
                    W11.line.frame(width: 1, height: 14)
                    Text("\(Fmt.gb(monitor.snap.diskFree)) free")
                }
                Spacer(minLength: 8)
                W11Icon(icon: "list", symbol: "list.bullet", on: !Pro.isUnlocked || mode == "list", side: 30, tall: 24, help: "Details") { mode = "list" }
                W11Icon(icon: "grid", symbol: "square.grid.2x2", on: Pro.isUnlocked && mode == "grid", side: 30, tall: 24, help: "Large icons") { if Pro.allow("Icon view") { mode = "grid" } }
            }
            .font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(1).padding(.leading, 18).padding(.trailing, 12).frame(height: 32)
        }
    }
}

// MARK: - Free Up Space: the bar

struct W11Disk: View {
    let p: SpaceParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        let used = max(0, p.total - p.free - p.ticked - p.untouched), all = Double(max(p.total, 1))
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(Fmt.gb(p.free)) free of \(Fmt.gb(p.total))").font(W11.font(14, bold: true)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Button("See what's using it") { model.route = .tool(.diskmap) }.buttonStyle(.quiet)
            }
            GeometryReader { g in
                HStack(spacing: 1) {
                    W11.hue("processor").frame(width: g.size.width * Double(used) / all)
                    Theme.button.frame(width: p.ticked > 0 ? max(4, g.size.width * Double(p.ticked) / all) : 0)
                    W11.hue("storage").frame(width: p.untouched > 0 ? max(4, g.size.width * Double(p.untouched) / all) : 0)
                    W11.track
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 8)
            HStack(spacing: 20) {
                key(W11.hue("processor"), "Staying, \(Fmt.gb(used, 1))"); key(Theme.button, "Ticked, \(Fmt.gb(p.ticked, 1))"); key(W11.hue("storage"), "Could also go, \(Fmt.gb(p.untouched, 1))"); key(W11.track, "Free, \(Fmt.gb(p.free, 1))")
            }
        }
        .padding(16).background { W11Card() }
    }
    private func key(_ c: Color, _ t: String) -> some View { HStack(spacing: 6) { RoundedRectangle(cornerRadius: 1).fill(c).frame(width: 8, height: 8); Text(t).font(W11.font(12)).foregroundStyle(Theme.ink2).lineLimit(1) } }
}

// MARK: - The menu bar panel's top

struct W11PanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Clock.computer).font(W11.font(14, bold: true)).foregroundStyle(Theme.ink)
                    Text(needs.list.isEmpty ? "\(Beats.word(monitor.bpm))\(monitor.bpm < 99.5 ? ", and doing well" : "")" : "\(Beats.word(monitor.bpm)). \(Needs.sentence(needs.list.count))").font(W11.font(12)).foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 8)
                Text("\(Int(monitor.bpm.rounded())) bpm").font(W11.font(20, bold: true)).monospacedDigit().foregroundStyle(Theme.ink)
            }
            .lineLimit(1).padding(.horizontal, 16)
            PulseLine(bpm: monitor.bpm, color: W11.beat(monitor.bpm), place: .panel).frame(height: 50)
        }
        .padding(.top, 14)
    }
}
