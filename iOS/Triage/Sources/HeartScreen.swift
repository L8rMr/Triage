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
                let gap = rr * (1 + sin(breath * 2 * .pi / 4.5) * 0.02)                       // breathing, and no more than that
                beats.append((max((beats.last?.t ?? -9) + gap, now + 0.3), rr))
            }
            for b in beats where b.t > was && b.t <= now { onBeat?(bpm) }
        }
        beats.removeAll { $0.t < now - Self.span - 1 }
    }

    /// Lead II, from smooth bumps around each spike. The faster the heart, the closer the last bump tucks in (Bazett).
    func signal(_ t: Double) -> Double {
        func g(_ x: Double, _ mu: Double, _ s: Double, _ a: Double) -> Double { let z = (x - mu) / s; return a * exp(-0.5 * z * z) }
        var v = 0.012 * sin(t * 2 * .pi / 6.5)
        for b in beats where b.t > t - 0.75 && b.t < t + 0.3 {
            let d = t - b.t, qt = 0.40 * sqrt(b.rr), pr = 0.12 + 0.05 * min(b.rr, 1.2) / 1.2
            v += g(d, -pr, 0.024, 0.11) + g(d, -0.032, 0.009, -0.11) + g(d, 0, 0.011, 1.0) + g(d, 0.032, 0.011, -0.24) + g(d, qt * 0.66, qt * 0.12, 0.28)
        }
        return v
    }

    /// The line between two moments: a point every `every` seconds, and one exactly on each tip, up and down.
    func line(_ from: Double, _ to: Double, every: Double) -> [(t: Double, v: Double)] {
        guard to > from else { return [] }
        var ts = Array(stride(from: from, to: to, by: every)) + [to]
        ts += beats.flatMap { [$0.t - 0.032, $0.t, $0.t + 0.032] }.filter { $0 > from && $0 < to }
        return ts.sorted().map { ($0, signal($0)) }
    }

    /// A still strip of this rhythm (Reduce Motion).
    static func still(_ bpm: Double, flat: Bool) -> ECGEngine {
        let e = ECGEngine(); e.bpm = rate(bpm); e.now = span
        if !flat { var t = 0.35; while t < span + 1 { e.beats.append((t, 60 / e.bpm)); t += 60 / e.bpm } }
        return e
    }
}

struct ECGView: View {
    var bpm: Double
    var color: Color
    var flat = false
    var haptics = false
    /// Just the line, on the page itself: no monitor paper, no glow, no pen.
    var plain = false
    @State private var engine = ECGEngine()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                // Reduce Motion: a still strip of the current rhythm, redrawn only when the reading changes
                Canvas { g, size in draw(g, size, .still(bpm, flat: flat), moving: false) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { ctx in
                    Canvas { g, size in
                        engine.onBeat = haptics && !flat ? { Pulse.beat(bpm: $0) } : nil
                        engine.advance(to: ctx.date, bpm: bpm, flat: flat)
                        draw(g, size, engine, moving: true)
                    }
                }
            }
        }
        // a still trace can still beat in your hand
        .task(id: reduceMotion && haptics && !flat) {
            guard reduceMotion && haptics && !flat else { return }
            while !Task.isCancelled {
                let b = ECGEngine.rate(bpm)
                Pulse.beat(bpm: b)
                try? await Task.sleep(for: .seconds(60 / b))
            }
        }
        .accessibilityLabel(flat ? "Flat line" : "Heart rate \(Int(bpm)) beats per minute")
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, _ e: ECGEngine, moving: Bool) {
        let p = ThemeModel.current, span = ECGEngine.span
        guard size.width > 4, size.height > 4 else { return }
        let mid = size.height * 0.62, amp = size.height * 0.52
        let pass = moving ? floor(e.now / span) * span : 0
        let pen = moving ? (e.now - pass) / span : 1, gap = 0.055
        let every = span / Double(size.width) * 0.5                  // half a point

        // faint grid, like monitor paper
        if !plain {
            var grid = Path()
            stride(from: 0, through: size.width, by: 24).forEach { x in grid.move(to: .init(x: x, y: 0)); grid.addLine(to: .init(x: x, y: size.height)) }
            stride(from: 0, through: size.height, by: 24).forEach { y in grid.move(to: .init(x: 0, y: y)); grid.addLine(to: .init(x: size.width, y: y)) }
            g.stroke(grid, with: .color(color.opacity(0.06)), lineWidth: 0.5)
        }

        var path = Path()
        func add(_ from: Double, _ to: Double, _ start: Double) {
            path.addLines(e.line(from, to, every: every).map { CGPoint(x: ($0.t - start) / span * size.width, y: mid - $0.v * amp) })
        }
        add(pass, pass + pen * span, pass)                                        // this pass, up to the pen
        if pen + gap < 1 { add(pass - span + (pen + gap) * span, pass, pass - span) }     // the last one, ahead of it
        // glow only where the theme glows (Triage, Phosphor), then the bright line
        if p.glow && !plain {
            g.drawLayer { l in
                l.addFilter(.blur(radius: 6))
                l.stroke(path, with: .color(color.opacity(0.7)), style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        g.stroke(path, with: .color(color), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
        // the pen head: card-colored with a ring in the trace color, so it shows on light themes too
        if moving, !plain {
            let head = CGPoint(x: pen * size.width, y: mid - e.signal(e.now) * amp)
            let dot = Path(ellipseIn: CGRect(x: head.x - 3, y: head.y - 3, width: 6, height: 6))
            g.fill(dot, with: .color(p.card))
            g.stroke(dot, with: .color(color), lineWidth: 1.5)
        }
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

// MARK: - Heart screen

struct HeartScreen: View {
    @EnvironmentObject var link: MacLink
    @AppStorage("heart.haptics") private var haptics = false
    @State private var awakeBusy = false
    @State private var width: CGFloat = 0
    @State private var error: String?
    @State private var errorTitle = ""
    @State private var back = false               // "Pulse is back." for a moment after the link returns
    @ScaledMetric(relativeTo: .largeTitle) private var hero: CGFloat = 64
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The link dropped (or is finding its way back): what's on screen is the last reading, not a live one.
    private var offline: Bool { link.reconnecting || link.phase != .ready }

    var body: some View {
        ScrollView {
            if let v = link.vitals {
                // Open iPhone Duo / iPad: monitor and vitals side by side. Closed: stacked.
                Group {
                    if width > 720 {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 16) { monitor(v); battery(v) }
                            VStack(spacing: 16) { factors(v); topApps(v) }
                        }
                    } else {
                        VStack(spacing: 16) { monitor(v); factors(v); battery(v); topApps(v) }
                    }
                }
                .padding(16)
            } else {
                // first load: the same flat trace a monitor shows before the leads are on
                VStack(spacing: 12) {
                    ECGView(bpm: 60, color: .phosphor, flat: true).frame(height: 120)
                    Text("Listening for a heartbeat…").font(.callout).foregroundStyle(Color.quiet)
                }
                .padding(.top, 60).padding(.horizontal, 16)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollBounceBehavior(.basedOnSize)
        .themeBackdrop()
        .navigationTitle("Heart Monitor")
        .whose(Computers.display(link.macName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { haptics.toggle() } label: {
                    Label(haptics ? "Pulse on" : "Feel pulse", systemImage: haptics ? "hand.tap.fill" : "hand.tap")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityAddTraits(haptics ? .isSelected : [])
            }
        }
        // back from LEADS OFF: one firm lub-dub, and the line says so for a moment
        .onChange(of: offline) { was, now in
            guard was, !now else { return }
            Pulse.beat(bpm: 90)
            back = true
            Task { try? await Task.sleep(for: .seconds(3)); back = false }
        }
        .alert(errorTitle, isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func monitor(_ v: Vitals) -> some View {
        let c = offline ? Color.amber : Color.pulse(v.bpm)
        let glow = ThemeModel.current.glow && !offline
        return Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(offline ? "No signal" : HomeWords.pulse(v.bpm)).font(.headline)
                            .foregroundStyle(offline ? Color.amber : Color.primary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(offline ? "---" : "\(Int(v.bpm.rounded()))")
                                .font(.hero(hero))
                                .contentTransition(.numericText(value: v.bpm))
                                .foregroundStyle(c)
                                .shadow(color: glow ? c.opacity(0.5) : .clear, radius: glow ? 12 : 0)
                                .minimumScaleFactor(0.6).lineLimit(1)
                            Text("bpm").font(.subheadline).foregroundStyle(Color.quiet)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(offline ? "Leads off. No live reading." : "Heart rate \(Int(v.bpm.rounded())) beats per minute")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        if let h = v.health, !offline { Text("Health \(h) of 100").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet) }
                        if let u = v.uptime, !offline { Text("On for \(Fmt.span(u))").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet) }
                    }
                }
                .padding(16)
                ECGView(bpm: v.bpm, color: c, flat: offline, haptics: haptics && !offline)
                    .frame(height: typeSize >= .accessibility1 ? 110 : 150)
                    .padding(.bottom, 12)
                diagnosisLine(v)
                    .font(.callout).foregroundStyle(.primary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.bottom, 14)
                if !offline, let f = needs(v) {
                    Group {
                        if f.id == "disk" { NavigationLink("Free Up Space") { SpaceScreen() } }
                        else if f.id == "cpu" || f.id == "mem" { NavigationLink("See Running Apps") { AppsScreen(sort: f.id) } }
                    }
                    .buttonStyle(MainButton()).padding(.horizontal, 16).padding(.bottom, 16)
                }
                Divider().overlay(ThemeModel.current.stroke.opacity(0.5))
                Toggle(isOn: Binding(get: { v.keepAwake ?? false }, set: { on in
                    awakeBusy = true
                    Task {
                        do { try await link.setKeepAwake(on) } catch {
                            errorTitle = on ? "Couldn't keep \(link.macName) awake" : "Couldn't let \(link.macName) sleep again"
                            self.error = error.localizedDescription
                        }
                        awakeBusy = false
                    }
                })) {
                    Label("Keep Awake", systemImage: "cup.and.saucer")
                }
                .disabled(awakeBusy || offline)
                .padding(16)
            }
        }
    }

    @ViewBuilder private func diagnosisLine(_ v: Vitals) -> some View {
        if offline {
            Text("Lost the signal from \(link.macName). Last reading \(Date(timeIntervalSince1970: v.t), style: .relative) ago.")
                .foregroundStyle(Color.amber)
        } else if back {
            Text("Pulse is back.")
        } else {
            Text(diagnosis(v) ?? " ")
        }
    }

    private func needs(_ v: Vitals) -> Factor? { (v.factors ?? []).filter { HeartWords.needsYou(v, $0) }.max { $0.stress < $1.stress } }

    /// The cause in plain words, and what to do.
    private func diagnosis(_ v: Vitals) -> String? {
        guard v.factors?.isEmpty == false else { return nil }
        guard let worst = needs(v) else { return "Doing well. Nothing here needs you." }
        switch worst.id {
        case "cpu": return worst.cause.map { "\($0) is keeping the processor busy." } ?? "The processor is working hard."
        case "mem": return worst.cause.map { "Memory is nearly full. \($0) is using the most." } ?? "Memory is nearly full."
        case "disk": return "Storage is \(100 - Int(v.diskFreeFraction * 100))% full."
        case "thermal": return "It's running warm. Give it some air, or quit something heavy."
        case "battery": return "The battery is getting low. Time for the charger."
        default: return nil
        }
    }

    private func factors(_ v: Vitals) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("What it's made of").font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
                ForEach(v.factors ?? []) { f in
                    VStack(alignment: .leading, spacing: 6) {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                Text(f.label).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(f.reading).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet).lineLimit(1)
                            }
                            // large text: stack it instead of squeezing
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.label).font(.subheadline.weight(.semibold))
                                Text(f.reading).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                            }
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                VitalFill(stress: HeartWords.needsYou(v, f) ? f.stress : 0).frame(width: max(4, geo.size.width * f.stress)).clipShape(Capsule())
                            }
                        }
                        .frame(height: 5)
                        if let c = f.cause, !c.isEmpty, f.stress > 0.3 { Text("Mostly \(c)").font(.subheadline).foregroundStyle(Color.quiet).lineLimit(1) }
                    }
                    .animation(.easeInOut(duration: 0.6), value: f.stress)
                }
            }
        }
    }

    @ViewBuilder private func battery(_ v: Vitals) -> some View {
        if let b = v.battery {
            Card {
                HStack(spacing: 14) {
                    Image(systemName: b.charging ? "battery.100percent.bolt" : b.percent < 20 ? "battery.25percent" : "battery.75percent")
                        .font(.title2).foregroundStyle(b.percent < 20 && !b.onAC ? Color.coral : Color.phosphor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(b.percent))% · \(b.charging ? "Charging" : b.onAC ? "Plugged in" : "On battery")").font(.subheadline.weight(.semibold))
                        Text([b.health.flatMap { $0 > 0 ? "Health \(Int($0))%" : nil },
                              b.cycles.flatMap { $0 > 0 ? "\($0) cycles" : nil },
                              b.minutesLeft.flatMap { $0 > 0 ? "\($0 / 60)h \($0 % 60)m left" : nil }]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Color.quiet)
                    }
                }
            }
        }
    }

    private func topApps(_ v: Vitals) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Working hardest").font(.subheadline.weight(.semibold)).foregroundStyle(Color.quiet)
                ForEach(Array((v.top ?? []).prefix(5))) { a in
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(a.name).font(.subheadline).lineLimit(1)
                            Spacer()
                            Text(Fmt.pct(a.cpu)).font(.subheadline.monospacedDigit())
                            Text(Fmt.mem(a.memory)).font(.caption.monospacedDigit()).foregroundStyle(Color.quiet).frame(minWidth: 72, alignment: .trailing)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).font(.subheadline)
                            Text("\(Fmt.pct(a.cpu)) · \(Fmt.mem(a.memory))").font(.caption.monospacedDigit()).foregroundStyle(Color.quiet)
                        }
                    }
                }
            }
        }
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
