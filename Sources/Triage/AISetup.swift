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
        let m = awayMinutes
        return m == 0 ? "Real pings always go out, even while you're at this Mac."
            : "Real pings wait until you've been away from this Mac for \(m) minute\(m == 1 ? "" : "s")."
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
    @State private var away = AIPrefs.awayMinutes
    @State private var tick = 0
    @State private var said: String?

    private var claude: AITool? { connect.tools.first { $0.id == "claude" } }
    private var tested: Bool { ai.last?.hasPrefix("Sent") == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "iphone.radiowaves.left.and.right").font(.system(size: 26)).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Get a tap on your phone when Claude Code needs you").font(.ui(size: 18, weight: .bold, design: .rounded))
                    Text("Permission prompts and questions buzz your iPhone, so you can step away while it works. Four steps, about a minute.")
                        .font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            step(1, "Turn on iPhone access", done: remote.mode != .off,
                 detail: "Lets your paired iPhone connect to this Mac. View only is enough for alerts.") {
                Button("Turn on") { remote.mode = .view }
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: cloud.canAlert ? "checkmark.circle.fill" : "icloud")
                    .foregroundStyle(cloud.canAlert ? Theme.good : Color.secondary).frame(width: 18)
                Text("To get alerts with the phone app closed, sign both into the same Apple Account.")
                    .font(.ui(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 40)

            step(2, "Pair your iPhone", done: !remote.devices.isEmpty,
                 detail: remote.devices.isEmpty ? "Open Triage on your iPhone and pick this Mac. Type the 6-digit code this Mac shows."
                    : "Paired with \(remote.devices.map(\.name).joined(separator: ", ")).") { EmptyView() }

            step(3, "Connect Claude Code", done: connect.connected.contains("claude"),
                 detail: claude == nil ? "Claude Code isn't on this Mac yet. Install it, then come back here."
                    : said ?? "Adds Triage to Claude Code's instructions and turns on its notification hook.") {
                if let t = claude {
                    Button("Connect") { said = connect.connect(t) ? "Connected." : "Couldn't write to Claude Code's settings. Settings › iPhone has a line to copy instead." }
                }
            }

            step(4, "Send a test", done: tested, detail: ai.last ?? "Your iPhone should buzz within a few seconds.") {
                Button(tested ? "Send another" : "Send a test") { ai.sendTest() }.disabled(remote.mode == .off && !cloud.canAlert)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(AIPrefs.awayRule + (away == 0 ? "" : " Change this ↓")).font(.ui(size: 12, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                Picker("Ping me after", selection: Binding(get: { away }, set: { away = $0; AIPrefs.awayMinutes = $0 })) {
                    Text("Always ping").tag(0)
                    Text("1 minute away").tag(1)
                    Text("2 minutes away").tag(2)
                    Text("5 minutes away").tag(5)
                    Text("10 minutes away").tag(10)
                }
                .frame(width: 240)
                statusRow
            }
            .padding(12)
            .glass(10)

            HStack {
                Button("All AI alert settings") { dismiss(); OpenSettings.section("iPhone") }.buttonStyle(.borderless)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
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
            Circle().fill(skipped ? Theme.heat : line.contains(": sent") ? Theme.good : Color.secondary).frame(width: 7, height: 7)
            Text(line + (tick > 0 ? "" : "")).font(.ui(size: 12)).foregroundStyle(.secondary)
        }
    }

    private func step<Action: View>(_ n: Int, _ title: String, done: Bool, detail: String, @ViewBuilder action: () -> Action) -> some View {
        let a = action()
        return HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(done ? Theme.good : Theme.accent.opacity(0.15)).frame(width: 28, height: 28)
                if done { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white) }
                else { Text("\(n)").font(.ui(size: 13, weight: .bold)).foregroundStyle(Theme.accent) }
            }
            .accessibilityLabel(done ? "Step \(n), done" : "Step \(n)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(size: 14, weight: .semibold))
                Text(detail).font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !done { a.controlSize(.small) }
        }
    }
}
