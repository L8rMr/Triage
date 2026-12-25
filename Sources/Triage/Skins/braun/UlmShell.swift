import SwiftUI
import AppKit

/// One instrument with a fixed face: the rail and the glass at the top, the keys at the bottom. Only the middle changes.
struct UlmShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { g in
            let small = g.size.width < 1120 || g.size.height < 680, side: CGFloat = 32
            let _ = (UlmSkin.small = small)
            VStack(spacing: 0) {
                UlmRail(small: small).frame(height: small ? 44 : 48)
                UlmGlassBar(small: small).frame(maxWidth: 1328).padding(.horizontal, side)
                parts.page.id(small).frame(maxWidth: 1392, maxHeight: .infinity, alignment: .top).padding(.horizontal, small ? 20 : 0)
                UlmDeck(small: small).frame(maxWidth: 1328).padding(.horizontal, side)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .font(Ulm.font(13)).foregroundStyle(Ulm.ink, Ulm.dim, Ulm.dim).ignoresSafeArea()
    }
}

// MARK: - The rail

private struct UlmRail: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @ObservedObject private var needs = Needs.shared
    @State private var alerts = false
    private func act(_ f: (NSWindow) -> Void) { if let w = NSApp.keyWindow ?? NSApp.mainWindow { f(w) } }
    var body: some View {
        let own = ThemeStore.shared.chromeOn
        ZStack {
            DragArea()
            HStack(spacing: 0) {
                if own {
                    HStack(spacing: 8) {
                        window("close", "Close") { act { $0.performClose(nil) } }
                        window("minus", "Minimize") { act { $0.miniaturize(nil) } }
                        window("add", "Zoom") { act { $0.zoom(nil) } }
                    }
                }
                HStack(spacing: 8) {
                    UlmGlyph("remote", 20)
                    Text("triage").font(Ulm.font(14, bold: true))
                }
                .padding(.leading, own ? 24 : 68).allowsHitTesting(false).accessibilityHidden(true)
                Rectangle().fill(Ulm.line).frame(width: 1, height: 18).padding(.horizontal, 14)
                computer
                HStack(spacing: 8) {
                    arrow("back", "Back (⌘[)", model.canGoBack) { model.goBack() }
                    arrow("forward", "Forward (⌘])", model.canGoForward) { model.goForward() }
                }
                .padding(.leading, 16)
                Spacer(minLength: 12)
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }.frame(width: small ? 290 : 344)
                UlmBeside(label: "Alerts", glyph: "alerts", badge: needs.list.count) { alerts = true }.padding(.leading, small ? 10 : 16)
                    .popover(isPresented: $alerts, arrowEdge: .bottom) { AlertsList { alerts = false }.themedPanel() }
                UlmBeside(label: "Help", glyph: "help") { model.showHelp = true }.padding(.leading, 12)
            }
            .padding(.leading, 20).padding(.trailing, 32)
        }
    }
    private func window(_ glyph: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        UlmPress(run) { hover, pressed in
            ZStack {
                Circle().fill(pressed ? Ulm.edge : hover ? Ulm.line : Ulm.recess)
                Circle().strokeBorder(Ulm.edge, lineWidth: 1)
                if glyph == "minus" { Rectangle().fill(Ulm.dim).frame(width: 6, height: 1.2) } else { UlmGlyph(glyph, 9).foregroundStyle(Ulm.dim) }
            }
            .frame(width: 15, height: 15).padding(.vertical, 6)
        }
        .iconHelp(name)
    }
    private func arrow(_ glyph: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        UlmPress(run) { hover, pressed in UlmCap(dome: .black, size: 20, glyph: glyph, pressed: pressed, hover: hover, enabled: on).padding(3) }.disabled(!on).iconHelp(name)
    }
    private var computer: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: {
            HStack(spacing: 5) { Text(Clock.computer).font(Ulm.font(14)).lineLimit(1); UlmGlyph("down", 12) }.foregroundStyle(Ulm.dim).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)")
    }
}

// MARK: - The glass

/// The reading, its scale, and the paper: the same on every page. On Heart, where the big paper has the pulse, this one has the day.
private struct UlmGlassBar: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @ObservedObject private var home = HomeModel.shared
    var body: some View {
        Button { model.route = .heart } label: {
            HStack(spacing: 0) {
                UlmBpm(bpm: monitor.bpm, size: small ? 40 : 56).frame(width: small ? 136 : 160, alignment: .leading).padding(.leading, small ? 16 : 24)
                UlmScale(bpm: monitor.bpm, zones: !small).frame(maxWidth: small ? 420 : 584).padding(.top, small ? 6 : 0)
                Spacer(minLength: 20)
                Group {
                    if model.route == .heart { UlmDay(day: home.day, titled: !small) }
                    else { PulseLine(bpm: monitor.bpm, color: Ulm.pen, place: .strip).ulmPaper() }
                }
                .frame(minWidth: small ? 220 : 340, maxWidth: 640).padding(8)
            }
            .frame(height: small ? 64 : 120).ulmGlass().contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.").onAppear { home.load() }
    }
}

// MARK: - The deck

private struct UlmDeck: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    @ObservedObject private var needs = Needs.shared
    private let short = ["Tidy Downloads": "Tidy", "PDF Editor": "PDF", "Duplicate Finder": "Duplicates", "Forgotten Files": "Forgotten", "App Uninstaller": "Uninstall", "Browser Cleanup": "Browsers", "Folder Autopilot": "Autopilot",
                         "Servers and Ports": "Ports", "Network by App": "Network", "Temperatures and Fans": "Heat", "Health History": "History", "Crash History": "Crashes", "Camera and Mic": "Camera", "Sound Mixer": "Sound", "Batch Rename": "Rename", "Startup Items": "Startup", "Drive Health": "Drive"]

    var body: some View {
        let main = Nav.main, mine = Array(Nav.pinned(pinned).prefix(3))
        VStack(spacing: 0) {
            UlmPale()
            HStack(alignment: .top, spacing: small ? 12 : 16) {
                bank(main)
                if !mine.isEmpty { bank(mine, own: true) }
                bank([Nav.settings])
                Spacer(minLength: 0)
                answers
            }
            .padding(.top, small ? 11 : 14)
            Spacer(minLength: 0)
        }
        .frame(height: small ? 84 : 96).takesTools()
    }

    private func bank(_ items: [NavItem], own: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(items) { i in
                NavButton(item: i) { on, hover in
                    VStack(spacing: 7) {
                        UlmGlyph(i.icon, 20).foregroundStyle(on ? Ulm.onDown : Ulm.ink).offset(y: on ? 1 : 0).frame(maxWidth: .infinity).frame(height: small ? 38 : 42)
                            .ulmSquare(down: on, hover: hover, first: i.id == items.first?.id, last: i.id == items.last?.id, thick: 2)
                            .overlay(alignment: .topTrailing) { if i.id == "home" { UlmCount(n: needs.list.count).offset(x: -2, y: -9) } }
                        Text(small && own ? short[i.title] ?? i.title : i.title).font(Ulm.font(12, bold: on)).foregroundStyle(Ulm.ink).lineLimit(1).fixedSize()
                    }
                    .frame(width: wide(i, own))
                }
                .help(i.title)
            }
        }
    }
    private func wide(_ i: NavItem, _ own: Bool) -> CGFloat {
        if small {
            if own { return ["Tidy Downloads", "PDF Editor", "Wi-Fi"].contains(i.title) ? 46 : 62 }
            return i.id == "space" ? 86 : i.id == "hardware" ? 58 : i.id == "settings" ? 54 : 46
        }
        if own { return i.title.count < 10 ? 72 : i.title.count > 14 ? 112 : 92 }
        return i.id == "space" ? 92 : i.id == "hardware" || i.id == "settings" ? 66 : 62
    }

    /// The page's own round keys. The yellow one is the answer, and with nothing to answer there isn't one.
    @ViewBuilder private var answers: some View {
        switch model.route ?? .home {
        case .home:
            if let n = needs.list.first, !n.button.isEmpty { UlmUnder(label: n.button, glyph: "forward", dome: .yellow) { needs.act(n, model, monitor) } }
        case .heart:
            HStack(spacing: 0) {
                UlmUnder(label: "Temperatures", glyph: "sensors", width: small ? 78 : 88) { model.route = .tool(.sensors) }
                UlmUnder(label: "Health History", glyph: "history", width: small ? 78 : 88) { model.route = .tool(.history) }
            }
        case .files, .place: UlmFileKeys(pane: model.active, small: small)
        case .hardware: UlmUnder(label: "Drive Health", glyph: "drives") { model.route = .tool(.diskhealth) }
        default: EmptyView()
        }
    }
}
private struct UlmFileKeys: View {
    @ObservedObject var pane: Pane
    let small: Bool
    @EnvironmentObject var model: AppModel
    var body: some View {
        let on = !pane.selection.isEmpty
        HStack(spacing: 0) {
            UlmUnder(label: "Move to Trash", glyph: "trash", dome: .brown, enabled: on, width: small ? 80 : 88) { model.trash(Array(pane.selection)) }
            if !small { UlmUnder(label: "New Folder", glyph: "add", dome: .brown) { model.newFolder() } }
            UlmUnder(label: "Open", glyph: "forward", dome: .yellow, enabled: on, width: small ? 60 : 88) { pane.selection.forEach { model.open($0, in: pane) } }
        }
    }
}
