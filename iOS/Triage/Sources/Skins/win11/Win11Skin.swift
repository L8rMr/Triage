import SwiftUI
import UIKit

/// 2021: quiet cards on a pale page, one accent, light and dark, in the phone's own letters as Fluent asks.
/// /tmp/era/win11/SPEC.md is what it's built from.
final class Win11Skin: Skin {
    let id = "win11"

    func makeTokens() -> Tokens {
        var t = Tokens.from(id)
        let k = kit
        func c(_ key: String, _ or: Color) -> Color { k.color(key) ?? or }
        t.radius = 12; t.pad = 16; t.gap = 16; t.inset = 16; t.row = 56; t.buttonHeight = 52; t.field_ = 44
        t.hint = t.dim; t.edge = Palette.duo(0x8A8A8A, 0x757575); t.track = Palette.duo(0xE0E0E0, 0x424242)
        t.accentText = c("phoneLink", t.accent); t.danger = c("phoneBadge", t.warn); t.dangerInk = .white
        t.selection = Palette.duo(0xE8E8E8, 0x333333); t.selectionInk = t.ink; t.button = t.surface; t.buttonInk = t.ink
        t.shade = .black.opacity(0.4)
        return t
    }
    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        switch r {
        case .largeTitle: return (28, .bold)
        case .title: return (22, .bold)
        case .title2, .title3: return (20, .semibold)
        case .headline: return (17, .semibold)
        case .body, .callout: return (17, .regular)
        case .subheadline: return (15, .regular)
        case .footnote, .caption: return (13, .regular)
        case .caption2: return (12, .regular)
        }
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(self.t.bg) }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 2) {
                        TabIcon(i, side: 26)
                        Text(i.title).font(.system(size: 12, weight: i.on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(i.on ? self.t.accentText! : self.t.dim).frame(maxWidth: .infinity).frame(height: 50)
                }
            }
        }
        .background { self.t.surface.overlay(alignment: .top) { self.t.line.frame(height: 0.5) }.ignoresSafeArea() })
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(s.computers) { c in ComputerRow(c) { self.computer(c) } }
                Button(action: s.more) { Text("Switch or pair…").type(.subheadline).foregroundStyle(self.t.accentText!).padding(.horizontal, 12).frame(minHeight: 44) }.buttonStyle(PlainPress())
                self.t.line.frame(height: 1).padding(.vertical, 6).accessibilityHidden(true)
                ForEach(s.pages) { i in TabButton(i) { self.place(i) } }
            }
            .padding(10)
        }
        .background { self.t.sidebar.ignoresSafeArea() })
    }
    private func computer(_ c: Sidebar.Computer) -> some View {
        HStack(spacing: 12) {
            Icon("computer").type(.body).foregroundStyle(self.t.ink)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.name).type(.body.weight(c.on ? .semibold : .regular)).foregroundStyle(self.t.ink).lineLimit(1)
                Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote).foregroundStyle(self.t.dim)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).frame(minHeight: 52)
    }
    private func place(_ i: TabItem) -> some View {
        HStack(spacing: 12) {
            Icon(i.icon, on: i.on).type(.body)
            Text(i.title).type(.body)
            Spacer(minLength: 0)
            if i.badge > 0 { CountBadge(i.badge) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 12).frame(minHeight: 44)
        .background { if i.on { RoundedRectangle(cornerRadius: 4).fill(self.t.selection) } }
        .overlay(alignment: .leading) { if i.on { Capsule().fill(self.t.accentText!).frame(width: 3, height: 16) } }
    }

    func topBar(_ b: TopBar) -> AnyView {
        let ask = b.close?.title == "Not Now"                                    // a question has its headline on the page
        return AnyView(HStack(spacing: 4) {
            if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .text)).fixedSize() }
            else if let back = b.back { BarIcon("back", "Back", back).padding(.leading, -10) }
            if let c = b.computer { c }
            if b.close == nil, b.computer == nil { W11Name(title: b.root ? b.whose ?? "" : b.title, whose: b.root ? nil : b.whose) }
            Spacer(minLength: 0)
            if b.pulse && (b.close == nil || ask) { W11Beat() }
            if let i = b.items { HStack(spacing: 0) { i } }
            if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
            if let h = b.help { BarIcon("help", "Help", h) }
            if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .text)).disabled(!d.enabled).fixedSize() }
        }
        .overlay {
            if b.close != nil && !ask { Text(b.title).type(.headline).lineLimit(1).padding(.horizontal, 90).accessibilityAddTraits(.isHeader) }
        }
        .foregroundStyle(self.t.ink).padding(.leading, self.t.pad).padding(.trailing, b.help == nil && b.items == nil && b.alerts == nil ? self.t.pad : 8).frame(minHeight: 52)
        .background { self.t.bg.ignoresSafeArea() })
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                Text(c.name).type(.headline).lineLimit(1)
                Icon("down").type(.caption2)
                if c.count > 1 { HStack(spacing: 4) { ForEach(0..<c.count, id: \.self) { i in Circle().fill(i == c.index ? self.t.accentText! : self.t.track).frame(width: 5, height: 5) } } }
            }
            HStack(spacing: 5) {
                Circle().fill(c.live ? self.kit.color("heart") ?? self.t.good : self.t.busy).frame(width: 8, height: 8)
                Text(c.live ? "On" : "Reconnecting").type(.footnote).foregroundStyle(self.t.dim).lineLimit(1)
            }
        }
        .foregroundStyle(self.t.ink).frame(minHeight: 44))
    }

    func header(_ h: Header) -> AnyView {
        // Tools keeps its name above the list that scrolls
        if h.quiet || (h.root && h.title == "Tools") || (!h.root && h.sentence == nil && h.note == nil) { return AnyView(Color.clear.frame(height: 0)) }
        return AnyView(VStack(alignment: .leading, spacing: 4) {
            if h.root { Text(h.bigTitle).type(.largeTitle).accessibilityAddTraits(.isHeader) }
            if let s = h.root ? h.underTitle : h.sentence {
                Text(s).type(h.root ? .body : .title).foregroundStyle(h.root ? self.t.dim : self.t.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            if let n = h.note { Text(n).type(.subheadline).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, self.t.pad).frame(maxWidth: .infinity, alignment: .leading))
    }

    // MARK: The pulse

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        p.states = [kit.color("heart") ?? t.good, t.busy, t.warn]
        p.width = 1.5; p.old = 0.45; p.gap = size == .small ? 7 : 16; p.dot = size == .small ? 1.35 : 2.1; p.ends = size == .small ? 6 : 0
        p.speed = size == .small ? 32 : 115; p.base = 0.8; p.top = 0.04
        if size == .heart { p.grid = kit.color("grid") }
        return p
    }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if let x = p.title { x.type(.subheadline.weight(.semibold)).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2).accessibilityAddTraits(.isHeader) }
            if p.clear { p.content } else { card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, self.t.pad))
    }
    /// The line starts where the words do and runs off the end.
    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, minHeight: place.flush ? nil : 34, alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : 16).padding(.vertical, place.flush ? 0 : 10)
            .overlay(alignment: .bottom) { if !place.last && !place.bare { self.t.line.frame(height: 0.5).padding(.leading, 16).accessibilityHidden(true) } })
    }
    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).background { W11Card() }.clipShape(RoundedRectangle(cornerRadius: 12).inset(by: -3))) }
    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.subheadline.weight(.semibold)).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading)) }
    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            heading(title).padding(.top, 8).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(spacing: 12) { Icon(rows[i].icon).type(.subheadline).foregroundStyle(self.t.dim).frame(width: 20); Text(rows[i].text).type(.subheadline).fixedSize(horizontal: false, vertical: true) }
                        .padding(.horizontal, 14).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .overlay(alignment: .bottom) { if i < rows.count - 1 { self.t.line.frame(height: 0.5).padding(.leading, 46) } }
                        .accessibilityElement(children: .combine)
                }
            }
            .background { RoundedRectangle(cornerRadius: 12).fill(self.t.surface) }.overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(self.t.line, lineWidth: 1) }
        }
        .foregroundStyle(self.t.ink))
    }
    func pressedRow() -> AnyView { AnyView(RoundedRectangle(cornerRadius: 8).fill(self.t.selection)) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView {
        switch b.kind {
        case .text:
            return AnyView(b.label.type(.body).foregroundStyle(b.destructive ? Color.coral : Color.phosphor).opacity(b.enabled ? b.pressed ? 0.6 : 1 : 0.45).frame(minHeight: 44).contentShape(Rectangle()))
        case .small:
            let r = RoundedRectangle(cornerRadius: 8)
            return AnyView(b.label.type(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(b.destructive ? Color.coral : self.t.ink).opacity(b.enabled ? 1 : 0.45)
                .padding(.horizontal, 14).frame(minHeight: 36).background { r.fill(b.pressed ? self.t.selection : self.t.surface) }.overlay { r.strokeBorder(b.enabled ? self.t.edge : self.t.track, lineWidth: 1) }
                .contentShape(Rectangle().inset(by: -4)))
        default:
            // Deny and Approve weigh the same
            let filled = b.kind != .soft && b.answer == nil, r = RoundedRectangle(cornerRadius: 12)
            let fill: Color = b.kind == .danger ? self.t.danger! : self.t.action, ink = b.kind == .danger ? self.t.dangerInk : self.t.actionInk
            var words = AnyShapeStyle(b.destructive ? Color.coral : self.t.ink)
            if !b.enabled { words = AnyShapeStyle(self.t.dim.opacity(0.6)) } else if filled { words = AnyShapeStyle(ReadableOn(fill: fill, ink: ink)) }
            let ground: Color = !filled ? b.pressed ? self.t.selection : self.t.surface : b.enabled ? fill : self.t.track
            return AnyView(b.label.type(.headline).multilineTextAlignment(.center).foregroundStyle(words)
                .padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: b.wide ? .infinity : nil, minHeight: 52)
                .background { r.fill(ground) }
                .overlay { if filled && b.pressed { r.fill(Color.black.opacity(0.16)) } }
                .overlay { if !filled { r.strokeBorder(b.enabled ? self.t.edge : self.t.track, lineWidth: 1) } }
                .contentShape(Rectangle()))
        }
    }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            if s == .off { RoundedRectangle(cornerRadius: 4).strokeBorder(self.t.edge, lineWidth: 1.5) } else {
                RoundedRectangle(cornerRadius: 4).fill(self.t.accent)
                Image(systemName: s == .on ? "checkmark" : "minus").font(.system(size: 12, weight: .bold)).foregroundStyle(ReadableOn(fill: self.t.accent, ink: self.t.accentInk))
            }
        }
        .frame(width: 22, height: 22).opacity(enabled ? 1 : 0.45))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        AnyView(HStack(spacing: 8) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i, on: o.on).type(.subheadline) }
                        if !o.title.isEmpty { Text(o.title).type(.footnote.weight(o.on ? .semibold : .regular)).multilineTextAlignment(.center).minimumScaleFactor(0.85) }
                    }
                    .modifier(W11Pill(on: o.on, wide: true))
                }
            }
        })
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(self.t.edge).frame(height: 4)
            Capsule().fill(self.t.accent).frame(width: max(4, x), height: 4)
            Circle().fill(self.t.surface).overlay(Circle().strokeBorder(self.t.line, lineWidth: 1)).overlay(Circle().fill(self.t.accent).padding(5)).frame(width: 24, height: 24).offset(x: x - 12)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let search = f.icon == "search", r = RoundedRectangle(cornerRadius: 10)
        return AnyView(HStack(spacing: 10) {
            if let i = f.icon { Icon(i).type(.body).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, search ? 12 : 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background { r.fill(search ? self.t.field : self.t.surface) }
        .overlay { if f.focused || f.trouble || !search { r.strokeBorder(f.trouble ? self.t.warnText! : f.focused ? self.t.accentText! : self.t.edge, lineWidth: f.focused ? 2 : 1) } })
    }

    func meter(_ m: Meter) -> AnyView {
        let c: Color = m.tone == .busy || m.tone == .warn ? m.color : self.t.accentText
        return AnyView(GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(self.t.track).frame(height: 4)
                Capsule().fill(c).frame(width: max(4, g.size.width * min(max(m.fraction, 0), 1)), height: 4)
                if let k = m.mark { Rectangle().fill(self.t.surface).frame(width: 5, height: 8).overlay { Capsule().fill(self.t.dim).frame(width: 1.5) }.offset(x: g.size.width * min(max(k, 0), 1) - 2.5) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 10).accessibilityHidden(true))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(W11Round(title: a.title, icon: a.icon, on: a.on)) }
    func toolTile(_ x: ToolTile) -> AnyView { AnyView(W11Line(icon: x.icon, title: x.title, line: x.brief, on: x.on)) }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 14) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            self.picture(f, 30).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.body.weight(f.picked ? .semibold : .regular)).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.subheadline.monospacedDigit()).foregroundStyle(self.t.dim) }
            if f.folder { Icon("forward").type(.caption2).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }
    @ViewBuilder private func picture(_ f: FileLook, _ side: CGFloat) -> some View {
        if let x = f.thumb { x } else if let i = kit.art("kind-\(f.icon)") { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: side, height: side) }
        else { Icon(f.icon).type(.title3).foregroundStyle(self.t.accentText!) }
    }
    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            self.picture(f, 56).frame(width: 72, height: 72).overlay(alignment: .topTrailing) { if f.picking { check(f.picked ? .on : .off, enabled: true).offset(x: 4, y: -4) } }
            Text(f.name).type(.footnote).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: " · ")).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(self.t.ink).padding(6).frame(maxWidth: .infinity).background { if f.picked { RoundedRectangle(cornerRadius: 8).fill(self.t.selection) } }.contentShape(Rectangle()))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Icon(e.icon).type(.largeTitle.weight(.regular)).foregroundStyle(self.t.dim).padding(.bottom, 4)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .foregroundStyle(self.t.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.vertical, 16).frame(maxWidth: .infinity))
    }

    /// An InfoBar: green when something's done and can be undone, yellow when it needs a look.
    func strip(_ s: Strip) -> AnyView {
        let done = s.action?.title == "Undo", r = RoundedRectangle(cornerRadius: 12)
        let ground = s.warm ? kit.color("busyBg") : done ? kit.color("goodBg") : nil
        return AnyView(HStack(spacing: 12) {
            Icon(s.icon ?? (done ? "ok" : "info")).type(.body).foregroundStyle(s.warm ? Color.amber : done ? Color.healthy : Color.phosphor)
            Text(s.text).type(.subheadline.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .small)) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 48)
        .background { r.fill(ground ?? self.t.surface).shadow(color: .black.opacity(0.16), radius: 8, y: 4) }.overlay { r.strokeBorder(self.t.line, lineWidth: 1) })
    }

    /// A sheet from the bottom.
    func dialog(_ d: DialogLook) -> AnyView {
        AnyView(ZStack(alignment: .bottom) {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Capsule().fill(Palette.duo(0xBDBDBD, 0x757575)).frame(width: 36, height: 4).frame(maxWidth: .infinity).padding(.top, 8).accessibilityHidden(true)
                Text(d.title).type(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.subheadline).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 8)
            }
            .foregroundStyle(self.t.ink).padding(.horizontal, 16).padding(.bottom, 16).frame(maxWidth: 560)
            .background { UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16).fill(Palette.duo(0xFFFFFF, 0x292929)).shadow(color: .black.opacity(0.24), radius: 14, y: 6).ignoresSafeArea(edges: .bottom) }
        })
    }

    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        let r = RoundedRectangle(cornerRadius: 8)
        return AnyView(label.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: self.t.accent, ink: self.t.accentInk)) : AnyShapeStyle(self.t.ink)).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { r.fill(on ? self.t.accent : self.t.surface) }.overlay { r.strokeBorder(self.t.line, lineWidth: 1) })
    }

    // MARK: Whole pages. Heart, Free Up Space, and Apps are the shared arrangement in these cards.

    func home(_ m: HomeModel) -> AnyView? { AnyView(W11Home(m: m)) }
    func tools(_ m: ToolsModel) -> AnyView? { AnyView(W11Tools(m: m)) }
}

/// A card's ground: a hair of shadow in the light, only its fill in the dark.
private struct W11Card: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let r = RoundedRectangle(cornerRadius: 12), t = Skins.tokens
        if scheme == .dark { r.fill(t.surface) } else { r.fill(t.surface).shadow(color: .black.opacity(0.12), radius: 1).shadow(color: .black.opacity(0.10), radius: 1, y: 1) }
    }
}
private struct W11Pill: ViewModifier {
    let on: Bool
    var wide = false
    func body(content: Content) -> some View {
        let t = Skins.tokens
        content.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: t.accent, ink: t.accentInk)) : AnyShapeStyle(t.ink)).padding(.horizontal, 12).padding(.vertical, 5)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: 32).background { RoundedRectangle(cornerRadius: 17).fill(on ? t.accent : t.selection) }
            .frame(minHeight: 44).contentShape(Rectangle())
    }
}

private struct W11Name: View {
    let title: String, whose: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).type(.headline).lineLimit(1).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
            if let whose { Text(whose).type(.footnote).foregroundStyle(Color.quiet).lineLimit(1) }
        }
        .layoutPriority(1)
    }
}
/// Two beats, the number, and the word. It opens Heart, and steps aside for a long name.
private struct W11Beat: View {
    var body: some View {
        BarPulse { r, line in
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { line(30).frame(width: 64); words(r) }
                line(30).frame(width: 40)
                Color.clear.frame(width: 0, height: 30)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
    private func words(_ r: PulseReading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(r.number) bpm").type(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Color.ink)
            if r.live { Text(r.word).type(.footnote).foregroundStyle(Color.quiet) }
        }
        .lineLimit(1).fixedSize().accessibilityHidden(true)
    }
}

private struct W11Round: View {
    let title: String, icon: String
    var on = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        VStack(spacing: 6) {
            Icon(icon, on: on).type(.title3.weight(.regular)).foregroundStyle(Color.phosphor)
            Text(title).type(.footnote).multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink).opacity(enabled ? 1 : 0.45).padding(.horizontal, 4).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity).background { W11Card() }.contentShape(Rectangle())
    }
}
private struct W11Line: View {
    let icon: String, title: String, line: String
    var on = false, value = "", tint = true
    var body: some View {
        HStack(spacing: 14) {
            Icon(icon).type(.body).foregroundStyle(tint ? Color.phosphor : Color.ink).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).type(.body)
                if !line.isEmpty { Text(line).type(.footnote).foregroundStyle(on ? Color.phosphor : Color.quiet) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if !value.isEmpty { Text(value).type(.body).foregroundStyle(Color.quiet).lineLimit(1) }
            Icon("forward").type(.caption2).foregroundStyle(Color.quiet)
        }
        .foregroundStyle(Color.ink).padding(.horizontal, 16).padding(.vertical, 7).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
    }
}
/// Rows in a card, with a line from the words to the edge.
private struct W11Rule: View { var body: some View { Color.stroke.frame(height: 0.5).padding(.leading, 54).accessibilityHidden(true) } }

private struct W11Home: View {
    let m: HomeModel
    @ObservedObject private var custom = ThemeModel.shared
    var body: some View {
        let wide = m.width > 720
        VStack(alignment: .leading, spacing: 12) {
            hero
            ForEach(m.needs) { n in Worn { $0.need(n) } }
            VStack(alignment: .leading, spacing: 12) { m.news }
            if wide {
                HStack(alignment: .top, spacing: 16) { levels; actions }
            } else { actions; levels }
            Worn { s in if let x = s.homeExtra(m) { x } }
            more(wide)
        }
        .foregroundStyle(Color.ink).padding(.horizontal, Skins.tokens.pad).padding(.top, -2)
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.greeting).type(.footnote).foregroundStyle(Color.quiet)
                Text(m.sentence).type(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
            if custom.shown("home.heart") {
                m.line(92)
                HStack(spacing: 8) {
                    Text(m.pulse.word).type(.headline)
                    if m.pulse.live { Text("\(m.pulse.number) bpm").type(.body.monospacedDigit()).foregroundStyle(Color.quiet) }
                    Spacer(minLength: 4)
                    Button(action: m.openHeart) { HStack(spacing: 6) { Text("Heart").type(.subheadline); Icon("forward").type(.caption2) }.foregroundStyle(Color.phosphor).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(PlainPress()).accessibilityHidden(true)
                }
                .padding(.horizontal, 16).frame(minHeight: 50)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).background { W11Card() }
    }
    private var actions: some View {
        WinFour(m.actions, gap: 8) { a in
            Button(action: a.go) { W11Round(title: a.title, icon: a.icon) }.buttonStyle(PlainPress()).disabled(!a.enabled).accessibilityElement(children: .combine)
        }
    }
    @ViewBuilder private var levels: some View {
        if !m.levels.isEmpty {
            VStack(spacing: 0) {
                ForEach(m.levels) { l in
                    Button(action: l.go) { LevelRow(title: l.title, value: l.value, meter: l.meter) }.buttonStyle(RowPress())
                        .modifier(Placed(first: l.id == m.levels.first?.id, last: l.id == m.levels.last?.id))
                }
            }
            .redacted(reason: m.vitals == nil ? .placeholder : []).background { W11Card() }
        }
    }
    @ViewBuilder private func more(_ wide: Bool) -> some View {
        let all = WinTile.all(m)
        if !all.isEmpty {
            GroupLabel("More about this computer").padding(.top, 6).padding(.bottom, -4)
            VStack(spacing: 0) {
                ForEach(all) { x in
                    Button(action: x.go) { W11Line(icon: x.icon, title: x.title, line: x.detail, value: x.value, tint: false) }.buttonStyle(PlainPress()).accessibilityElement(children: .combine)
                    if x.id != all.last?.id { W11Rule() }
                }
            }
            .background { W11Card() }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: wide ? 2 : 1), spacing: 12) {
                ForEach(all.filter { $0.chart != nil }) { x in
                    Button(action: x.go) {
                        VStack(alignment: .leading, spacing: 8) { Text(x.title).type(.headline); x.chart }.multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .leading).background { W11Card() }
                    }
                    .buttonStyle(PlainPress())
                }
            }
        }
    }
}

/// Search and four pills stay up; the pinned tools and the groups scroll under them.
private struct W11Tools: View {
    let m: ToolsModel
    @State private var here = ""
    @State private var jump: String?
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var tall
    var body: some View {
        if size >= .xxLarge || tall == .compact {
            VStack(alignment: .leading, spacing: 12) {
                top
                if let f = m.found { lines(f, what: true) } else { pinned; ForEach(m.groups) { g in head(g.name); lines(g.items, what: false) }; foot }
            }
            .padding(.top, 0 - Skins.tokens.gap)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                top
                if let f = m.found { ScrollView { lines(f, what: true).padding(.vertical, 12) } } else {
                    pills
                    WinShelves(m: m, here: $here, jump: $jump) { pinned } head: { head($0) } line: { lines($0, what: false) } foot: { foot.padding(.bottom, 20) }
                }
            }
            .modifier(WinFill())
        }
    }
    private var top: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tools").type(.largeTitle).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            SearchBox("Search tools", text: m.query)
        }
        .padding(.horizontal, Skins.tokens.pad)
    }
    private var pills: some View {
        let now = here.isEmpty ? m.groups.first?.name ?? "" : here
        return ScrollViewReader { to in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(m.groups) { g in
                        Button { jump = g.name } label: { Text(g.name).type(.footnote.weight(g.name == now ? .semibold : .regular)).lineLimit(1).fixedSize().modifier(W11Pill(on: g.name == now)) }
                            .buttonStyle(PlainPress()).id(g.name).accessibilityAddTraits(g.name == now ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Skins.tokens.pad)
            }
            .onChange(of: here) { _, n in withAnimation(.easeOut(duration: 0.2)) { to.scrollTo(n) } }
        }
        .padding(.top, 6)
    }
    private var pinned: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { GroupLabel("Pinned"); Button("Edit", action: m.editPins).buttonStyle(.word).accessibilityLabel("Edit pinned tools") }
            if m.pinned.isEmpty { Text("Touch and hold a tool to pin it here.").type(.body).foregroundStyle(Color.quiet) } else {
                WinFour(m.pinned, gap: 8) { t in ToolOpen(t, plain: true) { W11Round(title: t.title, icon: t.icon, on: t.on) } }
            }
        }
        .padding(.horizontal, Skins.tokens.pad).padding(.bottom, 4)
    }
    private func head(_ name: String) -> some View { GroupLabel(name).padding(.horizontal, Skins.tokens.pad).padding(.top, 16).padding(.bottom, 8) }
    private func lines(_ items: [ToolsModel.Item], what: Bool) -> some View {
        VStack(spacing: 0) {
            if items.isEmpty { EmptyNote("search", "No tool called that", "Try what you want to do, like “sign” or “slow”.") }
            ForEach(items) { t in
                ToolOpen(t, plain: true) { W11Line(icon: t.icon, title: t.title, line: what ? t.what : t.brief, on: t.on) }
                if t.id != items.last?.id { W11Rule() }
            }
        }
        .background { W11Card() }.padding(.horizontal, Skins.tokens.pad).padding(.bottom, 2)
    }
    @ViewBuilder private var foot: some View { if let n = m.note { Text(n).type(.footnote).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Skins.tokens.pad).padding(.top, 14) } }
}
