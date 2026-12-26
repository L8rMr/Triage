import SwiftUI
import AppKit

// MARK: - Home

struct PhosHome: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var deck = PhosDeck.shared
    @State private var detail: VitalID?

    var body: some View {
        GeometryReader { g in
            let rows = Int(g.size.height / Phos.ch), small = deck.small, cols = Int(g.size.width / Phos.cw)
            let need = max(1, min(needs.list.count, rows > 20 ? 2 : 1))
            VStack(alignment: .leading, spacing: 0) {
                top(small)
                if deck.news {
                    PhosBox(title: "Good to know", lit: true, foot: 14) { ScrollView { HomeNotices() }.frame(maxWidth: .infinity, maxHeight: .infinity) }
                } else if small {
                    if deck.turn == 0 { waiting(1, cols); computer.padding(.top, rows > 14 ? 6 : 0) } else { more(rows - 1, small: true, cols) }
                } else {
                    waiting(need, cols)
                    trio
                    more(rows - 10 - need, small: false, cols)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .font(Phos.font())
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { home.load(); heat.start() }
        .onDisappear { heat.stop() }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); if !Task.isCancelled, !Shots.active { home.load() } } }
    }

    // MARK: The headline, and three things to do

    private func top(_ small: Bool) -> some View {
        let n = needs.list.count, calm = n == 0
        let one = Phos.t(calm ? "Nothing needs you right now." : Needs.sentence(n), small ? Phos.normal : Phos.bold)
        let two = Phos.t((calm ? "\(Clock.computer) is doing well." : "The rest is doing well.") + " On for \(Clock.upFor).", Phos.half)
        return PhosHeadline(text: small ? Clock.greeting + "." : Clock.greeting, one: one, two: two, small: small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if store.shown("home.actions") {
                    HStack(spacing: Phos.cw * (small ? 1 : 2)) {
                        PhosCommand(key: "S", label: "Speed Up") { deck.speed = true }
                            .popover(isPresented: $deck.speed, arrowEdge: .bottom) { SpeedUpPanel { deck.speed = false }.environmentObject(monitor).themedPanel() }
                        PhosCommand(key: "V", label: "Volume") { deck.volume = true }
                            .popover(isPresented: $deck.volume, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 380).background(Theme.panel).environment(\.onRaised, true).themedPanel() }
                        PhosCommand(key: "Z", label: "Sleep") { QuickAction.sleep() }
                    }
                    .background(Phos.glass)
                }
            }
    }

    // MARK: What needs you

    private func waiting(_ most: Int, _ cols: Int) -> some View {
        let list = needs.list, shown = Array(list.prefix(most)), news = HomeNotices.any
        let count: Text? = list.count > most ? Phos.t("\(list.count)", Phos.bold) + Phos.t(" in Alerts", Phos.normal) : news ? Phos.t("Good to know", Phos.normal) : nil
        return PhosBox(title: "Needs you now", right: count, pad: 4) {
            VStack(alignment: .leading, spacing: 0) {
                if shown.isEmpty {
                    if news { PhosPress { deck.news = true } look: { lit in line("", "Triage has a few things to tell you about itself", "", "Read", lit: lit, cols) } }
                    else { (Phos.t("Nothing right now. ", Phos.normal) + Phos.t("When something does, it waits here.", Phos.half)).phosRow().padding(.horizontal, 16) }
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, n in
                    PhosPress { needs.act(n, model, monitor) } look: { _ in line(i == 0 ? "1" : "", n.title, CraftWords.first(n.text), n.button.isEmpty ? "Look" : n.button, lit: i == 0, cols) }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if news && !shown.isEmpty { Color.clear.frame(width: Phos.cw * 14, height: Phos.ch).contentShape(Rectangle()).onTapGesture { deck.news = true } }
        }
    }
    /// The row that's lit is the one Return opens.
    private func line(_ key: String, _ title: String, _ text: String, _ button: String, lit: Bool, _ cols: Int) -> some View {
        let ink: Color = lit ? Phos.onLit : Phos.normal, end = key.isEmpty ? "[\(button)]" : "[RETURN \(button)]"
        let room = cols - 8 - title.count - end.count - 4
        return HStack(spacing: 0) {
            Text(key).foregroundStyle(ink).frame(width: Phos.cw * 3, alignment: .leading)
            Text(title).foregroundStyle(ink).layoutPriority(1)
            if text.count <= room { Text(text).foregroundStyle(lit ? Phos.onLit : Phos.half).fixedSize().padding(.leading, Phos.cw * 4) }
            Spacer(minLength: Phos.cw)
            Text(end).foregroundStyle(ink).fixedSize()
        }
        .phosRow().padding(.horizontal, 16).background(lit ? Phos.lit : .clear)
    }

    // MARK: Three boxes: heart, storage, and memory

    private var trio: some View {
        let s = monitor.snap, disk = Double(max(s.diskTotal, 1)), used = 1 - Double(s.diskFree) / disk
        let top = Array(monitor.apps.filter { !$0.isSystem }.sorted { $0.memory > $1.memory }.prefix(2))
        return HStack(alignment: .top, spacing: 8) {
            press(.heart) { lit in
                PhosBox(key: "2", title: "Heart", right: Phos.t("\(Int(monitor.bpm.rounded()))", Phos.bold) + Phos.t(" bpm, \(Beats.word(monitor.bpm))", Phos.normal), lit: lit) { vitals }
            }
            press(.clean) { lit in
                PhosBox(key: "3", title: "Storage", lit: lit) {
                    VStack(alignment: .leading, spacing: 0) {
                        amounts(Fmt.gb(s.diskFree), " free of " + Fmt.gb(s.diskTotal), "\(Int((used * 100).rounded()))% used")
                        PhosBar(value: used).phosRow()
                        fact("Free Up Space has found", home.freeable.map { Fmt.gb($0, 1) } ?? "...")
                        if let b = home.biggest { fact("Biggest: " + b.name.lowercasedFirst, Fmt.gb(b.bytes, 1)) } else { fact("Nothing big stands out", "") }
                    }
                }
            }
            press(.apps) { lit in
                PhosBox(key: "4", title: "Memory", lit: lit) {
                    VStack(alignment: .leading, spacing: 0) {
                        amounts(Fmt.gb(s.memUsed), " used of " + Fmt.gb(s.memTotal), "\(Int((s.memFraction * 100).rounded()))% used")
                        PhosBar(value: s.memFraction).phosRow()
                        ForEach(Array(top.enumerated()), id: \.element.id) { i, a in fact((i == 0 ? "Using the most: " : "Then: ") + a.name, Fmt.gb(a.memory, 1)) }
                    }
                }
            }
        }
    }
    private func press<L: View>(_ r: Route, @ViewBuilder _ look: @escaping (Bool) -> L) -> some View { PhosBoxButton(run: { model.route = r }, look: look) }

    private var vitals: some View {
        let list = [Readings.processor(monitor), Readings.heat(monitor, heat.celsius), Readings.battery(monitor)].compactMap { $0 }
        let health = monitor.heart?.health ?? 100
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(list) { r in PhosLevel(name: r.name, value: r.value, text: r.amount, hot: r.past != nil) }
            PhosLevel(name: "Health", value: Double(health) / 100, text: "\(health) of 100")
        }
    }
    private func amounts(_ a: String, _ b: String, _ c: String) -> some View {
        HStack(spacing: Phos.cw) { (Phos.t(a, Phos.bold) + Phos.t(b, Phos.normal)).layoutPriority(1); Spacer(minLength: 0); Phos.t(c, Phos.half) }.minimumScaleFactor(0.6).phosRow()
    }
    private func fact(_ a: String, _ b: String) -> some View {
        HStack(spacing: Phos.cw) { Phos.t(a, Phos.half).minimumScaleFactor(0.6); Spacer(minLength: 0); Phos.t(b, Phos.bold).fixedSize() }.phosRow()
    }

    /// The same three in one box, where there's less room.
    private var computer: some View {
        let s = monitor.snap, used = 1 - Double(s.diskFree) / Double(max(s.diskTotal, 1))
        let quick = [Readings.processor(monitor), Readings.heat(monitor, heat.celsius), Readings.battery(monitor)].compactMap { $0 }
        return PhosBox(title: "Your computer") {
            VStack(alignment: .leading, spacing: 0) {
                wide("2", "Heart", nil, Beats.line(monitor.bpm)) { model.route = .heart }
                ForEach(quick) { r in wide("", r.name, r.value, r.amount + (r.id == "battery" ? ", " + r.who.lowercasedFirst : "")) { detail = Readings.detail(r.id) } }
                wide("3", "Storage", used, Fmt.gb(s.diskFree) + " free of " + Fmt.gb(s.diskTotal)) { model.route = .clean }
                wide("4", "Memory", s.memFraction, Fmt.gb(s.memUsed) + " used of " + Fmt.gb(s.memTotal)) { model.route = .apps }
                HStack {
                    PhosCommand(key: "PgDn", label: "Screen time, last 24 hours, Downloads, and recent files", brackets: false) { deck.turn = 1 }
                    Spacer(minLength: 0)
                    Phos.t("Page 1 of 2", Phos.half)
                }
                .phosRow()
            }
        }
    }
    private func wide(_ key: String, _ name: String, _ value: Double?, _ text: String, _ run: @escaping () -> Void) -> some View {
        PhosPress(run) { lit in
            HStack(spacing: 0) {
                Phos.t(key, lit ? Phos.onLit : Phos.bold).frame(width: Phos.cw * 3, alignment: .leading)
                Phos.t(name, lit ? Phos.onLit : key.isEmpty ? Phos.half : Phos.normal).frame(width: Phos.cw * 12, alignment: .leading)
                if let value { PhosBar(value: value, ink: lit ? Phos.glass : Phos.normal) } else { Spacer(minLength: 0) }
                Phos.t(text, lit ? Phos.onLit : Phos.bold).fixedSize().frame(minWidth: Phos.cw * 25, alignment: .trailing)
            }
            .phosRow()
        }
    }

    // MARK: Four boxes: screen time, the heart's day, downloads, and recent files

    @ViewBuilder private func more(_ rows: Int, small: Bool, _ cols: Int) -> some View {
        let day = store.shown("home.day"), old = store.shown("home.downloads"), recent = store.shown("home.recent")
        if small {
            let per = max(2, (rows - 1) / 2 - 2)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) { if day { screenTime(per, tight: true); hours(per, tight: true) } }
                HStack(alignment: .top, spacing: 8) { if old { downloads(per, tight: true) }; if recent { files(per, tight: true) } }
                PhosCommand(key: "PgUp", label: "Back to your computer", brackets: false) { deck.turn = 0 }.padding(.leading, 20)
            }
        } else {
            let per = max(3, rows - 2), tight = rows < 8
            // with all four there, each is as wide as its words need
            let all = day && old && recent, w = CGFloat(cols) * Phos.cw - 24
            HStack(alignment: .top, spacing: 8) {
                if day { screenTime(per, tight: tight).frame(width: all ? (w * 0.235).rounded() : nil); hours(per, tight: false).frame(width: all ? (w * 0.235).rounded() : nil) }
                if old { downloads(per, tight: tight).frame(width: all ? (w * 0.255).rounded() : nil) }
                if recent { files(per, tight: tight) }
            }
        }
    }

    private func screenTime(_ rows: Int, tight: Bool) -> some View {
        let d = home.day, most = max(d.top.first?.secs ?? 1, 1), room = rows - (tight ? 1 : 2)
        return press(.tool(.history)) { lit in
            PhosBox(key: "5", title: "Screen time", lit: lit) {
                VStack(alignment: .leading, spacing: 0) {
                    (Phos.t(d.total >= 60 ? Fmt.hours(d.total) : "0m", Phos.bold) + Phos.t(" in 24 hours", Phos.normal)).phosRow()
                    if !tight { Color.clear.frame(height: Phos.ch) }
                    ForEach(d.top.prefix(max(room, 0))) { a in
                        HStack(spacing: Phos.cw) {
                            Phos.t(a.name, Phos.normal).minimumScaleFactor(0.6).frame(width: Phos.cw * 7, alignment: .leading)
                            PhosBar(value: a.secs / most)
                            Phos.t(Fmt.hours(a.secs), Phos.bold).frame(width: Phos.cw * 6, alignment: .trailing)
                        }
                        .phosRow()
                    }
                }
                .frame(height: CGFloat(rows) * Phos.ch, alignment: .topLeading)
            }
        }
    }
    private func hours(_ rows: Int, tight: Bool) -> some View {
        let d = home.day, at = d.peakAt?.formatted(date: .omitted, time: .shortened) ?? ""
        return press(.tool(.history)) { lit in
            PhosBox(key: "6", title: "Heart, last 24 hours", lit: lit) {
                VStack(alignment: .leading, spacing: 0) {
                    if d.beats.count > 2 {
                        if !tight { (Phos.t("\(Int(d.average.rounded()))", Phos.bold) + Phos.t(" average", Phos.normal)).phosRow() }
                        (Phos.t("\(Int(d.peak.rounded()))", Phos.bold) + Phos.t(" highest, " + at, Phos.normal)).minimumScaleFactor(0.6).phosRow()
                        PhosHours(day: d, marks: 2).frame(maxHeight: .infinity)
                    } else { Phos.t("It fills in as the day goes by.", Phos.half).minimumScaleFactor(0.6).phosRow() }
                }
                .frame(height: CGFloat(rows) * Phos.ch, alignment: .topLeading)
            }
        }
    }
    private func downloads(_ rows: Int, tight: Bool) -> some View {
        let o = home.old
        return press(.tidy) { lit in
            PhosBox(key: "7", title: "Downloads", lit: lit) {
                VStack(alignment: .leading, spacing: 0) {
                    if o.count == 0 { Phos.t("Nothing old in there", Phos.normal).phosRow() } else {
                        (Phos.t(Fmt.gb(o.bytes, 1), Phos.bold) + Phos.t(" you haven't opened", Phos.normal)).minimumScaleFactor(0.6).phosRow()
                        Phos.t("in 90 days, in \(o.count) file\(o.count == 1 ? "" : "s")", Phos.normal).minimumScaleFactor(0.6).phosRow()
                    }
                    if !tight { Color.clear.frame(height: Phos.ch) }
                    Phos.t("Tidy Downloads sorts", Phos.half).minimumScaleFactor(0.6).phosRow()
                    Phos.t("them into folders.", Phos.half).minimumScaleFactor(0.6).phosRow()
                }
                .frame(height: CGFloat(rows) * Phos.ch, alignment: .topLeading)
            }
        }
    }
    private func files(_ rows: Int, tight: Bool) -> some View {
        PhosBox(key: "8", title: "Recent files") {
            VStack(alignment: .leading, spacing: 0) {
                if home.recent.isEmpty { Phos.t("Files you change show up here.", Phos.half).minimumScaleFactor(0.6).phosRow() }
                ForEach(home.recent.prefix(rows)) { f in
                    PhosPress { NSWorkspace.shared.open(f.url) } look: { lit in
                        HStack(spacing: Phos.cw) {
                            Phos.t(f.name, lit ? Phos.onLit : Phos.normal).truncationMode(.middle).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            Phos.t(Clock.short(f.modified), lit ? Phos.onLit : Phos.half).fixedSize()
                        }
                        .phosRow()
                    }
                    .contextMenu {
                        Button("Open") { NSWorkspace.shared.open(f.url) }
                        Button("Show in Files") { model.active.go(f.url.deletingLastPathComponent()); model.active.selection = [f.url]; model.route = .files }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: CGFloat(rows) * Phos.ch, alignment: .topLeading)
        }
    }
}

/// A whole box that opens something: its line lights under the pointer.
private struct PhosBoxButton<L: View>: View {
    let run: () -> Void
    let look: (Bool) -> L
    @State private var hover = false
    init(run: @escaping () -> Void, look: @escaping (Bool) -> L) { self.run = run; self.look = look }
    var body: some View { Button(action: run) { look(hover).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 } }
}

/// A name, its bar, and its value at the right.
private struct PhosLevel: View {
    let name: String, value: Double, text: String
    var hot = false
    var body: some View {
        HStack(spacing: Phos.cw) {
            Phos.t(name, Phos.normal).frame(width: Phos.cw * 10, alignment: .leading)
            PhosBar(value: value, ink: hot ? Phos.bold : Phos.normal)
            Phos.t(text, Phos.bold).frame(width: Phos.cw * 9, alignment: .trailing)
        }
        .phosRow()
    }
}

/// One column an hour, in steps of two. The highest and the latest are bright.
struct PhosHours: View {
    let day: HomeModel.Day
    var marks = 4
    static func bins(_ d: HomeModel.Day) -> [Double] {
        var o = [Double](repeating: 0, count: 24)
        let span = max(d.to.timeIntervalSince(d.from), 1)
        for b in d.beats { let i = min(max(Int(b.t.timeIntervalSince(d.from) / span * 24), 0), 23); o[i] = max(o[i], b.bpm) }
        return o
    }
    var body: some View {
        let list = Self.bins(day), top = max(list.max() ?? 0, 90), peak = list.firstIndex(of: list.max() ?? 0) ?? 0
        Canvas { ctx, size in
            let step = max((size.width / 24).rounded(.down), 4), base = size.height - Phos.ch, low = 44.0
            for (i, v) in list.enumerated() where v > 0 {
                let part = CGFloat((v - low) / (top - low)), h = max(2, (part * (base - 2) / 2).rounded() * 2)
                ctx.fill(Path(CGRect(x: CGFloat(i) * step, y: base - h, width: step - 2, height: h)), with: .color(i == peak || i == 23 ? Phos.bold : Phos.normal))
            }
            func say(_ s: String, _ x: CGFloat, _ a: UnitPoint) { ctx.draw(Phos.t(s, Phos.half).font(Phos.font()), at: CGPoint(x: x, y: base + Phos.ch / 2 + 1), anchor: a) }
            say("now", step * 24 - 2, .trailing)
            var t = Calendar.current.startOfDay(for: day.from), last = -1000.0
            let span = day.to.timeIntervalSince(day.from)
            while t < day.to {
                let h = Calendar.current.component(.hour, from: t), x = t.timeIntervalSince(day.from) / span * Double(step) * 24
                let word = h == 0 ? "midnight" : h == 12 ? "noon" : t.formatted(.dateTime.hour()), half = Double(word.count) * Double(Phos.cw) / 2
                if x - half > last + 8, x - half >= 0, x + half < Double(step) * 24 - 34 { say(word, CGFloat(x), .center); last = x + half }
                t = t.addingTimeInterval(marks > 2 ? 6 * 3600 : 12 * 3600)
            }
        }
        .accessibilityLabel(day.line)
    }
}

// MARK: - Heart

struct PhosHeart: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var home = HomeModel.shared
    @ObservedObject private var heat = HeatProbe.shared
    @ObservedObject private var deck = PhosDeck.shared
    @State private var detail: VitalID?

    private var sentence: String {
        guard let h = monitor.heart, let d = h.driver, h.bpm >= 100 || d.stress >= 0.65 else { return "Nothing is working too hard." }
        return h.diagnosis
    }

    var body: some View {
        let one = Phos.t(deck.small ? sentence : "One heartbeat for the whole computer. " + sentence, Phos.normal).minimumScaleFactor(0.6)
        let two = Phos.t("Health \(monitor.heart?.health ?? 100) of 100. On for \(Clock.upFor).", Phos.half)
        GeometryReader { g in
            let rows = Int(g.size.height / Phos.ch) - (deck.small ? 1 : 2)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: Phos.cw * 4) {
                    PhosHeadline(text: "\(Beats.word(monitor.bpm)), \(Int(monitor.bpm.rounded())) bpm", small: deck.small).fixedSize()
                    VStack(alignment: .leading, spacing: 0) { one.phosRow(); if !deck.small { two.phosRow() } }
                }
                HStack(alignment: .top, spacing: 8) {
                    driving(rows - 2)
                    VStack(spacing: 0) {
                        busiest(deck.small ? 3 : 5)
                        lately.frame(maxHeight: .infinity)
                    }
                }
                .frame(height: CGFloat(rows) * Phos.ch, alignment: .top)
            }
        }
        .font(Phos.font())
        .vitalDetail($detail, monitor: monitor, model: model)
        .onAppear { SystemMonitor.liveApps = true; heat.start(); home.load() }
        .onDisappear { SystemMonitor.liveApps = false; heat.stop() }
        .onChange(of: deck.reading) { _, id in if let id { detail = Readings.detail(id); deck.reading = nil } }
    }

    private func driving(_ rows: Int) -> some View {
        let list = Array(Readings.heart(monitor, home, heat.celsius).enumerated())
        return PhosBox(title: "What's driving it") {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: rows >= 15 ? Phos.ch : 0) {
                    ForEach(list, id: \.element.id) { i, r in
                        PhosPress { detail = Readings.detail(r.id) } look: { lit in
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: Phos.cw) {
                                    Phos.t("\(i + 1)", lit ? Phos.onLit : Phos.bold)
                                    Phos.t(r.name, lit ? Phos.onLit : Phos.normal).frame(width: Phos.cw * 10, alignment: .leading)
                                    PhosBar(value: r.value, ink: lit ? Phos.glass : r.past == nil ? Phos.normal : Phos.bold, mark: r.mark)
                                    Phos.t(r.id == "storage" ? "\(Int((r.value * 100).rounded()))% full" : r.amount, lit ? Phos.onLit : Phos.bold).frame(width: Phos.cw * 9, alignment: .trailing)
                                }
                                .phosRow()
                                Phos.t(r.id == "storage" ? r.amount + " " + r.rest : (r.past.map { "! " + $0 + ". " } ?? "") + r.who, lit ? Phos.onLit : Phos.half).minimumScaleFactor(0.6).phosRow().padding(.leading, Phos.cw * 13)
                            }
                        }
                        .help(r.spoken)
                    }
                    if let h = monitor.heart { SuggestionsCard(reading: h).padding(.top, 8) }
                }
            }
            .frame(height: CGFloat(max(rows, 4)) * Phos.ch)
        }
    }

    private func busiest(_ count: Int) -> some View {
        let apps = Array(monitor.apps.filter(\.canQuit).sorted { $0.memory > $1.memory }.prefix(count))
        return PhosBox(title: "Busiest apps", right: Phos.t("F5", Phos.bold) + Phos.t(" See all", Phos.normal)) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Phos.cw) {
                    Phos.t("App", Phos.half).frame(maxWidth: .infinity, alignment: .leading)
                    Phos.t("Processor", Phos.half).frame(width: Phos.cw * 9, alignment: .trailing)
                    if !deck.small { Phos.t("Last minute", Phos.half).frame(width: 110, alignment: .leading).padding(.leading, Phos.cw) }
                    Phos.t("Memory", Phos.bold).frame(width: Phos.cw * 8, alignment: .trailing)
                    Color.clear.frame(width: Phos.cw * 7, height: 1)
                }
                .phosRow()
                ForEach(apps) { a in PhosAppRow(app: a, trend: !deck.small, wide: 110) }
            }
        }
        .overlay(alignment: .topTrailing) { Button { model.route = .apps } label: { Color.clear.frame(width: Phos.cw * 12, height: Phos.ch).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("See all apps") }
    }

    private var lately: some View {
        let d = home.day, at = d.peakAt?.formatted(date: .omitted, time: .shortened) ?? ""
        return PhosBox(title: "Heart, last 24 hours", right: d.beats.count > 2 ? Phos.t("highest ", Phos.normal) + Phos.t("\(Int(d.peak.rounded()))", Phos.bold) + Phos.t(" at " + at, Phos.normal) : nil, foot: 14) {
            VStack(alignment: .leading, spacing: 4) {
                PhosHours(day: d).frame(maxWidth: .infinity, maxHeight: .infinity)
                if !deck.small { (Phos.t("\(Int(d.average.rounded()))", Phos.bold) + Phos.t(" bpm on average.", Phos.normal)).phosRow() }
            }
        }
    }
}

/// An app, how hard it's working, and a way to quit it.
private struct PhosAppRow: View {
    let app: AppUsage
    var trend = true
    var wide: CGFloat = 170
    var open: (() -> Void)? = nil
    @EnvironmentObject var monitor: SystemMonitor
    @State private var hover = false
    @State private var asking = false
    var body: some View {
        let ink: Color = hover ? Phos.onLit : Phos.normal
        HStack(spacing: Phos.cw) {
            Phos.t(app.name, ink).frame(maxWidth: .infinity, alignment: .leading)
            Phos.t(Fmt.pct(app.cpu), ink).frame(width: Phos.cw * 9, alignment: .trailing)
            if trend { PhosTrend(values: app.history, ink: hover ? Phos.glass : Phos.normal).frame(width: wide, height: 16).padding(.leading, Phos.cw) }
            Phos.t(Fmt.gb(app.memory, 1), hover ? Phos.onLit : Phos.bold).frame(width: Phos.cw * 8, alignment: .trailing)
            Group {
                if app.canQuit { Button { quit() } label: { Text("[Quit]").foregroundStyle(hover ? Phos.onLit : Phos.half) }.buttonStyle(.plain).accessibilityLabel("Quit \(app.name)") } else { Color.clear }
            }
            .frame(width: Phos.cw * 7, alignment: .trailing)
        }
        .phosRow().padding(.horizontal, 16).background(hover ? Phos.lit : .clear).padding(.horizontal, -16).contentShape(Rectangle())
        .onTapGesture { open?() }.onHover { hover = $0 }
        .contextMenu {
            if let p = app.bundlePath {
                Button("Bring to Front") { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == p }?.activate() }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: p)]) }
            }
            if app.canQuit { Button("Quit \(app.name)") { quit() } }
        }
        .question($asking) {
            Question(title: "Quit \(app.name)?", text: "It isn't an app with windows, so it can't ask you to save first. Work in it may be lost.", answers: [.init(label: "Quit") { monitor.quit(app) }])
        }
    }
    /// An app closes the normal way and asks you to save by itself. A bare process can't, so that one gets a question.
    private func quit() { if app.bundlePath == nil { asking = true } else { monitor.quit(app); UndoCenter.shared.show("Asked \(app.name) to quit") } }
}

/// The last minute in columns, from 0 to 20%, or higher for a busier app.
private struct PhosTrend: View {
    let values: [Double], ink: Color
    var body: some View {
        Canvas { ctx, size in
            let n = max(Int(size.width / 10), 1), most = max(20, values.max() ?? 0), per = max(values.count / n, 1)
            for i in 0..<n {
                let from = values.count - (n - i) * per
                let v = from >= 0 ? values[from..<min(from + per, values.count)].reduce(0, +) / Double(per) : 0
                let h = max(2, (CGFloat(v / most) * size.height / 2).rounded() * 2)
                ctx.fill(Path(CGRect(x: CGFloat(i) * 10, y: size.height - h, width: 8, height: h)), with: .color(ink))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Apps

struct PhosApps: View {
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var model: AppModel
    @ObservedObject private var deck = PhosDeck.shared
    @State private var sort = ColumnSort(key: "memory", ascending: false)
    @State private var filter = ""
    @State private var opened: Set<String> = []

    private var list: [AppUsage] {
        let l = monitor.apps.filter { a in filter.isEmpty || TextFilter.matches(a.name, filter) || a.processes.contains { TextFilter.matches($0.name, filter) } }
        let s: [AppUsage]
        switch sort.key {
        case "name": s = l.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case "cpu": s = l.sorted { $0.cpu == $1.cpu ? $0.memory < $1.memory : $0.cpu < $1.cpu }
        default: s = l.sorted { $0.memory < $1.memory }
        }
        return sort.ascending ? s : s.reversed()
    }
    private var sentence: String {
        guard let top = monitor.apps.filter({ !$0.isSystem }).max(by: { $0.cpu < $1.cpu }), top.cpu >= 2 else { return "Every app is taking it easy." }
        return monitor.snap.cpu > 80 || monitor.snap.memFraction > 0.9 ? "\(top.name) is working the Mac hard." : "\(top.name) is the busiest, and that's fine."
    }

    var body: some View {
        let shown = list, s = monitor.snap, open = monitor.apps.filter { !$0.isSystem }.count
        VStack(alignment: .leading, spacing: 0) {
            PhosHeadline(text: "\(open) app\(open == 1 ? " is" : "s are") open", one: Phos.t(sentence, Phos.normal), two: Phos.t("\(Fmt.gb(s.memUsed)) of \(Fmt.gb(s.memTotal)) in use. Quit asks an app to close the normal way.", Phos.half), small: deck.small)
            PhosBox(title: "What's running", right: Phos.t("\(shown.count) in all", Phos.half), lit: true, foot: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Phos.cw) {
                        head("App", "name", true).frame(maxWidth: .infinity, alignment: .leading)
                        head("Processor", "cpu", false).fixedSize().frame(width: Phos.cw * 9, alignment: .trailing)
                        if !deck.small { Phos.t("Last 90 seconds", Phos.half).frame(width: 170, alignment: .leading).padding(.leading, Phos.cw) }
                        head("Memory", "memory", false).fixedSize().frame(width: Phos.cw * 8, alignment: .trailing)
                        Color.clear.frame(width: Phos.cw * 7, height: 1)
                    }
                    .phosRow()
                    PhosRule().frame(height: 8)
                    PhosWhole { ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(shown) { a in
                                PhosAppRow(app: a, trend: !deck.small) { if opened.contains(a.id) { opened.remove(a.id) } else { opened.insert(a.id) } }
                                if opened.contains(a.id) { ForEach(a.processes.prefix(12)) { inside($0) } }
                            }
                        }
                        .padding(.horizontal, 16)
                    } }
                    .padding(.horizontal, -16)
                    HStack(spacing: Phos.cw) {
                        Phos.t("Filter", Phos.normal)
                        TextField("Name of an app", text: $filter, prompt: Text("")).hint("Name of an app", filter.isEmpty).fieldLook().frame(width: Phos.cw * 18)
                        Spacer(minLength: Phos.cw)
                        Phos.t("Click an app to see its processes.", Phos.half)
                        Button("Uninstall an App") { model.route = .tool(.uninstaller) }.padding(.leading, Phos.cw)
                    }
                    .phosRow().padding(.top, 4)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .font(Phos.font())
        .onAppear { SystemMonitor.liveApps = true }
        .onDisappear { SystemMonitor.liveApps = false }
    }
    private func head(_ title: String, _ key: String, _ up: Bool) -> some View {
        Button { if sort.key == key { sort.ascending.toggle() } else { sort = ColumnSort(key: key, ascending: up) } } label: {
            Skins.current.column(ColumnParts(title: title, sorted: sort.key == key, ascending: sort.ascending, right: !up)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func inside(_ p: ProcUsage) -> some View {
        HStack(spacing: Phos.cw) {
            Phos.t(p.name, Phos.half).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Phos.cw * 2)
            Phos.t(Fmt.pct(p.cpu), Phos.half).frame(width: Phos.cw * 9, alignment: .trailing)
            if !deck.small { Color.clear.frame(width: 170 + Phos.cw, height: 1) }
            Phos.t(Fmt.gb(p.memory, 1), Phos.half).frame(width: Phos.cw * 8, alignment: .trailing)
            Color.clear.frame(width: Phos.cw * 7, height: 1)
        }
        .phosRow()
    }
}

/// As many whole rows as there's room for: nothing is cut at the foot.
struct PhosWhole<C: View>: View {
    @ViewBuilder let content: C
    var body: some View {
        GeometryReader { g in content.frame(height: max(1, (g.size.height / Phos.ch).rounded(.down)) * Phos.ch, alignment: .top).clipped() }
    }
}

// MARK: - Tools

struct PhosTools: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var deck = PhosDeck.shared
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"

    var body: some View {
        let g = ToolGroup.all, n = g.reduce(0) { $0 + $1.items.count }
        VStack(alignment: .leading, spacing: 0) {
            PhosHeadline(text: "Tools", one: Phos.t("\(n) tools in four groups. Type a number, or click one.", Phos.normal), two: Phos.t("Nothing here changes a file until you say so.", Phos.half), small: deck.small)
            ScrollView(showsIndicators: false) {
                if deck.small {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(spacing: 0) { group(g[0]); group(g[1]); pins }
                        VStack(spacing: 0) { group(g[2]); group(g[3]) }
                    }
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        group(g[0])
                        VStack(spacing: 0) { group(g[1]); pins }
                        group(g[2]); group(g[3])
                    }
                }
            }
        }
        .font(Phos.font())
    }
    private func group(_ g: ToolGroup) -> some View {
        PhosBox(title: g.title, pad: 6, foot: 8) { VStack(alignment: .leading, spacing: 0) { ForEach(g.items) { ToolTile(item: $0) } } }
    }
    private var pins: some View {
        PhosBox(title: "Pinned", foot: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(Nav.pinned(pinned).prefix(3).enumerated()), id: \.element.id) { i, t in
                    PhosPress { model.route = t.route } look: { lit in
                        HStack(spacing: Phos.cw) { Phos.t("F\(i + 9)", lit ? Phos.onLit : Phos.bold).frame(width: Phos.cw * 3, alignment: .leading); Phos.t(t.title, lit ? Phos.onLit : Phos.normal); Spacer(minLength: 0) }.phosRow()
                    }
                }
                Phos.t("Right-click a tool to", Phos.half).minimumScaleFactor(0.6).phosRow()
                Phos.t("pin it, or let it go.", Phos.half).minimumScaleFactor(0.6).phosRow()
            }
        }
    }
}
