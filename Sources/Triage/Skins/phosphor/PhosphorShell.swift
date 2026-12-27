import SwiftUI
import AppKit

/// What a page calls itself, for a title bar.
enum CraftWords {
    static func title(_ r: Route?) -> String {
        switch r ?? .home {
        case .home, .extra: return "Home"
        case .search: return "Search"
        case .heart: return "Heart"
        case .apps: return "Apps"
        case .hardware: return "Hardware"
        case .files, .place: return "Files"
        case .clean: return "Free Up Space"
        case .tidy: return "Tidy Downloads"
        case .utilities: return "Tools"
        case .settings: return "Settings"
        case .tool(let t): return t.title
        }
    }
    /// The first thing it says, when there's no room for all of it.
    static func first(_ s: String) -> String {
        guard let i = s.firstIndex(where: { $0 == "." || $0 == "," }) else { return s }
        return String(s[..<i]) + "."
    }
}

// MARK: - The keyboard

struct PhosHint: Identifiable {
    let key: String, what: String
    var run: (() -> Void)? = nil
    var id: String { key + what }
}

/// Every key the screen shows does what it says. It listens only while this theme is worn, and only to the main window when nobody is typing in it.
final class PhosDeck: ObservableObject {
    static let shared = PhosDeck()
    /// Questions that are up: they have keys of their own.
    var asking = 0
    @Published var speed = false
    @Published var volume = false
    @Published var alerts = false
    /// Home's second page, on a small window, and what Triage has to say about itself.
    @Published var turn = 0
    @Published var small = false
    @Published var news = false
    /// A reading on Heart, asked for by its number.
    @Published var reading: String?
    /// A page's own colors are on screen: no lines over it.
    @Published var paper = false
    weak var model: AppModel?
    private var monitor: Any?
    private var typed = ""
    private var wait: DispatchWorkItem?

    func listen(_ on: Bool) {
        if on, monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.took(e) == true ? nil : e }
        } else if !on, let m = monitor {
            NSEvent.removeMonitor(m); monitor = nil; wait?.cancel(); typed = ""; asking = 0
        }
    }

    private func took(_ e: NSEvent) -> Bool {
        guard asking == 0, let model, let w = e.window, w.identifier?.rawValue == "main" || w.title == "Triage", w.attachedSheet == nil, !(w.firstResponder is NSText),
              e.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if let n = [122: 0, 120: 1, 99: 2, 118: 3, 96: 4, 97: 5, 98: 6, 100: 7][Int(e.keyCode)] {
            if model.isInBrowser, model.panes.count > 1, n == 4 || n == 5 { return false }       // with two folders open, F5 copies and F6 moves
            guard n <= Nav.all.count else { return false }
            model.route = n == Nav.all.count ? .settings : Nav.all[n].route
            return true
        }
        if let n = [101: 0, 109: 1, 103: 2][Int(e.keyCode)] {
            let pins = Nav.pinned(Favorites.list.joined(separator: ","))
            guard pins.indices.contains(n) else { return false }
            model.route = pins[n].route
            return true
        }
        if model.route == .tool(.pdf) { return false }
        if e.keyCode == 121 || e.keyCode == 116, model.route == .home, small { turn = e.keyCode == 121 ? 1 : 0; return true }
        guard let c = e.characters?.uppercased(), c.count == 1 else { return false }
        if let d = Int(c) { return digit(d) }
        if c == "\r" { guard model.route == .home, !Needs.shared.list.isEmpty else { return false }; return digit(1) }
        if let hit = (letters() + hints()).first(where: { $0.key == c && $0.run != nil }) { hit.run?(); return true }
        return false
    }

    /// One digit opens at once, unless a longer number starts with it.
    private func digit(_ d: Int) -> Bool {
        let all = digits(); guard !all.isEmpty else { return false }
        wait?.cancel(); typed += "\(d)"
        let run = { [weak self] in
            guard let self else { return }
            let n = Int(self.typed) ?? 0; self.typed = ""
            self.digits()[n]?()
        }
        let now = Int(typed) ?? 0
        if typed.count > 1 || !all.keys.contains(where: { $0 >= 10 && $0 / 10 == now }) { run() }
        else { let w = DispatchWorkItem(block: run); wait = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w) }
        return true
    }
    func digits() -> [Int: () -> Void] {
        guard let model else { return [:] }
        func go(_ r: Route) -> () -> Void { { model.route = r } }
        switch model.route ?? .home {
        case .home:
            let first: () -> Void = { if let n = Needs.shared.list.first { Needs.shared.act(n, model, SystemMonitor.shared) } }
            return [1: first, 2: go(.heart), 3: go(.clean), 4: go(.apps), 5: go(.tool(.history)), 6: go(.tool(.history)), 7: go(.tidy), 8: go(.files)]
        case .heart:
            var o: [Int: () -> Void] = [:]
            for (i, r) in Readings.heart(SystemMonitor.shared, HomeModel.shared, HeatProbe.shared.celsius).enumerated() { let id = r.id; o[i + 1] = { [weak self] in self?.reading = id } }
            return o
        case .utilities:
            var o: [Int: () -> Void] = [:]
            for (i, t) in ToolGroup.all.flatMap(\.items).enumerated() { o[i + 1] = go(t.route) }
            return o
        case .settings:
            var o: [Int: () -> Void] = [:]
            for (i, s) in SettingsView.Section.allCases.enumerated() { let raw = s.rawValue; o[i + 1] = { UserDefaults.standard.set(raw, forKey: "settings.section") } }
            return o
        default: return [:]
        }
    }
    /// Keys the page itself shows, beside what they do.
    private func letters() -> [PhosHint] {
        guard model?.route == .home else { return [] }
        return [PhosHint(key: "S", what: "Speed Up") { [weak self] in self?.speed = true }, PhosHint(key: "V", what: "Volume") { [weak self] in self?.volume = true }, PhosHint(key: "Z", what: "Sleep") { QuickAction.sleep() }]
    }
    /// The "You can" line: only what works now.
    func hints() -> [PhosHint] {
        guard let model else { return [] }
        var l: [PhosHint] = []
        func go(_ key: String, _ what: String, _ r: Route) { l.append(PhosHint(key: key, what: what) { model.route = r }) }
        switch model.route ?? .home {
        case .home:
            l.append(PhosHint(key: "1-8", what: "Open that item"))
            if small { l.append(turn == 0 ? PhosHint(key: "PgDn", what: "More") { [weak self] in self?.turn = 1 } : PhosHint(key: "PgUp", what: "Back") { [weak self] in self?.turn = 0 }) }
        case .heart:
            l.append(PhosHint(key: "1-5", what: "What's behind it")); go("H", "Health History", .tool(.history)); go("T", "Temperatures", .tool(.sensors)); go("W", "Hardware", .hardware)
        case .files, .place:
            let pane = model.active, d = UserDefaults.standard
            l.append(PhosHint(key: "N", what: "New Folder") { model.newFolder() })
            l.append(PhosHint(key: "D", what: "Move to Trash") { if !pane.selection.isEmpty { model.trash(Array(pane.selection)) } })
            l.append(PhosHint(key: "W", what: "Two Folders") { model.toggleSplit() })
            l.append(PhosHint(key: "P", what: "Preview") { d.set(!(d.object(forKey: "inspector") as? Bool ?? true), forKey: "inspector") })
        case .hardware: go("T", "Temperatures", .tool(.sensors)); go("D", "Drive Health", .tool(.diskhealth)); go("W", "Wi-Fi", .tool(.wifi))
        case .utilities: l.append(PhosHint(key: "1-\(ToolGroup.all.flatMap(\.items).count)", what: "Type its number"))
        case .settings: l.append(PhosHint(key: "1-\(SettingsView.Section.allCases.count)", what: "Go to that section"))
        default: break
        }
        if model.route != .tool(.pdf) {
            if UndoCenter.shared.last != nil { l.append(PhosHint(key: "U", what: "Undo") { UndoCenter.shared.undoLast() }) }
            if model.canGoBack { l.append(PhosHint(key: "B", what: "Go back") { model.goBack() }) }
            if model.canGoForward { l.append(PhosHint(key: "G", what: "Go forward") { model.goForward() }) }
            l.append(PhosHint(key: "/", what: "Search") { model.searchFocus += 1 })
            l.append(PhosHint(key: "!", what: "Alerts") { [weak self] in self?.alerts = true })
            l.append(PhosHint(key: "?", what: "Help") { model.showHelp = true })
        }
        return l
    }
}

// MARK: - The screen

/// The title line, the heart line, the page, a message line, search, what you can do, and the page keys: always on the same rows.
struct PhosShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel

    var body: some View {
        GeometryReader { g in
            let small = g.size.width < 104 * Phos.cw + 40 || g.size.height < 31 * Phos.ch + 28
            VStack(alignment: .leading, spacing: 0) {
                PhosBar1(small: small)
                PhosMonitor(small: small)
                PhosRule(color: Phos.half).frame(height: small ? 12 : Phos.ch)
                middle(small).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
                PhosLow(small: small, width: g.size.width - (small ? 40 : 36))
            }
            .padding(.horizontal, small ? 20 : 18).padding(.vertical, 10)
            .overlay(Rectangle().strokeBorder(Phos.quarter, lineWidth: 2).allowsHitTesting(false))
            .onChange(of: small, initial: true) { _, now in PhosDeck.shared.small = now; if !now { PhosDeck.shared.turn = 0 } }
        }
        .font(Phos.font()).foregroundStyle(Phos.normal, Phos.half, Phos.half)
        .ignoresSafeArea()
        .onAppear { PhosDeck.shared.model = model }
        .onChange(of: model.route, initial: true) { _, r in
            PhosDeck.shared.paper = r == .tool(.pdf); PhosDeck.shared.turn = 0; PhosDeck.shared.news = false
        }
    }

    /// Pages this theme set out itself bring their own boxes. The rest go in one, with their name on its line.
    @ViewBuilder private func middle(_ small: Bool) -> some View {
        switch model.route ?? .home {
        case .home, .extra, .heart, .apps, .utilities: parts.page
        case .files, .place:
            HStack(spacing: 8) {
                framed("Folders", lit: false) { ScrollView(showsIndicators: false) { LocationsSidebar(inline: true).padding(.leading, -24).padding(.trailing, 4) } }.frame(width: small ? 216 : 240)
                framed("Files", lit: true) { parts.page.padding(.leading, -8) }
            }
        default: framed(CraftWords.title(model.route), lit: true) { parts.page }
        }
    }
    private func framed<C: View>(_ title: String, lit: Bool, @ViewBuilder _ content: () -> C) -> some View {
        content().padding(.top, Phos.ch).padding(.bottom, 13).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { Rectangle().strokeBorder(lit ? Phos.normal : Phos.half, lineWidth: 2).padding(.vertical, 10) }
            .overlay(alignment: .topLeading) {
                Text(title.uppercased()).foregroundStyle(lit ? Phos.bold : Phos.half).phosRow().padding(.horizontal, Phos.cw).background(Phos.glass).padding(.leading, 20).accessibilityHidden(true)
            }
    }
}

/// Reverse video: the window's buttons, the page, the computer, alerts, and the time.
private struct PhosBar1: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @ObservedObject private var deck = PhosDeck.shared
    private func act(_ f: (NSWindow) -> Void) { if let w = NSApp.keyWindow ?? NSApp.mainWindow { f(w) } }

    var body: some View {
        let own = ThemeStore.shared.chromeOn, n = needs.list.count
        ZStack {
            Phos.lit
            DragArea()
            HStack(spacing: 0) {
                if own {
                    key("[X]", "Close") { act { $0.performClose(nil) } }
                    key("[_]", "Minimize") { act { $0.miniaturize(nil) } }
                    key("[+]", "Zoom") { act { $0.zoom(nil) } }
                }
                Text((small ? "" : "TRIAGE  ") + "\(CraftWords.title(model.route))").padding(.leading, own ? Phos.cw * 2 : 70).allowsHitTesting(false).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Phos.cw)
                key(n == 0 ? "! Alerts" : "! \(n) alert\(n == 1 ? "" : "s")", n == 0 ? "Alerts" : "Alerts, \(n) waiting") { deck.alerts = true }
                    .popover(isPresented: $deck.alerts, arrowEdge: .bottom) { AlertsList { deck.alerts = false }.themedPanel() }
                TimelineView(.everyMinute) { _ in
                    Text((small ? "" : Clock.now.formatted(.dateTime.weekday(.abbreviated)) + " " + Clock.now.formatted(.dateTime.month(.abbreviated).day()) + "  ") + Clock.time(Clock.now))
                }
                .padding(.leading, Phos.cw * 2).allowsHitTesting(false)
            }
            .padding(.horizontal, Phos.cw)
            computer
        }
        .phosRow().foregroundStyle(Phos.onLit).font(Phos.font())
    }

    private var computer: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: {
            HStack(spacing: Phos.cw) { Text(Clock.computer).lineLimit(1); PhosArrow(way: .down) }.foregroundStyle(Phos.onLit).frame(maxWidth: Phos.cw * (small ? 20 : 26)).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)")
    }

    private func key(_ words: String, _ name: String, _ run: @escaping () -> Void) -> some View { DarkKey(words: words, name: name, run: run) }
    private struct DarkKey: View {
        let words: String, name: String, run: () -> Void
        @State private var hover = false
        var body: some View {
            Button(action: run) { Text(words).phosRow().background(hover ? Phos.bold : .clear).foregroundStyle(hover ? Phos.glass : Phos.onLit).contentShape(Rectangle()) }
                .buttonStyle(.plain).fixedSize().onHover { hover = $0 }.iconHelp(name)
        }
    }
}

/// A bedside monitor's trace across every page, with the number three times the size of a letter. Pressing it opens Heart.
private struct PhosMonitor: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        let tall = Phos.ch * (small ? 4 : 5), n = "\(Int(monitor.bpm.rounded()))", word = Beats.word(monitor.bpm), times: CGFloat = small || n.count > 2 || word.count > 6 ? 2 : 3
        Button { model.route = .heart } label: {
            HStack(spacing: 0) {
                PulseLine(bpm: monitor.bpm, color: Phos.bold, place: .strip).background(alignment: .bottom) { PhosSeconds(bpm: monitor.bpm.rounded()).frame(height: 6) }
                    .padding(.top, 4).padding(.bottom, 4)
                Rectangle().fill(Phos.half).frame(width: 2).padding(.leading, 10).padding(.trailing, 16)
                HStack(spacing: Phos.cw) {
                    Text(n).font(Phos.font(times)).foregroundStyle(Phos.bold).phosGlow().fixedSize().frame(height: Phos.ch * times)
                    VStack(alignment: .leading, spacing: 0) {
                        if word.count <= 6 { Text("Heart").foregroundStyle(Phos.half).phosRow() }
                        ForEach(word.split(separator: " ").map(String.init), id: \.self) { Text($0).foregroundStyle(Phos.bold).phosRow() }
                        Text("bpm").foregroundStyle(Phos.half).phosRow()
                    }
                }
                .fixedSize()
            }
            .padding(.trailing, 8).contentShape(Rectangle())
        }
        .buttonStyle(.plain).frame(height: tall).font(Phos.font()).help("Your Mac's heart rate. Click for more.")
    }
}
/// A mark for every second along the bottom, so anyone can check the rate.
private struct PhosSeconds: View {
    let bpm: Double
    var body: some View {
        Canvas { ctx, size in
            let rr = 60 / min(max(bpm, 35), 200), w = Double(size.width)
            let second = w / (Double(PulseShape.beats(w, 140, rr)) * rr)
            guard second > 10 else { return }
            for x in stride(from: 0.0, to: w, by: second) { ctx.fill(Path(CGRect(x: x.rounded(), y: 0, width: 2, height: 6)), with: .color(Phos.quarter)) }
        }
        .accessibilityHidden(true)
    }
}

/// From the bottom up: the page keys, what you can do, search, and one line for messages.
private struct PhosLow: View {
    let small: Bool, width: CGFloat
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var deck = PhosDeck.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group { if let t = undo.toast { message(t) } else if small { pins } else { Color.clear } }.frame(maxWidth: .infinity, alignment: .leading).frame(height: Phos.ch)
            HStack(spacing: 0) {
                Phos.t("Search or command ", Phos.half).fixedSize()
                Phos.t("/ ", Phos.bold).fixedSize()
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }
                if !small { pins.padding(.leading, Phos.cw * 3) }
            }
            .frame(height: Phos.ch)
            can.frame(height: Phos.ch)
            keys.frame(height: Phos.ch * 2 + 8).padding(.top, small ? 6 : 8)
        }
        .font(Phos.font()).takesTools()
    }

    private func message(_ t: UndoCenter.Toast) -> some View {
        HStack(spacing: Phos.cw * 2) {
            Text(t.message).foregroundStyle(Phos.bold).minimumScaleFactor(0.6)
            if t.undo != nil { PhosCommand(key: "U", label: "Undo", brackets: false) { undo.undoLast() } }
        }
        .phosRow().onHover { undo.hold = $0 }
    }
    private var pins: some View {
        HStack(spacing: Phos.cw * 2) {
            ForEach(Array(Nav.pinned(pinned).prefix(3).enumerated()), id: \.element.id) { i, item in
                NavButton(item: item) { on, hover in
                    HStack(spacing: Phos.cw) {
                        Text("F\(i + 9)").foregroundStyle(hover || on ? Phos.onLit : Phos.bold)
                        Text(item.title).foregroundStyle(hover || on ? Phos.onLit : Phos.normal)
                    }
                    .phosRow().background(hover || on ? Phos.lit : .clear)
                }
            }
        }
        .fixedSize()
    }

    /// Too many for the row: the ones in the middle go, never Help.
    private var can: some View {
        var l = deck.hints()
        let room = Int(width / Phos.cw)
        func wide(_ l: [PhosHint]) -> Int { l.reduce(9) { $0 + $1.key.count + $1.what.count + 3 } }
        while l.count > 2, wide(l) > room { l.remove(at: l.count - 2) }
        let all = l
        return HStack(spacing: Phos.cw * 2) {
            Phos.t("You can", Phos.half)
            ForEach(all) { h in
                if let run = h.run { PhosCommand(key: h.key, label: h.what, brackets: false, run: run) }
                else { HStack(spacing: Phos.cw) { Phos.t(h.key, Phos.bold); Phos.t(h.what, Phos.normal) } }
            }
            Spacer(minLength: 0)
        }
        .phosRow()
    }

    private var keys: some View {
        let shown = Nav.main + [Nav.settings]
        let gaps = CGFloat(shown.count - 1) * 6, per = ((width - gaps) / CGFloat(shown.count)).rounded(.down), even = per >= Phos.cw * 13 + 8
        let letters = shown.reduce(0) { $0 + $1.title.count }, spare = (width - gaps - CGFloat(letters) * Phos.cw) / CGFloat(shown.count)
        return HStack(spacing: 6) {
            ForEach(shown) { item in
                let n = (Nav.all.firstIndex { $0.id == item.id } ?? Nav.all.count) + 1, wide = even ? per : CGFloat(item.title.count) * Phos.cw + spare
                NavButton(item: item) { on, hover in
                    let lit = on || hover
                    VStack(alignment: .leading, spacing: 0) {
                        Text("F\(n)").foregroundStyle(lit ? Phos.onLit : Phos.half).phosRow()
                        Text(item.title).foregroundStyle(lit ? Phos.onLit : Phos.normal).phosRow().fixedSize()
                    }
                    .padding(.leading, even ? 6 : max(4, (spare / 2).rounded(.down))).frame(width: wide, height: Phos.ch * 2 + 8, alignment: .leading)
                    .background(lit ? Phos.lit : .clear).overlay(Rectangle().strokeBorder(lit ? Phos.lit : Phos.half, lineWidth: 2))
                }
            }
        }
    }
}
