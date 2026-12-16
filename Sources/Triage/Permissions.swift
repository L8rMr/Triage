import SwiftUI
import CoreBluetooth
import AppKit
import CoreLocation
import CoreAudio
import AudioToolbox
import UserNotifications
import ApplicationServices

/// Every macOS permission Triage uses, what it unlocks, and how to grant it.
enum Perm: String, CaseIterable, Identifiable {
    case files, location, bluetooth, audio, screen, accessibility, notifications, fullDisk
    var id: String { rawValue }

    var title: String {
        switch self {
        case .files: return "Desktop, Documents & Downloads"
        case .location: return "Location"
        case .bluetooth: return "Bluetooth"
        case .audio: return "System Audio"
        case .screen: return "Screen Recording"
        case .accessibility: return "Accessibility"
        case .notifications: return "Notifications"
        case .fullDisk: return "Full Disk Access"
        }
    }
    var symbol: String {
        switch self {
        case .files: return "folder"
        case .location: return "wifi"
        case .bluetooth: return "wave.3.right"
        case .audio: return "slider.vertical.3"
        case .screen: return "text.viewfinder"
        case .accessibility: return "doc.on.clipboard"
        case .notifications: return "bell.badge"
        case .fullDisk: return "externaldrive"
        }
    }
    var why: String {
        switch self {
        case .files: return "Browse, tidy, and clean your everyday folders."
        case .location: return "macOS only shares Wi-Fi network names with apps that have it. Never used to track you."
        case .bluetooth: return "Lists your Bluetooth devices with their battery levels, and connects them in one click."
        case .audio: return "Sets each app's own volume in the Sound Mixer. Nothing is recorded."
        case .screen: return "Lets your iPhone see this Mac's screen, and lets you copy text from anything on screen (⌘⇧2)."
        case .accessibility: return "Lets your iPhone click and type on this Mac, and pastes from clipboard history."
        case .notifications: return "Alerts when your Mac's heart rate stays strained."
        case .fullDisk: return "Lets Free Up Space, Disk Map, and search see everything, like Mail and app caches."
        }
    }
    /// Permissions macOS can't prompt for: the person flips a switch in System Settings.
    var settingsOnly: Bool { self == .fullDisk }
    var optional: Bool { self == .fullDisk }
    /// Where Triage asks for it, the first time that feature opens.
    var askedFrom: String {
        switch self {
        case .files: return "Asked when you first open Files or Free Up Space."
        case .location: return "Asked when you first open Wi-Fi."
        case .bluetooth: return "Asked when you first open Connectivity in the menu bar."
        case .audio: return "Asked when you first open Sound Mixer."
        case .screen, .accessibility: return "Asked together in Settings › iPhone, since your iPhone can't grant them later."
        case .notifications: return "Asked when you turn on an alert that needs it."
        case .fullDisk: return "macOS won't prompt for this one. Click Open, then switch on Triage."
        }
    }

    var settingsURL: URL {
        let pane: String
        switch self {
        case .files: pane = "Privacy_FilesAndFolders"
        case .location: pane = "Privacy_LocationServices"
        case .bluetooth: pane = "Privacy_Bluetooth"
        case .audio: pane = "Privacy_AudioCapture"
        case .screen: pane = "Privacy_ScreenCapture"
        case .accessibility: pane = "Privacy_Accessibility"
        case .notifications: pane = "Notifications"
        case .fullDisk: pane = "Privacy_AllFiles"
        }
        if self == .notifications { return URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")! }
        // the Settings-app form (macOS 13 and later); the old "preference.security" form is the fallback in openSettings
        return URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)")!
    }

    var legacyURL: URL {
        URL(string: self == .notifications ? "x-apple.systempreferences:com.apple.preference.notifications"
            : "x-apple.systempreferences:com.apple.preference.security?\(settingsURL.query ?? "")")!
    }

    /// Where to click once System Settings is open: recent macOS (27.3) sometimes lands on Privacy & Security itself
    /// instead of the exact list, so a small card says which row to open and what to switch on.
    var guide: String {
        switch self {
        case .notifications: return "Open Notifications, choose Triage, and turn on Allow notifications."
        case .fullDisk: return "In Privacy & Security, open Full Disk Access and switch on Triage. Not in the list? Click +, then pick Triage (or drag it in from the Finder window)."
        default: return "In Privacy & Security, open \(title) and switch on Triage."
        }
    }

    /// Open System Settings at this permission (as exactly as this macOS allows) and show where to click.
    func openSettings() {
        if !NSWorkspace.shared.open(settingsURL) { NSWorkspace.shared.open(legacyURL) }
        SettingsGuide.show(self)
    }
}

/// A small card in the top-right corner while System Settings is open: which row to open, what to switch on, and for
/// Full Disk Access a button that shows Triage in the Finder so it can be dragged into the list.
enum SettingsGuide {
    private static var panel: NSPanel?

    static func show(_ p: Perm) {
        DispatchQueue.main.async {
            panel?.close()
            let v = NSHostingView(rootView: GuideCard(perm: p, close: { panel?.close(); panel = nil }))
            let size = v.fittingSize
            let w = NSPanel(contentRect: NSRect(origin: .zero, size: NSSize(width: 340, height: max(size.height, 110))),
                            styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
            w.level = .floating; w.isFloatingPanel = true; w.hidesOnDeactivate = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.contentView = v
            if let f = NSScreen.main?.visibleFrame { w.setFrameTopLeftPoint(NSPoint(x: f.maxX - 360, y: f.maxY - 20)) }
            w.orderFrontRegardless()
            panel = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) { if panel === w { w.close(); panel = nil } }
        }
    }

    private struct GuideCard: View {
        let perm: Perm
        let close: () -> Void
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(perm.title).font(.headline)
                Text(perm.guide).font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if perm == .fullDisk {
                        Button("Show Triage in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                    }
                    Spacer()
                    Button("Done", action: close).keyboardShortcut(.defaultAction)
                }
            }
            .padding(16).frame(width: 340, alignment: .leading)
        }
    }
}

enum PermState { case granted, denied, unknown }

final class Permissions: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Permissions()
    @Published var state: [Perm: PermState] = [:]
    @Published var asking: Perm?
    private let location = CLLocationManager()
    private var locationWait: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        location.delegate = self
        refresh()
    }

    var allGood: Bool { Perm.allCases.filter { !$0.optional }.allSatisfy { state[$0] == .granted } }

    func refresh() {
        var s: [Perm: PermState] = [:]
        // Folders: reading a folder can pop a macOS prompt, so the quiet check reuses the last real answer.
        let d = UserDefaults.standard
        s[.files] = d.object(forKey: "perm.files.ok") == nil ? .unknown : (d.bool(forKey: "perm.files.ok") ? .granted : .denied)
        switch CBManager.authorization {
        case .allowedAlways: s[.bluetooth] = .granted
        case .denied, .restricted: s[.bluetooth] = .denied
        default: s[.bluetooth] = .unknown
        }
        switch location.authorizationStatus {
        case .authorizedAlways, .authorized: s[.location] = .granted
        case .denied, .restricted: s[.location] = .denied
        default: s[.location] = .unknown
        }
        s[.audio] = UserDefaults.standard.bool(forKey: "perm.audio.ok") ? .granted : (UserDefaults.standard.bool(forKey: "perm.audio.asked") ? .denied : .unknown)
        s[.screen] = CGPreflightScreenCaptureAccess() ? .granted : (UserDefaults.standard.bool(forKey: "perm.screen.asked") ? .denied : .unknown)
        s[.accessibility] = AXIsProcessTrusted() ? .granted : (UserDefaults.standard.bool(forKey: "perm.ax.asked") ? .denied : .unknown)
        s[.fullDisk] = hasFullDisk() ? .granted : .unknown
        state = s
        UNUserNotificationCenter.current().getNotificationSettings { st in
            let v: PermState = st.authorizationStatus == .authorized || st.authorizationStatus == .provisional ? .granted
                : st.authorizationStatus == .denied ? .denied : .unknown
            DispatchQueue.main.async { self.state[.notifications] = v }
        }
    }

    /// Reads the folders for real (only after the user asks, or presses Check again).
    func checkFoldersNow() {
        guard UserDefaults.standard.bool(forKey: "perm.files.asked") else { return }
        let ok = canRead("Desktop") && canRead("Documents") && canRead("Downloads")
        UserDefaults.standard.set(ok, forKey: "perm.files.ok")
        refresh()
    }

    private var btProbe: CBCentralManager?

    private func canRead(_ name: String) -> Bool {
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(name)
        return (try? FileManager.default.contentsOfDirectory(atPath: u.path)) != nil
    }

    private func hasFullDisk() -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        for p in ["\(home)/Library/Safari", "\(home)/Library/Mail", "/Library/Application Support/com.apple.TCC/TCC.db"] {
            if FileManager.default.fileExists(atPath: p) {
                if FileManager.default.isReadableFile(atPath: p), (try? FileManager.default.contentsOfDirectory(atPath: p)) != nil || p.hasSuffix(".db") { return true }
            }
        }
        return false
    }

    /// Ask for one permission. Shows the macOS prompt where one exists.
    @MainActor
    func ask(_ p: Perm) async {
        asking = p
        defer { asking = nil; refresh() }
        switch p {
        case .files:
            UserDefaults.standard.set(true, forKey: "perm.files.asked")
            var ok = true
            for n in ["Desktop", "Documents", "Downloads"] {
                ok = canRead(n) && ok
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            UserDefaults.standard.set(ok, forKey: "perm.files.ok")
        case .bluetooth:
            if CBManager.authorization == .notDetermined {
                btProbe = CBCentralManager(delegate: nil, queue: nil)   // creating one is what makes macOS ask
                for _ in 0..<60 where CBManager.authorization == .notDetermined { try? await Task.sleep(nanoseconds: 500_000_000) }
                btProbe = nil
                BluetoothModel.shared.refresh(force: true)
            } else if CBManager.authorization == .denied { p.openSettings() }
        case .location:
            guard location.authorizationStatus == .notDetermined else { p.openSettings(); return }
            await withCheckedContinuation { c in
                locationWait = c
                location.requestWhenInUseAuthorization()
                DispatchQueue.main.asyncAfter(deadline: .now() + 60) { self.finishLocation() }
            }
        case .audio:
            UserDefaults.standard.set(true, forKey: "perm.audio.asked")
            if #available(macOS 14.2, *) {
                // Creating a tap is what makes macOS ask. It's destroyed right away.
                let ok = await Task.detached { () -> Bool in
                    let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
                    d.isPrivate = true
                    var tap = AudioObjectID(kAudioObjectUnknown)
                    let st = AudioHardwareCreateProcessTap(d, &tap)
                    if st == noErr { AudioHardwareDestroyProcessTap(tap) }
                    return st == noErr
                }.value
                UserDefaults.standard.set(ok, forKey: "perm.audio.ok")
                if !ok { p.openSettings() }
            }
        case .screen:
            UserDefaults.standard.set(true, forKey: "perm.screen.asked")
            if !CGRequestScreenCaptureAccess() { p.openSettings() }
        case .accessibility:
            UserDefaults.standard.set(true, forKey: "perm.ax.asked")
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        case .notifications:
            let st = await UNUserNotificationCenter.current().notificationSettings()
            if st.authorizationStatus == .notDetermined {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            } else if st.authorizationStatus == .denied {
                p.openSettings()
            }
        case .fullDisk:
            p.openSettings()
        }
    }

    /// Just in time: the first time a feature that needs `p` opens, ask once. Never again after that (the row in
    /// Settings › Privacy & Permissions, or the feature's own hint, can ask again), and never while taking pictures.
    func askWhenNeeded(_ p: Perm) {
        guard !Shots.active, !p.settingsOnly else { return }
        let key = "perm.jit." + p.rawValue
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        refresh()
        guard state[p] != .granted else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard state[p] != .denied else { return }      // they said no before: don't nag, the feature shows how to fix it
        Task { await ask(p) }
    }

    /// Your iPhone's screen view needs both, and can't grant them from the phone. One step, one prompt after the other.
    @MainActor
    func askRemoteControl() async {
        refresh()
        if state[.screen] != .granted { await ask(.screen); try? await Task.sleep(nanoseconds: 400_000_000) }
        if state[.accessibility] != .granted { await ask(.accessibility) }
    }

    private func finishLocation() {
        locationWait?.resume()
        locationWait = nil
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        DispatchQueue.main.async {
            if m.authorizationStatus != .notDetermined { self.finishLocation() }
            self.refresh()
            WiFiModel.shared.refresh()
        }
    }
}

struct PermissionsView: View {
    @ObservedObject var perms = Permissions.shared
    @Environment(\.dismiss) private var dismiss
    var firstRun = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.shield.fill").font(.ui(size: 28)).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Extras").font(.ui(size: 20, weight: .bold, design: .rounded))
                    Text("Triage works without any of these. Each one is asked for the first time you open the feature that needs it, or turn it on here. Everything stays on your Mac.")
                        .font(.ui(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 6) {
                ForEach(Perm.allCases) { p in row(p) }
            }
            if Updater.installed == "local" && !Updater.isRelease && AppBundler.signingIdentity == "-" {   // developer builds only
                Label("This copy has a temporary signature, so macOS forgets these answers after each rebuild. A free Apple Development certificate fixes it: Xcode › Settings › Accounts › your Apple ID › Manage Certificates › +.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.ui(size: 11)).foregroundStyle(Theme.heat).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Check again") { perms.checkFoldersNow() }.buttonStyle(.borderless).font(.ui(size: 11))
                Spacer()
                Button("Done") { finish() }.keyboardShortcut(.defaultAction)
            }
            Text("Full Disk Access is the only one macOS won't prompt for. Click Open, then switch on Triage (use + to add it if it's not listed).")
                .font(.ui(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(width: 520)
        .onAppear { perms.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in perms.refresh() }   // quiet: never prompts
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "perm.onboarded")
        UserDefaults.standard.set(2, forKey: "perm.version")
        dismiss()
    }

    private func row(_ p: Perm) -> some View {
        let st = perms.state[p] ?? .unknown
        return HStack(spacing: 12) {
            Image(systemName: p.symbol).font(.ui(size: 15)).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(p.title).font(.ui(size: 13, weight: .semibold))
                }
                Text(p.why).font(.ui(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if st != .granted {
                    Text(p.askedFrom).font(.ui(size: 10)).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if perms.asking == p {
                ProgressView().controlSize(.small)
            } else if st == .granted {
                Label("On", systemImage: "checkmark.circle.fill").font(.ui(size: 11, weight: .medium)).foregroundStyle(Theme.good)
            } else if st == .denied || p.settingsOnly {
                Button(p.settingsOnly ? "Open" : "Fix in Settings") { p.openSettings() }.controlSize(.small)
            } else {
                Button("Turn on") { Task { await perms.ask(p) } }.controlSize(.small)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .glass(10)
        .contextMenu {
            Button("Allow") { Task { await perms.ask(p) } }
            Button("Open in System Settings") { p.openSettings() }
        }
    }
}
