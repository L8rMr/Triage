import SwiftUI

@MainActor enum Paper {
    static let kit = Kit.of("daybook")
    static func c(_ k: String) -> Color { kit.color(k) ?? .gray }
    static let paper = c("bg"), slip = c("surface"), ink = c("ink"), soft = c("dim"), rule = c("line"), edge = c("edge"), yours = c("yours"), need = c("accent"), pulse = c("pulse")
    static let hi = c("selection"), hover = c("highlightHover"), cover = c("cover"), onCover = c("onCover"), under = c("under"), shade = c("shadow")

    /// The dots, every 20 points: one small picture, repeated, in whatever color the page's dots are.
    static let dot: UIImage = tile(20) { c in c.setFillColor(UIColor.black.cgColor); c.fillEllipse(in: CGRect(x: 14, y: 19, width: 2, height: 1)); c.fillEllipse(in: CGRect(x: 14.05, y: 9.05, width: 1.9, height: 1.9)) }
        .withRenderingMode(.alwaysTemplate)
    /// Cover cloth: light threads across, dark ones down.
    static let cloth: UIImage = tile(6) { c in
        c.setFillColor(UIColor.white.withAlphaComponent(0.05).cgColor); for y in [0, 2, 4] { c.fill(CGRect(x: 0, y: y, width: 6, height: 1)) }
        c.setFillColor(UIColor.black.withAlphaComponent(0.09).cgColor); for x in [0, 3] { c.fill(CGRect(x: x, y: 0, width: 1, height: 6)) }
    }
    private static func tile(_ n: CGFloat, _ draw: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: n, height: n), format: f).image { draw($0.cgContext) }
    }
    static func serif(_ size: CGFloat, _ w: UIFont.Weight = .regular) -> Font { Font((Kit.font("Newsreader", size, w) ?? .systemFont(ofSize: size, weight: w)) as CTFont) }
    static func round(_ size: CGFloat, _ w: UIFont.Weight = .medium) -> Font { Font((Kit.font("Zen Maru Gothic", size, w) ?? .systemFont(ofSize: size, weight: w)) as CTFont) }
}

struct DottedPaper: View {
    var body: some View { Paper.paper.overlay { Image(uiImage: Paper.dot).resizable(resizingMode: .tile).foregroundStyle(Paper.c("dot")) }.accessibilityHidden(true) }
}
struct Cloth: View {
    var body: some View { Paper.cover.overlay { Image(uiImage: Paper.cloth).resizable(resizingMode: .tile) }.accessibilityHidden(true) }
}

/// The foot of the page: round corners, and the edges of the pages underneath, over the cloth.
struct PageFoot: View {
    var body: some View {
        Canvas { g, s in
            func page(_ d: CGFloat) -> Path { Path(roundedRect: CGRect(x: 0, y: -60, width: s.width, height: s.height - 4 + d + 60), cornerRadii: RectangleCornerRadii(bottomLeading: 16, bottomTrailing: 16), style: .continuous) }
            func between(_ a: Path, _ b: Path, _ c: Color) { var p = a; p.addPath(b); g.fill(p, with: .color(c), style: FillStyle(eoFill: true)) }
            between(Path(CGRect(x: 0, y: -60, width: s.width, height: s.height + 60)), page(4), Paper.cover)
            between(page(4), page(3), Paper.under); between(page(3), page(2), Paper.edge); between(page(2), page(0), Paper.under)
        }
        .frame(height: 28).allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Tape

struct TapeShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(), n = 8
        n = max(4, Int(r.height / 3) / 2 * 2)
        let step = r.height / CGFloat(n)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        for i in 1...n { p.addLine(to: CGPoint(x: r.minX + (i % 2 == 1 ? 3 : 0), y: r.minY + step * CGFloat(i))) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        for i in 1...n { p.addLine(to: CGPoint(x: r.maxX - (i % 2 == 1 ? 3 : 0), y: r.maxY - step * CGFloat(i))) }
        p.closeSubpath()
        return p
    }
}
/// A strip of washi. Each name keeps its own color and pattern.
struct Tape: View {
    enum Pattern: CaseIterable { case plain, dots, grid, stripe }
    let color: Color, pattern: Pattern, tilt: Double
    init(_ color: String, _ pattern: Pattern, tilt: Double = -0.6) { self.color = Paper.c(color); self.pattern = pattern; self.tilt = tilt }
    init(for name: String) {
        let known: [String: (String, Pattern)] = [
            "Pinned": ("tapeHome", .plain), "Make room": ("tapeSpace", .dots), "Speed up": ("tapeApps", .grid), "Files and PDFs": ("tapeFiles", .stripe), "This computer": ("tapeTools", .stripe),
            "At a glance": ("tapeSpace", .dots), "Last 24 hours": ("tapeTools", .grid), "What Triage can see in it": ("tapeHome", .stripe), "What's driving it": ("tapeHeart", .stripe), "Needs you": ("tapeHome", .stripe),
        ]
        if let k = known[name] { self.init(k.0, k.1, tilt: 0.5); return }
        let colors = ["tapeHome", "tapeApps", "tapeFiles", "tapeSpace", "tapeTools", "tapePinned"], n = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        self.init(colors[n % colors.count], Pattern.allCases[n / 7 % 4], tilt: n % 2 == 0 ? -0.6 : 0.5)
    }
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark, light = Color.white.opacity(dark ? 0.07 : pattern == .dots ? 0.55 : pattern == .grid ? 0.42 : 0.34)
        Canvas { g, s in
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(color.opacity(0.93)))
            switch pattern {
            case .plain: g.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: [.white.opacity(dark ? 0.04 : 0.2), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height)))
            case .dots:
                var p = Path(), y: CGFloat = 5
                while y < s.height + 2 { var x: CGFloat = 5; while x < s.width { p.addEllipse(in: CGRect(x: x - 1.6, y: y - 1.6, width: 3.2, height: 3.2)); x += 10 }; y += 10 }
                g.fill(p, with: .color(light))
            case .grid:
                var p = Path(), x: CGFloat = 0.5, y: CGFloat = 0.5
                while x < s.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height)); x += 8 }
                while y < s.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y)); y += 8 }
                g.stroke(p, with: .color(light), lineWidth: 1)
            case .stripe:
                var p = Path(), x: CGFloat = -s.height
                while x < s.width + 10 { p.move(to: CGPoint(x: x, y: s.height)); p.addLine(to: CGPoint(x: x + s.height * 0.47, y: 0)); x += 10 }
                g.stroke(p, with: .color(light), lineWidth: 3.3)
            }
        }
        .clipShape(TapeShape()).rotationEffect(.degrees(tilt)).accessibilityHidden(true)
    }
}
struct Taped: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).type(.footnote.weight(.bold)).foregroundStyle(Paper.ink).padding(.leading, 14).padding(.trailing, 16).padding(.vertical, 2).frame(minHeight: 24)
            .background { Tape(for: text) }.accessibilityAddTraits(.isHeader)
    }
}

// MARK: Levels, ticks, and buttons

/// A row of circles colored in, one for each twelve points across, the last one part filled.
struct Circles: View {
    let m: Meter
    var body: some View {
        let on = m.tone == .warn || m.tone == .busy ? Paper.need : Paper.pulse
        Canvas { g, s in
            let n = max(5, Int(s.width / 12)), step = s.width / CGFloat(n), full = min(max(m.fraction, 0), 1) * Double(n), y = s.height / 2
            for i in 0..<n {
                let r = CGRect(x: step * (CGFloat(i) + 0.5) - 4.2, y: y - 4.2, width: 8.4, height: 8.4), part = min(max(full - Double(i), 0), 1), dot = Path(ellipseIn: r)
                if part > 0 { g.drawLayer { l in l.clip(to: Path(CGRect(x: r.minX, y: r.minY, width: r.width * part, height: r.height))); l.fill(dot, with: .color(on)) } }
                g.stroke(dot, with: .color(part >= 1 ? on : Paper.edge), lineWidth: 1)
            }
            // where Triage speaks up: a pen mark under the circle
            if let k = m.mark { let x = s.width * min(max(k, 0), 1); g.stroke(Path { $0.move(to: CGPoint(x: x, y: s.height - 1)); $0.addLine(to: CGPoint(x: x, y: 0)) }, with: .color(Paper.soft), lineWidth: 1.2) }
        }
        .frame(height: 14).accessibilityHidden(true)
    }
}
/// One stroke of a pen that runs past the corner.
struct PenTick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.2, y: r.minY + r.height * 0.48))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.width * 0.42, y: r.minY + r.height * 0.76), control: CGPoint(x: r.minX + r.width * 0.34, y: r.minY + r.height * 0.6))
        p.addQuadCurve(to: CGPoint(x: r.maxX + r.width * 0.12, y: r.minY - r.height * 0.14), control: CGPoint(x: r.minX + r.width * 0.66, y: r.minY + r.height * 0.2))
        return p
    }
}

struct PaperButton: View {
    let b: ButtonLook
    var body: some View {
        let t = Skins.tokens, small = b.kind == .small, full = b.kind == .main || b.kind == .danger
        let shape = RoundedRectangle(cornerRadius: small ? 8 : 10, style: .continuous), fill: Color = b.kind == .main ? t.action : b.kind == .danger ? t.danger! : b.pressed ? Paper.hover : Paper.slip
        if b.kind == .text {
            b.label.type(.subheadline.weight(.bold)).foregroundStyle(!b.enabled ? Paper.soft : b.destructive ? t.warnText : t.accentText).opacity(b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        } else {
            b.label.type(small ? .footnote.weight(.bold) : .body.weight(.bold)).multilineTextAlignment(.center).lineLimit(small ? 1 : nil).minimumScaleFactor(small ? 0.8 : 1)
                .foregroundStyle(!b.enabled ? AnyShapeStyle(Paper.soft) : full ? AnyShapeStyle(ReadableOn(fill: fill, ink: b.kind == .main ? t.actionInk : t.dangerInk)) : AnyShapeStyle(b.destructive ? t.warnText : Paper.ink))
                .padding(.horizontal, small ? 14 : 18).padding(.vertical, small ? 6 : 10).frame(maxWidth: b.wide ? .infinity : nil, minHeight: small ? 36 : 48)
                .background { if b.enabled { shape.fill(Paper.shade.opacity(b.pressed ? 0 : 0.22)).offset(y: 1); shape.fill(fill); if full && b.pressed { shape.fill(.black.opacity(0.12)) } } }
                .overlay { if !b.enabled { shape.strokeBorder(Paper.edge, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])) } else if !full { shape.strokeBorder(Paper.edge, lineWidth: 1.2) } }
                .offset(y: b.pressed ? 1 : 0).contentShape(Rectangle().inset(by: small ? -4 : 0))
        }
    }
}

struct PaperRound: View {
    let a: RoundLook
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 56
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let side = min(size, 78)
        VStack(spacing: 6) {
            Icon(a.icon, on: a.on).font(.system(size: side * 0.42)).frame(width: side, height: side)
                .background { Circle().fill(Paper.shade.opacity(0.18)).offset(y: 1.5); Circle().fill(a.on ? Paper.hi : Paper.slip) }.overlay(Circle().strokeBorder(Paper.edge, lineWidth: 1.2))
            Text(a.title).type(.subheadline).multilineTextAlignment(.center).lineLimit(2).foregroundStyle(Paper.ink)
        }
        .opacity(enabled ? 1 : 0.45).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// A paper sticker with its white edge.
struct Sticker: View {
    let name: String, width: CGFloat
    var tilt = 0.0
    var body: some View {
        if let i = Paper.kit.art("sticker-\(name)") {
            Image(uiImage: i).resizable().scaledToFit().frame(width: width).rotationEffect(.degrees(tilt)).shadow(color: Paper.shade.opacity(0.3), radius: 1, y: 1).accessibilityHidden(true)
        }
    }
}
/// Pressed flowers standing at the foot of a page.
struct Pressed: View {
    let names: [String]
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(names, id: \.self) { n in
                if let i = Paper.kit.art(n), let f = (Paper.kit.more["flowers"] as? [String: [String: [Double]]])?[n]?["size"], f.count == 2 {
                    Image(uiImage: i).resizable().frame(width: CGFloat(f[0]), height: CGFloat(f[1]))
                }
            }
        }
        .frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}

/// Name, value, the arrow, and a row of circles.
struct PaperLevel: View {
    let title: String, value: String, meter: Meter
    var who = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { Text(title).type(.body).layoutPriority(1); Spacer(minLength: 6); Text(value).type(.subheadline).foregroundStyle(Paper.soft); Icon("forward").type(.footnote) }.lineLimit(1)
                VStack(alignment: .leading, spacing: 0) { Text(title).type(.body); Text(value).type(.subheadline).foregroundStyle(Paper.soft) }
            }
            Circles(m: meter)
            if !who.isEmpty { Text(who).type(.footnote).foregroundStyle(Paper.soft).multilineTextAlignment(.leading) }
        }
        .foregroundStyle(Paper.ink).padding(.top, 9).padding(.bottom, 10).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Paper.rule.frame(height: 1) }.contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(title)
        .accessibilityValue([value, who, meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
    }
}
