import SwiftUI
import AppKit
import QuickLook

// MARK: - The top of a page

/// A sentence, one line under it, and what you can do at the right.
struct SlHead<T: View>: View {
    let title: String
    var under: Text? = nil
    /// What it's part of, when nothing in the tray says so.
    var over: String? = nil
    var pan: (icon: String, color: Color)? = nil
    @ViewBuilder let trailing: T
    @Environment(\.narrow) private var narrow
    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if let pan { SlPan(icon: pan.icon, symbol: "wrench.and.screwdriver", color: pan.color, side: 44).padding(.leading, 4) }
            VStack(alignment: .leading, spacing: 0) {
                if let over { Text(over).font(Sl.font(14, 8)).foregroundStyle(Sl.title) }
                Text(title).font(Sl.round(narrow || over != nil ? 26 : 32)).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let under { under.font(Sl.font(14)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}
struct SlHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(Sl.round(17)).foregroundStyle(Sl.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}
/// A line you can press: pink when it's chosen, with a dark edge.
struct SlLine<C: View>: View {
    var on = false
    var radius: CGFloat = 14
    let go: () -> Void
    @ViewBuilder let content: C
    @State private var hover = false
    var body: some View {
        Button(action: go) { content.background { SlPick(on: on, hover: hover, radius: radius) }.contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
struct SlPick: View {
    let on: Bool, hover: Bool
    var radius: CGFloat = 14
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        if on { shape.fill(Sl.pick).overlay { shape.strokeBorder(Sl.pickEdge, lineWidth: 2) } } else if hover { shape.fill(Sl.hover) }
    }
}
struct SlHair: View { var body: some View { Rectangle().fill(Sl.hair).frame(height: 1).padding(.horizontal, 8).accessibilityHidden(true) } }

/// Something waiting for you, on yellow.
struct SlNeed: View {
    let n: Need
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .circular)
        HStack(spacing: 15) {
            SlPan(icon: n.icon, symbol: n.symbol, color: Sl.pan(n.icon == "ai" ? "ai" : n.icon == "storage" ? "makeRoom" : "speedUp"))
            VStack(alignment: .leading, spacing: 0) {
                Text(n.title).font(Sl.font(14, 8)).foregroundStyle(Sl.ink).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(Sl.font(14)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { Needs.shared.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 56).background { shape.fill(Sl.needs); shape.strokeBorder(Sl.needsEdge, lineWidth: 2) }
    }
}

// MARK: - Home

struct SlHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var detail: VitalID?
    @State private var allNeeds = false

    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 820
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top
                    ForEach(needs.list.prefix(3)) { SlNeed(n: $0).padding(.top, 9) }
                    if needs.list.count > 3 {
                        Button("See All in Alerts") { allNeeds = true }.buttonStyle(.quiet).padding(.top, 8)
                            .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                    }
                    if HomeNotices.any { HomeNotices().padding(.top, 10) }
                    Button { model.route = .heart } label: { SlPulse(place: .home, height: mirror(g.size.height, slim), digits: slim ? 62 : 84) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.").padding(.top, 3)
                    meters(slim).padding(.top, 8)
                    palette(slim || Face.scale > 1.08).padding(.top, 13)
                }
                .padding(.horizontal, 26).padding(.top, 13).padding(.bottom, 13)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed()
    }
    /// As tall as the window leaves room for, so that all of Home shows at once when it can.
    private func mirror(_ h: CGFloat, _ slim: Bool) -> CGFloat {
        if slim { return 150 }
        let rest = 26 + 60 + CGFloat(min(3, needs.list.count)) * 65 + 27 + 62 + 201
        return min(208, max(156, h - rest))
    }

    private var top: some View {
        let calm = HeartWords.sentence(monitor), t = Clock.now
        let first = Text(calm.hasPrefix("Nothing") ? "Your Mac is running easy. " : calm + " ").font(Sl.font(14))
        let then = Text(needs.list.isEmpty ? "Nothing needs you." : Needs.sentence(needs.list.count)).font(Sl.font(14, 8))
        return SlHead(title: Clock.greeting, under: (first + then).foregroundStyle(Sl.ink)) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(t.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                Text(Clock.time(t))
            }
            .font(Sl.font(14)).foregroundStyle(Sl.dim).fixedSize()
        }
    }

    /// The two you'd act on have their buttons. With less room, or something past its mark, every reading gets a tube of its own.
    @ViewBuilder private func meters(_ slim: Bool) -> some View {
        let all = Readings.home(monitor, home, heat.celsius), calm = !slim && all.allSatisfy { $0.past == nil }
        if calm {
            HStack(spacing: 28) { ForEach(all.filter { $0.id != "battery" }) { r in meter(r, r.id == "storage" ? "Free Up Space" : "See Apps") } }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: slim ? 2 : 3), spacing: 8) {
                ForEach(all) { r in Button { OpenReading.home(r, model, $detail) } label: { meter(r, nil).contentShape(Rectangle()) }.buttonStyle(.plain) }
            }
        }
    }
    private func meter(_ r: Reading, _ button: String?) -> some View {
        let long = r.id == "storage" ? "\(r.amount) \(r.rest)" : r.id == "memory" ? "\(r.short) used" : r.amount
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(r.name).font(Sl.font(14, 8)).fixedSize()
                Spacer(minLength: 4)
                Text((button == nil ? r.short : long) + (r.past.map { ", " + $0 } ?? "")).font(Sl.font(14, r.past == nil ? 6 : 8)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Sl.ink)
            HStack(spacing: 12) {
                SlTube(value: r.value, mark: r.mark, ink: Sl.gloss(r.id))
                if let b = button { Button(b) { OpenReading.home(r, model, $detail) }.controlSize(.small).fixedSize() }
            }
        }
        .help(r.who).accessibilityElement(children: .combine).accessibilityLabel(r.name).accessibilityValue(r.spoken)
    }

    // MARK: The palette: four cards in a pink tray

    private func palette(_ slim: Bool) -> some View {
        let day = store.shown("home.day"), old = store.shown("home.downloads"), files = store.shown("home.recent"), shape = RoundedRectangle(cornerRadius: 22, style: .circular)
        return Group {
            if !day && !old && !files { EmptyView() }
            else {
                VStack(spacing: 8) {
                    if slim {
                        if day { HStack(spacing: 8) { cell { screen }; cell { hearts } }.fixedSize(horizontal: false, vertical: true) }
                        if old || files { HStack(spacing: 8) { if old { cell { downloads } }; if files { cell { recent } } }.fixedSize(horizontal: false, vertical: true) }
                    } else {
                        HStack(spacing: 8) {
                            if day { cell { screen }.frame(maxWidth: 218); cell { hearts }.frame(maxWidth: 222) }
                            if old { cell { downloads }.frame(maxWidth: 170) }
                            if files { cell { recent } }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(8)
                .background {
                    ZStack {
                        shape.fill(LinearGradient(colors: Sl.palette, startPoint: .topLeading, endPoint: .bottomTrailing))
                        shape.inset(by: 1.5).strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.1)), lineWidth: 1.5)
                        shape.strokeBorder(Sl.paletteEdge, lineWidth: 1.5)
                    }
                }
            }
        }
    }
    private func cell<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let inside = content()
        return inside.padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 170 * Sl.grow, maxHeight: .infinity, alignment: .topLeading)
            .background { ZStack { RoundedRectangle(cornerRadius: 15, style: .circular).fill(Sl.white); SlSunk(shape: RoundedRectangle(cornerRadius: 15, style: .circular), strength: 0.8) } }
    }
    private var screen: some View {
        let d = home.day, most = max(d.top.first?.secs ?? 1, 1), inks = ["heart", "files", "apps", "hardware"]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) { SlHeading("Screen time").lineLimit(1); Spacer(minLength: 0); Text(Fmt.hours(d.total)).font(Sl.font(14, 8)).fixedSize() }.padding(.bottom, 6)
            if d.top.isEmpty { Text("It fills in as you use this Mac.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true) }
            ForEach(Array(d.top.enumerated()), id: \.element.id) { i, a in
                HStack(spacing: 8) {
                    SlGemstone(color: Sl.pan(inks[i % 4]))
                    Text(a.name).font(Sl.font(14)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                    ZStack(alignment: .leading) { Capsule().fill(Sl.bar); Capsule().fill(Sl.pan(inks[i % 4])).frame(width: max(8, 52 * CGFloat(a.secs / most))) }.frame(width: 52, height: 9).accessibilityHidden(true)
                    Text(Fmt.hours(a.secs)).font(Sl.font(14, 8)).fixedSize().frame(width: 52 * Face.scale, alignment: .trailing)
                }
                .frame(minHeight: 30)
            }
        }
        .foregroundStyle(Sl.ink)
    }
    private var hearts: some View {
        Button { model.route = .tool(.history) } label: {
            VStack(alignment: .leading, spacing: 0) {
                SlHeading("Heart, last 24 hours").lineLimit(1).minimumScaleFactor(0.7)
                Text(line).font(Sl.font(13)).foregroundStyle(Sl.dim).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                SlHill(day: home.day).frame(height: 84)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Open Health History")
    }
    private var line: String {
        let d = home.day
        guard d.beats.count > 2, let at = d.peakAt else { return "It fills in as Triage listens." }
        return "\(Int(d.average.rounded())) average, \(Int(d.peak.rounded())) at \(Clock.time(at))"
    }
    private var downloads: some View {
        let n = home.old.count
        let said = n == 0 ? Text("Nothing old in there.") : Text(Fmt.gb(home.old.bytes, 1)).font(Sl.font(14, 8)) + Text(" in \(n) file\(n == 1 ? "" : "s") you haven’t opened in 90 days.")
        return VStack(alignment: .leading, spacing: 0) {
            SlHeading("Downloads").lineLimit(1)
            said.font(Sl.font(14)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 4).padding(.bottom, 12)
            Button("Tidy Downloads") { model.route = .tidy }.fixedSize()
        }
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.route = .files } label: { HStack { SlHeading("Recent files").lineLimit(1); Spacer(minLength: 0) }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Files").padding(.bottom, 4)
            if home.recent.isEmpty { Text("Files you add or change show up here.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true) }
            ForEach(home.recent) { f in
                SlLine(radius: 9, go: { NSWorkspace.shared.open(f.url) }) {
                    HStack(spacing: 6) {
                        Icon(kit: FileWords.icon(f.url.pathExtension), "doc", size: 20).foregroundStyle(Theme.accent)
                        Text(f.name).font(Sl.font(14)).foregroundStyle(Sl.ink).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text(Clock.short(f.modified)).font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize()
                    }
                    .frame(minHeight: 30)
                }
                .recentMenu(f, model)
            }
        }
    }
}

/// A little cut stone, for a color that means something.
struct SlGemstone: View {
    let color: Color
    var side: CGFloat = 13
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.23, style: .circular)
        ZStack { shape.fill(color); shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.75), location: 0), .init(color: .white.opacity(0), location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
            .frame(width: side, height: side).rotationEffect(.degrees(45)).frame(width: side * 1.3, height: side * 1.3).accessibilityHidden(true)
    }
}

/// The last 24 hours as a soft hill, with a gold stone on its highest moment.
struct SlHill: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, s in
            let runs = day.runs(30), all = runs.flatMap { $0 }, low = s.height - 2, top: CGFloat = 8
            guard let most = all.max(by: { $0.bpm < $1.bpm }) else { return }
            let floor = (all.map { $0.bpm }.min() ?? 50) - 22, roof = max(floor + 40, most.bpm)
            func at(_ q: (x: Double, bpm: Double)) -> CGPoint { CGPoint(x: 2 + CGFloat(q.x) * (s.width - 4), y: low - CGFloat((q.bpm - floor) / (roof - floor)) * (low - top)) }
            var line = Path(), hill = Path()
            for run in runs where run.count > 1 {
                let p = run.map(at)
                line.move(to: p[0]); hill.move(to: CGPoint(x: p[0].x, y: low)); hill.addLine(to: p[0])
                for i in 1..<p.count {
                    // level at each point, so the line rolls and never overshoots
                    let a = p[i - 1], b = p[i], mid = (a.x + b.x) / 2
                    line.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                    hill.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                }
                hill.addLine(to: CGPoint(x: p[p.count - 1].x, y: low)); hill.closeSubpath()
            }
            g.fill(hill, with: .color(Sl.hill))
            g.stroke(line, with: .color(Sl.rasp), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            let c = at(most), dot = Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10))
            g.fill(dot, with: .color(Color(kit: "#FFD36B"))); g.stroke(dot, with: .color(Sl.deep), lineWidth: 2)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Heart

struct SlHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 820, tall = mirror(g.size.height, slim)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SlHead(title: HeartWords.sentence(monitor), under: Text("Health \(HeartWords.health(monitor)) of 100. On for \(Clock.upFor).")) {
                        HStack(spacing: 10) {
                            if !slim { Button("Temperatures and Fans") { model.route = .tool(.sensors) }.fixedSize() }
                            Button("Health History") { model.route = .tool(.history) }.fixedSize()
                        }
                    }
                    SlPulse(place: .heart, height: tall, digits: slim ? 72 : 112).help("Your Mac's heart rate").padding(.top, 1)
                    SlHeading("What’s driving it").padding(.top, 12).padding(.bottom, 5)
                    let list = Readings.heart(monitor, home, heat.celsius)
                    VStack(spacing: 0) {
                        ForEach(list) { r in
                            SlLine(go: { detail = Readings.detail(r.id) }) { SlReading(r: r) }.accessibilityLabel(r.name).accessibilityValue(r.spoken)
                            if r.id != list.last?.id { SlHair() }
                        }
                    }
                    .padding(.horizontal, 6).padding(.vertical, 4).slPlate()
                    if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 16) }
                    HStack(alignment: .center, spacing: 10) {
                        Text("\(HeartWords.lately(monitor)). Under 100 is Calm, 100 to 139 is Busy, 140 and up is Working hard.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if slim { Button("Temperatures and Fans") { model.route = .tool(.sensors) }.fixedSize() }
                    }
                    .padding(.top, 14)
                }
                .padding(.horizontal, 26).padding(.vertical, 13)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed(apps: true)
    }
    /// All five readings show under it when the window is tall enough.
    private func mirror(_ h: CGFloat, _ slim: Bool) -> CGFloat {
        let rows: CGFloat = 260 * Sl.grow, least: CGFloat = slim ? 160 : 190
        return min(230, max(least, h - 172 - rows))
    }
}

/// Name, tube, what it says, who's behind it, and the arrow.
struct SlReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    var body: some View {
        let say = r.id == "storage" ? "\(r.amount) free" : r.id == "memory" ? r.short : r.amount, who = r.id == "storage" && r.who.isEmpty ? "of \(r.rest.replacingOccurrences(of: "free of ", with: ""))" : r.who
        HStack(spacing: 16) {
            Text(r.name).font(Sl.font(14, 8)).foregroundStyle(Sl.ink).lineLimit(1).frame(width: 82 * Face.scale, alignment: .leading)
            SlTube(value: r.value, mark: r.mark, ink: Sl.gloss(r.id)).frame(minWidth: 90, maxWidth: narrow ? .infinity : 300)
            Text(say + (r.past.map { ", " + $0 } ?? "")).font(Sl.font(14, 8)).foregroundStyle(Sl.ink).lineLimit(1).minimumScaleFactor(0.75).frame(width: (narrow ? 130 : 150) * Face.scale, alignment: .leading)
            if !narrow { Text(who).font(Sl.font(14)).foregroundStyle(Sl.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            Icon(kit: "chevron", "chevron.right", size: 18).foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 12).frame(minHeight: 51.d)
    }
}

// MARK: - Free Up Space

struct SlSpace: View {
    let p: SpaceFacts
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open: Set<String> = []
    private var found: String {
        if p.measuring { return "Looking for what could go." }
        return p.total == 0 ? "Nothing to clear. This disk is tidy." : "You could get \(Fmt.gb(p.total, 1)) back."
    }
    var body: some View {
        let s = monitor.snap, used = Int64(clamping: s.diskTotal) - Int64(clamping: s.diskFree), r = Readings.storage(monitor, HomeModel.shared)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SlHead(title: found, under: Text("Triage ticked what’s safe. The rest is your call.")) { Button("Measure Again", action: p.again).fixedSize() }
                SlTube(value: r.value, mark: r.mark).padding(.top, 14)
                HStack { Text("\(Fmt.gb(used)) used"); Spacer(minLength: 8); Text("\(Fmt.gb(s.diskFree)) free of \(Fmt.gb(s.diskTotal))") }.font(Sl.font(14)).foregroundStyle(Sl.dim).padding(.top, 3).padding(.bottom, 14)
                if let done = p.result { done.padding(.bottom, 14) }
                if !p.groups.isEmpty {
                    VStack(spacing: 0) { ForEach(p.groups) { t in row(t); if t.id != p.groups.last?.id { SlHair() } } }.padding(.horizontal, 6).padding(.vertical, 4).slPlate()
                }
                HStack(spacing: 14) {
                    Text("What you tick goes to the Trash first, and you can undo it. The Trash is never ticked for you.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text("\(Fmt.gb(p.ticked, 1)) ticked").font(Sl.font(14)).foregroundStyle(Sl.ink).fixedSize()
                    Button(action: p.clear) { HStack(spacing: 8) { Icon(kit: "space", "externaldrive.badge.minus", size: 22); Text(p.working ?? (p.ticked > 0 ? "Free Up \(Fmt.gb(p.ticked, 1))" : "Nothing Ticked")) } }
                        .buttonStyle(.main).controlSize(.large).fixedSize().disabled(p.ticked == 0 || p.working != nil)
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 26).padding(.vertical, 13)
        }
    }
    private func row(_ t: SpaceFacts.Group) -> some View {
        let shown = open.contains(t.id) && !t.parts.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            SlLine(go: t.toggle) {
                HStack(spacing: 14) {
                    Toggle(t.title, isOn: Binding(get: { t.on }, set: { _ in t.toggle() })).toggleStyle(SkinCheck(some: t.on && t.some != nil)).noLabel()
                    SlPan(icon: icon(t), symbol: t.symbol, color: Sl.pan(t.on ? "makeRoom" : "pinned"), side: 38)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.title).font(Sl.font(15, 8)).foregroundStyle(Sl.ink)
                        Text(t.some ?? t.detail).font(Sl.font(13)).foregroundStyle(Sl.dim).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(t.size.map { Fmt.gb($0, 1) } ?? "Counting").font(Sl.font(t.size == nil ? 14 : 17, 8)).foregroundStyle(Sl.ink).fixedSize()
                    if t.parts.isEmpty { Color.clear.frame(width: 30, height: 30) }
                    else {
                        Button { if shown { open.remove(t.id) } else { open.insert(t.id) } } label: { Icon(kit: "chevron", "chevron.right", size: 18).foregroundStyle(Theme.accent).rotationEffect(.degrees(shown ? 90 : 0)).frame(width: 30, height: 30).contentShape(Rectangle()) }
                            .buttonStyle(.plain).iconHelp(shown ? "Hide what’s in it" : "See what’s in it")
                    }
                }
                .padding(.leading, 12).padding(.trailing, 6).frame(minHeight: 62.d)
            }
            .rightClick { Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…", action: t.ask); Button("Measure Again", action: p.again) }
            if shown { SpaceInside(t: t).padding(.leading, 48).padding(.trailing, 14).padding(.bottom, 10) }
        }
    }
    private func icon(_ t: SpaceFacts.Group) -> String { ["backups": "phone", "olddl": "download", "caches": "storage", "trash": "trash"][t.id] ?? KitNames.of(t.symbol) ?? "storage" }
}

// MARK: - Apps

struct SlApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var desk = AppsDesk.shared
    @Environment(\.narrow) private var narrow
    private static let inks = ["hardware", "files", "apps", "tools", "makeRoom", "home"]
    var body: some View {
        let list = desk.list(monitor), me = desk.one(monitor), byCPU = desk.sort.key == "cpu", most = max(20, list.map(\.cpu).max() ?? 0)
        let top = monitor.apps.filter { !$0.isSystem }.max { byCPU ? $0.cpu < $1.cpu : $0.memory < $1.memory }
        let high = 52 * max(ThemeStore.shared.densityScale, Sl.grow)
        VStack(alignment: .leading, spacing: 12) {
            SlHead(title: top.map { "\($0.name) is using the most." } ?? "Nothing much is running.", under: top.map { Text("\(Fmt.gb($0.memory, 1)) of memory and \(Int($0.cpu.rounded()))% of the processor.") }) {
                HStack(spacing: 11) {
                    ThemeSegments(selection: Binding(get: { byCPU ? "cpu" : "memory" }, set: { desk.sort = ColumnSort(key: $0, ascending: false) }), options: [("cpu", "Processor"), ("memory", "Memory")]).frame(width: 190 * Sl.grow)
                    if let a = me, a.canQuit { Button(a.name.count > 12 ? "Quit It" : "Quit \(a.name)") { desk.quit(a, monitor) }.buttonStyle(.main).fixedSize().help("Ask \(a.name) to close") }
                }
            }
            VStack(spacing: 0) {
                HStack(spacing: 11) {
                    Color.clear.frame(width: 34, height: 1)
                    ColumnHeader("App", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
                    ColumnHeader("Processor", width: 96 * Sl.grow, sortKey: "cpu", sort: $desk.sort, defaultAscending: false, right: true)
                    if !narrow { Color.clear.frame(width: 222, height: 1) }
                    ColumnHeader("Memory", width: 96 * Sl.grow, sortKey: "memory", sort: $desk.sort, defaultAscending: false, right: true)
                    Color.clear.frame(width: 78 * Sl.grow, height: 1)
                }
                .padding(.horizontal, 12).frame(height: 32 * Sl.grow)
                SlDots()
                WholeRowList(row: high + 1) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(list) { a in row(a, a.id == me?.id, most, high) }
                        if list.isEmpty { Note(.empty, icon: "magnifyingglass", "No app like that.", text: "Try another word.").padding(.horizontal, 12) }
                        Text("Quit asks each app to close the normal way, so you can save first.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true).padding(12)
                    }
                }
            }
            .padding(.horizontal, 6).padding(.top, 2).padding(.bottom, 8).slPlate()
        }
        .padding(.horizontal, 26).padding(.vertical, 13)
        .appsDesk()
    }
    private func letter(_ a: AppUsage) -> SlPan {
        let n = a.name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 6 }
        return SlPan(letter: String(a.name.prefix(1)).uppercased(), color: Sl.pan(a.isSystem ? "settings" : Self.inks[n]), side: 34)
    }
    private func row(_ a: AppUsage, _ on: Bool, _ most: Double, _ high: CGFloat) -> some View {
        VStack(spacing: 0) {
            SlLine(on: on, go: { if on { desk.flip(a) }; desk.picked = a.id }) {
                HStack(spacing: 11) {
                    letter(a)
                    Text(a.name).font(Sl.font(14, 8)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(Int(a.cpu.rounded()))%").font(Sl.font(14)).frame(width: 96 * Sl.grow, alignment: .trailing)
                    if !narrow { SlTube(value: a.cpu / most, ink: Sl.gloss("processor")).frame(width: 200).padding(.leading, 16).padding(.trailing, 6) }
                    Text(Fmt.gb(a.memory, 1)).font(Sl.font(14)).frame(width: 96 * Sl.grow, alignment: .trailing)
                    Group {
                        if a.canQuit { Button("Quit") { desk.quit(a, monitor) }.controlSize(.small).fixedSize().help("Ask \(a.name) to close").accessibilityLabel("Quit \(a.name)") } else { Color.clear.frame(height: 1) }
                    }
                    .frame(width: 78 * Sl.grow, alignment: .trailing)
                }
                .foregroundStyle(Sl.ink).padding(.horizontal, 12).frame(height: high)
            }
            .appMenu(a, monitor)
            if desk.open.contains(a.id) { ProcessList(app: a).padding(.leading, 58).padding(.trailing, 14).padding(.vertical, 8) }
            SlHair()
        }
    }
}

// MARK: - Tools

struct SlTools: View {
    @State private var query = ""
    var body: some View {
        let groups = ToolGroup.found(query), count = ToolGroup.all.reduce(0) { $0 + $1.items.count }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SlHead(title: "Tools", under: Text("\(count) tools. Click one to open it.")) { FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 210) }
                if groups.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.") }
                ForEach(groups) { g in
                    SlHeading(g.title).padding(.top, 13).padding(.bottom, 7)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 184 * Sl.grow), spacing: 9)], alignment: .leading, spacing: 9) {
                        ForEach(g.items) { t in ToolSpot(item: t) { hover in SlTile(title: t.title, icon: t.icon, symbol: t.symbol, color: Sl.pan(group: g.title), hover: hover) } }
                    }
                }
                Text("Pinned tools stay in the tray, under Tools. Right-click one to pin it.").font(Sl.font(13)).foregroundStyle(Sl.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            .padding(.horizontal, 26).padding(.vertical, 13)
        }
    }
}
struct SlTile: View {
    let title: String, icon: String, symbol: String, color: Color, hover: Bool
    var body: some View {
        HStack(spacing: 13) {
            SlPan(icon: icon, symbol: symbol, color: color)
            Text(title).font(Sl.font(14, 8)).foregroundStyle(Sl.ink).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 54.d, alignment: .leading)
        .background { SlPlate(fill: hover ? Sl.hover : Sl.white, edge: hover ? Theme.accent : Sl.line, width: hover ? 2 : 1.5) }.contentShape(Rectangle())
    }
}

// MARK: - Files

struct SlFiles: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var preview = true
    @Environment(\.narrow) private var narrow
    var body: some View {
        let two = model.panes.count > 1, beside = preview && !narrow && !two
        VStack(spacing: 10) {
            SlFilesHead(pane: model.active, mode: $mode)
            HStack(spacing: two ? 8 : 14) {
                if !(two && narrow) { SlPlaces().frame(width: narrow ? 146 : 158) }
                ForEach(Array(model.panes.enumerated()), id: \.element.id) { i, pane in
                    SlPane(pane: pane, active: i == model.activePane, several: two, mode: Pro.isUnlocked ? mode : "list").simultaneousGesture(TapGesture().onEnded { model.activePane = i })
                }
                if beside { SlPeek(pane: model.active).frame(width: 214).frame(maxHeight: .infinity).slPlate() }
            }
            .overlay(alignment: .trailing) { if preview && !beside { SlPeekOver(pane: model.active) } }
            SlFilesFoot(pane: model.active)
        }
        .padding(.horizontal, two && narrow ? 12 : 26).padding(.top, 13).padding(.bottom, 6)
        .background { EraFileKeys(pane: model.active) }
        .quickLookPreview($model.peek)
    }
}

/// Where you are, and what you can do here.
private struct SlFilesHead: View {
    @ObservedObject var pane: Pane
    @Binding var mode: String
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @AppStorage("inspector") private var preview = true
    @Environment(\.narrow) private var narrow
    private var said: String {
        let n = pane.items.count, all = "\(n) thing\(n == 1 ? "" : "s"), \(Fmt.gb(pane.items.reduce(Int64(0)) { $0 + $1.size }, 1))."
        guard pane.url.standardizedFileURL.path == Places.downloads.standardizedFileURL.path, home.old.count > 0 else { return all }
        return all + " \(home.old.count) \(home.old.count == 1 ? "is" : "are") old, \(Fmt.gb(home.old.bytes, 1))."
    }
    var body: some View {
        let short = narrow || Face.scale > 1.1
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Places.name(pane.url)).font(Sl.round(narrow ? 26 : 32)).foregroundStyle(Theme.accent).lineLimit(1).minimumScaleFactor(0.55).accessibilityAddTraits(.isHeader)
                Text(said).font(Sl.font(14)).foregroundStyle(Sl.dim).lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            FilterField(hint: "Filter", text: $pane.filterText).frame(width: narrow ? 108 : 140)
            ThemeSegments(selection: Binding(get: { Pro.isUnlocked ? mode : "list" }, set: { if $0 == "list" || Pro.allow("Icon view") { mode = $0 } }),
                          options: [("list", "List", short ? "list.bullet" : nil), ("grid", "Grid", short ? "square.grid.2x2" : nil)], iconOnly: short).frame(width: short ? 84 : 124)
            if short { key("newfolder", "folder.badge.plus", false, "New Folder (⇧⌘N)") { model.newFolder() } }
            else { Button { model.newFolder() } label: { HStack(spacing: 7) { Icon(kit: "newfolder", "folder.badge.plus", size: 20); Text("New Folder") } }.fixedSize().help("New Folder (⇧⌘N)") }
            key("panes", "rectangle.split.2x1", model.panes.count > 1, model.panes.count > 1 ? "Close the second folder (⌘D)" : "Show two folders side by side (⌘D)") { model.toggleSplit() }
            key("preview", "sidebar.right", preview, "Preview, and “Can I delete this?” (⌥⌘I)") { preview.toggle() }
            Menu { EraFileMenu(pane: pane) } label: { SlKeyFace(icon: "more", symbol: "ellipsis", on: false) }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More")
        }
        .frame(minHeight: 60)
    }
    private func key(_ icon: String, _ symbol: String, _ on: Bool, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { SlKeyFace(icon: icon, symbol: symbol, on: on) }.buttonStyle(.plain).iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// A round key on the page: pink while what it shows is showing.
private struct SlKeyFace: View {
    let icon: String, symbol: String, on: Bool
    @State private var hover = false
    var body: some View {
        Icon(kit: icon, symbol, size: 20).foregroundStyle(Theme.accent).frame(width: 34, height: 34)
            .background {
                Circle().fill(LinearGradient(colors: on ? [Sl.pick, Sl.pick] : hover ? [Sl.hover, Sl.hover] : Sl.soft, startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(on ? Theme.accent : Sl.softEdge, lineWidth: on ? 2 : 1.5)
            }
            .contentShape(Circle()).onHover { hover = $0 }
    }
}

private struct SlPlaces: View {
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) { PlacesList(.yours) { SlPlace(f: $0) }; SlDots().padding(.horizontal, 8).padding(.vertical, 7); PlacesList(.mac) { SlPlace(f: $0) } }.padding(6)
        }
        .frame(maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 20, style: .circular)).slPlate(fill: Sl.list)
    }
}
struct SlPlace: View {
    let f: PlaceFace
    var body: some View {
        HStack(spacing: 11) {
            Icon(f.symbol, size: 20).foregroundStyle(Theme.accent)
            Text(f.name).font(Sl.font(14, 7)).foregroundStyle(Sl.ink).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let e = f.eject { EjectKey(eject: e) }
        }
        .padding(.horizontal, 10).frame(height: 34.d).background { SlPick(on: f.on, hover: f.hover) }.contentShape(Rectangle()).help(f.note ?? "")
    }
}

private struct SlPane: View {
    @ObservedObject var pane: Pane
    let active: Bool, several: Bool, mode: String
    private var headed: Bool { mode == "list" && !several && !pane.isFiltered && !pane.accessDenied && !pane.visible.isEmpty }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        PaneView(pane: pane, isActive: active, mode: mode).padding(.leading, -9).padding(.top, several ? 10 : 4).padding(.bottom, 4)
            .overlay(alignment: .topLeading) { if headed { SlDots().padding(.horizontal, 8).offset(y: 31.5).allowsHitTesting(false) } }
            .clipShape(shape).environment(\.onRaised, true).background { SlPlate(edge: several && active ? Theme.accent : Sl.line, width: several && active ? 2 : 1.5) }
    }
}

/// What's under way or just happened, what's chosen, and the way here: This Mac, Users, Alex, Downloads.
private struct SlFilesFoot: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    var body: some View {
        let picked = pane.items.filter { pane.selection.contains($0.url) }
        HStack(spacing: 10) {
            if let busy = model.busy { Busy(busy) }
            else if let t = undo.toast {
                Icon(t.message.contains("Trash") ? "trash" : "checkmark", size: 18).foregroundStyle(Theme.accent)
                Text(t.message).foregroundStyle(Sl.ink).lineLimit(1).truncationMode(.middle)
                if t.undo != nil { Button("Undo") { undo.undoLast() }.buttonStyle(.quiet) }
            } else { Crumbs(pane: pane) }
            Spacer(minLength: 8)
            if !picked.isEmpty { Text("\(picked.count) of \(pane.items.count) chosen, \(Fmt.gb(picked.reduce(Int64(0)) { $0 + $1.size }, 1))").foregroundStyle(Sl.dim).lineLimit(1).fixedSize() }
        }
        .font(Sl.font(13)).padding(.horizontal, 6).frame(minHeight: 26)
    }
}

/// Over the list, when there's no room beside it, and only while something is chosen.
private struct SlPeekOver: View {
    @ObservedObject var pane: Pane
    var body: some View {
        if !pane.selection.isEmpty { SlPeek(pane: pane).frame(width: 230).frame(maxHeight: .infinity).slPlate().shadow(color: Sl.night.opacity(0.35), radius: 14, y: 5) }
    }
}
private struct SlPeek: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View {
        if pane.selection.count == 1, let u = pane.selection.first { SlPreview(url: u) { model.trash([u]) } }
        else {
            VStack(spacing: 10) {
                Icon(kit: "preview", "sidebar.right", size: 30).foregroundStyle(Sl.softEdge)
                Text(pane.selection.isEmpty ? "Choose a file to see it here, and whether it’s safe to delete." : "\(pane.selection.count) things chosen").font(Sl.font(14)).foregroundStyle(Sl.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
/// The file in a little mirror, what it is, and whether it can go.
private struct SlPreview: View {
    let url: URL
    let trash: () -> Void
    @State private var info: [InfoRow] = []
    @State private var verdict: Verdict?
    @Environment(\.narrow) private var narrow
    private var editable: Bool { ["pdf", "png", "jpg", "jpeg", "heic", "tiff"].contains(url.pathExtension.lowercased()) }
    var body: some View {
        let kind = FileKind.of(url.pathExtension), drawn = [.archives, .installers, .audio, .other].contains(kind) && url.pathExtension != "app"
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    SlMirror(bulbs: false, corner: 18, frame: 5)
                    if drawn { Icon(kit: FileWords.icon(url.pathExtension), kind.symbol, size: narrow ? 52 : 72).foregroundStyle(Theme.accent) } else { Thumb(url: url, size: 200).padding(narrow ? 11 : 16) }
                }
                .frame(height: narrow ? 92 : 138)
                Text(url.lastPathComponent).font(Sl.font(15, 8)).foregroundStyle(Sl.ink).lineLimit(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(.top, 12).padding(.bottom, 3)
                ForEach(info, id: \.k) { r in
                    (Text(r.k + "  ").foregroundStyle(Sl.dim) + Text(r.v).foregroundStyle(Sl.ink)).font(Sl.font(13)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                if editable {
                    Button {
                        if url.pathExtension.lowercased() == "pdf" { PDFEditorModel.shared.open(url) } else { PDFEditorModel.shared.openImage(url) }
                        NotificationCenter.default.post(name: .vitalOSShowPDF, object: nil)
                    } label: { Text("Open in PDF Editor").frame(maxWidth: .infinity) }.controlSize(.small).padding(.top, 10)
                }
                SlDots().padding(.vertical, 12)
                SlHeading("Can I delete this?")
                if let v = verdict {
                    HStack(spacing: 7) { Icon(v.level.symbol, size: 18).foregroundStyle(v.level.color); Text(v.level.title).font(Sl.font(14, 8)).foregroundStyle(Sl.ink) }.padding(.top, 4)
                    ForEach(v.reasons, id: \.self) { r in Text(r).font(Sl.font(14)).foregroundStyle(Sl.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 3) }
                    if v.level != .system {
                        Group {
                            if v.level <= .likelySafe { Button(action: trash) { Text("Move to Trash").frame(maxWidth: .infinity) }.buttonStyle(.main) }
                            else { Button(action: trash) { Text("Move to Trash").frame(maxWidth: .infinity) } }
                        }
                        .padding(.top, 12)
                        Text("You can undo this.").font(Sl.font(13)).foregroundStyle(Sl.dim).frame(maxWidth: .infinity).padding(.top, 8)
                    }
                } else { Busy("Checking whether it can go…").padding(.top, 4) }
            }
            .padding(.horizontal, 14).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        .task(id: url) {
            verdict = nil
            let u = url
            async let i = Work.run { SearchPreview.details(for: u) }
            async let v = Work.run { DeleteAdvisor.assess(u) }
            info = (await i).map { $0.k == "Kind" ? InfoRow(k: "Kind", v: FileWords.kind(u.pathExtension, folder: FS.isFolder(u))) : $0 }
            verdict = await v
        }
    }
}

// MARK: - Settings

struct SlSettings: View {
    let p: SettingsParts
    @Environment(\.narrow) private var narrow
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SlHead(title: "Settings", under: Text(p.title)) { EmptyView() }
            HStack(alignment: .top, spacing: 16) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(p.lines) { l in
                            SlLine(on: l.on, go: l.pick) {
                                HStack(spacing: 11) {
                                    Icon(kit: l.icon, l.symbol, size: 21).foregroundStyle(Theme.accent)
                                    Text(l.title).font(Sl.font(14, 7)).foregroundStyle(Sl.ink).lineLimit(1).minimumScaleFactor(0.75)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12).frame(height: 38.d)
                            }
                            .accessibilityAddTraits(l.on ? .isSelected : [])
                        }
                    }
                    .padding(6)
                }
                .frame(width: narrow ? 146 : 172).frame(maxHeight: .infinity).clipShape(RoundedRectangle(cornerRadius: 20, style: .circular)).slPlate(fill: Sl.list).padding(.bottom, 14)
                ScrollView { p.page.environment(\.slRoom, 10).padding(.bottom, 26).padding(.trailing, 4).padding(.top, 1) }.id(p.title)
            }
        }
        .padding(.leading, 26).padding(.trailing, 18).padding(.top, 13)
    }
}
