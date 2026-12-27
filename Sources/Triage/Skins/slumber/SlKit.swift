import SwiftUI
import AppKit
import Combine

/// Slumber Party's colors, words, and small parts. Glitter and shine belong to the case and the gloss; the page is calm and flat.
enum Sl {
    static let kit = Kit.of("slumber")

    // MARK: Colors
    static let rasp = kit.color("accent"), ink = kit.color("ink"), dim = kit.color("dim"), page = kit.color("bg"), white = kit.color("surface"), line = kit.color("line")
    static let deep = kit.color("deep"), title = kit.color("heading"), edge = kit.color("edge"), tray = kit.color("tray"), pick = kit.color("selection"), field = kit.color("field")
    static let needs = kit.color("needs"), needsEdge = kit.color("needsEdge"), shade = kit.color("shade")
    static let main = [kit.color("button1"), kit.color("button2"), kit.color("button3")]
    static let mirror = [kit.color("mirror1"), kit.color("mirror2"), kit.color("mirror3")], glass = [kit.color("glass1"), kit.color("glass2"), kit.color("glass3")]
    /// The soft button, from top to bottom, and its edge.
    static let soft = [Color(light: "#FFFFFF", dark: "#6E2553"), Color(light: "#FFE4F1", dark: "#54183E")], softEdge = Color(light: "#E88ABB", dark: "#A8487F")
    static let trough = Color(light: "#FFD6EA", dark: "#220719"), list = Color(light: "#FFEAF4", dark: "#33102A"), off = Color(light: "#F1D6E4", dark: "#451434"), bar = Color(light: "#F7DCEA", dark: "#5A2145")
    static let hover = Color(light: "#FFEAF4", dark: "#4A1738"), pickEdge = Color(light: "#E36AA8", dark: "#D0619C"), hair = Color(light: "#F9DCEA", dark: "#55203F"), hill = Color(light: "#FFC9E3", dark: "#6A1F4C")
    static let palette = [Color(light: "#FFC2DF", dark: "#5E1E47"), Color(light: "#FF9CCB", dark: "#7A2459")], paletteEdge = Color(light: "#D9559B", dark: "#A8487F")
    /// What sinks a page into the case, and a list into the page.
    static let sunk = Color(light: "#B00A62", dark: "#0D0109")
    /// These never change with the light: gold, silver, plum, and the white on a pan.
    static let plum = Color(kit: "#7A0F4C"), night = Color(kit: "#3D0A2B"), silver = Color(kit: "#A8B0BE"), silverEdge = Color(kit: "#8E9AA8")
    static let metal: [Color] = (kit.value("more", "metal") as? [String] ?? ["#FFFFFF", "#C9CFDA"]).map { Color(kit: $0) }
    static let ring = Color(light: "#FFFFFF", dark: "#2B0A20"), ringEdge = Color(light: "#A8B0BE", dark: "#9C7F92")

    /// A pan of color, by what's in it: "home", "makeRoom", "ai".
    static func pan(_ name: String) -> Color { Color(kit: kit.text("more", "pans", name) ?? "#C86AA0") }
    static func pan(_ item: NavItem) -> Color { ["home", "heart", "files", "space", "apps", "hardware", "tools", "settings"].contains(item.id) ? pan(item.id) : pan("pinned") }
    static func pan(group: String) -> Color { pan(["Make room": "makeRoom", "Speed up": "speedUp", "Files and PDFs": "filesAndPDFs", "This computer": "thisComputer"][group] ?? "tools") }
    /// One color for each reading, everywhere.
    static func gloss(_ id: String) -> [Color] {
        let two = kit.value("more", "gloss", ["disk": "storage"][id] ?? id) as? [String] ?? ["#FF86C1", "#D3127B"]
        return two.map { Color(kit: $0) }
    }

    // MARK: Words
    private static var kept: [String: NSFont] = [:]
    static func ns(_ name: String, _ size: CGFloat) -> NSFont {
        let key = "\(name) \(size)"
        if let f = kept[key] { return f }
        // the round letters have no Cyrillic: those come from the other family, just as heavy
        let next = NSFontDescriptor(name: "Nunito-ExtraBold", size: size)
        let d = NSFontDescriptor(name: name, size: size).addingAttributes([.cascadeList: [next]])
        let f = NSFont(descriptor: d, size: size) ?? NSFont.systemFont(ofSize: size, weight: .bold)
        kept[key] = f
        return f
    }
    private static func made(_ name: String, _ size: CGFloat) -> Font { Font(ns(name, size) as CTFont) }
    /// Sentences, headings, big numbers, and letters on beads and pans.
    static func round(_ size: CGFloat) -> Font { made("Sniglet-ExtraBold", size * Face.scale) }
    /// The same at a fixed size, for what's drawn on the case.
    static func fixed(_ size: CGFloat) -> Font { made("Sniglet-ExtraBold", size) }
    static func font(_ size: CGFloat, _ weight: Int = 6) -> Font { made(weight >= 8 ? "Nunito-ExtraBold" : weight == 7 ? "Nunito-Bold" : "Nunito-SemiBold", size * Face.scale) }
    /// How much bigger things around words have to be when the words are.
    static var grow: CGFloat { max(1, Face.scale) }

    /// 0: Calm, 1: Busy, 2: Working hard. The bulbs follow it.
    static func state(_ bpm: Double) -> Int { let b = Int(bpm.rounded()); return b < 100 ? 0 : b < 140 ? 1 : 2 }
    /// The size of a whole screen, or macOS's own frame is on: the corners are square.
    static func whole(_ s: CGSize) -> Bool { !ThemeStore.shared.chromeOn || NSScreen.screens.contains { s.width >= $0.frame.width && s.height >= $0.visibleFrame.height - 8 } }

    /// Where a gradient at this many degrees (0 is up, clockwise) starts and ends in a box.
    static func way(_ degrees: Double, _ r: CGRect) -> (from: CGPoint, to: CGPoint) {
        let a = degrees * .pi / 180, x = CGFloat(sin(a)), y = CGFloat(-cos(a))
        let half = (abs(r.width * x) + abs(r.height * y)) / 2
        return (from: CGPoint(x: r.midX - x * half, y: r.midY - y * half), to: CGPoint(x: r.midX + x * half, y: r.midY + y * half))
    }

    // MARK: Glitter, drawn once
    static let rim: NSImage = glitter(640, 400, 254, seed: 3)
    static let flecks: NSImage = glitter(330, 26, 46, seed: 73)
    /// Tiny diamonds, always the same ones in the same places.
    private static func glitter(_ w: Int, _ h: Int, _ count: Int, seed: Int) -> NSImage {
        let size = NSSize(width: w, height: h), blank = NSImage(size: size)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let c = CGContext(data: nil, width: w * 2, height: h * 2, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return blank }
        c.scaleBy(x: 2, y: 2)
        let colors = (kit.value("more", "glitter") as? [String] ?? ["#FFFFFF"]).map { NSColor(kit: $0) ?? .white }, sizes: [CGFloat] = [0.7, 0.9, 1.1, 1.5]
        var s = seed * 7919
        func roll() -> CGFloat { s = s * 48271 % 2147483647; return CGFloat(s) / 2147483647 }
        func one(_ n: Int) -> Int { min(n - 1, Int(roll() * CGFloat(n))) }
        for _ in 0..<count {
            let x = 2 + roll() * CGFloat(w - 4), y = 2 + roll() * CGFloat(h - 4), r = sizes[one(4)], a = 0.35 + roll() * 0.6
            c.setFillColor(colors[one(colors.count)].withAlphaComponent(a).cgColor)
            c.move(to: CGPoint(x: x, y: y - r)); c.addLine(to: CGPoint(x: x + r, y: y)); c.addLine(to: CGPoint(x: x, y: y + r)); c.addLine(to: CGPoint(x: x - r, y: y))
            c.closePath(); c.fillPath()
        }
        guard let made = c.makeImage() else { return blank }
        return NSImage(cgImage: made, size: size)
    }
}

// MARK: - What you can choose

/// The case's color, and the three things that can be left off. Views watch this, so nothing else is drawn again.
final class SlLook: ObservableObject {
    static let shared = SlLook()
    static let names = ["Bubblegum", "Grape Soda", "Tangerine", "Pool Party"]
    private let d = UserDefaults.standard
    @Published var color: String { didSet { d.set(color, forKey: "slumber.case") } }
    @Published var glitter: Bool { didSet { d.set(glitter, forKey: "extra.slumber.glitter") } }
    @Published var beads: Bool { didSet { d.set(beads, forKey: "extra.slumber.beads") } }
    @Published var clips: Bool { didSet { d.set(clips, forKey: "extra.slumber.clips") } }
    private init() {
        let u = UserDefaults.standard, name = u.string(forKey: "slumber.case") ?? ""
        color = Self.names.contains(name) ? name : Self.names[0]
        glitter = u.object(forKey: "extra.slumber.glitter") as? Bool ?? true
        beads = u.object(forKey: "extra.slumber.beads") as? Bool ?? true
        clips = u.object(forKey: "extra.slumber.clips") as? Bool ?? true
    }
}

/// One case: top, middle, foot, edge, and the light lip inside it, by day and with the lights down.
struct SlCaseInk {
    let stops: [Color], edge: Color, lip: Color
    private static var made: [String: SlCaseInk] = [:]
    static func of(_ name: String) -> SlCaseInk {
        if let m = made[name] { return m }
        let m = SlCaseInk(name); made[name] = m
        return m
    }
    private init(_ name: String) {
        let day = (Sl.kit.value("more", "cases", name) as? [String] ?? ["#FFB3D8", "#FF7DBC", "#F2559F", "#B51468"]).map { NSColor(kit: $0) ?? .systemPink }
        func mix(_ a: NSColor, _ b: NSColor, _ part: CGFloat) -> NSColor { a.blended(withFraction: part, of: b) ?? a }
        let dark = NSColor(kit: "#1A0414") ?? .black
        var night = [mix(day[0], dark, 0.55), mix(day[1], dark, 0.62), mix(day[2], dark, 0.74), mix(day[3], dark, 0.86)], shine = mix(day[1], dark, 0.35)
        if name == SlLook.names[0] {
            func kit(_ k: String, _ or: NSColor) -> NSColor { Sl.kit.text("more", "dark", k).flatMap { NSColor(kit: $0) } ?? or }
            night = [kit("case1", night[0]), kit("case2", night[1]), kit("case3", night[2]), kit("caseEdge", night[3])]; shine = kit("caseLip", shine)
        }
        stops = (0..<3).map { Color.modes(day[$0], night[$0]) }
        edge = .modes(day[3], night[3]); lip = .modes(mix(day[0], .white, 0.47), shine)
    }
}

// MARK: - The case

/// Everywhere the case shows: not under the tray, the page, or our name.
private struct SlRim: Shape {
    let name: Bool, square: Bool
    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: r.insetBy(dx: 6, dy: 6), cornerRadius: square ? 0 : 38, style: .circular)
        let high = max(0, r.height - 94), round = CGSize(width: 26, height: 26)
        p.addRoundedRect(in: CGRect(x: 20, y: 72, width: 196, height: high), cornerSize: round, style: .circular)
        p.addRoundedRect(in: CGRect(x: 232, y: 72, width: max(0, r.width - 254), height: high), cornerSize: round, style: .circular)
        if name { p.addRect(CGRect(x: 154, y: 20, width: 102, height: 38)) }
        return p
    }
}

struct SlCase: View {
    let square: Bool, name: Bool
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        let c = SlCaseInk.of(look.color), out = RoundedRectangle(cornerRadius: square ? 0 : 44, style: .circular)
        let fall = LinearGradient(stops: [.init(color: c.stops[0], location: 0), .init(color: c.stops[1], location: 0.4), .init(color: c.stops[2], location: 1)], startPoint: UnitPoint(x: 0.43, y: -0.12), endPoint: UnitPoint(x: 0.57, y: 1.12))
        ZStack {
            out.fill(fall)
            VStack(spacing: 0) { Spacer(minLength: 0); LinearGradient(colors: [c.edge.opacity(0), c.edge.opacity(0.45)], startPoint: .top, endPoint: .bottom).frame(height: 26) }.clipShape(out)
            if look.glitter { Image(nsImage: Sl.rim).resizable(resizingMode: .tile).clipShape(SlRim(name: name, square: square), style: FillStyle(eoFill: true)) }
            out.inset(by: 2).strokeBorder(LinearGradient(stops: [.init(color: Color(light: "#FFFFFF", dark: "#E9A9CC"), location: 0), .init(color: c.lip, location: 0.09), .init(color: c.lip, location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
            out.strokeBorder(c.edge, lineWidth: 2)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A four-pointed glint.
struct SlStar: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / 20, o = CGPoint(x: r.midX, y: r.midY)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x * k, y: o.y + y * k) }
        var p = Path()
        p.move(to: at(0, -10))
        p.addCurve(to: at(10, 0), control1: at(0.9, -2.2), control2: at(2.2, -0.9))
        p.addCurve(to: at(0, 10), control1: at(2.2, 0.9), control2: at(0.9, 2.2))
        p.addCurve(to: at(-10, 0), control1: at(-0.9, 2.2), control2: at(-2.2, 0.9))
        p.addCurve(to: at(0, -10), control1: at(-2.2, -0.9), control2: at(-0.9, -2.2))
        p.closeSubpath()
        return p
    }
}

/// The soft shade just inside something sunk: rings, one inside the other, with no blur.
struct SlSunk<S: InsettableShape>: View {
    let shape: S
    var strength = 1.0
    var body: some View {
        ZStack {
            ring(1, 0.20); ring(2.5, 0.10); ring(4.5, 0.06); ring(7, 0.035)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func ring(_ width: CGFloat, _ part: Double) -> some View {
        shape.strokeBorder(LinearGradient(colors: [Sl.sunk.opacity(part * strength * 1.5), Sl.sunk.opacity(part * strength * 0.5)], startPoint: .top, endPoint: .bottom), lineWidth: width)
    }
}

/// A white card with a thin pink edge.
struct SlPlate: View {
    var radius: CGFloat = 20
    var fill: Color = Sl.white
    var edge: Color = Sl.line
    var width: CGFloat = 1.5
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        ZStack { shape.fill(fill); SlSunk(shape: shape, strength: 0.55); shape.strokeBorder(edge, lineWidth: width) }.accessibilityHidden(true)
    }
}
extension View {
    func slPlate(_ radius: CGFloat = 20, fill: Color = Sl.white) -> some View { environment(\.onRaised, true).background { SlPlate(radius: radius, fill: fill) } }
}

struct SlDots: View {
    var body: some View {
        Canvas { g, s in
            let line = Path { p in p.move(to: CGPoint(x: 1, y: 1)); p.addLine(to: CGPoint(x: s.width - 1, y: 1)) }
            g.stroke(line, with: .color(Sl.softEdge), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.01, 4]))
        }
        .frame(height: 2).accessibilityHidden(true)
    }
}

// MARK: - Pans

/// A round pan of color in a silver ring, with a white icon or a letter pressed into it.
struct SlPan: View {
    var icon = "", symbol = "circle"
    var letter: String? = nil
    let color: Color
    var side: CGFloat = 36
    var body: some View {
        let k: CGFloat = side >= 50 ? 1.4 : side < 30 ? 0.86 : 1
        ZStack {
            Circle().fill(Sl.ringEdge).padding(-3.5 * k)
            Circle().fill(Sl.ring).padding(-2 * k)
            Circle().fill(color)
            Circle().fill(LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.62), .init(color: .black.opacity(0.17), location: 1)], startPoint: .top, endPoint: .bottom))
            Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.62), location: 0), .init(color: .white.opacity(0.62), location: 0.2), .init(color: .white.opacity(0), location: 1)], center: UnitPoint(x: 0.36, y: 0.26), startRadius: 0, endRadius: side * 0.34))
            face.foregroundStyle(.black.opacity(0.28)).offset(y: 1)
            face.foregroundStyle(.white)
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }
    @ViewBuilder private var face: some View {
        if let letter { Text(letter).font(Sl.fixed(side * 0.46)).lineLimit(1).fixedSize() }
        else { Icon(kit: icon, symbol, size: (side * 0.6).rounded()) }
    }
}

// MARK: - The mirror

/// Silver frame, glass with two shines, and bulbs along its top. It never watches the heart itself, so it's drawn only when the state changes.
struct SlMirror: View {
    var state = 0
    var bulbs = true
    var corner: CGFloat = 30, frame: CGFloat = 7
    /// The room the bulbs take over the frame.
    static let over: CGFloat = 20
    var body: some View { Canvas { g, s in draw(g, s) }.allowsHitTesting(false).accessibilityHidden(true) }

    private func draw(_ g: GraphicsContext, _ s: CGSize) {
        let up: CGFloat = bulbs ? Self.over : 1.5, box = CGRect(x: 1.5, y: up, width: s.width - 3, height: s.height - up - 4)
        guard box.width > 40, box.height > 20 else { return }
        func round(_ r: CGRect, _ c: CGFloat) -> Path { Path(roundedRect: r, cornerRadius: c, style: .circular) }
        g.fill(round(box.offsetBy(dx: 0, dy: 2.5).insetBy(dx: -1, dy: -1), corner + 1), with: .color(Sl.plum.opacity(0.2)))
        g.fill(round(box.insetBy(dx: -1.5, dy: -1.5), corner + 1.5), with: .color(Color(kit: "#8892A2")))
        let places: [CGFloat] = [0, 0.22, 0.40, 0.62, 0.80, 1]
        let silver = Sl.metal.count == places.count ? zip(Sl.metal, places).map { Gradient.Stop(color: $0, location: $1) } : [Gradient.Stop(color: Sl.silver, location: 0)]
        let slant = Sl.way(135, box)
        g.fill(round(box, corner), with: .linearGradient(Gradient(stops: silver), startPoint: slant.from, endPoint: slant.to))
        g.fill(round(box, corner), with: .color(Color(light: "#FFFFFF00", dark: "#2B0A2080")))      // with the lights down, only the bulbs stay bright
        if bulbs { for i in 0..<7 { bulb(g, CGPoint(x: box.minX + 60 + (box.width - 120) * CGFloat(i) / 6, y: box.minY - 2)) } }

        let pane = box.insetBy(dx: frame, dy: frame), glass = round(pane, corner - frame), fall = Sl.way(160, pane), cut = Sl.way(118, pane)
        g.fill(glass, with: .linearGradient(Gradient(stops: [.init(color: Sl.mirror[0], location: 0), .init(color: Sl.mirror[1], location: 0.55), .init(color: Sl.mirror[2], location: 1)]), startPoint: fall.from, endPoint: fall.to))
        let shine = Color(light: "#FFFFFFB0", dark: "#FFFFFF14"), none = Color.white.opacity(0)
        let bands: [(Color, CGFloat)] = [(none, 0), (none, 0.56), (shine, 0.56), (shine, 0.63), (none, 0.63), (none, 0.66), (shine, 0.66), (shine, 0.68), (none, 0.68), (none, 1)]
        g.fill(glass, with: .linearGradient(Gradient(stops: bands.map { Gradient.Stop(color: $0.0, location: $0.1) }), startPoint: cut.from, endPoint: cut.to))
        g.drawLayer { l in
            l.clip(to: glass)
            for (w, a) in [(2.0, 0.16), (5.0, 0.08), (9.0, 0.05)] { l.stroke(round(pane.offsetBy(dx: 0, dy: 1), corner - frame), with: .color(Sl.plum.opacity(a)), lineWidth: w) }
        }
    }
    private func bulb(_ g: GraphicsContext, _ c: CGPoint) {
        let light = ["#FFE48F", "#FFB05C", "#C9A2FF"][state], tones = [["#FFFFFF", "#FFF1B8", "#FFD36B"], ["#FFFFFF", "#FFDDA6", "#FF9A2E"], ["#FFFFFF", "#E6D2FF", "#A877F0"]][state]
        func disc(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        g.fill(disc(18), with: .radialGradient(Gradient(colors: [Color(kit: light).opacity(0.8), Color(kit: light).opacity(0)]), center: c, startRadius: 10, endRadius: 18))
        g.fill(disc(12), with: .color(Color(kit: "#C9CFDA")))
        let spot = CGPoint(x: c.x - 2, y: c.y - 3)
        g.fill(disc(10), with: .radialGradient(Gradient(stops: [.init(color: Color(kit: tones[0]), location: 0), .init(color: Color(kit: tones[0]), location: 0.3), .init(color: Color(kit: tones[1]), location: 0.58), .init(color: Color(kit: tones[2]), location: 1)]), center: spot, startRadius: 0, endRadius: 15))
    }
}

/// The big mirror on Home and Heart: the number, its word, and the line.
struct SlPulse: View {
    let place: PulseStyle.Place, height: CGFloat, digits: CGFloat
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: digits > 90 ? 6 : 2) {
                Text("\(Int(monitor.bpm.rounded()))").font(Sl.fixed(digits)).foregroundStyle(Sl.rasp).frame(height: digits * 0.92)
                (Text("bpm, ").font(Sl.font(place == .heart ? 16 : 15)) + Text(Beats.word(monitor.bpm)).font(Sl.font(place == .heart ? 16 : 15, 8))).foregroundStyle(Sl.ink)
            }
            .fixedSize().padding(.leading, 24).padding(.trailing, 10).frame(minWidth: digits * 1.75, alignment: .leading)
            PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: place).padding(.vertical, 8).padding(.trailing, 14)
        }
        .frame(height: height - 14).padding(7).padding(.horizontal, 1.5).padding(.top, SlMirror.over).padding(.bottom, 4)
        .background { SlMirror(state: Sl.state(monitor.bpm)) }.contentShape(Rectangle())
    }
}

/// A small mirror with no bulbs, where another look keeps a small pulse.
struct SlSmallMirror: View {
    let place: PulseStyle.Place, height: CGFloat
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: place).padding(.horizontal, 9).padding(.vertical, 6)
            .frame(height: height).background { SlMirror(bulbs: false, corner: 15, frame: 4) }
    }
}

// MARK: - Lip gloss

/// A clear tube lying down, the gloss in it, a mark where Triage speaks up, and a ridged silver cap when there's room for one.
struct SlTube: View {
    let value: Double
    var mark: Double? = nil
    var ink: [Color] = Sl.gloss("storage")
    var tall: CGFloat = 28
    var cap = true, moving = false
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        Group {
            if moving && look.glitter && !ThemeStore.shared.reduceMotion && !Shots.active {
                TimelineView(.periodic(from: .now, by: 0.1)) { t in tube(CGFloat(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 22) * 15)) }
            } else { tube(0) }
        }
        .frame(height: tall + 3).accessibilityHidden(true)
    }
    private func tube(_ drift: CGFloat) -> some View { Canvas { g, s in draw(g, s, drift) } }

    private func draw(_ g: GraphicsContext, _ s: CGSize, _ drift: CGFloat) {
        let f = tall / 28, lid: CGFloat = cap && s.width >= 140 ? 58 * min(1, max(0.6, f)) : 0, wide = s.width - lid
        guard wide > 12 else { return }
        let box = CGRect(x: 0, y: 0, width: wide, height: tall), left = tall / 2, right: CGFloat = lid > 0 ? 5 * f : left
        func shape(_ r: CGRect, _ a: CGFloat, _ b: CGFloat) -> Path { UnevenRoundedRectangle(topLeadingRadius: a, bottomLeadingRadius: a, bottomTrailingRadius: b, topTrailingRadius: b, style: .circular).path(in: r) }
        let glass = shape(box, left, right), under = Color(light: "#7A0F4C2E", dark: "#00000055")
        g.fill(glass.offsetBy(dx: 0, dy: 2), with: .color(under))
        if lid > 0 { drawLid(g, CGRect(x: wide, y: tall / 14, width: lid, height: tall * 6 / 7), f, under) }
        g.fill(glass, with: .linearGradient(Gradient(stops: [.init(color: Sl.glass[0], location: 0), .init(color: Sl.glass[1], location: 0.45), .init(color: Sl.glass[2], location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: tall)))
        let gap = max(2, 4 * f), inner = box.insetBy(dx: gap, dy: gap), full = min(max(value, 0), 1), w = full <= 0 ? 0 : max(inner.height * 0.5, inner.width * CGFloat(full))
        if w > 0 {
            let gloss = CGRect(x: inner.minX, y: inner.minY, width: w, height: inner.height)
            g.drawLayer { l in
                l.clip(to: shape(inner, max(2, left - gap), max(2, right - gap)))
                l.clip(to: w > 14 ? shape(gloss, 0, min(4 * f, w / 3)) : Path(gloss))
                l.fill(Path(gloss), with: .linearGradient(Gradient(colors: ink), startPoint: CGPoint(x: 0, y: gloss.minY), endPoint: CGPoint(x: 0, y: gloss.maxY)))
                if look.glitter {
                    var x = drift - 330
                    while x < gloss.maxX { l.draw(Image(nsImage: Sl.flecks), in: CGRect(x: x, y: inner.minY, width: 330, height: 26)); x += 330 }
                }
            }
        }
        let shineBox = CGRect(x: 12 * f, y: 5 * f, width: max(0, wide - 20 * f), height: max(1.5, 5 * f))
        g.fill(Path(roundedRect: shineBox, cornerRadius: shineBox.height / 2), with: .color(Color(light: "#FFFFFFB8", dark: "#FFFFFF55")))
        if let mark, mark > 0, mark < 1 {
            let x = min(max((wide * CGFloat(mark)).rounded() - 1, left * 0.5), wide - max(right * 0.6, 4) - 2)
            g.drawLayer { l in l.clip(to: glass); l.fill(Path(CGRect(x: x, y: 0, width: 2, height: tall)), with: .color(Sl.deep)) }
        }
        g.stroke(shape(box.insetBy(dx: 0.75, dy: 0.75), left - 0.75, max(1, right - 0.75)), with: .color(Sl.edge), lineWidth: 1.5)
    }
    private func drawLid(_ g: GraphicsContext, _ r: CGRect, _ f: CGFloat, _ under: Color) {
        func shape(_ r: CGRect) -> Path { UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 7 * f, topTrailingRadius: 7 * f, style: .circular).path(in: r) }
        let lid = shape(r)
        g.fill(lid.offsetBy(dx: 0, dy: 2), with: .color(under))
        let tones = [Gradient.Stop(color: Color(kit: "#FFFFFF"), location: 0), .init(color: Color(kit: "#D9DEE6"), location: 0.35), .init(color: Color(kit: "#A9B1BF"), location: 0.7), .init(color: Color(kit: "#E9EDF2"), location: 1)]
        g.fill(lid, with: .linearGradient(Gradient(stops: tones), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        g.drawLayer { l in
            l.clip(to: lid)
            var x = r.minX + 5
            while x < r.maxX { l.fill(Path(CGRect(x: x, y: r.minY, width: 1, height: r.height)), with: .color(Sl.silverEdge.opacity(0.28))); x += 6 }
            l.fill(lid, with: .color(Color(light: "#FFFFFF00", dark: "#2B0A2055")))
        }
        g.stroke(shape(r.insetBy(dx: 0.5, dy: 0.5)), with: .color(Sl.silverEdge), lineWidth: 1)
    }
}

// MARK: - A name in beads

/// Letters and digits are cubes, a space is a white bead, and anything else a small one, on a string with two more at each end.
struct SlBeads: View {
    let name: String
    /// 22, or 16 when the name is long.
    let side: CGFloat
    @Environment(\.colorScheme) private var light
    private struct Bead { let letter: String, color: String, wide: CGFloat }
    private var list: [Bead] {
        let six = Sl.kit.value("more", "beads") as? [String] ?? ["#FF5FAE"], ball = side * 15 / 22
        func round(_ c: String) -> Bead { Bead(letter: "", color: c, wide: ball) }
        var out = [round("#FFD1E7"), round("#22B5C4")], k = 0
        for ch in name.uppercased() {
            if ch.isLetter || ch.isNumber { out.append(Bead(letter: String(ch), color: six[k % six.count], wide: side)); k += 1 }
            else { out.append(ch.isWhitespace ? round("#FFFFFF") : Bead(letter: "", color: "#FFD1E7", wide: side * 11 / 22)) }
        }
        return out + [round("#A6CF2C"), round("#FFD1E7")]
    }
    var body: some View {
        let beads = list, gap = side / 22, tail: CGFloat = side >= 22 ? 8 : 6
        let wide = beads.reduce(CGFloat(0)) { $0 + $1.wide } + gap * CGFloat(beads.count - 1) + tail * 2
        Canvas { g, s in
            let mid = s.height / 2
            g.fill(Path(CGRect(x: 0, y: mid, width: s.width, height: 2)), with: .color(Sl.plum.opacity(0.35)))
            g.fill(Path(CGRect(x: 0, y: mid - 1, width: s.width, height: 2)), with: .color(.white))
            var x = tail
            for b in beads { draw(g, b, CGRect(x: x, y: mid - b.wide / 2, width: b.wide, height: b.wide)); x += b.wide + gap }
        }
        .frame(width: wide, height: side + 4).opacity(light == .dark ? 0.86 : 1)
    }
    private func draw(_ g: GraphicsContext, _ b: Bead, _ r: CGRect) {
        let c = Color(kit: b.color), k = side / 22
        if b.letter.isEmpty {
            let ball = Path(ellipseIn: r), spot = CGPoint(x: r.minX + r.width * 0.35, y: r.minY + r.height * 0.28)
            let low = Color(nsColor: (NSColor(kit: b.color) ?? .white).blended(withFraction: 0.3, of: NSColor(kit: "#7A0F4C") ?? .black) ?? .white)
            g.fill(ball.offsetBy(dx: 0, dy: 1), with: .color(Sl.plum.opacity(0.27)))
            g.fill(ball, with: .radialGradient(Gradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.14), .init(color: c, location: 0.42), .init(color: low, location: 1)]), center: spot, startRadius: 0, endRadius: r.width * 0.97))
            return
        }
        let cube = Path(roundedRect: r, cornerRadius: 6 * k, style: .circular)
        g.fill(cube.offsetBy(dx: 0, dy: 1.2), with: .color(Sl.plum.opacity(0.27)))
        g.fill(cube, with: .linearGradient(Gradient(colors: [.white, Color(kit: "#F6E9F1")]), startPoint: CGPoint(x: 0, y: r.minY), endPoint: CGPoint(x: 0, y: r.maxY)))
        g.drawLayer { l in l.clip(to: cube); l.fill(Path(CGRect(x: r.minX, y: r.maxY - 4.5 * k, width: r.width, height: 4.5 * k)), with: .color(c.opacity(0.3))) }
        g.stroke(Path(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 6 * k - 0.75, style: .circular), with: .color(c), lineWidth: 1.5)
        g.draw(Text(b.letter).font(Sl.fixed(13 * k)).foregroundStyle(Sl.night), at: CGPoint(x: r.midX, y: r.midY - 0.5 * k))
    }
}

// MARK: - Butterfly clips

/// Our own drawing: two pairs of wings and a white bar.
enum SlClip {
    static let turquoise = picture("#7FE0E6", "#D9FBFC", wide: 72, turn: 18), lime = picture("#C6E85A", "#F1FBC9", wide: 62, turn: -28)
    /// In a square box big enough for it at any angle.
    static func picture(_ wing: String, _ light: String, wide: CGFloat, turn: CGFloat) -> NSImage {
        let box = (wide * 1.3).rounded(.up)
        return NSImage(size: NSSize(width: box, height: box), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.translateBy(x: box / 2, y: box / 2); c.rotate(by: turn * .pi / 180); c.scaleBy(x: wide / 60, y: wide / 60); c.translateBy(x: -30, y: -24)
            let plum = (NSColor(kit: "#7A0F4C") ?? .black).cgColor
            func p(_ x: CGFloat, _ y: CGFloat, _ other: Bool) -> CGPoint { CGPoint(x: other ? 60 - x : x, y: y) }
            c.setLineWidth(2); c.setLineJoin(.round); c.setStrokeColor(plum)
            for o in [false, true] {
                let a = CGMutablePath()
                a.move(to: p(29, 24, o)); a.addCurve(to: p(3, 9, o), control1: p(24, 6, o), control2: p(6, 1, o)); a.addCurve(to: p(28, 26, o), control1: p(0, 17, o), control2: p(7, 27, o))
                a.addCurve(to: p(14, 43, o), control1: p(10, 27, o), control2: p(7, 38, o)); a.addCurve(to: p(29, 26, o), control1: p(21, 48, o), control2: p(28, 37, o)); a.closeSubpath()
                c.addPath(a); c.setFillColor((NSColor(kit: wing) ?? .cyan).cgColor); c.drawPath(using: .fillStroke)
                let b = CGMutablePath()
                b.move(to: p(27, 21, o)); b.addCurve(to: p(11, 12, o), control1: p(22, 11, o), control2: p(13, 8, o)); b.addCurve(to: p(27, 21, o), control1: p(9, 16, o), control2: p(16, 21, o)); b.closeSubpath()
                c.addPath(b); c.setFillColor((NSColor(kit: light) ?? .white).cgColor); c.fillPath()
            }
            c.addPath(CGPath(roundedRect: CGRect(x: 27.5, y: 13, width: 5, height: 27), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)); c.setFillColor(NSColor.white.cgColor); c.drawPath(using: .fillStroke)
            return true
        }
    }
    /// Their middles, from the top left of the window.
    static func places(_ s: CGSize) -> [CGPoint] { [CGPoint(x: s.width - 6, y: 5), CGPoint(x: 1, y: s.height - 46)] }
}

/// Inside the window, cut by its edge: when it fills the screen, and in pictures.
struct SlClipsInside: View {
    var body: some View {
        GeometryReader { g in
            let at = SlClip.places(g.size)
            Image(nsImage: SlClip.turquoise).position(at[0])
            Image(nsImage: SlClip.lime).position(at[1])
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Half on the window and half on the desktop: two small windows that hold on to the big one, let every click through, and go when it goes.
struct SlClipsOutside: NSViewRepresentable {
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) { DispatchQueue.main.async { v.settle() } }
    static func dismantleNSView(_ v: V, coordinator: ()) { v.stop() }

    final class V: NSView {
        private weak var mine: NSWindow?
        private var pins: [NSWindow] = [], tokens: [NSObjectProtocol] = [], bag: AnyCancellable?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let w = window else { stop(); return }
            guard mine !== w else { return }
            stop(); mine = w
            let c = NotificationCenter.default
            for n in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification, NSWindow.didDeminiaturizeNotification, NSWindow.didExitFullScreenNotification, NSWindow.didChangeOcclusionStateNotification] {
                tokens.append(c.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in self?.settle() })
            }
            for n in [NSWindow.willMiniaturizeNotification, NSWindow.willCloseNotification, NSWindow.willEnterFullScreenNotification] {
                tokens.append(c.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in self?.drop() })
            }
            bag = SlLook.shared.$clips.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.settle() }
            DispatchQueue.main.async { [weak self] in self?.settle() }
        }

        func stop() {
            drop()
            tokens.forEach(NotificationCenter.default.removeObserver); tokens = []
            bag = nil; mine = nil
        }
        func drop() {
            for p in pins { p.parent?.removeChildWindow(p); p.orderOut(nil) }
            pins = []
        }
        func settle() {
            guard let w = mine, !Shots.active, SlLook.shared.clips, w.isVisible, !w.isMiniaturized, !w.styleMask.contains(.fullScreen), !Sl.whole(w.frame.size) else { drop(); return }
            if pins.isEmpty { pins = [SlClip.turquoise, SlClip.lime].map { pin($0) } }
            let f = w.frame, at = SlClip.places(f.size)
            for (p, c) in zip(pins, at) {
                let o = NSPoint(x: (f.minX + c.x - p.frame.width / 2).rounded(), y: (f.maxY - c.y - p.frame.height / 2).rounded())
                if p.frame.origin != o { p.setFrameOrigin(o) }
                if p.parent !== w { w.addChildWindow(p, ordered: .above) }
            }
        }
        private func pin(_ i: NSImage) -> NSWindow {
            let p = NSWindow(contentRect: NSRect(origin: .zero, size: i.size), styleMask: [.borderless], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true
            p.isReleasedWhenClosed = false; p.isExcludedFromWindowsMenu = true; p.animationBehavior = .none
            p.collectionBehavior = [.ignoresCycle, .fullScreenNone]
            p.setAccessibilityElement(false)
            let v = NSImageView(frame: NSRect(origin: .zero, size: i.size)); v.image = i; v.imageScaling = .scaleNone; v.setAccessibilityElement(false)
            p.contentView = v
            return p
        }
    }
}
