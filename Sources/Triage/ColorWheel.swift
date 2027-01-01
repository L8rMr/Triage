import SwiftUI

/// A color wheel: around is the hue, out from the middle is how strong, and the bar under it is how bright. Shared by the Mac and iPhone apps.
/// `done` is called when you let go, not while you drag: a new color redraws the whole app.
struct ColorWheel: View {
    var size: CGFloat = 168
    let ink: Color, edge: Color
    let done: (String) -> Void
    @State private var hue: Double
    @State private var strong: Double
    @State private var bright: Double
    @State private var typed: String

    init(_ hex: String, size: CGFloat = 168, ink: Color, edge: Color, done: @escaping (String) -> Void) {
        self.size = size; self.ink = ink; self.edge = edge; self.done = done
        let c = RGB(hex) ?? RGB(0x2F, 0x8F, 0xC8), h = Self.hsv(c)
        _hue = State(initialValue: h.h); _strong = State(initialValue: h.s); _bright = State(initialValue: h.v); _typed = State(initialValue: c.hex)
    }

    static func hsv(_ c: RGB) -> (h: Double, s: Double, v: Double) {
        let r = Double(c.r) / 255, g = Double(c.g) / 255, b = Double(c.b) / 255, hi = max(r, g, b), d = hi - min(r, g, b)
        guard d > 0 else { return (0, 0, hi) }
        let h = hi == r ? (g - b) / d : hi == g ? (b - r) / d + 2 : (r - g) / d + 4
        return ((h / 6 + 1).truncatingRemainder(dividingBy: 1), d / hi, hi)
    }
    static func rgb(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        func part(_ n: Double) -> Int { let k = (n + h * 6).truncatingRemainder(dividingBy: 6); return Int(((v - v * s * max(0, min(k, 4 - k, 1))) * 255).rounded()) }
        return RGB(part(5), part(3), part(1))
    }
    private var now: RGB { Self.rgb(hue, strong, bright) }
    private func paint(_ c: RGB) -> Color { Color(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255) }
    private func letGo() { typed = now.hex; done(now.hex) }

    private func dot(_ c: RGB) -> some View {
        Circle().fill(paint(c)).frame(width: 20, height: 20).overlay(Circle().strokeBorder(.white, lineWidth: 2.5)).overlay(Circle().stroke(.black.opacity(0.55), lineWidth: 1)).allowsHitTesting(false)
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(AngularGradient(colors: stride(from: 0.0, through: 1.0, by: 1.0 / 12).map { paint(Self.rgb($0.truncatingRemainder(dividingBy: 1), 1, 1)) }, center: .center))
                Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: size / 2))
                Circle().fill(.black.opacity(1 - bright))
                Circle().strokeBorder(edge, lineWidth: 1)
                dot(now).offset(x: CGFloat(cos(hue * 2 * .pi) * strong) * size / 2, y: CGFloat(sin(hue * 2 * .pi) * strong) * size / 2)
            }
            .frame(width: size, height: size).contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let x = Double(g.location.x / size * 2 - 1), y = Double(g.location.y / size * 2 - 1)
                strong = min(1, (x * x + y * y).squareRoot())
                if strong > 0.02 { hue = (atan2(y, x) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1) }
                if bright < 0.06 { bright = 1 }                 // from black, every hue would still be black
            }.onEnded { _ in letGo() })
            .accessibilityElement().accessibilityLabel("Color wheel").accessibilityValue("#" + now.hex)
            .accessibilityAdjustableAction { d in hue = (hue + (d == .increment ? 1 : -1) / 24.0 + 1).truncatingRemainder(dividingBy: 1); letGo() }
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: [.black, paint(Self.rgb(hue, strong, 1))], startPoint: .leading, endPoint: .trailing)).overlay(Capsule().strokeBorder(edge, lineWidth: 1)).frame(height: 16)
                dot(now).offset(x: CGFloat(bright) * (size - 20))
            }
            .frame(width: size, height: 24).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in bright = min(1, max(0, Double((g.location.x - 10) / (size - 20)))) }.onEnded { _ in letGo() })
            .accessibilityElement().accessibilityLabel("Brightness").accessibilityValue("\(Int(bright * 100))%")
            .accessibilityAdjustableAction { d in bright = min(1, max(0, bright + (d == .increment ? 0.05 : -0.05))); letGo() }
            HStack(spacing: 6) {
                Text("#").foregroundStyle(ink.opacity(0.7))
                TextField("2F8FC8", text: $typed).textFieldStyle(.plain).frame(width: 84)
                    #if os(iOS)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    #endif
                    .onSubmit {
                        guard let c = RGB(typed), typed.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).count == 6 else { typed = now.hex; return }
                        let h = Self.hsv(c); hue = h.h; strong = h.s; bright = h.v; typed = c.hex; done(c.hex)
                    }
                    .accessibilityLabel("Color code, six letters or numbers")
            }
            .font(.system(size: 13, design: .monospaced)).foregroundStyle(ink)
            .padding(.horizontal, 10).padding(.vertical, 6).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(edge, lineWidth: 1))
        }
        .frame(width: size)
    }
}
