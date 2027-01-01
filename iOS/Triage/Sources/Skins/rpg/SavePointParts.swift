import SwiftUI

/// Save Point's colors and pictures. One art pixel is 2 points, and every edge sits on that grid.
@MainActor enum SP {
    static let kit = Kit.of("rpg")
    static func c(_ k: String) -> Color { kit.color(k) ?? .gray }
    // "ink" is the light text everywhere else in the app; here the kit's own second list calls the outline that
    static let ink = Color(hex6: 0x100829), night = Color(hex6: 0x080418), ivory = c("ivory"), gold = c("gold"), blue = c("blue"), teal = c("teal"), rose = c("rose"), mist = c("mist"), well = c("well"), goldInk = c("goldInk"), line = c("groupLine")

    /// The frame, each art pixel already 2 points, so nothing is smoothed.
    static let frame: UIImage? = kit.art("frame").map { i in
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 48, height: 48), format: f).image { c in
            c.cgContext.interpolationQuality = .none
            i.draw(in: CGRect(x: 0, y: 0, width: 48, height: 48))
        }
    }
    static func gauge(_ id: String) -> [Color] {
        let g = kit.more["gauges"] as? [String: [String]]
        return (g?[id] ?? g?["processor"] ?? []).compactMap { Kit.rgba($0).map(Kit.make) }
    }
    static func main(_ size: CGFloat) -> Font { font("Triage Main", size) }
    static func small(_ size: CGFloat = 20) -> Font { font("Triage Small", size) }
    static func font(_ family: String, _ size: CGFloat) -> Font { Font((Kit.font(family, size, .regular) ?? .systemFont(ofSize: size * 0.8)) as CTFont) }
}
extension Color {
    init(hex6 v: UInt32) { self = Kit.make(v << 8 | 0xFF) }
}
extension View {
    /// Every letter's own shadow: one art pixel, right and down.
    func lettered() -> some View { shadow(color: SP.ink, radius: 0, x: 2, y: 2) }
    func window() -> some View { modifier(SPWindow()) }
    /// Text inside a window: past the frame, with air.
    func inWindow() -> some View { frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22).padding(.vertical, 18).window() }
}

/// A window: the frame, over its own part of the one sky behind them all.
struct SPWindow: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .background { SPSky().padding(6) }
            .background { SP.ink }
            .overlay { if let f = SP.frame { Image(uiImage: f).resizable(capInsets: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16), resizingMode: .stretch).allowsHitTesting(false).accessibilityHidden(true) } }
    }
}
private struct SPSky: View {
    @ObservedObject private var theme = ThemeModel.shared
    var body: some View {
        if Ground.any {
            // yours instead, seen through every window
            GeometryReader { g in
                let f = g.frame(in: .global), all = ScreenPicture.screen
                Ground.plain(dark: true); WallpaperView().frame(width: all.width, height: all.height).offset(x: -f.minX, y: -f.minY)
            }
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
        } else {
            ScreenPicture { screen in SP.kit.art("sky").map { ($0, CGSize(width: screen.width, height: 848)) } }
                .background(Color(hex6: 0x104263))
        }
    }
}

/// A plate: anything you can press that isn't a line in a menu.
struct SPPlate: View {
    enum Kind { case blue, gold, red, down, off }
    var kind = Kind.blue
    var body: some View {
        let k = look
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 0, s.width, s.height, SP.ink)
            let w = s.width - 4, h = s.height - 4, half = (h / 4).rounded() * 2
            r(2, 2, w, half, k.top); r(2, 2 + half, w, h - half, k.bottom)
            if let c = k.crown { r(2, 2, w, 4, c) }
            if let c = k.foot { r(2, s.height - 6, w, 4, c) }
            r(2, 2, w, 2, k.light); r(2, 2, 2, h, k.light)
            r(2, s.height - 4, w, 2, k.dark); r(s.width - 4, 2, 2, h, k.dark)
        }
        .accessibilityHidden(true)
    }
    private struct Look { let top: Color, bottom: Color, light: Color, dark: Color; var crown: Color? = nil, foot: Color? = nil }
    private var look: Look {
        func h(_ v: UInt32) -> Color { Color(hex6: v) }
        switch kind {
        case .blue: return Look(top: h(0x4252B5), bottom: h(0x39429C), light: h(0x94A5F7), dark: h(0x211C52), crown: h(0x5A6BD6), foot: h(0x29296B))
        case .gold: return Look(top: h(0xFFD663), bottom: h(0xF7B542), light: h(0xFFF7D6), dark: h(0x8C5221), crown: h(0xFFF79C), foot: h(0xB56B21))
        case .red: return Look(top: h(0xAD2139), bottom: h(0x941C31), light: h(0xFF5A52), dark: h(0x4A1021))
        case .down: return Look(top: h(0x211C52), bottom: h(0x211C52), light: SP.ink, dark: h(0x5A6BD6))
        case .off: return Look(top: h(0x29295A), bottom: h(0x29295A), light: h(0x42427B), dark: h(0x1C1C42))
        }
    }
}
/// The band behind the line the hand is on.
struct SPBand: View {
    var body: some View {
        Canvas { g, s in
            var y: CGFloat = 0
            while y < s.height {
                g.fill(Path(CGRect(x: 0, y: y, width: s.width, height: 2)), with: .color(Color(hex6: 0x4A4AA5))); g.fill(Path(CGRect(x: 0, y: y + 2, width: s.width, height: 2)), with: .color(Color(hex6: 0x39398C)))
                y += 4
            }
            g.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: 2)), with: .color(Color(hex6: 0x8C9CF7))); g.fill(Path(CGRect(x: 0, y: s.height - 2, width: s.width, height: 2)), with: .color(Color(hex6: 0x211C52)))
        }
        .accessibilityHidden(true)
    }
}
/// A sunken well: fields, charts, and the pulse.
struct SPWell: View {
    var light = Color(hex6: 0x5A52A5)
    var body: some View {
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 0, s.width, s.height, SP.well)
            r(0, 0, s.width, 2, SP.night); r(0, 0, 2, s.height, SP.night)
            r(0, s.height - 2, s.width, 2, light); r(s.width - 2, 0, 2, s.height, light)
        }
        .accessibilityHidden(true)
    }
}
struct SPLine: View {
    var body: some View { VStack(spacing: 0) { SP.night.frame(height: 2); SP.line.frame(height: 2) }.accessibilityHidden(true) }
}
struct SPHand: View {
    var body: some View { if let i = SP.kit.art("hand") { Image(uiImage: i).resizable().interpolation(.none).frame(width: 40, height: 28).accessibilityHidden(true) } }
}
struct SPPortrait: View {
    let name: String, side: CGFloat
    var body: some View {
        if let i = SP.kit.art(name) {
            Image(uiImage: i).resizable().interpolation(.none).frame(width: side, height: side).padding(2).background(SP.ink).padding(2).background(SP.c("brass")).padding(2).background(SP.ink).accessibilityHidden(true)
        }
    }
}

/// Three flat tones, a white mark where Triage speaks up, and its own color for what it measures.
struct SPGauge: View {
    let m: Meter
    var id = "processor"
    var body: some View {
        let c = SP.gauge(m.tone == .warn ? "past" : m.tone == .busy ? "heat" : id)
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(c)) }
            r(0, 4, s.width, 14, SP.ink); r(0, 18, s.width, 2, Color(hex6: 0x5A52A5))
            let w = ((s.width - 4) * min(max(m.fraction, 0), 1) / 2).rounded() * 2
            if c.count == 3 && w > 0 { r(2, 6, w, 2, c[0]); r(2, 8, w, 6, c[1]); r(2, 14, w, 2, c[2]) }
            if let k = m.mark {
                let x = 2 + ((s.width - 6) * min(max(k, 0), 1) / 2).rounded() * 2
                r(x - 2, 2, 6, 18, SP.ink); r(x, 2, 2, 18, SP.ivory)
            }
        }
        .frame(height: 20).accessibilityHidden(true)
    }
}

/// The tick breaks out of its box, one art pixel at a time.
struct SPTick: View {
    let state: CheckState
    var body: some View {
        Canvas { g, s in
            func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x * 2, y: y * 2, width: w * 2, height: h * 2)), with: .color(c)) }
            r(0, 1, 13, 13, Color(hex6: 0x8C94DE)); r(1, 2, 11, 11, SP.ink); r(2, 3, 9, 9, SP.well)
            if state == .on {
                for (x, y) in [(3, 6), (4, 7), (5, 8), (6, 7), (7, 6), (8, 5), (9, 4), (10, 3), (11, 2)] as [(CGFloat, CGFloat)] { r(x + 0.5, y + 0.5, 1.5, 3, SP.ink); r(x, y, 1, 3, SP.teal) }
            }
            if state == .some { r(4, 7, 5, 2, SP.teal) }
        }
        .frame(width: 26, height: 28).accessibilityHidden(true)
    }
}

struct SPButton: View {
    let b: ButtonLook
    var body: some View {
        let gold = b.kind == .main, red = b.kind == .danger
        switch b.kind {
        case .text:
            b.label.type(.body).foregroundStyle(!b.enabled ? SP.mist : b.destructive ? SP.rose : SP.teal).lettered().opacity(b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        case .small:
            b.label.type(.body).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(!b.enabled ? SP.mist : b.destructive ? SP.rose : SP.ivory).lettered()
                .padding(.horizontal, 14).frame(minHeight: 40)
                .background { SPPlate(kind: !b.enabled ? .off : b.pressed ? .down : .blue) }.contentShape(Rectangle().inset(by: -4))
        default:
            // big letters when they fit on one line, the small ones when they don't
            ViewThatFits(in: .horizontal) {
                b.label.type(.title3).lineLimit(1).fixedSize()
                b.label.type(.body).lineLimit(1).fixedSize()
                b.label.type(.body).multilineTextAlignment(.center)
            }
            .foregroundStyle(!b.enabled ? SP.mist : gold ? SP.goldInk : SP.ivory)
            .shadow(color: gold && b.enabled ? Color(hex6: 0xFFF79C).opacity(0.4) : SP.ink, radius: 0, x: 2, y: 2)
            .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: b.wide ? .infinity : nil, minHeight: 54)
            .background { SPPlate(kind: !b.enabled ? .off : b.pressed ? .down : gold ? .gold : red ? .red : .blue) }
            .contentShape(Rectangle())
        }
    }
}

/// "78" in five flat steps of gold.
struct SPNumber: View {
    let text: String
    var body: some View {
        let steps = ((SP.kit.more["numberSteps"] as? [String]) ?? []).compactMap { Kit.rgba($0).map(Kit.make) }
        Text(text).font(SP.font(text == "–" ? "Triage Main" : "Triage Big", 48)).foregroundStyle(.clear).fixedSize()
            .overlay {
                VStack(spacing: 0) { ForEach(steps.indices, id: \.self) { steps[$0] } }
                    .mask { Text(text).font(SP.font(text == "–" ? "Triage Main" : "Triage Big", 48)).fixedSize() }
            }
            .lettered()
    }
}

/// The living line in its well.
struct SPPulse: View {
    let line: (CGFloat) -> AnyView, height: CGFloat
    var body: some View { line(height - 4).padding(2).background { SPWell() } }
}

/// Picture, name, value, gauge, and the arrow.
struct SPLevel: View {
    let title: String, icon: String, value: String, meter: Meter
    var gauge = "processor", who = ""
    var body: some View {
        HStack(spacing: 8) {
            Icon(icon).type(.body).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { Text(title).layoutPriority(1); Spacer(minLength: 4); Text(value).foregroundStyle(meter.tone == .warn ? SP.rose : SP.ivory) }.lineLimit(1)
                        VStack(alignment: .leading, spacing: 0) { Text(title); Text(value).foregroundStyle(SP.blue) }
                    }
                }
                .lettered()
                SPGauge(m: meter, id: gauge)
                if !who.isEmpty { Text(who).foregroundStyle(SP.blue).lettered().padding(.top, 2).multilineTextAlignment(.leading) }
            }
            .type(.body)
            Icon("forward").type(.body).frame(width: 14)
        }
        .foregroundStyle(SP.ivory).contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityValue([value, who, meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
    }
}
