import Foundation
import AppKit
import UserNotifications

/// Keeps Triage current from GitHub: when the Mac app's code changes on `main`, Triage downloads that exact
/// commit, builds it with your own Xcode signing (so Screen Recording, Accessibility and iCloud keep working),
/// installs it over itself and reopens. Nothing to download by hand.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable { case idle, checking, upToDate, available, building(String), failed(String) }

    @Published private(set) var state: State = .idle
    @Published private(set) var latest: (sha: String, message: String, date: Date)? = nil { didSet { objectWillChange.send() } }
    @Published private(set) var lastCheck: Date? = UserDefaults.standard.object(forKey: "update.lastCheck") as? Date

    var automatic: Bool {
        get { UserDefaults.standard.object(forKey: "update.auto") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "update.auto"); objectWillChange.send() }
    }

    /// The commit this copy was built from (release.sh writes it into Info.plist). "local" = built by hand.
    static var installed: String { Bundle.main.object(forInfoDictionaryKey: "TriageCommit") as? String ?? "local" }

    private let repo = "L8rMr/Triage"
    private var timer: Timer?

    var work: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Triage/Update")
    }
    var log: URL { work.appendingPathComponent("build.log") }

    func start() {
        Task { await check(auto: true) }
        timer = Timer.scheduledTimer(withTimeInterval: 2 * 3600, repeats: true) { _ in Task { @MainActor in await Updater.shared.check(auto: true) } }
    }

    /// Ask GitHub for the newest commit that touched the Mac app.
    func check(auto: Bool = false) async {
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

    /// Download that commit, build it, install it, reopen. Runs on its own, so it survives Triage quitting to be replaced.
    func install() {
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

    private func notify(_ title: String, _ body: String) {
        let c = UNMutableNotificationContent(); c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "update", content: c, trigger: nil))
    }
}
