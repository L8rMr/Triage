import SwiftUI
import AppKit
import Combine

/// The date and a greeting, what needs you, three big numbers, and the day at a glance. Each part keeps its own readings, so a new
/// heartbeat redraws one card and not the page.
struct ClHome: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ClHello()
                if HomeNotices.any { HomeNotices() }
                if store.shown("home.vitals") { ClVitals() }
                if store.shown("home.day") || store.shown("home.mac") { glance }
                if store.shown("home.recent") || store.shown("home.downloads") { yours }
                if store.shown("home.pinned") { ClJump() }
            }
            .padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { HomeModel.shared.load() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { HomeModel.shared.load() } } }
    }

    private var glance: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("At a glance")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300 * Cl.grow), spacing: 14, alignment: .top)], spacing: 14) {
                if store.shown("home.day") { ClScreenTime(); ClHeartDay() }
                if store.shown("home.mac") { ClUpTime(); ClYourMac(); ClHungriest(); ClBattery() }
            }
        }
    }
    private var yours: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Your files")
            HStack(alignment: .top, spacing: 14) {
                if store.shown("home.recent") { ClRecent() }
                if store.shown("home.downloads") { ClDownloads() }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - The greeting, and what needs you

private struct ClHello: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var all = false
    /// The advice only changes when it's really different and the last change was half a minute ago: the page never twitches while you read.
    @State private var tips: [Suggestion] = []
    @State private var changed = Date.distantPast
    private let clock = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    private var line: String {
        let n = needs.list.count
        if let h = monitor.heart, h.stress >= 0.65 { return h.diagnosis }
        return "Your Mac is running easy." + (n > 0 ? " " + Needs.sentence(n) : tips.isEmpty ? " Nothing needs you right now." : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Clock.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.ui(size: 13)).foregroundStyle(Theme.ink2)
                Text(Clock.greeting).font(.ui(size: 30, weight: .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(line).font(.ui(size: 14)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(needs.list.prefix(3)) { n in need(n) }
                if needs.list.count > 3 {
                    Button("See All in Alerts") { all = true }.buttonStyle(.quiet)
                        .popover(isPresented: $all, arrowEdge: .bottom) { AlertsList { all = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                }
                if needs.list.isEmpty { tip }
            }
            .frame(maxWidth: 900, alignment: .leading)
        }
        .onAppear { look(now: true) }
        .onReceive(clock) { _ in look(now: false) }
    }

    private func need(_ n: Need) -> some View {
        HStack(spacing: 12) {
            Image(systemName: n.symbol).font(.system(size: 15)).foregroundStyle(n.hot ? Theme.hot : Theme.accent).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(n.title).font(.ui(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 9).glass(12, .need)
    }

    /// One calm line, never more. The rest wait in a menu.
    private var tip: some View {
        HStack(spacing: 10) {
            if let t = tips.first {
                Image(systemName: t.symbol).font(.system(size: 13)).foregroundStyle(Theme.accent).frame(width: 18)
                Text(t.title).font(.ui(size: 13, weight: .semibold)).lineLimit(1).layoutPriority(1)
                Text(t.detail).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1).truncationMode(.tail).help(t.detail)
                Spacer(minLength: 8)
                if let label = t.actionLabel { Button(label) { run(t.action) }.controlSize(.small) }
                if tips.count > 1 {
                    Menu {
                        ForEach(tips.dropFirst()) { o in
                            Button(o.title + (o.actionLabel.map { ": " + $0 } ?? "")) { if o.actionLabel == nil { model.route = .heart } else { run(o.action) } }
                        }
                        Divider()
                        Button("Open Heart") { model.route = .heart }
                    } label: { Text("\(tips.count - 1) More") }
                    .menuIndicator(.hidden).fixedSize().controlSize(.small)
                }
            } else {
                Image(systemName: "checkmark.circle").font(.system(size: 13)).foregroundStyle(Theme.good).frame(width: 18)
                Text("Nothing to fix right now").font(.ui(size: 13)).foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, 12).padding(.trailing, 8).frame(height: 36 * Cl.grow)          // the same height whatever it says: nothing below moves
        .background { ClPlate(radius: 10) }
    }

    private func look(now: Bool) {
        guard let h = monitor.heart else { return }
        let next = Array(Coach.suggestions(h, monitor.snap, apps: monitor.apps).prefix(6))
        guard next.map(\.id) != tips.map(\.id), now || Date().timeIntervalSince(changed) >= 30 else { return }
        tips = next; changed = Date()
    }
    private func run(_ a: Suggestion.Action) {
        switch a {
        case .quit(let app): monitor.quit(app); UndoCenter.shared.show("Asked \(app.name) to quit")
        case .route(let r): model.route = r
        case .openSettings(let u): if let url = URL(string: u) { NSWorkspace.shared.open(url) }
        case .none: break
        }
    }
}

// MARK: - Heart, storage, and memory

private struct ClVitals: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let s = monitor.snap, c = Beats.color(monitor.bpm)
        let free = Double(s.diskFree) / Double(max(s.diskTotal, 1)), tight = s.diskTotal > 0 && free < 0.12
        HStack(alignment: .top, spacing: 14) {
            card("Heart", "\(Int(monitor.bpm.rounded())) bpm", c, Cl.word(monitor.bpm), (monitor.heart?.stress ?? 0) >= 0.45 ? "See why" : "Open", { model.route = .heart }) {
                PulseLine(bpm: monitor.bpm, color: c, place: .home)
            }
            card("Storage", Fmt.gb(s.diskFree), tight ? Theme.hot : Theme.good, "free of \(Fmt.gb(s.diskTotal))", "Free up space", { model.route = .clean }) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Skins.current.palette.track)
                        Capsule().fill(tight ? Theme.hot : Theme.accent).frame(width: g.size.width * CGFloat(min(max(1 - free, 0), 1)))
                    }
                }
                .frame(height: 8)
            }
            card("Memory", Fmt.gb(s.memUsed, 2), s.memFraction > 0.85 ? Theme.warn : Cl.memory, "of \(Fmt.gb(s.memTotal)) · \(s.swapUsed == 0 ? "no swap" : "swap " + Fmt.gb(s.swapUsed, 1))", "See apps", { model.route = .apps }) {
                Sparkline(values: monitor.memHistory, maxValue: 100, color: Cl.memory)
            }
        }
    }

    private func card<E: View>(_ name: String, _ value: String, _ color: Color, _ note: String, _ way: String, _ go: @escaping () -> Void, @ViewBuilder _ picture: () -> E) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 8) {
                Heading(name)
                Text(value).font(.ui(size: 30, weight: .semibold, design: .monospaced)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                picture().frame(height: 30)      // one height for all three, so the words under them line up
                Text(note).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8)
                Text(way + " →").font(.ui(size: 12, weight: .semibold)).foregroundStyle(Theme.accent).lineLimit(1)
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading).clPlate().contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(value), \(note)").accessibilityAddTraits(.isButton).accessibilityAction(.default, go)
    }
}

// MARK: - At a glance

/// A card with a small label, and a big soft circle of its color in the corner.
private struct ClGlance<C: View>: View {
    let title: String, symbol: String, tint: Color
    var open: (() -> Void)? = nil
    @ViewBuilder let content: C

    var body: some View {
        if let open { Button(action: open) { face(true) }.buttonStyle(.plain) } else { face(false) }
    }
    private func face(_ leads: Bool) -> some View {
        let tall = 250 * Cl.grow, c = Skins.current.palette, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(tint).frame(width: 22, height: 22).background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).accessibilityHidden(true)
                Text(title.uppercased()).font(.ui(size: 10, weight: .semibold)).kerning(0.7).foregroundStyle(c.ink2).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if leads { Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(c.ink3).accessibilityHidden(true) }
            }
            content
        }
        .padding(16).frame(maxWidth: .infinity, minHeight: tall, maxHeight: tall, alignment: .topLeading)
        .background(alignment: .topTrailing) { ClGlow(tint: tint) }
        .background(c.raised).clipShape(shape).overlay(shape.strokeBorder(c.rule, lineWidth: 1))
        .environment(\.onRaised, true).contentShape(Rectangle())
    }
}
/// The circle: even in the middle, soft at its edge. Drawn as a gradient, never as a blur.
private struct ClGlow: View {
    let tint: Color
    var body: some View {
        Circle().fill(RadialGradient(stops: [.init(color: tint.opacity(0.17), location: 0), .init(color: tint.opacity(0.15), location: 0.6), .init(color: tint.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: 112))
            .frame(width: 224, height: 224).offset(x: 72, y: -82).allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct ClBig: View {
    let value: String
    var after = ""
    var size: CGFloat = 28
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.ui(size: size, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            if !after.isEmpty { Text(after).font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1) }
        }
    }
}

private struct ClScreenTime: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var time = AppTime.shared

    /// The last seven days, oldest first. In pictures, made-up ones.
    private var week: [(day: String, secs: Double)] {
        guard Shots.active else { return time.week.map { (day: $0.label, secs: $0.secs) } }
        let hours: [Double] = [6.2, 7.1, 5.4, 6.8, 4.1, 6.5, 1.6]
        return hours.enumerated().map { i, h in
            let d = Clock.now.addingTimeInterval(Double(i - 6) * 86_400)
            return (day: i == 6 ? "Today" : d.formatted(.dateTime.weekday(.abbreviated)), secs: h * 3600)
        }
    }

    var body: some View {
        let d = home.day, top = Array(d.top.prefix(3)), most = max(top.first?.secs ?? 1, 1), days = week
        ClGlance(title: "Screen time, last 24 hours", symbol: "hourglass", tint: Cl.screen, open: { model.route = .tool(.history) }) {
            ClBig(value: d.total < 60 ? "Just started" : Fmt.hours(d.total))
            if top.isEmpty { Text("Counting the apps you use from now on. Check back in a bit.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
            ForEach(top) { a in
                HStack(spacing: 8) {
                    Image(nsImage: MacFacts.icon(for: a.id)).resizable().frame(width: 18, height: 18).natural().accessibilityHidden(true)
                    Text(a.name).font(.ui(size: 12)).foregroundStyle(Theme.ink).lineLimit(1).frame(width: 96 * Cl.grow, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(LinearGradient(colors: [Cl.screen, Cl.screen.opacity(0.45)], startPoint: .leading, endPoint: .trailing)).frame(width: max(6, g.size.width * CGFloat(a.secs / most)))
                    }
                    .frame(height: 8)
                    Text(Fmt.hours(a.secs)).font(.ui(size: 11, design: .monospaced)).foregroundStyle(Theme.ink2).lineLimit(1).fixedSize().frame(width: 52 * Cl.grow, alignment: .trailing)
                }
            }
            if days.contains(where: { $0.secs > 0 }) { bars(days) }
        }
    }
    private func bars(_ days: [(day: String, secs: Double)]) -> some View {
        let most = max(days.map(\.secs).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(days.indices, id: \.self) { i in
                VStack(spacing: 4) {
                    UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4).fill(LinearGradient(colors: [Cl.screen, Cl.screen.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 26, height: max(2, 36 * CGFloat(days[i].secs / most)))
                    Text(days[i].day).font(.ui(size: 10)).foregroundStyle(Theme.ink2).lineLimit(1).fixedSize()
                }
                .frame(maxWidth: .infinity).help(Fmt.hours(days[i].secs))
            }
        }
        .frame(height: 52 * Cl.grow, alignment: .bottom).accessibilityHidden(true)
    }
}

private struct ClHeartDay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let d = home.day, enough = d.beats.count > 2, calm = Double(d.beats.filter { $0.bpm < 80 }.count) / Double(max(d.beats.count, 1))
        ClGlance(title: "Heart, last 24 hours", symbol: "waveform.path.ecg", tint: Theme.good, open: { model.route = .tool(.history) }) {
            if enough {
                ClBig(value: "\(Int(d.average.rounded()))", after: "bpm average")
                ClDayLine(day: d).frame(height: 62)
                ClHours(day: d)
                HStack(spacing: 18) {
                    stat("Calm", "\(Int((calm * 100).rounded()))%")
                    if let at = d.peakAt { stat("Peak", "\(Int(d.peak.rounded())) at \(Clock.time(at))") }
                }
            } else { ClHeartNow() }
        }
    }
    private func stat(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name.uppercased()).font(.ui(size: 10, weight: .semibold)).kerning(0.5).foregroundStyle(Theme.ink3)
            Text(value).font(.ui(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Theme.ink)
        }
    }
}
/// Until there's a day to show.
private struct ClHeartNow: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        ClBig(value: "\(Int(monitor.bpm.rounded()))", after: "bpm right now")
        PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: .home).frame(height: 40)
        Text("The day fills in as Triage listens.").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
    }
}
private struct ClDayLine: View {
    let day: HomeModel.Day
    var body: some View {
        let runs = day.runs(180), top = max(day.peak + 8, 100), color = Theme.good
        Canvas { ctx, size in
            func at(_ p: (x: Double, bpm: Double)) -> CGPoint { let v = min(max((p.bpm - 30) / (top - 30), 0), 1); return CGPoint(x: size.width * CGFloat(p.x), y: size.height * CGFloat(1 - v)) }
            for run in runs where run.count > 1 {
                var line = Path(); line.move(to: at(run[0]))
                for p in run.dropFirst() { line.addLine(to: at(p)) }
                var area = line
                area.addLine(to: CGPoint(x: at(run[run.count - 1]).x, y: size.height)); area.addLine(to: CGPoint(x: at(run[0]).x, y: size.height)); area.closeSubpath()
                ctx.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.4), color.opacity(0.02)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
private struct ClHours: View {
    let day: HomeModel.Day
    var body: some View {
        let marks = day.hours(0.06...0.94)
        GeometryReader { g in
            ForEach(marks.indices, id: \.self) { i in
                Text(marks[i].name).font(.ui(size: 10)).foregroundStyle(Theme.ink2).fixedSize().position(x: g.size.width * CGFloat(marks[i].x), y: g.size.height / 2)
            }
        }
        .frame(height: 12 * Cl.grow).padding(.top, -6).accessibilityHidden(true)
    }
}

/// How long since the last restart, and a count of heartbeats for the fun of it.
private struct ClUpTime: View {
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let up = Shots.active ? 3 * 86_400.0 + 7200 : MacFacts.uptime, days = up / 86_400, tired = days > 7
        let tint = tired ? Cl.heat : Theme.good, words = tired ? Theme.hot : Theme.good
        let beats = Int(up / 60 * max(monitor.bpm, 40))
        ClGlance(title: "Up and running", symbol: "power", tint: tint) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(tint.opacity(0.15), lineWidth: 8)
                    Circle().trim(from: 0, to: min(1, max(days / 14, 0.004))).stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                    Image(systemName: "power").font(.system(size: 16, weight: .bold)).foregroundStyle(tint)
                }
                .frame(width: 58, height: 58).padding(4).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    ClBig(value: MacFacts.span(up))
                    Text("since \(Clock.upSince.formatted(.dateTime.month(.abbreviated).day())) at \(Clock.time(Clock.upSince))").font(.ui(size: 12)).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Text("≈ \(beats.formatted()) heartbeats since then").font(.ui(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(words)
            Text(tired ? "A restart would clear out swap and stuck background work." : "Fresh enough. No restart needed.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            if tired { Button("Remind Me Tonight") { QuickFix.remindRestartTonight() }.controlSize(.small) }
        }
    }
}

/// The chip, the model, and the rest, with the sample Mac's own in pictures.
enum ClMac {
    static var chip: String { Shots.active ? "Apple M3 Pro" : MacFacts.chip }
    static var model: String { Shots.active ? "MacBook Pro" : MacFacts.model }
    static var cores: Int { Shots.active ? 12 : ProcessInfo.processInfo.activeProcessorCount }
    static var setUp: Date? { Shots.active ? Clock.now.addingTimeInterval(-446 * 86_400) : MacFacts.setupDate }
}

private struct ClYourMac: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let s = monitor.snap
        ClGlance(title: "Your Mac", symbol: "laptopcomputer", tint: Cl.mac, open: { model.route = .hardware }) {
            if let d = ClMac.setUp {
                let age = MacFacts.age(since: d)
                ClBig(value: age.prefix(1).uppercased() + age.dropFirst(), after: "old")
                Text("Set up \(d.formatted(date: .long, time: .omitted))").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            } else { ClBig(value: ClMac.model, size: 22) }
            VStack(alignment: .leading, spacing: 6) {
                fact("cpu", ClMac.chip)
                fact("memorychip", "\(Fmt.gb(s.memTotal)) memory · \(ClMac.cores) cores")
                fact("internaldrive", "\(Fmt.gb(s.diskTotal)) disk · \(Int(s.diskUsedFraction * 100))% used")
                fact("apple.logo", "\(MacFacts.macOS) · \(ClMac.model)")
            }
            .padding(.top, 2)
        }
    }
    private func fact(_ symbol: String, _ words: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Theme.ink2).frame(width: 16).accessibilityHidden(true)
            Text(words).font(.ui(size: 12)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// Which app most often had the Mac working hardest this week. Worked out when the log grows, not at every heartbeat.
private struct ClHungriest: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var log = HealthLog.shared

    private struct Week { var apps: [(name: String, part: Double)] = [], system = 0.0 }
    private var week: Week {
        if Shots.active { return Week(apps: [(name: "Xcode", part: 0.39), (name: "Safari", part: 0.16), (name: "Photos", part: 0.05)], system: 0.32) }
        let since = Date().addingTimeInterval(-7 * 86_400)
        // macOS is the operating system, not an app: its share is told by itself
        var counts: [String: Int] = [:], system = 0, all = 0
        for s in log.samples where s.t >= since {
            guard let t = s.top, !t.isEmpty else { continue }
            all += 1
            if MacFacts.isSystem(t) { system += 1 } else { counts[t == "VitalOS" ? "Triage" : t, default: 0] += 1 }      // the app's old name
        }
        guard all > 0 else { return Week() }
        let first = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(3)
        return Week(apps: first.map { (name: $0.key, part: Double($0.value) / Double(all)) }, system: Double(system) / Double(all))
    }
    private func picture(_ name: String, _ size: CGFloat) -> some View {
        let known = Shots.active ? SystemMonitor.shared.apps.first { $0.name == name }.map { Icons.icon(for: $0) } : nil
        return Image(nsImage: known ?? MacFacts.icon(named: name)).resizable().frame(width: size, height: size).accessibilityHidden(true)
    }

    var body: some View {
        let w = week
        ClGlance(title: "Hungriest this week", symbol: "flame.fill", tint: Cl.heat, open: { model.route = .apps }) {
            if let first = w.apps.first {
                HStack(spacing: 10) {
                    picture(first.name, 34)
                    VStack(alignment: .leading, spacing: 0) {
                        ClBig(value: first.name, size: 20)
                        Text("busiest app \(Int(first.part * 100))% of the time").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                    }
                }
                ForEach(w.apps.indices.dropFirst(), id: \.self) { i in
                    HStack(spacing: 8) {
                        picture(w.apps[i].name, 16)
                        Text(w.apps[i].name).font(.ui(size: 12)).foregroundStyle(Theme.ink).lineLimit(1)
                        Spacer(minLength: 8)
                        Text("\(Int(w.apps[i].part * 100))%").font(.ui(size: 11, design: .monospaced)).foregroundStyle(Theme.ink2)
                    }
                }
            } else {
                ClBig(value: "Nothing yet", size: 20)
                Text("Triage notes which app works your Mac hardest as the week goes on.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            if w.system > 0 {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "apple.logo").font(.system(size: 11)).foregroundStyle(Theme.ink2).frame(width: 16).accessibilityHidden(true)
                    Text("macOS itself (indexing, updates, and backups) led \(Int(w.system * 100))% of the time").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
        }
    }
}

private struct ClBattery: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @State private var detail: VitalID?
    var body: some View {
        if let b = monitor.snap.battery, b.cycles != nil || b.health != nil {
            let health = (b.health ?? 100) / 100, tint = health > 0.85 ? Theme.good : health > 0.75 ? Cl.network : Cl.heat
            ClGlance(title: "Battery", symbol: "battery.100.bolt", tint: tint, open: { detail = Readings.detail("battery") }) {
                ClBig(value: "\(Int(health * 100))%", after: "of its original capacity")
                if let c = b.cycles {
                    GeometryReader { g in
                        ZStack(alignment: .leading) { Capsule().fill(tint.opacity(0.15)); Capsule().fill(tint).frame(width: max(8, g.size.width * CGFloat(min(1, Double(c) / 1000)))) }
                    }
                    .frame(height: 8).accessibilityHidden(true)
                    Text("\(c) of about 1,000 charge cycles").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                }
                Text("\(Int(b.percent.rounded()))% now · \(b.charging ? "charging" : b.onAC ? "plugged in" : "not plugged in")").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
            }
            .vitalDetail($detail, monitor: monitor, model: model)
        }
    }
}

// MARK: - Your files

private struct ClRecent: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { model.route = .files } label: { Heading("Recent files").contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Files").padding(.bottom, 4)
            if home.recent.isEmpty { Text("Files you add or change show up here.").font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
            ForEach(home.recent) { f in
                Button { NSWorkspace.shared.open(f.url) } label: {
                    HStack(spacing: 10) {
                        FileIcon(url: f.url, folder: false, size: 18)
                        Text(f.name).font(.ui(size: 13)).foregroundStyle(Theme.ink).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(Clock.short(f.modified)).font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2).fixedSize()
                    }
                    .frame(minHeight: 26.d).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(f.name).recentMenu(f, model)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clPlate()
    }
}
private struct ClDownloads: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        let n = home.old.count
        VStack(alignment: .leading, spacing: 8) {
            Heading("Downloads")
            ClBig(value: n > 0 ? Fmt.gb(home.old.bytes, 1) : "All tidy")
            Text(n > 0 ? "\(n) file\(n == 1 ? "" : "s") you haven't opened in 90 days." : "Nothing old is waiting there.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2)
            Button("Tidy Downloads") { model.route = .tidy }
        }
        .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clPlate()
    }
}

// MARK: - Jump to

/// The quick actions, your pinned tools, and your folders, in small tiles.
private struct ClJump: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    var body: some View {
        let tools = pinned.split(separator: ",").compactMap { ToolID(rawValue: String($0)) }
        VStack(alignment: .leading, spacing: 10) {
            Heading("Jump to")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120 * Cl.grow), spacing: 12)], spacing: 12) {
                SpeedKey { ClJumpTile(title: "Speed Up", symbol: "speedometer") }.buttonStyle(.plain)
                VolumeKey { ClJumpTile(title: "Volume", symbol: "speaker.wave.2.fill") }.buttonStyle(.plain)
                Button { QuickAction.sleep() } label: { ClJumpTile(title: "Sleep", symbol: "moon.zzz.fill") }.buttonStyle(.plain).help("Rest until you're back")
                ForEach(tools) { t in
                    Button { model.route = t.route } label: { ClJumpTile(title: t.title, symbol: t.symbol) }.buttonStyle(.plain)
                        .rightClick {
                            Button("Open \(t.title)") { model.route = t.route }
                            Button("Take Off the Sidebar") { Favorites.remove(t.rawValue) }
                        }
                }
                ForEach(Places.favorites + model.pinned, id: \.path) { u in
                    Button { go(u) } label: { ClJumpTile(title: Places.name(u), symbol: Places.symbol(u)) }.buttonStyle(.plain)
                        .rightClick {
                            Button("Open") { go(u) }
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                            Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(u.path, forType: .string) }
                        }
                }
            }
        }
    }
    private func go(_ u: URL) { model.route = .files; model.active.go(u) }
}
private struct ClJumpTile: View {
    let title: String, symbol: String
    @State private var hover = false
    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.accent).frame(height: 20)
            Text(title).font(.ui(size: 11, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 58 * Cl.grow)
        .background { ClPlate(radius: 12, line: hover ? Theme.accent.opacity(0.45) : nil) }.contentShape(Rectangle()).onHover { hover = $0 }
    }
}
