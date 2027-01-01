import SwiftUI
import AppKit

/// The heartbeat in the title bar, the pane at the left, and one sheet for the page. A narrow window keeps only the pane's pictures,
/// and the Navigation button opens the pane over the page.
struct W11Shell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @AppStorage("w11.paneHidden") private var hidden = false
    @State private var over = false
    var body: some View {
        GeometryReader { geo in
            let tight = geo.size.width < 1008, slim = tight || hidden
            VStack(spacing: 0) {
                W11Bar(tight: tight) { if tight { over.toggle() } else { hidden.toggle() } }.frame(height: 48)
                HStack(spacing: 0) {
                    W11Pane(slim: slim) { over = false }.frame(width: slim ? 48 : 240 + (Face.scale - 1) * 100)
                    parts.page
                        .background { PageGround(own: W11.sheet) }
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 8))
                        .overlay(alignment: .topLeading) { W11SheetEdge().stroke(W11.cardLine, lineWidth: 1).allowsHitTesting(false) }
                }
                .overlay(alignment: .topLeading) {
                    if over && tight {
                        ZStack(alignment: .topLeading) {
                            Color.black.opacity(0.001).contentShape(Rectangle()).onTapGesture { over = false }.accessibilityHidden(true)
                            Button("") { over = false }.keyboardShortcut(.cancelAction).buttonStyle(.plain).opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
                            W11Pane(slim: false) { over = false }.frame(width: 240 + (Face.scale - 1) * 100).background { W11.flyout }
                                .clipShape(UnevenRoundedRectangle(topTrailingRadius: 8)).overlay { UnevenRoundedRectangle(topTrailingRadius: 8).strokeBorder(Skins.current.palette.windowEdge, lineWidth: 1) }
                        }
                    }
                }
            }
        }
        .background { W11.glow.ignoresSafeArea() }
        .ignoresSafeArea(edges: .top)
        .background { Button("") { hidden.toggle() }.keyboardShortcut("s", modifiers: [.command, .option]).buttonStyle(.plain).opacity(0).accessibilityHidden(true) }
    }
}
/// The sheet's line, along the top and left only.
private struct W11SheetEdge: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: r.maxY)); p.addLine(to: CGPoint(x: 0.5, y: 8.5))
        p.addArc(center: CGPoint(x: 8.5, y: 8.5), radius: 8, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: 0.5))
        return p
    }
}

/// A picture you can press: nothing around it until it's pointed at.
struct W11Icon: View {
    let icon: String, symbol: String
    var words: String? = nil
    var on = false, side: CGFloat = 40, tall: CGFloat = 36
    let help: String, run: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: run) {
            HStack(spacing: 8) { Icon(kit: icon, symbol, size: 16); if let words { Text(words).font(W11.font()).lineLimit(1).fixedSize() } }
                .foregroundStyle(enabled ? Theme.ink : W11.off).padding(.horizontal, words == nil ? 0 : 11).frame(minWidth: side, minHeight: tall)
                .background { RoundedRectangle(cornerRadius: 4).fill(on ? W11.row : hover && enabled ? W11.rowDown : .clear) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.iconHelp(help).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct W11Bar: View {
    let tight: Bool, pane: () -> Void
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        let big = model.route == .home || model.route == .heart || model.route == nil
        ZStack {
            DragArea()
            HStack(spacing: 0) {
                if !store.chromeOn { Color.clear.frame(width: 72, height: 1) }
                W11Icon(icon: "back", symbol: "chevron.left", help: "Back (⌘[)") { model.goBack() }.disabled(!model.canGoBack)
                Button(action: pane) { W11Lines().stroke(Theme.ink, lineWidth: 1.2).frame(width: 14, height: 10).frame(width: 40, height: 36).contentShape(Rectangle()) }.buttonStyle(.plain).iconHelp("Navigation (⌥⌘S)")
                WinActive { on in
                    HStack(spacing: 16) { W11Mark(); Text("Triage").font(W11.font(12)).foregroundStyle(on ? Theme.ink : W11.off).fixedSize() }.padding(.leading, 12).allowsHitTesting(false)
                }
                Spacer(minLength: 12)
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 14, focusToken: model.searchFocus) { model.route = .search }.frame(minWidth: 150, maxWidth: tight ? 300 : 368)
                Spacer(minLength: 12)
                Button { model.route = .heart } label: {
                    HStack(spacing: 10) {
                        // there's only ever one line: where the page has the big one, this one lends it out
                        if big { Icon(kit: "heart", "heart", size: 16).foregroundStyle(Theme.ink) } else { PulseLine(bpm: monitor.bpm, color: W11.beat(monitor.bpm), place: .strip).frame(width: 96, height: 28) }
                        Text("\(Int(monitor.bpm.rounded())) bpm").font(W11.font(14, bold: true)).monospacedDigit().foregroundStyle(Theme.ink).fixedSize()
                        if !big && !tight { Text(Beats.word(monitor.bpm)).font(W11.font()).foregroundStyle(monitor.bpm < 99.5 ? Theme.ink2 : W11.beat(monitor.bpm)).fixedSize() }
                    }
                    .padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Open Heart, to see what's driving it").accessibilityLabel("Heart, \(Beats.line(monitor.bpm))")
                W11Icon(icon: "help", symbol: "questionmark.circle", help: "How to use Triage (⌘?)") { model.showHelp = true }.padding(.trailing, store.chromeOn ? 12 : 8)
                if store.chromeOn { W11Caption(which: 0, help: "Minimize", run: WinDo.minimize); W11Caption(which: 1, help: "Zoom", run: WinDo.zoom); W11Caption(which: 2, help: "Close", run: WinDo.close) }
            }
            .padding(.leading, 4)
        }
    }
}
private struct W11Mark: View {
    var body: some View { if let i = Kit.of("win11").icon("appmark") { Image(nsImage: i).resizable().interpolation(.high).scaledToFit().frame(width: 16, height: 16).accessibilityHidden(true) } }
}
private struct W11Lines: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); for y in [r.minY, r.midY, r.maxY] { p.move(to: CGPoint(x: r.minX, y: y)); p.addLine(to: CGPoint(x: r.maxX, y: y)) }; return p }
}
/// Minimize, zoom, and close, 46 by 48, in the corner.
private struct W11Caption: View {
    let which: Int, help: String, run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            Canvas { g, s in
                let c = CGPoint(x: s.width / 2, y: s.height / 2)
                var p = Path()
                if which == 0 { p.move(to: CGPoint(x: c.x - 5, y: c.y + 0.5)); p.addLine(to: CGPoint(x: c.x + 5, y: c.y + 0.5)) }
                else if which == 1 { p.addRoundedRect(in: CGRect(x: c.x - 4.5, y: c.y - 4.5, width: 9, height: 9), cornerSize: CGSize(width: 1.5, height: 1.5)) }
                else { p.move(to: CGPoint(x: c.x - 5, y: c.y - 5)); p.addLine(to: CGPoint(x: c.x + 5, y: c.y + 5)); p.move(to: CGPoint(x: c.x + 5, y: c.y - 5)); p.addLine(to: CGPoint(x: c.x - 5, y: c.y + 5)) }
                g.stroke(p, with: .color(hover && which == 2 ? .white : Theme.ink), lineWidth: 1)
            }
            .frame(width: 46, height: 48).background { hover ? (which == 2 ? Color(hex6: 0xC42B1C) : W11.row) : .clear }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.iconHelp(help)
    }
}

// MARK: - The pane

private struct W11Pane: View {
    let slim: Bool, done: () -> Void
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var places = Locations.shared
    @ObservedObject private var phones = PhoneFiles.shared
    @State private var open: Bool?

    private var folders: Bool { !slim && (open ?? model.isInBrowser) }

    var body: some View {
        let mine = Nav.pinned(pinned), spots = folders ? WinSpot.all(model) : [], here = spots.contains { $0.on }
        VStack(spacing: 0) {
            // the folders scroll in what's left, so what's pinned never leaves
            GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Nav.main) { i in
                        NavButton(item: i) { on, hover in W11NavFace(icon: i.icon, symbol: i.symbol, title: i.title, on: on && !(i.id == "files" && here), hover: hover, slim: slim) }
                            .help(slim ? i.title : "")
                            .overlay(alignment: .trailing) {
                                if i.id == "files", !slim {
                                    Button { open = !folders } label: { Image(systemName: folders ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(Theme.ink2).frame(width: 34, height: 30).contentShape(Rectangle()) }
                                        .buttonStyle(.plain).padding(.trailing, 4).iconHelp(folders ? "Hide the folders" : "Show the folders")
                                }
                            }
                        if i.id == "files", folders {
                            let others = CGFloat(Nav.main.count + mine.count) * (32.d + 4) + (mine.isEmpty ? 12 : 46), all = CGFloat(spots.count + 1) * (28.d + 1)
                            ScrollView { VStack(spacing: 1) {
                                ForEach(spots) { s in
                                    Button { s.go(); done() } label: { WinHover { hover in W11NavFace(icon: s.icon, symbol: "folder", title: s.name, on: s.on, hover: hover, slim: false, child: true) } }
                                        .buttonStyle(.plain).help(s.note.map { "\(s.name), \($0)" } ?? s.name).modifier(WinSpotWays(spot: s))
                                }
                                WinAddPlace { W11NavFace(icon: "add", symbol: "plus", title: "Add a folder", on: false, hover: false, slim: false, child: true) }
                            } }
                            .frame(height: min(all, max(90, geo.size.height - others)))
                        }
                    }
                    if !mine.isEmpty {
                        if slim { W11.line.frame(height: 1).padding(.horizontal, 12).padding(.vertical, 4) }
                        else { Text("Pinned tools").font(W11.font(14, bold: true)).foregroundStyle(Theme.ink).padding(.leading, 17).padding(.top, 10).padding(.bottom, 2) }
                        ForEach(mine) { i in NavButton(item: i) { on, hover in W11NavFace(icon: i.icon, symbol: i.symbol, title: i.title, on: on, hover: hover, slim: slim) }.help(slim ? i.title : "") }
                    }
                }
                .padding(.top, 4)
            }
            }
            W11.line.frame(height: 1)
            VStack(spacing: 2) {
                WinPop(what: .alerts) { up, flip in
                    AnyView(Button(action: flip) { WinHover { hover in W11NavFace(icon: "alerts", symbol: "bell", title: "Alerts", on: up, hover: hover, slim: slim, badge: needs.list.count) } }.buttonStyle(.plain).help("Alerts"))
                }
                NavButton(item: Nav.settings) { on, hover in W11NavFace(icon: "settings", symbol: "gearshape", title: "Settings", on: on, hover: hover, slim: slim) }.help(slim ? "Settings" : "")
            }
            .padding(.vertical, 4)
        }
        .takesTools()
        .onChange(of: model.route) { _, _ in done() }
        .onChange(of: model.isInBrowser) { _, _ in open = nil }
    }
}
private struct W11NavFace: View {
    let icon: String, symbol: String, title: String, on: Bool, hover: Bool, slim: Bool
    var child = false, badge = 0
    var body: some View {
        HStack(spacing: child ? 12 : 14) {
            Icon(kit: icon, symbol, size: 16).foregroundStyle(Theme.ink)
                .overlay(alignment: .topTrailing) { if slim, badge > 0 { count.offset(x: 11, y: -8) } }
            if !slim {
                Text(title).font(W11.font()).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 0)
                if badge > 0 { count }
            }
        }
        .padding(.leading, slim ? 0 : child ? 43 : 13).padding(.trailing, slim ? 0 : 12)
        .frame(maxWidth: .infinity, minHeight: (child ? 28 : 32).d).background { W11RowBack(on: on, hover: hover) }.padding(.horizontal, 4).contentShape(Rectangle())
    }
    private var count: some View { Text("\(badge)").font(W11.font(12)).foregroundStyle(Theme.onButton).frame(minWidth: 16, minHeight: 16).background(Theme.button, in: Capsule()) }
}
