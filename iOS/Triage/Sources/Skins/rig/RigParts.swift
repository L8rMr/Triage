import SwiftUI

private struct RigFlippedKey: EnvironmentKey { static let defaultValue = false }
/// On a plate that turned pale: ink is dark here, and so is a button.
extension EnvironmentValues { var rigFlipped: Bool { get { self[RigFlippedKey.self] } set { self[RigFlippedKey.self] = newValue } } }

@MainActor enum Rig {
    static let kit = Kit.of("rig")
    static let dark = kit.color("dark") ?? .black, paleDim = kit.color("flippedDim") ?? .gray, off = kit.color("disabled") ?? .gray
    static func font(_ size: CGFloat, _ w: UIFont.Weight) -> Font { Font((Kit.font("Sofia Sans Semi Condensed", size, w) ?? .systemFont(ofSize: size, weight: w)) as CTFont) }
}

struct RigTick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

struct RigButton: View {
    let b: ButtonLook
    @Environment(\.rigFlipped) private var flipped
    var body: some View {
        switch b.kind {
        case .text:
            b.label.type(.body.weight(.bold)).underline(true).foregroundStyle(!b.enabled ? Rig.off : flipped ? Rig.dark : Skins.tokens.ink)
                .opacity(b.pressed ? 0.6 : 1).frame(minHeight: 44).contentShape(Rectangle())
        case .small: small
        default: big
        }
    }
    private var small: some View {
        let t = Skins.tokens, raise = flipped ? Rig.dark : t.button, down = Rig.kit.color("press") ?? raise
        return b.label.type(.body.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(b.enabled ? t.ink : Rig.off)
            .padding(.horizontal, 14).frame(minHeight: 40)
            .background(!b.enabled ? .clear : b.pressed ? down : raise, in: RoundedRectangle(cornerRadius: 4))
            .overlay { if !b.enabled { RoundedRectangle(cornerRadius: 4).strokeBorder(t.track, lineWidth: 1.5) } }
            .contentShape(Rectangle().inset(by: -4))
    }
    private var big: some View {
        let t = Skins.tokens, main = b.kind == .main && !flipped, pale = b.kind == .danger && !flipped
        let fill: Color = main ? t.action : pale ? t.danger! : flipped ? Rig.dark : t.button
        let ink: AnyShapeStyle
        if !b.enabled { ink = AnyShapeStyle(Rig.off) } else if main { ink = AnyShapeStyle(ReadableOn(fill: fill, ink: t.actionInk)) }
        else if pale { ink = AnyShapeStyle(ReadableOn(fill: fill, ink: t.dangerInk)) } else { ink = AnyShapeStyle(t.ink) }
        return b.label.type(.headline).multilineTextAlignment(.center).foregroundStyle(ink)
            .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: b.wide ? .infinity : nil, minHeight: 54)
            .background(b.enabled ? fill : .clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay { if b.pressed { RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.22)) } }
            .overlay { if !b.enabled { RoundedRectangle(cornerRadius: 6).strokeBorder(t.track, lineWidth: 1.5) } }
            .contentShape(Rectangle())
    }
}

/// Twenty blocks, rounded to the nearest 5%, with the mark standing in a gap.
struct RigBlocks: View {
    let m: Meter
    @Environment(\.rigFlipped) private var flipped
    var body: some View {
        let on = flipped ? Rig.dark : Skins.tokens.ink, off = flipped ? Color(white: 0.65) : Skins.tokens.track
        Canvas { g, box in
            let step = box.width / 20, y = (box.height - 10) / 2, full = Int((min(max(m.fraction, 0), 1) * 20).rounded())
            let at = m.mark.map { Int((min(max($0, 0), 1) * 20).rounded()) } ?? -9
            for i in 0..<20 {
                var r = CGRect(x: CGFloat(i) * step, y: y, width: max(1, step - 2), height: 10)
                // a little plate on either side of the mark
                if i == at { r.origin.x += 1.5; r.size.width = max(0.5, r.width - 1.5) }
                if i == at - 1 { r.size.width = max(0.5, r.width - 1.5) }
                g.fill(Path(r), with: .color(i < full ? on : off))
            }
            if at >= 0 { g.fill(Path(CGRect(x: CGFloat(at) * step - 2, y: y - 4, width: 2, height: 18)), with: .color(on)) }
        }
        .frame(height: 18).accessibilityHidden(true)
    }
}

/// Digits `cap` tall, and only that tall: they're read from across the room, so they don't grow with the reader's text.
struct RigDigits: View {
    let text: String, cap: CGFloat
    var body: some View {
        let one = Kit.font("Sofia Sans Extra Condensed", 100, .heavy, digits: true) ?? UIFont.systemFont(ofSize: 100, weight: .heavy)
        let f = one.withSize(100 * cap / one.capHeight)
        Text(text).font(Font(f as CTFont)).lineLimit(1).fixedSize()
            .offset(y: f.capHeight - f.ascender).frame(height: cap, alignment: .top)
            .alignmentGuide(.lastTextBaseline) { _ in cap }.alignmentGuide(.firstTextBaseline) { _ in cap }
    }
}
struct RigNumber: View {
    let value: String, unit: String, cap: CGFloat
    var word: String? = nil
    @Environment(\.rigFlipped) private var flipped
    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: cap > 60 ? 10 : 5) {
            RigDigits(text: value, cap: cap)
            if !unit.isEmpty { Text(unit).type(cap > 60 ? .headline.weight(.medium) : .footnote).foregroundStyle(flipped ? Rig.paleDim : Color.quiet).lineLimit(1) }
            if let word { Spacer(minLength: 8); Text(word).type(.title).lineLimit(1) }
        }
    }
}

/// A plate that turns pale when what's on it is past its mark.
struct RigPlate<C: View>: View {
    var flip = false
    var across: CGFloat = 14, down: CGFloat = 8
    @ViewBuilder let content: C
    var body: some View {
        let t = Skins.tokens
        content.padding(.horizontal, across).padding(.vertical, down).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .foregroundStyle(flip ? Rig.dark : t.ink).background(flip ? t.ink : t.surface)
            .environment(\.rigFlipped, flip).contentShape(Rectangle())
    }
}
/// Plates, butted together with thin seams.
struct RigDeck<C: View>: View {
    @ViewBuilder let content: C
    var body: some View { VStack(spacing: 2) { content }.clipShape(RoundedRectangle(cornerRadius: 7)) }
}

struct RigStrip: View {
    let p: PulseReading
    let line: (CGFloat) -> AnyView
    var body: some View {
        RigPlate(flip: p.live && p.bpm >= 140, down: 4) {
            HStack(spacing: 12) {
                line(40)
                Text("\(p.number) bpm").type(.headline.monospacedDigit()).fixedSize()
                Text(p.live ? p.word : "No reading").type(p.bpm >= 100 ? .footnote.weight(.bold) : .footnote).fixedSize()
            }
            .lineLimit(1)
        }
        .fixedSize(horizontal: false, vertical: true).clipShape(RoundedRectangle(cornerRadius: 7))
    }
}

struct RigKey: View {
    let a: RoundLook
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let t = Skins.tokens
        VStack(spacing: 5) {
            Icon(a.icon, on: a.on).font(.system(size: 22)).foregroundStyle(a.on ? Rig.dark : enabled ? t.ink : Rig.off)
                .frame(maxWidth: a.pinned ? .infinity : 64).frame(height: a.pinned ? 60 : 50)
                .background(a.on ? t.accent : enabled ? t.button : .clear, in: RoundedRectangle(cornerRadius: 6))
                .overlay { if !enabled { RoundedRectangle(cornerRadius: 6).strokeBorder(t.track, lineWidth: 1.5) } }
            Text(a.title).type(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).foregroundStyle(t.ink)
        }
        .frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}

/// A reading in a row: picture, name, twenty blocks, number.
struct RigLevel: View {
    let title: String, icon: String, value: String, meter: Meter
    var who = ""
    var body: some View {
        RigPlate(flip: meter.tone == .warn, down: 5) {
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { name.frame(width: 102, alignment: .leading); RigBlocks(m: meter).frame(width: 92); Spacer(minLength: 0); number }
                    VStack(alignment: .leading, spacing: 6) { HStack(spacing: 8) { name; Spacer(minLength: 0); number }; RigBlocks(m: meter) }
                    VStack(alignment: .leading, spacing: 6) { name; number; RigBlocks(m: meter) }
                }
                if !who.isEmpty { Text(who).type(.footnote).opacity(0.85).multilineTextAlignment(.leading) }
            }
            .frame(minHeight: 36)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(spoken)
    }
    private var spoken: String {
        let mark = meter.mark.map { "Triage speaks up at \(Int($0 * 100)) percent" } ?? ""
        return [value, who, mark].filter { !$0.isEmpty }.joined(separator: ". ")
    }
    private var name: some View { HStack(spacing: 14) { Icon(icon).type(.body).frame(width: 20); Text(title).type(.body.weight(.bold)).lineLimit(1).fixedSize() } }
    @ViewBuilder private var number: some View {
        let r = ReadingParts(value)
        if r.number.isEmpty { Text(value).type(.headline) } else { RigNumber(value: r.number, unit: r.short, cap: 20).fixedSize() }
    }
}

/// The heart, readable from across the room.
struct RigGiant: View {
    let p: PulseReading
    let side: String?
    var body: some View {
        RigPlate(flip: p.live && p.bpm >= 140, across: 16, down: 0) {
            VStack(alignment: .leading, spacing: 13) {
                HStack { Text("Heart").type(.headline); Spacer(minLength: 8); if let side { Text(side).type(.footnote).opacity(0.85).lineLimit(1) } }
                ViewThatFits(in: .horizontal) {
                    RigNumber(value: p.number, unit: "bpm", cap: 134, word: p.word)
                    RigNumber(value: p.number, unit: "bpm", cap: 96, word: p.word)
                    VStack(alignment: .leading, spacing: 8) { RigNumber(value: p.number, unit: "bpm", cap: 96); Text(p.word).type(.title) }
                }
            }
            .padding(.top, 9).padding(.bottom, 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(p.live ? "Heart, \(p.number) beats per minute, \(p.word.lowercased())" : "Heart, no reading")
    }
}
