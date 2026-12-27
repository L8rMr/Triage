import SwiftUI
import UIKit

// The look of summer 2007, on the first touch phones: a blue glass bar, a pale green display with the pulse in dark ink,
// white tables on upright stripes, and shiny tiles. Same measurements as Android's AquaParts.kt.

/// Colors down a shiny surface.
func aqShine(_ s: (Double, UInt32)...) -> LinearGradient { LinearGradient(stops: s.map { .init(color: Palette.hex($0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom) }

enum Aq {
    static let head = Palette.hex(0x3B4659), title = Palette.hex(0x1C2634), value = Palette.hex(0x324F85), detail = Palette.hex(0x50596A), chev = Palette.hex(0x6E7782)
    static let edge = Palette.hex(0x9FA6AE), rule = Palette.hex(0xC3C7CC), ink = Palette.hex(0x26331A), hot = Palette.hex(0x9C1408), glassEdge = Palette.hex(0x6C7659), pick = Palette.hex(0x3568C4)
    static let bar = aqShine((0, 0x6C84A3), (0.49, 0x4F698B), (0.5, 0x425D81), (1, 0x3C5679))
    static let key = aqShine((0, 0x58749A), (0.49, 0x40608A), (0.5, 0x30507C), (1, 0x2D4D7C))
    static let display = aqShine((0, 0xCBD5B0), (0.6, 0xE6EDD0), (1, 0xDEE7C5))
    static let red = aqShine((0, 0xCF544C), (0.49, 0xB4261E), (0.5, 0xA40D07), (1, 0xB3170F))
    static let green = aqShine((0, 0x5C9743), (0.49, 0x2F7321), (0.5, 0x1F600F), (1, 0x286D16))
    static let blue = aqShine((0, 0x5F8CCB), (0.49, 0x3467B4), (0.5, 0x1F50A0), (1, 0x2A5DB0))
    static let gray = aqShine((0, 0x7B828A), (0.49, 0x555C65), (0.5, 0x3E454E), (1, 0x474F58))
    static let white = aqShine((0, 0xFFFFFF), (0.49, 0xE9EBEE), (0.5, 0xD6DADF), (1, 0xE4E7EB))
    static let off = aqShine((0, 0xD6DADF), (1, 0xD6DADF))
    static let gelBlue = aqShine((0, 0xE1EFFD), (0.44, 0xA7CEF5), (0.5, 0x6FB0EE), (0.76, 0x8FC8F8), (1, 0xC9ECFF))
    static let gelWhite = aqShine((0, 0xFFFFFF), (0.44, 0xF4F4F4), (0.5, 0xE3E3E3), (0.78, 0xF1F1F1), (1, 0xFFFFFF))
    static let fillBlue = aqShine((0, 0xD8EAFC), (0.42, 0x8DBFF1), (0.5, 0x4F97E3), (0.78, 0x7FBEF4), (1, 0xC5EBFF))
    static let fillGreen = aqShine((0, 0xE4F9D6), (0.42, 0xA4DB82), (0.5, 0x63B33C), (0.78, 0x93D66C), (1, 0xD6F9BE))
    static let fillAmber = aqShine((0, 0xFFF0CF), (0.42, 0xFAC96F), (0.5, 0xE89C22), (0.78, 0xFBCB67), (1, 0xFFF0BC))
    static let badge = aqShine((0, 0xEE8D86), (0.48, 0xD9352B), (0.52, 0xC10B06), (1, 0xC91D12))
    static let dock = aqShine((0, 0x6E757D), (0.2, 0x3F464E), (0.21, 0x2B3138), (1, 0x171B20))
    static let chosen = aqShine((0, 0x4576C6), (1, 0x2A58AE))

    /// Each kind of tool has its color. The words never depend on it.
    static func tile(_ name: String) -> LinearGradient {
        switch name {
        case "space", "startup", "tidy", "drives", "download": return aqShine((0, 0x77BE4C), (1, 0x2C7A14))
        case "speedup", "apps", "forgotten", "rename", "sensors", "awake": return aqShine((0, 0xF0A33C), (1, 0xB55A04))
        case "uninstall", "pdf", "crashes", "heart", "alerts", "game": return aqShine((0, 0xE4675A), (1, 0x9E1409))
        case "sleep", "dupes", "autopilot", "ports", "history": return aqShine((0, 0x9C7BD0), (1, 0x4C2A8A))
        case "browsers": return aqShine((0, 0x4FB0B8), (1, 0x0F6570))
        case "emptytrash", "trash", "clips", "privacy", "displayoff", "lock", "warning", "info", "close", "settings", "preview": return aqShine((0, 0x8E99A5), (1, 0x444E59))
        default: return aqShine((0, 0x5E9BE0), (1, 0x1D57A5))
        }
    }
}

/// On the dark glass of an alert, a plain button is dark too.
private struct AquaNightKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var aquaNight: Bool { get { self[AquaNightKey.self] } set { self[AquaNightKey.self] = newValue } } }

extension View {
    /// Dark letters pressed into the page: a white line under them.
    func aqPressed() -> some View { shadow(color: .white.opacity(0.85), radius: 0, y: 1) }
    /// White letters on something shiny: a dark line over them.
    func aqRaised() -> some View { shadow(color: .black.opacity(0.55), radius: 0, y: -1) }
}

/// A shiny surface: its colors, an edge, a light line inside the top, and one below.
struct AquaGel: View {
    let fill: LinearGradient, edge: Color, r: CGFloat
    var wide: CGFloat = 1, light = 0.45, below = 0.0
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack {
            if below > 0 { shape.fill(Color.white.opacity(below)).offset(y: 1) }
            shape.fill(edge)
            RoundedRectangle(cornerRadius: max(0, r - wide), style: .continuous).fill(fill).padding(wide)
            if light > 0 { VStack(spacing: 0) { Color.white.opacity(light).frame(height: 1).padding(.horizontal, r).padding(.top, wide); Spacer(minLength: 0) } }
        }
    }
}

/// A white table: a gray line, round corners, and one light line below.
struct AquaTable: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack { shape.fill(Color.white.opacity(0.75)).offset(y: 1); shape.fill(Color.white); shape.strokeBorder(Aq.edge, lineWidth: 1) }
    }
}
struct AquaRule: View { var body: some View { Rectangle().fill(Aq.rule).frame(height: 1).accessibilityHidden(true) } }

/// Upright stripes, 5 and 2 wide: one small picture, repeated.
struct AquaStripes: View {
    private static let tile: UIImage = {
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 7, height: 7), format: f).image { c in
            UIColor(red: 0xCE / 255, green: 0xD5 / 255, blue: 0xDC / 255, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 7, height: 7))
            UIColor(red: 0xC2 / 255, green: 0xCA / 255, blue: 0xD3 / 255, alpha: 1).setFill(); c.fill(CGRect(x: 5, y: 0, width: 2, height: 7))
        }
    }()
    var body: some View { Image(uiImage: Self.tile).resizable(resizingMode: .tile).accessibilityHidden(true) }
}

/// The display's pale green glass. `round`: a panel in the page; otherwise a strip from side to side.
struct AquaGlass: View {
    let round: Bool
    var body: some View {
        let r: CGFloat = round ? 8 : 0, shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        ZStack(alignment: .top) {
            if round { shape.fill(Color.white.opacity(0.9)).offset(y: 1) }
            shape.fill(Aq.display)
            LinearGradient(colors: [Aq.ink.opacity(0.34), Aq.ink.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 5).clipShape(UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r))
            if round { shape.strokeBorder(Aq.glassEdge, lineWidth: 1) } else { VStack(spacing: 0) { Spacer(minLength: 0); Rectangle().fill(Aq.glassEdge).frame(height: 1) } }
        }
    }
}
/// Lines 16 apart, etched in the glass. Drawn once; the line moves over it.
struct AquaEtched: View {
    var body: some View {
        Canvas { g, s in
            var p = Path()
            for x in stride(from: 16, to: s.width, by: 16) { p.addRect(CGRect(x: x, y: 0, width: 1, height: s.height)) }
            for y in stride(from: 16, to: s.height, by: 16) { p.addRect(CGRect(x: 0, y: y, width: s.width, height: 1)) }
            g.fill(p, with: .color(Palette.hex(0x7E8C5C).opacity(0.34)))
        }
        .accessibilityHidden(true)
    }
}

/// A shiny square with a white drawing.
struct AquaTile: View {
    let name: String, side: CGFloat
    private var art: String { switch name { case "send": "browsers"; case "trash": "emptytrash"; default: name } }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side > 40 ? 11 : 6, style: .continuous)
        ZStack {
            shape.fill(Aq.tile(art))
            Group {
                if let i = Kit.of("aqua").art("phone-\(art)") { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: side * 0.68, height: side * 0.68) }
                else { Image(systemName: IconNames.find(name).symbol).font(.system(size: side * 0.46, weight: .bold)).foregroundStyle(.white) }
            }
            // light from above, across the top half
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.62), .white.opacity(0.16)], startPoint: .top, endPoint: .bottom)).frame(width: side * 1.4, height: side * 0.97).offset(y: -side * 0.52)
        }
        .frame(width: side, height: side).clipShape(shape).overlay(shape.strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
        .background { shape.fill(Color.black.opacity(0.35)).offset(y: 1.5) }.accessibilityHidden(true)
    }
}

/// An amount in a glass tube.
struct AquaTube: View {
    let part: Double, fill: LinearGradient
    var tall: CGFloat = 9, mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            let w = (g.size.width - 2) * CGFloat(min(max(part, 0), 1))
            ZStack(alignment: .leading) {
                Rectangle().fill(aqShine((0, 0xD3D3D3), (0.6, 0xF9F9F9), (1, 0xFFFFFF)))
                if w > 1 { Rectangle().fill(fill).frame(width: w).overlay(alignment: .trailing) { Color.black.opacity(0.4).frame(width: 1) }.padding(.leading, 1) }
                if let k = mark { Color.black.opacity(0.45).frame(width: 1).offset(x: g.size.width * CGFloat(min(max(k, 0), 1))) }
                Rectangle().strokeBorder(aqShine((0, 0x7E7E7E), (0.3, 0xA2A2A2), (1, 0xB8B8B8)), lineWidth: 1)
            }
        }
        .frame(height: tall).accessibilityHidden(true)
    }
}

struct AquaChev: View {
    var color = Aq.chev, down = false
    var body: some View {
        Canvas { g, s in
            var p = Path()
            p.move(to: CGPoint(x: s.width * 0.2, y: s.height * 0.12)); p.addLine(to: CGPoint(x: s.width * 0.75, y: s.height / 2)); p.addLine(to: CGPoint(x: s.width * 0.2, y: s.height * 0.88))
            g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2.6, lineCap: .square, lineJoin: .miter))
        }
        .frame(width: 10, height: 14).rotationEffect(.degrees(down ? 90 : 0)).accessibilityHidden(true)
    }
}

/// The sunken blue shape behind a bar's buttons, with a point at the left when it goes back.
struct AquaKeyShape: Shape {
    var point: CGFloat = 0
    func path(in b: CGRect) -> Path {
        let r: CGFloat = 5
        guard point > 0 else { return Path(roundedRect: b, cornerRadius: r) }
        var p = Path()
        p.move(to: CGPoint(x: b.minX, y: b.midY)); p.addLine(to: CGPoint(x: b.minX + point, y: b.minY))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.midY), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.midX, y: b.maxY), radius: r)
        p.addLine(to: CGPoint(x: b.minX + point, y: b.maxY)); p.closeSubpath()
        return p
    }
}
struct AquaKeyFace: View {
    var point: CGFloat = 0
    var body: some View {
        let s = AquaKeyShape(point: point)
        ZStack { s.fill(Color.white.opacity(0.3)).offset(y: 1); s.fill(Aq.key); s.stroke(Palette.hex(0x263B57), lineWidth: 1) }
    }
}
/// A button on the blue bar: 30 drawn, 44 to touch.
struct AquaBarButton: View {
    let title: String
    var back = false, enabled = true
    let go: () -> Void
    var body: some View {
        Button(action: go) {
            Text(title).type(.caption.weight(.bold)).aqRaised().foregroundStyle(.white).lineLimit(1)
                .padding(.leading, back ? 17 : 11).padding(.trailing, 11).frame(minHeight: 30).background { AquaKeyFace(point: back ? 12 : 0) }
                .padding(.vertical, 7).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).disabled(!enabled).opacity(enabled ? 1 : 0.5)
    }
}
struct AquaBadge: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
            .background(Aq.badge, in: Capsule()).padding(2).background(.white, in: Capsule()).shadow(color: .black.opacity(0.4), radius: 1, y: 1)
    }
}

/// Twelve spokes, one darker than the next.
struct AquaSpinner: View {
    var color = Palette.hex(0x4A525C)
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: still)) { c in
            let now = Int(c.date.timeIntervalSinceReferenceDate * 12)
            Canvas { g, s in
                let r = min(s.width, s.height) / 2
                for i in 0..<12 {
                    let a = Double(i) * .pi / 6, d = CGPoint(x: sin(a), y: -cos(a))
                    var p = Path()
                    p.move(to: CGPoint(x: s.width / 2 + d.x * r * 0.5, y: s.height / 2 + d.y * r * 0.5)); p.addLine(to: CGPoint(x: s.width / 2 + d.x * r * 0.9, y: s.height / 2 + d.y * r * 0.9))
                    g.stroke(p, with: .color(color.opacity(0.2 + 0.8 * Double(((i - now) % 12 + 12) % 12) / 11)), style: StrokeStyle(lineWidth: r * 0.17, lineCap: .round))
                }
            }
        }
        .frame(width: 20, height: 20).accessibilityLabel("Working")
    }
}
