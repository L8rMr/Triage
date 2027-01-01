import SwiftUI
import AppKit

/// The machine: a strip of plastic with the search window and the round keys, pearl tabs down the side, the screen, the hinge, and the
/// deck with its lit keys, the little screen, and the ring.
struct FlipShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        GeometryReader { g in
            let room = Clam.screen(g.size), low = g.size.height < 660, deck = Clam.deck(g.size.height)
            ZStack(alignment: .topLeading) {
                FlipCase(square: whole(g.size))
                VStack(spacing: 0) {
                    FlipStrip(width: g.size.width).frame(height: 56)
                    screen.padding(.leading, room.leading).padding(.trailing, room.trailing).padding(.bottom, 26 + deck)
                }
                FlipTabs(low: low).padding(.leading, 18).padding(.top, low ? 69 : 78).padding(.bottom, deck + 36)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    FlipHinge().padding(.horizontal, 26).padding(.bottom, 4)
                    FlipDeck(low: low, wide: g.size.width >= 1000).frame(height: deck)
                }
            }
        }
        .background { if store.chromeOn { FlipWindow() } else { Clam.now.band.ignoresSafeArea() } }
        .ignoresSafeArea(edges: .top)
    }
    /// The size of a whole screen: its corners are square there.
    private func whole(_ s: CGSize) -> Bool { !store.chromeOn || NSScreen.screens.contains { s.width >= $0.frame.width && s.height >= $0.visibleFrame.height - 8 } }

    private var screen: some View {
        let p = Clam.now, out = RoundedRectangle(cornerRadius: 20, style: .continuous), lcd = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return parts.page.foregroundStyle(p.ink).background { PageGround(own: p.lcd) }.clipShape(lcd).padding(5)
            .background { out.fill(p.thin.opacity(0.55)).offset(y: 1.5); out.fill(Clam.glass); out.strokeBorder(p.deep.opacity(0.8), lineWidth: 1).padding(-1) }
    }
}

private struct FlipStrip: View {
    let width: CGFloat
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var store = ThemeStore.shared
    @State private var open = false
    var body: some View {
        let p = Clam.now
        ZStack {
            DragArea()
            HStack(spacing: 12) {
                if store.chromeOn { HStack(spacing: 7) { ForEach(WindowKey.allCases, id: \.self) { k in cap(k) } } } else { Color.clear.frame(width: 62, height: 1) }
                HStack(spacing: 8) { FlipPrinted(name: "appmark", size: 26); if width >= 1000 { Text("Triage").font(Clam.font(17, 8)).foregroundStyle(p.print).fixedSize() } }.allowsHitTesting(false)
                InlineSearchField(engine: model.search, placeholder: width >= 1100 ? SearchWords.hint : "Find a file", size: 13, focusToken: model.searchFocus) { model.route = .search }
                    .padding(3).background { RoundedRectangle(cornerRadius: 15).fill(p.thin.opacity(0.55)).padding(-2); RoundedRectangle(cornerRadius: 13).fill(Clam.glass) }.frame(maxWidth: 430).padding(.leading, 6)
                Spacer(minLength: 0)
                ComputerMenu {
                    HStack(spacing: 8) { FlipPrinted(name: "computer", size: 21); Text(Clock.computer).font(Clam.font(14, 7)).lineLimit(1).frame(maxWidth: 170).fixedSize(); FlipChevron().rotationEffect(.degrees(90)).environment(\.colorScheme, .light) }
                        .foregroundStyle(p.print).padding(.horizontal, 13).frame(height: 34).background { FlipPearl(shape: Capsule()) }.contentShape(Capsule())
                }
                .fixedSize()
                Button { open.toggle() } label: { FlipPrinted(name: "alerts", size: 22).frame(width: 36, height: 36) }.buttonStyle(FlipPearlStyle(shape: Circle()))
                    .overlay(alignment: .topTrailing) {
                        if !needs.list.isEmpty {
                            Text(needs.list.count > 9 ? "9+" : "\(needs.list.count)").font(Clam.font(12, 8)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
                                .background(Clam.badge, in: Capsule()).overlay(Capsule().strokeBorder(.white, lineWidth: 1.5).padding(-1)).offset(x: 5, y: -4).allowsHitTesting(false)
                        }
                    }
                    .iconHelp(needs.list.isEmpty ? "Alerts" : "Alerts, \(needs.list.count) waiting")
                    .popover(isPresented: $open, arrowEdge: .bottom) { AlertsList { open = false }.themedPanel() }
                Button { model.showHelp = true } label: { FlipPrinted(name: "help", size: 22).frame(width: 36, height: 36) }.buttonStyle(FlipPearlStyle(shape: Circle())).iconHelp("How to use Triage (⌘?)")
            }
            .padding(.leading, 26).padding(.trailing, 24).padding(.top, 6)
        }
    }
    private func cap(_ k: WindowKey) -> some View {
        Button(action: k.press) {
            Path { p in
                switch k {
                case .close: p.move(to: CGPoint(x: 6.5, y: 6.5)); p.addLine(to: CGPoint(x: 11.5, y: 11.5)); p.move(to: CGPoint(x: 11.5, y: 6.5)); p.addLine(to: CGPoint(x: 6.5, y: 11.5))
                case .mini: p.move(to: CGPoint(x: 6, y: 9)); p.addLine(to: CGPoint(x: 12, y: 9))
                case .zoom: p.move(to: CGPoint(x: 6, y: 9)); p.addLine(to: CGPoint(x: 12, y: 9)); p.move(to: CGPoint(x: 9, y: 6)); p.addLine(to: CGPoint(x: 9, y: 12))
                }
            }
            .stroke(Clam.now.print, style: StrokeStyle(lineWidth: 1.5, lineCap: .round)).frame(width: 18, height: 18)
        }
        .buttonStyle(FlipPearlStyle(shape: Circle())).iconHelp(k.name)
    }
}

private struct FlipTabs: View {
    let low: Bool
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        let gap: CGFloat = low ? 3 : 5
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Nav.main) { tab($0, low ? 33 : 37, false) }
            ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: gap) { ForEach(Nav.pinned(pinned)) { tab($0, low ? 30 : 33, true) } }.padding(.leading, 5).padding(.vertical, 3).frame(width: 160, alignment: .leading) }.padding(.leading, -5).padding(.top, low ? 0 : 6)
            tab(Nav.settings, low ? 33 : 37, false).padding(.bottom, low ? 0 : 6)
        }
        .frame(width: 160, alignment: .topLeading).frame(maxHeight: .infinity, alignment: .top).takesTools()
    }
    private func tab(_ i: NavItem, _ h: CGFloat, _ pin: Bool) -> some View {
        NavButton(item: i) { on, hover in
            HStack(spacing: pin ? 6 : 8) {
                if on { Icon(kit: i.icon, i.symbol, on: true, size: pin || low ? 20 : 22) } else { FlipPrinted(name: i.icon, size: pin || low ? 20 : 22) }
                Text(i.title).font(Clam.font(pin ? 13 : 14, on ? 8 : 7)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? Clam.now.ink : Clam.now.print).padding(.leading, pin ? 8 : 10).padding(.trailing, 4)
            .frame(width: on ? 156 : 141, height: h)
            .background {
                if on {
                    UnevenRoundedRectangle(topLeadingRadius: 15, bottomLeadingRadius: 15).fill(Clam.glass).padding(.leading, -4).padding(.vertical, -3).padding(.trailing, 6)
                    UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12).fill(Clam.now.lcd)
                } else { FlipPearl(shape: UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 13, bottomTrailingRadius: 6, topTrailingRadius: 6), hover: hover) }
            }
        }
    }
}

// MARK: - The deck

/// What a lit key does.
struct FlipJob: Identifiable {
    enum What { case speed, volume, go(() -> Void), menu }
    let icon: String, title: String
    var main = false
    let what: What
    var id: String { title }
}

private struct FlipDeck: View {
    let low: Bool, wide: Bool
    @Environment(\.dialogs) private var dialogs
    var body: some View {
        HStack(spacing: 0) {
            if let d = dialogs { FlipKeysGate(low: low, wide: wide, center: d) } else { FlipKeys(low: low, wide: wide, dark: false, pane: nil) }
            FlipLittle(low: low).padding(.leading, low ? 4 : 10).padding(.trailing, low ? 20 : 26)
            FlipRing(size: low ? 66 : 84)
        }
        .padding(.leading, 26).padding(.trailing, 30).padding(.bottom, 8)
    }
}
/// A question is on the screen: the keys wait in the dark.
private struct FlipKeysGate: View {
    let low: Bool, wide: Bool
    @ObservedObject var center: DialogCenter
    @EnvironmentObject var model: AppModel
    var body: some View { FlipKeys(low: low, wide: wide, dark: center.open != nil, pane: model.isInBrowser ? model.active : nil) }
}
private struct FlipKeys: View {
    let low: Bool, wide: Bool, dark: Bool, pane: Pane?
    var body: some View { if let pane { FlipFileKeys(low: low, wide: wide, dark: dark, pane: pane) } else { FlipPageKeys(low: low, wide: wide, dark: dark) } }
}
private struct FlipKeyRow: View {
    let jobs: [FlipJob], low: Bool, wide: Bool, dark: Bool
    var body: some View {
        HStack(spacing: wide ? 12 : 8) {
            ForEach(Array(jobs.enumerated()), id: \.offset) { _, j in key(j).frame(maxWidth: 200) }
            ForEach(0..<max(0, 4 - jobs.count), id: \.self) { _ in FlipLit(off: true).frame(maxWidth: 200).frame(height: low ? 46 : 48) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func key(_ j: FlipJob) -> some View {
        Group {
            switch j.what {
            case .speed: SpeedKey { face(j) }
            case .volume: VolumeKey { face(j) }
            case .go(let act): Button(action: act) { face(j) }.accessibilityLabel(j.title)
            case .menu: FlipMore(face: AnyView(face(j)))
            }
        }
        .buttonStyle(FlipLitStyle(go: j.main)).disabled(dark)
    }
    private func face(_ j: FlipJob) -> some View {
        HStack(spacing: 8) {
            if j.main { FlipPrinted(name: j.icon, size: 22) } else { Icon(kit: j.icon, "app", size: 22) }
            Text(j.title).font(Clam.font(14, 7)).lineLimit(2).lineSpacing(-3).minimumScaleFactor(0.8).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: low ? 46 : 48)
    }
}
/// The rest of what can be done with a file: the same menu as its right-click.
private struct FlipMore: View {
    let face: AnyView
    @EnvironmentObject var model: AppModel
    @Environment(\.isEnabled) private var on
    var body: some View {
        Menu { FileMenu(urls: Array(model.active.selection), pane: model.active, model: model) } label: { face.opacity(on ? 1 : 0).background { FlipLit(off: !on) }.contentShape(Rectangle()) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
    }
}

/// Files' keys follow what's chosen.
private struct FlipFileKeys: View {
    let low: Bool, wide: Bool, dark: Bool
    @ObservedObject var pane: Pane
    @EnvironmentObject var model: AppModel
    var body: some View { FlipKeyRow(jobs: jobs, low: low, wide: wide, dark: dark) }
    private var jobs: [FlipJob] {
        let picked = Array(pane.selection)
        if picked.isEmpty {
            return [FlipJob(icon: "newfolder", title: "New Folder", what: .go { model.newFolder() }), FlipJob(icon: "tidy", title: "Tidy Downloads", what: .go { model.route = .tidy }),
                    FlipJob(icon: "dupes", title: "Duplicate Finder", what: .go { model.route = .tool(.duplicates) }), FlipJob(icon: "diskmap", title: "Disk Map", what: .go { model.route = .tool(.diskmap) })]
        }
        return [FlipJob(icon: "folder", title: "Open", main: true, what: .go { picked.forEach { model.open($0, in: pane) } }),
                FlipJob(icon: "rename", title: "Rename", what: .go { UserDefaults.standard.set(picked.map(\.path), forKey: "rename.pending"); model.route = .tool(.rename) }),
                FlipJob(icon: "help", title: wide ? "Can I delete this?" : "Is it safe?", what: .go { UserDefaults.standard.set(true, forKey: "inspector") }),
                FlipJob(icon: "trash", title: "Move to Trash", what: .go { model.trash(picked) }),
                FlipJob(icon: "more", title: "More", what: .menu)]
    }
}

private struct FlipPageKeys: View {
    let low: Bool, wide: Bool, dark: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @EnvironmentObject var undo: UndoCenter
    @ObservedObject private var desk = AppsDesk.shared
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    var body: some View { FlipKeyRow(jobs: jobs, low: low, wide: wide, dark: dark) }

    private func to(_ icon: String, _ title: String, _ r: Route) -> FlipJob { FlipJob(icon: icon, title: title, what: .go { model.route = r }) }
    private var speed: FlipJob { FlipJob(icon: "speedup", title: "Speed Up", what: .speed) }
    private var space: FlipJob { to("space", "Free Up Space", .clean) }
    private var help: FlipJob { FlipJob(icon: "help", title: "Help", what: .go { model.showHelp = true }) }
    private var back: FlipJob? { undo.last == nil ? nil : FlipJob(icon: "undo", title: "Undo", what: .go { undo.undoLast() }) }

    private var jobs: [FlipJob] {
        switch model.route ?? .home {
        case .home: return [speed, space, FlipJob(icon: "volume", title: "Volume", what: .volume), FlipJob(icon: "sleep", title: "Sleep", what: .go { QuickAction.sleep() })]
        case .heart: return [speed, space, to("hardware", "Hardware", .hardware), to("history", "Health History", .tool(.history))]
        case .clean: return [to("diskmap", "Disk Map", .tool(.diskmap)), to("dupes", "Duplicate Finder", .tool(.duplicates)), to("forgotten", "Forgotten Files", .tool(.forgotten)), to("uninstall", "App Uninstaller", .tool(.uninstaller))]
        case .apps:
            var first = speed
            if let a = desk.one(monitor), a.canQuit { first = FlipJob(icon: "close", title: "Quit \(a.name.count > 14 ? "It" : a.name)", main: true, what: .go { desk.quit(a, monitor) }) }
            return [first, to("startup", "Startup Items", .tool(.startup)), to("network", "Network by App", .tool(.network)), to("uninstall", "App Uninstaller", .tool(.uninstaller))]
        case .hardware: return [to("drives", "Drive Health", .tool(.diskhealth)), to("sensors", "Temperatures and Fans", .tool(.sensors)), to("wifi", "Wi-Fi", .tool(.wifi)), to("history", "Health History", .tool(.history))]
        case .utilities: return [speed, space, to("tidy", "Tidy Downloads", .tidy), to("diskmap", "Disk Map", .tool(.diskmap))]
        case .settings: return [back, FlipJob(icon: "alerts", title: "Alerts", what: .go { OpenSettings.section("Alerts") }), help].compactMap { $0 }
        case .tool(let t): return [to("tools", "All Tools", .utilities), pin(t), back ?? space, help]
        case .tidy: return [to("tools", "All Tools", .utilities), pin(.tidy), back ?? space, help]
        default: return [to("home", "Home", .home), back ?? space, help]
        }
    }
    private func pin(_ t: ToolID) -> FlipJob {
        let on = pinned.split(separator: ",").contains(Substring(t.rawValue))
        return FlipJob(icon: on ? "close" : "add", title: on ? "Unpin" : "Pin to the Side", what: .go { if on { Favorites.remove(t.rawValue) } else { Favorites.add(t.rawValue) } })
    }
}

/// The little screen: whose this is on the pages with a big heart, and the heart itself on all the others.
private struct FlipLittle: View {
    let low: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let p = Clam.now
        Button { model.route = .heart } label: {
            Group {
                if [.home, .heart].contains(model.route ?? .home) {
                    VStack(alignment: .leading, spacing: 0) { Text(Clock.computer).font(Clam.font(15, 7)).foregroundStyle(.white).lineLimit(1); Text("On for \(Clock.upFor)").font(Clam.font(13)).foregroundStyle(Clam.onWellDim).lineLimit(1).minimumScaleFactor(0.7) }
                        .padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 4) {
                        PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: .strip).padding(.vertical, 5).padding(.leading, 6)
                        VStack(alignment: .trailing, spacing: -2) {
                            HStack(alignment: .lastTextBaseline, spacing: 3) { Text("\(Int(monitor.bpm.rounded()))").font(Clam.font(20, 8)); Text("bpm").font(Clam.font(12)) }.foregroundStyle(.white)
                            Text(Beats.word(monitor.bpm)).font(Clam.font(monitor.bpm < 140 ? 13 : 11)).foregroundStyle(Clam.onWellDim)
                        }
                        .fixedSize().padding(.trailing, 12)
                    }
                }
            }
            .frame(width: low ? 168 : 214, height: low ? 48 : 58).background { FlipWell(corner: 14) }
            .background { RoundedRectangle(cornerRadius: 20).fill(p.thin.opacity(0.55)).padding(-6); RoundedRectangle(cornerRadius: 19).fill(p.deep.opacity(0.7)).padding(-5); RoundedRectangle(cornerRadius: 18).fill(Clam.glass).padding(-4) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }
}

/// Left Back, right Forward, up and down move between things, and the middle opens Heart.
private struct FlipRing: View {
    let size: CGFloat
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = Clam.now, core = size * 0.42
        ZStack {
            Circle().fill(p.deep.opacity(0.28)).frame(width: size + 10, height: size + 10)
            FlipPearl(shape: Circle()).frame(width: size, height: size)
            Circle().fill(p.calm.opacity(0.45)).frame(width: core + 12, height: core + 12)
            arm("Back (⌘[)", 180, x: -1, y: 0) { model.goBack() }.opacity(model.canGoBack ? 1 : 0.4)
            arm("Forward (⌘])", 0, x: 1, y: 0) { model.goForward() }.opacity(model.canGoForward ? 1 : 0.4)
            arm("Previous item", -90, x: 0, y: -1) { NSApp.keyWindow?.selectPreviousKeyView(nil) }
            arm("Next item", 90, x: 0, y: 1) { NSApp.keyWindow?.selectNextKeyView(nil) }
            Button { model.route = .heart } label: {
                FlipPrinted(name: "heart", size: core * 0.58).frame(width: core, height: core).background { Circle().fill(Color(kit: "#F8F6FF")); Circle().strokeBorder(p.thin, lineWidth: 4); Circle().strokeBorder(p.deep.opacity(0.7), lineWidth: 1) }.contentShape(Circle())
            }
            .buttonStyle(.plain).iconHelp("Heart")
        }
        .frame(width: size, height: size)
    }
    private func arm(_ name: String, _ turn: Double, x: CGFloat, y: CGFloat, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Path { $0.move(to: CGPoint(x: 1, y: 1)); $0.addLine(to: CGPoint(x: 4.5, y: 4.5)); $0.addLine(to: CGPoint(x: 1, y: 8)) }.stroke(Clam.now.print, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).frame(width: 6, height: 9)
                .rotationEffect(.degrees(turn)).frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain).iconHelp(name).offset(x: x * (size / 2 - 11), y: y * (size / 2 - 11))
    }
}
