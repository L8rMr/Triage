import SwiftUI
import Charts

/// Home: how the computer is doing in one sentence, what needs you, and the four things people come for.
struct HomeScreen: View {
    @ObservedObject private var custom = ThemeModel.shared      // redraw when tiles are shown or hidden
    @Environment(\.horizontalSizeClass) private var hsc
    @EnvironmentObject var link: MacLink
    @State private var glance: Glance?
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .title) private var big: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize
    var go: (Pane) -> Void = { _ in }

    /// Same rule as the Heart screen: a dropped or reconnecting link means these are the last real numbers.
    private var offline: Bool { link.reconnecting || link.phase != .ready }

    /// Before the first reading: made-up numbers in the right shapes, drawn redacted, so nothing reads "0 bpm".
    private static let sample = Vitals(t: 0, bpm: 72, cpu: 12, memUsed: 9e9, memTotal: 16e9, swap: 1e9, diskFree: 240e9, diskTotal: 500e9)
    private var shown: Vitals { link.vitals ?? Self.sample }
    private var waiting: RedactionReasons { link.vitals == nil ? .placeholder : [] }

    private var columnCount: Int { width > 1000 ? 3 : width > 640 ? 2 : 1 }
    @ObservedObject private var asks = AskCenter.shared
    @ObservedObject private var pro = Pro.shared
    @State private var askSleep = false
    @State private var showComputers = false
    @State private var error: String?

    private var attention: Attention? {
        guard !offline, let v = link.vitals else { return nil }
        return Attention.pick(diskUsed: v.diskTotal > 0 ? 1 - v.diskFreeFraction : 0, memUsed: v.memFraction,
                              topApp: v.top?.filter { $0.system != true }.max { $0.memory < $1.memory }?.name,
                              battery: v.battery?.percent, onPower: v.battery?.onAC ?? true)
    }
    private var needs: Int { asks.everything.count + (attention == nil ? 0 : 1) }

    // MARK: What needs you

    /// Each with the button that deals with it. Nothing here when all is well.
    @ViewBuilder private var needsYou: some View {
        ForEach(asks.everything, id: \.ask.id) { w in
            need("bell", .phosphor, w.ask.kind == "permission" ? "\(w.ask.from) is waiting" : w.ask.title,
                 [w.ask.about?.isEmpty == false ? "It wants to: \(w.ask.about ?? "")." : w.ask.kind == "permission" ? w.ask.headline.replacingOccurrences(of: "\(w.ask.from) wants", with: "It wants") + (w.ask.place.map { " in \($0)" } ?? "") + "." : nil,
                  Links.shared.live.count > 1 ? "On \(Computers.display(w.computer))." : nil].compactMap { $0 }.joined(separator: " ")) {
                // never Approve here: the whole request has to be read first
                Button("Review") { asks.open = .init(id: w.ask.id, computer: w.computer) }.buttonStyle(MainButton())
            }
        }
        switch attention {
        case .disk:
            need("internaldrive", .amber, "Storage is almost full", "\(Fmt.bytes(link.vitals?.diskFree ?? 0)) free on \(Computers.display(link.macName)).") {
                NavigationLink("Free Up Space") { SpaceScreen() }.buttonStyle(MainButton(kind: asks.first == nil ? .main : .soft))
            }
        case .memory(let app):
            need("memorychip", .amber, "Memory is almost full", app.map { "\($0) is using the most." } ?? "Quitting an app you don't need helps.") {
                NavigationLink("See Running Apps") { AppsScreen(sort: "mem") }.buttonStyle(MainButton(kind: asks.first == nil ? .main : .soft))
            }
        case .battery(let p):
            need("battery.25percent", .amber, "Battery is at \(p)%", "Plug \(Computers.display(link.macName)) in soon.") { EmptyView() }
        case nil: EmptyView()
        }
    }

    private func need<B: View>(_ symbol: String, _ color: Color, _ title: String, _ line: String, @ViewBuilder _ button: () -> B) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(color).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.headline)
                        Text(line).font(.subheadline).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true)
                    }
                }
                button()
            }
        }
    }

    // MARK: The page

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 18) { header; needsYou }.padding(.horizontal, 16)
                if custom.shown("home.heart") { pulse.padding(.top, 10) }
                actions.padding(.horizontal, 16).padding(.top, 24)
                VStack(alignment: .leading, spacing: 12) {
                    levels
                    NotifyCard()
                    if let g = glance { more(g) }
                }
                .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 28)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .themeBackdrop()
        .navigationTitle("Home")
        .toolbarTitleDisplayMode(.inline)
        .tabTop("How \(Computers.display(link.macName)) is doing. Tap the pulse for its heart monitor, or Storage, Memory, and Battery for what's behind them. Anything that needs you comes first.")
        .confirmationDialog("Put \(Computers.display(link.macName)) to sleep?", isPresented: $askSleep, titleVisibility: .visible) {
            Button("Sleep") { Task { do { _ = try await link.call("sleepMac") } catch { self.error = error.localizedDescription } } }
        } message: { Text("The phone loses its connection until the \(W.mac) wakes up.") }
        .sheet(isPresented: $showComputers) { ComputersSheet { showComputers = false } }
        .alert("Couldn't do that", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .task {
            while !Task.isCancelled {
                if let d = try? await link.call("glance"), let g: Glance = decode(d) { glance = g }
                await asks.refresh(link)
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .refreshable {
            if let d = try? await link.call("glance"), let g: Glance = decode(d) { glance = g }
            await asks.refresh(link)
        }
    }

    /// The line on the page itself, edge to edge, with the word before the number. Tap: the heart monitor.
    private var pulse: some View {
        let v = link.vitals
        let lost = offline && v != nil
        let c: Color = lost ? Color.quiet : .pulse(v?.bpm ?? 60)
        return NavigationLink { HeartScreen() } label: {
            VStack(alignment: .leading, spacing: 4) {
                ECGView(bpm: v?.bpm ?? 60, color: c, flat: v == nil || lost, plain: true).frame(height: typeSize >= .accessibility1 ? 56 : 84)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(v == nil ? "Listening…" : lost ? "Not connected" : HomeWords.pulse(shown.bpm)).font(.headline).foregroundStyle(Color.primary)
                    if v != nil && !lost { Text("\(Int(shown.bpm.rounded())) bpm").font(.subheadline.monospacedDigit()).foregroundStyle(Color.quiet) }
                }
                .padding(.horizontal, 16)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(v == nil ? "Waiting for the first reading" : lost ? "Not connected. No live reading." : "\(HomeWords.pulse(shown.bpm)). \(Int(shown.bpm.rounded())) beats per minute.")
        .accessibilityHint("Opens the heart monitor")
        .accessibilityAddTraits(.isButton)
    }

    /// The four things people come for.
    private var actions: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize >= .accessibility1 ? 2 : 4), spacing: 16) {
            NavigationLink { AppsScreen() } label: { RoundAction(title: "Speed Up", symbol: "gauge.with.dots.needle.67percent") }
            NavigationLink { SpaceScreen() } label: { RoundAction(title: "Free Space", symbol: "internaldrive") }
            Button { showComputers = true } label: { RoundAction(title: "Volume", symbol: "speaker.wave.2") }
            Button { if Pro.allow("Tools") { askSleep = true } } label: { RoundAction(title: "Sleep", symbol: "moon") }.disabled(!link.canEdit || offline)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 560)
    }

    /// Storage, memory, and battery in one card, each opening what's behind it.
    private var levels: some View {
        let v = shown
        var rows = [
            Level(id: "storage", title: "Storage", value: "\(Fmt.bytes(v.diskFree)) free", f: 1 - v.diskFreeFraction,
                  stress: v.diskFreeFraction <= 0.05 ? 1 : v.diskFreeFraction <= 0.1 ? 0.65 : 0),
            Level(id: "memory", title: "Memory", value: "\(HomeWords.memory(v.memUsed, v.memTotal)) used", f: v.memFraction,
                  stress: v.memFraction >= 0.95 ? 1 : v.memFraction >= 0.9 ? 0.65 : 0),
        ]
        if let b = link.vitals?.battery {
            let how = b.charging ? ", charging" : b.onAC ? ", plugged in" : ""
            rows.append(Level(id: "battery", title: "Battery", value: "\(Int(b.percent))%\(how)", f: b.percent / 100, stress: b.onAC ? 0 : b.percent < 10 ? 1 : b.percent < 20 ? 0.65 : 0))
        }
        return levelCard(rows.filter { custom.shown("home.\($0.id)") })
    }
    private struct Level: Identifiable { let id: String, title: String, value: String; let f: Double, stress: Double }

    @ViewBuilder private func levelCard(_ on: [Level]) -> some View {
        if !on.isEmpty {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(on) { r in
                        NavigationLink {
                            switch r.id { case "storage": SpaceScreen(); case "memory": AppsScreen(sort: "mem"); default: AppsScreen() }
                        } label: {
                            VStack(spacing: 9) {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 8) { Text(r.title); Spacer(minLength: 4); Text(r.value).foregroundStyle(Color.quiet); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.quiet).accessibilityHidden(true) }
                                    VStack(alignment: .leading, spacing: 2) { Text(r.title); Text(r.value).foregroundStyle(Color.quiet) }.frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .monospacedDigit()
                                LevelLine(fraction: r.f, stress: r.stress)
                            }
                            .padding(.horizontal, 16).frame(minHeight: 60).padding(.vertical, 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 4)
                .redacted(reason: waiting)
            }
        }
    }

    /// The day so far, and the computer itself: nice to know, so it's lower down.
    @ViewBuilder private func more(_ g: Glance) -> some View {
        let all: [(String, AnyView)] = [
            ("screentime", AnyView(NavigationLink { AppsScreen() } label: { screenTimeTile(g) })),
            ("heartday", AnyView(NavigationLink { HistoryScreen() } label: { heartDayTile(g) })),
            ("uptime", AnyView(NavigationLink { StartupScreen() } label: { uptimeTile(g) })),
            ("computer", AnyView(NavigationLink { DrivesScreen() } label: { macTile(g) })),
        ] + (g.hungry.isEmpty ? [] : [("hungry", AnyView(NavigationLink { AppsScreen() } label: { hungryTile(g) }))])
        let on = all.filter { custom.shown("home.\($0.0)") }.map(\.1)
        if !on.isEmpty {
            GroupLabel("More about this computer").padding(.top, 16)
            grid(on, columnCount).buttonStyle(.plain)
        }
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
        let part = h < 5 ? "Good evening" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
        return name.isEmpty ? part : "\(part), \(name)"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting).font(.subheadline).foregroundStyle(Color.quiet)
            Headline(sentence)
            HeartbeatChips()
            if offline, let v = link.vitals {
                // not connected: what's below is the Mac's last real reading, so say how old it is
                Label {
                    Text("Last reading \(Date(timeIntervalSince1970: v.t), style: .relative) ago")
                } icon: { Image(systemName: "clock") }
                .font(.subheadline.weight(.medium)).foregroundStyle(Color.amber).padding(.top, 4)
            }
            // just paired: say now whether it'll work away from home, not later on a street corner
            if link.justPaired, let away = link.worksAway {
                Card(padding: 12) { ReachVerdict(away: away) { withAnimation(.snappy) { link.justPaired = false } } }
                    .padding(.top, 8)
            }
        }
        .padding(.top, 6)
    }

    /// One plain sentence: what needs you, or how it's doing.
    private var sentence: String {
        let v = link.vitals
        let busy = v?.factors?.max { $0.stress < $1.stress }
        return HomeWords.sentence(name: Computers.display(link.macName), needs: needs, connected: !offline, reading: v != nil,
                                  busy: (busy?.stress ?? 0) >= 0.75 ? busy?.cause ?? "" : nil)
    }

    // MARK: Tiles

    private func tile<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        Card(fill: true) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
                content()
                Spacer(minLength: 0)
            }
        }
        .contentShape(Rectangle())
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
        tile("Screen time today") {
            Text(Fmt.span(g.todayTotal)).font(.hero(big))
            let top = g.today.first?.secs ?? 1
            ForEach(g.today.prefix(5)) { a in
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text(a.name).font(.caption).lineLimit(1).frame(width: 92, alignment: .leading)
                        bar(a.secs / max(top, 1), color: .primary.opacity(0.75))
                        Text(Fmt.span(a.secs)).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet).frame(width: 52, alignment: .trailing)
                    }
                    // bigger text: name and time on one line, the bar under them, nothing cut off
                    VStack(alignment: .leading, spacing: 3) {
                        HStack { Text(a.name).font(.caption); Spacer(); Text(Fmt.span(a.secs)).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet) }
                        bar(a.secs / max(top, 1), color: .primary.opacity(0.75))
                    }
                }
            }
            Chart(g.week) { d in
                BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600))
                    .foregroundStyle(d.label == "Today" ? Color.primary.opacity(0.75) : Color.primary.opacity(0.2))
                    .cornerRadius(3)
            }
            .chartYAxis(.hidden)
            .frame(height: 70)
        }
    }

    private func heartDayTile(_ g: Glance) -> some View {
        tile("Heart, last 24 hours") {
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(g.heartAvg))").font(.hero(big))
                Text("bpm average").font(.caption).foregroundStyle(Color.quiet)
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
        return tile("Up and running") {
            Text(Fmt.span(up)).font(.hero(big))
            if let b = g.boot { Text("since \(Date(timeIntervalSince1970: b).formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(Color.quiet) }
            if let beats = g.beats { Text("≈ \(Int(beats).formatted()) heartbeats since then").font(.caption).foregroundStyle(Color.quiet) }
            Text(up > 14 * 86_400 ? "A restart would freshen things up." : "Fresh enough. No restart needed.").font(.caption).foregroundStyle(Color.quiet)
        }
    }

    private func macTile(_ g: Glance) -> some View {
        tile("Your \(W.mac)") {
            if let s = g.setup {
                let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: s), to: Date())
                Text("\(c.year ?? 0)y \(c.month ?? 0)m old").font(.hero(big)).lineLimit(1).minimumScaleFactor(0.6)
            }
            VStack(alignment: .leading, spacing: 3) {
                if let c = g.chip { Label(c, systemImage: "cpu").font(.caption) }
                if let m = g.memTotal { Label("\(Fmt.mem(m)) memory", systemImage: "memorychip").font(.caption) }
                if let o = g.os { Label(o, systemImage: "apple.logo").font(.caption) }
            }
            .foregroundStyle(Color.quiet)
        }
    }

    private func hungryTile(_ g: Glance) -> some View {
        tile("Hungriest this week") {
            let apps = g.hungry.filter { $0.system != true }
            if let first = apps.first {
                Text(first.name).font(.title3.weight(.bold))
                Text("busiest app \(Int(first.share * 100))% of the time").font(.caption).foregroundStyle(Color.quiet)
            }
            ForEach(apps.dropFirst().prefix(3)) { a in
                HStack { Text(a.name).font(.caption); Spacer(); Text("\(Int(a.share * 100))%").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet) }
            }
            if let sys = g.hungry.first(where: { $0.system == true }) {
                Text("\(W.os) itself (indexing, updates, backups) led \(Int(sys.share * 100))% of the time").font(.caption2).foregroundStyle(Color.quiet)
            }
        }
    }
}
