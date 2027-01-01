import SwiftUI
import AppKit

private struct AqHead: View { let text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(Aq.font(13, bold: true)).lineLimit(1).accessibilityAddTraits(.isHeader) } }
/// Lines of one height on white with pale blue stripes that carry on through the empty space.
private struct AqStriped<Content: View>: View {
    let row: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background {
            Canvas { g, s in
                var p = Path()
                for y in stride(from: row, to: s.height, by: row * 2) { p.addRect(CGRect(x: 0, y: y, width: s.width, height: min(row, s.height - y))) }
                g.fill(p, with: .color(Aq.stripe))
            }
        }
        .padding(1).background { AqBox() }
    }
}

// MARK: - Home

struct AqHome: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var store = ThemeStore.shared

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width >= 1080
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    AqHello()
                    Button { model.route = .heart } label: { AqBigDisplay(tight: g.size.width < 960) }.buttonStyle(.plain).help("Your Mac's heart rate. Click for more.").padding(.top, 14)
                    if HomeNotices.any { HomeNotices().padding(.top, 16) }
                    if wide {
                        HStack(alignment: .top, spacing: 19) { need.frame(width: (g.size.width - 40) * 0.405); AqEtched(down: true); storage; AqEtched(down: true); memory }.frame(height: 116).padding(.top, 18)
                    } else {
                        need.padding(.top, 18)
                        HStack(alignment: .top, spacing: 19) { storage; AqEtched(down: true); memory }.frame(height: 112).padding(.top, 18)
                    }
                    AqEtched().padding(.vertical, 14)
                    if wide { HStack(alignment: .top, spacing: 20) { if store.shown("home.day") { used; lately }; if store.shown("home.downloads") { downloads }; if store.shown("home.recent") { recent } } }
                    else {
                        VStack(spacing: 18) {
                            if store.shown("home.day") { HStack(alignment: .top, spacing: 20) { used; lately } }
                            HStack(alignment: .top, spacing: 20) { if store.shown("home.downloads") { downloads }; if store.shown("home.recent") { recent } }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 14)
            }
        }
        .font(Aq.font(13)).foregroundStyle(Color.black).modifier(EraHomeLife())
    }

    private var need: some View {
        VStack(alignment: .leading, spacing: 7) {
            AqHead("Needs You Now")
            VStack(spacing: 0) {
                if needs.list.isEmpty {
                    HStack(spacing: 12) { Icon(kit: "ok", "checkmark.circle", size: 32); Text("Nothing needs you right now."); Spacer(minLength: 0) }.padding(.horizontal, 13).frame(minHeight: 64)
                }
                ForEach(Array(needs.list.prefix(3).enumerated()), id: \.element.id) { i, n in
                    HStack(spacing: 13) {
                        Icon(kit: n.icon, n.symbol, size: needs.list.count > 1 ? 24 : 32)
                        VStack(alignment: .leading, spacing: 1) { Text(n.title).font(Aq.font(13, bold: true)).lineLimit(2).fixedSize(horizontal: false, vertical: true); if needs.list.count == 1 { Text(n.text).font(Aq.font(11)).foregroundStyle(Aq.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true) } }
                        Spacer(minLength: 6)
                        if !n.button.isEmpty { Button(n.button) { needs.act(n, model, monitor) } }
                    }
                    .padding(.horizontal, 13).padding(.vertical, 5).frame(minHeight: needs.list.count > 1 ? 36 : 64).background(i % 2 == 1 ? Aq.stripe : Color.white)
                }
            }
            .padding(1).background { AqBox() }
            Text(needs.list.count > 3 ? "\(needs.list.count - 3) more in Alerts, below." : needs.list.isEmpty ? "Alerts, below, keeps what happened lately." : "You can also answer from your phone.").font(Aq.font(11)).foregroundStyle(Aq.ink2)
        }
    }
    private func amount(_ r: Reading, _ icon: String, _ symbol: String, _ button: String, _ go: Route) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Icon(kit: icon, symbol, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    AqHead(r.name)
                    (Text(r.amount + (r.id == "storage" ? " free" : " used")) + Text(" " + r.rest.replacingOccurrences(of: r.id == "storage" ? "free " : "used ", with: "")).foregroundStyle(Aq.ink2)).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .frame(height: 40, alignment: .top)
            AqTube(parts: [(r.aqFill, r.value)], mark: r.mark)
            Button(button) { model.route = go }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var storage: some View { amount(Readings.storage(monitor, home), "storage", "internaldrive", "Free Up Space", .clean) }
    private var memory: some View { amount(Readings.memory(monitor), "memory", "memorychip", "Show Apps", .apps) }

    // MARK: Four lists

    private func list<C: View, F: View>(_ title: String, @ViewBuilder _ c: () -> C, @ViewBuilder foot: () -> F) -> some View {
        VStack(alignment: .leading, spacing: 7) { AqHead(title); c().frame(height: 156); HStack(spacing: 6) { foot() }.font(Aq.font(11)).frame(height: 18) }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var used: some View {
        let top = home.day.top, most = max(top.map(\.secs).max() ?? 1, 1)
        return list("Screen Time, Last 24 Hours") {
            VStack(spacing: 0) {
                if top.isEmpty { Text("It shows up here as you use this Mac.").font(Aq.font(11)).foregroundStyle(Aq.ink2).padding(12) }
                ForEach(top) { a in
                    HStack(spacing: 9) {
                        Image(nsImage: MacFacts.icon(for: a.id)).resizable().interpolation(.high).frame(width: 24, height: 24).natural()
                        VStack(spacing: 3) { HStack { Text(a.name).lineLimit(1); Spacer(minLength: 4); Text(Fmt.hours(a.secs)).fixedSize() }.font(Aq.font(11)); AqTube(parts: [(Aq.fillBlue, a.secs / most)], tall: 8) }
                    }
                    .frame(height: 35)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11).padding(.top, 8).background { AqBox() }.accessibilityElement(children: .combine)
        } foot: { Text("\(Fmt.hours(home.day.total)) in all") }
    }
    private var lately: some View {
        list("Heart, Last 24 Hours") { AqDay(day: home.day).padding(4).background { AqBox() } } foot: { Text("Average \(EraDay.average(home.day)) bpm. \(EraDay.highest(home.day))").lineLimit(1).minimumScaleFactor(0.75) }
    }
    private var downloads: some View {
        list("Downloads") {
            VStack(spacing: 8) {
                Icon(kit: "tidy", "tray.and.arrow.down", size: 48)
                Text(home.old.count == 0 ? "Nothing old in there." : Fmt.gb(home.old.bytes, 1)).font(Aq.font(home.old.count == 0 ? 13 : 18))
                if home.old.count > 0 { Text("\(home.old.count) file\(home.old.count == 1 ? "" : "s") not opened in 90 days").font(Aq.font(11)).foregroundStyle(Aq.ink2).multilineTextAlignment(.center) }
            }
            .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity).background { AqBox() }
        } foot: { Button("Show in Files") { model.active.go(Places.downloads); model.route = .files }.controlSize(.small); Spacer(minLength: 4); Button("Tidy Downloads") { model.route = .tidy }.controlSize(.small) }
    }
    private var recent: some View {
        list("Recent Files") {
            AqStriped(row: 22) {
                VStack(spacing: 0) {
                    ForEach(home.recent) { f in
                        HStack(spacing: 8) { FileIcon(url: f.url, folder: false, size: 14); Text(f.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 6); Text(Clock.short(f.modified)).lineLimit(1).fixedSize() }
                            .font(Aq.font(11)).padding(.horizontal, 7).frame(height: 22).contentShape(Rectangle())
                            .onTapGesture(count: 2) { NSWorkspace.shared.open(f.url) }
                            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { NSWorkspace.shared.open(f.url) }
                            .rightClick {
                                Button("Open") { NSWorkspace.shared.open(f.url) }
                                Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                            }
                    }
                }
            }
        } foot: { Text("Double-click to open").lineLimit(1); Spacer(minLength: 4); Button("Show All") { model.route = .files }.controlSize(.small) }
    }
}

/// The computer, a greeting, and the three things you'd do with all of it.
private struct AqHello: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    @State private var speed = false
    @State private var volume = false
    var body: some View {
        let n = needs.list.count
        HStack(spacing: 16) {
            Icon(kit: "hardware", "laptopcomputer", size: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(Clock.greeting).font(Aq.font(18)).lineLimit(1).accessibilityAddTraits(.isHeader)
                (n == 0 ? Text("Your Mac is running easy. Nothing needs you right now.") : Text(Needs.sentence(n)).font(Aq.font(13, bold: true)) + Text(monitor.bpm < 100 ? " Everything else is running easy." : "")).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            act("Speed Up", "speedup", "gauge.with.dots.needle.33percent") { speed = true }.popover(isPresented: $speed, arrowEdge: .bottom) { SpeedUpPanel { speed = false }.environmentObject(monitor).themedPanel() }
            act("Volume", "volume", "speaker.wave.2") { volume = true }.popover(isPresented: $volume, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).themedPanel() }
            act("Sleep", "sleep", "moon") { QuickAction.sleep() }
        }
    }
    private func act(_ t: String, _ kit: String, _ symbol: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { VStack(spacing: 5) { Icon(kit: kit, symbol, size: 32); Text(t).font(Aq.font(11)) }.frame(width: 62).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
}

private struct AqBigDisplay: View {
    let tight: Bool
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    var body: some View {
        let ink = Aq.inkFor(monitor.bpm)
        AqGlass {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Heart").font(Aq.font(11))
                    HStack(alignment: .firstTextBaseline, spacing: 7) { Text("\(Int(monitor.bpm.rounded()))").font(.custom("LucidaGrande-Bold", fixedSize: 44)); Text("bpm").font(Aq.font(13)) }.fixedSize()
                    Text(Beats.word(monitor.bpm)).font(Aq.font(13, bold: true)).lineLimit(1)
                }
                .foregroundStyle(ink).padding(.leading, 20).frame(width: tight ? 150 : 188, alignment: .leading)
                Aq.glassEdge.opacity(0.5).frame(width: 1)
                PulseLine(bpm: monitor.bpm, color: ink, place: .home).frame(maxWidth: .infinity)
                Aq.glassEdge.opacity(0.5).frame(width: 1)
                VStack(spacing: 4) {
                    ForEach(Readings.heart(monitor, home, heat.celsius)) { r in
                        HStack(spacing: 6) { Text(r.name).lineLimit(1).frame(width: 60, alignment: .leading); AqBlocks(value: r.value); Spacer(minLength: 2); Text(r.id == "storage" ? "\(Int((r.value * 100).rounded()))%" : r.id == "memory" ? "\(Int((r.value * 100).rounded()))%" : r.amount).font(Aq.font(11, bold: true)).lineLimit(1).fixedSize() }.frame(height: 16)
                    }
                }
                .font(Aq.font(11)).foregroundStyle(Aq.ink).padding(.horizontal, 16).frame(width: 212)
            }
            .frame(height: 122)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Heart

struct AqHeart: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @AppStorage("aqua.heart.line") private var picked = "memory"
    @State private var app: String?

    var body: some View {
        let lines = Readings.heart(monitor, home, heat.celsius), now = lines.first { $0.id == picked } ?? lines[0]
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    display.frame(height: 234)
                    if let h = monitor.heart, !Coach.suggestions(h, monitor.snap, apps: monitor.apps).isEmpty { SuggestionsCard(reading: h).padding(.top, 14) }
                    HStack(spacing: 0) {
                        AqHead("What's Driving It").frame(width: column(g.size.width, 0), alignment: .leading)
                        AqHead("What's Behind \(now.name)").frame(width: column(g.size.width, 1), alignment: .leading)
                        AqHead("What You Can Do"); Spacer(minLength: 4)
                        Button("Health History") { model.route = .tool(.history) }.controlSize(.small)
                    }
                    .padding(.top, 16).padding(.bottom, 7)
                    HStack(spacing: 0) {
                        VStack(spacing: 0) { ForEach(lines) { line($0, on: $0.id == now.id, tight: column(g.size.width, 0) < 320) }; Spacer(minLength: 0) }.frame(width: column(g.size.width, 0))
                        Aq.hexed(0xBDBDBD).frame(width: 1)
                        behind(now).frame(width: column(g.size.width, 1) - 1)
                        Aq.hexed(0xBDBDBD).frame(width: 1)
                        ways(now).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(1).frame(height: max(256, g.size.height - 234 - 14 - 41 - 20)).background { AqBox() }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
            }
        }
        .font(Aq.font(13)).foregroundStyle(Color.black).modifier(EraHomeLife())
        .onAppear { SystemMonitor.liveApps = true }.onDisappear { SystemMonitor.liveApps = false }
    }
    private func column(_ w: CGFloat, _ i: Int) -> CGFloat { ((w - 40) * (i == 0 ? 0.318 : 0.347)).rounded() }

    private var display: some View {
        let ink = Aq.inkFor(monitor.bpm), past = monitor.bpmHistory, lo = past.min() ?? 60, hi = past.max() ?? 80, mid = (lo + hi) / 2
        return AqGlass {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    PulseLine(bpm: monitor.bpm, color: ink, place: .heart).frame(height: 180)
                    Aq.glassEdge.opacity(0.5).frame(height: 1)
                    HStack { Text("Last 90 seconds").font(Aq.font(11, bold: true)); Spacer(); Text("\(Int(lo.rounded())) to \(Int(hi.rounded())) bpm").font(Aq.font(11)) }.padding(.horizontal, 12).padding(.top, 5)
                    Trend(values: past, range: min(lo, mid - 5)...max(hi, mid + 5), color: Aq.ink, width: 1.6, tip: false).padding(.horizontal, 2).padding(.vertical, 5)
                }
                Aq.glassEdge.opacity(0.5).frame(width: 1)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Heart").font(Aq.font(13))
                    Text("\(Int(monitor.bpm.rounded()))").font(.custom("LucidaGrande-Bold", fixedSize: 80)).frame(height: 84).fixedSize()
                    Text("bpm").font(Aq.font(13)); Spacer(minLength: 0)
                    Text(Beats.word(monitor.bpm)).font(Aq.font(18, bold: true)).lineLimit(1).minimumScaleFactor(0.7).padding(.bottom, 4)
                    Text("Health \(monitor.heart?.health ?? 100) of 100").font(Aq.font(11))
                    Text(monitor.heart.flatMap { $0.bpm >= 100 ? $0.diagnosis : nil } ?? "Nothing here needs you.").font(Aq.font(11)).multilineTextAlignment(.trailing).lineLimit(2).padding(.top, 2)
                }
                .foregroundStyle(ink).padding(.horizontal, 20).padding(.vertical, 13).frame(width: 208, alignment: .trailing).frame(maxHeight: .infinity)
            }
        }
    }
    /// `tight`: a small window, where the word goes under the amount instead of cutting it.
    private func line(_ r: Reading, on: Bool, tight: Bool) -> some View {
        let icon = EraBehind.icon(r.id), said = r.past.map { ToolWords.title($0) } ?? word(r)
        return Button { picked = r.id; app = nil } label: {
            HStack(spacing: 9) {
                Icon(kit: icon.kit, icon.symbol, size: 24)
                Text(r.name).font(Aq.font(13, bold: true)).lineLimit(1).frame(width: 74, alignment: .leading)
                if tight {
                    VStack(alignment: .leading, spacing: 0) { Text(r.short); if said != r.short { Text(said).font(Aq.font(11)) } }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(r.short).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                    Text(said).font(Aq.font(11)).lineLimit(1).minimumScaleFactor(0.8).frame(width: 78, alignment: .leading)
                }
                AqArrow()
            }
            .padding(.leading, 11).padding(.trailing, 10).frame(height: 36).background(on ? Aq.parent : Color.clear).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(r.name).accessibilityValue(r.spoken).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { picked = r.id }
    }
    private func word(_ r: Reading) -> String {
        switch r.id {
        case "processor": return "Easy"
        case "memory": return "Comfortable"
        case "heat": return r.value < 0.65 ? "Cool" : "Warm"
        case "storage": return "\(Int((r.value * 100).rounded()))% full"
        default: return r.who
        }
    }
    private func shownApps(_ r: Reading) -> [AppUsage] { r.id == "storage" ? [] : Array(EraBehind.apps(monitor, by: r.id).prefix(6)) }

    private func behind(_ r: Reading) -> some View {
        let apps = shownApps(r), now = apps.first { $0.id == app } ?? apps.first
        return VStack(spacing: 0) {
            ForEach(apps) { a in
                let on = a.id == now?.id
                Button { app = a.id } label: {
                    HStack(spacing: 10) { AqApp(app: a, size: 24); Text(a.name).lineLimit(1); Spacer(minLength: 6); Text(r.id == "memory" ? Fmt.gb(a.memory, 1) : "\(Int(a.cpu.rounded()))%").lineLimit(1).fixedSize(); AqArrow(ink: on ? .white : Aq.off) }
                        .foregroundStyle(on ? Color.white : Color.black).padding(.leading, 11).padding(.trailing, 10).frame(height: 36).background(on ? Aq.pick : Color.clear).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
            ForEach(r.id == "storage" ? EraBehind.facts(r, monitor, home) : [], id: \.0) { f in
                HStack { Text(f.0); Spacer(minLength: 8); Text(f.1).lineLimit(1).minimumScaleFactor(0.8) }.padding(.horizontal, 12).frame(height: 36)
            }
            Spacer(minLength: 0)
        }
    }
    @ViewBuilder private func ways(_ r: Reading) -> some View {
        let apps = shownApps(r), icon = EraBehind.icon(r.id), aboutApp = r.id == "memory" || r.id == "processor"
        VStack(spacing: 6) {
            Spacer(minLength: 6)
            if aboutApp, let a = apps.first(where: { $0.id == app }) ?? apps.first {
                AqApp(app: a, size: 56)
                Text(a.name).font(Aq.font(13, bold: true)).lineLimit(1)
                Text("\(Fmt.gb(a.memory, 1)) of memory, \(Int(a.cpu.rounded()))% of the processor").font(Aq.font(11)).lineLimit(1).minimumScaleFactor(0.8)
                AqEtched().padding(.vertical, 5)
                Text(a.canQuit ? "Quitting \(a.name) gives your Mac \(Fmt.gb(a.memory, 1)) back. It will ask you to save anything you haven't saved." : "Your Mac needs this one. There's nothing here to quit.").fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 12) { Button("Show in Apps") { model.route = .apps }; Button("Quit \(a.name)") { EraBehind.quit(a, monitor) }.disabled(!a.canQuit) }.padding(.top, 8)
            } else {
                Icon(kit: icon.kit, icon.symbol, size: 56)
                Text("\(r.name), \(r.short)").font(Aq.font(13, bold: true)).lineLimit(1)
                AqEtched().padding(.vertical, 5)
                Text((r.who.isEmpty ? "" : r.who + ". ") + (r.past == nil ? "Nothing here needs fixing." : "")).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) { ForEach(EraBehind.ways(r.id), id: \.title) { w in Button(w.title) { model.route = w.route } } }.padding(.top, 6)
            }
            Spacer(minLength: 6)
        }
        .padding(.horizontal, 18)
    }
}

// MARK: - Free Up Space

struct AqSpace: View {
    let p: SpaceParts
    @EnvironmentObject var monitor: SystemMonitor
    @State private var open: Set<String> = []
    var body: some View {
        let s = monitor.snap, total = Double(max(s.diskTotal, 1)), used = 1 - Double(s.diskFree) / total, ready = min(Double(p.picked) / total, used)
        GeometryReader { g in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 16) {
                        Icon(kit: "storage", "internaldrive", size: 60)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Macintosh HD").font(Aq.font(18)).accessibilityAddTraits(.isHeader)
                            AqTube(parts: [(Aq.fillBlue, used - ready), (Aq.fillAmber, ready)])
                            HStack(spacing: 5) {
                                Text("\(Fmt.gb(s.diskFree)) free of \(Fmt.gb(s.diskTotal))"); Spacer(minLength: 8)
                                Rectangle().fill(Aq.fillAmber).frame(width: 11, height: 9).overlay(Rectangle().strokeBorder(Aq.hexed(0xA87A22), lineWidth: 1)); Text("Selected: \(Fmt.gb(p.picked, 1))")
                            }
                            .font(Aq.font(11))
                        }
                    }
                    if let r = p.result { r.padding(.top, 14) }
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            Text(p.measuring ? "Looking for what could go" : "What's taking up space").padding(.leading, 8); Spacer()
                            if g.size.width > 860 { Text("What happens").frame(width: 230, alignment: .leading) }
                            Text("Items").frame(width: 60, alignment: .trailing); HStack(spacing: 5) { Text("Size").font(Aq.font(11, bold: true)); AqArrow(way: "down", ink: .black).scaleEffect(0.8) }.frame(width: 96, height: 16, alignment: .trailing).padding(.trailing, 8).background(Aq.blue).overlay(alignment: .leading) { Aq.hexed(0x7FA9D8).frame(width: 1) }.padding(.leading, 14)
                        }
                        .font(Aq.font(11)).frame(height: 17).background(Aq.white).overlay(alignment: .bottom) { Aq.hexed(0xB0B0B0).frame(height: 1) }
                        ForEach(Array(p.list.enumerated()), id: \.element.id) { i, t in
                            VStack(spacing: 0) { row(t, wide: g.size.width > 860); if open.contains(t.id) { parts(t).padding(.bottom, 6) } }.background(i % 2 == 1 ? Aq.stripe : Color.white)
                        }
                        if !p.measuring && p.total == 0 { Note(.empty, icon: "checkmark.circle", "Nothing to clear", text: "This disk is tidy.") }
                    }
                    .padding(1).background { AqBox() }.padding(.top, 20)
                    HStack(spacing: 12) {
                        Text("What you free up goes to the Trash first, so you can undo it. Emptying the Trash is for good.").font(Aq.font(11)).foregroundStyle(Aq.ink2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button("Measure Again") { p.measure() }
                        Button("Deselect All") { for t in p.list where p.on(t) { t.id == "trash" ? p.toggle(t) : p.setAll(t, false) } }.disabled(p.picked == 0)
                        Button(p.working ?? "Free Up \(Fmt.gb(p.picked, 1))…", action: p.ask).buttonStyle(.main).disabled(p.picked == 0 || p.working != nil)
                    }
                    .padding(.top, 20)
                }
                .padding(20)
            }
        }
        .font(Aq.font(13)).foregroundStyle(Color.black)
        .onAppear { if open.isEmpty, Shots.active { open = ["olddl"] } }
    }
    static func icon(_ t: CleanTarget) -> String { t.id == "trash" ? "trash" : t.id == "backups" ? "phone" : t.id == "olddl" || t.id == "bigdl" ? "tidy" : t.id == "caches" ? "apps" : KitNames.of(t.symbol) ?? "folder" }
    private func flip(_ t: CleanTarget) { if open.contains(t.id) { open.remove(t.id) } else if !t.parts.isEmpty { open.insert(t.id) } }
    private func row(_ t: CleanTarget, wide: Bool) -> some View {
        let trash = t.id == "trash"
        return HStack(spacing: 8) {
            Button { flip(t) } label: { AqArrow(way: open.contains(t.id) ? "down" : "right").opacity(t.parts.isEmpty ? 0 : 1).frame(width: 14, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp(open.contains(t.id) ? "Hide what's in it" : "Show what's in it")
            Toggle(t.title, isOn: Binding(get: { p.on(t) }, set: { _ in p.toggle(t) })).toggleStyle(SkinCheck(some: p.some(t))).noLabel()
            Icon(kit: Self.icon(t), t.symbol, size: 32)
            VStack(alignment: .leading, spacing: 1) { Text(ToolWords.title(t.title)).font(Aq.font(13, bold: true)).lineLimit(1); Text(t.detail + ".").font(Aq.font(11)).foregroundStyle(Aq.ink2).lineLimit(wide ? 1 : 2).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 8)
            if wide { Text(trash ? "Emptied for good. Can't be undone." : t.safe ? "Safe. Goes to the Trash." : "Goes to the Trash. Your call.").font(Aq.font(11)).lineLimit(1).frame(width: 230, alignment: .leading) }
            Text("\(t.count)").frame(width: 60, alignment: .trailing)
            Text(t.size == nil ? "…" : Fmt.gb(p.bytes(t), 1)).font(Aq.font(13, bold: true)).lineLimit(1).frame(width: 102, alignment: .trailing)
        }
        .padding(.leading, 8).padding(.trailing, 22).frame(minHeight: 44).contentShape(Rectangle()).onTapGesture { flip(t) }
        .rightClick { Button(trash ? "Empty the Trash…" : "Free Up Just This…") { p.askOne(t) }.disabled((t.size ?? 0) == 0 || (!t.safe && !trash && !Pro.isUnlocked)); Button("Measure Again") { p.measure() } }
    }
    private func parts(_ t: CleanTarget) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(t.parts.prefix(200)) { x in
                HStack(spacing: 7) {
                    if t.id != "trash" { Toggle(x.name, isOn: Binding(get: { p.partOn(t, x) }, set: { _ in p.togglePart(t, x) })).toggleStyle(.skinCheck).noLabel() }
                    FileIcon(url: x.url, size: 14); Text(x.name).lineLimit(1).truncationMode(.middle); Spacer(minLength: 8); Text(Fmt.gb(x.size, 1)).lineLimit(1).fixedSize()
                }
                .font(Aq.font(11)).padding(.leading, 92).padding(.trailing, 22).frame(height: 22).contentShape(Rectangle())
                .rightClick { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([x.url]) } }
            }
            let rest = t.count - min(t.parts.count, 200)
            if rest > 0 { Text("\(rest) more").font(Aq.font(11)).foregroundStyle(Aq.ink2).padding(.leading, 117).frame(maxWidth: .infinity, minHeight: 22, alignment: .leading) }
        }
    }
}

// MARK: - Apps

struct AqApps: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        EraApps { s in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) { Icon(kit: "apps", "square.grid.2x2", size: 32); Text(s.sentence).font(Aq.font(13, bold: true)).lineLimit(2); Spacer(minLength: 8); FilterField(hint: "Search", text: s.filter, search: true).frame(width: 190) }
                GeometryReader { g in
                    let wide = g.size.width > 640
                    VStack(spacing: 0) {
                        HStack(spacing: 12) {
                            Color.clear.frame(width: 16, height: 1); ColumnHeader("Name", sortKey: "name", sort: s.sort)
                            ColumnHeader("Processor", width: 88, sortKey: "cpu", sort: s.sort, defaultAscending: false, right: true); ColumnHeader("Memory", width: 88, sortKey: "memory", sort: s.sort, defaultAscending: false, right: true)
                            if wide { Text("Last Minute").font(Aq.font(11)).frame(width: 90, alignment: .leading) }
                            Color.clear.frame(width: 60, height: 1)
                        }
                        .padding(.horizontal, 9).frame(height: 17).background(Aq.white).overlay(alignment: .bottom) { Aq.hexed(0xB0B0B0).frame(height: 1) }
                        let lines = max(1, Int((g.size.height - 19) / 24))
                        ScrollView {
                            AqStriped24(least: CGFloat(lines) * 24) { LazyVStack(spacing: 0) { ForEach(s.apps) { row($0, s, wide) } } }
                        }
                        .frame(height: CGFloat(lines) * 24)
                    }
                    .padding(1).background { AqBox() }
                }
                HStack(spacing: 12) {
                    Text("Quit asks an app to close the normal way, so you can save first.").font(Aq.font(11)).foregroundStyle(Aq.ink2).lineLimit(2); Spacer(minLength: 8)
                    Button("App Uninstaller…") { model.route = .tool(.uninstaller) }
                    Button("Quit") { if let a = s.now { s.quit(a) } }.disabled(!(s.now?.canQuit ?? false))
                }
            }
            .padding(20)
        }
        .font(Aq.font(13)).foregroundStyle(Color.black)
    }
    private func row(_ a: AppUsage, _ s: EraShelf, _ wide: Bool) -> some View {
        let on = a.id == s.now?.id
        return HStack(spacing: 12) {
            AqApp(app: a, size: 16); Text(a.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(Int(a.cpu.rounded()))%").frame(width: 88, alignment: .trailing); Text(Fmt.gb(a.memory, 1)).lineLimit(1).frame(width: 88, alignment: .trailing)
            if wide { Trend(values: a.history, range: 0...max(20, a.history.max() ?? 0), color: on ? .white : Aq.hexed(0x2B5C9A), width: 1.2, tip: false).frame(width: 90, height: 14) }
            Group { if on { Button("Quit") { s.quit(a) }.controlSize(.small).disabled(!a.canQuit) } else { Color.clear.frame(height: 1) } }.frame(width: 60)
        }
        .font(Aq.font(12)).foregroundStyle(on ? Color.white : Color.black).padding(.horizontal, 9).frame(height: 24).background(on ? Aq.pick : Color.clear).contentShape(Rectangle())
        .onTapGesture { s.pick(a) }.rightClick { EraAppMenu(app: a) { s.quit(a) } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityAction { s.pick(a) }
    }
}
/// The same stripes behind a list that scrolls.
private struct AqStriped24<Content: View>: View {
    let least: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        content.frame(maxWidth: .infinity, minHeight: least, alignment: .top).background {
            Canvas { g, s in
                var p = Path()
                for y in stride(from: CGFloat(24), to: s.height, by: 48) { p.addRect(CGRect(x: 0, y: y, width: s.width, height: 24)) }
                g.fill(p, with: .color(Aq.stripe))
            }
        }
    }
}

// MARK: - Tools

struct AqTools: View {
    @State private var query = ""
    var body: some View {
        let groups = ToolGroup.matching(query)
        GeometryReader { g in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { i, x in
                        VStack(alignment: .leading, spacing: 10) {
                            AqHead(ToolWords.title(x.title)).padding(.leading, 20)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: g.size.width > 1000 ? 8 : 6), alignment: .leading, spacing: 12) {
                                ForEach(x.items) { t in
                                    EraTool(item: t) { _ in
                                        VStack(spacing: 5) { Icon(kit: t.icon, t.symbol, size: 48); Text(t.title).font(Aq.font(11)).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true) }.padding(.horizontal, 4).frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                        .padding(.top, 13).padding(.bottom, 14).frame(maxWidth: .infinity, alignment: .topLeading)
                        .background { if i % 2 == 0 { Color.white } }.overlay(alignment: .bottom) { Aq.hexed(0xC2C2C2).frame(height: 1) }
                    }
                    if groups.isEmpty { Note(.empty, icon: "wrench.and.screwdriver", "No tool by that name", text: "Try what you want done: rename, space, internet.") }
                }
                .overlay(alignment: .topTrailing) { FilterField(hint: "Find a tool", text: $query, search: true).frame(width: 170).padding(.top, 9).padding(.trailing, 20) }
            }
        }
        .foregroundStyle(Color.black)
    }
}
/// The era's capitals. The names stay the same.
enum ToolWords {
    private static let small: Set<String> = ["a", "an", "the", "and", "or", "of", "to", "in", "on", "for", "with", "by", "at"]
    static func title(_ t: String) -> String {
        guard !t.contains(".") else { return t }
        return t.split(separator: " ").enumerated().map { i, w -> String in (i > 0 && small.contains(String(w))) || w == "bpm" || w.dropFirst().contains(where: \.isUppercase) ? String(w) : w.prefix(1).uppercased() + String(w.dropFirst()) }.joined(separator: " ")
    }
}

// MARK: - Files

struct AqFiles: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var phones = PhoneFiles.shared
    @AppStorage("inspector") private var info = true
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 0) {
                LocationsSidebar().frame(width: 180)
                Aq.hexed(0x9A9A9A).frame(width: 1)
                if let id = phones.showing { PhonePane(id: id).id(id) }
                else {
                    AqFolder(pane: model.active).frame(maxWidth: .infinity)
                    if info && g.size.width >= 980 {
                        InspectorSlot(pane: model.active).frame(width: 264).background { AqStripes() }
                            .overlay(alignment: .leading) { HStack(spacing: 0) { Aq.hexed(0x8A8A8A).frame(width: 1); LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 9) }.allowsHitTesting(false) }
                    }
                }
            }
        }
        .quickLookPreview($model.peek).onAppear { Permissions.shared.askWhenNeeded(.files) }
    }
}
private struct AqFolder: View {
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    @AppStorage("inspector") private var info = true
    @AppStorage("viewMode") private var mode = "list"
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                joined([("left", "Back (⌘[)", !model.canGoBack, { model.goBack() }), ("right", "Forward (⌘])", !model.canGoForward, { model.goForward() }), ("up", "Enclosing folder (⌘↑)", false, { pane.goUp() })])
                EraFileViews().frame(width: 62)
                Menu { EraFileMenu(pane: pane) } label: { HStack(spacing: 5) { Image(systemName: "gearshape.fill").font(.system(size: 12)); AqArrow(way: "down", ink: .black).scaleEffect(0.7) }.foregroundStyle(Aq.hexed(0x333333)).frame(width: 44, height: 21).background { AqGel(r: 5) }.contentShape(Rectangle()) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().iconHelp("Sort, group, and more")
                flat("rectangle.split.2x1", model.panes.count > 1, "Two folders side by side (⌘D)") { model.toggleSplit() }
                flat("folder.badge.plus", false, "New Folder (⇧⌘N)") { model.newFolder() }
                Spacer(minLength: 4)
                FilterField(hint: "Filter", text: $pane.filterText, search: true).frame(minWidth: 90, maxWidth: 150)
                Button { info.toggle() } label: { Text("Preview").font(Aq.font(11)).foregroundStyle(info ? Color.white : Color.black).padding(.horizontal, 10).frame(height: 21).background { AqGel(fill: info ? Self.sunk : Aq.white, edge: Aq.edgeWhite, r: 5) }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Preview, and “Can I delete this?” (⌥⌘I)")
            }
            .padding(.horizontal, 10).frame(height: 38).background { AqStripes() }
            Aq.hexed(0xB4B4B4).frame(height: 1)
            Group { if mode == "list" && model.panes.count == 1 && !pane.isFiltered { EraWhole(top: 33, row: Skins.current.metrics.fileRow.d) { EraPanes() } } else { EraPanes() } }.background(Color.white)
            Aq.hexed(0xC4C4C4).frame(height: 1)
            HStack(spacing: 5) {
                ForEach(pane.crumbs, id: \.self) { u in
                    if u.path != "/" { AqArrow().scaleEffect(0.7) }
                    Button { pane.go(u) } label: { HStack(spacing: 4) { Icon(kit: u.path == "/" ? "storage" : "folder", "folder", size: 14); Text(u.path == "/" ? "Macintosh HD" : Places.name(u)).lineLimit(1) } }.buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .font(Aq.font(11)).padding(.horizontal, 10).frame(height: 21).background(Color.white).clipped()
        }
        .foregroundStyle(Color.black).background { EraFileKeys(pane: pane) }.environment(\.narrow, false)
    }
    static let sunk = LinearGradient(colors: [Aq.hexed(0x6E6E6E), Aq.hexed(0x8C8C8C), Aq.hexed(0x9A9A9A)], startPoint: .top, endPoint: .bottom)
    private func flat(_ symbol: String, _ on: Bool, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(on ? Color.white : Aq.hexed(0x333333)).frame(width: 30, height: 21).background { AqGel(fill: on ? Self.sunk : Aq.white, r: 5) }.contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp(help)
    }
    private func joined(_ keys: [(String, String, Bool, () -> Void)]) -> some View {
        HStack(spacing: 0) {
            ForEach(keys.indices, id: \.self) { i in
                Button(action: keys[i].3) { AqArrow(way: keys[i].0, ink: Aq.hexed(0x333333).opacity(keys[i].2 ? 0.35 : 1)).frame(width: 27, height: 21).overlay(alignment: .leading) { if i > 0 { Aq.hexed(0xA9A9A9).frame(width: 1) } }.contentShape(Rectangle()) }.buttonStyle(.plain).disabled(keys[i].2).iconHelp(keys[i].1)
            }
        }
        .background { AqGel(r: 5) }
    }
}
