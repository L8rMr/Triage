import SwiftUI
import AppKit

/// The look themes had before skins: macOS's own controls, tinted and boxed by ThemeKit's switches. It keeps a theme working
/// until its own skin arrives, and goes when the last one has.
protocol EarlierLook: Skin {}

private var earlier: [String: Palette] = [:]

extension EarlierLook {
    private var theme: AppTheme { AppTheme.all.first { $0.id == id } ?? AppTheme.all[0] }
    var palette: Palette {
        if let p = earlier[id] { return p }
        let p = Palette(theme); earlier[id] = p
        return p
    }
    var metrics: Metrics { var m = Metrics(); m.radius = theme.radius; m.buttonRadius = theme.radius; m.fieldRadius = min(9, theme.radius); m.top = 36; return m }
    var native: Bool { true }
    var systemFrame: Bool { !ThemeStore.shared.usesCustomChrome }
    var ownFrame: Bool { ![.vitalos, .apple].contains(theme.chrome) }
    var glows: Bool { theme.glow != nil }

    func font(_ size: CGFloat, _ weight: Font.Weight, _ design: Font.Design) -> Font {
        let t = theme, s = size * t.fontScale * Face.scale
        if design == .monospaced, let m = t.mono { return .custom(m, size: s).weight(weight) }
        if let f = t.font {
            if [Font.Weight.semibold, .bold, .heavy, .black].contains(weight), let b = t.boldFont { return .custom(b, size: s) }
            return .custom(f, size: s).weight(weight)
        }
        return .system(size: s, weight: weight, design: design)
    }
    func pulse(_ place: PulseStyle.Place) -> PulseStyle { var s = PulseStyle(); s.old = 0.35; s.halo = true; s.dot = 1.25; return s }

    @MainActor func backdrop() -> AnyView { AnyView(ThemeBackdrop(theme: theme)) }
    @MainActor func veil() -> AnyView? { theme.backdrop == .scanlines ? AnyView(Scanlines()) : nil }

    @MainActor func heading(_ text: String, note: String?) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 2) {
            Text(text.uppercased()).font(.ui(size: 11, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
            if let note { Text(note).font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        })
    }
    @MainActor func card(_ content: AnyView, _ p: CardParts) -> AnyView {
        if p.kind == .row { return AnyView(content.overlay(alignment: .bottom) { Hairline() }) }
        return AnyView(content.padding(.horizontal, p.kind == .table && p.inset == 0 ? 14 : 0).modifier(ThemedCard(radius: p.radius)))
    }
    @MainActor func row(_ content: AnyView, _ p: RowParts) -> AnyView {
        AnyView(content.background(p.selected ? Theme.accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: min(6, theme.radius), style: .continuous)))
    }
    @MainActor func column(_ p: ColumnParts) -> AnyView {
        AnyView(HStack(spacing: 3) {
            Text(p.title.uppercased()).kerning(0.6).lineLimit(1).minimumScaleFactor(0.7)
            if p.sorted { Image(systemName: p.ascending ? "chevron.up" : "chevron.down").font(.ui(size: 8, weight: .bold)) }
        }
        .font(.ui(size: 10, weight: .semibold)).foregroundStyle(p.sorted ? Color.primary : Color.secondary))
    }
    @MainActor func field(_ content: AnyView, focused: Bool) -> AnyView { AnyView(content.padding(.horizontal, 10).padding(.vertical, 7).modifier(ThemedCard(radius: 9))) }
    @MainActor func meter(_ p: MeterParts) -> AnyView {
        let fill = p.tone == .reading || p.tone == .progress ? Theme.accent : p.tone == .heat ? palette.heat : palette.strain
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(fill).frame(width: max(3, g.size.width * p.value))
                if let m = p.mark { Rectangle().fill(.secondary).frame(width: 2, height: 11).offset(x: g.size.width * min(max(m, 0), 1) - 1) }
            }
        }
        .frame(height: 5))
    }
    @MainActor func tag(_ p: TagParts) -> AnyView {
        let c: Color = p.tone == .good ? palette.good : p.tone == .heat ? palette.heat : p.tone == .strain ? palette.strain : .secondary
        return AnyView(Text(p.text).font(.ui(size: 10, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 3).background(c.opacity(0.15), in: Capsule()).foregroundStyle(c).lineLimit(1))
    }
    @MainActor func tile(_ p: TileParts) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(p.symbol).font(.ui(size: 16, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(.ui(size: 13, weight: .semibold))
                Text(p.text).font(.ui(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10).modifier(ThemedCard(radius: 12)))
    }
    @MainActor func undo(_ p: UndoParts) -> AnyView {
        AnyView(HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
            Text(p.text).font(.ui(size: 13))
            if let u = p.undo { Button("Undo", action: u).buttonStyle(.borderedProminent).controlSize(.small) }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color.black.opacity(0.88), in: Capsule()).overlay(Capsule().strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.5), radius: 16, y: 6).environment(\.colorScheme, .dark))
    }
}
