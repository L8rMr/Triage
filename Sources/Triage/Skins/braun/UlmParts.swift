import SwiftUI
import AppKit

// The instrument's own parts: round keys that spring back, square keys that stay down, the glass, the scale, the paper, and the
// holes that count.

/// The colors only this theme has, light and dark in one.
enum Ulm {
    private static func c(_ k: String, _ or: UInt32) -> Color { Kit.of("braun").color(k, Color(hex6: or)) }
    static let bg = c("bg", 0xEBE7DD), ink = c("ink", 0x23211E), dim = c("dim", 0x5C574E), line = c("line", 0xC6BFB0)
    static let recess = c("recess", 0xDFDACE), edge = c("edge", 0x857E6F), glass = c("glass", 0x262421), lit = c("lit", 0xEFEBE1), litDim = c("litDim", 0xB3AC9E)
    static let down = c("keyDown", 0x2E2B27), paper = c("paper", 0xF7F4EC), pen = c("pen", 0x23211E), grid1 = c("grid1", 0xEDE6D9), grid5 = c("grid5", 0xDCD1BE)
    static let hole = c("hole", 0xD6D0C2), holeLine = c("holeLine", 0xA29A8A), full = c("holeFull", 0x23211E), keyTop = c("keyTop", 0xF6F3EB), keyBottom = c("keyBottom", 0xE9E4D9)
    static let thick = c("keyThick", 0xA79F8F), needle = c("needle", 0xF0641E), glassEdge = c("glassEdge", 0x15130F), light = c("lightLine", 0xFAF7F0)
    static let dark = Color(hex6: 0x23211E)
    static let onDown = duo(0xEFEBE1, 0x23211E), rim = duo(0xB4AC9C, 0x6B6558), shine = duo(0xFFFFFF, 0x504C45)
    static func duo(_ l: UInt32, _ d: UInt32) -> Color { .modes(NSColor(Color(hex6: l)), NSColor(Color(hex6: d))) }

    /// Every Mac has the real thing.
    static func font(_ size: CGFloat, bold: Bool = false) -> Font { .custom("Helvetica Neue", fixedSize: size * Face.scale).weight(bold ? .bold : .regular) }

    /// "What's driving it" as "what's driving it"; a name that belongs to someone keeps its capital.
    static func small(_ s: String) -> String {
        guard let first = s.split(separator: " ").first.map(String.init) else { return s }
        let named = first.dropFirst().contains { $0.isUppercase } || ["Triage", "Docker", "Wi-Fi", "Bluetooth", "Apple", "Intel", "Google", "Finder", "Windows", "Mac"].contains(first)
        return named ? s : s.prefix(1).lowercased() + s.dropFirst()
    }
    /// The color you picked for buttons, if you did: it takes the yellow's place.
    static var picked: Color? { ThemeStore.shared.ownButtons ? nil : ThemeStore.shared.buttonTint }
}

struct UlmLine: View { var body: some View { Rectangle().fill(Ulm.ink).frame(height: 1).accessibilityHidden(true) } }
struct UlmPale: View { var body: some View { Rectangle().fill(Ulm.line).frame(height: 1).accessibilityHidden(true) } }

/// One of the kit's drawings, by its name or a symbol's.
struct UlmGlyph: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat) { self.name = name; self.side = side }
    var body: some View { Icon(kit: name, "circle", size: side).accessibilityHidden(true) }
}

// MARK: - Round keys

/// What a round key does, told by its color: look, change, answer, or for good.
enum UlmDome {
    case black, brown, yellow, red
    var stops: [Gradient.Stop] {
        let t: [UInt32]
        switch self {
        case .black: t = [0x4A4640, 0x2B2925, 0x1C1A17]
        case .brown: t = [0x7A5D4B, 0x5E4536, 0x463226]
        case .yellow: t = [0xFBCB35, 0xF2B705, 0xD79F00]
        case .red: t = [0xC93E31, 0xB4291D, 0x8C1D13]
        }
        return [.init(color: Color(hex6: t[0]), location: 0), .init(color: Color(hex6: t[1]), location: 0.58), .init(color: Color(hex6: t[2]), location: 1)]
    }
    /// Brown changes something, and black only looks.
    static func of(_ tool: String) -> UlmDome {
        ["speedup", "space", "sleep", "apps", "uninstall", "browsers", "startup", "tidy", "pdf", "convert", "rename", "autopilot", "sound"].contains(tool) ? .brown : .black
    }
}

/// Light falls from above. The shadow is a gradient, not a blur, so a page full of keys costs nothing.
struct UlmCap: View {
    let dome: UlmDome, size: CGFloat, glyph: String
    var pressed = false
    var hover = false
    var enabled = true
    var focused = false
    var body: some View {
        let thin = size < 40, ring: CGFloat = thin ? 1.5 : 2, drop: CGFloat = thin ? 2 : 3, r = size / 2
        let own: Color? = dome == .yellow ? Ulm.picked : nil
        ZStack {
            if enabled && !pressed {
                Circle().fill(RadialGradient(stops: [.init(color: Ulm.dark.opacity(0.35), location: 0.84), .init(color: Ulm.dark.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: r + ring + drop * 1.7))
                    .padding(-ring - drop * 1.7).offset(y: drop)
            }
            Circle().fill(Ulm.rim).padding(-ring - 1)
            Circle().fill(Ulm.recess).padding(-ring)
            if enabled {
                if let own { Circle().fill(own) } else { Circle().fill(RadialGradient(stops: dome.stops, center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: r * 1.5)) }
                if pressed { Circle().fill(Color.black.opacity(0.2)) } else if hover { Circle().fill(Color.white.opacity(0.14)) }
            }
            if !glyph.isEmpty { UlmGlyph(glyph, (size * (thin ? 0.6 : 0.48)).rounded()).foregroundStyle(ink(own)) }
        }
        .frame(width: size, height: size).offset(y: pressed ? 1 : 0)
        .overlay { if focused { Circle().strokeBorder(Ulm.ink, lineWidth: 2).padding(-6) } }
    }
    private func ink(_ own: Color?) -> Color {
        if !enabled { return Ulm.dim }
        if let own { return Theme.readable(on: own) }
        return dome == .yellow ? Ulm.dark : .white
    }
}

/// Knows when the pointer is on it and when it's held, and hands that to its look.
struct UlmPress<L: View>: View {
    let run: () -> Void
    let look: (_ hover: Bool, _ pressed: Bool) -> L
    @State private var hover = false
    init(_ run: @escaping () -> Void, @ViewBuilder look: @escaping (_ hover: Bool, _ pressed: Bool) -> L) { self.run = run; self.look = look }
    var body: some View { Button(action: run) { EmptyView() }.buttonStyle(Face(hover: hover, look: look)).onHover { hover = $0 } }
    private struct Face: ButtonStyle {
        let hover: Bool, look: (Bool, Bool) -> L
        func makeBody(configuration c: Configuration) -> some View { look(hover, c.isPressed).contentShape(Rectangle()) }
    }
}

/// A small round key with its name before or after it.
struct UlmBeside: View {
    let label: String, glyph: String
    var dome: UlmDome = .black
    var size: CGFloat = 24
    var after = false
    var badge = 0
    let run: () -> Void
    var body: some View {
        UlmPress(run) { hover, pressed in
            HStack(spacing: 10) {
                if after { Text(label).lineLimit(1).fixedSize() }
                UlmCap(dome: dome, size: size, glyph: glyph, pressed: pressed, hover: hover).overlay(alignment: .topTrailing) { UlmCount(n: badge).offset(x: 9, y: -8) }
                if !after { Text(label).lineLimit(1).fixedSize() }
            }
            .font(Ulm.font(13)).foregroundStyle(Ulm.ink).padding(.horizontal, 3).frame(minHeight: 32)
        }
        .accessibilityLabel(badge > 0 ? "\(label), \(badge) waiting" : label)
    }
}
/// A round key with its name under it: what the lower right is for.
struct UlmUnder: View {
    let label: String, glyph: String
    var dome: UlmDome = .black
    var enabled = true
    var focused = false
    var width: CGFloat = 88
    let run: () -> Void
    var body: some View {
        UlmPress(run) { hover, pressed in
            VStack(spacing: 8) {
                UlmCap(dome: dome, size: 44, glyph: glyph, pressed: pressed, hover: hover, enabled: enabled, focused: focused)
                Text(label).font(Ulm.font(12)).foregroundStyle(enabled ? Ulm.ink : Ulm.dim).lineLimit(1).fixedSize()
            }
            .frame(minWidth: width)
        }
        .disabled(!enabled).accessibilityLabel(label)
    }
}

/// An ink disc, half outside the key and never over its glyph.
struct UlmCount: View {
    let n: Int
    var body: some View {
        if n > 0 { Text(n > 9 ? "9+" : "\(n)").font(Ulm.font(11, bold: true)).foregroundStyle(Ulm.bg).frame(width: 17, height: 17).background(Ulm.ink, in: Circle()).padding(1.5).background(Ulm.bg, in: Circle()).accessibilityHidden(true) }
    }
}

/// 0 at the lower left, 10 at the lower right. Drag it up or down; a click opens every app's own volume.
struct UlmKnob: View {
    var size: CGFloat = 36
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var mixer = MixerModel.shared
    @State private var open = false
    @State private var from: Double?
    var body: some View {
        let v = Double(mixer.masterMuted ? 0 : mixer.master)
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(RadialGradient(stops: [.init(color: Ulm.dark.opacity(0.35), location: 0.82), .init(color: Ulm.dark.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: size / 2 + 6)).padding(-6).offset(y: 3)
                Circle().fill(Ulm.rim).padding(-3)
                Circle().fill(Ulm.recess).padding(-2)
                Circle().fill(Ulm.dark)
                Circle().fill(RadialGradient(colors: [Color(hex6: 0x3C3934), Color(hex6: 0x262421)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: size * 0.6)).padding(size * 0.09)
                Circle().strokeBorder(Color(hex6: 0x57524A), lineWidth: 1).padding(size * 0.09)
                Rectangle().fill(Color(hex6: 0xF6F3EB)).frame(width: 2.5, height: size * 0.36).offset(y: -size * 0.27).rotationEffect(.degrees(-140 + 280 * min(max(v, 0), 1)))
            }
            .frame(width: size, height: size)
            Text("Volume \(Int((v * 10).rounded()))").font(Ulm.font(13)).monospacedDigit().foregroundStyle(Ulm.ink).fixedSize()
        }
        .padding(3).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 3).onChanged { g in
            let start = from ?? v; from = start
            mixer.setMaster(Float(min(max(start - Double(g.translation.height) / 120, 0), 1)))
        }.onEnded { _ in from = nil })
        .onTapGesture { open = true }
        .popover(isPresented: $open, arrowEdge: .bottom) { MixerPanel().padding(16).frame(width: 340).background(Theme.panel).environment(\.onRaised, true).themedPanel() }
        .onAppear { mixer.refresh() }
        .help("Drag up or down, or click for each app's volume").accessibilityElement().accessibilityLabel("Volume").accessibilityValue("\(Int((v * 10).rounded())) of 10")
        .accessibilityAdjustableAction { mixer.setMaster(Float(min(max(v + ($0 == .increment ? 0.1 : -0.1), 0), 1))) }
        .accessibilityAction { open = true }
    }
}

// MARK: - Square keys

private struct SquareKey: ViewModifier {
    let down: Bool, hover: Bool, first: Bool, last: Bool, enabled: Bool, thick: CGFloat
    func body(content: Content) -> some View {
        let a: CGFloat = first ? 3 : 0, b: CGFloat = last ? 3 : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: a, bottomLeadingRadius: a, bottomTrailingRadius: b, topTrailingRadius: b)
        content.background {
            ZStack {
                if !enabled { shape.fill(Ulm.recess); shape.strokeBorder(Ulm.rim) }
                else if down {
                    shape.fill(Ulm.down)
                    shape.fill(LinearGradient(stops: [.init(color: Color.black.opacity(0.5), location: 0), .init(color: Color.clear, location: 0.14)], startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(Ulm.glassEdge)
                } else {
                    shape.fill(Ulm.thick).offset(y: thick)
                    shape.fill(LinearGradient(colors: [Ulm.keyTop, Ulm.keyBottom], startPoint: .top, endPoint: .bottom))
                    if hover { shape.fill(Color.white.opacity(0.2)) }
                    Rectangle().fill(Ulm.shine).frame(height: 1).padding(.horizontal, 1).frame(maxHeight: .infinity, alignment: .top).padding(.top, 1)
                    shape.strokeBorder(Ulm.edge)
                }
            }
            .padding(.leading, first ? 0 : -1)          // neighbors share a line
        }
    }
}
extension View {
    /// A key's face. The first and the last in a bank get the round corners.
    func ulmSquare(down: Bool, hover: Bool = false, first: Bool = true, last: Bool = true, enabled: Bool = true, thick: CGFloat = 1) -> some View {
        modifier(SquareKey(down: down, hover: hover, first: first, last: last, enabled: enabled, thick: thick))
    }
}

/// Both ends are named, and the true one is bold.
struct UlmSwitch: View {
    let on: Bool, enabled: Bool
    var body: some View {
        // where a column has room for the slot only, the thumb's place says it
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text("off").font(Ulm.font(13, bold: !on)).foregroundStyle(on || !enabled ? Ulm.dim : Ulm.ink)
                slot
                Text("on").font(Ulm.font(13, bold: on)).foregroundStyle(on && enabled ? Ulm.ink : Ulm.dim)
            }
            .fixedSize()
            slot
        }
    }
    private var slot: some View {
            ZStack(alignment: on ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 2).fill(enabled ? Color(hex6: 0x3A3732) : Ulm.recess)
                RoundedRectangle(cornerRadius: 2).strokeBorder(enabled ? Color(hex6: 0x15130F) : Ulm.rim)
                // a ribbed thumb
                HStack(spacing: 3) { ForEach(0..<4, id: \.self) { _ in Rectangle().fill(Color(hex6: 0xC6BFB0)).frame(width: 1) } }
                    .frame(width: 20, height: 16).background(Color(hex6: 0xF6F3EB)).padding(2)
            }
            .frame(width: 44, height: 20)
    }
}

// MARK: - Holes that count

/// `across` by `rows` holes, filled from the lower left; a part of a hole fills from its left. The first and the last touch the edges.
struct UlmHoles: View {
    let across: Int, rows: Int, filled: Double
    var mark: Double? = nil
    var body: some View {
        Canvas { g, box in Self.draw(g, box, across: across, rows: rows, filled: filled, mark: mark) }
            .aspectRatio((CGFloat(across) - 0.34) / (CGFloat(rows) - 0.34), contentMode: .fit).accessibilityHidden(true)
    }
    static func draw(_ g: GraphicsContext, _ box: CGSize, across: Int, rows: Int, filled: Double, mark: Double?) {
        let pitch = box.width / (CGFloat(across) - 0.34), r = pitch * 0.33
        for i in 0..<(across * rows) {
            let x = CGFloat(i % across) * pitch, y = CGFloat(rows - 1 - i / across) * pitch
            let all = CGRect(x: x, y: y, width: r * 2, height: r * 2), f = min(max(filled - Double(i), 0), 1)
            if f < 0.999 {
                let rim = Path(ellipseIn: all.insetBy(dx: 0.4, dy: 0.4))
                g.fill(rim, with: .color(Ulm.hole)); g.stroke(rim, with: .color(Ulm.holeLine), lineWidth: 0.8)
            }
            if f >= 0.999 { g.fill(Path(ellipseIn: all), with: .color(Ulm.full)) }
            else if f > 0.02 {
                var part = g
                part.clip(to: Path(CGRect(x: x, y: y, width: r * 2 * CGFloat(f), height: r * 2)))
                part.fill(Path(ellipseIn: all), with: .color(Ulm.full))
            }
        }
        // where Triage speaks up: a line between two holes
        if let mark {
            let x = (CGFloat(mark) * CGFloat(across)).rounded() * pitch - pitch * 0.17
            g.fill(Path(CGRect(x: min(max(x, 0), box.width) - 0.75, y: r * 2 + 2, width: 1.5, height: 4)), with: .color(Ulm.ink))
        }
    }
}
/// Twenty in a row, a twentieth each; ten where there's little room.
struct UlmRow: View {
    let value: Double
    var mark: Double? = nil
    var body: some View {
        GeometryReader { box in
            let n = box.size.width < 170 ? 10 : 20, w = min(box.size.width, CGFloat(n) * 20)
            let tall = w / (CGFloat(n) - 0.34) * 0.66
            Canvas { g, size in UlmHoles.draw(g, CGSize(width: w, height: size.height), across: n, rows: 1, filled: value * Double(n), mark: mark) }
                .frame(width: w, height: tall + 6).frame(maxHeight: .infinity).offset(y: 3)
        }
        .frame(height: 16).accessibilityHidden(true)
    }
}

// MARK: - The glass

extension View {
    /// Charcoal behind a thin lip, with a shadow inside its top edge.
    func ulmGlass() -> some View {
        background {
            let s = RoundedRectangle(cornerRadius: 4)
            ZStack {
                s.fill(Ulm.light).offset(y: 1)
                s.fill(Ulm.glass)
                VStack(spacing: 0) { LinearGradient(colors: [Color.black.opacity(0.7), Color.clear], startPoint: .top, endPoint: .bottom).frame(height: 5); Spacer(minLength: 0) }.padding(.horizontal, 1)
                s.strokeBorder(Ulm.glassEdge)
            }
        }
    }
    /// A piece of the recorder's paper under the line.
    func ulmPaper() -> some View { background(Ulm.paper).overlay(Rectangle().strokeBorder(Ulm.dark.opacity(0.4)).allowsHitTesting(false)) }
}

/// "78", and beside it "bpm" over the word.
struct UlmBpm: View {
    let bpm: Double, size: CGFloat
    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text("\(Int(bpm.rounded()))").font(Ulm.font(size)).tracking(-size * 0.026).monospacedDigit().foregroundStyle(Ulm.lit).fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                Text("bpm").font(Ulm.font(13)).foregroundStyle(Ulm.litDim)
                Text(Beats.word(bpm).lowercased()).font(Ulm.font(13, bold: true)).foregroundStyle(Ulm.lit)
            }
            .fixedSize()
        }
        .lineLimit(1).accessibilityHidden(true)
    }
}

/// 40 to 180 beats a minute, and the one orange thing in the whole theme.
struct UlmScale: View {
    let bpm: Double
    /// With the names of its three stretches under it.
    var zones = true
    var body: some View {
        GeometryReader { box in
            let per = (box.size.width - 24) / 140, at = CGFloat(min(max(bpm, 40), 180) - 40)
            ZStack(alignment: .topLeading) {
                Canvas { g, _ in draw(g, per) }
                Rectangle().fill(Ulm.needle).frame(width: 2, height: zones ? 42 : 26).offset(x: 11 + at * per, y: 16)
                    .animation(ThemeStore.shared.reduceMotion || Shots.active ? nil : .easeOut(duration: 0.6), value: at)
            }
        }
        .frame(height: zones ? 80 : 42).accessibilityHidden(true)
    }
    private func draw(_ g: GraphicsContext, _ per: CGFloat) {
        for v in stride(from: 40, through: 180, by: zones ? 2 : 5) {
            let big = v % 20 == 0, x = 12 + CGFloat(v - 40) * per, tall: CGFloat = big ? 14 : v % 10 == 0 ? 10 : 6
            g.fill(Path(CGRect(x: x - 0.5, y: 22, width: 1, height: tall)), with: .color(big ? Ulm.lit : Ulm.litDim))
            if big { g.draw(Text("\(v)").font(Ulm.font(zones ? 13 : 12)).foregroundStyle(Ulm.lit), at: CGPoint(x: x, y: 8)) }
        }
        guard zones else { return }
        let word = Beats.word(bpm)
        for (a, b, name) in [(40, 100, "Calm"), (100, 140, "Busy"), (140, 180, "Working hard")] {
            let here = (name == word)
            let x0: CGFloat = CGFloat(a - 40) * per + 15
            let x1: CGFloat = CGFloat(b - 40) * per + 9
            g.fill(Path(CGRect(x: x0, y: 52, width: x1 - x0, height: here ? 2 : 1)), with: .color(here ? Ulm.lit : Color(hex6: 0x7A7467)))
            g.draw(Text(name.lowercased()).font(Ulm.font(12, bold: here)).foregroundStyle(here ? Ulm.lit : Ulm.litDim), at: CGPoint(x: (x0 + x1) / 2, y: 68))
        }
    }
}

/// The heart's last 24 hours, on the recorder's paper.
struct UlmDay: View {
    let day: HomeModel.Day
    /// Its name and its numbers, on the paper itself.
    var titled = false
    var body: some View {
        Canvas { g, size in
            let top: CGFloat = titled ? 30 : 12, foot: CGFloat = 22, w = size.width, h = size.height
            let span = max(day.to.timeIntervalSince(day.from), 1), hi = max(day.beats.map(\.bpm).max() ?? 0, 108), lo = min(day.beats.map(\.bpm).min() ?? 60, 58) - 4
            func x(_ t: Date) -> CGFloat { w * CGFloat(t.timeIntervalSince(day.from) / span) }
            func y(_ v: Double) -> CGFloat { h - foot - CGFloat((v - lo) / (hi - lo)) * (h - foot - top) }
            var t = Calendar.current.startOfDay(for: day.from), last: CGFloat = -100
            while t < day.to {
                let hour = Calendar.current.component(.hour, from: t), at = x(t)
                if at > 0 { g.fill(Path(CGRect(x: at.rounded(), y: 0, width: hour % 6 == 0 ? 1 : 0.5, height: h - foot + 4)), with: .color(Ulm.grid5)) }
                if hour % 6 == 0 {
                    let word = hour == 0 ? "midnight" : hour == 12 ? "noon" : t.formatted(.dateTime.hour()), half = CGFloat(word.count) * 3.2
                    if at - half > max(2, last + 10), at + half < w - 34 { g.draw(Text(word).font(Ulm.font(12)).foregroundStyle(Color(hex6: 0x5C574E)), at: CGPoint(x: at, y: h - 10)); last = at + half }
                }
                t = t.addingTimeInterval(3 * 3600)
            }
            for v in [60.0, 80, 100] { g.fill(Path(CGRect(x: 0, y: y(v).rounded(), width: w, height: 0.75)), with: .color(Ulm.grid5)) }
            g.draw(Text("now").font(Ulm.font(12)).foregroundStyle(Color(hex6: 0x5C574E)), at: CGPoint(x: w - 5, y: h - 10), anchor: .trailing)
            var p = Path(), before: Date?
            for (i, b) in day.beats.enumerated() {
                // a pen has weight: each point leans on its neighbors, but the peak stays as high as it was
                let near5 = day.beats[max(0, i - 2)...min(day.beats.count - 1, i + 2)], calm = near5.reduce(0) { $0 + $1.bpm } / Double(near5.count)
                let q = CGPoint(x: x(b.t), y: y(b.bpm > day.peak - 25 && day.peak > 95 ? max(b.bpm, calm) : calm))
                let near = before.map { b.t.timeIntervalSince($0) < 1800 } ?? false
                if near { p.addLine(to: q) } else { p.move(to: q) }
                before = b.t
            }
            g.stroke(p, with: .color(Ulm.pen), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            if let peak = day.peakAt, day.beats.count > 2 { g.fill(Path(ellipseIn: CGRect(x: x(peak) - 2.5, y: y(day.peak) - 2.5, width: 5, height: 5)), with: .color(Ulm.pen)) }
            if titled {
                g.fill(Path(CGRect(x: 2, y: 2, width: w - 4, height: 20)), with: .color(Ulm.paper))
                g.draw(Text("last 24 hours").font(Ulm.font(12, bold: true)).foregroundStyle(Ulm.pen), at: CGPoint(x: 8, y: 13), anchor: .leading)
                if let peak = day.peakAt { g.draw(Text("\(Int(day.average.rounded())) average, \(Int(day.peak.rounded())) at \(peak.formatted(date: .omitted, time: .shortened))").font(Ulm.font(12)).foregroundStyle(Ulm.pen), at: CGPoint(x: w - 8, y: 13), anchor: .trailing) }
            }
        }
        .ulmPaper().accessibilityElement().accessibilityLabel(day.line)
    }
}

/// A time switch with 96 quarter-hour pins: noon at the top, midnight at the bottom, a long pin for a quarter in use, and one hand at now.
struct UlmDial: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, size in
            let c = size.width / 2, r = c - 1, start = Calendar.current.startOfDay(for: day.to)
            g.fill(Path(ellipseIn: CGRect(x: 1, y: 1, width: r * 2, height: r * 2)), with: .color(Color(hex6: 0x262421)))
            func at(_ a: Double, _ d: CGFloat) -> CGPoint { CGPoint(x: c + d * CGFloat(sin(a)), y: c - d * CGFloat(cos(a))) }
            for q in 0..<96 {
                var t = start.addingTimeInterval(Double(q) * 900 + 450)
                if t > day.to { t = t.addingTimeInterval(-86_400) }
                let moment = t, a = (Double(q) + 0.5) / 96 * 2 * Double.pi + Double.pi
                let on = day.used.contains { u in u.from <= moment && u.to > moment }
                var p = Path(); p.move(to: at(a, on ? r - 13 : r - 9)); p.addLine(to: at(a, r - 4))
                g.stroke(p, with: .color(on ? Color(hex6: 0xEFEBE1) : Color(hex6: 0x6B6558)), lineWidth: on ? 3.2 : 1.4)
            }
            for (h, name, d) in [(12.0, "noon", 26.0), (18, "6 PM", 32), (0, "midnight", 26), (6, "6 AM", 32)] {
                g.draw(Text(name).font(Ulm.font(11)).foregroundStyle(Color(hex6: 0xB3AC9E)), at: at(h / 24 * 2 * Double.pi + Double.pi, r - CGFloat(d)))
            }
            let now = day.to.timeIntervalSince(start) / 86_400 * 2 * Double.pi + Double.pi
            var hand = Path(); hand.move(to: at(now, -r * 0.12)); hand.addLine(to: at(now, r - 15))
            g.stroke(hand, with: .color(Color(hex6: 0xF2B705)), lineWidth: 2)
            g.fill(Path(ellipseIn: CGRect(x: c - 4, y: c - 4, width: 8, height: 8)), with: .color(Color(hex6: 0xF2B705)))
        }
        .aspectRatio(1, contentMode: .fit).accessibilityElement().accessibilityLabel("The last 24 hours. The long pins are the quarter hours this Mac was in use: \(Fmt.hours(day.total)).")
    }
}
