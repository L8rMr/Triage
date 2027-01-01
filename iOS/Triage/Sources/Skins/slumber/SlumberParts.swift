import SwiftUI
import UIKit

/// Slumber Party's colors, letters, and pictures. Glitter and shine belong to the case and the gloss; the page is calm.
@MainActor enum Vanity {
    static let kit = Kit.of("slumber")
    static func c(_ k: String) -> Color { kit.color(k) ?? .gray }
    static func hex(_ s: String?) -> Color { s.flatMap { Kit.rgba($0) }.map { Kit.make($0) } ?? .gray }

    static let page = c("bg"), paper = c("surface"), deep = c("deep"), heading = c("heading"), edge = c("edge"), hair = Palette.duo(0xF9DCEA, 0x5A2445)
    static let caseEdge = c("caseEdge"), rim = Palette.duo(0xD9559B, 0xA8487F), softEdge = Palette.duo(0xE88ABB, 0xA8487F), pick = c("selection")
    /// The part of a flat bar that isn't filled.
    static let empty = Palette.duo(0xF8CFE3, 0x6B2A50)
    /// The soft shade inside anything sunk.
    static let sunk = Palette.duo(0xB00A62, 0x120109)
    /// These stay as they are when the lights go down.
    static let ink = Kit.make(0x3D0A2BFF), plum = Kit.make(0x7A0F4CFF)
    static let metal = (kit.more["metal"] as? [String] ?? []).map { hex($0) }, metalEdge = hex(kit.more["metalEdge"] as? String)
    static let beads = (kit.more["beads"] as? [String] ?? []).map { hex($0) }

    static func pan(_ k: String) -> Color { hex((kit.more["pans"] as? [String: Any])?[k] as? String) }
    static func gloss(_ k: String) -> [Color] { ((kit.more["gloss"] as? [String: Any])?[k] as? [String] ?? ["#FF86C1", "#D3127B"]).map { hex($0) } }

    /// Sentences, headings, big numbers, and bead letters.
    static func big(_ size: CGFloat) -> Font { Font((Kit.font("Sniglet-ExtraBold", size, .heavy) ?? .systemFont(ofSize: size, weight: .heavy)) as CTFont) }
    static func words(_ size: CGFloat, _ weight: String = "ExtraBold") -> Font { Font((Kit.font("Nunito-\(weight)", size, .heavy) ?? .systemFont(ofSize: size, weight: .bold)) as CTFont) }

    /// A pan's color for a tool's or a page's icon: the same wherever it shows up.
    static func pan(icon: String) -> Color {
        switch icon {
        case "home", "heart", "files", "space", "apps", "hardware", "tools", "settings": return pan(icon)
        case "speedup": return pan("speedUp")
        case "volume", "remote": return pan("hardware")
        case "sleep", "ai": return pan("ai")
        case "help": return pan("pinned")
        default: return ToolDef.all.first { $0.kit == icon }.map { pan(group: $0.group) } ?? pan("makeRoom")
        }
    }
    static func pan(group: String) -> Color {
        switch group {
        case "Speed up": return pan("speedUp")
        case "Files and PDFs": return pan("filesAndPDFs")
        case "This computer": return pan("thisComputer")
        default: return pan("makeRoom")
        }
    }
    /// The main button from top to foot. A color you picked in Settings gets the same shine.
    static var main: [Color] {
        let m = ThemeModel.shared
        guard let own = m.color("buttons") ?? m.color("all") else { return [c("button1"), c("button2"), c("button3")] }
        return [own.mix(with: .white, by: 0.16), own, own.mix(with: .black, by: 0.12)]
    }
    static func down(_ colors: [Color]) -> LinearGradient { LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom) }
    static var mainFill: LinearGradient { let m = main; return LinearGradient(stops: [.init(color: m[0], location: 0), .init(color: m[1], location: 0.55), .init(color: m[2], location: 1)], startPoint: .top, endPoint: .bottom) }
    static let softFill = down([Palette.duo(0xFFFFFF, 0x6B2A50), Palette.duo(0xFFE4F1, 0x5A1B43)])

    // MARK: The case: one picture for the whole screen, drawn once

    static let cases = ["Bubblegum", "Grape Soda", "Tangerine", "Pool Party"]
    /// Light, middle, deep, and edge.
    static func colors(_ name: String) -> [UInt32] { ((kit.more["cases"] as? [String: Any])?[name] as? [String] ?? []).compactMap { Kit.rgba($0) } }

    private static var kept: [String: UIImage] = [:]
    /// Another look is worn now: the pictures go.
    static func forget() { kept = [:] }
    static func picture(_ size: CGSize, dark: Bool, color: String, glitter: Bool) -> (image: UIImage, size: CGSize)? {
        guard size.width > 10, size.height > 10 else { return nil }
        let key = "\(Int(size.width))x\(Int(size.height)) \(dark) \(color) \(glitter)"
        if let k = kept[key] { return (k, size) }
        let f = UIGraphicsImageRendererFormat()
        f.scale = size.width > 700 ? 2 : 3; f.opaque = true
        let i = UIGraphicsImageRenderer(size: size, format: f).image { draw($0.cgContext, size, dark, color, glitter) }
        if kept.count > 2 { kept.removeAll() }          // light, dark, and one more: a turned iPad, say
        kept[key] = i
        return (i, size)
    }

    private static func draw(_ c: CGContext, _ s: CGSize, _ dark: Bool, _ name: String, _ glitter: Bool) {
        var steps = colors(name)
        if steps.count < 4 { steps = [0xFFB3D8FF, 0xFF7DBCFF, 0xF2559FFF, 0xB51468FF] }
        // with the lights down the same plastic goes deep: 58, 44, and 42 percent of its own color
        let three = dark ? [dim(steps[2], 0.58), dim(steps[2], 0.44), dim(steps[3], 0.42)] : [Kit.ui(steps[0]), Kit.ui(steps[1]), Kit.ui(steps[2])]
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: three.map(\.cgColor) as CFArray, locations: [0, 0.45, 1]) {
            // leaning ten degrees, as the light falls
            let x: CGFloat = 0.1736, y: CGFloat = 0.9848, half = (s.width * x + s.height * y) / 2
            c.drawLinearGradient(g, start: CGPoint(x: s.width / 2 - x * half, y: s.height / 2 - y * half), end: CGPoint(x: s.width / 2 + x * half, y: s.height / 2 + y * half), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        guard glitter else { return }
        var dice = SlumberDice(seed: 5)
        let flecks = (kit.more["glitter"] as? [String] ?? ["#FFFFFF"]).compactMap { Kit.rgba($0) }.map { Kit.ui($0) }
        let count = Int(s.width * s.height * (s.width > 700 ? 0.001 : 0.0014)), sizes: [CGFloat] = [0.7, 0.9, 1.1, 1.5]
        for _ in 0..<count {
            let at = CGPoint(x: dice.next() * s.width, y: dice.next() * s.height), r = sizes[dice.pick(4)], a = 0.35 + dice.next() * 0.6
            c.setFillColor(flecks[dice.pick(flecks.count)].withAlphaComponent(dark ? a * 0.6 : a).cgColor)
            c.move(to: CGPoint(x: at.x, y: at.y - r)); c.addLine(to: CGPoint(x: at.x + r, y: at.y)); c.addLine(to: CGPoint(x: at.x, y: at.y + r)); c.addLine(to: CGPoint(x: at.x - r, y: at.y))
            c.closePath(); c.fillPath()
        }
    }
    private static func dim(_ v: UInt32, _ k: CGFloat) -> UIColor {
        UIColor(red: CGFloat(v >> 24 & 0xFF) / 255 * k, green: CGFloat(v >> 16 & 0xFF) / 255 * k, blue: CGFloat(v >> 8 & 0xFF) / 255 * k, alpha: 1)
    }
}

/// The same throw every time, so the glitter never moves.
struct SlumberDice {
    private var n: UInt64
    init(seed: Int) { n = UInt64(bitPattern: Int64(seed)) &* 0x9E3779B97F4A7C15 &+ 0x2545F4914F6CDD1D }
    mutating func next() -> CGFloat {
        n ^= n << 13; n ^= n >> 7; n ^= n << 17
        return CGFloat(n % 100_000) / 100_000
    }
    mutating func pick(_ count: Int) -> Int { min(Int(next() * CGFloat(count)), count - 1) }
}

// MARK: - The case and the sheet sunk into it

/// The glittery case, wherever it shows. The same picture everywhere, so its flecks line up from one part to the next.
struct SlumberCase: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Worn { s in
            let color = s.extraPick("case"), glitter = s.extraOn("glitter"), dark = scheme == .dark
            ScreenPicture { Vanity.picture($0, dark: dark, color: color, glitter: glitter) }
        }
    }
}

/// Whether the phone's own Home is showing: it lies right on the case, and every other page is a sheet with round ends.
@MainActor final class SlumberPlace: ObservableObject {
    static let shared = SlumberPlace()
    @Published var home = true
}

/// Behind a page: the case, and the sheet's sides. Its round ends are drawn by the bar above and the tabs below.
struct SlumberBack: View {
    @Environment(\.pageTitle) private var title
    @Environment(\.wideShell) private var wide
    @Environment(\.dialogs) private var dialogs
    var body: some View {
        if let title {
            let home = title == "Home" && !wide
            ZStack {
                SlumberCase()
                if !home { SlumberSides(paper: true) }
            }
            .onAppear { if dialogs === DialogHost.window { SlumberPlace.shared.home = home } }
            .onDisappear { if home { SlumberPlace.shared.home = false } }
            .accessibilityHidden(true)
        } else { Vanity.page }
    }
}
struct SlumberSides: View {
    var paper = false
    static let side: CGFloat = 10
    @Environment(\.pageSides) private var sides
    var body: some View {
        ZStack {
            Vanity.rim.padding(.horizontal, Self.side - 2 + sides)
            Vanity.page.overlay { if paper { WallpaperView() } }.padding(.horizontal, Self.side + sides)
        }
    }
}

/// Where the sheet begins or ends: round corners, with the case outside them.
struct SlumberEnd: View {
    let top: Bool
    private var corner: CGFloat { top ? 34 : 30 }
    var body: some View {
        let sheet = Edge(top: top, corner: corner)
        ZStack {
            SlumberCase().mask { Outside(top: top, corner: corner).fill(style: FillStyle(eoFill: true)) }
            SlumberShade(shape: sheet, strong: 1.3)
                .mask { LinearGradient(colors: [.black, .black.opacity(0)], startPoint: top ? .top : .bottom, endPoint: top ? .bottom : .top) }
            sheet.stroke(Vanity.rim, lineWidth: 2)
        }
        .frame(height: corner).clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Edge: Shape {
        let top: Bool, corner: CGFloat
        func path(in r: CGRect) -> Path {
            let side: CGFloat = 9
            let body = CGRect(x: r.minX + side, y: top ? r.minY + 1 : r.minY - 60, width: r.width - side * 2, height: r.height + 59)
            return Path(roundedRect: body, cornerRadii: top ? RectangleCornerRadii(topLeading: corner, topTrailing: corner) : RectangleCornerRadii(bottomLeading: corner, bottomTrailing: corner), style: .continuous)
        }
    }
    private struct Outside: Shape {
        let top: Bool, corner: CGFloat
        func path(in r: CGRect) -> Path { var p = Path(CGRect(x: r.minX, y: r.minY - 60, width: r.width, height: r.height + 120)); p.addPath(Edge(top: top, corner: corner).path(in: r)); return p }
    }
}

/// The soft shade just inside an edge: eight faint lines, one inside the other, so there's nothing to blur.
struct SlumberShade<S: Shape>: View {
    let shape: S
    var strong = 1.0
    var body: some View {
        ZStack { ForEach(0..<8, id: \.self) { i in shape.stroke(Vanity.sunk.opacity(0.018 * strong), lineWidth: 1.6 + CGFloat(i) * 1.3) } }
            .offset(y: 1).clipShape(shape).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A white card with a thin pink edge.
struct SlumberCard: ViewModifier {
    var corner: CGFloat = 20
    var clips = false
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let c = content.background { ZStack { shape.fill(Vanity.paper); SlumberShade(shape: shape) } }
        if clips { c.clipShape(shape).overlay { shape.strokeBorder(Skins.tokens.line, lineWidth: 1.5).allowsHitTesting(false) } }
        else { c.overlay { shape.strokeBorder(Skins.tokens.line, lineWidth: 1.5).allowsHitTesting(false) } }
    }
}

// MARK: - Pans, silver, and the mirror

/// An icon from the kit at an exact size, in whatever color is around it.
struct SlumberIcon: View {
    let name: String, side: CGFloat
    var body: some View {
        if let i = Vanity.kit.icon(IconNames.find(name).kit ?? name) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: side, height: side).accessibilityHidden(true) }
        else { Image(systemName: IconNames.find(name).symbol).font(.system(size: side * 0.8, weight: .semibold)).frame(width: side, height: side).accessibilityHidden(true) }
    }
}

/// A pan of color in its silver ring, with a white icon or a letter.
struct SlumberPan: View {
    var icon = "", letter = ""
    let color: Color
    var side: CGFloat = 36
    var body: some View {
        let ring: CGFloat = side >= 50 ? 3 : 2
        ZStack {
            Circle().fill(Palette.duo(0xA8B0BE, 0x8A7A92)).padding(0 - ring - (side >= 50 ? 2 : 1.5))
            Circle().fill(Palette.duo(0xFFFFFF, 0x3A112C)).padding(0 - ring)
            Circle().fill(color)
            Circle().fill(LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.72), .init(color: .black.opacity(0.16), location: 1)], startPoint: .top, endPoint: .bottom))
            Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.66), location: 0), .init(color: .white.opacity(0.6), location: 0.2), .init(color: .white.opacity(0), location: 1)], center: UnitPoint(x: 0.36, y: 0.25), startRadius: 0, endRadius: side * 0.36))
            if letter.isEmpty {
                SlumberIcon(name: icon, side: side * 0.52).foregroundStyle(.black.opacity(0.22)).offset(y: 1)
                SlumberIcon(name: icon, side: side * 0.52).foregroundStyle(.white)
            } else { Text(letter).font(Vanity.big(side * 0.46)).foregroundStyle(.white) }
        }
        .frame(width: side, height: side).padding(ring + 2).accessibilityHidden(true)
    }
}

/// Brushed silver, brighter and darker as it turns.
struct SlumberSilver: View {
    let corner: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous), m = Vanity.metal
        let at: [CGFloat] = [0, 0.22, 0.40, 0.62, 0.80, 1]
        ZStack {
            shape.fill(Vanity.metalEdge).padding(-1.5)
            shape.fill(LinearGradient(stops: zip(m, at).map { Gradient.Stop(color: $0, location: $1) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            if scheme == .dark { shape.fill(.black.opacity(0.34)) }
        }
        .background { shape.fill(Vanity.plum.opacity(0.2)).shadow(color: Vanity.plum.opacity(0.27), radius: 6, y: 5) }
        .accessibilityHidden(true)
    }
}

/// The mirror's glass: pale, going violet at the foot, with two slanting shines.
struct SlumberGlass: View {
    let corner: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous), shine = Color.white.opacity(scheme == .dark ? 0.07 : 0.69)
        ZStack {
            shape.fill(LinearGradient(stops: [.init(color: Vanity.c("mirror1"), location: 0), .init(color: Vanity.c("mirror2"), location: 0.55), .init(color: Vanity.c("mirror3"), location: 1)], startPoint: UnitPoint(x: 0.25, y: 0), endPoint: UnitPoint(x: 0.75, y: 1)))
            Canvas { g, box in
                let across = box.width * 0.883 + box.height * 0.469, tall = box.width + box.height
                g.translateBy(x: box.width / 2, y: box.height / 2); g.rotate(by: .degrees(28))
                for (from, to) in [(0.56, 0.63), (0.66, 0.68)] as [(CGFloat, CGFloat)] {
                    g.fill(Path(CGRect(x: (from - 0.5) * across, y: 0 - tall, width: (to - from) * across, height: tall * 2)), with: .color(shine))
                }
            }
            SlumberShade(shape: shape, strong: 1.2)
        }
        .clipShape(shape).accessibilityHidden(true)
    }
}

/// A silver frame, glass, and (on the big ones) a row of warm bulbs that say how hard the computer's working.
struct SlumberMirror<C: View>: View {
    var silver: CGFloat = 7, corner: CGFloat = 30
    var bulbs = 0
    var reading: PulseReading? = nil
    @ViewBuilder let content: C
    var body: some View {
        content.frame(maxWidth: .infinity)
            .background { SlumberGlass(corner: corner - silver) }
            .clipShape(RoundedRectangle(cornerRadius: corner - silver, style: .continuous))
            .padding(silver)
            .background(alignment: .top) { if bulbs > 0, let reading { SlumberBulbs(count: bulbs, reading: reading) } }
            .background { SlumberSilver(corner: corner) }
    }
}
/// All lit when it's calm; amber when it's busy; violet when it's working hard. The word is always beside them.
private struct SlumberBulbs: View {
    let count: Int, reading: PulseReading
    var body: some View {
        let lamp = light
        GeometryReader { g in
            let edge = min(62, g.size.width * 0.132), step = (g.size.width - edge * 2) / CGFloat(max(count - 1, 1))
            ForEach(0..<count, id: \.self) { i in
                ZStack {
                    if let glow = lamp.glow { Circle().fill(RadialGradient(stops: [.init(color: glow.opacity(0.75), location: 0.42), .init(color: glow.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: 24)).frame(width: 48, height: 48) }
                    Circle().fill(Vanity.metal.count > 1 ? Vanity.metal[1] : .gray).frame(width: 24, height: 24)
                    Circle().fill(RadialGradient(stops: [.init(color: lamp.colors[0], location: 0.3), .init(color: lamp.colors[1], location: 0.55), .init(color: lamp.colors[2], location: 1)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 14)).frame(width: 20, height: 20)
                }
                .position(x: edge + step * CGFloat(i), y: 0)
            }
        }
        .frame(height: 20).allowsHitTesting(false).accessibilityHidden(true)
    }
    private var light: (colors: [Color], glow: Color?) {
        guard reading.live else { return ([.white, Color(hex6: 0xEDE6EC), Color(hex6: 0xCDC3CC)], nil) }
        if reading.bpm >= 140 { return ([.white, Color(hex6: 0xDCC8FF), Color(hex6: 0x9B6BE0)], Color(hex6: 0xB48CF5)) }
        if reading.bpm >= 100 { return ([.white, Color(hex6: 0xFFD08A), Color(hex6: 0xF58A1E)], Color(hex6: 0xFFA84A)) }
        let b = (Vanity.kit.more["bulb"] as? [String] ?? []).map { Vanity.hex($0) }
        return (b.count == 3 ? b : [.white, .yellow, .orange], Vanity.hex(Vanity.kit.more["bulbLight"] as? String))
    }
}

/// The number, its word, and the line in a small mirror: under every page's title.
struct SlumberPulseBar: View {
    let p: PulseReading
    let line: (CGFloat) -> AnyView
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(p.number).type(.title2).foregroundStyle(p.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.live ? "bpm," : "No").type(.body)
                    Text(p.live ? p.word : "reading").type(.body.weight(.heavy))
                }
                .foregroundStyle(Color.ink)
            }
            .lineLimit(1).fixedSize().accessibilityHidden(true)
            SlumberMirror(silver: 4, corner: 16) { line(36) }.frame(maxWidth: 460)
            Spacer(minLength: 0)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

// MARK: - Lip gloss: every reading

/// A clear tube lying down with a silver cap. The gloss fills it from the left, and a dark line marks where Triage speaks up.
struct SlumberGloss: View {
    let part: Double
    var mark: Double? = nil
    var colors = Vanity.gloss("storage")
    var tall: CGFloat = 28
    /// Points the flecks have drifted: a job under way.
    var drift: CGFloat = 0
    var cap = true
    var body: some View {
        Worn { s in
            let glitter = s.extraOn("glitter")
            Canvas { g, box in Self.draw(g, CGSize(width: box.width, height: tall), part, mark, colors, glitter, drift, cap) }
                .frame(height: tall + 3)
        }
        .accessibilityHidden(true)
    }

    private static let gleam = shade(0.62, 0.1), lit = shade(0, 0.42)
    private static func shade(_ light: CGFloat, _ dark: CGFloat) -> Color { Color(UIColor { UIColor(white: 1, alpha: $0.userInterfaceStyle == .dark ? dark : light) }) }

    private static func draw(_ g: GraphicsContext, _ s: CGSize, _ part: Double, _ mark: Double?, _ colors: [Color], _ glitter: Bool, _ drift: CGFloat, _ wantsCap: Bool) {
        // under 140 points across there's no room for the cap
        let h = s.height, capW: CGFloat = !wantsCap || s.width < 140 ? 0 : s.width < 210 ? 40 : 58, w = s.width - capW, k = h / 28
        guard w > 12 else { return }
        func bar(_ r: CGRect, _ left: CGFloat, _ right: CGFloat) -> Path { Path(roundedRect: r, cornerRadii: RectangleCornerRadii(topLeading: left, bottomLeading: left, bottomTrailing: right, topTrailing: right)) }
        func fall(_ c: [Color], _ from: CGFloat, _ to: CGFloat) -> GraphicsContext.Shading { .linearGradient(Gradient(colors: c), startPoint: CGPoint(x: 0, y: from), endPoint: CGPoint(x: 0, y: to)) }
        let box = CGRect(x: 0, y: 0, width: w, height: h), glass = bar(box, h / 2, capW > 0 ? 5 : h / 2)
        g.fill(glass.offsetBy(dx: 0, dy: 2), with: .color(Vanity.plum.opacity(0.13)))
        g.fill(glass, with: fall([Vanity.c("glass1"), Vanity.c("glass2"), Vanity.c("glass3")], 0, h))
        let inset = 4 * k, room = w - inset * 2, f = CGFloat(min(max(part, 0), 1))
        if f > 0 {
            let full = CGRect(x: inset, y: inset, width: max(room * f, 5), height: h - inset * 2), shape = bar(full, min(10 * k, full.width / 2), f > 0.985 && capW == 0 ? 10 * k : min(4, full.width / 2))
            g.fill(shape, with: fall(colors, inset, h - inset))
            if glitter {
                g.drawLayer { l in
                    l.clip(to: shape)
                    var dice = SlumberDice(seed: 7 + Int(part * 40))
                    let inks: [Color] = [.white, Color(hex6: 0xFFE3F2), Color(hex6: 0xFFD36B), Color(hex6: 0xB9F3F6)], sizes: [CGFloat] = [0.7, 0.9, 1.1, 1.5]
                    for _ in 0..<Int(room / 7) {
                        let x: CGFloat = (dice.next() * room + drift).truncatingRemainder(dividingBy: room)
                        let y: CGFloat = inset + dice.next() * (h - inset * 2)
                        let r = sizes[dice.pick(4)], tint = inks[dice.pick(4)], strong = 0.45 + Double(dice.next()) * 0.5
                        guard x < full.width else { continue }
                        var p = Path()
                        p.move(to: CGPoint(x: inset + x, y: y - r)); p.addLine(to: CGPoint(x: inset + x + r, y: y)); p.addLine(to: CGPoint(x: inset + x, y: y + r)); p.addLine(to: CGPoint(x: inset + x - r, y: y)); p.closeSubpath()
                        l.fill(p, with: .color(tint.opacity(strong)))
                    }
                }
            }
        }
        // the shine along the top of the glass
        let shine = CGRect(x: 12 * k, y: 5 * k, width: max(0, w - 20 * k), height: 5 * k)
        g.fill(Path(roundedRect: shine, cornerRadius: 2.5 * k), with: .color(Self.gleam))
        // with the lights down only the gloss catches the light; the empty glass hardly does
        g.drawLayer { l in
            l.clip(to: Path(CGRect(x: 0, y: 0, width: f > 0 ? inset + max(room * f, 5) : 0, height: h)))
            l.fill(Path(roundedRect: shine, cornerRadius: 2.5 * k), with: .color(Self.lit))
        }
        g.stroke(bar(box.insetBy(dx: 0.75, dy: 0.75), h / 2 - 0.75, capW > 0 ? 4.5 : h / 2 - 0.75), with: .color(Vanity.edge), lineWidth: 1.5)
        if let mark { g.fill(Path(CGRect(x: inset + room * CGFloat(min(max(mark, 0), 1)) - 1, y: 0, width: 2, height: h)), with: .color(Vanity.deep)) }
        guard capW > 0 else { return }
        let lid = CGRect(x: w, y: 2 * k, width: capW, height: h - 4 * k), shape = bar(lid, 2, 7 * k)
        g.fill(shape.offsetBy(dx: 0, dy: 2), with: .color(Vanity.plum.opacity(0.13)))
        g.fill(shape, with: .linearGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex6: 0xD9DEE6), location: 0.35), .init(color: Color(hex6: 0xA9B1BF), location: 0.7), .init(color: Color(hex6: 0xE9EDF2), location: 1)]), startPoint: CGPoint(x: 0, y: lid.minY), endPoint: CGPoint(x: 0, y: lid.maxY)))
        var ridges = Path(), x = lid.minX + 5
        while x < lid.maxX - 4 { ridges.addRect(CGRect(x: x, y: lid.minY, width: 1, height: lid.height)); x += 6 }
        g.fill(ridges, with: .color(Vanity.metalEdge.opacity(0.28)))
        g.stroke(bar(lid.insetBy(dx: 0.5, dy: 0.5), 2, 7 * k), with: .color(Vanity.metalEdge), lineWidth: 1)
    }
}
/// Something under way: the same tube, its flecks drifting along.
struct SlumberProgress: View {
    let part: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still || phase != .active)) { c in
            SlumberGloss(part: part, drift: still ? 0 : CGFloat(c.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1000)) * 16)
        }
    }
}
/// Three round beads, one bright at a time.
struct SlumberBusy: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.35, paused: still || phase != .active)) { c in
            let n = still ? 1 : Int(c.date.timeIntervalSinceReferenceDate / 0.35) % 3
            HStack(spacing: 4) { ForEach(0..<3, id: \.self) { i in Circle().fill(Vanity.beads.count > 3 ? Vanity.beads[i == 2 ? 3 : i] : .pink).frame(width: 9, height: 9).opacity(i == n ? 1 : 0.4) } }
        }
        .frame(height: 20).accessibilityElement().accessibilityLabel("Working")
    }
}

// MARK: - The name in beads

/// The computer's name on a string: letters and numbers in cubes, spaces as white beads. It gets smaller to fit, and then it's plain words.
struct SlumberName: View {
    let name: String
    var live = true
    var index = 0, count = 1
    var body: some View {
        Worn { s in
            Group {
                if s.extraOn("beads"), !name.isEmpty, name.count <= 28 {
                    ViewThatFits(in: .horizontal) {
                        SlumberBeads(name: name, size: 22, ends: 2)
                        SlumberBeads(name: name, size: 22, ends: 1)
                        SlumberBeads(name: name, size: 16, ends: 2)
                        SlumberBeads(name: name, size: 16, ends: 1)
                        SlumberBeads(name: name, size: 16, ends: 0)
                        plain
                    }
                } else { plain }
            }
        }
        .opacity(live ? 1 : 0.55)
        .overlay(alignment: .bottom) {
            if count > 1 { HStack(spacing: 4) { ForEach(0..<count, id: \.self) { i in Circle().fill(i == index ? Color.white : Vanity.plum.opacity(0.45)).frame(width: 5, height: 5) } }.offset(y: 9) }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .accessibilityElement(children: .ignore).accessibilityLabel(name)
    }
    private var plain: some View { SlumberSign(text: name, size: 18).padding(.horizontal, 6) }
}
/// Words on the case: white, with a plum edge.
struct SlumberSign: View {
    let text: String, size: CGFloat
    var body: some View {
        let edge = Vanity.plum
        Text(text).font(Vanity.big(size)).foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
            .shadow(color: edge, radius: 0, x: 0.8).shadow(color: edge, radius: 0, x: -0.8).shadow(color: edge, radius: 0, y: -0.8).shadow(color: edge, radius: 0, y: 1.6)
    }
}
private struct SlumberBeads: View {
    let name: String, size: CGFloat, ends: Int
    private enum Bead { case cube(String, Color), round(Color, CGFloat) }

    private var beads: [Bead] {
        let colors = Vanity.beads.isEmpty ? [Color.pink] : Vanity.beads, big = size * 15 / 22, small = size * 10 / 22, pale = Color(hex6: 0xFFD1E7)
        var out: [Bead] = [], n = 0
        for ch in name.uppercased() {
            if ch.isLetter || ch.isNumber { out.append(.cube(String(ch), colors[n % colors.count])); n += 1 }
            else if ch == " " { out.append(.round(.white, big)) } else { out.append(.round(pale, small)) }
        }
        let start: [Bead] = [.round(pale, big), .round(colors[min(3, colors.count - 1)], big)], end: [Bead] = [.round(colors[min(2, colors.count - 1)], big), .round(pale, big)]
        return Array(start.suffix(ends)) + out + Array(end.prefix(ends))
    }

    var body: some View {
        let all = beads, gap: CGFloat = size > 20 ? 1 : 0.8
        let wide: CGFloat = all.map { width($0) }.reduce(0, +) + gap * CGFloat(max(all.count - 1, 0))
        Canvas { g, box in
            var x: CGFloat = 0
            for b in all { draw(g, b, x, box.height / 2 - 1); x += width(b) + gap }
        }
        .frame(width: wide, height: size + 3)
        // the string goes on past the last bead at each end, as far as there's room
        .frame(minWidth: wide, maxWidth: wide + 52)
        .background { Capsule().fill(.white).frame(height: 2).background { Capsule().fill(Vanity.plum.opacity(0.3)).frame(height: 2).offset(y: 1) }.offset(y: -1) }
    }
    private func width(_ b: Bead) -> CGFloat { switch b { case .cube: size; case .round(_, let d): d } }

    private func draw(_ g: GraphicsContext, _ b: Bead, _ x: CGFloat, _ mid: CGFloat) {
        switch b {
        case .cube(let letter, let color):
            let r = CGRect(x: x, y: mid - size / 2, width: size, height: size), corner = size * 6 / 22, shape = Path(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: corner)
            g.fill(shape.offsetBy(dx: 0, dy: 1.2), with: .color(Vanity.plum.opacity(0.27)))
            g.fill(shape, with: .linearGradient(Gradient(colors: [.white, Color(hex6: 0xF6E9F1)]), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
            g.drawLayer { l in l.clip(to: shape); l.fill(Path(CGRect(x: x, y: r.maxY - size * 0.2, width: size, height: size * 0.2)), with: .color(color.opacity(0.28))) }
            g.stroke(shape, with: .color(color), lineWidth: 1.5)
            g.draw(Text(letter).font(Vanity.big(size * 13 / 22)).foregroundStyle(Vanity.ink), at: CGPoint(x: r.midX, y: r.midY - size * 0.03))
        case .round(let color, let d):
            let r = CGRect(x: x, y: mid - d / 2, width: d, height: d), ball = Path(ellipseIn: r)
            g.fill(ball.offsetBy(dx: 0, dy: 1), with: .color(Vanity.plum.opacity(0.22)))
            g.fill(ball, with: .color(color)); g.fill(ball, with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0.14), .init(color: .white.opacity(0), location: 0.5), .init(color: Vanity.plum.opacity(0), location: 0.6), .init(color: Vanity.plum.opacity(0.3), location: 1)]), center: CGPoint(x: r.minX + d * 0.35, y: r.minY + d * 0.28), startRadius: 0, endRadius: d * 0.85))
        }
    }
}

// MARK: - Clips and sparkles

/// A butterfly clip, our own drawing. It holds still, and it's never in the way of a tap.
struct SlumberClip: View {
    var lime = false
    var size: CGFloat = 56
    var body: some View {
        let wing = Color(hex6: lime ? 0xC6E85A : 0x7FE0E6), shine = Color(hex6: lime ? 0xF1FBC9 : 0xD9FBFC)
        Canvas { g, box in
            g.scaleBy(x: box.width / 62, y: box.width / 62); g.translateBy(x: 1, y: 1)
            let line = StrokeStyle(lineWidth: 2, lineJoin: .round)
            for left in [true, false] {
                func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: left ? x : 60 - x, y: y) }
                var p = Path()
                p.move(to: at(29, 24)); p.addCurve(to: at(3, 9), control1: at(24, 6), control2: at(6, 1)); p.addCurve(to: at(28, 26), control1: at(0, 17), control2: at(7, 27))
                p.addCurve(to: at(14, 43), control1: at(10, 27), control2: at(7, 38)); p.addCurve(to: at(29, 26), control1: at(21, 48), control2: at(28, 37)); p.closeSubpath()
                g.fill(p, with: .color(wing)); g.stroke(p, with: .color(Vanity.plum), style: line)
                var s = Path()
                s.move(to: at(27, 21)); s.addCurve(to: at(11, 12), control1: at(22, 11), control2: at(13, 8)); s.addCurve(to: at(27, 21), control1: at(9, 16), control2: at(16, 21)); s.closeSubpath()
                g.fill(s, with: .color(shine))
            }
            let bar = Path(roundedRect: CGRect(x: 27.5, y: 13, width: 5, height: 27), cornerRadius: 2.5)
            g.fill(bar, with: .color(.white)); g.stroke(bar, with: .color(Vanity.plum), style: line)
        }
        .frame(width: size, height: size * 0.82).rotationEffect(.degrees(lime ? -28 : 14)).allowsHitTesting(false).accessibilityHidden(true)
    }
}
/// A four-pointed twinkle on the case, part of its glitter.
struct SlumberTwinkle: View {
    var size: CGFloat = 18
    var body: some View {
        Worn { s in if s.extraOn("glitter") { Star().fill(.white).frame(width: size, height: size) } }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Star: Shape {
        func path(in r: CGRect) -> Path {
            let k = r.width / 20
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.midX + x * k, y: r.midY + y * k) }
            var p = Path()
            p.move(to: at(0, -10)); p.addCurve(to: at(10, 0), control1: at(0.9, -2.2), control2: at(2.2, -0.9)); p.addCurve(to: at(0, 10), control1: at(2.2, 0.9), control2: at(0.9, 2.2))
            p.addCurve(to: at(-10, 0), control1: at(-0.9, 2.2), control2: at(-2.2, 0.9)); p.addCurve(to: at(0, -10), control1: at(-2.2, -0.9), control2: at(-0.9, -2.2)); p.closeSubpath()
            return p
        }
    }
}

// MARK: - Buttons and small marks

struct SlumberButton: View {
    let b: ButtonLook
    var body: some View {
        switch b.kind {
        case .text:
            b.label.type(.body.weight(.heavy)).foregroundStyle(b.enabled ? Color.phosphor : Color.quiet).opacity(b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        case .small:
            b.label.type(.subheadline.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(b.enabled ? Color.phosphor : Color.quiet)
                .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 36).background { SlumberSoft(down: b.pressed) }.opacity(b.enabled ? 1 : 0.6).contentShape(Rectangle().inset(by: -4))
        case .soft: big.foregroundStyle(b.enabled ? Color.phosphor : Color.quiet).background { SlumberSoft(down: b.pressed) }.opacity(b.enabled ? 1 : 0.6).contentShape(Capsule())
        case .main, .danger:
            big.foregroundStyle(b.enabled ? AnyShapeStyle(ReadableOn(fill: Skins.tokens.action, ink: Skins.tokens.actionInk)) : AnyShapeStyle(Color.quiet))
                .offset(y: b.pressed ? 2 : 0).background { SlumberShiny(down: b.pressed, off: !b.enabled) }.contentShape(Capsule())
        }
    }
    private var big: some View {
        b.label.type(.headline).multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: b.wide ? .infinity : nil, minHeight: 54)
    }
}
/// The main button: raspberry with a shine, standing on a dark edge it sinks into.
struct SlumberShiny: View {
    var down = false, off = false
    var body: some View {
        if off { Capsule().fill(Vanity.empty).overlay(Capsule().strokeBorder(Vanity.softEdge.opacity(0.6), lineWidth: 1.5)) }
        else {
            ZStack {
                Capsule().fill(Vanity.plum.opacity(0.18)).offset(y: down ? 2 : 5)
                Capsule().fill(Palette.duo(0x7A0F4C, 0x8E1F5C)).offset(y: 2)
                SlumberRaised(shape: Capsule()).offset(y: down ? 2 : 0)
            }
        }
    }
}
/// Raspberry with light along its top and shade along its foot: the main button, the tab you're on, and a tick.
struct SlumberRaised<S: Shape>: View {
    let shape: S
    var body: some View {
        ZStack {
            shape.fill(Vanity.mainFill)
            shape.stroke(LinearGradient(colors: [Color(hex6: 0xFFB9DB).opacity(0.95), Color(hex6: 0xFFB9DB).opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 3)
            shape.stroke(LinearGradient(colors: [Vanity.plum.opacity(0), Vanity.plum.opacity(0.32)], startPoint: UnitPoint(x: 0.5, y: 0.62), endPoint: .bottom), lineWidth: 6)
        }
        .clipShape(shape)
    }
}
/// Every other button: white to pink, with an edge.
struct SlumberSoft: View {
    var down = false
    var edge = Vanity.softEdge
    var body: some View {
        ZStack {
            Capsule().fill(Vanity.plum.opacity(0.1)).offset(y: down ? 1 : 3)
            Capsule().fill(Vanity.softFill)
            Capsule().stroke(LinearGradient(colors: [Palette.duo(0xFFC2DF, 0x33091F).opacity(0), Palette.duo(0xFFC2DF, 0x33091F)], startPoint: UnitPoint(x: 0.5, y: 0.7), endPoint: .bottom), lineWidth: 8).clipShape(Capsule())
            if down { Capsule().fill(Vanity.pick.opacity(0.7)) }
            Capsule().strokeBorder(edge, lineWidth: 1.5)
        }
    }
}
/// A round button on the case.
struct SlumberDot: View {
    let icon: String, label: String
    var count = 0
    let go: () -> Void
    var body: some View {
        Button(action: go) {
            SlumberIcon(name: icon, side: 23).foregroundStyle(Color.phosphor).frame(width: 44, height: 44).background { SlumberSoft(edge: Vanity.caseEdge) }
                .overlay(alignment: .topTrailing) { if count > 0 { SlumberBadge(n: count).offset(x: 4, y: -4) } }.contentShape(Circle())
        }
        .buttonStyle(PlainPress()).accessibilityLabel(label)
    }
}
struct SlumberBadge: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").font(Vanity.words(12)).foregroundStyle(Vanity.page).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
            .background(Vanity.deep, in: Capsule()).overlay(Capsule().strokeBorder(Vanity.page, lineWidth: 1.5).padding(-1.5))
    }
}
struct SlumberTick: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); return p }
}
struct SlumberSwitch: View {
    let on: Bool, enabled: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            if on { Capsule().fill(Vanity.down([Vanity.main[0], Vanity.main[1]])) } else { Capsule().fill(Palette.duo(0xF1D6E4, 0x481635)) }
            SlumberShade(shape: Capsule(), strong: 1.4)
            Circle().fill(Vanity.plum.opacity(0.4)).frame(width: 25, height: 25).offset(x: on ? 11 : -11, y: 1)
            Circle().fill(Vanity.down([.white, Color(hex6: 0xD9DEE6)])).frame(width: 24, height: 24).offset(x: on ? 11 : -11)
        }
        .frame(width: 52, height: 30).background { Capsule().fill(Palette.duo(0xC98AAC, 0x8A4A70)).padding(-1.5) }.padding(1.5)
        .opacity(enabled ? 1 : 0.45).animation(still ? nil : .snappy(duration: 0.2), value: on)
    }
}
/// A dotted pink rule.
struct SlumberDots: View {
    var body: some View {
        Canvas { g, s in g.stroke(Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: s.width, y: 1)) }, with: .color(Vanity.softEdge), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 4])) }.frame(height: 2).accessibilityHidden(true)
    }
}
struct SlumberHeading: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).type(.title3).foregroundStyle(Vanity.heading).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}
/// A small square gem: a color in a list.
struct SlumberGem: View {
    let colors: [Color]
    var side: CGFloat = 13
    var on = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.23)
        shape.fill(Vanity.down(colors)).overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .topLeading, endPoint: UnitPoint(x: 0.45, y: 0.45))))
            .overlay { if on { shape.strokeBorder(Vanity.page, lineWidth: 2).padding(-2); shape.strokeBorder(Color.phosphor, lineWidth: 2.5).padding(-4.5) } }
            .frame(width: side, height: side).rotationEffect(.degrees(45)).accessibilityHidden(true)
    }
}
