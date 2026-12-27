import SwiftUI

/// The top strip with the computer's name, or a window's title bar; under it, the pulse on every page but Home.
struct MacBar: View {
    let b: TopBar
    var body: some View {
        VStack(spacing: 0) {
            if b.root { root } else if b.close != nil { slip } else { window }
            if b.pulse { strip } else if !b.root { MacLine() }
        }
        .foregroundStyle(Color.black).background { Color.white.ignoresSafeArea() }
    }

    private var root: some View {
        HStack(spacing: 0) {
            if let c = b.computer { c } else { Text(b.title).type(.headline) }
            Spacer(minLength: dots(4))
            right
        }
        .padding(.leading, dots(10)).padding(.trailing, dots(3)).frame(minHeight: dots(33))
    }

    /// Six lines, a close box, and the name in the middle on white.
    private var window: some View {
        HStack(spacing: 0) {
            Button { b.back?() } label: { MacFrame().frame(width: dots(11), height: dots(11)).padding(dots(1)).background(Color.white).frame(width: dots(33), height: dots(33)).contentShape(Rectangle()) }
                .buttonStyle(PlainPress()).accessibilityLabel("Back").opacity(b.back == nil ? 0 : 1)
            Spacer(minLength: 0)
            title.padding(.horizontal, dots(8)).background(Color.white)
            Spacer(minLength: 0)
            HStack(spacing: 0) { right }.frame(minWidth: dots(33)).background { if b.items != nil || b.help != nil || b.done != nil { Color.white } }
        }
        .frame(minHeight: dots(33))
        .background { VStack(spacing: dots(1)) { ForEach(0..<6, id: \.self) { _ in MacLine() } }.padding(.horizontal, dots(1)).accessibilityHidden(true) }
    }
    /// A sheet: its way out at the left, in plain words.
    private var slip: some View {
        HStack(spacing: dots(6)) {
            if let c = b.close { Button(action: c.go) { Text(c.title).type(.body).lineLimit(1).frame(minHeight: dots(33)).contentShape(Rectangle()) }.buttonStyle(PlainPress()).disabled(!c.enabled).fixedSize() }
            Spacer(minLength: 0); title; Spacer(minLength: 0)
            HStack(spacing: 0) { right }.frame(minWidth: dots(30), alignment: .trailing)
        }
        .padding(.horizontal, dots(10)).padding(.top, dots(4)).frame(minHeight: dots(37))
    }
    private var title: some View {
        VStack(spacing: 0) {
            Text(b.title).type(.headline).lineLimit(1)
            if let w = b.whose { Text(w).type(.caption2).lineLimit(1) }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
    @ViewBuilder private var right: some View {
        if let i = b.items { HStack(spacing: 0) { i } }
        if let a = b.alerts {
            Button(action: a) {
                MacPicture(name: "alerts").overlay(alignment: .topTrailing) { if b.waiting > 0 { MacCount(n: b.waiting).fixedSize().offset(x: dots(8), y: -dots(7)) } }.frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PlainPress()).accessibilityLabel(b.waiting == 0 ? "Alerts" : "Alerts, \(b.waiting) waiting")
        }
        if let h = b.help { BarIcon("help", "Help", h) }
        if let d = b.done { Button(action: d.go) { Text(d.title).type(.headline).lineLimit(1).frame(minHeight: 44) }.buttonStyle(PlainPress()).disabled(!d.enabled).fixedSize().padding(.horizontal, dots(6)) }
    }

    private var strip: some View {
        VStack(spacing: 0) {
            MacLine()
            BarPulse { r, line in
                HStack(spacing: dots(10)) {
                    line(dots(29))
                    HStack(spacing: dots(7)) { Text(r.live ? r.word : "Not connected"); if r.live { Text("\(r.number) bpm") } }.type(.headline).lineLimit(1).fixedSize().accessibilityHidden(true)
                }
                .padding(.horizontal, dots(10)).frame(minHeight: dots(29))
            }
            MacLine()
        }
    }
}

/// An index tab: open at the top, its foot's corners cut by a dot or two.
private struct MacTabShape: View {
    var body: some View {
        let u = MacDot.u
        Canvas { g, s in
            let w = s.width, h = s.height
            func box(_ x: CGFloat, _ y: CGFloat, _ ww: CGFloat, _ hh: CGFloat, _ c: Color) { g.fill(Path(CGRect(x: x, y: y, width: ww, height: hh)), with: .color(c)) }
            box(0, 0, w, h - 2 * u, .black); box(u, h - 2 * u, w - 2 * u, u, .black); box(2 * u, h - u, w - 4 * u, u, .black)
            box(u, 0, w - 2 * u, h - 2 * u, .white); box(2 * u, h - 2 * u, w - 4 * u, u, .white)
        }
    }
}
struct MacTabs: View {
    let tabs: [TabItem]
    var body: some View {
        HStack(alignment: .top, spacing: dots(1)) {
            ForEach(tabs) { i in
                TabButton(i) {
                    VStack(spacing: dots(2)) {
                        MacPicture(name: i.icon).overlay(alignment: .topTrailing) { if i.badge > 0 { MacCount(n: i.badge).fixedSize().offset(x: dots(10), y: -dots(4)) } }
                        // five names side by side: the size of the tabs, whatever the text's
                        Text(i.title).font(Font((Kit.font("Ward 9", min(dots(12), 17), i.on ? .bold : .regular) ?? .systemFont(ofSize: 12)) as CTFont)).lineLimit(1).fixedSize()
                    }
                    .foregroundStyle(Color.black).padding(.top, dots(i.on ? 5 : 4)).frame(maxWidth: .infinity, alignment: .top).frame(height: dots(i.on ? 41 : 36), alignment: .top)
                    .background { MacTabShape() }.padding(.top, i.on ? 0 : dots(1)).frame(height: dots(43), alignment: .top)
                }
            }
        }
        .background { MacFill(.medium).overlay(alignment: .top) { MacLine() }.ignoresSafeArea() }
    }
}

/// iPad and the open Duo: a small window of names. The page you're on is black.
struct MacSide: View {
    let s: Sidebar
    var body: some View {
        VStack(spacing: 0) {
            ZStack { MacFill(.light); Text("Triage").type(.headline).padding(.horizontal, dots(8)).background(Color.white) }.frame(height: dots(20)); MacLine()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(s.computers) { c in
                        ComputerRow(c) {
                            HStack(spacing: dots(8)) {
                                MacPicture(name: "computer")
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(c.name).type(c.on ? .headline : .body).lineLimit(1)
                                    Text(c.bpm.map { "\(HomeWords.pulse($0)), \(Int($0.rounded())) bpm" } ?? "Not answering").type(.caption2)
                                }
                                Spacer(minLength: 0)
                                if c.on && s.computers.count > 1 { Text("✓").type(.headline) }
                            }
                            .padding(.horizontal, dots(8)).frame(minHeight: 48)
                        }
                    }
                    Button(action: s.more) { Text("Switch or pair…").type(.body).padding(.horizontal, dots(8)).frame(minHeight: 44) }.buttonStyle(.plain)
                    MacDotted().padding(.vertical, dots(4))
                    ForEach(s.pages) { i in
                        TabButton(i) {
                            HStack(spacing: dots(8)) {
                                MacPicture(name: i.icon)
                                Text(i.title).type(i.on ? .headline : .body)
                                Spacer(minLength: 0)
                                if i.badge > 0 { MacCount(n: i.badge) }
                            }
                            .padding(.horizontal, dots(8)).frame(minHeight: 44).background(Color.white).modifier(MacInvert(on: i.on))
                        }
                    }
                }
            }
        }
        .foregroundStyle(Color.black).background { Color.white.ignoresSafeArea() }
    }
}

/// The front of a drawer: a pattern, its name on a card, and a pull.
struct MacDrawerFront: View {
    let title: AnyView
    /// nil: it doesn't shut.
    var shut: Bool? = nil
    var right: AnyView? = nil
    var body: some View {
        VStack(spacing: 0) {
            MacLine()
            HStack(spacing: 0) {
                title.fixedSize(horizontal: false, vertical: true).padding(.horizontal, dots(8)).padding(.vertical, dots(2)).background { MacFrame() }.padding(.leading, dots(10)).padding(.vertical, dots(5))
                Spacer(minLength: dots(10))
                if let r = right { r }
                else if let s = shut { MacFrame().overlay(alignment: .top) { if !s { MacLine().padding(.top, dots(3)) } }.frame(width: dots(34), height: dots(10)).padding(.trailing, dots(12)) }
            }
            .fixedSize(horizontal: false, vertical: true).background { MacFill(.light) }
            MacLine()
        }
        .foregroundStyle(Color.black)
    }
}
/// Open to begin with. How you leave it is remembered.
struct MacDrawer<C: View>: View {
    let title: String
    @AppStorage private var shut: Bool
    let content: C
    init(_ title: String, id: String, @ViewBuilder content: () -> C) { self.title = title; _shut = AppStorage(wrappedValue: false, "mac1bit.shut.\(id)"); self.content = content() }
    var body: some View {
        VStack(spacing: 0) {
            Button { shut.toggle() } label: { MacDrawerFront(title: AnyView(Text(title).type(.headline)), shut: shut).contentShape(Rectangle()) }
                .buttonStyle(PlainPress()).accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(shut ? "Shut" : "Open").accessibilityAddTraits([.isHeader, .isButton])
            if !shut { content }
        }
    }
}
