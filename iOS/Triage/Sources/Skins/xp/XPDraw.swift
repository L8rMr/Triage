import SwiftUI
import UIKit

// MARK: - The gradients, edges, and small drawings of 2001

enum XP {
    static func c(_ v: UInt32) -> Color { Palette.hex(v) }
    static let face = c(0xECE9D8), line = c(0xC9D6EF), arrow = c(0x3C5A99), link = c(0x0B3FB3), title = c(0x0A2F86), group = c(0x1549A5), note = c(0xFFFFE1), field = c(0x7F9DB9)
    static let screen = c(0x04110A), grid = c(0x0E5A35), beam = c(0x3DFF55), words = c(0x7DFF8A), edge = c(0x003C74), soft = c(0xC1D2EE)
    static let states = [beam, c(0xFFC23D), c(0xFF7A5C)]

    static func down(_ s: [(CGFloat, UInt32)]) -> LinearGradient { LinearGradient(stops: s.map { .init(color: c($0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom) }
    static let clock = down([(0, 0x0C46B8), (1, 0x0E56D2)])
    static let bar = down([(0, 0x0E56D2), (0.12, 0x2A78F0), (0.5, 0x1160E2), (1, 0x0B4AC2)])
    static let window = down([(0, 0x0B49C4), (0.05, 0x5AA6FF), (0.10, 0x3A8BF8), (0.22, 0x0F62E6), (0.42, 0x0957DD), (0.74, 0x0A5FEB), (0.88, 0x0C68F5), (0.95, 0x0A52D8), (1, 0x0938AC)])
    static let button = down([(0, 0xFFFFFF), (0.45, 0xF6F5EF), (0.86, 0xECEAE0), (1, 0xD9D3C5)])
    static let pressed = down([(0, 0xD5D0C1), (0.2, 0xE3DFD2), (1, 0xEDEBE2)])
    static let tray = down([(0, 0xF7F6EE), (0.45, 0xECE9D8), (1, 0xECE9D8)])
    static let pane = down([(0, 0x7DA3E8), (1, 0x5F74D3)])
    static let section = LinearGradient(colors: [.white, c(0xC4D2F7)], startPoint: .leading, endPoint: .trailing)
    static let greeting = LinearGradient(colors: [c(0x1F55C6), c(0x3A70DC)], startPoint: UnitPoint(x: 0, y: 0.35), endPoint: UnitPoint(x: 1, y: 0.65))
    static let blue = down([(0, 0xE9F0FF), (1, 0xBDD0F9)])
    static let red = down([(0, 0xF2A58E), (0.4, 0xE0593B), (1, 0xB93517)])

    static func font(_ points: CGFloat, bold: Bool = false) -> Font {
        Font((UIFont(name: bold ? "DejaVuSansCondensed-Bold" : "DejaVuSansCondensed", size: points) ?? .systemFont(ofSize: points, weight: bold ? .bold : .regular)) as CTFont)
    }
    /// The page's words on its dark screen, by how hard it's working.
    static func ink(_ p: PulseReading) -> Color { !p.live || p.bpm < 100 ? words : p.bpm < 140 ? states[1] : states[2] }
}

struct XPix: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat) { self.name = name; self.side = side }
    var body: some View {
        Group { if let i = Kit.of("xp").icon(name) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit() } else { Image(systemName: IconNames.find(name).symbol).resizable().scaledToFit().padding(side * 0.12) } }
            .frame(width: side, height: side).accessibilityHidden(true)
    }
}
/// The arrow at the end of a row.
struct XPArrow: View {
    var color = XP.arrow
    var body: some View {
        Path { p in p.move(to: CGPoint(x: 1, y: 1)); p.addLine(to: CGPoint(x: 6, y: 6)); p.addLine(to: CGPoint(x: 1, y: 11)) }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineJoin: .miter)).frame(width: 8, height: 12).accessibilityHidden(true)
    }
}
/// Two small arrows in a white circle, or one arrow in a blue button.
struct XPTurn: View {
    var body: some View {
        Path { p in p.move(to: CGPoint(x: 1, y: 1)); p.addLine(to: CGPoint(x: 5.5, y: 5.5)); p.addLine(to: CGPoint(x: 10, y: 1)) }
            .stroke(XP.c(0x3F5A93), style: StrokeStyle(lineWidth: 2.5, lineJoin: .miter)).frame(width: 11, height: 7).accessibilityHidden(true)
    }
}

/// A button's body: `main` has the blue band inside.
struct XPFace: View {
    var main = false, down = false, enabled = true
    var fill: Color? = nil
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 4)
        ZStack {
            if let fill { r.fill(fill); if down { r.fill(Color.black.opacity(0.15)) } }
            else if !enabled { r.fill(XP.c(0xF5F4EA)) }
            else if down { r.fill(XP.pressed) }
            else {
                if main {
                    r.fill(XP.c(0xA9C3F5))
                    VStack(spacing: 0) { Rectangle().fill(XP.c(0xCFE1FD)).frame(height: 4); Spacer(minLength: 0); Rectangle().fill(XP.c(0x6D8FE6)).frame(height: 4) }.clipShape(r)
                    RoundedRectangle(cornerRadius: 1).fill(XP.button).padding(4)
                } else { r.fill(XP.button) }
            }
            r.strokeBorder(enabled ? XP.edge : XP.c(0xC6C2AE), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
struct XPPress: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration c: Configuration) -> some View {
        c.label.foregroundStyle(enabled ? Color.black : XP.c(0x6A6858)).background { XPFace(down: c.isPressed, enabled: enabled) }.contentShape(Rectangle())
    }
}
/// A row under a finger: blue, edge to edge.
struct XPRowPress: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.contentShape(Rectangle()).background { if c.isPressed { XP.soft } }
    }
}

/// A group's name on its strip, across the page.
struct XPHead<C: View>: View {
    let title: AnyView, more: C
    init(_ title: AnyView, @ViewBuilder more: () -> C) { self.title = title; self.more = more() }
    var body: some View {
        HStack(spacing: 8) {
            title.type(.footnote.weight(.bold)).foregroundStyle(XP.group).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            more
        }
        .padding(.horizontal, 12).padding(.vertical, 5).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        .background { XP.section }
        .overlay(alignment: .top) { XP.c(0xA9BEEB).frame(height: 1) }.overlay(alignment: .bottom) { XP.c(0xA9BEEB).frame(height: 1) }
    }
}
extension XPHead where C == EmptyView { init(_ title: String) { self.init(AnyView(Text(title))) { EmptyView() } } }

/// Whole green blocks, or red ones when something's nearly full.
struct XPBlocks: View {
    let fraction: Double
    var hot = false
    /// Blocks running across, when nobody knows how long it'll take.
    var from: Int? = nil
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(XP.down([(0, 0xD9D9D9), (0.4, 0xFFFFFF), (0.7, 0xFFFFFF), (1, 0xEDEDED)]))
            Bar(fraction: fraction, from: from).fill(hot ? XP.down([(0, 0xFFC5B5), (0.45, 0xEE5A3C), (0.6, 0xC93318), (1, 0xF79C86)]) : XP.down([(0, 0xB9F2B6), (0.45, 0x46D24A), (0.6, 0x23B02B), (1, 0x8BE58A)])).padding(3)
            RoundedRectangle(cornerRadius: 3).strokeBorder(XP.c(0x6E6E6E), lineWidth: 1)
        }
        .frame(height: 14)
    }
    private struct Bar: Shape {
        let fraction: Double, from: Int?
        func path(in r: CGRect) -> Path {
            let n = max(1, Int((r.width + 2) / 8))
            var lit = fraction <= 0 ? [] : Array(0..<max(1, Int((Double(n) * min(fraction, 1)).rounded())))
            if let from { lit = (0..<4).map { (from + $0) % n } }
            var p = Path()
            for i in lit { p.addRect(CGRect(x: r.minX + CGFloat(i) * 8, y: r.minY, width: 6, height: r.height)) }
            return p
        }
    }
}
struct XPRun: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: still)) { c in XPBlocks(fraction: 0, from: still ? 0 : Int(c.date.timeIntervalSinceReferenceDate / 0.08) % 10_000) }
            .frame(minWidth: 84, maxWidth: 220).accessibilityLabel("Working")
    }
}

/// The little monitor in the title bar: the line, the number, and the word. It opens Heart.
struct XPMonitor: View {
    var body: some View {
        BarPulse { r, line in
            HStack(spacing: 0) {
                line(36).frame(width: 60)
                VStack(alignment: .trailing, spacing: -2) {
                    Text(r.number).font(XP.font(17, bold: true)).lineLimit(1)
                    Text(r.live ? r.word : "bpm").font(XP.font(12)).lineLimit(1).minimumScaleFactor(0.55)
                }
                .foregroundStyle(XP.ink(r)).padding(.horizontal, 4).frame(width: 40, height: 36, alignment: .trailing).background(XP.screen)
                .overlay(alignment: .leading) { XP.grid.frame(width: 1) }.accessibilityHidden(true)
            }
            .overlay { XPWell() }.padding(1).frame(width: 102, height: 38)
        }
    }
}
/// Set into the page: dark above and left, light below and right.
struct XPWell: View {
    var body: some View {
        Rectangle().strokeBorder(LinearGradient(stops: [.init(color: XP.c(0x5B7391), location: 0.5), .init(color: XP.c(0xC3D2E2), location: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// White letters for the phone's own clock while the blue title bar is under it. iOS takes them from the topmost full window, so
/// this is an empty one nobody can touch, gone with the look.
struct XPClock: UIViewRepresentable {
    func makeUIView(context: Context) -> Holder { let v = Holder(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Holder, context: Context) {}
    static func dismantleUIView(_ v: Holder, coordinator: ()) { v.over?.isHidden = true; v.over = nil }

    final class Holder: UIView {
        var over: UIWindow?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            over?.isHidden = true; over = nil
            guard let s = window?.windowScene else { return }
            let w = UIWindow(windowScene: s)
            w.windowLevel = .normal + 1; w.backgroundColor = .clear; w.isUserInteractionEnabled = false; w.accessibilityElementsHidden = true
            w.rootViewController = Light(); w.isHidden = false
            over = w
        }
    }
    private final class Light: UIViewController {
        override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
        override func viewDidLoad() { super.viewDidLoad(); view.backgroundColor = .clear; view.isUserInteractionEnabled = false }
    }
}

/// A balloon's or window's red X.
struct XPClose: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        Image(systemName: "xmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Color.white)
            .frame(width: 28, height: 28)
            .background { RoundedRectangle(cornerRadius: 4).fill(XP.red); if c.isPressed { RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.25)) } }
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white, lineWidth: 1) }
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// A round disk seen from the side: what stays, what's ticked, what could go, and what's free.
struct XPPie: View {
    /// Parts of the whole, in order, with their colors.
    let parts: [(part: Double, color: Color)]
    var body: some View {
        Canvas { g, box in
            let deep: CGFloat = 16, top = CGRect(x: 1, y: 1, width: box.width - 2, height: box.height - deep - 2), low = top.offsetBy(dx: 0, dy: deep)
            func at(_ a: Double, _ r: CGRect) -> CGPoint { CGPoint(x: r.midX + r.width / 2 * CGFloat(cos(a)), y: r.midY + r.height / 2 * CGFloat(sin(a))) }
            func arc(_ a: Double, _ b: Double, _ r: CGRect) -> [CGPoint] { (0...48).map { at(a + (b - a) * Double($0) / 48, r) } }
            let ink = GraphicsContext.Shading.color(XP.c(0x2A4F9A))
            var a = -Double.pi / 2 - 0.6
            for p in parts where p.part > 0 {
                let b = a + p.part * 2 * .pi
                // the side shows only along the front: 0 to 180 degrees
                for turn in [-2 * Double.pi, 0, 2 * Double.pi] {
                    let s = max(a, turn), e = min(b, turn + .pi)
                    if e > s {
                        var side = Path(); side.addLines(arc(s, e, top) + arc(s, e, low).reversed()); side.closeSubpath()
                        g.fill(side, with: .color(p.color)); g.fill(side, with: .color(.black.opacity(0.28))); g.stroke(side, with: ink, lineWidth: 1)
                    }
                }
                a = b
            }
            a = -Double.pi / 2 - 0.6
            for p in parts where p.part > 0 {
                let b = a + p.part * 2 * .pi
                var slice = Path(); slice.addLines([CGPoint(x: top.midX, y: top.midY)] + arc(a, b, top)); slice.closeSubpath()
                g.fill(slice, with: .color(p.color)); g.stroke(slice, with: ink, lineWidth: 1)
                a = b
            }
        }
        .accessibilityHidden(true)
    }
}
