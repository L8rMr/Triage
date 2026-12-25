import SwiftUI
import AppKit

/// A bold name, plain words at the other end, and what goes under them.
private struct BitPart<Under: View>: View {
    let name: String, say: String
    @ViewBuilder let under: Under
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) { Text(name).font(Bit.bold); Spacer(minLength: 4); Text(say).lineLimit(1).minimumScaleFactor(0.75) }
            under
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Home

struct BitHome: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var find = ""
    @FocusState private var typing: Bool

    var body: some View {
        BitPosts(name: "Home", first: 446, sides: [AnyView(BitAbout()), AnyView(BitBusiest(title: "Busiest Apps", by: "memory"))]) { together in
            BitWindow(title: "Home", close: bitAway, zoom: { bitZoom("Home") }) {
                GeometryReader { g in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            hello(g.size.width < 620); BitLine()
                            ForEach(needs.list.prefix(3)) { need($0); BitLine() }
                            if needs.list.count > 3 { Text("\(needs.list.count - 3) more in Alerts, the bell at the top.").padding(.horizontal, 18).frame(height: 32); BitLine() }
                            if HomeNotices.any { HomeNotices().padding(.horizontal, 18).padding(.vertical, 11); BitLine() }
                            heart; BitLine()
                            quarters(g.size.width < 580).frame(maxHeight: .infinity, alignment: .top)
                            if !together { BitLine(); BitFacts() }
                        }
                        .frame(minHeight: g.size.height, alignment: .top)
                    }
                }
            }
        }
        .modifier(EraHomeLife())
        .onChange(of: model.searchFocus) { _, _ in typing = true }
    }

    private func hello(_ tight: Bool) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Clock.greeting + ".").font(Bit.large).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Text(needs.list.isEmpty ? "Your Mac is running easy. Nothing needs you." : Needs.sentence(needs.list.count) + (monitor.bpm < 100 ? " Otherwise your Mac is running easy." : "")).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                Text(Clock.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(Bit.small)
                HStack(spacing: 8) {
                    Text("Find:").font(Bit.bold)
                    TextField("Find", text: $find, prompt: Text("")).textFieldStyle(.plain).font(Bit.body).focused($typing).padding(.horizontal, 4).frame(height: 22)
                        .background { BitFrame(n: typing ? 2 : 1) }.onSubmit(search).accessibilityLabel(SearchWords.hint)
                }
                Text(SearchWords.hint).font(Bit.small).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 42)
            }
            .frame(width: tight ? 240 : 300)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 11).padding(.bottom, 9)
    }
    private func search() {
        guard !find.isEmpty else { return }
        model.search.text = find; find = ""
        model.route = .search
        DispatchQueue.main.async { model.searchFocus += 1 }
    }

    private func need(_ n: Need) -> some View {
        HStack(spacing: 14) {
            BitPic(name: n.icon, big: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(n.title + (n.title.hasSuffix(".") ? "" : ".")).font(Bit.bold).fixedSize(horizontal: false, vertical: true)
                Text(n.text).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !n.button.isEmpty { Button(n.button + (n.button == "Review" ? "…" : "")) { needs.act(n, model, monitor) } }
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 11)
    }

    private var heart: some View {
        let b = monitor.bpm
        return VStack(alignment: .leading, spacing: 9) {
            HStack { Text("Heart").font(Bit.bold); Spacer(minLength: 8); Text(monitor.heart.flatMap { $0.bpm >= 100 ? $0.diagnosis : nil } ?? "Nothing is working too hard.").lineLimit(1) }
            HStack(alignment: .top, spacing: 20) {
                Button { model.route = .heart } label: { BitPulse(bpm: b, place: .home).frame(height: 150).contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Heart")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .bottom, spacing: 8) { Text("\(Int(b.rounded()))").font(Bit.face(64)).frame(height: 48); Text("bpm").font(Bit.bold) }.fixedSize()
                    Text(Beats.word(b)).font(Bit.large).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 6)
                    Text("Health \(monitor.heart?.health ?? 100) of 100").font(Bit.small).padding(.top, 2)
                    Spacer(minLength: 4)
                    Button("Open Heart") { model.route = .heart }
                }
                .frame(width: 150, height: 150, alignment: .leading)
            }
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 11).padding(.bottom, 14)
    }

    // MARK: Four parts, split by dotted lines

    private func quarters(_ one: Bool) -> some View {
        let day = store.shown("home.day"), files = store.shown("home.recent"), old = store.shown("home.downloads")
        return Group {
            if one {
                VStack(alignment: .leading, spacing: 0) { if day { used; BitDots(); lately; BitDots() }; if old { downloads; BitDots() }; if files { recent } }
            } else {
                VStack(spacing: 0) {
                    if day { pair(used, lately).fixedSize(horizontal: false, vertical: true) }
                    if day && (old || files) { BitDots() }
                    if old && files { pair(downloads, recent).frame(maxHeight: .infinity) } else if old { downloads } else if files { recent }
                }
            }
        }
    }
    private func pair(_ a: some View, _ b: some View) -> some View {
        HStack(alignment: .top, spacing: 0) { a.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading); BitDots(down: true); b.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
    }
    private var used: some View {
        let top = home.day.top, most = max(top.map(\.secs).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Screen time, last 24 hours").font(Bit.bold).lineLimit(1)
            Text(Fmt.hours(home.day.total)).font(Bit.large).padding(.top, 5).padding(.bottom, 5)
            if top.isEmpty { Text("It shows up here as you use this Mac.").fixedSize(horizontal: false, vertical: true) }
            ForEach(top) { a in
                HStack(spacing: 8) {
                    Text(a.name).lineLimit(1).frame(width: 74, alignment: .leading)
                    BitAmount(parts: [(.dark, a.secs / most)], tall: 12)
                    Text(Fmt.hours(a.secs)).lineLimit(1).frame(width: 54, alignment: .trailing)
                }
                .frame(height: 24)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 11).accessibilityElement(children: .combine)
    }
    private var lately: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Heart, last 24 hours").font(Bit.bold)
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(EraDay.average(home.day)).font(Bit.large); Text("bpm on average. " + EraDay.highest(home.day)).font(Bit.small).lineLimit(1).minimumScaleFactor(0.7) }.padding(.top, 5)
            BitDay(day: home.day).frame(height: 118).padding(.top, 6)
        }
        .padding(.horizontal, 18).padding(.vertical, 11)
    }
    private var downloads: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Downloads").font(Bit.bold)
            if home.old.count > 0 {
                Text(Fmt.gb(home.old.bytes, 1)).font(Bit.large).padding(.top, 5)
                Text("\(home.old.count) file\(home.old.count == 1 ? "" : "s") you haven't opened in 90 days.").padding(.top, 4).fixedSize(horizontal: false, vertical: true)
            } else { Text("Nothing old is sitting in Downloads.").padding(.top, 8) }
            Spacer(minLength: 10)
            HStack(spacing: 13) { Button("Tidy Downloads…") { model.route = .tidy }; Button("Show Files") { model.active.go(Places.downloads); model.route = .files } }
        }
        .padding(.horizontal, 18).padding(.top, 11).padding(.bottom, 14)
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Recent files").font(Bit.bold).padding(.horizontal, 18).padding(.bottom, 5)
            if home.recent.isEmpty { Text("Files you add or change show up here.").padding(.horizontal, 18) }
            ForEach(home.recent) { f in
                Button { NSWorkspace.shared.open(f.url) } label: {
                    HStack(spacing: 7) { BitPic(name: FileWords.icon(f.url.pathExtension)); Text(f.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); Text(Clock.short(f.modified)).lineLimit(1).fixedSize() }
                        .padding(.leading, 18).padding(.trailing, 16).frame(height: 24).contentShape(Rectangle())
                }
                .buttonStyle(BitPressed())
                .contextMenu {
                    Button("Open") { NSWorkspace.shared.open(f.url) }
                    Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                }
            }
        }
        .padding(.vertical, 11)
    }
}
/// A line that turns black while it's pressed.
struct BitPressed: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { c.label.foregroundStyle(c.isPressed ? Color.white : Color.black).background { c.isPressed ? Color.black : Color.clear } }
}

/// The pulse on its paper, in a frame.
struct BitPulse: View {
    let bpm: Double, place: PulseStyle.Place
    var framed = true
    var body: some View {
        PulseLine(bpm: bpm, color: .black, place: place).background { BitPaper(step: place == .panel ? 6 : 8) }.clipped()
            .padding(framed ? 1 : 0).overlay { if framed { Rectangle().strokeBorder(Color.black, lineWidth: 1) } }
    }
}

/// This computer's own Info window.
private struct BitAbout: View {
    var body: some View { BitWindow(title: "\(Clock.computer) Info", front: false, scrolls: false) { ScrollView(showsIndicators: false) { BitFacts() } } }
}
private struct BitFacts: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    var body: some View {
        let s = monitor.snap, total = Double(max(s.diskTotal, 1)), free = Double(s.diskFree) / total, could = min(Double(home.freeable ?? 0) / total, 1 - free)
        let disk = Readings.storage(monitor, home), mem = Readings.memory(monitor), cpu = Readings.processor(monitor)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                BitPic(name: "appmark", big: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("On for \(Clock.upFor)").font(Bit.bold).lineLimit(1).minimumScaleFactor(0.7)
                    Text((heat.celsius.map { "\(Int($0.rounded())) °C, " } ?? "") + (s.battery.map { $0.charging ? "charging" : $0.onAC ? "plugged in" : "not plugged in" } ?? "always plugged in"))
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 11)
            BitDots()
            BitPart(name: "Storage", say: "\(Fmt.gb(s.diskFree)) free of \(Fmt.gb(s.diskTotal))") {
                BitAmount(parts: [(.medium, 1 - free - could), (.black, could)], tall: 20, mark: disk.mark)
                HStack(spacing: 14) { BitKey(pattern: .medium, word: "In use"); if could > 0 { BitKey(pattern: .black, word: "Could go, \(Fmt.gb(home.freeable ?? 0, 1))") }; BitKey(pattern: .white, word: "Free") }
                Button("Free Up Space…") { model.route = .clean }
            }
            BitDots()
            BitPart(name: "Memory", say: "\(mem.short) used") { BitAmount(parts: [(mem.past == nil ? .medium : .black, mem.value)], tall: 20, mark: mem.mark); Button("All Apps") { model.route = .apps } }
            if let b = Readings.battery(monitor) {
                BitDots()
                BitPart(name: "Battery", say: "\(b.amount), \(b.who.lowercasedFirst)") { BitAmount(parts: [(b.past == nil ? .medium : .black, b.value)], tall: 20, mark: b.mark) }
            }
            BitDots()
            BitPart(name: "Processor", say: cpu.amount) { BitAmount(parts: [(cpu.past == nil ? .medium : .black, cpu.value)], tall: 20, mark: cpu.mark) }
        }
        .padding(.horizontal, 18).padding(.vertical, 2)
    }
}

/// A short list of apps: pick one, then quit it.
private struct BitBusiest: View {
    let title: String, by: String
    var head: AnyView? = nil
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @State private var picked: String?
    var body: some View {
        let apps = Array(EraBehind.apps(monitor, by: by).prefix(12)), now = apps.first { $0.id == picked } ?? apps.first
        BitWindow(title: title, front: false, scrolls: false) {
            VStack(alignment: .leading, spacing: 0) {
                if let head { head; BitLine() }
                HStack(spacing: 0) { Text("Name"); Spacer(minLength: 4); column("Memory", by == "memory"); column("Processor", by != "memory") }.font(Bit.small).padding(.horizontal, 18).frame(height: 20)
                BitLine()
                GeometryReader { g in
                    VStack(spacing: 0) { ForEach(apps.prefix(max(1, Int((g.size.height - 8) / 26)))) { row($0, on: $0.id == now?.id) } }.padding(.top, 8)
                }
            }
        } foot: {
            VStack(alignment: .leading, spacing: 9) {
                Text("Quit asks an app to save first.").lineLimit(1)
                HStack(spacing: 13) {
                    if let now { Button("Quit \(now.name.count > 16 ? String(now.name.prefix(15)) + "…" : now.name)") { EraBehind.quit(now, monitor) }.disabled(!now.canQuit) }
                    Button("All Apps") { model.route = .apps }
                }
            }
            .padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 13)
        }
    }
    private func column(_ t: String, _ on: Bool) -> some View { Text(t).overlay(alignment: .bottom) { if on { BitLine().offset(y: 1) } }.frame(width: Bit.big ? 84 : 70, alignment: .trailing) }
    private func row(_ a: AppUsage, on: Bool) -> some View {
        Button { picked = a.id } label: {
            HStack(spacing: 8) {
                BitApp(name: a.name); Text(a.name).lineLimit(1); Spacer(minLength: 4)
                Text(Fmt.gb(a.memory, 1)).lineLimit(1).frame(width: 70, alignment: .trailing); Text("\(Int(a.cpu.rounded()))%").frame(width: Bit.big ? 76 : 62, alignment: .trailing)
            }
            .padding(.horizontal, 18).frame(height: 26).overlay { if on { Rectangle().strokeBorder(Color.black, lineWidth: 1) } }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).contextMenu { EraAppMenu(app: a) { EraBehind.quit(a, monitor) } }
    }
}

// MARK: - Heart

struct BitHeart: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @AppStorage("bit.heart.line") private var picked = "processor"
    @State private var detail: VitalID?

    var body: some View {
        let lines = Readings.heart(monitor, home, heat.celsius), now = lines.first { $0.id == picked } ?? lines[0]
        BitPosts(name: "Heart", wide: 720, side: 350, sides: [AnyView(behind(now)), AnyView(day)]) { together in
            BitWindow(title: "Heart", close: bitAway, zoom: { bitZoom("Heart") }) {
                GeometryReader { g in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            top; BitLine()
                            BitPulse(bpm: monitor.bpm, place: .heart, framed: false).frame(height: min(240, max(136, (((g.size.height - 530) / 8).rounded(.down)) * 8))).help("One big square is a fifth of a second or so. It speeds up when your Mac works harder.")
                            Group { BitLine(); ninety; BitLine() }
                            HStack { Text("What's driving it").font(Bit.bold); Spacer(); Text("Select one to see what's behind it.").lineLimit(1) }.padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 9)
                            BitLine()
                            ForEach(lines) { r in
                                Button { if together { picked = r.id } else { detail = Readings.detail(r.id) } } label: { BitReading(r: r, on: together && r.id == now.id).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { picked = r.id }
                                if r.id == lines.last?.id { BitLine() } else { BitDots() }
                            }
                            if let h = monitor.heart, !Coach.suggestions(h, monitor.snap, apps: monitor.apps).isEmpty { SuggestionsCard(reading: h).padding(.horizontal, 4); BitLine() }
                            HStack(spacing: 13) {
                                Button("Health History") { model.route = .tool(.history) }
                                Button("Hardware") { model.route = .hardware }
                                Button("Temperatures and Fans") { model.route = .tool(.sensors) }
                                if !together { Button("Last 24 Hours") { model.route = .tool(.history) } }
                            }
                            .padding(.horizontal, 18).padding(.vertical, 13)
                        }
                    }
                }
            }
        }
        .modifier(EraHomeLife())
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true }.onDisappear { SystemMonitor.liveApps = false }
    }

    private var top: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text("\(Int(monitor.bpm.rounded()))").font(Bit.face(64)).frame(height: 52)
            Text("bpm").font(Bit.bold).padding(.leading, 12)
            Text(Beats.word(monitor.bpm)).font(Bit.large).frame(height: 24).padding(.leading, 24)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) { Text("Health \(monitor.heart?.health ?? 100) of 100"); Text("One heartbeat for your whole Mac").lineLimit(1) }
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 12)
    }
    private var ninety: some View {
        let past = monitor.bpmHistory, lo = past.min() ?? 60, hi = past.max() ?? 80, mid = (lo + hi) / 2
        return VStack(alignment: .leading, spacing: 5) {
            HStack { Text("The last 90 seconds").font(Bit.bold); Spacer(); Text("Lowest \(Int(lo.rounded())), highest \(Int(hi.rounded()))").lineLimit(1) }
            HStack(spacing: 8) {
                VStack { Text("\(Int(hi.rounded()))"); Spacer(minLength: 0); Text("\(Int(lo.rounded()))") }.font(Bit.small)
                BitTrace(values: past, range: min(lo, mid - 4)...max(hi, mid + 4))
            }
            .frame(height: 34)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 11)
    }

    @ViewBuilder private func behind(_ r: Reading) -> some View {
        let icon = EraBehind.icon(r.id)
        let head = HStack(spacing: 12) {
            BitPic(name: icon.kit, big: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(r.name), \(r.short)").font(Bit.bold).lineLimit(1)
                Text(EraBehind.say(r) + (r.past == nil && ["processor", "memory"].contains(r.id) ? " You can still quit an app." : "")).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        if r.id == "processor" || r.id == "memory" { BitBusiest(title: "\(r.name) Info", by: r.id, head: AnyView(head)).id(r.id) }
        else {
            BitWindow(title: "\(r.name) Info", front: false, scrolls: false) {
                VStack(alignment: .leading, spacing: 0) {
                    head; BitLine()
                    VStack(alignment: .leading, spacing: 0) {
                        if r.id == "heat" { ForEach(EraBehind.apps(monitor, by: "processor").prefix(4)) { a in HStack(spacing: 8) { BitApp(name: a.name); Text(a.name).lineLimit(1); Spacer(); Text("\(Int(a.cpu.rounded()))%") }.frame(height: 26) } }
                        ForEach(EraBehind.facts(r, monitor, home), id: \.0) { f in BitFact(name: f.0, value: f.1) }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 11)
                }
            } foot: {
                HStack(spacing: 13) { ForEach(EraBehind.ways(r.id).prefix(2), id: \.title) { w in Button(w.title) { model.route = w.route } } }.padding(.horizontal, 18).padding(.vertical, 13)
            }
        }
    }
    private var day: some View {
        BitWindow(title: "Heart, Last 24 Hours", front: false, scrolls: false) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text(EraDay.average(home.day)).font(Bit.large); Text("bpm on average.") }
                Text(EraDay.highest(home.day))
                BitDay(day: home.day).frame(maxHeight: 220)
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
        } foot: { Button("Health History") { model.route = .tool(.history) }.padding(.horizontal, 18).padding(.vertical, 13) }
    }
}
struct BitFact: View {
    let name: String, value: String
    var body: some View { HStack(alignment: .top, spacing: 10) { Text(name + ":").font(Bit.bold).frame(width: 96, alignment: .leading); Text(value).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }.padding(.vertical, 3) }
}

/// Icon, name and who, how much, and the amount. The chosen one is black.
struct BitReading: View {
    let r: Reading
    var on = false
    @Environment(\.narrow) private var narrow
    var body: some View {
        HStack(spacing: 12) {
            BitPic(name: EraBehind.icon(r.id).kit, big: true, on: on)
            VStack(alignment: .leading, spacing: 2) { Text(r.name).font(Bit.bold); Text(r.who.isEmpty ? "All is well." : r.who + ".").lineLimit(1).minimumScaleFactor(0.75) }.frame(maxWidth: .infinity, alignment: .leading)
            BitAmount(parts: [(r.past == nil ? .medium : .black, r.value)], mark: r.mark).overlay { if on { Rectangle().strokeBorder(Color.white, lineWidth: 1).padding(-1) } }.frame(width: narrow ? 160 : 250)
            Text(r.short + (r.past.map { ", " + $0 } ?? "")).font(Bit.bold).lineLimit(1).minimumScaleFactor(0.75).frame(width: 104, alignment: .trailing)
        }
        .foregroundStyle(on ? Color.white : Color.black).padding(.leading, 18).padding(.trailing, 16).frame(height: 46).background { on ? Color.black : Color.white }
    }
}

// MARK: - Apps

struct BitApps: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        EraApps { s in
            BitPosts(name: "Apps", wide: 740, side: 290, sides: [AnyView(info(s))]) { together in
                BitWindow(title: "Apps", close: bitAway, zoom: { bitZoom("Apps") }) {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            HStack(spacing: 8) {
                                Text(s.sentence).font(Bit.bold).lineLimit(2).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 8)
                                Text("Find:").font(Bit.bold); TextField("Name contains", text: s.filter, prompt: Text("")).fieldLook().frame(width: 150)
                            }
                            .padding(.leading, 18).padding(.trailing, 16).frame(height: 42)
                            BitLine(); heads(s, wide: g.size.width > 620); BitLine()
                            EraWhole(top: 4, row: 26) {
                                ScrollView { LazyVStack(spacing: 0) { ForEach(s.apps) { row($0, s, wide: g.size.width > 620) } }.padding(.top, 4) }
                            }
                        }
                    }
                } foot: {
                    HStack(spacing: 13) {
                        Button("Quit") { if let a = s.now { s.quit(a) } }.disabled(!(s.now?.canQuit ?? false))
                        Button("Show in Finder") { if let p = s.now?.bundlePath { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) } }.disabled(s.now?.bundlePath == nil)
                        Button("App Uninstaller…") { model.route = .tool(.uninstaller) }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 13)
                }
            }
        }
    }
    private func heads(_ s: EraShelf, wide: Bool) -> some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 16, height: 1)
            ColumnHeader("Name", sortKey: "name", sort: s.sort)
            if wide { Text("Last 90 seconds").font(Bit.small).frame(width: 110, alignment: .leading) }
            ColumnHeader("Processor", width: 84, sortKey: "cpu", sort: s.sort, defaultAscending: false, right: true)
            ColumnHeader("Memory", width: 84, sortKey: "memory", sort: s.sort, defaultAscending: false, right: true)
        }
        .padding(.leading, 18).padding(.trailing, 16).frame(height: 20)
    }
    private func row(_ a: AppUsage, _ s: EraShelf, wide: Bool) -> some View {
        let on = a.id == s.now?.id
        return HStack(spacing: 12) {
            if a.isSystem { BitPic(name: "computer", on: on) } else { BitApp(name: a.name) }
            Text(a.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if wide { BitTrace(values: a.history, range: 0...max(20, a.history.max() ?? 0), ink: on ? .white : .black).frame(width: 110, height: 14) }
            Text("\(Int(a.cpu.rounded()))%").frame(width: 84, alignment: .trailing)
            Text(Fmt.gb(a.memory, 1)).lineLimit(1).frame(width: 84, alignment: .trailing)
        }
        .foregroundStyle(on ? Color.white : Color.black).padding(.leading, 18).padding(.trailing, 16).frame(height: 26).background { on ? Color.black : Color.white }.contentShape(Rectangle())
        .onTapGesture { s.pick(a) }
        .contextMenu { EraAppMenu(app: a) { s.quit(a) } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { s.pick(a) }
    }
    private func info(_ s: EraShelf) -> some View {
        BitWindow(title: s.now.map { "\($0.name) Info" } ?? "Info", key: "App Info", front: false, scrolls: false) {
            if let a = s.now {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) { BitPic(name: a.isSystem ? "computer" : "apps", big: true); VStack(alignment: .leading, spacing: 2) { Text(a.name).font(Bit.bold).lineLimit(2); Text(a.isSystem ? "macOS itself" : "An app") } }.padding(.bottom, 12)
                        BitDots().padding(.bottom, 8)
                        BitFact(name: "Processor", value: "\(Int(a.cpu.rounded()))%"); BitFact(name: "Memory", value: Fmt.gb(a.memory, 1)); BitFact(name: "Processes", value: "\(a.processes.count)")
                        BitDots().padding(.vertical, 8)
                        Text(!a.canQuit ? "Your Mac needs this one. There's nothing here to quit." : a.cpu > 50 ? "It's working hard. If you didn't ask it to, quit it and open it again." : "Nothing here needs fixing. Quit asks it to save first.").fixedSize(horizontal: false, vertical: true)
                        Text("What it's made of").font(Bit.bold).padding(.top, 14).padding(.bottom, 5)
                        ForEach(a.processes.prefix(30)) { p in HStack { Text(p.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 6); Text(Fmt.gb(p.memory, 1)).lineLimit(1).fixedSize() }.frame(height: 20) }
                    }
                    .padding(16)
                }
            }
        }
    }
}

// MARK: - Hardware

struct BitHardware: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var probe = NetProbe.shared
    @State private var detail: VitalID?
    @State private var network = false
    private var chip: String { Shots.active ? "Apple M3 Pro" : MacFacts.chip }
    var body: some View {
        let s = monitor.snap, lines = Readings.heart(monitor, home, heat.celsius), all = Double(max(s.memTotal, 1))
        BitPosts(name: "Hardware", wide: 760, side: 300, sides: [AnyView(facts)]) { together in
            BitWindow(title: "\(Clock.computer) Info", key: "hardware", close: bitAway, zoom: { bitZoom("Hardware") }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) {
                            BitPic(name: "appmark", big: true)
                            VStack(alignment: .leading, spacing: 3) { Text("\(Clock.computer), with \(chip)").font(Bit.bold).accessibilityAddTraits(.isHeader); Text(lines.contains { $0.past != nil } ? "Something here is under strain." : "Everything inside is working well.") }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        BitLine()
                        ForEach(lines) { r in
                            Button { detail = Readings.detail(r.id) } label: { BitReading(r: r).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { detail = Readings.detail(r.id) }
                            if r.id == lines.last?.id { BitLine() } else { BitDots() }
                        }
                        HStack(alignment: .top, spacing: 24) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("Where the memory goes").font(Bit.bold)
                                BitAmount(parts: [(.black, Double(s.memApp) / all), (.medium, Double(s.memWired) / all), (.light, Double(s.memCompressed) / all)], tall: 20)
                                line("Apps", Fmt.gb(s.memApp, 1), .black); line("macOS", Fmt.gb(s.memWired, 1), .medium); line("Compressed", Fmt.gb(s.memCompressed, 1), .light); line("Spilled onto the disk", s.swapUsed == 0 ? "None" : Fmt.gb(s.swapUsed, 1), nil)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button { network = true } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("Internet").font(Bit.bold)
                                    line("Coming in", Fmt.rate(s.netIn), nil); BitTrace(values: monitor.netInHistory, range: 0...max(monitor.netInHistory.max() ?? 1, 1)).frame(height: 22)
                                    line("Going out", Fmt.rate(s.netOut), nil); BitTrace(values: monitor.netOutHistory, range: 0...max(monitor.netOutHistory.max() ?? 1, 1)).frame(height: 22)
                                    Text(probe.summary).font(Bit.small).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help("See the connection, how fast it answers, and the busiest moment lately")
                        }
                        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 12)
                        if !together { BitLine(); inside.padding(.horizontal, 18).padding(.vertical, 12) }
                    }
                }
            } foot: {
                HStack(spacing: 13) {
                    Button("Drive Health") { model.route = .tool(.diskhealth) }; Button("Temperatures and Fans") { model.route = .tool(.sensors) }; Button("Wi-Fi") { model.route = .tool(.wifi) }
                }
                .padding(.horizontal, 18).padding(.vertical, 13)
            }
        }
        .modifier(EraHomeLife())
        .vitalDetail($detail, monitor: monitor, model: model)
        .sheet(isPresented: $network) { NetworkDetailSheet().environmentObject(monitor).themedPanel() }
        .onAppear { probe.start() }
    }
    private func line(_ name: String, _ value: String, _ p: BitPattern?) -> some View {
        HStack(spacing: 7) { if let p { BitFill(p).frame(width: 12, height: 12).overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1)) }; Text(name).lineLimit(1); Spacer(minLength: 6); Text(value).lineLimit(1).fixedSize() }
    }
    private var facts: some View { BitWindow(title: "What's Inside", front: false, scrolls: false) { ScrollView(showsIndicators: false) { inside.padding(.horizontal, 18).padding(.vertical, 12) } } }
    private var inside: some View {
        let s = monitor.snap
        var rows: [(String, String)] = [("Computer", Clock.computer), ("Processor", chip), ("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)"), ("Memory", Fmt.gb(s.memTotal)), ("Storage", Fmt.gb(s.diskTotal)), ("System", MacFacts.macOS), ("On for", Clock.upFor)]
        if !Shots.active { rows.append(("Model", MacFacts.model)); if let d = MacFacts.setupDate { rows.append(("Set up", d.formatted(date: .abbreviated, time: .omitted) + ", " + MacFacts.age(since: d) + " ago")) } }
        if let b = s.battery {
            if let h = b.health { rows.append(("Battery", "Holds \(Int(h))% of new")) }
            if let c = b.cycles { rows.append(("Charged", "\(c) of 1,000 times")) }
        }
        return VStack(alignment: .leading, spacing: 0) { ForEach(rows, id: \.0) { r in BitFact(name: r.0, value: r.1) } }
    }
}

// MARK: - Tools

struct BitTools: View {
    @State private var query = ""
    var body: some View {
        BitPosts(name: "Tools") { _ in
            BitWindow(title: "Tools", close: bitAway) {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text("One click opens a tool. Drag one to the desktop to keep it there.").lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 8)
                        Text("Find:").font(Bit.bold); TextField("Find a tool", text: $query, prompt: Text("")).fieldLook().frame(width: 180)
                    }
                    .padding(.leading, 18).padding(.trailing, 16).frame(height: 42)
                    BitLine()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            let groups = ToolGroup.matching(query)
                            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                                if i > 0 { BitDots() }
                                Text(g.title).font(Bit.bold).padding(.leading, 18).padding(.top, 11).padding(.bottom, 8)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: Bit.big ? 168 : 138), spacing: 0, alignment: .top)], alignment: .leading, spacing: 10) { ForEach(g.items) { tile($0) } }.padding(.horizontal, 8).padding(.bottom, 12)
                            }
                            if groups.isEmpty { Note(.empty, icon: "wrench.and.screwdriver", "No tool by that name.", text: "Try what you want done: rename, space, internet.") }
                        }
                    }
                }
            }
        }
    }
    private func tile(_ x: ToolGroup.Item) -> some View {
        EraTool(item: x) { _ in
            VStack(spacing: 3) { BitPic(name: x.icon, big: true); Text(x.title).lineLimit(1).minimumScaleFactor(0.8); Text(x.text).font(Bit.small).lineLimit(1).minimumScaleFactor(0.75) }.padding(.horizontal, 3).frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Free Up Space

struct BitSpace: View {
    let p: SpaceParts
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open: String?

    var body: some View {
        let now = p.list.first { $0.id == open } ?? p.list.first { p.on($0) } ?? p.list.first
        BitPosts(name: "Free Up Space", wide: 800, side: 280, least: 600, sides: now.map { [AnyView(inside($0))] } ?? []) { together in
            BitWindow(title: "Free Up Space", close: bitAway, zoom: { bitZoom("Free Up Space") }) {
                GeometryReader { g in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            head; BitLine()
                            HStack(spacing: 0) { Text("Name").padding(.leading, 90); Spacer(); if g.size.width > 600 { Text("What happens").frame(width: 170, alignment: .leading) }; Text("Size").frame(width: 80, alignment: .trailing) }.font(Bit.small).padding(.trailing, 16).frame(height: 20)
                            BitLine()
                            ForEach(p.list) { t in
                                row(t, wide: g.size.width > 600)
                                if !together, open == t.id { parts(t).padding(.leading, 40).padding(.bottom, 10) }
                                if t.id == p.list.last?.id { BitLine() } else { BitDots() }
                            }
                            foot; BitLine()
                            Text("More ways to make room").font(Bit.bold).padding(.leading, 18).padding(.top, 12)
                            HStack(alignment: .top, spacing: 0) { ForEach(ToolGroup.all[0].items.dropFirst()) { more($0) } }.padding(.horizontal, 10).padding(.vertical, 10)
                        }
                    }
                }
            } foot: {
                if let r = p.result { r.padding(.horizontal, 4) }
                else { HStack { Text("After you free up space, Undo waits right here.").lineLimit(1); Spacer(minLength: 8); Button("Undo") {}.disabled(true) }.padding(.leading, 18).padding(.trailing, 16).frame(height: 43) }
            }
        }
    }

    private var head: some View {
        let s = monitor.snap, total = Double(max(s.diskTotal, 1)), used = 1 - Double(s.diskFree) / total, ready = min(Double(p.picked) / total, used)
        let line = p.working ?? (p.measuring ? "Looking for what could go." : p.total == 0 ? "There's nothing to clear." : p.picked == 0 ? "Nothing is marked." : "\(Fmt.gb(p.picked, 1)) is ready to free.")
        return VStack(alignment: .leading, spacing: 0) {
            Text(line).font(Bit.large).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Text("The boxes with an X go. Click a box to add it or leave it out.").padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            BitAmount(parts: [(.medium, used - ready), (.black, ready)], tall: 20).padding(.top, 11)
            HStack(spacing: 14) { BitKey(pattern: .medium, word: "In use"); BitKey(pattern: .black, word: "Ready to free, \(Fmt.gb(p.picked, 1))"); BitKey(pattern: .white, word: "Free now, \(Fmt.gb(s.diskFree)) of \(Fmt.gb(s.diskTotal))") }.padding(.top, 12)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 12).padding(.bottom, 12)
    }
    static func icon(_ t: CleanTarget) -> String { t.id == "trash" ? "trash" : t.id == "backups" ? "phone" : t.id == "olddl" || t.id == "bigdl" ? "folder" : t.safe ? "apps" : KitNames.of(t.symbol) ?? "folder" }

    private func row(_ t: CleanTarget, wide: Bool) -> some View {
        let trash = t.id == "trash"
        return HStack(spacing: 14) {
            Toggle(t.title, isOn: Binding(get: { p.on(t) }, set: { _ in open = t.id; p.toggle(t) })).toggleStyle(SkinCheck(some: p.some(t))).noLabel()
            BitPic(name: Self.icon(t), big: true)
            VStack(alignment: .leading, spacing: 3) { Text(t.title).font(Bit.bold).lineLimit(1); Text(t.detail + ".").lineLimit(2).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
            if wide { VStack(alignment: .leading, spacing: 2) { Text(trash ? "Gone for good." : t.safe ? "Safe." : "Your call."); Text(trash ? "No Undo." : "Goes to the Trash.") }.frame(width: 156, alignment: .leading) }
            Text(t.size == nil ? "Counting" : Fmt.gb(p.bytes(t), 1)).font(Bit.bold).lineLimit(1).frame(width: 70, alignment: .trailing)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 5).frame(minHeight: 60).contentShape(Rectangle())
        .onTapGesture { open = open == t.id ? nil : t.id }
        .contextMenu { Button(trash ? "Empty the Trash…" : "Free Up Just This…") { p.askOne(t) }.disabled((t.size ?? 0) == 0 || (!t.safe && !trash && !Pro.isUnlocked)); Button("Measure Again") { p.measure() } }
    }
    private var foot: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(p.list.filter { p.on($0) }.count) of \(p.list.count) marked").font(Bit.bold)
                Text("You'll have \(Fmt.gb(monitor.snap.diskFree + p.picked, 1)) free once the Trash is emptied.").lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Button(p.working ?? (p.picked > 0 ? "Free Up \(Fmt.gb(p.picked, 1))…" : "Nothing Marked"), action: p.ask).disabled(p.picked == 0 || p.working != nil)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.vertical, 11)
    }
    private func more(_ x: ToolGroup.Item) -> some View {
        EraTool(item: x) { _ in VStack(spacing: 3) { BitPic(name: x.icon, big: true); Text(x.title).lineLimit(1).minimumScaleFactor(0.7); Text(x.text).font(Bit.small).lineLimit(1).minimumScaleFactor(0.65) }.padding(.horizontal, 3).frame(maxWidth: .infinity) }
    }
    private func parts(_ t: CleanTarget) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(t.parts.prefix(300)) { x in
                HStack(spacing: 8) {
                    if t.id != "trash" { Toggle(x.name, isOn: Binding(get: { p.partOn(t, x) }, set: { _ in p.togglePart(t, x) })).toggleStyle(.skinCheck).noLabel() }
                    FileIcon(url: x.url, size: 14); Text(x.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 6); Text(Fmt.gb(x.size, 1)).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 10).frame(height: 22).contentShape(Rectangle())
                .contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } }
            }
            if t.parts.count > 300 { Text("and \(t.parts.count - 300) more").font(Bit.small).padding(.leading, 33).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
    private func inside(_ t: CleanTarget) -> some View {
        BitWindow(title: "In \(t.title)", key: "inside", front: false, scrolls: false) {
            VStack(spacing: 0) {
                BitStrip(left: "\(t.count) thing\(t.count == 1 ? "" : "s")", right: Fmt.gb(t.size ?? 0, 1))
                EraWhole(top: 6, row: 22) { ScrollView { parts(t).padding(.top, 6) } }
            }
        } foot: { HStack(spacing: 13) { Button("All") { p.setAll(t, true) }; Button("None") { p.setAll(t, false) } }.disabled(t.id == "trash").padding(.horizontal, 10).padding(.vertical, 13) }
    }
}
/// The thin line of facts under a title bar, with a double rule.
struct BitStrip: View {
    let left: String
    var middle = ""
    let right: String
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(left).lineLimit(1); Spacer(minLength: 6); Text(middle).lineLimit(1).truncationMode(.head); Spacer(minLength: 6); Text(right).lineLimit(1).fixedSize() }.font(Bit.small).padding(.horizontal, 10).frame(height: 19)
            BitLine(); Color.clear.frame(height: 2); BitLine()
        }
    }
}

// MARK: - Files

struct BitFiles: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var phones = PhoneFiles.shared
    @AppStorage("inspector") private var info = true
    var body: some View {
        GeometryReader { g in
            let places = g.size.width >= 740, room = g.size.width - (places ? 186 : 0), beside = info && phones.showing == nil && room >= 800
            HStack(alignment: .top, spacing: 10) {
                if places { BitWindow(title: "Folders", palette: true, scrolls: false) { LocationsSidebar() }.frame(width: 176) }
                if let id = phones.showing { BitWindow(title: "Phone", key: "files", close: bitAway) { PhonePane(id: id).id(id) } }
                else { BitFolder(pane: model.active, places: places, beside: beside).frame(maxWidth: 980) }
                if beside { BitWindow(title: model.active.selection.count == 1 ? "\(model.active.selection.first?.lastPathComponent ?? "") Info" : "Info", key: "file info", front: false, scrolls: false) { InspectorSlot(pane: model.active).frame(maxWidth: .infinity) }.frame(width: 300) }
            }
        }
        .quickLookPreview($model.peek)
        .onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
}
private struct BitFolder: View {
    @ObservedObject var pane: Pane
    let places: Bool, beside: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("inspector") private var info = true
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        let picked = pane.selection.count
        BitWindow(title: Places.name(pane.url), key: "files", close: bitAway) {
            VStack(spacing: 0) {
                BitStrip(left: picked == 0 ? "\(pane.items.count) item\(pane.items.count == 1 ? "" : "s"), \(Fmt.gb(pane.items.reduce(0) { $0 + $1.size }, 1))" : "\(picked) of \(pane.items.count) selected",
                         middle: pane.crumbs.suffix(4).map { $0.path == "/" ? "This Mac" : Places.name($0) }.joined(separator: " ▸ "), right: "\(Fmt.gb(monitor.snap.diskFree)) free")
                GeometryReader { g in
                    HStack(spacing: 10) {
                        joined {
                            key("back", "Back", !model.canGoBack) { model.goBack() }; key("forward", "Forward", !model.canGoForward) { model.goForward() }; key("up", "Enclosing folder (⌘↑)", false) { pane.goUp() }
                        }
                        if g.size.width > 480 { Text("Name contains:").font(Bit.bold).fixedSize() }
                        TextField("Name contains", text: $pane.filterText, prompt: Text("")).fieldLook()
                        EraFileViews().frame(width: 52)
                        joined {
                            key("panes", "Two folders side by side (⌘D)", false, on: model.panes.count > 1) { model.toggleSplit() }; key("info", "Get Info, and “Can I delete this?” (⌥⌘I)", false, on: info) { info.toggle() }
                        }
                        Menu { if !places { folders; Divider() }; EraFileMenu(pane: pane) } label: { BitPic(name: "more").frame(width: 26, height: 20).background { BitFrame() } }
                            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("More")
                    }
                    .padding(.horizontal, 10).frame(height: 40)
                }
                .frame(height: 40)
                BitLine()
                if mode == "list" && model.panes.count == 1 && !pane.isFiltered { EraWhole(top: 33, row: Skins.current.metrics.fileRow.d) { EraPanes() } } else { EraPanes() }
            }
            .background { EraFileKeys(pane: pane) }
            .environment(\.narrow, false)
        } foot: {
            if let busy = model.busy { Text(busy).padding(.horizontal, 18).frame(height: 36) }
            else if let t = undo.toast {
                HStack { Text(t.message).lineLimit(1); Spacer(minLength: 8); if t.undo != nil { Button("Undo") { undo.undoLast() } } }.padding(.leading, 18).padding(.trailing, 16).frame(height: 36)
            } else if info && !beside && picked == 1 {
                HStack { Text(pane.selection.first?.lastPathComponent ?? "").lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); Button("Move to Trash") { model.trash(Array(pane.selection)) } }.padding(.leading, 18).padding(.trailing, 16).frame(height: 36)
            }
        }
    }
    @ViewBuilder private var folders: some View { ForEach(Places.favorites + model.pinned + Places.volumes + [Places.trash], id: \.path) { u in Button(Places.name(u)) { model.active.go(u) } } }
    private func joined<C: View>(@ViewBuilder _ c: () -> C) -> some View { HStack(spacing: 0) { c() }.overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1).allowsHitTesting(false)) }
    private func key(_ icon: String, _ help: String, _ off: Bool, on: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { BitPic(name: icon, on: on).opacity(off ? 0 : 1).frame(width: 26, height: 20).background { on ? Color.black : Color.white }.overlay(alignment: .trailing) { BitSide() }.contentShape(Rectangle()) }
            .buttonStyle(.plain).disabled(off).iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}
