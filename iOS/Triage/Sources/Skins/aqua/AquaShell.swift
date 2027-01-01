import SwiftUI

/// Left, the name in the middle when it fits there, and right.
private struct AquaBarLayout: Layout {
    func sizeThatFits(proposal p: ProposedViewSize, subviews s: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: p.width ?? 320, height: max(44, s.map { $0.sizeThatFits(.unspecified).height }.max() ?? 44))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews s: Subviews, cache: inout ()) {
        guard s.count == 3 else { return }
        let right = s[2].sizeThatFits(.unspecified), left = s[0].sizeThatFits(ProposedViewSize(width: max(0, b.width - right.width - 8), height: nil)), gap: CGFloat = 8
        s[0].place(at: CGPoint(x: b.minX, y: b.midY), anchor: .leading, proposal: ProposedViewSize(left))
        s[2].place(at: CGPoint(x: b.maxX, y: b.midY), anchor: .trailing, proposal: ProposedViewSize(right))
        let room = max(0, b.width - left.width - right.width - 2 * gap), name = s[1].sizeThatFits(ProposedViewSize(width: room, height: nil)), w = min(name.width, room)
        let low = b.minX + left.width + gap + w / 2, high = b.maxX - right.width - gap - w / 2
        s[1].place(at: CGPoint(x: min(max(b.midX, low), max(low, high)), y: b.midY), anchor: .center, proposal: ProposedViewSize(width: room > 40 ? w : 0, height: name.height))
    }
}

/// Behind the clock: black on an iPhone, as it was. An iPad's strip is wider and the open Duo's much taller, where black
/// looks like a gap, so there it's the bar's own blue, across both sides.
struct AquaTop: View {
    /// The list down the side: only there when it's wide.
    var side = false
    @Environment(\.wideShell) private var wide
    var body: some View { (wide || side ? Palette.hex(0x2F4566) : Color.black).ignoresSafeArea() }
}

/// The blue bar, and the display as a strip under it: the pulse on every page.
struct AquaBar: View {
    let b: TopBar
    var body: some View {
        VStack(spacing: 0) {
            AquaBarLayout {
                HStack(spacing: 6) {
                    if let c = b.close { AquaBarButton(title: c.title, enabled: c.enabled, go: c.go) } else if let back = b.back { AquaBarButton(title: "Back", back: true, go: back) }
                    if let c = b.computer { c }
                }
                VStack(spacing: 0) {
                    Text(b.title).type(b.whose == nil ? .title : .headline).lineLimit(1)
                    if let w = b.whose { Text(w).type(.caption2).lineLimit(1).opacity(0.9) }
                }
                .aqRaised().accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                right
            }
            .foregroundStyle(.white).padding(.horizontal, 6)
            .background { Rectangle().fill(Aq.bar).overlay(alignment: .top) { Palette.hex(0xA9BACF).frame(height: 1) }.overlay(alignment: .bottom) { Palette.hex(0x22344C).frame(height: 1) }.ignoresSafeArea(edges: .horizontal) }
            if b.pulse { strip }
        }
        .background { AquaTop() }
    }

    private var right: some View {
        HStack(spacing: 4) {
            // the page's own buttons are drawn for a light page: white here
            if let i = b.items { HStack(spacing: 0) { i }.brightness(1) }
            if b.alerts != nil || b.help != nil {
                HStack(spacing: 0) {
                    if let a = b.alerts {
                        Button(action: a) {
                            Image(systemName: "bell.fill").font(.system(size: 17)).overlay(alignment: .topTrailing) { if b.waiting > 0 { AquaBadge(n: b.waiting).offset(x: 13, y: -11) } }.frame(width: 43, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PlainPress()).accessibilityLabel(b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting")
                    }
                    if b.alerts != nil && b.help != nil { Palette.hex(0x263B57).frame(width: 1, height: 30) }
                    if let h = b.help {
                        Button(action: h) { Text("?").font(.custom("Helvetica-Bold", fixedSize: 18)).aqRaised().frame(width: 43, height: 44).contentShape(Rectangle()) }.buttonStyle(PlainPress()).accessibilityLabel("Help")
                    }
                }
                .background { AquaKeyFace().padding(.vertical, 7) }
            }
            if let d = b.done { AquaBarButton(title: d.title, enabled: d.enabled, go: d.go) }
        }
    }

    private var strip: some View {
        BarPulse { r, line in
            HStack(spacing: 9) {
                line(33)
                HStack(spacing: 0) { Text(r.word + (r.live ? ", " : "")).type(.footnote); if r.live { Text(r.number).type(.footnote.weight(.bold)); Text(" bpm").type(.footnote) } }.fixedSize().accessibilityHidden(true)
                AquaChev(color: Palette.hex(0x46532F))
            }
            .foregroundStyle(Aq.ink).padding(.trailing, 9).frame(minHeight: 33).background { AquaGlass(round: false).ignoresSafeArea(edges: .horizontal) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Solid shapes in gray metal; the chosen one lights up blue.
private struct AquaTabArt: View {
    let pane: Pane, on: Bool
    private var symbol: String { switch pane { case .home: "house.fill"; case .files: "folder.fill"; case .remote: "display"; case .tools: "wrench.and.screwdriver.fill"; case .settings: "gearshape.fill"; default: pane.symbol } }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 22, weight: .bold)).frame(width: 34, height: 28)
            .foregroundStyle(on ? aqShine((0, 0xE3F3FF), (0.5, 0x7DBDF5), (0.52, 0x3E90E4), (1, 0x8FD0FF)) : aqShine((0, 0xC4C4C4), (1, 0x7F7F7F)))
    }
}
/// Black glass, lighter in its upper half.
struct AquaTabs: View {
    let tabs: [TabItem]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: 1) {
                        AquaTabArt(pane: i.pane, on: i.on).overlay(alignment: .topTrailing) { if i.badge > 0 { AquaBadge(n: i.badge).offset(x: 10, y: -4) } }
                        Text(i.title).font(.custom("Helvetica-Bold", fixedSize: 11)).foregroundStyle(i.on ? .white : Palette.hex(0xA8A8A8)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(LinearGradient(colors: [.white.opacity(i.on ? 0.24 : 0), .white.opacity(i.on ? 0.12 : 0)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 4))
                }
            }
        }
        .padding(.horizontal, 3).padding(.vertical, 2)
        .background {
            VStack(spacing: 0) { Color.black.frame(height: 1); Palette.hex(0x5A5A5A).frame(height: 1); aqShine((0, 0x3A3A3A), (1, 0x1B1B1B)).frame(height: 24); Color.black }.ignoresSafeArea()
        }
    }
}

/// iPad and the open Duo: a pale blue source list.
struct AquaSide: View {
    let s: Sidebar
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head("Computers")
                ForEach(s.computers) { c in
                    ComputerRow(c) {
                        HStack(spacing: 10) {
                            pic("computer")
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.name).type(.body.weight(c.on ? .bold : .regular)).lineLimit(1)
                                Text(c.bpm.map { "\(HomeWords.pulse($0)), \(Int($0.rounded())) bpm" } ?? "Reconnecting…").type(.caption).foregroundStyle(Aq.detail)
                            }
                            Spacer(minLength: 0)
                            if c.on && s.computers.count > 1 { Icon("check").type(.footnote).foregroundStyle(Aq.pick) }
                        }
                        .padding(.horizontal, 14).frame(minHeight: 48)
                    }
                }
                Button(action: s.more) { Text("Switch or Pair…").type(.subheadline).foregroundStyle(Aq.value).padding(.horizontal, 14).frame(minHeight: 44) }.buttonStyle(.plain)
                head("Triage")
                ForEach(s.pages) { i in
                    TabButton(i) {
                        HStack(spacing: 10) {
                            pic(i.icon)
                            Text(i.title).type(.body.weight(i.on ? .bold : .regular))
                            Spacer(minLength: 0)
                            if i.badge > 0 { AquaBadge(n: i.badge) }
                        }
                        .foregroundStyle(i.on ? .white : .black).padding(.horizontal, 14).frame(minHeight: 44)
                        .background { if i.on { Aq.chosen } }
                    }
                }
            }
            .padding(.vertical, 8)
        }
        .foregroundStyle(Color.black).background { Palette.hex(0xE3E9F1).ignoresSafeArea(edges: [.bottom, .leading]) }
        .background { AquaTop(side: true) }
    }
    private func head(_ t: String) -> some View { Text(t.uppercased()).type(.caption2.weight(.bold)).foregroundStyle(Aq.detail).aqPressed().padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4).accessibilityAddTraits(.isHeader) }
    @ViewBuilder private func pic(_ n: String) -> some View { if let i = Kit.of("aqua").icon(n) { Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: 28, height: 28) } }
}
