import SwiftUI
import AppKit

/// An app's own picture, looked up once.
struct GnomeAppIcon: View {
    let id: String, name: String
    var size: CGFloat = 20
    private static var found: [String: NSImage?] = [:]
    private static func of(_ id: String) -> NSImage? {
        if let hit = found[id] { return hit }
        let img = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
        found[id] = .some(img)
        return img
    }
    var body: some View {
        if let i = Self.of(id) { Image(nsImage: i).resizable().frame(width: size, height: size).accessibilityHidden(true) }
        else {
            let tiles: [UInt32] = [0x1C71D8, 0x8547A8, 0xC04A83, 0x26935A, 0x1B7F91, 0xB4642D]
            let n = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
            Text(name.prefix(1).uppercased()).font(Gno.font(size * 0.55, bold: true)).foregroundStyle(.white).frame(width: size, height: size)
                .background(Color(hex6: tiles[n % tiles.count]), in: RoundedRectangle(cornerRadius: size * 0.25)).accessibilityHidden(true)
        }
    }
}

// MARK: - Home

struct GnomeHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var speed = false
    @State private var volume = false

    private var sentence: String {
        let n = needs.list.count
        return n == 0 ? "\(Clock.computer) is on and doing well." : Needs.sentence(n) + " Everything else is running fine."
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(Clock.greeting).font(Gno.font(26.5, bold: true)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(Clock.now, format: .dateTime.weekday(.wide).month(.wide).day()).foregroundStyle(Theme.ink2).fixedSize()
                }
                .padding(.bottom, -8)
                HStack(spacing: 6) {
                    Text(sentence).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if store.shown("home.actions") { actions }
                }
                if !needs.list.isEmpty { waiting }
                if HomeNotices.any { HomeNotices() }
                heart
                if store.shown("home.levels") { HStack(spacing: 12) { storage; memory } }
                glance
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
        }
        .font(Gno.font(14.5))
        .onAppear { home.load() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { home.load() } } }
    }

    private var actions: some View {
        HStack(spacing: 2) {
            Button("Speed Up") { speed = true }.popover(isPresented: $speed, arrowEdge: .bottom) { SpeedUpPanel { speed = false }.environmentObject(monitor).themedPanel() }
            Button("Volume") { volume = true }.popover(isPresented: $volume, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true).themedPanel() }
            Button("Sleep") { QuickAction.sleep() }
        }
        .buttonStyle(.quiet).fixedSize()
    }

    /// One row each, with one button, all in one box.
    private var waiting: some View {
        let list = Array(needs.list.prefix(4))
        return VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, n in
                HStack(spacing: 12) {
                    Icon(kit: n.icon, n.symbol, size: 16).foregroundStyle(n.hot ? Theme.warn : Theme.ink)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(n.title).fixedSize(horizontal: false, vertical: true)
                        Text(n.text).font(Gno.font(12.5)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if !n.button.isEmpty {
                        if i == 0 { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) } else { Button(n.button) { needs.act(n, model, monitor) } }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 54)
                if i < list.count - 1 { Rectangle().fill(Theme.stroke).frame(height: 1) }
            }
        }
        .gnomeCard()
    }

    private var heart: some View {
        Button { model.route = .heart } label: {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Icon(kit: "heart", "heart.fill", size: 20).foregroundStyle(Gno.fill)
                    Text("\(Int(monitor.bpm.rounded())) bpm").font(Gno.font(20, bold: true)).monospacedDigit()
                    Text("\(Beats.word(monitor.bpm)). \(monitor.bpm < 100 ? "Nothing is working hard." : monitor.heart?.diagnosis ?? "")").foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Icon("chevron.right", size: 16)
                }
                .padding(.horizontal, 16).padding(.top, 14)
                GnomePulse(bpm: monitor.bpm, place: .home).frame(height: 108)
            }
            .gnomeCard().contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }

    private var storage: some View {
        let s = monitor.snap, used = 1 - Double(s.diskFree) / Double(max(s.diskTotal, 1))
        return level("storage", "Storage", Fmt.gb(s.diskFree) + " free", "of " + Fmt.gb(s.diskTotal), Fmt.gb(s.diskTotal - s.diskFree) + " used", used) { model.route = .clean }
    }
    private var memory: some View {
        let s = monitor.snap
        return level("memory", "Memory", Fmt.gb(s.memUsed) + " used", "of " + Fmt.gb(s.memTotal), Fmt.gb(s.memTotal > s.memUsed ? s.memTotal - s.memUsed : 0) + " free", s.memFraction) { model.route = .apps }
    }
    private func level(_ id: String, _ title: String, _ big: String, _ of: String, _ rest: String, _ value: Double, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) { Icon(kit: id, "circle", size: 16).foregroundStyle(Gno.vital(id)); Text(title).font(Gno.font(14.5, bold: true)); Spacer(minLength: 0); Icon("chevron.right", size: 16) }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(big).font(Gno.font(20, bold: true)).layoutPriority(1)
                    Text(of).foregroundStyle(Theme.ink2)
                    Spacer(minLength: 0)
                    Text(rest).font(Gno.font(12.5)).foregroundStyle(Theme.ink2)
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                GnomeBar(value: value, color: Gno.vital(id)).padding(.top, 3)
            }
            .padding(16).gnomeCard().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: At a glance

    @ViewBuilder private var glance: some View {
        let day = store.shown("home.day"), old = store.shown("home.downloads"), recent = store.shown("home.recent")
        if day || old || recent { Text("At a Glance").font(Gno.font(14.5, bold: true)).padding(.top, 10).accessibilityAddTraits(.isHeader) }
        if day { HStack(alignment: .top, spacing: 12) { screenTime; hours }.fixedSize(horizontal: false, vertical: true) }
        if old || recent { HStack(alignment: .top, spacing: 12) { if old { downloads }; if recent { files } }.fixedSize(horizontal: false, vertical: true) }
    }
    private func small<C: View>(_ icon: String, _ color: Color, _ title: String, _ value: String, _ go: @escaping () -> Void, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: go) {
                HStack(spacing: 10) { Icon(kit: icon, "circle", size: 16).foregroundStyle(color); Text(title).font(Gno.font(14.5, bold: true)); Spacer(minLength: 0); Text(value).font(Gno.font(14.5, bold: true)).monospacedDigit() }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            content()
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).gnomeCard()
    }
    private var screenTime: some View {
        let d = home.day, most = max(d.top.first?.secs ?? 1, 1)
        return small("forgotten", Gno.vital("processor"), "Screen Time, 24 Hours", d.total >= 60 ? Fmt.hours(d.total) : "0m", { model.route = .tool(.history) }) {
            if d.top.isEmpty { Text("It shows up here as you use this Mac").foregroundStyle(Theme.ink2) }
            ForEach(d.top) { a in
                HStack(spacing: 12) {
                    GnomeAppIcon(id: a.id, name: a.name)
                    Text(a.name).lineLimit(1).minimumScaleFactor(0.7).frame(width: 60, alignment: .leading)
                    GnomeBar(value: a.secs / most, color: Gno.vital("processor"))
                    Text(Fmt.hours(a.secs)).font(Gno.font(12.5)).monospacedDigit().foregroundStyle(Theme.ink2).frame(width: 50, alignment: .trailing)
                }
                .frame(height: 24)
            }
        }
    }
    private var hours: some View {
        let d = home.day
        return small("heart", Gno.fill, "Heart, 24 Hours", d.beats.count > 2 ? "Average \(Int(d.average.rounded()))" : "", { model.route = .tool(.history) }) { GnomeHours(day: d).frame(minHeight: 112) }
    }
    private var downloads: some View {
        let o = home.old
        return small("download", Gno.vital("storage"), "Downloads", o.count == 0 ? "" : Fmt.gb(o.bytes, 1), { model.route = .files; model.active.go(Places.downloads) }) {
            Text(o.count == 0 ? "Nothing old in there" : "\(o.count) file\(o.count == 1 ? "" : "s") you haven't opened in 90 days").foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("Tidy Downloads") { model.route = .tidy }
        }
    }
    private var files: some View {
        small("files", Gno.vital("memory"), "Recent Files", "", { model.route = .files }) {
            if home.recent.isEmpty { Text("Files you add or change show up here").foregroundStyle(Theme.ink2) }
            ForEach(home.recent) { f in
                Button { NSWorkspace.shared.open(f.url) } label: {
                    HStack(spacing: 10) {
                        FileIcon(url: f.url, folder: false, size: 18)
                        Text(f.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(Clock.short(f.modified)).font(Gno.font(12.5)).monospacedDigit().foregroundStyle(Theme.ink2).fixedSize()
                    }
                    .frame(height: 24).contentShape(Rectangle())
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

/// One bar an hour, from its lowest to its highest, a dotted line at the average, and the peak by name.
struct GnomeHours: View {
    let day: HomeModel.Day
    var body: some View {
        let ink = Theme.ink, dim = Theme.ink2, orange = Gno.fill
        Canvas { g, size in
            let span = max(day.to.timeIntervalSince(day.from), 1)
            var bins = [(lo: Double, hi: Double)](repeating: (1000, 0), count: 24)
            for b in day.beats {
                let i = min(max(Int(b.t.timeIntervalSince(day.from) / span * 24), 0), 23)
                bins[i].lo = min(bins[i].lo, b.bpm); bins[i].hi = max(bins[i].hi, b.bpm)
            }
            guard let top = bins.map(\.hi).max(), top > 0 else { return }
            let low = min(bins.map(\.lo).min() ?? 50, 60) - 2, w = size.width - 26, step = w / 24, foot: CGFloat = 20, head: CGFloat = 14
            func y(_ v: Double) -> CGFloat { size.height - foot - CGFloat((v - low) / max(top - low, 1)) * (size.height - foot - head) }
            var dots = Path(); dots.move(to: CGPoint(x: 0, y: y(day.average))); dots.addLine(to: CGPoint(x: w, y: y(day.average)))
            g.stroke(dots, with: .color(dim.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            for (i, b) in bins.enumerated() where b.hi > 0 {
                let a = y(b.hi), z = max(y(b.lo), a + 6)
                g.fill(Path(roundedRect: CGRect(x: CGFloat(i) * step + step / 2 - 2.5, y: a, width: 5, height: z - a), cornerRadius: 2.5), with: .color(orange))
            }
            g.draw(Text("\(Int(day.average.rounded()))").font(Gno.font(12.5)).foregroundStyle(dim), at: CGPoint(x: size.width, y: y(day.average)), anchor: .trailing)
            if let p = day.peakAt {
                let x = w * CGFloat(p.timeIntervalSince(day.from) / span), right = x < w * 0.6
                g.draw(Text("\(Int(day.peak.rounded())) at \(p.formatted(date: .omitted, time: .shortened))").font(Gno.font(12.5, bold: true)).foregroundStyle(ink), at: CGPoint(x: right ? x + 10 : x - 10, y: 8), anchor: right ? .leading : .trailing)
            }
            g.draw(Text("Now").font(Gno.font(12.5)).foregroundStyle(dim), at: CGPoint(x: w, y: size.height - 7), anchor: .trailing)
            var t = Calendar.current.startOfDay(for: day.from)
            while t < day.to {
                let h = Calendar.current.component(.hour, from: t), x = w * CGFloat(t.timeIntervalSince(day.from) / span)
                if x > 24, x < w - 60 { g.draw(Text(h == 0 ? "Midnight" : h == 12 ? "Noon" : t.formatted(.dateTime.hour())).font(Gno.font(12.5)).foregroundStyle(dim), at: CGPoint(x: x, y: size.height - 7)) }
                t = t.addingTimeInterval(6 * 3600)
            }
        }
        .accessibilityElement().accessibilityLabel(day.line)
    }
}

// MARK: - Heart

struct GnomeHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?

    private var sentence: String {
        guard let h = monitor.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "Nothing here needs you." }
        return h.diagnosis
    }
    var body: some View {
        let d = home.day
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(Int(monitor.bpm.rounded())) bpm").font(Gno.font(26.5, bold: true)).monospacedDigit().fixedSize()
                        Text(Beats.word(monitor.bpm) + ".").font(Gno.font(14.5, bold: true)).fixedSize()
                        Text(sentence).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 8)
                        Text("Health \(monitor.heart?.health ?? 100) of 100. On for \(Clock.upFor).").foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 18).padding(.top, 14)
                    GnomePulse(bpm: monitor.bpm, place: .heart).frame(height: 128)
                }
                .gnomeCard()
                Text("What's Driving It").font(Gno.font(14.5, bold: true)).padding(.top, 10).accessibilityAddTraits(.isHeader)
                ReadingList(readings: Readings.heart(monitor, home, heat.celsius)) { detail = Readings.detail($0.id) }
                if let h = monitor.heart { SuggestionsCard(reading: h) }
                VStack(spacing: 0) {
                    go("history", "Health History", d.beats.count > 2 ? "Average \(Int(d.average.rounded())) in the last 24 hours, highest \(Int(d.peak.rounded())) at \(d.peakAt?.formatted(date: .omitted, time: .shortened) ?? "")" : "Days and weeks", .tool(.history))
                    Rectangle().fill(Theme.stroke).frame(height: 1)
                    go("sensors", "Temperatures and Fans", "How hot, how fast", .tool(.sensors))
                    Rectangle().fill(Theme.stroke).frame(height: 1)
                    go("apps", "Apps", "What's open, and what it uses", .apps)
                }
                .gnomeCard()
            }
            .frame(maxWidth: 768).padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: .infinity)
        }
        .font(Gno.font(14.5))
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
    }
    private func go(_ icon: String, _ title: String, _ text: String, _ r: Route) -> some View { GnomeGo(icon: icon, title: title, text: text) { model.route = r } }
}
/// A row that opens a page.
private struct GnomeGo: View {
    let icon: String, title: String, text: String
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            HStack(spacing: 12) {
                Icon(kit: icon, "circle", size: 16)
                VStack(alignment: .leading, spacing: 0) { Text(title); Text(text).font(Gno.font(12.5)).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8) }
                Spacer(minLength: 8)
                Icon("chevron.right", size: 14).opacity(0.75)
            }
            .padding(.horizontal, 14).frame(height: 56).background(hover ? Gno.faint : Color.clear).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
    }
}

// MARK: - Tools

struct GnomeTools: View {
    var body: some View {
        let g = ToolGroup.all
        ScrollView {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) { group(g[0]); group(g[2]).padding(.top, 10) }
                VStack(alignment: .leading, spacing: 12) { group(g[1]); group(g[3]).padding(.top, 10) }
            }
            .frame(maxWidth: 860).padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 24).frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder private func group(_ g: ToolGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Gno.caps(g.title)).font(Gno.font(14.5, bold: true)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(g.items) { t in
                    ToolTile(item: t)
                    if t.id != g.items.last?.id { Rectangle().fill(Theme.stroke).frame(height: 1) }
                }
            }
            .gnomeCard()
        }
    }
}
