import SwiftUI
import AppKit

// MARK: - Home: what would you like to do?

struct XPHome: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @Environment(\.narrow) private var narrow
    @State private var detail: VitalID?

    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .topLeading), count: narrow ? 2 : 4) }
    private var under: String {
        let n = needs.list.count, day = Clock.now.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return n == 0 ? "\(day). \(Needs.sentence(0))" : "\(day). \(Clock.computer) is on. \(Needs.sentence(n))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                XPTitle(title: "\(Clock.greeting). What would you like to do?", note: under)
                ForEach(needs.list.prefix(3)) { n in need(n).padding(.top, 12) }
                if HomeNotices.any { HomeNotices().padding(.top, 12) }
                XPHead("How \(Clock.computer) is doing").padding(.top, 14).padding(.bottom, 8)
                if narrow {
                    screen.frame(height: 152)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) { ForEach(readings) { fact($0) } }.padding(.top, 12)
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        screen.frame(height: 140 + XP.grow * 4).frame(maxWidth: .infinity)
                        LazyVGrid(columns: Array(columns.prefix(2)), alignment: .leading, spacing: 12) { ForEach(readings) { fact($0) } }.frame(maxWidth: .infinity)
                    }
                }
                if store.shown("home.tasks") {
                    XPHead("Pick a task").padding(.top, 14).padding(.bottom, 4)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 2) { ForEach(tasks, id: \.title) { t in XPJob(t: t) { model.route = t.route } } }
                }
                XPHead("At a glance").padding(.top, 12).padding(.bottom, 8)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) { glances }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 16)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { home.load(); heat.start() }
        .onDisappear { heat.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { home.load() } } }
    }

    private func need(_ n: Need) -> some View {
        HStack(spacing: 14) {
            XPPix(n.icon, 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.title + (n.title.hasSuffix(".") ? "" : ".")).font(XP.font(12, bold: true)).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(XP.font(12)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.black)
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.horizontal, 12).padding(.vertical, 9).background(XP.note).overlay { Rectangle().strokeBorder(XP.noteEdge, lineWidth: 1) }
    }

    private var screen: some View {
        Button { model.route = .heart } label: {
            XPScreen(place: .home, side: 134 + XP.grow * 4) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(monitor.bpm.rounded()))").font(XP.font(42, bold: true)).frame(height: 44 * Face.scale)
                    Text("beats per minute").font(XP.font(12))
                    Text(Beats.word(monitor.bpm)).font(XP.font(12, bold: true))
                    Text("Open Heart").font(XP.font(12)).underline()
                }
                .padding(.trailing, 14).accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain).help("Opens Heart, to show what is driving it")
    }

    private var readings: [Reading] { [Readings.storage(monitor, home), Readings.memory(monitor), Readings.processor(monitor), Readings.battery(monitor)].compactMap { $0 } }
    private func fact(_ r: Reading) -> some View {
        let pct = "\(Int((r.value * 100).rounded()))% is used"
        let note: String = r.id == "processor" ? (heat.celsius.map { "\(Int($0.rounded())) °C, \($0 < 70 ? "cool" : $0 < HeatProbe.warm ? "warm" : "hot")" } ?? "") : r.id == "battery" ? r.who : pct
        let words: Text = r.id == "storage" ? xpBold(r.amount + " free", r.rest.replacingOccurrences(of: "free of", with: "of")) : r.id == "memory" ? xpBold(r.short, "used") : r.id == "processor" ? xpBold(r.amount, "busy") : xpBold(r.amount)
        return Button {
            switch r.id { case "storage": model.route = .clean; case "battery": detail = Readings.detail("battery"); default: model.route = .apps }
        } label: {
            WinHover { hover in
                HStack(alignment: .top, spacing: 9) {
                    XPPix(XPReadingRow.icon(r.id), 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(r.name).font(XP.font(12, bold: true)).foregroundStyle(XP.link).underline(hover)
                        words.lineLimit(1).minimumScaleFactor(0.85)
                        XPBlocks(value: r.value, mark: r.mark, hot: r.past != nil)
                        Text(r.past.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? note).font(XP.font()).foregroundStyle(XP.ink2).lineLimit(1)
                    }
                }
                .foregroundStyle(Color.black).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton)
        .help(r.mark == nil ? r.who : "The thin line is where Triage will speak up.")
    }

    // MARK: Tasks

    struct Job { let icon: String, title: String, text: String, route: Route }
    private var tasks: [Job] {
        [Job(icon: "space", title: "Free Up Space", text: home.freeable.map { "Up to \(Fmt.gb($0, 1)) can go." } ?? "See what can go.", route: .clean),
         Job(icon: "apps", title: "Apps", text: "See what is busy, and quit it.", route: .apps),
         Job(icon: "dupes", title: "Duplicate Finder", text: "The same file, kept twice.", route: .tool(.duplicates)),
         Job(icon: "diskmap", title: "Disk Map", text: "See what is biggest.", route: .tool(.diskmap)),
         Job(icon: "uninstall", title: "App Uninstaller", text: "Remove whole apps.", route: .tool(.uninstaller)),
         Job(icon: "startup", title: "Startup Items", text: "What opens when you log in.", route: .tool(.startup)),
         Job(icon: "browsers", title: "Browser Cleanup", text: "Saved pages and cookies.", route: .tool(.browsers)),
         Job(icon: "tools", title: "All Tools", text: "Everything Triage can do.", route: .utilities)]
    }
    private struct XPJob: View {
        let t: Job, run: () -> Void
        @State private var hover = false
        var body: some View { Button(action: run) { XPTile(icon: t.icon, title: t.title, text: t.text, hover: hover) }.buttonStyle(.plain).onHover { hover = $0 } }
    }

    // MARK: At a glance

    @ViewBuilder private var glances: some View {
        let d = home.day
        if store.shown("home.day") {
            glance("forgotten", "Screen time", .tool(.history)) {
                if d.total >= 60 { xpBold(Fmt.hours(d.total), "in the last 24 hours").fixedSize(horizontal: false, vertical: true) } else { Text("It shows up here as you use this Mac.").fixedSize(horizontal: false, vertical: true) }
                ForEach(d.top.prefix(3)) { a in Text("\(a.name), \(Fmt.hours(a.secs))").foregroundStyle(XP.ink2).lineLimit(1) }
            }
            glance("heart", "Heart, last 24 hours", .tool(.history)) {
                XPTrend(points: WinDay.beats(d, 50, 116)).equatable().frame(height: 34)
                Text(d.beats.count > 2 ? "Average \(Int(d.average.rounded())), highest \(Int(d.peak.rounded()))\(d.peakAt.map { " at " + $0.formatted(date: .omitted, time: .shortened) } ?? "")" : "It fills in as the day goes on.").foregroundStyle(XP.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
        if store.shown("home.downloads") {
            glance("download", "Downloads", .files) {
                if home.old.count > 0 { xpBold(Fmt.gb(home.old.bytes, 1), "in \(home.old.count) file\(home.old.count == 1 ? "" : "s") you have not opened in 90 days").fixedSize(horizontal: false, vertical: true) } else { Text("Nothing old is in there.") }
                XPLink("Tidy Downloads") { model.route = .tidy }
            }
        }
        if store.shown("home.recent") {
            glance("document", "Recent files", .files) {
                if home.recent.isEmpty { Text("Files you change show up here.").foregroundStyle(XP.ink2).fixedSize(horizontal: false, vertical: true) }
                ForEach(home.recent) { f in
                    HStack(spacing: 0) { XPLink(f.name) { NSWorkspace.shared.open(f.url) }; Text(", \(Clock.short(f.modified).lowercasedFirst)").foregroundStyle(XP.ink2).lineLimit(1).fixedSize() }
                }
            }
        }
    }
    private func glance<C: View>(_ icon: String, _ title: String, _ to: Route, @ViewBuilder _ content: () -> C) -> some View {
        HStack(alignment: .top, spacing: 9) {
            XPPix(icon, 32)
            VStack(alignment: .leading, spacing: 2) {
                XPLink(title, font: XP.font(12, bold: true)) { if title == "Downloads" { model.active.go(Places.downloads) }; model.route = to }
                content()
            }
            Spacer(minLength: 0)
        }
        .font(XP.font()).foregroundStyle(Color.black)
    }
}

// MARK: - Heart

struct XPHeartPage: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?

    private var title: String {
        guard let h = monitor.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "\(Clock.computer) is calm. Nothing here needs you." }
        return h.diagnosis
    }
    var body: some View {
        let past = monitor.bpmHistory, lo = Int((past.min() ?? 0).rounded()), hi = Int((past.max() ?? 0).rounded()), side: CGFloat = 170 + XP.grow * 4
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                XPTitle(name: "Heart", title: title, note: "One heartbeat for the whole computer. It beats faster when \(Clock.computer) works harder.")
                VStack(spacing: 0) {
                    XPScreen(place: .heart, side: side) {
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("\(Int(monitor.bpm.rounded()))").font(XP.font(54, bold: true)).frame(height: 56 * Face.scale)
                            Text("beats per minute").font(XP.font(12)); Text(Beats.word(monitor.bpm)).font(XP.font(12, bold: true))
                        }
                        .padding(.trailing, 18).accessibilityHidden(true)
                    }
                    .frame(height: 170)
                    HStack(spacing: 0) {
                        XPTrend(points: WinDay.line(past, 50, 120)).equatable()
                        VStack(alignment: .trailing, spacing: 1) { Text("Last 90 seconds"); Text("\(lo) to \(hi) bpm") }.font(XP.font()).foregroundStyle(XP.words).padding(.trailing, 18).frame(width: side, alignment: .trailing)
                    }
                    .frame(height: 46).background(XP.screen)
                }
                .padding(.top, 12)
                XPHead("What is driving it").padding(.top, 14)
                VStack(spacing: 0) {
                    ForEach(Readings.heart(monitor, home, heat.celsius)) { r in
                        Button { detail = Readings.detail(r.id) } label: { XPReadingRow(r: r).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { detail = Readings.detail(r.id) }
                    }
                }
                if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 14) }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 18)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }
}

// MARK: - Files

struct XPFilesPage: View {
    private var look: WinFiles.Look {
        WinFiles.Look(order: [.name, .size, .kind, .date], height: 18 + XP.grow, headHeight: 20 + XP.grow, words: XP.font(), ink2: .black, icon: 16, date: 132 + XP.grow * 8, dateName: "Date Modified",
                      head: { t, on, up, right in
                          AnyView(HStack(spacing: 6) {
                              if right { Spacer(minLength: 0) }
                              Text(t).lineLimit(1)
                              if on { XPSortArrow(up: up) }
                              if !right { Spacer(minLength: 0) }
                          }
                          .font(XP.font()).foregroundStyle(Color.black).padding(.horizontal, 8).frame(maxHeight: .infinity).background(XP.head)
                          .overlay(alignment: .bottom) { XP.c(0xC7C3AC).frame(height: 1) }
                          .overlay(alignment: .trailing) { HStack(spacing: 0) { XP.c(0xC7C5B2).frame(width: 1); Color.white.frame(width: 1) }.padding(.vertical, 3) })
                      },
                      row: { c, _, _ in AnyView(c.foregroundStyle(Color.black)) }, sorted: XP.c(0xF5F5F0))
    }
    var body: some View { WinFilesPage(look: look, rule: XP.faceLine) { EmptyView() } }
}

// MARK: - Free Up Space: the disk

struct XPDisk: View {
    let p: SpaceParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        let t = Double(max(p.total, 1)), staying = max(0, p.total - p.free - p.ticked - p.untouched)
        HStack(alignment: .center, spacing: 28) {
            WinPie(parts: [part(Double(staying) / t, 0x5C8FEA), part(Double(p.ticked) / t, 0xF6A21E), part(Double(p.untouched) / t, 0xFBE09A), part(Double(p.free) / t, 0xF4F7FC)], ink: XP.c(0x2A4F9A), deep: 14, from: -.pi / 2 - 0.6)
                .equatable().frame(width: 176, height: 104)
            VStack(alignment: .leading, spacing: 5) {
                Text("Macintosh HD").font(XP.font(12, bold: true))
                key(0x5C8FEA, "Staying", staying); key(0xF6A21E, "Ticked to go", p.ticked); key(0xFBE09A, "Could also go", p.untouched); key(0xF4F7FC, "Free now", p.free)
            }
            .frame(width: 210 + XP.grow * 8)
            VStack(alignment: .leading, spacing: 8) {
                (Text("You will have about ").font(XP.font(12)) + Text("\(Fmt.gb(p.free + p.ticked, 1)) free").font(XP.font(12, bold: true)) + Text(" when these are emptied from the Trash.").font(XP.font(12))).fixedSize(horizontal: false, vertical: true)
                XPLink("See what is biggest") { model.route = .tool(.diskmap) }
            }
            Spacer(minLength: 0)
        }
        .font(XP.font()).foregroundStyle(Color.black).padding(.horizontal, 14).padding(.vertical, 10).background(XP.side).overlay { Rectangle().strokeBorder(XP.faceLine, lineWidth: 1) }
    }
    private func part(_ v: Double, _ c: UInt32) -> WinPie.Part {
        func dark(_ s: UInt32) -> UInt32 { UInt32(Double(c >> s & 255) * 0.72) << s }
        return WinPie.Part(part: v, color: XP.c(c), side: XP.c(dark(16) | dark(8) | dark(0)))
    }
    private func key(_ c: UInt32, _ name: String, _ v: Int64) -> some View {
        HStack(spacing: 7) { Rectangle().fill(XP.c(c)).overlay { Rectangle().strokeBorder(XP.c(0x2A4F9A), lineWidth: 1) }.frame(width: 11, height: 11); Text(name); Spacer(minLength: 8); Text(Fmt.gb(v, 1)).font(XP.font(bold: true)) }.lineLimit(1)
    }
}

// MARK: - The menu bar panel's top

struct XPPanelHead: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                XPPix("appmark"); Text("Triage - \(Clock.computer)").font(XP.caption).foregroundStyle(Color.white).lineLimit(1).shadow(color: XP.c(0x0A1F83), radius: 0, x: 1, y: 1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 28).background(XP.bar)
            XPScreen(place: .panel, side: 84) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(Int(monitor.bpm.rounded()))").font(XP.font(26, bold: true))
                    Text(monitor.bpm < 139.5 ? "bpm, \(Beats.word(monitor.bpm))" : "Working hard").font(XP.font())
                }
                .padding(.trailing, 9)
            }
            .frame(height: 68).padding(.horizontal, 16)
            if !needs.list.isEmpty { Text(Needs.sentence(needs.list.count)).font(XP.font(12, bold: true)).foregroundStyle(Color.black).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16) }
        }
    }
}
