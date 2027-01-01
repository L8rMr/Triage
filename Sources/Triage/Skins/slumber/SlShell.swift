import SwiftUI
import AppKit

private struct SlBarKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The search field on the case has a darker edge than a field on a page.
    var slBar: Bool { get { self[SlBarKey.self] } set { self[SlBarKey.self] = newValue } }
}

/// The case, opened: the bar across its top, the tray of pans at the left, and the page sunk into it.
struct SlShell: View {
    let parts: ShellParts
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        GeometryReader { g in
            let square = Sl.whole(g.size), named = g.size.width >= 1000
            ZStack(alignment: .topLeading) {
                SlCase(square: square, name: named)
                SlTray(high: g.size.height - 94).frame(width: 196).padding(.leading, 20).padding(.top, 72)
                page.padding(EdgeInsets(top: 72, leading: 232, bottom: 22, trailing: 22))
                SlBar(width: g.size.width, named: named).frame(height: 72)
                if look.glitter { glints(g.size) }
                if look.clips && (square || Shots.active) { SlClipsInside() }
            }
        }
        // Flip's own way of letting the desktop show around it: one keeper of what the window was, so going from one to the other gives back the right thing
        .background { SlSlimBars() }
        .background { if store.chromeOn { FlipWindow(); SlClipsOutside() } else { SlCaseInk.of(look.color).stops[1].ignoresSafeArea() } }
        .ignoresSafeArea(edges: .top)
    }

    private var page: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .circular)
        return parts.page.foregroundStyle(Sl.ink, Sl.dim, Sl.dim).clipShape(shape).background { ZStack { PageGround(own: Sl.page).clipShape(shape); SlSunk(shape: shape) } }
    }
    private func glints(_ s: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            glint(26, CGPoint(x: 236, y: 92)); glint(18, CGPoint(x: s.width - 11, y: 300)); glint(16, CGPoint(x: s.width * 0.52, y: s.height - 11)); glint(14, CGPoint(x: 10, y: s.height * 0.44))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func glint(_ side: CGFloat, _ at: CGPoint) -> some View { SlStar().fill(Color(light: "#FFFFFF", dark: "#FFFFFF8C")).frame(width: side, height: side).position(at) }
}

// MARK: - The bar

private struct SlBar: View {
    let width: CGFloat, named: Bool
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var open = false
    var body: some View {
        let find = min(400, max(240, width - 658)), n = needs.list.count
        ZStack {
            DragArea()
            HStack(spacing: 9) {
                if store.chromeOn { ForEach(WindowKey.allCases, id: \.self) { gem($0) } } else { Color.clear.frame(width: 62, height: 1) }
                SlMark().frame(width: 34, height: 34)
                if named { SlName().padding(.trailing, 5) }
                HStack(spacing: 4) {
                    turn("back", "chevron.left", model.canGoBack, "Back (⌘[)") { model.goBack() }
                    turn("forward", "chevron.right", model.canGoForward, "Forward (⌘])") { model.goForward() }
                }
                InlineSearchField(engine: model.search, placeholder: find >= 350 ? SearchWords.hint : "Find a file", size: 13, focusToken: model.searchFocus) { model.route = .search }
                    .environment(\.slBar, true).frame(width: find)
                SlWhose().frame(maxWidth: .infinity)
                Button { open.toggle() } label: { Icon(kit: "alerts", "bell", size: 21).frame(width: 36, height: 36) }.buttonStyle(SlRoundKey())
                    .overlay(alignment: .topTrailing) {
                        if n > 0 {
                            Text(n > 9 ? "9+" : "\(n)").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18)
                                .background(Color(light: "#7A0F4C", dark: "#C80F72"), in: Capsule()).offset(x: 5, y: -5).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .iconHelp(n == 0 ? "Alerts" : "Alerts, \(n) waiting")
                    .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
                Button { model.showHelp = true } label: { Icon(kit: "help", "questionmark.circle", size: 21).frame(width: 36, height: 36) }.buttonStyle(SlRoundKey()).iconHelp("How to use Triage (⌘?)")
            }
            .padding(.leading, 26).padding(.trailing, 32).padding(.top, 5)
        }
    }

    private func gem(_ k: WindowKey) -> some View {
        Button(action: k.press) { SlGem(icon: k == .close ? "close" : k == .mini ? "down" : "add").contentShape(Circle()) }.buttonStyle(.plain).iconHelp(k.name)
    }
    private func turn(_ icon: String, _ symbol: String, _ on: Bool, _ help: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Icon(kit: icon, symbol, size: 16).frame(width: 28, height: 28) }.buttonStyle(SlRoundKey()).disabled(!on).iconHelp(help)
    }
}

/// A gold gem: the window's own buttons.
private struct SlGem: View {
    let icon: String
    @State private var hover = false
    @Environment(\.colorScheme) private var light
    var body: some View {
        ZStack {
            Circle().fill(Sl.plum).padding(-1.5)
            Circle().fill(RadialGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.18), .init(color: Color(kit: "#FFE27A"), location: 0.6), .init(color: Color(kit: "#F0B400"), location: 1)], center: UnitPoint(x: 0.38, y: 0.3), startRadius: 0, endRadius: 20))
            if hover { Circle().fill(Color.white.opacity(0.35)) }
            Icon(kit: icon, "circle", size: 13).foregroundStyle(Sl.plum)
        }
        .frame(width: 22, height: 22).opacity(light == .dark && !hover ? 0.85 : 1).onHover { hover = $0 }
    }
}

/// Our mark, in this case's colors.
private struct SlMark: View {
    var body: some View {
        Canvas { g, s in
            let k = s.width / 34, pink = Color(kit: "#FF5FAE")
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path { Path(roundedRect: CGRect(x: x * k, y: y * k, width: w * k, height: h * k), cornerRadius: r * k, style: .circular) }
            let body = box(3, 4, 28, 22, 7)
            g.fill(body, with: .color(pink)); g.stroke(body, with: .color(Sl.plum), lineWidth: 2 * k)
            g.fill(box(7, 8, 20, 14, 4), with: .color(Color(kit: "#4A0B33")))
            let line: [(CGFloat, CGFloat)] = [(8.5, 16), (12.5, 16), (14, 14), (16, 19.5), (18.5, 10.5), (20.5, 16.5), (21.5, 16), (25.5, 16)]
            var p = Path()
            for (i, q) in line.enumerated() { let c = CGPoint(x: q.0 * k, y: q.1 * k); if i == 0 { p.move(to: c) } else { p.addLine(to: c) } }
            g.stroke(p, with: .color(Color(kit: "#FFC2E0")), style: StrokeStyle(lineWidth: 1.8 * k, lineCap: .round, lineJoin: .round))
            g.fill(box(10.5, 28, 13, 3, 1.5), with: .color(Sl.plum))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct SlName: View {
    var body: some View {
        ZStack {
            Text("Triage").foregroundStyle(Sl.plum).offset(y: 2)
            ForEach(0..<4, id: \.self) { i in Text("Triage").foregroundStyle(Sl.plum.opacity(0.55)).offset(x: [0.7, -0.7, 0, 0][i], y: [0, 0, 0.7, -0.7][i]) }
            Text("Triage").foregroundStyle(.white)
        }
        .font(Sl.fixed(25)).fixedSize().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Whose computer this is: in beads, in smaller beads, or in plain words when it's too long or they're turned off. It opens the computer's menu.
private struct SlWhose: View {
    @ObservedObject private var look = SlLook.shared
    var body: some View {
        let name = Clock.computer
        ViewThatFits(in: .horizontal) {
            if look.beads {
                ComputerMenu { SlBeads(name: name, side: 22).contentShape(Rectangle()) }.fixedSize()
                ComputerMenu { SlBeads(name: name, side: 16).contentShape(Rectangle()) }.fixedSize()
            }
            ComputerMenu { words(name) }.fixedSize()
            ComputerMenu { words(name) }
        }
    }
    private func words(_ name: String) -> some View {
        HStack(spacing: 6) { Text(name).font(Sl.fixed(16)).lineLimit(1).truncationMode(.tail); Icon(kit: "down", "chevron.down", size: 12) }
            .foregroundStyle(Sl.plum).padding(.horizontal, 14).frame(height: 30).background { Capsule().fill(Color.white.opacity(0.86)) }.contentShape(Capsule())
    }
}

/// A round white key on the case.
struct SlRoundKey: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { Face(c: c) }
    private struct Face: View {
        let c: ButtonStyleConfiguration
        @State private var hover = false
        @Environment(\.isEnabled) private var on
        var body: some View {
            c.label.foregroundStyle(Sl.rasp).opacity(on ? 1 : 0.4)
                .background {
                    ZStack {
                        Circle().fill(Color(light: "#B51468", dark: "#22051A")).padding(-1.5)
                        Circle().fill(LinearGradient(colors: c.isPressed ? [Sl.soft[1], Sl.soft[1]] : Sl.soft, startPoint: .top, endPoint: .bottom))
                        Circle().fill(LinearGradient(stops: [.init(color: Color(kit: "#FF9CCB").opacity(0), location: 0.7), .init(color: Color(kit: "#FF9CCB").opacity(0.5), location: 1)], startPoint: .top, endPoint: .bottom))
                        if hover && on { Circle().fill(Sl.pick.opacity(0.55)) }
                    }
                    .opacity(on ? 1 : 0.55)
                }
                .contentShape(Circle()).onHover { hover = $0 }
        }
    }
}

// MARK: - The tray

private struct SlTray: View {
    let high: CGFloat
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared

    var body: some View {
        let mine = Nav.pinned(pinned), main = Nav.main, k = max(Sl.grow, store.densityScale)
        let big = CGFloat(main.count + 1), few = CGFloat(mine.count), room = high - 24
        let gaps = (big + few - 1) * 4 + (mine.isEmpty ? 0 : 18) + 28 * k      // with the heart's own line, on every page alike
        // too short for all of it: smaller pans first, and only then do the pinned ones scroll
        let tight = big * 44 * k + few * 34 * k + gaps > room
        let tall = tight ? 36 : 44 * k, small = tight ? 30 : 34 * k
        let left = room - big * tall - few * small - gaps, away = ![.home, .heart].contains(model.route ?? .home)
        let shape = RoundedRectangle(cornerRadius: 26, style: .circular)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(main) { spot($0, tall, tight ? 30 : 36, false) }
            if !mine.isEmpty {
                SlDots().padding(.horizontal, 8).padding(.vertical, 6)
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) { ForEach(mine) { spot($0, small, tight ? 22 : 26, true) } }.padding(3)
                }
                .padding(-3).frame(maxHeight: few * (small + 4) + 2)
            }
            Spacer(minLength: 0)
            if away { SlStrip(mirror: left >= 54 * k) }
            spot(Nav.settings, tall, tight ? 30 : 36, false)
        }
        .padding(.horizontal, 10).padding(.vertical, 12).frame(height: max(0, high), alignment: .top)
        .background { ZStack { shape.fill(Sl.tray.opacity(0.88)); SlSunk(shape: shape, strength: 1.3); shape.strokeBorder(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.5)], startPoint: UnitPoint(x: 0.5, y: 0.9), endPoint: .bottom), lineWidth: 1) } }
        .takesTools()
    }
    private func spot(_ i: NavItem, _ high: CGFloat, _ pan: CGFloat, _ pin: Bool) -> some View {
        let pill = Capsule(style: .circular)
        return NavButton(item: i) { on, hover in
            HStack(spacing: 11) {
                SlPan(icon: i.icon, symbol: i.symbol, color: Sl.pan(i), side: pan)
                Text(i.title).font(Sl.font(pin ? 13.5 : 15, 8)).foregroundStyle(on ? Theme.accent : Sl.ink).lineLimit(1).minimumScaleFactor(0.65)
                Spacer(minLength: 0)
            }
            .padding(.leading, pin ? 13 : 8).padding(.trailing, 8).frame(height: high)
            .background {
                if on {
                    ZStack { pill.fill(Sl.plum.opacity(0.2)).offset(y: 3); pill.fill(Sl.white); pill.strokeBorder(Theme.accent, lineWidth: 2.5) }.padding(-1)
                } else if hover { pill.fill(Sl.white.opacity(0.55)) }
            }
        }
    }
}

/// The heart on every page but its own: a small mirror when there's room for one, and always the number and its word.
private struct SlStrip: View {
    let mirror: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Button { model.route = .heart } label: {
            VStack(spacing: 2) {
                if mirror { SlSmallMirror(place: .strip, height: 46) }
                (Text("\(Int(monitor.bpm.rounded()))").font(Sl.font(14, 8)).foregroundStyle(Theme.accent) + Text(" bpm, ").font(Sl.font(13)) + Text(Beats.word(monitor.bpm)).font(Sl.font(13, 8)))
                    .foregroundStyle(Sl.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).padding(.bottom, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }
}

/// With a mouse, macOS keeps a wide gray bar beside every list, and the list's headings no longer stand over its columns. Here the bars are the
/// thin ones that show while something scrolls. Anyone who asked macOS to always show them keeps theirs.
private struct SlSlimBars: NSViewRepresentable {
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
    static func dismantleNSView(_ v: V, coordinator: ()) { v.stop() }
    final class V: NSView {
        private var token: NSObjectProtocol?, last = Date.distantPast, waiting = false
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let w = window, UserDefaults.standard.string(forKey: "AppleShowScrollBars") != "Always" else { return }
            token = NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: w, queue: .main) { [weak self] _ in self?.soon() }
            soon()
        }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
        func stop() { if let token { NotificationCenter.default.removeObserver(token) }; token = nil }
        /// Twice a second at most: the window says it was updated after every event.
        private func soon() {
            guard !waiting, NSScroller.preferredScrollerStyle == .legacy else { return }
            waiting = true
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.02, 0.5 + last.timeIntervalSinceNow)) { [weak self] in
                guard let self else { return }
                self.waiting = false; self.last = Date()
                if self.token != nil, let all = self.window?.contentView { Self.slim(all) }
            }
        }
        private static func slim(_ v: NSView) {
            if let s = v as? NSScrollView, s.scrollerStyle == .legacy { s.scrollerStyle = .overlay }
            for k in v.subviews { slim(k) }
        }
    }
}
