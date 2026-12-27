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

/// What someone has, in words.
enum PlanWords {
    enum Plan: Equatable {
        case full(String?)                    // through this computer, or this phone's own
        case key(String)                      // a key with an end date, by its name
        case trial(Int, on: String?)
        case over(on: String)                 // that computer's trial has ended, and it decides
        case free
        var unlocked: Bool { switch self { case .full, .key, .trial: true; default: false } }
        var sells: Bool { if case .full = self { return false }; return true }
    }
    static func title(_ p: Plan) -> String {
        switch p {
        case .full, .key: "Full version"
        case .trial(let n, _): "Free trial, \(n) day\(n == 1 ? "" : "s") left"
        case .over: "Free trial ended"
        case .free: "Free version"
        }
    }
    static func line(_ p: Plan) -> String {
        switch p {
        case .full(let via): via.map { "Through \($0)." } ?? "Yours for life, on 3 computers and every phone."
        case .key(let name): name
        case .trial(_, let on): "Everything is open" + (on.map { " on \($0)" } ?? "") + ". Buying it once keeps it that way."
        case .over(let on): "\(on) now shows how it's doing, for free. Files, tools, its screen, and AI questions need the full version."
        case .free: "How your computer is doing, and the widget. The rest needs the full version."
        }
    }
}

/// Home's words.
enum HomeWords {
    static func pulse(_ bpm: Double) -> String { bpm < 100 ? "Calm" : bpm < 140 ? "Busy" : "Working hard" }

    static func sentence(name: String, needs: Int, connected: Bool, reading: Bool, busy: String?) -> String {
        if needs > 0 { return needs == 1 ? "1 thing needs you." : "\(needs) things need you." }
        if !reading { return "Checking on \(name)…" }
        if !connected { return "\(name) isn't connected right now." }
        if let busy { return busy.isEmpty ? "\(name) is on and busy." : "\(name) is busy with \(busy)." }
        return "\(name) is on and doing well."
    }

    /// "23 of 36 GB": whole numbers, one unit.
    static func memory(_ used: Double, _ total: Double) -> String {
        let g = 1_073_741_824.0
        return "\(Int((used / g).rounded())) of \(Int((total / g).rounded())) GB"
    }
}

/// Duplicate Finder: a group never loses its last copy.
enum DupRule {
    static func canMark(_ path: String, group: [String], marked: Set<String>) -> Bool {
        group.contains { $0 != path && !marked.contains($0) }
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
