import SwiftUI
import UIKit

// One bit. Everything is black or white, in whole dots of the screen's own pixels: 4 of them on most phones, more with
// larger text. Gray is always one of the patterns.

@MainActor enum MacDot {
    /// How many of the screen's pixels make a dot.
    static var px: Int {
        let scale = UIScreen.main.scale, plain = Int((scale * 1.34).rounded())
        let big = UIFontMetrics(forTextStyle: .body).scaledValue(for: 100) / 100
        return plain + (big > 1.6 ? 2 : big > 1.2 ? 1 : 0)
    }
    /// One dot in points.
    static var u: CGFloat { CGFloat(px) / UIScreen.main.scale }

    private static var tiles: [String: UIImage] = [:]
    /// Rows top to bottom, 1 is ink, as a small picture that repeats.
    static func tile(_ key: String, _ w: Int, _ h: Int, _ ink: (Int, Int) -> Bool) -> UIImage {
        let name = "\(key) \(px)"
        if let i = tiles[name] { return i }
        let u = u, f = UIGraphicsImageRendererFormat()
        f.scale = UIScreen.main.scale; f.opaque = true
        let i = UIGraphicsImageRenderer(size: CGSize(width: CGFloat(w) * u, height: CGFloat(h) * u), format: f).image { c in
            UIColor.white.setFill(); c.fill(CGRect(x: 0, y: 0, width: CGFloat(w) * u, height: CGFloat(h) * u))
            UIColor.black.setFill()
            for y in 0..<h { for x in 0..<w where ink(x, y) { c.fill(CGRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: u, height: u)) } }
        }
        tiles[name] = i
        return i
    }
}
/// This many dots, in points.
@MainActor func dots(_ n: CGFloat) -> CGFloat { n * MacDot.u }

/// One of the patterns, filling its room.
struct MacFill: View {
    enum Pattern: String { case medium = "10 01", light = "1000 0010", dark = "0111 1101", slanted = "0001 0010 0100 1000", across = "10", down = "1 0" }
    let pattern: Pattern
    init(_ p: Pattern) { pattern = p }
    var body: some View {
        let rows = pattern.rawValue.split(separator: " ").map { Array($0) }
        let i = MacDot.tile(pattern.rawValue, rows[0].count, rows.count) { x, y in rows[y][x] == "1" }
        Image(uiImage: i).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true)
    }
}
/// The pulse's paper: a dot every 6, and a dotted line every fifth step both ways.
struct MacPaper: View {
    var body: some View {
        let i = MacDot.tile("paper", 30, 30) { x, y in y == 29 ? x % 2 == 0 : x == 29 ? y % 2 == 0 : x % 6 == 5 && y % 6 == 5 }
        Image(uiImage: i).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true)
    }
}
struct MacLine: View { var body: some View { Rectangle().fill(Color.black).frame(height: dots(1)).accessibilityHidden(true) } }
struct MacDotted: View { var body: some View { MacFill(.across).frame(height: dots(1)) } }

/// White, with a line of `n` dots around it, and a hard shadow of one dot when it stands off the paper.
struct MacFrame: View {
    var n: CGFloat = 1, raised = false, down = false
    var body: some View {
        ZStack {
            if raised { Rectangle().fill(Color.black).offset(x: dots(1), y: dots(1)) }
            if !down { Rectangle().fill(Color.white); Rectangle().strokeBorder(Color.black, lineWidth: dots(n)) }
        }
    }
}
/// A dotted frame: not available.
struct MacOff: View {
    var body: some View { Rectangle().fill(Color.white).overlay(Rectangle().strokeBorder(Color.black, style: StrokeStyle(lineWidth: dots(1), dash: [dots(1), dots(1)]))) }
}

/// A block whose corners step in by whole dots, row by row.
struct MacStepped: Shape {
    let steps: [CGFloat], u: CGFloat
    var inset: CGFloat = 0
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: inset * u, dy: inset * u)
        var p = Path()
        for (i, s) in steps.enumerated() {
            let y = CGFloat(i) * u
            p.addRect(CGRect(x: b.minX + s * u, y: b.minY + y, width: b.width - 2 * s * u, height: u))
            p.addRect(CGRect(x: b.minX + s * u, y: b.maxY - y - u, width: b.width - 2 * s * u, height: u))
        }
        let k = CGFloat(steps.count) * u
        p.addRect(CGRect(x: b.minX, y: b.minY + k, width: b.width, height: max(0, b.height - 2 * k)))
        return p
    }
}
/// A button's face: a one-dot line with stepped corners. `ring`: the three-dot ring around a question's likely answer, four dots outside.
struct MacFace: View {
    var ring = false, enabled = true
    var body: some View {
        let u = MacDot.u
        if enabled {
            ZStack {
                if ring {
                    ZStack { MacStepped(steps: [5, 3, 2, 1, 1], u: u).fill(Color.black); MacStepped(steps: [3, 1, 1], u: u, inset: 3).fill(Color.white) }.padding(-4 * u)
                }
                MacStepped(steps: [3, 1, 1], u: u).fill(Color.black)
                MacStepped(steps: [2, 1], u: u, inset: 1).fill(Color.white)
            }
        } else { MacOff() }
    }
}

/// A small black triangle.
struct MacArrow: View {
    var way = "forward", color = Color.black
    var body: some View {
        let u = MacDot.u, flat = way == "down" || way == "up"
        Canvas { g, _ in
            var p = Path()
            for i in 0..<5 {
                let k = CGFloat(i), long = 9 - 2 * k
                switch way {
                case "down": p.addRect(CGRect(x: k * u, y: k * u, width: long * u, height: u))
                case "up": p.addRect(CGRect(x: k * u, y: (4 - k) * u, width: long * u, height: u))
                default: p.addRect(CGRect(x: k * u, y: k * u, width: u, height: long * u))
                }
            }
            g.fill(p, with: .color(color))
        }
        .frame(width: (flat ? 9 : 5) * u, height: (flat ? 5 : 9) * u).accessibilityHidden(true)
    }
}
/// The theme's own drawing at its own size: 16 dots in rows, 32 in windows.
struct MacPicture: View {
    let name: String
    var big = false
    var body: some View {
        if let i = Kit.of("mac1bit").icon(name, small: !big) {
            let side = i.size.width * i.scale * MacDot.u
            Image(uiImage: i).resizable().interpolation(.none).frame(width: side, height: side).accessibilityHidden(true)
        }
    }
}
/// A number in a black box.
struct MacCount: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").type(.caption2.weight(.bold)).foregroundStyle(.white).padding(.horizontal, dots(3)).frame(minWidth: dots(11), minHeight: dots(12))
            .background(Color.black).padding(dots(1)).background(Color.white)
    }
}
/// Twelve dots across: empty, an X, or half.
struct MacBox: View {
    let state: CheckState
    var enabled = true
    var body: some View {
        let u = MacDot.u
        ZStack {
            if enabled { MacFrame() } else { MacOff() }
            if state == .some { MacFill(.medium).padding(2 * u) }
            if state == .on {
                Canvas { g, _ in
                    var p = Path()
                    for i in 1...10 { let k = CGFloat(i); p.addRect(CGRect(x: k * u, y: k * u, width: u, height: u)); p.addRect(CGRect(x: k * u, y: (11 - k) * u, width: u, height: u)) }
                    g.fill(p, with: .color(.black))
                }
            }
        }
        .frame(width: 12 * u, height: 12 * u)
    }
}
/// Please wait: a round clock whose hand goes around in eight steps.
struct MacWatch: View {
    @Environment(\.accessibilityReduceMotion) private var still
    private static let circle = ["0000XXXX0000", "00XX0000XX00", "0X00000000X0", "0X00000000X0", "X0000000000X", "X0000000000X", "X0000000000X", "X0000000000X", "0X00000000X0", "0X00000000X0", "00XX0000XX00", "0000XXXX0000"].map(Array.init)
    private static let ways: [(CGFloat, CGFloat)] = [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)]
    var body: some View {
        let u = MacDot.u
        TimelineView(.animation(minimumInterval: 0.2, paused: still)) { c in
            let way = Self.ways[Int(c.date.timeIntervalSinceReferenceDate / 0.2) % 8]
            Canvas { g, _ in
                var p = Path()
                for (y, row) in Self.circle.enumerated() { for (x, d) in row.enumerated() where d == "X" { p.addRect(CGRect(x: CGFloat(x) * u, y: CGFloat(y) * u, width: u, height: u)) } }
                for i in 0..<4 { let k = CGFloat(i); p.addRect(CGRect(x: (5 + way.0 * k) * u, y: (5 + way.1 * k) * u, width: (way.0 == 0 ? 2 : 1) * u, height: (way.1 == 0 ? 2 : 1) * u)) }
                g.fill(p, with: .color(.black))
            }
        }
        .frame(width: 12 * u, height: 12 * u).accessibilityLabel("Working")
    }
}

private struct MacAskingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Inside a question: buttons are as wide as their words, and the likely answer has its ring.
    var macAsking: Bool { get { self[MacAskingKey.self] } set { self[MacAskingKey.self] = newValue } }
}
