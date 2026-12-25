import SwiftUI
import AppKit
import Carbon.HIToolbox

/// "That felt slow": the 90 seconds before you said so and the 90 after, and who was behind it. Kept in memory until you press,
/// then in one small file per moment. Nothing leaves this Mac.
struct SlowMoment: Codable, Identifiable {
    struct Tick: Codable { let t: Double, bpm: Double, cpu: Double, mem: Double, hot: Bool, apps: [String: Double] }
    let at: Double
    var ticks: [Tick]
    /// Who had the most memory when you pressed, biggest first.
    let holders: [String]
    var id: Double { at }
    static let reach = 90.0
    var date: Date { Date(timeIntervalSince1970: at) }

    /// "yesterday at 4:10 PM"
    var when: String {
        let time = date.formatted(date: .omitted, time: .shortened), day = Clock.short(date)
        return Calendar.current.isDate(date, inSameDayAs: Clock.now) ? "today at \(time)" : "\(day == "Yesterday" ? "yesterday" : day) at \(time)"
    }
    /// The apps that did the most in it, most first, with what each reached and held most of the time.
    var busiest: [(name: String, peak: Double, usual: Double)] {
        var seen: [String: [Double]] = [:]
        for name in Set(ticks.flatMap { $0.apps.keys }) { seen[name] = ticks.map { $0.apps[name] ?? 0 } }
        return seen.map { n, v in let s = v.sorted(); return (name: n, peak: s.last ?? 0, usual: s[s.count / 3]) }.sorted { $0.peak > $1.peak }
    }
    var peak: Double { ticks.map(\.bpm).max() ?? 0 }
    /// When the culprit was at it.
    func stretch(_ name: String, over limit: Double) -> ClosedRange<Double>? {
        let on = ticks.filter { ($0.apps[name] ?? 0) >= limit }
        guard let a = on.first?.t, let b = on.last?.t, b > a else { return nil }
        return a...b
    }

    /// Simple rules, in order, and an honest "isn't sure".
    var verdict: (title: String, text: String, culprit: String?) {
        let list = busiest, hard = peak >= 100 || (ticks.map(\.cpu).max() ?? 0) >= 70
        // whoever rose the most, and if nobody did, whoever was high all along
        let rose = list.filter { $0.peak - $0.usual >= 15 }.max { ($0.peak - $0.usual) < ($1.peak - $1.usual) }
        if let a = rose ?? list.first, a.peak >= (hard ? 25 : 50) {
            let held = stretch(a.name, over: a.peak * 0.6), last = ticks.last?.apps[a.name] ?? 0
            let secs: Double = held.map { $0.upperBound - $0.lowerBound } ?? 0
            let long: String = secs < 5 ? "For a moment" : secs < 55 ? "For about \(Int((secs / 5).rounded()) * 5) seconds" : secs < 90 ? "For just over a minute" : "For more than a minute and a half"
            var text = "\(long) it took as much as \(Int(a.peak.rounded()))% of the processor"
            if let other = list.first(where: { $0.name != a.name && $0.usual >= 12 }) { text += ", while \(other.name) was busy too" }
            text += last < a.peak * 0.4 ? ". It has stopped since." : ". It was still at it when Triage stopped looking."
            return ("\(a.name) was slowing your Mac down.", text, a.name)
        }
        if (ticks.map(\.mem).max() ?? 0) >= 88 {
            let who = holders.count > 1 ? "\(holders[0]) and \(holders[1])" : holders.first
            return ("Memory was nearly full.", who.map { "\($0) had most of it." } ?? "", holders.first)
        }
        if ticks.contains(where: \.hot) { return ("Your Mac was hot, and slowing itself down to cool off.", "Triage isn't sure what heated it. Check that nothing covers its vents.", nil) }
        if hard { return ("Triage isn't sure what it was.", "Your Mac was busy, but no one app stood out.", nil) }
        return ("Nothing on this Mac was working hard.", "It may have been the internet, or the app itself.", nil)
    }
    var share: String { "That Felt Slow, \(date.formatted(date: .abbreviated, time: .shortened)), on \(Clock.computer)\n\(verdict.title) \(verdict.text)" }
}

final class FeltSlow: ObservableObject {
    static let shared = FeltSlow()
    @Published private(set) var past: [SlowMoment] = []
    /// Still watching what comes after.
    @Published private(set) var open: SlowMoment?
    /// The one on the page.
    @Published var shown: Double?
    private var ring: [SlowMoment.Tick] = []
    private var on = false
    private let dir = Shell.supportDir.appendingPathComponent("moments", isDirectory: true)

    private init() {
        if Shots.active { past = Self.sample; return }
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        past = files.compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(SlowMoment.self, from: $0) } }.sorted { $0.at > $1.at }
    }

    /// Control+Option+S, in any app, while this is on.
    func listen(_ yes: Bool) {
        on = yes
        if yes, !Shots.active {
            HotKey.shared.register(id: 40, keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(controlKey | optionKey)) { FeltSlow.shared.mark() }
        } else { HotKey.shared.unregister(id: 40); ring = []; open = nil }
    }

    /// Every reading, whether or not anyone ever presses: a minute and a half, and only in memory.
    func keep(_ m: SystemMonitor) {
        guard on, !Shots.active else { return }
        let now = Date().timeIntervalSince1970
        let top = m.apps.sorted { $0.cpu > $1.cpu }.prefix(5).filter { $0.cpu >= 0.5 }
        let tick = SlowMoment.Tick(t: now, bpm: m.bpm, cpu: m.snap.cpu, mem: m.snap.memFraction * 100, hot: m.snap.thermal == .serious || m.snap.thermal == .critical,
                                   apps: Dictionary(top.map { ($0.name, $0.cpu) }, uniquingKeysWith: +))
        ring.append(tick); ring.removeAll { $0.t < now - SlowMoment.reach }
        guard var o = open else { return }
        o.ticks.append(tick); open = o
        if now - o.at >= SlowMoment.reach { finish(o) }
    }

    func mark() {
        guard on, open == nil else { return }
        let m = SystemMonitor.shared, now = Date().timeIntervalSince1970
        open = SlowMoment(at: now, ticks: ring, holders: m.apps.filter { !$0.isSystem }.sorted { $0.memory > $1.memory }.prefix(3).map(\.name))
        shown = now
        let said = "Triage watches for 90 more seconds, then tells you what it was."
        if NSApp.isActive { UndoCenter.shared.show("Noted. " + said) } else { HealthLog.shared.notify(title: "Noted", body: said, quiet: true) }
    }

    private func finish(_ m: SlowMoment) {
        open = nil; past.insert(m, at: 0)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(m) { try? d.write(to: dir.appendingPathComponent("\(Int(m.at)).json"), options: .atomic) }
        for old in past.dropFirst(60) { try? FileManager.default.removeItem(at: dir.appendingPathComponent("\(Int(old.at)).json")) }
        past = Array(past.prefix(60))
        HealthLog.shared.notify(title: m.verdict.title, body: m.verdict.text, quiet: true)
    }

    func forget(_ m: SlowMoment) {
        past.removeAll { $0.at == m.at }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("\(Int(m.at)).json"))
        if shown == m.at { shown = nil }
    }

    // MARK: The sample story

    private static var sample: [SlowMoment] {
        typealias Tick = SlowMoment.Tick
        let cal = Calendar.current
        func t(_ d: Int, _ h: Int, _ m: Int) -> Double { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))?.timeIntervalSince1970 ?? 0 }
        func make(_ at: Double, _ f: (Double) -> (bpm: Double, cpu: Double, mem: Double, apps: [String: Double]), _ who: [String]) -> SlowMoment {
            SlowMoment(at: at, ticks: (0...120).map { i -> Tick in let s = Double(i) * 1.5 - 90, v = f(s); return Tick(t: at + s, bpm: v.bpm, cpu: v.cpu, mem: v.mem, hot: false, apps: v.apps) }, holders: who)
        }
        return [
            make(t(24, 16, 10), { s in
                let rise: Double = 1 / (1 + exp(-(s + 32) / 4)), fall: Double = 1 / (1 + exp((s - 42) / 4)), up = rise * fall
                let w: Double = sin(s / 3.1) + 0.6 * sin(s / 1.7)
                let bpm: Double = 78 + 34 * up + sin(s / 9), photos: Double = max(0.6, 59 * up + 1.4 * w * up), xcode: Double = 20 + 2.4 * w, safari: Double = 4 + 0.8 * sin(s / 4)
                return (bpm, 26 + 58 * up, 66, ["Photos": photos, "Xcode": xcode, "Safari": safari])
            }, ["Xcode", "Safari"]),
            make(t(22, 14, 15), { s in (77 + sin(s / 9), 18, 64, ["Xcode": 9 + sin(s / 5), "Safari": 4]) }, ["Xcode", "Safari"]),
            make(t(18, 11, 2), { s in (88 + sin(s / 9), 30, 93, ["Xcode": 14 + sin(s / 5), "Slack": 6]) }, ["Xcode", "Slack"]),
        ]
    }
}

struct FeltSlowButton: View {
    var small = false
    @EnvironmentObject var model: AppModel
    @ObservedObject private var slow = FeltSlow.shared
    var body: some View {
        Button { slow.mark(); if !small { if slow.shown == nil { slow.shown = slow.past.first?.at }; model.route = .extra("slow") } } label: { Label("That Felt Slow", icon: "clock").labelStyle(ClockLabel()) }
            .controlSize(small ? .small : .regular).disabled(slow.open != nil)
            .help("Your Mac dragged just now? Triage tells you what was behind it (⌃⌥S, in any app).")
    }
}
private struct ClockLabel: LabelStyle {
    func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 6) { Triage.Icon("clock", size: 18); c.title } }
}

/// Past moments, one line each.
struct FeltSlowList: View {
    var title = "Times it felt slow"
    var but: Double? = nil
    @EnvironmentObject var model: AppModel
    @ObservedObject private var slow = FeltSlow.shared
    @Environment(\.narrow) private var narrow
    var body: some View {
        let list = slow.past.filter { $0.at != but }.prefix(20)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Heading(title).padding(.bottom, 6)
                Hairline()
                ForEach(list) { m in
                    let v = m.verdict
                    Button { slow.shown = m.at; model.route = .extra("slow") } label: {
                        HStack(spacing: 20) {
                            Text(m.date.formatted(.dateTime.month(.abbreviated).day().hour().minute())).fontWeight(.semibold).monospacedDigit().frame(width: narrow ? 150 : 200, alignment: .leading)
                            Text(v.culprit == nil || v.title.hasPrefix("Memory") ? "\(v.title) \(v.text)" : v.title).foregroundStyle(Theme.ink2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Icon("chevron.right", size: 16).foregroundStyle(Theme.ink3)
                        }
                        .font(TriageSkin.exact(14)).frame(minHeight: 43).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Forget This One") { slow.forget(m) } }
                    Hairline()
                }
            }
        }
    }
}

struct FeltSlowPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var slow = FeltSlow.shared

    private var moment: SlowMoment? {
        if let o = slow.open, slow.shown == nil || slow.shown == o.at { return o }
        return slow.past.first { $0.at == slow.shown } ?? slow.past.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let m = moment { story(m) } else {
                    PageHead(title: "That Felt Slow", note: "Press it whenever something drags. Triage keeps the 90 seconds before and after, and tells you what was behind it.")
                }
                FeltSlowList(title: "Other times it felt slow", but: moment?.at).padding(.top, 18)
                HStack(spacing: 14) {
                    Button { slow.mark() } label: { Label("That Felt Slow", icon: "clock").labelStyle(ClockLabel()) }.buttonStyle(.main).disabled(slow.open != nil)
                    Text("Press it whenever something drags, or press Control+Option+S in any app.").font(TriageSkin.exact(13)).foregroundStyle(Theme.ink2)
                }
                .padding(.top, 16)
            }
            .pagePad()
        }
    }

    @ViewBuilder private func story(_ m: SlowMoment) -> some View {
        let watching = slow.open?.at == m.at, v = m.verdict
        PageHead(kicker: "That Felt Slow, \(m.when)", title: watching ? "Watching what happens next." : v.title,
                 note: watching ? "Triage tells you what it was when it has seen the 90 seconds after, too." : v.text) {
            if !watching {
                HStack(spacing: 8) {
                    if let c = v.culprit { Button("See \(c) in Apps") { model.route = .apps } }
                    ShareLink(item: m.share) { Text("Share…") }
                }
            }
        }
        Hairline().padding(.top, 14)
        MomentChart(m: m).frame(height: 272).padding(.top, 18)
            .accessibilityElement().accessibilityLabel("\(v.title) \(v.text)")
    }
}

/// The heart and the busiest apps on one clock, with the moment you pressed.
private struct MomentChart: View {
    let m: SlowMoment
    var body: some View {
        let c = Skins.current.palette, culprit = m.verdict.culprit, f = TriageSkin.exact, calm = Theme.good, warm = Theme.hot
        let three = m.busiest.prefix(3), apps = three.filter { $0.name == culprit } + three.filter { $0.name != culprit }
        return Canvas { ctx, size in
            let left: CGFloat = 220, w = size.width - left, a = m.at - SlowMoment.reach, span = SlowMoment.reach * 2
            func x(_ t: Double) -> CGFloat { left + w * CGFloat(min(max((t - a) / span, 0), 1)) }
            func say(_ s: String, _ size: CGFloat, _ color: Color, _ at: CGPoint, _ anchor: UnitPoint = .leading, bold: Bool = false) {
                ctx.draw(Text(s).font(f(size, bold ? .semibold : .regular, false)).foregroundStyle(color), at: at, anchor: anchor)
            }
            // when the culprit was at it
            if let who = culprit, let top = apps.first, top.name == who, let s = m.stretch(who, over: top.peak * 0.5) {
                ctx.fill(Path(CGRect(x: x(s.lowerBound), y: 4, width: x(s.upperBound) - x(s.lowerBound), height: 236)), with: .color(c.hover))
            }
            // the heart
            let hi = max(118, m.peak + 5), lo = min(74, (m.ticks.map(\.bpm).min() ?? 74) - 2)
            func y(_ b: Double) -> CGFloat { 10 + 76 * CGFloat((hi - b) / (hi - lo)) }
            for g in [100.0, 80] {
                ctx.fill(Path(CGRect(x: left, y: y(g).rounded(), width: w, height: 1)), with: .color(c.rule))
                say("\(Int(g))", 12, c.ink2, CGPoint(x: left - 10, y: y(g)), .trailing)
            }
            say("Heart", 14, c.ink, CGPoint(x: 0, y: 40), bold: true)
            say("Up to \(Beats.line(m.peak))", 12, c.ink2, CGPoint(x: 0, y: 58))
            var line = Path()
            for (i, t) in m.ticks.enumerated() { let p = CGPoint(x: x(t.t), y: y(t.bpm)); if i == 0 { line.move(to: p) } else { line.addLine(to: p) } }
            let pen = StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round), hundred = y(100)
            ctx.drawLayer { l in l.clip(to: Path(CGRect(x: left - 4, y: hundred, width: w + 8, height: 300))); l.stroke(line, with: .color(calm), style: pen) }
            ctx.drawLayer { l in l.clip(to: Path(CGRect(x: left - 4, y: -40, width: w + 8, height: hundred + 40))); l.stroke(line, with: .color(warm), style: pen) }
            // who was busy
            for (i, app) in apps.enumerated() {
                let base: CGFloat = 150 + CGFloat(i) * 45, most: Double = max(60, apps.map { $0.peak }.max() ?? 60)
                say(app.name, 14, c.ink, CGPoint(x: 0, y: base - 21), bold: true)
                say(app.name == culprit ? "Up to \(Int(app.peak.rounded()))% of the processor" : "About \(max(1, Int(app.usual.rounded())))%", 12, c.ink2, CGPoint(x: 0, y: base - 3))
                var area = Path(); area.move(to: CGPoint(x: x(m.ticks.first?.t ?? a), y: base))
                for t in m.ticks { area.addLine(to: CGPoint(x: x(t.t), y: base - 1 - 34 * CGFloat((t.apps[app.name] ?? 0) / most))) }
                area.addLine(to: CGPoint(x: x(m.ticks.last?.t ?? a), y: base)); area.closeSubpath()
                ctx.fill(area, with: .color(app.name == culprit ? warm : c.ink2))
            }
            // you
            let px = x(m.at)
            ctx.fill(Path(CGRect(x: px - 1, y: 4, width: 2, height: 242)), with: .color(c.ink))
            ctx.fill(Path(ellipseIn: CGRect(x: px - 5, y: -1, width: 10, height: 10)), with: .color(c.ink))
            func clock(_ t: Double, secs: Bool) -> String { Date(timeIntervalSince1970: t).formatted(secs ? .dateTime.hour().minute().second() : .dateTime.hour().minute()) }
            say(clock(a, secs: true), 12, c.ink2, CGPoint(x: left, y: 260))
            say("You pressed here, \(clock(m.at, secs: false))", 12, c.ink, CGPoint(x: px, y: 260), .center, bold: true)
            say(clock(a + span, secs: true), 12, c.ink2, CGPoint(x: left + w, y: 260), .trailing)
        }
    }
}
