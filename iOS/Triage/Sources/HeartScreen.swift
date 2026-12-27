import SwiftUI
import UIKit

// MARK: - The monitor

/// The computer's own heart trace (Mac: PulseTrace.swift, PC: Ui.cs PulseLine), on the phone: beats sit on one timeline,
/// each a full 60 ÷ bpm after the last, and a new reading moves every beat that hasn't started yet, so the count on the
/// screen is the count in the number. The line is worked out for each point of the screen, not stored in columns, so it's
/// as smooth as the screen, with every spike drawn to its tip. A sweep erases ahead of the pen like a real monitor.
final class ECGEngine {
    static let span = 4.0                       // seconds across the width
    private(set) var beats: [(t: Double, rr: Double)] = []
    private(set) var now = 0.0
    private(set) var bpm = 60.0                 // the computer's reading, as planned
    private var last: Date?
    private var breath = 0.0
    /// Called as each beat passes under the pen (the pulse in your hand).
    var onBeat: ((Double) -> Void)?

    static let dip = 0.023                      // the small dips sit this close to the spike
    static func rate(_ b: Double) -> Double { min(max(b, 30), 220) }

    func advance(to date: Date, bpm target: Double, flat: Bool) { step(min(max(date.timeIntervalSince(last ?? date), 0), 0.25), bpm: target, flat: flat); last = date }

    func step(_ dt: Double, bpm target: Double, flat: Bool) {
        let was = now
        now += dt
        if flat {
            beats.removeAll { $0.t > now + 0.05 }
        } else {
            let b = Self.rate(target)
            if abs(b - bpm) >= 0.5 { bpm = b; beats.removeAll { $0.t > now + 0.3 } }        // what may already be drawn stays
            while (beats.last?.t ?? 0) < now + 1.5 {
                let rr = 60 / bpm
                breath += rr
                let gap = rr * (1 + sin(breath * 2 * .pi / 4.5) * 0.055 + Self.wobble(breath) * 0.03)   // quicker breathing in, slower out, and no two beats quite alike
                beats.append((max((beats.last?.t ?? -9) + gap, now + 0.3), rr))
            }
            for b in beats where b.t > was && b.t <= now { onBeat?(bpm) }
        }
        beats.removeAll { $0.t < now - 16 }                 // two passes of the widest page
    }

    /// Measured against recorded hearts (lead II): a spike under a tenth of a second wide with its two small dips tucked in
    /// close, and a last wave that climbs slowly and drops away faster. A faster heart pulls that wave in (Bazett), and each
    /// breath makes the beats a little taller and shorter.
    /// The same small number, -1 to 1, for the same beat every time it's drawn.
    static func wobble(_ x: Double) -> Double { let s = sin(x * 12.9898) * 43758.5453; return (s - s.rounded(.down)) * 2 - 1 }

    func signal(_ t: Double) -> Double {
        func g(_ x: Double, _ mu: Double, _ l: Double, _ r: Double, _ a: Double) -> Double { let z = (x - mu) / (x < mu ? l : r); return a * exp(-0.5 * z * z) }
        var v = 0.012 * sin(t * 2 * .pi / 6.5)
        for b in beats where b.t > t - 0.75 && b.t < t + 0.3 {
            let d = t - b.t, k = sqrt(b.rr), pr = 0.115 + 0.0375 * min(b.rr, 1.2)
            var beat = g(d, -pr, 0.026, 0.019, 0.12) + g(d, -Self.dip, 0.0055, 0.0055, -0.09) + g(d, 0, 0.0078, 0.0072, 1)
            beat += g(d, Self.dip, 0.0065, 0.0065, -0.20) + g(d, 0.285 * k, 0.075 * k, 0.036 * k, 0.26)
            v += beat * (0.86 + 0.09 * sin(b.t * 2 * .pi / 4.2) + 0.05 * Self.wobble(b.t))          // the tallest reaches the top, never past it
        }
        return v
    }

    /// The line between two moments: a point every `every` seconds, and one exactly on each tip, up and down.
    func line(_ from: Double, _ to: Double, every: Double) -> [(t: Double, v: Double)] {
        guard to > from else { return [] }
        var ts = Array(stride(from: from, to: to, by: every)) + [to]
        ts += beats.flatMap { [$0.t - Self.dip, $0.t, $0.t + Self.dip] }.filter { $0 > from && $0 < to }
        return ts.sorted().map { ($0, signal($0)) }
    }

    /// A still strip of this rhythm (Reduce Motion).
    static func still(_ bpm: Double, flat: Bool, span: Double = 4) -> ECGEngine {
        let e = ECGEngine(); e.bpm = rate(bpm); e.now = span
        if !flat { var t = 0.35; while t < span + 1 { e.beats.append((t, 60 / e.bpm)); t += 60 / e.bpm } }
        return e
    }
}

/// A real heartbeat is two sounds: lub (valves closing, strong) then dub (softer), closer together as it races.
enum Pulse {
    private static let gen = UIImpactFeedbackGenerator(style: .heavy)
    static func beat(bpm: Double) {
        let strength = UserDefaults.standard.object(forKey: "pulse.strength") as? Int ?? 2
        let base = [0.45, 0.7, 1.0][max(0, min(strength, 2))]
        let lub = min(1, base + max(0, bpm - 60) / 400)
        gen.prepare()
        gen.impactOccurred(intensity: lub)
        let gap = 0.3 * sqrt(60 / max(bpm, 40))
        DispatchQueue.main.asyncAfter(deadline: .now() + gap) { gen.impactOccurred(intensity: lub * 0.6) }
    }
}

// MARK: - Heart

/// How hard the computer is working, as a heartbeat, and what's driving it.
struct HeartScreen: View {
    @EnvironmentObject var link: MacLink
    @AppStorage("heart.haptics") private var haptics = false
    @State private var awakeBusy = false
    @State private var width: CGFloat = 0
    @State private var error: String?
    @State private var errorTitle = ""
    @State private var back = false               // "Pulse is back." for a moment after the link returns
    @State private var place: Where?
    enum Where: String, Identifiable { case cpu, memory, space, history, heat; var id: String { rawValue } }

    /// The link dropped (or is finding its way back): what's on screen is the last reading, not a live one.
    private var offline: Bool { link.reconnecting || link.phase != .ready }

    var body: some View {
        Page("Heart", help: "How hard \(Computers.display(link.macName)) is working. Under 100 bpm is calm, 100 to 139 is busy, and 140 and up is working hard. The small mark on each line is where Triage speaks up. Tap a line for what's behind it.",
             head: false, plain: true) {
            let m = model
            Worn { s in if let own = s.heart(m) { own } else { HeartLayout(m: m) } }
        } items: {
            Button { haptics.toggle() } label: {
                Icon(haptics ? "hand.tap.fill" : "hand.tap").type(.title3.weight(.regular)).foregroundStyle(haptics ? Color.phosphor : Color.ink).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Feel the pulse").accessibilityValue(haptics ? "On" : "Off").accessibilityAddTraits(haptics ? .isSelected : [])
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationDestination(item: $place) { p in
            switch p {
            case .cpu: AppsScreen(sort: "cpu")
            case .memory: AppsScreen(sort: "mem")
            case .space: SpaceScreen()
            case .history: HistoryScreen()
            case .heat: ReportScreen.sensors
            }
        }
        // back from no signal: one firm lub-dub, and the line says so for a moment
        .onChange(of: offline) { was, now in
            guard was, !now else { return }
            Pulse.beat(bpm: 90)
            back = true
            Task { try? await Task.sleep(for: .seconds(3)); back = false }
        }
        .trouble($error, errorTitle)
    }

    private var model: HeartModel {
        let v = link.vitals, r = PulseReading(bpm: v?.bpm ?? 60, live: v != nil && !offline)
        return HeartModel(
            computer: Computers.display(link.macName), sentence: sentence, pulse: r,
            line: { h in AnyView(PulseTrace(bpm: r.bpm, live: r.live, size: .heart, felt: haptics).frame(height: h)) },
            lines: v.map(lines) ?? [], health: offline ? nil : v?.health, uptime: offline ? nil : v?.uptime, history: v?.bpmHistory ?? [],
            awake: Binding(get: { link.vitals?.keepAwake ?? false }, set: { keepAwake($0) }), canAwake: !awakeBusy && !offline && link.canEdit,
            openHistory: { place = .history }, openHeat: { place = .heat }, vitals: v, width: width)
    }

    private func keepAwake(_ on: Bool) {
        awakeBusy = true
        Task {
            do { try await link.setKeepAwake(on) } catch {
                errorTitle = on ? "Couldn't keep \(link.macName) awake" : "Couldn't let \(link.macName) sleep again"
                self.error = error.localizedDescription
            }
            awakeBusy = false
        }
    }

    /// The cause in plain words, or that all is well.
    private var sentence: String {
        let name = Computers.display(link.macName)
        guard let v = link.vitals else { return "Listening for a heartbeat…" }
        if offline { return "Lost the signal from \(name). The last reading was \(Fmt.stamp(v.t))." }
        if back { return "Pulse is back." }
        guard v.factors?.isEmpty == false else { return "\(HomeWords.pulse(v.bpm))." }
        let strained = (v.factors ?? []).filter { HeartWords.needsYou(v, $0) }
        guard let worst = strained.max(by: { $0.stress < $1.stress }) else { return "Nothing is working hard." }
        switch worst.id {
        case "cpu": return worst.cause.map { "\($0) is keeping the processor busy." } ?? "The processor is working hard."
        case "mem": return worst.cause.map { "Memory is nearly full. \($0) is using the most." } ?? "Memory is nearly full."
        case "disk": return "Storage is \(100 - Int(v.diskFreeFraction * 100))% full."
        case "thermal": return "It's running warm. Give it some air, or quit something heavy."
        case "battery": return "The battery is getting low. Time for the charger."
        default: return "\(HomeWords.pulse(v.bpm))."
        }
    }

    private func lines(_ v: Vitals) -> [HeartModel.Line] {
        var out: [HeartModel.Line] = (v.factors ?? []).filter { $0.id != "battery" || v.battery == nil }.map { line(v, $0) }
        if let b = v.battery {
            let how: [String?] = [b.charging ? "Charging" : b.onAC ? "Plugged in" : "Not plugged in", b.health.flatMap { $0 > 0 ? "health \(Int($0))%" : nil }, b.cycles.flatMap { $0 > 0 ? "\($0) cycles" : nil }]
            let tone: Meter.Tone = b.onAC || b.percent >= 20 ? .plain : b.percent <= 10 ? .warn : .busy
            out.append(HeartModel.Line(id: "battery", title: "Battery", value: "\(Int(b.percent))%", who: how.compactMap { $0 }.joined(separator: ", "), meter: Meter(fraction: b.percent / 100, mark: 0.1, tone: tone)) { place = .cpu })
        }
        return out
    }
    private func line(_ v: Vitals, _ f: Factor) -> HeartModel.Line {
        let warm = HeartWords.needsYou(v, f)
        let full = f.id == "disk" ? 1 - v.diskFreeFraction : f.id == "mem" ? v.memFraction : f.stress
        let to: Where = f.id == "disk" ? .space : f.id == "mem" ? .memory : f.id == "thermal" ? .heat : .cpu
        let who = f.cause.flatMap { $0.isEmpty ? nil : "\($0) is using the most" } ?? ""
        let mark: Double? = f.id == "disk" || f.id == "mem" ? 0.9 : nil
        let tone: Meter.Tone = !warm ? .plain : f.stress >= 0.9 ? .warn : .busy
        return HeartModel.Line(id: f.id, title: f.label, value: f.reading, who: who, meter: Meter(fraction: full, mark: mark, tone: tone)) { place = to }
    }
}

/// The shared arrangement of Heart.
struct HeartLayout: View {
    let m: HeartModel
    private var pad: CGFloat { Skins.tokens.pad }

    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    if wide { HStack(alignment: .bottom, spacing: 16) { Headline(m.sentence, small: true); Spacer(minLength: 0); number } }
                    else { Headline(m.sentence, small: true); number }
                }
                .padding(.horizontal, pad)
                m.line(wide ? 160 : 140).accessibilityHidden(true)
                Text("One square is a fifth of a second.").type(.footnote).foregroundStyle(Color.quiet).padding(.horizontal, pad)
            }
            if wide {
                HStack(alignment: .top, spacing: 16) { driving; VStack(spacing: 16) { recent; awake } }.padding(.horizontal, pad)
            } else { Group { driving; recent; awake }.padding(.horizontal, pad) }
            Worn { s in if let x = s.heartExtra(m) { x } }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { more }
                VStack(spacing: 10) { more }
            }
            .buttonStyle(MainButton(kind: .soft)).padding(.horizontal, pad).frame(maxWidth: 560)
        }
    }

    private var number: some View {
        Worn { $0.bigNumber(m.pulse.number, unit: "bpm", word: m.pulse.live ? m.pulse.word : nil) }
            .accessibilityElement(children: .ignore).accessibilityLabel(m.pulse.live ? "Heart, \(m.pulse.number) beats per minute, \(m.pulse.word.lowercased())" : "Heart, no reading")
    }
    @ViewBuilder private var more: some View {
        Button("Health History", action: m.openHistory)
        Button("Temperatures", action: m.openHeat)
    }

    @ViewBuilder private var driving: some View {
        if !m.lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                GroupLabel("What's driving it")
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(m.lines) { l in
                            Button(action: l.go) { LevelRow(title: l.title, value: l.value, who: l.who, meter: l.meter) }.buttonStyle(RowPress())
                                .modifier(Placed(first: l.id == m.lines.first?.id, last: l.id == m.lines.last?.id))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var recent: some View {
        let h = m.history.filter { $0 > 0 }
        if h.count > 5 || m.health != nil || m.uptime != nil {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    if h.count > 5, let low = h.min(), let high = h.max() {
                        HStack { Text(h.count >= 55 ? "Last 90 seconds" : "Just now").type(.headline); Spacer(); Text("\(Int(low.rounded())) to \(Int(high.rounded())) bpm").type(.footnote.monospacedDigit()).foregroundStyle(Color.quiet) }
                        SparkLine(values: h).stroke(Color.phosphor, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)).frame(height: 44).accessibilityHidden(true)
                    }
                    if let s = m.health { VStack(alignment: .leading, spacing: 4) { Text("Health \(s) of 100").type(.headline); MeterBar(Double(s) / 100) } }
                    if let u = m.uptime { Text("On for \(Fmt.long(u))").type(.headline) }
                }
            }
        }
    }

    private var awake: some View {
        Card {
            Toggle(isOn: m.awake) {
                VStack(alignment: .leading, spacing: 1) { Text("Keep Awake"); Text("So you can reach it from anywhere").type(.footnote).foregroundStyle(Color.quiet) }
            }
            .disabled(!m.canAwake)
        }
    }
}

struct SparkLine: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard values.count > 1, let a = values.min(), let b = values.max() else { return p }
        let span = max(b - a, 6), mid = (a + b) / 2, step = r.width / CGFloat(values.count - 1)
        p.addLines(values.enumerated().map { i, v in CGPoint(x: r.minX + step * CGFloat(i), y: r.midY - r.height * CGFloat((v - mid) / span)) })
        return p
    }
}

/// What needs you, by the same rules as Home: the heart monitor never worries about something Home calls fine.
enum HeartWords {
    static func needsYou(_ v: Vitals, _ f: Factor) -> Bool {
        switch f.id {
        case "disk": return v.diskFreeFraction <= 0.1
        case "battery": return v.battery.map { $0.percent < 20 && !$0.onAC } ?? (f.stress >= 0.75)
        default: return f.stress >= 0.75
        }
    }
}
