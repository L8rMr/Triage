import SwiftUI
import AppKit

// Summer 2007: gel, pinstripes, one gray window, and a pale green display with the pulse in dark ink. Every value is from the
// design's SPEC.md, and the kit's theme.json has the same ones.

private func hex(_ v: UInt32) -> Color { Color(hex6: v) }
private func shine(_ s: [(Double, UInt32)]) -> LinearGradient { LinearGradient(stops: s.map { .init(color: hex($0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom) }

enum Aq {
    /// Lucida Grande in its two weights, and nothing between 10 and 13 but 11 and 12.
    static func font(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "LucidaGrande-Bold" : "LucidaGrande", fixedSize: size * Face.scale) }
    static let ink2 = hex(0x555555), off = hex(0x6B6B6B), pick = hex(0x3568C4), stripe = hex(0xEDF3FE), parent = hex(0xD0D0D0)
    static let ink = hex(0x26331A), inkSoft = hex(0x46532F), hot = hex(0x9C1408), grid = hex(0x7E8C5C).opacity(0.34), glassEdge = hex(0x6C7659), ring = hex(0x3A7AD9).opacity(0.72)
    static let bar = shine([(0, 0xEDEDED), (0.33, 0xDADADA), (1, 0xBEBEBE)]), foot = shine([(0, 0xF2F2F2), (1, 0xD2D2D2)])
    static let white = shine([(0, 0xFFFFFF), (0.44, 0xF4F4F4), (0.5, 0xE3E3E3), (0.78, 0xF1F1F1), (1, 0xFFFFFF)])
    static let blue = shine([(0, 0xE1EFFD), (0.44, 0xA7CEF5), (0.5, 0x6FB0EE), (0.76, 0x8FC8F8), (1, 0xC9ECFF)])
    static let pressed = shine([(0, 0x9FC3EC), (0.44, 0x6CA5E4), (0.5, 0x4589D8), (0.76, 0x64A9EC), (1, 0x9AD2F8)])
    static let fillBlue = shine([(0, 0xD8EAFC), (0.42, 0x8DBFF1), (0.5, 0x4F97E3), (0.78, 0x7FBEF4), (1, 0xC5EBFF)])
    static let fillGreen = shine([(0, 0xE4F9D6), (0.42, 0xA4DB82), (0.5, 0x63B33C), (0.78, 0x93D66C), (1, 0xD6F9BE)])
    static let fillAmber = shine([(0, 0xFFF0CF), (0.42, 0xFAC96F), (0.5, 0xE89C22), (0.78, 0xFBCB67), (1, 0xFFF0BC)])
    static let display = shine([(0, 0xCBD5B0), (0.6, 0xE6EDD0), (1, 0xDEE7C5)])
    static let badge = shine([(0, 0xEE8D86), (0.48, 0xD9352B), (0.52, 0xC10B06), (1, 0xC91D12)])
    static let source = shine([(0, 0x4576C6), (1, 0x2A58AE)])
    static let edgeWhite = shine([(0, 0x9B9B9B), (0.5, 0x868686), (1, 0x6E6E6E)]), edgeBlue = shine([(0, 0x2F5F9E), (0.5, 0x24528F), (1, 0x1D467D)])
    static let edgeField = shine([(0, 0x6F6F6F), (0.2, 0xA9A9A9), (1, 0xC6C6C6)]), edgeList = shine([(0, 0x8A8A8A), (0.1, 0xB4B4B4), (1, 0xC4C4C4)]), edgeBar = shine([(0, 0x7E7E7E), (0.3, 0xA2A2A2), (1, 0xB8B8B8)])
    static let dark = shine([(0, 0x8E8E8E), (0.5, 0xB2B2B2), (1, 0xC4C4C4)])
    static let trough = shine([(0, 0xD3D3D3), (0.6, 0xF9F9F9), (1, 0xFFFFFF)])

    /// Someone's own color for buttons wins over the blue.
    static func gel(_ down: Bool) -> LinearGradient {
        guard !ThemeStore.shared.ownButtons else { return down ? pressed : blue }
        let c = Theme.button
        return LinearGradient(stops: [.init(color: c.opacity(0.35), location: 0), .init(color: c.opacity(0.7), location: 0.44), .init(color: c.opacity(down ? 1 : 0.95), location: 0.5), .init(color: c.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
    }
    static func inkFor(_ bpm: Double) -> Color { bpm.rounded() >= 140 ? hot : ink }
    static func hexed(_ v: UInt32) -> Color { hex(v) }
}

/// Pinstripes: two light, two a little darker. One small picture, repeated.
struct AqStripes: View {
    private static let tile: NSImage = {
        let i = NSImage(size: NSSize(width: 8, height: 64))
        if let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 128, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 64, bitsPerPixel: 32), let p = r.bitmapData {
            for y in 0..<128 { for x in 0..<16 { let v: UInt8 = (y / 4) % 2 == 0 ? 0xEC : 0xE6, at = y * 64 + x * 4; p[at] = v; p[at + 1] = v; p[at + 2] = v; p[at + 3] = 255 } }
            r.size = i.size; i.addRepresentation(r)
        }
        return i
    }()
    var body: some View { Image(nsImage: Self.tile).resizable(resizingMode: .tile).interpolation(.none).accessibilityHidden(true) }
}

/// A gray line and a white one under it.
struct AqEtched: View {
    var down = false
    var body: some View {
        Group {
            if down { HStack(spacing: 0) { Aq.hexed(0xC2C2C2).frame(width: 1); Color.white.frame(width: 1) } }
            else { VStack(spacing: 0) { Aq.hexed(0xC2C2C2).frame(height: 1); Color.white.frame(height: 1) } }
        }
        .accessibilityHidden(true)
    }
}

/// Glass over a color, with an edge that's darker below.
struct AqGel: View {
    var fill: LinearGradient = Aq.white, edge: LinearGradient = Aq.edgeWhite, r: CGFloat = 10, shadow = true
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .circular)
        ZStack {
            if shadow { shape.fill(Color.black.opacity(0.16)).offset(y: 1) }
            shape.fill(Color.white); shape.fill(fill); shape.strokeBorder(edge, lineWidth: 1)
        }
    }
}
/// White, with a list's thin edges.
struct AqBox: View { var body: some View { ZStack { Color.white; Rectangle().strokeBorder(Aq.edgeList, lineWidth: 1) } } }

struct AqButton: View {
    let p: ButtonParts
    @Environment(\.aqAsking) private var asking
    var body: some View {
        if p.kind == .quiet {
            p.label.font(Aq.font(p.small ? 11 : 13)).lineLimit(1).foregroundStyle(p.on ? Aq.hexed(0x1F4E9E) : Aq.off).underline(p.hover || p.pressed)
                .overlay { if p.focused { RoundedRectangle(cornerRadius: 3).strokeBorder(Aq.ring, lineWidth: 3).padding(-4) } }
        } else {
            let main = p.kind == .main && p.on, tall: CGFloat = CGFloat(p.small ? 17 : 20).d
            p.label.font(Aq.font(p.small ? 11 : 13)).lineLimit(1).foregroundStyle(p.on ? Color.black : Aq.off).padding(.horizontal, p.small ? 10 : 14).frame(minWidth: p.small ? 44 : 69, minHeight: tall)
                .background {
                    if !p.on { Capsule(style: .circular).fill(Aq.hexed(0xEFEFEF)).overlay(Capsule(style: .circular).strokeBorder(Aq.hexed(0xB9B9B9), lineWidth: 1)) }
                    else if main || p.pressed { AqGel(fill: Aq.gel(p.pressed), edge: Aq.edgeBlue, r: tall / 2).overlay { if main && asking && !p.pressed { AqBeat() } } }
                    else { AqGel(r: tall / 2) }
                }
                .overlay { if p.focused { Capsule(style: .circular).strokeBorder(Aq.ring, lineWidth: 3).padding(-3) } }
        }
    }
}
private struct AqAskingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var aqAsking: Bool { get { self[AqAskingKey.self] } set { self[AqAskingKey.self] = newValue } } }

/// The answer Return gives brightens and settles once every two beats of the computer's heart.
private struct AqBeat: View {
    @State private var up = false
    var body: some View {
        Capsule(style: .circular).fill(Color.white).opacity(up ? 0.38 : 0)
            .onAppear {
                guard !ThemeStore.shared.reduceMotion, !Shots.active else { return }
                let beat = max(0.5, 60 / max(SystemMonitor.shared.bpm, 40))
                withAnimation(.easeInOut(duration: beat).repeatForever(autoreverses: true)) { up = true }
            }
            .allowsHitTesting(false)
    }
}

/// Fourteen dots, and a black tick that breaks out of the corner.
struct AqTick: View {
    let on: Bool
    var some = false, enabled = true
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .circular)
        ZStack {
            shape.fill(Color.white); shape.fill((on || some) && enabled ? Aq.gel(false) : Aq.white)
            shape.strokeBorder((on || some) && enabled ? Aq.edgeBlue : Aq.edgeWhite, lineWidth: 1)
            if some { Color.black.frame(width: 7, height: 2) }
            else if on {
                Path { p in p.move(to: CGPoint(x: 3.5, y: 6.5)); p.addLine(to: CGPoint(x: 6.2, y: 10.4)); p.addLine(to: CGPoint(x: 13.4, y: -0.6)) }
                    .stroke(enabled ? Color.black : Aq.off, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: 14, height: 14).opacity(enabled ? 1 : 0.6).padding(2)
    }
}

/// An amount in a glass tube.
struct AqTube: View {
    var parts: [(LinearGradient, Double)]
    var tall: CGFloat = 14, mark: Double? = nil
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(Aq.trough)
                HStack(spacing: 0) {
                    ForEach(parts.indices, id: \.self) { i in
                        let w = (g.size.width - 2) * CGFloat(min(max(parts[i].1, 0), 1))
                        if w > 0.5 { Rectangle().fill(parts[i].0).frame(width: w).overlay(alignment: .trailing) { Color.black.opacity(0.45).frame(width: 1) } }
                    }
                }
                .padding(.leading, 1)
                if let m = mark { Color.black.opacity(0.5).frame(width: 1).offset(x: g.size.width * CGFloat(min(max(m, 0), 1))) }
                Rectangle().strokeBorder(Aq.edgeBar, lineWidth: 1)
            }
        }
        .frame(height: tall).background { Color.white.offset(y: 1) }.accessibilityHidden(true)
    }
}
extension Reading {
    /// Blue for the disk, green for memory and the battery, amber past its mark.
    var aqFill: LinearGradient { past != nil ? Aq.fillAmber : id == "memory" || id == "battery" ? Aq.fillGreen : Aq.fillBlue }
}

/// The display: dark ink on pale green glass, set into the window.
struct AqGlass<Content: View>: View {
    var r: CGFloat = 5
    @ViewBuilder let content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .circular)
        content
            .background {
                ZStack(alignment: .top) {
                    shape.fill(Aq.display)
                    LinearGradient(colors: [Aq.hexed(0x283414).opacity(0.34), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5).clipShape(UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r))
                }
            }
            .overlay { shape.strokeBorder(Aq.glassEdge, lineWidth: 1).allowsHitTesting(false) }
            .background { shape.fill(Color.white.opacity(0.8)).offset(y: 1) }
    }
}
/// Ten small blocks, as many dark as it's full.
struct AqBlocks: View {
    let value: Double
    var body: some View {
        HStack(spacing: 1.5) { ForEach(0..<10, id: \.self) { i in Rectangle().fill(Double(i) < (value * 10).rounded() ? Aq.ink : Aq.ink.opacity(0.16)).frame(width: 5, height: 9) } }.accessibilityHidden(true)
    }
}

struct AqBadge: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").font(.custom("LucidaGrande-Bold", fixedSize: 10)).foregroundStyle(Color.white).padding(.horizontal, 4).frame(minWidth: 15, minHeight: 15).background(Aq.badge, in: Capsule(style: .circular))
    }
}
struct AqArrow: View {
    var way = "right", ink = Aq.off
    var body: some View {
        Path { p in
            if way == "right" { p.move(to: CGPoint(x: 0, y: 0)); p.addLine(to: CGPoint(x: 7, y: 4.5)); p.addLine(to: CGPoint(x: 0, y: 9)) }
            else if way == "down" { p.move(to: CGPoint(x: 0, y: 1)); p.addLine(to: CGPoint(x: 9, y: 1)); p.addLine(to: CGPoint(x: 4.5, y: 8)) }
            else if way == "left" { p.move(to: CGPoint(x: 7, y: 0)); p.addLine(to: CGPoint(x: 0, y: 4.5)); p.addLine(to: CGPoint(x: 7, y: 9)) }
            else { p.move(to: CGPoint(x: 0, y: 8)); p.addLine(to: CGPoint(x: 9, y: 8)); p.addLine(to: CGPoint(x: 4.5, y: 1)) }
            p.closeSubpath()
        }
        .fill(ink).frame(width: 9, height: 9).accessibilityHidden(true)
    }
}
/// An app's own icon, or its letter on a small blueprint.
struct AqApp: View {
    let app: AppUsage
    var size: CGFloat = 16
    var body: some View {
        if app.isSystem { Icon(kit: "computer", "laptopcomputer", size: size) }
        else if app.bundlePath != nil { Image(nsImage: Icons.icon(for: app)).resizable().interpolation(.high).frame(width: size, height: size).natural().accessibilityHidden(true) }
        else {
            Text(app.name.prefix(1).uppercased()).font(.custom("LucidaGrande-Bold", fixedSize: size * 0.6)).foregroundStyle(Color.white).frame(width: size, height: size)
                .background(LinearGradient(colors: [Aq.hexed(0x5E9BE0), Aq.hexed(0x1D57A5)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: size * 0.2)).accessibilityHidden(true)
        }
    }
}

/// The heart's last 24 hours, in blue bars. Amber is Busy.
struct AqDay: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, s in
            let d = EraDay(day), top = max(120, d.bars.max() ?? 0), left: CGFloat = 26, foot = s.height - 18, step = (s.width - left - 4) / 24
            func y(_ v: Double) -> CGFloat { foot - (foot - 8) * CGFloat(v / top) }
            for l in [40.0, 80, 120] {
                g.fill(Path(CGRect(x: left, y: y(l).rounded(), width: s.width - left, height: 1)), with: .color(Aq.hexed(0xDCDCDC)))
                g.draw(Text("\(Int(l))").font(Aq.font(10)).foregroundStyle(Aq.hexed(0x444444)), at: CGPoint(x: left - 5, y: y(l)), anchor: .trailing)
            }
            for (i, v) in d.bars.enumerated() where v > 0 {
                let r = CGRect(x: (left + 3 + CGFloat(i) * step).rounded(), y: y(v).rounded(), width: max(3, step - 1.5).rounded(.down), height: foot - y(v).rounded()), hot = v.rounded() >= 100
                let side = Gradient(colors: hot ? [Aq.hexed(0xFBD58C), Aq.hexed(0xF0A93A)] : [Aq.hexed(0xA9D0F7), Aq.hexed(0x62A2E4)])
                g.fill(Path(r), with: .linearGradient(side, startPoint: CGPoint(x: r.minX, y: 0), endPoint: CGPoint(x: r.maxX, y: 0)))
                g.stroke(Path(r.insetBy(dx: 0.5, dy: 0.5)), with: .color(hot ? Aq.hexed(0xB4761A) : Aq.hexed(0x2B5C9A)), lineWidth: 1)
            }
            g.fill(Path(CGRect(x: left, y: foot, width: s.width - left, height: 1)), with: .color(Aq.hexed(0x7A7A7A)))
            for i in 0..<24 {
                guard let w = d.label(i, every: 8) else { continue }
                g.draw(Text(w).font(Aq.font(10)).foregroundStyle(Aq.hexed(0x333333)), at: CGPoint(x: i == 23 ? s.width - 2 : left + 2 + CGFloat(i) * step, y: foot + 10), anchor: i == 23 ? .trailing : .leading)
            }
        }
        .accessibilityElement().accessibilityLabel("Heart, last 24 hours. \(day.line)")
    }
}

/// Fifteen wide, a blue ribbed thumb, and both arrows at the bottom. When everything fits, it isn't there.
struct AqScrollBar: View {
    @ObservedObject var scroll: EraScroll
    let wide: CGFloat
    /// In the page's margin when it has one, so nothing is covered; otherwise along the inside edge.
    private var x: CGFloat { let e = scroll.area.maxX, room = wide - e; return room >= 16 && room < 40 ? e + 1 : e - 15 }
    var body: some View {
        if scroll.more, scroll.area.height > 60 {
            VStack(spacing: 0) {
                GeometryReader { g in
                    let tall = max(24, g.size.height * scroll.shows), room = max(g.size.height - tall, 1)
                    ZStack(alignment: .top) {
                        LinearGradient(colors: [Aq.hexed(0xC9C9C9), Aq.hexed(0xF2F2F2), Aq.hexed(0xFFFFFF)], startPoint: .leading, endPoint: .trailing)
                        thumb.frame(width: 13, height: tall).offset(y: room * scroll.at)
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in scroll.jump(min(max((v.location.y - tall / 2) / room, 0), 1)) })
                }
                arrow("up", -40); arrow("down", 40)
            }
            .frame(width: 15, height: scroll.area.height).overlay(alignment: .leading) { Aq.hexed(0xA6A6A6).frame(width: 1) }
            .offset(x: x, y: scroll.area.minY)
            .accessibilityHidden(true)
        }
    }
    private var thumb: some View {
        let shape = Capsule(style: .circular)
        return shape.fill(LinearGradient(stops: [.init(color: Aq.hexed(0xE1EFFD), location: 0), .init(color: Aq.hexed(0xA7CEF5), location: 0.44), .init(color: Aq.hexed(0x6FB0EE), location: 0.5), .init(color: Aq.hexed(0xC9ECFF), location: 1)], startPoint: .leading, endPoint: .trailing))
            .overlay {
                Canvas { g, s in
                    var p = Path()
                    for y in stride(from: CGFloat(7), to: s.height - 6, by: 4) { p.addRect(CGRect(x: 1, y: y, width: s.width - 2, height: 1.5)) }
                    g.fill(p, with: .color(Aq.hexed(0x3C7FCB).opacity(0.22)))
                }
            }
            .overlay(shape.strokeBorder(Aq.hexed(0x3E74B4), lineWidth: 1))
    }
    private func arrow(_ way: String, _ by: CGFloat) -> some View {
        Button { scroll.move(by) } label: {
            ZStack { LinearGradient(colors: [.white, Aq.hexed(0xDADADA)], startPoint: .leading, endPoint: .trailing); AqArrow(way: way, ink: .black).scaleEffect(0.75) }.frame(width: 15, height: 15).overlay(alignment: .top) { Aq.hexed(0xA6A6A6).frame(height: 1) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
    }
}
