import Foundation

// Small decisions with no screen attached, kept apart so iOS/TriageTests can check them.

/// Connection steps and log lines in plain words. The exact ones (addresses, ports, error numbers) stay in the log and
/// in what Copy copies; Technical details shows them. The same rules as ConnWords.kt on Android.
enum ConnWords {
    /// What the phone is doing right now.
    static func step(_ s: String, _ n: String) -> String {
        if s.isEmpty || s == "Starting" { return "Getting ready" }
        if s.hasPrefix("Connected") { return "Connected to \(n)" }
        if s.contains("answered") { return "\(n) answered. Checking this phone is allowed in" }
        if s.contains("saying hello") { return "Found \(n). Introducing this phone" }
        if s.contains("didn't answer") { return "That way didn't work. Trying another" }
        if s.contains("iCloud") || s.contains("relay") || s.contains("introducer") { return "Asking \(n) to let this phone in" }
        if s.contains("QUIC") || s.contains("Internet") || s.contains("internet") { return "Trying \(n) over the internet" }
        if s.contains("Wi-Fi") || s.contains("computer's address") { return "Looking for \(n) on this Wi-Fi" }
        return "Trying another way to reach \(n)"
    }

    /// One line of the Connection Log.
    static func log(_ s: String) -> String {
        let l = s.lowercased()
        let net = l.hasPrefix("internet")
        if l.hasPrefix("connected over internet") { return "Connected over the internet" }
        if l.hasPrefix("connected over") { return l.contains("wi-fi") || l.contains("local") ? "Connected over Wi-Fi" : "Connected" }
        if l.hasPrefix("ways to try") { return "Looked for the computer over the internet" }
        if l.hasPrefix("asked ") && l.contains("door") { return "Asked the computer to let this phone in" }
        if net || l.hasPrefix("wi-fi") || l.hasPrefix("address") {
            let place = net ? "over the internet" : "on this Wi-Fi"
            if l.contains("refused") || l.contains("error 61") { return "Turned away \(place): Triage may not be open on the computer, or its router is blocking it" }
            if l.contains("no answer") || l.contains("timed out") || l.contains("error 60") || l.contains("after 4000ms") || l.contains("failed to connect")
                || l.contains("didn't answer") { return "No answer \(place)" }
            if l.contains("unreachable") || l.contains("no route") || l.contains("error 65") || l.contains("error 50") || l.contains("error 51") {
                return "This phone had no way out \(place)"
            }
        }
        return s
    }
}

/// When the app lock asks again.
enum LockRule {
    /// Switching apps for a moment doesn't.
    static let grace: TimeInterval = 60
    /// After `away` seconds (nil: a fresh launch).
    static func ask(on: Bool, away: TimeInterval?) -> Bool {
        guard on else { return false }
        guard let away else { return true }
        return away < 0 || away >= grace       // a clock set back counts as a long time
    }
}

/// The one thing on the computer worth doing something about, for the top of Home. Nothing when all is well.
enum Attention: Equatable {
    case disk(usedPercent: Int), memory(app: String?), battery(percent: Int)

    static func pick(diskUsed: Double, memUsed: Double, topApp: String?, battery: Double?, onPower: Bool) -> Attention? {
        if let b = battery, !onPower, b <= 10 { return .battery(percent: Int(b)) }
        if diskUsed >= 0.9 { return .disk(usedPercent: Int(diskUsed * 100)) }
        if memUsed >= 0.9 { return .memory(app: topApp) }
        return nil
    }
}
