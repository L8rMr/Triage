import SwiftUI
import AppKit

/// Four corners, and the pulse across both pages; on one page they follow each other.
private struct DBDay<A: View, B: View, C: View, D: View>: View {
    let place: PulseStyle.Place, tall: CGFloat, top: CGFloat
    /// Home's second corner is only for two pages: on one, its actions are in the third.
    var skips = false
    @ViewBuilder let a: A
    @ViewBuilder let b: B
    @ViewBuilder let c: (_ one: Bool) -> C
    @ViewBuilder let d: (_ one: Bool) -> D
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let two = g.size.width >= DBBook<EmptyView, EmptyView>.foldsAt
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if two {
                        HStack(alignment: .top, spacing: 0) { corner(a); corner(b) }.padding(.top, 26).frame(minHeight: top, alignment: .top)
                        line.padding(.bottom, 22)
                        HStack(alignment: .top, spacing: 0) { corner(c(false)); corner(d(false)) }.padding(.bottom, 8)
                    } else {
                        VStack(alignment: .leading, spacing: 0) {
                            corner(a).padding(.top, 26)
                            if !skips { corner(b).padding(.top, place == .heart ? 26 : 14) }
                            line.padding(.vertical, 12)
                            corner(c(true))
                        }
                        .frame(minHeight: g.size.height, alignment: .top)      // the first page, whole; the rest is below it
                        corner(d(true)).padding(.vertical, 22)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .topLeading)
                .background { if two { DBFold() } }
            }
        }
    }
    private func corner<V: View>(_ v: V) -> some View { v.padding(.horizontal, 40).frame(maxWidth: .infinity, alignment: .topLeading) }
    @ViewBuilder private var line: some View {
        let pulse = PulseLine(bpm: monitor.bpm, color: DB.plum, place: place).frame(height: tall)
        if place == .home { Button { model.route = .heart } label: { pulse.contentShape(Rectangle()) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.") } else { pulse }
    }
}

/// "78", and its word beside it.
private struct DBRate: View {
    let under: String
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 14) {
            Text("\(Int(monitor.bpm.rounded()))").font(DB.serif(80, .light)).foregroundStyle(DB.plum).tracking(-2).fixedSize().frame(height: 60 * Face.scale)
            VStack(alignment: .leading, spacing: 1) {
                Text("bpm, \(Beats.word(monitor.bpm))").font(DB.serif(19, .medium))
                DB.words(under, 13).foregroundStyle(DB.soft)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Home: today's page

struct DBHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var detail: VitalID?
    @State private var allNeeds = false

    var body: some View {
        DBDay(place: .home, tall: 96, top: 262, skips: true) { today } b: { now } c: { one in glance(one) } d: { one in
            VStack(alignment: .leading, spacing: 18) { if one, writes { DBLineToday() }; garden }
        }
            .vitalDetail($detail, monitor: monitor, model: model)
            .homeFeed()
    }

    private var today: some View {
        let t = Clock.now, week = Calendar(identifier: .iso8601).component(.weekOfYear, from: t), n = needs.list.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Text("\(Calendar.current.component(.day, from: t))").font(DB.serif(80, .light)).tracking(-2).fixedSize().frame(height: 60 * Face.scale)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(DB.serif(19, .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    Text("\(t.formatted(date: .omitted, time: .shortened)), week \(week)").font(DB.round(13)).foregroundStyle(DB.soft)
                }
            }
            Text(Clock.greeting).font(DB.serif(34)).fixedSize(horizontal: false, vertical: true).padding(.top, 18).accessibilityAddTraits(.isHeader)
            DBTaped(n == 0 ? "Nothing needs you" : Needs.sentence(n).replacingOccurrences(of: ".", with: "")).padding(.top, 14).padding(.bottom, 4)
            if n == 0 { Text("Enjoy the page.").font(DB.round(14)).foregroundStyle(DB.soft).padding(.top, 4) }
            ForEach(needs.list.prefix(3)) { need($0) }
            if n > 3 {
                DBGo("See All in Alerts") { allNeeds = true }.padding(.top, 6)
                    .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
            }
            if HomeNotices.any { HomeNotices().padding(.top, 10) }
        }
        .foregroundStyle(DB.ink)
    }
    /// A to-do: ticking its box opens the question.
    private func need(_ n: Need) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Button { needs.act(n, model, monitor) } label: { RoundedRectangle(cornerRadius: 4.5).strokeBorder(DB.ink.opacity(0.8), lineWidth: 1.5).background(DB.slip, in: RoundedRectangle(cornerRadius: 4.5)).frame(width: 19, height: 19).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(n.title).font(DB.round(14, true)).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.vertical, 6)
    }

    private var now: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                DBRate(under: "Processor \(Int(monitor.snap.cpu.rounded()))%" + (heat.celsius.map { ", \(Int($0.rounded())) °C" } ?? ""))
                Spacer(minLength: 8)
                DBGo("Heart") { model.route = .heart }
            }
            Text(HeartWords.sentence(monitor)).font(DB.serif(22)).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.vertical, 22)
            if store.shown("home.actions") {
                HStack(alignment: .top, spacing: 0) {
                    SpeedKey { DBRound(title: "Speed Up", icon: "speedup", symbol: "speedometer") }
                    Button { model.route = .clean } label: { DBRound(title: "Free Up Space", icon: "space", symbol: "internaldrive") }
                    VolumeKey { DBRound(title: "Volume", icon: "volume", symbol: "speaker.wave.2") }
                    Button { QuickAction.sleep() } label: { DBRound(title: "Sleep", icon: "sleep", symbol: "moon") }
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(DB.ink)
    }

    @ViewBuilder private func glance(_ one: Bool) -> some View {
        if one, store.shown("home.actions") {
            HStack(alignment: .top, spacing: 30) {
                readings(one)
                VStack(alignment: .leading, spacing: 0) {
                    DBTaped("Quick actions").padding(.bottom, 4)
                    SpeedKey { DBQuick(title: "Speed Up", icon: "speedup", symbol: "speedometer") }
                    DBRow(go: { model.route = .clean }) { DBQuick(title: "Free Up Space", icon: "space", symbol: "internaldrive", line: false) }
                    VolumeKey { DBQuick(title: "Volume", icon: "volume", symbol: "speaker.wave.2") }
                    Button { QuickAction.sleep() } label: { DBQuick(title: "Sleep", icon: "sleep", symbol: "moon") }
                }
                .buttonStyle(.plain).frame(width: 190)
            }
        } else { readings(one) }
    }
    private var writes: Bool { Skins.current.extras.first?.on ?? true }
    private func readings(_ one: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DBTaped("At a glance").padding(.bottom, 2)
            ForEach(Readings.home(monitor, home, heat.celsius)) { r in glanceRow(r) }
            if store.shown("home.downloads") {
                HStack(spacing: 8) {
                    Text("Downloads").font(DB.round(14, true)).fixedSize()
                    Text(home.old.count == 0 ? "Nothing old in there" : "\(Fmt.gb(home.old.bytes, 1)) you haven't opened in 90 days").font(DB.round(13)).foregroundStyle(DB.soft).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 4)
                    DBGo("Tidy Downloads") { model.route = .tidy }
                }
                .frame(height: 39.d).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) }
            }
            if !one, writes { DBLineToday().padding(.top, 14) }
        }
        .foregroundStyle(DB.ink)
    }
    private func tail(_ r: Reading) -> String {
        if let p = r.past { return ", " + p }
        if r.id == "battery" { return r.who.isEmpty ? "" : ", " + r.who.lowercasedFirst }
        if r.id == "memory" { return " of " + r.rest.replacingOccurrences(of: "used of ", with: "") + " used" }
        return r.rest.isEmpty ? "" : " " + r.rest
    }
    private func glanceRow(_ r: Reading) -> some View {
        let tail = self.tail(r)
        return DBRow(go: { OpenReading.home(r, model, $detail) }) {
            HStack(spacing: 10) {
                Text(r.name).font(DB.round(14)).lineLimit(1).frame(width: 66 * Face.scale, alignment: .leading)
                DBCircles(value: r.value, mark: r.mark, loud: r.past != nil).frame(minWidth: 110, maxWidth: 222)
                (Text(r.amount).font(DB.round(13, true)) + Text(tail).font(DB.round(13))).foregroundStyle(r.past == nil ? DB.ink : DB.need).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                DBChevron()
            }
            .frame(height: 38.d)
        }
        .help(r.who).accessibilityLabel(r.name).accessibilityValue(r.spoken)
    }

    @ViewBuilder private var garden: some View {
        let d = home.day, day = store.shown("home.day"), files = store.shown("home.recent")
        HStack(alignment: .top, spacing: 18) {
            if day {
                VStack(alignment: .leading, spacing: 6) {
                    DBTaped("Screen time, last 24 hours: \(Fmt.hours(d.total))")
                    if d.top.isEmpty { Text("A flower grows here for each app you use.").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true) }
                    DBGarden(apps: d.top).frame(height: 232)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if day || files {
                VStack(alignment: .leading, spacing: 0) {
                    if day {
                        DBTaped("Heart, last 24 hours")
                        Button { model.route = .tool(.history) } label: { DBDayChart(day: d).frame(height: 104).contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Health History").padding(.vertical, 4)
                    }
                    if files {
                        DBTaped("Recent files").padding(.bottom, 2)
                        if home.recent.isEmpty { Text("Files you add or change show up here.").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true) }
                        ForEach(home.recent) { f in
                            DBRow(line: false, go: { NSWorkspace.shared.open(f.url) }) {
                                HStack(spacing: 7) {
                                    Icon(kit: FileWords.icon(f.url.pathExtension), "doc", size: 18)
                                    Text(f.name).font(DB.round(13)).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Text(Clock.short(f.modified)).font(DB.round(12)).foregroundStyle(DB.soft).fixedSize()
                                }
                                .frame(height: 25.d)
                            }
                            .recentMenu(f, model)
                        }
                    }
                }
                .frame(width: day ? 202 * Face.scale : nil)
            }
        }
        .foregroundStyle(DB.ink)
    }
}

private struct DBRound: View {
    let title: String, icon: String, symbol: String
    @State private var hover = false
    var body: some View {
        VStack(spacing: 8) {
            Icon(kit: icon, symbol, size: 24).frame(width: 46, height: 46)
                .background { Circle().fill(DB.shade.opacity(0.2)).offset(y: 1.5); Circle().fill(hover ? DB.hover : DB.slip) }.overlay { Circle().strokeBorder(DB.edge, lineWidth: 1.2) }
            Text(title).font(DB.round(13)).lineLimit(1).fixedSize()
        }
        .foregroundStyle(DB.ink).frame(maxWidth: .infinity).contentShape(Rectangle()).onHover { hover = $0 }
    }
}
private struct DBQuick: View {
    let title: String, icon: String, symbol: String
    var line = true
    var body: some View {
        HStack(spacing: 12) { Icon(kit: icon, symbol, size: 22); Text(title).font(DB.round(14)).lineLimit(1); Spacer(minLength: 0); DBChevron() }
            .foregroundStyle(DB.ink).frame(height: 38.d).overlay(alignment: .bottom) { if line { Rectangle().fill(DB.rule).frame(height: 1) } }.contentShape(Rectangle())
    }
}

/// The one place for handwriting: the line you write yourself.
private struct DBLineToday: View {
    @State private var line = ""
    @FocusState private var writing: Bool
    private var key: String { "daybook.line." + Clock.now.formatted(.iso8601.year().month().day()) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("A line for today").font(DB.round(12)).foregroundStyle(DB.soft)
            TextField("A line for today", text: $line, prompt: Text("")).textFieldStyle(.plain).font(DB.hand(21)).foregroundStyle(DB.yours).focused($writing).frame(height: 30 * Face.scale)
                .overlay(alignment: .bottom) { Rectangle().fill(writing ? DB.yours : DB.edge).frame(height: writing ? 2 : 1.2) }
                .onSubmit { writing = false }
        }
        .onAppear { line = Shots.active ? "Quiet house, good coffee. New website today." : UserDefaults.standard.string(forKey: key) ?? ""; DispatchQueue.main.async { writing = false } }
        .onChange(of: line) { _, now in if !Shots.active { UserDefaults.standard.set(String(now.prefix(80)), forKey: key) } }
    }
}

// MARK: - Heart

struct DBHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        DBDay(place: .heart, tall: 186, top: 128) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Heart").font(DB.serif(34)).accessibilityAddTraits(.isHeader)
                Text("One heartbeat for your whole Mac. It speeds up when the processor, memory, heat, disk, or battery has more to carry.").font(DB.round(14)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true)
            }
        } b: {
            VStack(alignment: .leading, spacing: 8) {
                DBRate(under: "Under 100 is Calm, 100 to 139 is Busy")
                (Text("Health \(HeartWords.health(monitor)) of 100. ").font(DB.round(13, true)) + Text("On for \(Clock.upFor).").font(DB.round(13))).help(HeartWords.lately(monitor))
            }
        } c: { _ in
            VStack(alignment: .leading, spacing: 0) {
                DBTaped("What's driving it").padding(.bottom, 2)
                ForEach(Readings.heart(monitor, home, heat.celsius)) { r in Button { detail = Readings.detail(r.id) } label: { DBLevel(r: r) }.buttonStyle(.plain).accessibilityLabel(r.name).accessibilityValue(r.spoken) }
                if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 10) }
            }
        } d: { _ in busy }
        .foregroundStyle(DB.ink)
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed(apps: true)
    }
    private var busy: some View {
        VStack(alignment: .leading, spacing: 0) {
            DBTaped("Using the most right now").padding(.bottom, 2)
            ForEach(Array(monitor.apps.filter { !$0.isSystem }.sorted { $0.cpu > $1.cpu }.prefix(3))) { a in
                HStack(spacing: 12) {
                    AppIcon(app: a, size: 26)
                    (Text(a.name).font(DB.round(14, true)) + Text("  \(Int(a.cpu.rounded()))% processor, \(Fmt.gb(a.memory, 1))").font(DB.round(13)).foregroundStyle(DB.soft)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Trend(values: a.history, range: 0...max(20, a.history.max() ?? 0), color: DB.plum, tip: false).frame(width: 60, height: 20)
                    Button("Quit") { AppsDesk.shared.quit(a, monitor) }.controlSize(.small).disabled(!a.canQuit)
                }
                .frame(height: 42.d).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) }
            }
            HStack(spacing: 12) {
                DBTaped("Last 24 hours"); Text(home.day.beats.count > 2 ? "Average \(Int(home.day.average.rounded()))" : "").font(DB.round(13)).foregroundStyle(DB.soft)
                Spacer(minLength: 6)
                DBGo("Health History") { model.route = .tool(.history) }
            }
            .padding(.top, 14)
            DBDayChart(day: home.day, words: false).frame(height: 112)
        }
        .appsDesk()
    }
}

// MARK: - Free Up Space: the longer the tape, the more room

struct DBSpace: View {
    let p: SpaceFacts
    @State private var picked: String?
    @State private var all = false
    private static let rolls: [(String, DBTape.Pattern)] = [("tapeFiles", .grid), ("tapeHome", .stripe), ("tapeSpace", .dots), ("tapeSettings", .plain), ("tapeHeart", .stripe), ("tapeApps", .grid), ("tapeTools", .dots)]
    var body: some View {
        let open = p.groups.first { $0.id == picked && !$0.parts.isEmpty } ?? p.groups.first { $0.on && $0.parts.count > 1 } ?? p.groups.first { !$0.parts.isEmpty }
        DBBook { left(open?.id) } right: { if let t = open { inside(t) } }.foregroundStyle(DB.ink)
    }
    private func left(_ open: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Free Up Space").font(DB.serif(34)).accessibilityAddTraits(.isHeader)
            Text(p.measuring ? "Looking for what could go." : p.total == 0 ? "There's nothing to clear. Enjoy the page." : "Tick what can go. It moves to the Trash first, so you can undo it. The longer the tape, the more room you get.").font(DB.round(14)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 2).padding(.bottom, 8)
            if let r = p.result { r.padding(.bottom, 6) }
            ForEach(Array(p.groups.enumerated()), id: \.element.id) { i, t in row(t, i, t.id == open) }
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Ticked, of \(Fmt.gb(p.total, 1))").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize().padding(.bottom, 8)
                    Text(Fmt.gb(p.ticked, 1)).font(DB.serif(46, .light)).fixedSize().frame(height: 46 * Face.scale)
                }
                Spacer(minLength: 8)
                Button("Measure Again", action: p.again).buttonStyle(.quiet).controlSize(.small).padding(.bottom, 8)
                Button(p.working ?? (p.ticked > 0 ? "Free Up \(Fmt.gb(p.ticked, 1))" : "Nothing Ticked"), action: p.clear).buttonStyle(.main).disabled(p.ticked == 0 || p.working != nil)
            }
            .padding(.top, 18)
        }
    }
    private func row(_ t: SpaceFacts.Group, _ i: Int, _ here: Bool) -> some View {
        let most = Double(max(p.groups.compactMap(\.size).max() ?? 1, 1)), share = CGFloat(Double(t.size ?? 0) / most), roll = Self.rolls[i % Self.rolls.count]
        return DBRow(go: { if t.parts.isEmpty { t.toggle() } else { picked = t.id; all = false } }) {
            HStack(alignment: .top, spacing: 14) {
                Toggle(t.title, isOn: Binding(get: { t.on }, set: { _ in t.toggle() })).toggleStyle(SkinCheck(some: t.on && t.some != nil)).noLabel()
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text(t.title).font(DB.serif(19, .medium)).underline(here, color: DB.hi); Spacer(minLength: 8); Text(t.size.map { Fmt.gb($0, 1) } ?? "Counting").font(DB.serif(19, .medium)).fixedSize() }
                    Text((t.some ?? t.detail) + ".").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    GeometryReader { g in DBTape(roll.0, roll.1, tilt: -0.2).frame(width: max(12, g.size.width * share)) }.frame(height: 15).padding(.top, 6)
                }
            }
            .padding(.vertical, 10)
        }
        .contextMenu { Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…", action: t.ask); Button("Measure Again", action: p.again) }
        .help(t.parts.isEmpty ? "" : "See what's in it")
    }
    private func inside(_ t: SpaceFacts.Group) -> some View {
        let most = all ? 300 : 10
        return VStack(alignment: .leading, spacing: 0) {
            DBTaped(t.title)
            HStack(spacing: 10) {
                Text("\(t.parts.count) thing\(t.parts.count == 1 ? "" : "s"). The biggest are first." + (t.id == "trash" ? "" : " Untick any you want to keep.")).font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if t.id != "trash" { Button("All") { t.all(true) }.buttonStyle(.quiet); Button("None") { t.all(false) }.buttonStyle(.quiet) }
            }
            .padding(.top, 10).padding(.bottom, 4)
            ForEach(t.parts.prefix(most)) { p in SpacePart(t: t, p: p).padding(.vertical, 3).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) } }
            if t.parts.count > most {
                HStack(spacing: 6) { Text("And \(t.parts.count - most) more.").font(DB.round(13)).foregroundStyle(DB.soft); if !all { DBGo("Show them") { all = true } } }.padding(.top, 10)
            }
        }
    }
}

// MARK: - Apps: the list, and the one you picked

struct DBApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var desk = AppsDesk.shared
    var body: some View {
        DBBook { list } right: { if let a = desk.one(monitor) { one(a) } }.foregroundStyle(DB.ink).appsDesk()
    }
    private var list: some View {
        let all = desk.list(monitor), me = desk.one(monitor)?.id
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("Apps").font(DB.serif(34)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 10)
                ThemeSegments(selection: Binding(get: { desk.sort.key }, set: { desk.sort = ColumnSort(key: $0, ascending: $0 == "name") }), options: [("memory", "Memory"), ("cpu", "Processor"), ("name", "Name")]).frame(width: 220 * Face.scale)
            }
            HStack(alignment: .bottom) {
                Text(desk.sentence(monitor)).font(DB.round(14)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                FilterField(hint: "Find an app", text: $desk.filter, search: true).frame(width: 140)
            }
            HStack(spacing: 12) {
                ColumnHeader("Name", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
                TableTitle("90 seconds").frame(width: 66, alignment: .leading)
                ColumnHeader("Processor", width: 62, sortKey: "cpu", sort: $desk.sort, defaultAscending: false, right: true)
                ColumnHeader("Memory", width: 62, sortKey: "memory", sort: $desk.sort, defaultAscending: false, right: true)
                Color.clear.frame(width: 50, height: 1)
            }
            .frame(height: 26.d).overlay(alignment: .bottom) { Rectangle().fill(DB.edge).frame(height: 1.2) }.padding(.top, 6)
            ForEach(all) { a in
                DBRow(on: a.id == me, go: { desk.picked = a.id }) {
                    HStack(spacing: 12) {
                        AppIcon(app: a, size: 26)
                        Text(a.name).font(DB.round(14, a.id == me)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Trend(values: a.history, range: 0...max(20, a.history.max() ?? 0), color: DB.plum, tip: false).frame(width: 66, height: 20)
                        Text("\(Int(a.cpu.rounded()))%").font(DB.round(13)).foregroundStyle(a.cpu > 80 ? DB.need : DB.soft).frame(width: 62, alignment: .trailing)
                        Text(Fmt.gb(a.memory, 1)).font(DB.round(13, true)).lineLimit(1).fixedSize().frame(width: 62, alignment: .trailing)
                        Button("Quit") { desk.quit(a, monitor) }.controlSize(.small).disabled(!a.canQuit).frame(width: 50).accessibilityLabel("Quit \(a.name)")
                    }
                    .frame(height: 44.d)
                }
                .appMenu(a, monitor)
            }
            if all.isEmpty { Note(.empty, icon: "magnifyingglass", "No app like that.", text: "Try another word.") }
        }
    }
    private func one(_ a: AppUsage) -> some View {
        let s = monitor.snap, top = max(20, a.history.max() ?? 0)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) { AppIcon(app: a, size: 38); Text(a.name).font(DB.serif(34)).lineLimit(1).minimumScaleFactor(0.6) }
            Text("Using \(Fmt.gb(a.memory, 1)) of memory and \(Int(a.cpu.rounded()))% of the processor, in \(a.processes.count) process\(a.processes.count == 1 ? "" : "es").").font(DB.round(14)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            DBTaped("Processor, last 90 seconds").padding(.top, 18)
            Canvas { g, box in
                guard a.history.count > 1 else { return }
                let low = box.height - 1, n = CGFloat(a.history.count - 1)
                var p = Path()
                for (i, v) in a.history.enumerated() { let q = CGPoint(x: box.width * CGFloat(i) / n, y: 4 + (low - 8) * CGFloat(1 - v / top)); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                var w = p; w.addLine(to: CGPoint(x: box.width, y: low)); w.addLine(to: CGPoint(x: 0, y: low)); w.closeSubpath()
                g.fill(w, with: .color(DB.c("tapeHeart").opacity(0.55))); g.stroke(p, with: .color(DB.plum), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                g.fill(Path(CGRect(x: 0, y: low, width: box.width, height: 1.2)), with: .color(DB.edge))
            }
            .frame(height: 96).padding(.top, 8).accessibilityHidden(true)
            Text("The top is \(Int(top.rounded()))%.").font(DB.round(12)).foregroundStyle(DB.soft).padding(.top, 3)
            DBTaped("Memory on this Mac").padding(.top, 16)
            HStack(spacing: 14) { DBCircles(value: s.memFraction, mark: Readings.memory(monitor).mark).frame(width: 226); Text("\(Readings.memory(monitor).short) used").font(DB.round(13)).lineLimit(1) }.padding(.top, 6)
            DBTaped("What you can do").padding(.top, 16).padding(.bottom, 2)
            go("startup", "power", "Stop it opening when the Mac starts", .startup); go("network", "network", "See what it sends and receives", .network); go("uninstall", "trash.square", "Uninstall it, with its leftovers", .uninstaller)
            if a.canQuit {
                HStack(spacing: 12) { Button("Quit \(a.name)") { desk.quit(a, monitor) }; Text("It will ask you to save your work first.").font(DB.round(13)).foregroundStyle(DB.soft).lineLimit(1).minimumScaleFactor(0.8) }.padding(.top, 14)
            }
            DisclosureGroup("What's running inside it") { ProcessList(app: a).padding(.top, 4) }.font(DB.round(13, true)).padding(.top, 14)
        }
    }
    private func go(_ icon: String, _ symbol: String, _ text: String, _ t: ToolID) -> some View {
        DBRow(go: { model.route = .tool(t) }) { HStack(spacing: 12) { Icon(kit: icon, symbol, size: 22); Text(text).font(DB.round(14)).lineLimit(1); Spacer(minLength: 0); DBChevron() }.frame(height: 38.d) }
    }
}

// MARK: - Hardware

struct DBHardware: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var probe = NetProbe.shared
    @State private var detail: VitalID?
    @State private var network = false
    var body: some View {
        DBBook { left } right: { right }.foregroundStyle(DB.ink)
            .vitalDetail($detail, monitor: monitor, model: model)
            .sheet(isPresented: $network) { NetworkDetailSheet().environmentObject(monitor).themedPanel() }
            .onAppear { probe.start() }.homeFeed()
    }
    private var chip: String { Shots.active ? "Apple M3 Pro" : MacFacts.chip }
    private var left: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Hardware").font(DB.serif(34)).accessibilityAddTraits(.isHeader)
            Text("\(Clock.computer), with \(chip).").font(DB.serif(19, .medium)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) { Button("Drive Health") { model.route = .tool(.diskhealth) }; Button("Temperatures and Fans") { model.route = .tool(.sensors) }; Button("Wi-Fi") { model.route = .tool(.wifi) } }.padding(.vertical, 14)
            ForEach(Readings.heart(monitor, home, heat.celsius)) { r in Button { detail = Readings.detail(r.id) } label: { DBLevel(r: r) }.buttonStyle(.plain).accessibilityLabel(r.name).accessibilityValue(r.spoken) }
            DBTaped("Internet").padding(.top, 20)
            Button { network = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 24) { flow("Coming in", monitor.snap.netIn, monitor.netInHistory, DB.plum); flow("Going out", monitor.snap.netOut, monitor.netOutHistory, DB.yours) }
                    Text(probe.summary).font(DB.round(12)).foregroundStyle(DB.soft)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.top, 6).help("See the connection, how fast it answers, and the busiest moment lately")
        }
    }
    private func flow(_ name: String, _ v: Double, _ past: [Double], _ c: Color) -> some View { VStack(spacing: 4) { FactRow(name, Fmt.rate(v)); Trend(values: past, color: c, tip: false).frame(height: 26) }.frame(maxWidth: .infinity) }
    private var right: some View {
        let s = monitor.snap, total = Double(max(s.memTotal, 1))
        let parts: [(String, UInt64, Color)] = [("Apps", s.memApp, DB.plum), ("macOS", s.memWired, DB.yours), ("Compressed", s.memCompressed, DB.c("ribbon"))]
        return VStack(alignment: .leading, spacing: 0) {
            DBTaped("What's inside").padding(.top, 10)
            fact("Computer", Shots.active ? "MacBook Pro" : MacFacts.model); fact("Chip", "\(chip), \(ProcessInfo.processInfo.activeProcessorCount) cores"); fact("Memory", Fmt.gb(s.memTotal)); fact("Storage", Fmt.gb(s.diskTotal)); fact("System", MacFacts.macOS)
            DBTaped("Where the memory goes").padding(.top, 20)
            GeometryReader { g in
                HStack(spacing: 2) { ForEach(parts.indices, id: \.self) { i in Rectangle().fill(parts[i].2.opacity(0.85)).frame(width: max(0, g.size.width * CGFloat(Double(parts[i].1) / total))) }; Rectangle().fill(DB.rule) }
            }
            .frame(height: 12).padding(.top, 10)
            ForEach(parts.indices, id: \.self) { i in HStack(spacing: 10) { Circle().fill(parts[i].2).frame(width: 9, height: 9); Text(parts[i].0).font(DB.round(14)).foregroundStyle(DB.soft); Spacer(); Text(Fmt.gb(parts[i].1, 1)).font(DB.round(14)) }.frame(height: 30.d).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) } }
            DBTaped("How it's held up").padding(.top, 20)
            fact("On for", Clock.upFor)
            if let b = s.battery {
                if let h = b.health { fact("Battery holds", "\(Int(h))% of what it did when new") }
                if let c = b.cycles { fact("Battery charged", "\(c) of about 1,000 times") }
            }
            if !Shots.active, let d = MacFacts.setupDate { fact("Set up", "\(d.formatted(date: .abbreviated, time: .omitted)), \(MacFacts.age(since: d)) ago") }
        }
    }
    private func fact(_ k: String, _ v: String) -> some View {
        HStack(spacing: 12) { Text(k).font(DB.round(14)).foregroundStyle(DB.soft).frame(width: 130 * Face.scale, alignment: .leading); Text(v).font(DB.round(14)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0) }
            .frame(height: 32.d).overlay(alignment: .bottom) { Rectangle().fill(DB.rule).frame(height: 1) }.accessibilityElement(children: .combine)
    }
}

// MARK: - Tools, Files, and Settings

struct DBTools: View {
    @State private var query = ""
    var body: some View {
        let g = ToolGroup.found(query)
        DBBook {
            VStack(alignment: .leading, spacing: 0) {
                Text("Tools").font(DB.serif(34)).accessibilityAddTraits(.isHeader)
                Text("Everything Triage can do. Right-click one to give it a tab.").font(DB.round(14)).foregroundStyle(DB.soft).padding(.bottom, 4)
                if g.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.") }
                ForEach(g.prefix(2)) { group($0) }
                Spacer(minLength: 0)
                HStack { Spacer(); DBStem(names: ["fern", "lavender"], height: 118) }.frame(height: 60, alignment: .bottom)
            }
        } right: {
            VStack(alignment: .leading, spacing: 0) {
                FilterField(hint: "Find a tool", text: $query, search: true).padding(.top, 8).padding(.bottom, 14)
                ForEach(g.dropFirst(2)) { group($0) }
            }
        }
        .foregroundStyle(DB.ink)
    }
    private func group(_ x: ToolGroup) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            DBTaped(x.title).padding(.top, 18)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible())], spacing: 0) { ForEach(x.items) { t in ToolSpot(item: t) { hover in DBToolLine(t: t, hover: hover) } } }
        }
    }
}
private struct DBToolLine: View {
    let t: ToolGroup.Item, hover: Bool
    var body: some View { Skins.current.tile(TileParts(title: t.title, text: t.text, icon: t.icon, symbol: t.symbol, pinned: false, hover: hover)) }
}

struct DBFiles: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var preview = true
    var body: some View {
        GeometryReader { g in
            if g.size.width >= DBBook<EmptyView, EmptyView>.foldsAt, model.panes.count < 2 {
                HStack(spacing: 0) {
                    places.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    sheet.padding(.trailing, 26).frame(maxWidth: .infinity)
                }
                .background { DBFold() }
            } else {
                // two folders side by side, or one page: the places go in a column of their own
                HStack(spacing: 0) {
                    ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 14) { yours; mac }.padding(.leading, 28).padding(.trailing, 8).padding(.top, 26) }.frame(width: 178)
                    sheet.padding(.trailing, 26)
                }
                .overlay(alignment: .trailing) {
                    if preview && !model.active.selection.isEmpty && g.size.width < DBBook<EmptyView, EmptyView>.foldsAt { DBPeek(pane: model.active).padding(18).frame(width: 290).frame(maxHeight: .infinity, alignment: .top).background { DBPaper() }.clipped().shadow(color: DB.shade.opacity(0.4), radius: 14).padding(.top, 104) }
                }
                .environment(\.narrow, true)
            }
        }
        .foregroundStyle(DB.ink)
    }
    private var sheet: some View { VStack(spacing: 0) { FilesHead(pane: model.active, mode: $mode); PanesRow(); FilesFoot(pane: model.active) } }
    private var yours: some View { VStack(alignment: .leading, spacing: 4) { DBTaped("Places"); PlacesList(.yours) { DBPlace(f: $0) } } }
    private var mac: some View { VStack(alignment: .leading, spacing: 4) { DBTaped("This Mac"); PlacesList(.mac) { DBPlace(f: $0) } } }
    private var places: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(showsIndicators: false) { HStack(alignment: .top, spacing: 26) { yours.frame(maxWidth: .infinity, alignment: .leading); mac.frame(maxWidth: .infinity, alignment: .leading) }.padding(.horizontal, 40).padding(.top, 28) }
            if preview { DBPeek(pane: model.active).padding(.horizontal, 40).padding(.bottom, 18).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
private struct DBPlace: View {
    let f: PlaceFace
    var body: some View {
        HStack(spacing: 10) {
            Icon(f.symbol, size: 20)
            Text(f.name).font(DB.round(14, f.on)).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 2)
            if let n = f.note { Text(n.replacingOccurrences(of: " free", with: "")).font(DB.round(12)).foregroundStyle(DB.soft).fixedSize() }
            if let e = f.eject { EjectKey(eject: e) }
        }
        .foregroundStyle(DB.ink).frame(height: 27.d).background { if f.on || f.hover { DBMark(faint: !f.on).padding(.horizontal, -8) } }.help(f.note ?? "")
    }
}

/// The chosen file: its picture taped in, its facts, and whether it can go.
private struct DBPeek: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View {
        if pane.selection.count == 1, let u = pane.selection.first { DBFile(url: u).id(u) }
        else { Text(pane.selection.isEmpty ? "Choose a file to see it here, and whether it's safe to delete." : "\(pane.selection.count) things chosen").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
    }
}
private struct DBFile: View {
    let url: URL
    @EnvironmentObject var model: AppModel
    @State private var info: [InfoRow] = []
    @State private var verdict: Verdict?
    private var plain: Bool { [.archives, .installers, .audio, .other].contains(FileKind.of(url.pathExtension)) && url.pathExtension != "app" }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 22) { picture; facts.frame(minWidth: 190, maxWidth: .infinity, alignment: .leading) }
                VStack(alignment: .leading, spacing: 12) { picture; facts }
            }
            if let v = verdict {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Can I delete this?").font(DB.round(13, true)).foregroundStyle(DB.yours)
                    (Text(v.level.title + ". ").font(DB.round(13, true)) + Text(v.reasons.joined(separator: " ")).font(DB.round(13))).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(DB.ink)
        .task(id: url) {
            let u = url
            async let i = Work.run { SearchPreview.details(for: u) }
            async let v = Work.run { DeleteAdvisor.assess(u) }
            info = await i
            verdict = await v
        }
    }
    private var picture: some View {
        ZStack {
            Rectangle().fill(DB.c("tapeHome").opacity(0.45))
            if plain { Icon(kit: FileWords.icon(url.pathExtension), "doc", size: 62) } else { Thumb(url: url, size: 200).padding(8) }
        }
        .frame(width: 156, height: 112).padding(8).background(DB.slip).shadow(color: DB.shade.opacity(0.35), radius: 3, y: 2)
        .overlay(alignment: .top) { DBTape("tapeTools", .stripe, tilt: -3).frame(width: 58, height: 20).offset(y: -9) }.rotationEffect(.degrees(-1)).padding(.top, 10)
    }
    private var facts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(url.lastPathComponent).font(DB.serif(19, .medium)).lineLimit(2).textSelection(.enabled)
            Text(line).font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true)
            if let m = info.first(where: { $0.k == "Modified" }) { Text("Changed \(m.v)").font(DB.round(13)).foregroundStyle(DB.soft).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                Button("Open") { model.open(url, in: model.active) }
                if verdict?.level != .system { Button("Move to Trash") { model.trash([url]) }.help("You can undo this.") }
            }
            .controlSize(.small).padding(.top, 8)
        }
    }
    private var line: String {
        let kind = FileWords.kind(url.pathExtension, folder: FS.isFolder(url)), size = info.first { $0.k == "Size" }?.v, big = info.first { $0.k == "Dimensions" }?.v
        return ([kind, size, big].compactMap { $0 }).joined(separator: ", ")
    }
}

struct DBSettings: View {
    let p: SettingsParts
    private static let about = ["Appearance": "Theme, cover, and evening", "Phone": "Who can see this Mac", "Alerts": "What's worth telling you", "Menu bar": "The small panel up top", "Files": "How folders open", "AI": "Helpers, and what they may do", "Privacy": "What's kept, and where", "Advanced": "For the curious", "Plan": "Your plan and receipts"]
    var body: some View {
        GeometryReader { g in
            let two = g.size.width >= DBBook<EmptyView, EmptyView>.foldsAt
            HStack(alignment: .top, spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Settings").font(DB.serif(34)).padding(.bottom, 8)
                        ForEach(p.lines) { l in
                            DBRow(on: l.on, go: l.pick) {
                                HStack(spacing: 14) {
                                    Icon(kit: l.icon, l.symbol, size: 22)
                                    VStack(alignment: .leading, spacing: 0) { Text(l.title).font(DB.round(14, true)); if two { Text(Self.about[l.title] ?? "").font(DB.round(12)).foregroundStyle(DB.soft).lineLimit(1) } }
                                    Spacer(minLength: 0)
                                    if two { DBChevron() }
                                }
                                .frame(height: (two ? 50 : 38).d)
                            }
                        }
                    }
                    .padding(.leading, two ? 40 : 28).padding(.trailing, two ? 40 : 14).padding(.vertical, 28)
                }
                .frame(width: two ? g.size.width / 2 : 190)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) { Text(p.title).font(DB.serif(34)).accessibilityAddTraits(.isHeader); p.page }.padding(.leading, two ? 40 : 14).padding(.trailing, 40).padding(.vertical, 28)
                }
                .id(p.title)
            }
            .background { if two { DBFold() } }
        }
        .foregroundStyle(DB.ink)
    }
}
