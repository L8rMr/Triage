import SwiftUI
import Charts

/// Home: how the computer is doing in one sentence, what needs you, and the four things people come for.
struct HomeScreen: View {
    @ObservedObject private var custom = ThemeModel.shared      // redraw when tiles are shown or hidden
    @EnvironmentObject var link: MacLink
    @State private var glance: Glance?
    @State private var width: CGFloat = 0
    var go: (Pane) -> Void = { _ in }

    /// Same rule as the Heart screen: a dropped or reconnecting link means these are the last real numbers.
    private var offline: Bool { link.reconnecting || link.phase != .ready }

    /// Before the first reading: made-up numbers in the right shapes, drawn redacted, so nothing reads "0 bpm".
    private static let sample = Vitals(t: 0, bpm: 72, cpu: 12, memUsed: 9e9, memTotal: 16e9, swap: 1e9, diskFree: 240e9, diskTotal: 500e9)
    private var shown: Vitals { link.vitals ?? Self.sample }

    @ObservedObject private var asks = AskCenter.shared
    @ObservedObject private var pro = Pro.shared
    @State private var askSleep = false
    @State private var showComputers = false
    @State private var error: String?
    @State private var place: Where?

    /// Where a tap on Home leads.
    enum Where: String, Identifiable { case apps, memory, space, history, startup, drives; var id: String { rawValue } }

    private var attention: Attention? {
        guard !offline, let v = link.vitals else { return nil }
        return Attention.pick(diskUsed: v.diskTotal > 0 ? 1 - v.diskFreeFraction : 0, memUsed: v.memFraction,
                              topApp: v.top?.filter { $0.system != true }.max { $0.memory < $1.memory }?.name,
                              battery: v.battery?.percent, onPower: v.battery?.onAC ?? true)
    }

    // MARK: What needs you

    /// Each with the button that deals with it. Nothing here when all is well.
    private var needs: [Need] {
        var out = asks.everything.map { w in
            // never Approve here: the whole request has to be read first
            Need(id: w.ask.id, icon: "ai", title: AskWords.title(w.ask),
                 line: [w.ask.place.map { "In \($0)." }, Links.shared.live.count > 1 ? "On \(Computers.display(w.computer))." : nil].compactMap { $0 }.joined(separator: " "),
                 warm: false, actions: AnyView(Button("Review") { asks.open = .init(id: w.ask.id, computer: w.computer) }.buttonStyle(MainButton())))
        }
        let first = asks.first == nil
        switch attention {
        case .disk:
            out.append(Need(id: "disk", icon: "storage", title: "Storage is almost full", line: "\(Fmt.bytes(link.vitals?.diskFree ?? 0)) free on \(Computers.display(link.macName)).", warm: true,
                            actions: AnyView(Button("Free Up Space") { place = .space }.buttonStyle(MainButton(kind: first ? .main : .soft)))))
        case .memory(let app):
            out.append(Need(id: "memory", icon: "memory", title: "Memory is almost full", line: app.map { "\($0) is using the most." } ?? "Quitting an app you don't need helps.", warm: true,
                            actions: AnyView(Button("See Apps") { place = .memory }.buttonStyle(MainButton(kind: first ? .main : .soft)))))
        case .battery(let p):
            out.append(Need(id: "battery", icon: "battery", title: "Battery is at \(p)%", line: "Plug \(Computers.display(link.macName)) in soon.", warm: true, actions: AnyView(EmptyView())))
        case nil: break
        }
        return out
    }

    // MARK: The page

    var body: some View {
        Page("Home", help: "How \(Computers.display(link.macName)) is doing. Tap the pulse for Heart, or Storage, Memory, and Battery for what's behind them. Anything that needs you comes first. The small mark on each line is where Triage speaks up.",
             header: false, plain: true) { HomeInside { m(openHeart: $0) } }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationDestination(item: $place) { p in
            switch p {
            case .apps: AppsScreen()
            case .memory: AppsScreen(sort: "mem")
            case .space: SpaceScreen()
            case .history: HistoryScreen()
            case .startup: StartupScreen()
            case .drives: DrivesScreen()
            }
        }
        .ask("Put \(Computers.display(link.macName)) to sleep?", isPresented: $askSleep) {
            Button("Sleep") { Task { do { _ = try await link.call("sleepMac") } catch { self.error = error.localizedDescription } } }
        } message: { Text("The phone loses its connection until the \(W.mac) wakes up.") }
        .skinSheet(isPresented: $showComputers) { ComputersSheet { showComputers = false } }
        .trouble($error)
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

    /// Everything Home knows, for the look to lay out.
    private func m(openHeart: @escaping () -> Void) -> HomeModel {
        let reading = PulseReading(bpm: link.vitals?.bpm ?? 60, live: link.vitals != nil && !offline), need = needs
        return HomeModel(
            computer: Computers.display(link.macName), greeting: greeting, sentence: sentence(need.count), connected: !offline, pulse: reading,
            line: { h in AnyView(PulseLine(reading: reading, size: h >= 60 ? .home : .small, height: h, open: openHeart)) }, openHeart: openHeart, needs: need,
            actions: [
                .init(id: "speedup", title: "Speed Up", icon: "speedup") { place = .apps },
                .init(id: "space", title: "Free Space", icon: "space") { place = .space },
                .init(id: "volume", title: "Volume", icon: "volume") { showComputers = true },
                .init(id: "sleep", title: "Sleep", icon: "sleep", enabled: link.canEdit && !offline) { if Pro.allow("Tools") { askSleep = true } },
            ],
            levels: levels(openHeart), tiles: glance.map(tiles) ?? [], news: AnyView(news), vitals: link.vitals, glance: glance, width: width)
    }

    /// Storage, memory, and battery, each opening what's behind it, with a mark where Triage speaks up.
    private func levels(_ openHeart: @escaping () -> Void) -> [HomeModel.Level] {
        let v = shown, disk = 1 - v.diskFreeFraction
        var rows = [
            HomeModel.Level(id: "storage", title: "Storage", icon: "storage", value: "\(Fmt.bytes(v.diskFree)) free", meter: Meter(fraction: disk, mark: 0.9, tone: disk >= 0.95 ? .warn : disk >= 0.9 ? .busy : .plain)) { place = .space },
            HomeModel.Level(id: "memory", title: "Memory", icon: "memory", value: "\(HomeWords.memory(v.memUsed, v.memTotal)) used", meter: Meter(fraction: v.memFraction, mark: 0.9, tone: v.memFraction >= 0.95 ? .warn : v.memFraction >= 0.9 ? .busy : .plain)) { place = .memory },
        ]
        if let b = link.vitals?.battery {
            let how = b.charging ? ", charging" : b.onAC ? ", plugged in" : ", not plugged in"
            rows.append(.init(id: "battery", title: "Battery", icon: "battery", value: "\(Int(b.percent))%\(how)", meter: Meter(fraction: b.percent / 100, mark: 0.1, tone: b.onAC ? .plain : b.percent <= 10 ? .warn : b.percent < 20 ? .busy : .plain)) { openHeart() })
        }
        return rows.filter { custom.shown("home.\($0.id)") }
    }

    /// The day so far, and the computer itself: nice to know, so it's lower down.
    private func tiles(_ g: Glance) -> [HomeModel.Tile] {
        var all = [
            HomeModel.Tile(id: "screentime", title: "Screen time today", content: AnyView(screenTime(g))) { place = .apps },
            HomeModel.Tile(id: "heartday", title: "Heart, last 24 hours", content: AnyView(heartDay(g))) { place = .history },
            HomeModel.Tile(id: "uptime", title: "Up and running", content: AnyView(uptime(g))) { place = .startup },
            HomeModel.Tile(id: "computer", title: "Your \(W.mac)", content: AnyView(computer(g))) { place = .drives },
        ]
        if !g.hungry.isEmpty { all.append(.init(id: "hungry", title: "Hungriest this week", content: AnyView(hungry(g))) { place = .apps }) }
        return all.filter { custom.shown("home.\($0.id)") }
    }

    @ViewBuilder private var news: some View {
        HeartbeatChips()
        if offline, let v = link.vitals {
            // not connected: what's below is the computer's last real reading, so say how old it is
            Label {
                Text("Last reading \(Date(timeIntervalSince1970: v.t), style: .relative) ago")
            } icon: { Icon("history") }
            .type(.subheadline.weight(.medium)).foregroundStyle(Color.amber)
        }
        // just paired: say now whether it'll work away from home, not later on a street corner
        if link.justPaired, let away = link.worksAway {
            Card(padding: 12) { ReachVerdict(away: away) { withAnimation(.snappy) { link.justPaired = false } } }
        }
        NotifyCard()
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let name = (link.info?.user ?? "").split(separator: " ").first.map(String.init) ?? ""
        let part = h < 5 ? "Good evening" : h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
        return name.isEmpty ? part : "\(part), \(name)"
    }

    /// One plain sentence: what needs you, or how it's doing.
    private func sentence(_ needs: Int) -> String {
        let v = link.vitals
        let busy = v?.factors?.max { $0.stress < $1.stress }
        return HomeWords.sentence(name: Computers.display(link.macName), needs: needs, connected: !offline, reading: v != nil,
                                  busy: (busy?.stress ?? 0) >= 0.75 ? busy?.cause ?? "" : nil)
    }

    // MARK: Tiles

    @ViewBuilder private func screenTime(_ g: Glance) -> some View {
        Text(Fmt.span(g.todayTotal)).modifier(BigFigure(size: 30))
        let top = g.today.first?.secs ?? 1
        ForEach(g.today.prefix(4)) { a in
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(a.name).type(.footnote).lineLimit(1); Spacer(); Text(Fmt.span(a.secs)).type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet) }
                MeterBar(a.secs / max(top, 1))
            }
        }
        Chart(g.week) { d in
            BarMark(x: .value("Day", d.label), y: .value("Hours", d.secs / 3600))
                .foregroundStyle(d.label == "Today" ? Color.phosphor : Skins.tokens.track)
                .cornerRadius(min(3, Skins.tokens.radius))
        }
        .chartYAxis(.hidden).chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Color.quiet) } }
        .frame(height: 74)
    }

    @ViewBuilder private func heartDay(_ g: Glance) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(Int(g.heartAvg))").modifier(BigFigure(size: 30))
            Text("bpm on average").type(.footnote).foregroundStyle(Color.quiet)
            Spacer()
            Text("highest \(Int(g.heartPeak))").type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet)
        }
        Chart(g.heart) { p in
            LineMark(x: .value("Time", Date(timeIntervalSince1970: p.t)), y: .value("bpm", p.bpm))
                .foregroundStyle(Color.phosphor).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 1.75))
        }
        .chartYScale(domain: 50...max(120, g.heartPeak + 10))
        .chartYAxis { AxisMarks(values: [60.0, 100.0]) { _ in AxisGridLine().foregroundStyle(Color.stroke); AxisValueLabel().foregroundStyle(Color.quiet) } }
        .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour()).foregroundStyle(Color.quiet) } }
        .frame(height: 100)
    }

    @ViewBuilder private func uptime(_ g: Glance) -> some View {
        let up = Date().timeIntervalSince1970 - (g.boot ?? Date().timeIntervalSince1970)
        Text(Fmt.span(up)).modifier(BigFigure(size: 30))
        Group {
            if let b = g.boot { Text("Since \(Date(timeIntervalSince1970: b).formatted(date: .abbreviated, time: .shortened))") }
            if let beats = g.beats { Text("About \(Int(beats).formatted()) heartbeats since then") }
            Text(up > 14 * 86_400 ? "A restart would freshen things up." : "Fresh enough. No restart needed.")
        }
        .type(.footnote).foregroundStyle(Color.quiet)
    }

    @ViewBuilder private func computer(_ g: Glance) -> some View {
        if let s = g.setup {
            let c = Calendar.current.dateComponents([.year, .month], from: Date(timeIntervalSince1970: s), to: Date())
            Text("\(c.year ?? 0)y \(c.month ?? 0)m old").modifier(BigFigure(size: 30)).lineLimit(1).minimumScaleFactor(0.6)
        }
        VStack(alignment: .leading, spacing: 3) {
            if let c = g.chip { Label(c, symbol: "processor") }
            if let m = g.memTotal { Label("\(Fmt.mem(m)) memory", symbol: "memory") }
            if let o = g.os { Label(o, symbol: "computer") }
        }
        .type(.footnote).foregroundStyle(Color.quiet)
    }

    @ViewBuilder private func hungry(_ g: Glance) -> some View {
        let apps = g.hungry.filter { $0.system != true }
        if let first = apps.first {
            Text(first.name).type(.title3)
            Text("Busiest app \(Int(first.share * 100))% of the time").type(.footnote).foregroundStyle(Color.quiet)
        }
        ForEach(apps.dropFirst().prefix(3)) { a in
            HStack { Text(a.name); Spacer(); Text("\(Int(a.share * 100))%").monospacedDigit().foregroundStyle(Color.quiet) }.type(.footnote)
        }
        if let sys = g.hungry.first(where: { $0.system == true }) {
            Text("\(W.os) itself (indexing, updates, backups) led \(Int(sys.share * 100))% of the time.").type(.caption2).foregroundStyle(Color.quiet)
        }
    }
}

/// Inside the page, where opening Heart is known: the look's own Home, or the shared one.
private struct HomeInside: View {
    let model: (@escaping () -> Void) -> HomeModel
    init(_ model: @escaping (@escaping () -> Void) -> HomeModel) { self.model = model }
    @Environment(\.openHeart) private var openHeart
    var body: some View {
        let m = model(openHeart)
        Worn { s in if let own = s.home(m) { own } else { HomeLayout(m: m) } }
    }
}

/// The shared arrangement: sentence, pulse, four actions, three lines, then the rest. A look without its own Home gets this.
struct HomeLayout: View {
    let m: HomeModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var custom = ThemeModel.shared
    private var pad: CGFloat { Skins.tokens.pad }

    var body: some View {
        // a tall tile fits beside the levels only on a big screen; on a phone on its side it left a hole under them
        let wide = m.width > 720, beside = m.width > 840
        VStack(alignment: .leading, spacing: 22) {
            Worn { s in
                s.header(Header(title: "Home", sentence: m.sentence, over: m.greeting, note: nil, home: true, root: true, pulse: custom.shown("home.heart") && m.needs.isEmpty ? m.pulse : nil, line: m.line))
            }
            if !m.needs.isEmpty {
                VStack(spacing: 12) { ForEach(m.needs) { n in Worn { $0.need(n) } } }.padding(.horizontal, pad)
                if custom.shown("home.heart") {
                    VStack(alignment: .leading, spacing: 8) {
                        m.line(84)
                        HStack(spacing: 10) { Text(m.pulse.word).type(.headline); if m.pulse.live { Text("\(m.pulse.number) bpm").type(.body.monospacedDigit()).foregroundStyle(Color.quiet) } }.padding(.horizontal, pad).accessibilityHidden(true)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) { m.news }.padding(.horizontal, pad)
            actions.padding(.horizontal, pad)
            if beside {
                HStack(alignment: .top, spacing: 16) { levels; if let t = m.tiles.first { tile(t) } }.padding(.horizontal, pad)
            } else { levels.padding(.horizontal, pad) }
            Worn { s in if let x = s.homeExtra(m) { x } }
            let rest = beside ? Array(m.tiles.dropFirst()) : m.tiles
            if !rest.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    GroupLabel("More about this computer")
                    if let g = m.glance { Text("You used it for \(Fmt.span(g.todayTotal)) today.").type(.body).foregroundStyle(Color.quiet) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: wide ? 2 : 1), spacing: 14) { ForEach(rest) { tile($0) } }.padding(.top, 4)
                }
                .padding(.horizontal, pad)
            }
        }
    }

    private var actions: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: typeSize >= .accessibility1 ? 2 : 4), spacing: 16) {
            ForEach(m.actions) { a in
                Button(action: a.go) { Worn { $0.round(RoundLook(title: a.title, icon: a.icon)) } }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: 560)
    }

    @ViewBuilder private var levels: some View {
        if !m.levels.isEmpty {
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(m.levels) { l in
                        Button(action: l.go) { LevelRow(title: l.title, value: l.value, meter: l.meter) }.buttonStyle(RowPress())
                            .modifier(Placed(first: l.id == m.levels.first?.id, last: l.id == m.levels.last?.id))
                    }
                }
                .redacted(reason: m.vitals == nil ? .placeholder : [])
            }
        }
    }

    private func tile(_ t: HomeModel.Tile) -> some View {
        Button(action: t.go) {
            Card(fill: true) {
                VStack(alignment: .leading, spacing: 8) { Text(t.title).type(.headline); t.content; Spacer(minLength: 0) }.multilineTextAlignment(.leading)
            }
        }
        .buttonStyle(PlainPress())
    }
}

/// A row's place, given by the look, for rows that aren't in a Section.
struct Placed: ViewModifier {
    let first: Bool, last: Bool
    func body(content: Content) -> some View { let c = AnyView(content); return Worn { $0.row(c, RowPlace(first: first, last: last)) } }
}

/// Name, value, and a bar with its mark. Who's behind it goes underneath.
struct LevelRow: View {
    let title: String, value: String
    var who: String? = nil
    let meter: Meter
    var arrow = true
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { Text(title).type(Skins.current.rowTitle).layoutPriority(1); Spacer(minLength: 4); Text(value).type(.body.monospacedDigit()).multilineTextAlignment(.trailing).foregroundStyle(Color.quiet); if arrow { Icon("forward").type(.footnote).foregroundStyle(Color.quiet) } }
                VStack(alignment: .leading, spacing: 2) { Text(title).type(Skins.current.rowTitle); Text(value).type(.body.monospacedDigit()).foregroundStyle(Color.quiet) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            MeterBar(meter)
            if let who, !who.isEmpty { Text(who).type(.footnote).foregroundStyle(Color.quiet) }
        }
        .foregroundStyle(Color.ink).multilineTextAlignment(.leading).accessibilityElement(children: .combine)
        .accessibilityValue(meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? "")
    }
}
