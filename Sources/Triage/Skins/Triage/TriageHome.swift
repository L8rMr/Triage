import SwiftUI
import AppKit

struct TriageHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @Environment(\.narrow) private var narrow
    @AppStorage("vitalos.since") private var since = 0.0
    @State private var detail: VitalID?
    @State private var allNeeds = false

    private var busy: Bool { !needs.list.isEmpty }

    var body: some View {
        let pad = Skins.current.metrics.pad
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Skins.current.hero(HeroParts(kicker: Clock.greeting, title: Needs.sentence(needs.list.count), place: .home, height: busy ? 104 : 138, between: busy ? AnyView(waiting) : nil))
                VStack(alignment: .leading, spacing: 0) {
                    if store.shown("home.actions") { QuickActions().padding(.top, 12) }
                    VStack(spacing: 0) {
                        Hairline()
                        ReadingList(readings: Readings.home(monitor, home, heat.celsius), open: open)
                    }
                    .padding(.top, 14).environment(\.tightRows, busy)
                    if since > 0, Date().timeIntervalSince1970 - since < 7 * 86_400, !Shots.active {
                        Text("The small mark on each line is where Triage will speak up.").font(TriageSkin.exact(13)).foregroundStyle(Theme.ink2).padding(.top, 7)
                    }
                    if HomeNotices.any { HomeNotices().padding(.top, 14) }
                    columns.padding(.top, busy ? 12 : 16)
                }
                .padding(.horizontal, pad).padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { home.load(); heat.start(); if since == 0 { since = Date().timeIntervalSince1970 } }
        .onDisappear { heat.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { home.load() } } }
    }

    private func open(_ r: Reading) {
        switch r.id {
        case "storage": model.route = .clean
        case "memory", "processor": model.route = .apps
        case "heat": model.route = .tool(.sensors)
        default: detail = Readings.detail(r.id)
        }
    }

    // MARK: What needs you

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(needs.list.prefix(3)) { n in
                HStack(spacing: 14) {
                    Icon(kit: n.icon, n.symbol, size: 24).foregroundStyle(n.hot ? Theme.hot : Theme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(n.title).font(TriageSkin.exact(16, .semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(n.text).font(TriageSkin.exact(13)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
                    if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
                }
                .padding(.horizontal, 16).padding(.vertical, 14).glass(14, .need)
            }
            if needs.list.count > 3 {
                Button("See All in Alerts") { allNeeds = true }.buttonStyle(.quiet)
                    .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
            }
        }
        .padding(.horizontal, Skins.current.metrics.pad).padding(.top, 12)
    }

    // MARK: The day, and your files

    @ViewBuilder private var columns: some View {
        let day = store.shown("home.day"), files = store.shown("home.recent") || store.shown("home.downloads")
        if narrow {
            VStack(alignment: .leading, spacing: 20) { if day { LastDay() }; if files { yours } }
        } else {
            HStack(alignment: .top, spacing: 28) { if day { LastDay() }; if files { yours.frame(width: day ? 336 : nil) } }
        }
    }

    private var yours: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.shown("home.recent") {
                Button { model.route = .files } label: { Text("Recent files").font(TriageSkin.exact(17, .semibold)).frame(height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("Open Files").accessibilityAddTraits(.isHeader)
                if home.recent.isEmpty { Text("Files you add or change show up here.").font(TriageSkin.exact(13)).foregroundStyle(Theme.ink2).frame(height: 28) }
                ForEach(home.recent) { f in
                    Button { NSWorkspace.shared.open(f.url) } label: {
                        HStack(spacing: 10) {
                            Icon(kit: FileWords.icon(f.url.pathExtension), "doc", size: 18).foregroundStyle(Theme.ink2)
                            Text(f.name).font(TriageSkin.exact(14)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(Clock.short(f.modified)).font(TriageSkin.exact(13)).monospacedDigit().foregroundStyle(Theme.ink2)
                        }
                        .frame(height: 28.d).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Open") { NSWorkspace.shared.open(f.url) }
                        Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                    }
                }
            }
            if store.shown("home.downloads") {
                if store.shown("home.recent") { Hairline().padding(.vertical, 9) }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Downloads").font(TriageSkin.exact(14, .semibold))
                        Text(home.old.count == 0 ? "Nothing old in there" : "\(Fmt.gb(home.old.bytes, 1)) unopened in 90 days").font(TriageSkin.exact(13)).foregroundStyle(Theme.ink2)
                    }
                    Spacer(minLength: 8)
                    Button("Tidy Downloads") { model.route = .tidy }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Speed Up, Free Up Space, Volume, and Sleep.
private struct QuickActions: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @State private var speed = false
    @State private var volume = false

    var body: some View {
        HStack(spacing: 0) {
            action("Speed Up", "See what's slowing it", "speedup", "gauge.with.dots.needle.33percent") { speed = true }
                .popover(isPresented: $speed, arrowEdge: .bottom) { SpeedUpPanel { speed = false }.environmentObject(monitor).themedPanel() }
            action("Free Up Space", home.freeable.map { "\(Fmt.gb($0, 1)) could go" } ?? "See what could go", "space", "internaldrive") { model.route = .clean }
            action("Volume", "Louder, softer, or off", "volume", "speaker.wave.2") { volume = true }
                .popover(isPresented: $volume, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true).themedPanel() }
            action("Sleep", "Rest until you're back", "sleep", "moon") { QuickAction.sleep() }
        }
    }
    private func action(_ title: String, _ text: String, _ icon: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { ActionFace(title: title, text: text, icon: icon, symbol: symbol) }.buttonStyle(.plain).accessibilityLabel(title).accessibilityHint(text)
    }
}

private struct ActionFace: View {
    let title: String, text: String, icon: String, symbol: String
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        let c = Skins.current.palette, side: CGFloat = narrow ? 36 : 44
        HStack(spacing: narrow ? 8 : 12) {
            Icon(kit: icon, symbol, size: narrow ? 20 : 22).foregroundStyle(Theme.accent).frame(width: side, height: side).background(hover ? c.pick : c.raised, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(TriageSkin.exact(narrow ? 14 : 15, narrow ? .medium : .semibold)).lineLimit(1)
                if !narrow { Text(text).font(TriageSkin.exact(13)).foregroundStyle(c.ink2).lineLimit(1) }
            }
            Spacer(minLength: 4)
        }
        .contentShape(Rectangle()).onHover { hover = $0 }
    }
}

/// Two things on one clock: the heart's line, and under it when you used this Mac.
struct LastDay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    /// Where the pointer is, 0 to 1 across the day.
    @State private var at: Double?

    var body: some View {
        let d = home.day
        VStack(alignment: .leading, spacing: 0) {
            Button { model.route = .tool(.history) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Last 24 hours").font(TriageSkin.exact(17, .semibold)).frame(height: 24)
                    Text(at.flatMap { moment(d, $0) } ?? d.line).font(TriageSkin.exact(13)).monospacedDigit().foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.85).frame(height: 18)
                    chart(d).frame(height: 98).padding(.top, 12)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Open Health History").accessibilityLabel("Last 24 hours. \(d.line)")
            if !d.top.isEmpty {
                HStack(spacing: 0) {
                    ForEach(Array(d.top.enumerated()), id: \.element.id) { i, a in
                        if i > 0 { Spacer(minLength: 10) }
                        HStack(spacing: 5) {
                            Text(a.name).foregroundStyle(Theme.ink2)
                            Text(Fmt.hours(a.secs)).fontWeight(.semibold).monospacedDigit().fixedSize()
                        }
                        .lineLimit(1)
                    }
                }
                .font(TriageSkin.exact(13)).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func moment(_ d: HomeModel.Day, _ x: Double) -> String? {
        let t = d.from.addingTimeInterval(d.to.timeIntervalSince(d.from) * x)
        guard let near = d.beats.min(by: { abs($0.t.timeIntervalSince(t)) < abs($1.t.timeIntervalSince(t)) }) else { return nil }
        let time = t.formatted(date: .omitted, time: .shortened)
        return abs(near.t.timeIntervalSince(t)) > 900 ? "\(time), asleep or off" : "\(time), \(Beats.line(near.bpm))"
    }

    private func chart(_ d: HomeModel.Day) -> some View {
        let c = Skins.current.palette, calm = Theme.good, warm = Theme.hot, ink = Theme.ink
        return GeometryReader { g in
            let w = g.size.width - 38
            Canvas { ctx, _ in
                let span = max(d.to.timeIntervalSince(d.from), 1), hi = max(116, (d.beats.map(\.bpm).max() ?? 0) + 4), lo = min(58, (d.beats.map(\.bpm).min() ?? 60) - 2)
                func x(_ t: Date) -> CGFloat { w * CGFloat(t.timeIntervalSince(d.from) / span) }
                func y(_ b: Double) -> CGFloat { 3 + 56 * CGFloat((hi - b) / (hi - lo)) }
                for b in [100.0, 60] {
                    ctx.fill(Path(CGRect(x: 0, y: y(b).rounded(), width: w, height: 1)), with: .color(c.rule))
                    ctx.draw(Text("\(Int(b))").font(TriageSkin.exact(12)).foregroundStyle(c.ink2), at: CGPoint(x: w + 8, y: y(b)), anchor: .leading)
                }
                // one point for every two across, and a break where this Mac was asleep
                var line = Path(), last: Date?, bin: [(t: Date, bpm: Double)] = []
                func put() {
                    guard let f = bin.first else { return }
                    let p = CGPoint(x: x(f.t), y: y(bin.reduce(0) { $0 + $1.bpm } / Double(bin.count)))
                    if let l = last, f.t.timeIntervalSince(l) < 900 { line.addLine(to: p) } else { line.move(to: p) }
                    last = bin.last?.t; bin = []
                }
                for b in d.beats { if let f = bin.first, x(b.t) - x(f.t) > 2 { put() }; bin.append(b) }
                put()
                let pen = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round), hundred = y(100)
                ctx.drawLayer { l in l.clip(to: Path(CGRect(x: -4, y: hundred, width: w + 12, height: 200))); l.stroke(line, with: .color(calm), style: pen) }
                ctx.drawLayer { l in l.clip(to: Path(CGRect(x: -4, y: -20, width: w + 12, height: hundred + 20))); l.stroke(line, with: .color(warm), style: pen) }
                if let e = d.beats.last { let p = CGPoint(x: x(e.t), y: y(e.bpm)); ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(e.bpm < 100 ? calm : warm)) }

                func bar(_ a: CGFloat, _ b: CGFloat) -> Path { Path(roundedRect: CGRect(x: a, y: 70, width: max(6, b - a), height: 6), cornerRadius: 3) }
                ctx.fill(bar(0, w), with: .color(c.track))
                for u in d.used { ctx.fill(bar(min(x(u.from), w - 6), min(x(u.to), w)), with: .color(ink)) }

                let now = ctx.resolve(Text("Now").font(TriageSkin.exact(12)).foregroundStyle(c.ink2))
                let edge = w - now.measure(in: g.size).width
                ctx.draw(now, at: CGPoint(x: w, y: 91), anchor: .trailing)
                var t = Calendar.current.startOfDay(for: d.from)
                while t < d.to {
                    let h = Calendar.current.component(.hour, from: t)
                    let r = ctx.resolve(Text(h == 0 ? "Midnight" : h == 12 ? "Noon" : t.formatted(.dateTime.hour())).font(TriageSkin.exact(12)).foregroundStyle(c.ink2)), half = r.measure(in: g.size).width / 2
                    if x(t) - half >= 0, x(t) + half < edge - 8 { ctx.draw(r, at: CGPoint(x: x(t), y: 91)) }
                    t = t.addingTimeInterval(6 * 3600)
                }
                if let at { ctx.fill(Path(CGRect(x: w * CGFloat(at), y: 0, width: 1, height: 76)), with: .color(ink)) }
            }
            .onContinuousHover { p in
                if case .active(let q) = p, q.x <= w { at = Double(q.x / w) } else { at = nil }
            }
        }
        .accessibilityHidden(true)
    }
}
