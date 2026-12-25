import SwiftUI
import AppKit

/// The heartbeat itself, as a function of time, so it's exact at any size and any rate. The same in every app and every theme.
enum PulseShape {
    /// `t`: seconds from the tall spike. `rr`: seconds between beats.
    static func beat(_ t: Double, _ rr: Double) -> Double {
        // measured against recorded hearts (lead II): a spike under a tenth of a second wide with its two small dips
        // tucked in close, and a last wave that climbs slowly and drops away faster
        func g(_ c: Double, _ l: Double, _ r: Double) -> Double { let z = (t - c) / (t < c ? l : r); return exp(-0.5 * z * z) }
        let k = rr.squareRoot(), pr = 0.115 + 0.0375 * min(rr, 1.2)                 // a slower heart waits longer before the spike
        let small = 0.12 * g(-pr, 0.026, 0.019) - 0.09 * g(-0.0235, 0.0055, 0.0055)
        return small + g(0, 0.0078, 0.0072) - 0.20 * g(0.0225, 0.0065, 0.0065) + 0.26 * g(0.285 * k, 0.075 * k, 0.036 * k)
    }
    /// Where the spike sits in its beat's share of the line: the edges then fall on the flat part.
    static let at = 0.42
    /// One pass holds whole beats, as near the asked speed as they allow.
    static func beats(_ width: Double, _ speed: Double, _ rr: Double) -> Int { max(1, Int((width / (speed * rr)).rounded())) }

    /// If the old line would start inside a bump or the spike, the seconds until it's flat again. `since`: from the nearest spikes.
    static func untilFlat(_ since: Double, _ rr: Double) -> Double {
        let k = rr.squareRoot(), pr = 0.115 + 0.0375 * min(rr, 1.2)
        let busy = [(-pr - 0.065, -pr + 0.05), (-0.045, 0.05), (0.285 * k - 0.19 * k, 0.285 * k + 0.095 * k)]
        var t = since, moved = 0.0
        for (a, b) in busy {
            if t > rr + a { t -= rr }
            if t > a, t < b { moved += b - t; t = b }
        }
        return moved
    }
}

/// The sweeping heart trace, at the computer's own rate. Each pass is drawn once; Core Animation moves the write head on the
/// graphics chip, so the processor does almost nothing in between. The skin picks the weight, the gap, and how it fades.
struct PulseLine: View {
    var bpm: Double
    var color: Color
    var place: PulseStyle.Place = .chip

    var body: some View {
        let style = Skins.current.pulse(place)
        Group {
            if Shots.active { StillPulse(bpm: bpm, color: color, style: style, sweeping: true) }
            else if ThemeStore.shared.reduceMotion { StillPulse(bpm: (bpm / 3).rounded() * 3, color: color, style: style, sweeping: false) }
            else { PulseLayerView(bpm: bpm, color: NSColor(color), style: style) }
        }
        .accessibilityElement()
        .accessibilityLabel("Heart, \(Int(bpm.rounded())) beats per minute, \(Beats.word(bpm).lowercased())")
    }
}

/// The line standing still: Reduce Motion (whole, with no gap and no tip), and pictures (caught between two beats).
private struct StillPulse: View {
    let bpm: Double, color: Color, style: PulseStyle, sweeping: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = Double(size.width), h = size.height, rr = 60 / min(max(bpm, 35), 200)
            guard w > 8, h > 4 else { return }
            let n = PulseShape.beats(w, Double(style.speed ?? size.width / 3), rr), per = w / Double(n), k = rr.squareRoot()
            let base = h * style.base, amp = base - h * style.top
            func y(_ x: Double) -> CGFloat {
                let b = x / per, whole = b.rounded(.down)
                var v = 0.0
                for i in -1...1 { v += PulseShape.beat((b - whole - Double(i) - PulseShape.at) * rr, rr) }
                return base - amp * CGFloat(v)
            }
            if let grid = style.grid {
                let q = per / rr / 5
                var p = Path()
                for a in stride(from: q, to: w, by: q) { p.addRect(CGRect(x: a.rounded(), y: 0, width: 1, height: h)) }
                for b in stride(from: q, to: Double(h) - 3, by: q) { p.addRect(CGRect(x: 0, y: b.rounded(), width: w, height: 1)) }
                ctx.fill(p, with: .color(grid))
            }
            let head = (max(1, (Double(n) * 0.6).rounded()) - 1 + PulseShape.at + 0.4 * k / rr) * per
            func fade(_ x: Double) -> Double { sweeping ? 1 - (1 - style.old) * ((x <= head ? head - x : head - x + w) / w) : 1 }
            let end = Double(style.endFade) / w
            var stops: [Gradient.Stop] = []
            if end > 0 { stops += [.init(color: color.opacity(0), location: 0)] }
            stops.append(.init(color: color.opacity(fade(end * w)), location: end))
            if sweeping, head < w - 20 {
                stops += [.init(color: color, location: head / w), .init(color: color.opacity(style.old), location: head / w + 0.0001)]
            }
            stops.append(.init(color: color.opacity(fade(w - end * w)), location: 1 - end))
            if end > 0 { stops.append(.init(color: color.opacity(0), location: 1)) }
            let ink = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))

            func run(_ a: Double, _ b: Double) {
                guard b - a > 1 else { return }
                if style.snap > 0 { ctx.fill(PulsePixels.path(from: a, to: b, cell: style.snap, height: h, y: y), with: ink); return }
                var p = Path(); p.move(to: CGPoint(x: a, y: y(a)))
                for x in stride(from: a + 0.5, through: b, by: 0.5) { p.addLine(to: CGPoint(x: x, y: y(x))) }
                ctx.stroke(p, with: ink, style: StrokeStyle(lineWidth: style.width, lineCap: .round, lineJoin: .round))
            }
            if style.glow > 0 { ctx.addFilter(.shadow(color: color.opacity(0.7), radius: style.glow)) }
            guard sweeping else { run(0, w); return }
            run(0, head)
            let from = head + Double(style.gap)
            run(from + PulseShape.untilFlat(((from / per).truncatingRemainder(dividingBy: 1) - PulseShape.at) * rr, rr) / rr * per, w)
            if style.dot > 0 {
                let r = style.snap > 0 ? style.snap : style.width * style.dot, c = CGPoint(x: head, y: y(head))
                let box = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                ctx.fill(style.snap > 0 ? Path(box) : Path(ellipseIn: box), with: .color(color))
            }
        }
    }
}

/// The line laid in square pixels: each column filled from where the line comes in to where it leaves, so it never breaks.
enum PulsePixels {
    static func path(from a: Double, to b: Double, cell: CGFloat, height: CGFloat, y: (Double) -> CGFloat) -> Path {
        var p = Path(), last: CGFloat?
        let c = Double(cell)
        for col in Int(a / c)..<max(Int(a / c) + 1, Int(b / c)) {
            var lo = CGFloat.infinity, hi = -CGFloat.infinity
            for s in 0...6 { let v = y((Double(col) + Double(s) / 6) * c); lo = min(lo, v); hi = max(hi, v) }
            var top = (lo / cell).rounded(.down) * cell
            var bottom = (hi / cell).rounded(.down) * cell + cell
            // a slow slope is one pixel thick, not two
            if bottom - top <= cell * 2, abs(hi - lo) < cell * 0.6 { let m = (((lo + hi) / 2) / cell).rounded(.down) * cell; top = m; bottom = m + cell }
            if let l = last { if l < top - cell { top = l + cell } else if l > bottom { bottom = l } }
            p.addRect(CGRect(x: CGFloat(col) * cell, y: top, width: cell, height: max(cell, bottom - top)))
            last = (((y(Double(col + 1) * c)) / cell).rounded(.down)) * cell
        }
        return p
    }
}

private struct PulseLayerView: NSViewRepresentable {
    let bpm: Double, color: NSColor, style: PulseStyle
    func makeNSView(context: Context) -> PulseNSView { PulseNSView() }
    func updateNSView(_ v: PulseNSView, context: Context) { v.update(bpm: bpm, color: color, style: style) }
}

final class PulseNSView: NSView {
    // decoration only: let clicks fall through to the button or card it sits in (the header pill ignored clicks)
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    private var bpm = 60.0, style = PulseStyle()
    private var color: NSColor = .systemGreen
    private let grid = CAShapeLayer(), fresh = CAShapeLayer(), old = CAShapeLayer(), oldBox = CALayer(), dot = CAShapeLayer(), halo = CAShapeLayer()
    // what's just been drawn is full strength, and it fades with age: two ramps that travel with the tip
    private let freshRamp = CAGradientLayer(), oldRamp = CAGradientLayer(), gate = CALayer(), ends = CAGradientLayer()
    private var timer: Timer?
    private var lastFresh: CGPath?
    private var visible = true
    private var token: NSObjectProtocol?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        layer?.masksToBounds = true
        layer?.addSublayer(grid)
        for l in [old, fresh] { l.fillColor = nil; l.lineCap = .round; l.lineJoin = .round }
        oldBox.addSublayer(old); layer?.addSublayer(oldBox); layer?.addSublayer(fresh)
        fresh.mask = freshRamp; old.mask = oldRamp; oldBox.mask = gate
        gate.backgroundColor = NSColor.black.cgColor
        for g in [freshRamp, oldRamp, ends] { g.startPoint = CGPoint(x: 0, y: 0.5); g.endPoint = CGPoint(x: 1, y: 0.5) }
        for l in [freshRamp, oldRamp, gate] as [CALayer] { l.anchorPoint = .zero }
        layer?.addSublayer(halo); layer?.addSublayer(dot)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func update(bpm: Double, color: NSColor, style: PulseStyle) {
        self.bpm = bpm
        let first = self.style.speed != style.speed || self.style.snap != style.snap || self.style.gap != style.gap || self.style.endFade != style.endFade || self.style.base != style.base || self.style.top != style.top
        self.style = style
        self.color = color
        applyColor()
        if first { restart() } else if abs(bpm - drawnBPM) >= 1 { replan() }   // the next beat follows the new rate, not the next sweep
    }

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); applyColor() }

    private func applyColor() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let c = color.cgColor
            for l in [fresh, old] {
                l.lineWidth = style.width
                l.strokeColor = style.snap > 0 ? nil : c; l.fillColor = style.snap > 0 ? c : nil
                l.shadowColor = c; l.shadowRadius = style.glow; l.shadowOpacity = style.glow > 0 ? 0.7 : 0; l.shadowOffset = .zero
            }
            dot.fillColor = c
            halo.fillColor = color.withAlphaComponent(0.25).cgColor
            grid.fillColor = style.grid.map { NSColor($0).cgColor }
        }
        let weak = NSColor.black.withAlphaComponent(style.old).cgColor, full = NSColor.black.cgColor
        freshRamp.colors = [weak, full]; oldRamp.colors = [weak, full]
        let r = style.width * style.dot, box = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
        dot.path = style.snap > 0 ? CGPath(rect: CGRect(x: -style.snap, y: -style.snap, width: style.snap * 2, height: style.snap * 2), transform: nil) : CGPath(ellipseIn: box, transform: nil)
        halo.path = CGPath(ellipseIn: box.insetBy(dx: -r, dy: -r), transform: nil)
        dot.isHidden = style.dot == 0; halo.isHidden = !style.halo
        CATransaction.commit()
    }

    override func layout() { super.layout(); if bounds.size != drawnSize { restart() } }     // filled again at the new width, never stretched

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let token { NotificationCenter.default.removeObserver(token) }
        token = nil
        guard let w = window else { stop(); return }
        token = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
            guard let self else { return }
            let v = w.isVisible && w.occlusionState.contains(.visible)
            if v != self.visible { self.visible = v; self.restart() }
        }
        visible = w.isVisible && w.occlusionState.contains(.visible)
        applyColor()
        restart()
    }

    deinit { timer?.invalidate(); if let token { NotificationCenter.default.removeObserver(token) } }

    private func stop() {
        timer?.invalidate(); timer = nil
        ([freshRamp, oldRamp, gate, dot, halo] as [CALayer]).forEach { $0.removeAllAnimations() }
    }

    private func restart() {
        stop()
        guard bounds.width > 4, bounds.height > 4, window != nil else { return }
        drawnSize = bounds.size
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let all = CGRect(origin: .zero, size: bounds.size)
        for l in [grid, fresh, old, oldBox] as [CALayer] { l.frame = all }
        for l in [freshRamp, oldRamp, gate] as [CALayer] { l.bounds = all }
        if style.endFade > 0 {
            let e = NSNumber(value: Double(style.endFade / bounds.width))
            ends.frame = all; ends.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
            ends.locations = [0, e, NSNumber(value: 1 - e.doubleValue), 1]
            layer?.mask = ends
        } else { layer?.mask = nil }
        CATransaction.commit()
        beats = []; lastFresh = nil; passEnd = nil
        pass()
    }

    // MARK: the heart itself
    // Beats live on one continuous timeline (seconds since the view started), each with the interval that led into it.
    // Every pass draws [passStart, passStart + span]; a rate change rewrites only beats that haven't started yet, so the
    // part already on screen never jumps.
    private let t0: CFTimeInterval = CACurrentMediaTime()
    private var passStart = 0.0, passEnd: Double?, span = 3.0
    private var beats: [(t: Double, rr: Double)] = []
    private var drawnBPM = 0.0, drawnSize = CGSize.zero
    private func now() -> Double { CACurrentMediaTime() - t0 }
    private var rr: Double { 60 / min(max(bpm, 35), 200) }

    private func fill(until end: Double) {
        if beats.isEmpty { beats.append((passStart - (1 - PulseShape.at) * rr, rr)) }
        while let last = beats.last, last.t < end { beats.append((last.t + rr, rr)) }
        beats.removeAll { $0.t < passStart - 3 }
    }

    /// A pass holds whole beats and ends on the flat part, so nothing is cut where it starts over. After a change of rate the
    /// first pass is a little longer or shorter to get back in step.
    private func plan() {
        let w = Double(bounds.width), n = style.speed.map { PulseShape.beats(w, Double($0), rr) } ?? max(1, Int((3 / rr).rounded()))
        fill(until: passStart + Double(n + 2) * rr)
        let aim = passStart + (Double(n) + PulseShape.at) * rr
        let next = beats.min { abs($0.t - aim) < abs($1.t - aim) } ?? (aim, rr)
        span = max(next.t - PulseShape.at * next.rr - passStart, 0.5)
    }

    private func signal(_ t: Double) -> Double {
        var v = 0.0
        for b in beats where b.t > t - 0.9 && b.t < t + 0.35 { v += PulseShape.beat(t - b.t, b.rr) }
        return v
    }
    private func y(_ x: Double) -> CGFloat {
        let h = bounds.height, base = h * style.base
        return base - (base - h * style.top) * CGFloat(signal(passStart + x / Double(bounds.width) * span))
    }

    /// The trace for this pass, and the tip's way along it. The very top of each spike is a point of its own, so it's always the same height.
    private func tracePath() -> (CGPath, [CGPoint]) {
        let w = Double(bounds.width)
        var xs = Array(stride(from: 0, through: w, by: 0.5))
        xs += beats.map { ($0.t - passStart) / span * w }.filter { $0 > 0 && $0 < w }
        xs.sort()
        let points = xs.map { CGPoint(x: $0, y: y($0)) }
        if style.snap > 0 { return (PulsePixels.path(from: 0, to: w, cell: style.snap, height: bounds.height, y: y).cgPath, points) }
        let path = CGMutablePath()
        path.addLines(between: points)
        return (path, points)
    }

    /// The rate changed: re-plan beats that haven't begun, and swap in the new trace without restarting the sweep.
    private func replan() {
        guard timer != nil, !beats.isEmpty else { return }
        let n = now()
        beats.removeAll { $0.t > n + 0.35 }          // keep anything whose first bump may already be on screen
        fill(until: passStart + span + 2)
        drawnBPM = bpm
        let (path, points) = tracePath()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fresh.path = path; lastFresh = path
        CATransaction.commit()
        ride(points, from: min(max((n - passStart) / span, 0), 1))      // or the tip would follow the old line
    }

    /// The tip follows the line from a part of the way along.
    private func ride(_ points: [CGPoint], from part: Double) {
        guard points.count > 2, let start = points.first, let end = points.last, end.x > start.x else { return }
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = points.map { NSValue(point: $0) }
        move.keyTimes = points.map { NSNumber(value: Double($0.x / end.x)) }
        move.duration = span; move.calculationMode = .linear
        move.beginTime = 0; move.timeOffset = 0
        move.fillMode = .forwards; move.isRemovedOnCompletion = false
        if part > 0 { move.beginTime = CACurrentMediaTime() - part * span }
        dot.add(move, forKey: "sweep"); halo.add(move, forKey: "sweep")
    }

    /// Lays down one pass of the trace and starts the sweep across it. The next one begins exactly where this one ends.
    private func pass() {
        let w = bounds.width
        timer?.invalidate()
        let n = now()
        if let e = passEnd, abs(n - e) < 0.3 { passStart = e } else { passStart = n; beats = [] }
        plan()
        passEnd = passStart + span
        drawnBPM = bpm
        let (path, points) = tracePath()

        CATransaction.begin(); CATransaction.setDisableActions(true)
        old.path = lastFresh ?? path
        fresh.path = path
        lastFresh = path
        if style.grid != nil {
            // a square is a fifth of a second, whatever the speed came out as
            let q = Double(w) / span / 5, g = CGMutablePath()
            for x in stride(from: q, to: Double(w), by: q) { g.addRect(CGRect(x: x.rounded(), y: 0, width: 1, height: Double(bounds.height))) }
            for y in stride(from: q, to: Double(bounds.height) - 3, by: q) { g.addRect(CGRect(x: 0, y: y.rounded(), width: Double(w), height: 1)) }
            grid.path = g
        } else { grid.path = nil }
        freshRamp.position = CGPoint(x: -w, y: 0); oldRamp.position = .zero; gate.position = CGPoint(x: style.gap, y: 0)
        CATransaction.commit()
        guard visible else { return }

        slide(freshRamp, [-w, 0]); slide(oldRamp, [0, w])
        // where the old line begins again: past the gap, and never in the middle of a bump
        let steps = max(2, Int(w / 2)), shown = beats
        slide(gate, (0...steps).map { i in
            let from = Double(w) * Double(i) / Double(steps) + Double(style.gap), t = passStart + from / Double(w) * span
            guard let b = shown.last(where: { $0.t <= t + 0.2 }) else { return CGFloat(from) }
            return CGFloat(from + PulseShape.untilFlat(t - b.t, b.rr) / span * Double(w))
        })
        ride(points, from: 0)
        let t = Timer(timeInterval: max(0.05, passStart + span - now()), repeats: false) { [weak self] _ in self?.pass() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func slide(_ l: CALayer, _ xs: [CGFloat]) {
        let a = CAKeyframeAnimation(keyPath: "position.x")
        a.values = xs; a.duration = span; a.calculationMode = .linear
        a.fillMode = .forwards; a.isRemovedOnCompletion = false
        l.add(a, forKey: "sweep")
    }
}


/// Reports whether the hosting window is actually visible (not closed, minimized, hidden or fully covered).
struct OnScreenReader: NSViewRepresentable {
    @Binding var visible: Bool
    func makeNSView(context: Context) -> ReaderView { let v = ReaderView(); v.onChange = { visible = $0 }; return v }
    func updateNSView(_ v: ReaderView, context: Context) { v.onChange = { new in if visible != new { visible = new } } }

    final class ReaderView: NSView {
        var onChange: ((Bool) -> Void)?
        private var token: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let token { NotificationCenter.default.removeObserver(token) }
            token = nil
            guard let w = window else { report(false); return }
            token = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in self?.check() }
            check()
        }
        private func check() { report(window.map { $0.isVisible && $0.occlusionState.contains(.visible) } ?? false) }
        private func report(_ v: Bool) { DispatchQueue.main.async { self.onChange?(v) } }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
}

enum AppVisibility {
    /// True when any Triage window or the menu bar panel is showing.
    static var anythingShowing: Bool {
        guard let app = NSApp as NSApplication? else { return true }
        return app.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) && $0.frame.height > 60 }
    }
}
