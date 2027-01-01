import SwiftUI

// MARK: - The plain drawing of every piece
//
// Built from Skins.tokens alone, so it suits any look until that look draws the piece itself. The old themes' card styles
// (a bevel, System 7's frame, pinstripes, scanlines) still come from their Palette.

extension Skin {
    /// The look's colors and sizes, with your own colors laid over them.
    var t: Tokens { Skins.tokens }
    var kit: Kit { Kit.of(id) }
    var palette: Palette { Palette.all.first { $0.id == id } ?? Palette.all[0] }

    func makeTokens() -> Tokens { .from(id) }
    var scheme: ColorScheme? { kit.found ? kit.scheme : palette.scheme }

    func type(_ r: T.Role) -> (size: CGFloat, weight: UIFont.Weight) {
        let s = t.sizes
        switch r {
        case .largeTitle: return (s.h1, .semibold)
        case .title: return (max(s.title, s.h1 * 0.875), .semibold)
        case .title2: return (s.title + 1, .semibold)
        case .title3: return (s.title - 1, .semibold)
        case .headline: return (s.h2, .semibold)
        case .body, .callout: return (s.body, .regular)
        case .subheadline: return (max(s.small, s.body - 1), .regular)
        case .footnote, .caption: return (s.small, .regular)
        case .caption2: return (max(12, s.small - 1), .regular)
        }
    }

    func cut(_ family: String, _ points: CGFloat, _ weight: UIFont.Weight) -> (family: String, points: CGFloat) { (family, points) }

    func icon(_ name: String?, symbol: String, on: Bool, side: CGFloat, dark: Bool) -> AnyView? {
        guard let name else { return nil }
        if !kit.found, palette.pixels, let i = PixelIcons.image(name) { return AnyView(PixelPicture(image: i, side: side)) }
        if kit.pixel > 0 {
            // true pixels, scaled by whole numbers of the screen's own
            guard let i = kit.icon(name, on: on, small: side < 28, dark: dark) else { return nil }
            return AnyView(PixelPicture(image: i, side: side))
        }
        guard let i = kit.icon(name, on: on, dark: dark) else { return nil }
        return AnyView(Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: side, height: side))
    }

    // MARK: The shell

    func backdrop() -> AnyView { AnyView(ThemeBackdrop()) }

    func shell(_ s: Shell) -> AnyView {
        if s.wide {
            return AnyView(HStack(spacing: 0) {
                if !s.full {
                    sidebar(s.sidebar).frame(width: 260)
                    Rectangle().fill(self.t.line).frame(width: max(0.5, self.t.border)).ignoresSafeArea()
                }
                s.page(0).frame(maxWidth: .infinity)
            })
        }
        return AnyView(VStack(spacing: 0) {
            s.page(0).frame(maxHeight: .infinity)
            if !s.typing && !s.full { tabBar(s.tabs) }
        })
    }

    func tabBar(_ tabs: [TabItem]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 3) {
                        TabIcon(i, side: 25)
                        Text(i.title).type(.caption2.weight(i.on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(i.on ? self.t.accent : self.t.dim)
                    .frame(maxWidth: .infinity, minHeight: 52)
                }
            }
        }
        .padding(.top, 4)
        .background { self.t.surface.overlay(alignment: .top) { Rectangle().fill(self.t.line).frame(height: max(0.5, self.t.border)) }.ignoresSafeArea() })
    }

    func sidebar(_ s: Sidebar) -> AnyView {
        AnyView(ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        HStack(spacing: 10) {
                            Circle().fill(c.live ? self.t.good : self.t.busy).frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.name).type(.body.weight(c.on ? .semibold : .regular)).lineLimit(1)
                                Text(c.bpm.map { "\(Int($0.rounded())) bpm, \(HomeWords.pulse($0))" } ?? "Reconnecting…").type(.footnote).foregroundStyle(self.t.dim)
                            }
                            Spacer(minLength: 0)
                            if c.on && s.computers.count > 1 { Icon("check").type(.footnote).foregroundStyle(self.t.accent) }
                        }
                        .padding(.horizontal, 12).frame(minHeight: 48)
                    }
                }
                Button(action: s.more) { Text("Switch or pair…").type(.subheadline).foregroundStyle(self.t.dim).padding(.horizontal, 12).frame(minHeight: 44) }.buttonStyle(.plain)
                Rectangle().fill(self.t.line).frame(height: 1).padding(.horizontal, 12).padding(.vertical, 8).accessibilityHidden(true)
                ForEach(s.pages) { i in
                    TabButton(i) {
                        HStack(spacing: 12) {
                            Icon(i.icon, on: i.on).type(.body).foregroundStyle(i.on ? self.t.accent : self.t.dim)
                            Text(i.title).type(.body.weight(i.on ? .semibold : .medium)).foregroundStyle(i.on ? self.t.selectionInk : self.t.ink)
                            Spacer(minLength: 0)
                            if i.badge > 0 { CountBadge(i.badge) }
                        }
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(i.on ? self.t.selection : .clear, in: RoundedRectangle(cornerRadius: min(self.t.radius, 10), style: .continuous))
                    }
                }
            }
            .padding(10)
        }
        .background { self.t.sidebar.ignoresSafeArea() })
    }

    func topBar(_ b: TopBar) -> AnyView {
        let leading = HStack(spacing: 4) {
            if let c = b.close { Button(c.title, action: c.go).buttonStyle(SkinButton(kind: .text)).fixedSize() }
            else if let back = b.back { BarIcon("back", "Back", back) }
        }
        let trailing = HStack(spacing: 4) {
            if let i = b.items { HStack(spacing: 4) { i } }
            if let a = b.alerts { BarIcon("alerts", b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting", count: b.waiting, a) }
            if let h = b.help { BarIcon("help", "Help", h) }
            if let d = b.done { Button(d.title, action: d.go).buttonStyle(SkinButton(kind: .text)).disabled(!d.enabled).fixedSize() }
        }
        return AnyView(Group {
            // the page's own name, in the middle, unless the computer's name has the bar to itself
            if b.computer == nil && !b.root {
                MiddleBar {
                    leading
                    VStack(spacing: 0) {
                        Text(b.title).type(.headline).lineLimit(1)
                        if let w = b.whose { Text(w).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1) }
                    }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    trailing
                }
            } else { HStack(spacing: 4) { leading; if let c = b.computer { c }; Spacer(minLength: 0); trailing } }
        }
        .foregroundStyle(self.t.ink)
        .padding(.leading, b.back != nil && b.close == nil ? max(0, self.t.pad - 12) : self.t.pad).padding(.trailing, b.done != nil ? self.t.pad : max(0, self.t.pad - 12))
        .frame(minHeight: 48)
        .background { backdrop().ignoresSafeArea() })
    }

    func computerName(_ c: ComputerName) -> AnyView {
        AnyView(HStack(spacing: 10) {
            Circle().fill(c.live ? self.t.good : self.t.busy).frame(width: 8, height: 8)
            Text(c.name).type(.headline).lineLimit(1)
            Icon("down").type(.footnote).foregroundStyle(self.t.dim)
            if c.count > 1 { HStack(spacing: 4) { ForEach(0..<c.count, id: \.self) { i in Circle().fill(i == c.index ? self.t.accent : self.t.edge.opacity(0.5)).frame(width: 5, height: 5) } } }
        }
        .foregroundStyle(self.t.ink).frame(minHeight: 44))
    }

    func header(_ h: Header) -> AnyView {
        // a page further in has its name in the bar: here, only what it found
        let words = h.sentence ?? (h.root || h.home ? h.title : nil)
        let small = !h.home && h.sentence != nil
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            if let words {
                VStack(alignment: .leading, spacing: 2) {
                    if let o = h.over ?? (h.root && h.sentence != nil ? h.title : nil) { Text(o).type(.body).foregroundStyle(self.t.dim) }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(words).type(small ? .title : .largeTitle).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        if !h.home && !small, let p = h.pulse { PulseWords(p) }
                    }
                    if let n = h.note { Text(n).type(.subheadline).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 2) }
                }
                .padding(.horizontal, self.t.pad).padding(.bottom, 8)
            }
            if let p = h.pulse {
                if h.home {
                    h.line(104).padding(.top, 4)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(p.word).type(.headline)
                        if p.live { Text("\(p.number) bpm").type(.body.monospacedDigit()).foregroundStyle(self.t.dim) }
                    }
                    .padding(.horizontal, self.t.pad).padding(.top, 8).accessibilityHidden(true)
                } else if small || words == nil {
                    HStack(alignment: .bottom, spacing: 12) { h.line(40); PulseWords(p).padding(.trailing, self.t.pad) }
                } else { h.line(40) }
            }
        }
        .foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading))
    }

    var railWidth: CGFloat? { nil }
    func rail(_ r: RailLook) -> AnyView { AnyView(EmptyView()) }

    func beatBar() -> AnyView? { nil }

    // MARK: The pulse

    func pulse(_ size: PulseSize) -> PulseLook {
        var p = PulseLook()
        let k = kit
        p.width = (size == .small ? smallPulse("width") : nil) ?? k.number("pulse", "width") ?? 2
        p.gap = (size == .small ? smallPulse("gap") : nil) ?? k.number("pulse", "gap") ?? 20
        p.old = Double(k.number("pulse", "old") ?? 0.6)
        p.glow = k.number("pulse", "glow") ?? (palette.glow ? 6 : 0)
        if size == .heart { p.grid = k.text("pulse", "grid").flatMap { k.color($0) } ?? self.t.line }
        if size == .small { p.width = min(p.width, 1.75) }
        return p
    }
    private func smallPulse(_ key: String) -> CGFloat? { ((kit.more["pulseSmall"] as? [String: Any])?[key] as? NSNumber).map { CGFloat($0.doubleValue) } }

    // MARK: Groups and rows

    func panel(_ p: Panel) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 8) {
            if let x = p.title { x.type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6) }
            if p.clear { p.content } else { card(p.content) }
            if let n = p.note { n.type(.footnote).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(.horizontal, self.t.pad))
    }

    func row(_ content: AnyView, _ place: RowPlace) -> AnyView {
        AnyView(content
            .frame(maxWidth: .infinity, minHeight: place.flush ? nil : max(28, self.t.row - 16), alignment: .leading)
            .padding(.horizontal, place.flush ? 0 : self.t.inset).padding(.vertical, place.flush ? 0 : 10)
            .overlay(alignment: .bottom) {
                if !place.last && !place.bare { Rectangle().fill(self.t.line).frame(height: max(0.5, self.t.border)).padding(.horizontal, self.t.inset).accessibilityHidden(true) }
            })
    }

    var rowTitle: T { .body }

    func foot(_ content: AnyView, answer: Bool) -> AnyView {
        AnyView(content.padding(.horizontal, self.t.pad).padding(.vertical, 8).frame(maxWidth: 640).frame(maxWidth: .infinity).background { self.backdrop().ignoresSafeArea() })
    }

    func card(_ content: AnyView) -> AnyView { AnyView(content.frame(maxWidth: .infinity, alignment: .leading).modifier(ThemedCard())) }

    func box(_ content: AnyView) -> AnyView { card(content) }

    func heading(_ text: String) -> AnyView { AnyView(Text(text).type(.headline).foregroundStyle(self.t.ink).frame(maxWidth: .infinity, alignment: .leading)) }

    func pressedRow() -> AnyView { AnyView(RoundedRectangle(cornerRadius: min(self.t.radius, 12), style: .continuous).fill(self.t.selection)) }

    // MARK: Controls

    func button(_ b: ButtonLook) -> AnyView {
        let r = min(self.t.radius >= 12 ? 100 : self.t.radius, 100)
        switch b.kind {
        case .text:
            return AnyView(b.label.type(.body.weight(.semibold)).foregroundStyle(b.destructive ? Color.coral : Color.phosphor).opacity(b.enabled ? b.pressed ? 0.6 : 1 : 0.45)
                .frame(minHeight: 44).contentShape(Rectangle()))
        case .small:
            return AnyView(b.label.type(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(b.destructive ? Color.coral : self.t.buttonInk).opacity(b.enabled ? 1 : 0.45)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(b.pressed ? self.t.selection : self.t.button, in: RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(b.enabled ? self.t.edge : self.t.track, lineWidth: max(1, self.t.border)))
                .contentShape(Rectangle().inset(by: -4)))
        default:
            let filled = b.kind != .soft, fill = b.kind == .danger ? Skins.tokens.danger! : self.t.action, ink = b.kind == .danger ? Skins.tokens.dangerInk : self.t.actionInk
            return AnyView(b.label.type(.headline).multilineTextAlignment(.center)
                .foregroundStyle(!b.enabled ? AnyShapeStyle(self.t.hint) : filled ? AnyShapeStyle(ReadableOn(fill: fill, ink: ink)) : AnyShapeStyle(b.destructive ? Color.coral : self.t.buttonInk))
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: b.wide ? .infinity : nil, minHeight: self.t.buttonHeight)
                .background(filled ? b.enabled ? fill : self.t.track : b.pressed ? self.t.selection : self.t.button, in: RoundedRectangle(cornerRadius: r, style: .continuous))
                .overlay { if filled && b.pressed { RoundedRectangle(cornerRadius: r, style: .continuous).fill(.black.opacity(0.18)) } }
                .overlay { if !filled { RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(b.enabled ? self.t.edge : self.t.track, lineWidth: max(1, self.t.border)) } }
                .contentShape(Rectangle()))
        }
    }

    /// nil: the phone's own switch, in the look's color.
    func toggle(_ on: Bool, enabled: Bool) -> AnyView? { nil }

    var toggleLeads: Bool { false }

    func check(_ s: CheckState, enabled: Bool) -> AnyView {
        AnyView(ZStack {
            if s == .off { RoundedRectangle(cornerRadius: min(6, self.t.radius)).strokeBorder(self.t.edge, lineWidth: 1.5) }
            else {
                RoundedRectangle(cornerRadius: min(6, self.t.radius)).fill(self.t.accent)
                if s == .on { Icon("check").font(.system(size: 13, weight: .bold)).foregroundStyle(ReadableOn(fill: self.t.accent, ink: self.t.accentInk)) }
                else { Capsule().fill(ReadableOn(fill: self.t.accent, ink: self.t.accentInk)).frame(width: 10, height: 2.5) }
            }
        }
        .frame(width: 22, height: 22).opacity(enabled ? 1 : 0.45))
    }

    func choice(_ c: ChoiceLook) -> AnyView {
        let r = self.t.radius >= 12 ? 100 : self.t.radius
        return AnyView(HStack(spacing: 0) {
            ForEach(c.options) { o in
                ChoiceButton(o) {
                    HStack(spacing: 6) {
                        if let i = o.icon { Icon(i, on: o.on).type(.subheadline) }
                        if !o.title.isEmpty { Text(o.title).type(.subheadline.weight(o.on ? .semibold : .medium)).multilineTextAlignment(.center).minimumScaleFactor(0.8) }
                    }
                    .foregroundStyle(o.on ? self.t.selectionInk : self.t.dim)
                    .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 38)
                    .background(o.on ? self.t.selection : .clear, in: RoundedRectangle(cornerRadius: max(0, r - 3), style: .continuous))
                }
            }
        }
        .padding(3)
        .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(self.t.edge, lineWidth: max(1, self.t.border))))
    }

    func menuLabel(_ text: String) -> AnyView {
        AnyView(HStack(spacing: 6) { Text(text).type(.body).lineLimit(1); Icon("down").type(.footnote) }.foregroundStyle(self.t.dim).frame(minHeight: 44).contentShape(Rectangle()))
    }

    func slider(_ s: SliderLook) -> AnyView {
        let x = 10 + (s.width - 20) * min(max(s.fraction, 0), 1)
        return AnyView(ZStack(alignment: .leading) {
            Capsule().fill(self.t.track).frame(height: 4)
            Capsule().fill(self.t.accent).frame(width: max(4, x), height: 4)
            Circle().fill(self.t.ink).overlay(Circle().strokeBorder(self.t.surface, lineWidth: 3)).frame(width: 26, height: 26).offset(x: x - 13)
        }
        .opacity(s.enabled ? 1 : 0.45).frame(height: 44))
    }

    func field(_ f: FieldLook) -> AnyView {
        let r = self.t.radius >= 12 ? 23 : self.t.radius
        return AnyView(HStack(spacing: 10) {
            if let i = f.icon { Icon(i).type(.body).foregroundStyle(self.t.dim) }
            f.content.type(.body).foregroundStyle(self.t.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: self.t.field_)
        .background(self.t.surface, in: RoundedRectangle(cornerRadius: r, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(f.trouble ? Color.coral : f.focused ? self.t.accent : self.t.edge, lineWidth: f.focused ? 2 : max(1, self.t.border))))
    }

    func meter(_ m: Meter) -> AnyView {
        AnyView(GeometryReader { g in
            let f = min(max(m.fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(self.t.track).frame(height: 4)
                if self.palette.oneBit { VitalFill(stress: m.tone == .warn ? 1 : m.tone == .busy ? 0.6 : 0).frame(width: max(4, g.size.width * f), height: 7) }
                else { Capsule().fill(m.color).frame(width: max(4, g.size.width * f), height: 4) }
                if let k = m.mark {
                    // two points of the page on either side, so the mark shows on full and empty alike
                    Rectangle().fill(self.t.surface).frame(width: 6, height: 12).overlay { Capsule().fill(self.t.dim).frame(width: 2) }.offset(x: g.size.width * min(max(k, 0), 1) - 3)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12).accessibilityHidden(true))
    }

    func progress(_ fraction: Double?) -> AnyView {
        guard let f = fraction else { return AnyView(BusyDots()) }
        return meter(Meter(fraction: f, tone: .accent))
    }

    // MARK: Bigger pieces

    func round(_ a: RoundLook) -> AnyView { AnyView(RoundDefault(look: a, shape: self.t.radius >= 12 ? 100 : self.t.radius)) }

    func toolTile(_ x: ToolTile) -> AnyView {
        AnyView(HStack(alignment: .top, spacing: 12) {
            Icon(x.icon).type(.title3.weight(.regular)).foregroundStyle(self.t.accent).frame(width: 24).padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(x.title).type(.body.weight(.medium)).foregroundStyle(self.t.ink)
                if !x.brief.isEmpty { Text(x.brief).type(.footnote).foregroundStyle(x.on ? self.t.accent : self.t.dim) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading).contentShape(Rectangle()))
    }

    func need(_ n: Need) -> AnyView {
        AnyView(card(AnyView(VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Icon(n.icon).type(.body).foregroundStyle(n.warm ? Color.amber : Color.phosphor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.title).type(.headline)
                    Text(n.line).type(.subheadline).foregroundStyle(self.t.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            n.actions
        }
        .padding(self.t.inset))))
    }

    func shares(_ parts: [Share]) -> AnyView {
        AnyView(GeometryReader { g in
            let gap: CGFloat = 3, room = g.size.width - gap * CGFloat(max(parts.count - 1, 0)), r = min(6, self.t.radius)
            HStack(spacing: gap) {
                ForEach(parts) { x in
                    ZStack {
                        if x.state == .off { RoundedRectangle(cornerRadius: r).strokeBorder(Color.hint, lineWidth: 1.5) }
                        else { RoundedRectangle(cornerRadius: r).fill(Color.phosphor.opacity(x.state == .on ? 1 : 0.5)) }
                    }
                    .frame(width: max(6, room * CGFloat(x.part)))
                }
            }
        }
        .frame(height: 28))
    }

    func fileRow(_ f: FileLook) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if f.picking { check(f.picked ? .on : .off, enabled: true) }
            Group { if let x = f.thumb { x } else { Icon(f.icon).type(.title3.weight(.regular)).foregroundStyle(f.folder ? self.t.folder ?? self.t.accent : self.t.dim) } }.frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).type(.body.weight(f.picked ? .semibold : .regular)).lineLimit(1).truncationMode(.middle)
                if !f.detail.isEmpty { Text(f.detail).type(.footnote).foregroundStyle(self.t.dim).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if !f.size.isEmpty { Text(f.size).type(.subheadline.monospacedDigit()).foregroundStyle(self.t.dim) }
        }
        .foregroundStyle(self.t.ink).contentShape(Rectangle()))
    }

    func fileCell(_ f: FileLook) -> AnyView {
        AnyView(VStack(spacing: 6) {
            Group { if let x = f.thumb { x } else { Icon(f.icon).font(.system(size: 44)).foregroundStyle(f.folder ? self.t.folder ?? self.t.accent : self.t.dim) } }.frame(width: 72, height: 72)
                .overlay(alignment: .topTrailing) { if f.picking { check(f.picked ? .on : .off, enabled: true).offset(x: 6, y: -6) } }
            Text(f.name).type(.footnote).lineLimit(2).multilineTextAlignment(.center)
            Text([f.size, f.when].filter { !$0.isEmpty }.joined(separator: " · ")).type(.caption2).foregroundStyle(self.t.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(self.t.ink).padding(6).frame(maxWidth: .infinity)
        .background(f.picked ? self.t.selection : .clear, in: RoundedRectangle(cornerRadius: min(self.t.radius, 12), style: .continuous)).contentShape(Rectangle()))
    }

    func bigNumber(_ value: String, unit: String, word: String?) -> AnyView {
        AnyView(HStack(alignment: .lastTextBaseline, spacing: 8) {
            Text(value).modifier(BigFigure(size: 64)).contentTransition(.numericText())
            VStack(alignment: .leading, spacing: 0) {
                Text(unit).type(.body).foregroundStyle(self.t.dim)
                if let word { Text(word).type(.headline) }
            }
        }
        .foregroundStyle(self.t.ink).lineLimit(1))
    }

    func empty(_ e: EmptyLook) -> AnyView {
        AnyView(VStack(alignment: .leading, spacing: 6) {
            Icon(e.icon).type(.title3).foregroundStyle(self.t.dim)
            Text(e.title).type(.headline)
            if !e.line.isEmpty { Text(e.line).type(.subheadline).foregroundStyle(self.t.dim) }
            if let a = e.action { a.padding(.top, 8) }
        }
        .foregroundStyle(self.t.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading))
    }

    func facts(_ title: String, _ rows: [(icon: String, text: String)]) -> AnyView? { nil }

    func strip(_ s: Strip) -> AnyView {
        AnyView(HStack(spacing: 12) {
            if let i = s.icon { Icon(i).type(.subheadline).foregroundStyle(s.warm ? Color.amber : Color.phosphor) }
            Text(s.text).type(.subheadline.weight(.medium)).lineLimit(3).multilineTextAlignment(.leading)
            if let a = s.action { Spacer(minLength: 0); Button(a.title, action: a.go).buttonStyle(SkinButton(kind: .text)) }
        }
        .foregroundStyle(self.t.ink).padding(.horizontal, 18).padding(.vertical, s.action == nil ? 10 : 0).frame(minHeight: 44)
        .background { RoundedRectangle(cornerRadius: self.t.radius >= 12 ? 22 : self.t.radius, style: .continuous).fill(self.t.surface).shadow(color: self.t.shadow, radius: 12, y: 6) }
        .overlay(RoundedRectangle(cornerRadius: self.t.radius >= 12 ? 22 : self.t.radius, style: .continuous).strokeBorder(self.t.line, lineWidth: max(1, self.t.border))))
    }

    func dialog(_ d: DialogLook) -> AnyView {
        let r = self.t.radius >= 12 ? 28 : self.t.radius
        return AnyView(ZStack(alignment: .bottom) {
            self.t.shade.ignoresSafeArea().onTapGesture(perform: d.close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 14) {
                Text(d.title).type(.title2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let m = d.message { DialogScroll { m.type(.body).foregroundStyle(self.t.dim).frame(maxWidth: .infinity, alignment: .leading) } }
                if let f = d.fields { f }
                DialogButtons(d.buttons).padding(.top, 6)
            }
            .foregroundStyle(self.t.ink).padding(24).frame(maxWidth: 460)
            .background { RoundedRectangle(cornerRadius: r, style: .continuous).fill(self.t.surface).shadow(color: self.t.shadow, radius: 24, y: 12) }
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(self.t.line, lineWidth: max(1, self.t.border)))
            .padding(12)
        })
    }

    /// A key on Remote's keyboard, already the right size.
    func key(_ label: AnyView, on: Bool, locked: Bool) -> AnyView {
        AnyView(label.foregroundStyle(on ? AnyShapeStyle(ReadableOn(fill: self.t.accent, ink: self.t.accentInk)) : AnyShapeStyle(self.t.ink))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(on ? self.t.accent : self.t.surface, in: RoundedRectangle(cornerRadius: self.t.radius >= 12 ? 10 : min(self.t.radius, 6), style: .continuous))
            .overlay { if self.t.radius < 12 { RoundedRectangle(cornerRadius: min(self.t.radius, 6)).strokeBorder(self.t.edge) } })
    }

    /// Remote's trackpad, behind the fingers.
    func pad(_ hint: String) -> AnyView {
        AnyView(card(AnyView(Text(hint).type(.body).multilineTextAlignment(.center).foregroundStyle(self.t.dim).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity))))
    }

    // MARK: Whole pages and extras

    func home(_ m: HomeModel) -> AnyView? { nil }
    func heart(_ m: HeartModel) -> AnyView? { nil }
    func space(_ m: SpaceModel) -> AnyView? { nil }
    func apps(_ m: AppsModel) -> AnyView? { nil }
    func tools(_ m: ToolsModel) -> AnyView? { nil }
    var extras: [Extra] { [] }
    func swatch(_ colors: [Color], on: Bool) -> AnyView {
        AnyView(Circle().fill(colors.last ?? self.t.accent).frame(width: 30, height: 30).overlay(Circle().strokeBorder(on ? self.t.ink : self.t.dim.opacity(0.4), lineWidth: on ? 3 : 1)))
    }
    func overlay() -> AnyView? { nil }
    func sheetOverlay() -> AnyView? { nil }
    func homeExtra(_ m: HomeModel) -> AnyView? { nil }
    func heartExtra(_ m: HeartModel) -> AnyView? { nil }
    func happened(_ e: SkinEvent) {}
}

// MARK: - Helpers any look can use

/// The ink that goes on a fill: the look's own, or whichever of black and white reads.
struct ReadableOn: ShapeStyle {
    let fill: Color, ink: Color?
    func resolve(in e: EnvironmentValues) -> Color.Resolved { (ink ?? Readable.on(fill, e.colorScheme)).resolve(in: e) }
}

/// A tab or a sidebar page: the button, its voice, and its shortcut are done; you draw the label.
struct TabButton<L: View>: View {
    let item: TabItem
    let label: L
    init(_ item: TabItem, @ViewBuilder label: () -> L) { self.item = item; self.label = label() }
    var body: some View {
        let n = (Pane.allCases.firstIndex(of: item.pane) ?? 0) + 1
        Button { UISelectionFeedbackGenerator().selectionChanged(); item.go() } label: { label.contentShape(Rectangle()) }
            .buttonStyle(PlainPress())
            .keyboardShortcut(KeyEquivalent(Character("\(n)")), modifiers: .command)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityValue(item.badge > 0 ? "\(item.badge) waiting" : "")
            .accessibilityAddTraits(item.on ? [.isButton, .isSelected] : .isButton)
            .accessibilityShowsLargeContentViewer { Label { Text(item.title) } icon: { Image(systemName: item.pane.symbol) } }
    }
}
/// A tab's icon with its count.
struct TabIcon: View {
    let item: TabItem, side: CGFloat
    @Environment(\.colorScheme) private var scheme
    init(_ item: TabItem, side: CGFloat) { self.item = item; self.side = side }
    var body: some View {
        Worn { s in
            let n = IconNames.find(item.icon)
            (s.icon(n.kit, symbol: n.symbol, on: item.on, side: side, dark: scheme == .dark) ?? AnyView(Image(systemName: n.symbol).font(.system(size: side * 0.8))))
                .frame(width: side, height: side)
                .overlay(alignment: .topTrailing) { if item.badge > 0 { CountBadge(item.badge).offset(x: 9, y: -5) } }
        }
    }
}
struct CountBadge: View {
    let n: Int
    init(_ n: Int) { self.n = n }
    var body: some View {
        let t = Skins.tokens
        Text(n > 9 ? "9+" : "\(n)").font(.system(size: 11, weight: .bold)).foregroundStyle(ReadableOn(fill: t.danger!, ink: t.dangerInk))
            .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16).background(t.danger!, in: Capsule())
    }
}
struct ComputerRow<L: View>: View {
    let computer: Sidebar.Computer
    let label: L
    init(_ c: Sidebar.Computer, @ViewBuilder label: () -> L) { computer = c; self.label = label() }
    var body: some View {
        Button(action: computer.show) { label.contentShape(Rectangle()) }
            .buttonStyle(PlainPress())
            .contextMenu { Button(role: .destructive, action: computer.close) { Label("Disconnect", systemImage: "xmark") } }
            .accessibilityElement(children: .combine).accessibilityAddTraits(computer.on ? .isSelected : [])
    }
}
/// A button in the top bar that's only an icon.
struct BarIcon: View {
    let icon: String, label: String, count: Int, go: () -> Void
    init(_ icon: String, _ label: String, count: Int = 0, _ go: @escaping () -> Void) { self.icon = icon; self.label = label; self.count = count; self.go = go }
    var body: some View {
        Button(action: go) {
            Icon(icon).type(.title3.weight(.regular)).overlay(alignment: .topTrailing) { if count > 0 { CountBadge(count).offset(x: 8, y: -6) } }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(PlainPress()).accessibilityLabel(label)
    }
}
struct ChoiceButton<L: View>: View {
    let o: ChoiceLook.Option
    let label: L
    init(_ o: ChoiceLook.Option, @ViewBuilder label: () -> L) { self.o = o; self.label = label() }
    var body: some View {
        Button { guard !o.on else { return }; UISelectionFeedbackGenerator().selectionChanged(); o.go() } label: { label.contentShape(Rectangle()) }
            .buttonStyle(PlainPress()).accessibilityElement(children: .ignore).accessibilityLabel(o.spoken ?? o.title)
            .accessibilityAddTraits(o.on ? [.isButton, .isSelected] : .isButton)
    }
}
/// "78 bpm, Calm"
struct PulseWords: View {
    let p: PulseReading
    init(_ p: PulseReading) { self.p = p }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(p.number).type(.headline.monospacedDigit()).foregroundStyle(Color.ink)
            Text(p.live ? "bpm, \(p.word)" : "bpm").type(.body).foregroundStyle(Color.quiet)
        }
        .lineLimit(1).fixedSize().accessibilityHidden(true)
    }
}
struct PlainPress: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.6 : 1) } }

/// Big figures scale a little with the reader's text, not all the way.
struct BigFigure: ViewModifier {
    let size: CGFloat
    @ScaledMetric(relativeTo: .largeTitle) private var k: CGFloat = 1
    func body(content: Content) -> some View { content.font(.hero(size * min(k, 1.4), weight: .medium)) }
}
/// Pixel art, scaled by a whole number of the screen's own pixels.
struct PixelPicture: View {
    let image: UIImage, side: CGFloat
    @Environment(\.displayScale) private var scale
    var body: some View {
        let px = image.size.width * image.scale, k = max(1, (side * scale / px).rounded(.down)), w = px * k / scale
        Image(uiImage: image).resizable().interpolation(.none).frame(width: w, height: w)
    }
}
struct BusyDots: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.35, paused: still)) { c in
            let n = still ? 1 : Int(c.date.timeIntervalSinceReferenceDate / 0.35) % 3
            HStack(spacing: 4) { ForEach(0..<3, id: \.self) { i in Circle().fill(Color.quiet).frame(width: 5, height: 5).opacity(i == n ? 1 : 0.35) } }
        }
        .frame(height: 20).accessibilityLabel("Working")
    }
}
struct RoundDefault: View {
    let look: RoundLook
    let shape: CGFloat
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 60
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let t = Skins.tokens, side = min(size, 84)
        VStack(spacing: 8) {
            Icon(look.icon, on: look.on).font(.system(size: side * 0.36)).foregroundStyle(t.accent)
                .frame(width: side, height: side)
                .background(t.surface, in: RoundedRectangle(cornerRadius: min(shape, side / 2), style: .continuous))
                .overlay { if shape < 12 { RoundedRectangle(cornerRadius: shape).strokeBorder(t.edge, lineWidth: max(1, t.border)) } }
            Text(look.title).type(.footnote.weight(.medium)).multilineTextAlignment(.center).foregroundStyle(t.ink).fixedSize(horizontal: false, vertical: true)
        }
        .opacity(enabled ? 1 : 0.45).frame(maxWidth: .infinity, alignment: .top).contentShape(Rectangle())
    }
}
/// A long message scrolls instead of pushing the buttons off the screen.
struct DialogScroll<C: View>: View {
    @ViewBuilder let content: C
    var body: some View { ViewThatFits(in: .vertical) { content.fixedSize(horizontal: false, vertical: true); ScrollView { content }.frame(maxHeight: 320) } }
}
/// Two short answers sit side by side; more, or longer, stack with the main one on top.
struct DialogButtons: View {
    let buttons: [AnyView]
    init(_ b: [AnyView]) { buttons = b }
    var body: some View {
        if buttons.count <= 2 {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { ForEach(buttons.indices, id: \.self) { buttons[$0].fixedSize(horizontal: false, vertical: true).lineLimit(1).frame(maxWidth: .infinity) } }
                stack
            }
        } else { stack }
    }
    private var stack: some View { VStack(spacing: 10) { ForEach(buttons.indices.reversed(), id: \.self) { buttons[$0] } } }
}
