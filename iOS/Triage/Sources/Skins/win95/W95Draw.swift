import SwiftUI
import UIKit

// MARK: - Lines, letters, and little drawings of 1995. One era pixel is one point.

enum W95 {
    static let face = Palette.hex(0xC0C0C0), lit = Palette.hex(0xDFDFDF), shadow = Palette.hex(0x808080), green = Palette.hex(0x008000), maroon = Palette.hex(0x800000)
    static let trace = Palette.hex(0x00FF00), focus = Palette.hex(0xFFFF7F)

    /// The bitmap letters at a size they were drawn for: the closest to what was asked. Past the biggest, the phone's own smooth ones.
    static func cut(_ points: CGFloat, bold: Bool, fixed: Bool) -> (family: String, points: CGFloat) {
        if fixed { return points > 21 ? ("system-mono", points) : points < 14.5 ? ("TriageFixed13-Regular", 13) : ("TriageFixed16-Regular", 16) }
        if points > 28 { return ("system", points) }
        let sizes: [CGFloat] = [11, 13, 16, 19, 24]
        let n = sizes.min { abs($0 - points) < abs($1 - points) } ?? 16
        return ("TriageDialog\(Int(n))-\(bold ? "Bold" : "Regular")", n)
    }
    /// For a bar that can't grow.
    static func font(_ points: CGFloat, bold: Bool = false) -> Font {
        let c = cut(points, bold: bold, fixed: false)
        return Font((UIFont(name: c.family, size: c.points) ?? .systemFont(ofSize: points)) as CTFont)
    }

    /// One dot white, one gray: what's on, and the empty part of a scroll bar. Made once.
    static let dither: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { c in
        UIColor(face).setFill(); c.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        UIColor.white.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1, height: 1)); c.fill(CGRect(x: 1, y: 1, width: 1, height: 1))
    }
}

/// Two of a rectangle's four sides, a point wide. Where they meet, the bottom and right win.
struct W95Edge: Shape {
    var inset: CGFloat = 0, low = false
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: inset, dy: inset)
        guard b.width > 1, b.height > 1 else { return Path() }
        var p = Path()
        if low {
            p.addRect(CGRect(x: b.minX, y: b.maxY - 1, width: b.width, height: 1))
            p.addRect(CGRect(x: b.maxX - 1, y: b.minY, width: 1, height: b.height - 1))
        } else {
            p.addRect(CGRect(x: b.minX, y: b.minY, width: b.width - 1, height: 1))
            p.addRect(CGRect(x: b.minX, y: b.minY + 1, width: 1, height: max(0, b.height - 2)))
        }
        return p
    }
}

struct W95Bevel: View {
    enum Kind { case window, button, pressed, field, status }
    let kind: Kind, fill: Color?
    init(_ kind: Kind, fill: Color? = W95.face) { self.kind = kind; self.fill = fill }
    private var ink: [Color] {
        switch kind {
        case .window: return [W95.lit, .black, .white, W95.shadow]
        case .button: return [.white, .black, W95.lit, W95.shadow]
        case .pressed: return [.black, .white, W95.shadow, W95.lit]
        case .field: return [W95.shadow, .white, .black, W95.lit]
        case .status: return [W95.shadow, .white]
        }
    }
    var body: some View {
        let i = ink
        ZStack {
            if let fill { Rectangle().fill(fill) }
            W95Edge().fill(i[0])
            W95Edge(low: true).fill(i[1])
            if i.count > 2 { W95Edge(inset: 1).fill(i[2]); W95Edge(inset: 1, low: true).fill(i[3]) }
        }
        .accessibilityHidden(true)
    }
}

struct W95Dither: View {
    var body: some View { Image(uiImage: W95.dither).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true) }
}
/// A line cut into the gray.
struct W95Etch: View {
    var body: some View { VStack(spacing: 0) { Rectangle().fill(W95.shadow).frame(height: 1); Rectangle().fill(Color.white).frame(height: 1) }.accessibilityHidden(true) }
}
/// The dotted box around what's chosen.
struct W95Dots: View {
    var color = Color.black
    var body: some View { Rectangle().strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: [1, 1])).accessibilityHidden(true) }
}

/// A drawing of dots, a letter for each, in whatever color it's given.
struct W95Glyph: View {
    enum Which { case right, down, up, tick, cross }
    let which: Which, dot: CGFloat
    init(_ w: Which, dot: CGFloat = 2) { which = w; self.dot = dot }
    private var rows: [String] {
        switch which {
        case .right: return ["B...", "BB..", "BBB.", "BBBB", "BBB.", "BB..", "B..."]
        case .down: return ["BBBBBBB", ".BBBBB.", "..BBB..", "...B..."]
        case .up: return ["...B...", "..BBB..", ".BBBBB.", "BBBBBBB"]
        case .tick: return ["......B", ".....BB", "B...BBB", "BB.BBB.", "BBBBB..", ".BBB...", "..B...."]
        case .cross: return ["BB....BB", ".BB..BB.", "..BBBB..", "...BB...", "..BBBB..", ".BB..BB.", "BB....BB"]
        }
    }
    var body: some View {
        let r = rows
        Drawn(rows: r, dot: dot).frame(width: CGFloat(r[0].count) * dot, height: CGFloat(r.count) * dot).accessibilityHidden(true)
    }
    private struct Drawn: Shape {
        let rows: [String], dot: CGFloat
        func path(in b: CGRect) -> Path {
            var p = Path()
            for (y, row) in rows.enumerated() {
                for (x, c) in row.enumerated() where c == "B" { p.addRect(CGRect(x: b.minX + CGFloat(x) * dot, y: b.minY + CGFloat(y) * dot, width: dot, height: dot)) }
            }
            return p
        }
    }
}

/// A picture from the kit, dot for dot: 16, 32, or 64 points.
struct W95Pix: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat = 32) { self.name = name; self.side = side }
    var body: some View {
        Group {
            if let i = Kit.of("win95").icon(name, small: side < 25) { Image(uiImage: i).resizable().interpolation(.none) } else { Color.clear }
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }
}

/// Anything raised that goes in when it's pressed. `on`: held in, over the pattern. `main`: the black frame.
struct W95Face: View {
    var on = false, down = false, main = false, fill = W95.face
    var body: some View {
        if on || down {
            ZStack { W95Bevel(.pressed, fill: fill); if on { W95Dither().padding(2) } }
        } else if main {
            ZStack { Rectangle().fill(Color.black); W95Bevel(.button, fill: fill).padding(1) }
        } else { W95Bevel(.button, fill: fill) }
    }
}
struct W95Press: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        let by: CGFloat = c.isPressed ? 1 : 0
        c.label.foregroundStyle(enabled ? Color.black : W95.shadow).shadow(color: enabled ? Color.clear : Color.white, radius: 0, x: 1, y: 1).offset(x: by, y: by)
            .background { W95Face(down: c.isPressed) }.contentShape(Rectangle())
    }
}

/// A sunken line of fact, as in a status bar.
struct W95Panel: View {
    let text: String
    var bold = false
    var small = false
    var body: some View {
        Text(text).type(small ? .footnote : .body.weight(bold ? .bold : .regular)).foregroundStyle(Color.black).lineLimit(1).truncationMode(.tail)
            .padding(.horizontal, 8).padding(.vertical, 4).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background { W95Bevel(.status) }
    }
}

/// A line around things that belong together, with their name on it.
struct W95Group<C: View>: View {
    let title: AnyView?, side: CGFloat, content: C
    init(_ title: AnyView?, side: CGFloat = 10, @ViewBuilder content: () -> C) { self.title = title; self.side = side; self.content = content() }
    init(side: CGFloat = 10, @ViewBuilder content: () -> C) { title = nil; self.side = side; self.content = content() }
    init(name: String, side: CGFloat = 10, @ViewBuilder content: () -> C) { title = AnyView(Text(name)); self.side = side; self.content = content() }
    var body: some View {
        // the line runs through the middle of the name
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                title.type(.body).foregroundStyle(Color.black).lineLimit(2).padding(.horizontal, 4).background(W95.face).padding(.horizontal, 8).accessibilityAddTraits(.isHeader)
            }
            content.environment(\.w95Box, true).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, side).padding(.top, title == nil ? 8 : 2).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { line.padding(.top, title == nil ? 0 : 10) }
    }
    private var line: some View {
        ZStack {
            Rectangle().strokeBorder(Color.white, lineWidth: 1).padding(.leading, 1).padding(.top, 1)
            Rectangle().strokeBorder(W95.shadow, lineWidth: 1).padding(.trailing, 1).padding(.bottom, 1)
        }
        .accessibilityHidden(true)
    }
}
private struct W95BoxKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// On the gray of a group box, where rows have no lines between them.
    var w95Box: Bool { get { self[W95BoxKey.self] } set { self[W95BoxKey.self] = newValue } }
}
struct W95Row: View {
    let content: AnyView, place: RowPlace
    @Environment(\.w95Box) private var box
    var body: some View {
        content.frame(maxWidth: .infinity, minHeight: place.flush ? nil : 32, alignment: .leading)
            .padding(.horizontal, place.flush || box ? 0 : 10).padding(.vertical, place.flush ? 0 : box ? 6 : 8)
            .overlay(alignment: .bottom) {
                if !place.last && !place.bare && !box { Rectangle().fill(W95.face).frame(height: 1).padding(.horizontal, 2).accessibilityHidden(true) }
            }
    }
}

/// Whole blocks in a sunken line: as many as the reading fills, and at least one unless it's nothing.
struct W95Blocks: View {
    let fraction: Double, color: Color
    /// Blocks walking across, when nobody knows how long it'll take.
    var from: Int? = nil
    var body: some View {
        ZStack(alignment: .leading) {
            W95Bevel(.status)
            Bar(fraction: fraction, from: from).fill(color).padding(2)
        }
        .frame(height: 16)
    }
    private struct Bar: Shape {
        let fraction: Double, from: Int?
        func path(in r: CGRect) -> Path {
            let n = max(1, Int((r.width + 2) / 10))
            var lit = fraction <= 0 ? [] : Array(0..<max(1, Int((Double(n) * min(fraction, 1)).rounded())))
            if let from { lit = (0..<3).map { (from + $0) % n } }
            var p = Path()
            for i in lit { p.addRect(CGRect(x: r.minX + CGFloat(i) * 10, y: r.minY, width: 8, height: r.height)) }
            return p
        }
    }
}
struct W95Walk: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.16, paused: still)) { c in
            W95Blocks(fraction: 0, color: Skins.tokens.accent, from: still ? 0 : Int(c.date.timeIntervalSinceReferenceDate / 0.16) % 10_000)
        }
        .frame(minWidth: 84, maxWidth: 240).accessibilityLabel("Working")
    }
}

/// The pulse in its black well, with its number and word in two panels under it.
struct W95Scope: View {
    let pulse: PulseReading, line: AnyView
    var body: some View {
        VStack(spacing: 3) {
            line.padding(2).background { W95Bevel(.field, fill: .black) }
            HStack(spacing: 3) {
                W95Panel(text: pulse.live ? "\(pulse.number) bpm" : "-- bpm", bold: true).frame(width: 98)
                W95Panel(text: pulse.word, bold: true)
            }
            .accessibilityHidden(true)
        }
    }
}

/// The pointed thumb of a slider.
struct W95Thumb: Shape {
    func path(in b: CGRect) -> Path {
        let tip = b.width / 2
        var p = Path()
        p.move(to: CGPoint(x: b.minX, y: b.minY)); p.addLine(to: CGPoint(x: b.maxX, y: b.minY)); p.addLine(to: CGPoint(x: b.maxX, y: b.maxY - tip))
        p.addLine(to: CGPoint(x: b.midX, y: b.maxY)); p.addLine(to: CGPoint(x: b.minX, y: b.maxY - tip)); p.closeSubpath()
        return p
    }
}
