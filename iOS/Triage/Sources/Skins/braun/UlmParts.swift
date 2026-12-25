import SwiftUI
import UIKit

// The instrument's own parts: round keys that spring back, square keys that stay down, the glass, the scale, the paper, and
// the holes that count.

/// The colors only this theme has, light and dark in one.
@MainActor enum Ulm {
    private static func c(_ k: String, _ or: UInt32) -> Color { Kit.of("braun").color(k) ?? Palette.hex(or) }
    static let recess = c("recess", 0xDFDACE), edge = c("edge", 0x857E6F), glass = c("glass", 0x262421), lit = c("lit", 0xEFEBE1), litDim = c("litDim", 0xB3AC9E)
    static let down = c("keyDown", 0x2E2B27), paper = c("paper", 0xF7F4EC), pen = c("pen", 0x23211E), grid1 = c("grid1", 0xEDE6D9), grid5 = c("grid5", 0xDCD1BE)
    static let hole = c("hole", 0xD6D0C2), holeLine = c("holeLine", 0xA29A8A), full = c("holeFull", 0x23211E), keyTop = c("keyTop", 0xF6F3EB), keyBottom = c("keyBottom", 0xE9E4D9)
    static let thick = c("keyThick", 0xA79F8F), needle = c("needle", 0xF0641E), glassEdge = c("glassEdge", 0x15130F), light = c("lightLine", 0xFAF7F0), veil = c("veil", 0xBDB7A9)
    static let dark = Palette.hex(0x23211E), onDown = Palette.duo(0xEFEBE1, 0x23211E), rim = Palette.duo(0xB4AC9C, 0x6B6558), shine = Palette.duo(0xFFFFFF, 0x504C45)

    /// "What's driving it" as "what's driving it"; a name that belongs to someone keeps its capital.
    static func small(_ s: String) -> String {
        guard let first = s.split(separator: " ").first.map(String.init), let c = s.first else { return s }
        let name = first.dropFirst().contains { $0.isUppercase } || ["Triage", "Windows", "Docker", "Wi-Fi"].contains(first)
        return name ? s : c.lowercased() + s.dropFirst()
    }
    /// The color you picked for buttons, if you did: it takes the yellow's place.
    static var picked: Color? { let m = ThemeModel.shared; return m.color("buttons") ?? m.color("all") }
}

struct UlmLine: View { var body: some View { Rectangle().fill(Skins.tokens.ink).frame(height: 1).accessibilityHidden(true) } }

/// One of the kit's drawings, by its name or a symbol's.
struct UlmGlyph: View {
    let name: String, side: CGFloat
    init(_ name: String, _ side: CGFloat) { self.name = name; self.side = side }
    var body: some View {
        let n = IconNames.find(name)
        Group {
            if let k = n.kit, let i = Kit.of("braun").icon(k) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit() }
            else { Image(systemName: n.symbol).resizable().scaledToFit().padding(side * 0.1) }
        }
        .frame(width: side, height: side).accessibilityHidden(true)
    }
}

// MARK: - Round keys

/// What a round key does, told by its color: look, change, answer, approve, or for good.
enum UlmDome {
    case black, brown, yellow, green, red
    var tones: [UInt32] {
        switch self {
        case .black: [0x4A4640, 0x2B2925, 0x1C1A17]
        case .brown: [0x7A5D4B, 0x5E4536, 0x463226]
        case .yellow: [0xFBCB35, 0xF2B705, 0xD79F00]
        case .green: [0x3F8C5A, 0x2E7548, 0x205735]
        case .red: [0xC93E31, 0xB4291D, 0x8C1D13]
        }
    }
    var stops: [Gradient.Stop] { let t = tones; return [.init(color: Palette.hex(t[0]), location: 0), .init(color: Palette.hex(t[1]), location: 0.58), .init(color: Palette.hex(t[2]), location: 1)] }
    /// Brown changes something, black only looks, and red is for good.
    static func of(_ tool: String) -> UlmDome {
        switch tool {
        case "emptytrash": .red
        case "speedup", "space", "sleep", "apps", "uninstall", "browsers", "startup", "tidy", "pdf", "convert", "rename", "autopilot", "awake", "displayoff": .brown
        default: .black
        }
    }
}

/// Light falls from above. The shadow is a gradient, not a blur, so a page full of keys scrolls freely.
struct UlmDomeCap<G: View>: View {
    let dome: UlmDome, size: CGFloat
    var pressed = false
    var enabled = true
    @ViewBuilder let glyph: G
    var body: some View {
        let thin = size < 40, ring: CGFloat = thin ? 1.5 : 2, drop: CGFloat = thin ? 2 : 3, r = size / 2
        let own = dome == .yellow ? Ulm.picked : nil
        ZStack {
            if enabled && !pressed {
                Circle().fill(RadialGradient(stops: [.init(color: Ulm.dark.opacity(0.35), location: 0.86), .init(color: Ulm.dark.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: r + ring + drop * 1.7))
                    .padding(-ring - drop * 1.7).offset(y: drop)
            }
            Circle().fill(Ulm.rim).padding(-ring - 1)
            Circle().fill(Ulm.recess).padding(-ring)
            if enabled {
                if let own { Circle().fill(own) } else {
                    Circle().fill(RadialGradient(stops: dome.stops, center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: r * 1.75))
                }
                if pressed { Circle().fill(.black.opacity(0.2)) }
            }
            glyph.foregroundStyle(ink(own))
        }
        .frame(width: size, height: size).offset(y: pressed ? 1 : 0)
    }
    private func ink(_ own: Color?) -> AnyShapeStyle {
        if !enabled { return AnyShapeStyle(Skins.tokens.dim) }
        if let own { return AnyShapeStyle(ReadableOn(fill: own, ink: nil)) }
        return AnyShapeStyle(dome == .yellow ? Ulm.dark : Color.white)
    }
}

/// A round key with its name beside it.
struct UlmBeside<L: View>: View {
    let dome: UlmDome, glyph: String
    var size: CGFloat = 28
    var pressed = false
    var enabled = true
    /// The key comes after its name: the answer, at the right.
    var after = false
    @ViewBuilder let label: L
    var body: some View {
        HStack(spacing: 11) {
            if after { label }
            UlmDomeCap(dome: dome, size: size, pressed: pressed, enabled: enabled) { UlmGlyph(glyph, size > 40 ? 22 : 16) }.padding(3)
            if !after { label }
        }
        .foregroundStyle(enabled ? Skins.tokens.ink : Skins.tokens.dim).frame(minHeight: 44).contentShape(Rectangle())
    }
}

/// A tool's key and its name under it. The volume is a knob wherever it appears.
struct UlmTool: View {
    let id: String, title: String
    var pressed = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        if id == "volume" || id == "sound" { VolumeKnob(title: title) }
        else {
            VStack(spacing: 9) {
                UlmDomeCap(dome: .of(id), size: 56, enabled: enabled) { UlmGlyph(id, 24) }
                Text(two).type(.footnote).multilineTextAlignment(.center).foregroundStyle(enabled ? Skins.tokens.ink : Skins.tokens.dim).fixedSize(horizontal: false, vertical: true).accessibilityLabel(title)
            }
            .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
        }
    }
    /// The last word on a line of its own, once a name is too long for one.
    private var two: String {
        guard title.count > 10, let i = title.lastIndex(of: " ") else { return title }
        return title.replacingCharacters(in: i...i, with: "\n")
    }
}

/// How loud the computer is, asked once when a knob appears and remembered while the app is open.
@MainActor private final class Loudness: ObservableObject {
    static let shared = Loudness()
    @Published var by: [String: Double] = [:]
}
/// 0 at the lower left, 10 at the lower right. Until the computer has answered it has no line, and no number.
private struct VolumeKnob: View {
    let title: String
    @EnvironmentObject private var link: MacLink
    @ObservedObject private var loud = Loudness.shared
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let v = loud.by[link.macName]
        VStack(spacing: 9) {
            ZStack {
                Circle().fill(RadialGradient(stops: [.init(color: Ulm.dark.opacity(0.35), location: 0.86), .init(color: Ulm.dark.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: 35)).padding(-7).offset(y: 3)
                Circle().fill(Ulm.rim).padding(-3); Circle().fill(Ulm.recess).padding(-2)
                Circle().fill(Ulm.dark)
                Circle().fill(RadialGradient(colors: [Palette.hex(0x3C3934), Palette.hex(0x262421)], center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 34)).padding(5)
                Circle().strokeBorder(Palette.hex(0x57524A), lineWidth: 1).padding(5)
                if let v { Rectangle().fill(Palette.hex(0xF6F3EB)).frame(width: 2.5, height: 20).offset(y: -15).rotationEffect(.degrees(-140 + 280 * min(max(v, 0), 1))) }
            }
            .frame(width: 56, height: 56)
            Text(v.map { "\(title) \(Int(($0 * 10).rounded()))" } ?? title).type(.footnote).multilineTextAlignment(.center).foregroundStyle(enabled ? Skins.tokens.ink : Skins.tokens.dim)
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
        .task(id: link.session) {
            guard link.phase == .ready, link.ops.contains("toolSound"), link.mayAsk, let d = try? await link.call("toolSound"), let m = d["master"] as? Double else { return }
            loud.by[link.macName] = m
        }
    }
}

// MARK: - Square keys

private struct SquareKey: ViewModifier {
    let down: Bool, first: Bool, last: Bool, enabled: Bool
    func body(content: Content) -> some View {
        let a: CGFloat = first ? 3 : 0, b: CGFloat = last ? 3 : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: a, bottomLeadingRadius: a, bottomTrailingRadius: b, topTrailingRadius: b)
        // neighbors share a line
        content.background {
            ZStack {
                if !enabled { shape.fill(Ulm.recess); shape.strokeBorder(Ulm.rim) }
                else if down {
                    shape.fill(Ulm.down)
                    shape.fill(LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .clear, location: 0.12)], startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(Ulm.glassEdge)
                } else {
                    shape.fill(Ulm.thick).offset(y: 2)
                    shape.fill(LinearGradient(colors: [Ulm.keyTop, Ulm.keyBottom], startPoint: .top, endPoint: .bottom))
                    Rectangle().fill(Ulm.shine).frame(height: 1).padding(.horizontal, 1).frame(maxHeight: .infinity, alignment: .top).padding(.top, 1)
                    shape.strokeBorder(Ulm.edge)
                }
            }
            .padding(.leading, first ? 0 : -1)
        }
    }
}
extension View {
    /// A key's face. The first and the last in a bank get the round corners.
    func squareKey(down: Bool, first: Bool = true, last: Bool = true, enabled: Bool = true) -> some View { modifier(SquareKey(down: down, first: first, last: last, enabled: enabled)) }
}

/// Both ends are named, and the true one is bold.
struct UlmSwitch: View {
    let on: Bool, enabled: Bool
    var body: some View {
        let t = Skins.tokens
        HStack(spacing: 7) {
            Text("off").type(.subheadline.weight(on ? .regular : .bold)).foregroundStyle(on || !enabled ? t.dim : t.ink)
            ZStack(alignment: on ? .trailing : .leading) {
                RoundedRectangle(cornerRadius: 2).fill(enabled ? Palette.hex(0x3A3732) : Ulm.recess)
                RoundedRectangle(cornerRadius: 2).strokeBorder(enabled ? Palette.hex(0x15130F) : Ulm.rim)
                // a ribbed thumb
                HStack(spacing: 3) { ForEach(0..<5, id: \.self) { _ in Rectangle().fill(Palette.hex(0xC6BFB0)).frame(width: 1) } }
                    .frame(width: 24, height: 22).background(Palette.hex(0xF6F3EB)).padding(2)
            }
            .frame(width: 52, height: 26)
            Text("on").type(.subheadline.weight(on ? .bold : .regular)).foregroundStyle(on && enabled ? t.ink : t.dim)
        }
        .animation(.easeOut(duration: 0.1), value: on).fixedSize()
    }
}

// MARK: - UlmHoles that count

/// `across` by `rows` holes, filled from the lower left; a part of a hole fills from its left. The first and the last touch the edges.
struct UlmHoles: View {
    let across: Int, rows: Int, filled: Double
    var mark: Double? = nil
    var body: some View {
        Canvas { g, box in
            let pitch = box.width / (CGFloat(across) - 0.34), r = pitch * 0.33
            for i in 0..<(across * rows) {
                let x = CGFloat(i % across) * pitch, y = CGFloat(rows - 1 - i / across) * pitch
                let all = CGRect(x: x, y: y, width: r * 2, height: r * 2), f = min(max(filled - Double(i), 0), 1)
                if f < 0.999 {
                    let rim = Path(ellipseIn: all.insetBy(dx: 0.4, dy: 0.4))
                    g.fill(rim, with: .color(Ulm.hole)); g.stroke(rim, with: .color(Ulm.holeLine), lineWidth: 0.8)
                }
                if f >= 0.999 { g.fill(Path(ellipseIn: all), with: .color(Ulm.full)) }
                else if f > 0.02 {
                    var part = g
                    part.clip(to: Path(CGRect(x: x, y: y, width: r * 2 * f, height: r * 2)))
                    part.fill(Path(ellipseIn: all), with: .color(Ulm.full))
                }
            }
            // where Triage speaks up: a line between two holes
            if let mark { let x = (CGFloat(mark) * CGFloat(across)).rounded() * pitch - pitch * 0.17; g.fill(Path(CGRect(x: x - 0.75, y: 0, width: 1.5, height: box.height)), with: .color(Skins.tokens.ink)) }
        }
        .aspectRatio((CGFloat(across) - 0.34) / (CGFloat(rows) - 0.34), contentMode: .fit).accessibilityHidden(true)
    }
}
/// Twenty in a row, a twentieth each.
struct UlmHoleRow: View {
    let fraction: Double
    var mark: Double? = nil
    var body: some View { UlmHoles(across: 20, rows: 1, filled: fraction * 20, mark: mark).frame(maxWidth: 420).frame(maxWidth: .infinity, alignment: .leading) }
}
/// Three holes that fill in turn: something is being counted.
struct UlmCounting: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.4, paused: still)) { c in
            UlmHoles(across: 3, rows: 1, filled: still ? 2 : Double(Int(c.date.timeIntervalSinceReferenceDate / 0.4) % 4)).frame(width: 24)
        }
        .frame(height: 24).accessibilityLabel("Working")
    }
}

// MARK: - The glass

extension View {
    /// Charcoal behind a thin lip, with a shadow inside its top edge.
    func ulmGlass() -> some View {
        background {
            let s = RoundedRectangle(cornerRadius: 5)
            ZStack {
                s.fill(Ulm.light).offset(y: 1)
                s.fill(Ulm.glass)
                VStack(spacing: 0) { LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5); Spacer(minLength: 0) }.clipShape(s)
                s.strokeBorder(Ulm.glassEdge)
            }
        }
    }
    /// A piece of the recorder's paper under the line.
    func ulmPaper() -> some View { background(Ulm.paper).clipShape(RoundedRectangle(cornerRadius: 2)).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Ulm.dark.opacity(0.4))) }
}

/// "78", and beside it "bpm" over the word.
struct UlmBpm: View {
    let r: PulseReading, size: CGFloat
    var body: some View {
        let small: CGFloat = size > 40 ? 15 : 13
        HStack(spacing: 7) {
            Text(r.number).font(.hero(size, weight: .regular)).tracking(-size * 0.026).foregroundStyle(Ulm.lit)
            VStack(alignment: .leading, spacing: 0) {
                Text("bpm").font(.hero(small, weight: .regular)).foregroundStyle(Ulm.litDim)
                Text(r.word.lowercased()).font(.hero(small)).foregroundStyle(Ulm.lit)
            }
        }
        .lineLimit(1).fixedSize().accessibilityHidden(true)
    }
}
/// The glass on every page but Home and Heart: the reading, and a short length of paper.
struct UlmMini: View {
    let r: PulseReading, line: AnyView
    var body: some View {
        HStack(spacing: 12) {
            UlmBpm(r: r, size: 34).frame(minWidth: 96, alignment: .leading)
            line.ulmPaper()
        }
        .padding(.leading, 14).padding(.trailing, 8).frame(height: 60).ulmGlass()
    }
}
/// The glass on Home and Heart: the reading and its scale, and whatever goes under them.
struct UlmGlass<C: View>: View {
    let r: PulseReading
    @ViewBuilder let under: C
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                UlmBpm(r: r, size: 44)
                UlmScale(bpm: r.live ? r.bpm : 40).frame(maxWidth: 560)
                Spacer(minLength: 0)
            }
            .padding(.leading, 6).padding(.trailing, 10).padding(.top, 6)
            under
        }
        .padding(8).ulmGlass()
    }
}
/// 40 to 180 beats a minute, and the one orange thing in the whole theme.
struct UlmScale: View {
    let bpm: Double
    var body: some View {
        GeometryReader { box in
            let each = (box.size.width - 20) / 140, at = min(max(bpm, 40), 180), roomy = each >= 1.15
            ZStack(alignment: .topLeading) {
                Canvas { g, size in
                    for v in stride(from: 40, through: 180, by: 5) {
                        let big = v % 20 == 0, x = 10 + CGFloat(v - 40) * each
                        g.fill(Path(CGRect(x: x - 0.5, y: 20, width: 1, height: big ? 14 : v % 10 == 0 ? 10 : 6)), with: .color(big ? Ulm.lit : Ulm.litDim))
                        // the numbers keep their size, so on a narrow phone only every other one has room
                        if big && (roomy || v % 40 == 20) { g.draw(Text("\(v)").font(.hero(11.5, weight: .regular)).foregroundStyle(Ulm.lit), at: CGPoint(x: x, y: 10)) }
                    }
                }
                Rectangle().fill(Ulm.needle).frame(width: 2, height: 25).offset(x: 9 + CGFloat(at - 40) * each, y: 15).animation(.easeOut(duration: 0.6), value: at)
            }
        }
        .frame(height: 42).accessibilityHidden(true)
    }
}
