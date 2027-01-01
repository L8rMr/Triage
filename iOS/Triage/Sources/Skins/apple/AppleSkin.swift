import SwiftUI
import UIKit

/// Apple Pro: the condition of the computer is the content, and the controls float over it on glass. The pulse is treated like
/// the song that's playing: big on Home and Heart, and a small player above the tabs everywhere else. /tmp/era/apple/SPEC.md.
final class AppleSkin: Skin {
    let id = "apple"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.fonts = Tokens.Fonts()                              // the real thing: San Francisco belongs here
        t.accentText = kit.color("good"); t.goodText = t.accentText; t.busyText = kit.color("busy"); t.warnText = kit.color("warn")
        t.danger = Palette.hex(0xD9152A); t.dangerInk = .white
        t.hint = kit.color("mark") ?? t.dim; t.edge = t.hint; t.track = kit.color("track") ?? t.line
        t.selectionInk = t.ink; t.inset = 16; t.gap = 22; t.radius = 26; t.border = 0.5
        t.shade = Palette.duo(0, 0).opacity(0.3); t.shadow = Color.black.opacity(0.12)
        return t
    }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (34, .bold)
        case .title: return (28, .bold)
        case .title2: return (22, .bold)
        case .title3: return (20, .semibold)
        case .headline: return (17, .semibold)
        case .body: return (17, .regular)
        case .callout: return (16, .regular)
        case .subheadline: return (15, .regular)
        case .footnote: return (14, .regular)
        case .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }

    // MARK: Symbols

    /// Small signs take the color of the words around them. Everything else is the text's own color: green is for the pulse and for what you press.
    private static let signs: Set<String> = ["forward", "chevron", "down", "up", "back", "check", "ok", "close", "more", "add", "undo", "warning", "info", "search", "filter", "list", "grid"]

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        if name == "appmark" { return kit.icon(name).map { AnyView(Image(uiImage: $0).resizable().scaledToFit().frame(width: side, height: side)) } }
        let named = (kit.more["sfSymbols"] as? [String: String])?[name] ?? symbol
        let real = UIImage(systemName: named) == nil ? symbol : named
        let art = Image(systemName: real).font(.system(size: side / 1.2, weight: name == "forward" ? .semibold : .regular)).frame(width: side, height: side)
        return Self.signs.contains(name) ? AnyView(art) : AnyView(art.foregroundStyle(on ? Color.phosphor : Color.ink))
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(t.bg) }
    func shell(_ s: Shell) -> AnyView { AnyView(AppleShell(s: s)) }
    func sidebar(_ s: Sidebar) -> AnyView { AnyView(AppleSide(s: s)) }
    func topBar(_ b: TopBar) -> AnyView { AnyView(AppleBar(b: b)) }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 8) {
            Circle().fill(c.live ? Color.phosphor : Color.clear).overlay { if !c.live { Circle().strokeBorder(self.t.hint, lineWidth: 2) } }.frame(width: 9, height: 9)
            Text(c.name).type(.headline).lineLimit(1)
            if c.count > 1 { Text("\(c.index + 1) of \(c.count)").type(.caption).foregroundStyle(self.t.dim).lineLimit(1) }
            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(self.t.dim)
        }
        .foregroundStyle(self.t.ink).padding(.leading, 15).padding(.trailing, 14).frame(minHeight: 44).modifier(AppleGlass(shape: Capsule())))
    }

    /// The pulse isn't here: it's in the player above the tabs.
    func header(_ h: Header) -> AnyView {
        guard !h.quiet, let words = h.sentence ?? (h.root ? h.title : nil) else { return AnyView(Color.clear.frame(height: 0).padding(.bottom, -t.gap)) }
        return AnyView(VStack(alignment: .leading, spacing: 3) {
            if let o = h.over { Text(o).type(.subheadline).foregroundStyle(self.t.dim) }
            Text(words).type(h.root || h.home ? .largeTitle : .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, self.t.pad).padding(.bottom, -10).frame(maxWidth: .infinity, alignment: .leading))
    }

    /// Always green: it's a reading. The word says how hard it's working.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.color = kit.color("good"); p.dot = 0; p.old = 0.3
        switch size {
        case .home: p.width = 2.5; p.gap = 26; p.speed = 96; p.ends = 0
        case .small: p.width = 1.75; p.gap = 12; p.speed = 58; p.ends = 14
        case .heart: p.width = 2.5; p.gap = 28; p.speed = 118; p.ends = 0; p.grid = t.line.opacity(0.55)
        }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if let x = p.title { x.type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16) }
            if p.clear { p.content } else { card(p.content) }
            if let n = p.note { n.type(.caption).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16) }
        }
        .padding(.horizontal, self.t.pad))
    }

    func heading(_ text: String) -> AnyView { AnyView(Text(eraCapitals(text)).type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)) }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 30, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 16).padding(.vertical, place.flush ? 0 : 11)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { AppleRule().padding(.horizontal, 16) } })
    }

    func card(_ content: AnyView) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background(t.surface, in: shape).clipShape(shape))
    }

    func pressedRow() -> AnyView { AnyView(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.selection)) }

    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        let bg = t.bg
        return AnyView(content.padding(.horizontal, answer ? 20 : self.t.pad).padding(.vertical, 10).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { LinearGradient(stops: [.init(color: bg.opacity(0), location: 0), .init(color: bg, location: 0.35)], startPoint: .top, endPoint: .bottom).padding(.top, -16).ignoresSafeArea().allowsHitTesting(false) })
    }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView { AnyView(AppleButton(b: b)) }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            if s == .off { Circle().strokeBorder(self.t.hint, lineWidth: 1.5) } else {
                Circle().fill(self.t.action)
                Image(systemName: s == .on ? "checkmark" : "minus").font(.system(size: 13, weight: .bold)).foregroundStyle(ReadableOn(fill: self.t.action, ink: self.t.actionInk))
            }
        }
        .frame(width: 26, height: 26).opacity(enabled ? 1 : 0.35))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i).type(.subheadline) }
                        if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(o.on ? .semibold : .medium)).multilineTextAlignment(.center).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(self.t.ink).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 38)
                    .background { if o.on { Capsule().fill(Palette.duo(0xFFFFFF, 0x636366)).shadow(color: .black.opacity(0.1), radius: 3, y: 1) } }
                }
            }
        }
        .padding(3).background(self.t.button, in: Capsule()))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 6) { Text(text).type(.body).lineLimit(1); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)) }
            .foregroundStyle(self.t.dim).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 19 + (s.width - 38) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(self.t.track).frame(height: 6)
            Capsule().fill(self.t.action).frame(width: max(6, x), height: 6)
            Capsule().fill(Color.white).shadow(color: .black.opacity(0.18), radius: 5, y: 2).overlay(Capsule().strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5)).frame(width: 38, height: 24).offset(x: x - 19)
        }
        .opacity(s.enabled ? 1 : 0.35).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let find = f.icon == "search", shape = RoundedRectangle(cornerRadius: find ? 22 : 24, style: .continuous)
        let edge: Color = f.trouble ? .coral : f.focused ? Color.phosphor.opacity(0.55) : find ? .clear : t.line
        return AnyView(HStack(spacing: 8) {
            if let i = f.icon { Icon(i).type(.body).foregroundStyle(self.t.dim) }
            f.content.type(find ? .callout : .body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, find ? 14 : 16).padding(.vertical, 10).frame(minHeight: find ? 44 : 48)
        .background(find ? self.t.field : self.t.surface, in: shape)
        .overlay { shape.strokeBorder(edge, lineWidth: f.trouble || f.focused ? 2 : 0.5) })
    }

    private func fill(_ tone: Meter.Tone) -> Color {
        switch tone {
        case .plain: return kit.color("meter") ?? t.dim
        case .accent, .good: return .phosphor
        case .busy: return kit.color("warnSymbol") ?? t.busy
        case .warn: return .coral
        }
    }
    /// Gray, so green keeps its two jobs. The small cut is where Triage speaks up.
    func meter(_ m: Meter) -> AnyView {
        let c = fill(m.tone)
        return AnyView(GeometryReader { g in
            let f = min(max(m.fraction, 0), 1)
            ZStack(alignment: .leading) {
                Rectangle().fill(self.t.track)
                Rectangle().fill(c).frame(width: max(3, g.size.width * f))
                if let k = m.mark { Rectangle().fill(self.t.surface).frame(width: 2).offset(x: g.size.width * min(max(k, 0), 1) - 1) }
            }
        }
        .frame(height: 6).clipShape(Capsule()).padding(.vertical, 3).accessibilityHidden(true))
    }

    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(ProgressView().progressViewStyle(.circular).tint(t.dim)) }
        return meter(Meter(fraction: f, tone: .accent))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(AppleTile(look: a)) }

    func need(_ n: Need) -> AnyView {
        card(AnyView(VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Icon(n.warm ? "warning" : n.icon).type(.title3.weight(.regular)).foregroundStyle(n.warm ? Color.amber : Color.phosphor).frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).type(.headline)
                    if !n.line.isEmpty { Text(n.line).type(.subheadline).foregroundStyle(self.t.dim) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            n.actions
        }
        .padding(16)))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        let list = VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 12) {
                    Icon(rows[i].icon).type(.title3.weight(.regular)).frame(width: 26)
                    Text(rows[i].text).type(.body).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 48).accessibilityElement(children: .combine)
                .overlay(alignment: .bottom) { if i < rows.count - 1 { AppleRule().padding(.leading, 54).padding(.trailing, 16) } }
            }
        }
        return AnyView(VStack(alignment: .leading, spacing: 8) { heading(title); card(AnyView(list)) }.padding(.top, 12))
    }

    /// What will go is dark, and what stays is light.
    func shares(_ parts: [Share]) -> AnyView {
        let dark = fill(.plain)
        return AnyView(GeometryReader { g in
            let room = g.size.width - 2 * CGFloat(max(parts.count - 1, 0))
            HStack(spacing: 2) {
                ForEach(parts) { x in
                    Rectangle().fill(x.state == .off ? self.t.track : dark).opacity(x.state == .some ? 0.6 : 1).frame(width: max(4, room * CGFloat(x.part)))
                }
            }
        }
        .frame(height: 16).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)))
    }

    private static let kinds: Set<String> = ["folder", "document", "picture", "video", "music", "pdf", "sheet", "archive", "installer"]
    private func kind(_ f: FileLook) -> UIImage? {
        let n = f.folder ? "folder" : f.icon
        return kit.art("kind-" + (Self.kinds.contains(n) ? n : "document"))
    }
    @ViewBuilder private func face(_ f: FileLook) -> some View {
        if let x = f.thumb { x } else if let i = kind(f) { Image(uiImage: i).resizable().scaledToFit() } else { Icon(f.icon).type(.title3) }
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            face(f).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.body).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.subheadline.monospacedDigit()).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }

    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            face(f).frame(width: 68, height: 68)
                .overlay(alignment: .topTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).offset(x: 8, y: -8) } }
            Text(f.name).type(.caption).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: " · ")).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(self.t.ink).padding(6).frame(maxWidth: .infinity)
        .background(f.picked ? self.t.selection : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).modifier(BigFigure(size: 56)).contentTransition(.numericText())
            Text(unit).type(.title3.weight(.regular)).foregroundStyle(self.t.dim)
            if let word { Text(word).type(.title3).padding(.leading, 4) }
        }
        .foregroundStyle(self.t.ink).lineLimit(1).minimumScaleFactor(0.7))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Icon(e.icon).font(.system(size: 34)).foregroundStyle(self.t.dim).padding(.bottom, 4)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .foregroundStyle(self.t.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, 20))
    }

    func strip(_ s: Strip) -> AnyView { AnyView(AppleStrip(s: s)) }
    func dialog(_ d: DialogLook) -> AnyView { AnyView(AppleAlert(d: d)) }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous), face = on ? t.action : Palette.duo(0xFFFFFF, 0x3A3A3C)
        return AnyView(label.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: self.t.action, ink: self.t.actionInk)) : AnyShapeStyle(self.t.ink))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { ZStack { shape.fill(Palette.duo(0xC9CACF, 0x000000)).offset(y: 1); shape.fill(face) } })
    }

    func pad(_ hint: String) -> AnyView {
        AnyView(Text(hint).type(.subheadline).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(self.t.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous)))
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(AppleHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(HeartLayout(m: m).modifier(AppleBig(heart: true))) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(AppleTools(m: m)) }
}

// MARK: - Small parts

struct AppleRule: View { var body: some View { Rectangle().fill(Skins.tokens.line).frame(height: 0.5).accessibilityHidden(true) } }

/// The floating layer, and nothing else, is glass.
struct AppleGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @ObservedObject private var theme = ThemeModel.shared
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let t = Skins.tokens
        if solid || contrast == .increased || !theme.invert.isEmpty {         // glass isn't turned over with the rest
            content.background(Palette.duo(0xF7F7F9, 0x2C2C2E), in: shape).overlay(shape.strokeBorder(contrast == .increased ? t.dim : t.line, lineWidth: 1))
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background { shape.fill(.regularMaterial).shadow(color: .black.opacity(0.12), radius: 10, y: 5) }
                .overlay(shape.strokeBorder(Palette.duo(0xFFFFFF, 0x4A4A4E).opacity(0.8), lineWidth: 0.5))
        }
    }
}

private struct AppleButton: View {
    let b: ButtonLook
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let t = Skins.tokens
        switch b.kind {
        case .text:
            b.label.type(.body).foregroundStyle(!b.enabled ? t.hint : b.destructive ? Color.coral : Color.phosphor).opacity(b.pressed ? 0.5 : 1).frame(minHeight: 44).contentShape(Rectangle())
        case .small:
            b.label.type(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(b.destructive ? Color.coral : t.ink).opacity(b.enabled ? 1 : 0.35)
                .padding(.horizontal, 14).frame(minHeight: 34).background { ZStack { Capsule().fill(t.button); if b.pressed { Capsule().fill(t.button) } } }.contentShape(Rectangle().inset(by: -5))
        default: big
        }
    }
    private var big: some View {
        let t = Skins.tokens, filled = b.kind != .soft
        let fill: Color = b.kind == .danger ? t.danger! : t.action, ink = b.kind == .danger ? t.dangerInk : t.actionInk
        let words: AnyShapeStyle = !b.enabled ? AnyShapeStyle(t.hint) : filled ? AnyShapeStyle(ReadableOn(fill: fill, ink: ink)) : AnyShapeStyle(b.destructive ? Color.coral : t.ink)
        let under: Color = filled && b.enabled ? fill : Palette.duo(0xD9DADF, 0x3A3A3E)
        return b.label.type(.headline).multilineTextAlignment(.center).foregroundStyle(words)
            .padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: b.wide ? .infinity : nil, minHeight: 50)
            .background { ZStack { Capsule().fill(under); if b.pressed { Capsule().fill(Color.black.opacity(0.12)) } } }
            .scaleEffect(b.pressed && !still ? 0.97 : 1).animation(still ? nil : .snappy(duration: 0.15), value: b.pressed).contentShape(Capsule())
    }
}

/// Home's four, and the pinned tools: a white tile with its name inside.
private struct AppleTile: View {
    let look: RoundLook
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let t = Skins.tokens
        VStack(spacing: 5) {
            Icon(look.icon, on: look.on).font(.system(size: 22))
            Text(look.title).type(look.pinned ? .caption2.weight(.medium) : .caption.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(t.ink).lineLimit(3).minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 6).padding(.vertical, 12).opacity(enabled ? 1 : 0.4)
        .frame(maxWidth: .infinity, minHeight: look.pinned ? 80 : 66, alignment: look.pinned ? .top : .center)
        .background(t.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).contentShape(Rectangle())
    }
}

/// Undo, messages, and a question that's waiting. One with a button sits above the player.
private struct AppleStrip: View {
    let s: Strip
    @Environment(\.horizontalSizeClass) private var hsc
    var body: some View {
        let t = Skins.tokens
        HStack(spacing: 12) {
            if let i = s.icon { Icon(i).type(.subheadline).foregroundStyle(s.warm ? Color.amber : Color.phosphor) }
            Text(s.text).type(.subheadline.weight(.medium)).lineLimit(3).multilineTextAlignment(.leading).padding(.vertical, 8)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)) }
        }
        .foregroundStyle(t.ink).padding(.leading, 16).padding(.trailing, s.action == nil ? 16 : 6).frame(minHeight: 46)
        .modifier(AppleGlass(shape: RoundedRectangle(cornerRadius: 23, style: .continuous)))
        .padding(.bottom, s.action != nil && hsc != .regular ? 42 : 0)
    }
}

private struct AppleAlert: View {
    let d: DialogLook
    var body: some View {
        let t = Skins.tokens, shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        ZStack {
            t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(d.title).type(.headline.weight(.bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.horizontal, 6)
                if let m = d.message { DialogScroll { m.type(.subheadline).foregroundStyle(t.ink).frame(maxWidth: .infinity, alignment: .leading) }.padding(.horizontal, 6) }
                if let f = d.fields { f.padding(.top, 4) }
                DialogButtons(d.buttons).padding(.top, 10)
            }
            .foregroundStyle(t.ink).padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 16).frame(maxWidth: 340)
            .background { shape.fill(Palette.duo(0xF8F8FA, 0x303033)).shadow(color: .black.opacity(0.22), radius: 30, y: 12) }
            .overlay(shape.strokeBorder(Palette.duo(0xFFFFFF, 0x4A4A4E), lineWidth: 0.5)).padding(24)
        }
    }
}
