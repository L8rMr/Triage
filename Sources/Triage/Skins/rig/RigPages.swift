import SwiftUI
import AppKit

// MARK: - Home

struct RigHome: View {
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
            let slim = g.size.width <= 1000
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        top(slim)
                        ForEach(Array(needs.list.prefix(3).enumerated()), id: \.element.id) { i, n in RigNeed(n: n, lead: i == 0 ? Needs.sentence(needs.list.count) : nil, slim: slim) }
                        if needs.list.count > 3 {
                            Button("See All in Alerts") { allNeeds = true }.buttonStyle(.quiet)
                                .popover(isPresented: $allNeeds, arrowEdge: .bottom) { AlertsList { allNeeds = false }.environmentObject(model).environmentObject(monitor).themedPanel() }
                        }
                        if HomeNotices.any { HomeNotices() }
                        RigGiant(slim: slim).frame(minHeight: slim ? 170 : 188, maxHeight: 330)
                        if store.shown("home.gauges") { gauges(slim) }
                    }
                    .frame(minHeight: slim ? g.size.height - 10 : nil, alignment: .top)      // a small window shows this much, whole; the day is below it
                    glance(slim)
                }
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 2)
                .frame(minHeight: g.size.height, alignment: .top)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed()
    }

    private func top(_ slim: Bool) -> some View {
        HStack(spacing: 8) {
            Text(Clock.greeting).font(Rig.font(28, .bold)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if store.shown("home.actions") {
                SpeedKey { act("speedup", "speedometer", "Speed Up", slim) }
                Button { model.route = .clean } label: { act("space", "internaldrive", "Free Up Space", slim) }.help(home.freeable.map { "\(Fmt.gb($0, 1)) could go" } ?? "See what could go")
                VolumeKey { act("volume", "speaker.wave.2", "Volume", slim) }
                Button { QuickAction.sleep() } label: { act("sleep", "moon", "Sleep", slim) }.help("Rest until you're back")
            }
        }
        .padding(.leading, 2).frame(height: 40.d)
    }
    private func act(_ icon: String, _ symbol: String, _ title: String, _ slim: Bool) -> some View {
        HStack(spacing: 9) { if !slim { Icon(kit: icon, symbol, size: 18) }; Text(title).font(Rig.font(18, .semibold)) }.fixedSize()
    }

    // MARK: The gauges

    private func gauges(_ slim: Bool) -> some View {
        let all = Readings.panel(monitor, home, heat.celsius)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: slim ? 3 : max(all.count, 1))
        return LazyVGrid(columns: columns, spacing: 2) {
            ForEach(all) { r in gauge(r, slim) }
            if slim, all.count % 3 > 0 { ForEach(0..<(3 - all.count % 3), id: \.self) { _ in Rig.plate.frame(height: 64.d) } }
        }
        .rigDeck()
    }
    private func gauge(_ r: Reading, _ slim: Bool) -> some View {
        let n = Rig.parts(r), i = OpenReading.icon(r.id)
        return RigPress(pale: r.past != nil, across: slim ? 14 : 16, down: slim ? 7 : 10, go: { OpenReading.home(r, model, $detail) }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Icon(kit: i.kit, i.symbol, size: 18); Text(r.name).font(Rig.font(18, .bold)).lineLimit(1)
                    if slim { Spacer(minLength: 6); RigNumber(value: n.0, unit: n.1, cap: 26).fixedSize() }
                }
                .frame(height: 26)
                if !slim { RigNumber(value: n.0, unit: n.1, cap: 34).padding(.top, 8) }
                RigBlocks(value: r.value, mark: r.mark).padding(.top, slim ? 5 : 7)
                if !slim {
                    ViewThatFits(in: .horizontal) { RigSmall(r.who).fixedSize(); RigSmall(r.who.replacingOccurrences(of: " could go", with: "")) }.padding(.top, 1)
                }
            }
        }
        .frame(height: (slim ? 64 : 124).d)
        .accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { OpenReading.home(r, model, $detail) }
        .help(r.who)
    }

    // MARK: At a glance

    @ViewBuilder private func glance(_ slim: Bool) -> some View {
        let day = store.shown("home.day"), downloads = store.shown("home.downloads"), recent = store.shown("home.recent")
        if slim {
            VStack(spacing: 2) {
                if day { HStack(spacing: 2) { screen; hearts }.fixedSize(horizontal: false, vertical: true) }
                if downloads || recent { HStack(spacing: 2) { if downloads { old }; if recent { files } }.fixedSize(horizontal: false, vertical: true) }
            }
            .rigDeck()
        } else if day || downloads || recent {
            HStack(spacing: 2) { if day { screen; hearts }; if downloads { old }; if recent { files } }.frame(minHeight: 146).fixedSize(horizontal: false, vertical: true).rigDeck()
        }
    }
    private var screen: some View {
        let d = home.day
        return RigPress(down: 10, go: { model.route = .tool(.history) }) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Screen time, last 24 hours").font(Rig.font(18, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                RigDigits(text: d.total >= 60 ? Fmt.hours(d.total) : "0m", cap: 25).padding(.top, 9)
                GeometryReader { g in
                    let sum = max(d.top.reduce(0) { $0 + $1.secs }, 1), w = g.size.width - CGFloat(max(d.top.count - 1, 0)) * 2
                    HStack(spacing: 2) { ForEach(d.top) { a in Rectangle().fill(Rig.ink).frame(width: max(1, w * CGFloat(a.secs / sum))) } }
                }
                .frame(height: 9).background(d.top.isEmpty ? Rig.off : .clear).padding(.top, 10).padding(.bottom, 6)
                Text(d.top.isEmpty ? "It fills in as you use this Mac." : d.top.map { "\($0.name) \(Fmt.hours($0.secs))".replacingOccurrences(of: " ", with: "\u{a0}") }.joined(separator: ", "))
                    .font(Rig.font(16)).foregroundStyle(Rig.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .help("Open Health History")
    }
    private var hearts: some View {
        let d = home.day
        return RigPress(down: 10, go: { model.route = .tool(.history) }) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Heart, last 24 hours").font(Rig.font(18, .bold)).lineLimit(1)
                HStack(alignment: .lastTextBaseline, spacing: 7) {
                    RigDigits(text: "\(Int(d.average.rounded()))", cap: 25)
                    Text(d.peakAt.map { "on average, \(Int(d.peak.rounded())) at \($0.formatted(date: .omitted, time: .shortened))" } ?? "on average").font(Rig.font(16)).foregroundStyle(Rig.dim).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.top, 9)
                RigDay(day: d).frame(height: 46).padding(.top, 9)
            }
        }
        .help("Open Health History")
    }
    private var old: some View {
        RigPlate(down: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Downloads").font(Rig.font(18, .bold))
                RigDigits(text: home.old.count == 0 ? "0" : Fmt.gb(home.old.bytes, 1), cap: 25).padding(.top, 9)
                RigSmall(home.old.count == 0 ? "Nothing old in there" : "\(home.old.count) file\(home.old.count == 1 ? "" : "s") not opened in 90 days").padding(.top, 6).padding(.bottom, 7)
                Button { model.route = .tidy } label: { HStack(spacing: 8) { Icon(kit: "tidy", "tray.and.arrow.down", size: 18); Text("Tidy Downloads") } }.fixedSize()
            }
        }
    }
    private var files: some View {
        RigPlate(down: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Button { model.route = .files } label: { Text("Recent files").font(Rig.font(18, .bold)).padding(.bottom, 3) }.buttonStyle(.plain).help("Open Files")
                if home.recent.isEmpty { RigSmall("Files you add or change show up here.") }
                ForEach(home.recent) { f in RigRecent(f: f) }
            }
        }
    }
}

struct RigSmall: View {
    let text: String
    @Environment(\.rigPale) private var pale
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(Rig.font(16)).foregroundStyle(pale ? Rig.paleDim : Rig.dim).lineLimit(1).minimumScaleFactor(0.85) }
}

private struct RigRecent: View {
    let f: FileItem
    @EnvironmentObject var model: AppModel
    @State private var hover = false
    var body: some View {
        Button { NSWorkspace.shared.open(f.url) } label: {
            HStack(spacing: 8) {
                Text(f.name).foregroundStyle(Rig.ink).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                Text(Clock.short(f.modified)).foregroundStyle(Rig.dim).fixedSize()
            }
            .font(Rig.font(16)).frame(height: 25.d).padding(.horizontal, 6).background(hover ? Rig.hover : .clear, in: RoundedRectangle(cornerRadius: 4)).padding(.horizontal, -6).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.recentMenu(f, model)
    }
}

private struct RigNeed: View {
    let n: Need, lead: String?, slim: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 12) {
            Icon(kit: n.icon, n.symbol, size: 22)
            if slim {
                VStack(alignment: .leading, spacing: 0) { if let lead { Text(lead).font(Rig.font(18, .bold)) }; Text(n.title + (n.title.hasSuffix(".") ? "" : ".")).font(Rig.font(16)).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            } else {
                if let lead { Text(lead).font(Rig.font(20, .bold)).fixedSize() }
                Text(n.title + (n.title.hasSuffix(".") ? "" : ".")).font(Rig.font(18, .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(Rig.font(16)).foregroundStyle(Rig.paleDim).lineLimit(1).layoutPriority(-1).help(n.text)
            }
            Spacer(minLength: 8)
            if case .quit = n.what { Button("See in Apps") { model.route = .apps } }
            if !n.button.isEmpty { Button(n.button) { needsAct() }.buttonStyle(.main) }
        }
        .foregroundStyle(Rig.dark).environment(\.rigPale, true)
        .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8).frame(minHeight: 50).background(Rig.ink, in: RoundedRectangle(cornerRadius: 6))
    }
    private func needsAct() { Needs.shared.act(n, model, monitor) }
}

/// The heart, readable from across the room. It takes the room that's left, and its number grows with it.
private struct RigGiant: View {
    let slim: Bool
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let cap = max(70, g.size.height - 80 * Face.scale), pale = monitor.bpm >= 140
            RigPress(pale: pale, down: 0, go: { model.route = .heart }) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text("Heart"); Spacer(); Text(Beats.word(monitor.bpm)) }.font(Rig.font(20, .bold)).frame(height: 28).padding(.top, 8)
                    HStack(alignment: .bottom, spacing: 24) {
                        RigNumber(value: "\(Int(monitor.bpm.rounded()))", unit: "bpm", cap: cap).fixedSize()
                        PulseLine(bpm: monitor.bpm, color: pale ? Rig.dark : Theme.accent, place: .home).frame(height: cap + 6)
                    }
                    .padding(.top, 4)
                    Spacer(minLength: 0)
                    RigSmall("\(HeartWords.sentence(monitor)) Health \(HeartWords.health(monitor)) of 100.").padding(.bottom, 9)
                }
            }
        }
        .rigDeck().help("Your Mac's heart rate. Click for more.")
    }
}

// MARK: - Heart

struct RigHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        GeometryReader { g in
            let slim = g.size.width <= 1000
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("\(Beats.word(monitor.bpm)). \(HeartWords.sentence(monitor))").font(Rig.font(28, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        Button { model.route = .tool(.history) } label: { HStack(spacing: 8) { Icon(kit: "history", "chart.xyaxis.line", size: 18); Text("Health History") } }.fixedSize()
                        if !slim { Button { model.route = .tool(.sensors) } label: { HStack(spacing: 8) { Icon(kit: "sensors", "fan", size: 18); Text("Temperatures") } }.fixedSize() }
                    }
                    .padding(.leading, 2).frame(minHeight: 40.d)
                    trace(slim).frame(minHeight: 206, maxHeight: 420)
                    made(slim)
                    if let h = monitor.heart { SuggestionsCard(reading: h) }
                }
                .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 2)
                .frame(minHeight: g.size.height, alignment: .top)
            }
        }
        .vitalDetail($detail, monitor: monitor, model: model)
        .homeFeed(apps: true)
    }

    private func trace(_ slim: Bool) -> some View {
        let pale = monitor.bpm >= 140
        return HStack(spacing: 2) {
            RigPlate(pale: pale) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Heart").font(Rig.font(20, .bold))
                    Spacer(minLength: 0)
                    RigNumber(value: "\(Int(monitor.bpm.rounded()))", unit: "bpm", cap: slim ? 92 : 124).fixedSize()
                    Spacer(minLength: 0)
                    Text("Health \(HeartWords.health(monitor)) of 100").font(Rig.font(16))
                }
            }
            .frame(width: slim ? 216 : 270)
            PulseLine(bpm: monitor.bpm, color: Theme.accent, place: .heart).padding(.vertical, 12).background(Rig.plate)
                .help("One square is a fifth of a second.")
        }
        .rigDeck()
    }

    private func made(_ slim: Bool) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 12) {
                Text("What the heart is made of").font(Rig.font(20, .bold))
                Spacer(minLength: 8)
                if !slim { RigSmall("\(HeartWords.lately(monitor)). \(home.day.heartLine) over 24 hours.") }
            }
            .padding(.horizontal, 16).frame(height: 38.d).background(Rig.plate)
            ForEach(Readings.heart(monitor, home, heat.celsius)) { r in line(r, slim) }
        }
        .rigDeck()
    }
    private func line(_ r: Reading, _ slim: Bool) -> some View {
        let i = OpenReading.icon(r.id), n = Rig.parts(r), go = way(r)
        return RigPress(pale: r.past != nil, down: 0, go: { detail = Readings.detail(r.id) }) {
            HStack(spacing: 14) {
                Icon(kit: i.kit, i.symbol, size: 20)
                Text(r.name).font(Rig.font(18, .bold)).frame(width: 82, alignment: .leading)
                RigNumber(value: n.0, unit: n.1, cap: 27).frame(width: 190, alignment: .leading)
                RigBlocks(value: r.value, mark: r.mark).frame(width: slim ? 160 : 230)
                RigSmall(r.who).frame(maxWidth: .infinity, alignment: .leading)
                Button(go.0, action: go.1).controlSize(.small).fixedSize()
                Icon("chevron.right", size: 14)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 52.d)
        .accessibilityLabel("\(r.name), \(r.spoken)")
    }
    private func way(_ r: Reading) -> (String, () -> Void) {
        switch r.id {
        case "processor", "memory": return ("See in Apps", { OpenReading.home(r, model, $detail) })
        case "heat": return ("Temperatures and Fans", { model.route = .tool(.sensors) })
        case "storage": return ("Free Up Space", { model.route = .clean })
        default: return ("What's using it", { detail = Readings.detail(r.id) })
        }
    }
}

// MARK: - Free Up Space

struct RigSpace: View {
    let p: SpaceFacts
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @State private var open: Set<String> = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(p.measuring ? "Looking for what could go." : p.total == 0 ? "Nothing to clear. This disk is tidy." : "You could get \(Fmt.gb(p.total, 1)) back.").font(Rig.font(28, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button { model.route = .tool(.diskmap) } label: { HStack(spacing: 8) { Icon(kit: "diskmap", "square.grid.3x3.square", size: 18); Text("Disk Map") } }.fixedSize()
                    Button(p.working ?? (p.ticked > 0 ? "Free Up \(Fmt.gb(p.ticked, 1))" : "Nothing Ticked"), action: p.clear).buttonStyle(.main).disabled(p.ticked == 0 || p.working != nil).fixedSize()
                }
                .padding(.leading, 2).frame(minHeight: 40.d)
                if let r = p.result { r }
                summary.frame(height: 172)
                if !p.groups.isEmpty { VStack(spacing: 2) { ForEach(p.groups) { row($0) } }.rigDeck() }
                HStack { RigSmall("Triage ticked what's safe. The rest is your call."); Spacer(); Button("Measure Again", action: p.again).buttonStyle(.quiet).controlSize(.small) }.padding(.horizontal, 2).padding(.top, 4)
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8)
        }
    }

    private var summary: some View {
        let n = Rig.cut(Fmt.gb(p.ticked, 1)), total = Double(max(monitor.snap.diskTotal, 1)), free = Double(monitor.snap.diskFree)
        return HStack(spacing: 2) {
            RigPlate {
                VStack(alignment: .leading) { Text("Ticked").font(Rig.font(20, .bold)); Spacer(minLength: 0); RigNumber(value: n.0, unit: n.1, cap: n.0.count > 4 ? 76 : 102).fixedSize() }
            }
            .frame(width: 290)
            RigPlate {
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text("Storage").font(Rig.font(20, .bold)); Spacer(); RigSmall("\(Fmt.gb(monitor.snap.diskFree)) free of \(Fmt.gb(monitor.snap.diskTotal))") }
                    Spacer(minLength: 6)
                    GeometryReader { g in
                        let w = g.size.width - 4, used = 1 - free / total, back = min(used, Double(p.ticked) / total)
                        HStack(spacing: 2) {
                            Rectangle().fill(Rig.ink).frame(width: max(0, w * (used - back)))
                            Rectangle().strokeBorder(Theme.accent, lineWidth: 2).frame(width: max(back > 0 ? 6 : 0, w * back))
                            Rectangle().fill(Rig.off)
                        }
                    }
                    .frame(height: 42)
                    Spacer(minLength: 6)
                    Text("Pale is what's used. The outlined piece is what you've ticked, and the space comes back when the Trash is emptied.").font(Rig.font(18)).lineLimit(2).minimumScaleFactor(0.8)
                }
            }
        }
        .rigDeck()
    }

    private func row(_ t: SpaceFacts.Group) -> some View {
        let most = Double(max(p.groups.compactMap(\.size).max() ?? 1, 1)), n = Rig.cut(Fmt.gb(t.size ?? 0, 1)), shown = open.contains(t.id) && !t.parts.isEmpty
        return VStack(spacing: 2) {
            RigPress(down: 0, go: { if t.parts.isEmpty { t.toggle() } else if shown { open.remove(t.id) } else { open.insert(t.id) } }) {
                HStack(spacing: 16) {
                    Toggle(t.title, isOn: Binding(get: { t.on }, set: { _ in t.toggle() })).toggleStyle(SkinCheck(some: t.on && t.some != nil)).noLabel()
                    Icon(t.symbol, size: 22)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.title).font(Rig.font(20, .bold)).lineLimit(1)
                        Text(t.some ?? t.detail).font(Rig.font(16)).foregroundStyle(Rig.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Group { if t.size != nil { bar(t, most) } }.frame(width: 260)
                    Group { if t.size == nil { RigSmall("Counting") } else { RigNumber(value: n.0, unit: n.1, cap: 28).fixedSize() } }.frame(width: 104, alignment: .trailing)
                    Icon(shown ? "chevron.down" : "chevron.right", size: 14).opacity(t.parts.isEmpty ? 0 : 1)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 72.d)
            .contextMenu { Button(t.id == "trash" ? "Empty the Trash…" : "Free Up Just This…", action: t.ask); Button("Measure Again", action: p.again) }
            if shown { SpaceInside(t: t).padding(.leading, 54).padding(.trailing, 16).padding(.vertical, 8).background(Rig.plate).environment(\.onRaised, true) }
        }
    }
    @ViewBuilder private func bar(_ t: SpaceFacts.Group, _ most: Double) -> some View {
        let share = Double(t.size ?? 0) / most
        GeometryReader { g in
            Group { if t.on { Rectangle().fill(Rig.ink) } else { Rectangle().strokeBorder(Rig.edge, lineWidth: 1.5) } }.frame(width: max(4, g.size.width * share))
        }
        .frame(height: 9)
    }
}

/// What's inside one suggestion: every file, its size, and a tick.
struct SpaceInside: View {
    let t: SpaceFacts.Group
    var most = 300
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("\(t.parts.count) thing\(t.parts.count == 1 ? "" : "s"), the biggest first").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                Spacer()
                if t.id != "trash" {
                    Button("Select All") { t.all(true) }.buttonStyle(.quiet).controlSize(.small)
                    Button("None") { t.all(false) }.buttonStyle(.quiet).controlSize(.small)
                }
            }
            .padding(.vertical, 4)
            ForEach(t.parts.prefix(most)) { p in SpacePart(t: t, p: p) }
            if t.parts.count > most { Text("And \(t.parts.count - most) smaller.").font(.ui(size: 12)).foregroundStyle(Theme.ink2).padding(.vertical, 6) }
        }
    }
}
struct SpacePart: View {
    let t: SpaceFacts.Group, p: CleanPart
    var body: some View {
        HStack(spacing: 10) {
            if t.id != "trash" { Toggle(p.name, isOn: Binding(get: { t.has(p) }, set: { _ in t.flip(p) })).toggleStyle(.skinCheck).noLabel() }
            FileIcon(url: p.url, size: 18)
            Text(p.name).font(.ui(size: 13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(Fmt.gb(p.size, 1)).font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2).fixedSize()
        }
        .frame(minHeight: 32.d).contentShape(Rectangle()).onTapGesture { if t.id != "trash" { t.flip(p) } }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([p.url]) }
            Button("Copy Path") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(p.url.path, forType: .string) }
        }
    }
}

// MARK: - Apps

struct RigApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var desk = AppsDesk.shared
    @ObservedObject private var home = HomeModel.shared
    @Environment(\.narrow) private var narrow
    var body: some View {
        let list = desk.list(monitor), most = Double(max(list.filter { !$0.isSystem }.map(\.memory).max() ?? 1, 1))
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(desk.sentence(monitor)).font(Rig.font(28, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                FilterField(hint: "Find an app", text: $desk.filter, search: true).frame(width: narrow ? 140 : 190)
                ThemeSegments(selection: Binding(get: { desk.sort.key == "cpu" ? "cpu" : "memory" }, set: { desk.sort = ColumnSort(key: $0, ascending: false) }), options: [("cpu", "By processor"), ("memory", "By memory")]).frame(width: 230)
            }
            .padding(.leading, 2).frame(minHeight: 40.d)
            VStack(spacing: 2) {
                heads.padding(.horizontal, 14).frame(height: 32.d).background(Rig.plate).environment(\.onRaised, true)
                WholeRowList(row: 58.d, gap: 2) {
                    LazyVStack(spacing: 2) {
                        ForEach(list) { a in row(a, most) }
                        if list.isEmpty { Note(.empty, icon: "magnifyingglass", "No app like that.", text: "Try another word.").padding(.horizontal, 14).background(Rig.plate) }
                    }
                }
            }
            .rigDeck()
            HStack { RigSmall("Each little line runs from 0 to 20%, or higher for a busier app."); Spacer(); Button("Uninstall an App") { model.route = .tool(.uninstaller) }.buttonStyle(.quiet).controlSize(.small) }.padding(.horizontal, 2)
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 2)
        .frame(maxWidth: 1428, maxHeight: .infinity, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
        .appsDesk()
    }
    private var heads: some View {
        HStack(spacing: 16) {
            Color.clear.frame(width: 34, height: 1)
            ColumnHeader("App", sortKey: "name", sort: $desk.sort, options: desk.kindOptions(monitor), selection: $desk.kinds, text: $desk.filter)
            ColumnHeader("Processor", width: 86, sortKey: "cpu", sort: $desk.sort, defaultAscending: false, right: true)
            if !narrow { TableTitle("Last 90 seconds").frame(width: 130, alignment: .leading) }
            ColumnHeader("Memory", width: narrow ? 90 : 340, sortKey: "memory", sort: $desk.sort, defaultAscending: false)
            Color.clear.frame(width: 64, height: 1)
        }
    }
    private func row(_ a: AppUsage, _ most: Double) -> some View {
        let used = home.day.top.first { $0.name == a.name }
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                AppIcon(app: a, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(a.name).font(Rig.font(18, .bold)).lineLimit(1)
                    RigSmall(used.map { "\(Fmt.hours($0.secs)) in the last 24 hours" } ?? (a.isSystem ? "And the small things it runs" : "\(a.processes.count) process\(a.processes.count == 1 ? "" : "es")"))
                }
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
                RigDigits(text: "\(Int(a.cpu.rounded()))%", cap: 20).frame(width: 86, alignment: .trailing)
                if !narrow { Trend(values: a.history, range: 0...max(20, a.history.max() ?? 0), color: Rig.ink, width: 2, tip: false).frame(width: 130, height: 26) }
                HStack(spacing: 14) {
                    if !narrow { RigBar(value: Double(a.memory) / most).opacity(a.isSystem ? 0.45 : 1).frame(width: 236) }
                    Text(Fmt.gb(a.memory, 1)).font(Rig.font(18, .semibold)).lineLimit(1).frame(width: 90, alignment: narrow ? .leading : .trailing)
                }
                .frame(width: narrow ? 90 : 340, alignment: .leading)
                Button("Quit") { desk.quit(a, monitor) }.disabled(!a.canQuit).frame(width: 64).help(a.canQuit ? "Ask \(a.name) to close" : "macOS needs this one").accessibilityLabel("Quit \(a.name)")
            }
            .frame(height: 58.d).contentShape(Rectangle()).onTapGesture { desk.flip(a) }
            if desk.open.contains(a.id) { ProcessList(app: a).padding(.leading, 50).padding(.bottom, 12) }
        }
        .padding(.horizontal, 14).background(Rig.plate).environment(\.onRaised, true).appMenu(a, monitor)
        .help("Click to see what's running inside \(a.name).")
    }
}

// MARK: - Tools, Files, and Settings

struct RigTools: View {
    @Environment(\.narrow) private var narrow
    @State private var query = ""
    var body: some View {
        let groups = ToolGroup.found(query)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("Tools").font(Rig.font(28, .bold)).accessibilityAddTraits(.isHeader); Spacer(); FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 230) }.padding(.leading, 2).frame(minHeight: 40.d)
                if groups.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that.", text: "Try another word, or search your whole Mac with Command+K.") }
                else if narrow {
                    ForEach(Array(stride(from: 0, to: groups.count, by: 2)), id: \.self) { i in deck(Array(groups[i..<min(i + 2, groups.count)])) }
                } else { deck(groups) }
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
        }
    }
    @MainActor private func deck(_ groups: [ToolGroup]) -> some View {
        HStack(alignment: .top, spacing: 2) {
            ForEach(groups) { g in
                VStack(spacing: 2) {
                    Text(g.title).font(Rig.font(20, .bold)).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 42.d, alignment: .leading).background(Rig.plate).accessibilityAddTraits(.isHeader)
                    ForEach(g.items) { t in ToolSpot(item: t) { hover in Skins.current.tile(TileParts(title: t.title, text: t.text, icon: t.icon, symbol: t.symbol, pinned: false, hover: hover)) } }
                    Rig.plate.frame(maxHeight: .infinity)
                }
                .frame(maxWidth: 420)
            }
        }
        .fixedSize(horizontal: false, vertical: true).rigDeck()
    }
}

struct RigFiles: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("viewMode") private var mode = "list"
    @AppStorage("inspector") private var preview = true
    @Environment(\.narrow) private var narrow
    var body: some View {
        VStack(spacing: 0) {
            FilesHead(pane: model.active, mode: $mode)
            HStack(spacing: 2) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        PlacesList(.yours) { line($0) }
                        Rectangle().fill(Rig.seam).frame(height: 2).padding(.vertical, 4)
                        PlacesList(.mac) { line($0) }
                    }
                    .padding(.vertical, 6)
                }
                .frame(width: narrow ? 168 : 196).background(Rig.plate)
                PanesRow().padding(.top, 4).background(Rig.plate)
                if preview && !narrow && model.panes.count < 2 { InspectorSlot(pane: model.active).frame(maxHeight: .infinity).background(Rig.plate) }
            }
            .environment(\.onRaised, true).rigDeck().padding(.horizontal, 14)
            .overlay(alignment: .trailing) {
                if preview && narrow && !model.active.selection.isEmpty { InspectorSlot(pane: model.active).environment(\.onRaised, true).background(Rig.plate).rigDeck().shadow(color: .black.opacity(0.5), radius: 16).padding(.trailing, 14) }
            }
        }
    }
    private func line(_ f: PlaceFace) -> some View {
        HStack(spacing: 10) {
            Icon(f.symbol, size: 18)
            Text(f.name).font(Rig.font(18, f.on ? .bold : .semibold)).lineLimit(1).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            if let e = f.eject { EjectKey(eject: e) }
        }
        .foregroundStyle(Rig.ink).padding(.horizontal, 12).frame(height: 32.d).background(f.on ? Rig.raise : f.hover ? Rig.hover : .clear).help(f.note ?? "")
    }
}

struct RigSettings: View {
    let p: SettingsParts
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(p.title).font(Rig.font(28, .bold)).padding(.leading, 2).frame(minHeight: 40.d).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 2) {
                ScrollView(showsIndicators: false) { VStack(spacing: 0) { ForEach(p.lines) { l in RigSection(l: l) } } }.frame(width: 180).frame(maxHeight: .infinity).background(Rig.plate)
                ScrollView { p.page.padding(18) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Rig.plate).id(p.title)
            }
            .environment(\.onRaised, true).rigDeck()
        }
        .padding(.horizontal, 14).padding(.top, 10).frame(maxWidth: 1428, maxHeight: .infinity, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
private struct RigSection: View {
    let l: SettingsParts.Line
    @State private var hover = false
    var body: some View {
        Button(action: l.pick) {
            HStack(spacing: 11) { Icon(kit: l.icon, l.symbol, size: 18); Text(l.title).font(Rig.font(18, l.on ? .bold : .semibold)).lineLimit(1); Spacer(minLength: 0) }
                .foregroundStyle(Rig.ink).padding(.horizontal, 14).frame(height: 40.d).background(l.on ? Rig.raise : hover ? Rig.hover : .clear).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.accessibilityAddTraits(l.on ? .isSelected : [])
    }
}
