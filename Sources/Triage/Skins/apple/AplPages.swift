import SwiftUI
import AppKit

/// A page's top: its name, one gray line, and the heart at the other end.
private struct AplTop<Under: View>: View {
    let title: String, text: String
    @ViewBuilder let under: Under
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Apl.font(26, .bold)).tracking(-0.4).foregroundStyle(Apl.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(text).font(Apl.font(15)).foregroundStyle(Apl.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) { AplBeat(bpm: monitor.bpm); under }.accessibilityHidden(true)
        }
    }
}
/// A bold name with something at the other end of its line.
private struct AplSmallHead<End: View>: View {
    let text: String
    @ViewBuilder let end: End
    var body: some View { HStack(spacing: 8) { Text(text).font(Apl.font(13, .semibold)).foregroundStyle(Apl.ink).lineLimit(1).accessibilityAddTraits(.isHeader); Spacer(minLength: 4); end }.frame(minHeight: 16) }
}
private func gray(_ t: String, _ size: CGFloat = 13) -> some View { Text(t).font(Apl.font(size)).monospacedDigit().foregroundStyle(Apl.ink2).lineLimit(1).minimumScaleFactor(0.8) }

// MARK: - Home

struct AplHome: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var detail: VitalID?

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AplTop(title: Clock.greeting, text: (monitor.bpm < 100 ? "Your Mac is running well. " : "Your Mac is working. ") + (needs.list.isEmpty ? "Nothing needs you." : Needs.sentence(needs.list.count))) { EmptyView() }.padding(.leading, 24).padding(.trailing, 32).padding(.top, 10)
                    Button { model.route = .heart } label: { PulseLine(bpm: monitor.bpm, color: Apl.green, place: .home).frame(height: 104).contentShape(Rectangle()) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.").padding(.top, 22)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(needs.list.prefix(3)) { need($0) }
                        if needs.list.count > 3 { gray("\(needs.list.count - 3) more under the bell").padding(.top, 8) }
                        if HomeNotices.any { HomeNotices().padding(.top, 12) }
                        vitals(links: g.size.width >= 840).padding(.top, 20)
                        if store.shown("home.day") || store.shown("home.downloads") || store.shown("home.recent") {
                            AplLine().padding(.top, 16)
                            Text("At a Glance").font(Apl.font(17, .bold)).foregroundStyle(Apl.ink).padding(.top, 12).accessibilityAddTraits(.isHeader)
                            glance(g.size.width < 600).padding(.top, 8)
                        }
                    }
                    .padding(.leading, 24).padding(.trailing, 32).padding(.bottom, 20).frame(maxWidth: 1176, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .modifier(EraHomeLife()).vitalDetail($detail, monitor: monitor, model: model)
    }

    private func need(_ n: Need) -> some View {
        HStack(spacing: 14) {
            Icon(kit: n.icon, n.symbol, size: 24).foregroundStyle(Apl.warnSymbol)
            VStack(alignment: .leading, spacing: 0) {
                Text(n.title).font(Apl.font(13, .semibold)).foregroundStyle(Apl.ink).fixedSize(horizontal: false, vertical: true)
                Text(n.text).font(Apl.font(13)).foregroundStyle(Apl.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) } }
        }
        .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 9).frame(minHeight: 51).background(Apl.warnRow, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 9)
    }

    // MARK: Storage, Memory, and Battery

    private func vitals(links: Bool) -> some View {
        let s = monitor.snap, disk = Readings.storage(monitor, home), mem = Readings.memory(monitor), total = Double(max(s.diskTotal, 1))
        let could = min(Double(home.freeable ?? 0) / total, disk.value), cpu = Readings.processor(monitor), hot = heat.celsius.map { ", \(Int($0.rounded())) °C" } ?? ""
        return HStack(alignment: .top, spacing: 0) {
            vital(disk, links ? "Free Up Space" : nil, parts: [(disk.past == nil ? Apl.meter : Apl.warnSymbol, disk.value - could), (Apl.meter2, could)], under: could > 0 ? "You could get \(Fmt.gb(home.freeable ?? 0, 1)) back" : disk.who, key: could > 0) { model.route = .clean }.padding(.trailing, 24)
            AplLine(down: true)
            vital(mem, links ? "See Apps" : nil, parts: [(mem.past == nil ? Apl.meter : Apl.warnSymbol, mem.value)], under: mem.who, key: false) { model.route = .apps }.padding(.horizontal, 24)
            AplLine(down: true)
            if let b = Readings.battery(monitor) { vital(b, links ? "Details" : nil, parts: [(b.past == nil ? Apl.meter : Apl.warnSymbol, b.value)], under: "Processor \(cpu.amount)\(hot)", key: false) { detail = VitalID(id: "battery") }.padding(.leading, 24) }
            else { vital(cpu, links ? "Hardware" : nil, parts: [(cpu.past == nil ? Apl.meter : Apl.warnSymbol, cpu.value)], under: cpu.who + hot, key: false) { model.route = .hardware }.padding(.leading, 24) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
    private func vital(_ r: Reading, _ link: String?, parts: [(Color, Double)], under: String, key: Bool, _ go: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AplSmallHead(text: r.name) { if let link { Button(link, action: go).buttonStyle(.quiet) } }
            Button(action: go) {
                VStack(alignment: .leading, spacing: 0) {
                    (Text(r.amount).font(Apl.font(22, .semibold)) + Text(" " + (r.id == "battery" ? r.who.lowercasedFirst : r.rest)).font(Apl.font(13)).foregroundStyle(Apl.ink2)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Apl.ink).padding(.top, 5).padding(.bottom, 6)
                    AplMeter(parts: parts, mark: r.mark)
                    HStack(spacing: 5) { if key { RoundedRectangle(cornerRadius: 2).fill(Apl.meter2).frame(width: 8, height: 8) }; gray(under, 12) }.padding(.top, 5)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(.isButton).accessibilityAction { go() }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: At a Glance

    @ViewBuilder private func glance(_ one: Bool) -> some View {
        let day = store.shown("home.day"), old = store.shown("home.downloads"), files = store.shown("home.recent")
        if one { VStack(spacing: 16) { if day { used; lately }; if old { downloads }; if files { recent } } }
        else {
            VStack(spacing: 16) {
                if day { HStack(alignment: .top, spacing: 48) { used; lately } }
                if old || files { HStack(alignment: .top, spacing: 48) { if old { downloads }; if files { recent } } }
            }
        }
    }
    private var used: some View {
        let top = home.day.top, most = max(top.map(\.secs).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 9) {
            AplSmallHead(text: "Screen Time, Last 24 Hours") { gray(Fmt.hours(home.day.total)) }
            if top.isEmpty { gray("It shows up here as you use this Mac.", 12) }
            VStack(spacing: 8) {
                ForEach(top) { a in
                    HStack(spacing: 8) {
                        Text(a.name).lineLimit(1).frame(width: 60, alignment: .leading)
                        GeometryReader { g in RoundedRectangle(cornerRadius: 3).fill(Apl.meter).frame(width: max(4, g.size.width * CGFloat(a.secs / most))) }.frame(height: 12)
                        Text(Fmt.hours(a.secs)).monospacedDigit().foregroundStyle(Apl.ink2).fixedSize().frame(width: 50, alignment: .trailing)
                    }
                    .font(Apl.font(12)).foregroundStyle(Apl.ink).frame(height: 15)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading).accessibilityElement(children: .combine)
    }
    private var lately: some View {
        VStack(alignment: .leading, spacing: 4) {
            AplSmallHead(text: "Heart, Last 24 Hours") { gray("Average \(EraDay.average(home.day)) bpm") }
            Button { model.route = .tool(.history) } label: { AplDay(day: home.day).frame(height: 96).contentShape(Rectangle()) }.buttonStyle(.plain).help("Open Health History")
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var downloads: some View {
        VStack(alignment: .leading, spacing: 5) {
            AplSmallHead(text: "Downloads") { Button("Tidy Downloads") { model.route = .tidy }.buttonStyle(.quiet) }
            HStack(spacing: 8) {
                Icon(kit: "tidy", "tray.and.arrow.down", size: 18).foregroundStyle(Apl.ink2)
                Text(home.old.count == 0 ? "Nothing old in there" : "\(Fmt.gb(home.old.bytes, 1)) you haven't opened in 90 days").font(Apl.font(13)).foregroundStyle(Apl.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4); if home.old.count > 0 { gray("\(home.old.count) file\(home.old.count == 1 ? "" : "s")", 12).fixedSize() }
            }
            .frame(minHeight: 24)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 5) {
            AplSmallHead(text: "Recent Files") { Button("See All") { model.route = .files }.buttonStyle(.quiet) }
            VStack(spacing: 0) {
                if home.recent.isEmpty { gray("Files you add or change show up here.", 12) }
                ForEach(home.recent) { f in
                    Button { NSWorkspace.shared.open(f.url) } label: {
                        HStack(spacing: 8) { Icon(kit: FileWords.icon(f.url.pathExtension), "doc", size: 18).foregroundStyle(Apl.ink2); Text(f.name).font(Apl.font(13)).foregroundStyle(Apl.ink).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); gray(Clock.short(f.modified), 12) }.frame(height: 24.d).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Open") { NSWorkspace.shared.open(f.url) }
                        Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - Heart

struct AplHeart: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @State private var detail: VitalID?
    var body: some View {
        let past = monitor.bpmHistory, lo = Int((past.min() ?? 0).rounded()), hi = Int((past.max() ?? 0).rounded())
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                AplTop(title: "Heart", text: monitor.heart.flatMap { $0.bpm >= 100 ? $0.diagnosis : nil } ?? "One heartbeat for your whole Mac. It speeds up when the Mac works harder.") { gray("Health \(monitor.heart?.health ?? 100) of 100") }.padding(.leading, 24).padding(.trailing, 32).padding(.top, 10)
                PulseLine(bpm: monitor.bpm, color: Apl.green, place: .heart).frame(height: 150).overlay(alignment: .top) { AplLine() }.overlay(alignment: .bottom) { AplLine() }.padding(.top, 14)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 18) {
                        Heading("What's driving it"); Spacer()
                        Button("Health History") { model.route = .tool(.history) }.buttonStyle(.quiet); Button("Temperatures and Fans") { model.route = .tool(.sensors) }.buttonStyle(.quiet); Button("Hardware") { model.route = .hardware }.buttonStyle(.quiet)
                    }
                    .padding(.bottom, 6)
                    ReadingList(readings: Readings.heart(monitor, home, heat.celsius)) { detail = Readings.detail($0.id) }
                    if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 12) }
                    HStack(alignment: .top, spacing: 48) {
                        VStack(spacing: 4) { AplSmallHead(text: "Last 90 Seconds") { gray("\(lo) to \(hi) bpm") }; AplNinety(values: past).frame(height: 90) }
                        VStack(spacing: 4) { AplSmallHead(text: "Last 24 Hours") { gray("Average \(EraDay.average(home.day)) bpm") }; AplDay(day: home.day).frame(height: 90) }
                    }
                    .padding(.top, 12)
                }
                .padding(.leading, 24).padding(.trailing, 32).padding(.top, 18).padding(.bottom, 20).frame(maxWidth: 1176, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .modifier(EraHomeLife()).vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true }.onDisappear { SystemMonitor.liveApps = false }
    }
}
/// Symbol, name and who, how much, the amount, and the arrow, over a hairline.
struct AplReading: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        let icon = EraBehind.icon(r.id)
        HStack(spacing: 12) {
            Icon(kit: icon.kit, icon.symbol, size: 22).foregroundStyle(r.past == nil ? Apl.ink : Apl.warnSymbol)
            VStack(alignment: .leading, spacing: 0) { Text(r.name).font(Apl.font(13, .semibold)); gray(r.who.isEmpty ? "All is well" : r.who) }.frame(width: narrow ? 200 : 240, alignment: .leading)
            AplMeter(parts: [(r.past == nil ? Apl.meter : Apl.warnSymbol, r.value)], mark: r.mark).frame(minWidth: 90)
            Text(r.short + (r.past.map { ", " + $0 } ?? "")).font(Apl.font(13, .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(width: 120, alignment: .trailing)
            Icon(kit: "forward", "chevron.right", size: 12).foregroundStyle(Apl.mark)
        }
        .foregroundStyle(Apl.ink).frame(minHeight: 46.d - 1)
        .background { if hover { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Apl.chosen).opacity(0.5).padding(.horizontal, -8) } }
        .overlay(alignment: .top) { AplLine() }.onHover { hover = $0 }
    }
}

// MARK: - Free Up Space

struct AplSpace: View {
    let p: SpaceParts
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @Environment(\.narrow) private var narrow
    @State private var open: Set<String> = []

    var body: some View {
        let s = monitor.snap, total = Double(max(s.diskTotal, 1)), used = 1 - Double(s.diskFree) / total, picked = min(Double(p.picked) / total, used), rest = min(Double(max(p.total - p.picked, 0)) / total, used - picked)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Free Up Space").font(Apl.font(26, .bold)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                Text(p.measuring ? "Looking for what could go." : p.total == 0 ? "Nothing to clear. This disk is tidy." : "You could get \(Fmt.gb(p.total, 1)) back. Everything you choose goes to the Trash first.").font(Apl.font(15)).foregroundStyle(Apl.ink2).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
                if let r = p.result { r.padding(.top, 16) }
                HStack(spacing: 16) {
                    Text("\(Fmt.gb(p.picked, 1)) chosen").font(Apl.font(32, .semibold)).tracking(-0.5).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    Button(p.working ?? "Free Up \(Fmt.gb(p.picked, 1))…", action: p.ask).buttonStyle(AplCapsule(main: true)).disabled(p.picked == 0 || p.working != nil)
                }
                .padding(.top, 22)
                AplMeter(parts: [(Apl.meter, used - picked - rest), (Apl.button, picked), (Apl.meter2, rest)], tall: 16).padding(.top, 10)
                HStack(spacing: 20) { key(Apl.meter, "In use, \(Fmt.gb(Int64((used - picked - rest) * total)))"); key(Apl.button, "Chosen, \(Fmt.gb(p.picked, 1))"); key(Apl.meter2, "Your call, \(Fmt.gb(max(p.total - p.picked, 0), 1))"); key(Apl.track, "Free, \(Fmt.gb(s.diskFree))") }.padding(.top, 8)
                HStack { Heading("What's taking room"); Spacer(); Button("Measure Again") { p.measure() }.buttonStyle(.quiet) }.padding(.top, 26).padding(.bottom, 8)
                ForEach(p.list) { t in row(t); if open.contains(t.id) { parts(t) } }
                AplLine()
                Heading("More ways to make room").padding(.top, 20)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 8) {
                    ForEach(ToolGroup.all[0].items.dropFirst()) { x in
                        Button { model.route = x.route } label: { HStack(spacing: 7) { Icon(kit: x.icon, x.symbol, size: 18).foregroundStyle(Apl.ink); Text(x.title).lineLimit(1) }.contentShape(Rectangle()) }.buttonStyle(.quiet)
                    }
                }
                .padding(.top, 10)
            }
            .foregroundStyle(Apl.ink).padding(.leading, 24).padding(.trailing, 32).padding(.top, 10).padding(.bottom, 24).frame(maxWidth: 1176, alignment: .leading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
    private func key(_ c: Color, _ t: String) -> some View { HStack(spacing: 6) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 8, height: 8); gray(t, 12) } }
    private func flip(_ t: CleanTarget) { if open.contains(t.id) { open.remove(t.id) } else if !t.parts.isEmpty { open.insert(t.id) } }
    private func row(_ t: CleanTarget) -> some View {
        let trash = t.id == "trash"
        return HStack(spacing: 14) {
            Toggle(t.title, isOn: Binding(get: { p.on(t) }, set: { _ in p.toggle(t) })).toggleStyle(SkinCheck(some: p.some(t))).noLabel()
            Icon(kit: t.id == "backups" ? "phone" : t.id == "caches" ? "apps" : t.id == "olddl" || t.id == "bigdl" ? "tidy" : KitNames.of(t.symbol) ?? "folder", t.symbol, size: 22)
            VStack(alignment: .leading, spacing: 0) { Text(t.title).font(Apl.font(13, .semibold)).lineLimit(1); Text(t.detail).font(Apl.font(13)).foregroundStyle(Apl.ink2).lineLimit(narrow ? 2 : 1).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
            if !narrow { gray(trash ? "Can't be undone" : t.safe ? "Safe to clear" : "Your call").frame(width: 110, alignment: .leading); gray("\(t.count) item\(t.count == 1 ? "" : "s")").frame(width: 70, alignment: .trailing) }
            Text(t.size == nil ? "…" : Fmt.gb(p.bytes(t), 1)).font(Apl.font(13, .semibold)).monospacedDigit().lineLimit(1).frame(width: 74, alignment: .trailing)
            Icon(kit: open.contains(t.id) ? "down" : "forward", "chevron.right", size: 12).foregroundStyle(Apl.mark).opacity(t.parts.isEmpty ? 0 : 1)
        }
        .padding(.vertical, 6).frame(minHeight: 54.d).overlay(alignment: .top) { AplLine() }.contentShape(Rectangle()).onTapGesture { flip(t) }
        .accessibilityElement(children: .contain).accessibilityAction(named: open.contains(t.id) ? "Hide what's in it" : "Show what's in it") { flip(t) }
        .contextMenu { Button(trash ? "Empty the Trash…" : "Free Up Just This…") { p.askOne(t) }.disabled((t.size ?? 0) == 0 || (!t.safe && !trash && !Pro.isUnlocked)); Button("Measure Again") { p.measure() } }
    }
    private func parts(_ t: CleanTarget) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if t.id != "trash" { HStack(spacing: 14) { Button("Select All") { p.setAll(t, true) }.buttonStyle(.quiet); Button("None") { p.setAll(t, false) }.buttonStyle(.quiet) }.frame(height: 24) }
            ForEach(t.parts.prefix(300)) { x in
                HStack(spacing: 10) {
                    if t.id != "trash" { Toggle(x.name, isOn: Binding(get: { p.partOn(t, x) }, set: { _ in p.togglePart(t, x) })).toggleStyle(.skinCheck).noLabel() }
                    FileIcon(url: x.url, size: 18); Text(x.name).font(Apl.font(13)).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); gray(Fmt.gb(x.size, 1))
                }
                .frame(height: 28).contentShape(Rectangle()).contextMenu { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } }
            }
            if t.parts.count > 300 { gray("And \(t.parts.count - 300) smaller", 12).padding(.vertical, 4) }
        }
        .padding(.leading, 66).padding(.trailing, 26).padding(.bottom, 10)
    }
}

// MARK: - Tools

struct AplTools: View {
    @Environment(\.narrow) private var narrow
    @State private var query = ""
    var body: some View {
        let groups = ToolGroup.matching(query)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack { Text("Tools").font(Apl.font(26, .bold)).tracking(-0.4).accessibilityAddTraits(.isHeader); Spacer(); FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 220) }
                ForEach(groups) { g in
                    Heading(g.title).padding(.top, 18).padding(.bottom, 6)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: narrow ? 2 : 3), alignment: .leading, spacing: 2) {
                        ForEach(g.items) { t in
                            EraTool(item: t) { hover in
                                HStack(spacing: 12) {
                                    Icon(kit: t.icon, t.symbol, size: 24)
                                    VStack(alignment: .leading, spacing: 0) { Text(t.title).font(Apl.font(13, .semibold)).lineLimit(1); gray(t.text) }
                                    Spacer(minLength: 0)
                                }
                                .foregroundStyle(Apl.ink).padding(.horizontal, 8).frame(height: 46.d).background { if hover { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Apl.chosen).opacity(0.6) } }
                            }
                        }
                    }
                    .padding(.horizontal, -8)
                }
                if groups.isEmpty { Note(.empty, icon: "magnifyingglass", "No tool like that", text: "Try another word, or search your whole Mac with Command-K.") }
            }
            .foregroundStyle(Apl.ink).padding(.leading, 24).padding(.trailing, 32).padding(.top, 10).padding(.bottom, 24).frame(maxWidth: 1176, alignment: .leading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Files

struct AplFiles: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var phones = PhoneFiles.shared
    @AppStorage("inspector") private var info = true
    var body: some View {
        GeometryReader { g in
            if let id = phones.showing { PhonePane(id: id).id(id) }
            else {
                HStack(spacing: 0) {
                    AplFolder(pane: model.active)
                    if info && g.size.width >= 840 { side }
                }
                .overlay(alignment: .trailing) { if info && g.size.width < 840 && !model.active.selection.isEmpty { side.background(Apl.page).shadow(color: Apl.shadow, radius: 14) } }
            }
        }
        .quickLookPreview($model.peek).onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
    private var side: some View { HStack(spacing: 0) { AplLine(down: true); InspectorSlot(pane: model.active).frame(width: 260) } }
}
private struct AplFolder: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        VStack(spacing: 0) {
            Group { if mode == "list" && model.panes.count == 1 && !pane.isFiltered { EraWhole(top: 33, row: Skins.current.metrics.fileRow.d) { EraPanes() } } else { EraPanes() } }
                .overlay(alignment: .bottom) {
                    if let t = undo.toast { Skins.current.undo(UndoParts(text: t.message, undo: t.undo.map { _ in { undo.undoLast() } }, close: { undo.toast = nil })).onHover { undo.hold = $0 }.padding(.bottom, 12) }
                }
            AplLine()
            HStack(spacing: 6) {
                if let busy = model.busy { Text(busy).lineLimit(1) }
                else {
                    ForEach(pane.crumbs, id: \.self) { u in
                        if u.path != "/" { Icon(kit: "forward", "chevron.right", size: 9).foregroundStyle(Apl.mark) }
                        Button(u.path == "/" ? Clock.computer : Places.name(u)) { pane.go(u) }.buttonStyle(.plain).lineLimit(1).foregroundStyle(u == pane.crumbs.last ? Apl.ink : Apl.ink2)
                    }
                }
                Spacer(minLength: 12)
                Text((pane.selection.isEmpty ? "" : "\(pane.selection.count) of \(pane.items.count) selected, ") + "\(Fmt.gb(monitor.snap.diskFree)) free").foregroundStyle(Apl.ink2).lineLimit(1).fixedSize()
            }
            .font(Apl.font(11)).foregroundStyle(Apl.ink).padding(.leading, 24).padding(.trailing, 20).frame(height: 30)
        }
    }
}
