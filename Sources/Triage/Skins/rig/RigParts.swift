import SwiftUI
import AppKit

private struct RigPaleKey: EnvironmentKey { static let defaultValue = false }
private struct RigBareKey: EnvironmentKey { static let defaultValue = false }
private struct RigStepKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// On a plate that turned pale: ink is dark here, and so is a button.
    var rigPale: Bool { get { self[RigPaleKey.self] } set { self[RigPaleKey.self] = newValue } }
    /// A field on the window itself: a plate with no edge until you're in it.
    var rigBare: Bool { get { self[RigBareKey.self] } set { self[RigBareKey.self] = newValue } }
    /// On a raised dialog, where a button is a step up again.
    var rigUp: Bool { get { self[RigStepKey.self] } set { self[RigStepKey.self] = newValue } }
}

enum Rig {
    static let kit = Kit.of("rig")
    static let seam = kit.color("seam"), plate = kit.color("plate"), raise = kit.color("raise"), over = kit.color("over"), press = kit.color("press"), hover = kit.color("hover")
    static let off = kit.color("empty"), edge = kit.color("edge"), ink = kit.color("ink"), dim = kit.color("dim"), gone = kit.color("disabled")
    static let dark = Color(kit: "#1A1D20"), paleDim = Color(kit: "#3C4145")
    static let lights: [(name: String, hex: String)] = [("Amber", "FFC04A"), ("Coral", "FF9478"), ("Pink", "FF9AC9"), ("Violet", "BFAEFF"), ("Blue", "86BEFF"), ("Aqua", "62D8D2"), ("Green", "85DD88"), ("White", "F6F3EC")]

    static func font(_ size: CGFloat, _ w: Font.Weight = .medium) -> Font {
        let name = [Font.Weight.bold, .heavy, .black].contains(w) ? "SofiaSansSemiCondensed-Bold" : w == .semibold ? "SofiaSansSemiCondensed-SemiBold" : "SofiaSansSemiCondensed-Medium"
        return KitFont.font(name, size * Face.scale)
    }
    /// "268 GB" as "268" and "GB".
    static func cut(_ s: String) -> (String, String) {
        let n = String(s.prefix { $0.isNumber || $0 == "." || $0 == "," })
        return (n, s.dropFirst(n.count).trimmingCharacters(in: .whitespaces))
    }
    /// A reading as its number and the few words after it.
    static func parts(_ r: Reading) -> (String, String) {
        let (n, u) = cut(r.amount)
        guard !n.isEmpty else { return (r.amount, r.past ?? "") }
        let unit: String
        switch r.id {
        case "memory": unit = r.rest.replacingOccurrences(of: "used of", with: "of")
        case "storage": unit = u + " free"
        default: unit = u
        }
        return (n, unit + (r.past.map { ", " + $0 } ?? ""))
    }
}

/// Digits you can read from across the room, `cap` points tall.
struct RigDigits: View {
    let text: String, cap: CGFloat
    var body: some View { TightDigits(text, "SofiaSansExtraCondensed-ExtraBold", cap: cap) }
}
struct RigNumber: View {
    let value: String, unit: String, cap: CGFloat
    @Environment(\.rigPale) private var pale
    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: cap > 60 ? 8 : 5) {
            RigDigits(text: value, cap: cap)
            if !unit.isEmpty { Text(unit).font(Rig.font(cap > 60 ? 18 : 16)).foregroundStyle(pale ? Rig.paleDim : Rig.dim).lineLimit(1) }
        }
    }
}

/// A working surface. Past its mark it turns pale, with dark words: louder than any color, and it works in every light.
struct RigPlate<C: View>: View {
    var pale = false
    var across: CGFloat = 16, down: CGFloat = 12
    var align: Alignment = .topLeading
    @ViewBuilder let content: C
    var body: some View {
        content.padding(.horizontal, across).padding(.vertical, down).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: align)
            .foregroundStyle(pale ? Rig.dark : Rig.ink).background(pale ? Rig.ink : Rig.plate)
            .environment(\.rigPale, pale).environment(\.onRaised, true)
    }
}
/// The same plate, pressed: it lights up under the pointer.
struct RigPress<C: View>: View {
    var pale = false
    var across: CGFloat = 16, down: CGFloat = 12
    let go: () -> Void
    @ViewBuilder let content: C
    @State private var hover = false
    var body: some View {
        Button(action: go) {
            content.padding(.horizontal, across).padding(.vertical, down).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .foregroundStyle(pale ? Rig.dark : Rig.ink).background(pale ? Rig.ink : hover ? Rig.hover : Rig.plate)
                .environment(\.rigPale, pale).environment(\.onRaised, true).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
    }
}
extension View {
    /// Plates butted together make a deck: round only at its corners, the window showing in the seams.
    func rigDeck() -> some View { clipShape(RoundedRectangle(cornerRadius: 6)) }
}

/// Twenty blocks, to the nearest 5%, with the mark standing in a gap.
struct RigBlocks: View {
    let value: Double
    var mark: Double? = nil
    @Environment(\.rigPale) private var pale
    var body: some View {
        let on = pale ? Rig.dark : Rig.ink, off = pale ? Color(kit: "#A9A69F") : Rig.off
        Canvas { g, box in
            let step = box.width / 20, y = (box.height - 10) / 2, full = Int((min(max(value, 0), 1) * 20).rounded())
            let at = mark.map { Int((min(max($0, 0), 1) * 20).rounded()) } ?? -9
            for i in 0..<20 {
                var r = CGRect(x: CGFloat(i) * step, y: y, width: max(1, step - 2), height: 10)
                if i == at { r.origin.x += 2; r.size.width = max(0.5, r.width - 2) }
                if i == at - 1 { r.size.width = max(0.5, r.width - 1) }
                g.fill(Path(r), with: .color(i < full ? on : off))
            }
            if at >= 0 { g.fill(Path(CGRect(x: min(CGFloat(at) * step - 1.5, box.width - 2), y: y - 4, width: 2, height: 18)), with: .color(on)) }
        }
        .frame(height: 18).accessibilityHidden(true)
    }
}

/// A plain bar, for how one thing compares with the biggest.
struct RigBar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in Rectangle().fill(Rig.ink).frame(width: max(2, g.size.width * min(max(value, 0), 1))) }.frame(height: 9).accessibilityHidden(true)
    }
}

/// A key on the keyboard.
struct RigKeycap: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(Rig.font(14, .bold)).foregroundStyle(Rig.ink).padding(.horizontal, 6).frame(minWidth: 22, minHeight: 21).padding(.bottom, 1.5)
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Rig.edge, lineWidth: 1.5) }
            .overlay(alignment: .bottom) { Rectangle().fill(Rig.edge).frame(height: 1.5).padding(.horizontal, 3).padding(.bottom, 1.5) }
            .fixedSize().accessibilityHidden(true)
    }
}

struct RigTick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

/// Everything a deck of plates needs that a page's card can't know by itself: whether it's already on one.
struct RigCard: View {
    let content: AnyView, p: CardParts
    @Environment(\.onRaised) private var raised
    var body: some View {
        switch p.kind {
        case .row: content.overlay(alignment: .bottom) { Rectangle().fill(raised ? Rig.seam : Rig.raise).frame(height: 2).offset(y: 1) }
        case .cell, .need: content.environment(\.onRaised, true).background(Rig.raise, in: RoundedRectangle(cornerRadius: 6))
        case .float:
            content.environment(\.onRaised, true).environment(\.rigUp, true).background(Rig.raise, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Rig.edge, lineWidth: 1.5)).shadow(color: .black.opacity(0.5), radius: 16, y: 12)
        default:
            // a plate on a plate would be nothing but a line around it: a seam says where the next part starts
            if raised { content.overlay(alignment: .bottom) { Rectangle().fill(Rig.seam).frame(height: 2).padding(.horizontal, -20).offset(y: 9) } }
            else { content.padding(.horizontal, p.inset == 0 ? 16 : 0).padding(.vertical, p.kind == .group ? 6 : 0).environment(\.onRaised, true).background(Rig.plate).rigDeck() }
        }
    }
}

struct RigButton: View {
    let p: ButtonParts
    @Environment(\.rigPale) private var pale
    @Environment(\.rigUp) private var up
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4), h: CGFloat = (p.large ? 44 : p.small ? 28 : 34).d
        if p.kind == .quiet {
            p.label.font(Rig.font(p.small ? 16 : 18, .bold)).foregroundStyle(!p.on ? Rig.gone : pale ? Rig.dark : Rig.ink).underline(true, color: (pale ? Rig.dark : Rig.ink).opacity(p.hover ? 1 : 0.45)).lineLimit(1)
        } else {
            p.label.font(Rig.font(p.small ? 16 : 18, .bold)).lineLimit(1).foregroundStyle(ink).padding(.horizontal, p.small ? 11 : p.large ? 18 : 14).frame(minHeight: h)
                .background(fill, in: shape)
                .overlay { if !p.on { shape.strokeBorder(Rig.off, lineWidth: 1.5) } }
                .overlay { if p.focused { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.accent, lineWidth: 3).padding(-6) } }
        }
    }
    private var main: Bool { p.kind == .main && !pale }
    private var ink: Color { !p.on ? Rig.gone : main ? Theme.onButton : Rig.ink }
    private var fill: Color {
        guard p.on else { return .clear }
        if main { return p.pressed ? Theme.button.opacity(0.8) : Theme.button }
        if pale { return p.pressed ? Rig.press : p.hover ? Rig.raise : Rig.dark }
        return p.pressed ? Rig.press : p.hover ? (up ? Rig.edge.opacity(0.6) : Rig.over) : up ? Rig.off : Rig.raise
    }
}

struct RigField: View {
    let content: AnyView, focused: Bool
    @Environment(\.rigBare) private var bare
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        content.padding(.horizontal, 10).frame(minHeight: (bare ? 32 : 34).d).background(bare ? Rig.plate : Rig.seam, in: shape)
            .overlay { if focused { shape.strokeBorder(Theme.accent, lineWidth: 3) } else if !bare { shape.strokeBorder(Rig.edge, lineWidth: 1.5) } }
    }
}

struct RigSlide: View {
    let p: SlideParts
    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width - 12, 1), x = w * p.value
            ZStack(alignment: .leading) {
                Rectangle().fill(Rig.off).frame(height: 6)
                Rectangle().fill(p.enabled ? Theme.accent : Rig.off).frame(width: x + 6, height: 6)
                RoundedRectangle(cornerRadius: 3).fill(p.enabled ? Rig.ink : Rig.gone).frame(width: 12, height: p.small ? 18 : 24).offset(x: x)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { p.move(($0.location.x - 6) / w) })
        }
        .frame(height: p.small ? 20 : 26)
    }
}

/// One line about one thing: picture, name, number, twenty blocks, who's behind it.
struct RigLine: View {
    let r: Reading
    @Environment(\.narrow) private var narrow
    var body: some View {
        let icon = OpenReading.icon(r.id), n = Rig.parts(r), pale = r.past != nil
        HStack(spacing: 14) {
            Icon(kit: icon.kit, icon.symbol, size: 20)
            Text(r.name).font(Rig.font(18, .bold)).lineLimit(1).frame(width: 82, alignment: .leading)
            RigNumber(value: n.0, unit: n.1, cap: 23).frame(width: 178, alignment: .leading)
            RigBlocks(value: r.value, mark: r.mark).frame(minWidth: 100, maxWidth: 260)
            if !narrow { Text(r.who).font(Rig.font(16)).foregroundStyle(pale ? Rig.paleDim : Rig.dim).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) } else { Spacer(minLength: 0) }
            Icon("chevron.right", size: 14)
        }
        .foregroundStyle(pale ? Rig.dark : Rig.ink).environment(\.rigPale, pale)
        .frame(minHeight: 46.d)
        .background { if pale { Rig.ink.padding(.horizontal, -16) } }
        .overlay(alignment: .bottom) { Rectangle().fill(Rig.seam).frame(height: 2).padding(.horizontal, -16).offset(y: 1) }
        .padding(.bottom, 2)
    }
}

struct RigQuestion: View {
    let q: Question, close: () -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        VStack(alignment: .leading, spacing: 16) {
            Text(q.title).font(Rig.font(32, .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !q.rows.isEmpty {
                VStack(spacing: 2) {
                    ForEach(q.rows) { r in
                        let n = Rig.cut(r.amount)
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.name).font(Rig.font(18, .bold))
                                if !r.note.isEmpty { Text(r.note).font(Rig.font(16)).foregroundStyle(Rig.dim).fixedSize(horizontal: false, vertical: true) }
                            }
                            Spacer(minLength: 12)
                            RigNumber(value: n.0, unit: n.1, cap: 23).fixedSize()
                        }
                        .padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 50).background(Rig.plate)
                    }
                }
                .rigDeck()
            }
            if !q.text.isEmpty { Text(q.text).font(Rig.font(18)).fixedSize(horizontal: false, vertical: true) }
            if !q.list.isEmpty {
                ScrollView { Text(q.list).font(Rig.font(16)).foregroundStyle(Rig.dim).frame(maxWidth: .infinity, alignment: .leading).padding(12) }.frame(maxHeight: 130).background(Rig.seam, in: RoundedRectangle(cornerRadius: 4))
            }
            HStack(spacing: 10) {
                Spacer()
                Button(q.cancel, action: close).keyboardShortcut(.cancelAction)
                ForEach(q.answers.indices, id: \.self) { i in
                    if i == q.answers.count - 1 { Button(q.answers[i].label, action: q.answers[i].run).buttonStyle(.main).keyboardShortcut(.defaultAction) }
                    else { Button(q.answers[i].label, action: q.answers[i].run) }
                }
            }
            .controlSize(.large)
        }
        .padding(24).frame(width: 560).fixedSize(horizontal: false, vertical: true).foregroundStyle(Rig.ink)
        .environment(\.rigUp, true)
        .background(Rig.raise, in: shape).overlay(shape.strokeBorder(Rig.edge, lineWidth: 2)).shadow(color: .black.opacity(0.5), radius: 30, y: 24)
    }
}

/// The heart over 24 hours, in the player's light, with its highest moment marked.
struct RigDay: View {
    let day: HomeModel.Day
    var body: some View {
        Canvas { g, s in
            let runs = day.runs(48), all = runs.flatMap { $0 }
            guard all.count > 2 else { return }
            let lo = min(55, all.map(\.bpm).min() ?? 55), hi = max(115, day.peak), h = Double(s.height)
            func y(_ b: Double) -> CGFloat { CGFloat(h - 4 - (b - lo) / (hi - lo) * (h - 10)) }
            func x(_ v: Double) -> CGFloat { 2 + CGFloat(v) * (s.width - 8) }
            g.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(day.average))); $0.addLine(to: CGPoint(x: s.width, y: y(day.average))) }, with: .color(Rig.off), style: StrokeStyle(lineWidth: 1.5, dash: [2, 5]))
            var p = Path()
            for run in runs {
                for (i, q) in run.enumerated() {
                    let to = CGPoint(x: x(q.x), y: y(q.bpm))
                    if i == 0 { p.move(to: to); continue }
                    let from = CGPoint(x: x(run[i - 1].x), y: y(run[i - 1].bpm)), mid = (from.x + to.x) / 2
                    p.addCurve(to: to, control1: CGPoint(x: mid, y: from.y), control2: CGPoint(x: mid, y: to.y))
                }
            }
            g.stroke(p, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if let top = all.max(by: { $0.bpm < $1.bpm }) { g.fill(Path(ellipseIn: CGRect(x: x(top.x) - 4.5, y: y(top.bpm) - 4.5, width: 9, height: 9)), with: .color(Rig.ink)) }
        }
        .accessibilityHidden(true)
    }
}
