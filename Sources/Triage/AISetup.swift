import SwiftUI
import AppKit

// MARK: - "Get a tap on your phone when Claude Code needs you": one guided sheet, four steps

enum OpenSettings {
    /// Opens the main window on its Settings page, at a section ("iPhone", "Files", …; nil keeps the last one).
    static func section(_ s: String?) {
        if let s { UserDefaults.standard.set(s, forKey: "settings.section") }
        NSApp.activate(ignoringOtherApps: true)
        if !NSApp.windows.contains(where: { $0.identifier?.rawValue.contains("main") == true && $0.isVisible }) { openMainWindow?() }
        SearchCommands.go("settings")
    }
    /// Reopens the main window after it was closed (Triage keeps running in the menu bar). Set by the menu bar item.
    static var openMainWindow: (() -> Void)?
}

extension AIPrefs {
    /// "Real pings wait until you've been away from this Mac for 2 minutes."
    static var awayRule: String {
        let s = awaySeconds
        return s == 0 ? "Real pings always go out, even while you're at this Mac."
            : "Real pings wait until you've been away from this Mac for \(awayText(s))."
    }

    /// "Last ping from Claude Code: skipped — you were at the Mac (12:41)", or nil before the first one.
    static func lastLine(_ name: String) -> String? {
        guard let l = last(name) else { return nil }
        let parts = l.components(separatedBy: " · ")
        guard parts.count >= 2 else { return "Last ping from \(name): \(l)" }
        return "Last ping from \(name): \(parts.dropFirst().joined(separator: " · ")) (\(parts[0]))"
    }
}

struct AISetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var remote = RemoteServer.shared
    @ObservedObject private var ai = AIAlerts.shared
    @ObservedObject private var connect = AIConnect.shared
    @ObservedObject private var cloud = CloudPresence.shared
    @State private var away = AIPrefs.awaySeconds
    @State private var tick = 0
    @State private var said: String?

    private var claude: AITool? { connect.tools.first { $0.id == "claude" } }
    private var tested: Bool { ai.last?.hasPrefix("Sent") == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageHead(title: "Get a tap on your phone when Claude Code needs you", note: "Its questions buzz your phone, so you can step away while it works. Four steps, about a minute.")

            step(1, "Turn on iPhone access", done: remote.mode != .off,
                 detail: "Lets your paired iPhone connect to this Mac. View only is enough for alerts.") {
                Button("Turn On") { remote.mode = .view }
            }
            HStack(alignment: .top, spacing: 8) {
                Icon(cloud.canAlert ? "checkmark.circle.fill" : "icloud")
                    .foregroundStyle(cloud.canAlert ? Theme.good : Theme.ink2).frame(width: 18)
                Text("To get alerts with the phone app closed, sign both into the same Apple Account.")
                    .font(.ui(size: 11)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 40)

            step(2, "Pair your iPhone", done: !remote.devices.isEmpty,
                 detail: remote.devices.isEmpty ? "Open Triage on your iPhone and pick this Mac. Type the 6-digit code this Mac shows."
                    : "Paired with \(remote.devices.map(\.name).joined(separator: ", ")).") { EmptyView() }

            step(3, "Connect Claude Code", done: connect.connected.contains("claude"),
                 detail: claude == nil ? "Claude Code isn't on this Mac yet. Install it, then come back here."
                    : said ?? "Adds Triage to Claude Code's instructions and turns on its notification hook.") {
                if let t = claude {
                    Button("Connect") { said = connect.connect(t) ? "Connected." : "Couldn't write to Claude Code's settings. Settings › Phone has a line to copy instead." }
                }
            }

            step(4, "Send a test", done: tested, detail: ai.last ?? "Your iPhone should buzz within a few seconds.") {
                Button(tested ? "Send Another" : "Send a Test") { ai.sendTest() }.disabled(remote.mode == .off && !cloud.canAlert)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(AIPrefs.awayRule + (away == 0 ? "" : "")).font(.ui(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                HStack(spacing: 6) { Text("Ping me after"); AwayPicker { away = AIPrefs.awaySeconds } }
                statusRow
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .glass(10, .group, inset: 12)

            HStack {
                Button("All AI Settings") { dismiss(); OpenSettings.section("AI") }.buttonStyle(.quiet)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.main).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 580)
        .onAppear { connect.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .aiLastChanged)) { _ in tick += 1 }
    }

    /// The last real ping from Claude Code, as a visible line rather than a hint.
    private var statusRow: some View {
        let line = AIPrefs.lastLine("Claude Code") ?? "Last ping from Claude Code: none yet"
        let skipped = line.contains("skipped")
        return HStack(spacing: 8) {
            Circle().fill(skipped ? Theme.heat : line.contains(": sent") ? Theme.good : Theme.ink2).frame(width: 7, height: 7)
            Text(line + (tick > 0 ? "" : "")).font(.ui(size: 12)).foregroundStyle(Theme.ink2)
        }
    }

    private func step<Action: View>(_ n: Int, _ title: String, done: Bool, detail: String, @ViewBuilder action: () -> Action) -> some View {
        let a = action()
        return HStack(alignment: .top, spacing: 12) {
            ZStack {
                if done { Circle().fill(Theme.button).frame(width: 28, height: 28) } else { Circle().strokeBorder(Skins.current.palette.edge, lineWidth: 1.5).frame(width: 28, height: 28) }
                if done { Icon("checkmark", size: 16).foregroundStyle(Theme.onButton) }
                else { Text("\(n)").font(.ui(size: 13, weight: .semibold)).foregroundStyle(Theme.ink2) }
            }
            .accessibilityLabel(done ? "Step \(n), done" : "Step \(n)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(size: 14, weight: .semibold))
                Text(detail).font(.ui(size: 12)).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !done { a }
        }
    }
}
