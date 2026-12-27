import SwiftUI
import AppKit

/// A row you can press, with the band and the hand.
struct SPRow<C: View>: View {
    var hand = true
    let go: () -> Void
    @ViewBuilder let content: (_ hover: Bool) -> C
    @State private var hover = false
    var body: some View {
        Button(action: go) { content(hover).padding(.horizontal, 6).background { if hover { SPBand() } }.hand(hover && hand).padding(.horizontal, -6).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
private struct SPTwo: View {
    let a: String, b: String
    var ink = SP.gold, value = SP.ivory
    var body: some View { HStack(spacing: 8) { SPText(a, ink).lineLimit(1); Spacer(minLength: 4); SPText(b, value).lineLimit(1) } }
}

// MARK: - Home: the party screen

struct SPHome: View {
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
            let slim = g.size.width < 800
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        lead(slim)
                        ForEach(needs.list.dropFirst().prefix(2)) { n in SPNeed(n: n).inWindow().fixedSize(horizontal: false, vertical: true) }
                        if needs.list.count > 3 {
                            Button("See All in Alerts") { allNeeds = true }.buttonStyle(.quiet).inWindow().fixedSize(horizontal: false, vertical: true)
                                .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                        }
                        if HomeNotices.any { HomeNotices().inWindow().fixedSize(horizontal: false, vertical: true) }
                        if slim { party(true).inWindow().overlay(alignment: .bottom) { if hasDay { SPArt("more-down").offset(y: 3).allowsHitTesting(false) } } }
                    }
                    .frame(minHeight: slim ? g.size.height : nil, alignment: .top)      // the first screen, whole; the day is below it
                    if slim {
                        if hasDay { day.inWindow().fixedSize(horizontal: false, vertical: true) }
                        if store.shown("home.actions") { quick.inWindow().fixedSize(horizontal: false, vertical: true) }
                    } else {
                        HStack(spacing: 0) {
                            party(false).inWindow()
                            if hasDay { day.inWindow().frame(width: min(420, max(340, g.size.width * 0.4))) }
                        }
                    }
                }
                .frame(minHeight: g.size.height, alignment: .top)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed()
    }
    private var hasDay: Bool { store.shown("home.day") || store.shown("home.recent") || store.shown("home.downloads") }

    private func lead(_ slim: Bool) -> some View {
        let n = needs.list.first, count = needs.list.count
        return HStack(spacing: 48) {
            VStack(alignment: .leading, spacing: slim ? 0 : 4) {
                if slim { SPText(Clock.greeting + ".", SP.gold); SPText(Needs.sentence(count), big: true).fixedSize(horizontal: false, vertical: true) }
                else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) { SPText(Clock.greeting + ".", SP.gold, big: true).fixedSize(); SPText(Needs.sentence(count), big: true).fixedSize() }
                        VStack(alignment: .leading, spacing: 0) { SPText(Clock.greeting + ".", SP.gold); SPText(Needs.sentence(count), big: true) }
                    }
                }
                if let n { SPText(n.title + ".").fixedSize(horizontal: false, vertical: true) } else { SPText("Nothing needs you right now.", SP.blue) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            if let n, !n.button.isEmpty {
                Button { needs.act(n, model, monitor) } label: { Text(n.button).font(SP.main()).padding(.horizontal, 14).padding(.vertical, 6) }.buttonStyle(.main).hand(true, -46).fixedSize()
            }
        }
        .inWindow(.leading).frame(minHeight: slim ? 112 : 96).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The party

    private func party(_ slim: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.route = .heart } label: {
                HStack(alignment: .top, spacing: 14) {
                    SPPulse(place: .home).frame(height: 92)
                    VStack(alignment: .leading, spacing: 4) { SPText("Heart", SP.gold); SPHeartRate() }.fixedSize(horizontal: true, vertical: false).frame(minWidth: 146, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
            HStack(alignment: .top, spacing: 14) {
                SPPortrait(name: "cast-leader")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center) { SPText(Clock.computer, SP.gold, big: true).lineLimit(1).minimumScaleFactor(0.5); Spacer(minLength: 6); SPText("Health \(HeartWords.health(monitor)) of 100", SP.blue).fixedSize() }.frame(height: 30)
                    ForEach(Readings.home(monitor, home, heat.celsius).suffix(3)) { r in level(r) }
                }
            }
            .padding(.top, 12)
            if store.shown("home.apps") { SPLine().padding(.top, 8); busiest(slim ? 2 : 4) }
            Spacer(minLength: 0)
        }
    }
    private func level(_ r: Reading) -> some View {
        let i = OpenReading.icon(r.id)
        return SPRow(go: { OpenReading.home(r, model, $detail) }) { hover in
            HStack(spacing: 6) {
                SPIcon(i.kit, i.symbol)
                SPText(r.name, hover ? SP.gold : SP.ivory).lineLimit(1).frame(width: 76 * SP.step, alignment: .leading)
                SPGauge(value: r.value, mark: r.mark, id: r.id, past: r.past != nil)
                SPText(r.short, r.past == nil ? SP.ivory : SP.rose).lineLimit(1).frame(width: 114 * SP.step, alignment: .trailing)
            }
            .frame(height: 26 * SP.step)
        }
        .help(r.who).accessibilityLabel(r.name).accessibilityValue(r.spoken)
    }
    private func busiest(_ count: Int) -> some View {
        let all = Array(monitor.apps.filter { !$0.isSystem }.sorted { $0.memory > $1.memory }.prefix(count)), most = Double(max(all.first?.memory ?? 1, 1))
        return VStack(alignment: .leading, spacing: 4) {
            SPTwo(a: "Busiest apps", b: "by memory", value: SP.blue).padding(.top, 6)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible())], spacing: 4) {
                ForEach(all) { a in
                    SPRow(hand: false, go: { AppsDesk.shared.sort = ColumnSort(key: "memory", ascending: false); AppsDesk.shared.picked = a.id; model.route = .apps }) { hover in
                        HStack(spacing: 10) {
                            SPFace(app: a)
                            VStack(alignment: .leading, spacing: 0) {
                                ViewThatFits(in: .horizontal) { SPText(a.name, hover ? SP.gold : SP.ivory, big: true).fixedSize(); SPText(a.name, hover ? SP.gold : SP.ivory).lineLimit(1) }.frame(height: 30)
                                SPGauge(value: Double(a.memory) / most, id: "memory")
                                SPText("\(Fmt.gb(a.memory, 1)) memory", SP.blue).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
    private var quick: some View {
        HStack(spacing: 6) {
            SpeedKey { HStack(spacing: 4) { SPIcon("speedup", "speedometer"); Text("Speed Up") } }
            VolumeKey { HStack(spacing: 4) { SPIcon("volume", "speaker.wave.2"); Text("Volume") } }
            Button { QuickAction.sleep() } label: { HStack(spacing: 4) { SPIcon("sleep", "moon"); Text("Sleep") } }
        }
    }

    // MARK: The day

    private var day: some View {
        let d = home.day, most = max(d.top.first?.secs ?? 1, 1)
        return VStack(alignment: .leading, spacing: 0) {
            if store.shown("home.day") {
                SPTwo(a: "Screen time, last 24 hours", b: Fmt.hours(d.total)).padding(.bottom, 4)
                ForEach(d.top) { a in
                    HStack(spacing: 8) {
                        SPText(a.name).lineLimit(1).frame(width: 88 * SP.step, alignment: .leading)
                        SPGauge(value: a.secs / most, id: "heat")
                        SPText(Fmt.hours(a.secs)).fixedSize().frame(width: 62 * SP.step, alignment: .trailing)
                    }
                    .frame(height: 22 * SP.step)
                }
                if d.top.isEmpty { SPText("It fills in as you use this Mac.", SP.blue) }
                SPLine().padding(.vertical, 6)
                Button { model.route = .tool(.history) } label: {
                    VStack(alignment: .leading, spacing: 0) { SPText("Heart, last 24 hours", SP.gold); SPText(d.heartLine).lineLimit(1).minimumScaleFactor(0.8); SPHill(day: d).frame(height: 42).padding(.top, 2) }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Open Health History")
            }
            if store.shown("home.recent") {
                if store.shown("home.day") { SPLine().padding(.vertical, 6) }
                SPText("Recent files", SP.gold)
                if home.recent.isEmpty { SPText("Files you add or change show up here.", SP.blue).fixedSize(horizontal: false, vertical: true) }
                ForEach(home.recent) { f in
                    SPRow(go: { NSWorkspace.shared.open(f.url) }) { hover in
                        HStack(spacing: 6) { SPIcon(FileWords.icon(f.url.pathExtension), "doc"); SPText(f.name, hover ? SP.gold : SP.ivory).lineLimit(1).truncationMode(.middle); Spacer(minLength: 6); SPText(Clock.short(f.modified), SP.blue).fixedSize() }.frame(height: 27 * SP.step)
                    }
                    .recentMenu(f, model)
                }
            }
            if store.shown("home.downloads") {
                SPLine().padding(.vertical, 6)
                SPRow(go: { model.route = .tidy }) { _ in
                    HStack(spacing: 6) { SPIcon("tidy", "tray.and.arrow.down"); VStack(alignment: .leading, spacing: -3) { SPText("Downloads", SP.gold); SPText(home.old.count == 0 ? "Nothing old in there" : "\(Fmt.gb(home.old.bytes, 1)) not opened in 90 days").lineLimit(1) }; Spacer(minLength: 0) }
                }
                .help("Tidy Downloads")
            }
            Spacer(minLength: 0)
        }
    }
}

private struct SPNeed: View {
    let n: Need
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 12) {
            SPIcon(n.icon, n.symbol)
            VStack(alignment: .leading, spacing: 0) { SPText(n.title, n.hot ? SP.rose : SP.ivory).fixedSize(horizontal: false, vertical: true); SPText(n.text, SP.blue).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 8)
            if !n.button.isEmpty { Button(n.button) { Needs.shared.act(n, model, monitor) } }
        }
    }
}

// MARK: - Heart

struct SPHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 800
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 14) { SPText("Heart", SP.gold); SPText(HeartWords.sentence(monitor), SP.blue).lineLimit(2).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                        HStack(alignment: .top, spacing: 18) { SPPulse(place: .heart).frame(height: 158); facts.frame(width: 176) }
                    }
                    .inWindow().fixedSize(horizontal: false, vertical: true)
                    if slim { drivers.inWindow().fixedSize(horizontal: false, vertical: true); users.inWindow().fixedSize(horizontal: false, vertical: true) }
                    else { HStack(spacing: 0) { drivers.inWindow(); users.inWindow().frame(width: 356) } }
                }
                .frame(minHeight: g.size.height, alignment: .top)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed(apps: true)
    }
    private var facts: some View {
        let d = home.day
        return VStack(alignment: .leading, spacing: 0) {
            SPHeartRate(); SPLine().padding(.vertical, 6)
            SPTwo(a: "Health", b: "\(HeartWords.health(monitor)) of 100")
            SPTwo(a: "Average", b: d.beats.count > 2 ? "\(Int(d.average.rounded()))" : "")
            SPTwo(a: "Highest", b: d.beats.count > 2 ? "\(Int(d.peak.rounded()))" : "")
            if let at = d.peakAt { SPText("at \(at.formatted(date: .omitted, time: .shortened))", SP.blue) }
        }
        .help(HeartWords.lately(monitor))
    }
    private var drivers: some View {
        VStack(alignment: .leading, spacing: 0) {
            SPText("What's driving it", SP.gold)
            ForEach(Readings.heart(monitor, home, heat.celsius)) { r in Button { detail = Readings.detail(r.id) } label: { SPLevel(r: r) }.buttonStyle(.plain).help(r.who).accessibilityLabel(r.name).accessibilityValue(r.spoken) }
            if let h = monitor.heart, !Coach.suggestions(h, monitor.snap, apps: monitor.apps).isEmpty { SuggestionsCard(reading: h).padding(.top, 8) }
            Spacer(minLength: 0)
        }
    }
    private var users: some View {
        let all = Array(monitor.apps.filter { !$0.isSystem }.sorted { $0.cpu > $1.cpu }.prefix(3)), most = max(all.first?.cpu ?? 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            SPText("Processor: apps using the most", SP.gold).lineLimit(1)
            ForEach(all) { a in
                HStack(spacing: 10) {
                    SPFace(app: a)
                    VStack(alignment: .leading, spacing: 0) { SPText(a.name).lineLimit(1); SPGauge(value: a.cpu / most); SPText("\(Int(a.cpu.rounded()))% processor", SP.blue).lineLimit(1) }.frame(maxWidth: .infinity, alignment: .leading)
                    Button("Quit") { AppsDesk.shared.quit(a, monitor) }.disabled(!a.canQuit).fixedSize()
                }
                .frame(height: 80)
            }
            Spacer(minLength: 0)
            SPLine().padding(.vertical, 4)
            HStack(spacing: 8) {
                Button { model.route = .apps } label: { HStack(spacing: 4) { SPIcon("apps", "square.grid.2x2.fill"); Text("Apps") }.frame(maxWidth: .infinity) }
                Button { model.route = .hardware } label: { HStack(spacing: 4) { SPIcon("hardware", "cpu"); Text("Hardware") }.frame(maxWidth: .infinity) }
            }
        }
        .appsDesk()
    }
}

// MARK: - Free Up Space

struct SPSpace: View {
    let p: SpaceFacts
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @State private var open: Set<String> = []
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 0) {
                left.inWindow()
                if g.size.width >= 800 { drive.inWindow().frame(width: 300) }
            }
        }
    }
    private var left: some View {
        VStack(alignment: .leading, spacing: 6) {
            SPText(p.measuring ? "Looking for what could go." : p.total == 0 ? "Nothing to clear. This disk is tidy." : "Tick what can go. \(Fmt.gb(p.total, 1)) in all.", SP.gold).accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if let r = p.result { r }
                    ForEach(p.groups) { row($0) }
                }
            }
            SPLine()
            HStack(spacing: 16) {
                SPText("Ticked", big: true).fixedSize()
                SPText(Fmt.gb(p.ticked, 1), SP.gold, big: true).fixedSize()
                Spacer(minLength: 4)
                Button("Measure Again", action: p.again).buttonStyle(.quiet).fixedSize()
                Button(p.working ?? (p.ticked > 0 ? "Free Up" : "Nothing Ticked"), action: p.clear).buttonStyle(.main).disabled(p.ticked == 0 || p.working != nil).fixedSize()
            }
            SPText("Everything goes to the Trash first, and you can undo that. The space comes back when the Trash is emptied.", SP.blue).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func row(_ t: SpaceFacts.Group) -> some View {
        let most = Double(max(p.groups.compactMap(\.size).max() ?? 1, 1)), shown = open.contains(t.id) && !t.parts.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            SPRow(hand: false, go: { if t.parts.isEmpty { t.toggle() } else if shown { open.remove(t.id) } else { open.insert(t.id) } }) { hover in
                HStack(alignment: .top, spacing: 10) {
                    Toggle(t.title, isOn: Binding(get: { t.on }, set: { _ in t.toggle() })).toggleStyle(SkinCheck(some: t.on && t.some != nil)).noLabel().padding(.top, 2)
                    Icon(t.symbol, size: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .center, spacing: 8) {
                            ViewThatFits(in: .horizontal) { SPText(t.title, hover ? SP.gold : SP.ivory, big: true).fixedSize(); SPText(t.title, hover ? SP.gold : SP.ivory).lineLimit(1) }
                            Spacer(minLength: 4)
                            SPText(t.size.map { Fmt.gb($0, 1) } ?? "Counting", big: t.size != nil).fixedSize()
                        }
                        .frame(height: 32 * SP.step)
                        SPGauge(value: Double(t.size ?? 0) / most, id: t.on ? "heat" : "storage")
                        SPText((t.some ?? t.detail) + ".", SP.blue).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    }
                    SPArt("more-down").scaleEffect(x: 0.6, y: shown ? -0.6 : 0.6).frame(width: 18, height: 32).opacity(t.parts.isEmpty ? 0 : 1)
                }
                .padding(.vertical, 5)
            }
            .rightClick { Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…", action: t.ask); Button("Measure Again", action: p.again) }
            if shown { SpaceInside(t: t).lettered().padding(.leading, 40).padding(.trailing, 8).padding(.bottom, 8) }
        }
    }
    /// The whole disk, a hundred squares.
    private var drive: some View {
        let total = Double(max(monitor.snap.diskTotal, 1)), used = total - Double(monitor.snap.diskFree), could = min(Double(p.total), used)
        let full = Int((used / total * 100).rounded()), warm = could > 0 ? max(1, Int((could / total * 100).rounded())) : 0
        return VStack(alignment: .leading, spacing: 4) {
            SPTwo(a: "This Mac's drive", b: Fmt.gb(monitor.snap.diskTotal), value: SP.blue)
            Canvas { g, s in
                let w = ((s.width - 4) / 10 / 2).rounded(.down) * 2, h: CGFloat = 16
                for i in 0..<100 {
                    let x = 2 + CGFloat(i % 10) * w, y = 2 + CGFloat(i / 10) * h, on = i < full, hot = on && i >= full - warm
                    let c = on ? SP.gauge(hot ? "heat" : "storage") : [SP.c("#214A5A"), SP.c("#10313C"), SP.c("#0C2430")]
                    g.fill(Path(CGRect(x: x, y: y, width: w - 2, height: h - 2)), with: .color(c[1]))
                    g.fill(Path(CGRect(x: x, y: y, width: w - 2, height: 2)), with: .color(c[0])); g.fill(Path(CGRect(x: x, y: y + h - 4, width: w - 2, height: 2)), with: .color(c[2]))
                }
            }
            .frame(height: 162).background { SPWell() }.accessibilityHidden(true)
            SPText("Each square is about \(Fmt.gb(Int64(total / 100))).", SP.blue).lineLimit(1)
            key("storage", "In use", Fmt.gb(Int64(used))); key("heat", "Of that, could go", Fmt.gb(p.total, 1)); key("", "Free now", Fmt.gb(monitor.snap.diskFree))
            SPLine().padding(.vertical, 4)
            SPText("Free after the Trash is emptied", SP.gold).lineLimit(1).minimumScaleFactor(0.8)
            SPText(Fmt.gb(monitor.snap.diskFree + p.ticked), big: true)
            Spacer(minLength: 0)
            Button { model.route = .tool(.diskmap) } label: { HStack(spacing: 4) { SPIcon("diskmap", "square.grid.3x3.square"); Text("Disk Map") }.frame(maxWidth: .infinity) }
            Button { model.route = .tool(.forgotten) } label: { HStack(spacing: 4) { SPIcon("forgotten", "clock"); Text("Forgotten Files") }.frame(maxWidth: .infinity) }
        }
    }
    private func key(_ id: String, _ name: String, _ v: String) -> some View {
        HStack(spacing: 8) { Rectangle().fill(id.isEmpty ? SP.c("#10313C") : SP.gauge(id)[1]).frame(width: 12, height: 12).padding(2).background(SP.ink); SPTwo(a: name, b: v, ink: SP.ivory) }
    }
}

// MARK: - Apps

struct SPApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var desk = AppsDesk.shared
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 800, list = desk.list(monitor), real = list.filter { !$0.isSystem }
            let mem = Double(max(real.map(\.memory).max() ?? 1, 1))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 14) {
                    Color.clear.frame(width: 76, height: 1)
                    ColumnHeader("App", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
                    ColumnHeader("Memory", width: 150, sortKey: "memory", sort: $desk.sort, defaultAscending: false)
                    if !slim { ColumnHeader("Processor", width: 110, sortKey: "cpu", sort: $desk.sort, defaultAscending: false); TableTitle("90 seconds").frame(width: 96, alignment: .leading) }
                    Color.clear.frame(width: 62, height: 1)
                }
                .frame(height: 26)
                SPLine()
                WholeRowList(row: 84) { LazyVStack(spacing: 0) { ForEach(list) { a in row(a, mem, slim) } } }
                SPLine()
                HStack(spacing: 10) {
                    SPText("\(monitor.apps.filter { !$0.isSystem }.count) apps open. \(desk.sentence(monitor))", SP.blue).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    FilterField(hint: "Find an app", text: $desk.filter).frame(width: 170)
                    Button("Uninstall") { model.route = .tool(.uninstaller) }.fixedSize()
                }
                .padding(.top, 4)
            }
            .inWindow()
        }
        .appsDesk()
    }
    private func row(_ a: AppUsage, _ mem: Double, _ slim: Bool) -> some View {
        SPAppRow(a: a, mem: mem, slim: slim)
    }
}
private struct SPAppRow: View {
    let a: AppUsage, mem: Double, slim: Bool
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var desk = AppsDesk.shared
    @State private var hover = false
    var body: some View {
        let ink = hover ? SP.gold : SP.ivory
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SPFace(app: a).frame(width: 76)
                VStack(alignment: .leading, spacing: 0) {
                    ViewThatFits(in: .horizontal) { SPText(a.name, ink, big: true).fixedSize(); SPText(a.name, ink).lineLimit(1) }
                    SPText(SP.kind(a), SP.blue).lineLimit(1)
                }
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) { SPText(Fmt.gb(a.memory, 1)); SPGauge(value: Double(a.memory) / mem, id: "memory") }.frame(width: 150)
                if !slim {
                    VStack(alignment: .leading, spacing: 0) { SPText("\(Int(a.cpu.rounded()))%"); SPGauge(value: a.cpu / 100) }.frame(width: 110)
                    SPTrend(values: a.history).frame(width: 96, height: 54)
                }
                Button("Quit") { desk.quit(a, monitor) }.disabled(!a.canQuit).frame(width: 62).help(a.canQuit ? "Ask \(a.name) to close" : "macOS needs this one").accessibilityLabel("Quit \(a.name)")
            }
            .frame(height: 84).contentShape(Rectangle()).onTapGesture { desk.flip(a) }
            if desk.open.contains(a.id) { ProcessList(app: a).lettered().padding(.leading, 90).padding(.bottom, 10) }
        }
        .background { if hover { SPBand().opacity(0.6) } }.onHover { hover = $0 }.appMenu(a, monitor).help("Click to see what's running inside \(a.name).")
    }
}

// MARK: - Tools, Files, and Settings

struct SPTools: View {
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @State private var query = ""
    var body: some View {
        GeometryReader { g in
            let groups = ToolGroup.found(query)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        if groups.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.").inWindow() }
                        ForEach(Array(stride(from: 0, to: groups.count, by: 2)), id: \.self) { i in
                            HStack(alignment: .top, spacing: 0) { ForEach(Array(groups[i..<min(i + 2, groups.count)])) { x in window(x) } }.frame(maxHeight: .infinity)
                        }
                    }
                    .frame(minHeight: max(0, g.size.height - 72))
                }
                HStack { SPText("Every tool is also in Find, at the top.", SP.blue).lineLimit(1); Spacer(); FilterField(hint: "Find a tool", text: $query).frame(width: 200) }.padding(.horizontal, 22).frame(height: 72).background { SPFrame() }
            }
        }
        .onAppear { home.load() }
    }
    private func note(_ group: String) -> String? {
        switch group {
        case "Make room": return home.freeable.map { "\(Fmt.gb($0, 1)) could go" }
        case "Speed up": return "\(monitor.apps.filter { !$0.isSystem }.count) apps open"
        case "This computer": return "Health \(HeartWords.health(monitor)) of 100"
        default: return home.old.count > 0 ? "\(home.old.count) old downloads" : nil
        }
    }
    private func window(_ x: ToolGroup) -> some View {
        let two = [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]
        let note = self.note(x.title)
        return VStack(alignment: .leading, spacing: 6) {
            HStack { SPText(x.title, SP.gold, big: true).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader); Spacer(minLength: 4); if let note { SPText(note, SP.blue).lineLimit(1).minimumScaleFactor(0.8) } }
            SPLine()
            LazyVGrid(columns: two, spacing: 0) { ForEach(x.items) { t in ToolSpot(item: t) { hover in SPToolLine(t: t, hover: hover) } } }
        }
        .inWindow()
    }
}
private struct SPToolLine: View {
    let t: ToolGroup.Item, hover: Bool
    var body: some View {
        let ink = hover ? SP.gold : SP.ivory
        HStack(spacing: 6) {
            SPIcon(t.icon, t.symbol)
            ViewThatFits(in: .horizontal) { SPText(t.title, ink).fixedSize(); Text(t.title).font(SP.small()).lineSpacing(-6).foregroundStyle(ink).lettered().lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 0)
        }
            .padding(.horizontal, 4).frame(minHeight: 34 * SP.step).background { if hover { SPBand() } }.hand(hover)
            .onChange(of: hover) { _, now in SPTalk.shared.about = now ? SPTalk.Said(icon: t.icon, title: t.title + ".", text: t.tool?.blurb ?? t.text) : nil }
    }
}

struct SPFiles: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var preview = true
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width < 800, places = !slim || model.panes.count < 2   // two folders need the room
            VStack(spacing: 0) {
                FilesHead(pane: model.active, mode: $mode).padding(.trailing, 8).padding(.vertical, 4).background { SPFrame() }
                HStack(spacing: 0) {
                    if places { ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            PlacesList(.yours) { SPPlace(f: $0) }
                            SPLine().padding(.vertical, 6)
                            PlacesList(.mac) { SPPlace(f: $0) }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 18).frame(width: 170).background { SPFrame() } }
                    VStack(spacing: 0) { PanesRow(); SPCount(pane: model.active).padding(.horizontal, 12) }.padding(.top, 16).padding(.bottom, 14).padding(.horizontal, slim ? 2 : 8).background { SPFrame() }
                    if preview && !slim && model.panes.count < 2 { side.frame(width: 262) }
                }
                .environment(\.narrow, slim)
                .overlay(alignment: .trailing) { if preview && slim && !model.active.selection.isEmpty { side.frame(width: 270) } }
            }
        }
    }
    private var side: some View {
        SPSide(pane: model.active).padding(.vertical, 16).padding(.horizontal, 2).frame(maxHeight: .infinity).background { SPFrame() }
    }
}
private struct SPPlace: View {
    let f: PlaceFace
    var body: some View {
        HStack(spacing: 4) {
            Icon(f.symbol, size: 32).padding(.vertical, -4)
            SPText(f.name, f.on || f.hover ? SP.gold : SP.ivory).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if let e = f.eject { EjectKey(eject: e) }
        }
        .padding(.horizontal, 4).frame(height: 28 * SP.step).background { if f.on { SPBand() } else if f.hover { SPBand().opacity(0.6) } }.help(f.note ?? "")
    }
}
private struct SPCount: View {
    @ObservedObject var pane: Pane
    var body: some View {
        let picked = pane.items.filter { pane.selection.contains($0.url) }
        let all = pane.items.reduce(Int64(0)) { $0 + $1.size }, some = picked.reduce(Int64(0)) { $0 + $1.size }
        VStack(spacing: 4) { SPLine(); SPTwo(a: "\(pane.items.count) thing\(pane.items.count == 1 ? "" : "s"), \(Fmt.gb(all, 1))", b: picked.isEmpty ? "" : "\(picked.count) chosen, \(Fmt.gb(some, 1))", ink: SP.blue) }
    }
}
private struct SPSide: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View {
        if pane.selection.count == 1, let u = pane.selection.first { FileInspector(url: u) { model.trash([u]) }.lettered() }
        else {
            VStack(alignment: .leading, spacing: 8) { SPIcon("preview", "eye"); SPText(pane.selection.isEmpty ? "Choose a file to see it here, and whether it's safe to delete." : "\(pane.selection.count) things chosen", SP.blue).fixedSize(horizontal: false, vertical: true) }
                .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct SPSettings: View {
    let p: SettingsParts
    var body: some View {
        HStack(spacing: 0) {
            ScrollView(showsIndicators: false) { VStack(spacing: 0) { ForEach(p.lines) { SPSection(l: $0) } } }.padding(.horizontal, 16).padding(.vertical, 18).frame(width: 232).background { SPFrame() }
            VStack(alignment: .leading, spacing: 8) {
                SPText(p.title, SP.gold, big: true).accessibilityAddTraits(.isHeader)
                SPLine()
                ScrollView { p.page.padding(.trailing, 8).padding(.bottom, 20) }.id(p.title)
            }
            .inWindow()
        }
    }
}
private struct SPSection: View {
    let l: SettingsParts.Line
    @State private var hover = false
    var body: some View {
        Button(action: l.pick) {
            HStack(spacing: 4) { SPIcon(l.icon, l.symbol); SPText(l.title, l.on || hover ? SP.gold : SP.ivory, big: true).lineLimit(1).minimumScaleFactor(0.6); Spacer(minLength: 0) }
                .padding(.horizontal, 4).frame(height: 38 * SP.step).background { if l.on { SPBand() } else if hover { SPBand().opacity(0.6) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.accessibilityAddTraits(l.on ? .isSelected : [])
    }
}
