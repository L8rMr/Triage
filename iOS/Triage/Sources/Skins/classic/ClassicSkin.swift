import SwiftUI
import UIKit

/// Triage Classic: the phone app as it was in 1.1.14, before the redesign. Night blue, flat cards, small capital headings,
/// SF Symbols, big typewriter figures, and a glowing trace with a ring for a pen. The sizes are the old source's own.
final class ClassicSkin: Skin {
    let id = "classic"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        t.fonts = Tokens.Fonts(number: "system-mono")
        t.radius = 16; t.pad = 16; t.inset = 16; t.gap = 20; t.border = 1; t.buttonHeight = 50
        t.busy = Palette.duo(0x9A4F0C, 0xFFDD00)
        t.line = Palette.duo(0xD9DEE5, 0x22345C); t.edge = Palette.duo(0xB4BECA, 0x3A4D7A); t.track = Palette.duo(0xE1E6EB, 0x22335A)
        t.folder = Palette.duo(0x23788E, 0x78CDD0)
        return t
    }

    /// The phone's own text styles, as they were.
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
        case .footnote: return (13, .regular)
        case .caption, .caption2: return (12, .regular)
        }
    }

    // MARK: Symbols

    /// The ones the old app used, where today's stand-ins are different. As big and as heavy as the words around them.
    private static let old: [String: String] = [
        "home": "house.fill", "files": "folder.fill", "folder": "folder.fill", "tools": "wrench.and.screwdriver.fill", "settings": "gearshape.fill",
        "space": "sparkles", "forgotten": "clock.badge.questionmark", "uninstall": "trash.square", "emptytrash": "trash.slash",
        "apps": "square.stack.3d.up.fill", "network": "network", "pdf": "doc.richtext", "sound": "slider.vertical.3", "sensors": "fan",
        "awake": "cup.and.saucer.fill", "sleep": "moon.fill", "storage": "internaldrive.fill", "memory": "memorychip.fill", "battery": "battery.100percent",
        "volume": "speaker.wave.2.fill", "ok": "checkmark.circle.fill", "plan": "checkmark.seal.fill",
    ]
    static func symbol(_ name: String) -> String {
        let plain = IconNames.find(name).symbol
        guard let s = old[name], UIImage(systemName: s) != nil else { return plain }
        return s
    }

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        if name == "appmark" { return kit.icon(name).map { AnyView(Image(uiImage: $0).resizable().scaledToFit().frame(width: side, height: side)) } }
        return AnyView(Image(systemName: Self.symbol(name)).fixedSize())
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(t.bg) }
    func shell(_ s: Shell) -> AnyView { AnyView(ClassicShell(s: s)) }
    func tabBar(_ tabs: [TabItem]) -> AnyView { AnyView(ClassicTabs(tabs: tabs)) }
    func sidebar(_ s: Sidebar) -> AnyView { AnyView(ClassicSide(s: s)) }
    func topBar(_ b: TopBar) -> AnyView { AnyView(ClassicBar(b: b)) }
    func computerName(_ c: ComputerName) -> AnyView { AnyView(ClassicName(c: c)) }
    func header(_ h: Header) -> AnyView {
        if h.pulse == nil && h.sentence == nil && h.note == nil { return AnyView(Color.clear.frame(height: 0).padding(.bottom, -t.gap)) }
        return AnyView(ClassicHead(h: h))
    }

    // MARK: The pulse

    /// Even in strength from end to end, with a glow in the dark, and a ring where the pen is.
    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.old = 1; p.ends = 0; p.base = 0.66; p.top = 0.12
        switch size {
        case .small: p.width = 1.75; p.gap = 8; p.speed = 42; p.dot = 0; p.soft = 0.6; p.base = 0.74
        case .home, .heart:
            p.width = 2; p.gap = 20; p.speed = size == .home ? 62 : 90; p.dot = 1.5; p.soft = 1; p.ring = t.surface
            p.paper = Color.clear; p.cell = 24; p.grid = t.accent.opacity(0.05)
        }
        return p
    }

    // MARK: Groups and rows

    /// A group of rows is a rounded list with its name in gray above it, as iOS drew them.
    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if let x = p.title { x.type(.headline).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 4) }
            if p.clear { p.content } else { self.card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16) }
        }
        .padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : 30, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 16).padding(.vertical, place.flush ? 0 : 11)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { ClassicRule().padding(.horizontal, 16) } })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard(radius: 22, clips: true))) }
    func box(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard())) }
    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.headline).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16)) }

    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, self.t.pad).padding(.vertical, 10).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .background { ClassicFade(from: .top, solid: 0.35).padding(.top, -16).ignoresSafeArea() })
    }

    // MARK: Controls

    /// iOS's bordered buttons: the main one filled, the rest a tint of the color with the words in it.
    func button(_ b: ButtonLook) -> AnyView {
        let bad = b.destructive || b.answer == false, m = ThemeModel.shared
        let tint: Color = bad ? Color.coral : m.color("buttons") ?? m.color("all") ?? Color.phosphor
        let wash = b.enabled ? tint.opacity(b.pressed ? 0.3 : 0.15) : t.track.opacity(0.6)
        let words = b.enabled ? tint : t.hint
        switch b.kind {
        case .text:
            return AnyView(b.label.type(.body).foregroundStyle(words).opacity(b.pressed ? 0.5 : 1).frame(minHeight: 44).contentShape(Rectangle()))
        case .small:
            return AnyView(b.label.type(.subheadline.weight(.medium)).lineLimit(1).foregroundStyle(words)
                .padding(.horizontal, 13).frame(minHeight: 34).background(wash, in: Capsule()).contentShape(Rectangle().inset(by: -5)))
        case .soft:
            return AnyView(big(b).foregroundStyle(words).background(wash, in: Capsule()).contentShape(Capsule()))
        case .main, .danger:
            let fill: Color = b.kind == .danger ? t.danger! : t.action
            let ink: Color? = b.kind == .danger ? t.dangerInk : t.actionInk
            return AnyView(big(b)
                .foregroundStyle(b.enabled ? AnyShapeStyle(ReadableOn(fill: fill, ink: ink)) : AnyShapeStyle(t.hint))
                .background(b.enabled ? fill : t.track, in: Capsule())
                .overlay { if b.pressed { Capsule().fill(Color.black.opacity(0.18)) } }
                .contentShape(Capsule()))
        }
    }
    private func big(_ b: ButtonLook) -> some View {
        b.label.type(.headline).multilineTextAlignment(.center).padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: b.wide ? .infinity : nil, minHeight: t.buttonHeight)
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(Image(systemName: s == .on ? "checkmark.circle.fill" : s == .some ? "minus.circle.fill" : "circle")
            .font(.system(size: 22)).foregroundStyle(s == .off ? self.t.hint : Color.phosphor).frame(width: 26, height: 26).opacity(enabled ? 1 : 0.45))
    }

    /// iOS's segments: a gray track, and a lighter pill under the one picked.
    func choice(_ c: ChoiceLook) -> AnyView {
        let m = ThemeModel.shared, own = m.color("choices") ?? m.color("all")
        let fill = own ?? Palette.duo(0xFFFFFF, 0x46598B)
        return AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i, on: o.on).type(.subheadline) }
                        if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(o.on ? .semibold : .medium)).multilineTextAlignment(.center).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(o.on && own != nil ? AnyShapeStyle(ReadableOn(fill: fill, ink: nil)) : AnyShapeStyle(self.t.ink))
                    .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 38)
                    .background { if o.on { RoundedRectangle(cornerRadius: 19, style: .continuous).fill(fill) } }
                }
            }
        }
        .padding(3).background(Palette.duo(0xE1E6EB, 0x17274D), in: RoundedRectangle(cornerRadius: 22, style: .continuous)))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 5) { Text(text).type(.body).lineLimit(1); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)) }
            .foregroundStyle(Color.phosphor).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 13 + (s.width - 26) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(self.t.track).frame(height: 5)
            Capsule().fill(self.t.action).frame(width: max(5, x), height: 5)
            Circle().fill(Color.white).shadow(color: .black.opacity(0.25), radius: 3, y: 1).overlay(Circle().strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)).frame(width: 26, height: 26).offset(x: x - 13)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: f.icon == "search" ? 22 : 12, style: .continuous)
        let edge: Color = f.trouble ? Color.coral : f.focused ? Color.phosphor : f.icon == "search" ? Color.clear : t.line
        return AnyView(HStack(spacing: 8) {
            if let i = f.icon { Icon(i).type(.body).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 44)
        .background(Palette.duo(0xE6EAEF, 0x15254A), in: shape)
        .overlay { shape.strokeBorder(edge, lineWidth: f.trouble || f.focused ? 2 : 1) })
    }

    func meter(_ m: Meter) -> AnyView { AnyView(ClassicLevel(part: m.fraction, color: m.tone == .plain ? Color.healthy : m.color, mark: m.mark).padding(.vertical, 2)) }

    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(ProgressView().progressViewStyle(.circular).tint(t.dim)) }
        return meter(Meter(fraction: f, tone: .accent))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(ClassicQuick(look: a)) }

    func need(_ n: Need) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Icon(n.icon).type(.body).foregroundStyle(n.warm ? Color.amber : Color.phosphor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).type(.subheadline.weight(.semibold))
                    if !n.line.isEmpty { Text(n.line).type(.footnote).foregroundStyle(self.t.dim) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            n.actions
        }
        .foregroundStyle(self.t.ink).padding(14).frame(maxWidth: .infinity, alignment: .leading).modifier(ClassicCard()))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if f.picking { self.check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { Icon(f.icon).font(.system(size: 22)).foregroundStyle(f.folder ? Color.folder : self.t.dim) } }.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.name).type(.body).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.caption).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.caption.monospacedDigit()).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }

    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Group { if let x = f.thumb { x } else { Icon(f.icon).font(.system(size: 44)).foregroundStyle(f.folder ? Color.folder : self.t.dim) } }.frame(width: 72, height: 72)
                .overlay(alignment: .bottomTrailing) { if f.picking { self.check(f.picked ? .on : .off, enabled: true).background(self.t.bg, in: Circle()).offset(x: 6, y: 6) } }
            Text(f.name).type(.caption).lineLimit(2).multilineTextAlignment(.center)
            if !f.size.isEmpty { Text(f.size).type(.caption2.monospacedDigit()).foregroundStyle(self.t.dim).lineLimit(1) }
            if !f.when.isEmpty { Text(f.when).type(.caption2.monospacedDigit()).foregroundStyle(self.t.hint).lineLimit(1).minimumScaleFactor(0.8) }
        }
        .foregroundStyle(self.t.ink).padding(6).frame(maxWidth: .infinity)
        .background(f.picked ? Color.phosphor.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Icon(e.icon).font(.system(size: 30)).foregroundStyle(self.t.hint).padding(.bottom, 4)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .multilineTextAlignment(.center).foregroundStyle(self.t.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.vertical, 12))
    }

    /// A pill of frosted glass. A question waiting has a thin line of the accent around it.
    func strip(_ s: Strip) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return AnyView(HStack(spacing: 10) {
            if let i = s.icon { Icon(i).type(.footnote.weight(.semibold)).foregroundStyle(s.warm ? Color.amber : Color.phosphor) }
            Text(s.text).type(.footnote.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)).padding(.leading, 6) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 16).padding(.vertical, s.action == nil ? 10 : 0).frame(minHeight: 40)
        .background(self.t.surface.opacity(0.7), in: shape).background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(s.icon == "ai" ? Color.phosphor : self.t.edge.opacity(0.6), lineWidth: 1)))
    }

    /// iOS's alert: a card in the middle.
    func dialog(_ d: DialogLook) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return AnyView(ZStack {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(d.title).type(.headline).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.subheadline).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 8)
            }
            .foregroundStyle(self.t.ink).padding(22).frame(maxWidth: 400)
            .background { shape.fill(self.t.surface).shadow(color: self.t.shadow, radius: 24, y: 12) }
            .overlay(shape.strokeBorder(self.t.line, lineWidth: 1))
            .padding(24)
        })
    }

    // MARK: Whole pages

    func home(_ m: HomeModel) -> AnyView? { AnyView(ClassicHome(m: m)) }
    func heart(_ m: HeartModel) -> AnyView? { AnyView(ClassicHeart(m: m)) }
    func apps(_ m: AppsModel) -> AnyView? { AnyView(ClassicApps(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(ClassicTools(m: m)) }
}
