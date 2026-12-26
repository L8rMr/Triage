import SwiftUI
import AppKit

/// Flip's plastic, pearl, and screen. Shine belongs to the plastic; the screen is flat.
enum Clam {
    static let kit = Kit.of("flip")

    /// One faceplate: the plastic, its screen by day and in low light, and the light under the keys.
    final class Plate {
        let name: String
        let tint: NSColor, thin: Color, deep: Color, print: Color, board: NSColor
        let lcd: Color, paper: Color, band: Color, pick: Color, rule: Color, mark: Color, ink: Color, soft: Color, well: Color, wellDots: Color
        let calm: Color, busy: Color, hard: Color, key: Color, keyInk: Color
        let palette: Palette, sharp: Palette

        init(_ name: String) {
            self.name = name
            func n(_ k: String) -> NSColor { Clam.kit.text("more", "faceplates", name, k).flatMap { NSColor(kit: $0) } ?? .gray }
            func mix(_ a: NSColor, _ b: NSColor, _ part: CGFloat) -> NSColor { a.blended(withFraction: part, of: b) ?? a }
            func only(_ k: String) -> Color { Color(nsColor: n(k)) }
            tint = n("tint"); thin = only("thinEdge"); deep = only("deepEdge"); print = only("onPlastic"); board = n("board")
            // Grape's low light was drawn; the others take the same steps up from their own well
            let grape = name == "Grape", w = n("well"), t = n("tint").withAlphaComponent(1)
            func low(_ drawn: String, _ step: NSColor) -> NSColor { grape ? NSColor(kit: drawn) ?? step : step }
            lcd = .modes(n("bg"), low("#24164E", mix(w, t, 0.10))); band = .modes(n("titleBar"), low("#33226A", mix(w, t, 0.24))); pick = .modes(n("selection"), low("#4A3590", mix(w, t, 0.42)))
            rule = .modes(n("line"), low("#54419A", mix(w, t, 0.50))); mark = .modes(n("mark"), low("#9C84E0", mix(n("mark"), .white, 0.3))); ink = .modes(n("ink"), low("#F3EEFF", n("bg"))); soft = .modes(n("dim"), low("#C6B8EE", n("line")))
            paper = .modes(.white, low("#1A0F3C", mix(w, .black, 0.12))); well = .modes(w, low("#140A30", mix(w, .black, 0.25))); wellDots = only("wellDots")
            calm = only("calm"); busy = only("busy"); hard = only("hard"); key = only("accent"); keyInk = only("onPlastic")

            var p = Palette(Clam.kit)
            p.bg = lcd; p.side = band; p.raised = paper; p.ink = ink; p.ink2 = soft; p.ink3 = soft; p.rule = rule; p.ruleRaised = rule; p.edge = ink; p.track = rule; p.trackRaised = rule
            p.hover = band; p.pick = pick; p.pickInk = ink; p.accent = .modes(mix(n("mark"), n("ink"), 0.35), n("accent")); p.onAccent = .modes(.white, n("onPlastic"));      // the key's own color is too light to read as words
             p.field = paper; p.button = paper; p.buttonInk = ink; p.windowEdge = ink; p.shadow = .black.opacity(0.35)
            p.good = Color(light: "#1F7A5A", dark: "#7FF5DC"); p.heat = Color(light: "#9A4D0C", dark: "#FFE27A"); p.strain = Color(light: "#B3261E", dark: "#FFAE78"); p.onStrain = Color(light: "#FFFFFF", dark: "#22134A")
            p.shade = .clear        // the question dims the screen by itself, and leaves the plastic alone
            p.series = [mark, Color(light: "#2F9AA8", dark: "#8FE3E8"), Color(light: "#D97B3E", dark: "#FFC49C"), Color(light: "#4F9E45", dark: "#A8E39A"), Color(light: "#D9605A", dark: "#FF9A94")]
            palette = p
            p.ink2 = p.ink; p.ink3 = p.ink; p.rule = p.ink; p.ruleRaised = p.ink
            sharp = p
        }
    }
    static let names = ["Grape", "Sea Glass", "Peach Ice", "Clear"]
    private static var made: [String: Plate] = [:]
    static func plate(_ name: String) -> Plate { if let p = made[name] { return p }; let p = Plate(name); made[name] = p; return p }
    static var chosen: String {
        get { let n = UserDefaults.standard.string(forKey: "flip.plate") ?? "Grape"; return names.contains(n) ? n : "Grape" }
        set { UserDefaults.standard.set(newValue, forKey: "flip.plate"); ThemeStore.shared.looks += 1 }
    }
    static var now: Plate { plate(chosen) }
    static var parts: Bool { UserDefaults.standard.object(forKey: "extra.flip.parts") as? Bool ?? true }

    static let glass = Color(kit: "#150C2C"), onWellDim = Color(kit: "#C9B9F2"), badge = Color(kit: "#B3261E")
    static let needs = Color(light: "#FFF3C4", dark: "#4A3B1C"), trouble = Color(light: "#FFE1DC", dark: "#5A2A2A")
    static func fill(_ name: String) -> Color {
        switch name {
        case "memory", "lilac": return Color(light: "#CDBBFF", dark: "#8F78D8")
        case "heat", "peach": return Color(light: "#FFC49C", dark: "#D98A57")
        case "storage", "lemon": return Color(light: "#FFE27A", dark: "#C9A132")
        case "battery", "leaf": return Color(light: "#A8E39A", dark: "#5FA656")
        case "melon": return Color(light: "#FF9A94", dark: "#D9605A")
        default: return Color(light: "#8FE3E8", dark: "#3E9FAB")
        }
    }

    static func font(_ size: CGFloat, _ weight: Int = 5) -> Font { KitFont.font(weight >= 8 ? "MPLUSRounded1c-ExtraBold" : weight >= 7 ? "MPLUSRounded1c-Bold" : "MPLUSRounded1c-Medium", size * Face.scale) }

    static let dots: NSImage = {
        let i = NSImage(size: NSSize(width: 12, height: 12), flipped: true) { _ in NSColor.black.setFill(); NSBezierPath(ovalIn: NSRect(x: 5, y: 5, width: 1.8, height: 1.8)).fill(); return true }
        i.isTemplate = true
        return i
    }()

    /// The deck's height, and the room around the screen.
    static func deck(_ h: CGFloat) -> CGFloat { h < 660 ? 84 : 104 }
    static func screen(_ s: CGSize) -> EdgeInsets { EdgeInsets(top: 56, leading: 166, bottom: deck(s.height) + 26, trailing: 16) }
}
extension Color {
    init(light: String, dark: String) { self = .modes(NSColor(kit: light) ?? .gray, NSColor(kit: dark) ?? .gray) }
}

// MARK: - The plastic, with the parts softly showing through it

/// One picture for each size, kept: half the points, so everything inside is a little out of focus, as it is behind real plastic.
enum FlipPlastic {
    private static var kept: (key: String, image: NSImage)?
    static func image(_ size: CGSize) -> NSImage? {
        // whole tens: dragging the window's edge doesn't draw a new one for every point
        let w = max(200, (size.width / 20).rounded(.up) * 20), h = max(200, (size.height / 20).rounded(.up) * 20)
        let plate = Clam.now, key = "\(Int(w))x\(Int(h)) \(plate.name) \(Clam.parts)"
        if let k = kept, k.key == key { return k.image }
        let z: CGFloat = 0.75
        guard let c = CGContext(data: nil, width: Int(w * z), height: Int(h * z), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.translateBy(x: 0, y: h * z); c.scaleBy(x: z, y: -z)
        draw(c, w, h, plate)
        guard let made = c.makeImage() else { return nil }
        let i = NSImage(cgImage: made, size: NSSize(width: w, height: h))
        kept = (key, i)
        return i
    }

    private static func hex(_ v: String, _ a: CGFloat = 1) -> CGColor { (NSColor(kit: v) ?? .gray).withAlphaComponent(a).cgColor }
    private static func fall(_ c: CGContext, _ stops: [(CGFloat, CGColor)], _ from: CGFloat, _ to: CGFloat, _ w: CGFloat) {
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 }) else { return }
        c.saveGState(); c.clip(to: CGRect(x: 0, y: from, width: w, height: to - from))
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
        c.restoreGState()
    }
    private static func disc(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fill: CGColor?, _ edge: CGColor? = nil, _ line: CGFloat = 0) {
        let b = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
        if let fill { c.setFillColor(fill); c.fillEllipse(in: b) }
        if let edge { c.setStrokeColor(edge); c.setLineWidth(line); c.strokeEllipse(in: b) }
    }
    private static func box(_ c: CGContext, _ r: CGRect, _ corner: CGFloat, _ fill: CGColor, _ edge: CGColor? = nil) {
        let p = CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner, transform: nil)
        c.addPath(p); c.setFillColor(fill); c.fillPath()
        if let edge { c.addPath(p); c.setStrokeColor(edge); c.setLineWidth(2); c.strokePath() }
    }
    private static func chip(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ legs: Int = 6) {
        c.setStrokeColor(hex("#E9E4D8")); c.setLineWidth(3)
        for i in 0..<legs { let p = x + (CGFloat(i) + 0.7) * w / (CGFloat(legs) + 0.4); c.move(to: CGPoint(x: p, y: y - 5)); c.addLine(to: CGPoint(x: p, y: y + h + 5)) }
        c.strokePath()
        box(c, CGRect(x: x, y: y, width: w, height: h), 3, hex("#2A2636"))
    }
    private static func coin(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { disc(c, x, y, r, hex("#E2E3E8"), hex("#8B8D98"), 2.5); disc(c, x, y, r - 6, nil, hex("#B3B5BF"), 1.5) }
    private static func screw(_ c: CGContext, _ x: CGFloat, _ y: CGFloat) { disc(c, x, y, 11, hex("#FFFFFF", 0.55), hex("#8B8794"), 1.5); disc(c, x, y, 6, hex("#D5D3DA"), hex("#5E5A68"), 1.5) }
    /// Green board, tracks that turn at 45 degrees, and gold ends: always the same ones in the same place.
    private static func board(_ c: CGContext, _ r: CGRect, _ seed: Int, _ color: NSColor) {
        guard r.width > 40, r.height > 24 else { return }
        box(c, r, 12, color.cgColor, (color.blended(withFraction: 0.3, of: .black) ?? color).cgColor)
        var s = seed * 7919
        func roll() -> CGFloat { s = s * 48271 % 2147483647; return CGFloat(s) / 2147483647 }
        func x(_ v: CGFloat) -> CGFloat { min(max(v, r.minX + 8), r.maxX - 8) }
        func y(_ v: CGFloat) -> CGFloat { min(max(v, r.minY + 8), r.maxY - 8) }
        let trace = (color.blended(withFraction: 0.66, of: .white) ?? color).cgColor
        for _ in 0..<Int(r.width * r.height / 2600) {
            let a = r.minX + 12 + roll() * (r.width - 24), b = r.minY + 10 + roll() * (r.height - 20), l = 20 + roll() * 60
            let d = (8 + roll() * 22) * (roll() < 0.5 ? -1 : 1), m = 14 + roll() * 60
            let p = [CGPoint(x: a, y: b), CGPoint(x: x(a + l), y: b), CGPoint(x: x(a + l + abs(d)), y: y(b + d)), CGPoint(x: x(a + l + abs(d) + m), y: y(b + d))]
            c.setStrokeColor(trace); c.setLineWidth(2); c.setLineJoin(.round); c.addLines(between: p); c.strokePath()
            disc(c, p[0].x, p[0].y, 3.2, hex("#F0C25A")); disc(c, p[3].x, p[3].y, 3.2, hex("#F0C25A"))
        }
    }

    private static func draw(_ c: CGContext, _ w: CGFloat, _ h: CGFloat, _ plate: Clam.Plate) {
        let deck = Clam.deck(h), y = h - deck, strength = plate.tint.alphaComponent, tint = plate.tint.withAlphaComponent(1), deep = NSColor(plate.deep)
        fall(c, [(0, hex("#F3EEE6")), (1, hex("#D9D2CA"))], 0, h, w)
        if Clam.parts {
            board(c, CGRect(x: 330, y: 8, width: w - 560, height: 40), 3, plate.board)
            disc(c, w - 196, 28, 15, hex("#A9A6B3"), hex("#4E4A5A"), 3); disc(c, w - 196, 28, 10, hex("#5B5768")); disc(c, w - 196, 28, 5, hex("#C9C6D2"))
            board(c, CGRect(x: 14, y: h * 0.62, width: 160, height: h * 0.3), 5, plate.board)
            coin(c, 76, h * 0.6, 26); chip(c, 40, h * 0.74, 70, 26)
            c.setStrokeColor(hex("#E0A24A")); c.setLineWidth(26); c.setLineJoin(.miter); c.addLines(between: [CGPoint(x: 120, y: h * 0.7), CGPoint(x: 120, y: y + 40), CGPoint(x: 240, y: y + 40)]); c.strokePath()
            board(c, CGRect(x: 200, y: y - 4, width: w - 330, height: deck - 8), 9, plate.board)
            chip(c, 300, y + 14, 96, 34, 8); chip(c, 560, y + 30, 60, 40, 5); chip(c, w - 370, y + 12, 80, 30, 7)
            for (px, dy, r) in [(440, 20, 8), (466, 20, 8), (680, 24, 10), (712, 70, 8), (w - 150, 20, 9)] as [(CGFloat, CGFloat, CGFloat)] { disc(c, px, y + dy, r, hex("#C9CED8"), hex("#6B6F7C"), 2) }
            coin(c, 108, y + deck / 2, deck * 0.33)
            for (px, py) in [(28, 60), (w - 24, 60), (34, h - 34), (w - 34, h - 34)] as [(CGFloat, CGFloat)] { screw(c, px, py) }
        } else {
            c.setFillColor((NSColor.white.blended(withFraction: 0.4, of: tint) ?? tint).cgColor); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        fall(c, [(0, tint.withAlphaComponent(strength).cgColor), (0.7, tint.withAlphaComponent(min(1, strength + 0.1)).cgColor), (1, deep.withAlphaComponent(min(1, strength + 0.02)).cgColor)], 0, h, w)
        fall(c, [(0, hex("#FFFFFF", 0.42)), (0.43, hex("#FFFFFF", 0.1)), (1, hex("#FFFFFF", 0))], 0, 60, w)
        fall(c, [(0, deep.withAlphaComponent(0).cgColor), (1, deep.withAlphaComponent(0.4).cgColor)], h - 40, h, w)
    }
}

/// The whole window's shape, with the light caught in its lip.
struct FlipCase: View {
    let square: Bool
    var body: some View {
        let p = Clam.now, a: CGFloat = square ? 0 : 38, b: CGFloat = square ? 0 : 46
        func ring(_ d: CGFloat) -> UnevenRoundedRectangle { UnevenRoundedRectangle(topLeadingRadius: max(0, a - d), bottomLeadingRadius: max(0, b - d), bottomTrailingRadius: max(0, b - d), topTrailingRadius: max(0, a - d), style: .continuous) }
        return GeometryReader { g in
            ZStack {
                if let i = FlipPlastic.image(g.size) { Image(nsImage: i).resizable().interpolation(.high).frame(width: g.size.width, height: g.size.height).clipShape(ring(0)) }
                ring(3).strokeBorder(p.deep.opacity(0.2), lineWidth: 5).padding(3); ring(8).strokeBorder(p.thin.opacity(0.34), lineWidth: 1).padding(8)
                ring(1.5).strokeBorder(p.thin.opacity(0.72), lineWidth: 1.5).padding(1.5); ring(0).strokeBorder(p.deep.opacity(0.9), lineWidth: 1.5)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Lets the desktop show around the plastic while this theme is on, and puts the window back as it was after.
struct FlipWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
    static func dismantleNSView(_ v: V, coordinator: ()) { v.giveBack() }
    final class V: NSView {
        private weak var mine: NSWindow?
        /// A change of size or color makes the next one before this one goes, so what the window was is kept once, by the first of them.
        private static var was: [ObjectIdentifier: (count: Int, opaque: Bool, color: NSColor?)] = [:]
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let w = window, mine !== w else { return }
            giveBack()
            mine = w
            let id = ObjectIdentifier(w), old = Self.was[id]
            Self.was[id] = old.map { ($0.count + 1, $0.opaque, $0.color) } ?? (1, w.isOpaque, w.backgroundColor)
            w.isOpaque = false; w.backgroundColor = .clear
            DispatchQueue.main.async { [weak w] in w?.invalidateShadow() }
        }
        override func viewWillMove(toWindow new: NSWindow?) { super.viewWillMove(toWindow: new); if new == nil { giveBack() } }
        func giveBack() {
            guard let w = mine else { return }
            mine = nil
            let id = ObjectIdentifier(w)
            guard let old = Self.was[id] else { return }
            guard old.count < 2 else { Self.was[id] = (old.count - 1, old.opaque, old.color); return }
            Self.was[id] = nil
            w.isOpaque = old.opaque; w.backgroundColor = old.color ?? .windowBackgroundColor
            DispatchQueue.main.async { [weak w] in w?.invalidateShadow() }
        }
        override func layout() { super.layout(); if mine != nil { window?.invalidateShadow() } }
    }
}

struct FlipHinge: View {
    var body: some View {
        let p = Clam.now, bar = RoundedRectangle(cornerRadius: 9)
        bar.fill(LinearGradient(stops: [.init(color: p.deep.opacity(0.75), location: 0), .init(color: p.thin.opacity(0.95), location: 0.28), .init(color: Color(nsColor: p.tint).opacity(0.95), location: 0.55), .init(color: p.deep.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay { bar.strokeBorder(p.deep.opacity(0.7), lineWidth: 1) }
            .overlay(alignment: .leading) { knuckle.padding(.leading, 120) }.overlay(alignment: .trailing) { knuckle.padding(.trailing, 120) }
            .background { bar.fill(p.deep.opacity(0.3)).offset(y: 3) }.frame(height: 18).allowsHitTesting(false).accessibilityHidden(true)
    }
    private var knuckle: some View {
        HStack(spacing: 10) { ForEach(0..<2, id: \.self) { _ in HStack(spacing: 0) { Clam.now.deep.opacity(0.75).frame(width: 1.5); Clam.now.thin.opacity(0.7).frame(width: 1.5) } } }
    }
}

// MARK: - Keys

/// Pearl: soft tints that never change with the light.
struct FlipPearl<S: InsettableShape>: View {
    let shape: S
    var down = false, hover = false
    var body: some View {
        let deep = Clam.now.deep
        ZStack {
            shape.fill(deep.opacity(0.42)).offset(y: down ? 0 : 2)
            shape.fill(Color(kit: down ? "#E2DAEA" : "#F1ECF4"))
            if !down {
                shape.fill(EllipticalGradient(colors: [Color(kit: "#C8ECF0").opacity(0.7), .clear], center: .bottomLeading, endRadiusFraction: 0.75))
                shape.fill(EllipticalGradient(colors: [Color(kit: "#FFD6E2").opacity(0.7), .clear], center: .bottomTrailing, endRadiusFraction: 0.75))
                shape.fill(EllipticalGradient(colors: [.white, .white.opacity(0)], center: UnitPoint(x: 0.22, y: 0), endRadiusFraction: 0.9))
                if hover { shape.fill(Color.white.opacity(0.45)) }
            }
            shape.strokeBorder(deep.opacity(0.62), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
struct FlipPearlStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    func makeBody(configuration c: Configuration) -> some View { Face(shape: shape, c: c) }
    private struct Face: View {
        let shape: S, c: ButtonStyleConfiguration
        @State private var hover = false
        var body: some View {
            c.label.foregroundStyle(Clam.now.print).background { FlipPearl(shape: shape, down: c.isPressed, hover: hover) }.offset(y: c.isPressed ? 1 : 0).contentShape(shape).onHover { hover = $0 }
        }
    }
}
/// A clear cap over a light: its label glows, and the main one glows in the light's own color.
struct FlipLit: View {
    var go = false, down = false, hover = false, off = false
    var body: some View {
        let p = Clam.now, shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        ZStack {
            if !down && !off { RoundedRectangle(cornerRadius: 20).fill((go ? p.calm : .white).opacity(0.16)).padding(-6); RoundedRectangle(cornerRadius: 18).fill((go ? p.calm : .white).opacity(0.18)).padding(-3) }
            if !off { shape.fill(p.deep.opacity(0.4)).offset(y: down ? 0 : 2.5) }
            shape.fill(off ? Color(nsColor: p.tint).opacity(0.35) : go ? p.key : p.lcd)
            if hover && !down && !off { shape.fill(p.band.opacity(go ? 0.3 : 0.8)) }
            if down { shape.fill(p.deep.opacity(0.18)) }
            shape.strokeBorder((go ? Color.white : p.thin).opacity(off ? 0.34 : go ? 0.62 : 0.95), lineWidth: 4.5)
            shape.inset(by: 4).strokeBorder(p.deep.opacity(0.26), lineWidth: 1)
            shape.strokeBorder(p.deep.opacity(0.75), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
struct FlipLitStyle: ButtonStyle {
    var go = false
    func makeBody(configuration c: Configuration) -> some View { Face(go: go, c: c) }
    private struct Face: View {
        let go: Bool, c: ButtonStyleConfiguration
        @State private var hover = false
        @Environment(\.isEnabled) private var on
        var body: some View {
            c.label.opacity(on ? 1 : 0).foregroundStyle(go ? Clam.now.keyInk : Clam.now.ink).background { FlipLit(go: go, down: c.isPressed, hover: hover, off: !on) }.offset(y: c.isPressed ? 1 : 0).contentShape(Rectangle()).onHover { hover = $0 }
        }
    }
}
/// An icon in its daylight drawing, for pearl and plastic.
struct FlipPrinted: View {
    let name: String, size: CGFloat
    var body: some View { if let i = Clam.kit.icon(name) { Image(nsImage: i).resizable().interpolation(.high).scaledToFit().frame(width: size, height: size).accessibilityHidden(true) } }
}

struct FlipButton: View {
    let p: ButtonParts
    var body: some View {
        let c = Clam.now, shape = RoundedRectangle(cornerRadius: 10, style: .continuous), main = p.kind == .main
        if p.kind == .quiet { p.label.font(Clam.font(13, 7)).lineLimit(1).foregroundStyle(p.on ? c.ink : c.soft).underline(true, color: c.ink.opacity(p.hover ? 1 : 0.35)) }
        else {
            p.label.font(Clam.font(p.small ? 13 : 14, 7)).lineLimit(1).foregroundStyle(!p.on ? c.soft : p.pressed ? c.lcd : main ? Theme.onButton : p.kind == .danger ? c.palette.strain : c.ink)
                .padding(.horizontal, p.small ? 10 : p.large ? 18 : 14).frame(minHeight: (p.small ? 27 : p.large ? 36 : 31).d)
                .background(!p.on ? c.lcd : p.pressed ? c.ink : main ? Theme.button : p.hover ? c.band : c.paper, in: shape)
                .overlay { shape.strokeBorder(p.on ? c.ink : c.rule, lineWidth: 1.5) }
                .overlay { if p.focused { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(c.ink, lineWidth: 3).padding(-6) } }
        }
    }
}

// MARK: - On the screen

struct FlipDots: View {
    var body: some View {
        Canvas { g, s in g.stroke(Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: s.width, y: 1)) }, with: .color(Clam.now.rule), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 4])) }
            .frame(height: 2).accessibilityHidden(true)
    }
}
/// A page's name, across the top of the screen.
struct FlipTitle<T: View>: View {
    let icon: String, title: String
    @ViewBuilder let trailing: T
    var body: some View {
        HStack(spacing: 10) {
            Icon(kit: icon, "app", size: 24)
            Text(title).font(Clam.font(19, 8)).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            trailing
        }
        .foregroundStyle(Clam.now.ink).padding(.leading, 18).padding(.trailing, 14).frame(minHeight: 43.d).background(Clam.now.band)
        .overlay(alignment: .bottom) { Rectangle().fill(Clam.now.rule).frame(height: 1.5) }
    }
}
struct FlipSmall: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(Clam.font(13)).foregroundStyle(Clam.now.soft) }
}

/// One outline, a flat fill in the reading's own color, and a small mark under it where Triage speaks up.
struct FlipBar: View {
    let value: Double
    var mark: Double? = nil
    var fill = Clam.fill("aqua")
    var tall: CGFloat = 13
    var body: some View {
        let p = Clam.now
        Canvas { g, s in
            let r = CGRect(x: 0.75, y: 3, width: max(2, s.width - 1.5), height: tall - 1.5), shape = Path(roundedRect: r, cornerRadius: r.height / 2), w = r.width * CGFloat(min(max(value, 0), 1))
            g.fill(shape, with: .color(p.paper))
            g.drawLayer { l in
                l.clip(to: shape); l.fill(Path(CGRect(x: 0, y: 0, width: r.minX + w, height: s.height)), with: .color(fill))
                if w > 3 && w < r.width - 3 { l.fill(Path(CGRect(x: r.minX + w - 0.75, y: 0, width: 1.5, height: s.height)), with: .color(p.ink)) }
            }
            g.stroke(shape, with: .color(p.ink), lineWidth: 1.5)
            if let k = mark { g.fill(Path(CGRect(x: r.minX + r.width * CGFloat(min(max(k, 0), 1)) - 1, y: r.maxY + 2, width: 2, height: 4)), with: .color(p.mark)) }
        }
        .frame(height: tall + 8).accessibilityHidden(true)
    }
}

/// The well: dark glass with a dot every 12 points, where the light is.
struct FlipWell: View {
    var corner: CGFloat = 12
    var body: some View { Clam.now.well.overlay { Image(nsImage: Clam.dots).resizable(resizingMode: .tile).foregroundStyle(Clam.now.wellDots) }.clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous)).accessibilityHidden(true) }
}
struct FlipBeating: View {
    let place: PulseStyle.Place, height: CGFloat, digits: CGFloat, side: CGFloat
    var health = false
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(Int(monitor.bpm.rounded()))").font(Clam.font(digits, 8)).tracking(-digits / 50).foregroundStyle(.white).fixedSize().frame(height: digits * 0.9 * Face.scale)
                (Text("bpm, ").foregroundStyle(Clam.onWellDim) + Text(Beats.word(monitor.bpm)).foregroundStyle(.white).bold()).font(Clam.font(health ? 17 : 14)).fixedSize()
                if health { Text("Health \(HeartWords.health(monitor)) of 100").font(Clam.font(14)).foregroundStyle(Clam.onWellDim).fixedSize() }
            }
            .padding(.leading, 18).padding(.trailing, 8).frame(minWidth: side, alignment: .leading)      // "147 bpm, Working hard" takes more
            PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: place).padding(.vertical, 6)
        }
        .frame(height: height).background { FlipWell() }.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Picture, name, bar, what it says, who's behind it, and the arrow.
struct FlipLevel: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    @State private var hover = false
    var body: some View {
        let i = OpenReading.icon(r.id), say = r.id == "storage" ? "\(r.amount) free" : r.short
        HStack(spacing: 12) {
            Icon(kit: i.kit, i.symbol, size: 24)
            Text(r.name).font(Clam.font(14, 7)).lineLimit(1).frame(width: 76 * Face.scale, alignment: .leading)
            FlipBar(value: r.value, mark: r.mark, fill: Clam.fill(r.past == nil ? r.id : "melon")).frame(minWidth: 90, maxWidth: 220)
            Text(say + (r.past.map { ", " + $0 } ?? "")).font(Clam.font(14, 7)).lineLimit(1).minimumScaleFactor(0.8).frame(width: 116 * Face.scale, alignment: .leading)
            FlipSmall(r.who).lineLimit(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            FlipChevron()
        }
        .foregroundStyle(Clam.now.ink).frame(minHeight: 33.d).background { if hover { RoundedRectangle(cornerRadius: 9).fill(Clam.now.band).padding(.horizontal, -8) } }
        .overlay(alignment: .bottom) { FlipDots() }.contentShape(Rectangle()).onHover { hover = $0 }
    }
}
struct FlipChevron: View {
    var body: some View { Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: 5.5, y: 5.5)); $0.addLine(to: CGPoint(x: 1, y: 10)) }.stroke(Clam.now.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 7, height: 11).accessibilityHidden(true) }
}
struct FlipRow<C: View>: View {
    var on = false
    let go: () -> Void
    @ViewBuilder let content: C
    @State private var hover = false
    var body: some View {
        Button(action: go) { content.background { if on || hover { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Clam.now.pick : Clam.now.band).padding(.horizontal, -8) } }.contentShape(Rectangle()) }.buttonStyle(.plain).onHover { hover = $0 }
    }
}

/// The last 24 hours as a soft hill, with the line where Busy starts.
struct FlipHill: View {
    let day: HomeModel.Day
    var body: some View {
        let p = Clam.now
        Canvas { g, s in
            let k = Face.scale, low = s.height - 21 * k, top: CGFloat = 14, runs = day.runs(46), all = runs.flatMap { $0 }
            guard low > top + 16 else { return }
            let lo = min(50, (all.map { $0.bpm }.min() ?? 50) - 4), hi = max(114, day.peak + 2), pen = StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
            func y(_ b: Double) -> CGFloat { low - CGFloat((b - lo) / (hi - lo)) * (low - top) }
            func x(_ v: Double) -> CGFloat { 5 + CGFloat(v) * (s.width - 10) }
            func text(_ t: String) -> GraphicsContext.ResolvedText { g.resolve(Text(t).font(Clam.font(12)).foregroundStyle(p.soft)) }
            var line = Path(), hill = Path()
            for run in runs where run.count > 1 {
                for (i, q) in run.enumerated() {
                    let c = CGPoint(x: x(q.x), y: y(q.bpm))
                    if i == 0 { line.move(to: c); hill.move(to: CGPoint(x: c.x, y: low)) } else { line.addLine(to: c) }
                    hill.addLine(to: c)
                }
                hill.addLine(to: CGPoint(x: x(run[run.count - 1].x), y: low)); hill.closeSubpath()
            }
            g.fill(hill, with: .color(p.pick))
            g.stroke(Path { $0.move(to: CGPoint(x: 5, y: y(100))); $0.addLine(to: CGPoint(x: s.width - 5, y: y(100))) }, with: .color(p.mark), style: StrokeStyle(lineWidth: 1.5, dash: [2, 4]))
            g.draw(text("Busy starts at 100"), at: CGPoint(x: s.width - 5, y: y(100) - 9), anchor: .trailing)
            g.stroke(line, with: .color(p.ink), style: pen)
            func dot(_ q: (x: Double, bpm: Double), _ fill: Color) { let c = Path(ellipseIn: CGRect(x: x(q.x) - 4, y: y(q.bpm) - 4, width: 8, height: 8)); g.fill(c, with: .color(fill)); g.stroke(c, with: .color(p.ink), lineWidth: 1.75) }
            if all.count > 2, let m = all.max(by: { $0.bpm < $1.bpm }), let end = all.last { dot(m, Clam.fill("peach")); dot(end, p.key) }
            g.stroke(Path { $0.move(to: CGPoint(x: 5, y: low)); $0.addLine(to: CGPoint(x: s.width - 5, y: low)) }, with: .color(p.ink), style: pen)
            g.draw(text(day.firstHour), at: CGPoint(x: 5, y: low + 12), anchor: .leading); g.draw(text("Now"), at: CGPoint(x: s.width - 5, y: low + 12), anchor: .trailing)
            for h in day.hours(0.3...0.76) { g.draw(text(h.name), at: CGPoint(x: x(h.x), y: low + 12)) }
        }
        .accessibilityHidden(true)
    }
}

/// A question stands on the screen, and only the screen goes dim behind it.
struct FlipQuestion: View {
    let q: Question, close: () -> Void
    var body: some View {
        GeometryReader { g in
            let whole = g.size.width >= 880 && g.size.height >= 560, room = Clam.screen(g.size)
            ZStack {
                RoundedRectangle(cornerRadius: whole ? 15 : 0, style: .continuous).fill(Color(kit: "#261254").opacity(0.44))
                slip
            }
            .padding(whole ? EdgeInsets(top: room.top + 5, leading: room.leading + 5, bottom: room.bottom + 5, trailing: room.trailing + 5) : EdgeInsets())
        }
        .ignoresSafeArea(edges: .top)      // measured from the top of the window, as the screen is
    }
    private var slip: some View {
        let p = Clam.now, shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) { Icon(kit: "help", "questionmark.circle", size: 24); Text(q.title).font(Clam.font(19, 8)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader); Spacer(minLength: 0) }
                .padding(.horizontal, 18).padding(.vertical, 9).background(p.band).overlay(alignment: .bottom) { Rectangle().fill(p.rule).frame(height: 1.5) }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(q.rows) { r in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 0) { Text(r.name).font(Clam.font(14, 7)); if !r.note.isEmpty { FlipSmall(r.note).fixedSize(horizontal: false, vertical: true) } }
                        Spacer(minLength: 10)
                        Text(r.amount).font(Clam.font(14, 7))
                    }
                    .padding(.vertical, 7)
                }
                if !q.rows.isEmpty { FlipDots().padding(.vertical, 6) }
                if !q.text.isEmpty { Text(q.text).font(Clam.font(14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                if !q.list.isEmpty { ScrollView { FlipSmall(q.list).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 96).padding(.top, 10) }
                HStack(spacing: 10) {
                    Spacer()
                    Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                    ForEach(q.answers.indices, id: \.self) { i in
                        if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                        else { Button(q.answers[i].label, action: q.answers[i].run) }
                    }
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 18)
        }
        .foregroundStyle(p.ink).background(p.lcd).clipShape(shape).overlay { shape.strokeBorder(p.ink, lineWidth: 1.5) }.background { shape.fill(Color.black.opacity(0.35)).offset(x: 5, y: 5) }
        .frame(width: 510).fixedSize(horizontal: false, vertical: true)
    }
}
