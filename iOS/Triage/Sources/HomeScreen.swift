import SwiftUI
import Charts

/// The Mac's Home "At a Glance" dashboard, on the phone.
struct HomeScreen: View {
    @ObservedObject private var custom = ThemeModel.shared      // redraw when tiles are shown or hidden
    @Environment(\.horizontalSizeClass) private var hsc
    @EnvironmentObject var link: MacLink
    @State private var glance: Glance?
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 30
    @ScaledMetric(relativeTo: .largeTitle) private var heartBig: CGFloat = 38
    @Environment(\.dynamicTypeSize) private var typeSize
    var go: (Pane) -> Void = { _ in }

    /// Same rule as the Heart screen: a dropped or reconnecting link means these are the last real numbers.
    private var offline: Bool { link.reconnecting || link.phase != .ready }

    /// Before the first reading: made-up numbers in the right shapes, drawn redacted, so nothing reads "0 bpm".
    private static let sample = Vitals(t: 0, bpm: 72, cpu: 12, memUsed: 9e9, memTotal: 16e9, swap: 1e9, diskFree: 240e9, diskTotal: 500e9)
    private var shown: Vitals { link.vitals ?? Self.sample }
    private var waiting: RedactionReasons { link.vitals == nil ? .placeholder : [] }

    private var columnCount: Int { width > 1000 ? 3 : width > 640 ? 2 : 1 }
    /// The numbers you check most sit two by two on a phone, so they're all on the first screen. Large text keeps one
    /// per row.
    private var pairs: Bool { columnCount == 1 && width >= 350 && typeSize < .xxLarge }

    private var attention: Attention? {
        guard !offline, let v = link.vitals else { return nil }
        return Attention.pick(diskUsed: v.diskTotal > 0 ? 1 - v.diskFreeFraction : 0, memUsed: v.memFraction,
                              topApp: v.top?.filter { $0.system != true }.max { $0.memory < $1.memory }?.name,
                              battery: v.battery?.percent, onPower: v.battery?.onAC ?? true)
    }

    /// The one thing worth doing something about, with the button that does it. Nothing here when all is well.
    @ViewBuilder private var attentionCard: some View {
        switch attention {
        case .disk(let used):
            Button { go(.tools) } label: { attentionRow("internaldrive.fill", "The disk is \(used)% full", "Free up space") }.buttonStyle(.plain)
        case .memory(let app):
            NavigationLink { AppsScreen(sort: "mem") } label: {
                attentionRow("memorychip.fill", app.map { "Memory is nearly full. \($0) is using the most" } ?? "Memory is nearly full", "See apps")
            }
            .buttonStyle(.plain)
        case .battery(let p): attentionRow("battery.25percent", "The battery is at \(p)%. Plug it in soon", nil)
        case nil: EmptyView()
        }
    }
    private func attentionRow(_ symbol: String, _ text: String, _ cta: String?) -> some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Color.amber).accessibilityHidden(true)
                Text(text).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let cta { Text(cta).font(.subheadline.weight(.semibold)).foregroundStyle(ThemeModel.shared.buttonTint) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Tiles in reading order, paired so neighbours are similar in size.
    private var tiles: (now: [AnyView], more: [AnyView]) {
        let th = ThemeModel.shared
        var t: [AnyView] = []
        func add(_ id: String, _ v: AnyView) { if th.shown("home.\(id)") { t.append(v) } }
        add("heart", AnyView(NavigationLink { HeartScreen() } label: { heartTile }.buttonStyle(.plain)))
        add("storage", AnyView(storageTile))
        add("memory", AnyView(NavigationLink { AppsScreen(sort: "mem") } label: { memoryTile }.buttonStyle(.plain).accessibilityHint("Shows which apps use the most memory")))
        if link.vitals?.battery != nil { add("battery", AnyView(batteryTile)) }
        let now = t
        t = []
        if let g = glance {
            add("screentime", AnyView(screenTimeTile(g))); add("heartday", AnyView(heartDayTile(g)))
            add("uptime", AnyView(uptimeTile(g))); add("computer", AnyView(macTile(g)))
            if !g.hungry.isEmpty { add("hungry", AnyView(hungryTile(g))) }
        }
        return (now, t)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                attentionCard
                let all = tiles
                if pairs {
                    VStack(spacing: 14) {
                        // an odd one out (a desktop computer has no battery) goes first, full width
                        let odd = all.now.count % 2
                        ForEach(0..<odd, id: \.self) { all.now[$0] }
                        grid(Array(all.now.dropFirst(odd)), 2)
                        grid(all.more, 1)
                    }
                } else {
                    grid(all.now + all.more, columnCount)
                }
            }
            .padding(16)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .themeBackdrop()
        .navigationTitle("Home")
        .helpTip("Your \(W.mac) at a glance: heart rate (how hard it's working), storage, memory, and battery. Tap a tile for details. Amber “last reading” means you're offline and these numbers are old.")
        .navigationBarTitleDisplayMode(.inline)
        // the phone shows the computer under the title on every screen (NowViewing); the iPad's sidebar lists them
        .task {
            while !Task.isCancelled {
                if let d = try? await link.call("glance"), let g: Glance = decode(d) { glance = g }
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .refreshable { if let d = try? await link.call("glance"), let g: Glance = decode(d) { glance = g } }
    }

    /// A real grid: every tile in a row stretches to the tallest one, so edges line up.
    private func grid(_ all: [AnyView], _ n: Int) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 14) {
            ForEach(Array(stride(from: 0, to: all.count, by: n)), id: \.self) { start in
                GridRow {
                    ForEach(0..<n, id: \.self) { i in
                        if start + i < all.count {
                            all[start + i].frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        } else {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let name = (link.info?.user ?? "").split(separator: " ").first.map(String.init) ?? ""
        let part = h < 5 ? "Still up" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
        return name.isEmpty ? part : "\(part), \(name)"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.caption).foregroundStyle(.secondary)
            Text(greeting).font(.largeTitle.weight(.bold))
            Text(statusLine).font(.subheadline).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
            HeartbeatChips()
            if offline, let v = link.vitals {
                // not connected: what's below is the Mac's last real reading, so say how old it is
                Label {
                    Text("Not connected · last reading \(Date(timeIntervalSince1970: v.t), style: .relative) ago")
                } icon: { Image(systemName: "clock.badge.exclamationmark") }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.amber)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color.amber.opacity(0.12), in: Capsule())
            }
            // just paired: say now whether it'll work away from home, not later on a street corner
            if link.justPaired, let away = link.worksAway {
                Card(padding: 12) { ReachVerdict(away: away) { withAnimation(.snappy) { link.justPaired = false } } }
                    .padding(.top, 8)
            }
        }
    }

    private var statusLine: String {
        guard let v = link.vitals else { return "Listening for \(link.macName)…" }
        if (v.factors?.map(\.stress).max() ?? 0) < 0.3 { return "\(link.macName) is running easy. Nothing needs you right now." }
        if let f = v.factors?.max(by: { $0.stress < $1.stress }), let c = f.cause, !c.isEmpty { return "\(f.label) is busy. \(c) is doing the most." }
        return "\(link.macName) is working, but nothing's urgent."
    }

    // MARK: Tiles

    private func tile<C: View>(_ title: String, _ symbol: String, tint: Color, action: (() -> Void)? = nil, @ViewBuilder _ content: () -> C) -> some View {
        Card(fill: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(title.uppercased(), systemImage: symbol).font(.caption.weight(.bold)).foregroundStyle(tint)
                    Spacer()
                    if let action {
                        Button(action: action) {
                            Image(systemName: "arrow.up.right").font(.caption.weight(.bold))
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .padding(-14)                      // a 44 pt target without making the header taller
                        .accessibilityLabel("Open \(title)")
                    }
                }
                content()
                Spacer(minLength: 0)
            }
        }
    }

    private var heartTile: some View {
        let v = link.vitals
        let lost = offline && v != nil
        let c = lost ? Color.amber : Color.pulse(v?.bpm ?? 60)
        return tile("Heart", "heart.fill", tint: c, action: nil) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(lost ? "---" : "\(Int(shown.bpm.rounded()))").font(.hero(heartBig)).foregroundStyle(c)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .redacted(reason: waiting)
                Text("bpm").font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if !pairs || lost { Text(lost ? "LEADS OFF" : v?.status ?? "").font(lost ? Font.caption.weight(.bold).monospaced() : Font.subheadline.weight(.semibold))
                    .foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.5) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(v == nil ? "Waiting for the first reading" : lost ? "Leads off. No live reading." : "Heart rate \(Int(shown.bpm.rounded())) beats per minute, \(v?.status ?? "")")
            ECGView(bpm: v?.bpm ?? 60, color: c, flat: v == nil || lost)
                .frame(height: typeSize >= .accessibility1 ? 40 : 54)
        }
    }

    private var storageTile: some View {
        let v = shown
        let used = 1 - v.diskFreeFraction
        let stress = max(0, used - 0.3) / 0.65
        return tile("Storage", "internaldrive.fill", tint: .vital(stress), action: { go(.tools) }) {
            Group {
                Text(Fmt.bytes(v.diskFree)).font(.hero(big)).lineLimit(1).minimumScaleFactor(0.6)
                Text("free of \(Fmt.bytes(v.diskTotal))").font(.caption).foregroundStyle(.secondary)
                bar(used, stress: stress)
            }
            .redacted(reason: waiting)
        }
    }

    private var memoryTile: some View {
        let v = shown
        let stress = max(0, v.memFraction - 0.4) / 0.55
        return tile("Memory", "memorychip.fill", tint: .vital(stress)) {
            Group {
                Text(Fmt.mem(v.memUsed)).font(.hero(big)).lineLimit(1).minimumScaleFactor(0.6)
                Text("of \(Fmt.mem(v.memTotal))\((v.swap ?? 0) > 0 ? " · swap \(Fmt.mem(v.swap ?? 0))" : "")").font(.caption).foregroundStyle(.secondary)
                bar(v.memFraction, stress: stress)
            }
            .redacted(reason: waiting)
        }
    }

    /// A level bar. `stress` picks the color (or, on System 7, the dither pattern); `color` overrides it.
    private func bar(_ f: Double, stress: Double = 0, color: Color? = nil) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                VitalFill(stress: stress, color: color).frame(width: max(6, g.size.width * min(max(f, 0), 1))).clipShape(Capsule())
            }
        }
        .frame(height: 7)
    }

    private func screenTimeTile(_ g: Glance) -> some View {
        tile("Screen time today", "hourglass", tint: .phosphor) {
            Text(Fmt.span(g.todayTotal)).font(.hero(big))
            let top = g.today.first?.secs ?? 1
            ForEach(g.today.prefix(5)) { a in
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(a.name).font(.caption).lineLimit(1).frame(width: 92, alignment: .leading)
                        bar(a.secs / max(top, 1), color: .phosphor)
                        Text(Fmt.span(a.secs)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
                    }
                    // bigger text: name and time on one line, the bar under them, nothing cut off
                    VStack(alignment: .leading, spacing: 3) {
                        HStack { Text(a.name).font(.caption); Spacer(); Text(Fmt.span(a.secs)).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                        bar(a.secs / max(top, 1), color: .phosphor)
                    }
                }
            }
            Chart(g.week) { d in
                BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600))
                    .foregroundStyle(d.label == "Today" ? Color.phosphor : Color.phosphor.opacity(0.35))
                    .cornerRadius(3)
            }
            .chartYAxis(.hidden)
            .frame(height: 70)
        }
    }

    private func heartDayTile(_ g: Glance) -> some View {
        tile("Heart, last 24 hours", "waveform.path.ecg", tint: .phosphor) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(g.heartAvg))").font(.hero(big))
                Text("bpm average").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("peak \(Int(g.heartPeak))").font(.caption.monospacedDigit()).foregroundStyle(Color.pulse(g.heartPeak))
            }
            Chart(g.heart) { p in
                AreaMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("bpm", p.bpm))
                    .foregroundStyle(LinearGradient(colors: [Color.phosphor.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("bpm", p.bpm))
                    .foregroundStyle(Color.phosphor).interpolationMethod(.monotone)
            }
            .chartYScale(domain: 50...max(120, g.heartPeak + 10))
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()) } }
            .frame(height: 90)
        }
    }

    private func uptimeTile(_ g: Glance) -> some View {
        let up = Date().timeIntervalSince1970 - (g.boot ?? Date().timeIntervalSince1970)
        return tile("Up and running", "power", tint: .phosphor) {
            Text(Fmt.span(up)).font(.hero(big))
            if let b = g.boot { Text("since \(Date(timeIntervalSince1970: b).formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary) }
            if let beats = g.beats { Text("≈ \(Int(beats).formatted()) heartbeats since then").font(.caption).foregroundStyle(Color.phosphor) }
            Text(up > 14 * 86_400 ? "A restart would freshen things up." : "Fresh enough. No restart needed.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func macTile(_ g: Glance) -> some View {
        tile("Your \(W.mac)", W.symbol, tint: .phosphor) {
            if let s = g.setup {
                let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: s), to: Date())
                Text("\(c.year ?? 0)y \(c.month ?? 0)m old").font(.hero(big)).lineLimit(1).minimumScaleFactor(0.6)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let c = g.chip { Label(c, systemImage: "cpu").font(.caption) }
                if let m = g.memTotal { Label("\(Fmt.mem(m)) memory", systemImage: "memorychip").font(.caption) }
                if let o = g.os { Label(o, systemImage: "apple.logo").font(.caption) }
            }
            .foregroundStyle(.secondary)
        }
    }

    private func hungryTile(_ g: Glance) -> some View {
        tile("Hungriest this week", "flame.fill", tint: .amber) {
            let apps = g.hungry.filter { $0.system != true }
            if let first = apps.first {
                Text(first.name).font(.title3.weight(.bold))
                Text("busiest app \(Int(first.share * 100))% of the time").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(apps.dropFirst().prefix(3)) { a in
                HStack { Text(a.name).font(.caption); Spacer(); Text("\(Int(a.share * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
            if let sys = g.hungry.first(where: { $0.system == true }) {
                Text("\(W.os) itself (indexing, updates, backups) led \(Int(sys.share * 100))% of the time").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var batteryTile: some View {
        if let b = link.vitals?.battery {
            tile("Battery", "battery.100percent", tint: b.percent < 20 && !b.onAC ? .coral : .phosphor) {
                Text("\(Int(b.percent))%").font(.hero(big))
                Text([b.charging ? "Charging" : b.onAC ? "Plugged in" : "On battery",
                      b.health.flatMap { $0 > 0 ? "health \(Int($0))%" : nil },
                      b.cycles.flatMap { $0 > 0 ? "\($0) cycles" : nil }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                bar(b.percent / 100, stress: b.percent < 20 && !b.onAC ? 1 : 0, color: ThemeModel.current.oneBit ? nil : b.percent < 20 && !b.onAC ? .coral : .phosphor)
            }
        }
    }
}
