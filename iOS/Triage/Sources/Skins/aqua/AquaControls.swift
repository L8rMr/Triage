import SwiftUI

struct AquaButton: View {
    let b: ButtonLook
    @Environment(\.aquaNight) private var night
    /// Someone's own color for buttons wins over the blue.
    private var blue: LinearGradient {
        let m = ThemeModel.shared
        guard let c = m.color("buttons") ?? m.color("all") else { return Aq.blue }
        return LinearGradient(stops: [.init(color: c.mix(with: .white, by: 0.35), location: 0), .init(color: c.mix(with: .white, by: 0.1), location: 0.49), .init(color: c, location: 0.5), .init(color: c.mix(with: .black, by: 0.1), location: 1)], startPoint: .top, endPoint: .bottom)
    }
    var body: some View {
        switch b.kind {
        case .text, .small: small
        default: big
        }
    }
    /// A verb in a row: a small white button.
    private var small: some View {
        b.label.type(.subheadline.weight(.bold)).aqPressed().lineLimit(b.kind == .small ? 1 : 2).multilineTextAlignment(.center)
            .foregroundStyle(!b.enabled ? Palette.hex(0x6B6B6B) : b.destructive ? Color.coral : Palette.hex(0x1C2430))
            .padding(.horizontal, 12).padding(.vertical, 4).frame(minHeight: 34)
            .background { face(b.enabled ? Aq.white : Aq.off, b.enabled ? Palette.hex(0x8E96A0) : Palette.hex(0x9A9A9A), 7, 1, b.enabled ? 0.45 : 0, 0.8) }
            .padding(.vertical, b.kind == .text ? 5 : 1).contentShape(Rectangle().inset(by: -4))
    }
    private var big: some View {
        let call = b.answer != nil, dark = b.enabled && (b.kind != .soft || night || call)
        let fill: LinearGradient = !b.enabled ? Aq.off : b.answer == true ? Aq.green : b.answer == false || b.kind == .danger ? Aq.red : b.kind == .main ? blue : night ? Aq.gray : Aq.white
        let ink: Color = !b.enabled ? Palette.hex(0x6B6B6B) : dark ? .white : b.destructive ? .coral : Palette.hex(0x1C2430)
        return b.label.type(call ? .title : .title3).multilineTextAlignment(.center)
            .shadow(color: dark ? .black.opacity(0.55) : .white.opacity(0.85), radius: 0, y: dark ? -1 : 1).foregroundStyle(ink)
            .padding(.horizontal, 14).padding(.vertical, 8).frame(maxWidth: b.wide ? .infinity : nil, minHeight: call ? 57 : 47)
            .background { face(fill, !b.enabled ? Palette.hex(0x9A9A9A) : dark ? Color.black.opacity(0.75) : Palette.hex(0x8E96A0), 10, dark ? 2 : 1, b.enabled ? 0.45 : 0, dark ? 0.28 : 0.8) }
            .contentShape(Rectangle())
    }
    private func face(_ fill: LinearGradient, _ edge: Color, _ r: CGFloat, _ wide: CGFloat, _ light: Double, _ below: Double) -> some View {
        AquaGel(fill: fill, edge: edge, r: r, wide: wide, light: light, below: below).overlay { if b.pressed { RoundedRectangle(cornerRadius: r, style: .continuous).fill(Color.black.opacity(0.28)) } }
    }
}

/// The sliding switch with its words.
struct AquaSwitch: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous), font = Font.custom("Helvetica-Bold", fixedSize: 16)
        ZStack(alignment: .leading) {
            Rectangle().fill(aqShine((0, 0xDCDCDC), (1, 0xFFFFFF)))
            Rectangle().fill(Aq.blue).frame(width: on ? 94 : 40)
            Text("ON").font(font).aqRaised().foregroundStyle(.white).offset(x: on ? 14 : -40)
            Text("OFF").font(font).foregroundStyle(Palette.hex(0x5F5F5F)).fixedSize().offset(x: on ? 104 : 50)
            AquaGel(fill: Aq.white, edge: Palette.hex(0x868E98), r: 5, light: 0.9).frame(width: 41, height: 27).offset(x: on ? 53 : 0)
        }
        .frame(width: 94, height: 27, alignment: .leading).clipShape(shape).overlay(shape.strokeBorder(Palette.hex(0x7D8792), lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight).animation(still ? nil : .easeInOut(duration: 0.18), value: on)
    }
}

struct AquaRound: View {
    let look: RoundLook
    @Environment(\.isEnabled) private var enabled
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 57
    var body: some View {
        VStack(spacing: 6) {
            AquaTile(name: look.icon, side: min(size, 76))
            Text(look.title).type(.caption.weight(.bold)).aqPressed().multilineTextAlignment(.center).foregroundStyle(Palette.hex(0x1E2733)).fixedSize(horizontal: false, vertical: true)
        }
        .opacity(enabled ? 1 : 0.45).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// An alert: deep blue glass in the middle of the screen, the likely answer on the right.
struct AquaAlert: View {
    let d: DialogLook
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            Skins.tokens.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(d.title).type(.title3).aqRaised().fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                // some messages bring dark words of their own: all white here
                if let m = d.message { DialogScroll { m.type(.subheadline).frame(maxWidth: .infinity).brightness(1) } }
                if let f = d.fields { f.multilineTextAlignment(.leading).padding(.vertical, 4) }
                DialogButtons(d.buttons).padding(.top, 8)
            }
            .multilineTextAlignment(.center).foregroundStyle(.white).environment(\.aquaNight, true)
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 12).frame(maxWidth: 330)
            .background {
                ZStack(alignment: .top) {
                    aqShine((0, 0x33466F), (1, 0x1D2C52))
                    Ellipse().fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom)).frame(height: 80).padding(.horizontal, -50).offset(y: -46)
                }
                .clipShape(shape)
            }
            .overlay(shape.strokeBorder(Palette.hex(0xC9D2E2), lineWidth: 2)).shadow(color: .black.opacity(0.5), radius: 14, y: 8).padding(24)
        }
    }
}
