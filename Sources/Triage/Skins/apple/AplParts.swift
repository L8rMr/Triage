import SwiftUI
import AppKit

// Apple Pro: the content is the page, and only the controls float on glass over it. Few boxes, gray meters, and green for two
// things: the pulse, and something you can press or have chosen.

enum Apl {
    private static let k = Kit.of("apple")
    /// Under white words. As words and symbols, the accent is `palette.accent`, which is lighter in the dark.
    static let fill = k.color("accent", .green), green = k.color("good", .green), gray = k.color("button", .gray.opacity(0.12)), track = k.color("track", .gray.opacity(0.2))
    static let meter = k.color("meter", .gray), meter2 = k.color("meter2", .gray), mark = k.color("mark", .gray), chosen = k.color("selection", .gray.opacity(0.1)), badge = k.color("badge", .red)
    static let warnRow = k.color("warnRow", .orange.opacity(0.1)), warnSymbol = k.color("warnSymbol", .orange), line = k.color("line", .gray.opacity(0.2))
    static let ink = k.color("ink", .primary), ink2 = k.color("dim", .secondary), page = k.color("bg", .white)
    static let glass = k.color("glass", .white), side = k.color("glassSide", .white), alert = k.color("glassAlert", .white), rim = k.color("glassRim", .white), edge = k.color("glassLine", .black.opacity(0.07)), shadow = k.color("shadow", .black.opacity(0.1))
    /// What buttons, ticks, and switches are filled with: the green, or the color someone picked.
    static var button: Color { ThemeStore.shared.ownButtons ? fill : Theme.button }
    static var onButton: Color { ThemeStore.shared.ownButtons ? .white : Theme.onButton }
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size * Face.scale, weight: weight) }
}

/// The floating layer: one hairline outside, one bright line inside the top, and a soft shadow. Nothing moves behind it, so nothing is blurred.
struct AplGlass: View {
    var r: CGFloat = 18, fill = Apl.glass, deep = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack {
            shape.fill(Apl.page).shadow(color: Apl.shadow, radius: deep ? 22 : 9, y: deep ? 12 : 5)
            shape.fill(fill)
            shape.strokeBorder(Apl.edge, lineWidth: 0.5)
            shape.strokeBorder(LinearGradient(colors: [Apl.rim, Apl.rim.opacity(0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 0.5).padding(0.5)
        }
        .accessibilityHidden(true)
    }
}
struct AplLine: View { var down = false; var body: some View { Apl.line.frame(width: down ? 1 : nil, height: down ? nil : 1).accessibilityHidden(true) } }

private struct AplInGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Inside a glass capsule: a field has no fill of its own.
    var aplInGlass: Bool { get { self[AplInGlassKey.self] } set { self[AplInGlassKey.self] = newValue } }
}

struct AplButton: View {
    let p: ButtonParts
    var body: some View {
        if p.kind == .quiet {
            p.label.font(Apl.font(p.small ? 12 : 13)).lineLimit(1).foregroundStyle(p.on ? Theme.accent : Apl.mark).underline(p.hover).opacity(p.pressed ? 0.5 : 1)
                .overlay { if p.focused { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.accent.opacity(0.55), lineWidth: 3).padding(-5) } }
        } else {
            let main = p.kind == .main, tall: CGFloat = CGFloat(p.large ? 36 : p.small ? 24 : 28).d, r: CGFloat = p.large ? tall / 2 : 8
            let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
            let ink: Color = !p.on ? (main ? Apl.mark : Apl.ink.opacity(0.35)) : main ? Apl.onButton : p.kind == .danger ? Skins.current.palette.strain : Apl.ink
            p.label.font(Apl.font(p.small ? 12 : 13, main || p.large ? .semibold : .medium)).lineLimit(1).foregroundStyle(ink)
                .padding(.horizontal, p.large ? 18 : p.small ? 10 : 12).frame(minHeight: tall)
                .background { if main && p.on { shape.fill(Apl.button).brightness(p.pressed ? -0.08 : p.hover ? 0.03 : 0) } else { shape.fill(Apl.gray); if p.on && (p.hover || p.pressed) { shape.fill(Apl.gray).opacity(p.pressed ? 1 : 0.4) } } }
                .overlay { if p.focused { RoundedRectangle(cornerRadius: r + 3, style: .continuous).strokeBorder(Theme.accent.opacity(0.55), lineWidth: 3).padding(-4) } }
        }
    }
}
/// The one big button a page may have, and a question's two answers.
struct AplCapsule: ButtonStyle {
    var main = false, tall: CGFloat = 44, wide = false
    @Environment(\.isEnabled) private var on
    func makeBody(configuration c: Configuration) -> some View {
        let lit = main && on
        return c.label.font(Apl.font(tall > 40 ? 15 : 13, .semibold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(lit ? Apl.onButton : on ? Apl.ink : Apl.mark)
            .padding(.horizontal, tall > 40 ? 24 : 12).frame(maxWidth: wide ? .infinity : nil, minHeight: tall)
            .background { if lit { Capsule().fill(Apl.button) } else { Capsule().fill(Apl.gray) } }.brightness(c.isPressed ? -0.08 : 0).contentShape(Capsule())
    }
}

/// How full, in gray. A second part is what could go.
struct AplMeter: View {
    var parts: [(Color, Double)]
    var tall: CGFloat = 8, mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                HStack(spacing: 1.5) {
                    ForEach(parts.indices, id: \.self) { i in
                        let w = g.size.width * CGFloat(min(max(parts[i].1, 0), 1))
                        if w > 0.5 { parts[i].0.frame(width: max(w - 1.5, 2)) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: g.size.width).background(Apl.track).clipShape(RoundedRectangle(cornerRadius: tall > 10 ? 6 : tall / 2, style: .continuous))
                if let m = mark { Capsule().fill(Apl.mark).frame(width: 2, height: tall + 4).offset(x: g.size.width * CGFloat(min(max(m, 0), 1)) - 1, y: 0) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: tall + 4).accessibilityHidden(true)
    }
}
struct AplBadge: View {
    let n: Int
    var body: some View { Text(n > 9 ? "9+" : "\(n)").font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(Color.white).padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17).background(Apl.badge, in: Capsule()) }
}
/// The heart's number and its word.
struct AplBeat: View {
    let bpm: Double
    var size: CGFloat = 40
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text("\(Int(bpm.rounded()))").font(Apl.font(size, .semibold)).monospacedDigit().tracking(-0.6)
            Text("bpm").font(Apl.font(15)).foregroundStyle(Apl.ink2)
            Text(Beats.word(bpm)).font(Apl.font(15, .semibold)).padding(.leading, 5)
        }
        .foregroundStyle(Apl.ink).lineLimit(1).fixedSize()
    }
}

// MARK: - Charts

/// A smooth line that passes through every reading without going past any of them.
private func monotone(_ p: [CGPoint]) -> Path {
    var out = Path()
    guard p.count > 2 else { if let f = p.first { out.move(to: f); p.dropFirst().forEach { out.addLine(to: $0) } }; return out }
    let n = p.count
    var slope = [CGFloat](), m = [CGFloat](repeating: 0, count: n)
    for i in 0..<(n - 1) { slope.append((p[i + 1].y - p[i].y) / max(p[i + 1].x - p[i].x, 0.001)) }
    m[0] = slope[0]; m[n - 1] = slope[n - 2]
    for i in 1..<(n - 1) {
        let a = slope[i - 1], b = slope[i]
        m[i] = a * b <= 0 ? 0 : 2 * a * b / (a + b)
    }
    out.move(to: p[0])
    for i in 0..<(n - 1) {
        let h = (p[i + 1].x - p[i].x) / 3
        out.addCurve(to: p[i + 1], control1: CGPoint(x: p[i].x + h, y: p[i].y + m[i] * h), control2: CGPoint(x: p[i + 1].x - h, y: p[i + 1].y - m[i + 1] * h))
    }
    return out
}

/// The heart's day: one green line, its highest point named, and a break where this Mac was asleep.
struct AplDay: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, s in
            let span = max(day.to.timeIntervalSince(day.from), 1), w = s.width - 32, foot = s.height - 18
            let high = max(120, (day.beats.map(\.bpm).max() ?? 0) + 4)
            func x(_ t: Date) -> CGFloat { w * CGFloat(t.timeIntervalSince(day.from) / span) }
            func y(_ b: Double) -> CGFloat { 5 + (foot - 5) * CGFloat((high - b) / (high - 48)) }
            for l in [60.0, 90, 120] {
                g.fill(Path(CGRect(x: 0, y: y(l).rounded(), width: w, height: 1)), with: .color(Apl.line))
                g.draw(Text("\(Int(l))").font(Apl.font(11)).foregroundStyle(Apl.ink2), at: CGPoint(x: s.width, y: y(l)), anchor: .trailing)
            }
            let c = Calendar.current
            var t = c.startOfDay(for: day.from)
            while t < day.to {
                if t > day.from, x(t) < w - 34 {
                    var p = Path(); p.move(to: CGPoint(x: x(t), y: 0)); p.addLine(to: CGPoint(x: x(t), y: foot + 4))
                    g.stroke(p, with: .color(Apl.line), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    g.draw(Text(t.formatted(.dateTime.hour())).font(Apl.font(11)).foregroundStyle(Apl.ink2), at: CGPoint(x: x(t) + 4, y: foot + 11), anchor: .leading)
                }
                t = t.addingTimeInterval(6 * 3600)
            }
            // one point for every half hour, and the highest one where it was
            var runs: [[CGPoint]] = [[]], last: Date?, bin: [(t: Date, bpm: Double)] = []
            func put() {
                guard let f = bin.first, let e = bin.last else { return }
                if let l = last, f.t.timeIntervalSince(l) > 2700 { runs.append([]) }
                if let at = day.peakAt, at >= f.t, at <= e.t || at.timeIntervalSince(f.t) < 1800 { runs[runs.count - 1].append(CGPoint(x: x(at), y: y(day.peak))) }
                else { runs[runs.count - 1].append(CGPoint(x: x(f.t.addingTimeInterval(e.t.timeIntervalSince(f.t) / 2)), y: y(bin.reduce(0) { $0 + $1.bpm } / Double(bin.count)))) }
                last = e.t; bin = []
            }
            for b in day.beats { if let f = bin.first, b.t.timeIntervalSince(f.t) >= 1800 { put() }; bin.append(b) }
            put()
            for r in runs { g.stroke(monotone(r), with: .color(Apl.green), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)) }
            if day.beats.count > 2, let at = day.peakAt {
                let p = CGPoint(x: x(at), y: y(day.peak)), dot = Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7))
                g.fill(dot, with: .color(Apl.page)); g.stroke(dot, with: .color(Apl.green), lineWidth: 2)
                let words = g.resolve(Text("\(Int(day.peak.rounded())) at \(Clock.time(at))").font(Apl.font(11, .semibold)).foregroundStyle(Apl.ink)), size = words.measure(in: s), right = p.x + 12 + size.width < w
                let box = CGRect(x: right ? p.x + 10 : p.x - 10 - size.width, y: p.y - size.height / 2, width: size.width, height: size.height)
                g.fill(Path(roundedRect: box.insetBy(dx: -3, dy: 1), cornerRadius: 3), with: .color(Apl.page)); g.draw(words, in: box)
            }
        }
        .accessibilityElement().accessibilityLabel("Heart, last 24 hours. \(day.line)")
    }
}
/// The last minute and a half, on the same scale as the day.
struct AplNinety: View {
    let values: [Double]
    var body: some View {
        Canvas { g, s in
            let w = s.width - 32, foot = s.height - 18, high = max(120, (values.max() ?? 0) + 4)
            func y(_ b: Double) -> CGFloat { 5 + (foot - 5) * CGFloat((high - b) / (high - 48)) }
            for l in [60.0, 90, 120] {
                g.fill(Path(CGRect(x: 0, y: y(l).rounded(), width: w, height: 1)), with: .color(Apl.line))
                g.draw(Text("\(Int(l))").font(Apl.font(11)).foregroundStyle(Apl.ink2), at: CGPoint(x: s.width, y: y(l)), anchor: .trailing)
            }
            if values.count > 1 {
                let p = values.enumerated().map { i, v in CGPoint(x: w * CGFloat(i) / CGFloat(values.count - 1), y: y(v)) }
                g.stroke(monotone(p), with: .color(Apl.green), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            g.draw(Text("90 seconds ago").font(Apl.font(11)).foregroundStyle(Apl.ink2), at: CGPoint(x: 0, y: foot + 11), anchor: .leading)
            g.draw(Text("Now").font(Apl.font(11)).foregroundStyle(Apl.ink2), at: CGPoint(x: w, y: foot + 11), anchor: .trailing)
        }
        .accessibilityHidden(true)
    }
}
