import SwiftUI
import AppKit

/// One line with the computer, search, the heart, and the bell; the tabs; the page; and the line at the foot that says what to press.
struct RigShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    private var atHeart: Bool { [.home, .heart].contains(model.route ?? .home) }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                top(g.size.width)
                RigTabs()
                parts.page.environment(\.narrow, g.size.width < 1000)
                RigFoot(small: g.size.width <= 1000)
            }
        }
        .background(PageGround(own: Rig.seam).ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
    }

    private func top(_ w: CGFloat) -> some View {
        ZStack {
            DragArea()
            HStack(spacing: 8) {
                Icon(kit: "appmark", "waveform.path.ecg", size: 24).padding(.trailing, 2)
                ComputerMenu {
                    HStack(spacing: 7) { Text(Clock.computer).font(Rig.font(18, .bold)).lineLimit(1).frame(maxWidth: 220); Icon("chevron.down", size: 13) }
                        .foregroundStyle(Rig.ink).padding(.horizontal, 6).frame(height: 32).contentShape(Rectangle())
                }
                .fixedSize()
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }
                    .environment(\.rigBare, true).frame(maxWidth: 400).padding(.leading, 4)
                Spacer(minLength: 8)
                if atHeart { if w > 1000 { Text("On for \(Clock.upFor)").font(Rig.font(16)).foregroundStyle(Rig.dim).lineLimit(1).fixedSize() } }
                else { RigStrip(line: w > 1000) }
                BellButton().padding(.leading, 6)
                HelpButton()
            }
            .padding(.leading, 82).padding(.trailing, 14)
        }
        .frame(height: 44)
    }
}

/// The heart in the title bar, on every page but its own.
private struct RigStrip: View {
    let line: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Button { model.route = .heart } label: {
            HStack(spacing: 10) {
                if line { PulseLine(bpm: monitor.bpm, color: Theme.accent, place: .strip).frame(width: 150, height: 32) }
                Text("\(Int(monitor.bpm.rounded())) bpm").font(Rig.font(20, .bold))
                Text(Beats.word(monitor.bpm)).font(Rig.font(16, monitor.bpm >= 100 ? .bold : .medium)).foregroundStyle(monitor.bpm >= 100 ? Rig.ink : Rig.dim)
            }
            .fixedSize().contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Rig.ink).help("Your Mac's heart rate. Click for more.")
    }
}

private struct RigTabs: View {
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared
    var body: some View {
        // everything with room around it, then closer, then the pinned tools as pictures, then smaller words
        ViewThatFits(in: .horizontal) { row(0); row(1); row(2); row(3); row(4) }
            .frame(height: 38.d).padding(.top, 2).padding(.bottom, 6).takesTools()
    }
    private func row(_ step: Int) -> some View {
        let mine = Nav.pinned(pinned)
        return HStack(spacing: step == 0 ? 2 : 0) {
            ForEach(Nav.main) { i in tab(i, step, false) }
            if !mine.isEmpty { cut(step); ForEach(mine) { i in tab(i, step, true) } }
            Spacer(minLength: 0)
            cut(step)
            tab(Nav.settings, step, false)
        }
        .padding(.horizontal, 14)
    }
    private func cut(_ step: Int) -> some View { Rectangle().fill(Rig.off).frame(width: 2, height: 22).padding(.horizontal, step == 0 ? 12 : 5).accessibilityHidden(true) }
    private func tab(_ i: NavItem, _ step: Int, _ pin: Bool) -> some View {
        let bare = pin && step > 1, size: CGFloat = step < 3 ? 18 : step == 3 ? 16 : 14
        return NavButton(item: i) { on, hover in
            HStack(spacing: 8) {
                if pin { Icon(kit: i.icon, i.symbol, on: on, size: 18) }
                if !bare { Text(i.title).font(Rig.font(size, on ? .bold : .semibold)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(on ? Theme.onButton : Rig.ink)
            .padding(.horizontal, step == 0 ? 12 : step < 3 ? 8 : 5).frame(height: 38.d)
            .background(on ? Theme.accent : hover ? Rig.hover : .clear, in: RoundedRectangle(cornerRadius: 4))
        }
        .help(bare ? i.title : "")
    }
}

/// What this page wants you to know, or what just happened, and the keys that do something here.
private struct RigFoot: View {
    let small: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var undo: UndoCenter
    private var files: Bool { model.isInBrowser }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let busy = model.busy { Text(busy) }
                else if let t = undo.toast {
                    HStack(spacing: 10) {
                        Icon(t.message.contains("Trash") ? "trash" : "checkmark", size: 18)
                        Text(t.message).foregroundStyle(Rig.ink).lineLimit(1).truncationMode(.middle).help(t.message)
                        if t.undo != nil {
                            Button { undo.undoLast() } label: { HStack(spacing: 6) { Icon("arrow.uturn.backward", size: 16); Text("Undo") } }.controlSize(.small).fixedSize()
                            RigKeycap("⌘Z")
                        }
                    }
                    .onHover { undo.hold = $0 }
                }
                else if files { RigCount(pane: model.active) }
                else { Text(tip).lineLimit(1).minimumScaleFactor(0.85) }
            }
            .layoutPriority(1)
            Spacer(minLength: 12)
            HStack(spacing: 18) {
                if files {
                    key("Space", "Peek") { model.peek = model.active.selection.first }
                    key("⌘⌫", "Trash") { model.trash(Array(model.active.selection)) }
                    key("⌘↑", "Up") { model.active.goUp() }
                }
                if model.canGoBack { key("⌘[", "Back") { model.goBack() } }
                if model.canGoForward { key("⌘]", "Forward") { model.goForward() } }
                key("⌘K", "Search") { model.searchFocus += 1 }
            }
            .fixedSize()
        }
        .font(Rig.font(16)).foregroundStyle(Rig.dim)
        .padding(.horizontal, 16).frame(height: 38.d)
    }
    private func key(_ k: String, _ what: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { HStack(spacing: 7) { RigKeycap(k); Text(what).font(Rig.font(16, .semibold)).foregroundStyle(Rig.ink) }.contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private var tip: String {
        switch model.route ?? .home {
        case .home where small: return "Scroll for screen time, downloads, and recent files."
        case .home, .heart, .hardware: return "The thin line on a row of blocks is where Triage speaks up."
        case .clean: return "What you tick goes to the Trash first, so you can undo it. Emptying the Trash is for good."
        case .apps: return "Quit asks an app to close the normal way, so you can save first."
        case .utilities: return "Pinned tools sit at the top of every page. Right-click a tool to pin it."
        case .settings: return "Your files, tools, and settings are the same in every theme."
        default: return ""
        }
    }
}
private struct RigCount: View {
    @ObservedObject var pane: Pane
    var body: some View {
        let picked = pane.items.filter { pane.selection.contains($0.url) }
        let all = pane.items.reduce(Int64(0)) { $0 + $1.size }, some = picked.reduce(Int64(0)) { $0 + $1.size }
        Text(picked.isEmpty ? "\(pane.items.count) thing\(pane.items.count == 1 ? "" : "s"), \(Fmt.gb(all, 1))" : "\(picked.count) of \(pane.items.count) chosen, \(Fmt.gb(some, 1))").lineLimit(1)
    }
}
