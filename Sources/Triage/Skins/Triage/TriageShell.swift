import SwiftUI
import AppKit

/// The sidebar, the bar with search, and the living rule every page but Home and Heart hangs from.
struct TriageShell: View {
    let parts: ShellParts
    @EnvironmentObject var model: AppModel
    @AppStorage("vitalos.sidebar") private var sidebar = true

    var body: some View {
        HStack(spacing: 0) {
            if sidebar {
                TriageSidebar().frame(width: 211)
                Rectangle().fill(Theme.stroke).frame(width: 1).ignoresSafeArea()
            }
            VStack(spacing: 0) {
                bar
                if ![.home, .heart].contains(model.route ?? .home) { LivingRule() }
                parts.page
            }
        }
        .ignoresSafeArea(edges: .top)
        .background { Button("") { sidebar.toggle() }.keyboardShortcut("s", modifiers: [.command, .option]).buttonStyle(.plain).opacity(0).accessibilityHidden(true) }
    }

    private var bar: some View {
        ZStack {
            DragArea()
            HStack(spacing: 4) {
                NavButtons()
                InlineSearchField(engine: model.search, placeholder: SearchWords.hint, size: 13, focusToken: model.searchFocus) { model.route = .search }
                    .frame(maxWidth: 440).padding(.leading, 12)
                Spacer(minLength: 12)
                BellButton()
                HelpButton()
            }
            .padding(.leading, sidebar ? 24 : 92).padding(.trailing, 26)
        }
        .frame(height: 52)
    }
}

/// Still beating, under the bar. Choosing it opens Heart.
private struct LivingRule: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var monitor: SystemMonitor
    var body: some View {
        Button { model.route = .heart } label: {
            HStack(alignment: .bottom, spacing: 12) {
                PulseLine(bpm: monitor.bpm, color: Beats.color(monitor.bpm), place: .strip).frame(height: 34)
                (Text("\(Int(monitor.bpm.rounded()))").font(TriageSkin.exact(15, .semibold)) + Text(" bpm, \(Beats.word(monitor.bpm))").font(TriageSkin.exact(13))).monospacedDigit().fixedSize()
                    .accessibilityHidden(true)
            }
            .padding(.trailing, 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Your Mac's heart rate. Click for more.")
    }
}

private struct TriageSidebar: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("utilities.pinned") private var pinned = "clean,tidy,clipboard,pdf"
    @ObservedObject private var store = ThemeStore.shared

    private var filesOpen: Bool { model.isInBrowser }

    var body: some View {
        let c = Skins.current.palette
        VStack(alignment: .leading, spacing: 0) {
            DragArea().frame(height: 52)
            computer.padding(.bottom, 10)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Nav.main) { i in
                        NavButton(item: i) { on, hover in NavLine(item: i, on: on, hover: hover, open: i.id == "files" && filesOpen) }
                        if i.id == "files", filesOpen { LocationsSidebar(inline: true).padding(.bottom, 4) }
                    }
                    let mine = Nav.pinned(pinned)
                    if !mine.isEmpty { Hairline().padding(.horizontal, 10).padding(.vertical, 6) }
                    ForEach(mine) { i in NavButton(item: i) { on, hover in NavLine(item: i, on: on, hover: hover) } }
                }
            }
            Hairline().padding(.horizontal, 10).padding(.vertical, 7)
            NavButton(item: Nav.settings) { on, hover in NavLine(item: Nav.settings, on: on, hover: hover) }
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
        .background(c.side.ignoresSafeArea())
        .takesTools()
    }

    /// Which computer this is, and what you can do with all of it.
    private var computer: some View {
        Menu {
            Button("What's Inside") { model.route = .hardware }
            Button("Phones That Can Reach It") { OpenSettings.section("iPhone") }
            Divider()
            Button("Sleep") { QuickAction.sleep() }
            Button("Remind Me to Restart Tonight") { QuickFix.remindRestartTonight() }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(Theme.good).frame(width: 8, height: 8)
                Text(Clock.computer).font(TriageSkin.exact(14, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 4)
                Icon("chevron.down", size: 16).foregroundStyle(Theme.ink2)
            }
            .padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel("\(Clock.computer), on for \(Clock.upFor)")
        .help("On for \(Clock.upFor)")
    }
}

private struct NavLine: View {
    let item: NavItem, on: Bool, hover: Bool
    /// Its folders are listed below it, and one of those is the chosen line.
    var open = false
    var body: some View {
        let c = Skins.current.palette
        HStack(spacing: 10) {
            Icon(kit: item.icon, item.symbol, on: on, size: 20).foregroundStyle(on ? Theme.accent : c.ink2)
            Text(item.title).font(TriageSkin.exact(14, on ? .semibold : .medium)).foregroundStyle(c.ink).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: 32.d)
        .background(on && !open ? c.pick : hover ? c.hover : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
