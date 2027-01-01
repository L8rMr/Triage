import SwiftUI

/// Flip's plastic, pearl, and screen. Shine belongs to the plastic; the screen is flat.
@MainActor enum Clam {
    static let kit = Kit.of("flip")
    static func c(_ k: String) -> Color { kit.color(k) ?? .gray }
    static let lcd = c("bg"), paper = c("surface"), band = c("titleBar"), pick = c("selection"), rule = c("line"), ink = c("ink"), soft = c("dim"), mark = c("mark")
    static let well = c("well"), onWell = c("onWell"), onWellDim = c("onWellDim"), glass = Color(hex6: 0x150C2C)
    // plastic and pearl stay as they are when the screen goes dark
    static let print = Color(hex6: 0x22134A), thin = Color(hex6: 0xDECDFF), deep = Color(hex6: 0x462494)
    static let aqua = Color(hex6: 0x8FE3E8), lilac = Color(hex6: 0xCDBBFF), peach = Color(hex6: 0xFFC49C), lemon = Color(hex6: 0xFFE27A), leaf = Color(hex6: 0xA8E39A), melon = Color(hex6: 0xFF9A94)
    static let lights = [Color(hex6: 0x7FF5DC), Color(hex6: 0xFFE27A), Color(hex6: 0xFFAE78)]

    static func font(_ size: CGFloat, _ w: UIFont.Weight = .bold) -> Font { Font((Kit.font("M PLUS Rounded 1c", size, w, digits: true) ?? .systemFont(ofSize: size, weight: w)) as CTFont) }

    static let dots: UIImage = {
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12), format: f).image { r in UIColor.black.setFill(); r.cgContext.fillEllipse(in: CGRect(x: 1, y: 1, width: 1.8, height: 1.8)) }.withRenderingMode(.alwaysTemplate)
    }()

    // MARK: The parts inside, under tinted plastic: one picture for the whole screen

    private static var kept: (size: CGSize, image: UIImage)?
    static func plastic(_ size: CGSize) -> (image: UIImage, size: CGSize)? {
        guard size.width > 10, size.height > 10 else { return nil }
        if let k = kept, k.size == size { return (k.image, size) }
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.opaque = true
        let i = UIGraphicsImageRenderer(size: size, format: f).image { draw($0.cgContext, size) }
        kept = (size, i)
        return (i, size)
    }
    private static func ui(_ v: UInt32, _ a: CGFloat = 1) -> CGColor { UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a).cgColor }

    private static func draw(_ c: CGContext, _ s: CGSize) {
        func fall(_ stops: [(CGFloat, CGColor)], _ from: CGFloat, _ to: CGFloat) {
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 }) else { return }
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
        }
        func box(_ r: CGRect, _ corner: CGFloat, _ fill: CGColor, _ edge: CGColor? = nil) {
            let p = UIBezierPath(roundedRect: r, cornerRadius: corner).cgPath
            c.addPath(p); c.setFillColor(fill); c.fillPath()
            if let edge { c.addPath(p); c.setStrokeColor(edge); c.setLineWidth(2); c.strokePath() }
        }
        func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fill: CGColor, _ edge: CGColor, _ w: CGFloat) {
            let b = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
            c.setFillColor(fill); c.fillEllipse(in: b); c.setStrokeColor(edge); c.setLineWidth(w); c.strokeEllipse(in: b)
        }
        fall([(0, ui(0xF3EEE6)), (1, ui(0xD9D2CA))], 0, s.height)
        // the lower half hangs from the bottom of the phone, and the board spreads to fit
        let down = s.height - 844, wide = s.width / 390
        box(CGRect(x: 150 * wide, y: 46, width: 230 * wide, height: 70), 12, ui(0x79B8B4), ui(0x4A8C93))
        box(CGRect(x: 18, y: 488, width: s.width - 36, height: 322 + down), 12, ui(0x79B8B4), ui(0x4A8C93))
        c.setStrokeColor(ui(0xCFEFE8)); c.setLineWidth(2); c.setLineJoin(.round)
        for t in traces {
            let y: CGFloat = t[1] > 300 ? down : 0, p = stride(from: 0, to: 8, by: 2).map { CGPoint(x: t[$0] * wide, y: t[$0 + 1] + y) }
            c.addLines(between: p); c.strokePath()
            c.setFillColor(ui(0xF0C25A)); for e in [p[0], p[3]] { c.fillEllipse(in: CGRect(x: e.x - 3.2, y: e.y - 3.2, width: 6.4, height: 6.4)) }
        }
        disc(104 * wide, 84, 20, ui(0xA9A6B3), ui(0x4E4A5A), 3); disc(104 * wide, 84, 14, ui(0x5B5768), ui(0x5B5768), 0); disc(104 * wide, 84, 6.4, ui(0xC9C6D2), ui(0xC9C6D2), 0)
        disc(330 * wide, 712 + down, 30, ui(0xE2E3E8), ui(0x8B8D98), 2.5); disc(330 * wide, 712 + down, 24, ui(0xE2E3E8), ui(0xB3B5BF), 1.5)
        for (x, y, w, h) in [(30, 552, 64, 36), (290, 542, 70, 30), (150, 506, 90, 30)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            c.setStrokeColor(ui(0xE9E4D8)); c.setLineWidth(3)
            for i in 0..<Int(w / 11) { let at = x * wide + 6 + CGFloat(i) * 11; c.move(to: CGPoint(x: at, y: y + down - 5)); c.addLine(to: CGPoint(x: at, y: y + down + h + 5)) }
            c.strokePath(); box(CGRect(x: x * wide, y: y + down, width: w, height: h), 3, ui(0x2A2636))
        }
        for (x, y, r) in [(54, 632, 11), (82, 650, 8), (306, 612, 9), (334, 612, 9)] as [(CGFloat, CGFloat, CGFloat)] { disc(x * wide, y + down, r, ui(0xC9CED8), ui(0x6B6F7C), 2) }
        c.setFillColor(ui(0xE0A24A)); c.fill(CGRect(x: s.width / 2 - 32, y: 422 + down, width: 64, height: 110))
        for (x, y) in [(20, 448), (370, 448), (18, 822), (372, 822)] as [(CGFloat, CGFloat)] { disc(x > 200 ? s.width - (390 - x) : x, y + down, 11, ui(0xFFFFFF, 0.55), ui(0x8B8794), 1.5); disc(x > 200 ? s.width - (390 - x) : x, y + down, 6, ui(0xD5D3DA), ui(0x5E5A68), 1.5) }
        // the plastic over it all
        fall([(0, ui(0x8862DE, 0.62)), (0.7, ui(0x8862DE, 0.72)), (1, ui(0x462494, 0.64))], 0, s.height)
        fall([(0, ui(0xFFFFFF, 0.42)), (0.43, ui(0xFFFFFF, 0.1)), (1, ui(0xFFFFFF, 0))], 0, 60)
        fall([(0, ui(0x462494, 0)), (1, ui(0x462494, 0.36))], s.height - 34, s.height)
    }
    private static let traces: [[CGFloat]] = [
        [265, 645, 312, 645, 335, 668, 364, 668],
        [153, 593, 222, 593, 241, 612, 310, 612],
        [264, 750, 321, 750, 329, 742, 361, 742],
        [189, 613, 210, 613, 231, 592, 268, 592],
        [30, 656, 77, 656, 98, 635, 147, 635],
        [179, 583, 240, 583, 264, 608, 291, 608],
        [110, 614, 136, 614, 162, 588, 191, 588],
        [137, 776, 199, 776, 222, 799, 255, 799],
        [32, 769, 97, 769, 110, 756, 177, 756],
        [174, 627, 242, 627, 251, 636, 281, 636],
        [168, 783, 219, 783, 230, 771, 294, 771],
        [95, 591, 135, 591, 143, 583, 203, 583],
        [150, 705, 211, 705, 238, 678, 295, 678],
        [181, 549, 213, 549, 232, 568, 287, 568],
        [176, 523, 246, 523, 257, 535, 291, 535],
        [39, 601, 76, 601, 103, 629, 152, 629],
        [113, 777, 141, 777, 155, 763, 189, 763],
        [158, 745, 217, 745, 225, 753, 265, 753],
        [250, 566, 300, 566, 330, 536, 354, 536],
        [301, 710, 348, 710, 358, 699, 364, 699],
        [60, 676, 127, 676, 140, 689, 182, 689],
        [281, 502, 323, 502, 341, 496, 364, 496],
        [292, 524, 315, 524, 333, 542, 364, 542],
        [265, 692, 324, 692, 345, 671, 364, 671],
        [175, 786, 242, 786, 265, 763, 300, 763],
        [186, 752, 265, 752, 294, 781, 327, 781],
        [119, 737, 197, 737, 221, 761, 259, 761],
        [49, 561, 74, 561, 94, 541, 153, 541],
        [69, 635, 95, 635, 116, 656, 139, 656],
        [43, 763, 95, 763, 107, 751, 178, 751]
    ]
}

struct Plastic: View { var body: some View { ScreenPicture { Clam.plastic($0) } } }

/// The well: dark glass with a dot every 12 points, where the light is.
struct Well: View {
    var corner: CGFloat = 12
    var body: some View {
        Clam.well.overlay { Image(uiImage: Clam.dots).resizable(resizingMode: .tile).foregroundStyle(Clam.c("wellDots")) }.clipShape(RoundedRectangle(cornerRadius: corner)).accessibilityHidden(true)
    }
}

/// The screen's sides, straight up and down; what's above and below it is drawn by whoever is there.
struct ScreenSides: View {
    var paper = false
    @Environment(\.pageSides) private var sides
    var body: some View {
        ZStack { Plastic(); Clam.glass.padding(.horizontal, 9 + sides); Clam.lcd.overlay { if paper { WallpaperView() } }.padding(.horizontal, 14 + sides) }.accessibilityHidden(true)
    }
}
/// Where the screen begins or ends: round corners in its dark frame, plastic outside.
struct ScreenEnd: View {
    let top: Bool
    var body: some View {
        ZStack {
            Plastic().mask { Outside(top: top).fill(style: FillStyle(eoFill: true)) }
            Frame(top: top).fill(Clam.glass, style: FillStyle(eoFill: true))
        }
        .frame(height: 22).allowsHitTesting(false).accessibilityHidden(true)
    }
    nonisolated static func pane(_ r: CGRect, _ side: CGFloat, _ end: CGFloat, _ corner: CGFloat, top: Bool) -> Path {
        let body = CGRect(x: r.minX + side, y: top ? r.minY + end : r.minY - 40, width: r.width - side * 2, height: r.height + 40 - end)
        return Path(roundedRect: body, cornerRadii: top ? RectangleCornerRadii(topLeading: corner, topTrailing: corner) : RectangleCornerRadii(bottomLeading: corner, bottomTrailing: corner), style: .continuous)
    }
    private struct Outside: Shape { let top: Bool; func path(in r: CGRect) -> Path { var p = Path(CGRect(x: r.minX, y: top ? r.minY : r.minY - 40, width: r.width, height: r.height + 40)); p.addPath(ScreenEnd.pane(r, 9, 0, 20, top: top)); return p } }
    private struct Frame: Shape { let top: Bool; func path(in r: CGRect) -> Path { var p = ScreenEnd.pane(r, 9, 0, 20, top: top); p.addPath(ScreenEnd.pane(r, 14, 5, 15, top: top)); return p } }
}

struct Hinge: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Clam.deep.opacity(0.75), location: 0), .init(color: Clam.thin.opacity(0.95), location: 0.28), .init(color: Color(hex6: 0x8862DE).opacity(0.88), location: 0.55), .init(color: Clam.deep.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .leading) { knuckle.padding(.leading, 68) }.overlay(alignment: .trailing) { knuckle.padding(.trailing, 68) }
            .frame(height: 18).background { Clam.deep.opacity(0.35).offset(y: 3) }.accessibilityHidden(true)
    }
    private var knuckle: some View {
        HStack(spacing: 10) { ForEach(0..<2, id: \.self) { _ in HStack(spacing: 0) { Clam.deep.opacity(0.75).frame(width: 1.5); Clam.thin.opacity(0.7).frame(width: 1.5) } } }
    }
}

// MARK: Keys

/// Pearl: soft tints that never change with the light.
struct Pearl<S: InsettableShape>: View {
    let shape: S
    var down = false, chosen = false
    var body: some View {
        ZStack {
            shape.fill(Clam.deep.opacity(0.42)).offset(y: down ? 0 : 2.5)
            if chosen { shape.fill(Clam.lcd); shape.strokeBorder(Clam.ink, lineWidth: 3) }
            else {
                shape.fill(Color(hex6: down ? 0xE2DAEA : 0xF1ECF4))
                if !down {
                    shape.fill(EllipticalGradient(colors: [Color(hex6: 0xC8ECF0).opacity(0.7), .clear], center: .bottomLeading, endRadiusFraction: 0.75))
                    shape.fill(EllipticalGradient(colors: [Color(hex6: 0xFFD6E2).opacity(0.7), .clear], center: .bottomTrailing, endRadiusFraction: 0.75))
                    shape.fill(EllipticalGradient(colors: [.white, .white.opacity(0)], center: UnitPoint(x: 0.22, y: 0), endRadiusFraction: 0.9))
                }
            }
            shape.strokeBorder(Clam.deep.opacity(0.62), lineWidth: chosen ? 0 : 1)
        }
        .accessibilityHidden(true)
    }
}
/// A clear cap over a light: its label glows, and the main one glows in the light's own color.
struct LitKey: View {
    var go = false, down = false, off = false
    var corner: CGFloat = 15
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            shape.fill(Clam.deep.opacity(0.42)).offset(y: down ? 0 : 2.5)
            shape.fill(off ? Color(hex6: 0xB7A2EA) : go ? Skins.tokens.action : Clam.lcd)
            shape.strokeBorder((go ? Color.white : Clam.thin).opacity(off ? 0.34 : go ? 0.62 : 0.95), lineWidth: 5)
            shape.inset(by: 4).strokeBorder(Clam.deep.opacity(0.26), lineWidth: 1)
            shape.strokeBorder(Clam.deep.opacity(0.75), lineWidth: 1)
            if down { shape.fill(Clam.deep.opacity(0.14)) }
        }
        .accessibilityHidden(true)
    }
}
/// An icon in its daylight drawing, for pearl and plastic.
struct PearlIcon: View {
    let name: String, side: CGFloat
    var body: some View {
        if let i = Clam.kit.icon(name, dark: false) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: side, height: side).accessibilityHidden(true) }
        else { Image(systemName: IconNames.find(name).symbol).font(.system(size: side * 0.8)).foregroundStyle(Clam.print).accessibilityHidden(true) }
    }
}

struct FlipButton: View {
    let b: ButtonLook
    var body: some View {
        let t = Skins.tokens, small = b.kind == .small, full = b.kind == .main || b.kind == .danger
        if let yes = b.answer { answer(yes) }
        else if b.kind == .text {
            b.label.type(.body.weight(.bold)).underline(true).foregroundStyle(b.enabled ? b.destructive ? t.warnText : t.accentText : Clam.soft).opacity(b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        } else {
            let shape = RoundedRectangle(cornerRadius: small ? 10 : 13, style: .continuous), fill: Color = b.kind == .main ? t.action : b.kind == .danger ? t.danger! : Clam.paper
            b.label.type(small ? .subheadline.weight(.bold) : .body.weight(.bold)).multilineTextAlignment(.center).lineLimit(small ? 1 : nil).minimumScaleFactor(small ? 0.8 : 1)
                .foregroundStyle(!b.enabled ? AnyShapeStyle(Clam.soft) : b.pressed ? AnyShapeStyle(Clam.lcd) : full ? AnyShapeStyle(ReadableOn(fill: fill, ink: b.kind == .main ? t.actionInk : t.dangerInk)) : AnyShapeStyle(Clam.ink))
                .padding(.horizontal, small ? 12 : 16).padding(.vertical, small ? 6 : 10).frame(maxWidth: b.wide ? .infinity : nil, minHeight: small ? 36 : 48)
                .background(!b.enabled ? Clam.lcd : b.pressed ? Clam.ink : fill, in: shape).overlay(shape.strokeBorder(b.enabled ? Clam.ink : Clam.rule, lineWidth: 1.5)).contentShape(Rectangle().inset(by: small ? -4 : 0))
        }
    }
    /// Deny and Approve are the two big keys under the screen.
    private func answer(_ yes: Bool) -> some View {
        HStack(spacing: 9) { if b.enabled { Icon(yes ? "check" : "close").type(.headline) }; b.label.type(.title3) }
            .foregroundStyle(!b.enabled ? AnyShapeStyle(Clam.soft) : yes ? AnyShapeStyle(ReadableOn(fill: Skins.tokens.action, ink: Skins.tokens.actionInk)) : AnyShapeStyle(Clam.ink)).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 74).background { LitKey(go: yes, down: b.pressed, off: !b.enabled, corner: 22) }.contentShape(Rectangle())
    }
}

/// One outline, a flat fill in the reading's own color, and a tick where Triage speaks up.
struct FlipBar: View {
    let m: Meter
    var fill = Clam.aqua
    var body: some View {
        let c = m.tone == .warn ? Clam.melon : m.tone == .busy ? Clam.peach : fill
        Canvas { g, s in
            let r = CGRect(x: 0.75, y: 3.75, width: s.width - 1.5, height: 12.5), shape = Path(roundedRect: r, cornerRadius: 6.25), w = r.width * min(max(m.fraction, 0), 1)
            g.fill(shape, with: .color(Clam.paper))
            g.drawLayer { l in
                l.clip(to: shape); l.fill(Path(CGRect(x: 0, y: 0, width: r.minX + w, height: s.height)), with: .color(c))
                if w > 3 && w < r.width - 3 { l.fill(Path(CGRect(x: r.minX + w - 0.75, y: 0, width: 1.5, height: s.height)), with: .color(Clam.ink)) }
            }
            g.stroke(shape, with: .color(Clam.ink), lineWidth: 1.5)
            if let k = m.mark { g.fill(Path(CGRect(x: r.minX + r.width * min(max(k, 0), 1) - 0.75, y: 0, width: 1.5, height: s.height)), with: .color(Clam.ink)) }
        }
        .frame(height: 20).accessibilityHidden(true)
    }
}

struct Dots: View {
    var body: some View {
        Canvas { g, s in g.stroke(Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: s.width, y: 1)) }, with: .color(Clam.rule), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 4])) }
            .frame(height: 2).accessibilityHidden(true)
    }
}

/// A group's name with its little colored square.
struct FlipHeading: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        let known: [String: Color] = ["Pinned": Clam.leaf, "Make room": Clam.peach, "Speed up": Clam.lemon, "Files and PDFs": Clam.lilac, "This computer": Clam.aqua]
        let all = [Clam.leaf, Clam.peach, Clam.lemon, Clam.lilac, Clam.aqua], n = text.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        HStack(spacing: 8) { FlipCap(color: known[text] ?? all[n % 5]); Text(text).type(.headline).foregroundStyle(Clam.ink) }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}
struct FlipCap: View {
    let color: Color
    var body: some View { RoundedRectangle(cornerRadius: 4).fill(color).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Clam.ink, lineWidth: 1.5)).frame(width: 13, height: 13).accessibilityHidden(true) }
}

/// Picture, name, bar, value, arrow.
struct FlipLevel: View {
    let title: String, icon: String, value: String, meter: Meter
    var fill = Clam.aqua, who = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { Icon(icon).type(.title3).frame(width: 25); name.frame(width: 70, alignment: .leading); FlipBar(m: meter, fill: fill).frame(minWidth: 44); amount; arrow }
                VStack(alignment: .leading, spacing: 4) { HStack(spacing: 10) { Icon(icon).type(.title3).frame(width: 25); name; Spacer(minLength: 4); amount; arrow }; FlipBar(m: meter, fill: fill) }
                VStack(alignment: .leading, spacing: 4) { name; amount; FlipBar(m: meter, fill: fill) }
            }
            if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(Clam.soft).multilineTextAlignment(.leading) }
        }
        .foregroundStyle(Clam.ink).padding(.vertical, 6).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityValue([value, who, meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
    }
    private var name: some View { Text(title).type(.body.weight(.bold)).lineLimit(1).fixedSize() }
    private var amount: some View { Text(value).type(.body).lineLimit(1).fixedSize() }
    private var arrow: some View { Icon("forward").type(.caption2) }
}

/// Red, with a white ring, on the plastic.
struct FlipBadge: View {
    let n: Int
    var body: some View {
        Text(n > 9 ? "9+" : "\(n)").font(Clam.font(12, .heavy)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
            .background(Color(hex6: 0xB3261E), in: Capsule()).overlay(Capsule().strokeBorder(.white, lineWidth: 1.5).padding(-1))
    }
}
