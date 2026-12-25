import SwiftUI
import UIKit

// MARK: - The living line, on every page
//
// ECGEngine (HeartScreen.swift) keeps the beats; a look says how the line is drawn (PulseLook). Every line runs from the one
// clock, so two on screen beat together.

/// Reads a computer's pulse and hands it over, redrawn as it changes.
struct PulseOf<V: View>: View {
    @ObservedObject var link: MacLink
    let show: (PulseReading) -> V
    init(_ link: MacLink, @ViewBuilder _ show: @escaping (PulseReading) -> V) { self.link = link; self.show = show }
    var body: some View { show(Self.read(link)) }
    static func read(_ l: MacLink) -> PulseReading {
        PulseReading(bpm: l.vitals?.bpm ?? 60, live: l.vitals != nil && !l.reconnecting && l.phase == .ready)
    }
}

/// The line, tapped to open Heart. Where a look has "Feel the Pulse", holding it taps each beat into your thumb.
struct PulseLine: View {
    let reading: PulseReading
    var size: PulseSize = .small
    var height: CGFloat = 40
    let open: () -> Void
    @State private var held = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        PulseTrace(bpm: reading.bpm, live: reading.live, size: size, felt: held)
            .frame(height: size == .home && type >= .accessibility1 ? min(height, 64) : height)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 40) {} onPressingChanged: { p in
                guard Skins.current.extraOn("feel") else { return }
                if p { Task { try? await Task.sleep(for: .milliseconds(300)); if pressing { held = true } } } else { held = false }
                pressing = p
            }
            .accessibilityElement()
            .accessibilityLabel(reading.live ? "Heart, \(reading.number) beats per minute, \(reading.word.lowercased())" : "Heart, no reading")
            .accessibilityHint("Opens Heart").accessibilityAddTraits(.isButton).accessibilityAction { open() }
    }
    @State private var pressing = false
}

/// The line itself.
struct PulseTrace: View {
    var bpm: Double
    var live = true
    var size: PulseSize = .small
    /// Tap each beat into the hand.
    var felt = false
    /// Instead of how hard it's working.
    var color: Color? = nil
    @State private var sweep = Sweep()
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Worn { s in
            let look = s.pulse(size)
            Group {
            if still {
                Canvas { g, box in draw(g, box, look, .still(bpm, flat: !live, span: Double(box.width / look.speed)), nil) }
            } else {
                TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 30 : nil)) { c in
                    Canvas { g, box in
                        let e = Beats.shared.at(c.date, bpm: bpm, flat: !live)
                        sweep.follow(e, width: box.width, speed: look.speed)
                        draw(g, box, look, e, sweep)
                    }
                }
            }
            }
            .background { if let p = look.paper { PulsePaper(paper: p, grid: look.grid, cell: look.cell, dotted: look.dotted) } }
        }
        .task(id: felt && live) {
            guard felt, live else { return }
            var last = -1.0
            while !Task.isCancelled {
                if still { Pulse.beat(bpm: bpm); try? await Task.sleep(for: .seconds(60 / ECGEngine.rate(bpm))); continue }
                let e = Beats.shared.engine
                if let b = e.beats.last(where: { $0.t <= e.now }), b.t > last { if last >= 0 { Pulse.beat(bpm: bpm) }; last = b.t }
                try? await Task.sleep(for: .milliseconds(12))
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ g: GraphicsContext, _ box: CGSize, _ look: PulseLook, _ e: ECGEngine, _ s: Sweep?) {
        guard box.width > 8, box.height > 8 else { return }
        let ink = color ?? look.color ?? (live ? Color.pulse(bpm) : Color.quiet)
        // a spike reaches 6% from the top, and the line rests at 80% of the height (82% when it's small)
        let base = box.height * (size == .small ? 0.82 : 0.80), up = base - box.height * 0.06
        let span = s?.span ?? Double(box.width / look.speed), start = s?.start ?? e.now - span, last = s?.last ?? start - span, lastSpan = s?.lastSpan ?? span
        let pen = s == nil ? span : min(e.now - start, span)
        if let grid = look.grid, look.paper == nil {
            let one = box.width / CGFloat(span) / 5              // a fifth of a second
            var p = Path(), x: CGFloat = 0, y: CGFloat = 0.5
            while x <= box.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: box.height)); x += one }
            while y <= box.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: box.width, y: y)); y += one }
            g.stroke(p, with: .color(grid), lineWidth: 1)
        }
        func path(_ from: Double, _ to: Double, _ zero: Double, _ long: Double) -> Path {
            var pts = e.line(from, to, every: long / Double(box.width) * 0.5).map { CGPoint(x: ($0.t - zero) / long * Double(box.width), y: Double(base) - $0.v * Double(up)) }
            if look.snap > 0 { pts = Self.square(pts, look.snap) }
            var p = Path(); p.addLines(pts); return p
        }
        let style = look.snap > 0 ? StrokeStyle(lineWidth: look.width, lineCap: .square, lineJoin: .miter) : StrokeStyle(lineWidth: look.width, lineCap: .round, lineJoin: .round)
        let w = Double(box.width), fresh = path(start, start + pen, start, span)
        var stale = Path()
        if s != nil {
            let gap = Double(look.gap) / w
            let from = e.flat(after: last + (pen / span + gap) * lastSpan)          // never a beat cut in half
            if from < last + lastSpan { stale = path(from, last + lastSpan, last, lastSpan) }
        }
        // the ends fade to nothing, and the line fades with age: full at the pen, weakest just past the gap
        let edge = Double(look.ends) / w, head = pen / span
        // standing still, the whole line is as strong as its newest part
        func strength(_ age: Double) -> Double { s == nil ? 1 : 1 - (1 - look.old) * min(max(age, 0), 1) }
        func fade(_ a: Double, _ b: Double) -> GraphicsContext.Shading {
            var stops: [Gradient.Stop] = []
            for i in 0...12 {
                let x = a + (b - a) * Double(i) / 12
                let age = x <= head ? head - x : 1 - (x - head)
                let end = edge > 0 ? min(1, min(x, 1 - x) / edge) : 1
                stops.append(.init(color: ink.opacity(strength(age) * max(end, 0)), location: x))
            }
            // the fade at each end needs its own stop, or it's spread along the whole line
            for x in [edge, 1 - edge] where edge > 0 && x > a && x < b {
                let age = x <= head ? head - x : 1 - (x - head)
                stops.append(.init(color: ink.opacity(strength(age)), location: x))
            }
            return .linearGradient(Gradient(stops: stops.sorted { $0.location < $1.location }), startPoint: .zero, endPoint: CGPoint(x: box.width, y: 0))
        }
        for (p, a, b) in [(stale, head, 1.0), (fresh, 0.0, max(head, 0.001))] where !p.isEmpty {
            if look.glow > 0 { g.drawLayer { l in l.addFilter(.blur(radius: look.glow)); l.stroke(p, with: fade(a, b), style: StrokeStyle(lineWidth: look.width * 2, lineCap: .round, lineJoin: .round)) } }
            g.stroke(p, with: fade(a, b), style: style)
        }
        if s != nil, look.dot > 0 {
            let r = look.width * look.dot, at = CGPoint(x: box.width * CGFloat(head), y: base - CGFloat(e.signal(start + pen)) * up)
            let dot = CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)
            g.fill(look.snap > 0 ? Path(dot) : Path(ellipseIn: dot), with: .color(ink))
        }
    }

    /// The line on a grid of whole pixels: across, then up or down, like a screen of its time.
    static func square(_ pts: [CGPoint], _ n: CGFloat) -> [CGPoint] {
        var out: [CGPoint] = [], column = -CGFloat.infinity, high: CGFloat = 0
        for p in pts {
            let x = (p.x / n).rounded() * n, y = (p.y / n).rounded() * n
            if x != column { if let l = out.last { out.append(CGPoint(x: x, y: l.y)) }; out.append(CGPoint(x: x, y: y)); column = x; high = y }
            else if y < high { out.append(CGPoint(x: x, y: y)); high = y }              // keep every spike's tip
        }
        return out
    }
}

/// The screen behind the line: it doesn't change, so it isn't redrawn with it.
private struct PulsePaper: View {
    let paper: Color, grid: Color?, cell: CGFloat, dotted: Bool
    @Environment(\.displayScale) private var scale
    var body: some View {
        Canvas { g, box in
            g.fill(Path(CGRect(origin: .zero, size: box)), with: .color(paper))
            guard let grid, cell > 2 else { return }
            let one = dotted ? 1 : max(1, scale.rounded(.down)) / scale
            var p = Path(), x = cell - 1, y = cell / 2
            while x < box.width { p.move(to: CGPoint(x: x + one / 2, y: 0)); p.addLine(to: CGPoint(x: x + one / 2, y: box.height)); x += cell }
            while y < box.height { p.move(to: CGPoint(x: 0, y: y + one / 2)); p.addLine(to: CGPoint(x: box.width, y: y + one / 2)); y += cell }
            g.stroke(p, with: .color(grid), style: StrokeStyle(lineWidth: one, dash: dotted ? [1, 1] : []))
        }
        .accessibilityHidden(true)
    }
}

/// The one beat clock.
final class Beats {
    static let shared = Beats()
    let engine = ECGEngine()
    private var filled = false
    func at(_ d: Date, bpm: Double, flat: Bool) -> ECGEngine {
        // the first reading: a whole page of beats at its rate, not a flat line that takes ten seconds to fill
        if !flat && !filled { filled = true; for _ in 0..<540 { engine.step(1.0 / 30, bpm: bpm, flat: false) } }
        engine.advance(to: d, bpm: bpm, flat: flat)
        return engine
    }
}

/// One pass of the pen across the page. It holds a whole number of beats, so the page's edges fall between beats.
final class Sweep {
    private(set) var start = 0.0, span = 0.0, last = 0.0, lastSpan = 0.0
    private var width: CGFloat = 0

    func follow(_ e: ECGEngine, width w: CGFloat, speed: CGFloat) {
        guard w > 8 else { return }
        let speed = w > 700 ? speed * 1.57 : speed           // a wide page moves faster, as on the desktop
        if span == 0 || abs(w - width) > 1 || e.now < start || e.now > start + span * 3 {
            // new here, or the page changed shape: fill the line again
            width = w
            let n = beats(e, speed)
            let at = align(e, e.now)
            span = n; start = at <= e.now ? at : at - 60 / e.bpm; lastSpan = n; last = start - n
        }
        while e.now >= start + span {
            last = start; lastSpan = span
            start += span
            let n = beats(e, speed)
            span = n + (align(e, start) - start)
            if span < n * 0.7 || span > n * 1.4 { span = n }
        }
    }
    private func beats(_ e: ECGEngine, _ speed: CGFloat) -> Double {
        let rr = 60 / e.bpm
        return max(1, (Double(width / speed) / rr).rounded()) * rr
    }
    /// The nearest moment that falls 42% of a beat before a spike.
    private func align(_ e: ECGEngine, _ t: Double) -> Double {
        let rr = 60 / e.bpm
        guard let b = e.beats.min(by: { abs($0.t - 0.42 * rr - t) < abs($1.t - 0.42 * rr - t) }) else { return t }
        let at = b.t - 0.42 * rr
        return abs(at - t) <= rr * 0.75 ? at : t
    }
}

extension ECGEngine {
    /// This moment, or if it's inside a beat, the first flat one after it.
    func flat(after t: Double) -> Double {
        var t = t
        for b in beats.sorted(by: { $0.t < $1.t }) {
            let k = sqrt(b.rr)
            if t > b.t - 0.22 && t < b.t + 0.42 * k { t = b.t + 0.42 * k }
        }
        return t
    }
}
