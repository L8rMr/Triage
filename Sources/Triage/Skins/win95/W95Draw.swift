import SwiftUI
import AppKit

// The lines, letters, and little drawings of 1995. One dot is one point, so everything lands on whole pixels.

enum W95 {
    static func c(_ v: UInt32) -> Color { Color(hex6: v) }
    static let face = c(0xC0C0C0), lit = c(0xDFDFDF), shadow = c(0x808080), navy = c(0x000080), tip = c(0xFFFFE1), lime = c(0x00FF00)
    static let blue = c(0x0000FF), pink = c(0xFF00FF), purple = c(0x800080), green = c(0x008000), deepGreen = c(0x004000), teal = c(0x008080), maroon = c(0x800000)

    /// The strike nearest to what's asked, and only ever at the size it was drawn.
    static func cut(_ want: CGFloat, fixed: Bool = false) -> Int {
        let sizes = fixed ? [13, 16] : [11, 13, 16, 19, 24]
        return sizes.min { abs(CGFloat($0) - want) < abs(CGFloat($1) - want) } ?? 11
    }
    private static var made: [String: Font] = [:]
    static func strike(_ size: Int, bold: Bool, fixed: Bool) -> Font {
        let name = fixed ? "TriageFixed\(size)-Regular" : "TriageDialog\(size)-\(bold ? "Bold" : "Regular")"
        if let f = made[name] { return f }
        let f = Font((NSFont(name: name, size: CGFloat(size)) ?? .systemFont(ofSize: CGFloat(size), weight: bold ? .bold : .regular)) as CTFont)
        made[name] = f
        return f
    }
    static func font(_ size: CGFloat = 11, bold: Bool = false, fixed: Bool = false) -> Font { strike(cut(size * Face.scale, fixed: fixed), bold: bold, fixed: fixed) }
    /// How much taller a line is than at the normal size: every control grows by that.
    static var grow: CGFloat { [11: 0, 13: 3, 16: 7, 19: 11, 24: 16][cut(11 * Face.scale)] ?? 0 }

    // MARK: Patterns, made once

    private static func tile(_ side: Int, _ dots: @escaping (Int, Int) -> NSColor?) -> NSImage {
        let n = CGFloat(side)
        return NSImage(size: NSSize(width: n, height: n), flipped: true) { _ in
            NSGraphicsContext.current?.shouldAntialias = false
            for y in 0..<side { for x in 0..<side { if let c = dots(x, y) { c.setFill(); NSRect(x: x, y: y, width: 1, height: 1).fill() } } }
            return true
        }
    }
    /// One dot white, one gray: what's held in, and the empty part of a scroll bar.
    static let dither = tile(2) { x, y in (x + y) % 2 == 0 ? .white : NSColor(srgbRed: 0.7529, green: 0.7529, blue: 0.7529, alpha: 1) }
    static let dotted = tile(2) { x, y in (x + y) % 2 == 0 ? NSColor(srgbRed: 0.502, green: 0.502, blue: 0.502, alpha: 1) : nil }
    static func scope(_ step: Int) -> NSImage { step == 16 ? grid16 : grid12 }
    private static let lines = NSColor(srgbRed: 0, green: 0.502, blue: 0, alpha: 1)
    private static let grid12 = tile(12) { x, y in (y == 11 && x % 2 == 0) || (x == 11 && y % 2 == 0) ? lines : nil }
    private static let grid16 = tile(16) { x, y in (y == 15 && x % 2 == 0) || (x == 15 && y % 2 == 0) ? lines : nil }
}

struct W95Tile: View {
    let image: NSImage
    var body: some View { Image(nsImage: image).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true) }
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
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A line cut into the gray.
struct W95Etch: View {
    var body: some View { VStack(spacing: 0) { Rectangle().fill(W95.shadow).frame(height: 1); Rectangle().fill(Color.white).frame(height: 1) }.accessibilityHidden(true) }
}
struct W95DottedBox: View {
    var color = Color.black
    var body: some View { Rectangle().strokeBorder(color, style: StrokeStyle(lineWidth: 1, dash: [1, 1])).allowsHitTesting(false).accessibilityHidden(true) }
}

/// Anything raised that goes in when it's pressed. `on`: held in, over the pattern. `main`: the black frame.
struct W95Face: View {
    var on = false, down = false, main = false
    var body: some View {
        if on || down {
            ZStack { W95Bevel(.pressed); if on && !down { W95Tile(image: W95.dither).padding(2) } }
        } else if main {
            ZStack { Rectangle().fill(Color.black); W95Bevel(.button).padding(1) }
        } else { W95Bevel(.button) }
    }
}

/// Small drawings of dots.
struct W95Glyph: Shape {
    enum Which { case right, left, down, up, tick, close, max, min }
    let which: Which
    init(_ w: Which) { which = w }
    private var rows: [String] {
        switch which {
        case .right: return ["#...", "##..", "###.", "####", "###.", "##..", "#..."]
        case .left: return ["...#", "..##", ".###", "####", ".###", "..##", "...#"]
        case .down: return ["#######", ".#####.", "..###..", "...#..."]
        case .up: return ["...#...", "..###..", ".#####.", "#######"]
        case .tick: return ["......#", ".....##", "#...###", "##.###.", "#####..", ".###...", "..#...."]
        case .close: return ["##....##", ".##..##.", "..####..", "...##...", "..####..", ".##..##.", "##....##"]
        case .max: return ["#########", "#########", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#.......#", "#########"]
        case .min: return ["######...", "######..."]
        }
    }
    var size: CGSize { CGSize(width: rows[0].count, height: rows.count) }
    func path(in b: CGRect) -> Path {
        var p = Path()
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() where c == "#" { p.addRect(CGRect(x: b.minX + CGFloat(x), y: b.minY + CGFloat(y), width: 1, height: 1)) }
        }
        return p
    }
    /// At its own size.
    func drawn(_ c: Color = .black) -> some View { fill(c).frame(width: size.width, height: size.height).accessibilityHidden(true) }
}

/// A picture from the kit, dot for dot; drained of color when what it's on is switched off.
struct W95Pix: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat = 16) { self.name = name; self.side = side }
    @Environment(\.isEnabled) private var on
    private var own: NSImage? { name == "w95.pin" ? W95Art.pin : name == "w95.terminal" ? W95Art.terminal : name == "w95.delete" ? W95Art.delete : nil }
    var body: some View {
        Group {
            if let i = own ?? Kit.of("win95").icon(name, small: side < 25) {
                if on { Image(nsImage: i).resizable().interpolation(.none) } else {
                    let shape = Image(nsImage: i).resizable().renderingMode(.template).interpolation(.none)
                    ZStack { shape.foregroundStyle(Color.white).offset(x: 1, y: 1); shape.foregroundStyle(W95.shadow) }
                }
            } else { Color.clear }
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }
}

/// The few pictures the kit has no name for, dot by dot: a digit is one of the sixteen colors, a point is nothing, and a capital after
/// one says how many times it repeats (C is three).
enum W95Art {
    private static let colors: [UInt32] = [0x000000, 0x800000, 0x008000, 0x808000, 0x000080, 0x800080, 0x008080, 0xC0C0C0, 0x808080, 0xFF0000, 0x00FF00, 0xFFFF00, 0x0000FF, 0xFF00FF, 0x00FFFF, 0xFFFFFF]
    static let pin = make(".Y0.O00.M0f90.K0f9C0.F0Df9E0.F09I0.F09F00.H09D0.J00990.J08.090.I08.C00.H08.E0.G08.M08.Z.C"), terminal = make(".P8O084N084N084N08f7L808f0L808f00a0I808f0Ca0H808f0Da0G808f0Ca0H808f00a0CaD00808f0L808f8M0Q.P"), delete = make(".Z.H11.I11.D11.G11.F11.E11.H11.C11.J11.11.L1C.M1C.L11.11.J11.C11.H11.E11.F11.G11.D11.I11.Z.G")
    private static func make(_ s: String) -> NSImage {
        var dots: [Int] = []
        for ch in s {
            if ch == "." { dots.append(-1) }
            else if let a = ch.asciiValue, a >= 65, a <= 90, let l = dots.last { dots += Array(repeating: l, count: Int(a) - 65) }
            else if let v = ch.hexDigitValue { dots.append(v) }
        }
        let all = dots
        return NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
            NSGraphicsContext.current?.shouldAntialias = false
            for (i, d) in all.enumerated() where d >= 0 {
                let v = colors[d]
                NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1).setFill()
                NSRect(x: i % 16, y: i / 16, width: 1, height: 1).fill()
            }
            return true
        }
    }
}

/// Words that go gray with a white edge below and to the right when they're off.
struct W95Words: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on { content.foregroundStyle(Color.black) } else { content.foregroundStyle(W95.shadow).background { content.foregroundStyle(Color.white).offset(x: 1, y: 1) } }
    }
}

struct W95Press: ButtonStyle {
    var on = false, pad: CGFloat = 0
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        let by: CGFloat = c.isPressed || on ? 1 : 0
        c.label.font(W95.font()).lineLimit(1).modifier(W95Words(on: enabled)).padding(.horizontal, pad).offset(x: by, y: by).background { W95Face(on: on, down: c.isPressed) }.contentShape(Rectangle())
    }
}

/// A toolbar's button: a picture, and words when there's room.
struct W95Tool: View {
    let icon: String
    var words: String? = nil
    var on = false
    let help: String, run: () -> Void
    var body: some View {
        Button(action: run) {
            HStack(spacing: 4) { W95Pix(icon); if let words { Text(words).fixedSize() } }
                .frame(minWidth: 23, minHeight: 22 + W95.grow)
        }
        .buttonStyle(W95Press(on: on, pad: words == nil ? 0 : 6)).iconHelp(help)
    }
}

/// A thin sunken line of fact, as in a status bar.
struct W95Cell: View {
    let words: Text
    init(_ t: Text) { words = t }
    init(_ t: String) { words = Text(t) }
    var body: some View {
        words.font(W95.font()).foregroundStyle(Color.black).lineLimit(1).truncationMode(.tail)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 20 + W95.grow, alignment: .leading).background { W95Bevel(.status) }
    }
}
/// "**78 bpm** Calm": some of it in bold.
func w95Bold(_ a: String, _ b: String = "") -> Text { Text(a).font(W95.font(bold: true)) + Text(b.isEmpty ? "" : " " + b).font(W95.font()) }

/// A box with its name in the top edge.
struct W95Group<C: View>: View {
    let name: String, pad: EdgeInsets
    let content: C
    init(_ name: String = "", pad: EdgeInsets = EdgeInsets(top: 9, leading: 9, bottom: 9, trailing: 9), @ViewBuilder content: () -> C) { self.name = name; self.pad = pad; self.content = content() }
    var body: some View {
        content.padding(pad).padding(.top, name.isEmpty ? 0 : 10 + W95.grow).frame(maxWidth: .infinity, alignment: .topLeading)
            .background {
                ZStack(alignment: .topLeading) {
                    W95Etched().padding(.top, name.isEmpty ? 0 : 6 + (W95.grow / 2).rounded(.down))
                    if !name.isEmpty {
                        Text(name).font(W95.font()).foregroundStyle(Color.black).lineLimit(1).padding(.horizontal, 3).background { PageGround.plain(W95.face, false) }.padding(.leading, 7).accessibilityAddTraits(.isHeader)
                    }
                }
            }
    }
}
/// A gray line with a white one beside it.
struct W95Etched: View {
    var body: some View {
        ZStack {
            Rectangle().strokeBorder(Color.white, lineWidth: 1).padding(.leading, 1).padding(.top, 1)
            Rectangle().strokeBorder(W95.shadow, lineWidth: 1).padding(.trailing, 1).padding(.bottom, 1)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// White, and set into the gray.
struct W95Well<C: View>: View {
    var fill = Color.white
    @ViewBuilder let content: C
    var body: some View { content.padding(2).background { W95Bevel(.field, fill: fill) } }
}

/// Whole blocks in a sunken line: as many as the reading fills, and at least one unless it's nothing.
struct W95Blocks: View {
    let value: Double
    var mark: Double? = nil
    var height: CGFloat = 13
    var body: some View {
        Canvas { g, s in
            let n = max(1, Int((s.width - 4 + 2) / 10)), lit = value > 0 ? max(1, Int((Double(n) * min(value, 1)).rounded())) : 0
            var p = Path()
            for i in 0..<lit { p.addRect(CGRect(x: 2 + CGFloat(i) * 10, y: 2, width: 8, height: s.height - 4)) }
            g.fill(p, with: .color(W95.navy))
            if let mark { g.fill(Path(CGRect(x: (1 + (s.width - 2) * CGFloat(min(max(mark, 0), 1))).rounded(), y: 1, width: 1, height: s.height - 2)), with: .color(W95.maroon)) }
        }
        .frame(height: height).background { W95Bevel(.status, fill: nil) }
    }
}

/// The pulse on its black screen, over a dotted grid.
struct W95Scope: View {
    let place: PulseStyle.Place
    var grid: Int? = 12
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        W95Well(fill: .black) {
            PulseLine(bpm: monitor.bpm, color: W95.lime, place: place).background { if let grid { W95Tile(image: W95.scope(grid)) } }
        }
    }
}

/// A filled chart in a white well: gray lines over it, and the edge on top. One reading for each column of dots, and no curves.
struct W95Chart: View, Equatable {
    let points: [CGPoint], fill: Color, edge: Color
    var rows = 4, columns = 6
    var body: some View {
        W95Well {
            Canvas { g, s in
                let w = Int(s.width), h = s.height
                if points.count > 1 {
                    var area = Path(), line = Path(), last: CGFloat?, i = 0
                    for x in 0..<w {
                        let t = Double(x) / Double(max(w - 1, 1))
                        while i < points.count - 2, Double(points[i + 1].x) < t { i += 1 }
                        let a = points[i], b = points[i + 1], part = b.x > a.x ? min(max((t - Double(a.x)) / Double(b.x - a.x), 0), 1) : 0
                        let v = Double(a.y) + (Double(b.y) - Double(a.y)) * part
                        let y = ((h - 1) * (1 - CGFloat(v))).rounded()
                        area.addRect(CGRect(x: CGFloat(x), y: y, width: 1, height: h - y))
                        let from = last ?? y
                        line.addRect(CGRect(x: CGFloat(x), y: min(from, y), width: 1, height: max(1, abs(from - y))))
                        last = y
                    }
                    g.fill(area, with: .color(fill))
                    lines(g, s)
                    g.fill(line, with: .color(edge))
                } else { lines(g, s) }
            }
        }
    }
    private func lines(_ g: GraphicsContext, _ s: CGSize) {
        guard rows > 0 else { return }
        var p = Path()
        for i in 1..<rows { p.addRect(CGRect(x: 0, y: (s.height * CGFloat(i) / CGFloat(rows)).rounded(), width: s.width, height: 1)) }
        for i in 1..<columns { p.addRect(CGRect(x: (s.width * CGFloat(i) / CGFloat(columns)).rounded(), y: 0, width: 1, height: s.height)) }
        g.fill(p, with: .color(W95.face))
    }
}
/// With numbers at its left and the first and last moment under it.
struct W95ChartFrame: View {
    let chart: W95Chart, scale: [String], under: [String]
    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(scale.indices, id: \.self) { i in
                    Text(scale[i]).fixedSize()
                    if i < scale.count - 1 { Spacer(minLength: 0) }
                }
            }
            .padding(.bottom, 13 + W95.grow).frame(minWidth: 20, alignment: .trailing)
            VStack(spacing: 2) {
                chart.equatable()
                HStack(spacing: 0) {
                    ForEach(under.indices, id: \.self) { i in
                        if i > 0 { Spacer(minLength: 0) }
                        Text(under[i]).fixedSize()
                    }
                }
                .frame(height: 13 + W95.grow)
            }
        }
        .font(W95.font()).foregroundStyle(Color.black).accessibilityHidden(true)
    }
}

/// How busy an app has been: gray, with a navy line, as high as its own highest.
struct W95Trend: View, Equatable {
    let values: [Double]
    var body: some View {
        Canvas { g, s in
            guard values.count > 1 else { return }
            let top = max(1, (values.max() ?? 1) * 1.15), h = s.height
            var area = Path(), line = Path(), last: CGFloat?
            for x in 0..<Int(s.width) {
                let v = values[min(values.count - 1, x * values.count / max(1, Int(s.width)))], y = ((h - 1) * (1 - CGFloat(v / top))).rounded(), from = last ?? y
                area.addRect(CGRect(x: CGFloat(x), y: y, width: 1, height: h - y))
                line.addRect(CGRect(x: CGFloat(x), y: min(from, y), width: 1, height: max(1, abs(from - y))))
                last = y
            }
            g.fill(area, with: .color(W95.face)); g.fill(line, with: .color(W95.navy))
        }
        .frame(width: 76, height: 13).accessibilityHidden(true)
    }
}

// MARK: - Lists

struct W95Col { let title: String; var width: CGFloat? = nil; var right = false; var key: String? = nil }

struct W95Head: View {
    let title: String
    var sorted = false, up = true, right = false
    var body: some View {
        HStack(spacing: 6) {
            if right { Spacer(minLength: 0) }
            Text(title).lineLimit(1)
            if sorted { W95Glyph(up ? .up : .down).drawn(W95.shadow) }
            if !right { Spacer(minLength: 0) }
        }
        .font(W95.font()).foregroundStyle(Color.black).padding(.horizontal, 6).frame(height: 18 + W95.grow).background { W95Bevel(.button) }
    }
}
struct W95Heads: View {
    let cols: [W95Col]
    var sort: (key: String, up: Bool)? = nil
    var pick: (String) -> Void = { _ in }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(cols.indices, id: \.self) { i in
                let c = cols[i], head = W95Head(title: c.title, sorted: c.key != nil && sort?.key == c.key, up: sort?.up ?? true, right: c.right)
                Group { if let k = c.key { Button { pick(k) } label: { head.contentShape(Rectangle()) }.buttonStyle(.plain) } else { head } }
                    .frame(width: c.width).frame(maxWidth: c.width == nil ? .infinity : nil)
            }
        }
    }
}
/// The words that light up when something's chosen.
struct W95Name: View {
    let words: AnyView, on: Bool
    init(_ t: String, on: Bool = false) { words = AnyView(Text(t).font(W95.font()).lineLimit(1).truncationMode(.tail)); self.on = on }
    init(view: AnyView, on: Bool) { words = view; self.on = on }
    var body: some View {
        words.foregroundStyle(on ? Color.white : Color.black).padding(.horizontal, 2).padding(.vertical, 1)
            .background { if on { W95.navy; W95DottedBox(color: W95.c(0xFFFF7F)) } }
    }
}
/// One line of a list: a picture, its name, and what there is to say about it.
struct W95Line: View {
    let cols: [W95Col], icon: AnyView, name: String
    var on = false
    var height: CGFloat = 17
    let rest: [AnyView]
    init(_ cols: [W95Col], icon: AnyView, name: String, on: Bool = false, height: CGFloat = 17, rest: [AnyView]) { self.cols = cols; self.icon = icon; self.name = name; self.on = on; self.height = height; self.rest = rest }
    init(_ cols: [W95Col], icon: AnyView, name: String, on: Bool = false, height: CGFloat = 17, words: [String]) {
        self.init(cols, icon: icon, name: name, on: on, height: height, rest: words.map { AnyView(Text($0).lineLimit(1).truncationMode(.tail)) })
    }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(cols.indices, id: \.self) { i in
                let c = cols[i], side: Alignment = c.right ? .trailing : .leading
                Group {
                    if i == 0 { HStack(spacing: 2) { icon; W95Name(name, on: on) }.padding(.leading, 2) }
                    else if i - 1 < rest.count { rest[i - 1].padding(.horizontal, 6) }
                }
                .frame(width: c.width, alignment: side).frame(maxWidth: c.width == nil ? .infinity : nil, alignment: side)
            }
        }
        .font(W95.font()).foregroundStyle(Color.black).frame(height: height + W95.grow).contentShape(Rectangle())
    }
}

/// An app's own picture, at the size of the list.
struct W95AppPic: View {
    let app: AppUsage
    var body: some View { AppIcon(app: app, size: 16) }
}

/// The slider's thumb: a small block that comes to a point.
struct W95Thumb: View {
    var body: some View {
        Canvas { g, s in
            func put(_ c: Color, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            let w = s.width, half = (w / 2).rounded(.down), body = s.height - half
            put(W95.face, 0, 0, w, body); put(.white, 0, 0, w - 1, 1); put(.white, 0, 0, 1, body); put(.black, w - 1, 0, 1, body); put(W95.shadow, w - 2, 1, 1, body - 1)
            var d: CGFloat = 1
            while d <= half {
                let y = body + d - 1, wide = w - 2 * d
                if wide > 0 { put(W95.face, d, y, wide, 1); put(.white, d, y, 1, 1); if wide > 2 { put(W95.shadow, d + wide - 2, y, 1, 1) }; put(.black, d + wide - 1, y, 1, 1) }
                d += 1
            }
        }
        .frame(width: 11, height: 21)
    }
}
struct W95Radio: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            Circle().strokeBorder(LinearGradient(stops: [.init(color: W95.shadow, location: 0.5), .init(color: .white, location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            Circle().strokeBorder(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: W95.lit, location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).padding(1)
            if on { Circle().fill(Color.black).frame(width: 4, height: 4) }
        }
        .frame(width: 12, height: 12).accessibilityHidden(true)
    }
}
