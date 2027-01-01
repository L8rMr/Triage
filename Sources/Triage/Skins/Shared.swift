import SwiftUI
import AppKit

// What every theme's Home, Heart, sidebar, and menu bar panel show, worked out once. Skins only lay it out.

// MARK: - The bpm's word

/// The same three words in every app of ours, on every page.
enum Beats {
    static func word(_ bpm: Double) -> String { let b = Int(bpm.rounded()); return b < 100 ? "Calm" : b < 140 ? "Busy" : "Working hard" }
    static func color(_ bpm: Double) -> Color { Skins.current.beat(bpm) }
    static func line(_ bpm: Double) -> String { "\(Int(bpm.rounded())) bpm, \(word(bpm))" }
}

// MARK: - Where things live

struct NavItem: Identifiable {
    let id: String, title: String, icon: String, symbol: String, route: Route
    func isOn(_ now: Route?) -> Bool {
        switch (now ?? .home, route) {
        case (.place, .files), (.files, .files), (.heart, .home), (.extra, .home), (.extra, .heart): return true      // Heart opens from Home's pulse
        case (.tool(let t), .utilities): return !Favorites.list.contains(t.rawValue)      // a pinned tool lights up by itself
        case let (a, b): return a == b
        }
    }
}

/// The map in one place: the same names, in the same order, whatever the era.
enum Nav {
    static let all: [NavItem] = [
        NavItem(id: "home", title: "Home", icon: "home", symbol: "house.fill", route: .home),
        NavItem(id: "files", title: "Files", icon: "files", symbol: "folder.fill", route: .files),
        NavItem(id: "space", title: "Free Up Space", icon: "space", symbol: "internaldrive.fill", route: .clean),
        NavItem(id: "apps", title: "Apps", icon: "apps", symbol: "square.grid.2x2.fill", route: .apps),
        NavItem(id: "hardware", title: "Hardware", icon: "hardware", symbol: "cpu", route: .hardware),
        NavItem(id: "tools", title: "Tools", icon: "tools", symbol: "wrench.and.screwdriver.fill", route: .utilities),
    ]
    /// Not in the sidebar: Home's pulse opens it.
    static let heart = NavItem(id: "heart", title: "Heart", icon: "heart", symbol: "heart.fill", route: .heart)
    static let settings = NavItem(id: "settings", title: "Settings", icon: "settings", symbol: "gearshape.fill", route: .settings)
    /// Without the ones hidden in Settings, Appearance.
    static var main: [NavItem] { all.filter { $0.id == "home" || ThemeStore.shared.shown("rail.\($0.id)") } }
    static func pinned(_ raw: String) -> [NavItem] {
        raw.split(separator: ",").compactMap { ToolID(rawValue: String($0)) }.filter { $0 != .clean }
            .map { NavItem(id: $0.rawValue, title: $0.title, icon: $0.kit, symbol: $0.symbol, route: $0.route) }
    }
}

extension ToolID {
    /// Its name in the kit.
    var kit: String {
        switch self {
        case .clean: return "space"
        case .clipboard: return "clips"
        case .converter: return "convert"
        case .diskhealth: return "drives"
        case .duplicates: return "dupes"
        case .guardian: return "lock"
        case .sweep: return "search"
        case .stats: return "speedup"
        case .xray: return "preview"
        case .live: return "network"
        case .rewind: return "history"
        case .exposure: return "wifi"
        case .uninstaller: return "uninstall"
        default: return rawValue
        }
    }
}

/// The Tools page: four groups, each tool listed once.
struct ToolGroup: Identifiable {
    struct Item: Identifiable { let id: String, title: String, text: String, icon: String, symbol: String, route: Route, tool: ToolID? }
    let title: String, items: [Item]
    var id: String { title }

    static let all: [ToolGroup] = {
        func t(_ x: ToolID, _ text: String) -> Item { Item(id: x.rawValue, title: x.title, text: text, icon: x.kit, symbol: x.symbol, route: x.route, tool: x) }
        return [
            ToolGroup(title: "Make room", items: [t(.clean, "Clear what's safe"), t(.diskmap, "See what's biggest"), t(.duplicates, "The same file twice"),
                                                  t(.forgotten, "Big, and long unopened"), t(.uninstaller, "Remove an app and its bits"), t(.browsers, "Caches and cookies")]),
            ToolGroup(title: "Speed up", items: [Item(id: "apps", title: "Apps", text: "What's running, and Quit", icon: "apps", symbol: "square.grid.2x2.fill", route: .apps, tool: nil),
                                                 t(.startup, "What opens by itself"), t(.network, "Who's using the internet"), t(.ports, "What's listening"), t(.live, "Who every app is talking to"), t(.xray, "See all the way through one")]),
            ToolGroup(title: "Files and PDFs", items: [t(.tidy, "Sort them into folders"), t(.pdf, "Sign, fill, and rearrange"), t(.converter, "Change a file's type"),
                                                       t(.rename, "Many names at once"), t(.autopilot, "Files that sort themselves"), t(.clipboard, "Things you copied")]),
            ToolGroup(title: "This computer", items: [Item(id: "hardware", title: "Hardware", text: "What's inside", icon: "hardware", symbol: "cpu", route: .hardware, tool: nil),
                                                      t(.diskhealth, "Is the disk all right?"), t(.sensors, "How hot, how fast"), t(.history, "Days and weeks"),
                                                      t(.crashes, "What quit, and when"), t(.rewind, "What happened, and when"), t(.privacy, "Who's watching or listening"), t(.wifi, "How strong it is here"), t(.sound, "Volume for each app"), t(.exposure, "What others can reach on this Mac"), t(.stats, "What Triage has done for you"), t(.sweep, "Passwords left lying around"), t(.guardian, "What AI agents may do")]),
        ]
    }()
}

// MARK: - Readings

/// One line: how full or busy something is, where Triage speaks up, and who's behind it.
struct Reading: Identifiable {
    let id: String, name: String
    let value: Double, mark: Double?
    /// "268 GB" and "free of 994 GB": the first part is what you came for.
    let amount: String, rest: String
    let who: String
    /// Past its mark: "hot", "nearly full".
    let past: String?
    var tone: MeterParts.Tone { past == nil ? .reading : id == "heat" ? .heat : .strain }
    var short: String { id == "memory" ? amount.replacingOccurrences(of: " GB", with: "") + " of " + rest.replacingOccurrences(of: "used of ", with: "") : id == "storage" ? amount + " free" : amount }
    var spoken: String { "\(amount) \(rest)" + (past.map { ", \($0)" } ?? "") + (mark.map { ". Triage speaks up at \(Int(($0 * 100).rounded())) percent" } ?? "") + ". \(who)" }
}

/// The processor's temperature, asked for every few seconds and only while something on screen shows it.
final class HeatProbe: ObservableObject {
    static let shared = HeatProbe()
    @Published private(set) var celsius: Double?
    private let q = DispatchQueue(label: "triage.heat", qos: .utility)
    private var watching = 0, timer: Timer?
    static let most = 110.0, warm = 90.0

    func start() {
        watching += 1
        guard watching == 1, !Shots.active else { if Shots.active { celsius = 47 }; return }
        look()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.look() }
    }
    func stop() { watching = max(0, watching - 1); if watching == 0 { timer?.invalidate(); timer = nil } }
    private func look() {
        q.async {
            let c = Sensors.shared.temperatures().first?.c
            DispatchQueue.main.async { if self.celsius.map({ Int($0) }) != c.map({ Int($0) }) { self.celsius = c } }
        }
    }
}

enum Readings {
    private static func watch(_ id: String) -> Double { WatchKind.of(id).map { Double(Watch.shared.limit($0)) } ?? 0 }

    static func processor(_ m: SystemMonitor) -> Reading {
        let mark = watch("cpu") / 100, v = m.snap.cpu / 100
        let top = m.apps.filter { !$0.isSystem }.max { $0.cpu < $1.cpu }
        return Reading(id: "processor", name: "Processor", value: v, mark: mark, amount: "\(Int(m.snap.cpu.rounded()))%", rest: "",
                       who: top.map { $0.cpu >= 1 ? "\($0.name) is using the most" : "Nothing much is running" } ?? "", past: v > mark ? "busy" : nil)
    }
    static func memory(_ m: SystemMonitor) -> Reading {
        let mark = watch("mem") / 100, v = m.snap.memFraction
        let top = m.apps.filter { !$0.isSystem }.max { $0.memory < $1.memory }
        return Reading(id: "memory", name: "Memory", value: v, mark: mark, amount: Fmt.gb(m.snap.memUsed), rest: "used of " + Fmt.gb(m.snap.memTotal),
                       who: top.map { "\($0.name) is using the most, \(Fmt.gb($0.memory, 1))" } ?? "", past: v > mark ? "nearly full" : nil)
    }
    static func heat(_ m: SystemMonitor, _ c: Double?) -> Reading {
        let t = m.snap.thermal, top = m.apps.filter { !$0.isSystem }.max { $0.cpu < $1.cpu }
        let state = t == .critical ? "very hot" : t == .serious ? "hot" : nil
        if let c {
            let hot = c >= HeatProbe.warm ? "hot" : state
            return Reading(id: "heat", name: "Heat", value: c / HeatProbe.most, mark: HeatProbe.warm / HeatProbe.most, amount: "\(Int(c.rounded())) °C", rest: "",
                           who: hot != nil ? (top.map { "\($0.name) is making most of it" } ?? "") : c < 70 ? "Comfortably cool" : "Warm, and that's fine", past: hot)
        }
        let level: (Double, String) = t == .critical ? (1, "Very hot") : t == .serious ? (0.8, "Hot") : t == .fair ? (0.5, "Warm") : (0.2, "Cool")
        return Reading(id: "heat", name: "Heat", value: level.0, mark: 0.75, amount: level.1, rest: "", who: state != nil ? (top.map { "\($0.name) is making most of it" } ?? "") : "Comfortable", past: state)
    }
    static func storage(_ m: SystemMonitor, name: String = "Storage", _ home: HomeModel) -> Reading {
        let total = Double(max(m.snap.diskTotal, 1)), free = Double(m.snap.diskFree)
        let mark = max(0, 1 - watch("disk") * 1e9 / total)
        let who = home.biggest.map { b in "\(Fmt.gb(b.bytes, 1)) of \(b.name.hasPrefix("Xcode") ? b.name : b.name.lowercasedFirst) could go" } ?? ""
        return Reading(id: "storage", name: name, value: 1 - free / total, mark: mark, amount: Fmt.gb(m.snap.diskFree), rest: "free of " + Fmt.gb(m.snap.diskTotal), who: who,
                       past: 1 - free / total > mark ? "nearly full" : nil)
    }
    static func battery(_ m: SystemMonitor) -> Reading? {
        guard let b = m.snap.battery else { return nil }
        let mark = watch("battery") / 100
        return Reading(id: "battery", name: "Battery", value: b.percent / 100, mark: mark, amount: "\(Int(b.percent.rounded()))%", rest: "",
                       who: b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in", past: !b.onAC && b.percent / 100 < mark ? "low" : nil)
    }

    /// Home's three lines, with anything past its mark on top.
    static func home(_ m: SystemMonitor, _ h: HomeModel, _ c: Double?) -> [Reading] {
        let usual = [storage(m, h), memory(m), battery(m)].compactMap { $0 }
        return [heat(m, c), processor(m)].filter { $0.past != nil } + usual
    }
    /// Everything behind the heart rate.
    static func heart(_ m: SystemMonitor, _ h: HomeModel, _ c: Double?) -> [Reading] {
        [processor(m), memory(m), heat(m, c), storage(m, name: "Disk", h), battery(m)].compactMap { $0 }
    }
    static func panel(_ m: SystemMonitor, _ h: HomeModel, _ c: Double?) -> [Reading] {
        [processor(m), memory(m), heat(m, c), storage(m, h), battery(m)].compactMap { $0 }
    }
    /// Which "what's behind it" sheet a line opens.
    static func detail(_ id: String) -> VitalID { VitalID(id: ["processor": "cpu", "memory": "mem", "heat": "thermal", "storage": "disk"][id] ?? id) }
}

extension Fmt {
    /// Whole gigabytes, or one decimal where it matters: "268 GB", "4.2 GB", "890 MB".
    static func gb(_ v: Int64, _ places: Int = 0) -> String {
        let g = Double(max(v, 0)) / 1e9
        if g >= 999.5 { return trim(g / 1000, 2) + " TB" }
        if g >= 1 || v == 0 { return trim(g, g >= 100 ? 0 : max(places, g < 10 ? 1 : places)) + " GB" }
        return g >= 0.001 ? trim(g * 1000, places) + " MB" : "\(Int((Double(v) / 1000).rounded(.up))) KB"
    }
    /// Memory counts in 1024s, as Activity Monitor does.
    static func gb(_ v: UInt64, _ places: Int = 0) -> String {
        let g = Double(v) / 1_073_741_824
        return g >= 1 ? trim(g, max(places, g < 10 ? 1 : places)) + " GB" : "\(Int((g * 1024).rounded())) MB"
    }
    private static func trim(_ v: Double, _ places: Int) -> String {
        let s = String(format: "%.\(places)f", v)
        return s.contains(".") ? s.replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) : s
    }
    /// "6h 30m", everywhere.
    static func hours(_ secs: Double) -> String { let m = Int((secs / 60).rounded()); return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m" }
}
extension String {
    /// For the middle of a sentence. "SSH" and "npm" stay as they are.
    var lowercasedFirst: String { dropFirst().first?.isUppercase == true ? self : prefix(1).lowercased() + dropFirst() }
}

/// The time, except in pictures, where it's always the same Friday morning.
enum Clock {
    static var now: Date { Shots.active ? Sample.now : Date() }
    static var greeting: String {
        let h = Calendar.current.component(.hour, from: now)
        let name = Shots.firstName ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? NSUserName()
        return (h < 12 ? "Good morning, " : h < 18 ? "Good afternoon, " : "Good evening, ") + name
    }
    /// "9:12 AM", with a space every typeface has: macOS puts a narrow one there that older ones draw as nothing.
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened).replacingOccurrences(of: "\u{202F}", with: "\u{A0}") }
    /// "9:12 AM", "Yesterday", "Dec 2".
    static func short(_ d: Date) -> String {
        guard d > .distantPast else { return "" }
        let c = Calendar.current
        if c.isDate(d, inSameDayAs: now) { return time(d) }
        if let y = c.date(byAdding: .day, value: -1, to: now), c.isDate(d, inSameDayAs: y) { return "Yesterday" }
        return c.isDate(d, equalTo: now, toGranularity: .year) ? d.formatted(.dateTime.month(.abbreviated).day()) : d.formatted(.dateTime.month(.abbreviated).day().year())
    }
    static var computer: String { Shots.active ? "MacBook Pro" : Host.current().localizedName ?? "This Mac" }
    /// "3 days, 2 hours", and when that began.
    static var upFor: String {
        let s = Int(Shots.active ? 3 * 86_400 + 7200 : MacFacts.uptime), d = s / 86_400, h = s % 86_400 / 3600, m = s % 3600 / 60
        func n(_ v: Int, _ w: String) -> String { "\(v) \(w)\(v == 1 ? "" : "s")" }
        return d > 0 ? n(d, "day") + (h > 0 ? ", " + n(h, "hour") : "") : h > 0 ? n(h, "hour") + (m > 0 ? ", " + n(m, "minute") : "") : n(max(m, 1), "minute")
    }
    static var upSince: Date { Shots.active ? now.addingTimeInterval(-3 * 86_400 - 7200) : MacFacts.bootDate }
}

// MARK: - What needs you

/// Something waiting for an answer, worst first.
struct Need: Identifiable {
    enum What { case ask(Ask), quit(AppUsage), go(Route), link(String), none }
    let id: String, title: String, text: String, icon: String, symbol: String
    var hot = false
    let button: String
    let what: What
}

final class Needs: ObservableObject {
    static let shared = Needs()
    @Published private(set) var list: [Need] = []
    /// The question open for an answer on this Mac.
    @Published var reviewing: Ask?
    /// In pictures: what the sample story has waiting.
    var sample: [Need]?

    /// After each reading. Says something only when the list has changed, so nothing redraws for nothing.
    func refresh(_ m: SystemMonitor) {
        var out: [Need] = []
        for a in Asks.shared.waiting where a.kind == "permission" {
            out.append(Need(id: a.id, title: a.plain, text: Self.waitingLine(a), icon: "ai", symbol: "text.bubble", button: "Review", what: .ask(a)))
        }
        // something changed what an agent may do (Agent Guard)
        for c in AgentGuard.shared.changes.prefix(2) { out.append(Need(id: "guard:" + c.path, title: AgentGuard.title(c), text: AgentGuard.words(c), icon: "lock", symbol: "lock.shield", button: "Review", what: .go(.tool(.guardian)))) }
        if let h = m.heart {
            // only what's really wrong: the gentle advice stays on Heart
            let bad = Set(h.factors.filter { $0.stress >= 0.65 }.map(\.id))
            for s in Coach.suggestions(h, m.snap, apps: m.apps) {
                let of = ["cpu-browser": "cpu", "cpu-top": "cpu", "mem-top": "mem", "heat": "thermal", "disk": "disk", "plug": "battery"][s.id]
                guard let of, bad.contains(of) else { continue }
                let what: Need.What
                switch s.action { case .quit(let a): what = .quit(a); case .route(let r): what = .go(r); case .openSettings(let u): what = .link(u); case .none: what = .none }
                let icon = ["cpu": "processor", "mem": "memory", "thermal": "sensors", "disk": "storage", "battery": "battery"][of] ?? "warning"
                out.append(Need(id: s.id, title: s.title, text: s.detail, icon: icon, symbol: s.symbol, hot: true, button: s.actionLabel ?? "", what: what))
            }
        }
        if let sample { out = sample }
        if out.map(\.id) != list.map(\.id) || out.map(\.text) != list.map(\.text) { list = out }
    }

    func act(_ n: Need, _ model: AppModel, _ m: SystemMonitor) {
        switch n.what {
        case .ask(let a): reviewing = a
        case .quit(let a): m.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit")
        case .go(let r): model.route = r
        case .link(let u): if let u = URL(string: u) { NSWorkspace.shared.open(u) }
        case .none: break
        }
    }
    private static func waitingLine(_ a: Ask) -> String {
        if a.session == Connector.session || a.guarded { return AIAlerts.clip(a.text, 160) }
        guard let f = AskFacts.of(a.text).first else { return "It's waiting for your answer." }
        return String(f.dropLast()) + ", and it's waiting for your answer."
    }
    static func sentence(_ n: Int) -> String { n == 0 ? "\(Clock.computer) is on and doing well." : n == 1 ? "1 thing needs you." : "\(n) things need you." }
}

/// What Triage can see in a command, in plain words. Facts only: it never says whether to approve.
enum AskFacts {
    static func of(_ text: String) -> [String] {
        let t = " " + text.lowercased().replacingOccurrences(of: "\n", with: " ; ") + " "
        func has(_ l: String...) -> Bool { l.contains { t.contains($0) } }
        var out: [String] = []
        if has("git push", " deploy", " publish", " upload", "scp ", "rsync ", "gh release", "docker push") { out.append("It sends work online.") }
        if has("git push", "git commit", "git reset", "git rebase", "git merge", "git checkout") { out.append("It changes the project's saved history.") }
        if has("npm run", "npm test", "yarn ", "pnpm ", "make ", "./", "bash ", "sh ", "npx ") { out.append("It runs the project's own scripts.") }
        if has("npm i ", "npm install", "pip install", "brew install", "cargo install", "gem install") { out.append("It installs software from the internet.") }
        if has(" rm ", " rmdir ", "git clean", " trash ") { out.append("It deletes files.") }
        if has("sudo ") { out.append("It asks for full control of this Mac.") }
        if has("curl ", "wget ") { out.append("It downloads from the internet.") }
        return out
    }
}
extension Ask {
    /// The agent's own few words when it gave some: "Claude Code wants to put the new website online".
    var plain: String {
        guard !about.isEmpty else { return title }
        let a = about.hasSuffix(".") ? String(about.dropLast()) : about
        return "\(from) wants to \(a.lowercasedFirst)"
    }
}

// MARK: - Home

/// Your day on one clock, recent files, and what could be cleared.
final class HomeModel: ObservableObject {
    static let shared = HomeModel()
    struct Day {
        var from = Date(), to = Date()
        var beats: [(t: Date, bpm: Double)] = []
        var used: [(from: Date, to: Date)] = []
        var total = 0.0
        var top: [AppTime.AppSpan] = []
        var average = 0.0, peak = 0.0, peakAt: Date?
        var line: String {
            var s = total >= 60 ? "Screen time, \(Fmt.hours(total))." : "Screen time shows up here as you use this Mac."
            if beats.count > 2, let at = peakAt { s += " Heart, average \(Int(average.rounded())), highest \(Int(peak.rounded())) at \(at.formatted(date: .omitted, time: .shortened))." }
            return s
        }
    }
    @Published private(set) var recent: [FileItem] = []
    @Published private(set) var day = Day()
    @Published private(set) var old: (count: Int, bytes: Int64) = (0, 0)
    @Published private(set) var freeable: Int64?
    @Published private(set) var trash: Int64?
    @Published private(set) var biggest: (name: String, bytes: Int64)?
    private var measured = Date.distantPast, loading = false

    /// When Home shows. The slow part (measuring what could go) at most every ten minutes.
    func load() {
        if Shots.active { day = Sample.day; recent = Sample.recent; old = (31, 6_400_000_000); take(Sample.targets); return }
        makeDay()
        Task { @MainActor in
            recent = await Work.run { Array(HomeData.recentFiles().prefix(4)) }
            guard !loading, Date().timeIntervalSince(measured) > 600 else { return }
            loading = true
            var all: [CleanTarget] = []
            for t in await Work.run({ Cleaner.targets() }) { all.append(await Work.runHeavy { Cleaner.measure(t) }) }
            take(all); measured = Date(); loading = false
        }
    }
    /// Free Up Space has just measured, or cleared: everything that quotes it agrees.
    func take(_ all: [CleanTarget]) {
        guard !all.contains(where: { $0.size == nil }) else { return }
        freeable = all.reduce(0) { $0 + ($1.size ?? 0) }
        trash = all.first { $0.id == "trash" }?.size
        let most = all.filter { $0.id != "trash" }.max { ($0.size ?? 0) < ($1.size ?? 0) }
        if let most, let bytes = most.size, bytes > 100_000_000 { biggest = (name: most.title, bytes: bytes) } else { biggest = nil }
        if let o = all.first(where: { $0.id == "olddl" }) { old = (o.count, o.size ?? 0) }
        measured = Date()
    }

    func makeDay() {
        let to = Date(), from = to.addingTimeInterval(-86_400)
        var d = Day(from: from, to: to)
        d.beats = HealthLog.shared.samples.filter { $0.t >= from }.map { ($0.t, $0.bpm) }
        if !d.beats.isEmpty { d.average = d.beats.reduce(0) { $0 + $1.bpm } / Double(d.beats.count) }
        if let p = d.beats.max(by: { $0.bpm < $1.bpm }) { d.peak = p.bpm; d.peakAt = p.t }
        let u = AppTime.shared.lastDay(from)
        d.used = u.spans; d.top = Array(u.apps.prefix(4)); d.total = u.apps.reduce(0) { $0 + $1.secs }
        day = d
    }
}

/// What Triage itself has to say on Home, now and then: updates running out, and two cards for the first days. Every skin's Home
/// shows it somewhere; it takes no room when there's nothing.
struct HomeNotices: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("home.welcomeDone") private var welcomeDone = false
    @AppStorage("home.aiCardDone") private var aiCardDone = false
    @ObservedObject private var aiConnect = AIConnect.shared
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var license = License.shared

    /// Whether there's anything, for the space around it.
    static var any: Bool { !Shots.active && (License.shared.reminderBanner != nil || !UserDefaults.standard.bool(forKey: "home.welcomeDone") || !UserDefaults.standard.bool(forKey: "home.aiCardDone")) }

    var body: some View { VStack(alignment: .leading, spacing: 14) { renewCard; nudges } }

    /// 30, 7, and 1 days before a key's updates run out (RenewReminder).
    @ViewBuilder private var renewCard: some View {
        if !Shots.active, license.reminderBanner != nil, let d = license.updatesDaysLeft {
            nudge("clock.badge.exclamationmark", RenewReminder.title(d), RenewReminder.detail(), button: "Get Updates Forever",
                  action: { NSWorkspace.shared.open(license.renewLink) }, close: { license.dismissReminder() })
                .frame(maxWidth: 440, alignment: .leading)
        }
    }

    /// First run: what works now, and the one extra worth setting up.
    private var showAICard: Bool { !aiCardDone && !(aiConnect.connected.contains("claude") && !remote.devices.isEmpty) }

    @ViewBuilder private var nudges: some View {
        if !Shots.active && (!welcomeDone || showAICard) {
            HStack(alignment: .top, spacing: 14) {
                if !welcomeDone {
                    nudge("heart.text.square.fill", "Triage works now. Turn on extras when you need them.",
                          "Files, Wi-Fi names, Bluetooth, and the Sound Mixer each ask macOS the first time you open them. Nothing to set up before you start.",
                          button: "See extras", action: { model.showPermissions = true }, close: { welcomeDone = true })
                }
                if showAICard {
                    nudge("iphone.radiowaves.left.and.right", "Get a tap on your phone when Claude Code needs you",
                          "Permission prompts and questions buzz your iPhone once you've stepped away from this Mac.",
                          button: "Set it up", action: { model.showAISetup = true }, close: { aiCardDone = true })
                }
            }
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private func nudge(_ symbol: String, _ title: String, _ detail: String, button: String,
                       action: @escaping () -> Void, close: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Icon(symbol, size: 22).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.ui(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                Button(button, action: action).padding(.top, 2)
            }
            Spacer(minLength: 0)
            Button(action: { withAnimation { close() } }) { Icon("xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(.plain).foregroundStyle(Theme.ink2).iconHelp("Hide this")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(12, .need)
    }
}

/// Home's four actions, and the phone's.
enum QuickAction {
    static func sleep() {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset"); p.arguments = ["sleepnow"]
        try? p.run()
    }
}

/// Speed Up: who's working the Mac hardest, with Quit beside each, and the two quick fixes.
struct SpeedUpPanel: View {
    @EnvironmentObject var monitor: SystemMonitor
    let done: () -> Void
    var body: some View {
        let idle = QuickFix.idleApps(monitor.apps), bytes = idle.reduce(UInt64(0)) { $0 + $1.1 }
        VStack(alignment: .leading, spacing: 10) {
            Heading("What's working hardest")
            ForEach(Array(monitor.topByCPU.filter(\.canQuit).prefix(4))) { a in
                HStack(spacing: 10) {
                    Image(nsImage: Icons.icon(for: a)).resizable().frame(width: 20, height: 20).natural()
                    Text(a.name).font(.ui(size: 13)).lineLimit(1)
                    Spacer(minLength: 12)
                    Text("\(Fmt.pct(a.cpu)), \(Fmt.gb(a.memory, 1))").font(.ui(size: 12)).monospacedDigit().foregroundStyle(Theme.ink2)
                    Button("Quit") { monitor.quit(a); UndoCenter.shared.show("Asked \(a.name) to quit") }.buttonStyle(.quiet)
                }
            }
            Hairline()
            HStack(spacing: 8) {
                Button(idle.isEmpty ? "No Idle Apps" : "Quit \(idle.count) Idle") {
                    idle.forEach { $0.0.terminate() }; Tally.count("apps.quit", idle.count)
                    UndoCenter.shared.show("Quit \(idle.count) idle app\(idle.count == 1 ? "" : "s"). \(Fmt.gb(bytes, 1)) of memory back"); done()
                }
                .disabled(idle.isEmpty).help(idle.isEmpty ? "Every open app has a window open." : "Apps with no windows open: " + idle.compactMap { $0.0.localizedName }.joined(separator: ", "))
                Button("Restart Tonight") { QuickFix.remindRestartTonight(); done() }.help("Reminds you at 10 PM. A restart clears memory that spilled onto the disk.")
            }
            Text("Quit asks each app to close the normal way, so you can save first.").font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true)
    }
}

/// The bell: what's waiting, what Triage told you about lately, and the way to choose.
struct AlertsList: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var needs = Needs.shared
    let done: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("Alerts")
            if needs.list.isEmpty { Text("Nothing needs you right now.").font(.ui(size: 13)).foregroundStyle(Theme.ink2) }
            ForEach(needs.list) { n in
                HStack(alignment: .top, spacing: 12) {
                    Icon(kit: n.icon, n.symbol, size: 20).foregroundStyle(n.hot ? Theme.hot : Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(n.title).font(.ui(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(n.text).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    if !n.button.isEmpty { Button(n.button) { done(); needs.act(n, model, monitor) } }
                }
            }
            let past = Watch.shared.lately.prefix(5)
            if !past.isEmpty {
                Hairline()
                Text("Lately").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                ForEach(past.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(past[i].title).font(.ui(size: 13))
                        Text(Clock.short(Date(timeIntervalSince1970: past[i].t))).font(.ui(size: 11)).foregroundStyle(Theme.ink2)
                    }
                }
            }
            Hairline()
            Button("Choose What to Hear About") { done(); OpenSettings.section("Alerts") }.buttonStyle(.quiet)
        }
        .padding(16).frame(width: 380).background(Theme.panel).environment(\.onRaised, true)
    }
}

/// An AI agent's question, answered here: what it wants, what Triage can see in it, the exact commands, and two answers of
/// the same size. The first answer counts, wherever it was given: the phone's copy goes away.
struct AskSheet: View {
    let ask: Ask
    let done: () -> Void
    @State private var why = ""

    var body: some View {
        let facts = AskFacts.of(ask.text), connector = ask.session == Connector.session || ask.guarded
        VStack(alignment: .leading, spacing: 14) {
            Text(ask.plain).font(.ui(size: 18, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            if !connector { VStack(alignment: .leading, spacing: 6) {
                Text("What Triage can see in it").font(.ui(size: 12)).foregroundStyle(Theme.ink2)
                if facts.isEmpty { Text("Triage can't tell what this does.").font(.ui(size: 13)) }
                ForEach(facts, id: \.self) { Text($0).font(.ui(size: 13)) }
            } }
            ScrollView {
                Text(ask.text).font(connector && !ask.guarded ? .ui(size: 13) : .ui(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .frame(minHeight: 56, maxHeight: 200).fixedSize(horizontal: false, vertical: ask.text.count < 400)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: Skins.current.metrics.radius))
            if ask.cut { Text("This is only the start of it. Read the rest where \(ask.from) is running before you approve.").font(.ui(size: 12)).foregroundStyle(Theme.warn).fixedSize(horizontal: false, vertical: true) }
            if !ask.folder.isEmpty { Text("In the folder \(ask.folder)").font(.ui(size: 12)).foregroundStyle(Theme.ink2) }
            if ask.kind == "choice", let q = ask.choices.first {
                VStack(spacing: 8) { ForEach(q.options, id: \.self) { o in Button { pick(q, o) } label: { Text(o).frame(maxWidth: .infinity) } } }
                HStack { Button("Not Now") { done() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction); Spacer(); Button("Don't Answer") { answer("deny") } }
            } else {
            TextField("Why not (if you deny it)", text: $why).fieldLook()
            HStack(spacing: 8) {
                Button("Not Now") { done() }.buttonStyle(.quiet).keyboardShortcut(.cancelAction)
                Spacer()
                Button { answer("deny") } label: { Text("Deny").frame(width: 84) }
                Button { answer("allow") } label: { Text("Approve").frame(width: 84) }.disabled(ask.cut)
            }
            }
        }
        .padding(24).frame(width: 480).background(Theme.panel).environment(\.onRaised, true)
    }

    private func pick(_ q: AskChoice, _ o: String) {
        let took = Asks.shared.answer(ask.id, ["answer": "choose", "answers": [q.question: o], "here": true]) != nil
        UndoCenter.shared.show(took ? "Answered" : "That question was already answered")
        done()
    }

    private func answer(_ what: String) {
        var a: [String: Any] = ["answer": what, "here": true]
        if what == "deny", !why.trimmingCharacters(in: .whitespaces).isEmpty { a["message"] = why }
        let took = Asks.shared.answer(ask.id, a) != nil
        UndoCenter.shared.show(!took ? "That question was already answered" : what == "allow" ? "Approved" : "Denied")
        done()
    }
}
