import SwiftUI
import UIKit

// MARK: - The monitor

/// A bedside-monitor trace: the beat timeline integrates bpm over time (so speeding up never
/// jumps), each beat is a Gaussian PQRST complex with Bazett-scaled QT, and a sweep bar erases
/// ahead of the pen like a real phosphor screen.
final class ECGEngine {
    var phase = 0.0                   // position inside the current beat, 0..1
    var shownBPM = 60.0               // eased toward the Mac's reading
    var samples: [Double]             // one per column, written by the sweep
    var cursor = 0.0                  // sweep position in columns
    var last: Date?
    var haptics = false

    init(columns: Int = 600) { samples = Array(repeating: 0, count: columns) }

    func advance(to now: Date, bpm target: Double, columns: Int, flat: Bool) {
        if samples.count != columns { samples = Array(repeating: 0, count: max(columns, 2)); cursor = 0 }
        let dt = min(max(now.timeIntervalSince(last ?? now), 0), 0.1)
        last = now
        // ~4 s for 60→160 bpm: the heart climbs gradually, the way the brand doc says
        shownBPM += (max(target, 30) - shownBPM) * min(1, dt * 0.9)
        let secondsAcross = 4.0
        let colsPerSec = Double(columns) / secondsAcross
        var steps = dt * colsPerSec
        let perStep = 1 / colsPerSec
        while steps > 0 {
            let s = min(steps, 1)
            let beatLen = 60 / shownBPM
            let from = phase, width = perStep / beatLen
            phase += s * perStep / beatLen
            samples[Int(cursor) % columns] = flat ? jitter() : Self.column(from - (cursor - floor(cursor)) * width, width, bpm: shownBPM) + jitter()
            if phase >= 1 {
                phase -= 1
                // the Mac's pulse in your hand: soft at rest, firmer when it's working hard
                if !flat && haptics { Pulse.beat(bpm: shownBPM) }
            }
            cursor += s
            if cursor >= Double(columns) { cursor -= Double(columns) }
            steps -= s
        }
    }

    private func jitter() -> Double { Double.random(in: -0.012...0.012) }

    static func g(_ x: Double, _ mu: Double, _ sigma: Double, _ a: Double) -> Double {
        a * exp(-pow(x - mu, 2) / (2 * sigma * sigma))
    }

    /// One column of the trace, from the moment it starts and how much of a beat it covers. The spike is thinner than a
    /// column, so columns are counted from its tip: every beat is drawn the same, with one sharp point.
    static func column(_ start: Double, _ width: Double, bpm: Double) -> Double {
        let tip = 0.29, p = tip + floor((start + width - tip) / width + 1e-6) * width
        return pqrst(p - floor(p), bpm: bpm)
    }

    /// One heartbeat. Faster hearts shorten the QT interval (Bazett), so T creeps toward QRS.
    static func pqrst(_ p: Double, bpm: Double) -> Double {
        let rr = 60 / bpm
        let qtScale = sqrt(rr)              // QT ∝ √RR
        let tPos = 0.30 + 0.24 * qtScale
        return g(p, 0.14, 0.022, 0.10)
            + g(p, 0.265, 0.007, -0.12)
            + g(p, 0.29, 0.008, 1.0)
            + g(p, 0.315, 0.009, -0.24)
            + g(p, tPos, 0.045 * qtScale, 0.28)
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
                Canvas { g, size in still(g, size) }
            } else {
                // 30 frames a second is plenty for a 4-second sweep, and spares the battery on 120 Hz screens
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                    Canvas { g, size in
                        engine.haptics = haptics
                        engine.advance(to: ctx.date, bpm: flat ? 60 : bpm, columns: max(Int(size.width / 2), 60), flat: flat)
                        draw(g, size, samples: engine.samples, cursor: Int(engine.cursor))
                    }
                }
            }
        }
        // a still trace can still beat in your hand
        .task(id: reduceMotion && haptics && !flat) {
            guard reduceMotion && haptics && !flat else { return }
            while !Task.isCancelled {
                let b = max(engine.shownBPM, 30)
                Pulse.beat(bpm: b)
                try? await Task.sleep(for: .seconds(60 / b))
            }
        }
        .onChange(of: bpm, initial: true) { _, b in if reduceMotion { engine.shownBPM = max(b, 30) } }
        .accessibilityLabel(flat ? "Flat line" : "Heart rate \(Int(bpm)) beats per minute")
    }

    private func still(_ g: GraphicsContext, _ size: CGSize) {
        let cols = max(Int(size.width / 2), 60)
        let beat = 60 / max(flat ? 60 : bpm, 30), across = 4.0
        let samples = (0..<cols).map { i -> Double in
            guard !flat else { return 0 }
            let t = Double(i) / Double(cols) * across
            let a = t.truncatingRemainder(dividingBy: beat) / beat
            return ECGEngine.column(a, across / Double(cols) / beat, bpm: bpm)
        }
        draw(g, size, samples: samples, cursor: nil)
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, samples: [Double], cursor: Int?) {
        let p = ThemeModel.current
        let cols = samples.count
        guard cols > 1 else { return }
        let step = size.width / CGFloat(cols - 1)
        let mid = size.height * 0.62
        let amp = size.height * 0.5
        let gap = 10                     // erased columns ahead of the pen

        // faint grid, like monitor paper
        var grid = Path()
        if !plain {
        stride(from: 0, through: size.width, by: 24).forEach { x in grid.move(to: .init(x: x, y: 0)); grid.addLine(to: .init(x: x, y: size.height)) }
        stride(from: 0, through: size.height, by: 24).forEach { y in grid.move(to: .init(x: 0, y: y)); grid.addLine(to: .init(x: size.width, y: y)) }
        g.stroke(grid, with: .color(color.opacity(0.06)), lineWidth: 0.5)
        }

        var path = Path()
        var pen = false
        for i in 0..<cols {
            if let cur = cursor {
                let ahead = (i - cur + cols) % cols
                if ahead > 0 && ahead <= gap { pen = false; continue }
            }
            let pt = CGPoint(x: CGFloat(i) * step, y: mid - CGFloat(samples[i]) * amp)
            if pen { path.addLine(to: pt) } else { path.move(to: pt); pen = true }
        }
        // glow only where the theme glows (Triage, Phosphor), then the bright line
        if p.glow && !plain {
            g.drawLayer { l in
                l.addFilter(.blur(radius: 6))
                l.stroke(path, with: .color(color.opacity(0.7)), style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        g.stroke(path, with: .color(color), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
        // the pen head: card-colored with a ring in the trace color, so it shows on light themes too
        if let cur = cursor, !plain {
            let head = CGPoint(x: CGFloat(cur % cols) * step, y: mid - CGFloat(samples[max(cur - 1, 0) % cols]) * amp)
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
