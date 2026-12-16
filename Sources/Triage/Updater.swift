import Foundation
import AppKit
import UserNotifications
#if canImport(Sparkle)
import Sparkle
#endif

/// Where release builds look for new versions: a fixed "mac-appcast" prerelease (mac-release.yml), so a Windows-only
/// or half-published v* release never leaves Macs without a feed.
let triageAppcastURL = "https://github.com/L8rMr/Triage/releases/download/mac-appcast/appcast.xml"

/// Keeps Triage current.
/// Release builds (Developer ID signed and notarized, `TriageRelease` in Info.plist) use Sparkle: they read an
/// EdDSA-signed appcast on GitHub Releases and install the notarized DMG it points at.
/// Developer builds keep the old path: when the Mac app's code changes on `main`, download that commit, build it
/// with your own Xcode signing, install it over this copy and reopen. A release build only takes that path when
/// `defaults write com.alenlvovich.triage update.fromSource -bool YES` is set.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable { case idle, checking, upToDate, available, building(String), failed(String) }

    @Published fileprivate(set) var state: State = .idle
    @Published fileprivate(set) var latest: (sha: String, message: String, date: Date)? = nil { didSet { objectWillChange.send() } }
    @Published fileprivate(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: "update.lastCheck") as? Date

    var automatic: Bool {
        get { UserDefaults.standard.object(forKey: "update.auto") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "update.auto"); objectWillChange.send()
            #if canImport(Sparkle)
            sparkle?.automaticallyChecksForUpdates = newValue
            sparkle?.automaticallyDownloadsUpdates = newValue
            #endif
        }
    }

    /// The commit this copy was built from (release.sh writes it into Info.plist). "local" = built by hand.
    static var installed: String { Bundle.main.object(forInfoDictionaryKey: "TriageCommit") as? String ?? "local" }

    /// A signed, notarized copy made by `release.sh --release` (or the Mac release workflow).
    static var isRelease: Bool { Bundle.main.object(forInfoDictionaryKey: "TriageRelease") as? Bool ?? false }

    /// Developer builds rebuild themselves from GitHub source; release builds use Sparkle unless the hidden flag is on.
    static var buildsFromSource: Bool { !isRelease || UserDefaults.standard.bool(forKey: "update.fromSource") }

    /// Sparkle checks every download against this key (SUPublicEDKey in Info.plist, filled in by the release build).
    static var publicEDKey: String { (Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "").trimmingCharacters(in: .whitespaces) }

    private let repo = "L8rMr/Triage"
    private var timer: Timer?
    /// 0…1 while an update downloads or unpacks (Settings draws a bar); nil otherwise.
    @Published fileprivate(set) var progress: Double?
    #if canImport(Sparkle)
    private var sparkle: SPUUpdater?
    private var driver: ProgressUserDriver?
    private let bridge = SparkleBridge()
    #endif

    var work: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Triage/Update")
    }
    var log: URL { work.appendingPathComponent("build.log") }

    func start() {
        if !Self.buildsFromSource { startSparkle(); return }
        Task { await check(auto: true) }
        timer = Timer.scheduledTimer(withTimeInterval: 2 * 3600, repeats: true) { _ in Task { @MainActor in await Updater.shared.check(auto: true) } }
    }

    private func startSparkle() {
        #if canImport(Sparkle)
        guard !Self.publicEDKey.isEmpty else { state = .failed("Updates aren't set up in this copy. Download the newest Triage from the website."); return }
        // Sparkle's own windows, plus the download's progress mirrored into Settings › Updates
        let d = ProgressUserDriver(hostBundle: .main, delegate: nil)
        let u = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: d, delegate: bridge)
        do { try u.start() } catch { state = .failed(error.localizedDescription); return }
        u.automaticallyChecksForUpdates = automatic
        u.automaticallyDownloadsUpdates = automatic
        driver = d
        sparkle = u
        #else
        state = .failed("Updates aren't available in this copy. Download the newest Triage from the website.")
        #endif
    }

    /// Release builds: ask Sparkle. Developer builds: ask GitHub for the newest commit that touched the Mac app.
    func check(auto: Bool = false) async {
        if !Self.buildsFromSource {
            #if canImport(Sparkle)
            guard let s = sparkle, s.canCheckForUpdates else { return }
            state = .checking
            s.checkForUpdatesInBackground()
            #endif
            return
        }
        if case .building = state { return }
        state = .checking
        do {
            var newest: (String, String, Date)? = nil
            for path in ["Sources/Triage", "Resources", "Mac", "Package.swift", "release.sh"] {
                var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/commits?sha=main&per_page=1&path=\(path)")!)
                req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: req)
                guard let a = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], let c = a.first,
                      let sha = c["sha"] as? String, let commit = c["commit"] as? [String: Any],
                      let msg = commit["message"] as? String,
                      let ds = (commit["committer"] as? [String: Any])?["date"] as? String,
                      let date = ISO8601DateFormatter().date(from: ds) else { continue }
                if newest == nil || date > newest!.2 { newest = (sha, msg.components(separatedBy: "\n").first ?? msg, date) }
            }
            lastCheck = Date(); UserDefaults.standard.set(lastCheck, forKey: "update.lastCheck")
            guard let n = newest else { state = .failed("GitHub didn't answer"); return }
            latest = (n.0, n.1, n.2)
            // a hand-built copy is treated as current until a newer commit lands after it was built
            let builtAt = (try? Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist").resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let newer = Self.installed == "local" ? n.2 > builtAt : !n.0.hasPrefix(Self.installed) && n.0 != Self.installed
            state = newer ? .available : .upToDate
            if newer && auto && automatic && License.shared.coversUpdate(released: n.2) { install() }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    fileprivate func driverProgress(_ text: String, _ p: Double?) { state = .building(text); progress = p }
    fileprivate func driverDone() {
        wantInstall = false
        progress = nil
        if case .building = state { state = .idle }
    }

    private var quietWait: Timer?
    /// A downloaded update waiting for a quiet moment: clicking Update runs it right away.
    private var pendingInstall: (() -> Void)?
    /// You clicked Update: skip Sparkle's extra "Install?" windows and install as soon as it's ready.
    fileprivate(set) var wantInstall = false
    /// Install a downloaded update and reopen Triage once it won't interrupt anyone: no phone connected, and the Mac
    /// idle for 2 minutes (or locked). Checks once a minute. Sparkle relaunches Triage when the install finishes.
    func installWhenQuiet(version: String, _ go: @escaping () -> Void) {
        quietWait?.invalidate()
        pendingInstall = go
        if wantInstall { installPendingNow(version); return }
        let check = { [weak self] in
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
            guard RemoteServer.shared.connected.isEmpty, idle >= 120 else { return }
            self?.installPendingNow(version)
        }
        quietWait = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in check() } }
        check()
    }

    private func installPendingNow(_ version: String) {
        guard let go = pendingInstall else { return }
        quietWait?.invalidate(); quietWait = nil; pendingInstall = nil
        RemoteServer.shared.record("Update", "Installing Triage \(version) and reopening")
        state = .building("Installing… Triage reopens by itself."); progress = nil
        go()
    }

    /// Release builds: Sparkle's window downloads, checks and installs the update. Developer builds: download that
    /// commit, build it, install it, reopen. Runs on its own, so it survives Triage quitting to be replaced.
    func install() {
        if !Self.buildsFromSource {
            #if canImport(Sparkle)
            // Sparkle's window can open behind Settings (Triage lives in the menu bar): bring it forward
            wantInstall = true
            // already downloaded and waiting for a quiet moment: you asked, so install it now
            if pendingInstall != nil { installPendingNow(latest?.sha ?? "the update"); return }
            NSApp.activate(ignoringOtherApps: true)
            state = .building("Getting the update…")
            sparkle?.checkForUpdates()
            #endif
            return
        }
        guard let sha = latest?.sha else { return }
        guard FileManager.default.fileExists(atPath: "/usr/bin/xcodebuild") else { state = .failed("Updating needs Xcode or its Command Line Tools"); return }
        state = .building("Downloading \(sha.prefix(7))…")
        notify("Updating Triage", "Building the newest version in the background. Triage will reopen by itself in a few minutes.")
        let dir = work.path
        let script = """
        set -e
        mkdir -p "\(dir)"; cd "\(dir)"
        rm -rf src src.tgz; mkdir src
        curl -fsSL "https://codeload.github.com/\(repo)/tar.gz/\(sha)" -o src.tgz
        tar -xzf src.tgz -C src --strip-components 1
        cd src
        /usr/libexec/PlistBuddy -c "Delete :TriageCommit" Resources/Info.plist 2>/dev/null || true
        /usr/libexec/PlistBuddy -c "Add :TriageCommit string \(sha)" Resources/Info.plist
        TRIAGE_UPDATE=1 /bin/bash ./release.sh
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
        p.arguments = ["/bin/bash", "-c", script]
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: log.path, contents: nil)
        if let h = try? FileHandle(forWritingTo: log) { p.standardOutput = h; p.standardError = h }
        p.terminationHandler = { proc in
            Task { @MainActor in
                // success quits and reopens Triage, so getting here alive with an error means the build failed
                if proc.terminationStatus != 0 {
                    let tail = (try? String(contentsOf: Updater.shared.log, encoding: .utf8))?.split(separator: "\n").suffix(3).joined(separator: " ") ?? ""
                    Updater.shared.state = .failed("The build failed. \(tail)")
                }
            }
        }
        do { try p.run(); state = .building("Building \(sha.prefix(7)) with Xcode…") }
        catch { state = .failed(error.localizedDescription) }
    }

    /// What Sparkle found, in the same words Settings shows for developer builds.
    fileprivate func sparkleFound(version: String?, note: String?, date: Date?) {
        lastCheck = Date(); UserDefaults.standard.set(lastCheck, forKey: "update.lastCheck")
        if let version {
            latest = (version, note ?? "Triage \(version)", date ?? Date())
            if case .building = state, wantInstall { return }   // you clicked Update: it's on its way, don't flip back
            state = .available
        } else {
            wantInstall = false
            state = .upToDate
        }
    }

    fileprivate func sparkleFailed(_ message: String) { wantInstall = false; progress = nil; state = .failed(message) }

    private func notify(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "update", content: c, trigger: nil))
    }
}

#if canImport(Sparkle)
/// Sparkle's standard windows, with the download's progress also shown in Settings › Updates as a bar.
private final class ProgressUserDriver: SPUStandardUserDriver {
    private var expected: UInt64 = 0
    private var received: UInt64 = 0

    private func show(_ text: String, _ p: Double?) {
        Task { @MainActor in Updater.shared.driverProgress(text, p) }
    }

    /// You clicked Update in Settings: that was the yes, so don't ask again in Sparkle's window.
    private var clicked: Bool { MainActor.assumeIsolated { Updater.shared.wantInstall } }

    override func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if clicked { show("Getting the update…", nil); reply(.install); return }
        super.showUpdateFound(with: appcastItem, state: state, reply: reply)
    }

    override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if clicked { show("Installing… Triage reopens by itself.", nil); reply(.install); return }
        super.showReady(toInstallAndRelaunch: reply)
    }

    override func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expected = 0; received = 0
        show("Downloading the update…", 0)
        super.showDownloadInitiated(cancellation: cancellation)
    }

    override func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expected = expectedContentLength
        super.showDownloadDidReceiveExpectedContentLength(expectedContentLength)
    }

    override func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        if expected > 0 {
            let p = min(1, Double(received) / Double(expected))
            show(String(format: "Downloading the update… %.0f%% of %.0f MB", p * 100, Double(expected) / 1_048_576), p)
        }
        super.showDownloadDidReceiveData(ofLength: length)
    }

    override func showDownloadDidStartExtractingUpdate() {
        show("Unpacking the update…", 0)
        super.showDownloadDidStartExtractingUpdate()
    }

    override func showExtractionReceivedProgress(_ progress: Double) {
        show("Unpacking the update…", progress)
        super.showExtractionReceivedProgress(progress)
    }

    override func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        show("Installing… Triage reopens by itself.", nil)
        super.showInstallingUpdate(withApplicationTerminated: applicationTerminated, retryTerminatingApplication: retryTerminatingApplication)
    }

    override func dismissUpdateInstallation() {
        Task { @MainActor in Updater.shared.driverDone() }
        super.dismissUpdateInstallation()
    }
}

/// Points Sparkle at the appcast and passes what it finds back to Settings.
private final class SparkleBridge: NSObject, SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? { triageAppcastURL }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString, note = item.title, date = item.date
        Task { @MainActor in Updater.shared.sparkleFound(version: version, note: note, date: date) }
    }

    /// A license's 12 months of updates are over: Triage keeps working, it just stops installing newer builds on its own.
    /// (Checking by hand still offers them.)
    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate updateItem: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updatesInBackground, let released = updateItem.date,
              !License.shared.coversUpdate(released: released) else { return }
        throw NSError(domain: "Triage", code: 1, userInfo: [NSLocalizedDescriptionKey: "Your license's updates ended. Triage keeps working as it is."])
    }

    /// A background update downloaded. Sparkle's default is to install it when Triage quits, and not reopen it, so a
    /// Mac that's only ever reached from the phone sat there with Triage closed ("connection refused"). Instead:
    /// install it now and reopen, as soon as no phone is connected and nobody's using the Mac.
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock: @escaping () -> Void) -> Bool {
        let version = item.displayVersionString
        Task { @MainActor in Updater.shared.installWhenQuiet(version: version, immediateInstallationBlock) }
        return true
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        Task { @MainActor in Updater.shared.sparkleFound(version: nil, note: nil, date: nil) }
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let e = error as NSError
        // "no update" also arrives here as an error; it isn't a failure
        if e.domain == "SUSparkleErrorDomain" && e.code == 1001 { return }   // SUNoUpdateError
        let message = e.localizedDescription
        Task { @MainActor in Updater.shared.sparkleFailed(message) }
    }
}
#endif
