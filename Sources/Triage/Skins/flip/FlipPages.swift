import SwiftUI
import AppKit

// MARK: - Home

struct FlipHome: View {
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
            let slim = g.size.width < 860
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    top
                    ForEach(needs.list.prefix(3)) { need($0) }
                    if needs.list.count > 3 {
                        Button("See All in Alerts") { allNeeds = true }.buttonStyle(.quiet)
                            .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                    }
                    if HomeNotices.any { HomeNotices() }
                    Button { model.route = .heart } label: { FlipBeating(place: .home, height: slim ? 92 : 148, digits: slim ? 50 : 68, side: 142) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
                    meters(slim)
                    FlipDots().padding(.vertical, 2)
                    quarter(slim)
                }
                .padding(.horizontal, 18).padding(.top, 13).padding(.bottom, 12)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed()
    }

    private var top: some View {
        let calm = HeartWords.sentence(monitor), t = Clock.now
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Clock.greeting).font(Clam.font(25, 8)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                (Text(calm.hasPrefix("Nothing") ? "Your Mac is running easy. " : calm + " ").font(Clam.font(14)) + Text(needs.list.isEmpty ? "Nothing needs you." : Needs.sentence(needs.list.count)).font(Clam.font(14, 8))).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 0) { FlipSmall(t.formatted(.dateTime.weekday(.wide).month(.wide).day())); FlipSmall(t.formatted(date: .omitted, time: .shortened)) }.fixedSize()
        }
    }
    private func need(_ n: Need) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return HStack(spacing: 14) {
            Icon(kit: n.icon, n.symbol, size: 26)
            VStack(alignment: .leading, spacing: 0) { Text(n.title).font(Clam.font(14, 7)).fixedSize(horizontal: false, vertical: true); Text(n.text).font(Clam.font(13)).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) }.buttonStyle(.main) }
        }
        .padding(.leading, 14).padding(.trailing, 9).padding(.vertical, 5).frame(minHeight: 46).background(Clam.needs, in: shape).overlay { shape.strokeBorder(Clam.now.ink, lineWidth: 1.5) }
    }

    /// The two you'd act on have their buttons; with less room, or something past its mark, every reading gets a plain bar.
    @ViewBuilder private func meters(_ slim: Bool) -> some View {
        let all = Readings.home(monitor, home, heat.celsius), calm = !slim && all.allSatisfy { $0.past == nil }
        if calm {
            HStack(spacing: 30) { ForEach(all.filter { $0.id != "battery" }) { r in meter(r, r.id == "storage" ? "Free Up Space" : "See Apps") } }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3), spacing: 8) { ForEach(all) { r in Button { OpenReading.home(r, model, $detail) } label: { meter(r, nil).contentShape(Rectangle()) }.buttonStyle(.plain) } }
        }
    }
    private func meter(_ r: Reading, _ button: String?) -> some View {
        let i = OpenReading.icon(r.id), long = r.id == "storage" ? "\(r.amount) \(r.rest)" : r.id == "memory" ? "\(r.short) used" : r.amount
        return VStack(spacing: 1) {
            HStack(spacing: 8) {
                Icon(kit: i.kit, i.symbol, size: 22); Text(r.name).font(Clam.font(14, 7)).fixedSize(); Spacer(minLength: 4)
                Text((button == nil ? r.short : long) + (r.past.map { ", " + $0 } ?? "")).font(Clam.font(14, r.past == nil ? 5 : 8)).lineLimit(1).minimumScaleFactor(0.75)
            }
            HStack(spacing: 10) {
                FlipBar(value: r.value, mark: r.mark, fill: Clam.fill(r.past == nil ? r.id : "melon"), tall: 14)
                if let b = button { Button(b) { OpenReading.home(r, model, $detail) }.controlSize(.small).fixedSize() }
            }
        }
        .help(r.who).accessibilityElement(children: .combine).accessibilityLabel(r.name).accessibilityValue(r.spoken)
    }

    // MARK: The four corners of the day

    @ViewBuilder private func quarter(_ slim: Bool) -> some View {
        let day = store.shown("home.day"), old = store.shown("home.downloads"), files = store.shown("home.recent")
        if slim {
            VStack(alignment: .leading, spacing: 16) {
                if day { HStack(alignment: .top, spacing: 26) { screen; hearts } }
                if old || files { HStack(alignment: .top, spacing: 26) { if old { downloads }; if files { recent } } }
            }
        } else { HStack(alignment: .top, spacing: 26) { if day { screen; hearts }; if old { downloads.frame(maxWidth: 186) }; if files { recent } } }
    }
    private func head(_ a: String, _ b: String = "") -> some View { HStack(spacing: 6) { Text(a).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 0); Text(b).fixedSize() }.font(Clam.font(14, 8)) }
    private var screen: some View {
        let d = home.day, most = max(d.top.first?.secs ?? 1, 1), caps = ["aqua", "lilac", "lemon", "peach"]
        return VStack(alignment: .leading, spacing: 0) {
            head("Screen time", Fmt.hours(d.total)); FlipSmall("Last 24 hours")
            if d.top.isEmpty { FlipSmall("It fills in as you use this Mac.").fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            ForEach(Array(d.top.enumerated()), id: \.element.id) { i, a in
                HStack(spacing: 8) {
                    Text(a.name.prefix(1).uppercased()).font(Clam.font(11, 8)).frame(width: 19, height: 19).background(Clam.fill(caps[i % 4]), in: RoundedRectangle(cornerRadius: 6)).overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Clam.now.ink, lineWidth: 1.5) }.accessibilityHidden(true)
                    Text(a.name).font(Clam.font(14)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    FlipBar(value: a.secs / most, fill: Clam.fill("peach"), tall: 11).frame(width: 52)
                    Text(Fmt.hours(a.secs)).font(Clam.font(14)).fixedSize().frame(width: 56 * Face.scale, alignment: .trailing)
                }
                .frame(height: 26.d)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var hearts: some View {
        Button { model.route = .tool(.history) } label: {
            VStack(alignment: .leading, spacing: 0) { head("Heart, last 24 hours"); FlipSmall(home.day.heartLine).lineLimit(1).minimumScaleFactor(0.75); FlipHill(day: home.day).frame(height: 106) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .topLeading).help("Open Health History")
    }
    private var downloads: some View {
        VStack(alignment: .leading, spacing: 0) {
            head("Downloads", home.old.count == 0 ? "" : Fmt.gb(home.old.bytes, 1))
            FlipSmall(home.old.count == 0 ? "Nothing old in there." : "\(home.old.count) file\(home.old.count == 1 ? "" : "s") you haven't opened in 90 days.").fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            HStack(spacing: 13) { ForEach(["installer", "archive", "video", "picture"], id: \.self) { Icon(kit: $0, "doc", size: 26) } }.padding(.vertical, 10)
            Button("Tidy Downloads") { model.route = .tidy }.controlSize(.small).fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.route = .files } label: { head("Recent files").contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Files")
            if home.recent.isEmpty { FlipSmall("Files you add or change show up here.").fixedSize(horizontal: false, vertical: true) }
            ForEach(home.recent) { f in
                FlipRow(go: { NSWorkspace.shared.open(f.url) }) {
                    HStack(spacing: 7) { Icon(kit: FileWords.icon(f.url.pathExtension), "doc", size: 21); Text(f.name).font(Clam.font(14)).lineLimit(1).truncationMode(.middle); Spacer(minLength: 4); FlipSmall(Clock.short(f.modified)).fixedSize() }.frame(height: 29.d)
                }
                .recentMenu(f, model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Heart

struct FlipHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 860
            VStack(spacing: 0) {
                FlipTitle(icon: "heart", title: "Heart") { FlipSmall(HeartWords.sentence(monitor)).lineLimit(1) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        FlipBeating(place: .heart, height: slim ? 150 : 204, digits: slim ? 78 : 104, side: slim ? 170 : 200, health: true).help("Your Mac's heart rate")
                        if slim { made; lately } else { HStack(alignment: .top, spacing: 26) { made; lately.frame(width: 290) } }
                        if let h = monitor.heart { SuggestionsCard(reading: h) }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                }
            }
            .environment(\.narrow, true)
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed(apps: true)
    }
    private var made: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("What it's made of").font(Clam.font(14, 8)).padding(.bottom, 4)
            ForEach(Readings.heart(monitor, home, heat.celsius)) { r in Button { detail = Readings.detail(r.id) } label: { FlipLevel(r: r) }.buttonStyle(.plain).accessibilityLabel(r.name).accessibilityValue(r.spoken) }
        }
    }
    private var lately: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.route = .tool(.history) } label: { VStack(alignment: .leading, spacing: 0) { Text("Last 24 hours").font(Clam.font(14, 8)); FlipSmall(home.day.heartLine).lineLimit(1).minimumScaleFactor(0.75); FlipHill(day: home.day).frame(height: 122) }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Health History")
            FlipSmall("\(HeartWords.lately(monitor)). Under 100 is Calm, 100 to 139 is Busy, 140 and up is Working hard.").fixedSize(horizontal: false, vertical: true).padding(.top, 6)
        }
    }
}

// MARK: - Free Up Space

struct FlipSpace: View {
    let p: SpaceFacts
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open: Set<String> = []
    private static let inks = ["aqua", "lemon", "lilac", "peach", "leaf"]
    var body: some View {
        VStack(spacing: 0) {
            FlipTitle(icon: "space", title: "Free Up Space") { FlipSmall("\(Fmt.gb(monitor.snap.diskFree)) free of \(Fmt.gb(monitor.snap.diskTotal))") }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .bottom, spacing: 14) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Fmt.gb(p.ticked, 1)).font(Clam.font(46, 8)).tracking(-1).frame(height: 48 * Face.scale)
                            Text(p.measuring ? "Looking for what could go" : p.total > 0 ? "ticked, of \(Fmt.gb(p.total, 1)) you could free up" : "There's nothing to clear").font(Clam.font(14))
                        }
                        Spacer(minLength: 8)
                        Button("Measure Again", action: p.again).buttonStyle(.quiet).controlSize(.small).padding(.bottom, 9)
                        Button(p.working ?? (p.ticked > 0 ? "Free Up \(Fmt.gb(p.ticked, 1))" : "Nothing Ticked"), action: p.clear).buttonStyle(.main).controlSize(.large).disabled(p.ticked == 0 || p.working != nil)
                    }
                    if p.total > 0 { strip.padding(.top, 14).padding(.bottom, 8) }
                    if let r = p.result { r.padding(.vertical, 6) }
                    ForEach(p.groups) { row($0) }
                    FlipSmall("What you tick goes to the Trash first, and you can undo it. The Trash is never ticked for you.").fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
    }
    /// Everything that could go, side by side at its size; what's ticked is colored in.
    private var strip: some View {
        GeometryReader { g in
            let list = p.groups.filter { ($0.size ?? 0) > 0 }, w = g.size.width - CGFloat(max(list.count - 1, 0)) * 4, sum = Double(max(p.total, 1))
            HStack(spacing: 4) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                    let wide = max(10, w * CGFloat(Double(t.size ?? 0) / sum)), shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                    Button(action: t.toggle) {
                        Text(wide > 66 * Face.scale ? Fmt.gb(t.size ?? 0, 1) : " ").font(Clam.font(13, 7)).lineLimit(1).padding(.leading, 9).frame(width: wide, height: 34, alignment: .leading)
                            .background(t.on ? Clam.fill(Self.inks[i % 5]) : Clam.now.paper, in: shape).overlay { shape.strokeBorder(Clam.now.ink, lineWidth: 1.5) }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("\(t.title), \(Fmt.gb(t.size ?? 0, 1))").accessibilityHidden(true)
                }
            }
        }
        .frame(height: 34)
    }
    private func row(_ t: SpaceFacts.Group) -> some View {
        let shown = open.contains(t.id) && !t.parts.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            FlipRow(go: t.toggle) {
                HStack(spacing: 14) {
                    Toggle(t.title, isOn: Binding(get: { t.on }, set: { _ in t.toggle() })).toggleStyle(SkinCheck(some: t.on && t.some != nil)).noLabel()
                    Icon(t.symbol, size: 30)
                    VStack(alignment: .leading, spacing: 0) { Text(t.title).font(Clam.font(15, 7)); FlipSmall(t.some ?? t.detail).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
                    if !t.parts.isEmpty {
                        Button { if shown { open.remove(t.id) } else { open.insert(t.id) } } label: { HStack(spacing: 7) { Text(shown ? "Hide what's in it" : "See what's in it").font(Clam.font(13, 7)); FlipChevron().rotationEffect(.degrees(shown ? 90 : 0)) }.contentShape(Rectangle()) }.buttonStyle(.plain).fixedSize()
                    }
                    Text(t.size.map { Fmt.gb($0, 1) } ?? "Counting").font(Clam.font(t.size == nil ? 14 : 23, 8)).fixedSize().frame(width: 112 * Face.scale, alignment: .trailing)
                }
                .frame(minHeight: 60.d)
            }
            .contextMenu { Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…", action: t.ask); Button("Measure Again", action: p.again) }
            if shown { SpaceInside(t: t).padding(.leading, 36).padding(.bottom, 10) }
            FlipDots()
        }
    }
}

// MARK: - Apps

struct FlipApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var desk = AppsDesk.shared
    @Environment(\.narrow) private var narrow
    var body: some View {
        let list = desk.list(monitor), me = desk.one(monitor)?.id, s = monitor.snap
        VStack(spacing: 0) {
            FlipTitle(icon: "apps", title: "Apps") {
                HStack(spacing: 10) {
                    FilterField(hint: "Find an app", text: $desk.filter).frame(width: 150)
                    ThemeSegments(selection: Binding(get: { desk.sort.key == "cpu" ? "cpu" : "memory" }, set: { desk.sort = ColumnSort(key: $0, ascending: false) }), options: [("memory", "Memory"), ("cpu", "Processor")]).frame(width: 190)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 36) { figure(Fmt.gb(s.memUsed).replacingOccurrences(of: " GB", with: ""), "of \(Fmt.gb(s.memTotal)) memory used"); figure("\(Int(s.cpu.rounded()))%", "of the processor busy") }
                    HStack(spacing: 14) {
                        Color.clear.frame(width: 24, height: 1)
                        ColumnHeader("App", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
                        ColumnHeader("Processor", width: 90, sortKey: "cpu", sort: $desk.sort, defaultAscending: false, right: true)
                        ColumnHeader("Memory", width: 90, sortKey: "memory", sort: $desk.sort, defaultAscending: false, right: true)
                        if !narrow { TableTitle("Processor, 90 seconds").frame(width: 180, alignment: .leading).padding(.leading, 12) }
                        Color.clear.frame(width: 60, height: 1)
                    }
                    .frame(height: 30.d).overlay(alignment: .bottom) { Rectangle().fill(Clam.now.ink).frame(height: 1.5) }
                }
                .padding(.horizontal, 22).padding(.top, 10)
                WholeRowList(row: 44.d + 2) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(list) { a in row(a, a.id == me) }
                        if list.isEmpty { Note(.empty, icon: "magnifyingglass", "No app like that.", text: "Try another word.") }
                        FlipSmall("Quit asks each app to close the normal way, so you can save first.").padding(.vertical, 12)
                    }
                    .padding(.horizontal, 22)
                }
                .padding(.bottom, 4)
            }
        }
        .appsDesk()
    }
    private func figure(_ n: String, _ t: String) -> some View { HStack(alignment: .lastTextBaseline, spacing: 6) { Text(n).font(Clam.font(28, 8)); Text(t).font(Clam.font(14)) }.fixedSize() }
    private func row(_ a: AppUsage, _ on: Bool) -> some View {
        VStack(spacing: 0) {
            FlipRow(on: on, go: { if on { desk.flip(a) }; desk.picked = a.id }) {
                HStack(spacing: 14) {
                    AppIcon(app: a, size: 24)
                    Text(a.name).font(Clam.font(14, on ? 8 : 7)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(Int(a.cpu.rounded()))%").font(Clam.font(14)).frame(width: 90, alignment: .trailing)
                    Text(Fmt.gb(a.memory, 1)).font(Clam.font(15, 7)).frame(width: 90, alignment: .trailing)
                    if !narrow { Trend(values: a.history, range: 0...max(20, a.history.max() ?? 0), color: Clam.now.ink, width: 2, tip: false).frame(width: 180, height: 24).padding(.leading, 12) }
                    Button("Quit") { desk.quit(a, monitor) }.controlSize(.small).disabled(!a.canQuit).frame(width: 60).help(a.canQuit ? "Ask \(a.name) to close" : "macOS needs this one").accessibilityLabel("Quit \(a.name)")
                }
                .frame(height: 44.d)
            }
            .appMenu(a, monitor)
            if desk.open.contains(a.id) { ProcessList(app: a).padding(.leading, 38).padding(.vertical, 8) }
            FlipDots()
        }
    }
}

// MARK: - Tools, Files, and Settings

struct FlipTools: View {
    @Environment(\.narrow) private var narrow
    @State private var query = ""
    private static let caps = ["Make room": "peach", "Speed up": "lemon", "Files and PDFs": "lilac", "This computer": "aqua"]
    var body: some View {
        let groups = ToolGroup.found(query)
        VStack(spacing: 0) {
            FlipTitle(icon: "tools", title: "Tools") { FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 200) }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if groups.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.") }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: narrow ? 2 : 4), alignment: .leading, spacing: 16) { ForEach(groups) { column($0) } }
                    FlipSmall("Pinned tools stay on the left, under Tools. Right-click one to pin it.")
                }
                .padding(.horizontal, 18).padding(.vertical, 14)
            }
        }
    }
    private func column(_ g: ToolGroup) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return VStack(alignment: .leading, spacing: 1) {
            Text(g.title).font(Clam.font(14, 8)).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 28.d, alignment: .leading).background(Clam.fill(Self.caps[g.title] ?? "leaf"), in: shape).overlay { shape.strokeBorder(Clam.now.ink, lineWidth: 1.5) }.padding(.bottom, 5).accessibilityAddTraits(.isHeader)
            ForEach(g.items) { t in ToolSpot(item: t) { hover in FlipToolLine(t: t, hover: hover) } }
        }
    }
}
private struct FlipToolLine: View {
    let t: ToolGroup.Item, hover: Bool
    var body: some View { Skins.current.tile(TileParts(title: t.title, text: t.text, icon: t.icon, symbol: t.symbol, pinned: false, hover: hover)) }
}

struct FlipFiles: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var preview = true
    @Environment(\.narrow) private var narrow
    var body: some View {
        let p = Clam.now
        VStack(spacing: 0) {
            FilesHead(pane: model.active, mode: $mode).padding(.top, -6).padding(.bottom, -2).background(p.band).overlay(alignment: .bottom) { Rectangle().fill(p.rule).frame(height: 1.5) }
            HStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) { PlacesList(.yours) { FlipPlace(f: $0) }; FlipDots().padding(8); PlacesList(.mac) { FlipPlace(f: $0) } }.padding(.horizontal, 7).padding(.vertical, 9)
                }
                .frame(width: 136)
                Rectangle().fill(p.rule).frame(width: 1.5)
                VStack(spacing: 0) { PanesRow().padding(.leading, -6).padding(.top, 4); FilesFoot(pane: model.active) }
                if preview && !narrow && model.panes.count < 2 { Rectangle().fill(p.rule).frame(width: 1.5); InspectorSlot(pane: model.active).frame(maxHeight: .infinity) }
            }
            .overlay(alignment: .trailing) {
                if preview && narrow && !model.active.selection.isEmpty { InspectorSlot(pane: model.active).frame(maxHeight: .infinity).background(p.lcd).overlay(alignment: .leading) { Rectangle().fill(p.ink).frame(width: 1.5) } }
            }
        }
    }
}
private struct FlipPlace: View {
    let f: PlaceFace
    var body: some View {
        HStack(spacing: 8) {
            Icon(f.symbol, size: 21)
            Text(f.name).font(Clam.font(14, f.on ? 8 : 5)).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let e = f.eject { EjectKey(eject: e) }
        }
        .padding(.horizontal, 8).frame(height: 31.d).background(f.on ? Clam.now.pick : f.hover ? Clam.now.band : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).help(f.note ?? "")
    }
}

struct FlipSettings: View {
    let p: SettingsParts
    var body: some View {
        VStack(spacing: 0) {
            FlipTitle(icon: "settings", title: "Settings") { FlipSmall(p.title) }
            HStack(alignment: .top, spacing: 0) {
                ScrollView(showsIndicators: false) { VStack(spacing: 2) { ForEach(p.lines) { FlipSection(l: $0) } }.padding(10) }.frame(width: 178)
                Rectangle().fill(Clam.now.rule).frame(width: 1.5)
                ScrollView { p.page.padding(.horizontal, 22).padding(.vertical, 16) }.id(p.title)
            }
        }
    }
}
private struct FlipSection: View {
    let l: SettingsParts.Line
    @State private var hover = false
    var body: some View {
        Button(action: l.pick) {
            HStack(spacing: 10) { Icon(kit: l.icon, l.symbol, size: 22); Text(l.title).font(Clam.font(14, l.on ? 8 : 5)).lineLimit(1); Spacer(minLength: 0) }
                .padding(.horizontal, 10).frame(height: 39.d).background(l.on ? Clam.now.pick : hover ? Clam.now.band : .clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.accessibilityAddTraits(l.on ? .isSelected : [])
    }
}
