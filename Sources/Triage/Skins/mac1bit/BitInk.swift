import SwiftUI
import AppKit

// One bit. Everything is black or white, in whole dots, and a dot is a point. Gray is always one of the patterns.

enum Bit {
    /// Larger text: the small words become body words. The other sizes can only double, which wouldn't fit.
    static var big: Bool { Face.scale >= 1.15 }
    static func dots(_ asked: CGFloat) -> CGFloat { asked <= 12 ? (big ? 16 : 12) : asked < 23 ? 16 : asked < 40 ? 32 : 64 }
    /// Each face is drawn for one size: 12, 16, 32, or 64.
    static func face(_ dots: CGFloat, bold: Bool = false, italic: Bool = false) -> Font {
        let name = dots <= 12 ? (italic ? "Ward9-Italic" : bold ? "Ward9-Bold" : "Ward9") : dots <= 16 ? (bold ? "Ward12-Bold" : "Ward12") : dots <= 32 ? "Ward24-Bold" : "Ward48-Bold"
        return file(name, dots <= 12 ? 12 : dots <= 16 ? 16 : dots <= 32 ? 32 : 64)
    }
    private static var faces: [String: Font] = [:]
    /// Straight from its file: two of the faces give macOS the same name, and it mixes them up.
    static func file(_ name: String, _ size: CGFloat) -> Font {
        if let f = faces[name] { return f }
        var f = Font.custom(name, fixedSize: size)
        if let u = Kit.root?.appendingPathComponent("fonts/\(name).ttf"), let d = (CTFontManagerCreateFontDescriptorsFromURL(u as CFURL) as? [CTFontDescriptor])?.first {
            f = Font(CTFontCreateWithFontDescriptor(d, size, nil))
        }
        faces[name] = f
        return f
    }
    static var body: Font { face(16) }
    static var bold: Font { face(16, bold: true) }
    static var small: Font { big ? face(16) : face(12) }
    static var smallBold: Font { big ? face(16, bold: true) : face(12, bold: true) }
    static var large: Font { face(32) }

    private static var made: [String: NSImage] = [:]
    /// A picture made of dots that repeats, sharp at any scale.
    static func tile(_ key: String, _ w: Int, _ h: Int, clear: Bool = false, _ ink: (Int, Int) -> Bool) -> NSImage {
        if let i = made[key] { return i }
        let k = 2, pw = w * k, ph = h * k
        let i = NSImage(size: NSSize(width: w, height: h))
        if let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                    colorSpaceName: .deviceRGB, bytesPerRow: pw * 4, bitsPerPixel: 32), let p = r.bitmapData {
            for y in 0..<ph {
                for x in 0..<pw {
                    let on = ink(x / k, y / k), at = (y * pw + x) * 4, v: UInt8 = on || clear ? 0 : 255
                    p[at] = v; p[at + 1] = v; p[at + 2] = v; p[at + 3] = on || !clear ? 255 : 0
                }
            }
            r.size = i.size; i.addRepresentation(r)
        }
        made[key] = i
        return i
    }
    /// White where it was black, inside its outline: a chosen icon.
    static func inverted(_ name: String, _ from: NSImage) -> NSImage {
        if let i = made["inv " + name] { return i }
        var out = from
        if let c = from.cgImage(forProposedRect: nil, context: nil, hints: nil), let space = CGColorSpace(name: CGColorSpace.sRGB),
           let g = CGContext(data: nil, width: c.width, height: c.height, bitsPerComponent: 8, bytesPerRow: c.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            g.draw(c, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
            if let d = g.data {
                let p = d.bindMemory(to: UInt8.self, capacity: c.width * c.height * 4)
                for i in 0..<(c.width * c.height) { let a = p[i * 4 + 3]; for k in 0..<3 { p[i * 4 + k] = a - min(a, p[i * 4 + k]) } }
            }
            if let m = g.makeImage() { out = NSImage(cgImage: m, size: from.size) }
        }
        made["inv " + name] = out
        return out
    }
}

/// One of the patterns, filling its room.
enum BitPattern: String {
    case medium = "10 01", light = "1000 0010", dark = "0111 1101", slanted = "0001 0010 0100 1000", black = "1", white = "0"
    var image: NSImage {
        let rows = rawValue.split(separator: " ").map(Array.init)
        return Bit.tile("fill " + rawValue, 64, 64) { x, y in rows[y % rows.count][x % rows[0].count] == "1" }
    }
    var shading: GraphicsContext.Shading { self == .black ? .color(.black) : self == .white ? .color(.white) : .tiledImage(Image(nsImage: image)) }
}
struct BitFill: View {
    let pattern: BitPattern
    init(_ p: BitPattern) { pattern = p }
    var body: some View {
        switch pattern {
        case .black: Color.black
        case .white: Color.white
        default: Image(nsImage: pattern.image).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true)
        }
    }
}
/// The pulse's paper: a dot every `step`, and a dotted line every fifth one, both ways.
struct BitPaper: View {
    var step = 8
    var body: some View {
        let s = step, side = s * 5
        Image(nsImage: Bit.tile("paper \(s)", side, side) { x, y in y == 0 ? x % 2 == 0 : x == 0 ? y % 2 == 0 : x % s == 0 && y % s == 0 })
            .resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true)
    }
}
struct BitLine: View { var body: some View { Color.black.frame(height: 1).accessibilityHidden(true) } }
struct BitSide: View { var body: some View { Color.black.frame(width: 1).accessibilityHidden(true) } }
/// A dotted line, across or down.
struct BitDots: View {
    var down = false
    var body: some View {
        Image(nsImage: Bit.tile("dots", 64, 64, clear: true) { x, y in (x + y) % 2 == 0 }).resizable(resizingMode: .tile).interpolation(.none)
            .frame(width: down ? 1 : nil, height: down ? nil : 1).accessibilityHidden(true)
    }
}

/// White, with a line of `n` dots around it, and a hard shadow of one dot when it stands off the paper.
struct BitFrame: View {
    var n: CGFloat = 1, raised = false, fill: Color = .white
    var body: some View {
        ZStack {
            if raised { Color.black.offset(x: 1, y: 1) }
            fill
            Rectangle().strokeBorder(Color.black, lineWidth: n)
        }
    }
}
/// A dotted frame: not available.
struct BitOff: View {
    var body: some View { Color.white.overlay(Rectangle().strokeBorder(Color.black, style: StrokeStyle(lineWidth: 1, dash: [1, 1]))) }
}

/// A block whose corners step in by whole dots, row by row.
struct BitStepped: Shape {
    let steps: [CGFloat]
    var inset: CGFloat = 0
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: inset, dy: inset), k = CGFloat(steps.count)
        var p = Path()
        guard b.width > 0, b.height > 2 * k else { return p }
        for (i, s) in steps.enumerated() {
            let y = CGFloat(i)
            p.addRect(CGRect(x: b.minX + s, y: b.minY + y, width: b.width - 2 * s, height: 1))
            p.addRect(CGRect(x: b.minX + s, y: b.maxY - y - 1, width: b.width - 2 * s, height: 1))
        }
        p.addRect(CGRect(x: b.minX, y: b.minY + k, width: b.width, height: b.height - 2 * k))
        return p
    }
}

private struct BitAskingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Inside a question: the likely answer has its ring.
    var bitAsking: Bool { get { self[BitAskingKey.self] } set { self[BitAskingKey.self] = newValue } }
}

/// Twenty dots high, corners of three. Pressed: white on black. The answer Return gives has a ring around it.
struct BitButton: View {
    let p: ButtonParts
    @Environment(\.bitAsking) private var asking
    var body: some View {
        if p.kind == .quiet { words } else { face }
    }
    private var words: some View {
        p.label.font(Bit.bold).lineLimit(1).foregroundStyle(Color.black).padding(.bottom, 2)
            .overlay(alignment: .bottom) { if p.on { if p.pressed { BitLine() } else { BitDots() } } }.frame(minHeight: 20)
            .overlay { if p.focused { Rectangle().strokeBorder(Color.black, lineWidth: 2).padding(-4) } }
    }
    private var face: some View {
        let ring = asking && p.kind == .main && p.on
        return p.label.font(p.on ? Bit.bold : Bit.body).lineLimit(1).foregroundStyle(p.pressed && p.on ? Color.white : Color.black)
            .padding(.horizontal, 10).frame(minWidth: p.small ? 0 : 59, minHeight: 20)
            .background {
                if p.on {
                    ZStack {
                        if ring { ZStack { BitStepped(steps: [5, 3, 2, 1, 1]).fill(Color.black); BitStepped(steps: [3, 1, 1], inset: 3).fill(Color.white) }.padding(-4) }
                        BitStepped(steps: [3, 1, 1]).fill(Color.black)
                        if !p.pressed { BitStepped(steps: [2, 1], inset: 1).fill(Color.white) }
                    }
                } else { BitOff() }
            }
            .overlay { if p.focused && !ring { Rectangle().strokeBorder(Color.black, lineWidth: 2).padding(-4) } }
    }
}

/// Small pictures drawn dot by dot.
struct BitArt: View {
    enum Name { case up, down, size, check, popup, left, right, window }
    let name: Name
    var ink = Color.black
    private static let art: [Name: [String]] = [
        .up: ["......##......", ".....#..#.....", "....#....#....", "...#......#...", "..#........#..", ".####....####.", "....#....#....", "....#....#....", "....#....#....", "....######...."],
        .size: ["#######...", "#.....#...", "#.....#...", "#.....####", "#.....#..#", "#.....#..#", "#######..#", "...#.....#", "...#.....#", "...#######"],
        .check: ["........#", ".......##", "#.....##.", "##...##..", ".##.##...", "..###....", "...#....."],
        .popup: ["###########", ".#########.", "..#######..", "...#####...", "....###....", ".....#....."],
        .right: ["#.....", "###...", "#####.", "######", "#####.", "###...", "#....."],
        .left: [".....#", "...###", ".#####", "######", ".#####", "...###", ".....#"],
        .window: ["##############", "#.#..........#", "#.#..........#", "##############", "#............#", "#............#", "#............#", "#............#", "#............#", "#............#", "#............#", "##############"],
    ]
    var body: some View {
        let rows: [String] = name == .down ? (Self.art[.up] ?? []).reversed() : (Self.art[name] ?? [])
        Canvas { g, _ in
            var p = Path()
            for (y, r) in rows.enumerated() { for (x, c) in r.enumerated() where c == "#" { p.addRect(CGRect(x: x, y: y, width: 1, height: 1)) } }
            g.fill(p, with: .color(ink))
        }
        .frame(width: CGFloat(rows.first?.count ?? 0), height: CGFloat(rows.count)).accessibilityHidden(true)
    }
}

/// The theme's own drawing at its own size: 16 dots in rows, 32 in windows. `on`: white on black.
struct BitPic: View {
    let name: String
    var big = false, on = false
    var body: some View {
        if let i = Kit.of("mac1bit").icon(name, small: !big) {
            Image(nsImage: on ? Bit.inverted(name + (big ? "" : "-s"), i) : i).resizable().interpolation(.none).frame(width: big ? 32 : 16, height: big ? 32 : 16).accessibilityHidden(true)
        }
    }
}
/// An app is a small window with its first letter in it.
struct BitApp: View {
    let name: String
    var body: some View {
        ZStack(alignment: .top) {
            BitFrame().frame(width: 15, height: 14)
            Color.black.frame(width: 15, height: 3)
            Text(name.prefix(1).uppercased()).font(Bit.face(12, bold: true)).foregroundStyle(Color.black).frame(width: 15, height: 12).offset(y: 3)
        }
        .frame(width: 16, height: 16).accessibilityHidden(true)
    }
}
/// A number in a black box.
struct BitCount: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").font(Bit.face(12, bold: true)).foregroundStyle(Color.white).padding(.horizontal, 3).frame(minWidth: 11, minHeight: 12).background { Color.black }
    }
}
/// Twelve dots across: empty, an X, or a dash.
struct BitBox: View {
    let on: Bool
    var some = false, enabled = true
    var body: some View {
        ZStack {
            if enabled { BitFrame() } else { BitOff() }
            if some { Color.black.frame(width: 6, height: 2) }
            else if on {
                Canvas { g, _ in
                    var p = Path()
                    for i in 1...10 { let k = CGFloat(i); p.addRect(CGRect(x: k, y: k, width: 1, height: 1)); p.addRect(CGRect(x: k, y: 11 - k, width: 1, height: 1)) }
                    g.fill(p, with: .color(.black))
                }
            }
        }
        .frame(width: 12, height: 12)
    }
}

/// An amount: patterns side by side in a frame, and a mark where Triage speaks up.
struct BitAmount: View {
    let parts: [(BitPattern, Double)]
    var tall: CGFloat = 14, mark: Double? = nil
    var body: some View {
        Canvas { g, s in
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(.white))
            var x: CGFloat = 1
            for (p, v) in parts where v > 0 {
                let w = min(max(2, ((s.width - 2) * CGFloat(v)).rounded()), s.width - 1 - x)
                guard w > 0 else { continue }
                g.fill(Path(CGRect(x: x, y: 1, width: w, height: s.height - 2)), with: p.shading)
                x += w
                if x < s.width - 1 { g.fill(Path(CGRect(x: x, y: 0, width: 1, height: s.height)), with: .color(.black)) }
            }
            if let m = mark {
                let at = min(max((s.width * CGFloat(m)).rounded(), 3), s.width - 5)
                g.fill(Path(CGRect(x: at - 1, y: 1, width: 4, height: s.height - 2)), with: .color(.white))
                g.fill(Path(CGRect(x: at, y: 0, width: 2, height: s.height)), with: .color(.black))
            }
            g.stroke(Path(CGRect(x: 0.5, y: 0.5, width: s.width - 1, height: s.height - 1)), with: .color(.black), lineWidth: 1)
        }
        .frame(height: tall).accessibilityHidden(true)
    }
}
struct BitKey: View {
    let pattern: BitPattern, word: String
    var body: some View {
        HStack(spacing: 6) { BitFill(pattern).frame(width: 12, height: 12).overlay(Rectangle().strokeBorder(Color.black, lineWidth: 1)); Text(word).font(Bit.small).lineLimit(1) }.fixedSize()
    }
}

/// The heart's last 24 hours: gray is Calm, black is Busy, slanted is Working hard, and only the words that appear are in the key.
struct BitDay: View {
    let day: HomeModel.Day
    private static func pattern(_ b: Double) -> BitPattern { let n = Int(b.rounded()); return n < 100 ? .medium : n < 140 ? .black : .slanted }
    var body: some View {
        let d = EraDay(day), top = max(120, d.bars.max() ?? 0)
        let all: [(BitPattern, String)] = [(.medium, "Calm"), (.black, "Busy"), (.slanted, "Working hard")]
        let words = all.filter { w in d.bars.contains { $0 > 0 && Self.pattern($0) == w.0 } }
        VStack(alignment: .leading, spacing: 6) {
            Canvas { g, s in
                let left: CGFloat = 26, foot = s.height - 16, step = ((s.width - left) / 24).rounded(.down)
                func y(_ v: Double) -> CGFloat { foot - ((foot - 6) * CGFloat(v / top)).rounded() }
                for l in [60.0, 120] {
                    var p = Path()
                    for x in stride(from: left, to: left + step * 24 - 2, by: 2) { p.addRect(CGRect(x: x, y: y(l), width: 1, height: 1)) }
                    g.fill(p, with: .color(.black))
                    g.draw(Text("\(Int(l))").font(Bit.face(12)).foregroundStyle(Color.black), at: CGPoint(x: left - 6, y: y(l)), anchor: .trailing)
                }
                for (i, v) in d.bars.enumerated() where v > 0 {
                    let r = CGRect(x: left + CGFloat(i) * step, y: y(v), width: step - 2, height: foot - y(v) + 1)
                    g.fill(Path(r), with: .color(.black)); g.fill(Path(r.insetBy(dx: 1, dy: 1)), with: Self.pattern(v).shading)
                }
                g.fill(Path(CGRect(x: left, y: foot, width: step * 24 - 2, height: 1)), with: .color(.black))
                for i in 0..<24 {
                    guard let w = d.label(i, every: 6) else { continue }
                    let x = left + CGFloat(i) * step + (i == 23 ? step - 2 : 0)
                    g.draw(Text(w).font(Bit.face(12)).foregroundStyle(Color.black), at: CGPoint(x: x, y: foot + 10), anchor: i == 23 ? .trailing : .leading)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: 20) { ForEach(words, id: \.1) { BitKey(pattern: $0.0, word: $0.1) } }.padding(.leading, 26)
        }
        .accessibilityElement(children: .combine).accessibilityLabel("Heart, last 24 hours. \(day.line)")
    }
}

/// A line of recent values, one dot thick.
struct BitTrace: View {
    let values: [Double]
    let range: ClosedRange<Double>
    var ink = Color.black
    var body: some View {
        Canvas { g, s in
            guard values.count > 1, s.width > 4 else { return }
            let lo = range.lowerBound, span = max(range.upperBound - lo, 0.0001), n = Int(s.width)
            var p = Path(), was: CGFloat?
            for x in 0..<n {
                let at = Double(x) / Double(n - 1) * Double(values.count - 1), i = Int(at), j = min(i + 1, values.count - 1)
                let v = values[i] + (values[j] - values[i]) * (at - Double(i))
                let y = ((s.height - 1) * CGFloat(1 - min(max((v - lo) / span, 0), 1))).rounded(), top = min(was ?? y, y), end = max(was ?? y, y)
                p.addRect(CGRect(x: CGFloat(x), y: top, width: 1, height: end - top + 1)); was = y
            }
            g.fill(p, with: .color(ink))
        }
        .accessibilityHidden(true)
    }
}
