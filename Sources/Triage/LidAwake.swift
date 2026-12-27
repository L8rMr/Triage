import Foundation
import IOKit
import AppKit

/// Settings › Advanced › Stay reachable with the lid closed (while plugged in).
///
/// macOS sleeps a MacBook the moment its lid closes, and no app can stop that on its own (the power assertions Triage
/// already holds only stop idle sleep). The one switch that does is `pmset disablesleep`, and it needs root, which is
/// what Amphetamine's helper does too. So, once, with your password, Triage installs a tiny system helper that
/// checks every 15 seconds and keeps the lid from sleeping the Mac only while all three are true:
///   - this switch is on,
///   - the Mac is on power (on battery, a closed Mac in a bag would overheat and drain), and
///   - Triage is running (it touches a heartbeat file every 30 seconds; quit Triage and normal sleep comes back).
/// Otherwise it puts normal sleep back. Turning the switch off removes the helper.
@MainActor
final class LidAwake: ObservableObject {
    static let shared = LidAwake()

    static let label = "fyi.triage.lidawake"
    private static let flagDir = "/Users/Shared/Triage"
    private static let flag = flagDir + "/lid-awake"
    private static let script = "/Library/Application Support/Triage/lidawake.sh"
    private static let plist = "/Library/LaunchDaemons/\(label).plist"

    @Published private(set) var on = UserDefaults.standard.bool(forKey: "lid.awake")
    @Published private(set) var note = ""
    private var beat: Timer?

    var helperInstalled: Bool { FileManager.default.fileExists(atPath: Self.plist) }

    /// Is this a laptop (has a lid)?
    static let hasLid: Bool = {      // asked directly: waiting for a helper program while a page draws itself brings the app down
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() != nil
    }()

    func start() {
        if on && helperInstalled { heartbeat(); beat = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in Task { @MainActor in LidAwake.shared.heartbeat() } } }
    }

    private func heartbeat() {
        try? FileManager.default.createDirectory(atPath: Self.flagDir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: Self.flag, contents: Data("on\n".utf8))
    }

    func set(_ want: Bool) {
        if want {
            guard install() else { return }
            on = true
            UserDefaults.standard.set(true, forKey: "lid.awake")
            note = "On: the lid won't sleep this Mac while it's plugged in and Triage is open"
            start()
            RemoteServer.shared.record("This Mac", "Stay reachable with the lid closed: on (while plugged in)")
        } else {
            beat?.invalidate(); beat = nil
            try? FileManager.default.removeItem(atPath: Self.flag)
            on = false
            UserDefaults.standard.set(false, forKey: "lid.awake")
            uninstall()
            note = "Off: closing the lid sleeps the Mac again"
            RemoteServer.shared.record("This Mac", "Stay reachable with the lid closed: off")
        }
    }

    // the helper: root, checks every 15 s, only ever runs pmset. It trusts the heartbeat only when it belongs to the
    // person who turned this on (another account can't write a file in their name), and it removes itself once
    // Triage is deleted, so nothing root is left behind.
    private static func helperScript(uid: uid_t, app: String) -> String { """
    #!/bin/sh
    # Triage: keep a closed MacBook awake only while it's on power and Triage is running (see LidAwake.swift).
    FLAG="\(flag)"
    OWNER=\(uid)
    APP='\(app.replacingOccurrences(of: "'", with: "'\\''"))'
    while true; do
      if [ ! -d "$APP" ]; then
        /usr/bin/pmset -a disablesleep 0
        rm -f '\(plist)' "$0"
        launchctl bootout system/\(label)
        exit 0
      fi
      want=0
      if [ -f "$FLAG" ] && [ ! -L "$FLAG" ] && [ "$(stat -f %u "$FLAG")" = "$OWNER" ] && [ $(( $(date +%s) - $(stat -f %m "$FLAG") )) -lt 90 ] && /usr/bin/pmset -g ps | /usr/bin/head -1 | /usr/bin/grep -q "AC Power"; then want=1; fi
      cur=$(/usr/bin/pmset -g | /usr/bin/awk '/SleepDisabled/ {print $2}')
      [ "${cur:-0}" != "$want" ] && /usr/bin/pmset -a disablesleep $want
      sleep 15
    done
    """ }

    private static let helperPlist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><dict>
      <key>Label</key><string>\(label)</string>
      <key>ProgramArguments</key><array><string>/bin/sh</string><string>\(script)</string></array>
      <key>RunAtLoad</key><true/>
      <key>KeepAlive</key><true/>
    </dict></plist>
    """

    private func install() -> Bool {
        let tmp = FileManager.default.temporaryDirectory
        let s = tmp.appendingPathComponent("lidawake.sh"), p = tmp.appendingPathComponent("\(Self.label).plist")
        do {
            try Self.helperScript(uid: getuid(), app: Bundle.main.bundleURL.path).write(to: s, atomically: true, encoding: .utf8)
            try Self.helperPlist.write(to: p, atomically: true, encoding: .utf8)
        } catch { note = "Couldn't prepare the helper: \(error.localizedDescription)"; return false }
        let cmd = [
            "mkdir -p '/Library/Application Support/Triage'",
            "cp '\(s.path)' '\(Self.script)'", "chown root:wheel '\(Self.script)'", "chmod 755 '\(Self.script)'",
            "cp '\(p.path)' '\(Self.plist)'", "chown root:wheel '\(Self.plist)'", "chmod 644 '\(Self.plist)'",
            "launchctl bootout system/\(Self.label) 2>/dev/null; launchctl bootstrap system '\(Self.plist)'",
        ].joined(separator: " && ")
        return admin(cmd, prompt: "Triage wants to keep this Mac awake with the lid closed while it's plugged in.")
    }

    private func uninstall() {
        guard helperInstalled else { return }
        let cmd = "launchctl bootout system/\(Self.label) 2>/dev/null; rm -f '\(Self.plist)' '\(Self.script)'; /usr/bin/pmset -a disablesleep 0"
        _ = admin(cmd, prompt: "Triage wants to put normal lid sleep back.")
    }

    /// Runs a command as root after macOS asks for your password (the standard dialog).
    private func admin(_ cmd: String, prompt: String) -> Bool {
        let esc = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let src = "do shell script \"\(esc)\" with prompt \"\(prompt)\" with administrator privileges"
        var err: NSDictionary?
        _ = NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err {
            let code = err[NSAppleScript.errorNumber] as? Int
            note = code == -128 ? "Cancelled: nothing changed" : "macOS said no: \(err[NSAppleScript.errorMessage] as? String ?? "unknown error")"
            return false
        }
        return true
    }
}
