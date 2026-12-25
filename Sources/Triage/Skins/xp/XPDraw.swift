import SwiftUI
import AppKit
import CoreImage

// The gradients, edges, and small drawings of 2001.

enum XP {
    static func c(_ v: UInt32) -> Color { Color(hex6: v) }
    static let face = c(0xECE9D8), faceLine = c(0xC5C1AC), faceLow = c(0xACA899), ink2 = c(0x4B4B4B), title = c(0x0A2F86), process = c(0x3C5A99), link = c(0x0B3FB3), paneInk = c(0x1549A5), field = c(0x7F9DB9)
    static let select = c(0x316AC5), groupBody = c(0xD8E1F8), firstBody = c(0xEFF3FF), detail = c(0x10243F), note = c(0xFFFFE1), noteEdge = c(0x8C8A5E), edge = c(0x003C74), tickEdge = c(0x1C5180)
    static let screen = c(0x04110A), beam = c(0x3DFF55), words = c(0x7DFF8A), grid = c(0x0E5A35), rowLine = c(0xEDEBDF), picked = c(0xEEF3FD), label = c(0x3D3B30), orange = c(0xF7A21B), off = c(0x6A6858), offEdge = c(0xC6C2AE), offFill = c(0xF5F4EA), tabEdge = c(0x919B9C), side = c(0xFBFAF5)

    private static func stops(_ s: [(CGFloat, UInt32)]) -> [Gradient.Stop] { s.map { Gradient.Stop(color: c($0.1), location: $0.0) } }
    static func down(_ s: [(CGFloat, UInt32)]) -> LinearGradient { LinearGradient(stops: stops(s), startPoint: .top, endPoint: .bottom) }
    static func across(_ s: [(CGFloat, UInt32)]) -> LinearGradient { LinearGradient(stops: stops(s), startPoint: .leading, endPoint: .trailing) }
    static let bar = down([(0, 0x0B49C4), (0.05, 0x5AA6FF), (0.10, 0x3A8BF8), (0.22, 0x0F62E6), (0.42, 0x0957DD), (0.74, 0x0A5FEB), (0.88, 0x0C68F5), (0.95, 0x0A52D8), (1, 0x0938AC)])
    static let barOff = down([(0, 0x5B77C4), (0.06, 0x8FA9E6), (0.14, 0x6883CC), (0.40, 0x516DBB), (0.80, 0x5571C0), (0.94, 0x4C67B4), (1, 0x3F589F)])
    static let pane = down([(0, 0x7DA3E8), (1, 0x5F74D3)]), groupHead = across([(0, 0xFFFFFF), (0.35, 0xFFFFFF), (1, 0xC4D2F7)]), firstHead = across([(0, 0x0F43AE), (1, 0x2D62D0)])
    static let button = down([(0, 0xFFFFFF), (0.45, 0xF6F5EF), (0.86, 0xECEAE0), (1, 0xD9D3C5)]), pressed = down([(0, 0xD5D0C1), (0.2, 0xE3DFD2), (1, 0xEDEBE2)])
    static let toolbar = down([(0, 0xF7F6EE), (0.6, 0xECE9D8), (1, 0xE6E2CF)]), toolHot = down([(0, 0xFFFFFF), (1, 0xF1EFE4)]), toolOn = down([(0, 0xDDE7F8), (1, 0xF6F9FF)])
    static let head = down([(0, 0xF4F3EA), (0.8, 0xEBEADB), (1, 0xDEDBC8)]), drop = down([(0, 0xE9F0FF), (1, 0xBDD0F9)]), tab = down([(0, 0xFFFFFF), (1, 0xECEBE6)])
    static let meter = down([(0, 0xD9D9D9), (0.4, 0xFFFFFF), (0.7, 0xFFFFFF), (1, 0xEDEDED)]), green = down([(0, 0xB9F2B6), (0.45, 0x46D24A), (0.60, 0x23B02B), (1, 0x8BE58A)]), red = down([(0, 0xFFC5B5), (0.45, 0xEE5A3C), (0.60, 0xC93318), (1, 0xF79C86)])
    static let well = LinearGradient(colors: [c(0xDADAD0), .white], startPoint: .topLeading, endPoint: UnitPoint(x: 0.8, y: 0.8))
    static let blue = RadialGradient(stops: stops([(0, 0x86AEF8), (0.45, 0x3A71EA), (0.85, 0x1C4CCB)]), center: UnitPoint(x: 0.25, y: 0.2), startRadius: 0, endRadius: 22)
    static let crimson = RadialGradient(stops: stops([(0, 0xF6A287), (0.45, 0xE3552F), (0.9, 0xBE3312)]), center: UnitPoint(x: 0.25, y: 0.2), startRadius: 0, endRadius: 22)
    static let dotGreen = RadialGradient(stops: stops([(0, 0x7DE06C), (1, 0x1F9A1C)]), center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 5)
    static let under = LinearGradient(stops: [.init(color: c(0x5C93EC), location: 0), .init(color: c(0xC9DBF8), location: 0.45), .init(color: c(0xC9DBF8).opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing)

    static func tone(_ bpm: Double) -> Color { let b = Int(bpm.rounded()); return b < 100 ? beam : b < 140 ? c(0xFFC23D) : c(0xFF7A5C) }

    // MARK: Letters. 11 for bars and lists, 12 on pages, 15 and 28 for titles

    private static var made: [String: Font] = [:]
    private static func letters(_ name: String, _ size: CGFloat) -> Font {
        let s = size * Face.scale, key = "\(name)\(s)"
        if let f = made[key] { return f }
        let f = Font((NSFont(name: name, size: s) ?? .systemFont(ofSize: s)) as CTFont)
        made[key] = f
        return f
    }
    static func font(_ size: CGFloat = 11, bold: Bool = false) -> Font { letters(bold ? "DejaVuSansCondensed-Bold" : "DejaVuSansCondensed", size) }
    static func big(_ size: CGFloat = 28) -> Font { letters("LibreFranklin-Medium", size) }
    static var caption: Font { letters("FiraSans-Bold", 13) }
    static var grow: CGFloat { max(0, (14 * (Face.scale - 1)).rounded()) }

    /// The screen's squares, drawn once.
    static let squares: NSImage = NSImage(size: NSSize(width: 12, height: 12), flipped: true) { _ in
        NSColor(srgbRed: 0x0E / 255, green: 0x5A / 255, blue: 0x35 / 255, alpha: 1).setFill()
        NSRect(x: 11, y: 0, width: 1, height: 12).fill(); NSRect(x: 0, y: 11, width: 11, height: 1).fill()
        return true
    }
}

/// The same pictures without their color, each made once.
enum XPGray {
    private static var made: [String: NSImage] = [:]
    static func of(_ name: String) -> NSImage? {
        if let i = made[name] { return i }
        guard let i = Kit.of("xp").icon(name) else { return nil }
        var gray = i
        if let data = i.tiffRepresentation, let c = CIImage(data: data) {
            let rep = NSCIImageRep(ciImage: c.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0]))
            gray = NSImage(size: i.size); gray.addRepresentation(rep)
        }
        made[name] = gray
        return gray
    }
}

/// A kit picture, gray when what it's on isn't ready.
struct XPPix: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat = 16) { self.name = name; self.side = side }
    @Environment(\.isEnabled) private var on
    var body: some View {
        Group { if let i = on ? Kit.of("xp").icon(name) : XPGray.of(name) { Image(nsImage: i).resizable().interpolation(.high).scaledToFit().opacity(on ? 1 : 0.5) } else { Color.clear } }
            .frame(width: side, height: side).accessibilityHidden(true)
    }
}

/// Lines too small for a picture: a chevron, a pair of them, a cross.
struct XPMark: Shape {
    enum Which { case down, shut, open, more, minimize, maximize, close, go }
    let which: Which
    init(_ w: Which) { which = w }
    func path(in b: CGRect) -> Path {
        var p = Path()
        func vee(_ y: CGFloat, _ d: CGFloat) { p.move(to: CGPoint(x: b.midX - 3.5, y: b.midY + y)); p.addLine(to: CGPoint(x: b.midX, y: b.midY + y + d)); p.addLine(to: CGPoint(x: b.midX + 3.5, y: b.midY + y)) }
        func side(_ x: CGFloat) { p.move(to: CGPoint(x: b.midX + x, y: b.midY - 3)); p.addLine(to: CGPoint(x: b.midX + x + 3, y: b.midY)); p.addLine(to: CGPoint(x: b.midX + x, y: b.midY + 3)) }
        switch which {
        case .down: vee(-1.5, 3.5)
        case .shut: vee(-0.5, -3.5); vee(4, -3.5)
        case .open: vee(-4, 3.5); vee(0.5, 3.5)
        case .more: side(-4); side(0)
        case .minimize: p.move(to: CGPoint(x: b.minX + 5, y: b.maxY - 6)); p.addLine(to: CGPoint(x: b.minX + 11, y: b.maxY - 6))
        case .maximize: p.addRect(b.insetBy(dx: 5.5, dy: 5.5)); p.move(to: CGPoint(x: b.minX + 5.5, y: b.minY + 6.5)); p.addLine(to: CGPoint(x: b.maxX - 5.5, y: b.minY + 6.5))
        case .close:
            let r = b.insetBy(dx: 6, dy: 6)
            p.move(to: r.origin); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        case .go: p.move(to: CGPoint(x: b.minX + 4, y: b.midY)); p.addLine(to: CGPoint(x: b.maxX - 4, y: b.midY)); p.move(to: CGPoint(x: b.midX, y: b.midY - 4)); p.addLine(to: CGPoint(x: b.maxX - 4, y: b.midY)); p.addLine(to: CGPoint(x: b.midX, y: b.midY + 4))
        }
        return p
    }
}
struct XPDropArrow: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 2).fill(XP.drop).overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(XP.c(0xA9BEEB), lineWidth: 1) }
            .overlay { XPMark(.down).stroke(XP.c(0x3A5488), lineWidth: 2) }.frame(width: 16, height: 17 + XP.grow).accessibilityHidden(true)
    }
}

struct XPDots: View {
    var body: some View { Rectangle().strokeBorder(Color.black, style: StrokeStyle(lineWidth: 1, dash: [1, 1])).allowsHitTesting(false).accessibilityHidden(true) }
}

/// A button's body. The band inside is blue for the one Return presses, and orange under the pointer.
struct XPFace: View {
    var main = false, down = false, hover = false, enabled = true
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 3)
        ZStack {
            if !enabled { r.fill(XP.offFill) }
            else if down { r.fill(XP.pressed) }
            else {
                r.fill(XP.button)
                if hover { band(0xFEE9BE, 0xF9CB73, 0xE89A12) } else if main { band(0xCFE1FD, 0xA9C3F5, 0x6D8FE6) }
            }
            r.strokeBorder(enabled ? XP.edge : XP.offEdge, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
    private func band(_ top: UInt32, _ side: UInt32, _ bottom: UInt32) -> some View {
        RoundedRectangle(cornerRadius: 2).strokeBorder(LinearGradient(stops: [.init(color: XP.c(top), location: 0), .init(color: XP.c(top), location: 0.1), .init(color: XP.c(side), location: 0.2), .init(color: XP.c(side), location: 0.8), .init(color: XP.c(bottom), location: 0.9), .init(color: XP.c(bottom), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 2).padding(1)
    }
}

/// A toolbar's button: flat until it's pointed at, tinted where you are.
struct XPTool: View {
    let icon: String, words: String
    var size: CGFloat = 24, on = false, arrow = false
    let help: String, run: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: run) { XPToolFace(icon: icon, words: words, size: size, on: on, hover: hover, arrow: arrow, enabled: enabled) }
            .buttonStyle(.plain).onHover { hover = $0 && enabled }.iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct XPToolFace: View {
    let icon: String, words: String
    var size: CGFloat = 16, on = false, hover = false, arrow = false, enabled = true
    var body: some View {
        HStack(spacing: 5) {
            XPPix(icon, size)
            if !words.isEmpty { Text(words).font(XP.font()).foregroundStyle(enabled ? Color.black : XP.off).lineLimit(1).fixedSize() }
            if arrow { XPMark(.down).stroke(XP.c(0x3D3B30), lineWidth: 1.5).frame(width: 8, height: 8) }
        }
        .padding(.leading, size > 16 ? 5 : 4).padding(.trailing, words.isEmpty ? 4 : 6).frame(height: (size > 16 ? 32 : 22) + XP.grow)
        .background {
            if on || hover {
                RoundedRectangle(cornerRadius: 3).fill(on ? XP.toolOn : XP.toolHot).overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(XP.c(on ? 0x8FA8CF : 0xB9B4A0), lineWidth: 1) }
            }
        }
        .contentShape(Rectangle())
    }
}

/// Words you can press: blue, and underlined when pointed at.
struct XPLink: View {
    let words: String
    var ink = XP.link, font: Font? = nil
    let run: () -> Void
    @State private var hover = false
    init(_ w: String, ink: Color = XP.link, font: Font? = nil, run: @escaping () -> Void) { words = w; self.ink = ink; self.font = font; self.run = run }
    var body: some View {
        Button(action: run) { Text(words).font(font ?? XP.font()).foregroundStyle(ink).underline(hover).lineLimit(1).truncationMode(.middle).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }
    }
}
func xpBold(_ a: String, _ b: String = "", size: CGFloat = 11) -> Text { Text(a).font(XP.font(size, bold: true)) + Text(b.isEmpty ? "" : " " + b).font(XP.font(size)) }

/// Whole green blocks, or red ones when something's nearly full.
struct XPBlocks: View {
    let value: Double
    var mark: Double? = nil, hot = false
    var body: some View {
        Bar(value: value).fill(hot ? XP.red : XP.green).padding(3).frame(maxWidth: .infinity)
            .background { RoundedRectangle(cornerRadius: 3).fill(XP.meter) }
            .overlay { if let mark { GeometryReader { g in XP.c(0x1C4CCB).opacity(0.75).frame(width: 1, height: g.size.height - 2).offset(x: (g.size.width * CGFloat(min(max(mark, 0), 1))).rounded(), y: 1) } } }
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(XP.c(0x6E6E6E), lineWidth: 1) }
            .frame(height: 13)
    }
    private struct Bar: Shape {
        let value: Double
        func path(in r: CGRect) -> Path {
            let n = max(1, Int((r.width + 2) / 8)), lit = value <= 0 ? 0 : max(1, Int((Double(n) * min(value, 1)).rounded()))
            var p = Path()
            for i in 0..<lit { p.addRect(CGRect(x: r.minX + CGFloat(i) * 8, y: r.minY, width: 6, height: r.height)) }
            return p
        }
    }
}

/// Set into the page: dark above and left, light below and right.
struct XPWell: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().strokeBorder(XP.c(0xC3D2E2), lineWidth: 1)
            XP.c(0x5B7391).frame(height: 1); XP.c(0x5B7391).frame(width: 1)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The dark screen with the pulse on it, and room at its right for the number.
struct XPScreen<Side: View>: View {
    let place: PulseStyle.Place, side: CGFloat
    @ViewBuilder let words: Side
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 0) {
            PulseLine(bpm: monitor.bpm, color: XP.tone(monitor.bpm), place: place).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { Image(nsImage: XP.squares).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true) }
            XP.grid.frame(width: 1)
            words.foregroundStyle(monitor.bpm < 99.5 ? XP.words : XP.tone(monitor.bpm)).frame(width: side, alignment: .trailing)
        }
        .background(XP.screen).overlay { XPWell() }.contentShape(Rectangle())
    }
}

/// A line of readings on the same dark screen.
struct XPTrend: View, Equatable {
    let points: [CGPoint]
    var body: some View {
        Canvas { g, s in
            var lines = Path()
            for i in 1..<3 { lines.addRect(CGRect(x: 0, y: (s.height * CGFloat(i) / 3).rounded(), width: s.width, height: 1)) }
            for i in 1..<6 { lines.addRect(CGRect(x: (s.width * CGFloat(i) / 6).rounded(), y: 0, width: 1, height: s.height)) }
            g.fill(lines, with: .color(XP.grid))
            guard points.count > 1 else { return }
            // one point for every two across
            var p = Path(), at: CGFloat = -10
            for q in points {
                let x = 3 + (s.width - 6) * q.x
                guard x - at >= 2 else { continue }
                let y = 3 + (s.height - 6) * (1 - q.y)
                if at < 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                at = x
            }
            g.stroke(p, with: .color(XP.beam), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
        }
        .background(XP.screen).overlay { XPWell() }.accessibilityHidden(true)
    }
}

/// A group's name with a blue line that fades away under it.
struct XPHead: View {
    let words: String
    init(_ w: String) { words = w }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(words).font(XP.font(12, bold: true)).foregroundStyle(Color.black)
            Rectangle().fill(XP.under).frame(height: 1)
        }
        .accessibilityAddTraits(.isHeader)
    }
}
/// A page's top: what it's called, the question or the finding, and a sentence.
struct XPTitle: View {
    var name: String? = nil
    let title: String
    var note = ""
    var trailing: AnyView? = nil
    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                if let name { Text(name).font(XP.font(12, bold: true)).foregroundStyle(XP.process) }
                Text(title).font(XP.big()).foregroundStyle(XP.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if !note.isEmpty { Text(note).font(XP.font(12)).foregroundStyle(Color.black).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 760, alignment: .leading).padding(.top, 2) }
            }
            Spacer(minLength: 8)
            if let trailing { trailing.padding(.bottom, 3) }
        }
    }
}
struct XPCaption: View {
    let which: XPMark.Which, help: String, run: () -> Void
    var lit = true
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            RoundedRectangle(cornerRadius: 3).fill(which == .close ? XP.crimson : XP.blue)
                .overlay { if hover { RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.22)) } }
                .overlay { XPMark(which).stroke(Color.white, style: StrokeStyle(lineWidth: which == .maximize ? 1.5 : which == .minimize ? 3 : 2.4)) }
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Color.white, lineWidth: 1) }
                .frame(width: 21, height: 21).opacity(lit ? 1 : 0.72)
        }
        .buttonStyle(.plain).onHover { hover = $0 }.iconHelp(help)
    }
}
