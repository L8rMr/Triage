import SwiftUI
import AppKit

/// A group on the panel's four columns: a line of ink, its name, and the way to its page.
private struct UlmModule<C: View>: View {
    let title: String
    var link = ""
    var go: (() -> Void)? = nil
    @ViewBuilder let content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            UlmLine()
            HStack(spacing: 8) {
                Text(title).font(Ulm.font(13, bold: true)).foregroundStyle(Ulm.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let go { UlmBeside(label: link, glyph: "forward", size: 22, after: true, run: go) }
            }
            .frame(height: 36).padding(.bottom, 4)
            content
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Home

struct UlmHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var speed = false
    @State private var detail: VitalID?
    @State private var width: CGFloat = 1200

    var body: some View {
        let wide = width >= 1040
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 0) { greeting; news; if store.shown("home.actions") { actions.padding(.top, 14) } }
                            .frame(maxWidth: .infinity, alignment: .topLeading).frame(width: (width - 64 - 16) / 2)
                        storage; memory
                    }
                    if HomeNotices.any { HomeNotices().padding(.top, 16) }
                    HStack(alignment: .top, spacing: 16) { day(170); files }.padding(.top, 18)
                } else {
                    greeting.overlay(alignment: .trailing) { if store.shown("home.actions") { actions } }
                    news
                    if HomeNotices.any { HomeNotices().padding(.top, 16) }
                    HStack(alignment: .top, spacing: 16) { storage; memory }.padding(.top, 16)
                    HStack(alignment: .top, spacing: 16) { day(150) }.padding(.top, 20)
                    HStack(alignment: .top, spacing: 16) { files }.padding(.top, 20)
                }
            }
            .padding(.horizontal, Skins.current.metrics.pad).padding(.top, wide ? 18 : 14).padding(.bottom, 14)
        }
        .background { GeometryReader { g in Color.clear.onChange(of: g.size.width, initial: true) { _, w in width = w } } }
        .font(Ulm.font(13)).foregroundStyle(Ulm.ink, Ulm.dim, Ulm.dim)
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { home.load(); heat.start() }
        .onDisappear { heat.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { home.load() } } }
    }

    // MARK: The greeting, and what needs you

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Clock.now, format: .dateTime.weekday(.wide).month(.wide).day()).font(Ulm.font(14)).foregroundStyle(Ulm.dim)
            Text(Clock.greeting).font(Ulm.font(32)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2).accessibilityAddTraits(.isHeader)
            Text(needs.list.isEmpty ? "\(Clock.computer) is on and doing well. Nothing needs you right now." : Needs.sentence(needs.list.count)).font(Ulm.font(17)).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private var news: some View {
        if needs.list.isEmpty { quiet.padding(.top, 14) } else {
            ForEach(Array(needs.list.prefix(3).enumerated()), id: \.element.id) { i, n in
                VStack(alignment: .leading, spacing: 10) {
                    UlmLine()
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(n.title).font(Ulm.font(13, bold: true)).fixedSize(horizontal: false, vertical: true)
                            Text(n.text).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        // the first one's answer is the yellow key at the lower right
                        if i > 0, !n.button.isEmpty { UlmBeside(label: n.button, glyph: "forward", after: true) { needs.act(n, model, monitor) } }
                    }
                }
                .padding(.top, 14)
            }
        }
    }
    /// With nothing waiting, three more readings stand there.
    private var quiet: some View {
        let list = [Readings.processor(monitor), Readings.heat(monitor, heat.celsius), Readings.battery(monitor)].compactMap { $0 }
        return HStack(alignment: .top, spacing: 16) {
            ForEach(list) { r in
                Button { detail = Readings.detail(r.id) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        UlmPale()
                        HStack { Text(Ulm.small(r.name)).font(Ulm.font(13, bold: true)); Spacer(minLength: 4); Text(r.amount).monospacedDigit() }.padding(.top, 3)
                        UlmRow(value: r.value).frame(maxWidth: 169)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(r.spoken)
            }
        }
    }
    private var actions: some View {
        HStack(spacing: 20) {
            UlmBeside(label: "Speed Up", glyph: "speedup", dome: .brown) { speed = true }
                .popover(isPresented: $speed, arrowEdge: .bottom) { SpeedUpPanel { speed = false }.environmentObject(monitor).themedPanel() }
            UlmBeside(label: "Sleep", glyph: "sleep", dome: .brown) { QuickAction.sleep() }
            UlmKnob()
        }
    }

    // MARK: Two squares of holes

    private var storage: some View {
        let s = monitor.snap, total = Double(max(s.diskTotal, 1)), used = 1 - Double(s.diskFree) / total
        return UlmModule(title: "storage", link: "Free Up Space", go: { model.route = .clean }) {
            square(UlmHoles(across: 10, rows: 10, filled: used * 100), Fmt.gb(s.diskFree), "free", "of " + Fmt.gb(s.diskTotal), "is " + Fmt.gb(total >= 5e11 ? Int64((total / 1e11).rounded() * 1e9) : Int64(total / 100)))
        }
    }
    private var memory: some View {
        let s = monitor.snap, g = 1_073_741_824.0, gigs = Int((Double(s.memTotal) / g).rounded())
        let shapes: [Int: (Int, Int)] = [8: (4, 2), 16: (4, 4), 18: (6, 3), 24: (6, 4), 32: (8, 4), 36: (6, 6), 48: (8, 6), 64: (8, 8)]
        let grid = shapes[gigs] ?? (8, 8), count = grid.0 * grid.1
        let per = Double(gigs) / Double(max(count, 1))
        return UlmModule(title: "memory", link: "Apps", go: { model.route = .apps }) {
            square(UlmHoles(across: grid.0, rows: grid.1, filled: s.memFraction * Double(count)), Fmt.gb(s.memUsed), "used", "of " + Fmt.gb(s.memTotal), "is \(per.formatted(.number.precision(.fractionLength(0...1)))) GB")
        }
    }
    private func square(_ holes: UlmHoles, _ big: String, _ word: String, _ of: String, _ worth: String) -> some View {
        let parts = big.split(separator: " ").map(String.init)
        return HStack(alignment: .bottom, spacing: 18) {
            holes.frame(width: 138, height: 138, alignment: .bottomLeading)
            VStack(alignment: .leading, spacing: 2) {
                Text(parts.first ?? big).font(Ulm.font(32)).tracking(-0.3).monospacedDigit().foregroundStyle(Ulm.ink)
                Text("\(parts.count > 1 ? parts[1] : "") \(word)"); Text(of)
                Text("one hole").font(Ulm.font(12)).padding(.top, 10)
                Text(worth).font(Ulm.font(12))
            }
            .font(Ulm.font(13)).foregroundStyle(Ulm.dim).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(big) \(word) \(of)")
    }

    // MARK: The day

    @ViewBuilder private func day(_ tall: CGFloat) -> some View {
        if store.shown("home.day") {
            let d = home.day
            UlmModule(title: "screen time, last 24 hours") {
                HStack(spacing: 18) {
                    UlmDial(day: d).frame(width: 140, height: 140)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(d.total >= 60 ? Fmt.hours(d.total) : "0m").font(Ulm.font(17)).padding(.bottom, 4)
                        ForEach(d.top) { a in
                            HStack(spacing: 6) { Text(a.name).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 0); Text(Fmt.hours(a.secs)).monospacedDigit().foregroundStyle(Ulm.dim).fixedSize() }.font(Ulm.font(12))
                        }
                    }
                    .frame(maxWidth: 130)
                }
            }
            UlmModule(title: "heart, last 24 hours", link: "Health History", go: { model.route = .tool(.history) }) {
                UlmDay(day: d).frame(height: 112)
                Text(d.beats.count > 2 ? "\(Int(d.average.rounded())) on average. \(Int(d.peak.rounded())) at \(d.peakAt?.formatted(date: .omitted, time: .shortened) ?? "")." : "It fills in as the day goes by.").font(Ulm.font(12)).foregroundStyle(Ulm.dim).padding(.top, 8)
            }
        }
    }

    // MARK: Files

    @ViewBuilder private var files: some View {
        if store.shown("home.downloads") {
            UlmModule(title: "downloads", link: "Tidy Downloads", go: { model.route = .tidy }) {
                line("not opened in 90 days", home.old.count == 0 ? "none" : "\(home.old.count) file\(home.old.count == 1 ? "" : "s")")
                line("room they take", Fmt.gb(home.old.bytes, 1))
                Button { model.route = .files; model.active.go(Places.downloads) } label: { line("see them all", "Downloads").contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        if store.shown("home.recent") {
            UlmModule(title: "recent files", link: "Files", go: { model.route = .files }) {
                if home.recent.isEmpty { Text("Files you add or change show up here.").foregroundStyle(Ulm.dim) }
                ForEach(home.recent) { f in
                    Button { NSWorkspace.shared.open(f.url) } label: {
                        HStack(spacing: 8) {
                            UlmGlyph(FileWords.icon(f.url.pathExtension), 15)
                            Text(f.name).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(Clock.short(f.modified)).monospacedDigit().foregroundStyle(Ulm.dim).fixedSize()
                        }
                        .frame(height: 29).overlay(alignment: .bottom) { UlmPale() }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Open") { NSWorkspace.shared.open(f.url) }
                        Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                    }
                }
            }
        }
    }
    private func line(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(minLength: 8); Text(b).monospacedDigit().foregroundStyle(Ulm.dim) }.lineLimit(1).frame(height: 29).overlay(alignment: .bottom) { UlmPale() }
    }
}

// MARK: - Heart

struct UlmHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @Environment(\.narrow) private var narrow
    @State private var detail: VitalID?
    @State private var confirm: AppUsage?

    private var sentence: String {
        guard let h = monitor.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "One heartbeat for the whole computer. When it works harder, the needle moves right and the beats come closer." }
        return h.diagnosis
    }
    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Heart").font(Ulm.font(24)).tracking(-0.2).accessibilityAddTraits(.isHeader)
                    Text(sentence).font(Ulm.font(14)).foregroundStyle(Ulm.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    PulseLine(bpm: monitor.bpm, color: Ulm.pen, place: .heart).frame(height: narrow ? 150 : 184).ulmPaper().padding(.top, 12)
                    HStack { Text("One square is a fifth of a second."); Spacer(minLength: 8); Text("Health \(monitor.heart?.health ?? 100) of 100. On for \(Clock.upFor).") }
                        .font(Ulm.font(12)).foregroundStyle(Ulm.dim).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 8)
                    VStack(spacing: 0) { ForEach(Array(monitor.topByCPU.filter(\.canQuit).prefix(3).enumerated()), id: \.element.id) { i, a in app(a, first: i == 0) } }.padding(.top, 8)
                    if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 20) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    UlmLine()
                    Text("what's driving it").font(Ulm.font(13, bold: true)).padding(.top, 10).accessibilityAddTraits(.isHeader)
                    Text("Press one to see what's behind it.").foregroundStyle(Ulm.dim).padding(.top, 4).padding(.bottom, 10)
                    ForEach(Readings.heart(monitor, home, heat.celsius)) { r in
                        Button { detail = Readings.detail(r.id) } label: { driver(r).contentShape(Rectangle()) }.buttonStyle(.plain).help(r.spoken)
                            .accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { detail = Readings.detail(r.id) }
                    }
                }
                .frame(width: 272)
            }
            .padding(.horizontal, Skins.current.metrics.pad).padding(.top, 18).padding(.bottom, 16)
        }
        .font(Ulm.font(13)).foregroundStyle(Ulm.ink, Ulm.dim, Ulm.dim)
        .vitalDetail($detail, monitor: monitor, model: model)
        .question($confirm) { a in
            Question(title: "Quit \(a.name)?", text: "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(a) }])
        }
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }
    private func app(_ a: AppUsage, first: Bool) -> some View {
        HStack(spacing: 16) {
            Text(a.name).font(Ulm.font(13, bold: true)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if !narrow { Text(first ? "working the hardest" : "").foregroundStyle(Ulm.dim).frame(maxWidth: .infinity, alignment: .leading) }
            Text("\(Int(a.cpu.rounded()))% processor").monospacedDigit().frame(width: 96, alignment: .trailing)
            Text("\(Fmt.gb(a.memory, 1)) memory").monospacedDigit().frame(width: 116, alignment: .trailing)
            UlmBeside(label: "Quit", glyph: "close", size: 20, after: true) { if a.bundlePath == nil { confirm = a } else { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") } }.accessibilityLabel("Quit \(a.name)")
        }
        .frame(height: 38).overlay(alignment: .bottom) { UlmPale() }
    }
    private func driver(_ r: Reading) -> some View {
        let says = r.id == "memory" ? r.amount.replacingOccurrences(of: " GB", with: "") + " of " + r.rest.replacingOccurrences(of: "used of ", with: "") : r.id == "storage" ? r.amount + " free" : r.id == "battery" ? r.amount + ", " + r.who.lowercasedFirst : r.amount
        return VStack(alignment: .leading, spacing: 5) {
            UlmPale()
            HStack(spacing: 6) {
                Text(Ulm.small(r.name)).font(Ulm.font(13, bold: true))
                Spacer(minLength: 4)
                Text(says + (r.past.map { ", " + $0 } ?? "")).font(Ulm.font(13, bold: r.past != nil)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                UlmGlyph("forward", 12)
            }
            .padding(.top, 5)
            UlmRow(value: r.value, mark: r.mark).padding(.bottom, 9)
        }
    }
}
